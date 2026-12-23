local addonName, addon = ...
local frame = CreateFrame("Frame")
local ready, elapsed = false, 0

local function Register(event)
    if C_EventUtils and C_EventUtils.IsEventValid then
        local valid = addon.Read(C_EventUtils.IsEventValid, event)
        if valid == false then addon.capabilities[event] = false; return false end
    end
    local ok = pcall(frame.RegisterEvent, frame, event)
    addon.capabilities[event] = ok
    return ok
end

addon.OnEvent("ADDON_LOADED", function(name)
    if name == addonName then
        addon.InitializeSettings(); addon.RestoreSession(); ready = true
    elseif ready and name == "Auctionator" then addon.Pricing.Subscribe(); addon.RevalueLoot() end
end)
addon.OnEvent("PLAYER_LOGIN", function()
    addon.DetectProfession(); addon.Pricing.Subscribe(); addon.BuildWindow(); addon.RefreshMinimap(); addon.DetectInstance()
end)
addon.OnEvent("PLAYER_ENTERING_WORLD", function()
    addon.DetectInstance(); addon.QueueUnitScan()
end)
addon.OnEvent("ZONE_CHANGED_NEW_AREA", addon.DetectInstance)
addon.OnEvent("CHAT_MSG_SYSTEM", addon.HandleResetMessage)
addon.OnEvent("CHAT_MSG_LOOT", addon.HandleLoot)
addon.OnEvent("LOOT_READY", addon.ObserveRareLoot)
addon.OnEvent("LOOT_OPENED", addon.ObserveRareLoot)
addon.OnEvent("CHAT_MSG_MONEY", addon.HandleMoney)
addon.OnEvent("GET_ITEM_INFO_RECEIVED", addon.ItemDataReceived)
addon.OnEvent("ITEM_DATA_LOAD_RESULT", addon.ItemDataReceived)
addon.OnEvent("UNIT_DIED", addon.HandleDeath)
addon.OnEvent("PARTY_KILL", addon.ObserveRareKill)
addon.OnEvent("PLAYER_TARGET_CHANGED", function()
    addon.targetChanges = (addon.targetChanges or 0) + 1
    addon.ForgetRareUnit("target")
    addon.ObserveUnit("target")
    addon.QueueUnitScan()
end)
addon.OnEvent("UNIT_NAME_UPDATE", addon.ObserveUnit)
addon.OnEvent("UNIT_CLASSIFICATION_CHANGED", addon.ObserveUnit)
addon.OnEvent("UPDATE_MOUSEOVER_UNIT", function()
    addon.ForgetRareUnit("mouseover")
    addon.ObserveDeadUnit("mouseover")
    addon.QueueUnitScan()
end)
addon.OnEvent("PLAYER_FOCUS_CHANGED", function()
    addon.ForgetRareUnit("focus")
    addon.QueueUnitScan()
end)
addon.OnEvent("NAME_PLATE_UNIT_ADDED", addon.ObserveUnit)
addon.OnEvent("NAME_PLATE_UNIT_REMOVED", function(unit)
    addon.ObserveDeadUnit(unit)
    addon.ForgetRareUnit(unit)
end)
addon.OnEvent("UNIT_TARGET", function(unit)
    if addon.Plain(unit) and type(unit) == "string" then addon.ForgetRareUnit(unit .. "target") end
    addon.QueueUnitScan()
end)
addon.OnEvent("GROUP_ROSTER_UPDATE", addon.QueueUnitScan)
addon.OnEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", addon.QueueUnitScan)
addon.OnEvent("UNIT_HEALTH", addon.ObserveDeadUnit)
addon.OnEvent("SKILL_LINES_CHANGED", addon.DetectProfession)
addon.OnEvent("SPELLS_CHANGED", addon.DetectProfession)
addon.OnEvent("PLAYER_REGEN_ENABLED", function()
    if not addon.window then addon.BuildWindow() end
    if addon.stopMovingPending and addon.window then
        addon.stopMovingPending(addon.window.drag)
        addon.stopMovingPending = nil
    end
    addon.bindingsPending = true
    addon.ScanUnits(); addon.RevalueLoot(); addon.RefreshWindow()
end)
addon.OnEvent("PLAYER_LOGOUT", function() addon.Tick() end)
addon.OnEvent("AUCTION_HOUSE_CLOSED", addon.RevalueLoot)
addon.OnEvent("ENCOUNTER_END", function(encounterID, _, _, _, success)
    if not addon.Plain(success) or success ~= 1 then return end
    local def = addon.currentInstance
    local boss = def and addon.Plain(encounterID) and def.byEncounter[encounterID]
    if boss then addon.SetBossStatus(boss.npcID, "defeated") end
    addon.QueueUnitScan()
end)

frame:SetScript("OnEvent", function(_, event, ...)
    if event ~= "ADDON_LOADED" and not ready then return end
    addon.Dispatch(event, ...)
end)
for event in pairs(addon.handlers) do Register(event) end
-- Classic combat log fallback is only considered if UNIT_DIED is unavailable.
if not addon.capabilities.UNIT_DIED and type(CombatLogGetCurrentEventInfo) == "function" then
    addon.OnEvent("COMBAT_LOG_EVENT_UNFILTERED", addon.CombatLogEvent)
    Register("COMBAT_LOG_EVENT_UNFILTERED")
end
frame:SetScript("OnUpdate", function(_, delta)
    if not ready then return end
    addon.UpdateRarePulse(delta)
    elapsed = elapsed + delta
    if elapsed < 1 then return end
    elapsed = 0
    addon.Tick(); addon.ScannerMaintenance(); addon.UISecond()
end)
