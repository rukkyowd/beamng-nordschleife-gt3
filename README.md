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
| **Toolchain** | Surface survey, steering/coast/pace calibration, telemetry analysis, driven-run harness and 74 offline checks. |

---

## Requirements

- **BeamNG.drive** (current release, Windows/Linux)
- **Civetta Scintilla** — base-game vehicle
- **Nürburgring Nordschleife** — `gheo_nordschleife_2026` (or the `ks_nord` map data it builds on)

---

## Install

**Development / unpacked** (how this repository is normally used):

```
%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races\
```

Drop the repository in that folder with the same name. Do not rename the folder
or move `mod_info/` — the mod-manager metadata lives in `mod_info/MEVJ59AKQ/`.

**Packed**: zip the repository *contents* (not the parent folder) and place the
`.zip` in `mods/repo/`. Packed copies do not pick up tool-source changes; use the
unpacked install when working on the AI.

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

That runs **74 checks** in one pass — Lua syntax across the AI modules, the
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

- The solo controller can lap quickly but is still being tuned: recent runs lose
  time to the reference lap in braking and edge control rather than pace.
- The battle layer used to be almost inert in a train. In 59,951 captured battle
  frames it ran clear 44.9%, **follow 34.7%**, formation 16.8%, hold-lane 3.1%,
  **attack 0.5%**, **defend 0.0%**. Since then the pass sizing for stopped cars,
  the anchored pass lane, an independent defence decision and the corner attack
  lines were reworked, and the trailing car now backs off to a gap where a line
  exists instead of following nose-to-tail. Those changes are verified offline
  and in synthetic sweeps only — they have **not** yet been measured in a driven
  run.
- Known jam source still open: `outside_tracking_envelope` in
  `raceSoloPlanner.lua` can commit a car to a lane that ends in a hard stop
  behind the car ahead.

---

## Docs

- [`docs/STATE.md`](docs/STATE.md) — what the AI currently does, with run-by-run evidence
- [`docs/UI.md`](docs/UI.md) — HUD app suite, theme tokens and layout rules
- [`docs/CREWCHIEF.md`](docs/CREWCHIEF.md) — directive and audio behaviour
- [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md) — common failures

---

## Author & credits

- **Author**: GamerRukky / Oghenerukevwe Ohworode
- Credits to the BeamNG racing community, the Nordschleife map authors, and
  everyone whose telemetry and reports shaped the calibration.
