local _, addon = ...
local button

local function Place()
    local angle = math.rad(addon.db.minimapAngle or 210)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Drag()
    local mx, my = Minimap:GetCenter()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    addon.db.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx))
    Place()
end

function addon.RefreshMinimap()
    if not Minimap then return end
    if not button then
        button = CreateFrame("Button", "ForeverFarmMinimapButton", Minimap)
        button:SetSize(32, 32); button:SetFrameStrata("MEDIUM"); button:SetFrameLevel(8)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp"); button:RegisterForDrag("LeftButton")
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 6, -6); icon:SetPoint("BOTTOMRIGHT", -6, 6)
        icon:SetTexture("Interface\\AddOns\\ZulFarrakFarmer\\assets\\Icon")
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints(); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        button:SetScript("OnClick", function(_, mouse) if mouse == "RightButton" then addon.OpenSettings() else addon.Toggle() end end)
        button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Drag) end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine("Zul'Farrak Farmer")
            GameTooltip:AddLine("Left-click: toggle window. Right-click: settings.")
            GameTooltip:AddLine("Drag around the minimap to move."); GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        Place()
    end
    button:SetShown(addon.GetSetting("minimapButton"))
end
