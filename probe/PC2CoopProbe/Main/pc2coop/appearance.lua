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

-- Sorted keys keep a new enumeration order from being reported as an edit.
function Appearance.Read(w, part)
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
    return global.table.concat(fields, ",")
end

function Appearance.Decode(wire)
    if global.type(wire) ~= "string" or #wire > 2800 then return nil end
    local result = {colours = {}}
    if wire == "" then return result end
    local count = 0
    for field in (wire .. ","):gmatch("(.-),") do
        if field:sub(1, 1) == "~" then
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
function Appearance.Edit(w, hierarchy, part, edit, data)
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
end

return Appearance
