-- Portable properties of a scenery part. The receiver uses its own installed prefab.
-- All strings are carried as data inside one bounded field of the normal versioned upsert.
local global = _G
local Appearance = {}
local MAX_TAGS, MAX_TEXT = 16, 768

local function tagOK(tag)
    return global.type(tag) == "string" and #tag > 0 and #tag <= 64
        and global.string.match(tag, "^[%w_%.%-]+$") ~= nil
end

local function textOK(s)
    if global.type(s) ~= "string" or #s > MAX_TEXT or s:find("[%z\1-\8\11\12\14-\31\127]") then return false end
    if global.utf8 and global.utf8.len then return global.utf8.len(s) ~= nil end
    -- Some builds expose only the Lua string library. Validate UTF-8 before native UI use.
    local i = 1
    while i <= #s do
        local a = s:byte(i)
        if a < 128 then i = i + 1
        else
            local n = a >= 194 and a <= 223 and 1 or a >= 224 and a <= 239 and 2 or a >= 240 and a <= 244 and 3
            if not n or i + n > #s then return false end
            local b = s:byte(i + 1)
            if (a == 224 and b < 160) or (a == 237 and b > 159)
                or (a == 240 and b < 144) or (a == 244 and b > 143) then return false end
            for j = 1, n do b = s:byte(i + j); if b < 128 or b > 191 then return false end end
            i = i + n + 1
        end
    end
    return true
end

local function rgb(v)
    local function byte(x)
        global.assert(global.type(x) == "number" and x >= 0 and x <= 1)
        return global.math.floor(x * 255 + 0.5)
    end
    return global.string.format("%02x%02x%02x", byte(v:GetX()), byte(v:GetY()), byte(v:GetZ()))
end

local function colours(w, part)
    local api = w.scenery_flexicolour
    if not api then return {} end
    return api:GetFlexiColourForPartID(part) or {}
end

-- 2.4.0 (FEAT-257): settings from the windows of special scenery - heater, water pump,
-- security camera, billboard (on, sound), animated scenery (loop, light pattern), queue time
-- sign (on, font, station), vista point (what it looks at). Fields "+key=value".
-- The game picks a part's window by its InfoPopUp type and, for modular scenery, by checks it
-- runs on every clicked part (InfoPopUpComponent). The same checks decide here which getters
-- run, so none runs on a part of another kind. A kind belongs to the prefab: kept per name.
local kinds = {}
local function test(f)
    local ok, result = global.pcall(f)
    return ok and result == true
end

local function kindOf(w, part)
    local res = w.placement:GetPartResourceName(part)
    if global.type(res) ~= "string" then return {} end
    if kinds[res] then return kinds[res] end
    local popup, entity = w.InfoPopUpComponent, w.placement:PlacementIDToEntityID(part)
    -- No component yet (a part placed this frame): asked again next time.
    if not popup or entity == nil or not test(function() return popup:HasInfoPopUpComponent(entity) end) then return {} end
    local okType, kind = global.pcall(function() return popup:GetInfoPopUpType(entity) end)
    local k = {}
    if okType and kind == "Heater" then k.heater = true
    elseif okType and kind == "WaterPump" then k.pump = true
    elseif okType and kind == "ModularScenery" then
        local s, seq = w.scenery, w.sequence
        -- A water pump is a path extra at a pool (SelectedPathExtraInfoPopUpGameface; test copy
        -- 2026-12-07: WTR_WaterPump has the type ModularScenery, speed 2.0).
        k.pump = test(function() return s:IsPathExtraPart(part) end) and test(function() return w.pools:IsWaterPump(entity) end)
        k.vista = test(function() return s:IsVistaPointInteraction(entity) end)
        k.billboard = test(function() return s:IsCustomTexturePropData(part) end)
        k.animated = not k.billboard and test(function() return seq:IsTriggerTargetPropData(part) end)
        k.light = k.animated and test(function() return s:IsCustomisableLight(entity) end)
        k.queue = test(function() return w.rides:IsQueueTimeSign(part) end)
        k.camera = test(function() return w.park:IsPlayerControlledCamera(entity) end)
    end
    kinds[res] = k
    return k
end

local function gidOK(gid)
    return global.type(gid) == "string" and #gid <= 64 and global.string.match(gid, "^[%w_%.%-]+$") ~= nil
end

local BIT = "^[01]$"
local SETTING_ORDER = {"heat", "pump", "cam", "bb", "mute", "loop", "cookie", "qst", "qon", "qfont", "focus"}
local SETTING_OK = {
    heat = BIT, cam = BIT, bb = BIT, mute = BIT, qon = BIT,
    pump = function(v)
        local n = global.string.match(v, "^%-?%d+%.?%d*$") and global.tonumber(v)
        return n ~= nil and global.math.abs(n) <= 1000
    end,
    loop = "^%d%d?$",
    -- "-": no pattern (the game's list starts with "", test copy 2026-12-07).
    cookie = function(v) return v == "-" or (#v <= 64 and global.string.match(v, "^[%w_%.%-]+$") ~= nil) end,
    qfont = function(v) return #v <= 48 and global.string.match(v, "^[%w_%-]+$") ~= nil end,
    qst = function(v)
        local gid = global.string.match(v, "^(.+):[01]$")
        return gidOK(gid)
    end,
    focus = function(v) return v == "-" or gidOK(v) end,
}
local function settingOK(key, value)
    local rule = SETTING_OK[key]
    if global.type(value) ~= "string" or rule == nil then return false end
    if global.type(rule) == "string" then return global.string.match(value, rule) ~= nil end
    return rule(value) == true
end

local function bit(b) return b and "1" or "0" end
local function number(n)
    if global.type(n) ~= "number" or n ~= n then return nil end
    local s = global.string.format("%.3f", n):gsub("0+$", ""):gsub("%.$", "")
    return s == "-0" and "0" or s
end

-- toGid: entity -> shared id (Sync.EntityToGid), for the station and the focus.
local function readSettings(w, part, toGid)
    local k = kindOf(w, part)
    local values = {}
    local s, seq, rides = w.scenery, w.sequence, w.rides
    local function read(key, f)
        local ok, value = global.pcall(f)
        if ok and settingOK(key, value) then values[key] = value end
    end
    if k.heater then read("heat", function() return bit(s:GetHeaterIsOn(part)) end) end
    if k.pump then read("pump", function() return number(s:GetWaterPumpSpeed(part)) end) end
    if k.camera then read("cam", function() return bit(s:GetSecurityCameraIsOn(part)) end) end
    if k.billboard then
        read("bb", function() return bit(s:GetBillboardIsOn(part)) end)
        read("mute", function() return bit(s:GetBillboardMuted(part)) end)
    end
    if k.animated then
        read("loop", function()
            local data = seq:GetTriggerTargetPropData(part)
            local n = global.type(data) == "table" and data.nAnimLoop
            if global.type(n) ~= "number" or n < 0 or n ~= global.math.floor(n) then return nil end
            return global.string.format("%d", n)
        end)
    end
    if k.light then
        read("cookie", function()
            local name = s:GetLightCookieName(part)
            if name == "" then return "-" end
            return name
        end)
    end
    if k.queue then
        read("qst", function()
            local station = rides:GetQueueTimeSignLinkedStation(part)
            if station == nil or not toGid then return nil end
            return toGid(station) .. ":" .. bit(rides:IsQueueTimeSignPrioQueue(part))
        end)
        read("qon", function() return bit(rides:GetQueueTimeSignActivated(part)) end)
        read("qfont", function() return rides:GetQueueTimeSignFontName(part) end)
    end
    if k.vista then
        read("focus", function()
            local focus = s:GetVistaPointFocusSceneryPart(part)
            if focus == nil then return "-" end
            return toGid and toGid(w.placement:PlacementIDToEntityID(focus))
        end)
    end
    local fields = {}
    for _, key in global.ipairs(SETTING_ORDER) do
        if values[key] then fields[#fields + 1] = "+" .. key .. "=" .. values[key] end
    end
    return fields
end

-- Each setting on its own: one the game refuses does not stop the others. Only for a part of
-- the kind here too, and only values this game offers (light patterns, fonts, loop options).
local function applySettings(w, hierarchy, part, edit, v, fromGid)
    local k = kindOf(w, part)
    local s, seq, rides = w.scenery, w.sequence, w.rides
    local failed = 0
    local function try(f) if not global.pcall(f) then failed = failed + 1 end end
    if k.heater and v.heat then try(function() s:SetHeaterIsOn(edit, v.heat == "1") end) end
    if k.pump and v.pump then try(function() s:SetWaterPumpSpeed(edit, global.tonumber(v.pump)) end) end
    if k.camera and v.cam then try(function() s:SetSecurityCameraIsOn(edit, v.cam == "1") end) end
    if k.billboard and v.bb then try(function() s:SetBillboardIsOn(edit, v.bb == "1") end) end
    if k.billboard and v.mute then try(function() s:SetBillboardMuted(edit, v.mute == "1") end) end
    if k.animated and v.loop then
        try(function()
            local n, options = global.tonumber(v.loop), seq:GetTriggerTargetLoopAnimOptions(part)
            global.assert(global.type(options) == "table" and n < #options, "no such loop")
            seq:SetLoopAnim(edit, n)
            seq:CreateEditOperationForDatastoreChange(hierarchy, part, seq.DatastoreChange_LoopAnim)
        end)
    end
    if k.light and v.cookie then
        try(function()
            -- The game keeps the names in lower case; the list's own spelling is used.
            local names = s:GetAllLightCookieNameAndLocStrings(w.placement:PlacementIDToEntityID(part))
            local wanted, offered = global.string.lower(v.cookie == "-" and "" or v.cookie), nil
            for _, name in global.ipairs(names or {}) do
                if global.type(name) == "string" and global.string.lower(name) == wanted then offered = name end
            end
            global.assert(offered ~= nil, "no such light pattern")
            s:SetLightCookieName(edit, offered)
        end)
    end
    if k.queue and v.qst then
        try(function()
            local gid, prio = global.string.match(v.qst, "^(.+):([01])$")
            local station = fromGid and fromGid(gid)
            global.assert(station ~= nil and w.ridestation:IsRideStation(station) == true, "no such station")
            rides:SetQueueTimeSignLinkedStationAndPrioQueue(edit, station, prio == "1")
        end)
    end
    if k.queue and v.qon then try(function() rides:SetQueueTimeSignActivated(edit, v.qon == "1") end) end
    if k.queue and v.qfont then
        try(function()
            local fonts = global.require("Editors.Shared.UIFontUtils").GetAllFonts()
            global.assert(global.type(fonts) == "table" and fonts[v.qfont] ~= nil, "no such font")
            rides:SetQueueTimeSignFontName(edit, v.qfont)
        end)
    end
    if k.vista and v.focus and v.focus ~= "-" then
        try(function()
            local entity = fromGid and fromGid(v.focus)
            local focus = entity and w.placement:EntityIDToPlacementID(entity)
            global.assert(focus ~= nil and w.placement:PlacementPartExists(focus), "no such focus")
            s:SetVistaPointFocusSceneryPart(edit, focus)
        end)
    end
    return failed
end

-- Sorted keys keep a new enumeration order from being reported as an edit.
function Appearance.Read(w, part, toGid)
    local fields = {}
    local ok, channels = global.pcall(colours, w, part)
    if ok and global.type(channels) == "table" then
        for tag, uses in global.pairs(channels) do
            if tagOK(tag) and global.type(uses) == "table" then
                local use = uses[1] or uses
                if global.type(use) == "table" and use.vColour then
                    local valid, value = global.pcall(rgb, use.vColour)
                    if valid then fields[#fields + 1] = tag .. "=" .. value end
                end
            end
        end
    end
    global.table.sort(fields)
    while #fields > MAX_TAGS do fields[#fields] = nil end
    if w.scenery_signage then
        local read, s = global.pcall(function()
            if w.scenery:IsSignPart(part) then return w.scenery_signage:GetTextOnSign(part) end
        end)
        if read and textOK(s) then
            local hex = s:gsub(".", function(c) return global.string.format("%02x", global.string.byte(c)) end)
            fields[#fields + 1] = "~" .. hex
        end
    end
    local okSettings, settings = global.pcall(readSettings, w, part, toGid)
    if okSettings then
        for _, field in global.ipairs(settings) do fields[#fields + 1] = field end
    end
    return global.table.concat(fields, ",")
end

function Appearance.Decode(wire)
    if global.type(wire) ~= "string" or #wire > 2800 then return nil end
    local result = {colours = {}, settings = {}}
    if wire == "" then return result end
    local count = 0
    for field in (wire .. ","):gmatch("(.-),") do
        if field:sub(1, 1) == "+" then
            local key, value = field:match("^%+(%a+)=(.*)$")
            if not key or result.settings[key] or not settingOK(key, value) then return nil end
            result.settings[key] = value
        elseif field:sub(1, 1) == "~" then
            local hex = field:sub(2)
            if result.text ~= nil or #hex > MAX_TEXT * 2 or #hex % 2 ~= 0 or hex:find("[^0-9a-f]") then return nil end
            local s = hex:gsub("..", function(pair) return global.string.char(global.tonumber(pair, 16)) end)
            if not textOK(s) then return nil end
            result.text = s
        else
            local tag, value = field:match("^([^=]+)=(%x%x%x%x%x%x)$")
            if not tagOK(tag) or result.colours[tag] or count >= MAX_TAGS then return nil end
            result.colours[tag], count = value, count + 1
        end
    end
    return result
end

-- Only use channels and sign operations exposed by the actual local part. This runs
-- after placement, when PC2 can resolve the new part ID, using normal editor operations.
-- fromGid: shared id -> entity (Sync.GidToEntity). Returns how many settings the game refused.
function Appearance.Edit(w, hierarchy, part, edit, data, fromGid)
    if global.next(data.colours) then
        local channels = colours(w, part)
        local V = global.require("Vector3")
        for tag, value in global.pairs(data.colours) do
            if channels[tag] then
                local function unit(i) return global.tonumber(value:sub(i, i + 1), 16) / 255 end
                w.scenery_flexicolour:SetFlexiColourForPartID(hierarchy, part, tag, V:new(unit(1), unit(3), unit(5)))
            end
        end
    end
    if data.text ~= nil and w.scenery_signage and w.scenery:IsSignPart(part) then
        w.scenery_signage:SetTextOnSign(edit, data.text)
        w.scenery_signage:CreateSetTextEditOperation(hierarchy, part)
    end
    if data.settings and global.next(data.settings) then
        return applySettings(w, hierarchy, part, edit, data.settings, fromGid)
    end
    return 0
end

-- Test seam: kinds are kept per prefab name for the whole game.
function Appearance._ForgetKinds() kinds = {} end

return Appearance
