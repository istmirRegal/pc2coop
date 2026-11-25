"""crew.lua (FEAT-083): staff and mascots for everyone - against a fake staff API that, like the
game, takes the game down when a member is touched before it is in the staff table."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

SOURCE = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop/crew.lua'

FAKES = r"""
logs, calls, nextEntity, frame = {}, {}, 5000, 0
members = {}      -- entity -> {prefab, raw, ready (frame it is in the staff table), fired, pos, zone}
api = {content = {DLC_PDLC2 = 4, GetUnownedMask = function(mask) return unowned and mask or 0 end}}
local function need(entity, what)
    local m = members[entity]
    -- The game reads past its staff table here (test copy 2.4.0); the fake fails loudly.
    if not m or frame < m.ready then error("CRASH " .. what .. " before the staff table entry") end
    return m
end
staff = {}
function staff:GenerateRandomStaff(prefab, n, token)
    nextEntity = nextEntity + 1
    members[nextEntity] = {prefab = prefab, raw = "Random " .. nextEntity, ready = frame + 3}
    token.done = frame + 1
    calls[#calls+1] = "generate " .. prefab
    return nextEntity
end
function staff:GetIsStaffMember(e) return members[e] ~= nil and frame >= members[e].ready end
function staff:GetStaffRawName(e) return need(e, "raw name").raw end
function staff:SetStaffMemberSuspended(e, suspended, pool) need(e, "suspend").suspended = suspended; calls[#calls+1] = "suspend " .. tostring(suspended) end
function staff:SetStaffMemberParkZone(e, zone) need(e, "zone").zone = zone end
function staff:FireStaffMember(e) need(e, "fire").fired = true; calls[#calls+1] = "fire " .. e end
function staff:GetAllStaffEntities() local out = {} for e in pairs(members) do out[#out+1] = e end table.sort(out) return out end
park = {GetParkZoneIDFromPoint = function(_, pos) return 7 end}
api.world = {GetWorldAPIs = function() return {staff = staff, park = park} end}
api.entity = {CreateRequestCompletionToken = function() return {} end,
    HaveRequestsCompleted = function(t) return t.done ~= nil and frame >= t.done end,
    DestroyEntity = function(e) members[e] = nil end}
api.transform = {SetPosition = function(e, pos) need(e, "position").pos = pos.x .. "," .. pos.y .. "," .. pos.z end}
package.preload["Vector3"] = function() return {new = function(_, x, y, z) return {x = x, y = y, z = z} end} end
shared = {}
package.preload["pc2coop.shared"] = function() return shared end
function ticks(n) for i = 1, n do frame = frame + 1; crew.Tick() end end
"""


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class CrewTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKES)
        loader = self.lua.eval('function(s) return assert(load(s, "crew", "t", _G))() end')
        self.lua.globals().crew = loader(SOURCE.read_text(encoding='utf8'))
        self.lua.execute('crew.Init(function(l) logs[#logs+1] = l end)')

    def logs(self, prefix=''):
        return [l for l in self.lua.eval('logs').values() if l.startswith(prefix)]

    def receive(self, line):
        self.lua.eval('function(l) local f = {} for x in (l .. "|"):gmatch("([^|]*)|") do f[#f+1] = x end crew.Receive(f) end')(line)

    def test_a_friends_hire_is_made_on_a_path_only_once_the_member_is_ready(self):
        self.receive('W|1|w844896-3|Janitor|82|-0.23|342')
        self.lua.execute('ticks(80)')   # every staff call before the entry would raise ("CRASH")
        self.assertEqual(self.logs('crew:hired'), ['crew:hired|w844896-3|Janitor'])
        m = self.lua.eval('members[5001]')
        self.assertEqual((m.pos, m.zone, m.suspended), ('82,-0.23,342', 7, False))
        self.assertEqual(self.lua.eval('crew.Find("w844896-3")'), 5001)
        self.assertEqual(self.lua.eval('crew.Pending()'), 0)

    def test_hires_are_made_one_after_the_other(self):
        self.receive('W|1|w1|Janitor|1|0|1')
        self.receive('W|2|w2|ChiefBeef|2|0|2')
        self.lua.execute('ticks(2)')
        self.assertEqual(list(self.lua.eval('calls').values()), ['generate Janitor'])
        self.lua.execute('ticks(120)')
        self.assertEqual(self.logs('crew:hired'), ['crew:hired|w1|Janitor', 'crew:hired|w2|ChiefBeef'])

    def test_fire_and_move_by_id_and_for_staff_of_the_loaded_park_by_raw_name(self):
        self.receive('W|1|w1|Mechanic|1|0|1')
        self.lua.execute('ticks(80); members[42] = {prefab = "Janitor", raw = "Marshall Farsi", ready = 0}')
        self.receive('V|2|n:Marshall Farsi|5|0|6|Marshall Farsi')
        self.receive('F|3|w1|')
        self.assertEqual(self.lua.eval('members[42].pos'), '5,0,6')
        self.assertTrue(self.lua.eval('members[5001].fired'))
        # The host's id with its raw name: a game that loaded the host's park finds it by name.
        self.receive('F|4|w9|Marshall Farsi')
        self.assertTrue(self.lua.eval('members[42].fired'))

    def test_a_fire_before_the_member_exists_here_is_kept_for_it(self):
        self.receive('W|1|w1|Janitor|1|0|1')
        self.receive('F|2|w1|')
        self.lua.execute('ticks(80)')
        self.assertTrue(self.lua.eval('members[5001].fired'))
        self.assertEqual(self.logs('crew:unknown'), [])

    def test_a_mascot_from_a_dlc_this_game_lacks_is_not_made(self):
        self.lua.execute('unowned = true')
        self.receive('W|1|w1|Wizard|1|0|1')
        self.lua.execute('ticks(80)')
        self.assertEqual(self.logs('crew:dlc-missing'), ['crew:dlc-missing|Wizard|4'])
        self.assertEqual(list(self.lua.eval('calls').values()), [])

    def test_odd_lines_make_nothing(self):
        for line in ('W|1|w1|NotAPrefab|1|0|1', 'W|2|w|1|Janitor|nan|0|1', 'W|3|w 1;x|Janitor|1|0|1',
                     'W|4|w2|Janitor|1e999|0|1', 'V|5|w1|1|2', 'F|6|'):
            self.receive(line)
        self.lua.execute('ticks(80)')
        self.assertEqual(list(self.lua.eval('calls').values()), [])

    def test_local_lines_name_the_member_by_id_or_raw_name(self):
        self.lua.execute('members[42] = {prefab = "Janitor", raw = "Marshall Farsi", ready = 0}')
        self.assertEqual(self.lua.eval('crew.LocalLine("hire", 42, "Janitor", 1, 2, 3)'), 'staff|hire|Janitor|1.00|2.00|3.00|42')
        self.assertEqual(self.lua.eval('crew.LocalLine("fire", 42)'), 'staff|fire|n:Marshall Farsi|Marshall Farsi')
        self.receive('E|1|w7|42')
        self.assertEqual(self.lua.eval('crew.LocalLine("move", 42, nil, 4, 5, 6)'), 'staff|move|w7|4.00|5.00|6.00|Marshall Farsi')
        self.assertIsNone(self.lua.eval('crew.LocalLine("hire", 42, "Rocket", 1, 2, 3)'))

    def test_the_games_placement_and_fire_report_through_shared(self):
        self.lua.execute('''
            seen = {}
            shared.onStaff = function(action, entity, prefab, x, y, z) seen[#seen+1] = table.concat({action, entity, tostring(prefab), x or "", y or "", z or ""}, " ") end
            Mode = {_CommitStaffMember = function(self, pos, cancel) self.committed = true end}
            Utils = {Fire = function(api, e) fired = e end}
            crew.HookPlacement(Mode, print); crew.HookPlacement(Mode, print)
            crew.HookFire(Utils, print)
            local pos = {GetX = function() return 1 end, GetY = function() return 2 end, GetZ = function() return 3 end}
            local hire = setmetatable({staffEntityID = 9, bCreateNew = true, sStaffPrefab = "Gulpee"}, {__index = Mode})
            hire:_CommitStaffMember(pos, false)
            local cancelled = setmetatable({staffEntityID = 10, bCreateNew = true, sStaffPrefab = "Gulpee"}, {__index = Mode})
            cancelled:_CommitStaffMember(pos, true)
            local move = setmetatable({staffEntityID = 11, bCreateNew = false}, {__index = Mode})
            move:_CommitStaffMember(pos, false)
            Utils.Fire(staff, 12)
        ''')
        self.assertEqual(list(self.lua.eval('seen').values()), ['hire 9 Gulpee 1 2 3', 'move 11 nil 1 2 3', 'fire 12 nil   '])
        self.assertEqual(self.lua.eval('fired'), 12)
        self.lua.execute('shared.onStaff = nil; Utils.Fire(staff, 13)')
        self.assertEqual(self.lua.eval('fired'), 13, 'the game still fires without a session')


if __name__ == '__main__':
    unittest.main()
