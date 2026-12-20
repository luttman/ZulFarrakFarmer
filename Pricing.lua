local _, addon = ...
addon.Pricing = {}
local registered

function addon.Pricing.Subscribe()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if registered or not api or type(api.RegisterForDBUpdate) ~= "function" then return end
    registered = pcall(api.RegisterForDBUpdate, addon.name, function() addon.RevalueLoot() end)
end

function addon.Pricing.Market(itemID, link)
    if addon.GetSetting("pricingProvider") == "vendor" then return nil, "Provider disabled" end
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then return nil, "Auctionator not loaded" end
    local fn, value = api.GetAuctionPriceByItemID, itemID
    if link and type(api.GetAuctionPriceByItemLink) == "function" then fn, value = api.GetAuctionPriceByItemLink, link end
    local price = addon.Read(fn, addon.name, value)
    if type(price) ~= "number" or price <= 0 or price ~= price or price == math.huge then return nil, "No Auctionator market price" end
    return price, "Auctionator"
end

function addon.Pricing.Disenchant(item)
    -- Read the existing compatible database at runtime. Do not copy its data or
    -- accept the public aggregate price: that API treats missing material prices
    -- as zero. Every positive-probability outcome must be priced here.
    local constants = Auctionator and Auctionator.Constants
    local db = constants and constants.DisenchantingProbability
    local rows = db and db[item.classID] and db[item.classID][item.quality]
    if type(rows) ~= "table" then return nil, "No compatible disenchant database" end
    local entry
    for _, row in pairs(rows) do
        if type(row) == "table" and type(row[1]) == "number" and type(row[2]) == "number" and item.level >= row[1] and item.level <= row[2] then entry = row; break end
    end
    if not entry then return nil, "No disenchant model for this item" end
    local sum, expected, outcomes = 0, 0, {}
    if (#entry - 2) % 3 ~= 0 then return nil, "Invalid disenchant model" end
    for i = 3, #entry, 3 do
        local probability, quantity, id = entry[i], entry[i + 1], entry[i + 2]
        if type(probability) ~= "number" or probability < 0 or type(quantity) ~= "number" or quantity <= 0 or type(id) ~= "number" then return nil, "Invalid disenchant outcome" end
        sum = sum + probability
        if probability > 0 then
            local price = addon.Pricing.Market(id)
            if price == nil then return nil, "Missing material price: " .. id end
            expected = expected + probability / 100 * quantity * price
            outcomes[#outcomes + 1] = { itemID = id, probability = probability, quantity = quantity, price = price }
        end
    end
    if math.abs(sum - 100) > 0.1 then return nil, "Incomplete disenchant probability model" end
    return math.floor(expected), "Auctionator probability model (Classic baseline)", outcomes
end
