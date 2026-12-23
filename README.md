# Zul'Farrak Farmer

A World of Warcraft addon for farming Zul'Farrak on **WoW Forever**. It tracks your farming sessions, values your loot, counts your hourly dungeon resets, and alerts you when a rare spawns.

<p align="center">
  <img src="images/window.png" alt="Main window with collapsed statistics" />
  <img src="images/statistics.png" alt="Main window with farming statistics expanded" />
</p>

## Features

- **Farming sessions.** Time your farm across dungeon resets and loading screens. Gold per hour (GPH) keeps counting while you reset and re-enter.
- **Reset counter.** See how many of your five hourly dungeon resets remain, with a countdown to the next free slot. The counter reads Nova Instance Tracker when it is installed and uses its own estimate otherwise.
- **Loot values.** Every item gets one value: the higher of its vendor price and its expected disenchant value. Totals never add alternative values together.
- **Rare alerts.** A banner and a sound tell you when a Zul'Farrak rare appears. Portraits for Zerillis, Sandarr Dunereaver, and Dustwraith light up, and one click targets the rare and marks it with a skull.
- **History.** Completed sessions are saved, show the loot you got, and can be exported as CSV.
- **Sell button.** At a vendor, **Sell ZF loot** sells the Zul'Farrak items on the addon's list. It keeps an item when its disenchant materials are worth more than the vendor price plus a margin you choose (0%, 5%, or 10%). With **Safe sell** on (the default), one click sells up to 12 items, so you can buy them all back. With EllesmereUI the button is a coin icon next to your last sold item, with the number of items it will sell.
- **FPS button.** Limit your frame rate to 30 with one click and restore it with another. You can hide the button in Settings.

## Install

1. Download the latest release `.zip`.
2. Extract the `ZulFarrakFarmer` folder into `World of Warcraft\_forever_\Interface\AddOns`.
3. Start the game and enable **Zul'Farrak Farmer** in the AddOns list.

Optional addons:

- **Auctionator** supplies material prices for disenchant estimates. Without it, loot uses vendor prices.
- **Nova Instance Tracker** supplies the hourly reset count.

## Use it

1. Type `/zff` to open the window.
2. Select **Start** and farm. Leave and re-enter the dungeon as often as you like.
3. Select **Loot** to see what each item is worth.
4. Select **Stop** to save the session to History.

| Command | Action |
| --- | --- |
| `/zff` | Show or hide the window |
| `/zff start`, `pause`, `stop` | Control the session |
| `/zff reset` | Save the session and start a new one |
| `/zff newrun` | Mark a new dungeon by hand if the game misses the reset message |
| `/zff loot` | Open the Loot window |
| `/zff history` | Open History and CSV export |
| `/zff settings` | Open Settings |
| `/zff fps` | Limit FPS to 30, or restore your earlier limit |
| `/zff test` | Show a test rare alert |
| `/zff help` | List all commands |

`/ffarm` and `/foreverfarm` work too.

### Loot

**Loot** lists your most recent pickups first. Looting the same item again updates its quantity and moves it to the top. Select an item to see its vendor value, its disenchant estimate, and the method the addon chose.

**History** shows the newest sessions first. **View loot** shows up to 100 of the most valuable items from a session, ordered by most recent pickup. Older sessions keep their saved order because they lack pickup times.

![Loot window](images/loot.png)

### Rare scanner

Inside Zul'Farrak, the scanner checks your target, mouseover, nameplates, and group targets. When it finds a rare, it shows a banner and plays a sound. If the client hides the rare's name, the portraits pulse and you click each one to find the match.

- Click a portrait to target that rare. Out of combat, the same click marks it with a skull.
- The addon marks a unit only after it verifies the NPC.
- A red X replaces the glow when the scanner identifies a defeated rare from a death, a corpse, or loot. You can also hover over a corpse to check it. The X stays until a confirmed dungeon reset or **New reset**.
- If WoW hides the loot source, the scanner recognizes two specific equipment drops per rare. Shared loot and a rare classification alone can't identify the portrait.
- The scanner works only inside Zul'Farrak.

## How loot is valued

```text
Enchanter:     value = max(vendor, expected disenchant)
Non-enchanter: value = vendor
Total value  = raw gold + the sum of each item's value
```

**This run** shows the gold you loot inside the dungeon plus the estimated value of the items you collect there. Leaving and re-entering the same dungeon preserves the amount. A confirmed reset or **New reset** clears it. **Total value** covers the entire session, including loot you collect outside.

An asterisk marks an incomplete estimate. Open **Loot** to check for missing prices. If you update during a session, **This run** can only count new earnings. The asterisk for that partial run clears at the next reset.

## Settings

Open **Settings** from the gear menu or with `/zff settings`.

- **Farming** lets you choose how sessions start, set the history limit, preview rare alert sounds, and turn on debug logging.
- **Loot & selling** groups disenchant estimates, profession detection, material prices, **Safe sell**, and the sell margin. If you turn off **Safe sell**, one click sells all eligible items. You can buy back only the last 12.
- **Display** lets you choose a skin, adjust scale and opacity, and control when the window and shortcut buttons appear.
- **Statistics** lets you choose which timers, counters, gold values, and averages appear in the farming window.

## Compatibility

- Built for **WoW Forever**, interface version `16001`.
- Zul'Farrak is the only supported dungeon. New dungeons need a data file and a TOC entry.
- Some behavior depends on what the game client exposes, such as unit names during combat. If an alert or a reset count looks wrong, run `/zff debug target` or `/zff debug api` and include the output in your report.

## License

[GPL-3.0-or-later](LICENSE). The window skin comes from the shared EasyCrafting framework.
