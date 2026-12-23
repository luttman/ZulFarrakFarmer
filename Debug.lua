local _, addon = ...

local function Help()
    addon.Print("/zff or /ffarm [start | stop | pause | resume | reset | newrun | settings | loot | history | fps | test | debug | help]")
    addon.Print("stop saves the session to History and ends tracking.")
    addon.Print("reset archives your session and starts a new one. newrun clears encounter progress without resetting the game instance.")
    addon.Print("/ffarm debug boss <NPC ID> <alive|defeated|nearby|unavailable|unknown>")
    addon.Print("/ffarm debug target, /ffarm debug mark, /ffarm debug rare, /ffarm debug loot <item ID>, /ffarm debug profession, /ffarm debug api")
end

local function MarkStatus()
    local last = addon.lastMark
    if not last then addon.Print("No rare portrait clicked since reload."); return end
    local marker = "unavailable"
    if GetRaidTargetIndex then
        local ok, index = pcall(GetRaidTargetIndex, "target")
        if ok and not addon.Plain(index) then marker = "hidden"
        elseif ok and index == nil then marker = "none"
        elseif ok and type(index) == "number" then marker = index == 8 and "skull" or tostring(index) end
    end
    local function flag(fn, ...)
        local value = addon.Read(fn, ...)
        if value == nil then return "unknown" end
        return value and "yes" or "no"
    end
    addon.Print(("Last click %s | %s | Current target %s | Hostile %s | Dead %s | Marker %s"):format(
        last.name, last.reason or "skull macro selected", flag(UnitExists, "target"),
        flag(UnitCanAttack, "player", "target"), flag(UnitIsDeadOrGhost, "target"), marker))
end

local function Debug(message)
    local command, rest = message:match("^(%S+)%s*(.-)$")
    if not command then addon.SetSetting("debug", not addon.GetSetting("debug")); addon.Print("Debug logging: " .. tostring(addon.GetSetting("debug"))); return end
    if command == "rare" then addon.TestRare()
    elseif command == "mark" then MarkStatus()
    elseif command == "target" then
        local guid = addon.Read(UnitGUID, "target")
        local name = addon.Read(UnitName, "target")
        local class = addon.Read(UnitClassification, "target")
        local def = addon.currentInstance
        addon.Print(("Target %s | NPC %s | Class %s | Instance %s | Scanner %s | Sound %s"):format(
            name or "unavailable", addon.NPCID(guid) or "unavailable", class or "unavailable",
            def and def.instanceID or "outside", addon.GetSetting("rareScanning") and "on" or "off",
            addon.GetSetting("rareSound") and "on" or "off"))
    elseif command == "profession" then
        addon.DetectProfession()
        addon.Print(addon.profession.reason .. "; skill " .. tostring(addon.profession.rank or "unavailable"))
    elseif command == "loot" then
        local id = tonumber(rest)
        if not id then addon.Print("Use /ffarm debug loot <item ID>."); return end
        local item, reason = addon.Valuation.Item("item:" .. id)
        if not item then
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            addon.Print(reason .. ". Retry after the item loads."); return
        end
        local q = addon.Valuation.Quote(item, id)
        addon.Print(item.name .. ": vendor " .. addon.Money(q.vendor) .. "; DE " .. addon.Money(q.disenchant) .. "; AH " .. addon.Money(q.auction) .. "; selected " .. q.method .. " " .. addon.Money(q.selected))
        addon.Print(q.deReason or "")
    elseif command == "boss" then
        local id, status = rest:match("^(%d+)%s+(%a+)$")
        local allowed = { alive = true, defeated = true, nearby = true, unavailable = true, unknown = true }
        if not id or not allowed[status] then addon.Print("Use /ffarm debug boss <NPC ID> <status>."); return end
        -- Debug portrait previews never alter SavedVariables or kill statistics.
        local button = addon.window and addon.window.byNPC[tonumber(id)]
        if button then
            button.previewStatus, button.previewUntil = status, addon.Now() + 10
            button.lastStatus = nil
            addon.RefreshBossState(tonumber(id))
            addon.Print("Portrait preview: " .. status .. " for 10 seconds. Statistics stay unchanged.")
        else addon.Print("Unknown boss NPC ID.") end
    elseif command == "api" then
        local keys = {}
        for key in pairs(addon.capabilities) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do addon.Print(key .. ": " .. tostring(addon.capabilities[key])) end
        if GetBuildInfo then local version, build, _, interface = GetBuildInfo(); addon.Print(("Client %s (%s), interface %s"):format(version, build, interface)) end
        if GetInstanceInfo then
            local name, _, _, _, _, _, _, id = GetInstanceInfo()
            if addon.Plain(name) and addon.Plain(id) then addon.Print("Live instance: " .. tostring(name) .. ", ID " .. tostring(id)) end
        end
    else Help() end
end

function addon.Command(message)
    message = message or ""
    local command, rest = message:match("^(%S+)%s*(.-)$")
    if not addon.db then return end
    if not command then addon.Toggle(); return end
    command = command:lower()
    local commands = { start = addon.StartSession, resume = addon.StartSession, pause = addon.PauseSession,
        stop = addon.StopSession, reset = addon.ResetSession, newrun = addon.NewRun, settings = addon.OpenSettings,
        loot = addon.OpenLoot, history = addon.OpenHistory, test = addon.TestRare, fps = addon.ToggleFPS, help = Help }
    if command == "debug" then Debug(rest) elseif commands[command] then commands[command]() else Help() end
    addon.RefreshWindow()
end
SLASH_FOREVERFARM1 = "/ffarm"
SLASH_FOREVERFARM2 = "/foreverfarm"
SLASH_FOREVERFARM3 = "/zff"
SlashCmdList.FOREVERFARM = addon.Command
