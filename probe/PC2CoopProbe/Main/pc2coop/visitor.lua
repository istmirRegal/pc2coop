-- Original MIT code. Visitor mode: a player walks through the park as a guest.
--
-- Third person (default): a figure (a guest built from the game's guest models and
-- animations, figure.lua; a guest statue where that is not possible) moved by
-- our own controller - WASD relative to the camera, Shift to run, a physics ray against
-- buildings/props/rides so the figure does not walk through things, the ground below from
-- terrain, paths and platforms. The game's "Avatar" camera follows it: it takes a change
-- source (GetFocusPoints, GetRotation ...) and smooths behind the figure.
-- First person (fallback, or when the figure prefab is missing): the game's "Walking" camera.
--
-- Keys come from the DLL while visitor mode is on (Tab back to building, T held: emote wheel,
-- E: use the entrance in front, V: first/third person, 1-6 in the wheel); with mouse look the DLL keeps the cursor in the
-- middle and sends its travel, which turns the camera.
-- Riding along uses the game's ride camera (GamefaceCameraSettings -> FirstPersonRide); the
-- guest view the game's VisitorCamera mode. The others see the visitor through presence:
-- activity text and, in their game, the same figure at the visitor's feet (viz.lua).
local global = _G
local Visitor = {}

-- Fallback figure when no guest figure can be built (figure.lua): a guest statue of the park
-- scenery. NOT peep_avatar_startscreen: that one crashes the game in a park (tested 1.12.0).
Visitor.FIGURE = "my_stoneguests_01_game"
Visitor.FIGURE_YAW = global.math.pi / 2   -- the statue looks along -x; turn it to the walking direction
Visitor.EMOTES = {"wave", "cheer", "laugh", "up", "down", "sick"}

local EYE = 1.65               -- WalkingCamera.Height of the game
local WALK, RUN = 3.2, 7.5     -- metres per second
-- Smooth steering (P6 finding A11: abrupt): how fast speed and facing follow the keys, per
-- second; the gait follows the real speed, with a margin so it does not flicker.
local ACCEL, DECEL, TURN = 9, 12, 10
local vel = {x = 0, z = 0}      -- metres per frame
-- Space: a hop of the figure (owner's test 2026-11-22); lift above the ground in metres.
local lift, jumpVel = 0, nil
local JUMP, GRAVITY = 4.2, 12   -- metres per second, metres per second squared
local savedRotate = nil          -- the camera's Q/E bindings while they are muted
local muteRotate                 -- defined below Visitor.Start's helpers
-- One table for every module context (shared.lua); a stand-in where it is missing (tests).
local okShared, shared = global.pcall(global.require, "pc2coop.shared")
if not okShared or global.type(shared) ~= "table" then shared = {} end
local STEP = 0.6               -- highest step the figure climbs
local active = false
local mode = "third"           -- "third" or "first"
local preferred = "third"
local riding = nil             -- {key, name, first} while on a ride (first: boarded in the game's walk)
local guestView = false        -- the game's visitor camera: looking over a guest's shoulder
local rideStarted = 0
local startedAt = 0
local frames = 0
local lastList, listFrame = {}, -1000
local net = function() end     -- DLL command
local onEmote = function() end
local pos = nil                -- feet of the figure (third person): {x, y, z}
local facing = 0               -- radians around Y
local figure = nil             -- {fig = figure.lua instance} or the statue {entity, token, ready}
local ownLook, ownHex = nil, nil   -- look (figure.lua) and colour of this player
local gait = "idle"            -- idle, walk or run
local emote = nil              -- {kind, frame}: the figure plays it while standing
local EMOTE_FRAMES = 240
local shopMenu = nil           -- {entity, items} while the buy list of a shop is open (shop.lua)
local meal = nil               -- {kind = "eat"/"drink", frame}: the figure eats while walking
local MEAL_FRAMES = 1200
local toFigure = nil           -- frame we left the game's walk for the figure (camera follows)
local pendingYaw = 0
local wheel = nil              -- {x, y, selected} while T is held
local listOpen = false         -- the rides panel (F): the mouse is free while it is open
local lastNet = -1000
local physicsWorld
local testKeys = nil           -- QA: {binding = true} instead of the keyboard
local walkCheck = nil          -- {frame, still, logged, stuck, at} while in the game's walk (checkWalk)

local function apis() return global.api.world.GetWorldAPIs() end
local function camera() return apis().CameraModeManager end
local function cameraMode() return global.tostring(camera():GetCurrentModeName()) end
local function V(x, y, z) return global.require("Vector3"):new(x, y, z) end

local function uiMode()
    local ok, name = global.pcall(function()
        local BaseUIMode = global.require("Editors.Shared.BaseUIMode")
        return apis().UIModeHelperComponent:GetCurrentModeName(BaseUIMode.GetModeHelperEntity())
    end)
    return ok and global.tostring(name) or "?"
end

local log = function() end      -- diagnostic log line (session's emit)
function Visitor.Init(netCommand, emote, logger)
    net = netCommand or net
    onEmote = emote or onEmote
    log = logger or log
end

-- This player's look (figure.lua) and colour, for the own figure.
function Visitor.SetLook(look, hex) ownLook, ownHex = look, hex end

local function Figure() return global.require("pc2coop.figure") end
local function ownsEntity(entity)
    if not figure then return false end
    if figure.fig then return figure.fig:Owns(entity) end
    return entity == figure.entity
end

function Visitor.Active() return active end
function Visitor.Riding() return riding end
function Visitor.GuestView() return guestView end
function Visitor.View() return mode end
function Visitor.Wheel() return wheel end

-- Ground below (x, z) near the height y: terrain, paths, platforms and bridges, pool floors.
-- Water is no ground (owner's test 2026-11-22, twice: the figure walked on it). A pool has a
-- walk surface of the guests on its water (a nav part with IsWater, the game's VisitorCamera
-- skips it the same way); its floor is under it (physics Flag_Volume, VisitorCamera.GetPoolBottom).
-- In deep water the figure floats with the head out (SWIM below the surface) and climbs out
-- at the edge (swimming is set while it floats).
local SWIM = 1.3
local swimming = false
local function groundAt(x, y, z)
    local best, water
    local reach = STEP + (swimming and SWIM or 0)
    local function take(h) if h and h <= y + reach and (not best or h > best) then best = h end end
    local function wet(h) if h and (not water or h > water) then water = h end end
    global.pcall(function()
        local terrain = apis().voxelterrain
        local top = y + 3
        local d = terrain:RayCast(terrain:GetPrimaryVoxelTerrainEntityID(), V(x, top, z), V(0, -1, 0), 200)
        if d then take(top - d) end
    end)
    global.pcall(function()
        local top = y + 3
        local okPart, part, at = global.pcall(function() return apis().volumes:GetNavPartFromRay(V(x, top, z), V(0, -1, 0)) end)
        local onWater = false
        if okPart and part and at then
            global.pcall(function() onWater = part:IsWater() == true end)
            if onWater then wet(at:GetY()) end
        end
        -- The same walk surface by distance: not taken where it is the water's.
        local d = apis().volumes:Raycast(V(x, top, z), V(0, -1, 0))
        if d and not (onWater and global.math.abs(top - d - at:GetY()) < 0.12) then take(top - d) end
    end)
    global.pcall(function()
        physicsWorld = physicsWorld or global.api.entity.FindEntityByName("MainPhysicsWorld")
        local ph = global.api.physics
        local hits = ph.RayCast(physicsWorld, V(x, y + 2, z), V(x, y - 30, z), ph.Flag_Building | ph.Flag_Prop, 4) or {}
        for _, hit in global.ipairs(hits) do
            local p = hit.vPos or hit.vPosition or hit.vHitPos
            if p and not ownsEntity(hit.nEntityID) then take(p:GetY()) end
        end
        -- Water of the landscape (lakes), where the game has it as physics.
        if ph.Flag_Water then
            local top = ph.RayCast(physicsWorld, V(x, y + 3, z), V(x, y - 30, z), ph.Flag_Water, 1) or {}
            local p = top[1] and (top[1].vPos or top[1].vPosition)
            if p then wet(p:GetY()) end
        end
        if water and ph.Flag_Volume then
            local floor = ph.RayCast(physicsWorld, V(x, water - 0.05, z), V(x, water - 5, z), ph.Flag_Volume, 1) or {}
            local p = floor[1] and (floor[1].vPos or floor[1].vPosition)
            if p then take(p:GetY()) end
        end
    end)
    if water and best and water - best > SWIM and water - SWIM <= y + reach then
        return water - SWIM, true
    end
    return best, false
end

-- Something solid between a and b? Rays above the climbable step, at the hip and at the head,
-- and two at the hip beside the body (owner's test 2026-11-22: some objects had no collision -
-- trees, a ride's and a track's scenery have flags of their own; one ray in the middle went past
-- lamp posts and trunks).
local SOLID = {"Flag_Building", "Flag_Prop", "Flag_Ride", "Flag_Track", "Flag_TrackHull", "Flag_Tree",
    "Flag_FlatRideScenery", "Flag_TrackScenery"}
local function blocked(ax, ay, az, bx, bz)
    local ok, hit = global.pcall(function()
        physicsWorld = physicsWorld or global.api.entity.FindEntityByName("MainPhysicsWorld")
        local ph = global.api.physics
        local flags = 0
        for _, name in global.ipairs(SOLID) do flags = flags | (global.math.tointeger(ph[name]) or 0) end
        local dx, dz = bx - ax, bz - az
        local len = global.math.sqrt(dx * dx + dz * dz)
        if len < 1e-4 then return false end
        local reach = 0.45 / len
        local sx, sz = -dz / len * 0.25, dx / len * 0.25   -- a quarter metre to the side
        local rays = {{0, STEP + 0.1}, {0, 0.9}, {0, 1.6}, {1, 0.9}, {-1, 0.9}}
        for _, r in global.ipairs(rays) do
            local ox, oz, h = sx * r[1], sz * r[1], r[2]
            local hits = ph.RayCast(physicsWorld, V(ax + ox, ay + h, az + oz), V(bx + dx * reach + ox, ay + h, bz + dz * reach + oz), flags, 4) or {}
            for _, found in global.ipairs(hits) do
                if not ownsEntity(found.nEntityID) then return true end   -- not the own figure
            end
        end
        return false
    end)
    return ok and hit
end

local function rotationY(angle)
    local Q = global.require("Quaternion")
    return Q.Identity:WithX(0):WithY(global.math.sin(angle / 2)):WithZ(0):WithW(global.math.cos(angle / 2))
end

local function placeFigure()
    if not figure or not pos then return end
    if figure.fig then
        local state = gait
        if gait == "walk" and meal and frames - meal.frame < MEAL_FRAMES then state = "walk" .. meal.kind
        elseif gait == "idle" and emote and frames - emote.frame < EMOTE_FRAMES then state = emote.kind end
        global.pcall(function() figure.fig:Place(pos.x, pos.y + lift, pos.z, facing, state) end)
        return
    end
    global.pcall(function()
        local E, X = global.api.entity, global.api.transform
        if not figure.ready then
            if not (E.HaveRequestsCompleted(figure.token) and X.HasTransform(figure.entity)) then return end
            figure.ready = true
        end
        X.SetTransform(figure.entity, global.require("TransformQ").FromOrPos(rotationY(facing + Visitor.FIGURE_YAW), V(pos.x, pos.y + lift, pos.z)))
    end)
end

local function dropFigure()
    if figure and figure.fig then global.pcall(function() figure.fig:Destroy() end)
    elseif figure then global.pcall(global.api.entity.DestroyEntity, figure.entity) end
    figure = nil
end

local function spawnFigure()
    local okF, made = global.pcall(function()
        local F = Figure()
        if not F.Available() then return nil end
        local fig = F.New(ownLook or F.OwnLook(), ownHex)
        fig:Warm()
        return fig
    end)
    if okF and made then figure = {fig = made}; return true end
    local ok, entity, token = global.pcall(function()
        local E = global.api.entity
        if not E.FindPrefab(Visitor.FIGURE) then return nil end
        local t = E.CreateRequestCompletionToken()
        local TQ, Q = global.require("TransformQ"), global.require("Quaternion")
        return E.InstantiatePrefab(Visitor.FIGURE, nil, t, TQ.FromOrPos(Q.Identity, V(pos.x, pos.y, pos.z))), t
    end)
    if ok and entity then figure = {entity = entity, token = token, ready = false} end
    return figure ~= nil
end

local function head() return V(pos.x, pos.y + 1.6, pos.z) end

-- The game's Avatar camera behind the figure; it follows GetFocusPoints and turns by GetRotation.
local function avatarCamera()
    local source = {}
    function source.GetFocusPoints() local h = head(); return h, h end
    function source.GetRotation() local r = pendingYaw; pendingYaw = 0; return r end
    function source.GetZoomRequest() return nil, nil end
    function source.NotifyOfMouseInput() end
    camera():RequestMode("Avatar", {vTarget = head(), vOffset = V(0, 1.6, -5), nZoomMin = 2.5, nZoomMax = 14,
        nPitchMin = -1.3, nPitchMax = 0.35, tChangeSource = source})
end

local function walk()
    camera():RequestMode("Walking", {bCursor = false})
end

local function startThird()
    -- where the player looks (the placement focus is (0,0,0) without a tool)
    local ok, focus = global.pcall(function() return global.require("pc2coop.world").FocusPoint() end)
    if not ok or not focus then ok, focus = global.pcall(function() return camera():GetPlacementFocusPos() end) end
    if not ok or not focus then return false end
    pos = {x = focus:GetX(), y = focus:GetY(), z = focus:GetZ()}
    pos.y = groundAt(pos.x, pos.y + 2, pos.z) or pos.y
    if not spawnFigure() then pos = nil; return false end
    local okC = global.pcall(avatarCamera)
    if not okC then dropFigure(); pos = nil; return false end
    return true
end

-- The mouse pointer while mouse look holds it in the middle (owner's test 2026-11-22, twice: still
-- to be seen). The game draws its own pointer, so ShowCursor and WM_SETCURSOR of the DLL did not
-- reach it. It is hidden the way the game hides it while turning its camera: a request at its UI
-- manager (Interfaces.IUIManager HideCursor, priority Camera; tested in the test copy), released
-- when mouse look ends.
local hideRequest = nil
local function hidePointer(hide)
    if hide and not hideRequest then
        global.pcall(function()
            local IUI = global.require("Interfaces.IUIManager")
            local manager = global.api.game.GetEnvironment():RequireInterface("Interfaces.IUIManager")
            hideRequest = manager:HideCursor(IUI.Priority_Camera, "pc2coop visitor mouse look")
        end)
    elseif not hide and hideRequest then
        local request = hideRequest
        hideRequest = nil
        global.pcall(function() request:Release() end)
    end
end
Visitor._PointerHidden = function() return hideRequest ~= nil end   -- test seam

-- Mouse look: the figure's camera turns with the mouse. Off on a ride, in the game's own walk
-- (it turns itself), with the rides list, a shop's list or the multiplayer window open.
local function mouseLook()
    return active and not riding and not guestView and not listOpen and not shopMenu and shared.windowOpen ~= true
end

local function keepInput()
    local look = mouseLook()
    hidePointer(look)
    if frames - lastNet >= 60 then
        lastNet = frames
        -- The emote wheel picks its wedge by the mouse travel the DLL sends in mouse look; with
        -- mouse look off there was no travel, so no emote was ever chosen (owner's test 2026-11-22).
        net("visitor|1|" .. (look and "1" or "0"))
    end
end

-- Leave every tool, then walk from where the camera looks. view: "third" or "first".
function Visitor.Start(view)
    if view == "first" or view == "third" then preferred = view end
    global.pcall(function() global.require("Editors.Shared.BaseUIMode").SetNewMode("Select") end)
    mode = "first"
    local native = false   -- first person is the game's own walk (VisitorCamera)
    if preferred == "third" and startThird() then mode = "third"
    elseif preferred == "first" then native = true
    else walk() end
    active, riding, guestView, wheel, startedAt = true, nil, false, nil, frames
    lastNet = -1000
    keepInput()
    muteRotate(true)
    if native then Visitor.WatchGuest() end
    return true
end

-- Q and E turn the game's camera; while visiting they only distracted (owner's test 2026-11-22).
-- The bindings point to a name nothing is bound to (InputManager then says "not pressed", tested
-- in the test copy) and come back when the visit ends.
muteRotate = function(mute)
    global.pcall(function()
        local keys = camera():GetKeyBindings()
        if global.type(keys) ~= "table" then return end
        if mute and not savedRotate then
            savedRotate = {keys.RotateLeft, keys.RotateRight}
            keys.RotateLeft, keys.RotateRight = "PC2Coop_NoKey", "PC2Coop_NoKey"
        elseif not mute and savedRotate then
            keys.RotateLeft, keys.RotateRight = savedRotate[1], savedRotate[2]
            savedRotate = nil
        end
    end)
end
Visitor._MuteRotate = muteRotate

function Visitor.Stop()
    muteRotate(false)
    hidePointer(false)
    shared.visitBlocksPause = false
    lift, jumpVel, swimming = 0, nil, false
    if riding or guestView then global.pcall(function() global.require("Editors.Shared.BaseUIMode").SetNewMode("Select") end) end
    global.pcall(function() camera():RequestDefaultMode() end)
    dropFigure()
    pos, active, riding, guestView, wheel, shopMenu, toFigure, listOpen = nil, false, nil, false, nil, nil, nil, false
    vel.x, vel.z, gait, walkCheck = 0, 0, "idle", nil
    net("visitor|0|0")
end

-- The game's walk takes keys and mouse only once its camera saw the mouse over the park
-- (VisitorCamera.Advance: api.input.LuaHasMouseFocus sets bInputActive, which then stays). In the
-- owner's game it never walked (2026-11-22, twice); in the test copy it walks. Half a second in,
-- the gate is opened the way the game opens it and what the game reported is logged once; a walk
-- that does not move while a walking key is held is logged too (the cause is not known yet).
local function checkWalk()
    if not walkCheck or cameraMode() ~= "Visitor" then return end
    local okData, data = global.pcall(function() local cam = camera(); return cam.tEntities[cam.mainEntityID].tModeData end)
    if not okData or global.type(data) ~= "table" then return end
    local function q(f) local ok, v = global.pcall(f); return ok and global.tostring(v) or "?" end
    local function report(event, gate)
        log("visitor:" .. event .. "|gate=" .. gate .. "|focus=" .. q(function() return global.api.input.LuaHasMouseFocus() end)
            .. "|move=" .. q(function() return apis().InputManager:IsCameraMovementAllowed() end)
            .. "|pad=" .. q(function() return apis().InputManager:IsPlayerMostRecentlyUsingGamepad() end)
            .. "|drag=" .. global.tostring(data.nDragType) .. "|state=" .. q(function() return data.tVisitorData.sState end))
    end
    if not walkCheck.logged and frames - walkCheck.frame >= 30 then
        walkCheck.logged = true
        local gate = global.tostring(data.bInputActive)
        if data.bInputActive == false then
            data.nPrevDragType = data.nDragType
            data.nDragType = 3
            data.bInputActive = true
        end
        report("walk", gate)
    end
    local held = false
    global.pcall(function()
        local im, keys = apis().InputManager, camera():GetKeyBindings() or {}
        for _, k in global.ipairs({keys.Forward, keys.Backward, keys.Left, keys.Right}) do
            if k and im:GetKeyDown(k) then held = true end
        end
    end)
    local okP, p = global.pcall(function() return camera():GetPosYPRZoom() end)
    if not okP or not p then return end
    local at = walkCheck.at
    walkCheck.at = {p:GetX(), p:GetZ()}
    if held and at and (p:GetX() - at[1]) ^ 2 + (p:GetZ() - at[2]) ^ 2 < 0.0025 then
        walkCheck.still = walkCheck.still + 1
        if walkCheck.still == 3 and not walkCheck.stuck then
            walkCheck.stuck = true
            report("walk-stuck", global.tostring(data.bInputActive))
        end
    else
        walkCheck.still = 0
    end
end
Visitor._CheckWalk = checkWalk   -- test seam

-- The game's own first person walk (VisitorCamera UI mode, "Visitor" camera: floor, jump,
-- crouch, swim, lamp, interact), started where the figure stands or the player looks.
-- The figure goes away meanwhile (it would stand in the way) and comes back afterwards.
function Visitor.WatchGuest()
    local init = nil
    global.pcall(function()
        local at = pos and V(pos.x, pos.y, pos.z) or global.require("pc2coop.world").FocusPoint()
        local _, ypr = camera():GetPosYPRZoom()
        local yaw = ypr and ypr:GetX() or 0
        init = {bCursor = true, startingTransform = global.require("TransformQ").FromOrPos(rotationY(yaw), V(at:GetX(), at:GetY() + EYE, at:GetZ()))}
    end)
    dropFigure()
    global.require("Editors.Shared.BaseUIMode").SetNewMode("VisitorCamera", init)
    active, riding, guestView, rideStarted = true, nil, true, frames
    walkCheck = {frame = frames, still = 0}
    lastNet = -1000   -- mouse look off at once: the game's walk turns with the mouse itself
    return true
end

local function stationsOf(ride)
    local ok, list = global.pcall(function() return apis().rides:GetStationsForRide(ride) end)
    return ok and global.type(list) == "table" and list or {}
end

-- Rides of the park with what a guest sees: {key, name, kind, e, f, n, queue, trains, dist}.
-- e/f/n are nil until the ride was tested. keyOf: shared ride id (sync.RideKey).
-- at: {x, z} to sort by the distance to that spot (no cache then).
function Visitor.Rides(keyOf, cache, at)
    if cache and not at and frames - listFrame < 60 then return lastList end
    local out, seen = {}, {}
    local w = apis()
    local from
    if at then from = at
    elseif pos then from = {pos.x, pos.z}
    else
        local okC, cam = global.pcall(function() return camera():GetPosYPRZoom() end)
        if okC and cam then from = {cam:GetX(), cam:GetZ()} end
    end
    local stations = {}
    global.pcall(function() stations = w.ridestation:GetAllStations() or {} end)
    for _, station in global.ipairs(stations) do
        global.pcall(function()
            local ride = w.ridestation:GetRideEntityIDFromStationEntityID(station)
            if not ride or seen[ride] then return end
            seen[ride] = true
            local key = keyOf(ride)
            if not key then return end
            local info = w.rides:GetRideInfo(ride) or {}
            local entry = {key = key, name = global.tostring(w.rides:GetRideName(ride) or "?"),
                kind = info.type == "tracked" and (info.isWaterSlide and "Rutsche" or (info.isCoaster and "Achterbahn" or "Bahn"))
                    or "Fahrgeschäft", trains = info.numTrains}
            local s = stationsOf(ride)[1]
            local okS, stats = global.pcall(function() return w.ridestats:GetStationStatsLastOnly(s) end)
            if okS and global.type(stats) == "table" then
                entry.e, entry.f, entry.n = stats.Excitement, stats.Fear, stats.Nausea
                entry.queue = stats.QueueLength
            end
            if from then
                local p = global.api.transform.CalculateWorldTransform(ride):GetPos()
                local dx, dz = p:GetX() - from[1], p:GetZ() - from[2]
                entry.dist = global.math.floor(global.math.sqrt(dx * dx + dz * dz) + 0.5)
            end
            out[#out+1] = entry
        end)
    end
    global.table.sort(out, function(a, b) return (a.dist or 1e9) < (b.dist or 1e9) end)
    if not at then lastList, listFrame = out, frames end
    return out
end

-- Ride along: the game's ride camera for that ride (first person in a seat).
function Visitor.Ride(key, findRide)
    local ride = findRide(key)
    if not ride then return false, "nicht gefunden" end
    local info = apis().rides:GetRideInfo(ride) or {}
    local kind = info.type == "tracked" and "TrackedRide" or "FlatRide"
    local name = global.tostring(apis().rides:GetRideName(ride) or "?")
    local GamefaceBaseUIMode = global.require("Editors.Gameface.GamefaceBaseUIMode")
    GamefaceBaseUIMode.SetNewMode("GamefaceCameraSettings", ride, kind)
    active, riding, rideStarted = true, {key = key, name = name}, frames
    return true
end

-- The game's walk mode interactions (Helpers.VisitorCameraTargetUtils): ride entrances
-- (board a train, a flat ride, a racing ride), flume stairs, shows - found up to 5 m ahead
-- within 30 degrees. In third person we ask from the figure's eyes along its facing, so the
-- figure uses an entrance the way the game's own walker does, with the game's checks
-- (waiting for the train, broken down, paused) and wording.
-- More forgiving than one ray (P6 finding A12: only from odd spots): the figure's facing and the
-- way the camera looks, each also 35 degrees to both sides, from a step behind the figure (an
-- entrance right at its feet is ahead of that step).
local function lookYaws()
    local yaws = {facing}
    local okC, cam = global.pcall(function() return camera():GetPosYPRZoom() end)
    if okC and cam and pos then
        local cx, cz = pos.x - cam:GetX(), pos.z - cam:GetZ()
        if cx * cx + cz * cz > 0.01 then yaws[#yaws+1] = global.math.atan(cx, cz) end
    end
    local n = #yaws
    for i = 1, n do yaws[#yaws+1] = yaws[i] + 0.6; yaws[#yaws+1] = yaws[i] - 0.6 end
    return yaws
end

local function nativeTarget()
    if not pos then return nil end
    local T = global.require("Helpers.VisitorCameraTargetUtils")
    for _, yaw in global.ipairs(lookYaws()) do
        local dx, dz = global.math.sin(yaw), global.math.cos(yaw)
        local target = T.FindInteractionTarget(V(pos.x - dx * 0.8, pos.y + EYE, pos.z - dz * 0.8), V(dx, 0, dz), apis())
        if target then return target, T.TestInteraction(target, apis()), T end
    end
    return nil
end

-- Where the player looks from: the figure's eyes in third person, the camera otherwise.
local function viewer()
    if mode == "third" and pos and not guestView then return pos.x, pos.y + EYE, pos.z, facing end
    local p, ypr = camera():GetPosYPRZoom()
    return p:GetX(), p:GetY(), p:GetZ(), ypr and ypr:GetX() or facing
end

local function shopInFront()
    local x, y, z, yaw = viewer()
    local Shop = global.require("pc2coop.shop")
    if mode == "third" and pos and not guestView then
        -- In third person also where the camera looks (A12).
        for _, a in global.ipairs(lookYaws()) do
            local found = Shop.InFront(x, y - 0.5, z, a, ownsEntity)
            if found then return found end
        end
        return nil
    end
    return Shop.InFront(x, y - 0.5, z, yaw, ownsEntity)
end

-- The game's walker target in front of the camera (first person: the game's key uses it).
local function cameraTarget()
    local T = global.require("Helpers.VisitorCameraTargetUtils")
    local x, y, z, yaw = viewer()
    return T.FindInteractionTarget(V(x, y, z), V(global.math.sin(yaw), 0, global.math.cos(yaw)), apis())
end

function Visitor.Shop() return shopMenu end
function Visitor.CloseShop() shopMenu = nil end

local function openShop(entity)
    local items = global.require("pc2coop.shop").Items(entity)
    if #items == 0 then return false, "der Shop verkauft gerade nichts" end
    shopMenu, wheel = {entity = entity, items = items}, nil
    lastNet = -1000; keepInput()   -- the mouse is free to click an item
    return true
end

-- A click in the buy list (UI action "buy"): the shop and the item; the list closes.
function Visitor.Pick(n)
    local menu = shopMenu
    local item = menu and menu.items[global.tonumber(n) or 0]
    if not item then return nil end
    shopMenu = nil
    return menu.entity, item
end

-- The host sold it: the figure eats or drinks while walking for a while.
function Visitor.Ate(kind)
    if kind == "eat" or kind == "drink" then meal = {kind = kind, frame = frames} end
end

local hint, hintFrame = nil, -1000
-- What E does right now in third person, in the game's own words (loc keys), or nil.
function Visitor.Hint()
    if not active or riding or guestView or mode ~= "third" then return nil end
    if frames - hintFrame >= 15 then
        hintFrame = frames
        hint = nil
        local ok, target, test, T = global.pcall(nativeTarget)
        if not (ok and target) then
            local okS, shop = global.pcall(shopInFront)
            if okS and shop then hint = {action = "Einkaufen"} end
        end
        if ok and target and test then
            local okI, text = global.pcall(function() return T.GetInteractionString(target, test, apis()) end)
            if okI and text then
                hint = {action = text}
                if test.sBlocker then
                    local okB, blocker = global.pcall(function() return T.GetBlockerString(target, test, apis()) end)
                    hint.blocker = okB and blocker or nil
                end
            end
        end
    end
    return hint
end

-- E: the entrance in front of the figure, like the game's walker; a shop in front opens its
-- buy list. In first person the game's own key uses entrances; E only opens shops there.
function Visitor.Interact(keyOf, findRide)
    if shopMenu then shopMenu = nil; return true end
    if not active or riding then return false, "gerade nicht" end
    if guestView or mode ~= "third" or not pos then
        local okT, target = global.pcall(cameraTarget)
        if okT and target then return true end       -- the game's key boards
        local okS, shop = global.pcall(shopInFront)
        if okS and shop then return openShop(shop) end
        return false, "kein Shop vor dir"
    end
    local ok, target, test, T = global.pcall(nativeTarget)
    if not ok or not target or not test then
        local okS, shop = global.pcall(shopInFront)
        if okS and shop then return openShop(shop) end
        return false, "geh an einen Eingang oder Shop"
    end
    if test.sBlocker then
        local okB, text = global.pcall(function() return T.GetBlockerString(target, test, apis()) end)
        return false, okB and text or "gerade nicht"
    end
    local okT, result = global.pcall(function() return T.TriggerInteraction(target, test, apis()) end)
    if not okT then return false, "das Spiel lässt das gerade nicht zu" end
    if result and result.bModeChanged then
        local ride = target.nRideEntityID
        local name, key = "?", nil
        global.pcall(function() name = global.tostring(apis().rides:GetRideName(ride) or "?") end)
        global.pcall(function() key = keyOf(ride) end)
        riding, rideStarted = {key = key, name = name}, frames
    elseif result and result.newCameraTransformQ then
        -- Flume stairs: the game moves its walker; our figure goes the same way.
        global.pcall(function()
            local t = result.newCameraTransformQ
            local p, f = t:GetPos(), t:GetF()
            pos = {x = p:GetX(), y = groundAt(p:GetX(), p:GetY() + 1, p:GetZ()) or p:GetY(), z = p:GetZ()}
            facing = global.math.atan(f:GetX(), f:GetZ())
        end)
        placeFigure()
    end
    return true
end

-- V: third person (the figure) <-> first person (the game's own walk, VisitorCamera).
function Visitor.ToggleView()
    if not active or riding then return false end
    if not guestView then
        preferred = "first"
        return Visitor.WatchGuest()
    end
    -- Back to the figure where the walker stands, looking the same way.
    global.pcall(function()
        local p, ypr = camera():GetPosYPRZoom()
        local feet = p:GetY() - EYE
        pos = {x = p:GetX(), y = groundAt(p:GetX(), feet + 1, p:GetZ()) or feet, z = p:GetZ()}
        if ypr then facing = ypr:GetX() end
    end)
    preferred, guestView, startedAt, walkCheck, lastNet = "third", false, frames, nil, -1000
    global.pcall(function() global.require("Editors.Shared.BaseUIMode").SetNewMode("Select") end)
    if pos and (figure or spawnFigure()) then mode = "third" else mode = "first" end
    toFigure = frames
    return true
end

-- Keys from the DLL (only while visitor mode is on). Returns "stop", "interact" or nil.
function Visitor.OnKey(name, down)
    if not active then return nil end
    if name == "tab" and down then
        if shopMenu then shopMenu = nil; return nil end
        return "stop"
    end
    if name == "e" and down and not riding then return "interact" end
    -- Space: the figure hops; the game's own pause on Space is held back meanwhile (world.lua).
    if name == "space" then
        if down and mode == "third" and not riding and not guestView and not wheel and not swimming and lift == 0 then jumpVel = JUMP end
        return nil
    end
    -- No number keys (P6 A14): the game handles them too, so they did two things at once. The
    -- wheel goes by the mouse, the shop list by a click.
    if name == "v" and down and not riding and not wheel then return "view" end
    if name == "f" and down and not riding and not wheel and not shopMenu then return "list" end
    if name == "t" then
        if down and not riding and not wheel and not shopMenu then wheel = {x = 0, y = 0, selected = nil}; lastNet = -1000; keepInput()
        elseif not down and wheel then
            local chosen = wheel.selected
            wheel = nil
            lastNet = -1000; keepInput()
            if chosen then
                emote = {kind = Visitor.EMOTES[chosen], frame = frames}
                onEmote(Visitor.EMOTES[chosen])
            end
        end
        return nil
    end
    return nil
end

-- The rides panel (TP-27): open while visiting; mouse look pauses so it can be clicked.
function Visitor.ListOpen() return listOpen end
function Visitor.SetList(on)
    listOpen = (on and active) and true or false
    lastNet = -1000
    keepInput()
end

-- Mouse travel from the DLL: turns the camera, or picks a wedge of the emote wheel.
function Visitor.OnMouse(dx, dy)
    if not active then return end
    if wheel then
        wheel.x, wheel.y = wheel.x + dx, wheel.y + dy
        if wheel.x * wheel.x + wheel.y * wheel.y > 900 then
            -- six wedges clockwise from the top
            local angle = global.math.atan(wheel.x, -wheel.y)
            if angle < 0 then angle = angle + 2 * global.math.pi end
            wheel.selected = global.math.floor((angle + global.math.pi / 6) / (global.math.pi / 3)) % 6 + 1
        end
        return
    end
    if mode == "third" then
        pendingYaw = pendingYaw + dx * 0.0035 / (global.math.pi * 0.4)
    else
        global.pcall(function()
            local p, ypr = camera():GetPosYPRZoom()
            camera():SetPosYPR(p, V(ypr:GetX() + dx * 0.0035, global.math.max(-1.3, global.math.min(1.3, ypr:GetY() - dy * 0.0035)), 0))
        end)
    end
end

-- Third person: move the figure by WASD relative to the camera, stop at walls, follow ground.
local function advanceFigure()
    if not pos then return end
    local im = apis().InputManager
    local keys = camera():GetKeyBindings() or {}
    local function down(binding)
        if testKeys then return testKeys[binding] == true end
        local ok, v = global.pcall(function() return im:GetKeyDown(binding) end)
        return ok and v
    end
    local fx, fz = 0, 0
    local okC, cam = global.pcall(function() return camera():GetPosYPRZoom() end)
    if okC and cam then fx, fz = pos.x - cam:GetX(), pos.z - cam:GetZ() end
    local len = global.math.sqrt(fx * fx + fz * fz)
    if len < 1e-3 then fx, fz, len = 0, 1, 1 end
    fx, fz = fx / len, fz / len
    local rx, rz = fz, -fx
    local ix, iz = 0, 0
    if down(keys.Forward) then iz = iz + 1 end
    if down(keys.Backward) then iz = iz - 1 end
    if down(keys.Right) then ix = ix + 1 end
    if down(keys.Left) then ix = ix - 1 end
    -- Where the keys want to go; the figure's speed follows it smoothly.
    local tx, tz = 0, 0
    if ix ~= 0 or iz ~= 0 then
        emote = nil
        local speed = (down(keys.SpeedMod) and RUN or WALK) / 60
        local mx, mz = fx * iz + rx * ix, fz * iz + rz * ix
        local m = global.math.sqrt(mx * mx + mz * mz)
        tx, tz = mx / m * speed, mz / m * speed
    end
    local k = 1 - global.math.exp(-((tx ~= 0 or tz ~= 0) and ACCEL or DECEL) / 60)
    vel.x, vel.z = vel.x + (tx - vel.x) * k, vel.z + (tz - vel.z) * k
    local speed = global.math.sqrt(vel.x * vel.x + vel.z * vel.z) * 60
    if speed < 0.05 and tx == 0 and tz == 0 then vel.x, vel.z, speed = 0, 0, 0 end
    -- Gait by the real speed: run above the middle of walk and run, back to walk a bit lower.
    local mid = (WALK + RUN) / 2
    if speed < (gait == "idle" and 0.6 or 0.3) then gait = "idle"
    elseif speed > (gait == "run" and mid - 0.8 or mid + 0.4) then gait = "run"
    else gait = "walk" end
    if jumpVel then
        lift = lift + jumpVel / 60
        jumpVel = jumpVel - GRAVITY / 60
        if lift <= 0 then lift, jumpVel = 0, nil end
    end
    if speed > 0.2 then
        -- Turn towards where it goes, the short way round, not at once.
        local want = global.math.atan(vel.x, vel.z)
        local diff = (want - facing + global.math.pi) % (2 * global.math.pi) - global.math.pi
        facing = facing + diff * (1 - global.math.exp(-TURN / 60))
        local nx, nz = pos.x + vel.x, pos.z + vel.z
        if blocked(pos.x, pos.y, pos.z, nx, nz) then
            -- slide along the wall; no speed is kept into it
            if not blocked(pos.x, pos.y, pos.z, nx, pos.z) then nz = pos.z; vel.z = 0
            elseif not blocked(pos.x, pos.y, pos.z, pos.x, nz) then nx = pos.x; vel.x = 0
            else nx, nz = pos.x, pos.z; vel.x, vel.z = 0, 0 end
        end
        local ny, floats = groundAt(nx, pos.y, nz)
        if ny then pos.x, pos.y, pos.z, swimming = nx, ny, nz, floats end
    end
    placeFigure()
end

-- Every frame: the controller, and noticing when the player leaves with the game's own keys.
function Visitor.Tick()
    frames = frames + 1
    -- While the figure walks, Space is a hop, not the game's pause (owner's test 2026-11-22).
    shared.visitBlocksPause = active and mode == "third" and not riding and not guestView
    if not active then return end
    keepInput()
    if mode == "third" and not riding and not guestView then
        global.pcall(advanceFigure)
    end
    if frames % 15 ~= 0 then return end
    local ok, current = global.pcall(cameraMode)
    if not ok then return end
    if toFigure then
        -- Leaving the game's walk: its mode change resets the camera after our request, so the
        -- figure's camera is asked for once the walk is gone, and again until it holds.
        if uiMode() ~= "VisitorCamera" and frames - toFigure >= 10 then
            if current ~= (mode == "third" and "Avatar" or "Walking") then
                if mode == "third" and pos and (figure or spawnFigure()) then global.pcall(avatarCamera) else global.pcall(walk) end
            end
            if frames - toFigure >= 60 then toFigure, startedAt = nil, frames end
        end
        return
    end
    if guestView then
        checkWalk()
        if uiMode() == "GamefaceCameraSettings" then
            -- The game's walker used an entrance: ride along; the game brings it back afterwards.
            local name = "?"
            global.pcall(function()
                local p = camera():GetPosYPRZoom()
                local near = Visitor.Rides(function(e) return e end, false, {p:GetX(), p:GetZ()})[1]
                name = near and near.name or "?"
            end)
            guestView, riding, rideStarted = false, {name = name, first = true}, frames
        elseif frames - rideStarted > 60 and uiMode() ~= "VisitorCamera" then
            guestView, startedAt, toFigure = false, frames, frames
        end
    elseif riding then
        if frames - rideStarted > 60 and uiMode() ~= "GamefaceCameraSettings"
            and current ~= "FirstPersonRide" and current ~= "ThirdPersonRide" then
            local back, first = uiMode(), riding.first
            riding, startedAt = nil, frames
            if back == "VisitorCamera" and (first or preferred == "first") then
                guestView, rideStarted = true, frames          -- back in the game's walk
            elseif back == "VisitorCamera" then
                -- The game put its walker at the ride's exit: the figure continues from there.
                global.pcall(function()
                    local p = camera():GetPosYPRZoom()
                    local feet = p:GetY() - EYE
                    pos = {x = p:GetX(), y = groundAt(p:GetX(), feet + 1, p:GetZ()) or feet, z = p:GetZ()}
                end)
                global.pcall(function() global.require("Editors.Shared.BaseUIMode").SetNewMode("Select") end)
                toFigure = frames
            elseif mode == "third" and pos then global.pcall(avatarCamera) else global.pcall(walk) end
        end
    elseif frames - startedAt > 60 and current ~= (mode == "third" and "Avatar" or "Walking") then
        -- The game's keys left the walk (e.g. the camera reset key): stay a builder.
        Visitor.Stop()
    end
end

-- Activity text for the others, or nil when not a visitor.
function Visitor.Activity()
    if not active then return nil end
    if guestView then return "geht als Besucher in Ich-Sicht durch den Park" end
    if riding then return "fährt " .. global.string.gsub(riding.name, "[|,;\n]", "") end
    return "geht als Besucher durch den Park"
end

-- Where the others draw the visitor: at the feet, not at the eyes.
function Visitor.Feet()
    if not active or riding then return nil end
    if mode == "third" and pos and not guestView then return V(pos.x, pos.y, pos.z) end
    local ok, p = global.pcall(function() return camera():GetPosYPRZoom() end)
    if not ok or not p then return nil end
    return p:WithY(p:GetY() - EYE)
end

-- QA: walk without a keyboard (the game's own cameras read the real InputManager).
function Visitor._TestKeys(keys) testKeys = keys end
function Visitor._Facing() return facing end   -- test seam
function Visitor._Lift() return lift end       -- test seam

function Visitor._Reset()
    active, riding, guestView, frames, lastList, listFrame = false, nil, false, 0, {}, -1000
    pos, figure, wheel, mode, preferred, pendingYaw = nil, nil, nil, "third", "third", 0
    gait, emote, shopMenu, meal, toFigure = "idle", nil, nil, nil, nil
    lift, jumpVel, savedRotate, swimming, walkCheck = 0, nil, nil, false, nil
    if hideRequest then hidePointer(false) end
end

return Visitor
