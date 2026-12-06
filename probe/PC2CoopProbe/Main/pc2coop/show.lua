-- Original MIT code. Shows of the game's sequencers (fireworks, light and effect shows,
-- FWK_Prop_Sequencer) for the sync (docs/architecture/SYNC_GRUNDLAGE.md section 11): a show and
-- its activation as text, written into another game's sequencer; its running state; play and
-- stop. session.lua sends, checks and applies.
-- Every game call here was tried in the test copy (2026-12-06) the way the game's own show
-- window (DisplaySequencerInfoPopUpGameface) and sequencer editor (GamefaceBaseAdvancedTrigger-
-- UIMode) make it: the show object comes from GetSequencerTriggerSequence(<part id>), a new one
-- every call. Given an entity id instead, GetIsTriggerSequenceRunningAndCurrentTime and
-- GetDurationOfSequence took the test copy down three times - nothing else is ever passed.
-- EditExistingPart with a part that is gone took it down too (own probe, 2026-12-06): every
-- part is checked right before it is edited.
-- Text (items, joined with "," in pieces):
--   m:<trigger mode 0-3>:<loop mode 0-3>:<restricted 0/1>:<from>:<to>   activation
--   h:<part of the day>:<month bits>                                     a show time
--   t:<delay>:<colour>:<disabled 0/1>                                    a track
--   e:<target gid>:<event type 0-10>:<delay>:<duration|->:<strobe|->     an event of that track
--     colour events (types 5-7) add :<fade 0/1|->:<fade seconds|->:<slot>=<rgb>;...|-
--     (the target's colour slots, e.g. Primary=16711680; test copy 2026-12-06, a floor light)
-- Events within a track are sorted, so the same show gives the same text on every PC. Groups
-- inside a track are not carried: the game's editor cannot make them in this version (its
-- AddGroup/_AddItem_Group do nothing, seen in the game's own scripts); one that exists anyway
-- counts as skipped.
local global = _G
local Show = {}

Show.MAX_SEQUENCERS = 200
Show.MAX_TRACKS = 100        -- the game's own limit (SequencerUIContext.c_nMaxTrackCount)
Show.MAX_EVENTS = 400
Show.MAX_TIMES = 24
Show.MAX_SECONDS = 3600      -- delays and durations within one show
Show.EVENT_TYPES = 10        -- TriggerEventMessageType_0..10 (PlayForDuration .. OpenWaitCloseDoor)
Show.COLOUR_TYPES = {[5] = true, [6] = true, [7] = true}   -- change, revert, change then revert
Show.MAX_SLOTS = 8
Show.WRAPPED = "components.ui.gameface.displaysequencerinfopopupgameface"

local toGid = function() return nil end
local fromGid = function() return nil end

function Show.Init(entityToGid, gidToEntity)
    toGid = entityToGid or toGid
    fromGid = gidToEntity or fromGid
end

local function apis() return global.api.world.GetWorldAPIs() end

function Show.ValidGid(gid)
    return global.type(gid) == "string" and #gid >= 1 and #gid <= 64 and global.string.match(gid, "^[%w_%.%-]+$") ~= nil
end

local function livePart(part)
    if global.type(part) ~= "number" then return nil end
    local ok, exists = global.pcall(function() return apis().placement:PlacementPartExists(part) end)
    if ok and exists == true then return part end
    return nil
end
Show.LivePart = livePart

-- The part id of a shared object here (nil when this game does not have it).
function Show.PartOf(gid)
    if not Show.ValidGid(gid) then return nil end
    local ok, part = global.pcall(function()
        local entity = fromGid(gid)
        return entity and apis().placement:EntityIDToPlacementID(entity)
    end)
    return ok and livePart(part) or nil
end

function Show.GidOf(part)
    if not livePart(part) then return nil end
    local ok, gid = global.pcall(function() return toGid(apis().placement:PlacementIDToEntityID(part)) end)
    if ok and Show.ValidGid(gid) then return gid end
    return nil
end

-- Every sequencer of this game: gid -> {entity, part}. GetAllSequences lists rides' shows too;
-- GetSequenceData tells them apart (the game's Shows tab, SequencesDatastoreContext).
function Show.Sequencers()
    local out, n = {}, 0
    local ok, list = global.pcall(function() return apis().sequence:GetAllSequences() end)
    if not ok or global.type(list) ~= "table" then return out end
    for _, entity in global.pairs(list) do
        if n >= Show.MAX_SEQUENCERS then break end
        if global.type(entity) == "number" then
            local okD, kind = global.pcall(function()
                local data = apis().sequence:GetSequenceData(entity)
                return global.type(data) == "table" and data.sSequenceType or nil
            end)
            if okD and kind == "Sequencer" then
                local okP, part = global.pcall(function() return apis().placement:EntityIDToPlacementID(entity) end)
                local okG, gid = global.pcall(toGid, entity)
                if okP and livePart(part) and okG and Show.ValidGid(gid) then
                    n = n + 1
                    out[gid] = {entity = entity, part = part}
                end
            end
        end
    end
    return out
end

local function showOf(part)
    if not livePart(part) then return nil end
    local ok, show = global.pcall(function() return apis().sequence:GetSequencerTriggerSequence(part) end)
    local kind = global.type(show)
    if ok and (kind == "userdata" or kind == "table") then return show end   -- the game: userdata; tests: tables
    return nil
end

-- running (true/false) and the show's time in seconds; nil when it cannot be read.
function Show.Running(part)
    local show = showOf(part)
    if not show then return nil end
    local ok, running, at = global.pcall(function() return apis().sequence:GetIsTriggerSequenceRunningAndCurrentTime(show) end)
    if not ok then return nil end
    return running == true, global.type(at) == "number" and at or 0
end

function Show.Duration(part)
    local show = showOf(part)
    if not show then return nil end
    local ok, seconds = global.pcall(function() return apis().sequence:GetDurationOfSequence(show) end)
    if ok and global.type(seconds) == "number" then return seconds end
    return nil
end

-- Plays from a point in the show (the window's play button plays from 0, the editor from any).
function Show.Play(part, at)
    local show = showOf(part)
    if not show then return false, "no-show" end
    return global.pcall(function() apis().sequence:PlayTriggerSequence(show, global.math.max(0, at or 0), true) end)
end

function Show.Stop(part)
    local show = showOf(part)
    if not show then return false, "no-show" end
    return global.pcall(function() apis().sequence:StopTriggerSequence(show) end)
end

-- Text ----------------------------------------------------------------------------------------

-- Times, colours and parts of the day are never below 0 (a reading of -0.0001 would make the
-- whole show fail its check on the other side).
local function num(value, places)
    local text = global.string.format("%." .. (places or 3) .. "f", global.math.max(0, global.tonumber(value) or 0))
    text = global.string.gsub(text, "0+$", "")
    text = global.string.gsub(text, "%.$", "")
    if text == "-0" or text == "" then text = "0" end
    return text
end
Show.Num = num

local function whole(value) return global.string.format("%.0f", global.tonumber(value) or 0) end

-- The tail of a colour event: fade on/off, fade seconds, the colour of each slot it sets.
local function colourTail(track, id, helper)
    local okF, fade, seconds = global.pcall(function() return track:GetEventFadeToColourWithItemID(id), track:GetEventFadeDurationWithItemID(id) end)
    local okC, slots = global.pcall(track.GetEventFlexiColoursWithItemID, track, id)
    local list = {}
    if okC and global.type(slots) == "table" then
        for tag, uses in global.pairs(slots) do
            local use = global.type(uses) == "table" and uses[1] or nil
            local okI, rgb = global.pcall(helper.RGBVectorToInt, global.type(use) == "table" and use.vColour or nil)
            if global.type(tag) == "string" and #tag <= 32 and global.string.match(tag, "^[%w_]+$") and okI and global.type(rgb) == "number"
                and #list < Show.MAX_SLOTS then
                list[#list+1] = tag .. "=" .. whole(rgb)
            end
        end
    end
    global.table.sort(list)
    return ":" .. (okF and (fade == true and "1" or "0") or "-") .. ":" .. (okF and global.type(seconds) == "number" and num(seconds) or "-")
        .. ":" .. (#list > 0 and global.table.concat(list, ";") or "-")
end

-- The show and activation of a sequencer part as items; nil, failure when it cannot be read.
-- Second value: events not carried (groups, targets without a shared id).
function Show.Items(part)
    local show = showOf(part)
    if not show then return nil, "no-show" end
    local seq = apis().sequence
    local ok, items, skipped = global.pcall(function()
        local helper = global.require("Components.UI.DataStore.DatastoreHelper")
        local out, skip, events = {}, 0, 0
        local t = seq:GetSequencerTriggerSettings(part)
        if global.type(t) ~= "table" then global.error("no-settings") end
        out[1] = "m:" .. whole(t.nTriggerMode) .. ":" .. whole(t.nLoopMode) .. ":" .. (t.bRestrictActivationTimes == true and "1" or "0")
            .. ":" .. num(t.nStartRestrictedActivationTime, 4) .. ":" .. num(t.nEndRestrictedActivationTime, 4)
        for i, time in global.ipairs(global.type(t.tShowTimes) == "table" and t.tShowTimes or {}) do
            if i > Show.MAX_TIMES then break end
            out[#out+1] = "h:" .. num(time.nPropThroughDay, 4) .. ":" .. whole(time.nValidMonthFlags)
        end
        for i = 0, global.math.min(show:CountItems(), Show.MAX_TRACKS) - 1 do
            local delay, track = show:GetSequenceItemFromIndex(i)
            out[#out+1] = "t:" .. num(delay) .. ":" .. whole(track:GetUIColour()) .. ":" .. (track:GetTrackDisabled() == true and "1" or "0")
            local list = {}
            local content = track:GetSequenceItems(true)
            for k, id in global.ipairs(global.type(content) == "table" and content.tItemIDs or {}) do
                local index = k - 1
                local gid = nil
                if track:GetItemIsGroup(index) ~= true and events < Show.MAX_EVENTS then gid = Show.GidOf(track:GetEventItemFromIndex(index)) end
                if not gid then
                    skip = skip + 1
                else
                    events = events + 1
                    -- Duration and strobe exist for some event types only (others raise an error).
                    local okD, duration = global.pcall(track.GetEventDurationWithItemID, track, id)
                    local okS, strobe = global.pcall(track.GetEventStrobeWithItemID, track, id)
                    local kind = track:GetEventTypeWithItemID(id)
                    list[#list+1] = "e:" .. gid .. ":" .. whole(kind) .. ":" .. num(track:GetEventDelayWithItemID(id))
                        .. ":" .. (okD and global.type(duration) == "number" and num(duration) or "-")
                        .. ":" .. (okS and global.type(strobe) == "number" and num(strobe) or "-")
                        .. (Show.COLOUR_TYPES[kind] and colourTail(track, id, helper) or "")
                end
            end
            global.table.sort(list)
            for _, item in global.ipairs(list) do out[#out+1] = item end
        end
        return out, skip
    end)
    if not ok then return nil, items end
    return items, skipped
end

-- Fingerprint of the items: two sums below 2^24 (exact in the game's floats, as sync.lua's).
local M1, M2 = 524287, 524269
local function wrap(v, m)
    v = v - global.math.floor(v / m) * m
    if v < 0 then v = v + m elseif v >= m then v = v - m end
    return v
end

function Show.Hash(items)
    local a, b = 7, 11
    local text = global.table.concat(items or {}, ",")
    for i = 1, #text do
        local c = global.string.byte(text, i)
        a = wrap(a * 31 + c, M1)
        b = wrap(b * 29 + c, M2)
    end
    return global.string.format("%.0f-%.0f", a, b)
end

local function count(text, top)
    local n = global.tonumber(text)
    if not n or n ~= n or n < 0 or n > top or n % 1 ~= 0 then return nil end
    return n
end

local function seconds(text)
    if not text or not global.string.match(text, "^%d+%.?%d*$") then return nil end
    local n = global.tonumber(text)
    if not n or n ~= n or n < 0 or n > Show.MAX_SECONDS then return nil end
    return n
end

local function fraction(text)
    local n = seconds(text)
    if not n or n > 1 then return nil end
    return n
end

-- Items from the network, checked; a show table or nil, why.
function Show.Decode(items)
    if global.type(items) ~= "table" then return nil, "no-items" end
    local show = {tracks = {}, times = {}}
    local track, events = nil, 0
    for _, item in global.ipairs(items) do
        if global.type(item) ~= "string" or #item > 200 then return nil, "bad-item" end
        local kind = global.string.sub(item, 1, 2)
        if kind == "m:" then
            local mode, loop, restrict, from, to = global.string.match(item, "^m:(%d+):(%d+):([01]):([%d%.]+):([%d%.]+)$")
            mode, loop, from, to = count(mode, 3), count(loop, 3), fraction(from), fraction(to)
            if not (mode and loop and from and to) or show.mode then return nil, "bad-settings" end
            show.mode, show.loop, show.restrict, show.from, show.to = mode, loop, restrict == "1", from, to
        elseif kind == "h:" then
            local prop, months = global.string.match(item, "^h:([%d%.]+):(%d+)$")
            prop, months = fraction(prop), count(months, 65535)
            if not (prop and months) or #show.times >= Show.MAX_TIMES then return nil, "bad-time" end
            show.times[#show.times+1] = {prop = prop, months = months}
        elseif kind == "t:" then
            local delay, colour, disabled = global.string.match(item, "^t:([%d%.]+):(%d+):([01])$")
            delay, colour = seconds(delay), count(colour, 16777215)
            if not (delay and colour) or #show.tracks >= Show.MAX_TRACKS then return nil, "bad-track" end
            track = {delay = delay, colour = colour, disabled = disabled == "1", events = {}}
            show.tracks[#show.tracks+1] = track
        elseif kind == "e:" then
            local gid, eventType, delay, duration, strobe, tail = global.string.match(item,
                "^e:([%w_%.%-]+):(%d+):([%d%.]+):([%d%.%-]+):([%d%.%-]+)(.*)$")
            eventType, delay = count(eventType, Show.EVENT_TYPES), seconds(delay)
            local d, s = duration ~= "-" and seconds(duration) or nil, strobe ~= "-" and seconds(strobe) or nil
            if not (track and Show.ValidGid(gid) and eventType and delay) or (duration ~= "-" and not d) or (strobe ~= "-" and not s)
                or events >= Show.MAX_EVENTS then
                return nil, "bad-event"
            end
            local event = {gid = gid, kind = eventType, delay = delay, duration = d, strobe = s}
            if tail ~= "" then
                local fade, fadeSeconds, slots = global.string.match(tail, "^:([01%-]):([%d%.%-]+):([%w_=;%-]+)$")
                local f = fadeSeconds ~= "-" and seconds(fadeSeconds) or nil
                if not fade or not Show.COLOUR_TYPES[eventType] or (fadeSeconds ~= "-" and not f) then return nil, "bad-colour" end
                event.fade, event.fadeSeconds, event.colours = fade ~= "-" and fade == "1" or nil, f, {}
                if slots ~= "-" then
                    for entry in global.string.gmatch(slots, "[^;]+") do
                        local tag, rgb = global.string.match(entry, "^([%w_]+)=(%d+)$")
                        rgb = count(rgb, 16777215)
                        if not tag or #tag > 32 or not rgb or #event.colours >= Show.MAX_SLOTS then return nil, "bad-colour" end
                        event.colours[#event.colours+1] = {tag = tag, rgb = rgb}
                    end
                end
            end
            events = events + 1
            track.events[#track.events+1] = event
        else
            return nil, "bad-item"
        end
    end
    if not show.mode then return nil, "no-settings" end
    return show
end

-- Writing --------------------------------------------------------------------------------------

-- Yields until predicate() is true; errors after limit frames (inside a coroutine only).
function Show.Wait(predicate, label, limit)
    for _ = 1, limit or 1800 do
        if predicate() then return end
        global.coroutine.yield()
    end
    global.error("timeout-" .. label)
end

local function commit(h)
    local undo = global.api.undo
    local waitToken, preview = undo.PreviewChangeList(h:GetFullUndoChangeList())
    Show.Wait(function() return undo.IsOperationComplete(waitToken) end, "show-preview")
    waitToken = undo.CommitPreview(preview)
    Show.Wait(function() return undo.IsOperationComplete(waitToken) end, "show-commit")
end

-- One edit of the sequencer part (PushSequenceToScenerySequencer, _UpdateTriggerSettings).
local function editPart(part, change)
    if not livePart(part) then global.error("no-sequencer") end
    local w, entity = apis(), global.api.entity
    local h = w.editors:CreateUndoOperationsHierarchy()
    local token = entity.CreateRequestCompletionToken()
    local create = h:EditExistingPart(part, nil, token)
    Show.Wait(function() return entity.HaveRequestsCompleted(token) end, "show-edit")
    if not livePart(part) then global.error("no-sequencer") end
    change(h:StartEditingPart_Scenery(create), h)
    commit(h)
end

-- Targets of a show are trigger-controlled (the editor marks them when parts are added,
-- _AddSelectedParts_Callback); without it they run by themselves.
local function markTargets(targets)
    local seq, entity = apis().sequence, global.api.entity
    local list = {}
    for part in global.pairs(targets) do
        local ok, controlled = global.pcall(function() return seq:GetPartTriggerControlled(part) end)
        if livePart(part) and not (ok and controlled == true) then list[#list+1] = part end
    end
    if #list == 0 then return end
    global.table.sort(list)
    local h = apis().editors:CreateUndoOperationsHierarchy()
    local token = entity.CreateRequestCompletionToken()
    local creates = h:EditExistingParts(list, token)
    Show.Wait(function() return entity.HaveRequestsCompleted(token) end, "show-targets")
    for _, part in global.ipairs(list) do if not livePart(part) then global.error("target-gone") end end
    for _, edit in global.ipairs(h:StartEditingParts_Scenery(creates) or {}) do seq:SetTriggerControlledMoveObject(edit, true) end
    commit(h)
end

-- Writes a show (from Show.Decode) into this game's sequencer part, the way the game's editor
-- builds one (AddBlankSequenceItem, AddEventItem, SetSequenceItemWithItemID) and its window
-- writes the activation. Inside a coroutine. Returns events written, events skipped (target
-- missing here); errors on failure. Setting an event's type gives it a new id (test copy
-- 2026-12-06: 0 -> 1); everything after uses that one. Colour events are set up as the editor
-- does (SetupFlexiColourEvent, then the colour of each slot and the fade). Targets are marked
-- trigger-controlled first, as the editor does before it adds events: a colour event set up on
-- a controlled target starts with all its slots (test copy 2026-12-06), on another with none.
function Show.Write(part, show)
    local seq = apis().sequence
    local colours = global.require("Components.UI.DataStore.DatastoreHelper")
    if not showOf(part) then global.error("no-show") end
    local targets, written, skipped = {}, 0, 0
    for _, t in global.ipairs(show.tracks) do
        for _, e in global.ipairs(t.events) do
            local target = Show.PartOf(e.gid)
            if target then targets[target] = true end
        end
    end
    markTargets(targets)
    local root = showOf(part)
    if not root then global.error("no-show") end
    root:ClearItems()
    for i, t in global.ipairs(show.tracks) do
        local track, id = root:AddBlankSequenceItem(t.delay, t.colour, false, i - 1)
        if track == nil or id == nil then global.error("no-track") end
        if t.disabled then global.pcall(track.SetTrackDisabled, track, true) end
        for _, e in global.ipairs(t.events) do
            local target = Show.PartOf(e.gid)
            local okM, mode = false, nil
            if target then okM, mode = global.pcall(function() return seq:GetTriggerUIMode(target) end) end
            local item = nil
            if okM and global.type(mode) == "number" then item = track:AddEventItem(e.delay, target, mode, colours.IntColourToRGBVector(t.colour)) end
            if item == nil then
                skipped = skipped + 1
            else
                local okT, newItem = global.pcall(track.SetEventTypeWithItemID, track, item, e.kind)
                if okT and global.type(newItem) == "number" then item = newItem end
                -- Duration before the fade: the game cuts a change-then-revert fade to half the
                -- duration it has at that moment (test copy 2026-12-06).
                if Show.COLOUR_TYPES[e.kind] then global.pcall(function() seq:SetupFlexiColourEvent(track, item, target) end) end
                if e.duration then global.pcall(track.SetEventDurationWithItemID, track, item, e.duration) end
                if e.strobe then global.pcall(track.SetEventStrobeWithItemID, track, item, e.strobe) end
                if Show.COLOUR_TYPES[e.kind] then
                    for _, c in global.ipairs(e.colours or {}) do
                        global.pcall(function()
                            local slot = apis().scenery_flexicolour:GetAssignedSlotForSemanticTag(target, c.tag)
                            if slot ~= nil then track:SetEventColourWithItemID(item, c.tag, slot, colours.IntColourToRGBVector(c.rgb)) end
                        end)
                    end
                    if e.fade ~= nil then global.pcall(track.SetEventFadeToColour, track, item, e.fade) end
                    if e.fadeSeconds then global.pcall(track.SetEventFadeDurationWithItemID, track, item, e.fadeSeconds) end
                end
                written = written + 1
            end
        end
        track:SortItems()
        root:SetSequenceItemWithItemID(id, track)
    end
    editPart(part, function(edit) seq:SetSequencerTriggerSequenceMoveObject(edit, root) end)
    local settings = seq:GetSequencerTriggerSettings(part)
    if global.type(settings) == "table" then
        settings.nTriggerMode, settings.nLoopMode = show.mode, show.loop
        settings.bRestrictActivationTimes = show.restrict
        settings.nStartRestrictedActivationTime, settings.nEndRestrictedActivationTime = show.from, show.to
        local times = {}
        for i, time in global.ipairs(show.times) do times[i] = {nPropThroughDay = time.prop, nValidMonthFlags = time.months} end
        settings.tShowTimes = times
        editPart(part, function(edit, h)
            seq:SetSequencerTriggerSettingsMoveObject(edit, settings)
            seq:CreateEditOperationForSequencerDatastoreChange(h, part, seq.SequencerDatastoreChange_TriggerSettings)
        end)
    end
    return written, skipped
end

-- The show window's play button (DisplaySequencerInfoPopUpGameface.PlayTriggerSequence): the
-- window takes the function from its module when it opens (test copy 2026-12-06), so the
-- wrapper is put on the module and checked again now and then. pressed(part, play) is called
-- after the game's own function.
local wrappers = global.setmetatable({}, {__mode = "k"})
function Show.Wrap(pressed)
    local module = global.package and global.package.loaded and global.package.loaded[Show.WRAPPED]
    if global.type(module) ~= "table" or global.type(module.PlayTriggerSequence) ~= "function" then return false end
    if wrappers[module] and module.PlayTriggerSequence == wrappers[module] then return true end
    local original = module.PlayTriggerSequence
    local wrapper = function(self, context, play, ...)
        local results = global.table.pack(original(self, context, play, ...))
        global.pcall(pressed, global.type(self) == "table" and self.partID or nil, play == true)
        return global.table.unpack(results, 1, results.n)
    end
    module.PlayTriggerSequence, wrappers[module] = wrapper, wrapper
    return true
end

return Show
