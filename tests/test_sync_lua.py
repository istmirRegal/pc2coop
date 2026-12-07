"""Sync module against a fake editor API: capture, remote apply, echo suppression."""
from pathlib import Path
import unittest
try:
    from lupa.lua53 import LuaRuntime
except ImportError:
    LuaRuntime = None

SOURCE = Path(__file__).resolve().parents[1]/'probe/PC2CoopProbe/Main/pc2coop/sync.lua'

FAKE_GAME = r'''
local parts, nextPart, nextEntity = {}, 988, 50000
local function vec(x, y, z) return {GetX=function() return x end, GetY=function() return y end, GetZ=function() return z end} end
local function quat(x, y, z, w)
    local q = {GetX=function() return x end, GetY=function() return y end, GetZ=function() return z end, GetW=function() return w end}
    q.WithX=function(_, v) return quat(v, y, z, w) end; q.WithY=function(_, v) return quat(x, v, z, w) end
    q.WithZ=function(_, v) return quat(x, y, v, w) end; q.WithW=function(_, v) return quat(x, y, z, v) end
    return q
end
package.preload.Quaternion = function() return {Identity = quat(0, 0, 0, 1)} end
package.preload.Vector3 = function() return {new=function(_, x, y, z) return vec(x, y, z) end} end
package.preload.TransformQ = function() return {FromOrPos=function(q, p)
    return {q=q, p=p, GetPos=function(self) return self.p end, GetOr=function(self) return self.q end} end} end

-- Userdata stand-in: every hierarchy shares one metatable whose __index holds methods.
local H = {}
local meta = {__index = H}
H.__index = H
local function newEdit(part) return {part = part, scale = 1,
    SetTransform=function(self, t) self.t = t end, SetScale=function(self, s) self.scale = s end,
    GetScale=function(self) return self.scale end, Destroy=function(self) self.destroyed = true end} end
function H.CreateNewPart(self, resource) nextPart = nextPart + 1; local e = newEdit(nextPart); e.resource = resource; e.new = true; self.ops[#self.ops+1] = e; return e end
function H.EditExistingPart(self, part) local e = newEdit(part); self.ops[#self.ops+1] = e; return e end
function H.EditExistingParts(self, set) local out = {}; for _, p in ipairs(set:GetPartIDCollection()) do out[#out+1] = H.EditExistingPart(self, p) end; return out end
function H.DestroyExistingParts(self, set) return H.EditExistingParts(self, set) end
function H.StartEditingPart_Scenery(self, e) return e end
function H.StartEditingParts_Scenery(self, es) return es end
function H.GetFullUndoChangeList(self) return {hierarchy = self} end
function H.ModifyUtilityConnection(self, a, b, on)
    cableCalls[#cableCalls+1] = {a, b, on}
end
local function newHierarchy() return setmetatable({ops = {}}, meta) end
-- Paths and pools: volumes by id (ids differ between games), chunks by entity.
fakeVolumes = {}          -- id -> x of the path
chunkPos, chunkVolume, parentOf = {}, {}, {}
volumeLog = {}
function H.RemoveVolume(self, volume, flag) self.removedVolumes = self.removedVolumes or {}; table.insert(self.removedVolumes, volume) end
function H.AddVolumeChunkToCompositeObject(self, composite, chunk, flag)
    composite.chunks = composite.chunks or {}; table.insert(composite.chunks, chunk)
end
function H.BeginVolumeModificationsBlock(self) self.block = true end
function H.EndVolumeModificationsBlock(self) self.block = false end
function H.SetPerformTerrainModificationsModifyVolumes(self, value) self.terrainFollows = value end

local previews, waits = {}, {}
local undo = {}
function undo.IsPreviewingChangeList() return previewingNow == true end
function undo.IsBusy() return false end
function undo.IsOperationComplete() return true end
previewLists = {}
function undo.PreviewChangeList(cl) local token = {cl = cl}; previewLists[#previewLists+1] = cl; return {}, token end
function undo.CanCommitPreview() return true end
function undo.CancelPreview() return {} end
function undo.Checkpoint(data) checkpoint = data end
function undo.GetCheckpointData() return checkpoint end
function undo.GetUndoneCheckpointData() return undone end
-- Undo of the newest placed part: the fake simply removes it.
function undo.Undo()
    local newest
    for part in pairs(parts) do if not newest or part > newest then newest = part end end
    if newest then parts[newest] = nil end
    return {}
end
function undo.Redo() return {} end
commits = 0
function undo.CommitPreview(token)
    commits = commits + 1
    if token.cl.hierarchy.terrain then
        for _, c in ipairs(token.cl.hierarchy.terrain.calls) do
            if type(c) == "table" then
                paths[#paths+1] = string.format("%s %g,%g -> %g,%g merge=%s", c.data, c.start:GetX(), c.start:GetZ(),
                    c.pos:GetX(), c.pos:GetZ(), tostring(token.cl.hierarchy.mergeError))
            else terrainCalls[#terrainCalls+1] = c end
        end
    end
    for _, v in ipairs(token.cl.hierarchy.removedVolumes or {}) do volumeLog[#volumeLog+1] = "removed " .. tostring(v) end
    for _, c in ipairs(token.cl.hierarchy.composites or {}) do
        if c.handles then volumeLog[#volumeLog+1] = "painted " .. c.handles end
        if c.outline then
            local n = 0
            for _ in ipairs(c.outline) do n = n + 1 end
            volumeLog[#volumeLog+1] = string.format("%s %d points %s at %g,%g", tostring(c.outline.sRenderType), n,
                c.origin and "centred" or "raw", c.t and c.t:GetPos():GetX() or -1, c.t and c.t:GetPos():GetZ() or -1)
        end
        if c.demolish and c.destroyed then
            for _, ch in ipairs(c.chunks or {}) do volumeLog[#volumeLog+1] = "chunk removed " .. tostring(ch) end
        end
        if c.demolish and c.destroyed then
            for _, e in ipairs(c.moved or {}) do rides[#rides+1] = "demolished " .. tostring(e) end
        elseif c.ride and c.t then rides[#rides+1] = string.format("%s %g,%g", c.ride, c.t:GetPos():GetX(), c.t:GetPos():GetZ()) end
    end
    for _, e in ipairs(token.cl.hierarchy.ops) do
        if e.destroyed then parts[e.part] = nil
        else
            local r = e.resource or (parts[e.part] and parts[e.part].resource)
            local t = e.t or {p = vec(1, 2, 3), q = quat(0, 0, 0, 1)}
            nextEntity = nextEntity + 1
            parts[e.part] = {resource = r, p = t.p, q = t.q, entity = nextEntity}
        end
    end
    return {}
end

local entities = {}
local placement = {}
function placement:PlacementPartExists(p) return parts[p] ~= nil end
function placement:GetPartResourceName(p) return parts[p].resource end
function placement:PlacementIDToEntityID(p) entities[parts[p].entity] = p; return parts[p].entity end
function placement:EntityIDToPlacementID(entity) for p, v in pairs(parts) do if v.entity == entity then return p end end end
function placement:HasPartsRequiringUpdate() return false end
local scenery = {}
function scenery:GetMoveObjectPartIDs(e) return {e.part} end
function scenery:CreateBuildingPartSet() local ids = {}; return {Add=function(_, p) ids[#ids+1] = p end, GetPartIDCollection=function() return ids end} end
local camera = {}
function camera:GetPosYPRZoom() return vec(1, 2, 3), vec(0.5, -0.2, 0), 4 end
function camera:GetCurrentModeName() return "StandardOrbit" end
function camera:GetPlacementFocusPos() return vec(10, 5, 10) end
function camera:SetPosYPR(p, ypr) camera.jumped = {p:GetX(), ypr:GetY()} end
function H.GetTerrainEditOperation(self) self.terrain = self.terrain or {calls = {}}; return self.terrain end
terrainCalls = {}
local gameterrain = {}
function gameterrain:AddPushPullToChangeList(op, pos, size, intensity, hardness)
    op.calls[#op.calls+1] = string.format("pushpull %g %g %g %g %g %g", pos:GetX(), pos:GetY(), pos:GetZ(), size, intensity, hardness)
end
function gameterrain:SetTerrainEditOpCollisionFlags(op, a, b, c, d, e, f) op.calls[#op.calls+1] = "flags" end
function gameterrain:CreateLake(pos, kind) return {hierarchy = {ops = {}, terrain = {calls = {"lake " .. kind}}}} end
-- Paths: a spline move object inside a hierarchy; its end point is set directly on it.
paths = {}
local volumes = {}
function volumes:CreateMoveObjectForVolumeSpline(h, transform, curved, classic, right, stub)
    local mo = {h = h, start = transform:GetPos()}
    mo.GetPosition = function(self) return self.pos end
    mo.SetPosition = function(self, p) self.pos = p end
    h.terrain = h.terrain or {calls = {}}
    table.insert(h.terrain.calls, mo)
    return mo
end
function volumes:SetSplinePathData(mo, outline, render, edge, width, depth, clip, grounded, supports, colour, edgeColour)
    mo.data = outline .. "/" .. render .. "/" .. width .. "/" .. tostring(colour[1])
end
function H.SetErrorOnPathMergeUnchangedModifyVolumes(self, value) self.mergeError = value end
hierMeta, baseRemoveVolume, baseAddChunk = meta, H.RemoveVolume, H.AddVolumeChunkToCompositeObject
function volumes:Raycast(start, dir)
    for id, x in pairs(fakeVolumes) do if math.abs(x - start:GetX()) < 1 then return 10, id, 0 end end
end
function volumes:GetVolumeIDFromEntityID(entity) return chunkVolume[entity] end
function volumes:AppendBrushHandles(kind, flags, pos, radius, height, selection)
    table.insert(selection, string.format("%g", pos:GetX()))
end
function volumes:CreateMoveObjectsForControlHandles(composite, h, selection)
    composite.handles = table.concat(selection, ",")
end
function volumes:CreateMoveObjectForVolumeOutline(composite, h, outline, clip, grounded)
    composite.outline = outline
end
function volumes:CreateMoveObjectHeightStick(composite, h, pos) composite.stick = pos:GetX() end
-- Flat rides: a composite object of the hierarchy holds the ride; placed at commit.
rides = {}
function H.CreateCompositeObject(self, opts)
    local c = {t = nil, demolish = opts and opts.bDemolishOnly}
    c.SetTransform = function(me, t) me.t = t end
    c.GetTransform = function(me) return me.t end
    c.AlignCompositeRotation = function() end
    c.SetCompositeOriginToOBBCentre = function(me) me.origin = true end
    c.Destroy = function(me) me.destroyed = true end
    c.GetRequiredDLC = function(me) return rideDlc[me.ride or ""] or 0 end
    self.composites = self.composites or {}
    table.insert(self.composites, c)
    return c
end
local flatrides = {}
function flatrides:CreateFlatRideEditToken(name) return {ride = name} end
function flatrides:AddFlatRide(h, composite, token, terrain, everyFrame) composite.ride = token.ride end
function flatrides:GetFlatRideEditToken(entity) return {entity = entity} end
function flatrides:RemoveFlatRide(h, token)
    h.composites = h.composites or {}
    table.insert(h.composites, {demolish = true, destroyed = true, moved = {token.entity}})
end
function flatrides:MoveFlatRide(h, composite, token, terrain, everyFrame)
    composite.moved = composite.moved or {}
    table.insert(composite.moved, token.entity)
end
-- The game's delete of a selection (Editors.Scenery.Utils.SceneryUtils), as it moves rides.
package.preload["Editors.Scenery.Utils.SceneryUtils"] = function()
    local U = {}
    U.DeleteMultiSelection_Core = function(selection, apis, scenario, h)
        local c = h:CreateCompositeObject({bDemolishOnly = true})
        for _, e in ipairs(selection) do
            apis.flatrides:MoveFlatRide(h, c, apis.flatrides:GetFlatRideEditToken(e), 0, false)
        end
        for _, chunk in ipairs(selection.chunks or {}) do h:AddVolumeChunkToCompositeObject(c, chunk, false) end
        c:Destroy()
        return false, #selection > 0, false, false
    end
    return U
end
mgmt = {}
local park = {}
function park:SetParkName(name) mgmt[#mgmt+1] = "name " .. name end
local facilities = {}
function facilities:SetOpen(entity, open) mgmt[#mgmt+1] = "open " .. tostring(entity) .. " " .. tostring(open) end
local attractions = {}
function attractions:TestAttraction(entity) mgmt[#mgmt+1] = "test " .. tostring(entity) end
function facilities:SetShopItemSold(entity, i, sold) mgmt[#mgmt+1] = "sold " .. tostring(entity) .. " " .. i .. " " .. tostring(sold) end
function facilities:SetShopItemCustomName(entity, i, name) mgmt[#mgmt+1] = "item " .. tostring(entity) .. " " .. i .. " " .. name end
local ridestation = {}
function ridestation:GetRideStationEditToken(entity) return {station = entity} end
function ridestation:SetStationName(token, name) mgmt[#mgmt+1] = "station " .. tostring(token.station) .. " " .. name end
-- The ride window (2.4.0): maintenance, staff, load rules, flat ride name and colours.
function ridestation:RequestRepair(entity) mgmt[#mgmt+1] = "repair " .. tostring(entity) end
function ridestation:SetBreakdownsDisabledForRideStation(token, off) mgmt[#mgmt+1] = "nobreakdowns " .. tostring(token.station) .. " " .. tostring(off) end
function attractions:SetShouldAutoHire(entity, on) mgmt[#mgmt+1] = "autohire " .. tostring(entity) .. " " .. tostring(on) end
function flatrides:SetRideName(token, name) mgmt[#mgmt+1] = "ridename " .. tostring(token.entity) .. " " .. name end
function flatrides:SetFlexiColourForSemanticTag(h, token, tag, pattern, v)
    mgmt[#mgmt+1] = "colour " .. tostring(token.entity) .. " " .. tag .. " " .. tostring(pattern) .. " " .. v:GetX()
end
local ridesAPI = {GetAllRides = function() return {} end, IsRide = function(self, e) return e == 4100 end}
-- A coaster (entity 4100, station 4101) for the ride window of track rides (api.track).
function ridestation:GetAllStations() return {4101} end
function ridestation:GetRideEntityIDFromStationEntityID(station) return station == 4101 and 4100 or nil end
function ridesAPI:SetStationLoadRules(entity, r)
    local k = {} for a, b in pairs(r) do k[#k+1] = a .. "=" .. tostring(b) end
    table.sort(k)
    mgmt[#mgmt+1] = "rules " .. tostring(entity) .. " " .. table.concat(k, ",")
end
local staffAPI = {}
function staffAPI:GetIsStaffMember(entity) return entity == 777 end
function staffAPI:GetStaffRawName(entity) return "Marshall Farsi" end
function staffAPI:GetAllStaffEntities() return {777} end
function staffAPI:SetStaffMemberMonthlySalary(entity, pay) mgmt[#mgmt+1] = "pay " .. tostring(entity) .. " " .. pay end
-- 2.4.0 gap list: names, posts, the schedule, shop extras, queue time signs, vista points.
function staffAPI:SetStaffUIName(entity, name) mgmt[#mgmt+1] = "staffname " .. tostring(entity) .. " " .. name end
function staffAPI:SetLifeguardAssignedPost(entity, post, on) mgmt[#mgmt+1] = "post " .. tostring(entity) .. " " .. tostring(post) .. " " .. tostring(on) end
function staffAPI:ScheduleToggleWorkTask(entity, block, task, on) mgmt[#mgmt+1] = "task " .. tostring(entity) .. " " .. block .. " " .. task .. " " .. tostring(on) end
function staffAPI:ScheduleAssignSpecificLocation(entity, block, place) mgmt[#mgmt+1] = "place " .. tostring(entity) .. " " .. block .. " " .. tostring(place) end
function staffAPI:SetFlexiColourForTag(h, entity, tag, v) mgmt[#mgmt+1] = "uniform " .. tostring(entity) .. " " .. tag .. " " .. v:GetX() end
function facilities:SetAllShopItemPrice(entity, price) mgmt[#mgmt+1] = "allprices " .. tostring(entity) .. " " .. price end
function scenery:OverridePropName(part, name) mgmt[#mgmt+1] = "rename " .. tostring(part) .. " " .. name end
function scenery:IsVistaPointInteraction(entity) return entity == vistaEntity end
function ridesAPI:IsQueueTimeSign(part) return part == signPart end
function ridesAPI:SetQueueTimeSignShowTime(entity, part, on) mgmt[#mgmt+1] = "sign " .. tostring(entity) .. " " .. tostring(part) .. " " .. tostring(on) end
local guestsAPI = {}
function guestsAPI:SetVistaPointGuestReaction(part, n) mgmt[#mgmt+1] = "vista " .. tostring(part) .. " " .. n end
-- FEAT-257: speakers by part; speakerEntity is the one speaker in this game.
local gameaudio = {}
function gameaudio:SetSpeakerVolume(part, v) mgmt[#mgmt+1] = "volume " .. tostring(part) .. " " .. v end
function gameaudio:SetSpeakerEvent(part, kind, event, user) mgmt[#mgmt+1] = "music " .. tostring(part) .. " " .. event .. " " .. tostring(user) end
local sequenceAPI = {}
function sequenceAPI:GetSpeakerData(entity) if entity ~= nil and entity == speakerEntity then return {} end return nil end
local apis = {editors = {CreateUndoOperationsHierarchy = function() return newHierarchy() end}, gameterrain = gameterrain,
    volumes = volumes, flatrides = flatrides,
    park = park, facilities = facilities, attractions = attractions, ridestation = ridestation, staff = staffAPI, rides = ridesAPI,
    placement = placement, scenery = scenery, CameraModeManager = camera, guests = guestsAPI,
    gameaudio = gameaudio, sequence = sequenceAPI}
-- The editor: the game hands out the current tool as a Lua object.
editor = {mode = nil, ui = "Select", edit = "Select", left = 0}
package.preload["Editors.Shared.BaseEditMode"] = function() return {GetModeHelperEntity = function() return 1 end} end
package.preload["Editors.Shared.BaseUIMode"] = function() return {GetModeHelperEntity = function() return 2 end,
    SetNewMode = function(name) editor.left = editor.left + 1; editor.mode, editor.ui, editor.edit = nil, name, name end} end
apis.GameModeHelperComponent = {GetCurrentModeName = function() return editor.edit end, GetCurrentMode = function() return editor.mode end}
apis.UIModeHelperComponent = {GetCurrentModeName = function() return editor.ui end}
api = {undo = undo, world = {GetWorldAPIs = function() return apis end},
    physics = {Flag_Volume = 8, RayCast = function(world, from, to, flags, n)
        local hits = {}
        for e, pos in pairs(chunkPos) do
            if math.abs(pos[1] - from:GetX()) < 0.5 and math.abs(pos[3] - from:GetZ()) < 0.5 then hits[#hits+1] = {nEntityID = e} end
        end
        return hits
    end},
    entity = {CreateRequestCompletionToken=function() return {} end, HaveRequestsCompleted=function() return true end,
        FindEntityByName=function() return 1 end,
        -- The game knows every name but the ones a test calls unknown (a Workshop item it lacks).
        FindPrefab=function(name) if string.match(name, "^Unknown_") then return nil end return {} end},
    transform = {CalculateWorldTransform=function(entity)
        if chunkPos[entity] then
            local c = chunkPos[entity]
            return {GetPos=function() return vec(c[1], c[2], c[3]) end, GetOr=function() return quat(0, 0, 0, 1) end}
        end
        local p = parts[entities[entity]]
        return {GetPos=function() return p.p end, GetOr=function() return p.q end}
    end, GetParent=function(entity) return parentOf[entity] end},
    player = {GetPlayerName=function() return "Tester" end},
    spatial = {Flag_Scenery = 4, SphereQuery=function(position, radius)
        local out = {}
        for _, v in pairs(parts) do out[#out+1] = v.entity end
        return out
    end}}
api.ui2 = {}
api.track = {GetTrackHolder = function(e) return {ride = e} end, GetTrackEntity = function(h) return h.ride end}
function api.track.SetNumTrains(h, holder, n, kind) mgmt[#mgmt+1] = "trains " .. tostring(holder.ride) .. " " .. n .. " " .. tostring(kind) end
function api.track.SetRideName(holder, name) mgmt[#mgmt+1] = "coaster " .. tostring(holder.ride) .. " " .. name end
-- DLC (dlc.lua): rides by name; this game owns what is in owned.
rideDlc, owned = {}, 0xFFFF
api.content = {GetUnownedMask = function(mask) return mask & ~owned end}
game = {parts = parts, newHierarchy = newHierarchy, camera = camera}
'''


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class SyncTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(FAKE_GAME)
        self.lua.execute('records = {}')
        for name in ('shared', 'dlc', 'world', 'rides', 'visitor', 'crew', 'appearance'):
            source = (SOURCE.parent / f'{name}.lua').read_text(encoding='utf8')
            self.lua.eval('function(n, s) package.preload["pc2coop." .. n] = function() return assert(load(s, n, "t", _G))() end end')(name, source)
        recorder = (SOURCE.parent / 'recorder.lua').read_text(encoding='utf8')
        self.lua.eval('function(s) package.preload["pc2coop.recorder"] = function() return assert(load(s, "recorder", "t", _G))() end end')(recorder)
        replay = (SOURCE.parent / 'replay.lua').read_text(encoding='utf8')
        self.lua.eval('function(s) package.preload["pc2coop.replay"] = function() return assert(load(s, "replay", "t", _G))() end end')(replay)
        loader = self.lua.eval('function(s) return assert(load(s, "sync", "t", _G))() end')
        self.sync = loader(SOURCE.read_text(encoding='utf8'))
        self.lua.globals().sync = self.sync
        self.lua.execute('sync.Init(function(s) records[#records+1] = s end); for i = 1, 3 do sync.Tick() end')
        self.lua.execute('sync.Receive("S|Tester")')

    def records(self, prefix):
        return [r for r in self.lua.eval('records').values() if r.startswith(prefix)]

    def tick(self, n=5):
        self.lua.execute(f'for i = 1, {n} do sync.Tick() end')

    def local_build(self):
        self.lua.execute('''
            local h = api.world.GetWorldAPIs().editors:CreateUndoOperationsHierarchy()
            local e = h:StartEditingPart_Scenery(h:CreateNewPart("AQ_Rock_04"))
            e:SetTransform(require("TransformQ").FromOrPos(require("Quaternion").Identity, require("Vector3"):new(10, 5, 10)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()

    def test_a_mark_finds_the_object_on_the_mouse_ray(self):
        # P6 A9: a mark on an object carries its shared id, so the others outline that object.
        self.local_build()                                   # a rock at (10, 5, 10)
        gid = self.lua.eval('sync.PartOnRay(0, 5, 10.5, 1, 0, 0, 50)')
        self.assertTrue(gid and self.lua.eval('function(g) return sync.PingGid(g) end')(gid), gid)
        self.assertIsNone(self.lua.eval('sync.PartOnRay(0, 5, 30, 1, 0, 0, 50)'))     # ray passes far off
        self.assertIsNone(self.lua.eval('sync.PartOnRay(0, 5, 10, 1, 0, 0, 4)'))      # behind the ground
        self.assertIsNone(self.lua.eval('sync.PartOnRay(20, 5, 10, 1, 0, 0, 50)'))    # behind the camera
        for bad in ('F1_2_3', 'S1_2_3', '../x', 'a b', '', 'x' * 65):
            self.assertFalse(self.lua.eval('function(g) return sync.PingGid(g) end')(bad), bad)

    def test_trees_outside_the_park_boundary_are_never_synced(self):
        # FEAT-084 (owner's session 2026-11-25): the game moved trees outside the boundary by
        # itself; reported, no PC could apply them and the friend fell out of sync again and again.
        self.lua.execute('''
            local V, Q = require("Vector3"), require("Quaternion").Identity
            game.parts[900] = {resource = "nat_tree_elm", p = V:new(600, 0, 600), q = Q, entity = 9000}
            game.parts[901] = {resource = "nat_tree_elm", p = V:new(20, 0, 20), q = Q, entity = 9001}
            local park = api.world.GetWorldAPIs().park
            function park:CanEditEntityAgainstParkBoundary(e) return e ~= 9000 end
            function park:IsPositionWithinParkBoundary(p) return p:GetX() < 500 end
            sync.Receive("X"); sync.Receive("S|Tester")
            game.parts[900].p = V:new(600, 1, 600)    -- the game itself moves both trees
            game.parts[901].p = V:new(20, 1, 20)
        ''')
        self.tick(400)
        ups = self.records('sync:up|')
        self.assertEqual([u.split('|')[2] for u in ups], ['P901'], ups)    # inside: still watched
        # From others: a change to the tree outside, a new object out there, its delete - all
        # left as they are here, without an error (that was the desync).
        self.lua.execute('sync.Receive("U|1|P900|Alice|1|nat_tree_elm|601|0|600|0|0|0|1|1")')
        self.lua.execute('sync.Receive("U|2|g5|Alice|1|Fern|700|0|700|0|0|0|1|1")')
        self.lua.execute('sync.Receive("D|3|P900|Alice|2")')
        self.tick(60)
        self.assertEqual(self.records('sync:fenced|'), ['sync:fenced|P900', 'sync:fenced|g5'])
        self.assertEqual(self.records('sync:desync') + self.records('sync:apply-error'), [])
        self.assertEqual(self.lua.eval('game.parts[900].p:GetX()'), 600)
        self.assertEqual(self.lua.eval('(function() local n=0; for _ in pairs(game.parts) do n=n+1 end; return n end)()'), 2)
        self.assertTrue(self.records('sync:applied|3'), self.lua.eval('records').values())

    def test_local_create_is_reported_once(self):
        self.local_build()
        ups = self.records('sync:up|')
        self.assertEqual(len(ups), 1, self.lua.eval('records').values())
        self.assertIn('||0|AQ_Rock_04|10|5|10|0|0|0|1|1', ups[0])
        self.tick(200)
        self.assertEqual(len(self.records('sync:up|')), 1)

    def test_remote_upsert_move_delete_without_echo(self):
        self.lua.execute('sync.Receive("U|1|g1|Alice|1|Fern|30|0.5|30|0|0.7071|0|0.7071|1.5")')
        self.tick(20)
        self.lua.execute('sync.Receive("U|2|g1|Alice|2|Fern|35|0.5|32|0|0|0|1|1")')
        self.tick(20)
        self.assertEqual(len(self.records('sync:applied|')), 2)
        self.assertEqual(self.lua.eval('(function() local n=0; for _ in pairs(game.parts) do n=n+1 end; return n end)()'), 1)
        self.lua.execute('sync.Receive("D|3|g1|Alice|3")')
        self.tick(20)
        self.assertEqual(self.lua.eval('next(game.parts)'), None)
        self.assertEqual(self.records('sync:up|') + self.records('sync:del|'), [])

    def test_an_object_this_game_does_not_know_is_left_out_not_created(self):
        # Test copy 2026-12-04: CreateNewPart with an unknown name ended the game.
        self.lua.execute('sync.Receive("U|1|g1|Alice|1|Unknown_WorkshopRock|30|0.5|30|0|0|0|1|1")')
        self.tick(20)
        self.lua.execute('sync.Receive("U|2|g2|Alice|1|Unknown_WorkshopRock|31|0.5|30|0|0|0|1|1")')
        self.lua.execute('sync.Receive("U|3|g3|Alice|1|Fern|32|0.5|30|0|0|0|1|1")')
        self.tick(20)
        self.assertEqual(self.lua.eval('(function() local n=0; for _ in pairs(game.parts) do n=n+1 end; return n end)()'), 1)
        self.assertEqual(self.records('sync:content-unknown|'),
                         ['sync:content-unknown|g1|Unknown_WorkshopRock', 'sync:content-unknown|g2|Unknown_WorkshopRock|again'])
        self.assertEqual(self.records('sync:desync|') + self.records('sync:heal|'), [])

    def test_ack_maps_local_part_and_later_move_carries_global_id(self):
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        self.lua.execute(f'sync.Receive("M|1|g7|{part}|1")')
        self.tick(3)
        self.lua.execute(f'''
            local h = api.world.GetWorldAPIs().editors:CreateUndoOperationsHierarchy()
            local e = h:StartEditingPart_Scenery(h:EditExistingPart({part}))
            e:SetTransform(require("TransformQ").FromOrPos(require("Quaternion").Identity, require("Vector3"):new(20, 5, 15)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        self.assertIn(f'sync:up|{part}|g7|1|AQ_Rock_04|20|5|15', self.records('sync:up|')[-1])

    def test_duplicate_and_old_sequences_are_ignored(self):
        self.lua.execute('sync.Receive("U|1|g1|A|1|Fern|1|1|1|0|0|0|1|1")')
        self.tick(20)
        self.lua.execute('sync.Receive("U|1|g1|A|1|Fern|1|1|1|0|0|0|1|1")')
        self.tick(20)
        self.assertEqual(len(self.records('sync:applied|')), 1)

    def test_presence_and_camera_jump(self):
        self.tick(40)
        self.assertTrue(self.records('sync:pres|1.0|2.0|3.0|0.5|-0.2|4|StandardOrbit|schaut|10.0|5.0|10.0'))
        self.lua.execute('sync.Receive("C|5|6|7|0.1|-0.3")')
        self.assertEqual(list(self.lua.eval('game.camera.jumped').values()), [5, -0.3])


    def terrain_stroke(self, commit=True):
        self.lua.execute(f'''
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local op = h:GetTerrainEditOperation()
            apis.gameterrain:SetTerrainEditOpCollisionFlags(op, true, false, false, false, true, false)
            apis.gameterrain:AddPushPullToChangeList(op, require("Vector3"):new(1.5, 2, 3), 8, 0.25, 0.5)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            if {"true" if commit else "false"} then api.undo.CommitPreview(preview) else api.undo.CancelPreview(preview) end
        ''')
        self.tick()

    def test_committed_terrain_stroke_is_sent_cancelled_is_not(self):
        self.terrain_stroke(commit=False)
        self.assertEqual(self.records('sync:cmd|'), [])
        self.terrain_stroke(commit=True)
        cmds = self.records('sync:cmd|')
        self.assertEqual(cmds, ['sync:cmd|gameterrain.SetTerrainEditOpCollisionFlags(@op,b1,b0,b0,b0,b1,b0);'
                                'gameterrain.AddPushPullToChangeList(@op,v1.5:2:3,n8,n0.25,n0.5)'])

    def test_remote_terrain_batches_replay_exactly_and_are_not_echoed(self):
        batch = 'gameterrain.AddPushPullToChangeList(@op,v1.5:2:3,n8,n0.25,n0.5)'
        self.lua.execute(f'sync.Receive("K|1|{batch}"); sync.Receive("K|2|{batch}")')
        self.tick(20)
        calls = list(self.lua.eval('terrainCalls').values())
        self.assertEqual(calls, ['pushpull 1.5 2 3 8 0.25 0.5'] * 2)
        self.assertEqual(self.records('sync:cmd|'), [])
        self.assertTrue(self.records('sync:applied|2'))

    def test_hostile_batches_call_nothing_outside_the_list_and_break_nothing(self):
        # Security review 2026-11-21: only registered builder methods, four object methods,
        # finite numbers; anything else is refused and reported, the session goes on.
        import random
        rng = random.Random(11)
        nasty = ['os.execute(sx)', 'io.open(x2e2e2f)', 'global.load(x41)', 'require.x(n1)',
                 'gameterrain.AddPushPullToChangeList(@op,vnan:2:3,n8,n0.25,n0.5)',
                 'gameterrain.AddPushPullToChangeList(@op,vinf:0:0,n8,n0,n0)',
                 'gameterrain.AddPushPullToChangeList(@op,v1e999:0:0,n8,n0,n0)',
                 'gameterrain.AddPushPullToChangeList(@op,v1:2:3,nnan,n0,n0)',
                 'gameterrain.AddPushPullToChangeList(@op,v1:2,n8,n0,n0)',
                 '@r1.Destroy()', '@r9.SetPosition(v1:2:3)', 'r1=@composite;@r1.Evil()',
                 'r1=@table;@r1.__index()', 'gameterrain.CreateLake(v4:0:4,s../../x)',
                 'gameterrain.CreateLake(v4:0:4,x' + 'ff' * 200 + ')', '@preview;@preview', '!' * 50, ';;;',
                 '~1.1.2~half', '~1.9.1~' + 'a' * 100]
        for seq in range(1, 120):
            batch = rng.choice(nasty) if rng.random() < 0.8 else ''.join(rng.choice('()@;:,.~!rnvsxe0123456789') for _ in range(40))
            self.lua.eval('function(b) sync.Receive(b) end')(f'K|{seq}|{batch}')
        for line in ('U|200|g9|Eve|1|AQ_Rock_04|nan|0|0|0|0|0|1|1', 'U|201|g9|Eve|1|../x|1|2|3|0|0|0|1|1',
                     'D|202|g9', 'U|203|' + 'x' * 500, 'A|204|g1|nan|1', 'bogus', ''):
            self.lua.eval('function(b) sync.Receive(b) end')(line)
        self.tick(60)
        calls = list(self.lua.eval('terrainCalls').values())
        self.assertFalse(any('nan' in c or 'inf' in c for c in calls), calls)
        self.assertTrue(self.records('sync:desync|') or self.records('replay:'), 'refusals are reported')

    def test_remote_lake_uses_returned_change_list(self):
        self.lua.execute('sync.Receive("K|1|gameterrain.CreateLake(v4:0:4,sCalmLake)")')
        self.tick(20)
        self.assertEqual(list(self.lua.eval('terrainCalls').values()), ['lake CalmLake'])


    def test_park_management_is_sent_immediately_and_replayed(self):
        self.lua.execute('api.world.GetWorldAPIs().park:SetParkName("Mein Park Ü")')
        self.assertEqual(self.records('sync:cmd|'), ['sync:cmd|!park.SetParkName(x4d65696e205061726b20c39c)'])
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        self.lua.execute(f'api.world.GetWorldAPIs().facilities:SetOpen({entity}, false)')
        self.assertEqual(self.records('sync:cmd|')[-1], 'sync:cmd|!facilities.SetOpen(eg9,b0)')
        self.lua.execute('api.world.GetWorldAPIs().facilities:SetOpen(424242, true)')
        self.assertEqual(len(self.records('sync:cmd|')), 2)
        self.lua.execute('sync.Receive("K|2|!facilities.SetOpen(eg9,b1);!park.SetParkName(x4869)")')
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values())[-2:], [f'open {entity} true', 'name Hi'])
        self.assertEqual(len(self.records('sync:cmd|')), 2)
        # Test mode from the ride window (RideUIUtils.ChangeRideStatus -> TestAttraction).
        self.lua.execute(f'api.world.GetWorldAPIs().attractions:TestAttraction({entity})')
        self.assertEqual(self.records('sync:cmd|')[-1], 'sync:cmd|!attractions.TestAttraction(eg9)')
        self.lua.execute('sync.Receive("K|3|!attractions.TestAttraction(eg9)")')
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values())[-1], f'test {entity}')

    def test_more_settings_of_the_info_windows_go_to_everyone(self):
        # 2.4.0 P3: what a shop sells and its item names, a ride's name, a staff member's pay.
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        w = 'api.world.GetWorldAPIs()'
        self.lua.execute(f'{w}.facilities:SetShopItemSold({entity}, 2, false)')
        self.lua.execute(f'{w}.facilities:SetShopItemCustomName({entity}, 1, "Pommes")')
        self.lua.execute(f'local t = {w}.ridestation:GetRideStationEditToken({entity}); {w}.ridestation:SetStationName(t, "Wilde Maus")')
        self.lua.execute(f'{w}.staff:SetStaffMemberMonthlySalary(777, 500)')
        calls = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')]
        self.assertEqual(calls, ['!facilities.SetShopItemSold(eg9,n2,b0)', '!facilities.SetShopItemCustomName(eg9,n1,sPommes)',
                                 '!ridestation.SetStationName(qg9,x57696c6465204d617573)',
                                 '!staff.SetStaffMemberMonthlySalary(eCn:Marshall Farsi,n500)'])
        self.lua.execute('mgmt = {}')
        self.lua.eval('function(b) sync.Receive("K|2|" .. b) end')(';'.join(calls))
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()),
                         [f'sold {entity} 2 false', f'item {entity} 1 Pommes', f'station {entity} Wilde Maus', 'pay 777 500'])
        self.assertEqual(len(self.records('sync:cmd|')), 4, 'replayed calls are not sent again')

    def test_the_ride_windows_settings_go_to_everyone(self):
        # 2.4.0 P13 (test copy 2026-12-07, teacups): wait times and load rules, maintenance,
        # staff hired by the ride, breakdowns off (station token), a flat ride's name (ride token).
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        w = 'api.world.GetWorldAPIs()'
        self.lua.execute(f'{w}.rides:SetStationLoadRules({entity}, {{minWait = 67, maxWaitEnabled = true, minLoadFraction = 0.5}})')
        self.lua.execute(f'{w}.ridestation:RequestRepair({entity})')
        self.lua.execute(f'{w}.attractions:SetShouldAutoHire({entity}, true)')
        self.lua.execute(f'local t = {w}.ridestation:GetRideStationEditToken({entity}); {w}.ridestation:SetBreakdownsDisabledForRideStation(t, true)')
        self.lua.execute(f'local t = {w}.flatrides:GetFlatRideEditToken({entity}); {w}.flatrides:SetRideName(t, "Tassen 2")')
        calls = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')]
        self.assertEqual(len(calls), 5, calls)
        self.assertTrue(calls[0].startswith('!rides.SetStationLoadRules(eg9,{'), calls[0])
        self.assertEqual(calls[1:], ['!ridestation.RequestRepair(eg9)', '!attractions.SetShouldAutoHire(eg9,b1)',
                                     '!ridestation.SetBreakdownsDisabledForRideStation(qg9,b1)',
                                     '!flatrides.SetRideName(jg9,x54617373656e2032)'])
        self.lua.execute('mgmt = {}')
        self.lua.eval('function(b) sync.Receive("K|2|" .. b) end')(';'.join(calls))
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()),
                         [f'rules {entity} maxWaitEnabled=true,minLoadFraction=0.5,minWait=67', f'repair {entity}',
                          f'autohire {entity} true', f'nobreakdowns {entity} true', f'ridename {entity} Tassen 2'])
        self.assertEqual(len(self.records('sync:cmd|')), 5, 'replayed calls are not sent again')

    def test_names_staff_work_and_shop_extras_go_to_everyone(self):
        # 2.4.0 gap list: a renamed object goes as its part (p<gid>), staff by their crew id,
        # a post and a fixed place as objects; a place left out goes as "_".
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        w = 'api.world.GetWorldAPIs()'
        before = len(self.records('sync:cmd|'))
        self.lua.execute(f'{w}.scenery:OverridePropName({part}, "Kiosk am See")')
        self.lua.execute(f'{w}.staff:SetStaffUIName(777, "Kim")')
        self.lua.execute(f'{w}.staff:SetLifeguardAssignedPost(777, {entity}, true)')
        self.lua.execute(f'{w}.staff:ScheduleToggleWorkTask(777, 2, 5, false)')
        self.lua.execute(f'{w}.staff:ScheduleAssignSpecificLocation(777, 3, nil)')
        self.lua.execute(f'{w}.facilities:SetAllShopItemPrice({entity}, 4)')
        calls = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')[before:]]
        crew = self.lua.eval('sync.EntityToGid(777)')
        self.assertEqual(calls, ['!scenery.OverridePropName(pg9,x4b696f736b20616d20536565)',
                                 f'!staff.SetStaffUIName(e{crew},sKim)',
                                 f'!staff.SetLifeguardAssignedPost(e{crew},eg9,b1)',
                                 f'!staff.ScheduleToggleWorkTask(e{crew},n2,n5,b0)',
                                 f'!staff.ScheduleAssignSpecificLocation(e{crew},n3,_)',
                                 '!facilities.SetAllShopItemPrice(eg9,n4)'])
        self.lua.execute('mgmt = {}')
        for seq, line in enumerate(calls, start=2):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, line)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()),
                         [f'rename {part} Kiosk am See', 'staffname 777 Kim', f'post 777 {entity} true',
                          'task 777 2 5 false', 'place 777 3 nil', f'allprices {entity} 4'])
        self.assertEqual(len(self.records('sync:cmd|')), before + 6, 'replayed calls are not sent again')

    def test_a_uniform_colour_goes_with_its_commit(self):
        before = len(self.records('sync:cmd|'))
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            apis.staff:SetFlexiColourForTag(h, 777, "Primary", require("Vector3"):new(0.5, 0, 0))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        cmds = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')[before:]]
        crew = self.lua.eval('sync.EntityToGid(777)')
        self.assertEqual(cmds, [f'staff.SetFlexiColourForTag(@h,e{crew},sPrimary,v0.5:0:0)'])
        self.lua.execute('mgmt = {}')
        self.lua.eval('function(b) sync.Receive("K|2|" .. b) end')(cmds[0])
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()), ['uniform 777 Primary 0.5'])

    def test_a_call_for_the_wrong_kind_of_object_is_refused(self):
        # Queue time signs and vista points are checked like the game's windows check them,
        # on the receiving game; anything else is never handed to the method.
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        w = 'api.world.GetWorldAPIs()'
        before = len(self.records('sync:cmd|'))
        self.lua.execute(f'{w}.rides:SetQueueTimeSignShowTime({entity}, {part}, true)')
        self.lua.execute(f'{w}.guests:SetVistaPointGuestReaction({part}, 2)')
        calls = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')[before:]]
        self.assertEqual(calls, ['!rides.SetQueueTimeSignShowTime(eg9,pg9,b1)', '!guests.SetVistaPointGuestReaction(pg9,n2)'])
        # Not a sign, not a vista point here: refused, nothing called.
        self.lua.execute('mgmt = {}; signPart = nil; vistaEntity = nil')
        for seq, line in enumerate(calls, start=2):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, line)
        self.tick(20)
        self.assertEqual(len(self.lua.eval('mgmt')), 0)
        self.assertEqual(len(self.records('replay:refused|')), 2)
        # The right kind: called.
        self.lua.execute(f'signPart = {part}; vistaEntity = {entity}')
        for seq, line in enumerate(calls, start=4):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, line)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()), [f'sign {entity} {part} true', f'vista {part} 2'])

    def test_speaker_settings_go_to_everyone_but_not_a_players_own_music(self):
        # FEAT-257 (SpeakerInfoPopUpGameface): by part, only for a speaker at the receiver; a
        # player's own music file (bIsUserAudio) exists only on that PC.
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        w = 'api.world.GetWorldAPIs()'
        before = len(self.records('sync:cmd|'))
        self.lua.execute(f'{w}.gameaudio:SetSpeakerVolume({part}, 0.5)')
        self.lua.execute(f'{w}.gameaudio:SetSpeakerEvent({part}, 1, "Music_Pirates", false)')
        self.lua.execute(f'{w}.gameaudio:SetSpeakerEvent({part}, 1, "My Song", true)')
        calls = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')[before:]]
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[0], '!gameaudio.SetSpeakerVolume(pg9,n0.5)')
        self.lua.execute(f'mgmt = {{}}; speakerEntity = {entity}')
        for seq, line in enumerate(calls, start=2):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, line)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()), [f'volume {part} 0.5', f'music {part} Music_Pirates false'])
        self.assertEqual(self.records('replay:refused|'), ['replay:refused|gameaudio.SetSpeakerEvent'])
        # Not a speaker here: nothing is called.
        self.lua.execute('mgmt = {}; speakerEntity = nil')
        self.lua.eval('function(b) sync.Receive("K|9|" .. b) end')(calls[0])
        self.tick(10)
        self.assertEqual(len(self.lua.eval('mgmt')), 0)

    # FEAT-257: settings of special scenery travel with the object (appearance, "+key=value").
    SPECIAL = '''
        local w = api.world.GetWorldAPIs()
        settings = {}
        local function of(p) settings[p] = settings[p] or {}; return settings[p] end
        local function res(p) return game.parts[p] and game.parts[p].resource end
        local function resE(e) return res(w.placement:EntityIDToPlacementID(e)) end
        local types = {Heater_A = "Heater", Pump_A = "WaterPump"}
        w.InfoPopUpComponent = {
            HasInfoPopUpComponent = function(_, e) return w.placement:EntityIDToPlacementID(e) ~= nil end,
            GetInfoPopUpType = function(_, e) return types[resE(e)] or "ModularScenery" end}
        local s = w.scenery
        s.IsCustomTexturePropData = function() return false end
        s.IsCustomisableLight = function(_, e) return resE(e) == "Spot_A" end
        s.IsVistaPointInteraction = function(_, e) return resE(e) == "Vista_A" end
        s.GetHeaterIsOn = function(_, p) assert(res(p) == "Heater_A"); return of(p).heat == true end
        s.SetHeaterIsOn = function(_, edit, on) of(edit.part).heat = on end
        s.GetWaterPumpSpeed = function(_, p) assert(res(p) == "Pump_A" or res(p) == "WTR_Pump"); return of(p).pump or 1 end
        -- A pool's water pump: a path extra of type ModularScenery (test copy, WTR_WaterPump).
        s.IsPathExtraPart = function(_, p) return res(p) == "WTR_Pump" end
        w.pools = {IsWaterPump = function(_, e) return resE(e) == "WTR_Pump" end}
        s.SetWaterPumpSpeed = function(_, edit, n) of(edit.part).pump = n end
        s.GetSecurityCameraIsOn = function(_, p) assert(res(p) == "Cam_A"); return of(p).cam ~= false end
        s.SetSecurityCameraIsOn = function(_, edit, on) of(edit.part).cam = on end
        s.GetLightCookieName = function(_, p) assert(res(p) == "Spot_A"); return of(p).cookie or "Cookie_None" end
        s.GetAllLightCookieNameAndLocStrings = function() return {"", "Cookie_None", "Cookie_Stars"}, {"-", "a", "b"} end
        s.SetLightCookieName = function(_, edit, n) of(edit.part).cookie = n end
        s.GetVistaPointFocusSceneryPart = function(_, p) assert(res(p) == "Vista_A"); return of(p).focus end
        s.SetVistaPointFocusSceneryPart = function(_, edit, f) of(edit.part).focus = f end
        w.sequence.IsTriggerTargetPropData = function(_, p) return res(p) == "Spot_A" end
        w.sequence.GetTriggerTargetPropData = function(_, p) assert(res(p) == "Spot_A"); return {nType = 1, nAnimLoop = of(p).loop or 0} end
        w.sequence.GetTriggerTargetLoopAnimOptions = function() return {"once", "loop", "pingpong"} end
        w.sequence.SetLoopAnim = function(_, edit, n) of(edit.part).loop = n end
        w.sequence.CreateEditOperationForDatastoreChange = function(_, h, p, what) of(p).loopOp = what end
        w.sequence.DatastoreChange_LoopAnim = 3
        w.park.IsPlayerControlledCamera = function(_, e) return resE(e) == "Cam_A" end
        local r = w.rides
        r.IsQueueTimeSign = function(_, p) return res(p) == "QSign_A" end
        r.GetQueueTimeSignLinkedStation = function(_, p) assert(res(p) == "QSign_A"); return of(p).station end
        r.IsQueueTimeSignPrioQueue = function(_, p) return of(p).prio == true end
        r.GetQueueTimeSignActivated = function(_, p) return of(p).qon ~= false end
        r.GetQueueTimeSignFontName = function(_, p) return of(p).font or "NotoSans" end
        r.SetQueueTimeSignLinkedStationAndPrioQueue = function(_, edit, st, prio) of(edit.part).station, of(edit.part).prio = st, prio end
        r.SetQueueTimeSignActivated = function(_, edit, on) of(edit.part).qon = on end
        r.SetQueueTimeSignFontName = function(_, edit, f) of(edit.part).font = f end
        w.ridestation.IsRideStation = function(_, e) return e == 4101 end
        chunkPos[4101] = {30, 0, 30}
        package.preload["Editors.Shared.UIFontUtils"] = function() return {GetAllFonts = function() return {NotoSans = 0, LilitaOne = 4} end} end
        require("pc2coop.appearance")._ForgetKinds()
        function read(gid) return require("pc2coop.appearance").Read(w, sync.LocalPart(gid), sync.EntityToGid) end
    '''

    def setting(self, gid, key):
        return self.lua.eval(f'(settings[sync.LocalPart("{gid}")] or {{}}).{key}')

    def test_heater_pump_camera_and_light_settings_travel_with_the_object(self):
        self.lua.execute(self.SPECIAL)
        self.sync.Receive('U|1|heat1|Sam|1|Heater_A|1|0|1|0|0|0|1|1|+heat=1')
        self.sync.Receive('U|2|pump1|Sam|1|Pump_A|2|0|1|0|0|0|1|1|+pump=2.5')
        self.sync.Receive('U|3|pump2|Sam|1|WTR_Pump|2|0|3|0|0|0|1|1|+pump=3')
        self.sync.Receive('U|4|cam1|Sam|1|Cam_A|3|0|1|0|0|0|1|1|+cam=0')
        self.sync.Receive('U|5|spot1|Sam|1|Spot_A|4|0|1|0|0|0|1|1|+loop=2,+cookie=Cookie_Stars')
        # A rock with a heater's setting: not a heater here, no getter or setter runs on it.
        self.sync.Receive('U|6|rock1|Sam|1|AQ_Rock_04|5|0|1|0|0|0|1|1|+heat=1')
        self.tick(80)
        self.assertEqual(self.records('sync:apply-error|') + self.records('sync:desync|'), [])
        self.assertTrue(self.setting('heat1', 'heat'))
        self.assertEqual((self.setting('pump1', 'pump'), self.setting('pump2', 'pump')), (2.5, 3))
        self.assertIs(self.setting('cam1', 'cam'), False)
        self.assertEqual((self.setting('spot1', 'loop'), self.setting('spot1', 'cookie'), self.setting('spot1', 'loopOp')), (2, 'Cookie_Stars', 3))
        self.assertIsNone(self.lua.eval('settings[sync.LocalPart("rock1")]'))
        self.assertEqual(self.lua.eval('read("spot1")'), '+loop=2,+cookie=Cookie_Stars')
        self.assertEqual(self.lua.eval('read("pump1")'), '+pump=2.5')
        # A pattern or loop this game does not offer stays as it is (and is said once).
        self.sync.Receive('U|16|spot1|Sam|2|Spot_A|4|0|1|0|0|0|1|1|+loop=7,+cookie=Cookie_Moon')
        self.tick(40)
        self.assertEqual(self.records('sync:setting-refused|'), ['sync:setting-refused|spot1|2'])
        self.assertEqual((self.setting('spot1', 'loop'), self.setting('spot1', 'cookie')), (2, 'Cookie_Stars'))
        # No pattern: the game's empty name, sent as "-"; spelling as in the game's list.
        self.sync.Receive('U|17|spot1|Sam|3|Spot_A|4|0|1|0|0|0|1|1|+loop=2,+cookie=-')
        self.tick(40)
        self.assertEqual(self.setting('spot1', 'cookie'), '')
        self.assertEqual(self.lua.eval('read("spot1")'), '+loop=2,+cookie=-')
        self.sync.Receive('U|18|spot1|Sam|4|Spot_A|4|0|1|0|0|0|1|1|+loop=2,+cookie=cookie_stars')
        self.tick(40)
        self.assertEqual(self.setting('spot1', 'cookie'), 'Cookie_Stars')
        # Switched off here in the heater's window: goes out with the object.
        self.lua.execute('settings[sync.LocalPart("heat1")].heat = false')
        SyncTests.local_build(self)
        self.tick(60)
        self.assertTrue(any(op.startswith('sync:up|') and '|heat1|' in op and op.endswith('|+heat=0') for op in self.records('sync:up|')),
                        self.records('sync:up|'))

    def test_queue_sign_station_and_vista_focus_name_their_objects(self):
        self.lua.execute(self.SPECIAL)
        self.sync.Receive('U|1|rock9|Sam|1|AQ_Rock_04|9|0|9|0|0|0|1|1')
        self.sync.Receive('U|2|sign1|Sam|1|QSign_A|2|0|2|0|0|0|1|1|+qst=S300_0_300:1,+qon=0,+qfont=LilitaOne')
        self.sync.Receive('U|3|vista1|Sam|1|Vista_A|3|0|3|0|0|0|1|1|+focus=rock9')
        self.tick(80)
        self.assertEqual(self.records('sync:apply-error|') + self.records('sync:setting-refused|'), [])
        self.assertEqual((self.setting('sign1', 'station'), self.setting('sign1', 'prio')), (4101, True))
        self.assertEqual((self.setting('sign1', 'qon'), self.setting('sign1', 'font')), (False, 'LilitaOne'))
        self.assertEqual(self.setting('vista1', 'focus'), self.lua.eval('sync.LocalPart("rock9")'))
        self.assertEqual(self.lua.eval('read("sign1")'), '+qst=S300_0_300:1,+qon=0,+qfont=LilitaOne')
        self.assertEqual(self.lua.eval('read("vista1")'), '+focus=rock9')
        # A font this game lacks, a station that is not there: left as they are.
        self.sync.Receive('U|4|sign1|Sam|2|QSign_A|2|0|2|0|0|0|1|1|+qst=S1_2_3:0,+qon=1,+qfont=ComicSans')
        self.tick(40)
        self.assertEqual(self.records('sync:setting-refused|'), ['sync:setting-refused|sign1|2'])
        self.assertEqual((self.setting('sign1', 'station'), self.setting('sign1', 'qon'), self.setting('sign1', 'font')), (4101, True, 'LilitaOne'))

    def test_settings_from_the_network_are_checked(self):
        decode = self.lua.eval('require("pc2coop.appearance").Decode')
        good = decode('Paint=ff8000,+heat=1,+pump=-2.25,+loop=3,+cookie=Cookie_Stars,+qst=S1_-2_3:0,+qfont=NotoSans,+focus=-')
        self.assertIsNotNone(decode('+cookie=-'))
        self.assertIsNotNone(good)
        self.assertEqual(good['settings']['pump'], '-2.25')
        for bad in ('+heat=2', '+pump=1e5', '+pump=5000', '+loop=-1', '+loop=123', '+cookie=a b', '+qfont=Noto.Sans',
                    '+qst=S1_2_3', '+qst=../x:1', '+focus=a/b', '+colour=1', '+heat=1,+heat=0', '+heat'):
            self.assertIsNone(decode(bad), bad)

    def test_a_coasters_trains_and_name_go_to_everyone(self):
        # api.track (functions without self): the track holder goes as the ride (o<gid>).
        self.lua.execute('chunkPos[4100] = {5, 0, 7}')
        before = len(self.records('sync:cmd|'))
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local holder = api.track.GetTrackHolder(4100)
            local h = apis.editors:CreateUndoOperationsHierarchy()
            api.track.SetNumTrains(h, holder, 3, "Car2")
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
            api.track.SetRideName(holder, "Blitz")
        ''')
        self.tick()
        cmds = [r[len('sync:cmd|'):] for r in self.records('sync:cmd|')[before:]]
        self.assertEqual(cmds, ['track.SetNumTrains(@h,oF50_0_70,n3,sCar2)', '!track.SetRideName(oF50_0_70,sBlitz)'])
        self.lua.execute('mgmt = {}')
        for seq, line in enumerate(cmds, start=2):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, line)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()), ['trains 4100 3 Car2', 'coaster 4100 Blitz'])
        self.assertEqual(len(self.records('sync:cmd|')), before + 2, 'replayed calls are not sent again')
        # Something else than a ride never gets asked for a track holder.
        self.lua.execute('mgmt = {}; sync.Receive("K|9|!track.SetRideName(oP12,x41)")')
        self.tick(20)
        self.assertEqual(len(self.lua.eval('mgmt')), 0)

    def test_a_flat_rides_colour_goes_with_its_commit(self):
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        entity = self.lua.eval(f'api.world.GetWorldAPIs().placement:PlacementIDToEntityID({part})')
        self.lua.execute(f'sync.Receive("M|1|g9|{part}|1")')
        self.tick(5)
        before = len(self.records('sync:cmd|'))
        self.lua.execute(f'''
            local apis = api.world.GetWorldAPIs()
            local V = require("Vector3")
            local token = apis.flatrides:GetFlatRideEditToken({entity})
            local h = apis.editors:CreateUndoOperationsHierarchy()
            apis.flatrides:SetFlexiColourForSemanticTag(h, token, "Teacup1", false, V:new(1, 0, 0))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        cmds = self.records('sync:cmd|')[before:]
        self.assertEqual(len(cmds), 1, cmds)
        batch = cmds[0][len('sync:cmd|'):]
        self.assertIn('flatrides.GetFlatRideEditToken(eg9)', batch)
        self.assertIn('flatrides.SetFlexiColourForSemanticTag(@h,@r1,sTeacup1,b0,v1:0:0)', batch)
        self.lua.execute('mgmt = {}')
        self.lua.eval('function(b) sync.Receive("K|2|" .. b) end')(batch)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('mgmt').values()), [f'colour {entity} Teacup1 false 1'])


    def test_path_segment_records_object_and_end_point_and_replays(self):
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local Q, V, T = require("Quaternion"), require("Vector3"), require("TransformQ")
            -- A cancelled preview while the mouse moves, then the committed segment.
            for i = 1, 2 do
                local h = apis.editors:CreateUndoOperationsHierarchy()
                local mo = apis.volumes:CreateMoveObjectForVolumeSpline(h, T.FromOrPos(Q.Identity, V:new(10, 0, 20)), false, false, true, false)
                apis.volumes:SetSplinePathData(mo, "Path", "Path_01", "PathEdge_NoRails", 2, 1, 2, 5, true, {0.5}, {})
                mo:SetPosition(V:new(30, 0, 20 + i))
                local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
                if i == 1 then api.undo.CancelPreview(preview) else api.undo.CommitPreview(preview) end
            end
        ''')
        self.tick()
        cmds = self.records('sync:cmd|')
        self.assertEqual(len(cmds), 1)
        batch = cmds[0][len('sync:cmd|'):]
        self.assertEqual(batch, 'r1=volumes.CreateMoveObjectForVolumeSpline(@h,t10:0:20:0:0:0:1,b0,b0,b1,b0);'
                                'volumes.SetSplinePathData(@r1,sPath,sPath_01,sPathEdge_NoRails,n2,n1,n2,n5,b1,{1=n0.5},{});'
                                '@preview;@r1.SetPosition(v30:0:22)')
        self.lua.execute('paths = {}')
        self.lua.eval('function(b) sync.Receive("K|1|" .. b) end')(batch.replace('v30:0:22', 'v40:0:22'))
        self.tick(20)
        self.assertEqual(list(self.lua.eval('paths').values()), ['Path/Path_01/2/0.5 10,20 -> 40,22 merge=true'])
        self.assertEqual(len(self.records('sync:cmd|')), 1)

    PATH = ('r1=volumes.CreateMoveObjectForVolumeSpline(@h,t10:0:{z}:0:0:0:1,b0,b0,b1,b0);'
            'volumes.SetSplinePathData(@r1,sPath,sPath_01,sPathEdge_NoRails,n2,n1,n2,n5,b1,{{1=n0.5}},{{}});'
            '@preview;@r1.SetPosition(v30:0:{z})')

    def receive(self, lines):
        self.lua.eval('function(t) sync.Receive(t) end')('\n'.join(lines))

    def test_several_paths_in_one_run_each_get_their_own_preview(self):
        # 2.4.0 (test copy, three paths of a friend): the second preview marker of the run failed,
        # and the whole run was dropped - none of the paths arrived.
        self.lua.execute('paths = {}')
        self.receive([f'K|{i}|' + self.PATH.format(z=20 + i) for i in (1, 2, 3)])
        self.tick(80)
        self.assertEqual(list(self.lua.eval('paths').values()),
                         [f'Path/Path_01/2/0.5 10,{20 + i} -> 30,{20 + i} merge=true' for i in (1, 2, 3)])
        self.assertEqual(self.records('sync:apply-error|'), [])
        self.assertTrue(self.records('sync:applied|3'))

    def test_a_bad_batch_takes_only_itself_out_of_the_run(self):
        stroke = 'gameterrain.AddPushPullToChangeList(@op,v1.5:2:3,n8,n0.25,n0.5)'
        self.receive([f'K|1|{stroke}', 'K|2|gameterrain.NoSuchCall(n1)', f'K|3|{stroke}'])
        self.tick(400)
        self.assertEqual(list(self.lua.eval('terrainCalls').values()), ['pushpull 1.5 2 3 8 0.25 0.5'] * 2)
        self.assertEqual(len(self.records('sync:run-split|')), 1)
        self.assertEqual([r.split('|')[1] for r in self.records('sync:desync|')], ['2'])
        self.assertEqual(self.records('sync:heal|'), [], 'a replay batch has no object to fetch')
        self.assertTrue(self.records('sync:applied|3'))

    def test_paths_committed_before_a_failure_are_not_built_twice(self):
        self.lua.execute('paths = {}')
        bad = self.PATH.format(z=22).replace('@preview;', '@preview;volumes.NoSuchCall(n1);')
        self.receive(['K|1|' + self.PATH.format(z=21), 'K|2|' + bad, 'K|3|' + self.PATH.format(z=23)])
        self.tick(400)
        self.assertEqual(list(self.lua.eval('paths').values()),
                         ['Path/Path_01/2/0.5 10,21 -> 30,21 merge=true', 'Path/Path_01/2/0.5 10,23 -> 30,23 merge=true'])
        self.assertEqual([r.split('|')[1] for r in self.records('sync:desync|')], ['2'])


if __name__ == '__main__':
    unittest.main()


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class SyncRobustnessTests(SyncTests):
    def resize(self, part, scale):
        # The capture hook notes the new scale; position and rotation stay the same.
        self.lua.execute(f'''
            sync.NoteScale({part}, {scale})
            local h = api.world.GetWorldAPIs().editors:CreateUndoOperationsHierarchy()
            local e = h:StartEditingPart_Scenery(h:EditExistingPart({part}))
            e:SetTransform(require("TransformQ").FromOrPos(require("Quaternion").Identity, require("Vector3"):new(10, 5, 10)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()

    def test_pure_resize_is_reported(self):
        self.local_build()
        part = self.records('sync:up|')[0].split('|')[1]
        self.resize(part, 2.5)
        ups = self.records('sync:up|')
        self.assertEqual(len(ups), 2)
        self.assertTrue(ups[-1].endswith('|2.5'), ups[-1])

    def test_remote_resize_back_to_one_is_applied(self):
        self.lua.execute('sync.Receive("U|1|g1|A|1|Fern|1|1|1|0|0|0|1|2")')
        self.tick(20)
        self.lua.execute('''
            local orig = game.newHierarchy
            scales = {}
            local H = getmetatable(orig()).__index
            local edit = H.EditExistingPart
            H.EditExistingPart = function(self, p)
                local e = edit(self, p)
                local set = e.SetScale
                e.SetScale = function(me, s) scales[#scales+1] = s; return set(me, s) end
                return e
            end
        ''')
        self.lua.execute('sync.Receive("U|2|g1|A|2|Fern|1|1|1|0|0|0|1|1")')
        self.tick(20)
        self.assertEqual(list(self.lua.eval('scales').values()), [1])
        self.assertEqual(self.records('sync:up|'), [])

    def test_failed_remote_change_is_retried_then_fetched_from_the_host(self):
        # S1 (SYNC_GRUNDLAGE.md): not "nicht synchron" - the session asks the host for the object.
        self.lua.execute('fails = 0; local can = api.undo.CanCommitPreview; api.undo.CanCommitPreview = function(t) fails = fails + 1; return false end')
        self.lua.execute('sync.Receive("U|1|g1|A|1|Fern|1|1|1|0|0|0|1|1")')
        self.tick(20)
        self.assertEqual(len(self.records('sync:apply-error|')), 1)
        self.assertEqual(self.records('sync:heal|'), [])
        self.tick(80)
        self.assertEqual(len(self.records('sync:apply-error|')), 2)
        self.assertEqual(self.records('sync:desync|'), [])
        self.assertEqual(len(self.records('sync:heal|1|g1|')), 1)
        self.assertIn('invalid-placement', self.records('sync:heal|')[0])
        # The host's state of it comes and goes in: the object matches again.
        self.lua.execute('api.undo.CanCommitPreview = function(t) return true end')
        self.lua.execute('sync.Receive("U|2|g1|Host|1|Fern|1|1|1|0|0|0|1|1")')
        self.tick(30)
        self.assertEqual(self.records('sync:healed|'), ['sync:healed|g1'])
        self.lua.execute('sync.Receive("U|3|g1|Host|2|Fern|2|1|1|0|0|0|1|1")')
        self.tick(30)
        self.assertEqual(len(self.records('sync:healed|')), 1, 'only once')

    # S2 (SYNC_GRUNDLAGE.md): sums per 64 m cell, coarse enough that rounding is no difference.
    def cell(self, cell):
        return dict(self.lua.eval(f'sync.CellList("{cell}")').items())

    def put(self, seq, x, qw=1):
        self.lua.execute(f'sync.Receive("U|{seq}|g1|A|{seq}|Fern|{x}|1|10|0|0|0|{qw}|1")')
        self.tick(30)

    def test_cell_sums_ignore_rounding_but_see_a_move(self):
        self.put(1, 10)
        first = self.cell('0_0')['g1']
        self.assertRegex(first, r'^\d+:\d+$')
        if len(self.cell('0_0')) == 1:
            self.assertEqual(self.lua.eval('sync.CellSums()')['0_0'], first)
        self.put(2, 10.001)
        self.assertEqual(self.cell('0_0')['g1'], first)
        self.put(3, 10, qw=-1)                      # q and -q: the same rotation
        self.assertEqual(self.cell('0_0')['g1'], first)
        self.put(4, 11)
        self.assertNotEqual(self.cell('0_0')['g1'], first)
        self.put(5, 70)
        self.assertNotIn('g1', self.cell('0_0'))
        self.assertIn('g1', self.cell('1_0'))

    def test_expected_object_says_healed_when_its_line_went_in(self):
        self.lua.execute('sync.Expect("g1")')
        self.put(1, 10)
        self.assertEqual(self.records('sync:healed|'), ['sync:healed|g1'])

    def test_transient_failure_succeeds_on_retry(self):
        self.lua.execute('fails = 0; local can = api.undo.CanCommitPreview; api.undo.CanCommitPreview = function(t) fails = fails + 1; return fails > 1 end')
        self.lua.execute('sync.Receive("U|1|g1|A|1|Fern|1|1|1|0|0|0|1|1")')
        self.tick(100)
        self.assertEqual(len(self.records('sync:applied|')), 1)
        self.assertEqual(self.records('sync:desync|'), [])


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class FlatRideTests(unittest.TestCase):
    setUp = SyncTests.setUp
    records = SyncTests.records
    tick = SyncTests.tick

    def test_flat_ride_is_recorded_and_replayed_at_its_final_place(self):
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local V, Q, T = require("Vector3"), require("Quaternion"), require("TransformQ")
            local token = apis.flatrides:CreateFlatRideEditToken("FR_Teacups")
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            apis.flatrides:AddFlatRide(h, c, token, 3, false)
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(10, 0, 20)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(60, 0, 300)))
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        cmds = self.records('sync:cmd|')
        self.assertEqual(len(cmds), 1)
        batch = cmds[0][len('sync:cmd|'):]
        self.assertIn('r1=@composite', batch)
        self.assertIn('flatrides.AddFlatRide(@h,@r1,@r2,n3,b0)', batch)
        self.assertTrue(batch.endswith('@r1.SetTransform(t60:0:300:0:0:0:1)'), batch)
        self.lua.execute('rides = {}')
        shifted = batch.replace('SetTransform(t60:', 'SetTransform(t90:')
        self.lua.eval('function(b) sync.Receive("K|1|" .. b) end')(shifted)
        self.tick(20)
        self.assertEqual(list(self.lua.eval('rides').values()), ['FR_Teacups 90,300'])
        self.assertEqual(len(self.records('sync:cmd|')), 1)


    def flat_ride_batch(self, name):
        self.lua.eval('''function(name)
            local apis = api.world.GetWorldAPIs()
            local V, Q, T = require("Vector3"), require("Quaternion"), require("TransformQ")
            local token = apis.flatrides:CreateFlatRideEditToken(name)
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            apis.flatrides:AddFlatRide(h, c, token, 3, false)
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(60, 0, 300)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        end''')(name)
        self.tick()
        return self.records('sync:cmd|')[-1][len('sync:cmd|'):]

    def test_a_flat_rides_dlc_goes_with_its_change(self):
        self.lua.execute('rideDlc.FR_Dlc = 256')
        batch = self.flat_ride_batch('FR_Dlc')
        self.assertTrue(batch.endswith('|256'), batch)
        self.assertNotIn('|', self.flat_ride_batch('FR_Teacups'))

    def test_a_ride_this_game_does_not_own_is_left_out_not_retried(self):
        self.lua.execute('rideDlc.FR_Dlc = 256')
        dlc = self.flat_ride_batch('FR_Dlc').rsplit('|', 1)[0]
        base = self.flat_ride_batch('FR_Teacups')
        self.lua.execute('rides = {}; owned = 1')
        # Three edits in one run; the middle one is a ride this game does not own.
        for seq, batch in ((1, base), (2, dlc), (3, base.replace('t60:', 't90:'))):
            self.lua.eval('function(s, b) sync.Receive("K|" .. s .. "|" .. b) end')(seq, batch)
        self.tick(80)
        self.assertEqual(sorted(self.lua.eval('rides').values()), ['FR_Teacups 60,300', 'FR_Teacups 90,300'])
        self.assertEqual(self.records('sync:dlc-missing|'), ['sync:dlc-missing|2|256'])
        self.assertEqual(self.records('sync:desync|'), [])
        self.assertEqual(self.lua.eval('sync.Stats().inbound'), 0)

    def test_deleted_rides_are_replayed_as_a_demolition(self):
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local deleted = {require("Editors.Scenery.Utils.SceneryUtils").DeleteMultiSelection_Core({41, 42}, apis, nil, h)}
            assert(deleted[2] == true)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        cmds = self.records('sync:cmd|')
        self.assertEqual(len(cmds), 1)
        batch = cmds[0][len('sync:cmd|'):]
        self.assertTrue(batch.startswith('r1=@demolish;'), batch)
        self.assertEqual(batch.count('flatrides.MoveFlatRide(@h,@r1,'), 2, batch)   # both rides, one record
        self.assertNotIn('SetTransform', batch)
        self.assertTrue(batch.endswith(';@r1.Destroy()'), batch)
        self.lua.execute('rides = {}')
        self.lua.eval('function(b) sync.Receive("K|1|" .. b) end')(batch)
        self.tick(20)
        demolished = list(self.lua.eval('rides').values())
        self.assertEqual(len(demolished), 2)
        self.assertTrue(all(r.startswith('demolished') for r in demolished), demolished)
        self.assertEqual(len(self.records('sync:cmd|')), 1)


    def test_ride_deleted_from_its_menu_is_replayed(self):
        # SelectAndEditComponent.DeleteFlatRide: edit token, RemoveFlatRide, preview, commit.
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local token = apis.flatrides:GetFlatRideEditToken(41)
            local h = apis.editors:CreateUndoOperationsHierarchy()
            apis.flatrides:RemoveFlatRide(h, token)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        cmds = self.records('sync:cmd|')
        self.assertEqual(len(cmds), 1)
        batch = cmds[0][len('sync:cmd|'):]
        self.assertIn('flatrides.RemoveFlatRide(@h,', batch)   # the token: in the game @r1 of GetFlatRideEditToken
        self.lua.execute('rides = {}')
        self.lua.eval('function(b) sync.Receive("K|1|" .. b) end')(batch)
        self.tick(20)
        self.assertEqual(len(self.lua.eval('rides')), 1)
        self.assertEqual(len(self.records('sync:cmd|')), 1)

    def test_a_token_asked_for_in_between_does_not_lose_the_ride(self):
        # Test copy 2026-11-24, the game's own placement mode: another ride's token was asked
        # for between CreateFlatRideEditToken and AddFlatRide; the record began anew and the
        # batch had no AddFlatRide. Tokens are only noted now and go in when a call takes them.
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local V, Q, T = require("Vector3"), require("Quaternion"), require("TransformQ")
            local token = apis.flatrides:CreateFlatRideEditToken("FR_Teacups")
            apis.flatrides:GetFlatRideEditToken(41)
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            apis.flatrides:AddFlatRide(h, c, token, 3, false)
            apis.flatrides:GetFlatRideEditToken(41)
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(60, 0, 300)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            apis.flatrides:GetFlatRideEditToken(41)
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.records('sync:cmd|')[-1][len('sync:cmd|'):]
        self.assertEqual(batch, 'r1=@composite;r2=flatrides.CreateFlatRideEditToken(sFR_Teacups);'
                                'flatrides.AddFlatRide(@h,@r1,@r2,n3,b0);@r1.SetTransform(t60:0:300:0:0:0:1)')
        # The ride in between is not shared in this fake world: skipped, and nothing more.
        self.assertEqual(self.records('replay:skip|flatrides.AddFlatRide'), [])

    def test_several_rides_moved_at_once_share_one_record(self):
        # MultiFeatureMoveMode: a token and MoveFlatRide per ride into one hierarchy and composite
        # (each token used to start a new record: only the last ride went out).
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            local V, Q, T = require("Vector3"), require("Quaternion"), require("TransformQ")
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            for _, e in ipairs({41, 42}) do
                apis.flatrides:MoveFlatRide(h, c, apis.flatrides:GetFlatRideEditToken(e), 3, false)
            end
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(5, 0, 5)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.records('sync:cmd|')[-1][len('sync:cmd|'):]
        self.assertEqual(batch.count('flatrides.MoveFlatRide(@h,@r1,'), 2, batch)

    def test_a_repeated_skip_is_logged_once_then_counted(self):
        # A tester's log was mostly the same "replay:skip" line (a ride's edit token of an
        # object that is not shared, asked for again and again while its menu is open).
        self.lua.execute('''
            local apis = api.world.GetWorldAPIs()
            for i = 1, 120 do apis.flatrides:GetFlatRideEditToken(98765) end
        ''')
        skips = self.records('replay:skip|flatrides.GetFlatRideEditToken|')
        self.assertEqual(len(skips), 3, skips)          # 1st, 10th, 100th
        self.assertTrue(skips[0].endswith('object not shared'), skips[0])
        self.assertTrue(skips[1].endswith('|x10'), skips[1])
        self.assertTrue(skips[2].endswith('|x100'), skips[2])


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class VolumeTests(unittest.TestCase):
    """Paths and pools beyond the line tool: delete, brush, stamps, deleting a selection."""
    setUp = SyncTests.setUp
    records = SyncTests.records
    tick = SyncTests.tick

    def batch(self):
        cmds = self.records('sync:cmd|')
        self.assertEqual(len(cmds), 1, cmds)
        return cmds[0][len('sync:cmd|'):]

    def replay(self, *batches):
        seq = 1
        for b in batches:
            self.lua.eval('function(b) sync.Receive(b) end')(f'K|{seq}|{b}')
            seq += 1
        self.tick(20)

    def test_path_deleted_under_the_cursor_is_found_again_by_its_ray(self):
        self.lua.execute('''
            local V = require("Vector3")
            fakeVolumes = {[7] = 50}
            local apis = api.world.GetWorldAPIs()
            local dist, volume = apis.volumes:Raycast(V:new(50, 10, 0), V:new(0, -1, 0))
            local h = apis.editors:CreateUndoOperationsHierarchy()
            h:RemoveVolume(volume, false)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.batch()
        self.assertIn('hier.RemoveVolume(@h,y50:10:0:0:-1:0,b0)', batch)
        self.lua.execute('fakeVolumes = {[70] = 50}; volumeLog = {}')   # the other game numbers it 70
        self.replay(batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['removed 70'])
        self.assertEqual(len(self.records('sync:cmd|')), 1, 'not sent back')

    def test_cables_use_receiver_endpoints_and_replay_connect_and_disconnect(self):
        self.lua.execute('''
            cableCalls = {}
            local w, V, q = api.world.GetWorldAPIs(), require("Vector3"), require("Quaternion").Identity
            w.infrastructure = {EntityIsUtilityComponent = function(_, id) return id > 0 end,
                IsUtilityType = function(_, id, kind) return kind == 2 end}
            game.parts[100] = {entity=13, resource="PowerPost", p=V:new(1,2,3), q=q}
            game.parts[101] = {entity=14, resource="Generator", p=V:new(6,2,3), q=q}
            local h = w.editors:CreateUndoOperationsHierarchy()
            h:ModifyUtilityConnection(13,14,true)
            h:ModifyUtilityConnection(13,14,false)
            local _, p = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(p)
        ''')
        self.tick()
        batch = self.batch()
        self.assertIn('uPowerPost:1:2:3', batch)
        self.lua.execute('game.parts[100].entity = 250; game.parts[101].entity = 199; cableCalls = {}')
        self.replay(batch)
        self.assertEqual([list(v.values()) for v in self.lua.eval('cableCalls').values()],
                         [[250, 199, True], [250, 199, False]])
        self.assertEqual(len(self.records('sync:cmd|')), 1)

    def test_a_cable_without_its_ends_here_is_left_out_without_a_desync(self):
        self.lua.execute('''
            cableCalls = {}
            local w, V, q = api.world.GetWorldAPIs(), require("Vector3"), require("Quaternion").Identity
            w.infrastructure = {EntityIsUtilityComponent = function(_, id) return id > 0 end,
                IsUtilityType = function(_, id, kind) return kind == 2 end}
            game.parts[100] = {entity=13, resource="PowerPost", p=V:new(1,2,3), q=q}
            game.parts[101] = {entity=14, resource="Generator", p=V:new(6,2,3), q=q}
            local h = w.editors:CreateUndoOperationsHierarchy()
            h:ModifyUtilityConnection(13,14,true)
            local _, p = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(p)
        ''')
        self.tick()
        batch = self.batch()
        self.lua.execute('game.parts[100] = nil; cableCalls = {}')   # that post is not in this game
        self.replay(batch)
        self.tick(90)                                                # the retry, then left out
        self.assertEqual(len(self.records('sync:utility-skip|1|')), 1, self.lua.eval('records').values())
        self.assertEqual(self.records('sync:desync'), [])
        self.assertEqual(len(self.lua.eval('cableCalls')), 0)

    def test_workshop_appearance_round_trip_without_the_blueprint(self):
        self.lua.execute('''
            local w, V = api.world.GetWorldAPIs(), require("Vector3")
            local labels, colors = {}, {}
            w.scenery.IsSignPart = function() return true end
            w.scenery.GetPartScaleData = function() return {nScale = 1.75} end
            w.scenery_signage = {
                GetTextOnSign = function(_, p) return labels[p] or "" end,
                SetTextOnSign = function(_, edit, value) labels[edit.part] = value end,
                CreateSetTextEditOperation = function() end}
            w.scenery_flexicolour = {
                GetFlexiColourForPartID = function(_, p)
                    return {Paint = {{vColour = colors[p] or V:new(0,0,0)}}}
                end,
                SetFlexiColourForPartID = function(_, h, p, tag, value) colors[p] = value end}
        ''')
        label = 'Grüße | Gate 1, 🌊'
        field = 'Paint=ff8000,~' + label.encode().hex()
        self.sync.Receive('U|1|workshop|Sam|1|Sign|1|0|1|0|0|0|1|1.75|' + field)
        self.tick(60)
        self.assertEqual(self.lua.eval('api.world.GetWorldAPIs().scenery_signage:GetTextOnSign(sync.LocalPart("workshop"))'), label)
        self.assertEqual(self.lua.eval('require("pc2coop.appearance").Read(api.world.GetWorldAPIs(), sync.LocalPart("workshop"))'), field)
        self.assertEqual(self.records('sync:desync|'), [])
        SyncTests.local_build(self)
        self.assertTrue(any('|1.75|Paint=000000,~' in op for op in self.records('sync:up|')))

    def test_large_composite_reads_individual_scales_and_limits_work_per_tick(self):
        self.lua.execute('''
            local w, V, q = api.world.GetWorldAPIs(), require("Vector3"), require("Quaternion").Identity
            local ids, methods = {}, getmetatable(game.newHierarchy()).__index
            local edit = methods.EditExistingPart
            reads = 0
            methods.EditExistingPart = function(h, p, ...)
                local obj = edit(h, p, ...)
                obj.GetScale = function() return p / 100 end
                reads = reads + 1
                return obj
            end
            w.scenery.GetPartScaleData = function() return {nMinScale = 0.1, nMaxScale = 4} end
            for i = 100, 195 do
                game.parts[i] = {entity=1000+i, resource="Fern", p=V:new(i*10,0,0), q=q}
                ids[#ids+1] = i
            end
            sync.NoteCommittedParts(ids, 1)
        ''')
        self.tick(1)
        self.assertLessEqual(self.lua.eval('reads'), 8)
        self.tick(32)
        ups = self.records('sync:up|')
        self.assertEqual(len(ups), 96)
        self.assertTrue(any(op.startswith('sync:up|195|') and op.endswith('|1.95') for op in ups))

    def test_path_delete_still_recorded_after_the_game_swaps_the_method_table(self):
        # Seen in game: the hierarchy's method table is replaced after a park finished loading.
        self.lua.execute('''
            local fresh = {}
            for k, v in pairs(hierMeta.__index) do fresh[k] = v end
            fresh.RemoveVolume, fresh.AddVolumeChunkToCompositeObject = baseRemoveVolume, baseAddChunk
            fresh.__index = fresh
            hierMeta.__index = fresh
            local V = require("Vector3")
            fakeVolumes = {[7] = 50}
            local apis = api.world.GetWorldAPIs()
            local dist, volume = apis.volumes:Raycast(V:new(50, 10, 0), V:new(0, -1, 0))
            local h = apis.editors:CreateUndoOperationsHierarchy()
            h:RemoveVolume(volume, false)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        self.assertIn('hier.RemoveVolume(@h,y50:10:0:0:-1:0,b0)', self.batch())

    def test_brush_stroke_survives_the_editor_previewing_anew_every_frame(self):
        self.lua.execute('''
            local V = require("Vector3")
            local apis = api.world.GetWorldAPIs()
            local sel, preview = {}, nil
            for i = 1, 3 do
                apis.volumes:AppendBrushHandles(2, 1, V:new(i, 0, 0), 4, 1, sel)
                apis.volumes:AppendBrushHandles(2, 1, V:new(i, 0, 0), 4, 1, sel)   -- same frame twice: once
                if preview then api.undo.CancelPreview(preview) end
                local h = apis.editors:CreateUndoOperationsHierarchy()
                local c = h:CreateCompositeObject({})
                apis.volumes:CreateMoveObjectsForControlHandles(c, h, sel)
                local wait
                wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            end
            volumeLog = {}
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.batch()
        self.assertEqual(batch.count('volumes.AppendBrushHandles('), 3, batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['painted 1,1,2,2,3,3'])   # the author's own world
        self.lua.execute('volumeLog = {}')
        self.replay(batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['painted 1,2,3'])

    def test_long_brush_stroke_travels_in_parts(self):
        self.lua.execute('''
            local V = require("Vector3")
            local apis = api.world.GetWorldAPIs()
            local sel = {}
            for i = 1, 120 do apis.volumes:AppendBrushHandles(2, 1, V:new(i + 0.123456, 0, 0), 4, 1, sel) end
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            apis.volumes:CreateMoveObjectsForControlHandles(c, h, sel)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
            volumeLog = {}
        ''')
        self.tick()
        parts = [c[len('sync:cmd|'):] for c in self.records('sync:cmd|')]
        self.assertGreater(len(parts), 1)
        self.assertTrue(all(len(x) <= 3000 for x in parts))
        # Another player's change arrives between the parts; order of parts does not matter.
        self.replay(parts[-1], '!park.SetParkName(sMitte)', *parts[:-1])
        log = list(self.lua.eval('volumeLog').values())
        self.assertEqual(len(log), 1)
        self.assertEqual(log[0].count(','), 119)
        self.assertIn('name Mitte', list(self.lua.eval('mgmt').values()))

    def test_stamp_or_pool_outline_lands_where_the_author_put_it(self):
        self.lua.execute('''
            local V, Q, T = require("Vector3"), require("Quaternion"), require("TransformQ")
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            local c = h:CreateCompositeObject({})
            local outline = {sRenderType = "PoolTiles", nClipPriority = 2,
                {vPos = V:new(0, 0, 0), r = 0}, {vPos = V:new(4, 0, 0), r = 0.5}, {vPos = V:new(4, 0, 4), r = 0}}
            apis.volumes:CreateMoveObjectForVolumeOutline(c, h, outline, 2, 1)
            c:SetCompositeOriginToOBBCentre()
            c:SetTransform(T.FromOrPos(Q.Identity, V:new(30, 0, 40)))
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
            volumeLog = {}
        ''')
        self.tick()
        batch = self.batch()
        self.assertIn('vPos=v4:0:4', batch)
        self.assertIn('sRenderType=sPoolTiles', batch)
        self.lua.execute('rides = {}')
        self.replay(batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['PoolTiles 3 points centred at 30,40'])

    def test_deleted_path_piece_of_a_selection_is_found_by_a_probe(self):
        self.lua.execute('''
            chunkPos[900], chunkVolume[900] = {12, 0, 8}, 7
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            require("Editors.Scenery.Utils.SceneryUtils").DeleteMultiSelection_Core({chunks = {900}}, apis, nil, h)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.batch()
        self.assertIn('hier.AddVolumeChunkToCompositeObject(@h,@r1,k12:0:8,b0)', batch)
        self.lua.execute('chunkPos, chunkVolume = {[901] = {12, 0, 8}}, {[901] = 70}; volumeLog = {}')
        self.replay(batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['chunk removed 901'])

    def test_a_ray_hitting_the_collision_child_still_finds_the_chunk(self):
        # In the game the ray hits the chunk's collision entity; the chunk with the volume id
        # sits two levels up (VolumeChunk > VolumeBase > VolumeRoot).
        self.lua.execute('''
            chunkPos, chunkVolume, parentOf = {[900] = {12, 0, 8}, [902] = {12, 0, 8}}, {[900] = 7}, {[902] = 903, [903] = 900}
            local apis = api.world.GetWorldAPIs()
            local h = apis.editors:CreateUndoOperationsHierarchy()
            require("Editors.Scenery.Utils.SceneryUtils").DeleteMultiSelection_Core({chunks = {900}}, apis, nil, h)
            local wait, preview = api.undo.PreviewChangeList(h:GetFullUndoChangeList())
            api.undo.CommitPreview(preview)
        ''')
        self.tick()
        batch = self.batch()
        self.assertIn('hier.AddVolumeChunkToCompositeObject(@h,@r1,k12:0:8,b0)', batch)
        self.lua.execute('''chunkPos, chunkVolume, parentOf = {[911] = {12, 0, 8}}, {[901] = 70}, {[911] = 912, [912] = 901}
            volumeLog = {}''')
        self.replay(batch)
        self.assertEqual(list(self.lua.eval('volumeLog').values()), ['chunk removed 901'])

    def test_nested_tables_round_trip(self):
        out = self.lua.eval('''(function()
            local R = require("pc2coop.replay")
            local t = {a = 1, {b = true, c = {d = "x y"}}}
            local text = R._encode(t, {}, 1)
            local back = R._decode(text, {})
            return text .. "|" .. tostring(back.a) .. "|" .. tostring(back[1].b) .. "|" .. back[1].c.d
        end)()''')
        self.assertTrue(out.endswith('|1|true|x y'), out)


@unittest.skipIf(LuaRuntime is None, 'Optional lupa.lua53 runtime is not installed')
class RunTests(unittest.TestCase):
    """A friend's blueprint arrives as many scenery changes; they must not take one commit each."""
    setUp = SyncTests.setUp
    records = SyncTests.records
    tick = SyncTests.tick

    def part_count(self):
        return self.lua.eval('(function() local n=0; for _ in pairs(game.parts) do n=n+1 end; return n end)()')

    def receive(self, lines):
        self.lua.eval('function(t) sync.Receive(t) end')(chr(10).join(lines))

    def test_many_upserts_share_commits_and_deletes_too(self):
        self.receive([f'U|{i}|g{i}|Vici|1|Pipe|{i}|0|5|0|0|0|1|1' for i in range(1, 101)])
        self.tick(60)
        self.assertEqual(self.part_count(), 100)
        self.assertEqual(self.lua.eval('commits'), 2)       # 64 + 36
        self.assertEqual(self.records('sync:applied|')[-1], 'sync:applied|100')
        self.assertEqual(self.records('sync:up|'), [])
        self.receive([f'D|{100 + i}|g{i}|Vici|2' for i in range(1, 101)])
        self.tick(60)
        self.assertEqual(self.part_count(), 0)
        self.assertEqual(self.lua.eval('commits'), 4)
        self.assertEqual(self.records('sync:del|'), [])

    def test_same_object_twice_in_a_run_ends_at_the_last_state(self):
        self.receive(['U|1|g1|Vici|1|Pipe|1|0|5|0|0|0|1|1', 'U|2|g2|Vici|1|Pipe|2|0|5|0|0|0|1|1',
                      'U|3|g1|Vici|2|Pipe|40|0|5|0|0|0|1|1'])
        self.tick(30)
        self.assertEqual(self.part_count(), 2)
        xs = sorted(self.lua.eval('(function() local t={} for _, v in pairs(game.parts) do t[#t+1]=v.p:GetX() end return t end)()').values())
        self.assertEqual(xs, [2, 40])

    def test_one_refused_part_does_not_block_the_rest_of_the_run(self):
        # The fake refuses any commit that contains the resource "Bad".
        self.lua.execute('''
            local can = api.undo.CanCommitPreview
            api.undo.CanCommitPreview = function(token)
                for _, e in ipairs(token.cl.hierarchy.ops) do if e.resource == "Bad" then return false end end
                return true
            end
        ''')
        lines = [f'U|{i}|g{i}|Vici|1|{"Bad" if i == 7 else "Pipe"}|{i}|0|5|0|0|0|1|1' for i in range(1, 21)]
        self.receive(lines)
        self.tick(400)
        self.assertEqual(self.part_count(), 19)
        self.assertEqual(len(self.records('sync:run-split|')), 1)
        self.assertEqual(self.records('sync:desync|'), [])
        self.assertEqual(len(self.records('sync:heal|')), 1)
        self.assertIn('sync:heal|7|g7|', self.records('sync:heal|')[0])
