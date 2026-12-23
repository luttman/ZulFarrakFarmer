local _, addon = ...
-- IDs from the installed Forever dungeon journals and QuestieDB. Display IDs
-- address the client portrait renderer. Only NPC IDs identify creatures.
local function Creature(id, displayID, name, label, encounterID, note)
    return {
        npcID = id, displayID = displayID, name = name, label = label,
        encounterID = encounterID, optional = note ~= nil, note = note,
        icon = "Interface\\Icons\\INV_Misc_Head_Troll_01",
    }
end

addon.RegisterInstance({
    instanceID = 209, mapID = 219, areaID = 1176, name = "Zul'Farrak",
    bosses = {
        Creature(8127, 7353, "Antu'sul", "Antu'sul", 595),
        Creature(7272, 6696, "Theka the Martyr", "Theka", 596),
        Creature(7271, 6434, "Witch Doctor Zum'rah", "Zum'rah", 597),
        Creature(7796, 6690, "Nekrum Gutchewer", "Nekrum", 598),
        Creature(7275, 6441, "Shadowpriest Sezz'ziz", "Sezz'ziz", 599),
        Creature(7604, 6433, "Sergeant Bly", "Bly", nil, "Pyramid event"),
        Creature(7795, 6685, "Hydromancer Velratha", "Velratha", 593),
        Creature(7273, 7271, "Gahz'rilla", "Gahz'rilla", 594, "Summon at the gong with the Mallet of Zul'Farrak."),
        Creature(7797, 6687, "Ruuzlu", "Ruuzlu"),
        Creature(7267, 6439, "Chief Ukorz Sandscalp", "Ukorz", 600),
    },
    rares = {
        Creature(10082, 9293, "Zerillis", "Zerillis"),
        Creature(10080, 9291, "Sandarr Dunereaver", "Sandarr"),
        Creature(10081, 9292, "Dustwraith", "Dustwraith"),
    },
    -- Rare-specific equipment only. Shared drops and recipes cannot identify a corpse.
    rareDrops = {
        [12470] = 10082, [274658] = 10082, -- Zerillis
        [274659] = 10080, [274660] = 10080, -- Sandarr Dunereaver
        [12469] = 10081, [12471] = 10081, -- Dustwraith
    },
    -- Items the Sell button may sell at a vendor. Add item IDs here.
    sellItems = {
        [9469] = true, [254038] = true, [1645] = true, [9467] = true, [274639] = true, [254096] = true, [252898] = true, [251398] = true,
        [9478] = true, [252847] = true, [251403] = true, [252871] = true, [254104] = true, [254100] = true, [252843] = true, [248696] = true,
        [9476] = true, [252920] = true, [274654] = true, [4599] = true, [254106] = true, [9640] = true, [251401] = true, [252870] = true,
        [12471] = true, [254102] = true, [254098] = true, [15755] = true, [274657] = true, [252868] = true, [251405] = true, [252867] = true,
        [252921] = true, [9639] = true, [251406] = true, [274638] = true, [9479] = true, [11086] = true, [9477] = true, [254048] = true,
        [274642] = true, [274641] = true, [252918] = true, [251407] = true, [254046] = true, [12469] = true, [252869] = true, [274651] = true,
        [18082] = true, [9641] = true, [252845] = true, [8151] = true, [251400] = true, [274658] = true, [274964] = true, [274655] = true,
        [274652] = true, [252919] = true, [274660] = true, [12470] = true, [274653] = true,
        [9379] = true, [18083] = true, [274643] = true, [274644] = true, [274645] = true,
        [9470] = true, [9473] = true, [9474] = true, [9475] = true, [274646] = true,
        [274647] = true, [274648] = true, [274659] = true,
        [251399] = true, [251402] = true, [251404] = true, [252896] = true,
        [9243] = true, -- Shriveled Heart
    },
    farmingItems = {
        [4338] = "Mageweave Cloth", [8151] = "Flask of Mojo",
        [9523] = "Troll Temper", [9240] = "Mallet of Zul'Farrak",
        [9379] = "Sang'thraze the Deflector", [11086] = "Jang'thraze the Protector",
    },
})
