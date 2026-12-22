local _, addon = ...
local fields = { "character", "instance", "date", "duration", "runs", "mobs", "items", "rawGold", "vendor", "disenchant", "auction", "optimized", "total", "gph", "bosses", "rares" }

function addon.TrimHistory()
    local limit = addon.GetSetting("historyLimit")
    while #addon.db.history > limit do table.remove(addon.db.history, 1) end
end

-- A pooled row can show another session after scrolling or trimming history.
function addon.HistoryIndex(record)
    if not record then return end
    for index, entry in ipairs(addon.db.history) do
        if entry == record then return index end
    end
end

function addon.DeleteHistoryEntry(record)
    local index = addon.HistoryIndex(record)
    if not index then return end
    table.remove(addon.db.history, index)
    if addon.RefreshHistory then addon.RefreshHistory() end
end

-- Keep each item's link, quantity, and value, highest value first.
-- ponytail: top 100 items per session bounds SavedVariables size; raise it if you need more.
local function SavedLoot(s)
    local loot = {}
    for _, entry in pairs(s.loot) do
        local quote = entry.quote
        loot[#loot + 1] = { link = entry.link, quantity = entry.quantity,
            total = quote and quote.selected and quote.selected * entry.quantity or nil }
    end
    table.sort(loot, function(a, b)
        local x, y = a.total or -1, b.total or -1
        if x ~= y then return x > y end
        return a.link < b.link
    end)
    for index = #loot, 101, -1 do loot[index] = nil end
    return loot
end

function addon.SaveHistory()
    local s = addon.Session()
    if not s then return end
    local m, totals = addon.SessionMetrics(), s.totals or {}
    local record = {
        character = s.character, instance = s.instance, date = date("%Y-%m-%d %H:%M:%S", s.started),
        duration = s.duration, runs = m.runs or 0, mobs = s.mobs, items = s.items,
        rawGold = s.rawGold, vendor = totals.vendor or 0, disenchant = totals.disenchant or 0,
        auction = totals.auction or 0, optimized = totals.optimized or 0, total = m.total,
        gph = math.floor(m.gph), bosses = s.bosses, rares = s.rares,
        incomplete = (totals.missing or 0) > 0 or (totals.uncertain or 0) > 0 or s.overflow > 0,
        loot = SavedLoot(s),
    }
    addon.db.history[#addon.db.history + 1] = record
    addon.TrimHistory()
    if addon.RefreshHistory then addon.RefreshHistory() end
end

local function CSV(value)
    return '"' .. tostring(value or ""):gsub('"', '""') .. '"'
end
function addon.ExportHistory()
    local lines = { table.concat(fields, ",") .. ",incomplete" }
    for _, record in ipairs(addon.db.history) do
        local row = {}
        for _, key in ipairs(fields) do row[#row + 1] = CSV(record[key]) end
        row[#row + 1] = record.incomplete and '"true"' or '"false"'
        lines[#lines + 1] = table.concat(row, ",")
    end
    return table.concat(lines, "\n")
end
