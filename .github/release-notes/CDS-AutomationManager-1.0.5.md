**Get it on [Nexus Mods](https://www.nexusmods.com/cardealersimulator/mods/60)**, or download `LukasMods-CDS-AutomationManager-1.0.5.zip` below. It holds the same six files as the Nexus download, byte for byte, but it's packed differently, so this zip's own sha256 is `a31587577e2c6f316710bc5ff619f2f3c538c54924693772259024f62d1cd794`.

Bug fixes. No new features. If your game has Hotfix #296 (December 9) or later, mechanic jobs need this version.

Needs Car Dealer Simulator on PC (Steam) and an EXPERIMENTAL UE4SS build: the one whose log says `UE4SS - v3.0.1 Beta #0 - Git SHA #44afb36d`, [on Nexus Mods](https://www.nexusmods.com/cardealersimulator/mods/53), the same as Parts Manager. Automation needs the game's Vehicle Platform, which you buy in the game's Store. Copy the `AutomationManager` folder into `<game folder>\CarDealerSimulator\Binaries\Win64\ue4ss\Mods\`, over the old one; your profiles are kept. Install and full details: [Automation Manager guide](https://github.com/lukas-mods/Lukas-Mods/blob/main/guides/car-dealer-simulator/automation-manager.md).

> ⚠️ **Use at Your Own Risk.** Any mod can crash a game or damage a save, so back up your saves first: copy `%LOCALAPPDATA%\CarDealerSimulator\Saved\` somewhere safe. Automation Manager starts real tasks on your cars, takes parts from your storage for the mechanic, and posts real ads.

## 1.0.5 - Game Update Fixes

- Mechanic jobs work again. Since the game's Hotfix #296 (December 9), cars on a Replace, Disassemble or Custom profile got no task.
- Reset Car puts each part back once. Since the game's Hotfix #296, it could put back more parts than the job had taken.
- Cars painted or tuned at the Tuning Garage, and cars with Custom paint, skip the Paint Booth.
- The Off Rider Plateau shows its own photo in Automation Manager.
- The Phantom Regal shows its own photo in Automation Manager.
- The app's icon on the office computer now sits in the top row, clear of the power button.
- The colour legend under the Board's map no longer flickers.
- The Board's map stays put: selecting cars, opening a profile list, a status message or a platform-line change no longer pushes it down.
