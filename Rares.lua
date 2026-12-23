local _, addon = ...
local units = { "target", "mouseover", "focus", "softenemy" }
local scansPending = false
local lastMaintenance = 0
local pendingClick
-- Anonymous alerts have no GUID. Repeat mouseovers must not re-announce them.
local anonymousCooldown, lastAnonymous = 60, {}
-- Unit tokens are temporary. Keep these observations out of SavedVariables.
local liveRares = {}

function addon.ForgetRareUnit(unit)
    if addon.Plain(unit) and type(unit) == "string" then liveRares[unit] = nil end
end

function addon.ResetRunScanner()
    -- Expiring observations from the previous run must not repopulate portraits.
    addon.observedUnits = {}
    liveRares, lastAnonymous = {}, {}
    pendingClick = nil
    addon.char.lastRare = nil
    addon.bindingsPending = true
    if addon.window then
        addon.window.alert:Hide()
        addon.RefreshWindow()
    end
    -- Outside, DetectInstance scans on re-entry. Inside, rescan exposed units.
    if addon.currentInstance then addon.QueueUnitScan() end
end

function addon.RareSightings()
    local run = addon.currentInstance and addon.char.run
    -- Existing runs saved before 0.1.7 keep their sightings until the next reset.
    return run and run.rareSeen or addon.char.rareSeen
end

function addon.PlayRareSound()
    if not addon.GetSetting("rareSound") then return end
    local key = addon.GetSetting("notificationSound")
    local sound = SOUNDKIT and (key == "ready" and SOUNDKIT.READY_CHECK or SOUNDKIT.RAID_WARNING)
    if PlaySound then pcall(PlaySound, sound or 8959, "Master") end
end

local function Notify(detection)
    if addon.ShowRareAlert then addon.ShowRareAlert(detection) end
    addon.PlayRareSound()
    addon.Print(detection.name and ("Rare found: " .. detection.name) or "Rare found")
end

-- The hint is purely visual. It never substitutes for the GUID used to mark
-- a spawn or count a death. A fresh run starts with no hint.
function addon.SetRareSignal(signal)
    local def, run = addon.currentInstance, addon.char.run
    if not def or not run or not def.rares then return end
    if run.rareSignal == signal and not (signal == "search" and addon.db.collapsed.rares) then return end
    run.rareSignal = signal
    if signal == "search" and addon.db.collapsed.rares then
        addon.db.collapsed.rares = false
        addon.layoutDirty = true
    end
    for _, entry in ipairs(def.rares) do addon.RefreshBossState(entry.npcID) end
    addon.Changed()
end

-- A portrait glow describes the display, not which spawns have alerted.
-- Match aliases such as a nameplate and the target when the client allows it.
local function AlertUnidentified(unit, guid, name, seen, search)
    local previous = liveRares[unit]
    liveRares[unit] = guid or name or true
    if guid then
        if not addon.Remember(seen, guid, 1024) then return end
    else
        if previous and (not name or previous == name or previous == true) then return end
        if unit == "target" and pendingClick then return end
        for other in pairs(liveRares) do
            if other ~= unit and addon.Read(UnitIsUnit, unit, other) == true then return end
        end
    end
    if search then addon.SetRareSignal("search") end
    if not guid then
        local key, now = name or "?", addon.Now()
        if lastAnonymous[key] and now - lastAnonymous[key] < anonymousCooldown then return end
        lastAnonymous[key] = now
    end
    Notify(search and {} or { name = name })
end

function addon.DetectRare(guid, npcID, name, unit, entry)
    if not addon.GetSetting("rareScanning") then return end
    local seen = addon.RareSightings()
    local def = addon.currentInstance
    if entry and entry.rare then
        liveRares[unit] = name or true
        -- Repeated scans of an older rare must not interrupt a new search.
        if unit == "target" and pendingClick then addon.SetRareSignal(npcID) end
        -- Match a name-only sighting with its later readable GUID. Never use a
        -- name as a spawn ID for marking or kill credit.
        seen.named = seen.named or {}
        local previous = seen.named[npcID]
        if not guid and previous then return end
        seen.named[npcID] = guid or true
        if guid then
            local fresh = addon.Remember(seen, guid, 1024)
            if not fresh or previous == true then return end
        end
        addon.SetRareSignal(npcID)
    else
        local search = not entry and def and def.rares and #def.rares > 0
        if not guid or (search and not name) then
            return AlertUnidentified(unit, guid, name, seen, search)
        end
        liveRares[unit] = name or true
        if not addon.Remember(seen, guid, 1024) then return end
    end
    local detection = { guid = guid, npcID = npcID, name = name, timestamp = addon.Now(), unit = unit,
        icon = entry and entry.icon or "Interface\\Icons\\INV_Misc_Head_Dragon_01" }
    addon.char.lastRare = detection
    local s = addon.Session()
    if addon.Running() then s.rares = s.rares + 1 end
    Notify(detection)
    addon.Changed()
end

local function RareByName(def, run, name)
    if not def or not run or not name then return end
    for _, candidate in ipairs(def.rares or {}) do
        if name == candidate.name or name == run.names[candidate.npcID] then return candidate end
    end
end

-- These signals update portraits only. They never award a kill, start a session,
-- or count loot a second time when the personal loot message arrives.
local function DefeatedRare(id, guid)
    local def = addon.currentInstance
    local entry = def and def.byNPC[id]
    if entry and entry.rare then addon.SetBossStatus(id, "defeated", guid) end
end

function addon.ObserveRareKill(_, victim)
    if not addon.currentInstance or not addon.GetSetting("rareScanning") then return end
    local id = addon.NPCID(victim)
    if id then DefeatedRare(id, victim) end
end

function addon.ObserveRareDrop(link)
    local def = addon.currentInstance
    if not def or not def.rareDrops or not addon.GetSetting("rareScanning") then return end
    if not addon.Plain(link) or type(link) ~= "string" then return end
    local itemID = tonumber(link:match("item:(%d+)"))
    local id = itemID and def.rareDrops[itemID]
    if id then DefeatedRare(id) end
end

-- Area loot can return several GUID, quantity pairs for one slot.
local function ObserveSources(livingTarget, ok, ...)
    if not ok then return false end
    local identified = false
    for i = 1, select("#", ...), 2 do
        local guid = select(i, ...)
        local id = addon.NPCID(guid)
        if id then
            identified = true
            -- Pickpocketing a living target can also open a loot window.
            if guid ~= livingTarget then DefeatedRare(id, guid) end
        end
    end
    return identified
end

local function IsDead(unit)
    local dead = addon.Read(UnitIsDead, unit)
    if dead == nil then dead = addon.Read(UnitIsDeadOrGhost, unit) end
    return dead
end

function addon.ObserveRareLoot()
    if not addon.currentInstance or not addon.GetSetting("rareScanning") then return end
    local count = addon.Read(GetNumLootItems)
    if type(count) ~= "number" then return end
    local livingTarget = IsDead("target") == false and addon.Read(UnitGUID, "target")
    for slot = 1, count do
        if not (GetLootSourceInfo and ObserveSources(livingTarget, pcall(GetLootSourceInfo, slot))) then
            addon.ObserveRareDrop(addon.Read(GetLootSlotLink, slot))
        end
    end
end

function addon.ObserveDeadUnit(unit)
    if not addon.currentInstance or not addon.Plain(unit) or type(unit) ~= "string" then return end
    if IsDead(unit) == true then addon.ObserveUnit(unit) end
end

-- Forget only a reused spawn. Remove its old ring slot as well, so eviction
-- of that slot cannot erase a second sighting or kill later in the run.
local function ForgetSpawn(cache, guid)
    if not guid or not cache.seen[guid] then return end
    cache.seen[guid] = nil
    for slot, key in pairs(cache.order) do
        if key == guid then cache.order[slot] = nil; break end
    end
end

local function ReopenRare(run, id, state, guid)
    local seen = addon.RareSightings()
    local previous = state.guid or (seen.named and seen.named[id])
    if type(previous) ~= "string" then previous = nil end
    if seen.named then seen.named[id] = nil end
    -- A hidden sighting must not remove the previous corpse's death record.
    ForgetSpawn(seen, guid)
    ForgetSpawn(run.deaths, guid)
    run.bosses[id] = { status = "alive", timestamp = addon.Now(),
        previousGUID = guid ~= previous and previous or nil }
end

function addon.ObserveUnit(unit)
    if not addon.Plain(unit) or type(unit) ~= "string" then return end
    -- Scan only inside a supported instance.
    if not addon.currentInstance then liveRares[unit] = nil; return end
    local guid = addon.Read(UnitGUID, unit)
    local id = addon.NPCID(guid)
    if type(guid) == "string" and guid:match("^Player%-") then liveRares[unit] = nil; return end
    local name = addon.Read(UnitName, unit)
    if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then name = nil end
    local def, run = addon.currentInstance, addon.char.run
    local entry = def and def.byNPC[id]
    local classification = addon.Read(UnitClassification, unit)
    local classified = classification == "rare" or classification == "rareelite"
    if not id then
        guid = nil
        entry = RareByName(def, run, name)
        if not entry and not classified then
            if liveRares[unit] and (classification or addon.Read(UnitExists, unit) == false) then liveRares[unit] = nil end
            return
        end
        if addon.Read(UnitIsPlayer, unit) or addon.Read(UnitPlayerControlled, unit) then return end
        id = entry and entry.npcID
    end
    local dead = IsDead(unit)
    local state = entry and entry.rare and run and run.bosses[id]
    if guid and state and state.previousGUID == guid then
        -- A name-only respawn may later expose the same GUID. Only a
        -- confirmed living target can release that GUID for another kill.
        if state.guid or dead ~= false or unit ~= "target" or
            addon.Read(UnitCanAttack, "player", unit) ~= true then return end
        ForgetSpawn(addon.RareSightings(), guid)
        ForgetSpawn(run.deaths, guid)
        state.previousGUID = nil
    end
    if dead == true then
        liveRares[unit] = nil
        -- A corpse first seen after the fight can update a portrait, but gives no kill credit.
        if guid and addon.observedUnits[guid] then addon.HandleDeath(guid)
        elseif entry then addon.SetBossStatus(id, "defeated", guid) end
        return
    end
    if state and state.status == "defeated" then
        -- A different live spawn is conclusive. For a reused or hidden GUID,
        -- ignore stale death-frame updates and require a live hostile target.
        local different = guid and state.guid and guid ~= state.guid
        if dead ~= false or not addon.GetSetting("rareScanning") or
            (not different and (unit ~= "target" or addon.Now() - state.timestamp < 3 or
                addon.Read(UnitCanAttack, "player", unit) ~= true)) then
            liveRares[unit] = nil
            return
        end
        ReopenRare(run, id, state, guid)
    end
    local rare = classified or (entry and entry.rare)
    if rare then addon.DetectRare(guid, id, name or (entry and entry.name), unit, entry)
    else liveRares[unit] = nil end
    if guid then
        local engaged = addon.Read(UnitAffectingCombat, unit) == true and addon.Read(UnitCanAttack, "player", unit) == true
        addon.observedUnits[guid] = { unit = unit, npcID = id, name = name, seen = addon.Now(), engaged = engaged }
    end
    if entry and run then
        if not addon.GetSetting(entry.rare and "rareScanning" or "bossTracking") then return end
        local old = run.bosses[id]
        local newName = guid and name and run.names[id] ~= name
        if newName then run.names[id] = name end
        if old and old.status == "nearby" and old.guid == guid and not newName then
            old.timestamp = addon.Now()
            return
        end
        addon.SetBossStatus(id, "nearby", guid)
        if addon.RefreshPortraitForUnit then addon.RefreshPortraitForUnit(id, unit, guid) end
    end
end

-- A user click runs /cleartarget and /targetexact. If only classification is
-- readable, require a newly acquired living rare before lighting that button.
function addon.BeginRareClick(button)
    pendingClick = nil
    local run = addon.char.run
    if not addon.currentInstance or not run or
        not addon.GetSetting("rareScanning") or not button.exactName or
        button.instanceID ~= addon.currentInstance.instanceID then return end
    local status, state = addon.BossStatus(button.entry)
    if run.rareSignal ~= "search" and status ~= "defeated" then return end
    pendingClick = { button = button, run = run, changes = addon.targetChanges, defeated = status == "defeated" and state,
        empty = addon.Read(UnitExists, "target") == false }
end

function addon.EndRareClick(button)
    local click = pendingClick
    if not click or click.button ~= button then return end
    local function confirm()
        if pendingClick ~= click then return end
        pendingClick = nil
        if addon.char.run ~= click.run or not addon.currentInstance or not addon.GetSetting("rareScanning") then return end
        if click.defeated then
            if click.run.bosses[button.npcID] ~= click.defeated then return end
        elseif click.run.rareSignal ~= "search" then return end
        if not click.empty and click.changes == addon.targetChanges then return end
        local dead = IsDead("target")
        if addon.Read(UnitExists, "target") ~= true or dead ~= false or
            addon.Read(UnitIsPlayer, "target") or addon.Read(UnitPlayerControlled, "target") then return end
        local guid = addon.Read(UnitGUID, "target")
        local name = addon.Read(UnitName, "target")
        if guid or (name and name ~= "" and name ~= UNKNOWNOBJECT) then
            addon.ObserveUnit("target")
            return
        end
        local class = addon.Read(UnitClassification, "target")
        if class == "rare" or class == "rareelite" then
            if click.defeated then
                if addon.Read(UnitCanAttack, "player", "target") ~= true then return end
                ReopenRare(click.run, button.npcID, click.defeated)
                addon.SetBossStatus(button.npcID, "nearby")
            end
            addon.SetRareSignal(button.npcID)
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.1, confirm) else confirm() end
end

function addon.ScanUnits()
    scansPending = false
    if not addon.currentInstance then liveRares = {}; return end
    for _, unit in ipairs(units) do addon.ObserveUnit(unit) end
    for i = 1, 5 do addon.ObserveUnit("boss" .. i) end
    local count = addon.Read(GetNumGroupMembers) or 0
    local raid = addon.Read(IsInRaid)
    for i = 1, math.min(count, 40) do addon.ObserveUnit((raid and "raid" or "party") .. i .. "target") end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local plates = addon.Read(C_NamePlate.GetNamePlates)
        if type(plates) == "table" then
            for _, plate in ipairs(plates) do addon.ObserveUnit(plate.namePlateUnitToken) end
        end
    end
end

function addon.QueueUnitScan()
    if scansPending then return end
    if C_Timer and C_Timer.After then
        scansPending = true
        C_Timer.After(0.1, addon.ScanUnits)
    else addon.ScanUnits() end
end

function addon.ScannerMaintenance()
    -- Retry when the target event arrived before the client exposed unit data.
    if addon.currentInstance and addon.GetSetting("rareScanning") then addon.ObserveUnit("target") end
    local now = addon.Now()
    if now - lastMaintenance < 10 then return end
    lastMaintenance = now
    local def, run = addon.currentInstance, addon.char.run
    if def and run then
        for _, entry in ipairs(def.rares or {}) do
            local state = run.bosses[entry.npcID]
            if state and not state.guid and state.status == "nearby" and now - state.timestamp > 30 then
                addon.SetBossStatus(entry.npcID, "alive")
            end
        end
    end
    for guid, info in pairs(addon.observedUnits) do
        if now - info.seen > 30 then
            addon.observedUnits[guid] = nil
            local state = def and run and run.bosses[info.npcID]
            if state and state.guid == guid then addon.SetBossStatus(info.npcID, "alive", guid) end
        end
    end
end

function addon.TestRare()
    local detection = { name = "Test rare notification", npcID = 0, timestamp = addon.Now(), icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", test = true }
    addon.PlayRareSound()
    if addon.ShowRareAlert then addon.ShowRareAlert(detection) end
    addon.Print("Test notification. Farming statistics stay unchanged.")
end
