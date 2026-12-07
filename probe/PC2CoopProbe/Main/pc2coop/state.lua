-- Original MIT code. S4 of the sync foundation (docs/architecture/SYNC_GRUNDLAGE.md): the
-- host's live park state as one picture every two seconds, and the steps a player's game
-- takes so that its own park matches it. Events (time, K lines) still go out at once; the
-- picture catches what got lost or happened only at the host (breakdowns, repairs).
-- Wire, host -> player (session.lua sends, validates, applies):
--   st|<paused 0/1>|<speed 1-3>|<park open 0/1>|<hour>|<day>|<guests>|<year>|<month>|<day of month>|<part of the day>
--   rs|<i>|<n>|<key>:<o|c|t><broken 0/1>:<condition 0-100>,...   rides, n pieces of at most 3600 characters
--   fs|<i>|<n>|<gid>:<open 0/1>,...   facilities (shops, toilets, ...), since Phase C
--   ps|<i>|<n>|<W key>:<open 0/1>,...  pools (named by place, Sync.EntityToGid), since Phase D
-- Rides are named by their shared id (Sync.RideKey: F<x>_<y>_<z>, decimetres), facilities by
-- their scenery id (Sync.EntityToGid).
-- Phase C (2026-12-04, test copy, a pizza stand): facilities GetAllFacilityEntityIDs/IsOpen/
-- CanBeOpened/SetOpen, park GetTimeOfMonth with Year/Month/Day/Prop, the sandbox guest cap.
-- Not called on purpose: api.time.GetTimeScaleRate without arguments took the test copy down.
-- Every game call is in pcall and was tried in the test copy (2026-12-03, a teacups ride):
-- rides IsOpen/IsTesting/GetAllRides/GetStationsForRide, ridestation IsBrokenDown/
-- GetMaintenanceLevel/RequestBreakdown/SetMaintenanceLevel, attractions Open/Close/Test,
-- park IsParkOpenForGuests/SetParkOpenForGuests. Not called on purpose: attractions:IsOpen
-- and its neighbours - one of those reads took the test copy down.
local global = _G
local State = {}
local World = global.require("pc2coop.world")

State.MAX_RIDES = 400
State.WEAR_STEP = 10      -- condition points apart before a player's ride is set to the host's
State.BREAK_AGAIN = 1200  -- frames: a ride broken here for the host is not broken again sooner
State.MAX_FACILITIES = 600
State.FACILITY_AGAIN = 1800  -- frames: a facility set here for the host is not set again sooner
State.CLOCK_BEHIND = 0.01    -- part of a day this game may be behind before it catches up
State.CLOCK_CAUGHT = 0.002   -- ... and how close it gets before it stops

local rideKey = function() return nil end
local facilityGid = function() return nil end

function State.Init(toKey, toGid)
    rideKey = toKey or rideKey
    facilityGid = toGid or facilityGid
end

local function apis() return global.api.world.GetWorldAPIs() end

-- The game's own function, not the one replay.lua records: making this game match the
-- host is no change of this player's to pass on.
local function raw(key, method)
    local ok, Replay = global.pcall(global.require, "pc2coop.replay")
    local original = ok and global.type(Replay) == "table" and Replay.Raw and Replay.Raw(key .. "." .. method)
    return original or apis()[key][method]
end

local function stationsOf(ride)
    local ok, list = global.pcall(function() return apis().rides:GetStationsForRide(ride) end)
    local out = {}
    if ok and global.type(list) == "table" then
        for _, s in global.pairs(list) do if global.type(s) == "number" then out[#out+1] = s end end
    end
    if #out == 0 then out[1] = ride end   -- a flat ride is its own station
    return out
end

-- Every ride of this game: key -> {entity, stations, status "o"/"c"/"t", broken, condition 0-100}.
-- nil when the list cannot be read: "no rides" would make the others remove theirs.
function State.Rides()
    local out = {}
    local ok, list = global.pcall(function() return apis().rides:GetAllRides() end)
    if not ok or global.type(list) ~= "table" then return nil end
    local w = apis()
    local n = 0
    for _, ride in global.pairs(list) do
        local key = global.type(ride) == "number" and rideKey(ride) or nil
        if key and n < State.MAX_RIDES then
            n = n + 1
            local r = {entity = ride, stations = stationsOf(ride), status = "c", broken = false, condition = 100}
            global.pcall(function()
                if w.rides:IsOpen(ride) == true then r.status = "o" elseif w.rides:IsTesting(ride) == true then r.status = "t" end
            end)
            for _, s in global.ipairs(r.stations) do
                local okB, broken = global.pcall(function() return w.ridestation:IsBrokenDown(s) end)
                if okB and broken == true then r.broken = true end
            end
            local okM, level = global.pcall(function() return w.ridestation:GetMaintenanceLevel(r.stations[1]) end)
            if okM and global.type(level) == "number" then r.condition = global.math.floor(level * 100 + 0.5) end
            out[key] = r
        end
    end
    return out
end

-- Every facility of this game: gid -> {entity, open}.
function State.Facilities()
    local out, n = {}, 0
    local ok, list = global.pcall(function() return apis().facilities:GetAllFacilityEntityIDs() end)
    if not ok or global.type(list) ~= "table" then return out end
    local w = apis()
    for _, entity in global.pairs(list) do
        local gid = global.type(entity) == "number" and n < State.MAX_FACILITIES and facilityGid(entity) or nil
        if global.type(gid) == "string" and #gid <= 64 and global.string.match(gid, "^[%w_%.%-]+$") then
            local okO, open = global.pcall(function() return w.facilities:IsOpen(entity) end)
            if okO then
                n = n + 1
                out[gid] = {entity = entity, open = open == true}
            end
        end
    end
    return out
end

-- Every pool of this game: W key -> {entity, open} (test copy 2026-12-04, a small pool from
-- the game's own blueprint: GetAllPools, GetIsPoolOpen, SetPoolOpen).
function State.Pools()
    local out, n = {}, 0
    local ok, list = global.pcall(function() return apis().pools:GetAllPools() end)
    if not ok or global.type(list) ~= "table" then return out end
    local w = apis()
    for _, pool in global.pairs(list) do
        local key = global.type(pool) == "number" and n < State.MAX_FACILITIES and facilityGid(pool) or nil
        if global.type(key) == "string" and global.string.match(key, "^W%-?%d+_%-?%d+_%-?%d+$") then
            local okO, open = global.pcall(function() return w.pools:GetIsPoolOpen(pool) end)
            if okO then
                n = n + 1
                out[key] = {entity = pool, open = open == true}
            end
        end
    end
    return out
end

-- Terrain (Phase D): the sum of the ground heights in a 64 m cell, sampled on an 8 m grid with
-- the voxel terrain's own ray (World.CursorPoint uses the same call). nil when it cannot be read.
State.TERRAIN_STEP = 8
function State.TerrainCell(cell, size)
    local cx, cz = global.string.match(cell or "", "^(%-?%d+)_(%-?%d+)$")
    cx, cz = global.tonumber(cx), global.tonumber(cz)
    if not cx then return nil end
    local ok, sum = global.pcall(function()
        local V = global.require("Vector3")
        local terrain = apis().voxelterrain
        local id = terrain:GetPrimaryVoxelTerrainEntityID()
        local down, total = V:new(0, -1, 0), 0
        local n = global.math.floor(size / State.TERRAIN_STEP)
        for i = 0, n - 1 do
            for j = 0, n - 1 do
                local x, z = cx * size + (i + 0.5) * State.TERRAIN_STEP, cz * size + (j + 0.5) * State.TERRAIN_STEP
                local d = terrain:RayCast(id, V:new(x, 500, z), down, 1000)
                if global.type(d) == "number" then total = total + (500 - d) end
            end
        end
        return total
    end)
    return ok and sum or nil
end

-- Cells whose terrain differs by more than a metre in all (tolerance against rounding).
function State.TerrainDiffers(host, here)
    return host and here and global.math.abs(host - here) > 1.0
end

-- The park's clock: year, month, day of the month and the part of the day gone.
function State.Clock()
    local ok, y, m, d, p = global.pcall(function()
        local t = apis().park:GetTimeOfMonth()
        return t:Year(), t:Month(), t:Day(), t:Prop()
    end)
    if ok and global.type(y) == "number" and global.type(p) == "number" then return {year = y, month = m, day = d, prop = p} end
    return nil
end

-- The local picture: time, park open, clock, guests, rides, facilities.
function State.Read()
    local paused, speed = World.Time()
    local s = {paused = paused, speed = speed, rides = State.Rides(), facilities = State.Facilities(), clock = State.Clock(),
        pools = State.Pools(), sandbox = State.Sandbox()}
    global.pcall(function() s.open = apis().park:IsParkOpenForGuests() == true end)
    global.pcall(function() s.hour, s.day = apis().park:GetTimeOfDayActual(), apis().park:GetParkDay() end)
    global.pcall(function() s.guests = apis().guests:GetNumGuests() end)
    return s
end

local function flag(v) if v == nil then return "-" end return v and "1" or "0" end
local function whole(v) v = global.tonumber(v); return v and global.string.format("%.0f", v) or "-" end

-- Host: the picture as wire lines (st first, then the rides in pieces).
function State.Lines(s, chunks)
    local c = s.clock
    local lines = {"st|" .. flag(s.paused) .. "|" .. whole(s.speed) .. "|" .. flag(s.open) .. "|" .. whole(s.hour)
        .. "|" .. whole(s.day) .. "|" .. whole(s.guests) .. "|" .. (c and (whole(c.year) .. "|" .. whole(c.month) .. "|"
        .. whole(c.day) .. "|" .. global.string.format("%.6f", c.prop)) or "-|-|-|-")}
    local items = {}
    for key, r in global.pairs(s.rides or {}) do
        items[#items+1] = key .. ":" .. r.status .. (r.broken and "1" or "0") .. ":" .. whole(r.condition)
    end
    global.table.sort(items)
    if s.rides then
        local parts = chunks(items)
        for i, text in global.ipairs(parts) do lines[#lines+1] = "rs|" .. i .. "|" .. #parts .. "|" .. text end
    end
    local open = {}
    for gid, f in global.pairs(s.facilities or {}) do open[#open+1] = gid .. ":" .. (f.open and "1" or "0") end
    global.table.sort(open)
    if #open > 0 then
        local parts = chunks(open)
        for i, text in global.ipairs(parts) do lines[#lines+1] = "fs|" .. i .. "|" .. #parts .. "|" .. text end
    end
    local pools = {}
    for key, p in global.pairs(s.pools or {}) do pools[#pools+1] = key .. ":" .. (p.open and "1" or "0") end
    global.table.sort(pools)
    if #pools > 0 then
        local parts = chunks(pools)
        for i, text in global.ipairs(parts) do lines[#lines+1] = "ps|" .. i .. "|" .. #parts .. "|" .. text end
    end
    local sandbox = State.SandboxLine(s.sandbox)
    if sandbox then lines[#lines+1] = sandbox end
    return lines
end

local function count(text, top)
    local n = global.tonumber(text)
    if not n or n ~= n or n < 0 or n > top or n % 1 ~= 0 then return nil end
    return n
end

-- Player: the head line, checked (fields from the network).
function State.ParseHead(f)
    local s = {}
    if f[2] == "0" or f[2] == "1" then s.paused = f[2] == "1" end
    local speed = count(f[3], 3)
    if speed and speed >= 1 then s.speed = speed end
    if f[4] == "0" or f[4] == "1" then s.open = f[4] == "1" end
    s.hour, s.day, s.guests = count(f[5], 48), count(f[6], 1e6), count(f[7], 1e6)
    local y, m, d, p = count(f[8], 1e4), count(f[9], 100), count(f[10], 100), global.tonumber(f[11])
    if y and m and d and p and p == p and p >= 0 and p <= 1 then s.clock = {year = y, month = m, day = d, prop = p} end
    return s
end

-- How far this game's clock is behind the host's, in days (negative: ahead); nil when the
-- two are in another month (a day count across months is not known here).
function State.ClockBehind(host, here)
    if not host or not here or host.year ~= here.year or host.month ~= here.month then return nil end
    return (host.day + host.prop) - (here.day + here.prop)
end

-- The speed this game runs at: the host's, one step faster while the clock is behind.
-- catching: it was catching up already (it goes on until it is close).
function State.Speed(hostSpeed, behind, catching)
    if not behind then return hostSpeed, false end
    local catch = behind > State.CLOCK_BEHIND or (catching and behind > State.CLOCK_CAUGHT)
    if catch and hostSpeed < 3 then return hostSpeed + 1, true end
    return hostSpeed, false
end

-- Player: facility entries of an fs line, checked; gid -> open.
function State.ParseFacilities(text)
    local out, n = {}, 0
    for item in global.string.gmatch(global.tostring(text or ""), "[^,]+") do
        local gid, open = global.string.match(item, "^([%w_%.%-]+):([01])$")
        if gid and #gid <= 64 and n < State.MAX_FACILITIES then
            n = n + 1
            out[gid] = open == "1"
        end
    end
    return out
end

-- Steps for facilities (or pools: kind "pool") whose open state differs. tried: gid -> frame
-- this game last set it.
function State.FacilitySteps(host, here, hold, tried, now, kind)
    local steps = {}
    if hold then return steps end
    local gids = {}
    for gid in global.pairs(host) do gids[#gids+1] = gid end
    global.table.sort(gids)
    for _, gid in global.ipairs(gids) do
        local f = kind == "pool" and State.Find(here, gid) or here[gid]
        if f and f.open ~= host[gid] and (not tried[gid] or now - tried[gid] >= State.FACILITY_AGAIN) then
            steps[#steps+1] = {kind or "facility", gid, f, host[gid]}
        end
    end
    return steps
end

-- The guest cap that follows the host's guests: a tenth more, in steps of ten, at least 50.
function State.GuestCap(hostGuests)
    return global.math.max(50, global.math.ceil(hostGuests * 1.1 / 10) * 10)
end

function State.SetGuestCap(cap)
    local ok, failure = global.pcall(function()
        local environment = global.api.world.GetScript(global.api.world.GetActive()).tEnvironment
        local sandbox = environment:RequireInterface("Interfaces.ISandboxSettingsManager")
        local settings = sandbox:GetCurrentSandboxSettings()
        if settings.nGuestCap == cap then return end
        settings.nGuestCap = cap
        sandbox:SetSandboxSettings(settings)
    end)
    State.QuietBreakdowns()   -- the sandbox settings may have reset them
    return ok, failure
end

-- 2.4.0 (FEAT-258): the host's sandbox settings (pause menu "Sandkasten-Einstellungen":
-- power, litter, weather effects, staff, money, research ...) for every player, as the
-- picture line sb|key=b1,key=n0.5,... Not passed on: the guest cap (follows the host's
-- guests here) and the one-shot "...Confirm" switches (reset money, research, loans), which
-- the game clears right after use. Only true/false and numbers; this game's own keys only.
State.MAX_SANDBOX = 120
local function sandboxKeyOK(key)
    return global.type(key) == "string" and #key <= 48 and global.string.match(key, "^%a[%w_]*$") ~= nil
        and key ~= "nGuestCap" and global.string.sub(key, -7) ~= "Confirm"
end

local function sandboxManager()
    local environment = global.api.world.GetScript(global.api.world.GetActive()).tEnvironment
    return environment:RequireInterface("Interfaces.ISandboxSettingsManager")
end

function State.Sandbox()
    local ok, settings = global.pcall(function() return sandboxManager():GetCurrentSandboxSettings() end)
    if not ok or global.type(settings) ~= "table" then return nil end
    return settings
end

function State.SandboxLine(settings)
    if global.type(settings) ~= "table" then return nil end
    local items = {}
    for key, value in global.pairs(settings) do
        if sandboxKeyOK(key) then
            if global.type(value) == "boolean" then items[#items+1] = key .. "=b" .. (value and "1" or "0")
            elseif global.type(value) == "number" and value == value and global.math.abs(value) < 1e9 then
                items[#items+1] = key .. "=n" .. global.string.format("%.6g", value)
            end
        end
    end
    if #items == 0 then return nil end
    global.table.sort(items)
    while #items > State.MAX_SANDBOX do items[#items] = nil end
    local line = "sb|" .. global.table.concat(items, ",")
    while #line > 3400 do   -- one network line
        items[#items] = nil
        line = "sb|" .. global.table.concat(items, ",")
    end
    return line
end

-- Player: key -> true/false/number, checked.
function State.ParseSandbox(text)
    local out, n = {}, 0
    for item in global.string.gmatch(global.tostring(text or ""), "[^,]+") do
        local key, kind, value = global.string.match(item, "^([%w_]+)=([bn])(.+)$")
        if key and sandboxKeyOK(key) and out[key] == nil and n < State.MAX_SANDBOX then
            if kind == "b" and (value == "0" or value == "1") then out[key], n = value == "1", n + 1
            elseif kind == "n" then
                local v = global.tonumber(value)
                if v and v == v and global.math.abs(v) < 1e9 then out[key], n = v, n + 1 end
            end
        end
    end
    return out
end

-- The host's values for keys this game has, of the same kind, that differ here.
function State.SandboxChanges(host, here)
    local changes, keys = {}, {}
    if global.type(here) ~= "table" then return changes end
    for key in global.pairs(host) do keys[#keys+1] = key end
    global.table.sort(keys)
    for _, key in global.ipairs(keys) do
        local mine, theirs = here[key], host[key]
        if mine ~= nil and global.type(mine) == global.type(theirs) and mine ~= theirs
            and not (global.type(mine) == "number" and global.math.abs(mine - theirs) < 1e-6) then
            changes[#changes+1] = {key, theirs}
        end
    end
    return changes
end

-- quiet: a player's game (the host decides breakdowns; applying the settings may wake them).
function State.SetSandbox(changes, quiet)
    local ok, failure = global.pcall(function()
        local sandbox = sandboxManager()
        local settings = sandbox:GetCurrentSandboxSettings()
        for _, c in global.ipairs(changes) do settings[c[1]] = c[2] end
        sandbox:SetSandboxSettings(settings)
    end)
    if quiet then State.QuietBreakdowns() end
    return ok, failure
end

-- Player: ride entries of an rs line, checked; key -> {status, broken, condition}.
function State.ParseRides(text)
    local out, n = {}, 0
    for item in global.string.gmatch(global.tostring(text or ""), "[^,]+") do
        local key, status, broken, condition = global.string.match(item, "^(F%-?%d+_%-?%d+_%-?%d+):([oct])([01]):(%d+)$")
        condition = count(condition, 100)
        if key and #key <= 40 and condition and n < State.MAX_RIDES then
            n = n + 1
            out[key] = {status = status, broken = broken == "1", condition = condition}
        end
    end
    return out
end

-- The ride (or pool) here with this key; a decimetre off in each direction is the same one
-- (rounding).
function State.Find(rides, key)
    if rides[key] then return rides[key], key end
    local prefix, x, y, z = global.string.match(key, "^([FW])(%-?%d+)_(%-?%d+)_(%-?%d+)$")
    x, y, z = global.tonumber(x), global.tonumber(y), global.tonumber(z)
    if not x then return nil end
    for dx = -1, 1 do
        for dy = -1, 1 do
            for dz = -1, 1 do
                local other = global.string.format("%s%d_%d_%d", prefix, x + dx, y + dy, z + dz)
                if rides[other] then return rides[other], other end
            end
        end
    end
    return nil
end

-- Steps that make this game's rides match the host's. hold: the player changed a ride's
-- status just now (its line is on the way to the host), so status waits. broke: key -> frame
-- this game last broke the ride for the host; now: the current frame.
function State.RideSteps(host, here, hold, broke, now)
    local steps = {}
    local keys = {}
    for key in global.pairs(host) do keys[#keys+1] = key end
    global.table.sort(keys)
    for _, key in global.ipairs(keys) do
        local h = host[key]
        local r = State.Find(here, key)
        if r then
            if h.broken and not r.broken then
                if not broke[key] or now - broke[key] >= State.BREAK_AGAIN then
                    steps[#steps+1] = {"break", key, r}
                end
            elseif r.broken and not h.broken then
                steps[#steps+1] = {"repair", key, r, h.condition}
            elseif not h.broken then
                if h.status ~= r.status and not hold then steps[#steps+1] = {"status", key, r, h.status} end
                if global.math.abs(h.condition - r.condition) >= State.WEAR_STEP then
                    steps[#steps+1] = {"condition", key, r, h.condition}
                end
            end
        end
    end
    return steps
end

local STATUS = {o = "OpenAttraction", c = "CloseAttraction", t = "TestAttraction"}

-- Carries out one step; returns ok, failure.
function State.Apply(step)
    return global.pcall(function()
        local kind, w = step[1], apis()
        if kind == "time" then
            World.SetTime(step[2], step[3])
        elseif kind == "park" then
            raw("park", "SetParkOpenForGuests")(w.park, step[2])
        elseif kind == "break" then
            w.ridestation:RequestBreakdown(step[3].stations[1])
        elseif kind == "repair" or kind == "condition" then
            local level = global.math.max(0, global.math.min(100, step[4] or 100)) / 100
            for _, s in global.ipairs(step[3].stations) do w.ridestation:SetMaintenanceLevel(s, level) end
        elseif kind == "status" then
            raw("attractions", STATUS[step[4]])(w.attractions, step[3].entity)
        elseif kind == "facility" then
            local entity = step[3].entity
            -- Opening fails quietly where the game cannot open it (no path): said, not retried at once.
            if step[4] and w.facilities:CanBeOpened(entity) ~= true then global.error("cannot-open") end
            raw("facilities", "SetOpen")(w.facilities, entity, step[4])
        elseif kind == "pool" then
            raw("pools", "SetPoolOpen")(w.pools, step[3].entity, step[4])
        end
    end)
end

-- A player's game: breakdowns stay switched on (switching them off repairs every ride, test
-- copy 2026-12-03) but never happen by themselves; they come from the host's picture.
function State.QuietBreakdowns()
    return global.pcall(function()
        local rides = apis().rides
        rides:SetBreakdownRateMultiplier(0)
        rides:SetBreakdownChanceMultiplier(0)
    end)
end

return State
