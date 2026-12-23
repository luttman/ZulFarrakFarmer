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
    -- A corpse or loot window for the previous spawn can still be visible.
    if entry.rare and status == "defeated" and guid and old and old.previousGUID == guid then return end
    run.bosses[npcID] = { status = status, timestamp = addon.Now(), guid = guid }
    if entry.rare and old and status ~= "defeated" and guid ~= old.previousGUID then
        run.bosses[npcID].previousGUID = old.previousGUID
    end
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

-- Only a registered rare in the current instance can request a marker.
-- The old target is cleared by the macro. Never use it to identify a new one.
local function RareMarkBlock(button)
    local def, run = addon.currentInstance, addon.char.run
    if addon.InCombat() then return "in combat" end
    if not def or not run or def.instanceID ~= button.instanceID or run.instanceID ~= def.instanceID
        or def.byNPC[button.npcID] ~= button.entry then return "outside instance" end
    if not button.exactName then return "no localized name" end
    if button.exactName ~= (run.names[button.npcID] or button.entry.name) then return "name changed" end
    if not addon.GetSetting("rareScanning") then return "scanner disabled" end
    local status, state = addon.BossStatus(button.entry)
    -- A cross describes the last kill. The exact-name macro can find a
    -- respawn in the same run and its nodead condition skips the corpse.
    -- Reject a readable conflict if this rare is already selected. An
    -- unrelated selection must not prevent the exact lookup in the macro.
    local guid = addon.Read(UnitGUID, "target")
    local id = addon.NPCID(guid)
    if status ~= "defeated" and id == button.npcID and state and state.guid and state.guid ~= guid then return "different spawn" end
    if addon.Read(UnitName, "target") == button.exactName then
        if addon.Read(UnitIsPlayer, "target") or addon.Read(UnitPlayerControlled, "target") then return "player or pet" end
        if guid and id ~= button.npcID then return "different NPC" end
    end
end

local function RareClick(button, mouse)
    addon.BeginRareClick(button)
    local reason = RareMarkBlock(button)
    addon.lastMark = { name = button.entry.name, reason = reason }
    if addon.InCombat() then return end
    -- Run all three commands in one normal secure action. WoW performs the
    -- exact name check even when addon code cannot read the target's GUID.
    local macro = button.targetMacro
    if not reason then macro = macro .. "\n/tm [nocombat,exists,harm,nodead] !8" end
    button:SetAttribute(mouse == "LeftButton" and "macrotext1" or "macrotext2", macro)
end

function addon.ConfigureTargetButton(button, entry, name, guid)
    if addon.InCombat() then addon.bindingsPending = true; return end
    button.npcID, button.expectedGUID = entry.npcID, guid
    -- A failed exact lookup must leave no target for the marker command.
    name = name or entry.name
    local locale = GetLocale and GetLocale() or "enUS"
    local observedName = addon.char.run and addon.char.run.names[entry.npcID]
    if observedName then name = observedName end
    if locale ~= "enUS" and locale ~= "enGB" and not observedName and not guid then name = nil end
    if name and (name == "" or name:find("[\r\n/;%[%]]") or #name > 110) then name = nil end
    button.exactName = name
    button.targetMacro = name and ("/cleartarget\n/targetexact " .. name) or nil
    for _, click in ipairs({ "1", "2" }) do
        button:SetAttribute("type" .. click, name and "macro" or nil)
        button:SetAttribute("macrotext" .. click, button.targetMacro)
    end
end

function addon.NewTargetButton(parent, entry, size)
    local button = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button:SetFrameLevel(parent:GetFrameLevel() + 3)
    button:SetSize(size, size)
    addon.ConfigureTargetButton(button, entry)
    if entry.rare then
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetAttribute("useOnKeyDown", false)
        button:SetScript("PreClick", RareClick)
        button:SetScript("PostClick", function(self, mouse)
            if not addon.InCombat() then
                self:SetAttribute(mouse == "LeftButton" and "macrotext1" or "macrotext2", self.targetMacro)
            end
            addon.EndRareClick(self)
        end)
        return button
    end
    -- Boss portraits require the numeric NPC ID before the release action.
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("pressAndHoldAction", true)
    button:SetAttribute("marker", 8)
    button:SetAttribute("action", "set")
    local press
    button:SetScript("PreClick", function(self, mouse, down)
        if mouse ~= "LeftButton" and mouse ~= "RightButton" then return end
        if down then
            press = nil
            if addon.InCombat() or not self.exactName or not addon.currentInstance or
                self.instanceID ~= addon.currentInstance.instanceID then return end
            press = { mouse = mouse, run = addon.char.run, guid = self.expectedGUID }
            return
        end
        local click = press
        press = nil
        if not click or click.mouse ~= mouse or addon.InCombat() or not addon.currentInstance or
            click.run ~= addon.char.run or self.instanceID ~= addon.currentInstance.instanceID then return end
        local guid = addon.Read(UnitGUID, "target")
        local dead = addon.Read(UnitIsDead, "target")
        if dead == nil then dead = addon.Read(UnitIsDeadOrGhost, "target") end
        if addon.NPCID(guid) == self.npcID and (not click.guid or click.guid == guid) and dead == false then
            self:SetAttribute("typerelease", "raidtarget")
        end
    end)
    button:SetScript("PostClick", function(self, mouse, down)
        if not down and not addon.InCombat() then self:SetAttribute("typerelease", nil) end
    end)
    return button
end
