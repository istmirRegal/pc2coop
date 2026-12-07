"""state.lua (S4, FEAT-088): the host's live park state as a picture - read from a fake ride
API that answers like the test copy did (2026-12-03), sent as checked lines, and turned into
the steps a player's game takes."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

ROOT = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop'

FAKES = r"""
calls = {}
rides = {}      -- entity -> {x, status, broken, level}
local function log(text) calls[#calls+1] = text end
local R, S, A, P = {}, {}, {}, {}
function R:GetAllRides() local out = {} for e in pairs(rides) do out[#out+1] = e end table.sort(out) return out end
function R:IsOpen(e) return rides[e].status == "o" end
function R:IsTesting(e) return rides[e].status == "t" end
function R:GetStationsForRide(e) return {e} end
function R:SetBreakdownRateMultiplier(v) log("rate " .. v) end
function R:SetBreakdownChanceMultiplier(v) log("chance " .. v) end
function S:IsBrokenDown(s) return rides[s].broken end
function S:GetMaintenanceLevel(s) return rides[s].level end
function S:RequestBreakdown(s) log("break " .. s); rides[s].broken = true; rides[s].status = "c" end
function S:SetMaintenanceLevel(s, level) log("level " .. s .. " " .. level); rides[s].broken = false; rides[s].level = level end
function A:OpenAttraction(e) log("recorded open " .. e) end
function A:CloseAttraction(e) log("recorded close " .. e) end
function A:TestAttraction(e) log("recorded test " .. e) end
function P:IsParkOpenForGuests() return parkOpen end
function P:SetParkOpenForGuests(v) log("recorded park " .. tostring(v)) end
function P:GetTimeOfDayActual() return 8 end
function P:GetParkDay() return 3 end
function P:GetTimeOfMonth() return {Year = function() return 1 end, Month = function() return 3 end,
    Day = function() return 2 end, Prop = function() return 0.25 end} end
facilities = {}   -- entity -> {gid, open, can}
local F = {}
function F:GetAllFacilityEntityIDs() local out = {} for e in pairs(facilities) do out[#out+1] = e end table.sort(out) return out end
function F:IsOpen(e) return facilities[e].open end
function F:CanBeOpened(e) return facilities[e].can end
function F:SetOpen(e, v) log("recorded facility " .. e) end
pools = {}   -- entity -> {key, open}
local PL = {}
function PL:GetAllPools() local out = {} for e in pairs(pools) do out[#out+1] = e end table.sort(out) return out end
function PL:GetIsPoolOpen(e) return pools[e].open end
function PL:SetPoolOpen(e, v) log("recorded pool " .. e) end
parkOpen = true
api = {world = {GetWorldAPIs = function() return {rides = R, ridestation = S, attractions = A, park = P, facilities = F, pools = PL,
    guests = {GetNumGuests = function() return 55 end}} end}}
-- replay.lua keeps the game's own functions; recorded ones must not be used for repairs.
package.preload["pc2coop.replay"] = function() return {Raw = function(name)
    local short = name:match("%.(.+)$")
    return function(self, ...) local a = {...}; log("raw " .. short .. " " .. tostring(a[1])) end
end} end
local hud = {bPaused = false, nTimeScaleIndex = 1}
function hud:ChangeSimulationSpeedSettings(paused, index)
    if paused ~= nil then self.bPaused = paused end
    if index ~= nil then self.nTimeScaleIndex = index end
    log("time " .. tostring(paused) .. " " .. tostring(index))
end
package.preload["pc2coop.shared"] = function() return {hud = hud} end
function chunks(items) return {table.concat(items, ",")} end
"""


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class StateTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKES)
        for name in ('world', 'state'):
            source = (ROOT / f'{name}.lua').read_text(encoding='utf8')
            self.lua.eval('function(n, s) package.preload["pc2coop." .. n] = function() return assert(load(s, n, "t", _G))() end end')(name, source)
        self.lua.execute('state = require("pc2coop.state")')
        # Shared ride ids as sync.lua makes them: F<x>_<y>_<z> in decimetres.
        self.lua.execute('state.Init(function(e) return "F" .. rides[e].x .. "_0_100" end, '
                         'function(e) return (facilities[e] and facilities[e].gid) or (pools[e] and pools[e].key) end)')

    def ride(self, entity, x, status='c', broken=False, level=1.0):
        self.lua.execute(f'rides[{entity}] = {{x = {x}, status = "{status}", broken = {str(broken).lower()}, level = {level}}}')

    def calls(self):
        out = list(self.lua.eval('calls').values())
        self.lua.execute('calls = {}')
        return out

    def lines(self):
        return list(self.lua.eval('state.Lines(state.Read(), chunks)').values())

    def test_the_host_picture_has_time_park_and_every_ride(self):
        self.ride(10, 50, 'o', level=0.734)
        self.ride(11, 80, 't')
        self.ride(12, 120, 'c', broken=True, level=0.2)
        self.lua.execute('facilities[30] = {gid = "P77", open = true, can = true}; facilities[31] = {gid = "g-shop", open = false, can = true}')
        self.assertEqual(self.lines(), ['st|0|1|1|8|3|55|1|3|2|0.250000', 'rs|1|1|F120_0_100:c1:20,F50_0_100:o0:73,F80_0_100:t0:100',
                                        'fs|1|1|P77:1,g-shop:0'])

    def test_a_ride_list_that_cannot_be_read_is_not_sent_as_empty(self):
        self.ride(10, 50, 'o')
        self.lua.execute('api.world.GetWorldAPIs().rides.GetAllRides = function() error("not now") end')
        self.assertEqual([line for line in self.lines() if line.startswith('rs|')], [])
        self.assertIsNone(self.lua.eval('state.Rides()'))

    def test_lines_from_the_network_are_checked(self):
        head = self.lua.eval('function(t) local f = {} for x in (t .. "|"):gmatch("([^|]*)|") do f[#f+1] = x end return state.ParseHead(f) end')
        good = head('st|1|3|0|23|400|1200')
        self.assertEqual((good['paused'], good['speed'], good['open'], good['hour'], good['day'], good['guests']), (True, 3, False, 23, 400, 1200))
        bad = head('st|2|9|x|-1|1e999|nan')
        self.assertEqual([bad[k] for k in ('paused', 'speed', 'open', 'hour', 'day', 'guests')], [None] * 6)
        parsed = self.lua.eval('state.ParseRides')('F1_0_2:o0:50,F-3_4_-5:t1:100,P5:o0:1,F1_2_3:x0:1,F1_2_3:o0:101,F1_2_3:o2:5,' + 'F9_9_9:c0:1;rm')
        self.assertEqual(sorted(parsed.keys()), ['F-3_4_-5', 'F1_0_2'])
        self.assertTrue(parsed['F-3_4_-5']['broken'])

    def steps(self, host, held=False, broke='{}', now=0):
        self.lua.execute(f'host = state.ParseRides("{host}")')
        result = self.lua.eval(f'state.RideSteps(host, state.Rides(), {str(held).lower()}, {broke}, {now})')
        return [(s[1], s[2]) + ((s[4],) if s[4] is not None else ()) for s in result.values()]

    def test_breakdown_and_repair_follow_the_host(self):
        self.ride(10, 50, 'o')
        self.assertEqual(self.steps('F50_0_100:c1:60'), [('break', 'F50_0_100')])
        self.lua.execute('for _, s in ipairs(state.RideSteps(host, state.Rides(), false, {}, 0)) do state.Apply(s) end')
        self.assertEqual(self.calls(), ['break 10'])
        # The host's mechanic fixed it: here the condition is set, which ends the breakdown.
        self.assertEqual(self.steps('F50_0_100:o0:95'), [('repair', 'F50_0_100', 95)])
        self.lua.execute('for _, s in ipairs(state.RideSteps(host, state.Rides(), false, {}, 0)) do state.Apply(s) end')
        self.assertEqual(self.calls(), ['level 10 0.95'])

    def test_a_ride_broken_here_lately_is_not_broken_again_at_once(self):
        self.ride(10, 50, 'o')
        self.assertEqual(self.steps('F50_0_100:c1:60', broke='{F50_0_100 = 100}', now=200), [])
        self.assertEqual(self.steps('F50_0_100:c1:60', broke='{F50_0_100 = 100}', now=1400), [('break', 'F50_0_100')])

    def test_status_waits_while_the_players_own_change_is_on_its_way(self):
        self.ride(10, 50, 'c')
        self.assertEqual(self.steps('F50_0_100:o0:100', held=True), [])
        self.assertEqual(self.steps('F50_0_100:o0:100'), [('status', 'F50_0_100', 'o')])
        self.lua.execute('state.Apply(state.RideSteps(host, state.Rides(), false, {}, 0)[1])')
        # The game's own function: the recorded one would send this as the player's change.
        self.assertEqual(self.calls(), ['raw OpenAttraction 10'])

    def test_condition_only_when_clearly_apart_and_rounding_finds_the_ride(self):
        self.ride(10, 50, 'o', level=0.9)
        self.assertEqual(self.steps('F50_0_100:o0:85'), [])
        self.assertEqual(self.steps('F51_0_99:o0:70'), [('condition', 'F51_0_99', 70)])
        self.assertEqual(self.steps('F53_0_100:o0:70'), [], 'three decimetres off is another ride')

    def test_time_and_park_are_set_without_being_recorded(self):
        self.lua.execute('state.Apply({"time", true, 2}); state.Apply({"park", false})')
        self.assertEqual(self.calls(), ['time true nil', 'time nil 2', 'raw SetParkOpenForGuests false'])

    def test_a_players_game_keeps_breakdowns_but_none_of_its_own(self):
        self.assertTrue(self.lua.eval('state.QuietBreakdowns()'))
        self.assertEqual(self.calls(), ['rate 0', 'chance 0'])

    def test_the_clock_catches_up_one_speed_step_faster_and_stops_when_close(self):
        speed = self.lua.eval('function(s, b, c) local x, y = state.Speed(s, b, c) return x, y end')
        behind = self.lua.eval('function(h, m) return state.ClockBehind(h, m) end')
        host = self.lua.eval('{year = 1, month = 3, day = 2, prop = 0.30}')
        self.assertAlmostEqual(behind(host, self.lua.eval('{year = 1, month = 3, day = 2, prop = 0.25}')), 0.05)
        self.assertIsNone(behind(host, self.lua.eval('{year = 1, month = 2, day = 30, prop = 0.9}')))
        self.assertEqual(speed(1, 0.05, False), (2, True))
        self.assertEqual(speed(1, 0.005, True), (2, True), 'goes on until it is close')
        self.assertEqual(speed(1, 0.001, True), (1, False))
        self.assertEqual(speed(1, 0.005, False), (1, False))
        self.assertEqual(speed(3, 0.5, False), (3, False), 'nothing is faster than the fastest')
        self.assertEqual(speed(2, None, False), (2, False))

    def test_facilities_follow_the_host_and_a_shut_one_is_not_forced(self):
        self.lua.execute('facilities[30] = {gid = "P77", open = false, can = true}; facilities[31] = {gid = "P78", open = true, can = false}')
        self.lua.execute('host = state.ParseFacilities("P77:1,P78:0,P99:1,bad|x:1,P1:2")')
        steps = self.lua.eval('state.FacilitySteps(host, state.Facilities(), false, {}, 0)')
        self.assertEqual([(s[1], s[2], s[4]) for s in steps.values()], [('facility', 'P77', True), ('facility', 'P78', False)])
        self.assertEqual(len(self.lua.eval('state.FacilitySteps(host, state.Facilities(), true, {}, 0)')), 0)
        self.assertEqual(len(self.lua.eval('state.FacilitySteps(host, state.Facilities(), false, {P77 = 100, P78 = 100}, 200)')), 0)
        self.lua.execute('for _, s in ipairs(state.FacilitySteps(host, state.Facilities(), false, {}, 0)) do state.Apply(s) end')
        self.assertEqual(self.calls(), ['raw SetOpen 30', 'raw SetOpen 31'])
        self.lua.execute('facilities[30].can = false')
        ok, failure = self.lua.eval('state.Apply(state.FacilitySteps(host, state.Facilities(), false, {}, 0)[1])')
        self.assertFalse(ok)
        self.assertIn('cannot-open', failure)

    def test_pools_follow_the_host_by_place(self):
        self.lua.execute('pools[40] = {key = "W730_-15_4543", open = true}')
        self.assertIn('ps|1|1|W730_-15_4543:1', self.lines())
        self.lua.execute('host = state.ParseFacilities("W731_-15_4543:0")')   # a decimetre off: the same pool
        steps = self.lua.eval('state.FacilitySteps(host, state.Pools(), false, {}, 0, "pool")')
        self.assertEqual([(s[1], s[2], s[4]) for s in steps.values()], [('pool', 'W731_-15_4543', False)])
        self.lua.execute('state.Apply(state.FacilitySteps(host, state.Pools(), false, {}, 0, "pool")[1])')
        self.assertEqual(self.calls(), ['raw SetPoolOpen 40'])

    def test_the_guest_cap_follows_the_host_with_room(self):
        cap = self.lua.eval('state.GuestCap')
        self.assertEqual((cap(0), cap(40), cap(1000), cap(1234)), (50, 50, 1100, 1360))

    SANDBOX = '''
        sandbox = {bEnabledLitter = true, nHungerMultiplier = 1.5, nGuestCap = 900, bResetResearchTreeConfirm = false,
            tPreset = {}, ["bad key"] = true}
        local manager = {GetCurrentSandboxSettings = function() return sandbox end,
            SetSandboxSettings = function(_, t) sandbox = t; calls[#calls+1] = "sandbox" end}
        api.world.GetActive = function() return 1 end
        api.world.GetScript = function() return {tEnvironment = {RequireInterface = function(_, name)
            assert(name == "Interfaces.ISandboxSettingsManager"); return manager end}} end
    '''

    def test_the_hosts_sandbox_settings_are_in_the_picture_and_checked(self):
        # FEAT-258: not the guest cap (follows the host's guests), not the one-shot "Confirm"
        # switches (reset money, research, loans), only true/false and numbers.
        self.lua.execute(self.SANDBOX)
        self.assertEqual([line for line in self.lines() if line.startswith('sb|')], ['sb|bEnabledLitter=b1,nHungerMultiplier=n1.5'])
        self.lua.execute('host = state.ParseSandbox("bEnabledLitter=b0,nHungerMultiplier=n2,nGuestCap=n5,'
                         'bResetResearchTreeConfirm=b1,bNew=b1,bBad=x1,nNan=nnan,nBig=n1e12,bEnabledLitter=b1")')
        self.assertEqual(dict(self.lua.eval('host').items()), {'bEnabledLitter': False, 'nHungerMultiplier': 2, 'bNew': True})
        changes = self.lua.eval('state.SandboxChanges(host, state.Sandbox())')
        self.assertEqual([(c[1], c[2]) for c in changes.values()], [('bEnabledLitter', False), ('nHungerMultiplier', 2)])
        self.lua.execute('state.SetSandbox(state.SandboxChanges(host, state.Sandbox()), true)')
        self.assertEqual(self.calls(), ['sandbox', 'rate 0', 'chance 0'])
        self.assertEqual((self.lua.eval('sandbox.bEnabledLitter'), self.lua.eval('sandbox.nGuestCap')), (False, 900))
        self.assertEqual(len(self.lua.eval('state.SandboxChanges(host, state.Sandbox())')), 0)
        # The host itself keeps its breakdowns.
        self.lua.execute('state.SetSandbox({{"bEnabledLitter", true}}, false)')
        self.assertEqual(self.calls(), ['sandbox'])

    def test_a_failing_game_call_is_reported_not_raised(self):
        self.ride(10, 50, 'o')
        self.lua.execute('function S_break() error("no") end; api.world.GetWorldAPIs().ridestation.RequestBreakdown = S_break')
        ok, failure = self.lua.eval('state.Apply({"break", "F50_0_100", state.Rides()["F50_0_100"]})')
        self.assertFalse(ok)
        self.assertIn('no', failure)


if __name__ == '__main__':
    unittest.main()
