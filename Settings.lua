local _, addon = ...
local options = {
    { "rareScanning", "Scan exposed rare units", true },
    { "rareSound", "Play rare notification sound", true },
    { "disenchant", "Use disenchant estimates", true },
    { "autoEnchanting", "Detect Enchanting automatically", true },
    { "manualEnchanter", "I can disenchant (manual override)", false },
    { "autoShow", "Show in supported instances", true },
    { "autoHide", "Hide outside instances when idle", true },
    { "askStart", "Ask to start a session when you enter", true },
    { "autoStart", "Start session when you loot a boss", false },
    { "minimapButton", "Show minimap button", true },
    { "fpsButton", "Show FPS button in the window", true },
    { "debug", "Enable debug logging", false },
}
addon.StatDefinitions = {
    { "session", "Session" }, { "completedRuns", "Completed resets" }, { "resets", "Resets" },
    { "items", "Items looted" }, { "rawGold", "Raw gold" },
    { "total", "Total value" }, { "gph", "Gold per hour" },
    { "averageGold", "Average gold / run" }, { "averageDuration", "Average completed run" },
}
local defaults = {
    bossTracking = false, auction = false, locked = false,
    pricingProvider = "auctionator", notificationSound = "raid", windowScale = 1, windowOpacity = 0.94, historyLimit = 50,
}
local toggles, settings, pages = {}, nil, {}
for _, row in ipairs(options) do defaults[row[1]] = row[3] end

function addon.GetSetting(key)
    local value = addon.db and addon.db[key]
    if value == nil then return defaults[key] end
    return value
end

function addon.InitializeSettings()
    ForeverFarmSettings = type(ForeverFarmSettings) == "table" and ForeverFarmSettings or {}
    ForeverFarmChar = type(ForeverFarmChar) == "table" and ForeverFarmChar or {}
    addon.db, addon.char = ForeverFarmSettings, ForeverFarmChar
    -- Retired switches must not leave the window locked or enable hidden features.
    addon.db.bossTracking, addon.db.auction, addon.db.locked = nil, nil, nil
    addon.db.positions = addon.db.positions or {}
    addon.db.history = addon.db.history or {}
    addon.db.statistics = addon.db.statistics or {}
    if (addon.db.schemaVersion or 1) < 2 then
        local stats = addon.db.statistics
        -- Keep a timer visible for players who previously showed only Current run.
        if stats.run ~= false then stats.session = true end
        stats.completedRuns, stats.run = stats.run, nil
        addon.db.schemaVersion = 2
    end
    addon.db.collapsed = addon.db.collapsed or {}
    addon.char.rareSeen = addon.char.rareSeen or addon.Cache()
    addon.char.runExits = addon.char.runExits or {}
    addon.char.instanceNames = addon.char.instanceNames or {}
    for _, key in ipairs({ "windowScale", "windowOpacity", "historyLimit" }) do
        if type(addon.db[key]) ~= "number" then addon.db[key] = defaults[key] end
    end
    addon.db.windowScale = math.max(0.65, math.min(1.6, addon.db.windowScale))
    addon.db.windowOpacity = math.max(0.3, math.min(1, addon.db.windowOpacity))
    addon.db.historyLimit = math.max(10, math.min(200, math.floor(addon.db.historyLimit)))
    addon.TrimHistory()
end

function addon.SetSetting(key, value)
    addon.db[key] = value
    addon.layoutDirty = true
    if toggles[key] then toggles[key]:SetChecked(value) end
    if key == "historyLimit" then
        addon.TrimHistory()
        if addon.RefreshHistory then addon.RefreshHistory() end
    end
    if key == "autoEnchanting" or key == "manualEnchanter" then addon.DetectProfession() end
    if key == "disenchant" or key == "auction" or key == "pricingProvider" then addon.RevalueLoot() end
    if addon.RefreshMinimap then addon.RefreshMinimap() end
    if addon.UpdateVisibility and (key == "autoShow" or key == "autoHide") then addon.UpdateVisibility() end
    addon.Changed()
    if addon.RefreshWindow then addon.RefreshWindow() end
end

function addon.OpenSettings()
    local skin = addon.Skin
    if not settings then
        local rowHeight = 25
        local optionsHeight = #options * rowHeight
        local controlsY = -40 - optionsHeight
        settings = skin.Window("ForeverFarmOptions", 520, 276 + optionsHeight, "Zul'Farrak Farmer settings")
        local top = settings.top
        skin.Tabs(settings, { { "general", "General", 82 }, { "statistics", "Statistics", 82 } }, function(key)
            for id, page in pairs(pages) do page:SetShown(id == key) end
        end, 16, -40 - top)
        for _, key in ipairs({ "general", "statistics" }) do
            local page = CreateFrame("Frame", nil, settings)
            page:SetPoint("TOPLEFT", 8, -70 - top)
            page:SetPoint("BOTTOMRIGHT", -8, 8)
            page:SetShown(key == "general")
            pages[key] = page
        end
        local page = pages.general
        skin.SkinPicker(page, 8, -4)
        for index, row in ipairs(options) do
            local key = row[1]
            local check = skin.Check(page, row[2], function(value) addon.SetSetting(key, value) end)
            check:SetPoint("TOPLEFT", 8, -36 - (index - 1) * rowHeight)
            toggles[key] = check
        end
        local function Cycle(label, key, values, names, y)
            local button
            local function Caption() button.label:SetText(label .. ": " .. names[addon.GetSetting(key)]) end
            button = skin.Button(page, "", 230, function()
                local current = addon.GetSetting(key)
                local nextIndex = 1
                for i, value in ipairs(values) do if value == current then nextIndex = i % #values + 1 end end
                addon.SetSetting(key, values[nextIndex]); Caption()
            end)
            button:SetPoint("TOPLEFT", 8, y)
            Caption()
        end
        Cycle("Prices", "pricingProvider", { "auctionator", "vendor" }, { auctionator = "Auctionator", vendor = "Vendor only" }, controlsY)
        Cycle("Sound", "notificationSound", { "raid", "ready" }, { raid = "Raid warning", ready = "Ready check" }, controlsY - 26)
        local function Stepper(label, key, step, low, high, y)
            local text = skin.Label(page, "GameFontHighlightSmall", skin.colors.text)
            text:SetPoint("TOPLEFT", 8, y - 5)
            local function Draw() text:SetText(label .. ": " .. tostring(addon.GetSetting(key))) end
            for i, direction in ipairs({ -1, 1 }) do
                local button = skin.Button(page, direction < 0 and "-" or "+", 26, function()
                    addon.SetSetting(key, math.floor(math.max(low, math.min(high, addon.GetSetting(key) + direction * step)) * 100 + 0.5) / 100)
                    Draw()
                end)
                button:SetPoint("TOPLEFT", 185 + (i - 1) * 30, y)
            end
            Draw()
        end
        Stepper("Window scale", "windowScale", 0.05, 0.65, 1.6, controlsY - 56)
        Stepper("Window opacity", "windowOpacity", 0.05, 0.3, 1, controlsY - 82)
        Stepper("History limit", "historyLimit", 10, 10, 200, controlsY - 108)
        for i, row in ipairs(addon.StatDefinitions) do
            local key = row[1]
            local check = skin.Check(pages.statistics, row[2], function(value)
                addon.db.statistics[key] = value
                addon.layoutDirty = true
                addon.RefreshWindow()
            end)
            check:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 28)
            toggles["stat:" .. key] = check
        end
    end
    for key, check in pairs(toggles) do
        if key:sub(1, 5) == "stat:" then check:SetChecked(addon.db.statistics[key:sub(6)] ~= false)
        else check:SetChecked(addon.GetSetting(key)) end
    end
    settings:Show(); settings:Raise()
end
