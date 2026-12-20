local _, addon = ...
local cap = "30"

local function Get(name)
    local ok, value = pcall(GetCVar, name)
    if ok and type(value) == "string" then return value end
end

local function Set(name, value) return (pcall(SetCVar, name, value)) end

-- Active only while the saved value exists and the cap is still in place. If you
-- changed the limit yourself, the next press saves that value instead.
function addon.FPSLimited()
    return addon.db and addon.db.fpsRestore ~= nil and Get("maxFPS") == cap
end

function addon.ToggleFPS()
    local saved = addon.db.fpsRestore
    if saved and Get("maxFPS") == cap then
        if not Set("maxFPS", saved.fps) then addon.Print("The client refused to restore the FPS limit."); return end
        if saved.use then Set("useMaxFPS", saved.use) end
        addon.db.fpsRestore = nil
        addon.Print("FPS limit restored to " .. (saved.fps == "0" and "unlimited" or saved.fps) .. ".")
        return
    end
    local current = Get("maxFPS")
    if not current then addon.Print("This client does not expose an FPS limit."); return end
    local use = Get("useMaxFPS")
    if not Set("maxFPS", cap) then addon.Print("The client refused to set the FPS limit."); return end
    -- Some clients ignore the number unless this switch is on. Restore it later.
    if use then Set("useMaxFPS", "1") end
    addon.db.fpsRestore = { fps = current, use = use }
    addon.Print("FPS limited to " .. cap .. ". Use it again to restore " .. (current == "0" and "unlimited" or current) .. ".")
end
