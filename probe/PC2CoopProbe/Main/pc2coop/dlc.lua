-- Original MIT code. DLC of rides (FEAT-038): scenery is checked per part (session.lua), rides
-- here, in three places, because building a ride from a DLC the game does not own takes that
-- game down (two real PCs, issue #2):
--   1. The builder's own placement. The game checks its own DLC when a placement with a move
--      object is committed (SingleFeatureUndoablePlacementModeBase._CommitPreview: the move
--      object's GetRequiredDLC, api.content.GetUnownedMask, OpenDLCPopup, SetCancelMode). In a
--      session the DLC another player lacks counts as not owned for that one question, and our
--      note replaces the game's shop window: the game's own cancel path runs. Rides only
--      (flat rides, flume platforms, blueprints with rides); scenery keeps its per-part guard.
--   2. The host, for what arrives anyway (a player joined meanwhile): the builder sends the
--      ride's DLC with the change (cmd, ride), the host does not pass it on.
--   3. Every game before it builds a ride it got: a composite whose DLC this game does not own
--      is not committed (error "dlc-missing:<bits>"), always, also with "allow all content".
-- Masks are counted bit by bit with whole numbers (% and //): "/" in the game's Lua is not exact
-- above 2^24 (seen in the test copy, 2026-11-24). The game's masks have 9 bits (DLC_AllStoreContent 510).
local global = _G
local Dlc = {}
local shared = global.require("pc2coop.shared")

local function whole(x)
    x = global.tonumber(x) or 0
    return global.math.tointeger(x) or global.math.floor(x)
end

-- The bits of need that mask does not have.
function Dlc.Missing(mask, need)
    mask, need = whole(mask), whole(need)
    local out, bit = 0, 1
    while need > 0 do
        if need % 2 == 1 and mask % 2 == 0 then out = out + bit end
        need, mask, bit = need // 2, mask // 2, bit * 2
    end
    return out
end

-- The bits that are in a or in b.
function Dlc.Or(a, b)
    a = whole(a)
    return a + Dlc.Missing(a, b)
end

-- The bits that are in a and in b.
function Dlc.And(a, b)
    a = whole(a)
    return a - Dlc.Missing(b, a)
end

-- The DLC an editor object (composite, move object) needs: 0 for the base game or unknown.
function Dlc.Need(object)
    if object == nil then return 0 end
    local ok, need = global.pcall(function() return object:GetRequiredDLC() end)
    need = ok and global.tonumber(need) or 0
    return need > 0 and global.math.floor(need) or 0
end

local function rawUnowned()
    local content = global.api.content
    return global.rawget(content, "__pc2coopUnowned") or content.GetUnownedMask
end

-- The DLC of object that this game does not own (the game's own answer).
function Dlc.Unowned(object)
    local need = Dlc.Need(object)
    if need == 0 then return 0 end
    local ok, unowned = global.pcall(rawUnowned(), need)
    return ok and global.tonumber(unowned) or 0
end

-- Place 3: before a received ride is committed here.
function Dlc.AssertOwned(objects)
    for _, object in global.ipairs(objects or {}) do
        local unowned = Dlc.Unowned(object)
        if unowned > 0 then global.error(global.string.format("dlc-missing:%.0f", unowned), 0) end
    end
end

-- Place 1: what another player lacks of a placement with rides (bits, names, need).
local function othersLack(mode)
    local object = mode.cMoveObject
    if object == nil then return 0 end
    local okR, rides = global.pcall(function() return object:ContainsRides() end)
    if not (okR and rides) then return 0 end
    local need = Dlc.Need(object)
    local lacking = shared.lackingDlc
    if need == 0 or global.type(lacking) ~= "function" then return 0 end
    local names, bits = lacking(need)
    if global.type(names) ~= "table" or #names == 0 then return 0 end
    return global.tonumber(bits) or 0, names, need
end

local function wrapCommit(class)
    if global.type(class) ~= "table" or global.type(class._CommitPreview) ~= "function" then return false end
    -- A class made after this copies the wrapper and the mark from its base (Object.class).
    if global.rawget(class, "__pc2coopCommit") then return true end
    local commit = class._CommitPreview
    global.rawset(class, "__pc2coopCommit", commit)
    class._CommitPreview = function(self, ...)
        -- The blueprint mode calls its base's commit: checked once.
        if global.rawget(self, "__pc2coopChecking") then return commit(self, ...) end
        global.rawset(self, "__pc2coopChecking", true)
        local ok, bits, names, need = global.pcall(othersLack, self)
        local refused = ok and bits and bits > 0
        if refused then
            shared.dlcPending = bits
            -- No shop window for a DLC this player owns: nil is "no popup", the game cancels.
            global.rawset(self, "OpenDLCPopup", function(mode) global.rawset(mode, "OpenDLCPopup", nil) end)
            local note = shared.dlcRefused
            if global.type(note) == "function" then global.pcall(note, need, names) end
        end
        local results = global.table.pack(global.pcall(commit, self, ...))
        global.rawset(self, "__pc2coopChecking", nil)
        if refused then
            shared.dlcPending = nil
            global.rawset(self, "OpenDLCPopup", nil)
        end
        if not results[1] then global.error(results[2], 0) end
        return global.table.unpack(results, 2, results.n)
    end
    return true
end

-- The placement modes that commit through the base: each has its own copy of the method
-- (Object.class copies a base's fields into the class when the class is made).
local MODES = {"Editors.Shared.SingleFeatureUndoablePlacementModeBase", "Editors.FlatRide.FlatRidePlacementMode",
    "Editors.FlatRide.FlumePlatformPlacementMode", "Editors.TrackStation.TrackPlacementMode",
    "Editors.Shared.MultiFeatureMoveMode", "Editors.Blueprint.BlueprintPlacementMode"}

-- Installed once on the engine's tables; onRefused(need, names) of the newest module instance.
-- Returns how many placement modes are checked.
function Dlc.Install(onRefused)
    shared.dlcRefused = onRefused
    local content = global.api.content
    if global.type(content) ~= "table" or global.type(content.GetUnownedMask) ~= "function" then return 0 end
    if not global.rawget(content, "__pc2coopUnowned") then
        local unowned = content.GetUnownedMask
        global.rawset(content, "__pc2coopUnowned", unowned)
        content.GetUnownedMask = function(mask, ...)
            local result = unowned(mask, ...)
            local pending = shared.dlcPending
            if pending then
                -- One question only: the placement's own check right after it was set.
                shared.dlcPending = nil
                result = Dlc.Or(result, Dlc.And(mask, pending))
            end
            return result
        end
    end
    local count = 0
    for _, name in global.ipairs(MODES) do
        local ok, class = global.pcall(global.require, name)
        if ok then
            local okW, wrapped = global.pcall(wrapCommit, class)
            if okW and wrapped then count = count + 1 end
        end
    end
    return count
end

return Dlc
