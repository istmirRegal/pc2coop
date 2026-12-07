-- Original MIT code. Operation replay for edits that are built from world-API calls
-- (terrain, lakes, paths, park management), as opposed to scenery parts, whose final
-- state can be read back. Calls on registered builder methods are recorded with their
-- arguments into a record; a local preview takes the record, later calls that belong to
-- it are still added, and the record is sent only when that preview is committed.
-- A remote batch is replayed into a fresh change list and committed.
--
-- Batch: calls separated by ";". Call forms:
--   api.Method(args)         rN=api.Method(args) (result kept as @rN)
--   @rN.Method(args)         (method on a kept object)      !api.Method(args) (immediate)
-- Args: n<number> b1/b0 s<word> x<hex text> v<x>:<y>:<z> t<x>:<y>:<z>:<qx>:<qy>:<qz>:<qw>
--   {k=arg/k=arg} (flat table) @op (terrain op) @h (change list) @rN e<gid> (shared object) _ (nil)
--   rN=@composite            (new composite object of the change list, e.g. a flat ride)
--   rN=@demolish             (composite that only removes what is moved into it: deleting rides)
--   @cl (the change list of the hierarchy, for builders that take it instead of the hierarchy)
--   {k={k=arg}} nested tables (volume outlines of stamps and pools)
--   y<x>:<y>:<z>:<dx>:<dy>:<dz> a path/pool volume, found again with volumes:Raycast
--   k<x>:<y>:<z> a volume chunk, found again with a physics ray down at that point
--   rN=@table   a Lua table the editor fills through calls (the path brush's handles)
--   p<gid> a part id (renamed scenery, vista points, queue time signs), the receiver's own part
--   hier.Method(@h, ...) a method of the change-list hierarchy itself (RemoveVolume ...)
-- Long batches travel in parts: ~<id>.<i>.<n>~<text> (put together before replay).
local global = _G
local Replay = {}
local Dlc = global.require("pc2coop.dlc")

local emit = function() end
local isOurs = function() return false end
local send = function() end
local entityToGid = function() return nil end
local gidToEntity = function() return nil end
local utilityRef, resolveUtility
local raw = {}                  -- "api.Method" -> original function
local spec = {}                 -- "api.Method" -> {kind, ...}
local byToken = {}              -- preview token -> record
local byChangeList = global.setmetatable({}, {__mode = "k"})
local installed = false
local demolishing = false       -- inside the game's delete of a selection (SceneryUtils)
local MAX_BATCH = 60000       -- sent in parts of PART_SIZE (the session caps one line)
local PART_SIZE = 2800
local brushHistory = global.setmetatable({}, {__mode = "k"})  -- brush selection -> its calls
local rays = {}                 -- volume id -> {start, dir} of the editor's last raycast hitting it
local rayCount = 0
local partsIn = {}              -- incoming batch parts by id
local partSerial = 0
local hierWrapped = global.setmetatable({}, {__mode = "k"})  -- hierarchy method tables we wrapped

local made = global.setmetatable({}, {__mode = "k"})  -- token -> {name, args, entities} that made it
local groups, groupCount = {}, 0                          -- path join group id -> the same (plain numbers)
local pullToken
local function newRecord() return {calls = {}, refs = {}, objects = {}, n = 0} end
local record = newRecord()

-- A call that could not be recorded. The game repeats some of them all the time (a ride's edit
-- token while its menu is open, outside a session no object is shared): a tester's log was
-- mostly "replay:skip" lines. Each reason is logged the 1st, 10th, 100th and every 1000th time.
local skips = {count = 0, seen = {}}
local function skipped(name, failure)
    local key = name .. "|" .. global.tostring(failure)
    local n = skips.seen[key]
    if not n then
        if skips.count >= 200 then return end   -- enough different reasons in one log
        skips.count = skips.count + 1
        n = 0
    end
    n = n + 1
    skips.seen[key] = n
    if n == 1 or n == 10 or n == 100 or n % 1000 == 0 then
        emit("replay:skip|" .. key .. (n > 1 and "|x" .. n or ""))
    end
end

-- Builders whose first argument is the terrain operation of a change-list hierarchy.
local OPERATION_METHODS = {
    gameterrain = {"SetTerrainEditOpCollisionFlags", "AddPushPullToChangeList", "AddPlaneFlattenToChangeList",
        "AddLowerToPlaneToChangeList", "AddSmoothToChangeList", "AddRoughenToChangeList", "AddSkirtRevealToChangeList",
        "AddSkirtRevealFillToChangeList", "AddPaintVoxelColoursToChangeList",
        "AddPaintVoxelColoursTowardsDataToChangeList", "AddAutoPaintVoxelColoursToChangeList"},
}
-- Builders that return a ready change list.
local CHANGELIST_METHODS = {
    gameterrain = {"CreateLake", "CreateWaterfall"},
}
-- Builders working on objects they create inside a change list (paths and pools).
-- hierarchy = position of the change-list argument; starts = begins a new record, unless the
-- record already edits that same hierarchy (several rides moved at once).
-- token = an edit token (or a path join group id): only noted; it goes into a record when a
-- recorded call takes it (pullToken). The game and its menus ask for tokens all the time; a
-- token asked for in between used to start a new record and lose the edit (test copy
-- 2026-11-24: a flat ride placed through the game's mode was recorded without AddFlatRide).
local OBJECT_METHODS = {
    volumes = {
        CreateMoveObjectForVolumeSpline = {hierarchy = 1, starts = true},
        SetSplinePathData = {}, SetSplineBorderData = {}, SetSplineBuildingOptions = {},
        SetSplineControlPoint = {}, ClearSplineControlPoint = {},
    },
    -- Flat rides (FlatRidePlacementMode.CreateNew): token from the ride name, then the ride
    -- is added to a composite object the editor creates on the hierarchy and positions.
    flatrides = {
        CreateFlatRideEditToken = {token = true},
        AddFlatRide = {hierarchy = 1, composite = 2, starts = true},
        GetFlatRideEditToken = {token = true, entities = {1}},
        MoveFlatRide = {hierarchy = 1, composite = 2, starts = true},
        -- Deleting one ride (radial menu, demolish tool): SelectAndEditComponent.DeleteFlatRide.
        RemoveFlatRide = {hierarchy = 1, starts = true},
        -- 2.4.0, the ride window (FlatRideInfoPopUpGameface): colours, patterns, variant and
        -- programme of a flat ride, each in its own committed hierarchy with the ride's token.
        SetFlexiColourForSemanticTag = {hierarchy = 1, starts = true},
        SetPatternForSemanticTag = {hierarchy = 1, starts = true},
        SetRideVariant = {hierarchy = 1, starts = true},
        SetRideSequenceOptionElement = {hierarchy = 1, starts = true},
    },
    -- Ride entrances and exits (EntranceExitPlacementMode): the gate is previewed through a
    -- path join object and placed relative to the station with UpdatePreviewTransform.
    ridestation = {
        GetRideStationEditToken = {token = true, entities = {1}},
        GetPathJoinPartGroupIDForToken = {token = true},   -- a plain id: taken back only at groups
        CreateEntranceExitEditToken = {token = true}, GetEntranceExitEditToken = {token = true},
        AddEntranceExit = {changelist = 1, starts = true}, MoveEntranceExit = {changelist = 1, starts = true},
        RemoveEntranceExit = {changelist = 1, starts = true},
        -- 2.4.0: the platform colours of a flat ride's station (ride window, with its token).
        SetPlatformMaterialFlexicolourForSemanticTag = {hierarchy = 1, starts = true},
    },
    placement = {UpdatePreviewTransform = {}},
    -- 2.4.0: a staff member's uniform colours (StaffInfoPopUpGameface.ChangeColour, colour picker).
    staff = {SetFlexiColourForTag = {hierarchy = 1, starts = true, entities = {2}}},
}
-- Paths and pools beyond the line tool. The brush appends handles to a Lua table every frame
-- and previews anew; the table's calls are kept and go out with the committed preview.
-- Stamps and new pools add whole outlines; the composite is placed with its transform.
OBJECT_METHODS.volumes.AppendBrushHandles = {brush = true, tables = {6}}
OBJECT_METHODS.volumes.CreateMoveObjectsForControlHandles = {composite = 1, hierarchy = 2, tables = {3}}
OBJECT_METHODS.volumes.CreateMoveObjectForVolumeOutline = {composite = 1, hierarchy = 2, outline = true}
OBJECT_METHODS.volumes.CreateMoveObjectHeightStick = {composite = 1, hierarchy = 2}
-- Not recorded yet: the widget tool's selections. The author is told instead of drifting apart.
OBJECT_METHODS.volumes.CreateMoveObjectsForSelection = {unsupported = "Wege mit dem Widget bearbeiten"}
-- Methods of the change-list hierarchy (userdata; wrapped on its shared method table).
local HIER_METHODS = {
    -- InfrastructureConnectionEditMode: consecutive pairs share one committed hierarchy.
    ModifyUtilityConnection = {hierarchy = 1, starts = true, utility = 2},
    -- SceneryUtils.RemoveConnectionsAndGatherCleanUp, before the affected parts are deleted.
    RemoveAllConnectionsFromEntity = {hierarchy = 1, starts = true, utility = 1},
    -- Path tool, delete under the cursor (VolumeEditHelper.TryDeleteUnderCursor).
    RemoveVolume = {hierarchy = 1, volumes = {2}, starts = true},
    -- Delete of a selection with paths or pools (SceneryUtils._StartDeletePools).
    AddVolumeChunkToCompositeObject = {hierarchy = 1, composite = 2, chunks = {3}},
}
-- Path joins of ride gates live in the volumes API next to the path builders.
OBJECT_METHODS.volumes.CreateMoveObjectPlatformGateJoin = {hierarchy = 1, groups = {2}}
OBJECT_METHODS.volumes.SetPlatformGateJoinRaycastToGround = {}
-- Park management: immediate effect, no preview. Value = argument positions that are
-- entity ids, translated through the stable part id to the shared object id.
local IMMEDIATE_METHODS = {
    facilities = {SetOpen = {1}, SetShopItemPrice = {1}, SetShopInventorySync = {1}, SetShopItemExtraUsed = {1},
        -- 2.4.0: what a shop sells, the items' own names, "fair price" (shop window).
        SetShopItemSold = {1}, SetShopItemCustomName = {1}, SetShopIsFairPrice = {1},
        -- 2.4.0 (gap list, SYNC_GRUNDLAGE section 12): the shop window's extras - all prices at once,
        -- the priority pass, how often an item is chosen, souvenir displays, staff hired by the
        -- shop; staff sent out of a staff room or a workshop.
        SetAllShopItemPrice = {1}, SetPriorityPassSold = {1}, SetWeightedShopItemProbabilityWeight = {1},
        AddSouvenirShopDisplayCheckboxSelectedItem = {1}, RemoveSouvenirShopDisplayCheckboxSelectedItem = {1},
        SetSouvenirShopDisplaySelectedCategory = {1}, SetSouvenirShopDisplayShowVisuals = {1},
        SetShouldAutoHire = {1}, EjectStaffMemberFromStaffBuilding = {1, 2}, EjectStaffMemberFromWorkshop = {1, 2}},
    -- 2.4.0: the shop radio (shop window).
    -- 2.4.0 (FEAT-257): speakers (SpeakerInfoPopUpGameface), by part. A player's own music file
    -- (SetSpeakerEvent with bIsUserAudio) exists only on that PC: refused at the receiver.
    gameaudio = {SetShopRadioEnabled = {1}, SetSpeakerType = {parts = {1}, guard = "speaker"},
        SetSpeakerEvent = {parts = {1}, guard = "speakerEvent"}, SetSpeakerVolume = {parts = {1}, guard = "speaker"},
        SetSpeakerRepeat = {parts = {1}, guard = "speaker"}, SetSpeakerPitch = {parts = {1}, guard = "speaker"}},
    -- 2.4.0: names of scenery, shops, facilities and generators (OverridePropName with the part id,
    -- every info window and the management lists) and of building groups.
    scenery = {OverridePropName = {parts = {1}}},
    scenery_group = {SetGroupName = {parts = {1}, guard = "group"}},
    -- 2.4.0: vista points (VistaPointInfoPopUpGameface), by part.
    guests = {SetReactionPointAOERadius = {parts = {1}, guard = "vista"},
        SetReactionPointCooldownTimeOnSequenceComplete = {parts = {1}, guard = "vista"},
        SetVistaPointGuestReaction = {parts = {1}, guard = "vista"}},
    -- 2.4.0: animated scenery and targets: how long one activation runs, the activation type.
    sequence = {SetTriggerDurationPart = {parts = {1}, guard = "animated"}, SetTriggerType = {parts = {1}, guard = "animated"}},
    -- 2.4.0: lights and other powered scenery on/off, a light's night mode (info windows).
    infrastructure = {SetComponentOnState = {1}},
    -- Mascot stages on rides and parades (the ride's entertainer window).
    trackedrides = {SetEntertainerSpawnerActive = {1}, SetEntertainerVariantOnSpawner = {1},
        SetEntertainerTypeOnSpawner = {1}, SetAllEntertainerSpawnersOnRideActive = {1}},
    -- Staff (crew.lua names them for everyone): pay and training. Not SetStaffMemberParkZone -
    -- the game's own hire calls it before anyone else has the member.
    staff = {SetStaffMemberMonthlySalary = {1}, SetStaffMemberSalaryTier = {1}, TrainToNextLevel = {1},
        -- 2.4.0: names of staff and of lifeguard and security posts, who guards which post, places
        -- a member must leave out, and the schedule (StaffSchedulerEventHandler: blocks of the day,
        -- tasks, breaks, fixed places). Copy and paste of a block go out in this order and are
        -- replayed in it; the copy replaces the schedule clipboard of the other games.
        SetStaffUIName = {1}, SetPostName = {1}, SetLifeguardAssignedPost = {1, 2}, SetSecurityAssignedPost = {1, 2},
        BlacklistLocation = {1, 2}, AssignBlockAllDay = {1}, ResetScheduleBlockErrors = {1},
        ScheduleAssignSpecificLocation = {1, 3}, ScheduleUnassignSpecificLocation = {1},
        ScheduleUnassignSpecificRestLocation = {1, 2}, ScheduleChangeWorkTaskCategory = {1},
        ScheduleCopyBlock = {1}, SchedulePasteBlock = {1}, ScheduleToggleBlockActive = {1},
        ScheduleToggleIsBreak = {1}, ScheduleToggleWorkTask = {1}},
    -- 2.4.0: water colour, strength and night glow (pool window, a flat table).
    pools = {SetPoolName = {1}, SetPoolOpen = {1}, SetPoolWaterColourData = {1}},
    -- The ride window's status (RideUIUtils.ChangeRideStatus; TestAttraction seen in the test copy).
    -- 2.4.0: staff hired by the ride itself (BaseRideInfoPopUpGameface).
    attractions = {OpenAttraction = {1}, CloseAttraction = {1}, TestAttraction = {1}, SetShouldAutoHire = {1}},
    -- 2.4.0: maintenance requests and the price lock of the ride window, by station (test copy
    -- 2026-12-07, teacups). Requests are no setters: the host passes them on, not back.
    ridestation = {SetTicketPrice = {1}, SetSelectedTicketType = {1}, SetTicketCustomMinPrice = {1},
        SetTicketCustomMaxPrice = {1}, SetTicketCustomMinQueue = {1}, SetTicketCustomMaxQueue = {1},
        RequestRepair = {1}, RequestService = {1}, RequestCancelService = {1}, RequestRefurbishment = {1},
        RequestCancelRefurbish = {1}, SetTicketPriceLocked = {1}},
    -- 2.4.0: wait times and load rules ({minWait, maxWait, minLoadFraction, timeBetweenDepartures,
    -- ...}, a flat table) and the fast pass rules of a station (the ride window's settings).
    rides = {SetStationLoadRules = {1}, SetStationMergeRules = {1}, SetCarShowName = {1},
        -- 2.4.0: send all riders off, rebrand (ride window); queue time signs (entity and part).
        PurgeAllRideGuests = {1}, Rebrand = {1},
        SetQueueTimeSignScrollText = {1, parts = {2}, guard = "queueSign"},
        SetQueueTimeSignShowRideName = {1, parts = {2}, guard = "queueSign"},
        SetQueueTimeSignShowTime = {1, parts = {2}, guard = "queueSign"},
        SetQueueTimeSignShowTimeAndRideName = {1, parts = {2}, guard = "queueSign"},
        SetQueueTimeSignShowUnits = {1, parts = {2}, guard = "queueSign"}},
    -- 2.4.0 (S4): opening and closing the park (park options); the host's picture checks it too.
    park = {SetNightLightState = {1}, SetParkName = {}, SetParkOpenForGuests = {}, SetParkEntranceAdultTicketPrice = {}, SetParkEntrancePriceState = {},
        SetFastPassTicketPrice = {}, SetFastPassTicketPriceState = {}, SetPoolPassPrice = {},
        SetPoolPassPriceState = {}, SetLightingStartProp = {}, SetLightingEndProp = {},
        -- 2.4.0: arcade machines (shop window) and "repair all" of the park management.
        SetArcadeMachineChanceOfWin = {1}, SetArcadeMachineGameDuration = {1}, SetArcadeMachineMaxTickets = {1},
        SetArcadeMachineMinTickets = {1}, RepairAllVandalisedItems = {}},
    techtree = {PurchaseNode = {}},
    money = {TakeLoan = {}, PayLoan = {}, SetLoanStage = {}},
}

-- Immediate calls that take a ride station's or a flat ride's edit token: sent as the station
-- ("q<gid>") or the ride ("j<gid>"), the other game asks for its own token (2.4.0: renaming a
-- ride, its music, breakdowns off; test copy 2026-12-07). Only the token is read back there:
-- GetBreakdownsDisabledForRideStation with a station number took the test copy down.
local IMMEDIATE_STATION_TOKEN = {ridestation = {SetStationName = 1, SetBreakdownsDisabledForRideStation = 1},
    flatrides = {SetRideName = 1, SetRideMusic = 1, SetRideMusicVolume = 1}}

-- Checks on the receiving game that a decoded target is the kind of object the method edits,
-- the same checks the game's own windows make before they open (InfoPopUpComponent
-- ._IsQueueTimeSign, ._IsVistaPoint, ._IsAnimatedScenery; BaseSceneryInfoPopUpGameface for
-- building groups). A call to anything else is left out (replay:refused), never made.
local GUARDS = {
    queueSign = function(w, v) return w.rides:IsQueueTimeSign(v[2]) == true end,
    vista = function(w, v) return w.scenery:IsVistaPointInteraction(w.placement:PlacementIDToEntityID(v[1])) == true end,
    animated = function(w, v) return w.sequence:IsTriggerTargetPropData(v[1]) == true end,
    group = function(w, v) return w.scenery_group:IsBuildingGroup(v[1]) == true end,
    speaker = function(w, v) return w.sequence:GetSpeakerData(w.placement:PlacementIDToEntityID(v[1])) ~= nil end,
    speakerEvent = function(w, v)
        return v[4] ~= true and w.sequence:GetSpeakerData(w.placement:PlacementIDToEntityID(v[1])) ~= nil
    end,
}
local TOKEN_TAGS = {["ridestation.GetRideStationEditToken"] = "q", ["flatrides.GetFlatRideEditToken"] = "j"}

-- 2.4.0: coasters and track rides in their ride window (BaseRideInfoPopUpGameface,
-- TrackedRideInfoPopUpGameface): functions of api.track without self that take the ride's
-- track holder. The holder goes as the ride ("o<gid>"); the other game asks for its own
-- (api.track.GetTrackHolder). With hierarchy: recorded and sent with the commit; without: at once.
local TRACK_METHODS = {
    SetNumTrains = {hierarchy = 1, holder = 2}, SetNumCarsPerTrain = {hierarchy = 1, holder = 2},
    DeleteTrain = {hierarchy = 1, holder = 2}, ReorderTrain = {hierarchy = 1, holder = 2},
    SetFrictionMultiplier = {hierarchy = 1, holder = 2}, SetMaterialFlexiColourForTrack = {hierarchy = 1, holder = 2},
    SetRideName = {holder = 1}, SetRideMusic = {holder = 1}, SetNumberOfPassesThroughStation = {holder = 1},
}
local holders = global.setmetatable({}, {__mode = "k"})   -- track holder -> the ride entity it was asked for

local function fmt(n) return global.string.format("%.9g", n) end

local function hex(text)
    return (global.string.gsub(text, ".", function(c) return global.string.format("%02x", global.string.byte(c)) end))
end

local encode

local function encodeScalar(value, ctx)
    local kind = global.type(value)
    if value == nil then return "_" end
    if ctx.refs and ctx.refs[value] then return "@r" .. ctx.refs[value] end
    if ctx.pull and (kind == "userdata" or kind == "table") and made[value] then return ctx.pull(value, made[value]) end
    if ctx.operation ~= nil and value == ctx.operation then return "@op" end
    if kind == "number" then return "n" .. fmt(value) end
    if kind == "boolean" then return value and "b1" or "b0" end
    if kind == "string" then
        global.assert(#value <= 128, "string too long")
        if global.string.match(value, "^[%w_]+$") then return "s" .. value end
        return "x" .. hex(value)
    end
    local okT, p, q = global.pcall(function() return value:GetPos(), value:GetOr() end)
    if okT and p ~= nil and q ~= nil then
        return "t" .. fmt(p:GetX()) .. ":" .. fmt(p:GetY()) .. ":" .. fmt(p:GetZ()) .. ":" .. fmt(q:GetX()) .. ":"
            .. fmt(q:GetY()) .. ":" .. fmt(q:GetZ()) .. ":" .. fmt(q:GetW())
    end
    local ok, x, y, z = global.pcall(function() return value:GetX(), value:GetY(), value:GetZ() end)
    if ok and global.type(x) == "number" then return "v" .. fmt(x) .. ":" .. fmt(y) .. ":" .. fmt(z) end
    global.error("unsupported argument " .. kind)
end

local function plainTable(value, ctx)
    return global.type(value) == "table" and not (ctx.refs and ctx.refs[value])
        and global.rawget(value, "GetX") == nil and global.rawget(value, "GetPos") == nil
end

-- Tables nest (outlines: points with positions); at most 600 values in all.
local function encodeTable(value, ctx, budget)
    local parts = {}
    for k, v in global.pairs(value) do
        global.assert(global.type(k) == "number" or global.string.match(k, "^[%w_]+$"), "bad table key")
        budget.n = budget.n + 1
        global.assert(budget.n <= 600, "table too large")
        parts[#parts+1] = global.tostring(k) .. "=" .. (plainTable(v, ctx) and encodeTable(v, ctx, budget) or encodeScalar(v, ctx))
    end
    return "{" .. global.table.concat(parts, "/") .. "}"
end

encode = function(value, ctx, position)
    if ctx.hierarchyAt and position == ctx.hierarchyAt then return "@h" end
    if ctx.changeListAt and position == ctx.changeListAt then return "@cl" end
    if ctx.operation ~= nil and value == ctx.operation then return "@op" end
    if ctx.groupsAt and ctx.groupsAt[position] and ctx.pull and groups[value] and not (ctx.refs and ctx.refs[value]) then
        return ctx.pull(value, groups[value])
    end
    if ctx.pull and global.type(value) == "table" and made[value] and not (ctx.refs and ctx.refs[value]) then
        return ctx.pull(value, made[value])
    end
    if plainTable(value, ctx) then return encodeTable(value, ctx, {n = 0}) end
    return encodeScalar(value, ctx)
end

-- A part id (renamed scenery, vista points, queue time signs): sent as its object ("p<gid>");
-- the other game takes the part id of its own object.
local function partRef(part)
    global.assert(global.type(part) == "number", "no part")
    local placement = global.api.world.GetWorldAPIs().placement
    global.assert(placement:PlacementPartExists(part), "part gone")
    local gid = entityToGid(placement:PlacementIDToEntityID(part))
    global.assert(gid, "object not shared")
    return "p" .. gid
end

-- A volume (path, pool) by a ray of the editor that hit it; the same ray hits it everywhere.
local function encodeVolume(volume)
    local ray = rays[volume]
    global.assert(ray, "volume without ray")
    return "y" .. fmt(ray[1]) .. ":" .. fmt(ray[2]) .. ":" .. fmt(ray[3]) .. ":" .. fmt(ray[4]) .. ":" .. fmt(ray[5]) .. ":" .. fmt(ray[6])
end

local physicsWorld
local function chunkAt(x, y, z)
    physicsWorld = physicsWorld or global.api.entity.FindEntityByName("MainPhysicsWorld")
    local V = global.require("Vector3")
    local hits = global.api.physics.RayCast(physicsWorld, V:new(x, y + 4, z), V:new(x, y - 4, z), global.api.physics.Flag_Volume, 4) or {}
    local volumes = global.api.world.GetWorldAPIs().volumes
    -- The ray hits the chunk's collision entity; the chunk the editors hand around (multi
    -- select, delete) is the ancestor that carries its own volume id (2 levels up in 26255360).
    for _, hit in global.ipairs(hits) do
        local entity = hit.nEntityID
        for _ = 1, 4 do
            if entity == nil then break end
            local okV, id = global.pcall(function() return volumes:GetVolumeIDFromEntityID(entity, false) end)
            if okV and id ~= nil then return entity end
            local okP, parent = global.pcall(function() return global.api.transform.GetParent(entity) end)
            entity = okP and parent or nil
        end
    end
end

-- A volume chunk by a point where a ray straight down hits exactly this chunk.
local function encodeChunk(chunk)
    local p = global.api.transform.CalculateWorldTransform(chunk):GetPos()
    for _, d in global.ipairs({{0, 0}, {1, 0}, {-1, 0}, {0, 1}, {0, -1}, {2, 2}, {-2, -2}, {2, -2}, {-2, 2}}) do
        local x, z = p:GetX() + d[1], p:GetZ() + d[2]
        if chunkAt(x, p:GetY(), z) == chunk then return "k" .. fmt(x) .. ":" .. fmt(p:GetY()) .. ":" .. fmt(z) end
    end
    global.error("chunk without probe")
end

local decode

local function decodeScalar(text, ctx)
    local tag, body = global.string.sub(text, 1, 1), global.string.sub(text, 2)
    if text == "_" then return nil end
    if text == "@op" then return ctx.operation() end
    if text == "@h" then return ctx.hierarchy() end
    if text == "@cl" then return ctx.hierarchy():GetFullUndoChangeList() end
    if global.string.sub(text, 1, 2) == "@r" then
        local object = ctx.refs[global.tonumber(global.string.sub(text, 3))]
        global.assert(object ~= nil, "unknown reference " .. text)
        return object
    end
    if tag == "n" then
        local n = global.tonumber(body)
        global.assert(n and n == n and global.math.abs(n) < 1e7, "bad number")
        return n
    end
    if tag == "b" then return body == "1" end
    if tag == "s" then global.assert(global.string.match(body, "^[%w_]+$"), "bad word"); return body end
    if tag == "x" then
        global.assert(#body % 2 == 0 and #body <= 256 and global.string.match(body, "^%x*$"), "bad text")
        return (global.string.gsub(body, "%x%x", function(h) return global.string.char(global.tonumber(h, 16)) end))
    end
    if tag == "e" or tag == "q" or tag == "j" then
        local entity = gidToEntity(body)
        global.assert(entity, "unknown object " .. body)
        if tag == "q" then
            local token = raw["ridestation.GetRideStationEditToken"](global.api.world.GetWorldAPIs().ridestation, entity)
            global.assert(token ~= nil, "no station token")
            return token
        elseif tag == "j" then
            local token = raw["flatrides.GetFlatRideEditToken"](global.api.world.GetWorldAPIs().flatrides, entity)
            global.assert(token ~= nil, "no ride token")
            return token
        end
        return entity
    end
    if tag == "p" then
        local entity = gidToEntity(body)
        global.assert(entity, "unknown object " .. body)
        local placement = global.api.world.GetWorldAPIs().placement
        local part = placement:EntityIDToPlacementID(entity)
        global.assert(part ~= nil and placement:PlacementPartExists(part), "no part " .. body)
        return part
    end
    if tag == "o" then
        -- Only a ride gets asked for its track holder: what the game does with anything else is
        -- not known (a wrong number in other calls took the test copy down).
        global.assert(global.string.sub(body, 1, 1) == "F", "not a ride " .. body)
        local entity = gidToEntity(body)
        global.assert(entity, "unknown object " .. body)
        local okR, isRide = global.pcall(function() return global.api.world.GetWorldAPIs().rides:IsRide(entity) end)
        global.assert(okR and isRide == true, "not a ride " .. body)
        local holder = (raw["track.GetTrackHolder"] or global.api.track.GetTrackHolder)(entity)
        global.assert(holder ~= nil, "no track holder")
        return holder
    end
    local numbers = {}
    for field in global.string.gmatch(body, "[^:]+") do
        -- Like "n" above: finite and inside the world. NaN or infinity in a vector would go
        -- straight into the game's terrain and placement calls (security review 2026-11-21).
        local n = global.tonumber(field)
        global.assert(n and n == n and global.math.abs(n) < 1e7, "bad number")
        numbers[#numbers+1] = n
    end
    if tag == "y" and #numbers == 6 then
        local V = global.require("Vector3")
        local _, volume = global.api.world.GetWorldAPIs().volumes:Raycast(V:new(numbers[1], numbers[2], numbers[3]),
            V:new(numbers[4], numbers[5], numbers[6]))
        global.assert(volume ~= nil, "volume not found")
        return volume
    end
    if tag == "k" and #numbers == 3 then
        local chunk = chunkAt(numbers[1], numbers[2], numbers[3])
        global.assert(chunk ~= nil, "chunk not found")
        return chunk
    end
    if tag == "v" and #numbers == 3 then return global.require("Vector3"):new(numbers[1], numbers[2], numbers[3]) end
    if tag == "t" and #numbers == 7 then
        local q = global.require("Quaternion").Identity:WithX(numbers[4]):WithY(numbers[5]):WithZ(numbers[6]):WithW(numbers[7])
        return global.require("TransformQ").FromOrPos(q, global.require("Vector3"):new(numbers[1], numbers[2], numbers[3]))
    end
    global.error("bad argument " .. text)
end

-- Splits at "/" outside of nested braces.
local function splitEntries(text)
    local out, depth, start = {}, 0, 1
    for i = 1, #text do
        local c = global.string.sub(text, i, i)
        if c == "{" then depth = depth + 1
        elseif c == "}" then depth = depth - 1; global.assert(depth >= 0, "bad table")
        elseif c == "/" and depth == 0 then out[#out+1] = global.string.sub(text, start, i - 1); start = i + 1 end
    end
    global.assert(depth == 0, "bad table")
    if start <= #text then out[#out+1] = global.string.sub(text, start) end
    return out
end

decode = function(text, ctx)
    if global.string.sub(text, 1, 1) == "{" then
        global.assert(global.string.sub(text, -1) == "}", "bad table")
        local out = {}
        for _, entry in global.ipairs(splitEntries(global.string.sub(text, 2, -2))) do
            local k, v = global.string.match(entry, "^([%w_]+)=(.+)$")
            global.assert(k, "bad table entry")
            out[global.tonumber(k) or k] = decode(v, ctx)
        end
        return out
    end
    return decodeScalar(text, ctx)
end

local function encodeCall(name, args, ctx, entities)
    local parts = {}
    for i = 1, args.n do
        if ctx.utility and i > 1 and i <= 1 + ctx.utility then
            parts[i] = utilityRef(args[i])
        elseif ctx.volumesAt and ctx.volumesAt[i] then
            parts[i] = encodeVolume(args[i])
        elseif ctx.chunksAt and ctx.chunksAt[i] then
            parts[i] = encodeChunk(args[i])
        elseif ctx.partsAt and ctx.partsAt[i] then
            parts[i] = partRef(args[i])
        elseif entities and entities[i] and args[i] == nil then
            parts[i] = "_"   -- an optional object left out (ScheduleAssignSpecificLocation)
        elseif entities and entities[i] then
            local gid = entityToGid(args[i])
            global.assert(gid, "object not shared")
            parts[i] = "e" .. gid
        elseif ctx.holderAt == i then
            local entity = holders[args[i]]
            if entity == nil then
                local ok, found = global.pcall(global.api.track.GetTrackEntity, args[i])
                entity = ok and found or nil
            end
            local gid = entityToGid(entity)
            global.assert(gid, "ride not shared")
            parts[i] = "o" .. gid
        elseif ctx.stationTokenAt == i then
            local m = made[args[i]]
            local tag = m and TOKEN_TAGS[m.name]
            global.assert(tag, "token not from a station or a flat ride")
            local gid = entityToGid(m.args[1])
            global.assert(gid, "object not shared")
            parts[i] = tag .. gid
        else
            parts[i] = encode(args[i], ctx, i)
        end
    end
    return name .. "(" .. global.table.concat(parts, ",") .. ")"
end

-- A table filled by recorded calls (brush handles): created on replay, then its calls.
local function tableRef(t)
    if not brushHistory[t] then
        -- Handles picked in the select/pinpoint/widget tools: not recorded (yet). Say so.
        emit("sync:unsupported|Wege mit Anfassern bearbeiten")
        global.error("selection not recorded")
    end
    record.n = record.n + 1
    record.refs[t], record.objects[record.n] = record.n, t
    record.calls[#record.calls+1] = "r" .. record.n .. "=@table"
    for _, call in global.ipairs(brushHistory[t] or {}) do
        record.calls[#record.calls+1] = global.string.format(call, "@r" .. record.n)
    end
end

-- A token a recorded call takes: the call that made it goes into the record first (tokens it
-- took itself before it), then the token is a reference like any other result.
pullToken = function(value, entry)
    local text = encodeCall(entry.name, entry.args, {refs = record.refs, pull = pullToken}, entry.entities)
    record.n = record.n + 1
    record.refs[value], record.objects[record.n] = record.n, value
    record.calls[#record.calls+1] = "r" .. record.n .. "=" .. text
    return "@r" .. record.n
end

local function onCall(name, s, self, args, results)
    if s.kind == "immediate" then
        send("!" .. encodeCall(name, args, {stationTokenAt = s.stationToken, holderAt = s.holderAt, partsAt = s.partsAt}, s.entities))
        return
    end
    if s.unsupported then
        emit("sync:unsupported|" .. s.unsupported)
        global.error("not recorded")
    end
    if s.brush then
        -- Every frame of a stroke: kept with its table, recorded when a preview uses it.
        local t = args[s.tables[1]]
        if global.type(t) ~= "table" then return end
        local fields = {}
        for i = 1, args.n do fields[i] = i == s.tables[1] and "%s" or encode(args[i], {}, i) end
        local text = name .. "(" .. global.table.concat(fields, ",") .. ")"
        local history = brushHistory[t] or {}
        brushHistory[t] = history
        if history[#history] ~= text and #history < 2000 then history[#history+1] = text end
        return
    end
    if s.token then
        -- Checked now (an object that is not shared is skipped as before), recorded on use.
        local value = results[1]
        if value == nil then return end
        encodeCall(name, args, {pull = function() return "@r0" end}, s.entities)
        local entry = {name = name, args = args, entities = s.entities}
        if global.type(value) == "number" then
            if not groups[value] then groupCount = groupCount + 1 end
            if groupCount > 500 then groups, groupCount = {}, 1 end
            groups[value] = entry
        else
            made[value] = entry
        end
        return
    end
    -- A delete takes all selected rides into one record; otherwise each edit of a hierarchy
    -- starts its own (several rides moved at once share one).
    local h = s.hierarchy and args[s.hierarchy]
    if s.starts and not demolishing and not (h ~= nil and global.rawequal(record.h, h)) then
        record = newRecord()
        record.h = h
    end
    local composite = s.composite and args[s.composite]
    if composite ~= nil and not record.refs[composite] then
        -- Created by the hierarchy itself (not an API call): recreate it on replay.
        record.n = record.n + 1
        record.refs[composite], record.objects[record.n] = record.n, composite
        if demolishing then
            record.demolish = record.demolish or {}
            record.demolish[record.n] = true
            record.calls[#record.calls+1] = "r" .. record.n .. "=@demolish"
        else
            record.composites = record.composites or {}
            record.composites[record.n] = true
            record.calls[#record.calls+1] = "r" .. record.n .. "=@composite"
        end
    end
    for _, i in global.ipairs(s.tables or {}) do
        local t = args[i]
        if global.type(t) == "table" and not record.refs[t] then tableRef(t) end
    end
    if s.outline and composite ~= nil then
        record.outline = record.outline or {}
        record.outline[record.refs[composite]] = true
    end
    local ctx = {refs = record.refs, hierarchyAt = s.hierarchy, changeListAt = s.changelist,
        volumesAt = s.volumesAt, chunksAt = s.chunksAt, groupsAt = s.groupsAt, utility = s.utility, pull = pullToken,
        holderAt = s.holderAt}
    if s.kind == "operation" then ctx.operation = args[1] end
    local text = encodeCall(name, args, ctx, s.entities)
    local resultType = global.type(results[1])
    if s.kind == "object" and (resultType == "userdata" or resultType == "table") then
        record.n = record.n + 1
        record.refs[results[1]], record.objects[record.n] = record.n, results[1]
        text = "r" .. record.n .. "=" .. text
    end
    if s.kind == "changelist" then
        local entry = {calls = {text}, objects = {}}
        if results[1] ~= nil then byChangeList[results[1]] = entry end
        return
    end
    -- Editors repeat setters on the same object every frame; only the latest counts.
    local target = args[1] ~= nil and record.refs[args[1]]
    if s.kind == "object" and target and not s.starts then
        record.slots = record.slots or {}
        local slot = name .. "@" .. target
        if record.slots[slot] then record.calls[record.slots[slot]] = text; return end
        record.slots[slot] = #record.calls + 1
    end
    record.calls[#record.calls+1] = text
end

local function wrap(apis, key, method, s)
    local target = apis[key]
    local original = target and target[method]
    if global.type(original) ~= "function" then return false end
    local name = key .. "." .. method
    raw[name], spec[name] = original, s
    target[method] = function(self, ...)
        local results = global.table.pack(original(self, ...))
        if not isOurs() then
            local ok, failure = global.pcall(onCall, name, s, self, global.table.pack(...), results)
            if not ok then skipped(name, failure) end
        end
        return global.table.unpack(results, 1, results.n)
    end
    return true
end

function Replay.Init(logger, oursFunction, sender, toGid, fromGid, toUtility, fromUtility)
    emit = logger
    isOurs = oursFunction or isOurs
    send = sender or send
    entityToGid = toGid or entityToGid
    gidToEntity = fromGid or gidToEntity
    utilityRef, resolveUtility = toUtility, fromUtility
end

-- The game's own function behind a recorded one ("attractions.OpenAttraction"), for calls
-- that only make this game match the host (state.lua) and must not go out as the player's.
function Replay.Raw(name) return raw[name] end

function Replay.Install()
    if installed then return end
    local apis = global.api.world.GetWorldAPIs()
    local count = 0
    local function try(key, method, s)
        local ok, wrapped = global.pcall(wrap, apis, key, method, s)
        if ok and wrapped then count = count + 1 end
    end
    for key, methods in global.pairs(OPERATION_METHODS) do
        for _, method in global.ipairs(methods) do try(key, method, {kind = "operation"}) end
    end
    for key, methods in global.pairs(CHANGELIST_METHODS) do
        for _, method in global.ipairs(methods) do try(key, method, {kind = "changelist"}) end
    end
    for key, methods in global.pairs(OBJECT_METHODS) do
        for method, s in global.pairs(methods) do
            local set, groupSet
            if s.entities then set = {}; for _, i in global.ipairs(s.entities) do set[i] = true end end
            if s.groups then groupSet = {}; for _, i in global.ipairs(s.groups) do groupSet[i] = true end end
            try(key, method, {kind = "object", hierarchy = s.hierarchy, starts = s.starts, composite = s.composite,
                changelist = s.changelist, token = s.token, groupsAt = groupSet, entities = set, tables = s.tables,
                brush = s.brush, outline = s.outline, unsupported = s.unsupported})
        end
    end
    for key, methods in global.pairs(IMMEDIATE_METHODS) do
        for method, entities in global.pairs(methods) do
            local set, partSet = {}, nil
            for _, i in global.ipairs(entities) do set[i] = true end
            if entities.parts then partSet = {}; for _, i in global.ipairs(entities.parts) do partSet[i] = true end end
            try(key, method, {kind = "immediate", entities = set, partsAt = partSet, guard = entities.guard})
        end
    end
    for key, methods in global.pairs(IMMEDIATE_STATION_TOKEN) do
        for method, at in global.pairs(methods) do try(key, method, {kind = "immediate", entities = {}, stationToken = at}) end
    end
    -- api.track: a module of functions without self (the game calls them as api.track.X(...)
    -- every time, so a wrapper in the table is seen). GetTrackHolder notes which ride a holder is.
    global.pcall(function()
        local track = global.api.track
        if global.type(track) ~= "table" then return end
        local get = track.GetTrackHolder
        if global.type(get) == "function" and not raw["track.GetTrackHolder"] then
            raw["track.GetTrackHolder"] = get
            track.GetTrackHolder = function(entity, ...)
                local holder = get(entity, ...)
                if holder ~= nil and global.type(entity) == "number" then global.pcall(function() holders[holder] = entity end) end
                return holder
            end
        end
        for method, s in global.pairs(TRACK_METHODS) do
            local name = "track." .. method
            local original = track[method]
            if global.type(original) == "function" and not raw[name] then
                local sp = s.hierarchy and {kind = "object", hierarchy = s.hierarchy, starts = true, holderAt = s.holder}
                    or {kind = "immediate", entities = {}, holderAt = s.holder}
                raw[name], spec[name] = function(_, ...) return original(...) end, sp
                track[method] = function(...)
                    local results = global.table.pack(original(...))
                    if not isOurs() then
                        local ok, failure = global.pcall(onCall, name, sp, nil, global.table.pack(...), results)
                        if not ok then skipped(name, failure) end
                    end
                    return global.table.unpack(results, 1, results.n)
                end
                count = count + 1
            end
        end
    end)
    -- The path tool finds the volume under the cursor with volumes:Raycast; keep the ray.
    global.pcall(function()
        local volumes = apis.volumes
        local original = volumes.Raycast
        if global.type(original) ~= "function" then return end
        volumes.Raycast = function(self, start, dir, ...)
            local results = global.table.pack(original(self, start, dir, ...))
            local volume = results[2]
            if volume ~= nil and not isOurs() then
                global.pcall(function()
                    if not rays[volume] then rayCount = rayCount + 1 end
                    if rayCount > 4000 then rays, rayCount = {}, 1 end
                    rays[volume] = {start:GetX(), start:GetY(), start:GetZ(), dir:GetX(), dir:GetY(), dir:GetZ()}
                end)
            end
            return global.table.unpack(results, 1, results.n)
        end
        count = count + 1
    end)
    -- Hierarchy methods: userdata methods on a table all hierarchies share. The game swaps
    -- that table after a park finished loading (seen in game: wrappers made at our install
    -- were gone later), so every new hierarchy is checked and gets the wrappers if needed.
    local set = function(list)
        if not list then return nil end
        local out = {}
        for _, i in global.ipairs(list) do out[i] = true end
        return out
    end
    for method, s in global.pairs(HIER_METHODS) do
        local name = "hier." .. method
        spec[name] = {kind = "object", hierarchy = s.hierarchy, composite = s.composite, starts = s.starts,
            volumesAt = set(s.volumes), chunksAt = set(s.chunks), utility = s.utility}
        -- Replay calls the method on its own hierarchy (our wrapper skips it there: ours()).
        raw[name] = function(_, h, ...) return h[method](h, ...) end
        count = count + 1
    end
    local function installHier(index)
        if global.type(index) ~= "table" or hierWrapped[index] then return end
        hierWrapped[index] = true
        for method in global.pairs(HIER_METHODS) do
            local original = index[method]
            if global.type(original) == "function" then
                local name, full = "hier." .. method, spec["hier." .. method]
                index[method] = function(self, ...)
                    local results = global.table.pack(original(self, ...))
                    if not isOurs() then
                        local ok, failure = global.pcall(onCall, name, full, nil, global.table.pack(self, ...), results)
                        if not ok then skipped(name, failure) end
                    end
                    return global.table.unpack(results, 1, results.n)
                end
            end
        end
        emit("replay:hierarchy-hooks")
    end
    global.pcall(function()
        local editors = apis.editors
        local create = editors.CreateUndoOperationsHierarchy
        editors.CreateUndoOperationsHierarchy = function(self, ...)
            local results = global.table.pack(create(self, ...))
            global.pcall(function() installHier(global.getmetatable(results[1]).__index) end)
            return global.table.unpack(results, 1, results.n)
        end
        installHier(global.getmetatable(editors:CreateUndoOperationsHierarchy()).__index)
    end)
    -- Deleting a selection (select mode, multi-select, Delete key in a placement mode): the
    -- game moves each flat ride into a "demolish only" composite. Mark that time so the
    -- composite is recreated as one on replay.
    local okU, SceneryUtils = global.pcall(global.require, "Editors.Scenery.Utils.SceneryUtils")
    if okU and global.type(SceneryUtils) == "table" and global.type(SceneryUtils.DeleteMultiSelection_Core) == "function" then
        local core = SceneryUtils.DeleteMultiSelection_Core
        -- No pcall here: the game's delete may wait for requests (coroutine yield). If it
        -- fails, the preview that follows any edit ends the demolition mark as well.
        local function done(...) demolishing = false; return ... end
        SceneryUtils.DeleteMultiSelection_Core = function(...)
            if not isOurs() then record, demolishing = newRecord(), true end
            return done(core(...))
        end
        count = count + 1
    end
    installed = true
    emit("replay:installed|" .. count)
end

-- Local preview started: the current record (and later calls to it) belong to it.
function Replay.OnPreview(changeList, token)
    demolishing = false
    if token == nil then return end
    local direct = byChangeList[changeList]
    if direct then byToken[token] = direct
    elseif #record.calls > 0 then
        byToken[token] = record
        -- Calls after this point were made while the preview ran (paths reshape live).
        record.previewAt = record.previewAt or #record.calls
    end
end

-- A batch longer than one session line goes as parts: ~<id>.<i>.<n>~<text>.
function Replay.Split(batch)
    if #batch <= PART_SIZE then return {batch} end
    partSerial = partSerial + 1
    local id = global.tostring(partSerial) .. "x" .. global.tostring(global.math.random(1, 999999))
    local out, n = {}, global.math.ceil(#batch / PART_SIZE)
    for i = 1, n do
        out[i] = "~" .. id .. "." .. i .. "." .. n .. "~" .. global.string.sub(batch, (i - 1) * PART_SIZE + 1, i * PART_SIZE)
    end
    return out
end

-- Puts parts together; returns the whole batch once the last part is in, else nil.
local function assemble(batch)
    local id, i, n, text = global.string.match(batch, "^~([%w]+)%.(%d+)%.(%d+)~(.*)$")
    if not id then return batch end
    i, n = global.tonumber(i), global.tonumber(n)
    global.assert(n and n >= 1 and n <= 40 and i >= 1 and i <= n, "bad part")
    local entry = partsIn[id] or {n = n, got = 0, parts = {}}
    partsIn[id] = entry
    if not entry.parts[i] then entry.parts[i], entry.got = text, entry.got + 1 end
    if entry.got < entry.n then return nil end
    partsIn[id] = nil
    return global.table.concat(entry.parts)
end

function Replay.Remap(oldToken, newToken)
    if byToken[oldToken] then byToken[newToken], byToken[oldToken] = byToken[oldToken], nil end
end

local function finish(token)
    local rec = byToken[token]
    byToken[token] = nil
    if rec == record then record = newRecord() end
    return rec
end

function Replay.OnCancel(token) finish(token) end

-- Local preview committed: returns the batch to send (or nil) and the DLC its rides need.
function Replay.OnCommit(token)
    local rec = finish(token)
    if not rec or #rec.calls == 0 then return nil, 0 end
    local need = 0
    for n, object in global.pairs(rec.objects) do
        if rec.composites and rec.composites[n] then need = Dlc.Or(need, Dlc.Need(object)) end
    end
    -- Objects positioned directly by the editor (path end point): the editor moves them
    -- before its setters recompute the shape, so the position goes right after creation.
    local positions, placed = {}, {}
    for n, object in global.pairs(rec.objects) do
        if rec.demolish and rec.demolish[n] then
            -- The game destroys the demolition composite once the rides are in it.
            placed[#placed+1] = "@r" .. n .. ".Destroy()"
        elseif rec.composites and rec.composites[n] then
            -- Composites (rides) are placed with their rotation, after their content is added.
            local ok, transform = global.pcall(function() return object:GetTransform() end)
            -- Stamps and pools: the editor puts the origin into the middle of the outline first.
            if rec.outline and rec.outline[n] then placed[#placed+1] = "@r" .. n .. ".SetCompositeOriginToOBBCentre()" end
            if ok and transform ~= nil then placed[#placed+1] = "@r" .. n .. ".SetTransform(" .. encodeScalar(transform, {}) .. ")" end
        else
            local ok, position = global.pcall(function() return object:GetPosition() end)
            if ok and position ~= nil then positions[n] = "@r" .. n .. ".SetPosition(" .. encodeScalar(position, {}) .. ")" end
        end
    end
    local calls = {}
    local live = rec.previewAt and global.next(positions) ~= nil
    for i, c in global.ipairs(rec.calls) do
        calls[#calls+1] = c
        local created = global.tonumber(global.string.match(c, "^r(%d+)="))
        if created and positions[created] and not live then calls[#calls+1] = positions[created] end
        if live and i == rec.previewAt then calls[#calls+1] = "@preview" end
    end
    if live then
        if rec.previewAt == 0 then global.table.insert(calls, 1, "@preview") end
        for _, p in global.pairs(positions) do calls[#calls+1] = p end
    end
    for _, p in global.ipairs(placed) do calls[#calls+1] = p end
    local batch = global.table.concat(calls, ";")
    if #batch > MAX_BATCH then emit("replay:batch-too-large|" .. #batch); return nil, need end
    return batch, need
end

local function splitArgs(text)
    local list = {}
    if text ~= "" then for field in global.string.gmatch(text, "[^,]+") do list[#list+1] = field end end
    return list
end

-- Replays one or more batches. commit(changeList) previews and commits a change list;
-- begin(changeList) only starts the preview and finish(preview) waits and commits it.
-- progress.done (optional) = how many of the batches are committed already, also when a later
-- one fails: the caller must not apply those again.
function Replay.Apply(batches, commit, begin, finish, progress)
    local apis = global.api.world.GetWorldAPIs()
    local hierarchy, operation, livePreview, volumeBlock, usedVolumes
    local function getHierarchy()
        hierarchy = hierarchy or apis.editors:CreateUndoOperationsHierarchy()
        return hierarchy
    end
    local function getOperation()
        operation = operation or getHierarchy():GetTerrainEditOperation()
        return operation
    end
    local whole, ends = {}, {}   -- ends[k]: the line of batches that completed whole[k]
    for index, batch in global.ipairs(batches) do
        local done = assemble(batch)
        if done then whole[#whole+1] = done; ends[#whole] = index end
    end
    local built = {}   -- composites made here (rides): checked for DLC before any commit
    local function flush(upTo)
        if volumeBlock then hierarchy:EndVolumeModificationsBlock() end
        -- A ride from a DLC this game does not own is never committed (dlc.lua).
        Dlc.AssertOwned(built)
        -- Paths: the editor lets terrain follow the path only at commit (TryCommitPreview).
        if usedVolumes then hierarchy:SetPerformTerrainModificationsModifyVolumes(true) end
        if livePreview then finish(livePreview)
        elseif hierarchy then commit(hierarchy:GetFullUndoChangeList()) end
        hierarchy, operation, livePreview, volumeBlock, usedVolumes, built = nil, nil, nil, false, false, {}
        if progress then progress.done = upTo end
    end
    for k, batch in global.ipairs(whole) do
        -- A batch with a live preview of its own (a path, a ride gate) cannot share the change
        -- list of the batches before it: those are committed first. Three paths in one run used
        -- to fail on the second preview marker, and the whole run was dropped (test copy 2.4.0).
        if hierarchy and global.string.find(batch, "@preview", 1, true) then flush(ends[k - 1]) end
        local ctx = {refs = {}, hierarchy = getHierarchy, operation = getOperation}
        for text in global.string.gmatch(batch, "[^;]+") do
            local objectRef, objectMethod, objectArgs = global.string.match(text, "^@r(%d+)%.([%w_]+)%((.*)%)$")
            local compositeRef = global.string.match(text, "^r(%d+)=@composite$")
            local demolishRef = global.string.match(text, "^r(%d+)=@demolish$")
            local tableRefN = global.string.match(text, "^r(%d+)=@table$")
            if tableRefN then
                ctx.refs[global.tonumber(tableRefN)] = {}
            elseif compositeRef then
                local composite = getHierarchy():CreateCompositeObject({})
                ctx.refs[global.tonumber(compositeRef)] = composite
                built[#built+1] = composite
            elseif demolishRef then
                ctx.refs[global.tonumber(demolishRef)] = getHierarchy():CreateCompositeObject({bDemolishOnly = true})
            elseif text == "@preview" then
                global.assert(begin and not livePreview, "unexpected preview marker")
                Dlc.AssertOwned(built)
                if volumeBlock then getHierarchy():EndVolumeModificationsBlock(); volumeBlock = false end
                livePreview = begin(getHierarchy():GetFullUndoChangeList())
            elseif objectRef then
                global.assert(objectMethod == "SetPosition" or objectMethod == "SetTransform" or objectMethod == "Destroy"
                    or objectMethod == "SetCompositeOriginToOBBCentre", "object method")
                local object = ctx.refs[global.tonumber(objectRef)]
                global.assert(object ~= nil, "unknown reference")
                local values = {}
                for i, a in global.ipairs(splitArgs(objectArgs)) do values[i] = decode(a, ctx) end
                -- Live edits of volume objects (gate joins) happen inside a modifications block.
                local block = livePreview and usedVolumes
                if block then getHierarchy():BeginVolumeModificationsBlock() end
                object[objectMethod](object, global.table.unpack(values))
                if block then getHierarchy():EndVolumeModificationsBlock() end
            else
                local immediate = global.string.sub(text, 1, 1) == "!"
                if immediate then text = global.string.sub(text, 2) end
                local resultRef, rest = global.string.match(text, "^r(%d+)=(.+)$")
                if resultRef then text = rest end
                local name, argText = global.string.match(text, "^([%w_]+%.[%w_]+)%((.*)%)$")
                global.assert(name and raw[name], "unknown call " .. global.tostring(text))
                local key = global.string.match(name, "^([%w_]+)%.")
                local args = splitArgs(argText)
                local utility = spec[name] and spec[name].utility
                if not utility and (key == "volumes" or key == "hier")
                    and not volumeBlock and not livePreview then
                    -- Same frame the path editor builds around its calls (VolumeEditHelper.BeginPreview).
                    local h = getHierarchy()
                    h:BeginVolumeModificationsBlock()
                    h:SetPerformTerrainModificationsModifyVolumes(false)
                    raw["gameterrain.SetTerrainEditOpCollisionFlags"](apis.gameterrain, getOperation(), true, false, false, false, true, true)
                    volumeBlock, usedVolumes = true, true
                end
                local values = {}
                if utility then
                    global.assert(not immediate and not resultRef and args[1] == "@h"
                        and global.table.concat(args, ",") == argText, "bad utility call")
                    global.assert(utility == 1 and #args == 2 or utility == 2 and #args == 4
                        and (args[4] == "b0" or args[4] == "b1"), "bad utility arguments")
                    values[1], values[2] = getHierarchy(), resolveUtility(args[2])
                    if utility == 2 then
                        values[3], values[4] = resolveUtility(args[3]), args[4] == "b1"
                        local infra = apis.infrastructure
                        global.assert(values[2] ~= values[3] and
                            ((infra:IsUtilityType(values[2], 1) and infra:IsUtilityType(values[3], 1))
                            or (infra:IsUtilityType(values[2], 2) and infra:IsUtilityType(values[3], 2))),
                            "incompatible utility endpoints")
                    end
                else
                    for i, a in global.ipairs(args) do values[i] = decode(a, ctx) end
                end
                local guard = spec[name] and spec[name].guard
                local okG, fits, result = true, true, nil
                if guard then okG, fits = global.pcall(GUARDS[guard], apis, values) end
                if not (okG and fits) then
                    emit("replay:refused|" .. name)
                else
                    local block = livePreview and usedVolumes and not immediate
                    if block then getHierarchy():BeginVolumeModificationsBlock() end
                    result = raw[name](apis[key], global.table.unpack(values, 1, #args))
                    if block then getHierarchy():EndVolumeModificationsBlock() end
                    if resultRef then ctx.refs[global.tonumber(resultRef)] = result end
                end
                if name == "volumes.CreateMoveObjectForVolumeSpline" then
                    -- The editor sets this on the hierarchy directly (not an API call).
                    global.pcall(function() getHierarchy():SetErrorOnPathMergeUnchangedModifyVolumes(not values[6]) end)
                end
                if (spec[name] or {}).kind == "changelist" then Dlc.AssertOwned(built); commit(result) end
            end
        end
    end
    flush(#batches)
end

function Replay.Stop() record, byToken = newRecord(), {} end

Replay._encode, Replay._decode = encode, decode
return Replay
