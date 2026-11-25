-- Original MIT code. Bridge between the session and the PC2 Co-op layer that runs inside
-- the game's Gameface HUD (js/pc2coop/CoopLayer.js): publishes the state as JSON in the
-- DataStore context "pc2coop" and executes the layer's requests.
local global = _G
local Ui = {}

local emit = function() end
local session, sync, menu
local context
local lastState
local lastAvatars = nil
local lastRequest
local open = false
local canHost = true
local frontendMenu = nil  -- the main menu's sandbox HUD (park list, new parks); nil in a park
local parkList = {}       -- host: saved parks to choose from
local chosen = nil        -- host: {kind, id, biome, creative} picked in the lobby
local BIOME_NAMES = {Temperate = "Gemäßigt", Mediterranean = "Mediterran", Taiga = "Taiga", Tropical = "Tropisch"}
local frames = 0

local function quote(text)
    text = global.string.gsub(global.tostring(text), '[%c"\\]', function(c)
        if c == '"' then return '\\"' end
        if c == "\\" then return "\\\\" end
        return global.string.format("\\u%04x", global.string.byte(c))
    end)
    return '"' .. text .. '"'
end

local function json(value)
    local kind = global.type(value)
    if kind == "nil" then return "null" end
    if kind == "boolean" then return value and "true" or "false" end
    if kind == "number" then
        if value ~= value or value == global.math.huge or value == -global.math.huge then return "0" end
        -- Whole numbers exactly (DLC bit masks), the rest short.
        if value == global.math.floor(value) and global.math.abs(value) < 9007199254740992 then return global.string.format("%d", value) end
        return global.string.format("%.6g", value)
    end
    if kind == "string" then return quote(value) end
    if kind == "table" then
        if #value > 0 or global.next(value) == nil then
            local parts = {}
            for i = 1, #value do parts[i] = json(value[i]) end
            return "[" .. global.table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, v in global.pairs(value) do parts[#parts+1] = quote(k) .. ":" .. json(v) end
        global.table.sort(parts)
        return "{" .. global.table.concat(parts, ",") .. "}"
    end
    return "null"
end
Ui._json = json

local function ensureContext()
    if context then return context end
    local ui2 = global.api.ui2
    local ok, existing = global.pcall(ui2.GetDataStoreContext, "pc2coop")
    if ok and existing then
        context = existing
    else
        context = ui2.CreateDataStoreContext({state = "{}", avatars = "{}"}, "pc2coop")
    end
    return context
end

function Ui.Init(logger, sessionModule, syncModule, menuModule)
    emit, session, sync, menu = logger, sessionModule, syncModule, menuModule
end

-- Defined before Ui.SetOpen: a local is only visible to code after its declaration.
local function choosing()
    local view = session.View()
    return frontendMenu ~= nil and view.role == "host" and view.stage == "lobby"
end

-- One instance of the park list for listing and loading: the main menu's require loads a
-- module anew on every call, and the save tokens of the listing live in the module (1.13.0
-- said "unknown park" for every saved park).
local parksModule
local function parks()
    parksModule = parksModule or global.require("pc2coop.parks")
    return parksModule
end

local function refreshParks()
    parkList = choosing() and parks().List(frontendMenu.parkLoadSaveManager) or {}
end

local closedAt = -1000
local chatKeys = 0         -- Enter presses (DLL): the UI opens the chat input on a new one
local editId, editSeq, editFromPark = nil, 0, false

function Ui.SetOpen(value)
    if value == true and not open and choosing() then global.pcall(refreshParks) end
    if open and value ~= true then closedAt = frames end
    if open ~= (value == true) then emit("ui:open|" .. global.tostring(value == true) .. "|" .. frames) end
    open = value == true
    if not open then editId, editFromPark = nil, false end
    -- Visitor mode leaves the mouse free while the window is open (visitor.lua mouseLook).
    global.pcall(function() global.require("pc2coop.shared").windowOpen = open end)
    if open and session.Available() then session.RefreshFriends() end
    lastState = nil
end

function Ui.Toggle() Ui.SetOpen(not open) end

-- The language module (ADR-022); nil if it cannot be loaded (the layer then stays German).
local function langModule()
    local ok, Lang = global.pcall(global.require, "pc2coop.lang")
    return ok and global.type(Lang) == "table" and Lang or nil
end

-- "Für dich": chat and player events bottom left (TP-32). Kept for this game start in the
-- shared table (a park load starts the modules anew); on unless switched off.
local chatLinesOff = false
local function chatLinesShown()
    local ok, shared = global.pcall(global.require, "pc2coop.shared")
    if ok and global.type(shared) == "table" then return shared.chatLinesOff ~= true end
    return not chatLinesOff
end

function Ui.ChatKey() chatKeys = chatKeys + 1; lastState = nil end

-- Hosting: a lobby in the main menu, or the loaded park.
function Ui.SetCanHost(value) canHost = value == true end

function Ui.SetFrontend(value) frontendMenu = value end

-- The newest lines of the session log, oldest first.
local function recentLog(feed)
    local out = {}
    feed = feed or {}
    for i = global.math.max(1, #feed - 11), #feed do out[#out+1] = feed[i] end
    return out
end

local function statsList(stats)
    local out = {}
    for name, v in global.pairs(stats or {}) do
        out[#out+1] = {name = name, created = v.created or 0, edited = v.edited or 0, deleted = v.deleted or 0}
    end
    global.table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Visitor mode: walking, riding along, the park's rides with stats and ratings.
local panelTab = "team"     -- tab of the multiplayer window in a park: team|visit|plan|history|session
local TABS = {team = true, visit = true, plan = true, history = true, session = true}

local planAt = nil          -- {x, y, z}: the spot a context action picked for the next board entry
local planKind, planSeq = "comment", 0
local fromMark = false     -- the entry was started from the mark's menu with the window closed
local pointedSeen = nil
local MARK_KINDS = {comment = true, proposal = true, area = true, task = true, meet = true, note = true, ping = true}
local function markHiddenList()
    local out = {}
    global.pcall(function()
        for kind in global.pairs(global.require("pc2coop.shared").markHidden or {}) do out[#out + 1] = kind end
    end)
    global.table.sort(out)
    return out
end
-- What the mouse points at in the park (pc2coopqa.lua): {title, sub}, or false.
local function pointedNow()
    local ok, p = global.pcall(function() return global.require("pc2coop.shared").pointed end)
    return ok and p or false
end

-- Where a new marker goes: the spot of a context action, the own fresh ping, else the view's middle.
local function anchor()
    if planAt then return planAt[1], planAt[2], planAt[3] end
    for _, ping in global.ipairs(session.Pings and session.Pings() or {}) do
        if ping.sid == session.View().me and ping.age < 0.9 then return ping.x, ping.y, ping.z end
    end
    local ok, x, y, z = global.pcall(function()
        local p = global.require("pc2coop.world").FocusPoint()
        return p:GetX(), p:GetY(), p:GetZ()
    end)
    if ok and x then return x, y, z end
end

-- The context menu (own fresh ping): the nearest ride and who edits close by, worked out once.
local contextCache = nil
local function contextState()
    local c = session.Context and session.Context()
    if not c then contextCache = nil; return false end
    if contextCache and contextCache.frame == c.frame then return contextCache.state end
    local state = {x = c.x, z = c.z, ride = false, editors = {}, item = false}
    global.pcall(function()
        local list = global.require("pc2coop.visitor").Rides(global.require("pc2coop.sync").RideKey, false, {c.x, c.z})
        local near = list[1]
        if near and near.dist and near.dist <= 30 then state.ride = {key = near.key, name = near.name} end
    end)
    local view = session.View()
    -- A board entry right at the mark (P5, 2.4.0): the menu offers to tick, change or delete it.
    local okShared, shared = global.pcall(global.require, "pc2coop.shared")
    local hidden = okShared and shared.markHidden or {}
    local bestD
    for _, item in global.ipairs(view.board or {}) do
        if item.x and item.z and not hidden[item.kind] then
            local dx, dz = item.x - c.x, item.z - c.z
            local reach = global.math.max(8, item.radius or 0)
            local d = dx * dx + dz * dz
            if d <= reach * reach and (not bestD or d < bestD) then
                bestD = d
                state.item = {id = item.id, title = item.title, kind = item.kind, done = item.done == true}
            end
        end
    end
    for _, p in global.ipairs(view.players or {}) do
        if p.sid ~= view.me and p.hold and p.fx and p.fz then
            local dx, dz = p.fx - c.x, p.fz - c.z
            if dx * dx + dz * dz < 1600 then state.editors[#state.editors+1] = {sid = p.sid, name = p.name, label = p.hold.label} end
        end
    end
    contextCache = {frame = c.frame, state = state}
    return state
end

local function teamState()
    local view = session.View()
    local board = {}
    local okB, Board = global.pcall(global.require, "pc2coop.board")
    local myName
    for _, p in global.ipairs(view.players or {}) do if p.sid == view.me then myName = p.name end end
    for _, item in global.ipairs(view.board or {}) do
        local yes, no = 0, 0
        if okB then yes, no = Board.Tally(item) end
        local mine = item.votes and myName and item.votes[myName]
        -- No vote yet: false. ("mine == nil and false or ..." gave "0": a and false or b is never false.)
        local myVote = false
        if mine ~= nil then myVote = mine and "1" or "0" end
        board[#board+1] = {id = item.id, kind = item.kind, title = item.title, text = item.text, by = item.by,
            assignee = item.assignee, done = item.done, x = item.x or false, z = item.z or false, radius = item.radius,
            yes = yes, no = no, myVote = myVote}
    end
    local events = {}
    for _, e in global.ipairs(view.events or {}) do events[#events+1] = {label = e.label, x = e.x, y = e.y, z = e.z} end
    local checkpoints = {}
    for _, c in global.ipairs(view.checkpoints or {}) do checkpoints[#checkpoints+1] = {n = c.n, label = c.label} end
    local invite = session.Invitation and session.Invitation()
    local take = session.TakeAsk and session.TakeAsk()
    return {tab = panelTab, board = board, events = events, rules = view.rules or false, since = view.since or false,
        invitation = invite and {by = invite.by, key = invite.key, name = invite.name} or false,
        take = take and {by = take.by, label = take.label, frame = take.frame} or false,
        context = contextState(), planKind = planKind, planSeq = planSeq, planEdit = editId or false, planEditSeq = editSeq,
        competition = session.Competition and session.Competition() or false,
        checkpoints = checkpoints, vote = view.vote or false}
end

local function visitorState()
    local Visitor = global.require("pc2coop.visitor")
    if frontendMenu ~= nil or session.View().context == "menu" then return false end
    local ratings = session.Ratings and session.Ratings() or {}
    local rides = {}
    local okR, list = global.pcall(Visitor.Rides, global.require("pc2coop.sync").RideKey, true)
    for _, r in global.ipairs(okR and list or {}) do
        local rated = ratings[r.key] or {}
        rides[#rides+1] = {key = r.key, name = r.name, kind = r.kind, e = r.e or false, f = r.f or false, n = r.n or false,
            queue = r.queue or false, trains = r.trains or false, dist = r.dist or false,
            avg = rated.avg or false, count = rated.count or 0, mine = rated.mine or false, comments = rated.comments or {}}
    end
    local riding = Visitor.Riding()
    local wheel = Visitor.Wheel and Visitor.Wheel()
    local hint = Visitor.Hint and Visitor.Hint() or nil
    local menu = Visitor.Shop and Visitor.Shop() or nil
    local shop = false
    if menu then
        local Shop = global.require("pc2coop.shop")
        shop = {items = {}}
        for i, it in global.ipairs(menu.items) do
            shop.items[i] = {n = i, name = it.loc, fallback = Shop.Readable(it.item), price = Shop.Price(it.cost)}
        end
    end
    return {active = Visitor.Active(), riding = riding and riding.name or false,
        hint = hint and {action = hint.action, blocker = hint.blocker or false} or false, shop = shop,
        guest = Visitor.GuestView and Visitor.GuestView() or false,
        wheel = wheel and {selected = wheel.selected or false} or false, view = Visitor.View and Visitor.View() or "first",
        rides = rides, list = Visitor.ListOpen and Visitor.ListOpen() or false,
        emotes = session.Emotes and session.Emotes() or {}}
end

-- QA (dev flag scripts only): the UI presses the build bar tab like a mouse would.
local qaClick = 0
function Ui._QaClickTab() qaClick = qaClick + 1; lastState = nil end
-- QA (dev flag scripts only): accent colour, colour-blind mode and UI scale of the HUD view for
-- screenshots, "accent|theme|scale|tab" (-1 keeps one; tab 0 hides our build bar tab). Only that
-- view changes; nothing is saved.
local qaLook, qaLooks = false, 0
function Ui._QaLook(text) qaLooks = qaLooks + 1; qaLook = global.tostring(text) .. "|" .. qaLooks; lastState = nil end

local function buildState()
    local view = session.View()
    local players = {}
    for _, p in global.pairs(view.players or {}) do
        players[#players+1] = {sid = p.sid, name = p.name, color = p.color, act = p.act or "-", x = p.x,
            me = p.sid == view.me, host = p.sid == view.host, hold = p.hold and p.hold.label or false,
            dlc = p.dlc, mods = p.mods or {}}
    end
    global.table.sort(players, function(a, b) return (a.host and 0 or 1) < (b.host and 0 or 1) end)
    local friends = {}
    for _, f in global.ipairs(session.Friends()) do
        -- asked: the invitation is out and not answered (its frame, so a new one is a new key in JS)
        friends[#friends+1] = {sid = f.sid, name = f.name, state = f.state, pc2 = f.pc2, invited = f.invited, lobby = f.lobby ~= nil,
            asked = f.invitedAt or false}
    end
    local franchise = false
    if menu and menu.FranchiseInfo then
        local ok, info = global.pcall(menu.FranchiseInfo)
        franchise = ok and info ~= nil
    end
    return {
        available = session.Available() == true, role = view.role or false, me = view.me, open = open, qaClickTab = qaClick, qaLook = qaLook,
        lang = langModule() and langModule().Code() or "de",
        netProblem = session.NetProblem and session.NetProblem() or false,
        canHost = canHost, franchise = franchise, players = players, friends = friends,
        join = session.JoinState and session.JoinState() or false,
        desync = session.Desync and session.Desync() or false,
        park = view.park or false, log = recentLog(view.feed), stats = statsList(view.stats),
        requests = session.Requests and session.Requests() or {},
        following = session.Following and session.Following() or false,
        chat = session.Chat(), toasts = session.Toasts(), chatKey = chatKeys,
        labels = menu ~= nil and menu.labelsEnabled == true,
        chatLines = chatLinesShown(),
        report = session.ReportState and session.ReportState() or false,
        markHidden = markHiddenList(), pointed = pointedNow(),
        stage = view.stage or false, parkTitle = view.parkTitle or "", guard = view.guard ~= false,
        context = view.context or false, dlc = view.dlc,
        choice = view.choice or false, canChoose = choosing(), parks = choosing() and parkList or {},
        chosen = chosen and (chosen.kind .. ":" .. global.tostring(chosen.id or chosen.biome or "")) or false,
        visitor = visitorState(),
        team = (frontendMenu == nil and session.View().context ~= "menu") and teamState() or false,
    }
end

local actions = {
    hello = function() lastState = nil; session.SetTyping(false) end,
    -- A menu tile can report a select right after the panel closed (focus comes back to it).
    open = function() if frames - closedAt > 45 then Ui.SetOpen(true) end end,
    close = function() Ui.SetOpen(false) end,
    host = function() if canHost then session.Host() end end,
    invite_overlay = function() session.Invite() end,
    invite = function(arg) session.InviteFriend(arg) end,
    leave = function() session.Leave() end,
    resync = function() session.Resync() end,
    retry_join = function() session.Resync() end,
    cancel_join = function() session.DismissJoin() end,
    -- "Die Sitzung ist beendet" closed (stay in the park or go to the main menu).
    ended_ok = function() if session.DismissEnded then session.DismissEnded() end end,
    confirm_join = function() session.ConfirmJoin() end,
    approve = function(arg) session.Answer(arg, true) end,
    deny = function(arg) session.Answer(arg, false) end,
    chat = function(arg) session.SendChat(arg) end,
    -- "1" while the chat input of the HUD is open, "0" when it closes.
    chatinput = function(arg) session.SetTyping(arg == "1") end,
    -- "Für dich" (tab Sitzung): name tags of the other players on ("1") or off ("0"), this PC only.
    labels = function(arg)
        if not menu then return end
        menu.labelsEnabled = arg == "1"
        if not menu.labelsEnabled then global.pcall(function() global.require("pc2coop.labels").Clear() end) end
    end,
    jump = function(arg)
        -- To the player's recent ping when there is one, else to their camera.
        for _, ping in global.ipairs(session.Pings()) do
            if ping.sid == arg then
                -- The game's pitch is positive downwards.
                sync.Receive("C|" .. ping.x .. "|" .. (ping.y + 30) .. "|" .. (ping.z - 30) .. "|0|0.75")
                return
            end
        end
        for _, p in global.pairs(session.View().players or {}) do
            if p.sid == arg and p.x then
                sync.Receive("C|" .. p.x .. "|" .. p.y .. "|" .. p.z .. "|" .. (p.yaw or 0) .. "|" .. (p.pitch or 0.5))
            end
        end
    end,
    follow = function(arg)
        if session.Following() == arg then session.SetFollow(nil) else session.SetFollow(arg); Ui.SetOpen(false) end
    end,
    ping = function() session.Ping() end,
    -- Visitor mode: "1" walk as a guest, "0" back to building.
    visitor = function(arg)
        local Visitor = global.require("pc2coop.visitor")
        local rules = session.Rules and session.Rules() or {}
        if arg == "1" and session.View().role == "client" and rules.visitors == "0" then
            session.Notice("Der Host hat den Besucher-Modus für diese Sitzung ausgeschaltet.", "ff922b")
            return
        end
        if arg == "1" then Visitor.Start(); Ui.SetOpen(false) else Visitor.Stop() end
    end,
    ride = function(arg)
        local Visitor = global.require("pc2coop.visitor")
        local ok, failure = Visitor.Ride(arg, global.require("pc2coop.sync").GidToEntity)
        if not ok then session.Notice("Mitfahren geht gerade nicht (" .. global.tostring(failure) .. ").", "ff922b") end
    end,
    emote = function(arg) session.Emote(arg) end,
    guest = function() global.require("pc2coop.visitor").WatchGuest() end,
    view = function() global.require("pc2coop.visitor").ToggleView() end,
    buy = function(arg) session.BuyPick(global.tonumber(arg)) end,
    shopclose = function() global.require("pc2coop.visitor").CloseShop() end,
    -- The rides panel of the visit (F or its X); visitor.lua frees the mouse while it is open.
    visitorlist = function(arg)
        local Visitor = global.require("pc2coop.visitor")
        if Visitor.SetList then Visitor.SetList(arg == "1") end
    end,
    paneltab = function(arg) if TABS[arg] then panelTab = arg end end,
    -- "<kind>|<title>|<text>|<assignee>|<radius>": tasks need no place, the rest goes to anchor().
    board_add = function(arg)
        local kind, title, text, assignee, radius = global.string.match(arg or "", "^(%a+)|([^|]*)|([^|]*)|([^|]*)|?([%d%.]*)$")
        if not kind then return end
        local x, y, z
        if kind ~= "task" then
            x, y, z = anchor()
            if not x then session.Notice("Keine Stelle gefunden. Markiere zuerst eine.", "ff922b"); return end
        end
        session.BoardAdd(kind, x, y, z, global.tonumber(radius) or 0, title, text, assignee)
        -- Started from the mark's menu: back to the park, the window closes again (owner's test
        -- 2026-11-22: it stayed open, and with it open the next mark showed no menu).
        if planAt and fromMark then Ui.SetOpen(false) end
        planAt, fromMark = nil, false
    end,
    board_vote = function(arg)
        local id, value = global.string.match(arg or "", "^(b%d+)|([01])$")
        if id then session.BoardSet(id, "vote", value) end
    end,
    -- Context menu at the own ping: close | comment | area | meet | proposal | invite | ride | take|<sid>
    ctx = function(arg)
        local c = session.Context and session.Context()
        if not c then return end
        session.CloseContext()
        local found = contextCache and contextCache.frame == c.frame and contextCache.state or {}
        if arg == "comment" or arg == "area" or arg == "meet" or arg == "proposal" then
            planAt, planKind, planSeq, panelTab = {c.x, c.y, c.z}, arg, planSeq + 1, "plan"
            fromMark = not open
            Ui.SetOpen(true)
        elseif arg == "invite" and found.ride then
            session.InviteRide(found.ride.key, found.ride.name)
        elseif arg == "ride" and found.ride then
            local Visitor = global.require("pc2coop.visitor")
            if not Visitor.Active() then Visitor.Start() end
            Visitor.Ride(found.ride.key, global.require("pc2coop.sync").GidToEntity)
        elseif arg == "pin" then
            -- "Merken" (P5): the mark stays, as a task at this spot - on the board and in the park.
            session.BoardAdd("task", c.x, c.y, c.z, 0, found.ride and found.ride.name or "Markierung", "", "")
        elseif global.string.match(arg or "", "^item_") then
            local action, id = global.string.match(arg, "^item_(%a+)|(b%d+)$")
            local item = found.item
            if not action or not item or item.id ~= id then return end
            if action == "done" then session.BoardSet(id, "done", item.done and "0" or "1")
            elseif action == "del" then session.BoardRemove(id)
            elseif action == "edit" then
                editId, editSeq, panelTab = id, editSeq + 1, "plan"
                editFromPark = not open
                Ui.SetOpen(true)
            end
        else
            local sid = global.string.match(arg or "", "^take|(.+)$")
            if sid then session.AskTakeover(sid) end
        end
    end,
    board_done = function(arg)
        local id, value = global.string.match(arg or "", "^(b%d+)|([01])$")
        if id then session.BoardSet(id, "done", value) end
    end,
    board_assign = function(arg)
        local id, who = global.string.match(arg or "", "^(b%d+)|(.*)$")
        if id then session.BoardSet(id, "assignee", who) end
    end,
    board_del = function(arg) if global.string.match(arg or "", "^b%d+$") then session.BoardRemove(arg) end end,
    -- Only publish fields this player edited, so simultaneous changes to the other field survive.
    board_edit = function(arg)
        local id, title, text, dirty = global.string.match(arg or "", "^(b%d+)|([^|]*)|([^|]*)|([01][01])$")
        if not id then
            id, title, text = global.string.match(arg or "", "^(b%d+)|([^|]*)|([^|]*)$")
            dirty = "11"
        end
        if not id then return end
        if global.string.sub(dirty, 1, 1) == "1" and global.string.match(title, "%S") then session.BoardSet(id, "title", title) end
        if global.string.sub(dirty, 2) == "1" then session.BoardSet(id, "text", text) end
        if editId == id and editFromPark then Ui.SetOpen(false) end
        editId, editFromPark = nil, false
    end,
    board_edit_end = function(id)
        if editId == id and editFromPark then Ui.SetOpen(false) end
        editId, editFromPark = nil, false
    end,
    -- Fly to a place of the board or an event: "<x>|<z>".
    ["goto"] = function(arg)
        local x, z = global.string.match(arg or "", "^(%-?[%d%.]+)|(%-?[%d%.]+)$")
        if not x then return end
        global.pcall(function()
            local Vector3 = global.require("Vector3")
            global.api.world.GetWorldAPIs().CameraModeManager:RequestMode("Focus", {vFocusPos = Vector3:new(global.tonumber(x), 0, global.tonumber(z))})
        end)
        Ui.SetOpen(false)
    end,
    rule = function(arg)
        local name, value = global.string.match(arg or "", "^(%a+)|(%w+)$")
        if name then session.SetRule(name, value) end
    end,
    -- "<mode>|<minutes>|<topic>"
    comp_start = function(arg)
        local mode, minutes, topic = global.string.match(arg or "", "^(%a+)|(%d+)|(.*)$")
        if mode and not session.StartCompetition(mode, minutes, topic) then
            session.Notice("Ein Wettbewerb läuft schon, oder es fehlen Angaben.", "ff922b")
        end
    end,
    comp_next = function() session.CompetitionNext() end,
    comp_rate = function(arg)
        local sid, d, t = global.string.match(arg or "", "^([^|]+)|([1-5])|([1-5])$")
        if sid then session.RateEntry(sid, d, t) end
    end,
    -- Ready-made rule sets for the host.
    rule_preset = function(arg)
        local presets = {
            relaxed = {{speed = "all", foreign = "free", visitors = "1"}, "Locker zusammen bauen"},
            ordered = {{speed = "host", foreign = "ask", visitors = "1"}, "Geordnet"},
            build = {{speed = "host", foreign = "ask", visitors = "0"}, "Nur bauen"},
        }
        local preset = presets[arg or ""]
        if preset then session.SetRules(preset[1], preset[2]) end
    end,
    checkpoint = function() session.Checkpoint() end,
    -- "<ride key>|<name>": everyone is invited to ride along.
    invite_ride = function(arg)
        local key, name = global.string.match(arg or "", "^([^|]+)|(.*)$")
        if key then session.InviteRide(key, name) end
    end,
    take_ok = function() if session.DismissTakeAsk then session.DismissTakeAsk() end end,
    -- "Problembericht erstellen" (FEAT-223): the newest logs, anonymised, as one file on the desktop.
    report = function() if session.Report then session.Report(); lastState = nil end end,
    -- Marks in the park by kind (owner's test 2026-11-22): comment, proposal, area, task, meet,
    -- note (park notifications), ping (quick marks). On this PC, until the game ends.
    mark_filter = function(arg)
        if not MARK_KINDS[arg or ""] then return end
        global.pcall(function()
            local shared = global.require("pc2coop.shared")
            shared.markHidden = shared.markHidden or {}
            shared.markHidden[arg] = not shared.markHidden[arg] or nil
            emit("ui:mark-filter|" .. arg .. "|" .. (shared.markHidden[arg] and "hidden" or "shown"))
        end)
        lastState = nil
    end,
    chatlines = function(arg)
        chatLinesOff = arg == "0"
        global.pcall(function() global.require("pc2coop.shared").chatLinesOff = chatLinesOff end)
        lastState = nil
    end,
    -- The game's language as CoopLayer.js sees it ("de"/"en", ADR-022), for labels Lua draws.
    lang = function(arg)
        local Lang = langModule()
        if Lang then Lang.Set(arg); lastState = nil end
    end,
    invitation = function(arg)
        local invite = session.Invitation and session.Invitation()
        session.DismissInvitation()
        if arg == "1" and invite then
            local Visitor = global.require("pc2coop.visitor")
            if not Visitor.Active() then Visitor.Start() end
            Visitor.Ride(invite.key, global.require("pc2coop.sync").GidToEntity)
            Ui.SetOpen(false)
        end
    end,
    restore = function(arg) session.Propose("restore", arg) end,
    vote = function(arg) session.Vote(arg == "1") end,
    -- "<ride key>|<stars>|<suggestion>"
    rate = function(arg)
        local key, stars, text = global.string.match(arg or "", "^([^|]+)|(%d)|?(.*)$")
        if not key then return end
        local name = "?"
        for _, r in global.ipairs(global.require("pc2coop.visitor").Rides(global.require("pc2coop.sync").RideKey, true)) do
            if r.key == key then name = r.name end
        end
        session.Rate(key, global.tonumber(stars), name, text)
    end,
    dlc = function(arg) session.SetDlc(arg) end,
    parks = function() refreshParks() end,
    -- "save|<id>", "new|<biome>|<1 creative>", "franchise" or "" (nothing picked)
    choose = function(arg)
        if not choosing() then return end
        local kind, a, b = global.string.match(arg or "", "^(%a*)|?([^|]*)|?(.*)$")
        if kind == "save" then
            for _, park in global.ipairs(parkList) do
                if park.id == a then
                    chosen = {kind = "save", id = a}
                    session.SetChoice("save", park.name, "Gespeicherter Park" .. (BIOME_NAMES[park.world] and " - " .. BIOME_NAMES[park.world] or ""))
                end
            end
        elseif kind == "new" and BIOME_NAMES[a] then
            chosen = {kind = "new", biome = a, creative = b == "1"}
            session.SetChoice("new", "Neuer Sandbox-Park", BIOME_NAMES[a] .. (b == "1" and " - Kreativ" or " - mit Budget"))
        elseif kind == "franchise" then
            chosen = {kind = "franchise"}
            session.SetChoice("franchise", "Franchise", "Park im Franchise-Menü")
        elseif kind == "" then
            chosen = nil
            session.SetChoice(nil)
        end
    end,
    -- The host opens a park on the game's own pages (UX-Overhaul P3, TP-08): the spinner screens
    -- came up. Everyone sees "<Host> öffnet einen Park" before the loading screen.
    opening = function()
        if not choosing() then return end
        session.SetChoice("game", "einen Park", "")
        session.MarkStarting()
    end,
    -- Host opens the chosen park; everyone in the lobby then loads it.
    start = function()
        if not choosing() or not chosen then return end
        local Parks = parks()
        local ok, failure
        if chosen.kind == "save" then ok, failure = Parks.Load(frontendMenu.parkLoadSaveManager, chosen.id)
        elseif chosen.kind == "new" then ok, failure = Parks.New(frontendMenu, chosen.biome, chosen.creative, "PC2Coop Park")
        else return end
        emit("ui:start|" .. chosen.kind .. "|" .. global.tostring(ok) .. "|" .. global.tostring(failure))
        if ok then
            session.MarkStarting()
            Ui.SetOpen(false)
        else
            session.Notice("Der Park konnte nicht geöffnet werden (" .. global.tostring(failure) .. ").", "ff922b")
        end
    end,
    guard = function(arg) session.SetContentGuard(arg ~= "0") end,
    join_friend = function(arg) session.JoinFriend(arg) end,
    rejoin = function() session.Rejoin() end,
    forget_rejoin = function() session.ForgetRejoin() end,
}

-- Events from the Gameface layer arrive as global UI events; Lua listens through an
-- invisible view of its own (only a view can register listeners).
local bridge, bridgeReady = nil, false

local function onRequest(_, raw)
    if global.type(raw) ~= "string" or raw == lastRequest then return end
    lastRequest = raw
    local _, command, argument = global.string.match(raw, "^(%d+)|([%w_]+)|(.*)$")
    local action = command and actions[command]
    if action then
        if command ~= "chat" and command ~= "hello" and command ~= "chatinput" then emit("ui:request|" .. command .. "|" .. frames) end
        local okAction, failure = global.pcall(action, argument)
        if not okAction then emit("ui:request-error|" .. command .. "|" .. global.tostring(failure)) end
        lastState = nil
    end
end

-- Test seam: a request as the Gameface layer sends it ("<n>|<command>|<argument>").
function Ui._Request(raw) onRequest(nil, raw) end

local function onLog(_, text) emit("js|" .. global.tostring(text)) end

-- Listen on every game view for the layer's events (the layer lives in HUD/FrontEnd).
local registered = global.setmetatable({}, {__mode = "k"})

local function ensureBridge()
    local views = global.api.ui2.__pc2coopViews
    if global.type(views) ~= "table" then return end
    for _, entry in global.ipairs(views) do
        if entry.view ~= nil and not registered[entry.view] then
            registered[entry.view] = true
            global.pcall(global.api.ui2.RequestRegisterForEvent, entry.view, "PC2Coop_Request", 1, onRequest, Ui)
            global.pcall(global.api.ui2.RequestRegisterForEvent, entry.view, "PC2Coop_Log", 1, onLog, Ui)
            bridgeReady = true
        end
    end
end

function Ui.Tick()
    frames = frames + 1
    local ok, failure = global.pcall(function()
        if not frontendMenu then global.require("pc2coop.visitor").Tick() end
        ensureBridge()
        local ctx = ensureContext()
        -- What the mouse points at changed: at once, the tooltip should not lag behind.
        local okS, seq = global.pcall(function() return global.require("pc2coop.shared").pointedSeq end)
        if okS and seq ~= pointedSeen then pointedSeen, lastState = seq, nil end
        if frames % 10 == 0 or lastState == nil then
            local state = json(buildState())
            if state ~= lastState then
                global.api.ui2.SetDataStoreElement(ctx, "state", state)
                lastState = state
            end
            if frames % 30 == 0 then
                local pictures = json(session.Avatars())
                if pictures ~= lastAvatars then
                    lastAvatars = pictures
                    global.pcall(global.api.ui2.SetDataStoreElement, ctx, "avatars", pictures)
                end
            end
        end
    end)
    if not ok and frames % 600 == 1 then emit("ui:error|" .. global.tostring(failure)) end
end

function Ui.Shutdown()
    open = false
    bridgeReady = false
    context, lastState, lastRequest, lastAvatars = nil, nil, nil, nil
end

return Ui
