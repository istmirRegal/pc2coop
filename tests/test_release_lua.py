"""Nothing of the game outlives a park or the main menu in the mod's modules (the crash on
quitting, DEVLOG 2026-11-25): menu.lua and frontend.lua let go when they shut down."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

PC2COOP = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop'


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute('api = {ui2 = {}}; probe = setmetatable({}, {__mode = "v"})')

    def load(self, name):
        source = (PC2COOP / f'{name}.lua').read_text(encoding='utf8')
        return self.lua.eval('function(n, s) return assert(load(s, n, "t", _G))() end')(name, source)

    def test_menu_shutdown_lets_go_of_the_park_environment(self):
        self.lua.globals().menu = self.load('menu')
        self.lua.execute('''
            local environment = {RequireInterface = function() return {} end}
            probe[1] = environment
            menu.Init(function() end, environment, {}, {}, {})
            environment = nil
            menu.Shutdown()
            collectgarbage(); collectgarbage()''')
        self.assertIsNone(self.lua.eval('probe[1]'), 'the environment holds every manager of the park')

    def test_frontend_shutdown_releases_the_menu_session(self):
        self.lua.execute('''
            released = 0
            local noop = function() end
            package.preload["pc2coop.diagnostic"] = function() return {Write = noop} end
            package.preload["pc2coop.session"] = function()
                return {SetContext = noop, Init = noop, Tick = noop, _guard = {Call = noop},
                    Release = function() released = released + 1 end}
            end
            package.preload["pc2coop.ui"] = function()
                return {Init = noop, SetCanHost = noop, SetFrontend = noop, Tick = noop, Shutdown = noop}
            end''')
        self.lua.globals().frontend = self.load('frontend')
        self.lua.execute('frontend.Tick({parkLoadSaveManager = {}}); frontend.Shutdown(); frontend.Shutdown()')
        self.assertEqual(self.lua.eval('released'), 1)
        self.assertIsNone(self.lua.eval('frontend.Session()'))


if __name__ == '__main__':
    unittest.main()
