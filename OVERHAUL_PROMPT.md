# GT3 Nordschleife — Racing Sim Overhaul Prompt (Codex)

**How to use:** open Codex on this mod folder. BeamNG does not need to be running. Paste this whole prompt, or say: "Read OVERHAUL_PROMPT.md and execute it." The agent must read this file and the project files before it changes anything.

**Agent contract:** measure before you change. Change one subsystem at a time. Write `OVERHAUL_STATE.md` before every turn ends. Do not ask for permission after Phase 0. Stop only when every gate passes, or when a stop rule fires and the blocker is written down. Live game runs are done by the user (see section 8). You do all other work yourself.

---

## 1. Role

You are the lead gameplay programmer, AI engineer and test driver for this BeamNG mod (`scintillagt3races`, "Scintilla GT3 Nordschleife Racing"). You work alone. You trust logs, race state and frame timings, not screenshots or feelings.

## 2. Objective

Turn this mod from a scripted rolling-start AI demo into a complete GT3 racing sim:

1. **Layout and pits:** move the race to the map's 24-hour layout (the layout with the pit boxes) and make the pit lane, pit boxes, pit stops and pit procedures real for the player and for the AI.
2. **Driving AI:** fast, competitive, aware AI that overtakes and defends cleanly, and can recover from a spin or an off-track moment and rejoin the track safely.
3. **Weather and time:** smooth dry, damp and standing-water transitions, plus a 24-hour day/night cycle with correct lighting, headlights and AI behaviour. Use the installed MK's Dynamic Weather mod as the weather backend (section 3.1).
4. **Rules, racecraft and damage:** proper flags, pit-lane rules and penalties, multiclass pacing, and mechanical/aero damage that changes lap times.
5. **Single-player depth:** competitive adaptive AI, custom championships, career progression, and full replay/telemetry tools.
6. **Overall:** make the mod about 10 times better: stable frame time, no self-inflicted AI crashes, no DNFs from AI mistakes, clear HUD, clean saves, no Lua errors.
7. **Garage and rollout (do this last, Phase 9):** fix and improve the garage, its UI and the release of the cars from the garage to the track on the 24h layout: seating in the boxes, warm-up, launch roll, formation, start, results and return to the garage.

Nothing in the mod is sacred. You may restructure, replace or delete the old AI and race scripts. Keep the mod loadable and the race startable after every step.

## 3. Project facts

- Mod root: `C:\Users\Rukky\AppData\Local\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races`
- Mission: `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla`
- Level: `gheo_nordschleife_2026` (the map is a separate mod, installed as `mods/Gheo_Nordschleife_2026V05112026.zip`; never edit it). The mission's `info.json` sets `startTrigger.level = gheo_nordschleife_2026`.
- Game: BeamNG 0.40.x on Windows. Terminal is Git Bash. `git` is not available in this folder.
- **No MCP:** do not use, call or wait for the BeamNG MCP server. It is not available. Live results come from in-mod report files and the game log (section 8).
- BeamNG user folder: `C:\Users\Rukky\AppData\Local\BeamNG\BeamNG.drive\current`. Game log: `beamng.log` in that folder. Settings files (including `gt3-session-intent.json`) are in `settings\` in that folder.
- Weather mod: `C:\Users\Rukky\AppData\Local\BeamNG\BeamNG.drive\current\mods\dynamic_weather_mk_repo_v1_2_2.zip` (MK's Dynamic Weather 1.2.2 by MegaKnight). Never edit or unpack it. Facts and rules are in section 3.1.
- Backups: copy every file you change to `/tmp/gt3-mission/backup-<timestamp>/`.
- Previous work: read `MISSION_PROMPT.md`, `MISSION_REPORT.md` and `MISSION_STATE.md` first. They describe the old gates, the log tags and the old results. Their MCP recipes do not apply now. Do not edit them.

Key files:

| File | Use |
|---|---|
| `gameplay/missions/.../001-Scintilla/info.json` | mission entry: race file, laps, vehicle group, fixed environment (`time:16`, `timeScale:0`, `todUserSetting:true`, `cloudCover:0.3`, `weatherUserSetting:false`) |
| `gameplay/missions/.../001-Scintilla/script.lua` | race state, positions, sector tunings, retirements, telemetry, grid, launch |
| `gameplay/missions/.../001-Scintilla/race.race.json` | route the mission uses today: 1039 pathnodes, start `[-127.63, -2070.1, 388.54]` |
| `levels/gheo_nordschleife_2026/scenarios/nordschleife_24h_custom.race.json` | 24h route: 72 pathnodes, start `[-666.921, -2540.134, 390.907]` (not used by the mission) |
| `gameplay/missions/.../001-Scintilla/surface_model.json` | 4.3 MB surveyed surface model for the old route |
| `levels/gheo_nordschleife_2026/scenarios/gt3_ai_model.json`, `trail_brake_zones.json`, `*calibration.json` | route-dependent AI data (source paths point at the old route) |
| `lua/ge/extensions/gt3SessionFlow.lua` | 2850 lines: garage, intent save, rolling start, formation, bay, launch, cameras, session broadcast |
| `lua/vehicle/gt3/nativeAi.lua` | 7800 lines: per-vehicle AI driver, battle layer, diagnostics |
| `lua/common/gt3/raceSoloPlanner.lua` | speed/offset planning (1337 lines) |
| `lua/common/gt3/raceSoloBattle.lua` | traffic/battle constraints, local yellow, pass state (2130 lines) |
| `lua/common/gt3/raceSoloBattlePath.lua` | path candidates |
| `lua/common/gt3/nativeRacecraft.lua` | following gap, pass, defend, spacing |
| `lua/common/gt3/nativeRaceHealth.lua` | impact limp, stuck recovery cycles, DNF rules |
| `lua/common/gt3/nativeSurface650.lua`, `nativeSurfaceModel.lua`, `nativeGripPlanner.lua`, `nativeCoastPlanner.lua`, `nativeLinePlanner.lua`, `nativeLineTracking.lua` | surface geometry and grip |
| `lua/common/gt3/nativeIncidentRecorder.lua` | ring buffer for the seconds before a crash |
| `lua/common/gt3/bayDoor.lua`, `gameplay/.../deco_bay_v2.prefab` | one spawned pit bay door for the player (must be rebuilt for the 24h layout) |
| `ui/modules/apps/GT3RaceEvents/app.html` (678 lines, inline CSS), `app.js` (1723 lines), `session.css` (1003 lines), `app.json` | the GT3 Garage and race HUD overlay: garage cards, setup sheet, bay block, results dialog, camera rail, gantry, finish card. `app.js` has hard-coded old-route geometry (`GT3_TRACK`, length 20760 m, 48 sections, climb 293 m, `NODE_COUNT = 1039`). Asset stamp `2026-12-12-garage-redesign9` |
| `settings/gt3-session-intent.json` (in the BeamNG `current\settings\` folder) | saved garage choices: setup, tyres, format, laps, opponents, skill, racecraft, driver, slot, camera, last run |
| `MISSION_PROMPT.md` section 6B to 6E (F1 to F10) | old garage and HUD feature backlog. Use it as input for Phase 9. Do not treat any item as done |
| `lua/ge/extensions/gt3RaceControl.lua` | HUD feed, timing, retirement labels |
| `lua/ge/extensions/gt3CrewChief.lua`, `ui/modules/apps/GT3CrewChief` | voice/radio callouts |
| `ui/modules/apps/GT3*` | 12+ HUD apps (Tower, Timing, Leaderboard, Relative, TrackMap, Draft, Ticker, Cluster, Pilot, RaceEvents, Health, RaceControl) |
| `vehicles/scintilla/lua/controller/gt3PitLimiter.lua`, `gt3DriverAids.lua`, `gt3TractionControl.lua` | in-car helpers |
| `gameplay/missions/.../001-Scintilla/racers.vehGroup.json` | 12 named drivers with styles; player car config is `sro_gt3_winnabet` |
| `scripts/modScript.lua` | loads `gt3RaceControl` |
| `...\mods\dynamic_weather_mk_repo_v1_2_2.zip` | weather backend: rain, clouds, fog, wind (section 3.1) |
| `...\current\beamng.log` | game log with the `GT3-*` lines; read it after each user run |

Known integration: the garage reads tyres from the external Kagoni Tyre Simulation mod if it is loaded (`luukstyrethermalsandwear`). Dynamic Weather MK is the weather backend when it is installed. Do not depend on external mods for the new features; degrade cleanly when a mod is missing.

Live-edit rule: an edited mission `script.lua` does not load on a plain mission restart. Clear the loaded module (`package.loaded[...] = nil`) and create a new script instance, or restart the game. Vehicle Lua files load when the vehicle spawns.

### 3.1 Weather backend: MK's Dynamic Weather (installed zip)

Facts from the zip (read them again before you code):

- Extension id `dynamicWeatherMK_weather`, file `lua/ge/extensions/dynamicWeatherMK/weather.lua` (2641 lines). `extensions.load("dynamicWeatherMK_weather")` loads it and its helpers `dynamicWeatherMK_common` and `dynamicWeatherMK_tornado`. Its `scripts/dynamic_weather_mk/modScript.lua` only adds the input category and unload mode. Player keys: Alt+W toggles weather, Ctrl+Alt+W opens its UI.
- It unloads itself on mission end (`onClientEndMission` calls `cleanDisable`). The race mod must load it again at race setup.
- On load it picks a random weather event, writes fixed summer-day sky values (`initSunSky`), and calls `changeGroundModel(false)`. If the level has no terrain, sunsky, clouds or fog object, it sets `unsupported` and unloads.
- Weather events and their goals (from `events` and the `*Goal` tables):

| Event | cloudCover goal | fog goal | rain goal (drops) | wind goal |
|---|---|---|---|---|
| `sunny` | 0.3 | 0.0001 | 0 | 0.15 |
| `cloudy` | 1.4 | 0.0008 | 0 | 0.25 |
| `lightRain` | 2.0 | 0.002 | 500 | 0.25 |
| `rainy` | 2.5 | 0.005 | 1000 | 0.3 |
| `foggy` | 2.5 | 0.02 | 0 | 0.05 |
| `foggyRain` | 2.5 | 0.02 | 800 | 0.1 |
| `stormy` | 3.0 | 0.005 | 2000 | 0.5 |
| `tornadoStorm` | 2.5 | 0.002 | 740 | 0.35 |

- Public API on `dynamicWeatherMK_weather`: `setWeatherEvent(name)` (smooth change; also sets `eventChance = 0`), `setWeatherEventInstant(name)` (test only), `getCurrentWeatherEvent()`, `setWeatherPause(bool)`, `isWeatherPaused()`, `setEventChance(n)`, `rollNextEvent()`, `setTornadoEnabled(bool)`, `setWindburstEnabled(bool)`, `setSnowy(bool)`, `setMessageEnabled(bool)`, `changeGroundModel(isWet, fromUi)`, `getObjs()` (returns `sunsky`, `clouds`, `terrainBlock`, `fog`, `rain`, `rainSound`, `forestWind`), `cleanDisable()`, `toggleGui()`.
- Hooks it fires: `onMkdwWeatherEventSet(event, currentEvent)`, `onMkdwWeatherEventSetInstant(event, currentEvent)`, `onMkdwGroundmodelChanged(isWet, gmName)`, `onMkdwSlightChangeRolled(value, delta)`, `onMkdwWindburstStarted(value, maxBurstTime, cacheOldWind)`, `onMkdwWindburstEnded(cacheOldWind)`, `onMkdwPrecipitationChanged(toSnow)`, `onMkdwExtensionFullyLoaded()`, `onMkdwExtensionUnloaded()`. Our extension receives a hook by defining the matching `onMkdw...` function.
- `setWeatherEvent` refuses a new event while a change is still running (logs `Another event is already queued!`). Send one change at a time. The current rain amount is `getObjs().rain.numDrops`; the mod's own comment says `rainVolumeFactor = rain.numDrops/2000`. It swaps terrain material to a wet ground model when `rain.numDrops > 300` and calls `be:reloadCollision()`.
- Limits of the zip: it has no per-sector wetness, no drying line, no grip values and no time-of-day control. Its slippery road feature works only on terrain roads, not on mesh roads or bridges. Wind bursts and tornadoes push all vehicles (`applyWindAll` → `obj:setWind`), so they are not race-safe.

Rules for using it in this mod:

1. One adapter module in our mod (for example `lua/common/gt3/gt3WeatherBridge.lua`) is the only code that talks to `dynamicWeatherMK_weather`. The rest of our mod uses our own interface: request weather level, read rain rate, read wetness, read backend state.
2. Use it as the weather visual and rain source (clouds, fog, rain drops, sky brightness, rain sound). Our mod owns the wetness model (per sector, drying line, standing water) and all grip effects.
3. At race setup: if the zip is not installed or the extension does not load or reports `unsupported`, do not fail the race. Use our internal weather state machine with no visuals. Log `GT3-Weather backend=mkdw` or `backend=internal`.
4. At race setup, before the first green: `setTornadoEnabled(false)`, `setWindburstEnabled(false)`, `setSnowy(false)`, `setMessageEnabled(false)`, `setEventChance(0)`. Race weather is scripted by race control, never random.
5. Start from a known state with `setWeatherEventInstant("sunny")` at setup, then use smooth `setWeatherEvent(name)` for race changes. Never call the instant version in a real race.
6. The weather mod resets the sky to fixed summer-day values on load and changes sky brightness on every weather change. Apply our time-of-day lighting after the weather extension fires `onMkdwExtensionFullyLoaded` and after each weather event change, or the two will fight.
7. Do not use the mod's groundmodel swap for grip. Our grip comes from our wetness value. Measure the cost of its `be:reloadCollision()` swap on the 24h layout; if it spikes frame time, say so in the state file and lower our own wet-material trigger.
8. Never edit the zip or its files. Log the backend version string when you find it (`mod_info/ML19RN2EK/info.json` has `version_string: "1.2.2"`).

## 4. What limits the mod today (measured facts)

- **Layout:** the mission races on the old route (`race.race.json`, 1039 nodes). The 24h route file exists but is unused. The surveyed surface, sector tunings, AI model and the UI node count (1039 in `GT3TrackMap` and `GT3RaceControl`) all belong to the old route.
- **Pits:** only the player leaves one spawned bay prefab at the start. No AI pit stop, no pit lane entry/exit logic, no refuelling, tyre change or repair flow, no pit speed rules.
- **Weather and time:** fixed. No rain, wetness, drying line, forecast or time-of-day code. MK's Dynamic Weather is installed in the mods folder but the race mod never calls it.
- **Flags and rules:** only a local-yellow speed floor (18 m/s) in `raceSoloBattle.lua`. No green/yellow/blue/red/chequered flag system, no safety car, no penalties, no track limits.
- **AI pace and stability:** the last measured races had 2 to 4 DNFs per race. Cars crashed alone at 267 to 283 km/h (aero attachment failure, severe crash damage). One car had `follow`/`clear` mode flips every 0.2 to 0.5 s and a 150 to 175 km/h brake/throttle sawtooth before a spin. Stale pass states (`mode=attack pass=pass opp=- off=0.0`) lasted tens of seconds. A car hit a stopped wreck at 185 km/h.
- **Spin recovery:** `nativeRaceHealth.lua` runs 4 reverse/forward cycles and retires a stuck car after 45 s. Cars that spin at speed hit the wall and retire instead of catching the slide and rejoining.
- **Garage and rollout:** the garage is the Angular app `GT3RaceEvents`. It shows the `GARAGE_WARMUP` phase: the player sits in one spawned bay and the AI field circulates at 120 km/h. The garage has hard-coded old-route data (outline, length, sections, climb and `NODE_COUNT = 1039`). The saved intent and the mission can disagree on lap count (intent `raceLaps=1` against classification rows of 5 laps). The bay block can show raw state text (`MISSING`, `NO STATUS`, `slats`). The start flow is: launch roll from the pit box (about 3.8 s, `launchSpeed 3.4`, push nudges every 0.2 s), start cover, grid teleport, formation (pace floor 85 km/h), `ROLLING_COUNTDOWN`, green. Blockers and `retryRollout` exist. The old F1 to F10 list in `MISSION_PROMPT.md` was never closed on the 24h layout.
- **Depth:** one race of 1, 2, 3 or 5 laps, or solo qualifying. The intent file keeps only setup, last run and a short history. No championship, no career, no replay viewer. A 25 Hz telemetry logger (`gt3FullTelemetry.lua`) writes files, but there is no in-game analysis tool.
- **Performance:** a 7-car race measured p95 frame time 98.8 ms (median 66.8 ms, about 15 FPS), `PhysicsAndVLUA` p95 39.4 ms on this PC. The old 33 ms target cannot be reached here. Do not regress it; cut cost where you can and report real numbers.
- **Multiclass:** one class only. `vehicleGroupByClass` is disabled.
- **Testing:** the old mission used MCP. MCP is not available now. In-game results are visible only through the game log and files the mod writes.

## 5. Hard rules

1. Do not edit the map mod, the car mod or any other mod. Stay in the mod folder. You may read outside it only for: the map mod zip and the weather mod zip, `beamng.log`, the BeamNG `settings\` files, and BeamNG's own Lua files when you need an engine API. Never edit files outside the mod folder.
2. Back up every file before you edit it. List every change (file, line, old, new, why, effect, run) in `OVERHAUL_STATE.md`.
3. One subsystem change per run. If a change makes a gate worse, revert it before the next run.
4. Quote the log line or report field for every number. Never claim a result you did not see. Never weaken a gate to make it pass.
5. The race must start from the garage UI at every milestone.
6. **No MCP.** Never call, wait for or require the BeamNG MCP server. A live gate is `PASS` only when a report file or log line from a user run shows it. Otherwise mark it `UNMEASURED (needs user run)`.
7. Maximum 3 fix attempts per gate. Then stop and report the blocker with evidence.
8. Do not commit, push or deploy.
9. Keep all existing HUD apps working, or update them to the new data feed.
10. Never edit or unpack `dynamic_weather_mk_repo_v1_2_2.zip`. Treat it as a read-only dependency.
11. Test scenarios must be off in normal races. Put them behind a test flag or a separate test mission.
12. Never edit a report file by hand and never invent a report value. Only mod code writes reports.

## 6. Definition of done (gates)

A phase is done only when its gates pass with a quoted report field or log line. A failed gate rejects the run. A gate that needs a live run and has no user run yet is `UNMEASURED`, not `PASS`.

| ID | Gate | How to measure | Pass |
|---|---|---|---|
| L1 | 24h layout | mission loads the map's 24h layout; run report and `GT3-Session` lines show start line, grid and car positions; optional user screenshot | all cars sit on the layout's pit boxes / grid, clear of walls |
| L2 | Route data | static check of route file, surface model, sector data, AI model, calibrations and UI node counts with a script in the offline harness | no old-route constant left (node count, start pos, calibration source) |
| P1 | Pit lane | user drives the player car: pit lane in, own box, refuel, tyres, repair, exit; report shows limiter speed, stationary time, tasks | speed limiter works; stationary time 25 to 45 s; HUD shows the service |
| P2 | AI pit stops | 5-lap race; report shows AI stop counts, stop times, pit-lane contacts, rejoin gaps | every AI car makes at least 1 stop; stop time 25 to 45 s; 0 pit-lane contacts; no unsafe release |
| A1 | AI pace | fastest clean AI race lap against a recorded human reference lap on the same layout and conditions (from telemetry files) | within 1%; no AI median clean pace more than 4% slower than the fastest AI |
| A2 | Awareness | 5 consecutive 5-lap races, 6 AI, Pro; each writes a run report | 0 AI-caused contacts, 0 solo crashes, 0 DNF; `followingGap` never below the 7 m floor at race speed |
| A3 | Overtaking | scripted test mode: faster car behind slower car on a straight, on corner entry, and side by side through a corner | clean pass 8 of 10 tries; pass aborts when no gap; 0 contact |
| A4 | Defending | scripted test mode: leading car defends once per corner, holds its line, does not weave; attacker tries for 2 laps | 0 contact; no weaving; pass can be completed within 2 laps |
| A5 | Recovery | scripted test mode: forced spin or off at 5 named places (slow corner, fast corner, blind crest, kerb, wet line) x 5 runs each | rejoins within 15 s; 0 contacts caused; no more than 1 place lost; 0 DNF |
| A6 | Multiclass | two performance classes in one race (scripted or race mode) | faster class passes slower class with 0 contact; blue-flag behaviour; lapped cars yield |
| W1 | Weather | scripted weather test via Dynamic Weather MK (or internal fallback): sunny -> lightRain -> stormy -> rainy -> cloudy -> sunny over one race; report logs wetness, grip and lap time | wetness value drives grip; lap time changes smoothly; AI adjusts braking, throttle and tyre choice; 0 weather-caused crash |
| W2 | Day/night | 24-hour test mode with time scale: day, dusk, night, dawn; report logs clock, light level and car light state | sky, light and temperature change smoothly; headlights on for all cars at night; AI pace at night slower but safe |
| R1 | Flags | flag state source and log; scripted flag test: green, local yellow, full-course yellow or safety car, blue, red, chequered | flag state changes AI speed and overtaking rules; HUD and crew chief show the flag; 0 false calls |
| R2 | Penalties | scripted test plus race log: track limits, pit speeding, unsafe release, causing a collision | correct penalty applied to player and AI; penalty is served and visible |
| R3 | Damage | scripted test: forced aero damage (10/25/50%) and engine/gear damage; report logs lap-time loss per level | measured lap-time loss per level; repair in pits removes it; AI retires only when the car cannot drive |
| S1 | Adaptive AI | AI skill adapts to the player's pace over a race; report logs clean lap times and skill value per stint | clean lap-time response inside a set window; no visible speed cheat or teleport |
| S2 | Championship | custom championship: rounds, points, standings, save/load | survives a game restart; points and standings correct |
| S3 | Career | progression with events, unlocks and saves | progress survives a restart; next event unlocks |
| S4 | Replay and telemetry | record, replay with pause/scrub/camera, telemetry charts, CSV export | a full race replays; export matches logged data |
| D1 | Stability and performance | 5-lap, 6-AI race, window focused; in-mod frame sampler writes 60+ samples at 1 Hz to the run report (median, p95, `PhysicsAndVLUA` p95) | p95 frame time at or below the 98.8 ms baseline (lower is better); 0 Lua errors in `beamng.log`; 0 DNF; results screen returns cleanly |
| D2 | Regression | original warm-up, formation and green gates W1 to G4 from `MISSION_PROMPT.md` | all pass on the new layout |
| G1 | Garage data and handoff | static check of `settings/gt3-session-intent.json` against mission settings, run report and timing node in a user run; then a mission restart | garage shows saved choices; mission, timing and report use the same laps, field, skill, racecraft, driver and rolling position; no lap-count conflict; restart keeps all values |
| G2 | Setup, tyres and presets | user run: change every setup field, tyre compound, preheat and preset; save, load, delete, undo, revert; restart mission and game | every value reaches the player car; out-of-range values rejected; presets and settings survive mission restart and game restart; 0 Lua errors; missing KTS degrades cleanly |
| G3 | Garage warm-up and seating | user runs at 1, 3, 6, 9 and 12 AI opponents on the 24h layout; report fields for seated count, stray cars, warm-up contacts, boxes | all cars seated in own box or slot; 0 stray cars from a previous run; 0 warm-up contacts; no warm-up DNF; player parked and safe; door found and closed |
| G4 | Garage rollout | user runs at 6 and 12 AI opponents plus a forced blocker test; report logs per car: release time, speed, gears, bay clear, cover hide, formation attempt, lost count, green, first move, contacts | every car leaves its box without wall or car contact; clears the bay frame; teleport stays hidden; formation attempt 1 with 0 lost; green with every car moving; blockers name car and reason; retry recovers; results return to the garage; 0 contact |
| G5 | Garage UI | user screenshots at 1920x1080 and 1280x720 of every garage screen; state values from the report and log | no overlap, clip or scroll; every card, tab, button, footer, results dialog, camera rail, diagnostics panel and error state is readable; disabled buttons state the reason; no raw debug text (`MISSING`, `NO STATUS`, `slats`); race HUD hidden in the garage and restored after launch; 0 CEF errors |
| G6 | Garage matches 24h layout | offline check script plus user screenshot | garage outline, length, sections, climb, surface, start marker, timing and `GT3TrackMap` / `GT3RaceControl` node count come from the 24h route file; no old-route constant left (`GT3_TRACK`, `NODE_COUNT = 1039`, old outline); asset stamp bumped |

## 7. Work plan

Work in this order. Each phase ends with the state file updated, the phase gates measured (or marked `UNMEASURED (needs user run)` with the steps for the user) and a short report section. Phase 9 is the last phase.

### Phase 0 — Baseline and safety net

1. Read the key files and the previous mission files. Do not edit.
2. Read the current state from disk: tail of `...\current\beamng.log` (last 400 lines and all `GT3-` lines), `settings\gt3-session-intent.json`, `settings\gt3-race-control.json`. Record the last session state. Label every number with its source (`MISSION_REPORT.md`, `beamng.log`, or a fresh report file). Do not trust old snapshots.
3. Build the offline test harness under `/tmp/gt3-mission/tests/`: Bun is at `$FREEBUFF_BUN` or `C:/Users/Rukky/AppData/Local/Programs/@codebufffreebuff-desktop/resources/bun/bun.exe`. Load pure Lua modules in fengari (or a pure-Lua shim) with stubs for `log`, `json`, `be`, `scenetree`. Prove it runs one existing pure module.
4. Add the **run report writer** to the mod: one JSON file per run, for example `settings/gt3-overhaul-last-run.json`, written with `jsonWriteFile` (same pattern as `gt3-session-intent.json` in `gt3SessionFlow.lua`) and also copied with a run id. Fields: run id, build tag, date, mode, laps, car count, lap times, DNFs with reasons, contact count, `followingGap` minimum, frame-time stats, gate values the run covers, backend (mkdw/internal), and focus flag if the engine exposes it. Every build must change the build tag so a stale file is detected.
5. Create `OVERHAUL_STATE.md` with the gate table and the baseline.
6. Full backup of the files you expect to touch.
7. Ask the user for one baseline run (1 lap, 6 AI, Pro, focused window) once the report writer is in and the mod loads cleanly. Read the new report and the log tail. Add the baseline to `OVERHAUL_STATE.md`.

### Phase 1 — Move to the 24h layout

1. Inspect the installed map mod (`...\mods\Gheo_Nordschleife_2026V05112026.zip`) without unpacking it into `mods\`: list it with `unzip -l` and read files with `unzip -p`, or unpack a copy to `/tmp/gt3-mission/map-24h/`. Find the 24h layout's level file, its track route, its pit boxes, grid markers and pit lane speed zone. Write down the file paths and object names.
2. Point the mission at the 24h layout and the 24h route (`nordschleife_24h_custom.race.json`, or a converted/extended route derived from it that matches the 24h layout).
3. Rebuild or regenerate all route-dependent data for the new route: dense pathnodes, surface model (`surface_model.json`), sector tunings, `gt3_ai_model.json`, trail-brake zones, coast/steering/pace calibrations, grid slots, start line, timing checkpoints, formation station, and the UI node count in `GT3TrackMap` and `GT3RaceControl`. No old-route constant may stay. Prove L2 with an offline check script.
4. Fix the pit bay prefab, the player spawn, the grid seats and the launch roll for the new layout. Check that the player and every AI car sit in their own pit box or grid slot.
5. Prove gates L1 and D2 with the current AI before you touch the AI (user run).

### Phase 2 — Pit lane and pit stops

1. Build one pit lane model used by the player and the AI: entry, speed limit zone, box geometry, station, exit, safe-release check, rejoin.
2. Add a pit request system: fuel needed, tyre compound and wear, aero/mechanical repair. The HUD, crew chief and garage show the plan.
3. Player: pit limiter, stop in box, stationary service time by task (fuel 1.5 to 2.5 s per 10 L, tyres 8 to 12 s per set, repair by damage), exit with blue/clear release.
4. AI: decide to pit from fuel, tyre wear, damage and race situation (including safety car). Drive the lane at the limit, stop in their box, wait, release safely and rejoin on the racing line without blocking.
5. Penalties for pit speeding and unsafe release (see R2).
6. Prove gates P1 and P2 (user runs).

### Phase 3 — Rebuild the driving AI

You may replace the planner and battle layer. If you keep them, fix the causes, not the symptoms.

1. **Pace:** build a speed profile per corner from the 24h surface model. Target the fastest clean AI lap within 1% of a recorded human reference lap. Remove speed-limiting compromises that exist only to hide planning errors.
2. **Consistency:** no brake/throttle sawtooth, no `follow`/`clear` mode flapping (minimum mode hold time), no stale pass states. A pass ends when the pass is done, aborted, or the target is gone.
3. **Awareness:** predict other cars' next 2 to 3 seconds. Hold a safe gap behind slower cars, beside cars and in blind corners. React to stopped cars and wrecks at the right distance. No contact unless the other car caused it.
4. **Overtaking:** choose a side early, commit only with a real gap, complete or abort cleanly, and rejoin the line without cutting off the car behind.
5. **Defending:** hold the line, cover the inside once per corner, leave a car's width, never weave or react after the attacker commits.
6. **Spin and off-track recovery:** catch slides early (steering, brake, torque release); if the car goes off or spins, find the nearest safe gap, rejoin behind traffic, respect track limits on re-entry, and never retire from a recoverable off. Keep the existing pinned-car reverse/forward cycles, but retire only after a long, proven no-progress timeout.
7. **Driving standards by situation:** start, cold tyres, wet track, night, traffic, blue flags.
8. Add the in-mod scripted test harness for A3, A4 and A5: a test mission or a test flag (off by default, rule 11) that places cars, drives them with the AI, runs each scenario, and writes the results into the run report. Do not use MCP for this. Prove gates A1 to A5 (user runs).

### Phase 4 — Multiclass

1. Define at least two classes (for example GT3 and a slower class, using another Scintilla config or a class option if no second car is available).
2. Class-aware AI: faster class passes slower class safely; slower class gives room and follows blue flags; overall and class standings in timing, tower and results.
3. Grid and pit boxes respect class. Multiclass start procedure (separate or mixed grid).
4. Prove gate A6.

### Phase 5 — Weather and time

1. Add the weather bridge (section 3.1) that loads `dynamicWeatherMK_weather` at race setup when the zip is present, and degrades to the internal backend when it is missing or `unsupported`. Log `GT3-Weather backend=mkdw|internal` and the reason.
2. Build our own weather state machine and wetness model: states dry, damp, wet, standing water; wetness per sector 0..1 (racing line dries first, shaded corners hold water); wetting rate faster than drying rate; standing water where the 24h surface model collects it. Inputs: weather backend event, current rain drops (`getObjs().rain.numDrops`), cloud cover and fog. Output: one `wetness` value per sector used by grip, braking, spray/visibility, AI strategy, HUD and crew chief.
3. Map weather events to target wetness: sunny and cloudy -> dry or drying; lightRain and foggyRain -> damp; rainy -> wet; stormy -> standing water. Do not snap: move wetness toward the target with time constants (for example 1 to 3 min wetting, 3 to 8 min drying; tune with measured lap times). Send weather changes one at a time with `setWeatherEvent(name)` and retry until `getCurrentWeatherEvent()` matches. Use the internal state machine when the backend is internal.
4. Drive grip, braking, throttle, AI risk and tyre choice from wetness. Use wet tyres if the tyre model offers them; otherwise use a grip and pace factor. A weather-caused crash count must be 0.
5. Weather forecast and radar for the player, crew chief calls ("rain in 3 minutes", "track drying").
6. **Day/night:** add a 24-hour clock in our mod. The mission environment in `info.json` sets `time:16`, `timeScale:0`, `todUserSetting:true`. Find the runtime API for the level time of day (start with `scenetree.tod`, which the weather mod also reads, and the mission environment) and drive it from one clock. Sun, sky, ambient light, temperature, headlights and dashboard lights follow the clock. Apply our lighting after the weather mod's sky updates (section 3.1 rule 6). For a 24h race, the time scale sets how many race minutes one full day lasts.
7. Prove gates W1 and W2 with the scripted weather test mode and the 24-hour test mode (user runs).

### Phase 6 — Rules, racecraft, penalties and damage

1. Flag system from one race-control source: green, local yellow (sector), full-course yellow or safety car, blue, red, chequered. AI obeys: slow down, no overtaking, form up, yield under blue, stop under red.
2. Penalties: track limits (warnings then 5 s), pit speeding (drive-through or stop-go), unsafe release, causing a collision. Applied to player and AI, shown in HUD, served in pit lane or added to race time.
3. Damage model that changes lap times: aero (front wing/rear wing: downforce loss per %), engine (power limit), gearbox (shift time), suspension/wheel (steering pull or speed loss). Tune so 10%, 25% and 50% damage each give a measured lap-time loss. Damage is repairable in pits. AI pits for damage when it is worth the stop.
4. Race results, classification and DNF reasons follow the new rules.
5. Prove gates R1, R2 and R3.

### Phase 7 — Single-player depth

1. **Adaptive AI:** adjust AI skill and consistency from the player's clean pace over a stint, inside a bounded window. Show the difficulty in the garage. No rubber-band teleport or obvious speed cheat.
2. **Custom championships:** create a championship with N rounds, points system, dropped scores option, class standings, save/load through a restart, and a season results screen.
3. **Career:** a progression ladder (events unlocked by results or points), player profile, car/team progression, saves.
4. **Replay and telemetry:** record a whole race (car positions, inputs, damage, flags, weather, lap/sector times), a replay browser with pause, scrub, speed, camera switch and car selection; telemetry charts for speed, throttle, brake, steering, gear, tyre temps and damage; CSV export. Reuse the existing 25 Hz logger where it fits.
5. Garage UI and HUD updates for the new modes; keep all existing apps working.
6. Prove gates S1 to S4.

### Phase 8 — Performance and polish

1. Profile with the in-mod frame sampler: 60+ samples at 1 Hz, written to the run report (median, p95, `PhysicsAndVLUA` p95). Cut the biggest costs: bound AI planning rate (10 to 20 Hz, not per frame), cache route data, remove per-frame vehicle Lua queries, avoid per-frame HUD rebuilds.
2. Update `mod_info/MEVJ59AKQ/info.json` text (description, version notes) so players know the new features and required mods (map, and Dynamic Weather MK as optional weather backend).

### Phase 9 — Garage, rollout and garage UI (do this last)

This phase runs after the layout, pits, AI, weather, rules and depth phases. It fixes and improves the garage, the release of cars from the garage to the track, and every garage screen. First read `ui/modules/apps/GT3RaceEvents/app.html`, `app.js`, `session.css`, `lua/ge/extensions/gt3SessionFlow.lua`, `lua/common/gt3/bayDoor.lua`, `settings/ui_apps/layouts/mission/aiRaceMissionDriver.uilayout.json` and the old F1 to F10 list in `MISSION_PROMPT.md` section 6B to 6E. You may restructure the garage app, but keep the mod's look, and keep every existing option working or replace it with a better one.

1. **Audit and data:**
   - List every garage screen, control, state value, payload field, log line and saved setting. Note dead controls, hidden states, raw debug text, duplicated values and controls that do nothing.
   - Remove every old-route constant from the garage: `GT3_TRACK` path, length, width, climb, sections, elevation, `NODE_COUNT = 1039` and the track start dot position. Generate them from the 24h route file and the 24h layout data. Do the same for `GT3TrackMap` and `GT3RaceControl`.
   - Bump `GT3_EVENTS_STAMP` and the `?v=` queries in `app.html`, so CEF loads the new files and not a cached copy.
   - Fix the settings handoff: one source for lap count, opponent count, format, skill, racecraft, driver, rolling position, tyre choice and setup. The garage, mission, timing node and run report must agree. The saved intent must match what the race uses.
2. **Garage warm-up and seating on the 24h layout:**
   - Player and every AI car sit in their own pit box or grid slot on the 24h layout. No car touches another car, a wall or the bay frame.
   - Rebuilding the field must clear every earlier car and door: no stray car stays on the circuit or at a spawn point.
   - AI warm-up during the garage: hold at pit speed in the lane and exit safely, or stay in the boxes, whichever fits the 24h layout. No warm-up contact, no warm-up DNF, no AI driving past a parked player car. Log `GT3-Bay` and `GT3-Garage` lines for each car.
   - Show the real bay state for the player: door found, open or closed, seated count, parked or out of box, with a clear warning when something is wrong.
3. **Garage rollout (garage to track):**
   - Make the release sequence work for 1, 3, 6, 9 and 12 AI opponents: player and AI pull out of their own boxes, clear the bay frame, drive the roll, sit on the grid in formation order under the start cover, and start cleanly.
   - Keep the roll short and smooth. Hide the grid cut with the start cover, or replace it with a real drive out of the pit lane onto the grid if the 24h layout has a usable lane (Phase 2). Record the real time from button press to green; keep it under 30 s unless the layout needs more, and say why in the state file.
   - Blockers: every blocker names the car and the reason in plain words. Retry rollout recovers. Never start with a car outside its box or off the route.
   - Results and return: after the chequered flag the results show, "Race again" and "Back to Garage" work, and the garage returns to a clean ready state with no stale cars, doors, HUD or payload.
   - Log `GT3-Rollout` lines: press time, each car release, bay clear, grid seat error in metres, formation attempt and lost count, green time, first car moving, all cars moving, contact count.
4. **Garage screens and UI:**
   - Keep two clear main screens: Race setup (event, AI, driver, rolling position, racecraft, weather and time, championship or career when present) and Car setup (preset, tyres, adjustments, fuel plan, pit plan, damage and repair when present). Group them so a driver finds a setting in one click. Keep the tabs, the bay view, the "View bay" and "Garage" buttons and the last-run card, but make each one work on the 24h layout.
   - Use one plain status line. Replace raw engine values with normal words. The Start button must always say why it is disabled (first failing check in order), and the readiness checklist must agree with it.
   - The footer shows the build tag, link state and action buttons without overlap. The diagnostics panel stays available and copies valid JSON.
   - Layout at 1920x1080 and 1280x720: no overlap, no clipped text, no scroll bar inside a card, targets at least 32 px, visible keyboard focus, every icon button labelled. Hide the race-only HUD apps in the garage and restore them after launch.
   - Keep the garage light: payload at 1 to 4 Hz, no per-frame engine calls, no per-frame DOM rebuild while a stepper is held.
   - Add the new settings from earlier phases to the garage: pit stop plan (fuel, tyres, repair), weather and time of day options, adaptive AI difficulty, championship and career menus, replay and telemetry entry when they exist. Put them in the garage, not in hidden commands. Store everything in the intent file or a versioned save.
5. **Tests and acceptance:**
   - Prove gates G1 to G6 with user runs and screenshots plus the report and log.
   - Re-run every gate in section 6. Fix regressions.
   - Write `OVERHAUL_REPORT.md` with every gate value and its evidence.

## 8. Testing protocol

**No MCP.** Two layers:

**A. Offline checks (you run them):**
- Pure Lua modules (planner, racecraft, weather, wetness, damage maths, pit strategy, penalties) run in the fengari harness under Bun in `/tmp/gt3-mission/tests/`. Run the related tests after every edit to those modules.
- Static checks with Bun or shell: old-route constants, node counts, JSON validity, source path references.
- Never put test files inside the mod folder. Use `/tmp/gt3-mission/tests/`.

**B. In-game runs (the user runs them):**
- All live numbers come from the mod's run report (`settings/gt3-overhaul-last-run.json` plus archived copies) and the game log `C:\Users\Rukky\AppData\Local\BeamNG\BeamNG.drive\current\beamng.log`.
- To get a run, tell the user exactly what to do: start BeamNG, open the mission from the menu, set the garage options, keep the window focused, start the race, and finish or exit. Then stop your turn. Continue when the report file and log are newer than your build tag.
- Read the report file and the log tail (`GT3-` lines and any `[E]` Lua errors). Quote the field or line. If the report is missing or has an old build tag, the run does not count.
- Every gate needs a report path plus field, or a quoted log line.
- Add one log tag per new system: `GT3-Pit`, `GT3-Flag`, `GT3-Weather`, `GT3-Penalty`, `GT3-Damage`, `GT3-Class`, `GT3-Series`, `GT3-Garage`, `GT3-Bay`, `GT3-Rollout`, `GT3-Perf`, `GT3-Test`. Keep the existing tags: `GT3-Session`, `GT3-Racecraft`, `GT3-Contact`, `GT3-Governor`, `GT3-Health`, `GT3-Incident`, `GT3-Recovery`. Every line carries car id, time, value and reason.
- Visual items (garage layout, overlap, text, contrast, HUD hiding) are checked by the user from screenshots at 1920x1080 and 1280x720 with a short checklist per screen. Screenshots never prove a number; every number still comes from the report or log. One failed visual item rejects the gate.
- Scripted tests (A3, A4, A5, W1, W2, R3, flag and penalty tests) live in the mod as a test mode: a test mission under `gameplay/missions/gheo_nordschleife_2026/aiRace/001-OverhaulTest` or a garage option enabled only by a settings flag. The test mode sets up cars and weather, drives the scenario, writes results to the report, and stops. It is off in normal races (rule 11).
- Frame time: the in-mod sampler writes samples, median, p95 and `PhysicsAndVLUA` p95 to the report. A sample counts only when the window stayed focused; record `focused=yes/no` and let the user confirm focus in the run record. If the engine cannot report focus, say so in the state file.
- Bun is at `$FREEBUFF_BUN` or `C:/Users/Rukky/AppData/Local/Programs/@codebufffreebuff-desktop/resources/bun/bun.exe`. Use `jsonWriteFile(..., true)` to write pretty JSON, as the existing code does.

## 9. State file

Create `OVERHAUL_STATE.md` in the mod root with these headings:

```
# GT3 Overhaul State
Updated: <date time>
Session: build=<tag> phase=<name> field=<live>/<wanted> layout=<name> laps=<n>

## Gates
| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|

## Runs
| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|

## Waiting for user runs
- <gate id>: <exact steps for the user>

## Changes
| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|

## Open blockers
- <none>

## Next action
<one sentence>
```

## 10. Final report

Write `OVERHAUL_REPORT.md` with: one verdict line per gate (PASS/FAIL/UNMEASURED, value, evidence), including gates G1 to G6; the changes table; known limits; how to use each new feature; and the raw report file paths and log line quotes. No adjective without a number.

## 11. Do not do these

- Do not edit the map mod, the car mod or another mod.
- Do not edit or unpack `dynamic_weather_mk_repo_v1_2_2.zip`.
- Do not use or wait for the BeamNG MCP server.
- Do not fake a pass with a screenshot, a hand-edited report file or a synthetic value.
- Do not hide a DNF by deleting the car or raising a damage threshold.
- Do not teleport a racing car to fix a gap or create an overtake.
- Do not use a visible speed cheat or rubber-band teleport.
- Do not leave a phase with the race unstartable from the garage.
- Do not leave hard-coded old-route geometry, length, section count or node count in the garage or HUD.
- Do not fix a garage screen by removing a working option or feature.
- Do not report "looks good" from a screenshot.

## 12. First action

Start with Phase 0. Do not edit game files. Read the log tail, the old reports and the settings files from disk. Build the offline harness and the run report writer. Write the baseline into `OVERHAUL_STATE.md`, then report the baseline, the build tag and the Phase 1 plan. Do not wait for BeamNG to be started.
