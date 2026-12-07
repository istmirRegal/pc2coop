"""Playing together: locks while editing, shared pause and speed, the session log, park
numbers and notifications. Three Lua runtimes over the simulated Steam lobby."""
import unittest

import test_session_lua as base

ROCK = 'AQ_Rock_04|1|2|3|0|0|0|1|1'
HUD = '''
local shared = require("pc2coop.shared")
shared.hud = {bPaused = false, nTimeScaleIndex = 1, ChangeSimulationSpeedSettings = function(self, paused, index)
    if paused ~= nil then self.bPaused = paused end
    if index ~= nil then self.nTimeScaleIndex = index end
end}
'''


@unittest.skipIf(base.LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class CoopPlayTests(unittest.TestCase):
    setUp = base.SessionTests.setUp
    lobby_enter = base.SessionTests.lobby_enter
    pump = base.SessionTests.pump

    def view(self, sid):
        return {p['name']: p for p in self.peers[sid].lua.eval('session.View().players').values()}

    def toasts(self, sid):
        return [t['text'] for t in self.peers[sid].lua.eval('session.Toasts()').values()]

    def feed(self):
        return list(self.peers['100'].lua.eval('session.View().feed').values())

    def host_ticks(self, n=60):
        self.peers['100'].lua.execute(f'for i = 1, {n} do session.Tick() end')
        self.pump(4)

    def build(self, sid, part='101'):
        """A player places a rock; returns the id the host gave it."""
        self.peers[sid].local_change(f'sync:up|{part}||0|{ROCK}')
        self.pump(4)
        ack = [op for op in self.peers[sid].ops() if op.startswith('M|')][-1]
        return ack.split('|')[2]

    def hold(self, sid, gid):
        self.peers[sid].local_change(f'sync:hold|AQ_Rock_04|{gid}|AQ_Rock_04,1.00,2.00,3.00,0,0,0,1,1.00')
        self.pump(4)

    def release(self, sid):
        self.peers[sid].local_change('sync:hold|')
        self.pump(4)

    def test_what_a_player_holds_reaches_everyone_and_locks_the_object(self):
        gid = self.build('200')
        self.hold('200', gid)
        for viewer in ('100', '300'):
            held = self.view(viewer)['Alex']['hold']
            self.assertEqual(held['label'], 'AQ_Rock_04')
            item = held['items'][1]
            self.assertEqual((item['resource'], item['model'], item['x'], item['z']), ('AQ_Rock_04', True, 1, 3))
            self.assertEqual(self.peers[viewer].lua.eval('sync.locks')[gid], 'Alex')
        own = self.peers['200'].lua.eval('sync.locks')      # the holder is not locked out himself
        self.assertTrue(own is None or own[gid] is None)
        self.release('200')
        self.assertIsNone(self.view('300')['Alex']['hold'])
        self.assertIsNone(self.peers['300'].lua.eval('sync.locks')[gid])

    def test_second_player_is_refused_and_told_who_holds_it(self):
        gid = self.build('200')
        self.hold('200', gid)
        self.hold('300', gid)
        self.peers['300'].lua.execute('for i = 1, 31 do session.Tick() end')   # not in this game: a notice card
        self.assertTrue(any('Alex baut hier gerade' in t for t in self.toasts('300')), self.toasts('300'))
        self.assertIsNone(self.view('100')['Sam']['hold'])
        self.assertEqual(self.view('100')['Alex']['hold']['label'], 'AQ_Rock_04')
        # Put down: now Sam may take it.
        self.release('200')
        self.hold('300', gid)
        self.assertEqual(self.view('100')['Sam']['hold']['label'], 'AQ_Rock_04')

    def test_change_to_an_object_someone_else_holds_is_taken_back(self):
        gid = self.build('200')
        self.hold('200', gid)
        before = len(self.peers['300'].ops())
        self.peers['300'].local_change(f'sync:up|55|{gid}|1|AQ_Rock_04|9|9|9|0|0|0|1|1')
        self.pump(4)
        answers = self.peers['300'].ops()[before:]
        self.assertTrue(any(op.startswith('R|') and op.endswith('|gesperrt|Alex') for op in answers), answers)
        restored = [op for op in answers if op.startswith('U|')][-1]
        self.assertIn('|AQ_Rock_04|1|2|3|', restored)
        self.peers['300'].local_change(f'sync:del|55|{gid}|1')
        self.pump(4)
        self.assertTrue(self.peers['100'].lua.eval(f'session.View().stats["Sam"].deleted') == 0)

    def test_leaving_frees_what_the_player_held(self):
        gid = self.build('200')
        self.hold('200', gid)
        self.peers['100'].event('member:leave|200')
        self.pump(4)
        self.assertIsNone(self.peers['300'].lua.eval('sync.locks')[gid])
        self.hold('300', gid)
        self.assertEqual(self.view('100')['Sam']['hold']['label'], 'AQ_Rock_04')

    def test_pause_and_speed_are_shared(self):
        for peer in self.peers.values():
            peer.lua.execute(HUD)
        self.peers['200'].lua.execute('session._LocalTime(true, 2)')
        self.pump(4)
        for sid in ('100', '300'):
            hud = self.peers[sid].lua.eval('require("pc2coop.shared").hud')
            self.assertEqual((hud['bPaused'], hud['nTimeScaleIndex']), (True, 2), sid)
        self.assertIn('Alex hat das Spiel pausiert', self.feed())
        self.assertIn('Alex hat das Spiel pausiert', self.toasts('300'))
        # The host lets it run again at x5.
        self.peers['100'].lua.execute('session._LocalTime(false, 3)')
        self.pump(4)
        hud = self.peers['200'].lua.eval('require("pc2coop.shared").hud')
        self.assertEqual((hud['bPaused'], hud['nTimeScaleIndex']), (False, 3))
        self.assertTrue(any('Host lässt das Spiel laufen (x5)' in t for t in self.toasts('200')))

    def test_building_puts_no_lines_in_the_feed_only_a_count_in_the_log(self):
        # Owner's test 2026-11-22: "… hat <Objekt> bearbeitet" every few seconds was noise.
        for part in range(101, 106):
            self.peers['200'].local_change(f'sync:up|{part}||0|{ROCK}')
        self.pump(4)
        self.peers['300'].local_change(f'sync:up|201||0|{ROCK}')
        self.pump(4)
        self.host_ticks()
        self.assertFalse([line for line in self.feed() if 'platziert' in line])
        logs = list(self.peers['100'].lua.eval('logs').values())
        self.assertIn('session:actions|platziert|5', logs)
        self.assertIn('session:actions|platziert|1', logs)

    def test_host_cannot_place_a_friends_object_so_it_is_removed_everywhere(self):
        gid = self.build('200')
        placed = [op for op in self.peers['100'].ops() if op.startswith('U|') and f'|{gid}|' in op][-1]
        seq = placed.split('|')[1]
        self.peers['100'].local_change(f'sync:desync|{seq}|.\\\\pc2coop\\\\sync.lua:448: invalid-placement')
        self.pump(4)
        self.assertTrue(any(op.startswith('D|') and f'|{gid}|' in op for op in self.peers['200'].ops()))
        self.assertTrue(any(op.startswith('D|') and f'|{gid}|' in op for op in self.peers['300'].ops()))
        self.assertTrue(any('Objekt von Alex entfernt' in line and 'Parkgrenze' in line for line in self.feed()), self.feed())
        self.assertIsNone(self.peers['100'].lua.eval('session.Desync()'))

    # S1 (docs/architecture/SYNC_GRUNDLAGE.md): a change a friend's game cannot apply is fetched
    # from the host again - no "nicht synchron", no reload of the whole park.
    def heal(self, sid, gid, why='.\\pc2coop\\sync.lua:448: invalid-placement'):
        self.peers[sid].local_change(f'sync:heal|9|{gid}|{why}')

    def test_a_change_a_friend_cannot_apply_is_fetched_from_the_host(self):
        gid = self.build('200')
        before = len(self.peers['300'].ops())
        self.heal('300', gid)
        self.assertIsNone(self.peers['300'].lua.eval('session.Desync()'))
        self.pump(4)
        answers = self.peers['300'].ops()[before:]
        self.assertEqual(len(answers), 1, answers)
        self.assertTrue(answers[0].startswith('U|') and f'|{gid}|' in answers[0] and '|AQ_Rock_04|1|2|3|' in answers[0], answers)
        self.assertFalse([line for line in self.feed() if 'nicht mehr synchron' in line])
        self.peers['300'].local_change(f'sync:healed|{gid}')
        self.assertIsNone(self.peers['300'].lua.eval(f'session._heal["{gid}"]'))
        self.assertEqual(self.peers['300'].lua.eval('session._health.healed'), 1)
        self.assertEqual(self.peers['100'].lua.eval('session._health.fixed'), 1)

    def test_a_deleted_object_is_fetched_as_a_delete(self):
        gid = self.build('200')
        self.peers['200'].local_change(f'sync:del|101|{gid}|1')
        self.pump(4)
        before = len(self.peers['300'].ops())
        self.heal('300', gid)
        self.pump(4)
        answers = self.peers['300'].ops()[before:]
        self.assertEqual([op.split('|')[0] for op in answers], ['D'], answers)
        self.assertIn(f'|{gid}|host|0', answers[0])

    def test_what_still_fails_is_asked_for_again_later_then_shows_as_not_in_sync(self):
        gid = self.build('200')
        sam = self.peers['300']
        self.heal('300', gid)
        self.pump(4)
        for _ in range(3):
            self.heal('300', gid)          # the host's state would not go in either
        self.assertIsNone(sam.lua.eval('session.Desync()'))
        self.heal('300', gid)
        self.assertIn('invalid-placement', sam.lua.eval('session.Desync()'))
        self.pump(4)
        self.assertTrue([line for line in self.feed() if 'Sam ist nicht mehr synchron' in line], self.feed())
        # Later it goes in after all (what was in the way is gone): in sync again.
        sam.local_change(f'sync:healed|{gid}')
        self.assertIsNone(sam.lua.eval('session.Desync()'))

    def test_asking_again_is_paced(self):
        gid = self.build('200')
        sam = self.peers['300']
        self.heal('300', gid)
        sam.lua.execute('session.Tick()')
        asked = [c for c in sam.commands() if c.startswith('send|100|fix|')]
        self.assertEqual(asked, [f'send|100|fix|{gid}'])
        self.heal('300', gid)              # second failure: asked again only after 10 s
        sam.lua.execute('for i = 1, 300 do session.Tick() end')
        self.assertFalse([c for c in sam.commands() if c.startswith('send|100|fix|')])
        sam.lua.execute('for i = 1, 330 do session.Tick() end')
        self.assertEqual([c for c in sam.commands() if c.startswith('send|100|fix|')], [f'send|100|fix|{gid}'])

    def test_the_host_answers_at_most_a_batch_and_only_well_formed_ids(self):
        gid = self.build('200')
        before = len(self.peers['300'].ops())
        ids = ','.join([gid] + ['../x', 'a b'] + [f'g{i}' for i in range(100)])
        self.peers['100'].event(f'msg|300|fix|{ids}')
        self.pump(4)
        answers = self.peers['300'].ops()[before:]
        self.assertEqual(len(answers), 48)
        self.assertTrue(answers[0].startswith('U|'))
        self.assertFalse([op for op in answers if '../x' in op or 'a b' in op])

    def test_a_change_the_host_cannot_apply_is_taken_back_for_everyone(self):
        gid = self.build('200')
        self.heal('100', gid)
        self.pump(4)
        self.assertTrue(any(op.startswith('D|') and f'|{gid}|' in op for op in self.peers['200'].ops()))
        self.assertTrue(any(op.startswith('D|') and f'|{gid}|' in op for op in self.peers['300'].ops()))
        self.assertIsNone(self.peers['100'].lua.eval('session.Desync()'))

    # S5: the host's log shows the friends' sync errors and how their last game start ended.
    def host_log(self, prefix='session:peer-diag|'):
        return [line for line in self.peers['100'].lua.eval('logs').values() if line.startswith(prefix)]

    def test_a_friends_sync_errors_reach_the_hosts_log_without_ids(self):
        gid = self.build('200')
        self.peers['300'].local_change('sync:apply-error|9|guest 76561190000000003 failed')
        self.heal('300', gid)
        self.peers['300'].lua.execute('for i = 1, 130 do session.Tick() end')
        self.pump(4)
        lines = self.host_log()
        self.assertTrue(any(line.startswith('session:peer-diag|Sam|sync:apply-error|9|guest <id> failed') for line in lines), lines)
        self.assertTrue(any('sync:heal|9|' + gid in line for line in lines), lines)
        self.assertFalse([line for line in lines if '76561190000000003' in line])

    def test_the_last_game_start_is_asked_for_when_steam_is_ready(self):
        peer = base.Peer('400', 'Kim')
        peer.tick()
        self.assertIn('lastrun', peer.commands())

    def test_how_a_friends_last_game_start_ended_reaches_the_host_once(self):
        sam = self.peers['300']
        sam.event('lastrun|12|abrupt|2.3.0|code=0xC0000005|in=game+0x1234|access=read@0x0')
        self.pump(4)
        sam.lua.execute('for i = 1, 70 do session.Tick() end')
        self.pump(4)
        lines = [line for line in self.host_log() if '|lastrun|' in line]
        self.assertEqual(len(lines), 1, self.host_log())
        self.assertIn('session:peer-diag|Sam|lastrun|12 abrupt 2.3.0 code=0xC0000005', lines[0])

    def test_sync_health_is_logged_every_minute_on_both_sides(self):
        gid = self.build('200')
        self.heal('300', gid)
        self.peers['300'].local_change('sync:overlap|commit|1')
        for sid in ('100', '300'):
            self.peers[sid].lua.execute('for i = 1, 3600 do session.Tick() end')
        self.pump(4)
        sam = [line for line in self.peers['300'].lua.eval('logs').values() if line.startswith('session:sync-health|')]
        self.assertTrue(sam and 'heal=1|' in sam[-1] and 'overlap=1|' in sam[-1] and 'open=1|' in sam[-1], sam)
        self.assertTrue(self.host_log('session:sync-health|'))
        self.peers['300'].lua.execute('for i = 1, 3000 do session.Tick() end')
        self.pump(4)
        self.assertTrue(any('|health|heal=1|' in line for line in self.host_log()), self.host_log())

    # S2: sums per cell find what differs, whatever its cause; fixed via the host's state.
    WORLD = '''
    world = {}
    function sync.CellSums()
        local c = {} for _, o in pairs(world) do c[o.cell] = (c[o.cell] or 0) + o.hash end
        for cell, n in pairs(c) do c[cell] = string.format("%d:%d", n, n % 7) end
        return c
    end
    function sync.CellList(cell) local l = {} for gid, o in pairs(world) do if o.cell == cell then l[gid] = string.format("%d:%d", o.hash, o.hash % 7) end end return l end
    function sync.Settled() return not busy end
    function sync.Expect(gid) expected = gid end
    function sync.StateOf(gid) if world[gid] then return {res = "AQ_Rock_04", p = {1, 2, 3}, q = {0, 0, 0, 1}, s = 1} end end
    '''

    def worlds(self, host, sam):
        for sid, objects in (('100', host), ('300', sam)):
            self.peers[sid].lua.execute(self.WORLD)
            for gid, (cell, h) in objects.items():
                self.peers[sid].lua.execute(f'world["{gid}"] = {{cell = "{cell}", hash = {h}}}')

    def sum_round(self):
        # 10 s apart, like the real rounds (30 s): the host lets 3 cell requests in per 15 s.
        self.peers['100'].lua.execute('session.SUM_EVERY = 7; for i = 1, 600 do session.Tick() end; session._SumNow()')
        self.pump(6)
        self.peers['300'].lua.execute('for i = 1, 31 do session.Tick() end')
        self.pump(4)

    def sam_logs(self, prefix):
        return [line for line in self.peers['300'].lua.eval('logs').values() if line.startswith(prefix)]

    def test_what_differs_twice_in_a_row_is_fetched_from_the_host(self):
        self.worlds({'g1': ('0_0', 5), 'g2': ('0_0', 7), 'g4': ('2_-1', 11)}, {'g1': ('0_0', 5), 'g3': ('1_0', 9), 'g4': ('2_-1', 11)})
        before = len(self.peers['300'].ops())
        self.sum_round()
        self.assertEqual(self.sam_logs('session:sum|')[-1], 'session:sum|1|cells=2|differ=2')
        self.assertEqual(self.sam_logs('session:sum-fix|'), [], 'once may be a change still on its way')
        self.sum_round()
        self.assertEqual(sorted(self.sam_logs('session:sum-fix|')), ['session:sum-fix|g2', 'session:sum-fix|g3'])
        answers = self.peers['300'].ops()[before:]
        self.assertTrue(any(op.startswith('U|') and '|g2|' in op for op in answers), answers)
        self.assertTrue(any(op.startswith('D|') and '|g3|host|0' in op for op in answers), answers)
        self.assertFalse([op for op in answers if '|g1|' in op or '|g4|' in op])

    def test_a_tree_the_save_moved_across_the_boundary_is_left_alone(self):
        # Test copy 2026-12-03: after a save and load P49 was outside the boundary and P234 inside.
        self.worlds({'P49': ('7_7', 5)}, {'P234': ('1_7', 9)})
        self.peers['100'].lua.execute('function sync.IsFenced(gid) return gid == "P234" end')
        self.peers['300'].lua.execute('function sync.IsFenced(gid) return gid == "P49" end')
        before = len(self.peers['300'].ops())
        for _ in range(4):
            self.sum_round()
        self.assertEqual(self.sam_logs('session:sum-fix|'), ['session:sum-fix|P234'])
        self.assertEqual(self.sam_logs('session:sum-outside|'), ['session:sum-outside|P234'])
        self.assertEqual(self.peers['300'].ops()[before:], [], 'nothing moved across the boundary')
        self.assertIsNone(self.peers['300'].lua.eval('session._heal["P234"]'))

    def test_equal_parks_send_no_lists(self):
        self.worlds({'g1': ('0_0', 5)}, {'g1': ('0_0', 5)})
        self.sum_round()
        self.assertEqual(self.sam_logs('session:sum|')[-1], 'session:sum|1|cells=1|differ=0')
        self.assertFalse([line for line in self.host_log('') if 'cells' in line and 'peer-diag' in line])

    def test_no_comparison_while_changes_are_on_their_way(self):
        self.worlds({'g1': ('0_0', 5)}, {'g1': ('0_0', 6)})
        self.peers['300'].lua.execute('busy = true')
        self.sum_round()
        self.sum_round()
        self.assertEqual(self.sam_logs('session:sum|')[-1], 'session:sum|2|busy')
        self.assertEqual(self.sam_logs('session:sum-fix|'), [])

    def test_an_object_that_will_not_match_is_left_alone_after_two_fixes(self):
        self.worlds({'g1': ('0_0', 5)}, {'g1': ('0_0', 6)})
        for _ in range(8):
            self.sum_round()
            self.peers['300'].local_change('sync:healed|g1')   # goes in, but reads differently
        self.assertEqual(len(self.sam_logs('session:sum-fix|g1')), 2)
        self.assertEqual(self.sam_logs('session:sum-ignored|'), ['session:sum-ignored|g1'])

    # S4: the host's live state as a picture every 2 s; players change what differs.
    STATE = '''
    picture = {paused = false, speed = 1, open = true, hour = 8, day = 1, guests = 40, rides = {}}
    session._State.Read = function() return picture end
    session._State.Rides = function() return picture.rides end
    applied = {}
    session._State.Apply = function(step) applied[#applied+1] = step[1] .. ":" .. tostring(step[2]); return true end
    '''

    def pictures(self, host_rides, sam_rides):
        for sid, rides in (('100', host_rides), ('300', sam_rides)):
            self.peers[sid].lua.execute(self.STATE)
            for key, (status, broken, condition) in rides.items():
                self.peers[sid].lua.execute(f'picture.rides["{key}"] = {{status = "{status}", broken = {str(broken).lower()}, '
                                            f'condition = {condition}, entity = 10, stations = {{10}}}}')

    def state_round(self):
        # Every game runs its frames: the player's own changes wait 240 of them.
        for sid in ('100', '300'):
            self.peers[sid].lua.execute('for i = 1, 120 do session.Tick() end')
        self.pump(4)

    def applied(self, sid='300'):
        out = list(self.peers[sid].lua.eval('applied').values())
        self.peers[sid].lua.execute('applied = {}')
        return out

    def test_a_breakdown_at_the_host_and_its_repair_reach_the_player(self):
        self.pictures({'F50_0_100': ('c', True, 60)}, {'F50_0_100': ('o', False, 100)})
        self.state_round()
        self.assertEqual(self.applied(), ['break:F50_0_100'])
        self.assertIn('session:state-fix|break|F50_0_100|ok', self.sam_logs('session:state-fix|'))
        self.peers['300'].lua.execute('picture.rides.F50_0_100.broken = true; picture.rides.F50_0_100.status = "c"')
        self.peers['100'].lua.execute('picture.rides.F50_0_100 = {status = "o", broken = false, condition = 100}')
        self.state_round()
        self.assertEqual(self.applied(), ['repair:F50_0_100'])

    def test_pause_and_park_opening_follow_the_host_but_not_against_the_players_own_click(self):
        self.pictures({}, {})
        self.peers['100'].lua.execute('picture.paused = true; picture.open = false')
        self.state_round()
        self.assertEqual(self.applied(), ['time:true', 'park:false'])
        # Sam paused himself just now: the host has not got it yet, the picture waits.
        self.peers['300'].lua.execute('session._LocalTime(false, 2)')
        self.state_round()
        self.assertEqual(self.applied(), ['park:false'])
        for _ in range(3):
            self.state_round()
        self.assertIn('time:true', self.applied())

    def test_a_ride_status_the_player_just_changed_is_not_turned_back(self):
        self.pictures({'F50_0_100': ('c', False, 100)}, {'F50_0_100': ('o', False, 100)})
        self.peers['300'].local_change('sync:cmd|!attractions.OpenAttraction(eF50_0_100)')
        self.state_round()
        self.assertEqual(self.applied(), [])
        for _ in range(3):
            self.state_round()
        self.assertIn('status:F50_0_100', self.applied())

    def test_a_player_behind_the_hosts_clock_catches_up_and_the_guest_cap_follows(self):
        self.pictures({}, {})
        self.peers['100'].lua.execute('picture.clock = {year = 1, month = 3, day = 2, prop = 0.30}; picture.guests = 1000')
        self.peers['300'].lua.execute('picture.clock = {year = 1, month = 3, day = 2, prop = 0.25}; '
                                      'speeds = {}; local apply = session._State.Apply; session._State.Apply = function(s) '
                                      'if s[1] == "time" then speeds[#speeds+1] = s[3] end return apply(s) end')
        self.state_round()
        self.assertEqual(self.sam_logs('session:clock|'), ['session:clock|catch-up|0.0500'])
        self.assertEqual(list(self.peers['300'].lua.eval('speeds').values()), [2], 'x2 while the host runs x1')
        self.assertTrue(any(line.startswith('session:state-fix|guests|1100|') for line in self.sam_logs('session:state-fix|')))
        self.peers['300'].lua.execute('picture.clock.prop = 0.2995; picture.speed = 2')
        self.state_round()
        self.assertEqual(self.sam_logs('session:clock|')[-1], 'session:clock|even|0.0005')

    SANDBOX = '''
    sandbox = {bEnabledLitter = true, nHungerMultiplier = 1}
    picture.sandbox = sandbox
    session._State.Sandbox = function() local c = {} for k, v in pairs(sandbox) do c[k] = v end return c end
    sandboxSets = {}
    session._State.SetSandbox = function(changes, quiet)
        for _, c in ipairs(changes) do
            sandbox[c[1]] = c[2]
            sandboxSets[#sandboxSets+1] = c[1] .. "=" .. tostring(c[2]) .. (quiet and " quiet" or "")
        end
        return true
    end
    '''

    def sandbox_sets(self, sid):
        out = list(self.peers[sid].lua.eval('sandboxSets').values())
        self.peers[sid].lua.execute('sandboxSets = {}')
        return out

    def test_sandbox_settings_follow_the_host_and_a_players_change_goes_to_the_host(self):
        # FEAT-258: the host's sandbox settings in the picture; a player's change in the pause
        # menu is not turned back but goes to the host, whose next picture brings it to all.
        self.pictures({}, {})
        for sid in ('100', '300'):
            self.peers[sid].lua.execute(self.SANDBOX)
        self.peers['100'].lua.execute('sandbox.bEnabledLitter = false')
        self.state_round()
        self.assertEqual(self.sandbox_sets('300'), ['bEnabledLitter=false quiet'])
        self.peers['300'].lua.execute('sandbox.nHungerMultiplier = 2')
        self.state_round()
        self.assertEqual(self.sandbox_sets('300'), [], 'the player\'s own change is not turned back')
        self.assertEqual(self.sandbox_sets('100'), ['nHungerMultiplier=2'])
        for _ in range(2):
            self.state_round()
        self.assertEqual(self.sandbox_sets('300') + self.sandbox_sets('100'), [])
        self.assertEqual(self.peers['100'].lua.eval('sandbox.nHungerMultiplier'), 2)

    def test_the_players_health_line_shows_the_hosts_clock_and_guests(self):
        self.pictures({}, {})
        self.peers['300'].lua.execute('picture.hour, picture.guests = 7, 12')
        self.state_round()
        line = self.peers['300'].lua.eval('session._HealthLine()')
        self.assertIn('|state=0|clock=8/7|guests=40/12|', line)

    # S2 for rides: a ride one game lacks is sent again to that player only, one only the
    # player has goes everywhere when the host has none there.
    def ride_pictures(self, host_keys, sam_keys):
        self.pictures({k: ('o', False, 100) for k in host_keys}, {k: ('o', False, 100) for k in sam_keys})
        self.peers['300'].lua.execute('function sync.Settled() return true end')
        self.peers['100'].lua.execute('resent = {}; require("pc2coop.rides").Resend = function(key) resent[#resent+1] = key; return key end')

    def test_a_ride_the_player_lacks_is_sent_to_that_player_only(self):
        self.ride_pictures(['F50_0_100', 'F90_0_100'], ['F50_0_100'])
        for _ in range(3):
            self.state_round()
        self.assertEqual(self.sam_logs('session:ride-fix|'), [], 'a blueprint may still be on its way')
        for _ in range(6):
            self.state_round()
        self.assertEqual(self.sam_logs('session:ride-fix|')[:1], ['session:ride-fix|F90_0_100|missing'])
        self.assertEqual(list(self.peers['100'].lua.eval('resent').values()), ['F90_0_100'])
        alex, sam = len(self.peers['200'].ops()), len(self.peers['300'].ops())
        self.peers['100'].local_change('sync:ride|-|F90_0_100|pc2coop-ride-100-1.blueprint')
        self.pump(4)
        self.assertTrue(any(op.endswith('|-|F90_0_100|pc2coop-ride-100-1.blueprint') for op in self.peers['300'].ops()[sam:]))
        self.assertEqual(self.peers['200'].ops()[alex:], [], 'Alex has it: a second copy would stand there')

    def test_a_ride_only_the_player_has_is_removed_everywhere(self):
        self.ride_pictures(['F50_0_100'], ['F50_0_100', 'F70_0_100'])
        self.peers['100'].lua.execute('for i = 1, 3600 do session.Tick() end')   # no ride from anyone for a minute
        for _ in range(8):
            self.state_round()
        fixes = self.sam_logs('session:ride-fix|')
        self.assertTrue(1 <= len(fixes) <= 2 and set(fixes) == {'session:ride-fix|F70_0_100|extra'}, fixes)
        for sid in ('200', '300'):
            self.assertTrue(any(op.endswith('|F70_0_100|-|-') for op in self.peers[sid].ops()), self.peers[sid].ops()[-3:])

    # S2 for staff: every 30 s the host lists its members.
    CREW = '''
    local Crew = require("pc2coop.crew")
    members, fired = {}, {}
    Crew.All = function() local o = {} for e in pairs(members) do o[#o+1] = e end table.sort(o) return o end
    Crew.Ref = function(e) return members[e].ref, members[e].raw end
    Crew.Find = function(ref, raw) for e, m in pairs(members) do if m.ref == ref or (raw and raw ~= "" and m.raw == raw) then return e end end end
    Crew.FireHere = function(e) members[e] = nil; fired[#fired+1] = e; return true end
    Crew.Position = function(e) return 1, 2, 3 end
    Crew.Pending = function() return 0 end
    function sync.Settled() return true end
    '''

    def crew_round(self):
        for sid in ('100', '300'):
            self.peers[sid].lua.execute('for i = 1, 1800 do session.Tick() end')
        self.pump(8)

    def test_staff_the_host_no_longer_has_goes_and_a_lost_hire_comes_again(self):
        for sid in ('100', '300'):
            self.peers[sid].lua.execute(self.CREW)
        self.peers['100'].lua.execute('members = {[1] = {ref = "w100-7", raw = "Max"}, [2] = {ref = "n:Old Bob", raw = "Old Bob"}, [3] = {ref = "n:Gus", raw = "Gus"}}; session._staffPrefab["w100-7"] = "Mechanic"')
        self.peers['300'].lua.execute('members = {[5] = {ref = "n:Old Bob", raw = "Old Bob"}, [6] = {ref = "n:Gus", raw = "Gus"}, [7] = {ref = "n:Own Ed", raw = "Own Ed"}}')
        self.crew_round()
        self.peers['100'].lua.execute('members[3] = nil')    # Gus quit at the host
        before = len(self.peers['300'].ops())
        self.crew_round()
        self.assertEqual(self.sam_logs('session:crew-fix|ask|'), ['session:crew-fix|ask|w100-7'])
        self.assertTrue(any(op.startswith('W|') and '|w100-7|Mechanic|1|2|3' in op for op in self.peers['300'].ops()[before:]))
        self.assertEqual(list(self.peers['300'].lua.eval('fired').values()), [], 'once may be a change on its way')
        self.crew_round()
        self.assertEqual(list(self.peers['300'].lua.eval('fired').values()), [6])
        self.assertIn(7, list(self.peers['300'].lua.eval('members').keys()), 'a member only this game ever had is left alone')

    def test_an_object_the_players_game_does_not_know_is_said_once_and_never_asked_for(self):
        self.peers['300'].local_change('sync:content-unknown|g5|Unknown_WorkshopRock')
        self.peers['300'].local_change('sync:content-unknown|g6|Unknown_WorkshopRock|again')
        self.pump(4)
        texts = [t for t in self.toasts('300') if 'Objekt, das dein Spiel nicht kennt' in t]
        self.assertEqual(len(texts), 1)
        self.assertEqual(self.peers['300'].lua.eval('session._sumFixed.g6'), 3, 'the sums do not fetch it again')
        self.assertTrue(any('content-unknown Unknown_WorkshopRock' in line for line in self.host_log()), self.host_log())

    def test_terrain_that_differs_two_minutes_in_a_row_is_reported(self):
        self.worlds({'g1': ('0_0', 5), 'g2': ('1_0', 7)}, {'g1': ('0_0', 5), 'g2': ('1_0', 7)})
        self.peers['100'].lua.execute('session._State.TerrainCell = function(cell) return cell == "1_0" and 640.0 or 100.0 end')
        self.peers['300'].lua.execute('session._State.TerrainCell = function(cell) return cell == "1_0" and 600.0 or 100.4 end')

        def round_():
            for sid in ('100', '300'):
                self.peers[sid].lua.execute('for i = 1, 3600 do session.Tick() end')
            self.pump(6)
            self.peers['300'].lua.execute('for i = 1, 10 do session.Tick() end')
        round_()
        self.assertEqual(self.sam_logs('session:terrain-differ|'), [], 'once may be an edit on its way')
        round_()
        self.assertEqual(self.sam_logs('session:terrain-differ|'), ['session:terrain-differ|1|1_0'])
        self.assertIn('|terrain=1', self.peers['300'].lua.eval('session._HealthLine()'))

    def test_a_coaster_being_built_reaches_the_others_live_without_feed_lines(self):
        before = len(self.feed())
        self.peers['200'].local_change('sync:ride|-|F5_0_5|pc2coop-ride-200-1.blueprint|0|live')
        self.pump(8)
        self.assertTrue(any(op.endswith('|-|F5_0_5|pc2coop-ride-200-1.blueprint|live') for op in self.peers['300'].ops()),
                        self.peers['300'].ops()[-3:])
        self.assertEqual(self.feed()[before:], [], 'every few seconds a new version: no news for the feed')

    # Shows (FEAT-254): running state and fingerprint in the picture, the show itself on request.
    SHOW = """
    local Show = session._Show
    shows, played, stopped, written = {}, {}, {}, {}
    function encode(show)
        local o = {"m:" .. show.mode .. ":" .. show.loop .. ":" .. (show.restrict and "1" or "0") .. ":" .. Show.Num(show.from, 4) .. ":" .. Show.Num(show.to, 4)}
        for _, t in ipairs(show.times) do o[#o+1] = "h:" .. Show.Num(t.prop, 4) .. ":" .. t.months end
        for _, t in ipairs(show.tracks) do
            o[#o+1] = "t:" .. Show.Num(t.delay) .. ":" .. t.colour .. ":" .. (t.disabled and "1" or "0")
            for _, e in ipairs(t.events) do
                o[#o+1] = "e:" .. e.gid .. ":" .. e.kind .. ":" .. Show.Num(e.delay) .. ":" .. (e.duration and Show.Num(e.duration) or "-") .. ":" .. (e.strobe and Show.Num(e.strobe) or "-")
            end
        end
        return o
    end
    local function find(part) for gid, s in pairs(shows) do if s.part == part then return gid, s end end end
    Show.Sequencers = function() local o = {} for gid, s in pairs(shows) do o[gid] = {entity = s.part, part = s.part} end return o end
    Show.Running = function(part) local _, s = find(part) if s then return s.running, s.at end end
    Show.Duration = function() return 60 end
    Show.Play = function(part, at) local gid, s = find(part) s.running, s.at = true, at; played[#played+1] = gid .. "@" .. string.format("%.1f", at) return true end
    Show.Stop = function(part) local gid, s = find(part) s.running = false; stopped[#stopped+1] = gid return true end
    Show.Items = function(part) local _, s = find(part) return s and s.items end
    Show.PartOf = function(gid) return shows[gid] and shows[gid].part end
    Show.GidOf = function(part) return (find(part)) end
    Show.Write = function(part, show) local gid, s = find(part) s.items = encode(show); written[#written+1] = gid return #show.tracks, 0 end
    session._ShowIdle = function() return true end
    session.SHOW_PRINT_AGE = 120
    function sync.Settled() return true end
    """
    HOST_ITEMS = '{"m:0:1:0:0.8334:0.3334", "t:0:100:0", "e:fw1:4:1:2:-"}'
    SAM_ITEMS = '{"m:0:0:0:0.8334:0.3334", "t:0:100:0", "e:fw1:4:1:2:-"}'

    def show_pictures(self, host, sam):
        """host/sam: {gid: (running, at, items)} for the host's and Sam's sequencers."""
        self.pictures({}, {})
        for sid, shows in (('100', host), ('300', sam)):
            peer = self.peers[sid]
            peer.lua.execute(self.SHOW)
            for i, (gid, (running, at, items)) in enumerate(sorted(shows.items())):
                peer.lua.execute(f'shows["{gid}"] = {{part = {10 + i}, running = {str(running).lower()}, at = {at}, items = {items}}}')

    def show_logs(self, sid, prefix):
        return [line for line in self.peers[sid].lua.eval('logs').values() if line.startswith(prefix)]

    def listed(self, sid, name):
        return list(self.peers[sid].lua.eval(name).values())

    def test_a_show_running_at_the_host_runs_at_the_player_from_the_same_point(self):
        self.show_pictures({'seq1': (True, 5.0, self.HOST_ITEMS)}, {'seq1': (False, 0, self.HOST_ITEMS)})
        self.state_round()
        self.assertEqual(self.listed('300', 'played'), ['seq1@5.2'], 'from the host\'s time, plus the way over')
        self.state_round()
        self.assertEqual(self.listed('300', 'played'), ['seq1@5.2'], 'running within two seconds: left as it is')
        # The host's show ended: stopped here only in the second picture without it.
        self.peers['100'].lua.execute('shows.seq1.running = false')
        self.state_round()
        self.assertEqual(self.listed('300', 'stopped'), [])
        self.state_round()
        self.assertEqual(self.listed('300', 'stopped'), ['seq1'])
        self.assertEqual(self.show_logs('300', 'session:show-fix|'), [], 'same show: nothing fetched')

    def test_a_show_that_differs_is_fetched_from_the_host_and_written_once(self):
        self.show_pictures({'seq1': (False, 0, self.HOST_ITEMS)}, {'seq1': (False, 0, self.SAM_ITEMS)})
        self.state_round()
        self.assertEqual(self.show_logs('300', 'session:show-fix|'), [], 'once may be a change on its way')
        for _ in range(3):
            self.state_round()
        self.assertEqual(self.show_logs('300', 'session:show-fix|'), ['session:show-fix|seq1'])
        self.assertTrue(self.show_logs('100', 'session:show-send|seq1|Sam|3'), self.show_logs('100', 'session:show-send|'))
        self.assertEqual(self.listed('300', 'written'), ['seq1'])
        self.assertEqual(self.peers['300'].lua.eval('shows.seq1.items[1]'), 'm:0:1:0:0.8334:0.3334')
        self.assertEqual(self.show_logs('300', 'session:show-written|'), ['session:show-written|seq1|1|0'])
        for _ in range(4):
            self.state_round()
        self.assertEqual(len(self.show_logs('300', 'session:show-fix|')), 1, 'the same now: not fetched again')
        self.assertEqual(self.show_logs('300', 'session:show-offer|'), [], 'written from the host: not offered back')
        self.assertIn('|shows=', self.peers['300'].lua.eval('session._HealthLine()'))

    def test_a_show_the_player_changes_goes_to_the_host(self):
        self.show_pictures({'seq1': (False, 0, self.HOST_ITEMS)}, {'seq1': (False, 0, self.HOST_ITEMS)})
        for _ in range(2):
            self.state_round()
        self.peers['300'].lua.execute(f'shows.seq1.items = {self.SAM_ITEMS}')   # Sam edits the show
        for _ in range(3):
            self.state_round()
        self.assertEqual(self.show_logs('300', 'session:show-offer|'), ['session:show-offer|seq1|3'])
        self.assertEqual(self.listed('100', 'written'), ['seq1'])
        self.assertEqual(self.show_logs('100', 'session:show-written|'), ['session:show-written|seq1|1|0|Sam'])
        self.assertEqual(self.peers['100'].lua.eval('shows.seq1.items[1]'), 'm:0:0:0:0.8334:0.3334')
        for _ in range(4):
            self.state_round()
        self.assertEqual(self.show_logs('300', 'session:show-fix|'), [], 'the host has the player\'s show now')

    def test_the_play_button_of_a_player_plays_the_show_at_the_host(self):
        self.show_pictures({'seq1': (False, 0, self.HOST_ITEMS)}, {'seq1': (False, 0, self.HOST_ITEMS)})
        self.state_round()
        self.peers['300'].lua.execute('shows.seq1.running = true; session._ShowPressed(10, true)')
        self.pump(4)
        self.assertEqual(self.listed('100', 'played'), ['seq1@0.0'])
        self.assertTrue(self.show_logs('100', 'session:show-played|seq1|1|Sam|ok'))
        self.state_round()
        self.assertEqual(self.listed('300', 'stopped'), [], 'the player\'s own press is not turned back')

    def test_a_show_that_does_not_match_its_fingerprint_is_refused(self):
        self.show_pictures({'seq1': (False, 0, self.HOST_ITEMS)}, {'seq1': (False, 0, self.SAM_ITEMS)})
        self.peers['300'].event('msg|100|show|seq1|1-2|1|1|m:0:1:0:0.8334:0.3334,t:0:100:0,e:fw1:4:1:2:-')
        self.peers['300'].tick()
        self.assertEqual(self.show_logs('300', 'session:show-refused|'), ['session:show-refused|seq1|print'])
        self.peers['300'].lua.execute('for i = 1, 10 do session.Tick() end')
        self.assertEqual(self.listed('300', 'written'), [])

    def test_park_numbers_and_notifications_come_from_the_host(self):
        self.host_ticks(40)
        park = self.peers['300'].lua.eval('session.View().park')
        self.assertEqual((park['guests'], park['cash'], park['unlimited']), (1234, 5000, False))
        note = '[Notification_RideBroken:Name=|Teacups 1|]'
        self.peers['100'].lua.eval('function(t) session._ParkNote(t) end')(note)
        self.peers['100'].lua.eval('function(t) session._ParkNote(t) end')(note)   # the same again: not repeated
        self.pump(4)
        self.assertEqual(self.toasts('200').count(note), 1)
        # Not every two seconds (owner's session 2026-11-25): build-state warnings each game
        # shows itself stay home, and another ride of the same kind waits 30 seconds.
        host = self.peers['100'].lua.eval('function(t) session._ParkNote(t) end')
        host('[Notification_ShopInaccessible:Name=|Preistheke 1|]')
        host('[Notification_RideNoPower:Name=|Teacups 2|]')
        host('[Notification_RideBroken:Name=|Carousel 1|]')
        self.pump(4)
        toasts = self.toasts('200')
        self.assertFalse([t for t in toasts if 'ShopInaccessible' in t or 'NoPower' in t], toasts)
        self.assertNotIn('[Notification_RideBroken:Name=|Carousel 1|]', toasts)

    def test_refusals_are_explained_to_the_player(self):
        peer = self.peers['300']
        peer.local_change('sync:rejected|g1|gesperrt')
        peer.local_change('sync:undo-blocked|undo')
        peer.local_change('sync:hold-lost')
        peer.lua.execute('for i = 1, 31 do session.Tick() end')   # g1 is not in this game: a notice card
        texts = ' / '.join(self.toasts('300'))
        self.assertIn('Zurückgenommen: Ein Mitspieler baut hier gerade.', texts)
        self.assertIn('eigenen letzten Schritt', texts)
        self.assertIn('Objekt geändert, das du gerade bearbeitet hast', texts)


if __name__ == '__main__':
    unittest.main()
