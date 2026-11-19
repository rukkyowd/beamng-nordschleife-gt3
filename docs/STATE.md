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

## Crew Chief & Race Control overhaul (2026-11-16)

- **Priority-aware radio engine**: `gt3CrewChief.lua` now runs a priority-ordered queue (0..100) with preemption (`priority >= 100` or `priority >= playing + 15`), safe audio ducking (only ducks channels whose original volume can be read), high-G gating raised to `1.45` lat / `-1.15` long with 4 deferred slots (2.5s expiry), and exact clip normalization (exact gaps, lap counts, lap times, fuel percentages).
- **Driving modes (`AUTO / DRIVER / PACE`)**: `auto` detects pace testing (player AI controlled) and switches to broadcast mode; `driver` forces full coaching; `broadcast` silences autonomous coaching chatter while keeping race control and radio queries. HUD MODE chip cycles the mode and persists in `localStorage['gt3.crewchief.mode']`.
- **Yellow flag state machine**: `gt3RaceControl.lua` detects stopped cars (< 8 km/h for 3 s continuously, raceTime > 15 s, active racing), publishes `flags.session = 'yellow'`, `flags.local = true`, clamped `flags.sector`, descriptive `flags.text`, and keyed events (`yellow:<carId>:<stopEpisode>`); clears 5 s after cars exceed 15 km/h.
- **Finish time & pilot polling**: `session.finishTime` records player finish time; pilot telemetry polling is limited to focused car + 2 neighbours (max 3 cars/s) and skips finished/inactive sessions.
- **HUD improvements**: Ticker flags preempt 7 s holds immediately; idle ticker reflects current flag state; race events finish card prefers `session.finishTime`, shows once per race, and resets cleanly on race restarts.
- **Race start & screen events refinement**: Eliminated the pitch-black full-screen overlay and giant sweeping panels from the race-start intro so the starting grid, opponent cars, and countdown lights remain 100% visible. Relocated screen wipes (including blue flags) to a compact, non-intrusive 44 px top-center notification pill instead of 90-134 px center-windshield blocks, completely preserving the driver's forward sightline, apex, and braking markers. Blue flag wipe detection requires active blue flag status or real lapping past lap 1.
- **Verification**: 100% pass on all 8 test suites: `test_gt3_crewchief.js` (38), `test_gt3_crewchief_intercom.js` (11), `test_gt3_crewchief_directive.js` (10), `test_gt3_crewchief_lua.js` (12), `test_gt3_racecontrol_lua.js` (12), `test_gt3_hud.js`, `test_gt3_race_ui.js`, and Lua syntax checks.

## Frosted Glass UI & HUD Compaction Overhaul (2026-11-17)

- **Aesthetic Transformation**: Replaced heavy opaque black container boxes (`rgba(7,8,10,.93)`/`.96`) with modern see-through frosted glass (`rgba(12,15,20,.58)` background with `backdrop-filter: blur(12px)` and refined border lines `rgba(255,255,255,.08)`).
- **Legibility in Sunlight**: Introduced dual-layer drop shadows (`text-shadow: 0 1px 3px rgba(0,0,0,.92), 0 0 1px rgba(0,0,0,.95)`) and micro-scrim backgrounds to ensure text remains crisp and readable against bright skies, reflections, and tarmac.
- **Right-Side Cockpit Stack Unification**: Standardized `GT3Timing` (400x144 px), `GT3Draft` (400x44 px), `GT3Relative` (400x168 px), and `GT3Cluster` (400x106 px) to a unified 400 px width. Arranged with exact 6 px vertical gaps for a cohesive cockpit stack.
- **Vertical Compaction & Footprint Slimming**:
  - `GT3Leaderboard`: Compacted from 460x358 px to 420x314 px with 22 px row height (was 26 px), saving 44 px vertical windshield space.
  - `GT3TrackMap`: Slimmed from 260x244 px to 240x220 px with a crisp 168 px SVG circuit map and glowing vector track outline.
  - `GT3CrewChief`: Styled as a frosted glass 240x60 px mini-HUD, docked neatly at `bottom: 246px` directly above the track map.
  - `GT3Ticker`: Slimmed to 600x32 px floating frosted pill at bottom center.
  - `GT3Pilot` & `GT3Tower`: Re-skinned with modern frosted glass tokens and translucent chip borders.
- **Player Row Styling**: Solid opaque player backgrounds replaced by translucent amber glass (`linear-gradient(90deg, rgba(255,77,20,.38), rgba(255,77,20,.18))`) accented with a 3 px solid orange border pip and crisp white text.
- **Layout Synchronisation**: Both `aiRace.uilayout.json` and `aiRaceMission.uilayout.json` updated and synced with the new 400 px cockpit stack, 420 px leaderboard, 240 px track map/crew chief dock, and 600 px ticker pill.
- **Verification**: 100% test pass on all HUD, Crew Chief, and Race Control suites; all Angular app scripts pass Node syntax checks.

## Crew Chief CC4 Integration & Voice Pack Overhaul (2026-11-17)

- **CrewChiefV4 Sound Pack Bridge**: Built `tools/build_crewchief_cc4_bridge.py` to ingest authentic voice clips from local CrewChiefV4 (`Sounds/voice/`), filtering out sweary files, and running them through the 44.1 kHz broadcast radio DSP pipeline (butterworth bandpass, nasal EQ, presence EQ, soft-clipping saturation, dynamic compression, edge trim/fade, speech RMS normalization to -18 dB, and -1 dB peak ceiling). 172 mastered WAV clips written to `audio/crewchief_en/cc4/` with zero runtime CC4 external dependency.
- **Corner Coaching Purge & Authentic Sector Timing**:
  - Purged the synthetic corner-by-corner backseat driver delta calls (`GHOST_DELTA_ZONES` in `gt3CrewChief.lua` that played canned TTS phrases like *"Great exit out of Ex-Muhle"* or *"Nailed the Bergwerk late apex"*).
  - Added 40 authentic CC4 sector timing and pace clips (`sector1_fast`, `sector1_fastest`, `sector1_two_tenths_off_pace`, `sector2_fast`, `sector2_fastest`, `sector2_two_tenths_off_pace`, `sector3_fast`, `sector3_fastest`, `sector3_two_tenths_off_pace`, `sector1_and_2_fastest`, `sector_all_fastest`, `pace_good`, `pace_bad`).
  - Upgraded `pace.sectorDelta` in `app.js` to speak authentic CC4 sector timing deltas (`cc4.sector.*`).
- **Interactive PTT Multi-Tap Overhaul (`gt3_crewchief_talk`)**:
  - **Double Tap (Vitals & Health)**: Completely eliminated the canned robotic line *"All vitals nominal: water 90, brakes and tyres in the green"*. Replaced with authentic CC4 lines: `cc4.dmg.noDamage` (*"Car looks fine, no significant damage"* / *"The car's looking good, no damage"*) when vitals are clear, real water overheating warnings (`phrase.engineHot`), and per-corner puncture / aero damage callouts when damaged.
  - **Single Tap (Race Situation & Real Gap)**: Eliminated fake static numbers (*"gap behind is one point five"*, *"one point two seconds ahead"*). Now speaks actual live position and real decimal gaps ahead (or behind if P1) dynamically constructed from live race telemetry (`P2, gap ahead 1.8` or `P1, gap behind 3.4`).
  - **Triple Tap (Pace & Timing)**: Replaced canned generic lines with authentic CC4 pace lines (`cc4.lap.settingPace`, `cc4.lap.matching`, `cc4.lap.needTenth`, `cc4.lap.needSecond`, `cc4.sector.s1Purple`, `cc4.lap.paceGood`, `cc4.lap.paceBad`).
- **Manifest & Subtitle Synchronization**: Synchronized `manifest.json` and `lines.json` with 172 `cc4.*` entries, mapped with roles (`spotter`, `pace`, `traffic`, `safety`).
- **UI Radio Engine Upgrades (`app.js` v0.4.0)**:
  - `safety.blueFlag`: Randomized pool of 4 CC4 blue flag notifications.
  - `safety.damage`: Per-corner damage router classifying front/rear left/right punctures (`cc4.dmg.*Puncture`), minor/severe aero damage, minor/severe suspension damage, busted brakes, and graceful fallback.
  - `pace.lapQuality`: Evaluates lap time quality vs personal best at every lap completion with delta-based voice coaching (`lessTenthSelf`, `matching`, `goodLap`, `needTenth`, `needSecond`, `needMoreSecond`, `worsening`).
  - `pace.startCall`: Race start quality assessment evaluating position change from grid launch (`goodStart` / `badStart`).
  - `battle.wisdom`: Mid-race pit wall encouragement or urgency based on race progress, leader status, or pace degradation, with `hold` lifecycle revalidation protecting final-lap and post-race periods.
  - `CLIPS_CATALOG`: Extended with CC4 clip pools and exported on the public `GT3CrewChief` API.
- **Lua Spotter Overhaul (`gt3CrewChief.lua`)**:
  - Remapped car overlap calls to CC4 variants (`cc4.spotter.carLeft`, `cc4.spotter.carRight`, `cc4.spotter.threeWideLeft/Right`).
  - Added directional clear calls on overlap departure (`cc4.spotter.clearLeft`, `cc4.spotter.clearRight`, fallback to `cc4.spotter.clear`).
  - Remapped cadence reminders to `cc4.spotter.holdYourLine` (high lateral G) and `cc4.spotter.stillThere` (sustained straight line overlap).
- **Verification**:
  - `test_gt3_crewchief.js`: 48 passed, 0 failed (10 new integration tests).
  - `test_gt3_crewchief_intercom.js`: 11 passed, 0 failed.
  - `test_gt3_crewchief_directive.js`: 10 passed, 0 failed.
  - `test_gt3_crewchief_lua.js`: 12 passed, 0 failed.
  - `test_gt3_racecontrol_lua.js`: 12 passed, 0 failed.
  - `test_gt3_hud.js`: PASS.
  - `test_gt3_race_ui.js`: PASS.
  - `test_gt3_player_identity.py`: PASS.
  - All Angular `app.js` scripts pass Node syntax check without warnings.


