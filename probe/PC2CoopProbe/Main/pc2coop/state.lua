-- Original MIT code. S4 of the sync foundation (docs/architecture/SYNC_GRUNDLAGE.md): the
-- host's live park state as one picture every two seconds, and the steps a player's game
-- takes so that its own park matches it. Events (time, K lines) still go out at once; the
-- picture catches what got lost or happened only at the host (breakdowns, repairs).
-- Wire, host -> player (session.lua sends, validates, applies):
--   st|<paused 0/1>|<speed 1-3>|<park open 0/1>|<hour>|<day>|<guests>
--   rs|<i>|<n>|<key>:<o|c|t><broken 0/1>:<condition 0-100>,...   rides, n pieces of at most 3600 characters
-- Rides are named by their shared id (Sync.RideKey: F<x>_<y>_<z>, decimetres).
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

local rideKey = function() return nil end

function State.Init(toKey) rideKey = toKey or rideKey end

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
function State.Rides()
    local out = {}
    local ok, list = global.pcall(function() return apis().rides:GetAllRides() end)
    if not ok or global.type(list) ~= "table" then return out end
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

-- The local picture: time, park open, clock, guests, rides.
function State.Read()
    local paused, speed = World.Time()
    local s = {paused = paused, speed = speed, rides = State.Rides()}
    global.pcall(function() s.open = apis().park:IsParkOpenForGuests() == true end)
    global.pcall(function() s.hour, s.day = apis().park:GetTimeOfDayActual(), apis().park:GetParkDay() end)
    global.pcall(function() s.guests = apis().guests:GetNumGuests() end)
    return s
end

local function flag(v) if v == nil then return "-" end return v and "1" or "0" end
local function whole(v) v = global.tonumber(v); return v and global.string.format("%.0f", v) or "-" end

-- Host: the picture as wire lines (st first, then the rides in pieces).
function State.Lines(s, chunks)
    local lines = {"st|" .. flag(s.paused) .. "|" .. whole(s.speed) .. "|" .. flag(s.open) .. "|" .. whole(s.hour)
        .. "|" .. whole(s.day) .. "|" .. whole(s.guests)}
    local items = {}
    for key, r in global.pairs(s.rides or {}) do
        items[#items+1] = key .. ":" .. r.status .. (r.broken and "1" or "0") .. ":" .. whole(r.condition)
    end
    global.table.sort(items)
    local parts = chunks(items)
    for i, text in global.ipairs(parts) do lines[#lines+1] = "rs|" .. i .. "|" .. #parts .. "|" .. text end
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
    return s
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

-- The ride here with this key; a decimetre off in each direction is the same ride (rounding).
function State.Find(rides, key)
    if rides[key] then return rides[key], key end
    local x, y, z = global.string.match(key, "^F(%-?%d+)_(%-?%d+)_(%-?%d+)$")
    x, y, z = global.tonumber(x), global.tonumber(y), global.tonumber(z)
    if not x then return nil end
    for dx = -1, 1 do
        for dy = -1, 1 do
            for dz = -1, 1 do
                local other = global.string.format("F%d_%d_%d", x + dx, y + dy, z + dz)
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
