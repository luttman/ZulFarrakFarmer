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

local function Add(totals, entry, direction)
    local quote, quantity = entry.quote, entry.quantity * direction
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

function addon.RevalueLoot()
    local s = addon.Session()
    if not s then return end
    local totals = { vendor = 0, disenchant = 0, auction = 0, optimized = 0, missing = s.overflow or 0, uncertain = 0, deMissing = 0, ahMissing = 0 }
    for _, entry in pairs(s.loot) do
        Evaluate(entry)
        Add(totals, entry, 1)
    end
    s.totals = totals
    addon.Changed()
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
            addon.Changed(); return
        end
        entry = { itemID = id, link = link, quantity = 0 }
        s.loot[key], s.lootTypes = entry, s.lootTypes + 1
    end
    Add(s.totals, entry, -1)
    entry.quantity = entry.quantity + quantity
    Evaluate(entry)
    Add(s.totals, entry, 1)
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
        if link then AutoStart(); addon.RecordLoot(link, tonumber(quantity) or 1); return end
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
    addon.Session().rawGold = addon.Session().rawGold + amount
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
