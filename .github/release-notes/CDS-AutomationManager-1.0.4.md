**Get it on [Nexus Mods](https://www.nexusmods.com/cardealersimulator/mods/60)**, or download `LukasMods-CDS-AutomationManager-1.0.4.zip` below. It holds the same six files as the Nexus download, byte for byte, but it's packed differently, so this zip's own sha256 is `531d21e238241589d2f66b8c1aa326ae3fdb961eda799fba542b4f455beeb5fa`.

Bug fixes. No new features.

Needs Car Dealer Simulator on PC (Steam) and an EXPERIMENTAL UE4SS build: the one whose log says `UE4SS - v3.0.1 Beta #0 - Git SHA #44afb36d`, [on Nexus Mods](https://www.nexusmods.com/cardealersimulator/mods/53), the same as Parts Manager. Automation needs the game's Vehicle Platform, which you buy in the game's Store. Copy the `AutomationManager` folder into `<game folder>\CarDealerSimulator\Binaries\Win64\ue4ss\Mods\`, over the old one; your profiles are kept. Install and full details: [Automation Manager guide](https://github.com/lukas-mods/Lukas-Mods/blob/main/guides/car-dealer-simulator/automation-manager.md).

> ⚠️ **Use at Your Own Risk.** Any mod can crash a game or damage a save, so back up your saves first: copy `%LOCALAPPDATA%\CarDealerSimulator\Saved\` somewhere safe. Automation Manager starts real tasks on your cars, takes parts from your storage for the mechanic, and posts real ads.

## 1.0.4 - Profile Fixes

- Cars keep their profile when you load a save. Before, a car that had a profile when you saved could lose it just after the save loaded, so it wasn't posted for sale or sent where its profile said.
- With many profiles, the Profiles tab now puts them on more than one row. Before, profiles past the edge of the panel, and + New, couldn't be clicked.
- Long profile names are shortened on their buttons so the rows fit. The Name box still shows the whole name.
