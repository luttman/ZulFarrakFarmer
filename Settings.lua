local _, addon = ...
addon.StatDefinitions = {
    { "session", "Session", "Session duration" },
    { "completedRuns", "Completed resets", "Resets completed this session" },
    { "resets", "Resets", "Hourly resets remaining and countdown" },
    { "items", "Items looted" }, { "rawGold", "Raw gold" },
    { "runValue", "This run", "This run (gold and loot value)" },
    { "total", "Total value" }, { "gph", "Gold per hour" },
    { "averageGold", "Average gold / run", "Average gold per run" },
    { "averageDuration", "Average completed run", "Average time per completed run" },
}
local defaults = {
    bossTracking = false, auction = false, locked = false,
    askStart = true, autoStart = false, historyLimit = 50, debug = false,
    rareScanning = true, rareSound = true, notificationSound = "raid",
    disenchant = true, autoEnchanting = true, manualEnchanter = false, pricingProvider = "auctionator",
    safeSell = true, sellMargin = 10,
    windowScale = 1, windowOpacity = 0.94, autoShow = true, autoHide = true,
    minimapButton = true, fpsButton = true,
}
local settings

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
    if addon.db.sellMargin ~= 0 and addon.db.sellMargin ~= 5 and addon.db.sellMargin ~= 10 then addon.db.sellMargin = nil end
    addon.TrimHistory()
end

function addon.SetSetting(key, value)
    addon.db[key] = value
    addon.layoutDirty = true
    if key == "historyLimit" then
        addon.TrimHistory()
        if addon.RefreshHistory then addon.RefreshHistory() end
    end
    if key == "autoEnchanting" or key == "manualEnchanter" then addon.DetectProfession() end
    if key == "disenchant" or key == "auction" or key == "pricingProvider" then addon.RevalueLoot() end
    if settings then settings:Refresh() end
    if addon.RefreshSellButton and (key == "safeSell" or key == "sellMargin" or key == "disenchant"
        or key == "autoEnchanting" or key == "manualEnchanter" or key == "pricingProvider") then
        addon.RefreshSellButton()
    end
    if addon.RefreshMinimap then addon.RefreshMinimap() end
    if addon.UpdateVisibility and (key == "autoShow" or key == "autoHide") then addon.UpdateVisibility() end
    addon.Changed()
    if addon.RefreshWindow then addon.RefreshWindow() end
end

local function BuildSettings()
    local skin = addon.Skin
    local window = skin.Window("ForeverFarmOptions", 520, 400, "Zul'Farrak Farmer settings")
    local colors = skin.colors
    local tabs = {
        { "farming", "Farming", 116 }, { "loot", "Loot & selling", 136 },
        { "display", "Display", 116 }, { "statistics", "Statistics", 108 },
    }
    local pages, refresh = {}, {}
    local top = 70 + window.top
    local page, y
    local height = 0

    -- Each page stacks rows from the same origin. Size the window for the longest page.
    local function Page(key)
        page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", 8, -top)
        page:SetPoint("BOTTOMRIGHT", -8, 8)
        pages[key], y = page, 0
    end
    local function Row(size)
        local offset = -y
        y = y + (size or 28)
        height = math.max(height, y)
        return offset
    end
    local function Label(text, x, offset, color)
        local label = skin.Label(page, "GameFontHighlight", color or colors.text)
        label:SetPoint("TOPLEFT", x, offset - 4)
        label:SetText(text)
        return label
    end
    local function Hint(indent)
        local label = Label("", 16 + indent, Row(32), colors.muted)
        label:SetWidth(472 - indent)
        label:SetJustifyH("LEFT")
        return label
    end
    local function Section(title)
        if y > 0 then y = y + 8 end
        local offset = Row(28)
        local strip = page:CreateTexture(nil, "BACKGROUND")
        strip:SetPoint("TOPLEFT", 8, offset)
        strip:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -8, offset - 22)
        skin.Fill(strip, colors.group)
        Label(title, 16, offset, colors.accent)
    end
    local function Check(key, label, indent)
        local check = skin.Check(page, label, function(value) addon.SetSetting(key, value) end)
        check:SetPoint("TOPLEFT", indent and 40 or 16, Row())
        refresh[#refresh + 1] = function() check:SetChecked(addon.GetSetting(key)) end
        return check
    end
    local function Choices(key, label, choices, x)
        local offset = Row()
        Label(label, 16, offset)
        local buttons, selectChoice = skin.Tabs(page, choices, function(value)
            addon.SetSetting(key, value)
        end, x or 244, offset)
        refresh[#refresh + 1] = function() selectChoice(addon.GetSetting(key), true) end
        return buttons
    end
    local function Stepper(key, label, step, low, high)
        local offset = Row()
        Label(label, 16, offset)
        local value = skin.Label(page, "GameFontHighlight", colors.text)
        value:SetPoint("TOP", page, "TOPLEFT", 425, offset - 4)
        for i, direction in ipairs({ -1, 1 }) do
            local button = skin.Button(page, direction < 0 and "-" or "+", 28, function()
                local nextValue = math.max(low, math.min(high, addon.GetSetting(key) + direction * step))
                addon.SetSetting(key, math.floor(nextValue * 100 + 0.5) / 100)
            end)
            button:SetPoint("TOPLEFT", i == 1 and 362 or 460, offset)
            refresh[#refresh + 1] = function()
                local current = addon.GetSetting(key)
                button:SetEnabled(direction < 0 and current > low or direction > 0 and current < high)
            end
        end
        refresh[#refresh + 1] = function()
            local current = addon.GetSetting(key)
            value:SetText(key == "historyLimit" and tostring(current) or ("%.0f%%"):format(current * 100))
        end
    end
    local function Enable(widget, enabled)
        widget:SetEnabled(enabled)
        widget:SetAlpha(enabled and 1 or 0.45)
    end

    Page("farming")
    Section("Sessions")
    Check("askStart", "Ask to start a session when you enter")
    Check("autoStart", "Start a session when you loot a boss")
    Stepper("historyLimit", "Sessions to keep in History", 10, 10, 200)
    Section("Rare alerts")
    Check("rareScanning", "Scan for rares in supported dungeons")
    local sound = Check("rareSound", "Play a sound when you find a rare", true)
    local sounds = Choices("notificationSound", "Alert sound", {
        { "raid", "Raid warning", 120 }, { "ready", "Ready check", 120 },
    }, 124)
    local preview = skin.Button(page, "Preview sound", 112, addon.PlayRareSound)
    preview:SetPoint("LEFT", sounds.ready, "RIGHT", 8, 0)
    Section("Troubleshooting")
    Check("debug", "Enable debug logging")

    Page("loot")
    Section("Disenchanting")
    Check("disenchant", "Use disenchant estimates")
    local auto = Check("autoEnchanting", "Detect Enchanting automatically", true)
    local manual = Check("manualEnchanter", "I can disenchant (when automatic detection is off)", true)
    local prices = Choices("pricingProvider", "Material prices", {
        { "auctionator", "Auctionator", 120 }, { "vendor", "Vendor only", 120 },
    })
    Section("Vendor sales")
    Check("safeSell", "Safe sell (up to 12 items per click)")
    local buyback = Hint(28)
    local margins = Choices("sellMargin", "Sell margin", {
        { 0, "0%", 78 }, { 5, "5%", 78 }, { 10, "10%", 80 },
    })
    local explanation = Hint(0)

    Page("display")
    Section("Appearance")
    skin.SkinPicker(page, 16, Row(32))
    Stepper("windowScale", "Window scale", 0.05, 0.65, 1.6)
    Stepper("windowOpacity", "Window opacity", 0.05, 0.3, 1)
    Section("Window visibility")
    Check("autoShow", "Show in supported dungeons")
    Check("autoHide", "Hide outside dungeons when idle")
    Section("Shortcuts")
    Check("minimapButton", "Show minimap button")
    Check("fpsButton", "Show FPS button in the window")

    Page("statistics")
    local groups = { session = "Session and resets", items = "Loot and gold", averageGold = "Run averages" }
    for _, row in ipairs(addon.StatDefinitions) do
        local key = row[1]
        if groups[key] then Section(groups[key]) end
        local check = skin.Check(page, row[3] or row[2], function(value)
            addon.db.statistics[key] = value
            addon.layoutDirty = true
            addon.RefreshWindow()
        end)
        check:SetPoint("TOPLEFT", 16, Row(24))
        refresh[#refresh + 1] = function() check:SetChecked(addon.db.statistics[key] ~= false) end
    end

    window:SetHeight(top + height + 8)
    local _, selectTab = skin.Tabs(window, tabs, function(key)
        for id, panel in pairs(pages) do panel:SetShown(id == key) end
    end, 16, -40 - window.top)
    selectTab("farming")

    function window:Refresh()
        for _, draw in ipairs(refresh) do draw() end
        local scanning = addon.GetSetting("rareScanning")
        Enable(sound, scanning)
        local audible = scanning and addon.GetSetting("rareSound")
        Enable(preview, audible)
        for _, button in pairs(sounds) do Enable(button, audible) end
        local estimates = addon.GetSetting("disenchant")
        Enable(auto, estimates)
        Enable(manual, estimates and not addon.GetSetting("autoEnchanting"))
        for _, button in pairs(prices) do Enable(button, estimates) end
        local vendorOnly = addon.GetSetting("pricingProvider") == "vendor"
        for _, button in pairs(margins) do Enable(button, estimates and not vendorOnly) end
        if addon.GetSetting("safeSell") then
            buyback:SetText("Each batch fits in the vendor's 12 buyback slots.")
        else
            buyback:SetText("Sells all eligible items. You can buy back only the last 12.")
        end
        if not estimates then
            explanation:SetText("With estimates off, the sell button ignores disenchant value.")
        elseif vendorOnly then
            explanation:SetText("Without material prices, the sell button skips gear you can disenchant.")
        else
            local threshold = 100 + addon.GetSetting("sellMargin")
            explanation:SetText(("Enchanters keep gear if materials exceed %d%% of the vendor price."):format(threshold))
        end
    end
    return window
end

function addon.OpenSettings()
    settings = settings or BuildSettings()
    settings:Refresh()
    settings:Show()
    settings:Raise()
end
