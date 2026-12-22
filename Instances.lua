local _, addon = ...
addon.Instances = {}
local runLimit, windowSeconds = 5, 3600

-- Nova returns hourly and daily counts followed by their oldest timestamps.
-- Use its whole hourly window, including other dungeons and merged visits.
local function NovaAvailability()
    local nova = _G.NIT
    if not addon.Plain(nova) or type(nova) ~= "table" or type(nova.getInstanceLockoutInfo) ~= "function" then return end
    local ok, used, _, oldest = pcall(nova.getInstanceLockoutInfo, nova)
    if not ok or not addon.Plain(used) or type(used) ~= "number" or used < 0 or used % 1 ~= 0 then return end
    if used == 0 then return runLimit end
    local now = addon.Read(GetServerTime)
    if type(now) ~= "number" or not addon.Plain(oldest) or type(oldest) ~= "number" then return end
    local wait = oldest + windowSeconds - now
    if wait > 0 and wait <= windowSeconds then return math.max(0, runLimit - used), wait end
end

function addon.RunAvailability()
    -- Keep the local estimate independent so switching sources never double counts.
    local exits, now = addon.char.runExits, addon.Now()
    while exits[1] and now - exits[1] >= windowSeconds do table.remove(exits, 1) end
    local left, wait = NovaAvailability()
    -- Nova counts the visit in progress. Show it as still available.
    if left ~= nil then return addon.currentInstance and math.min(runLimit, left + 1) or left, runLimit, wait end
    return runLimit - #exits, runLimit, exits[1] and exits[1] + windowSeconds - now
end

local function RecordExit()
    local run, now = addon.char.run, addon.Now()
    if not run or run.instanceID ~= addon.currentInstance.instanceID then return end
    -- Re-entry preserves the run until a confirmed reset or manual New reset.
    if run.exitedAt and now - run.exitedAt < windowSeconds then return end
    run.exitedAt = now
    local exits = addon.char.runExits
    exits[#exits + 1] = now
    if #exits > runLimit then table.remove(exits, 1) end
end

function addon.RegisterInstance(definition)
    assert(definition.instanceID and definition.name and definition.bosses, "Invalid instance definition")
    definition.byNPC, definition.byEncounter = {}, {}
    for order, entry in ipairs(definition.bosses) do
        entry.order = order
        definition.byNPC[entry.npcID] = entry
        if entry.encounterID then definition.byEncounter[entry.encounterID] = entry end
    end
    for _, entry in ipairs(definition.rares or {}) do
        entry.rare = true
        definition.byNPC[entry.npcID] = entry
    end
    addon.Instances[definition.instanceID] = definition
end

function addon.DetectInstance()
    addon.Tick()
    if not GetInstanceInfo then return end
    local ok, name, kind, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
    if not ok or not addon.Plain(instanceID) or not addon.Plain(kind) then return end
    if not addon.Plain(name) or type(name) ~= "string" then name = nil end
    local def
    if not kind or kind == "" then return end
    if kind == "raid" or kind == "party" then
        def = addon.Instances[instanceID]
        if not def and (not instanceID or instanceID == 0) then
            local map = C_Map and addon.Read(C_Map.GetBestMapForUnit, "player")
            for _, candidate in pairs(addon.Instances) do
                if map and map == candidate.mapID then def = candidate; break end
            end
            -- Ignore incomplete zone information during a loading screen.
            if not def and addon.currentInstance then return end
        end
    end
    if name == "" then name = nil end
    if def and name then
        addon.char.instanceNames[def.instanceID] = name
    end
    if addon.currentInstance and addon.currentInstance ~= def then RecordExit() end
    local entering = def and not addon.currentInstance
    addon.currentInstance = def
    addon.layoutDirty = true
    if def then
        local run = addon.char.run
        if not run or run.instanceID ~= def.instanceID then addon.BeginRun("instance entered", def) end
        local s = addon.Session()
        if s then s.instance = name or def.name; s.runSerial = addon.char.run.serial end
        -- The search hint comes from a unit seen earlier. Entering shows only what the scan finds now.
        if entering then addon.SetRareSignal(nil) end
    end
    addon.Changed()
    if addon.UpdateVisibility then addon.UpdateVisibility() end
    if addon.ScanUnits then addon.ScanUnits() end
    if addon.RefreshWindow then addon.RefreshWindow() end
    if entering and addon.AskStart then addon.AskStart() end
end

function addon.HandleResetMessage(message)
    local name = addon.MatchFormat(message, INSTANCE_RESET_SUCCESS)
    if not name then return end
    for id, def in pairs(addon.Instances) do
        if name == def.name or name == addon.char.instanceNames[id] then
            if addon.char.run and addon.char.run.instanceID == id then
                addon.BeginRun("confirmed instance reset", def)
            end
            addon.Changed()
            return
        end
    end
end
