# Scintilla GT3 — Nordschleife Racing

![GT3 broadcast HUD](docs/mockups/apps_harness/preview_full.png)

A GT3 racing package for **BeamNG.drive** on the Nürburgring Nordschleife
(`gheo_nordschleife_2026`): a survey-driven racecraft layer that drives the
Civetta Scintilla at GT3 pace, a broadcast-style timing HUD, and the offline
toolchain used to calibrate and verify both.

The AI car does **not** use BeamNG's waypoint driving. Steering, throttle and
brake come from a measured model of the car (steering curve, tire peak budget,
downforce), a geometric model of the track (curvature, width, banking, crests,
preferred line), and a battle layer that decides whether to follow, attack or
defend against the cars around it. The game still owns grid staging, physics and
official lap timing.

---

## What's in the box

| Area | What it does |
|---|---|
| **Racecraft** | Deterministic speed governor, corner-phase velocity sequencing from a grip/force budget, multi-corridor line solving (attack, defence, recovery, side-by-side), traction, brake slew and slide power control. |
| **Race control** | Mission start/restart/reload state machine, formation and warm-up launch, rolling countdown, route reload, guarded failure handling. |
| **Broadcast HUD** | BeamNG UI apps sharing one payload (`GT3RaceState` v4) and one theme: tower, timing, relative, leaderboard, track map, ticker, race events, pilot, draft, cluster, crew chief — plus `GT3Shared` for the common tokens and helpers. |
| **Crew chief** | Audio/directive notifications for flags, incidents and pit state. |
| **Telemetry** | Per-vehicle JSONL capture of every plan and decision, including the whole battle layer. |
| **Toolchain** | Surface survey, steering/coast/pace calibration, telemetry analysis, driven-run harness and 80 offline checks. |

---

## Requirements

- **BeamNG.drive** (current release, Windows/Linux)
- **Civetta Scintilla** — base-game vehicle
- **Nürburgring Nordschleife** — `gheo_nordschleife_2026` (Gheo's 2026 level, which supersedes the older `ks_nord` map release)
- **Kagoni's Tyre Simulation v1.5** — `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` (or a newer `1.5.x`)

---

## Install

Three mods are needed: the level, this one and Kagoni's tyre simulation. The grid configurations
(`vehicles/scintilla/sro_gt3_*.pc`) resolve their parts from the base game plus
the GT3 jbeams this repository ships (`vehicles/scintilla/bodywork/*.jbeam`, 38
files), so no separate parts mod is required — `scintilla_gt3.zip` only
duplicates one of those files.

| # | Mod | What breaks without it |
|---|---|---|
| 1 | **Nürburgring Nordschleife 2026** — `levels/Gheo_Nordschleife_2026` (Gheo) | The mission lives at `gameplay/missions/gheo_nordschleife_2026/…`, and the game drops every mission whose first path segment is not an installed level (`Mission '…' has level '…', which is not a known level` in `beamng.log`). Without the level the AI Race list has no entry to build. |
| 2 | **This mod** — `dist/scintillagt3races.zip` | Mission, racecraft Lua, HUD, crew chief. |
| 3 | **Kagoni's Tyre Simulation v1.5** — `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` | The pace layer loads its `lua/vehicle/extensions/auto/luukstyrethermalsandwear.lua`. Without it `nativeGripPlanner.applyTireGrip` falls back to a grip multiplier of 1 and the recorder's tyre channels (`tireTemp`, `tyreConditionPercent`, `appliedGripMultiplier`, the KTS thermal layers) go null, and tyre session and preheat become no-ops: the race still runs, but at the wrong pace and with nothing to measure it by. |

Import all three with **Mod Manager → Add mod**, or put the zips in
`%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\repo\`. Remove any older copy of
this mod first: an old `mods/unpacked` folder and a new zip both mount, and the
stale one wins for every file it still contains.

**Diagnose an install** (reads folders and zips without extracting):

```
python tools/check_install.py                       # this PC's mods folder
python tools/check_install.py <mods> --game <install>
```

It lists the installed mods, the levels they carry, whether
`gheo_nordschleife_2026/aiRace/001-Scintilla` is present and kept, and how many
of the grid configuration's parts resolve. Exit code 1 means the game would not
build the entry.

**Build the package for another PC:**

```
python tools/build_release.py          # -> dist/scintillagt3races.zip
python tools/build_release.py --check  # verify an existing archive
```

The built package is attached to the GitHub releases
(<https://github.com/rukkyowd/beamng-nordschleife-gt3/releases>): at ~532 MB it
cannot live in the repository, because GitHub rejects any file over 100 MB and a
push dies before the transfer starts.

It writes only what the game reads (about 850 files, ~532 MB), with `art/`,
`mod_info/`, `gameplay/`, `levels/`, `lua/`, `settings/`, `ui/` and `vehicles/` at
the archive root, and it refuses to package when a required file is missing — including
`ui/modules/apps/GT3CrewChief/audio/crewchief_en/voicepack.js`, which is
generated by `tools/build_voicepack_js.js` and git-ignored, so a GitHub zip
download of this repository never has crew-chief audio.

Do not zip the repository folder itself. A zip whose root is
`scintillagt3races/` mounts nothing at all, and shipping `docs/`, `tools/` and
`reports/` adds ~1.2 GB the game ignores.

**Publish a release** (the mod and the tyre simulation it needs, as two assets):

```
python tools/publish_release.py             # build, create the tag, upload both zips
python tools/publish_release.py --dry-run   # show the plan, write nothing
python tools/publish_release.py --replace   # overwrite an asset whose content changed
```

The notes are `docs/RELEASE_NOTES.md`. The tool uploads `dist/scintillagt3races.zip`
and Kagoni's `Kagoni_Tyre_Simulation_v150_PUBLIC_HOTFIX2.zip` (the newest copy in
the BeamNG mods folder, or `--tyre-mod <path>`). Both files are needed: without
the tyre simulation the pace layer runs on a grip multiplier of 1.

**Development / unpacked** (how this repository is normally used):

```
%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races\
```

Drop the repository in that folder with the same name. Do not rename the folder
or move `mod_info/` — the mod-manager metadata lives in `mod_info/MEVJ59AKQ/`.
Packed copies do not pick up tool-source changes; use the unpacked install when
working on the AI.

---

## Run the race

The mission is `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla`.
It runs in **all-AI mode**: every car including the player's slot is driven by
the racecraft layer, so the field races each other. For observation runs the
human car can be parked and left unused — the AI field still races, which is how
the calibration and recovery checks are run.

Per-mission data that the AI reads at load time:

| File | Purpose |
|---|---|
| `surface_model.json` | Per-station curvature, width, banking, crest and preferred line for the whole lap. |
| `steering_calibration.json` | Measured steering input → wheel angle curve. |
| `solo_pace_calibration.json`, `coast_calibration.json` | Pace and coast envelopes from the capability reports. |
| `race.race.json`, `racers.vehGroup.json` | Grid, field and race settings. |

Regenerate the surface model with the `gt3SurfaceSurvey` extension after any
track or level change; the AI trusts it absolutely.

---

## How the AI decides

1. **Surface model** — every station carries curvature, road limits and the
   model-verified preferred line. Nothing is guessed from the AI's own position.
2. **Line tracking** (`nativeLineTracking.lua`) — the car pursues the rear axle
   along the surveyed line, not a waypoint ahead of the bumper.
3. **Pace planning** (`raceSoloPlanner.lua`) — forward integration of the
   capability envelope over the next corner, using the tire and downforce force
   budget, to produce a speed ceiling per station.
4. **Racecraft** (`raceSoloBattle.lua`, `raceSoloBattlePath.lua`) — decides the
   mode from the traffic around it: `clear`, `follow`, `hold_lane`, `attack`,
   `defend`, plus lane geometry for side-by-side running. Every candidate lane is
   vetted for road room, grip, traffic clearance and whether it beats simply
   following.
5. **Governor** — the chosen speed cap and lane are handed to the native vehicle
   extensions; the game simulates the rest.

Signals the battle layer uses include the gap and closing speed to the car
ahead, the car behind, flag state, the road width at the ego station and the
tire's spare lateral capacity — not a fixed "attack if close" rule.

---

## Verify a change

Everything offline first:

```
python tools/run_checks.py
```

That runs **80 checks** in one pass — Lua syntax across the AI modules, the
mission/garage state machine, HUD payload contracts, UI app JavaScript syntax,
the layout stacking invariant, the flowgraph sequence matrix, plus the planner
and battle suites (`test_race_solo_*.py`) that drive the real Lua modules the AI
races with. One `PASS`/`FAIL` line per check, exit code 1 if anything fails.

A driven run in the engine:

```
python tools/run_gt3_recovery_check.py --single --standalone-solo --laps 1
```

This stages the production mission, drives a bounded number of laps, and writes a
hashed report under `reports/`. Use it to confirm behaviour the offline checks
cannot see.

Tests are the contract for this project: fix the cause, never skip a check,
weaken an assertion or suppress a type/lint error to make the gate green.

---

## Telemetry

`lua/vehicle/extensions/gt3FullTelemetry.lua` writes one JSONL capture per
vehicle:

```
%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\gt3_fulltelemetry_<run>_veh_<id>.jsonl
```

Frames carry the full decision trail under `standaloneSoloPlanner`, including
`battle{mode, speedCap, gap, constraints, pathCandidates, cornerDecision,
coverRejection, pathRejection, pathBlock, passPhase}`. When reporting an AI
problem, attach the capture and the run id — the numbers in the issue are what
the fixes are measured against, not a description of what "felt" wrong.

---

## Project layout

```
gameplay/     Race mission, grid definitions, surface model and calibrations
lua/          GT3 AI modules (common/gt3), game extensions (ge), vehicle extensions
ui/           BeamNG UI apps — broadcast HUD, cluster, crew chief, race events
vehicles/     Civetta Scintilla GT3 configs, JBeam, skins, controllers
levels/       Nordschleife level configs and assets
tools/        Python/Node toolchain: survey, calibration, analysis, checks
docs/         Engineering state, UI and crew-chief references, TROUBLESHOOTING
mod_info/     BeamNG mod-manager metadata (do not rename)
```

---

## Current state and known limits

This is a working calibration project, not a finished product. `docs/STATE.md`
is the running engineering log; read it before trusting any number below.

- Pace has moved well past the lap this package used to quote. The comparison
  reference is the 7:10.5 calibration lap, **430.464 s**; 441.313 s is 10.85 s
  slower and is history, and the offline steady model is 404.76 s. The best
  clean solo lap is **418.950 s**, every sector quicker than the 422.039 s lap
  it was compared against, with zero off-track samples and +0.229 m minimum
  body margin. Single laps sit under the 420.000 s interim gate, so it is
  reached once rather than established.
- Braking is the measured loss, and neither fix for it is proven. A whole-lap
  census of the 432.950 s field lap shows 94.32 s of applied brake across 137
  applications — 59 under 0.30 s, 38 under 0.15 s, median 0.36 s — which is
  pressure stabbing rather than lifting, and one application starting 0.4 m
  from its corner. The lift ladder recorded zero activations; the brake-entry
  margin retired in all three live attempts before it activated. Carrying speed
  into the banked Karussell is a separate stability failure, not a time loss.
- The battle layer used to be almost inert in a train: in 59,951 captured battle
  frames it ran clear 44.9%, **follow 34.7%**, formation 16.8%, hold-lane 3.1%,
  **attack 0.5%**, **defend 0.0%**. It is no longer inert, and it still does not
  pass. In staged run `20261206T180624Z_66274292` the fastest car closed 40.7 m
  to 0.8 m, spent 5.5 s alongside, committed four passes and was **never ahead
  in 1,238 paired samples**; its rejections were 180
  `insufficient_pass_distance` against 0 `no_exit_advantage`, while the leader
  stayed in `clear` for 1,127 of those samples with a car 0.8 m behind it.
  Extending the runway was tried and reverted (five commitments, ahead in 0 of
  1,397 samples, rejections up from 180 to 244). The pass is now decided by
  predicted arrival time at a corner exit and the straight after it, with
  defence armed by gap and closing rate — verified offline and in fixtures only;
  the staged run that grades it has not been done.
- Known jam source still open: `outside_tracking_envelope` in
  `raceSoloPlanner.lua` can commit a car to a lane that ends in a hard stop
  behind the car ahead. It now costs 2.4 s on a field lap where pre-fix runs
  spent 24.6 s there and left the road, but a stopped car still parks the field
  — 39.20 s under 5 km/h at Hatzenbach in `20261205T080512Z_45824949`.

---

## Docs

- [`docs/STATE.md`](docs/STATE.md) — what the AI currently does, with run-by-run evidence
- [`docs/UI.md`](docs/UI.md) — HUD app suite, theme tokens and layout rules
- [`docs/CREWCHIEF.md`](docs/CREWCHIEF.md) — directive and audio behaviour
- [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md) — common failures
- [`docs/RELEASE_NOTES.md`](docs/RELEASE_NOTES.md) — the text shown on each GitHub release

---

## Author & credits

- **Author**: GamerRukky / Oghenerukevwe Ohworode
- Credits to the BeamNG racing community, the Nordschleife map authors, and
  everyone whose telemetry and reports shaped the calibration.
