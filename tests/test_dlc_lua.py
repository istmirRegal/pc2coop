"""dlc.lua: rides from a DLC another player lacks are refused the way the game refuses its own."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

SOURCE = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop/dlc.lua'

# The game's placement modes as the decompiled scripts have them: Object.class copies the base's
# fields into a class when it is made; _CommitPreview asks GetUnownedMask, OpenDLCPopup, and
# cancels (SingleFeatureUndoablePlacementModeBase); the blueprint mode calls its base's commit.
FAKES = r'''
owned = 1            -- this game owns the base game only
shop, popups, notes = 0, 0, {}
api = {content = {GetUnownedMask = function(mask) return mask & ~owned end}}
sharedT = {}
package.loaded["pc2coop.shared"] = sharedT
local function class(c, super)
    for k, v in pairs(super) do if c[k] == nil then c[k] = v end end
    c.__index = c
    return c
end
Base = {}
function Base.OpenDLCPopup(self, unowned) popups = popups + 1; shop = shop + 1 end
function Base.SetCancelMode(self) self.cancelled = true end
function Base._CommitPreview(self)
    local requiredDLC = self.cMoveObject:GetRequiredDLC()
    local unownedDLC = api.content.GetUnownedMask(requiredDLC)
    if unownedDLC ~= 0 then
        local await = self:OpenDLCPopup(unownedDLC, {}, self.cMoveObject:ContainsRides())
        if not await then self:SetCancelMode(); return end
    end
    self.committed = true
end
Base.__index = Base
FlatRide = class({}, Base)             -- made before the mod: its own copy of _CommitPreview
function FlatRide.OpenDLCPopup(self, unowned) popups = popups + 1; shop = shop + 1 end
Blueprint = class({}, Base)
function Blueprint._CommitPreview(self) return Base._CommitPreview(self) end
package.loaded["Editors.Shared.SingleFeatureUndoablePlacementModeBase"] = Base
package.loaded["Editors.FlatRide.FlatRidePlacementMode"] = FlatRide
package.loaded["Editors.Blueprint.BlueprintPlacementMode"] = Blueprint
function placement(cls, need, rides)
    local mo = {GetRequiredDLC = function() return need end, ContainsRides = function() return rides end}
    return setmetatable({cMoveObject = mo}, cls)
end
'''


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class DlcTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKES)
        self.dlc = self.lua.eval('function(s) return assert(load(s, "dlc", "t", _G))() end')(SOURCE.read_text(encoding='utf8'))
        self.lua.globals().Dlc = self.dlc
        self.lua.execute('''
            sharedT.lackingDlc = function(need)
                if need & 256 ~= 0 then return {"Alex"}, 256 end
                return {}, 0
            end
            installed = Dlc.Install(function(need, names) notes[#notes+1] = need .. ":" .. table.concat(names, ",") end)
        ''')

    def commit(self, cls, need, rides=True):
        self.lua.execute(f'p = placement({cls}, {need}, {"true" if rides else "false"}); p:_CommitPreview()')
        return bool(self.lua.eval('p.committed')), bool(self.lua.eval('p.cancelled'))

    def test_bits(self):
        self.assertEqual(self.dlc.Missing(1 + 4, 1 + 2 + 256), 2 + 256)
        self.assertEqual(self.dlc.Or(5, 2 + 4), 7)
        self.assertEqual(self.dlc.And(5, 4 + 2), 4)
        self.assertEqual(self.dlc.Missing(1, 2 ** 31 - 1), 2 ** 31 - 2)   # 2^31 in the game with "/"
        self.assertEqual(self.dlc.Missing('1', 256.0), 256)

    def test_every_placement_mode_class_is_checked_once(self):
        self.assertEqual(self.lua.eval('installed'), 3)
        self.assertEqual(self.lua.eval('Dlc.Install(function() end)'), 3, 'installing again wraps nothing twice')
        # A class the game makes later copies the checked method from its base.
        self.lua.execute('Late = setmetatable({}, Base); for k, v in pairs(Base) do Late[k] = v end; Late.__index = Late')
        self.assertEqual(self.commit('Late', 256 + 1), (False, True))

    def test_a_ride_another_player_lacks_is_cancelled_like_the_games_own(self):
        self.lua.execute('owned = 256 + 1')    # this player owns it
        self.assertEqual(self.commit('FlatRide', 256 + 1), (False, True))
        self.assertEqual(list(self.lua.eval('notes').values()), ['257:Alex'])
        self.assertEqual(self.lua.eval('shop'), 0, 'no shop window for a DLC this player owns')
        self.assertEqual(self.lua.eval('api.content.GetUnownedMask(257)'), 0, 'one question only')
        self.assertEqual(self.commit('FlatRide', 1), (True, False))
        self.assertEqual(self.lua.eval('popups'), 0)

    def test_the_games_own_check_is_unchanged(self):
        # Not owned here: the game's own window, no note of ours.
        self.lua.execute('sharedT.lackingDlc = function() return {}, 0 end')
        self.assertEqual(self.commit('FlatRide', 2), (False, True))
        self.assertEqual(self.lua.eval('shop'), 1)
        self.assertEqual(len(self.lua.eval('notes')), 0)

    def test_scenery_keeps_its_per_part_guard(self):
        self.lua.execute('owned = 256 + 1')
        self.assertEqual(self.commit('Base', 256, rides=False), (True, False))
        self.assertEqual(len(self.lua.eval('notes')), 0)

    def test_the_blueprint_mode_says_it_once(self):
        self.lua.execute('owned = 256 + 1')
        self.assertEqual(self.commit('Blueprint', 256), (False, True))
        self.assertEqual(len(self.lua.eval('notes')), 1)
        self.assertIsNone(self.lua.eval('rawget(p, "__pc2coopChecking")'))
        self.assertIsNone(self.lua.eval('rawget(p, "OpenDLCPopup")'))

    def test_a_received_ride_this_game_does_not_own_is_never_committed(self):
        self.lua.execute('ride = {GetRequiredDLC = function() return 256 + 1 end}; base = {GetRequiredDLC = function() return 0 end}')
        self.lua.execute('Dlc.AssertOwned({base})')
        ok, failure = self.lua.eval('pcall(Dlc.AssertOwned, {base, ride})')
        self.assertFalse(ok)
        self.assertEqual(failure, 'dlc-missing:256')
        self.lua.execute('owned = 256 + 1; Dlc.AssertOwned({ride})')


if __name__ == '__main__':
    unittest.main()
