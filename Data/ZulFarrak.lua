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
    farmingItems = {
        [4338] = "Mageweave Cloth", [8151] = "Flask of Mojo",
        [9523] = "Troll Temper", [9240] = "Mallet of Zul'Farrak",
        [9379] = "Sang'thraze the Deflector", [11086] = "Jang'thraze the Protector",
    },
})
