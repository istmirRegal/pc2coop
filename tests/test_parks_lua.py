"""parks.lua: the host's saved parks and new parks for the lobby, against a fake game API."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

SOURCE = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop/parks.lua'

FAKES = r"""
saves = {
    {ident = "t1", mode = "sandbox", name = "Alt", world = "Taiga"},
    {ident = "t2", mode = "challenge", name = "Challenge", world = "Temperate"},
    {ident = "t3", mode = "sandbox", name = "Neu|Park;1", world = "Tropical"},
}
-- Like the game: every listing hands out new token objects (userdata there, tables here);
-- made[] sees each one without keeping it alive.
made = setmetatable({}, {__mode = "k"})
local function save(token)
    for _, s in ipairs(saves) do if s.ident == token.ident then return s end end
end
api = {save = {
    GetExistingSaves_SortOldestFirst = "oldest",
    GetSaveIdentifier = function(token) return token.ident end,
    GetSaveMetadata = function(token)
        local s = save(token)
        if s then return {tSave = {sGameMode = s.mode, sWorldName = s.world}} end
    end,
    GetSaveCustomName = function(token)
        local s = save(token)
        if s then return s.name end
    end}}
loaded, created = {}, {}
manager = {}
function manager:EnumerateParkSaves(order, kind)
    assert(order == "oldest" and kind == "park2")
    local out = {}
    for i, s in ipairs(saves) do
        local token = {ident = s.ident}
        made[token] = true
        out[i] = token
    end
    return true, out
end
function manager:LoadParkFromSaveToken(token) loaded[#loaded+1] = token.ident; return true end
menu = {}
function menu:OnSandboxConfirmNewParkSetup(preset, biome, difficulty, scenario)
    created[#created+1] = {preset = preset, biome = biome, name = self.sNewParkName}
    return true
end
"""


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class ParksTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKES)
        self.parks = self.lua.eval('function(s) return assert(load(s, "parks", "t", _G))() end')(SOURCE.read_text(encoding='utf8'))
        self.lua.globals().parks = self.parks

    def test_lists_sandbox_saves_newest_first_with_clean_names(self):
        listed = [dict(p.items()) for p in self.lua.eval('parks.List(manager)').values()]
        self.assertEqual([(p['id'], p['name'], p['world']) for p in listed], [('1', 'Neu Park 1', 'Tropical'), ('2', 'Alt', 'Taiga')])

    def test_loads_the_listed_save_only(self):
        self.lua.execute('parks.List(manager)')
        self.assertTrue(self.lua.eval('parks.Load(manager, "2")'))
        self.assertEqual(list(self.lua.eval('loaded').values()), ['t1'])
        ok, failure = self.lua.eval('parks.Load(manager, "99")')
        self.assertFalse(ok)

    def test_keeps_no_save_token(self):
        # The crash on quitting (DEVLOG 2026-11-25): a save token still held when Lua closed was
        # freed after the game's save system - the module may only keep identifiers.
        self.lua.execute('parks.List(manager)')
        self.lua.execute('collectgarbage(); collectgarbage()')
        self.assertEqual(self.lua.eval('next(made)'), None, 'no token of the listing is still held')
        self.assertTrue(self.lua.eval('parks.Load(manager, "1")'))
        self.lua.execute('collectgarbage(); collectgarbage()')
        self.assertEqual(self.lua.eval('next(made)'), None, 'nor the one just loaded')

    def test_load_finds_the_save_again_or_says_it_is_gone(self):
        self.lua.execute('parks.List(manager)')
        self.lua.execute('table.insert(saves, 1, {ident = "t0", mode = "sandbox", name = "Neuer", world = "Taiga"})')
        self.assertTrue(self.lua.eval('parks.Load(manager, "1")'), 'found by its identifier, not its place')
        self.assertEqual(list(self.lua.eval('loaded').values()), ['t3'])
        self.lua.execute('table.remove(saves, 2)')   # "Alt" (t1) was deleted meanwhile
        ok, failure = self.lua.eval('parks.Load(manager, "2")')
        self.assertFalse(ok)
        self.assertEqual(failure, 'park no longer saved')

    def test_a_save_without_identifier_is_not_listed(self):
        self.lua.execute('api.save.GetSaveIdentifier = function(token) if token.ident == "t3" then error("no") end return token.ident end')
        listed = [dict(p.items()) for p in self.lua.eval('parks.List(manager)').values()]
        self.assertEqual([p['name'] for p in listed], ['Alt'])

    def test_new_park_uses_the_game_presets_and_known_biomes(self):
        self.assertTrue(self.lua.eval('parks.New(menu, "Taiga", true, "Unser Park")'))
        self.assertTrue(self.lua.eval('parks.New(menu, "Tropical", false, "")'))
        ok, failure = self.lua.eval('parks.New(menu, "Moon", true, "x")')
        self.assertFalse(ok)
        made = [dict(c.items()) for c in self.lua.eval('created').values()]
        self.assertEqual([(c['preset'], c['biome'], c['name']) for c in made], [(1, 'Taiga', 'Unser Park'), (0, 'Tropical', 'PC2Coop Park')])

    def test_failing_game_calls_do_not_raise(self):
        self.lua.execute('function manager:EnumerateParkSaves() error("boom") end')
        self.assertEqual(len(self.lua.eval('parks.List(manager)')), 0)
        self.assertEqual(len(self.lua.eval('parks.List(nil)')), 0)


if __name__ == '__main__':
    unittest.main()
