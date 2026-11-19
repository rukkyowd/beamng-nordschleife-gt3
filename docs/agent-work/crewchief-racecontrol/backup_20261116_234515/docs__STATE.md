# Mod State — Scintilla GT3 Nordschleife Racing

_Last updated: 2026-11-15 (Crew Chief audio path moved to the engine intercom; see docs/CREWCHIEF.md)_

## What this mod is
GT3 Scintilla race mod on the Nordschleife (`gheo_nordschleife_2026`): mission `aiRace/001-Scintilla`
spawns ONE AI racer driven by the native AI engine + custom governor. RaceControl UI app shows live
pilot state. Time-attack today, not a grid race.

## Active code map
- `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua` — mission + sector tunings (1039 pathnodes)
- `lua/vehicle/gt3/nativeAi.lua` — native AI entry (loads `nativeSurface650`, line 29)
- `lua/common/gt3/` — governor modules: coastPlanner, gripPlanner, surface650, surfaceModel (test fixture only), linePlanner, roadGuard, steering, obstacleAwareness, paceEnvelope, raceHealth
- `lua/ge/extensions/gt3RaceControl.lua` — GE-side state publisher for the UI app
- `ui/modules/apps/GT3RaceControl/` — angular app
- `flowEditor/RaceScenario/race.flow.json` — flowgraph
- `reports/surface_model/sources/` — track geometry evidence (collision npz, barriers, ribbon) used to rebuild the offline surface model. **Do not delete.**

## Verified status (from reviews, pre-cleanup)
- Guard v3.1 fixes (gravity-free thrAccel, 1.5s persistence horizon, drag cap 3.5) — verified live.
- v3.2 pace levers deployed 2026-11-11, NOT yet live-verified: late braking (engage 0.55×capability),
  ceiling double-discount removed, braking reserve 0.75→0.85.
- Last measured: 431.8s @ node 972 (v3.1 run), projected ~455s full lap vs 410.25s idealized envelope.
- Known spin family (experimental force budget): Nordkehre node 6 (~85 km/h), Hocheichen node 69 (~112 km/h).

## Verification checklist for the next live run (v3.2)
1. Brake onsets stay low (~31); sub-1.0-req brake samples collapse (was 1017/1734).
2. Corner speeds +~5% in grip-limited sectors; Kallenhard lateral G 0.1–0.4 → 1.0+.
3. No feather-brake trim drag.
4. Lap trending ~415–430s.
5. Watch spins: Nordkehre (6), Hocheichen (69).

## Cleanup history
- 2026-11-11: deleted 12 root backup folders, `scratch/`, `tools/__pycache__`,
  `reports/fulltelemetry` (353MB raw runs), `surface_model_backup`, `surface_model/before_*` snapshots,
  all video/run review frames (kept REVIEW.md + small json), `docs/agent-work` baseline code copies
  (kept all RESULTS/PLAN/CHECKPOINT md). ~943MB → ~389MB.

## Roadmap (agreed 2026-11-11)
1. Live-verify v3.2 pace levers → freeze envelope as opponent-tier reference.
2. Real grid: multi-car AI field with pace tiers, test racecraft paths (draft/pass/side-by-side/defend/blue flag), enable ALL_AI_MODE.
3. Race structure: standing start, laps/formats, pit stops + tire/fuel wear, penalties, qualifying.
4. Presentation: position tower + gaps, flags, sector boards, events feed, standings persistence.
5. Player-drivable mission variant vs AI field.

## Presentation — Broadcast HUD v4 (2026-11-14)

- **11 apps, one payload, one layout.** App suite and payload contract are
  documented in `docs/UI.md`; preview images live in `docs/mockups/apps_harness/`.
- New apps: `GT3Leaderboard` (POS/INT/LAST/GAP/BEST + 40 s position arrows,
  lap-down markers, CMRT-style header) and `GT3Relative` (five cars around the
  player + ABS/TC/map/pit/fuel strip).
- Upgraded: tower (position arrows, lapped markers, sector ticks), timing
  (last/best/current lap, S1-S3, position delta), cluster (race-panel rings,
  shift lights, aids, fuel, limiter), draft (gap trend), ticker (priority
  colours), race events (blue flag, last-lap on the finish card), pilot
  (closed-by-default drawer with race data).
- Data added in v4: `C:recordTiming()` in the mission script (lap + sector
  times, with teleport/short-lap rejection), `interval` per car, session
  `state`/`leaderLap`/`sectorFracs`, per-car `lapFrac`, `fastestLap` block, and
  `electrics.values.gt3PitLimiter` from `gt3PitLimiter.lua`.
- Fixed: all apps shared and mutated one broadcast payload object, so panels
  overwrote each other's gap text; each app now copies its rows.
- Fonts: the v3 `@font-face` blocks pointed at `.woff2` files that never shipped
  (silently falling back to Arial Narrow). The suite now bundles Archivo
  SemiExpanded (SIL OFL) in `ui/modules/apps/GT3Shared/fonts/`.
- Not available and not faked: air/tarmac temperature, tyre compound, brake and
  tyre temperatures (stock thermal apps stay in the layout), DRS / P2P.
- Verification: `docs/UI.md` → harness, screenshots, Lua/JS checks. In-game
  checklist is in the same file (lap timing, arrows, aids, limiter, final lap).

## HUD polish (2026-11-15)

- Leaderboard header no longer renders an empty white chip; top three positions
  are tinted, and `inPit` / `blueFlag` add PIT / BLUE tags on leaderboard, tower
  and relative rows.
- Timing strip shows flag state and lap count; sectors off the personal best are
  amber. Relative adds a position-change flash and 6 s gain/loss arrow, plus
  low/critical fuel colour. Cluster aid chips are always present and draw a fuel
  percentage bar.
- Draft renders a full CLEAN AIR strip when no target exists. Ticker adds a 7 s
  hold bar for real messages. Track map adds a start-line tick and a
  position/gap footer.
- Pilot drawer rebuilt around a focused target, status pills, race strip,
  metrics, actuator bars and explicit standby / no-telemetry states. The harness
  now exercises pit, blue flag, clean air and a scripted battle event.
- Verification: both `tools/test_gt3_hud.js` and `tools/test_gt3_race_ui.js`
  pass; `preview_full.png` refreshed from the harness.

## Crew Chief radio (2026-11-15, audio path fixed 2026-11-15)

- **Audio-only app**: `ui/modules/apps/GT3CrewChief/` consumes the same v4
  payload plus `streams.electrics` / `streams.damage`. No mission or AI changes.
- **Playback is engine-side.** BeamNG's CEF has no audio output (nothing under
  the game's `ui/` tree uses `AudioContext`/`new Audio()`; the game plays UI
  sounds from Lua). The original WebAudio player was scheduled, decoded and
  silent in game — calls fired in the log and the driver heard nothing.
  `lua/ge/extensions/gt3CrewChief.lua` now plays clips with
  `Engine.Audio.intercomPlayPacenote`, the same API the rally co-driver uses.
  The UI keeps the director and sends clip sequences over `bngApi.engineLua`.
- Priority ladder **safety > reliability > strategy > pace > traffic**, with
  safety preemption, 900 ms spacing, 5 calls / 10 s, 4 s queue TTL and
  condition re-validation before speaking (stale calls are dropped).
- Scope cut for this series: no safety car, multi-class, pit or penalty calls.
  Tyre-temperature line says "at temperature" because the mission preheats.
- Voice pack: 58 SAPI-rendered clips in `audio/crewchief_en` (trimmed,
  normalised, manifest); swap a recorded pack by replacing files and running
  `-ManifestOnly`.
- Keybinds: `gt3_crewchief_mute` (clear, no coaching, 20 s),
  `gt3_crewchief_test` (audible radio test), `gt3_crewchief_panel`
  (on-screen diagnostics), `gt3_crewchief_status` (log summary).
- Duplicate directive instances (layout re-applied during mission load) used to
  double every callout; a `GT3CrewChiefOwner` token now keeps one live instance.
- Tests: `tools/test_gt3_crewchief.js` (30), `tools/test_gt3_crewchief_intercom.js`
  (8), `tools/check_lua_syntax.js`. Harness proves the emitted Lua commands.
- Not yet live-verified: WAV acceptance by the intercom decoder and
  `streams.damage` shape. Water temp reads `electrics.watertemp` (verified in
  `gt3Gauges.lua`). See `docs/CREWCHIEF.md`.

