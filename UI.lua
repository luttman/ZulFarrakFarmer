local _, addon = ...
local skin, window, lootWindow, historyWindow, historyLootWindow, copyWindow = addon.Skin
local colors = skin.colors
local portraits, statRows = {}, {}
local selectedLoot, lootSession
local wantedVisibility
local pulseTime = 0
local windowWidth, portraitSize, rowHeight = 260, 46, 66

local function DisplayInstance()
    local def = addon.currentInstance or (addon.char.run and addon.Instances[addon.char.run.instanceID])
    if def then return def end
    local first
    for id, candidate in pairs(addon.Instances) do
        if not first or id < first.instanceID then first = candidate end
    end
    return first
end

local function Tooltip(button, title, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, unpack(colors.gold))
    for _, line in ipairs(lines) do GameTooltip:AddLine(line, unpack(colors.text)) end
    GameTooltip:Show()
end

-- Use the same centered circle for the rim, inner edge and portrait.
local function Circle(button, layer, sublevel, diameter)
    local texture = button:CreateTexture(nil, layer, nil, sublevel)
    texture:SetSize(diameter, diameter)
    texture:SetPoint("CENTER")
    if button.CreateMaskTexture and texture.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetAllPoints(texture)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        texture:AddMaskTexture(mask)
    end
    return texture
end

local function DecoratePortrait(button, entry)
    if entry.rare then
        button.halo = Circle(button, "BACKGROUND", -2, portraitSize + 10)
        button.glow = Circle(button, "BACKGROUND", -1, portraitSize + 5)
        button.halo:SetColorTexture(1, 1, 1, 1)
        button.glow:SetColorTexture(1, 1, 1, 1)
        button.halo:Hide()
        button.glow:Hide()
    end
    button.ring = Circle(button, "BACKGROUND", 0, portraitSize)
    button.ring:SetColorTexture(1, 1, 1, 1)
    local inset = Circle(button, "BACKGROUND", 1, portraitSize - 4)
    inset:SetColorTexture(0.035, 0.035, 0.035, 1)
    button.icon = Circle(button, "ARTWORK", 0, portraitSize - 6)
    button.icon:SetTexture(entry.icon)
    if entry.displayID and SetPortraitTextureFromCreatureDisplayID then
        pcall(SetPortraitTextureFromCreatureDisplayID, button.icon, entry.displayID)
    end
    button.cross = button:CreateTexture(nil, "OVERLAY", nil, 2)
    button.cross:SetAllPoints(button.icon)
    button.cross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    button.cross:Hide()
    button.caption = skin.Label(button, "GameFontHighlightSmall", colors.muted)
    button.caption:SetPoint("TOP", button, "BOTTOM", 0, -3)
    button.caption:SetJustifyH("CENTER")
    button.caption:SetWordWrap(false)
    button.caption:SetText(entry.label or entry.name:match("([^ ]+)$"))
    button.entry = entry
    button:SetScript("OnEnter", function(self)
        local status, state = addon.BossStatus(self.entry)
        if self.signal == "search" then status = "Rare found. Click to try this portrait."
        elseif self.signal == "found" and status == "unknown" then status = "Selected by exact name" end
        local lines = { "Status: " .. status, "NPC ID: " .. self.entry.npcID }
        if self.entry.optional then lines[#lines + 1] = "Optional encounter" end
        if self.entry.note then lines[#lines + 1] = self.entry.note end
        if state then lines[#lines + 1] = "Last update: " .. date("%H:%M:%S", state.timestamp) end
        lines[#lines + 1] = "Click: target exact name and mark skull out of combat"
        if self.entry.rare then lines[#lines + 1] = "Marking requires the matching observed spawn." end
        Tooltip(self, self.entry.name, lines)
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function SetVisible(shown)
    wantedVisibility = shown
    if not window then return end
    if addon.InCombat() then addon.Changed(); return end
    window:SetShown(shown)
end

function addon.Toggle()
    if not window then return end
    SetVisible(not (wantedVisibility == nil and window:IsShown() or wantedVisibility))
    addon.RefreshWindow()
end

function addon.UpdateVisibility(starting)
    if addon.Session() then
        if starting or wantedVisibility == nil then SetVisible(true) end
    elseif addon.currentInstance and addon.GetSetting("autoShow") then SetVisible(true)
    elseif not addon.currentInstance and addon.GetSetting("autoHide") then SetVisible(false) end
end

local function Section(key, title, y)
    local header = window.sections[key]
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", 8, y)
    header:SetPoint("TOPRIGHT", -8, y)
    header.label:SetText((addon.db.collapsed[key] and "+ " or "- ") .. title)
    return y - 26
end

local function PlacePortraits(definition, rares, visible, y)
    local group = definition and (rares and (definition.rares or {}) or definition.bosses)
    local columns = math.max(1, math.min(4, group and #group or 0))
    local spacing = math.floor((windowWidth - 16) / columns)
    local count = 0
    if visible and group and #group > 0 then y = y - 4 end
    for _, button in ipairs(portraits) do
        if (button.entry.rare == true) == rares then
            local shown = visible and definition and button.instanceID == definition.instanceID
            button:SetShown(shown)
            if shown then
                button:ClearAllPoints()
                local row = math.floor(count / columns)
                local rowCount = math.min(columns, #group - row * columns)
                local center = windowWidth / 2 + (count % columns - (rowCount - 1) / 2) * spacing
                button:SetPoint("TOPLEFT", center - portraitSize / 2, y - row * rowHeight)
                button.caption:SetWidth(spacing - 1)
                count = count + 1
            end
        end
    end
    return y - math.ceil(count / columns) * rowHeight
end

local function Layout()
    if addon.InCombat() then return end
    local compact = addon.db.collapsed.stats == true
    window.compactRate:SetShown(compact)
    window.compactLockout:SetShown(compact)
    window.compactTimer:SetShown(compact)
    window.instance:ClearAllPoints()
    window.instance:SetPoint("TOPLEFT", 12, -40 - window.top)
    if compact then
        window.instance:SetPoint("TOPRIGHT", window.compactRate, "TOPLEFT", -10, 1)
    else
        window.instance:SetPoint("TOPRIGHT", -12, -40 - window.top)
    end
    local y = (compact and -80 or -62) - window.top
    window.fps:SetShown(addon.GetSetting("fpsButton"))
    if addon.GetSetting("fpsButton") then
        window.fps:ClearAllPoints()
        window.fps:SetPoint("TOP", window, "TOP", 0, y)
        y = y - 28
    end
    for i, button in ipairs(window.controls) do
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 8 + (i - 1) * 83, y)
    end
    y = y - 28
    y = Section("stats", "Farming statistics", y)
    for _, row in ipairs(addon.StatDefinitions) do
        local frame = statRows[row[1]]
        local shown = not addon.db.collapsed.stats and addon.db.statistics[row[1]] ~= false
        frame:SetShown(shown)
        if shown then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", 12, y)
            frame:SetPoint("TOPRIGHT", -12, y)
            y = y - 18
        end
    end
    local definition = DisplayInstance()
    local bosses = addon.GetSetting("bossTracking")
    local rares = addon.GetSetting("rareScanning")
    window.sections.bosses:SetShown(bosses)
    window.sections.rares:SetShown(rares)
    if bosses then y = Section("bosses", (definition and definition.name or "Instance") .. " encounters", y - 4) end
    y = PlacePortraits(definition, false, bosses and not addon.db.collapsed.bosses, y)
    if rares then y = Section("rares", "Rare scanner", y - 4) end
    y = PlacePortraits(definition, true, rares and not addon.db.collapsed.rares, y)
    window:SetHeight(-y + 8)
    window:SetScale(addon.GetSetting("windowScale"))
    window:SetAlpha(addon.GetSetting("windowOpacity"))
end

function addon.RefreshPortraitForUnit(npcID, unit, guid)
    local button = window and window.byNPC[npcID]
    if not button then return end
    if SetPortraitTexture then pcall(SetPortraitTexture, button.icon, unit) end
    if not addon.InCombat() then addon.ConfigureTargetButton(button, button.entry, nil, nil)
    else addon.bindingsPending = true end
    -- The exact NPC guard always applies; a boss name can address a different
    -- spawn of the same boss after a manual reset, so no old GUID is retained.
    addon.Changed()
end

local function PaintGlow(button, strength)
    button.halo:SetAlpha(0.23 * strength)
    button.glow:SetAlpha(0.55 * strength)
    button.ring:SetAlpha(0.32 + 0.68 * strength)
    button.icon:SetAlpha(0.55 + 0.45 * strength)
end

function addon.UpdateRarePulse(delta)
    local run = addon.char and addon.char.run
    if not window or not window:IsShown() or not run or run.rareSignal ~= "search" then return end
    pulseTime = (pulseTime + delta) % 1
    local strength = 0.5 + 0.5 * math.cos(pulseTime * 2 * math.pi)
    for _, button in ipairs(portraits) do
        if button.signal == "search" then PaintGlow(button, strength) end
    end
end

function addon.RefreshBossState(npcID)
    local button = window and window.byNPC[npcID]
    if not button then return end
    local status = addon.BossStatus(button.entry)
    -- A saved run outlives the visit. Live sightings only apply inside.
    local inside = addon.currentInstance ~= nil
    if not inside and status == "nearby" then status = "alive" end
    if button.previewStatus and addon.Now() < button.previewUntil then status = button.previewStatus
    else button.previewStatus = nil end
    local run = addon.char.run
    local signal
    if inside and button.entry.rare and run and run.instanceID == button.instanceID and addon.GetSetting("rareScanning") and status ~= "defeated" then
        if run.rareSignal == "search" then signal = "search"
        elseif run.rareSignal == npcID then signal = "found" end
    end
    if button.lastStatus == status and button.signal == signal then return end
    button.lastStatus, button.signal = status, signal
    button.cross:SetShown(status == "defeated")
    button.icon:SetDesaturated(status == "unavailable" or status == "unknown")
    button.icon:SetAlpha(status == "unavailable" and 0.25 or status == "unknown" and 0.55 or 1)
    button.ring:SetVertexColor(unpack(status == "nearby" and colors.gain or colors.gold))
    button.ring:SetAlpha(status == "unknown" and 0.62 or status == "unavailable" and 0.3 or 1)
    if button.entry.rare then
        button.halo:SetShown(signal ~= nil)
        button.glow:SetShown(signal ~= nil)
        local tint = signal == "found" and colors.gain or colors.gold
        skin.TextColor(button.caption, signal and tint or colors.muted)
        if signal then
            button.ring:SetVertexColor(unpack(tint))
            button.halo:SetVertexColor(unpack(tint))
            button.glow:SetVertexColor(unpack(tint))
            button.icon:SetDesaturated(false)
            PaintGlow(button, 1)
        end
    end
end

function addon.ShowRareAlert(detection)
    -- This alert has no protected descendants, so notifications remain visible
    -- during combat even when the farming window is hidden.
    if window and window.alert then
        window.alert.text:SetText(detection.name and ("Rare found: " .. detection.name) or "Rare found")
        window.alert:Show()
        window.alert.expires = addon.Now() + 8
    end
end

local function CompactHeader(copperPerHour, incomplete, slots, left, wait)
    local gph = copperPerHour / 10000
    local rate
    if gph > 0 and gph < 0.01 then rate = "<0.01"
    elseif gph >= 1000 then rate = ("%.1fk"):format(gph / 1000)
    else rate = ("%.2f"):format(gph) end
    window.compactRate:SetText(rate .. " GPH" .. (incomplete and "*" or ""))
    window.compactLockout:SetText(slots)
    window.compactTimer:SetText(wait and ("%02d:%02d"):format(math.floor(wait / 60), wait % 60) or "")
    local tint = left == 0 and colors.loss or colors.gold
    skin.TextColor(window.compactLockout, tint)
    skin.TextColor(window.compactTimer, tint)
end

local function StatValues()
    local s, m = addon.Session(), addon.SessionMetrics()
    local totals = s and s.totals or {}
    local left, limit, wait = addon.RunAvailability()
    local slots = ("%d/%d left"):format(left, limit)
    local resets = slots
    if wait then resets = resets .. "  " .. addon.Duration(wait) end
    if left == 0 then resets = "|cffff5050" .. resets .. "|r" end
    local values = {
        session = addon.Duration(m.duration), completedRuns = tostring(m.completedRuns), resets = resets,
        items = tostring(s and s.items or 0),
        rawGold = addon.Money(s and s.rawGold or 0),
        total = addon.Money(m.total), gph = addon.Money(m.gph),
        averageGold = addon.Money(m.averageGold), averageDuration = addon.Duration(m.averageDuration),
    }
    local incomplete = (totals.missing or 0) > 0 or (totals.uncertain or 0) > 0 or (s and s.overflow > 0)
    if incomplete then values.total = values.total .. " *" end
    if addon.db.collapsed.stats then CompactHeader(m.gph, incomplete, slots, left, wait) end
    return values
end

function addon.RefreshWindow()
    if not window then return end
    local s = addon.Session()
    local def = DisplayInstance()
    local name = def and (addon.char.instanceNames[def.instanceID] or def.name) or "No dungeon selected"
    if def and not addon.currentInstance then name = name .. " (outside)" end
    window.instance:SetText(name)
    window.start.label:SetText(s and "Stop" or "Start")
    window.pause.label:SetText(s and s.state == "paused" and "Resume" or "Pause")
    window.pause:SetEnabled(s ~= nil)
    local fpsLabel = addon.FPSLimited() and "Restore FPS" or "Limit FPS to 30"
    window.menu.fps.label:SetText(fpsLabel)
    window.fps.label:SetText(fpsLabel)
    local values = StatValues()
    for key, row in pairs(statRows) do row.value:SetText(values[key] or "") end
    for _, button in ipairs(portraits) do addon.RefreshBossState(button.entry.npcID) end
    if not addon.InCombat() then
        if addon.layoutDirty then Layout(); addon.layoutDirty = nil end
        if addon.bindingsPending then
            for _, button in ipairs(portraits) do addon.ConfigureTargetButton(button, button.entry) end
            addon.bindingsPending = nil
        end
        if wantedVisibility ~= nil then window:SetShown(wantedVisibility) end
    end
    addon.dirty = nil
    if addon.RefreshLootWindow then addon.RefreshLootWindow() end
end

local function BuildMenu()
    local menu = CreateFrame("Frame", nil, window)
    window.menu = menu
    menu:SetFrameLevel(window:GetFrameLevel() + 6)
    menu:SetSize(148, 144)
    menu:SetPoint("TOPRIGHT", -8, window.blizzard and -25 or -33)
    menu:EnableMouse(true)
    skin.Surface(menu, "BACKGROUND", colors.border)
    local background = menu:CreateTexture(nil, "BORDER")
    background:SetPoint("TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", -1, 1)
    background:SetColorTexture(unpack(colors.background))
    menu:Hide()
    local gear = skin.Button(window, "", 25, function() menu:SetShown(not menu:IsShown()) end)
    window.gear = gear
    gear:SetPoint("RIGHT", window.close, "LEFT", -4, 0)
    local icon = gear:CreateTexture(nil, "OVERLAY")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetScript("OnEnter", function() Tooltip(gear, "Zul'Farrak Farmer menu", { "History, settings, and reset controls" }) end)
    gear:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local function Item(label, y, action)
        local button = skin.Button(menu, label, 140, function()
            menu:Hide()
            action()
            addon.RefreshWindow()
        end)
        button:SetPoint("TOPLEFT", 4, y)
        return button
    end
    menu.history = Item("History", -4, addon.OpenHistory)
    menu.settings = Item("Settings", -29, addon.OpenSettings)
    local divider = menu:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 8, -56)
    divider:SetSize(132, 1)
    divider:SetColorTexture(unpack(colors.border))
    menu.newRun = Item("New reset", -61, addon.NewRun)
    menu.reset = Item("Reset statistics", -86, addon.ResetSession)
    local divider2 = menu:CreateTexture(nil, "ARTWORK")
    divider2:SetPoint("TOPLEFT", 8, -113)
    divider2:SetSize(132, 1)
    divider2:SetColorTexture(unpack(colors.border))
    menu.fps = Item("Limit FPS to 30", -118, addon.ToggleFPS)
    window:HookScript("OnHide", function() menu:Hide() end)
    if pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN") then
        menu:SetScript("OnEvent", function()
            if menu:IsShown() and not menu:IsMouseOver() and not gear:IsMouseOver() then menu:Hide() end
        end)
    end
end

function addon.BuildWindow()
    if window or addon.InCombat() then return end
    skin.Apply()
    window = skin.Window("ForeverFarmWindow", windowWidth, 340, "Zul'Farrak Farmer", "HIGH")
    -- The shared skin appends each new window to the Escape list. Keep the tracker open.
    if UISpecialFrames and UISpecialFrames[#UISpecialFrames] == "ForeverFarmWindow" then
        table.remove(UISpecialFrames)
    end
    addon.window = window
    addon.layoutDirty = true
    skin.TextColor(window.title, colors.gold)
    window:SetResizable(false)
    window.close:SetScript("OnClick", function() SetVisible(false) end)
    BuildMenu()
    -- The shared skin normally also registers the entire background for dragging.
    window:RegisterForDrag()
    window:SetScript("OnDragStart", nil)
    window:SetScript("OnDragStop", nil)
    local savePosition = window.drag:GetScript("OnDragStop")
    local moving = false
    window.drag:SetScript("OnDragStart", function()
        if addon.GetSetting("locked") or addon.InCombat() then return end
        window:StartMoving()
        moving = true
    end)
    window.drag:SetScript("OnDragStop", function(self)
        if not moving then return end
        moving = false
        if addon.InCombat() then addon.stopMovingPending = savePosition; return end
        savePosition(self)
    end)
    window.instance = skin.Label(window, "GameFontNormal", colors.gold)
    window.instance:SetJustifyH("LEFT")
    window.instance:SetWordWrap(false)
    window.compactRate = skin.Label(window, "GameFontHighlightSmall", colors.gain)
    window.compactRate:SetPoint("TOPRIGHT", -12, -41 - window.top)
    window.compactLockout = skin.Label(window, "GameFontHighlightSmall", colors.gold)
    window.compactLockout:SetPoint("TOPLEFT", 12, -59 - window.top)
    window.compactTimer = skin.Label(window, "GameFontHighlightSmall", colors.gold)
    window.compactTimer:SetPoint("TOPRIGHT", -12, -59 - window.top)
    window.start = skin.Button(window, "Start", 78, function()
        if addon.Session() then addon.StopSession() else addon.StartSession() end
        addon.RefreshWindow()
    end)
    window.pause = skin.Button(window, "Pause", 78, function()
        if addon.Running() then addon.PauseSession() elseif addon.Session() then addon.StartSession() end
        addon.RefreshWindow()
    end)
    window.loot = skin.Button(window, "Loot", 78, function() addon.OpenLoot() end)
    window.fps = skin.Button(window, "Limit FPS to 30", 120, function()
        addon.ToggleFPS()
        addon.RefreshWindow()
    end)
    window.controls = { window.start, window.pause, window.loot }
    window.sections = {}
    for _, key in ipairs({ "stats", "bosses", "rares" }) do
        window.sections[key] = skin.Button(window, "", windowWidth - 16, function()
            if addon.InCombat() then addon.Print("Collapse sections out of combat."); return end
            addon.db.collapsed[key] = not addon.db.collapsed[key]
            addon.layoutDirty = true
            addon.RefreshWindow()
        end)
    end
    for _, def in ipairs(addon.StatDefinitions) do
        local row = CreateFrame("Frame", nil, window)
        row:SetHeight(18)
        row.name = skin.Label(row, "GameFontHighlightSmall", colors.muted)
        row.name:SetPoint("LEFT")
        row.name:SetText(def[2])
        row.value = skin.Label(row, "GameFontHighlightSmall", (def[1] == "total" or def[1] == "gph") and colors.gain or colors.text)
        row.value:SetPoint("RIGHT")
        row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        statRows[def[1]] = row
    end
    window.byNPC = {}
    for _, def in pairs(addon.Instances) do
        for _, group in ipairs({ def.bosses, def.rares or {} }) do
            for _, entry in ipairs(group) do
                local button = addon.NewTargetButton(window, entry, portraitSize)
                DecoratePortrait(button, entry)
                button.instanceID = def.instanceID
                portraits[#portraits + 1], window.byNPC[entry.npcID] = button, button
            end
        end
    end
    local alert = CreateFrame("Frame", nil, UIParent)
    alert:SetSize(430, 50); alert:SetPoint("TOP", 0, -180); alert:SetFrameStrata("DIALOG")
    skin.Surface(alert, "BACKGROUND", colors.background)
    alert.text = skin.Label(alert, "GameFontNormalLarge", colors.gold)
    alert.text:SetPoint("CENTER"); alert:Hide()
    window.alert = alert
    addon.RefreshWindow()
end

function addon.UISecond()
    if window and window.alert:IsShown() and addon.Now() >= (window.alert.expires or 0) then window.alert:Hide() end
    if window and (window:IsShown() or addon.dirty) then addon.RefreshWindow() end
end

local function LootEntries()
    local entries, s = {}, addon.Session()
    for _, entry in pairs(s and s.loot or {}) do entries[#entries + 1] = entry end
    -- Highest total first. Unpriced items go last. Names break ties.
    local function Total(e) return e.quote and e.quote.selected and e.quote.selected * e.quantity or -1 end
    table.sort(entries, function(a, b)
        local x, y = Total(a), Total(b)
        if x ~= y then return x > y end
        return (a.item and a.item.name or a.link) < (b.item and b.item.name or b.link)
    end)
    return entries
end

function addon.RefreshLootWindow()
    if not lootWindow or not lootWindow:IsShown() then return end
    if lootSession ~= addon.Session() then selectedLoot, lootSession = nil, addon.Session() end
    lootWindow.list:SetEntries(LootEntries())
    local entry = selectedLoot
    if not entry then lootWindow.detail:SetText("Select an item. Estimates are alternatives, not additive. Auction estimates are gross values before fees."); return end
    local quote, quantity = entry.quote or {}, entry.quantity
    local lines = { (entry.item and entry.item.name or entry.link) .. "\nQuantity: " .. quantity,
        "Vendor / item: " .. addon.Money(quote.vendor),
        "Disenchant / item: " .. addon.Money(quote.disenchant), quote.deReason or entry.reason or "",
        "Auction / item: " .. addon.Money(quote.auction), quote.ahReason or "",
        "Selected method: " .. (quote.method or "unavailable"),
        "Selected / item: " .. addon.Money(quote.selected),
        "Total estimate: " .. addon.Money(quote.selected and quote.selected * quantity) }
    for _, outcome in ipairs(quote.outcomes or {}) do
        lines[#lines + 1] = ("%g%% x %g of item %d at %s"):format(outcome.probability, outcome.quantity, outcome.itemID, addon.Money(outcome.price))
    end
    lootWindow.detail:SetText(table.concat(lines, "\n"))
end

function addon.OpenLoot()
    if not lootWindow then
        lootWindow = skin.Window("ForeverFarmLoot", 750, 440, "Zul'Farrak Farmer loot")
        lootWindow.list = skin.List(lootWindow, 20, function(row, entry)
            row.text:SetText((entry.item and entry.item.name or ("Item #" .. entry.itemID)) .. " x" .. entry.quantity)
            row.value:SetText(addon.Money(entry.quote and entry.quote.selected and entry.quote.selected * entry.quantity))
            row.background:SetShown(selectedLoot == entry)
        end, function(row)
            row:SetScript("OnClick", function(self) selectedLoot = self.entry; addon.RefreshLootWindow() end)
            row:SetScript("OnEnter", function(self)
                if GameTooltip and self.entry.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.entry.link); GameTooltip:Show() end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end)
        lootWindow.list:SetPoint("TOPLEFT", 8, -40 - lootWindow.top)
        lootWindow.list:SetPoint("BOTTOMLEFT", 8, 8); lootWindow.list:SetWidth(380)
        lootWindow.detail = skin.Label(lootWindow, "GameFontHighlightSmall", colors.text)
        lootWindow.detail:SetPoint("TOPLEFT", 402, -44 - lootWindow.top)
        lootWindow.detail:SetPoint("RIGHT", -12, 0)
        lootWindow.detail:SetJustifyH("LEFT"); lootWindow.detail:SetWordWrap(true)
        lootWindow.detail:SetSpacing(5)
    end
    lootWindow:Show(); lootWindow:Raise(); addon.RevalueLoot(); addon.RefreshLootWindow()
end

function addon.OpenCopy(text, title)
    if not copyWindow then
        copyWindow = skin.Window("ForeverFarmCopy", 650, 400, title or "Copy CSV")
        local scroll = CreateFrame("ScrollFrame", nil, copyWindow, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -64 - copyWindow.top); scroll:SetPoint("BOTTOMRIGHT", -30, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject("ChatFontNormal")
        edit:SetWidth(590); edit:SetMaxLetters(0)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); copyWindow:Hide() end)
        scroll:SetScrollChild(edit); copyWindow.edit = edit
        local label = skin.Label(copyWindow, "GameFontHighlightSmall", colors.muted)
        label:SetPoint("TOPLEFT", 12, -40 - copyWindow.top); label:SetText("Press Ctrl+A, then Ctrl+C to copy. Values use copper and seconds.")
    end
    copyWindow.export = text
    copyWindow:Show(); copyWindow:Raise(); copyWindow.edit:SetText(text); copyWindow.edit:SetFocus(); copyWindow.edit:HighlightText()
end

local deletePopup = "FOREVERFARM_DELETE_HISTORY_ENTRY"
StaticPopupDialogs[deletePopup] = {
    text = "Delete this session from History?\n\n%s\n\nYou can’t undo this action.",
    button1 = "Delete", button2 = "Cancel",
    OnAccept = function(_, record) addon.DeleteHistoryEntry(record) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local startPopup = "FOREVERFARM_START_SESSION"
StaticPopupDialogs[startPopup] = {
    text = "Start a Zul'Farrak Farmer session?",
    button1 = YES, button2 = NO, button3 = "Stop asking",
    OnAccept = function() addon.StartSession() end,
    OnAlt = function()
        addon.SetSetting("askStart", false)
        addon.Print("Entry prompt turned off. Turn it back on in Settings.")
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function addon.AskStart()
    if addon.Session() or not addon.GetSetting("askStart") then return end
    StaticPopup_Show(startPopup)
end

local function ConfirmDelete()
    local record = historyWindow.selected
    if not addon.HistoryIndex(record) then return end
    local description = record.character .. "  •  " .. record.instance .. "\n" .. record.date ..
        "  •  " .. addon.Duration(record.duration) .. "  •  " .. addon.Money(record.total)
    local dialog = StaticPopup_Show(deletePopup, description, nil, record)
    if dialog then
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:Raise()
    end
end

local function ShowHistoryLoot()
    local record = historyWindow.selected
    if not addon.HistoryIndex(record) then return end
    local win = historyLootWindow
    if not win then
        win = skin.Window("ForeverFarmHistoryLoot", 460, 400, "Zul'Farrak Farmer session loot")
        win.header = skin.Label(win, "GameFontHighlightSmall", colors.muted)
        win.header:SetPoint("TOPLEFT", 12, -40 - win.top)
        win.list = skin.List(win, 20, function(row, item)
            row.text:SetText((item.link:match("%[(.-)%]") or item.link) .. " x" .. item.quantity)
            row.value:SetText(addon.Money(item.total))
        end, function(row)
            row:SetScript("OnEnter", function(self)
                if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.entry.link); GameTooltip:Show() end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end)
        win.list:SetPoint("TOPLEFT", 8, -64 - win.top)
        win.list:SetPoint("BOTTOMRIGHT", -8, 8)
        historyLootWindow = win
    end
    local loot = record.loot or {}
    win.header:SetText(record.date .. "  " .. record.instance .. (#loot == 0 and "  -  No loot saved for this session." or ""))
    win.list:SetEntries(loot)
    win:Show(); win:Raise()
end

function addon.RefreshHistory()
    if copyWindow and copyWindow:IsShown() and copyWindow.edit:GetText() == copyWindow.export then
        local csv = addon.ExportHistory()
        if csv ~= copyWindow.export then
            copyWindow.export = csv
            copyWindow.edit:SetText(csv)
        end
    end
    if not historyWindow or not historyWindow:IsShown() then return end
    if not addon.HistoryIndex(historyWindow.selected) then historyWindow.selected = nil end
    historyWindow.deleteButton:SetEnabled(historyWindow.selected ~= nil)
    historyWindow.lootButton:SetEnabled(historyWindow.selected ~= nil)
    historyWindow.list:SetEntries(addon.db.history)
end

function addon.OpenHistory()
    if not historyWindow then
        historyWindow = skin.Window("ForeverFarmHistory", 700, 420, "Zul'Farrak Farmer history")
        skin.Button(historyWindow, "Copy CSV", 100, function() addon.OpenCopy(addon.ExportHistory(), "Farming history CSV") end):SetPoint("TOPLEFT", 10, -40 - historyWindow.top)
        historyWindow.lootButton = skin.Button(historyWindow, "View loot", 100, ShowHistoryLoot)
        historyWindow.lootButton:SetPoint("TOPLEFT", 118, -40 - historyWindow.top)
        historyWindow.deleteButton = skin.Button(historyWindow, "Delete selected", 126, ConfirmDelete)
        historyWindow.deleteButton:SetPoint("TOPRIGHT", -10, -40 - historyWindow.top)
        historyWindow.list = skin.List(historyWindow, 20, function(row, record)
            row.text:SetText(record.date .. "  " .. record.instance .. "  " .. record.character)
            row.value:SetText(addon.Money(record.total))
            row.background:SetShown(record == historyWindow.selected)
        end, function(row)
            row:SetScript("OnClick", function(self, mouse)
                if mouse ~= "LeftButton" then return end
                historyWindow.selected = self.entry
                historyWindow.deleteButton:SetEnabled(true)
                historyWindow.lootButton:SetEnabled(true)
                historyWindow.list:Draw()
                if mouse == "LeftButton" and historyLootWindow and historyLootWindow:IsShown() then ShowHistoryLoot() end
            end)
            row:SetScript("OnEnter", function(self)
                local record = self.entry
                Tooltip(self, record.character, { record.instance, "Duration: " .. addon.Duration(record.duration),
                    "Resets: " .. record.runs .. " / Items: " .. record.items,
                    "Raw gold: " .. addon.Money(record.rawGold),
                    "Total value: " .. addon.Money(record.total), "Gold / hour: " .. addon.Money(record.gph),
                    "Bosses: " .. record.bosses })
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end)
        historyWindow.list:SetPoint("TOPLEFT", 8, -68 - historyWindow.top)
        historyWindow.list:SetPoint("BOTTOMRIGHT", -8, 8)
    end
    historyWindow.selected = nil
    historyWindow:Show(); historyWindow:Raise()
    addon.RefreshHistory()
end
