# Any-Track Pipeline — Generalize the GT3 race factory

Goal: one command that takes a map name and produces a fully working GT3 AI race mission on
ANY track — survey → corridor → racing line → speed envelope → mission scaffold → tunings →
live validation — reusing the existing toolchain instead of hand-running it per track.

## Current state (audit 2026-11-12)

`tools/build_gt3_race_mission.py` already implements the factory skeleton:
`prepare` (in-game geometry export via bundled MCP) → `scaffold` (race.race.json + script.lua +
info.json from the navigation ribbon, curvature-class sectors, resampled pathnodes, 2 start
positions) → `corridor` → `survey` → `final` → `validate`, with `--map/--name/--step` flags.

The runtime Lua tree (`lua/common/gt3/*`, `lua/vehicle/gt3/nativeAi.lua`) is already
map-agnostic — everything map-shaped arrives from the mission via
`ai.loadGt3SurfaceModel` + `race.race.json`. The gaps are in the offline factory and a few
Lua-side constants.

## Phase 1 — Parameterize the hardcoded bits (offline tools)

1. **Drivable material whitelist** — `DRIVABLE={'asph','karussel'}` in
   `tools/gt3_surface_model.py:16` + material asserts in `build_gt3_surface_line.py:125,149`.
   → move into per-track config; seed it from the material survey in `corridor.json`
   (interactive confirm step for new maps).
2. **Mission/level path defaults** — `sync_gt3_node_tunings.py:8`,
   `compile_gt3_surface_runtime.py:11`, `build_gt3_surface_speed.py:13,128`,
   `build_gt3_race_mission.py:49` (TEMPLATES points at the Nords mission).
   → route all through the track config.
3. **Live-geometry filename** — `analyze_fulltelemetry.py:295`
   (`gt3_nordschleife_geometry_live.json`) → derive from map name.
4. **Lap-wrap detection constants** — `validate_gt3_live.py:41` (`>1000 nodes`, `node<10`,
   `>400 s`) → derive from manifest node count + envelope-projected lap time.
5. **Identity colmesh assumption** — `gt3_surface_model.py:46-49` and
   `build_gt3_race_mission.py:473-482` die on non-identity transforms.
   → extend `load_collision()` to honor scene translation/rotation (priority: medium —
   blocks maps whose colmesh isn't identity).

## Phase 2 — Strip Nords heuristics from shared code

6. **`getSectorTuning()` code heuristics** (`script.lua:107-132`): `'Jump'` name match,
   flat-out index ranges 93–117 / 973–1007, curb-zone name lists. → convert to metadata on
   tuning rows (`kind = 'flatout' | 'curb' | 'jump'`) written by the sector generator, so the
   Lua logic reads data, not Nords names.
7. **Kink/crest zone specs** (`script.lua:638`, node ids 119/366/552/266) → Phase 4 detector.
8. **`endNode = 1038`** (`script.lua:1060`) → `#cachedNodes - 1`. Same for template-stamped
   log strings mentioning Nordschleife.
9. **Analyzer heuristics** (`analyze_fulltelemetry.py:216,234,242-244`) → metadata-driven,
   same mechanism as (6).

## Phase 3 — Fill the missing factory stages

10. **N-car staggered grid generator** — scaffold emits only 2 startPositions; the template
    info.json claims 8–32 racers. Generate rows/lateral offsets/yaw from the line tangent at
    the start node, scaled by car footprint.
11. **Capability re-measurement stage** — `final` currently refuses to run without the Nords
    `capability.json`/`capability_evidence.jsonl` copied over (`build_gt3_race_mission.py:645-656`).
    → wire the existing `fit_gt3_*`/probe tools as a proper `capability` stage (per-car,
    reusable across maps — cache by vehicle model+config, not by map).
12. **Closed-loop tuning merge** — `analyze_fulltelemetry.py` writes
    `SECTOR_TUNINGS.proposed.lua` but nothing applies it. → add `apply` step (lupa-based, same
    mechanism as `sync_gt3_node_tunings.py`) with a diff preview + validation-gate requirement.
13. **Auto kink-zone / crest-cap detection** — detect curvature discontinuities + telemetry
    spin/crash clusters from the line and recent runs; emit `gt3KinkZones` specs generically
    (the runtime consumer `nativeGripPlanner.crestCaps` is already generic).
14. **Checkpoint/split verification** — validate `useAsSplit` placement, start/finish gate,
    and per-sector timing on a fresh map before green flag.

## Phase 4 — Orchestrator + acceptance

15. **`tools/run_gt3_any_track.py`** — single CLI: `--map --name --vehicle [--step]` → runs
    prepare → capability → scaffold → corridor → survey → line → speed → compile → validate
    → benchmark, with per-stage resume (skip stages whose output hashes are current) and a
    per-track config file (`tracks/<map>.toml`: materials, spacing, expected lap window,
    vehicle).
16. **Generalize `gt3RaceControl.lua`** — resolve the active GT3 mission dynamically instead
    of `targetMission = 'gheo_nordschleife_2026/aiRace/001-Scintilla'` (`lua/ge/extensions/gt3RaceControl.lua:4,20`).
17. **Acceptance test: a second map end-to-end** — run the full pipeline on a non-Nords map
    (e.g. `gheo_spa_2026` if installed, else any available track). Success = green flag →
    completed lap within envelope-projected time window, no map-identity probe failures,
    telemetry manifest stamped with the new level/mission.

## Non-goals (this round)

- Multi-car racecraft/AI fields (separate roadmap item 2).
- Changing the runtime governor math or `nativeSurface650` schema.
- GUI; CLI only.

## Sequencing

Phase 1+2 are safe, mechanical, and don't touch live behavior — do them first so the factory
stops depending on Nords strings. Phase 3 items 11 and 10 are the blockers for real use on a
new map (final stage + grid). Phase 4 is the deliverable.
