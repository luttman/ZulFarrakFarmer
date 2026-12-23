local _, addon = ...
local requests = {}
local lootFormats = { "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }

local function Evaluate(entry)
    local item, reason = addon.Valuation.Item(entry.link)
    entry.item, entry.reason = item, reason
    entry.quote = item and addon.Valuation.Quote(item, entry.itemID) or nil
    if not item and C_Item and C_Item.RequestLoadItemDataByID and not requests[entry.itemID] then
        requests[entry.itemID] = true
        pcall(C_Item.RequestLoadItemDataByID, entry.itemID)
    end
end

local function NewTotals(overflow)
    return { vendor = 0, disenchant = 0, auction = 0, optimized = 0, missing = overflow or 0,
        uncertain = 0, deMissing = 0, ahMissing = 0 }
end

function addon.ResetRunEarnings(s)
    s.runGold, s.runOverflow, s.runTotals, s.runPartial = 0, 0, NewTotals(), nil
end

local function Add(totals, quote, quantity)
    if not quote then totals.missing = totals.missing + quantity; return end
    totals.vendor = totals.vendor + (quote.vendor or 0) * quantity
    totals.disenchant = totals.disenchant + (quote.disenchant or 0) * quantity
    totals.auction = totals.auction + (quote.auction or 0) * quantity
    totals.optimized = totals.optimized + (quote.selected or 0) * quantity
    if quote.selected == nil then totals.missing = totals.missing + quantity end
    local deMissing = quote.disenchant == nil and quote.deEligible
    local ahMissing = quote.auction == nil and quote.ahEligible
    if deMissing then totals.deMissing = totals.deMissing + quantity end
    if ahMissing then totals.ahMissing = totals.ahMissing + quantity end
    if deMissing or ahMissing then totals.uncertain = totals.uncertain + quantity end
end

-- Both totals use the same quote. Only the quantity changes across reset boundaries.
local function ApplyEntry(s, entry, direction)
    Add(s.totals, entry.quote, entry.quantity * direction)
    if s.runSerial and entry.runSerial == s.runSerial then
        Add(s.runTotals, entry.quote, entry.runQuantity * direction)
    end
end

function addon.RevalueLoot()
    local s = addon.Session()
    if not s then return end
    s.totals, s.runTotals = NewTotals(s.overflow), NewTotals(s.runOverflow)
    for _, entry in pairs(s.loot) do
        Evaluate(entry)
        ApplyEntry(s, entry, 1)
    end
    addon.Changed()
end

local function Total(entry)
    return entry.quote and entry.quote.selected and entry.quote.selected * entry.quantity or -1
end

local function ByValue(a, b)
    local x, y = Total(a), Total(b)
    if x ~= y then return x > y end
    return (a.item and a.item.name or a.link) < (b.item and b.item.name or b.link)
end

function addon.LootEntries(s, limit)
    local entries = {}
    for _, entry in pairs(s and s.loot or {}) do entries[#entries + 1] = entry end
    -- History still retains the most valuable items when the session exceeds its cap.
    if limit and #entries > limit then
        table.sort(entries, ByValue)
        for i = #entries, limit + 1, -1 do entries[i] = nil end
    end
    table.sort(entries, function(a, b)
        local x, y = a.lastPickup or 0, b.lastPickup or 0
        if x ~= y then return x > y end
        return ByValue(a, b) -- Older sessions have no pickup order.
    end)
    return entries
end

function addon.RecordLoot(link, quantity)
    local s = addon.Session()
    if not addon.Running() or not addon.Plain(link) or type(link) ~= "string" then return end
    local id = tonumber(link:match("item:(%d+)"))
    if not id or not addon.Plain(quantity) or type(quantity) ~= "number" or quantity <= 0 then return end
    quantity = math.floor(quantity)
    s.items = s.items + quantity
    local key = link:match("|H(item:[^|]+)|h") or ("item:" .. id)
    local entry = s.loot[key]
    if not entry then
        if s.lootTypes >= 2000 then
            s.overflow = s.overflow + quantity; s.totals.missing = s.totals.missing + quantity
            if addon.currentInstance then
                s.runOverflow = s.runOverflow + quantity
                s.runTotals.missing = s.runTotals.missing + quantity
            end
            addon.Changed(); return
        end
        entry = { itemID = id, link = link, quantity = 0 }
        s.loot[key], s.lootTypes = entry, s.lootTypes + 1
    end
    ApplyEntry(s, entry, -1)
    entry.quantity = entry.quantity + quantity
    -- The session count increases even for several items looted in the same second.
    entry.lastPickup = s.items
    if addon.currentInstance then
        if entry.runSerial ~= s.runSerial then entry.runSerial, entry.runQuantity = s.runSerial, 0 end
        entry.runQuantity = entry.runQuantity + quantity
    end
    Evaluate(entry)
    ApplyEntry(s, entry, 1)
    addon.Changed()
end

-- Loot within 5 minutes of a boss kill starts a session and counts that kill.
local function AutoStart()
    local now, kills = addon.Now(), {}
    if addon.Session() or not addon.currentInstance or not addon.GetSetting("autoStart") then return end
    for id, at in pairs(addon.pendingKills) do
        if now - at <= 300 then kills[#kills + 1] = id end
    end
    addon.pendingKills = {}
    if #kills == 0 then return end
    addon.StartSession()
    local s = addon.Session()
    for _, id in ipairs(kills) do s.bosses, s.bossKeys[id] = s.bosses + 1, true end
end

function addon.HandleLoot(message)
    for _, key in ipairs(lootFormats) do
        local link, quantity = addon.MatchFormat(message, _G[key])
        if link then
            if key == "LOOT_ITEM_SELF" or key == "LOOT_ITEM_SELF_MULTIPLE" then addon.ObserveRareDrop(link) end
            AutoStart()
            addon.RecordLoot(link, tonumber(quantity) or 1)
            return
        end
    end
end

function addon.HandleMoney(message)
    if not addon.Running() or not addon.Plain(message) or type(message) ~= "string" then return end
    local amount = 0
    for _, entry in ipairs({ { GOLD_AMOUNT, 10000 }, { SILVER_AMOUNT, 100 }, { COPPER_AMOUNT, 1 } }) do
        local pattern = addon.FormatPattern(entry[1])
        if pattern then
            local value = message:match(pattern:sub(2, -2))
            amount = amount + (tonumber(value) or 0) * entry[2]
        end
    end
    local s = addon.Session()
    s.rawGold = s.rawGold + amount
    if addon.currentInstance then s.runGold = s.runGold + amount end
    addon.Changed()
end

function addon.ItemDataReceived(itemID, success)
    if not addon.Plain(itemID) or not addon.Plain(success) then return end
    if success then requests[itemID] = nil end
    local s = addon.Session()
    if not s then return end
    for _, entry in pairs(s.loot) do
        if entry.itemID == itemID or not entry.quote then addon.RevalueLoot(); return end
    end
end
