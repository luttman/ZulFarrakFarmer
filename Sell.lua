local _, addon = ...
-- The buyback list keeps the last 12 sold items. Safe sell stops at 12 so every sale stays reversible.
local safeLimit, selling = 12, false
local function Cap(count) return addon.GetSetting("safeSell") and math.min(count, safeLimit) or count end

-- Plan the sale. An item on a sell list goes to the vendor unless its disenchant
-- materials are worth more than the vendor price plus the margin setting.
-- Returns the items to sell, how many to keep for disenchanting, and how many to skip.
function addon.SellPlan()
    local listed, plan, kept, skipped = {}, {}, 0, 0
    for _, def in pairs(addon.Instances) do
        for id in pairs(def.sellItems or {}) do listed[id] = true end
    end
    local margin = 1 + addon.GetSetting("sellMargin") / 100
    for bag = BACKPACK_CONTAINER or 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and addon.Plain(info.itemID) and addon.Plain(info.hyperlink) and listed[info.itemID]
                and not info.isLocked and not info.hasNoValue then
                local item = addon.Valuation.Item(info.hyperlink)
                local quote = item and addon.Valuation.Quote(item, info.itemID)
                if not quote then
                    skipped = skipped + 1 -- Item data has not loaded yet.
                elseif type(item.vendor) == "number" and item.vendor > 0 then
                    if quote.deEligible and not quote.disenchant then
                        skipped = skipped + 1 -- Disenchantable, but there is no price to compare.
                    elseif quote.disenchant and quote.disenchant > item.vendor * margin then
                        kept = kept + 1
                    else
                        plan[#plan + 1] = { bag = bag, slot = slot, id = info.itemID, value = item.vendor * (info.stackCount or 1) }
                    end
                end
            end
        end
    end
    return plan, kept, skipped
end

function addon.SellLoot()
    -- UseContainerItem uses or equips an item when no vendor window is open.
    if selling or not (MerchantFrame and MerchantFrame:IsShown()) then return end
    local plan, kept, skipped = addon.SellPlan()
    local cap = Cap(#plan)
    local sold, total, index = 0, 0, 0
    selling = true
    -- One sale per step, because a vendor can drop sales that arrive in the same frame.
    local function Step()
        index = index + 1
        local entry = plan[index]
        if entry and sold < cap and MerchantFrame:IsShown() then
            local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
            if info and addon.Plain(info.itemID) and info.itemID == entry.id and not info.isLocked then
                C_Container.UseContainerItem(entry.bag, entry.slot)
                sold, total = sold + 1, total + entry.value
            end
            return C_Timer.After(0.05, Step)
        end
        selling = false
        local message = ("Sold %d items for %s."):format(sold, addon.Money(total))
        if kept > 0 then message = message .. (" Kept %d for disenchanting."):format(kept) end
        if skipped > 0 then message = message .. (" Skipped %d without item data or prices."):format(skipped) end
        if #plan > sold then message = message .. " Click again to sell more." end
        addon.Print(message)
        addon.RefreshSellButton()
    end
    Step()
end

-- EllesmereUI replaces the vendor window with a footer row of icon buttons.
local function EllesmereMerchant()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return EllesmereUI and type(loaded) == "function" and loaded("EllesmereUIBlizzardSkin")
        and not (EllesmereUIDB and EllesmereUIDB.reskinMerchant == false)
end

local footerButtons = { "MerchantRepairItemButton", "MerchantRepairAllButton", "MerchantGuildBankRepairButton", "MerchantSellAllJunkButton" }

-- Plain vendor window: a text button at the top right. EllesmereUI: a coin icon with the item count,
-- right of the buyback slot, or right of the last footer button while nothing is sold yet.
local function Layout(button)
    button:ClearAllPoints()
    local icon = EllesmereMerchant()
    button.icon:SetShown(icon); button.count:SetShown(icon)
    if not icon then
        button:SetSize(100, 22); button.label:SetText("Sell ZF loot")
        -- ponytail: fixed anchor at the top right of the vendor window. Move it if another addon sits there.
        button:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -34, -28)
        return
    end
    button:SetSize(30, 30); button.label:SetText("")
    local anchor = MerchantBuyBackItem and MerchantBuyBackItem:IsShown() and MerchantBuyBackItem
    for _, name in ipairs(footerButtons) do
        local other = not anchor and _G[name]
        if other and other:IsShown() then anchor = other end
    end
    if anchor then button:SetPoint("LEFT", anchor, "RIGHT", 5, 0)
    else button:SetPoint("BOTTOMLEFT", MerchantFrame, "BOTTOMLEFT", 14, 12) end
end

function addon.RefreshSellButton()
    local button = addon.sellButton
    if not (button and MerchantFrame and MerchantFrame:IsShown()) then return end
    Layout(button)
    local plan = addon.SellPlan()
    local count = Cap(#plan)
    button.count:SetText(count > 0 and count or "")
end

addon.OnEvent("MERCHANT_SHOW", function()
    if not MerchantFrame then return end
    local button = addon.sellButton
    if not button then
        button = addon.Skin.Button(MerchantFrame, "Sell ZF loot", 100, addon.SellLoot)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        button.icon:SetSize(20, 20); button.icon:SetPoint("CENTER")
        button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        button.count:SetPoint("BOTTOMRIGHT", -2, 2)
        button:SetScript("OnEnter", function(self)
            local plan, kept = addon.SellPlan()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Sell Zul'Farrak loot")
            GameTooltip:AddLine(("Sells %d items. Keeps %d for disenchanting."):format(Cap(#plan), kept), 1, 1, 1)
            if #plan > Cap(#plan) then GameTooltip:AddLine(("%d more after this click."):format(#plan - Cap(#plan)), 1, 1, 1) end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        addon.sellButton = button
    end
    button:Show()
    addon.RefreshSellButton()
    -- EllesmereUI lays out its footer after this event.
    C_Timer.After(0.3, addon.RefreshSellButton)
end)
addon.OnEvent("BAG_UPDATE_DELAYED", addon.RefreshSellButton)
