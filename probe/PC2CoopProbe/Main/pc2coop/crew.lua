-- Original MIT code. Staff and mascots for everyone (FEAT-083, 2.4.0): hiring, moving, firing.
-- The game hires through Editors.Staff.StaffPlacementMode (a random member made from a prefab,
-- put on a path) and fires through Helpers.StaffUtils.Fire. Both are hooked (database) and
-- reported to the session through shared.onStaff; the host gives each new member an id and the
-- others repeat what happened. Numbered lines (sync.Receive, like the scenery ones):
--   W|seq|gid|prefab|x|y|z        someone hired a member there     E|seq|gid|entity  our hire's id
--   V|seq|ref|x|y|z|raw           a member was moved               F|seq|ref|raw     fired
-- ref = the host's id (w...), raw = the member's raw name in the host's game. Staff that was in
-- the park before is found by its raw name: it is saved with the park, so after loading the
-- host's park every game has the same one. Members made here for a friend's hire get their own
-- random name; for them the id counts.
-- A member made by script is in the game's staff table one frame after its request is done;
-- any staff call before that reads past the table and takes the game down (test copy 2.4.0:
-- SetStaffMemberSuspended, HasStaffBrain, GetStaffMemberType). GetIsStaffMember is safe and
-- turns true with the entry: nothing else is called on a member before it says so.
local global = _G
local Crew = {}

local emit = function() end
local byGid, gidOf = {}, {}   -- gid -> entity, entity -> gid (this game)
local queue = {}              -- hires waiting, oldest first: {gid, prefab, x, y, z}
local current = nil           -- the hire being made: {job, entity, token, frames, phase, wait}
local MARGIN = 30             -- frames after GetIsStaffMember before the first other call
local GIVE_UP = 1800          -- a hire that never gets ready is dropped (and its entity removed)
Crew.PREFABS = {Janitor = true, Mechanic = true, Vendor = true, Lifeguard = true, RideAttendant = true,
    Security = true, ChiefBeef = true, Gulpee = true, CosmicCow = true, QueenSplash = true, KingCoaster = true,
    Bard = true, VivaLaVegan = true, Diver = true, SharkMascot = true, Viking = true, Wizard = true,
    ToyMascot = true, Mayor = true, PopcornMascot = true, QueenScream = true, KingGhoster = true,
    WiggleBones = true, MissElly = true, PirateKing = true, PrincessAmelie = true, DexR = true}
-- Mascots from a DLC (StaffPoolDataStoreComponent): never made in a game without it.
Crew.DLC = {Wizard = "DLC_PDLC2", ToyMascot = "DLC_PDLC3", Mayor = "DLC_PDLC4", PopcornMascot = "DLC_PDLC5",
    QueenScream = "DLC_PDLC6", KingGhoster = "DLC_PDLC6", WiggleBones = "DLC_PDLC6"}

local function apis() return global.api.world.GetWorldAPIs() end

local function number(value)
    local n = global.tonumber(value)
    if not n or n ~= n or global.math.abs(n) > 1e6 then return nil end
    return n
end

local function fmt(n) return global.string.format("%.2f", n) end

-- Ids and raw names travel in lines: no field separators, short, printable.
function Crew.CleanRef(text)
    text = global.tostring(text or "")
    if #text == 0 or #text > 48 or not global.string.match(text, "^[%w _%.%-':]+$") then return nil end
    return text
end

-- The DLC bit a prefab needs (0 = base game).
function Crew.Need(prefab)
    local name = Crew.DLC[prefab or ""]
    if not name then return 0 end
    local ok, bit = global.pcall(function() return global.api.content[name] end)
    return ok and global.tonumber(bit) or 0
end

local function owned(prefab)
    local need = Crew.Need(prefab)
    if need == 0 then return true end
    local content = global.api.content
    local unownedMask = global.rawget(content, "__pc2coopUnowned") or content.GetUnownedMask
    local ok, unowned = global.pcall(unownedMask, need)
    return not ok or (global.tonumber(unowned) or 0) == 0
end

local function isMember(entity)
    if global.type(entity) ~= "number" then return false end
    local ok, member = global.pcall(function() return apis().staff:GetIsStaffMember(entity) end)
    return ok and member == true
end

function Crew.IsMember(entity) return isMember(entity) end

local function rawName(entity)
    if not isMember(entity) then return nil end
    local ok, name = global.pcall(function() return apis().staff:GetStaffRawName(entity) end)
    return ok and Crew.CleanRef(name) or nil
end

-- The member a line means here: by id, else by raw name among the members of this game.
function Crew.Find(ref, raw)
    local entity = ref and byGid[ref]
    if entity and isMember(entity) then return entity end
    raw = Crew.CleanRef(raw) or (ref and global.string.match(ref, "^n:(.+)$"))
    if not raw then return nil end
    local ok, all = global.pcall(function() return apis().staff:GetAllStaffEntities() end)
    if not ok or global.type(all) ~= "table" then return nil end
    for _, candidate in global.ipairs(all) do
        if rawName(candidate) == raw then
            if ref and not global.string.match(ref, "^n:") then byGid[ref], gidOf[candidate] = candidate, ref end
            return candidate
        end
    end
    return nil
end

-- How this game names a member in a line: its id if the host gave one, else its raw name.
function Crew.Ref(entity)
    local gid = gidOf[entity]
    local raw = rawName(entity) or ""
    return gid or ("n:" .. raw), raw
end

-- Local events (the hooks in the database call these through shared.onStaff) -> session lines.
function Crew.LocalLine(action, entity, prefab, x, y, z)
    if action == "hire" then
        if not Crew.PREFABS[prefab or ""] or not number(x) or not number(y) or not number(z) then return nil end
        return "staff|hire|" .. prefab .. "|" .. fmt(x) .. "|" .. fmt(y) .. "|" .. fmt(z) .. "|" .. global.tostring(entity)
    end
    local ref, raw = Crew.Ref(entity)
    -- A member without an id or a usable name cannot be found in any other game.
    if ref == "n:" or not Crew.CleanRef(ref) then return nil end
    if action == "move" then
        if not number(x) or not number(y) or not number(z) then return nil end
        return "staff|move|" .. ref .. "|" .. fmt(x) .. "|" .. fmt(y) .. "|" .. fmt(z) .. "|" .. raw
    elseif action == "fire" then
        return "staff|fire|" .. ref .. "|" .. raw
    end
    return nil
end

local function place(entity, x, y, z)
    local V = global.require("Vector3")
    local pos = V:new(x, y, z)
    global.api.transform.SetPosition(entity, pos)
    local w = apis()
    w.staff:SetStaffMemberSuspended(entity, false, nil)
    w.staff:SetStaffMemberParkZone(entity, w.park:GetParkZoneIDFromPoint(pos))
end

-- A numbered line from the session (W, E, V, F): applied at once; hires wait in the queue.
function Crew.Receive(f)
    local kind = f[1]
    if kind == "W" then
        local gid, prefab = Crew.CleanRef(f[3]), f[4]
        local x, y, z = number(f[5]), number(f[6]), number(f[7])
        if not gid or not Crew.PREFABS[prefab or ""] or not x or not y or not z then
            emit("crew:bad-line|" .. global.tostring(kind)); return
        end
        if byGid[gid] then return end
        if not owned(prefab) then emit("crew:dlc-missing|" .. prefab .. "|" .. Crew.Need(prefab)); return end
        queue[#queue+1] = {gid = gid, prefab = prefab, x = x, y = y, z = z}
    elseif kind == "E" then
        local gid, entity = Crew.CleanRef(f[3]), global.tonumber(f[4])
        if gid and entity then byGid[gid], gidOf[entity] = entity, gid; emit("crew:id|" .. gid) end
    elseif kind == "V" or kind == "F" then
        local ref = Crew.CleanRef(f[3])
        local raw = kind == "V" and f[7] or f[4]
        local entity = ref and Crew.Find(ref, raw)
        if not entity then
            -- Not made here yet: a hire of the same id still in the queue gets it afterwards.
            for _, job in global.ipairs(queue) do
                if job.gid == ref then
                    if kind == "F" then job.fired = true else job.x, job.y, job.z = number(f[4]) or job.x, number(f[5]) or job.y, number(f[6]) or job.z end
                    return
                end
            end
            if current and current.job.gid == ref then
                if kind == "F" then current.job.fired = true else current.job.x, current.job.y, current.job.z = number(f[4]) or current.job.x, number(f[5]) or current.job.y, number(f[6]) or current.job.z end
                return
            end
            emit("crew:unknown|" .. kind .. "|" .. global.tostring(ref)); return
        end
        if kind == "F" then
            local ok, failure = global.pcall(function() apis().staff:FireStaffMember(entity) end)
            emit("crew:fired|" .. global.tostring(ref) .. "|" .. global.tostring(ok and "ok" or failure))
        else
            local x, y, z = number(f[4]), number(f[5]), number(f[6])
            if not x or not y or not z then return end
            local ok, failure = global.pcall(place, entity, x, y, z)
            emit("crew:moved|" .. global.tostring(ref) .. "|" .. global.tostring(ok and "ok" or failure))
        end
    end
end

-- One step per frame for the hire being made.
function Crew.Tick()
    if not current then
        local job = global.table.remove(queue, 1)
        if not job then return end
        current = {job = job, frames = 0, phase = "make"}
    end
    local c = current
    c.frames = c.frames + 1
    if c.phase == "make" then
        local ok, entity = global.pcall(function()
            c.token = global.api.entity.CreateRequestCompletionToken()
            return apis().staff:GenerateRandomStaff(c.job.prefab, 0, c.token)
        end)
        if not ok or global.type(entity) ~= "number" then
            emit("crew:hire-failed|" .. c.job.gid .. "|" .. global.tostring(entity)); current = nil; return
        end
        c.entity, c.phase = entity, "token"
    elseif c.phase == "token" then
        local ok, done = global.pcall(global.api.entity.HaveRequestsCompleted, c.token)
        if ok and done then c.phase = "member" end
    elseif c.phase == "member" then
        if isMember(c.entity) then c.phase, c.wait = "margin", MARGIN end
    elseif c.phase == "margin" then
        c.wait = c.wait - 1
        if c.wait <= 0 then
            local job = c.job
            local ok, failure = global.pcall(place, c.entity, job.x, job.y, job.z)
            if ok then
                byGid[job.gid], gidOf[c.entity] = c.entity, job.gid
                emit("crew:hired|" .. job.gid .. "|" .. job.prefab)
                if job.fired then global.pcall(function() apis().staff:FireStaffMember(c.entity) end) end
            else
                emit("crew:hire-failed|" .. job.gid .. "|" .. global.tostring(failure))
            end
            current = nil
            return
        end
    end
    if current and current.frames > GIVE_UP then
        emit("crew:hire-timeout|" .. c.job.gid .. "|" .. c.phase)
        if c.entity and c.phase ~= "margin" then global.pcall(global.api.entity.DestroyEntity, c.entity) end
        current = nil
    end
end

function Crew.Pending() return #queue + (current and 1 or 0) end

-- Every member of this game (2.4.0, the session's staff check).
function Crew.All()
    local out = {}
    local ok, all = global.pcall(function() return apis().staff:GetAllStaffEntities() end)
    if ok and global.type(all) == "table" then
        for _, entity in global.ipairs(all) do if isMember(entity) then out[#out+1] = entity end end
    end
    return out
end

-- Fires a member of this game only (the host has it no more); no line goes out.
function Crew.FireHere(entity)
    if not isMember(entity) then return false end
    local ok = global.pcall(function() apis().staff:FireStaffMember(entity) end)
    return ok
end

-- Where a member is now (for sending its hire again).
function Crew.Position(entity)
    if not isMember(entity) then return nil end
    local ok, x, y, z = global.pcall(function()
        local p = global.api.transform.CalculateWorldTransform(entity):GetPos()
        return p:GetX(), p:GetY(), p:GetZ()
    end)
    if ok and number(x) and number(y) and number(z) then return x, y, z end
    return nil
end

function Crew.Init(logger) emit = logger or emit end

-- Park end: ids belong to this park.
function Crew.Reset() byGid, gidOf, queue, current = {}, {}, {}, nil end

-- Game hooks (database). The placement mode commits a hire or a move; StaffUtils.Fire fires.
-- They only report through shared.onStaff (set by the park's sync while a session runs).
function Crew.HookPlacement(module, trace)
    if global.rawget(module, "__pc2coopCrew") then return end
    local commit = module._CommitStaffMember
    if global.type(commit) ~= "function" then trace("crew:placement-hook-unavailable"); return end
    global.rawset(module, "__pc2coopCrew", true)
    module._CommitStaffMember = function(self, pos, fromCancellation, ...)
        local entity, isNew, prefab = self.staffEntityID, self.bCreateNew, self.sStaffPrefab
        local results = global.table.pack(commit(self, pos, fromCancellation, ...))
        global.pcall(function()
            local onStaff = global.require("pc2coop.shared").onStaff
            if not onStaff or not entity or not pos then return end
            local x, y, z = pos:GetX(), pos:GetY(), pos:GetZ()
            if isNew then
                if not fromCancellation then onStaff("hire", entity, prefab, x, y, z) end
            else
                onStaff("move", entity, nil, x, y, z)
            end
        end)
        return global.table.unpack(results, 1, results.n)
    end
    trace("crew:placement-hooked")
end

function Crew.HookFire(module, trace)
    if global.rawget(module, "__pc2coopCrew") then return end
    local fire = module.Fire
    if global.type(fire) ~= "function" then trace("crew:fire-hook-unavailable"); return end
    global.rawset(module, "__pc2coopCrew", true)
    module.Fire = function(staffAPI, entity, ...)
        -- The line needs the member's id and name while it is still a member.
        local onStaff
        global.pcall(function() onStaff = global.require("pc2coop.shared").onStaff end)
        if onStaff then global.pcall(onStaff, "fire", entity) end
        return fire(staffAPI, entity, ...)
    end
    trace("crew:fire-hooked")
end

return Crew
