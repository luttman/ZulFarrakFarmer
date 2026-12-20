local _, addon = ...
addon.Valuation = {}

function addon.Valuation.Item(link)
    local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not fn then return nil, "Item API unavailable" end
    local ok, name, itemLink, quality, level, _, _, _, _, equipLoc, icon, vendor, classID, subclassID, bindType = pcall(fn, link)
    if not ok or not addon.Plain(name) or type(name) ~= "string" then return nil, "Waiting for item data" end
    for _, value in pairs({ quality, level, vendor, classID, subclassID, bindType }) do
        if not addon.Plain(value) then return nil, "Item data is restricted" end
    end
    local detailed = C_Item and addon.Read(C_Item.GetDetailedItemLevelInfo, link)
    if type(detailed) == "number" and detailed > 0 then level = detailed end
    return { name = name, link = itemLink or link, quality = quality, level = level, equipLoc = equipLoc,
        icon = icon, vendor = vendor, classID = classID, subclassID = subclassID, bindType = bindType }
end

function addon.Valuation.Quote(item, itemID)
    local quote = { vendor = item.vendor, method = "unavailable", selected = nil }
    if type(item.vendor) == "number" and item.vendor >= 0 then quote.selected, quote.method = item.vendor, "vendor" end
    local eligible, reason = addon.CanDisenchant(item)
    quote.deEligible = eligible
    quote.deReason = reason
    if eligible then quote.disenchant, quote.deReason, quote.outcomes = addon.Pricing.Disenchant(item) end
    if quote.disenchant and (not quote.selected or quote.disenchant > quote.selected) then quote.selected, quote.method = quote.disenchant, "disenchant" end
    -- Soulbound loot cannot be assigned a hypothetical AH sale price.
    quote.ahEligible = addon.GetSetting("auction") and item.bindType ~= nil and item.bindType ~= 1 and item.bindType ~= 4
    if quote.ahEligible then
        quote.auction, quote.ahReason = addon.Pricing.Market(itemID, item.link)
        if quote.auction and (not quote.selected or quote.auction > quote.selected) then quote.selected, quote.method = quote.auction, "auction" end
    else quote.ahReason = addon.GetSetting("auction") and "Bind-on-pickup or quest item" or "Disabled" end
    return quote
end
