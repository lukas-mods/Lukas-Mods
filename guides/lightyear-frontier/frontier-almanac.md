# Frontier Almanac — Guide

**Lightyear Frontier · v1.0.0 · by Luka's Mods**

What to water, what's ready and what to plant next. Frontier Almanac reads your farm and keeps a side panel on screen while you play, and its F2 menu holds every seed you have and still need, and a plan for your next planting. This page is the full reference. The short version is on [the mod's Nexus page](https://www.nexusmods.com/lightyearfrontier/mods/77).

- [Requirements](#requirements)
- [Install](#install)
- [Check That It Loaded](#check-that-it-loaded)
- [Keys](#keys)
- [Everything It Does](#everything-it-does)
- [What It Doesn't Do](#what-it-doesnt-do)
- [Uninstall](#uninstall)
- [Report a Bug / Request a Feature](#report-a-bug--request-a-feature)

## Requirements

- Lightyear Frontier on PC, the Steam version. Tested on game build 27294923, single player only.
- UE4SS v4.0.0 (the mod loader). Tested with the build whose log says `UE4SS - v4.0.0 - Git SHA #30afe5ff`: [the one on Nexus Mods](https://www.nexusmods.com/lightyearfrontier/mods/76). With Vortex, it's installed for you (see [Install](#install)).

> ⚠️ **Back up your saves.** Frontier Almanac only reads, but any mod can crash a game. Copy `%LOCALAPPDATA%\FarMech\Saved\SaveGames\` somewhere safe before you install it.

## Install

### With Vortex

1. Install our [Lightyear Frontier Vortex Extension](https://www.nexusmods.com/site/mods/2686).
2. In Vortex, open **Games** and click **+ Add game** on Lightyear Frontier (under **New games detected**). If Vortex didn't find the game, use **+ Manual add** under **All supported games**.
3. Drag this mod's zip onto Vortex's Mods page and enable it. Vortex puts it in the right folder, and installs UE4SS for you if it's missing.

### By Hand

1. Install UE4SS v4.0.0, if you don't already have it for another mod. It goes in `<game folder>\FarMech\Binaries\Win64\`, so that `dwmapi.dll` and the `ue4ss\` folder sit next to `FarMech-Win64-Shipping.exe`.
2. Copy the `FrontierAlmanac` folder from this mod's zip into the game's UE4SS Mods folder, so that you have

   ```
   <game folder>\FarMech\Binaries\Win64\ue4ss\Mods\FrontierAlmanac\enabled.txt
   ```

   `enabled.txt` is what turns the mod on.

## Check That It Loaded

The game starting proves nothing. Open `<game folder>\FarMech\Binaries\Win64\ue4ss\UE4SS.log`. It should contain:

```
Mod 'FrontierAlmanac' has enabled.txt, starting mod.
[FrontierAlmanac] loaded 1.0.0
```

In the game, load your save and press F2: the menu's header shows "Frontier Almanac" and "Version 1.0.0".

## Keys

F2 opens and closes the menu, and Esc closes it too. F3 shows or hides the side panel.

The side panel hides while a game menu is open, and while you're away from your farm (the game's own farm area), on foot or in the mech. Away from your farm, F3 shows it for 10 seconds.

## Everything It Does

The F2 menu has four tabs: "Seeds", "Layout", "Settings" and "Help". "Help" explains each part in the game.

### The Side Panel

It sits at the right of the screen while you play, with one row per patch: its crop, the yield on that soil, the days to harvest, and which rows still need water. Harvest days assume you water every day; a missed day adds one.

Right after you load a save, the side panel and the F2 pages say "Reading your farm..." until the mod has read your mounds: up to about a minute on a big farm.

A Plantable Pot shows as a pot ("Wheat Pot", "Empty Pot"), not as a stray mound.

Under the patches, "Seeds to Replant" lists the seeds you still need to make or splice for your next planting, with the same counts as the "Seeds" tab.

### The Mound Card

Look at a mound to see its crop, soil, harvest and water, what to plant next in its patch ("Plant Next"), and which crops get High Yield or Mutated on that soil. Only seeds you've discovered are listed.

After a harvest, a mound's soil becomes the type of the crop you just harvested, so each crop decides which crops get High Yield or Mutated there next. A spliced seed makes its crop Mutated even where the soil wouldn't, and a Mutated crop's harvest gives its Mutated item as well as the normal one.

### The Seeds Tab

One row per crop:

| Column | What it counts |
|---|---|
| Carried | Seeds you carry. |
| In Storage | Seeds in your storage. |
| On Ground | Every seed lying on the ground, spliced ones included. |
| Extracting | Seeds your Seed Extractors are still making. Finished seeds move to "In Storage" or "On Ground", and are counted where they land. |
| Spliced | Spliced seeds you carry and store. |
| Being Spliced | Spliced seeds your Seed Splicers are still making. |
| Mounds | Mounds of that crop, and how many are empty. |
| To Fill | Seeds needed for the patches the "Layout" tab picks for that crop next. |
| To Make | How many more seeds that takes. Seeds being extracted count toward it. |
| Crops Needed | How many crops to put in a Seed Extractor for "To Make", at 2 seeds a crop. A Mutated crop makes 3, so you may need fewer. |
| To Splice | Spliced seeds those patches could use, less the ones you have or are splicing. |
| Replants | How many times the seeds you have could replant that crop's next patches. Spliced seeds don't count. |

Spliced seeds are optional: "To Fill" and "To Make" never count them.

### The Layout Tab

Your farm drawn from above, how many patches to have, and what each patch grows next.

- Each patch's next crop is the quickest-growing crop that gets your goal's bonus on its soil. If one of those crops hasn't been planted for about 10 in-game days, it goes first. Two patches can grow the same crop.
- "Goal" sets what the suggestions aim for: "High Yield", "Mutated" or "Deliveries". "Deliveries" plans patches for the crops the Delivery Cannon's next delivery asks for, less what you've put in, carry and store. A table lists each of those crops with how many "Normal" and "Mutated" it still needs.
- The recommended patch size is how many mounds your Seed Shooter locks on to, including any Lock-on Targets on it. With no Seed Shooter built yet, the headline starts "No Seed Shooter yet: you plant each mound by hand. Recommended patch: 9 mounds (3x3)."
- "Auto", "Patches" or "Field" sets how your farm is read; "Auto" picks for you.

They're only suggestions: plant any size and layout you like.

After its first read, the "Layout" tab catches up with changes by itself within about 15 seconds. "Refresh" reads every mound at once instead.

### The Settings Tab

Turn the side panel and the mound card on or off, and choose what the side panel shows. Your settings apply to all your saves.

## What It Doesn't Do

- It only reads. It never changes your game or your save. Its own files stay in its own folder: `settings.txt`, a `memory-<World>.txt` for each farm it has seen, and any bug reports.
- It only suggests. Nothing is planted, watered or harvested for you.

## Uninstall

With Vortex, disable or remove it on the Mods page. By hand, delete the `FrontierAlmanac` folder from `ue4ss\Mods\`. Your save is untouched either way.

## Report a Bug / Request a Feature

Press F2, then "Report a Bug". It saves a report file, shows it in Explorer and opens our bug form on GitHub: drag the file into the form and send it. "Request a Feature" opens the feature form. GitHub needs a free account. You can also use the Bugs tab on the Nexus page.
