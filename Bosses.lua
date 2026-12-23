local _, addon = ...
addon.observedUnits = {}
addon.pendingKills = {}

function addon.BossStatus(entry)
    local run = addon.char and addon.char.run
    local state = run and run.bosses[entry.npcID]
    return state and state.status or "unknown", state
end

function addon.SetBossStatus(npcID, status, guid)
    local run, def = addon.char.run, addon.currentInstance
    if not run or not def then return end
    local entry = def.byNPC[npcID]
    if not entry then return end
    local old = run.bosses[npcID]
    -- Autostart needs the kill even though encounter tracking is off.
    if status == "defeated" and not entry.rare and not addon.Session() and (not old or old.status ~= "defeated") then
        addon.pendingKills[npcID] = addon.Now()
    end
    if not addon.GetSetting(entry.rare and "rareScanning" or "bossTracking") then return end
    if old and old.status == "defeated" and (entry.rare or status ~= "defeated") then return end
    run.bosses[npcID] = { status = status, timestamp = addon.Now(), guid = guid }
    -- A previously identified rare can die while the player searches for another.
    if entry.rare and status == "defeated" and (run.rareSignal == npcID or (run.rareSignal == "search" and not old)) then
        addon.SetRareSignal(nil)
    end
    if not entry.rare and status == "defeated" and (not old or old.status ~= "defeated") then
        local s = addon.Session()
        if addon.Running() and not s.bossKeys[npcID] then s.bosses = s.bosses + 1; s.bossKeys[npcID] = true end
    end
    if def.exclusiveGroupsVerified and entry.exclusive and status ~= "unknown" and status ~= "unavailable" then
        for _, other in ipairs(def.bosses) do
            if other.npcID ~= npcID and other.exclusive == entry.exclusive then
                local previous = run.bosses[other.npcID]
                if not previous or previous.status == "unknown" then
                    run.bosses[other.npcID] = { status = "unavailable", timestamp = addon.Now() }
                end
            end
        end
    end
    if addon.RefreshBossState then addon.RefreshBossState(npcID) end
    addon.Changed()
end

function addon.HandleDeath(guid)
    local id = addon.NPCID(guid)
    if not id then return end -- Never branch on or store a secret GUID.
    local run = addon.currentInstance and addon.char.run
    if run then
        if not addon.Remember(run.deaths, guid, 4096) then return end
        addon.SetBossStatus(id, "defeated", guid)
    end
    local s = addon.Session()
    -- In a supported instance this counts exposed NPC deaths, not kill credit.
    -- Outside, count only units observed to be attackable and engaged by you.
    local observed = addon.observedUnits[guid]
    -- Dungeon deaths already use the run cache. A new copy can reuse a GUID.
    if addon.Running() and (run or (observed and observed.engaged and addon.Remember(s.deaths, guid, 4096))) then
        s.mobs = s.mobs + 1
        addon.Changed()
    end
end

function addon.CombatLogEvent()
    if not CombatLogGetCurrentEventInfo then return end
    local ok, _, kind, _, _, _, _, _, guid = pcall(CombatLogGetCurrentEventInfo)
    if not ok or not addon.Plain(kind) then return end
    if kind == "UNIT_DIED" then addon.HandleDeath(guid) end
end

function addon.MarkVerified(button, quiet)
    if addon.InCombat() then
        if not quiet then addon.Print("Skull marking is available out of combat.") end
        return false
    end
    local guid = addon.Read(UnitGUID, "target")
    local id = addon.NPCID(guid)
    if not id or id ~= button.npcID then return false end
    if button.entry and button.entry.rare then
        local _, state = addon.BossStatus(button.entry)
        if not state or state.status == "defeated" or state.guid ~= guid then return false end
    end
    if button.expectedGUID and guid ~= button.expectedGUID then return false end
    if SetRaidTarget then
        local ok = pcall(SetRaidTarget, "target", 8)
        return ok
    end
    return false
end

function addon.ConfigureTargetButton(button, entry, name, guid)
    if addon.InCombat() then addon.bindingsPending = true; return end
    button.npcID, button.expectedGUID = entry.npcID, guid
    -- Clear an old target before targetexact, then validate the resulting NPC
    -- before marking. A failed name lookup must never mark an unrelated target.
    name = name or entry.name
    local locale = GetLocale and GetLocale() or "enUS"
    local observedName = addon.char.run and addon.char.run.names[entry.npcID]
    if observedName then name = observedName end
    if locale ~= "enUS" and locale ~= "enGB" and not observedName and not guid then name = nil end
    if name and (name:find("[\r\n/]") or #name > 110) then name = nil end
    button.exactName = name
    for _, click in ipairs({ "1", "2" }) do
        button:SetAttribute("type" .. click, name and "macro" or nil)
        button:SetAttribute("macrotext" .. click, name and ("/cleartarget\n/targetexact " .. name) or nil)
    end
end

function addon.NewTargetButton(parent, entry, size)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button:SetFrameLevel(parent:GetFrameLevel() + 3)
    button:SetSize(size, size)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    if entry.rare then
        button:SetScript("PreClick", function(self, mouse, down)
            if not down and (mouse == "LeftButton" or mouse == "RightButton") then addon.BeginRareClick(self) end
        end)
    end
    button:SetScript("PostClick", function(self, mouse, down)
        if entry.rare and not down then addon.EndRareClick(self) end
        -- Both buttons target. A left click in combat targets without a message.
        if not down and (mouse == "LeftButton" or mouse == "RightButton") then
            addon.MarkVerified(self, mouse == "LeftButton")
        end
    end)
    addon.ConfigureTargetButton(button, entry)
    return button
end
