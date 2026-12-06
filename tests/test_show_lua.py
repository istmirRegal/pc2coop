"""show.lua (FEAT-254): shows of the game's sequencers (fireworks, light and effect shows) read
as checked text, written into another sequencer the way the game's editor builds one, played
and stopped. The fake sequence API answers like the test copy did (2026-12-06): a new show
object every call, duration and strobe only for some event types, groups inside tracks, a new
item id when an event's type is set, colour slots and fades for colour events (the fade of a
change-then-revert event cut to half its duration)."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

ROOT = Path(__file__).resolve().parents[1] / 'probe/PC2CoopProbe/Main/pc2coop'

FAKES = r"""
calls = {}
local function log(text) calls[#calls+1] = text end
parts = {}        -- part -> {entity, gid, controlled, mode}
sequencers = {}   -- part -> {settings = {...}, tracks = {{delay, colour, disabled, items = {...}}}}
running = {}      -- part -> {on, at}
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end
local Track = {}
Track.__index = Track
local function newTrack(data) return setmetatable({data = data}, Track) end
function Track:GetUIColour() return self.data.colour end
function Track:GetTrackDisabled() return self.data.disabled end
function Track:SetTrackDisabled(v) self.data.disabled = v end
function Track:GetSequenceItems() local ids = {} for i, item in ipairs(self.data.items) do ids[i] = item.id end return {tItemIDs = ids} end
function Track:GetItemIsGroup(index) return self.data.items[index + 1].group == true end
function Track:GetEventItemFromIndex(index) local item = self.data.items[index + 1] return item.part, item.id end
local function byId(self, id) for _, item in ipairs(self.data.items) do if item.id == id then return item end end error("no item " .. tostring(id)) end
function Track:GetEventTypeWithItemID(id) return byId(self, id).kind end
function Track:GetEventDelayWithItemID(id) return byId(self, id).delay end
local WITH_DURATION = {[0] = true, [3] = true, [4] = true, [7] = true, [10] = true}
function Track:GetEventDurationWithItemID(id) local item = byId(self, id) if not WITH_DURATION[item.kind] then error("This is not a valid Trigger Event") end return item.duration end
function Track:GetEventStrobeWithItemID(id) local item = byId(self, id) if item.kind ~= 3 then error("This is not a valid Trigger Event") end return item.strobe end
function Track:AddEventItem(delay, part, mode, colour)
    assert(type(colour) == "table", "colour")
    local id = -1      -- the game never gives an id twice (test copy: 0, type set -> 1, next event 2)
    for _, other in ipairs(self.data.items) do if other.id and other.id > id then id = other.id end end
    id = id + 1
    calls[#calls + 1] = "event " .. part
    self.data.items[#self.data.items + 1] = {id = id, part = part, kind = mode == 4 and 4 or 0, delay = delay, duration = 2.0, strobe = 1.0}
    return id
end
local COLOUR = {[5] = true, [6] = true, [7] = true}
function Track:SetEventTypeWithItemID(id, kind)
    local item, top = byId(self, id), -1
    for _, other in ipairs(self.data.items) do if other.id and other.id > top then top = other.id end end
    item.kind, item.id = kind, top + 1       -- the game gives the event a new id
    return item.id
end
function Track:SetEventDurationWithItemID(id, d) byId(self, id).duration = d end
local function colourItem(self, id) local item = byId(self, id) if not COLOUR[item.kind] then error("This is not a Flexicolour Trigger Event") end return item end
function Track:GetEventFlexiColoursWithItemID(id)
    local out = {}
    for tag, rgb in pairs(colourItem(self, id).colours or {}) do out[tag] = {{nUses = 1, vColour = {rgb}}} end
    return out
end
function Track:SetEventColourWithItemID(id, tag, slot, v) local item = colourItem(self, id) assert(item.colours, "not set up") assert(slot == 0) item.colours[tag] = v[1] end
function Track:GetEventFadeToColourWithItemID(id) return colourItem(self, id).fade end
function Track:GetEventFadeDurationWithItemID(id) return colourItem(self, id).fadeSeconds end
function Track:SetEventFadeToColour(id, v) colourItem(self, id).fade = v end
function Track:SetEventFadeDurationWithItemID(id, s)
    local item = colourItem(self, id)
    item.fadeSeconds = item.kind == 7 and math.min(s, item.duration / 2) or s
end
function Track:SetEventStrobeWithItemID(id, s) local item = byId(self, id) if item.kind ~= 3 then error("This is not a valid Trigger Event") end item.strobe = s end
function Track:SortItems() table.sort(self.data.items, function(a, b) return a.delay < b.delay end) end
local Root = {}
Root.__index = Root
function Root:CountItems() return #self.tracks end
function Root:GetSequenceItemFromIndex(i) local t = self.tracks[i + 1] return t.delay, newTrack(t) end
function Root:ClearItems() self.tracks = {} end
function Root:AddBlankSequenceItem(delay, colour, group, index)
    local t = {delay = delay, colour = colour, disabled = false, items = {}}
    table.insert(self.tracks, index + 1, t)
    return newTrack(t), index
end
function Root:SetSequenceItemWithItemID(id, track) self.tracks[id + 1] = track.data end
local Q = {}
function Q:GetAllSequences() local out = {} for part, p in pairs(parts) do out[#out+1] = p.entity end table.sort(out) return out end
function Q:GetSequenceData(entity) for part, p in pairs(parts) do if p.entity == entity then return {sSequenceType = sequencers[part] and "Sequencer" or "Coaster"} end end end
function Q:GetSequencerTriggerSequence(part)
    log("show " .. part)
    local s = sequencers[part]
    return s and setmetatable({part = part, tracks = copy(s.tracks)}, Root)
end
function Q:GetIsTriggerSequenceRunningAndCurrentTime(show) assert(getmetatable(show) == Root, "a show object") local r = running[show.part] return r and r.on or false, r and r.at or 0 end
function Q:GetDurationOfSequence(show) assert(getmetatable(show) == Root, "a show object") return 8.0 end
function Q:PlayTriggerSequence(show, at, b) log("play " .. show.part .. " " .. at .. " " .. tostring(b)); running[show.part] = {on = true, at = at} end
function Q:StopTriggerSequence(show) log("stop " .. show.part); running[show.part] = {on = false, at = 0} end
function Q:GetSequencerTriggerSettings(part) return copy(sequencers[part].settings) end
function Q:GetTriggerUIMode(part) return parts[part] and parts[part].mode end
function Q:GetPartTriggerControlled(part) return parts[part].controlled end
function Q:SetTriggerControlledMoveObject(edit, v) log("controlled " .. edit.part); parts[edit.part].controlled = v end
function Q:SetSequencerTriggerSequenceMoveObject(edit, show) log("set show " .. edit.part); sequencers[edit.part].tracks = copy(show.tracks) end
function Q:SetSequencerTriggerSettingsMoveObject(edit, s) log("set settings " .. edit.part); sequencers[edit.part].settings = copy(s) end
function Q:CreateEditOperationForSequencerDatastoreChange(h, part, kind) log("datastore " .. part .. " " .. kind) end
-- A colour event set up on a trigger-controlled target starts with all its slots (test copy).
function Q:SetupFlexiColourEvent(track, id, part)
    local item = byId(track, id)
    assert(COLOUR[item.kind])
    item.colours, item.fade, item.fadeSeconds = {}, false, 0
    if parts[part].controlled then for tag in pairs(parts[part].slots or {}) do item.colours[tag] = 7 end end
end
local FLEXI = {GetAssignedSlotForSemanticTag = function(self, part, tag) return parts[part].slots and parts[part].slots[tag] and 0 or nil end}
Q.SequencerDatastoreChange_TriggerSettings = 1
local H = {}
H.__index = H
function H:EditExistingPart(part, puppet, token) assert(parts[part], "no part " .. tostring(part)) log("edit " .. part) return {part = part} end
function H:EditExistingParts(list, token) local out = {} for i, part in ipairs(list) do assert(parts[part]); log("edit " .. part); out[i] = {part = part} end return out end
function H:StartEditingPart_Scenery(create) return {part = create.part} end
function H:StartEditingParts_Scenery(creates) local out = {} for i, c in ipairs(creates) do out[i] = {part = c.part} end return out end
function H:GetFullUndoChangeList() return "changes" end
local PL = {}
function PL:PlacementPartExists(part) return parts[part] ~= nil end
function PL:EntityIDToPlacementID(entity) for part, p in pairs(parts) do if p.entity == entity then return part end end end
function PL:PlacementIDToEntityID(part) return parts[part] and parts[part].entity end
api = {world = {GetWorldAPIs = function() return {sequence = Q, placement = PL, scenery_flexicolour = FLEXI,
    editors = {CreateUndoOperationsHierarchy = function() return setmetatable({}, H) end}} end},
    entity = {CreateRequestCompletionToken = function() return {} end, HaveRequestsCompleted = function() return true end},
    undo = {PreviewChangeList = function() return "w", "preview" end, IsOperationComplete = function() return true end,
        CommitPreview = function() log("commit"); return "w" end}}
package.preload["Components.UI.DataStore.DatastoreHelper"] = function() return {IntColourToRGBVector = function(n) return {n} end,
    RGBVectorToInt = function(v) return v[1] end} end
function gidOf(entity) for part, p in pairs(parts) do if p.entity == entity then return p.gid end end end
function entityOf(gid) for part, p in pairs(parts) do if p.gid == gid then return p.entity end end end
"""

HOST_SHOW = r"""
parts[10] = {entity = 110, gid = "seq1"}
parts[11] = {entity = 111, gid = "fx1", mode = 3, controlled = false}
parts[12] = {entity = 112, gid = "fw1", mode = 4, controlled = true}
parts[13] = {entity = 113, gid = nil, mode = 3}        -- a part without a shared id
parts[14] = {entity = 114, gid = "light1", mode = 9, controlled = false, slots = {Primary = true, Secondary = true}}
sequencers[10] = {settings = {nTriggerMode = 2, nLoopMode = 1, bRestrictActivationTimes = true,
    nStartRestrictedActivationTime = 0.75, nEndRestrictedActivationTime = 0.25,
    tShowTimes = {{nPropThroughDay = 0.5, nValidMonthFlags = 24}}},
    tracks = {
        {delay = 0, colour = 100, disabled = false, items = {
            {id = 0, part = 12, kind = 4, delay = 2.0, duration = 2.0},
            {id = 1, part = 11, kind = 0, delay = 0.5, duration = 3.0},
            {id = 2, group = true},
            {id = 3, part = 13, kind = 0, delay = 1.0, duration = 1.0}}},
        {delay = 1.5, colour = 200, disabled = false, items = {
            {id = 0, part = 11, kind = 3, delay = 4.0, duration = 2.5, strobe = 6.0}}},
        {delay = 0, colour = 300, disabled = false, items = {
            {id = 0, part = 14, kind = 7, delay = 1.0, duration = 6.0, fade = true, fadeSeconds = 2.5, colours = {Primary = 16711680, Secondary = 7}},
            {id = 1, part = 14, kind = 6, delay = 8.0, fade = false, fadeSeconds = 0, colours = {Primary = 7, Secondary = 7}}}}}}
"""

ITEMS = ['m:2:1:1:0.75:0.25', 'h:0.5:24', 't:0:100:0', 'e:fw1:4:2:2:-', 'e:fx1:0:0.5:3:-',
         't:1.5:200:0', 'e:fx1:3:4:2.5:6',
         't:0:300:0', 'e:light1:6:8:-:-:0:0:Primary=7;Secondary=7', 'e:light1:7:1:6:-:1:2.5:Primary=16711680;Secondary=7']


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class ShowTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKES)
        source = (ROOT / 'show.lua').read_text(encoding='utf8')
        self.lua.eval('function(s) package.preload["pc2coop.show"] = function() return assert(load(s, "show", "t", _G))() end end')(source)
        self.lua.execute('Show = require("pc2coop.show"); Show.Init(gidOf, entityOf)')
        self.lua.execute(HOST_SHOW)

    def items(self, part):
        items, skipped = self.lua.eval(f'Show.Items({part})')
        return (list(items.values()) if items else None), skipped

    def calls(self):
        out = list(self.lua.eval('calls').values())
        self.lua.execute('calls = {}')
        return out

    def test_a_show_is_read_as_sorted_items_without_groups_and_unshared_targets(self):
        items, skipped = self.items(10)
        self.assertEqual(items, ITEMS)
        self.assertEqual(skipped, 2, 'the group and the part without a shared id')
        self.assertEqual(self.lua.eval('Show.Sequencers().seq1.part'), 10)
        self.assertIsNone(self.lua.eval('Show.Sequencers().fx1'), 'only sequencers')

    def test_the_fingerprint_is_the_same_for_the_same_show_only(self):
        first = self.lua.eval('Show.Hash(Show.Items(10))')
        self.assertRegex(first, r'^\d+-\d+$')
        self.assertEqual(self.lua.eval('Show.Hash(Show.Items(10))'), first)
        self.lua.execute('sequencers[10].tracks[2].items[1].delay = 4.5')
        self.assertNotEqual(self.lua.eval('Show.Hash(Show.Items(10))'), first)

    def decode(self, items):
        table = self.lua.table_from(items)
        return self.lua.eval('function(t) local s, why = Show.Decode(t) return s, why end')(table)

    def test_items_from_the_network_are_checked(self):
        show, why = self.decode(ITEMS)
        self.assertIsNone(why)
        self.assertEqual((show.mode, show.loop, show.restrict, len(show.tracks), len(show.times)), (2, 1, True, 3, 1))
        self.assertEqual(show.tracks[2].events[1].strobe, 6)
        change = show.tracks[3].events[2]
        self.assertEqual((change.kind, change.fade, change.fadeSeconds, change.colours[1].tag, change.colours[1].rgb),
                         (7, True, 2.5, 'Primary', 16711680))
        bad = [
            (['t:0:100:0'], 'no-settings'),
            (['m:2:1:1:0.75:0.25', 'e:fx1:0:0.5:3:-'], 'bad-event'),             # event before any track
            (['m:9:1:1:0.75:0.25'], 'bad-settings'),
            (['m:2:1:1:1.5:0.25'], 'bad-settings'),                               # part of the day above 1
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:fx 1:0:0.5:3:-'], 'bad-event'),
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:fx1:11:0.5:3:-'], 'bad-event'),  # no such event type
            (['m:2:1:1:0.75:0.25', 't:99999:100:0'], 'bad-track'),
            (['m:2:1:1:0.75:0.25', 'x:1'], 'bad-item'),
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:fx1:0:' + '1' * 300 + ':3:-'], 'bad-item'),
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:fx1:0:0.5:3:-:1:2:Primary=1'], 'bad-colour'),   # colours on a non-colour event
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:l:5:0.5:3:-:1:2:Pri mary=1'], 'bad-colour'),
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:l:5:0.5:3:-:1:2:Primary=99999999'], 'bad-colour'),
            (['m:2:1:1:0.75:0.25', 't:0:100:0', 'e:l:5:0.5:3:-:2:2:-'], 'bad-colour'),
        ]
        for items, expected in bad:
            show, why = self.decode(items)
            self.assertIsNone(show, items)
            self.assertEqual(why, expected, items)
        too_many = ['m:0:0:0:0:0'] + ['t:0:1:0'] * 101
        self.assertEqual(self.decode(too_many)[1], 'bad-track')

    def write(self, part, items):
        show, why = self.decode(items)
        self.assertIsNone(why)
        run = self.lua.eval('function(part, show) local co = coroutine.create(function() return Show.Write(part, show) end) '
                            'local ok, a, b = coroutine.resume(co) return ok, a, b end')
        return run(part, show)

    def test_a_friends_show_is_built_like_the_editor_builds_one(self):
        # Another sequencer with an old show: after writing, it reads back as the same items.
        self.lua.execute('parts[20] = {entity = 120, gid = "seq2"}; '
                         'sequencers[20] = {settings = {nTriggerMode = 0, nLoopMode = 0, bRestrictActivationTimes = false, '
                         'nStartRestrictedActivationTime = 0, nEndRestrictedActivationTime = 0, tShowTimes = {}}, '
                         'tracks = {{delay = 9, colour = 5, disabled = false, items = {}}}}')
        self.calls()
        ok, written, skipped = self.write(20, ITEMS)
        self.assertTrue(ok, written)
        self.assertEqual((written, skipped), (5, 0))
        self.assertEqual(self.items(20), (ITEMS, 0), 'colours, fade and the fade after the duration come along')
        calls = self.calls()
        self.assertIn('controlled 11', calls, 'a target that was not trigger-controlled')
        self.assertLess(calls.index('controlled 14'), calls.index('event 14'), 'targets first, as the editor does')
        self.assertNotIn('controlled 12', calls, 'already trigger-controlled: left alone')
        self.assertLess(calls.index('controlled 11'), calls.index('set show 20'))
        self.assertIn('datastore 20 1', calls)
        self.assertEqual(calls.count('commit'), 3, 'targets, show, activation')

    def test_events_whose_target_is_missing_here_are_skipped(self):
        self.lua.execute('parts[20] = {entity = 120, gid = "seq2"}; sequencers[20] = {settings = {}, tracks = {}}')
        items = ['m:0:0:0:0:0', 't:0:100:0', 'e:fx1:0:0.5:3:-', 'e:gone:0:1:3:-']
        ok, written, skipped = self.write(20, items)
        self.assertTrue(ok, written)
        self.assertEqual((written, skipped), (1, 1))

    def test_nothing_is_edited_when_the_sequencer_is_gone(self):
        self.calls()
        ok, failure, _ = self.write(99, ITEMS)
        self.assertFalse(ok)
        self.assertIn('no-show', failure)
        self.assertFalse(any(c.startswith('edit') for c in self.calls()))

    def test_running_play_and_stop_use_the_show_object(self):
        self.assertEqual(self.lua.eval('Show.Running(10)'), (False, 0))
        self.assertTrue(self.lua.eval('Show.Play(10, 3.5)'))
        self.assertEqual(self.lua.eval('Show.Running(10)'), (True, 3.5))
        self.assertTrue(self.lua.eval('Show.Play(10, -2)'))
        self.assertEqual(self.lua.eval('Show.Running(10)'), (True, 0), 'never before the start')
        self.assertTrue(self.lua.eval('Show.Stop(10)'))
        self.assertEqual(self.lua.eval('Show.Running(10)')[0], False)
        self.assertEqual(self.lua.eval('Show.Duration(10)'), 8.0)
        self.assertIsNone(self.lua.eval('Show.Running(99)'), 'no sequencer: nothing is called')
        self.assertFalse(any(c == 'show 99' for c in self.calls()), 'a missing part never reaches the game')

    def test_the_windows_play_button_is_reported_once_per_press(self):
        self.lua.execute('''
            pressed, original = {}, 0
            package.loaded[Show.WRAPPED] = {PlayTriggerSequence = function(self, context, play) original = original + 1 return "done" end}
            assert(Show.Wrap(function(part, play) pressed[#pressed+1] = tostring(part) .. ":" .. tostring(play) end))
            assert(Show.Wrap(function() error("wrapped twice") end))
        ''')
        result = self.lua.eval('package.loaded[Show.WRAPPED].PlayTriggerSequence({partID = 10}, {}, true)')
        self.assertEqual(result, 'done')
        self.lua.eval('package.loaded[Show.WRAPPED].PlayTriggerSequence({partID = 10}, {}, false)')
        self.assertEqual(self.lua.eval('original'), 2)
        self.assertEqual(list(self.lua.eval('pressed').values()), ['10:true', '10:false'])
        self.lua.execute('package.loaded[Show.WRAPPED] = nil')
        self.assertFalse(self.lua.eval('Show.Wrap(function() end)'), 'window module not loaded yet')


if __name__ == '__main__':
    unittest.main()
