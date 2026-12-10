Installable GT3 package for the Nordschleife: the mission, racecraft Lua, broadcast HUD and crew chief, with `art/`, `mod_info/`, `gameplay/`, `levels/`, `lua/`, `settings/`, `ui/` and `vehicles/` at the archive root.

**Install**

1. Import **both** zips below with **Mod Manager -> Add mod**, or put them in `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\repo\`.
   - `scintillagt3races.zip` - this mod.
   - `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` - the tyre simulation the pace layer loads. Without it the grip multiplier stays at 1, tyre temperature and wear channels go null, and tyre session and preheat do nothing: the race still runs, at the wrong pace.
2. Install the level it needs: **Nuerburgring Nordschleife 2026** (`levels/Gheo_Nordschleife_2026`). The game drops any mission whose level is not installed (`has level '...', which is not a known level`), which is why the AI Race list can stay empty.
3. Remove any older copy of this mod from `mods/unpacked` and `mods/repo`; the last mounted copy wins.

No separate GT3 parts mod is needed: the grid configurations resolve their parts from the base game plus the 38 GT3 jbeams in this package.

**In this build**

- **12 AI opponents and the player: 13 cars.** The whole field starts on the start straight behind the start line, on 12 `Racer Start` slots and the `Player Start` slot, 15 m to 20 m apart, not on the old curve.
- **Warm-up uses the race grid.** The session seats the AI on those slots before it records the warm-up grid, so the field no longer launches from the old curve spawns and crashes.
- **The bay loads on a clean install.** The prefab (`deco_bay_v2.prefab`) ships in the mission folder and its shapes, textures and materials ship under `art/`, so the signs, cabinets and wheels load outside the unpacked folder.
- Five laps, rolling start from the garage, GT3 HUD apps, crew-chief voice pack.

**Check an install:** `python tools/check_install.py <mods folder> --game <install folder>` prints the mounted mods, their levels, whether the mission survives the level gate, and whether the tyre simulation is present.

**Credits**

- **Kagoni** - Tyre Simulation v1.5 (AGPL-3.0, license kept inside its zip). Redistributed unchanged as an install asset.
- **Gheo** - Nordschleife 2026 level, installed separately.
- **Gamergull** - extra features for the G.A.R.S. race scenarios.
- **Exchy** - Scintilla GT3 racing parts.
- **Kirbyguy** - Nordschleife map.
