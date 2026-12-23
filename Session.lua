local _, addon = ...
local lastTick

function addon.Session() return addon.char and addon.char.session end
function addon.Running() local s = addon.Session(); return s and s.state == "running" end

function addon.Tick()
    local now, s = addon.Now(), addon.Session()
    -- Loading screens can suppress updates for several seconds. RestoreSession
    -- establishes a fresh baseline on login so offline time stays excluded.
    local delta = lastTick and math.max(0, now - lastTick) or 0
    lastTick = now
    if s and s.state == "running" then
        s.duration = s.duration + delta
        local run = addon.char.run
        -- Only the per-dungeon average needs a split. Include the walk out to
        -- reset, but never start a second split while waiting outside to enter.
        if run and s.runSerial == run.serial and (addon.currentInstance or run.duration > 0) then
            run.duration = run.duration + delta
        end
    end
    if s then s.checkpoint = now end
end

function addon.StartSession()
    local s = addon.Session()
    if s then
        if s.state ~= "running" then addon.Tick(); s.state = "running" end
        addon.UpdateVisibility(true)
        addon.Changed()
        return
    end
    local first, surname = UnitName("player")
    if not addon.Plain(first) or type(first) ~= "string" then first = "Unknown" end
    if not addon.Plain(surname) then surname = nil end
    s = {
        state = "running", started = addon.Now(), duration = 0,
        character = first .. (surname and surname ~= "" and (" " .. surname) or ""),
        instance = addon.currentInstance and addon.currentInstance.name or "Open world",
        runs = 0, runDuration = 0, runGold = 0, runOverflow = 0,
        mobs = 0, items = 0, rawGold = 0,
        bosses = 0, rares = 0, loot = {}, lootTypes = 0, overflow = 0,
        bossKeys = {}, deaths = addon.Cache(),
        baseTotals = { vendor = 0, disenchant = 0, auction = 0, optimized = 0 },
    }
    lastTick = s.started
    addon.char.session = s
    addon.UpdateVisibility(true)
    addon.Tick()
    if addon.currentInstance then
        if not addon.char.run then addon.BeginRun("session start") end
        s.runSerial = addon.char.run.serial
    end
    addon.RevalueLoot()
    addon.Changed()
end

function addon.PauseSession()
    local s = addon.Session()
    if s then addon.Tick(); s.state = "paused"; addon.Changed() end
end

function addon.FinishRun()
    local s, run = addon.Session(), addon.char.run
    if not s or not run or run.duration <= 0 or s.runSerial ~= run.serial then return end
    s.runs, s.runDuration = s.runs + 1, s.runDuration + run.duration
    s.runSerial = nil
end

function addon.BeginRun(reason, definition)
    addon.Tick()
    addon.FinishRun()
    local def = definition or addon.currentInstance
    if not def then return end
    addon.char.serial = (addon.char.serial or 0) + 1
    addon.char.run = {
        instanceID = def.instanceID, serial = addon.char.serial,
        started = addon.Now(), duration = 0, bosses = {}, names = {},
        deaths = addon.Cache(), rareSeen = addon.Cache(), reason = reason,
    }
    local s = addon.Session()
    if s then
        s.instance, s.runSerial = def.name, addon.char.run.serial
        addon.ResetRunEarnings(s)
        s.bossKeys = {}
    end
    addon.ResetRunScanner()
    addon.pendingKills = {}
    addon.Changed()
end

function addon.NewRun()
    local def = addon.currentInstance or (addon.char.run and addon.Instances[addon.char.run.instanceID])
    if not def then addon.Print("Enter a supported instance first."); return end
    addon.BeginRun("manual reset", def)
    addon.Print("Encounter status resets. This does not reset the game instance.")
end

function addon.StopSession()
    if not addon.Session() then return end
    addon.Tick()
    addon.SaveHistory()
    addon.char.session = nil
    addon.UpdateVisibility()
    -- Session totals and encounter progress are independent. Resetting statistics
    -- must not claim that a raid lockout or its bosses have reset.
    if addon.char.run then addon.char.run.duration = 0 end
    addon.Changed()
end

function addon.ResetSession()
    addon.StopSession()
    addon.StartSession()
end

function addon.RestoreSession()
    lastTick = addon.Now() -- Offline time never inflates farming time.
    local s = addon.Session()
    -- Retire unsupported encounter state without resetting loot, timers or history.
    if addon.char.run and not addon.Instances[addon.char.run.instanceID] then
        addon.FinishRun()
        addon.char.run = nil
        if s then
            s.runSerial, s.bossKeys = nil, {}
            addon.ResetRunEarnings(s)
        end
    end
    if s then
        if s.runGold == nil then
            -- Older saves have no record of which run earned each item or coin.
            addon.ResetRunEarnings(s)
            if s.runSerial and (s.items > 0 or s.rawGold > 0) then s.runPartial = true end
        end
        addon.RevalueLoot()
        addon.Changed()
    end
end

function addon.SessionMetrics()
    local s = addon.Session()
    if not s then return { duration = 0, completedRuns = 0, runValue = 0, total = 0, gph = 0, averageGold = 0, averageDuration = 0 } end
    local total = s.rawGold + (s.totals and s.totals.optimized or 0)
    local active = addon.char.run and s.runSerial == addon.char.run.serial and addon.char.run.duration > 0
    local count = s.runs + (active and 1 or 0)
    return {
        duration = s.duration, completedRuns = s.runs,
        runValue = s.runGold + s.runTotals.optimized,
        runIncomplete = s.runPartial or s.runTotals.missing > 0 or s.runTotals.uncertain > 0,
        total = total, gph = s.duration > 0 and total * 3600 / s.duration or 0,
        averageGold = count > 0 and total / count or 0,
        averageDuration = s.runs > 0 and s.runDuration / s.runs or 0, runs = count,
    }
end
