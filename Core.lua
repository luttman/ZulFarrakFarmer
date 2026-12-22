local addonName, addon = ...
addon.name, addon.version = addonName, "0.1.28"
addon.handlers, addon.capabilities, addon.errors = {}, {}, {}

function addon.Plain(value)
    if issecretvalue and issecretvalue(value) then return false end
    if canaccessvalue and not canaccessvalue(value) then return false end
    return true
end

function addon.Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and addon.Plain(value) then return value end
end

function addon.Now() return time() end
function addon.InCombat() return InCombatLockdown and InCombatLockdown() end
function addon.Print(message) print("|cffffd166Zul'Farrak Farmer|r: " .. message) end
function addon.Log(message)
    if addon.db and addon.db.debug then addon.Print("[debug] " .. message) end
end

function addon.NPCID(guid)
    if not addon.Plain(guid) or type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end

-- Saved, bounded ring caches also survive a UI reload.
function addon.Remember(cache, key, limit)
    if cache.seen[key] then return false end
    local index = cache.next or 1
    local old = cache.order[index]
    if old then cache.seen[old] = nil end
    cache.order[index], cache.seen[key] = key, true
    cache.next = index % limit + 1
    return true
end
function addon.Cache() return { seen = {}, order = {}, next = 1 } end

-- Escape punctuation and support both ordinary and positional localized formats.
local formatCache = {}
function addon.FormatPattern(format)
    if type(format) ~= "string" then return nil end
    if formatCache[format] then return unpack(formatCache[format]) end
    local out, order, index, auto = {}, {}, 1, 0
    while index <= #format do
        local tail, start = format:sub(index), index
        local position, spec, length
        position, spec = tail:match("^%%(%d+)%$([sd])")
        if position then length = #position + 3 else spec = tail:match("^%%([sd])"); length = 2 end
        if spec then
            auto = auto + 1
            order[#order + 1] = tonumber(position) or auto
            out[#out + 1] = spec == "d" and "(%d+)" or "(.+)"
            index = index + length
        elseif tail:sub(1, 2) == "%%" then
            out[#out + 1], index = "%%", index + 2
        else
            local char = format:sub(start, start)
            out[#out + 1] = char:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
            index = index + 1
        end
    end
    local pattern = "^" .. table.concat(out) .. "$"
    formatCache[format] = { pattern, order }
    return pattern, order
end

function addon.MatchFormat(message, format)
    if not addon.Plain(message) or type(message) ~= "string" then return nil end
    local pattern, order = addon.FormatPattern(format)
    if not pattern then return nil end
    local values = { message:match(pattern) }
    if #values == 0 then return nil end
    local result = {}
    for i, value in ipairs(values) do result[order[i]] = value end
    return unpack(result)
end

function addon.Money(copper)
    if copper == nil then return "Unavailable" end
    copper = math.floor(math.max(0, copper))
    if GetMoneyString then return GetMoneyString(copper, true) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
function addon.Duration(seconds)
    seconds = math.floor(seconds or 0)
    return ("%02d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function addon.OnEvent(event, handler)
    local handlers = addon.handlers[event] or {}
    addon.handlers[event] = handlers
    handlers[#handlers + 1] = handler
end

function addon.Dispatch(event, ...)
    for _, handler in ipairs(addon.handlers[event] or {}) do
        local ok, message = pcall(handler, ...)
        if not ok then
            message = tostring(message)
            if not addon.errors[message] then
                addon.errors[message] = true
                addon.Print(event .. ": " .. message)
            end
        end
    end
end

function addon.Changed()
    addon.dirty = true
end
