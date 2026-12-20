local _, addon = ...
addon.profession = { known = false, reason = "Not checked" }

function addon.DetectProfession()
    local spellBook = C_SpellBook or {}
    local known = addon.Read(spellBook.ContainsAnyDisenchantSpell)
    if known == nil then known = addon.Read(spellBook.IsSpellKnown or IsSpellKnown, 13262) end
    local info = C_SkillInfo and addon.Read(C_SkillInfo.GetSkillLineInfoByID, 333)
    local rank = type(info) == "table" and addon.Plain(info.rank) and info.rank or nil
    addon.profession = { known = known == true, rank = rank, reason = known == nil and "Profession API unavailable" or (known and "Disenchant spell known" or "Disenchant spell not known") }
    if addon.Session() then addon.RevalueLoot() end
    addon.Changed()
end

function addon.CanDisenchant(item)
    if not addon.GetSetting("disenchant") then return false, "Disabled" end
    local known = addon.profession.known
    if not addon.GetSetting("autoEnchanting") then known = addon.GetSetting("manualEnchanter") end
    if not known then return false, "Character cannot disenchant" end
    if item.classID ~= 2 and item.classID ~= 4 then return false, "Not armor or a weapon" end
    if not item.quality or item.quality < 2 or item.quality > 4 or not item.level then return false, "Unsupported item quality or level" end
    local slots = { INVTYPE_HEAD = true, INVTYPE_NECK = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true,
        INVTYPE_ROBE = true, INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true,
        INVTYPE_HAND = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true, INVTYPE_CLOAK = true,
        INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true,
        INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
    if not slots[item.equipLoc] or item.classID == 2 and item.subclassID == 20 then
        return false, "Item type cannot be disenchanted"
    end
    -- Vanilla rules require the spell, not the later expansion skill gates.
    -- Do not apply unverified TBC skill formulas to Forever. Keep the initial
    -- model within the original-content item-level range.
    if item.level > 65 then return false, "Forever disenchant rules above item level 65 are unverified" end
    return true
end
