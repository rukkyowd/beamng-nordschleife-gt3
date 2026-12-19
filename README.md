# Scintilla GT3 — Nürburgring 24h Racing

![GT3 broadcast HUD](docs/mockups/apps_harness/preview_full.png)

A GT3 racing overhaul for **BeamNG.drive** on the Nürburgring Nordschleife 24h layout (`gheo_nordschleife_2026`): a survey-driven AI racecraft layer driving the Civetta Scintilla at GT3 pace, a full garage and race-weekend suite, an articulated pit-stop system, a broadcast-style HUD, and an offline calibration/test toolchain.

> **Current development build:** `gt3-20261218-19` (Work in Progress — live validation ongoing)
> **BeamNG Forum Thread:** [Scintilla GT3 Nürburgring Nordschleife AI Race](https://www.beamng.com/threads/scintilla-gt3-nurburgring-nordschleife-ai-race.98781/)

The AI cars do **not** rely on BeamNG's default waypoint driving. Steering, throttle, and brake come from a measured vehicle model (steering curve, tire peak budget, downforce), a geometric surface model of the track (curvature, width, banking, crests, preferred line), and a battle layer that decides whether to follow, attack, defend, or recover against surrounding traffic. The game owns grid staging, physics, and official lap timing.

---

## What's in the box

| Area | What it does |
|---|---|
| **Garage & setup suite** | Tabbed garage menu with **Race setup** (format, laps, AI opponents, skill, rolling grid position), **Car setup** (tyre compound/preheat, fuel, brake bias, TC/ABS, pressures, rear wing), **Race weekend** (modes, classes, weather, day/night clock, recording), and **Pit strategy** (book per-lap fuel, tyre compound, and repair stops). |
| **Pit lane & crew** | 50 km/h speed limiter (`gt3PitLimiter.lua`), painted cyan entry and green exit guidance lines, marked service boxes with offset/brake-now cues, measured air-jack lift, articulated wheel crew & refueling props (`art/shapes/gt3/pitcrew/`), wheel-mesh swap handling (individual and shared axles), repair task, and clear-to-leave release checks. |
| **Race weekend & rules** | Single race, Championship (rounds, drop-lowest, standings), and Career (4 tiers, unlocks) saved under BeamNG `settings/`. Optional mixed **GT3 + Cup** grid (Cup uses a lower-power Scintilla), adaptive AI pace when you drive, flags (green, yellow, FCY, red, blue, chequered), track-limit/contact/pit penalties, and damage levels. |
| **Weather & day/night** | Internal weather model with 3-sector wetness, drying line, and cycle (`gt3WeatherBridge.lua`), plus optional **Dynamic Weather MK 1.2.2** backend for rain visuals and a configurable full-day clock. |
| **Racecraft AI** | Deterministic speed governor, corner-phase velocity sequencing from grip/force budget, multi-corridor line solving (attack, defence, recovery, side-by-side), forward-first rejoin, varied opponent wings, and straight-runway pass checks. |
| **Broadcast HUD** | 14 BeamNG UI apps sharing one payload and theme (`GT3Shared`): `GT3Tower`, `GT3Timing`, `GT3Relative`, `GT3Leaderboard`, `GT3TrackMap`, `GT3Ticker`, `GT3RaceEvents`, `GT3RaceControl`, `GT3Pilot`, `GT3Draft`, `GT3Health`, `GT3Cluster`, and `GT3CrewChief`. |
| **Crew chief** | Audio/directive radio calls for flags, spotter clearances, weather forecasts, incidents, and pit state. |
| **Replay & telemetry** | In-game race recording in JSON chunks with 2D map playback, channel charts, and CSV export (`Replay & data`), plus per-vehicle JSONL decision telemetry (`gt3FullTelemetry.lua`). |
| **Toolchain** | Surface survey, steering/coast/pace calibration, telemetry analysis, driven-run harness, and offline verification checks under `tools/`. |

---

## Requirements

- **BeamNG.drive** (current release, Windows/Linux)
- **Civetta Scintilla** — base-game vehicle
- **Nürburgring Nordschleife 2026** — `gheo_nordschleife_2026` (Gheo's 2026 level, which supersedes the older `ks_nord` map release)
- **Kagoni's Tyre Simulation v1.5** — `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` (or a newer `1.5.x`)
- **Dynamic Weather MK 1.2.2** *(optional)* — enables rain graphics; without it the internal weather fallback still simulates grip/wetness

---

## Install

Three required mods: the level, this one, and Kagoni's tyre simulation. Grid configurations (`vehicles/scintilla/sro_gt3_*.pc`) resolve their parts from the base game plus the GT3 jbeams shipped in `vehicles/scintilla/bodywork/`.

| # | Mod | What breaks without it |
|---|---|---|
| 1 | **Nürburgring Nordschleife 2026** — `levels/Gheo_Nordschleife_2026` (Gheo) | The mission lives at `gameplay/missions/gheo_nordschleife_2026/…`; without the level installed, BeamNG drops the mission entry. |
| 2 | **This mod** — `dist/scintillagt3races.zip` (or unpacked folder) | Mission, racecraft Lua, garage UI, pit crew, HUD, and crew chief. |
| 3 | **Kagoni's Tyre Simulation v1.5** — `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` | Loaded by `nativeGripPlanner.applyTireGrip` and thermal/wear reporting. Without it the pace layer falls back to a grip multiplier of 1 and tyre telemetry goes null. |

Import zips via **Mod Manager → Add mod**, or place them in `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\repo\`. Remove any older copy of this mod first — an old `mods/unpacked` folder and a zip both mount, and the stale one wins for overlapping files.

**Diagnose an install:**

```
python tools/check_install.py                       # this PC's mods folder
python tools/check_install.py <mods> --game <install>
```

**Build a release package:**

```
python tools/build_release.py          # -> dist/scintillagt3races.zip
python tools/build_release.py --check  # verify an existing archive
```

Built packages are attached to [GitHub Releases](https://github.com/rukkyowd/beamng-nordschleife-gt3/releases) (the archive is ~532 MB, above GitHub's 100 MB git file limit). Do not zip the repository root directly — `art/`, `gameplay/`, `levels/`, `lua/`, `mod_info/`, `settings/`, `ui/`, and `vehicles/` must sit at the zip root. Note that `ui/modules/apps/GT3CrewChief/audio/*/voicepack.js` is git-ignored and generated by `tools/build_voicepack_js.js` during packaging.

**Development / unpacked:**

```
%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races\
```

Keep the folder name unchanged and do not rename or move `mod_info/MEVJ59AKQ/`.

---

## Run the race

Open **Scintilla GT3 Races** from the mission menu on `gheo_nordschleife_2026` (`gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla`).

From the garage you can:
- Configure format, laps, AI opponents (up to 12), skill, and rolling grid position in **Race setup**
- Tune tyres, preheat, fuel, brake bias, TC/ABS, cold pressures, and rear wing in **Car setup**
- Switch competition mode (Single race / Championship / Career), toggle **GT3 + Cup**, Adaptive AI, race recording, weather, and full-day clock minutes in **Race weekend**
- Book per-lap stops (+fuel, compound, repair) in **Pit strategy** and adjust remaining stops on track

Championships, career progress, weather settings, and replay chunks are saved under BeamNG's `settings/` folder. Drive yourself (`Who drives = You`) to score season points, unlock career events, and trigger adaptive AI pace.

Per-mission data read by the AI at load time:

| File | Purpose |
|---|---|
| `surface_model.json` | Per-station curvature, width, banking, crest, and preferred line for the full lap. |
| `steering_calibration.json` | Measured steering input → wheel angle curve. |
| `solo_pace_calibration.json`, `coast_calibration.json` | Pace and coast envelopes from capability reports. |
| `race.race.json`, `racers.vehGroup.json` | Grid, field, and racer definitions. |

---

## How the AI decides

1. **Surface model** (`nativeSurface650.lua`, `nativeSurfaceModel.lua`) — surveyed curvature, road limits, and preferred line per station. Build 19 adds endpoint and same-generation projection caching to reduce repeated spline work.
2. **Line tracking** (`nativeLineTracking.lua`) — pursues the rear axle along the surveyed line instead of a fixed bumper waypoint.
3. **Pace planning** (`raceSoloPlanner.lua`) — forward integration of the grip/downforce capability envelope into a per-station speed ceiling, including straight-runway pass previews (`observedLeadSpeedMps`).
4. **Racecraft** (`raceSoloBattle.lua`, `raceSoloBattlePath.lua`, `raceTraffic.lua`) — selects `clear`, `follow`, `hold_lane`, `attack`, `defend`, or recovery/rejoin behavior using road width, spare tire capacity, flag state, gaps, and closing rates.
5. **Pit & weekend controllers** (`pitDirector.lua`, `pitLane.lua`, `pitPresentation.lua`, `pitSchedule.lua`, `warmupDirector.lua`, `raceWeekend.lua`, `weekendRules.lua`) — manage warm-up rotation, pit lane speed limiting, box alignment, articulated crew animation, service verification, and weekend rules.
6. **Governor** — hands the chosen speed cap, steering, and aids to the native vehicle extensions (`lua/vehicle/gt3/nativeAi.lua`, `weekendCar.lua`).

---

## Verify a change

Offline checks:

```
python tools/run_checks.py
```

Runs Lua syntax checks, mission/garage state-machine tests, HUD payload contracts, UI JavaScript syntax checks, layout invariants, flowgraph checks, and the planner/battle suites (`test_race_solo_*.py`).

Engine recovery run:

```
python tools/run_gt3_recovery_check.py --single --standalone-solo --laps 1
```

Writes a hashed report under `reports/` to confirm in-engine behavior beyond offline tests.

---

## Telemetry

`lua/vehicle/extensions/gt3FullTelemetry.lua` writes per-vehicle JSONL captures:

```
%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\gt3_fulltelemetry_<run>_veh_<id>.jsonl
```

When reporting an AI or pit issue, attach the capture or overhaul JSON report from `settings/gt3-overhaul-*.json` along with the build tag (`gt3-20261218-19`).

---

## Project layout

```
art/          Pit bay, banner, air-jack, and articulated pit-crew meshes
flowEditor/   Legacy Flowgraph race scenario nodes
gameplay/     Race mission, grid definitions, surface model, and calibrations
levels/       Nordschleife level configs and assets
lua/          GT3 AI/pit/weekend modules (common/gt3), GE and vehicle extensions
mod_info/     BeamNG mod-manager metadata (do not rename)
scripts/      Mod bootstrap script (modScript.lua)
settings/     Input maps and UI app layouts
ui/           14 BeamNG UI apps — broadcast HUD, cluster, crew chief, race events
vehicles/     Civetta Scintilla GT3 configs, JBeam, skins, controllers
tools/        Python/Node toolchain: survey, calibration, analysis, checks
docs/         Engineering state, UI and crew-chief references, troubleshooting
OVERHAUL_*.md Detailed overhaul reports, build history, and test logs
MISSION_*.md  Mission gate reports and baseline history
```

---

## Current state and known limits

This is an active work-in-progress build. See [`OVERHAUL_REPORT.md`](OVERHAUL_REPORT.md), [`OVERHAUL_STATE.md`](OVERHAUL_STATE.md), and [`docs/STATE.md`](docs/STATE.md) for full run-by-run evidence.

- **Build 19 (`gt3-20261218-19`, live validation pending):** Added endpoint and same-generation projection caching in `nativeSurface650.lua`. Offline back-to-back benchmark reduced per-step surface cost by **13.2%** mean (`18.33 ms → 15.92 ms` under Fengari; LuaJIT ratios need live confirmation) with identical checksums across all 9 test pairs.
- **Build 18 (`gt3-20261218-18`):** Fixed `passPreviewDistanceM` in `raceSoloPlanner.lua` to measure remaining straight distance from `battle.observedLeadSpeedMps` in every profile so AI cars initiate passes earlier on long straights and hold back on short ones (verified offline in `holdback.lua`).
- **Build 17:** Improved shared-axle rim/tyre mesh hiding in `pitPresentation.lua` (`wheelMapping` modes `shared`, `individual`, `no_vehicle_data`) and adjusted pit docking target in `pitLane.lua`.
- **Build 16 live pit check:** 3 confirmed AI stops (`~27.5–29.1 s` stationary), parking errors ~0.20–0.23 m longitudinal / ~0.14 m lateral / `1.1–1.2°` yaw, measured air-jack peak `~0.152 m` (`hubPeakM ~0.132 m`), fuel/tyre/repair verified.
- **Known WIP limits:**
  - **Performance:** Multi-car fields (especially 6–12 AI) with full vehicle Lua and HUD remain CPU-heavy; optimization is ongoing.
  - **Pit crew visuals:** Wheel prop swap timing/sync and shared-mesh wheel overlap are still being polished visually in-game.
  - **AI & pace:** Historical baseline gates (`A2` close gaps/DNFs, `D1` frame time p95, braking pressure stabbing, and `outside_tracking_envelope` holds) still need fresh live Build 19 multi-lap runs.
  - **Weather & classes:** No dedicated wet tyre compound yet; Cup class is a power-limited Scintilla; Dynamic Weather MK backend and 2D replay/CSV parity need broader live testing.
  - **Pre-existing external logs:** Duplicate Scintilla input action warnings and older car DDS format warnings appear in `beamng.log`.

---

## Docs

- [`OVERHAUL_REPORT.md`](OVERHAUL_REPORT.md) — latest build notes (Build 19), live validation checklist, and pit-system results
- [`OVERHAUL_STATE.md`](OVERHAUL_STATE.md) — full overhaul change history
- [`docs/STATE.md`](docs/STATE.md) — historical AI pace and battle evidence
- [`docs/UI.md`](docs/UI.md) — HUD app suite, theme tokens, and layout rules
- [`docs/CREWCHIEF.md`](docs/CREWCHIEF.md) — directive and audio behaviour
- [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md) — common failures
- [`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md) — GitHub release notes

---

## Author & credits

- **Author:** GamerRukky / Oghenerukevwe Ohworode
- **Gamergull** — G.A.R.S. base features
- **Exchy** — Scintilla GT3 racing parts
- **Kirbyguy** — original Nordschleife map work
- **Gheo** — Nürburgring Nordschleife 2026 map
- Credits to the BeamNG racing community and everyone whose telemetry, testing, and feedback shaped the mod.
