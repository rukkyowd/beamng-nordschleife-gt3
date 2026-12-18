# GT3 Nordschleife overhaul · Pit box alignment, lift and crew

**Interim report. Installed gt3-20261218-19. Live validation pending.** [Full change history](OVERHAUL_STATE.md).

## Waiting for user runs

**Build gt3-20261218-19 is installed on disk.** Restart BeamNG before testing. Leave scripted tests off.

1. Open Scintilla GT3 Races on gheo_nordschleife_2026. Choose Single race, Mission sky, 3 laps, 3 AI opponents, Pro, Clean, P1 with AI driving your car. Enable diagnostics and race control. Apply the settings, then choose 40 L, Supersoft and Soaked preheat.
2. In Pit strategy clear old stops. Book the end of lap 1 only, +20 L, Medium with repair. Use a rear three-quarter exterior view as the car approaches. Watch the white rails, turn-in, centre marks, rising car, four wheel crews, lowering and release.
3. Keep focus through the finish or exit normally if blocked. Watch the mounted wheels during a stop: each corner should hide its rim and tyre mesh while its prop is fitted, and shared axle meshes hide together. Report focus, return, wheel visibility and any clipping, missing parts or movement after release. This short check exercises the pit system. P1 still needs a human and P2 needs its complete five-lap run. Watch also whether AI cars begin passes earlier on long straights and stay behind when the remaining straight is short.

### Build 19 planner step profile and projection cache

- Installed build 19 on 2026-12-18. Build tag `gt3-20261218-19`. Backup of the replaced files: C:/tmp/gt3-mission/backup-20261218-perf/. Hashes: race17/installed19.txt. All checks are under C:/tmp/gt3-mission/tests/race17/ and ran offline only.
- Profile of one race step with 12 opponents in three scenes (race17/profile.lua, sampler.lua, logs profile-before.log and sampler-before.log): planner.step cost about twice battle.update. buildPlan was the largest planner function; inside it the repeated spline work of projectPreferred and sample, with its helper tables, was the largest single cost. The live 13-car run at 18:23Z-18:27Z (settings/gt3-overhaul-20261218T182356Z-14-9.json) had 3.0-4.0 ms per planner step per car at 20 steps/s, 60-80 ms/s per car; 7 cars had reported before the log was read. The run had 26 frame samples: median 184.5 ms, p95 314.0 ms, physics p95 123.3 ms. Fengari CPU time is not LuaJIT time; use the ratios, not the absolute ms.
- Change: nativeSurface650.lua caches endpoint samples (t=0 and t=1) for the projection refinement, returns the refined sample already computed when projectPreferred gets the same position twice in one generation (battle.update and planner.step of one vehicle step), and clears both caches with the sample cache. No formula, threshold or race rule changed.
- Back-to-back bench of the old and installed surface module in one process (race17/bench.mjs, bench.lua, bench.log): per-step time old to new was 21.61 to 18.99 ms straight (-12.2%), 16.62 to 14.29 ms corner (-14.0%) and 16.80 to 14.50 ms clear (-13.7%); mean 18.33 to 15.92 ms (-13.2%). All 9 output checksum pairs were equal.
- Checks on installed files passed: test.js (LuaJIT syntax 45 files, 97 assertions, 20 JSON pairs, build gt3-20261218-19), integration.js (62 combined, 10 vehicle, 12 box checks), audit.js L2, hud.mjs, ui.mjs, mesh.mjs (27,412 triangles), show.js, combined15/control.lua, corners.lua, pose.lua and parking.lua (max yaw 1.48 degrees, minimum centre gap 2.52 m), holdback.lua (14 checks). The old planner still fails holdback.lua. Race logic equality beyond these checks and the live gain need the user run.

### Build 18 planner straight check and build 17 axle wheel fix

- Installed build 17 then build 18 on 2026-12-18. Build tag `gt3-20261218-18`. Backup of the build 16 files: C:/tmp/gt3-mission/backup-20261218-0349-race/. Backup of the build 17 planner, battle and report files: C:/tmp/gt3-mission/backup-20261218-0620-planner/. All checks are under C:/tmp/gt3-mission/tests/race17/ and ran offline only.
- Build 17 axle fix: pitPresentation.lua exchanges a shared rim/tyre mesh set together when one mesh name covers both sides of an axle, reads names from mesh, partOrigin, group and part tags, snapshots opacity per name and reports wheelMapping mode shared, individual or no_vehicle_data. Wheel prop motion, hand reach and rack targets were revised; pitLane.lua line 139 changed the docking target to stop less short.
- Build 16 user pit run: settings/gt3-overhaul-20261218T072445Z-2-1.json, copied to race17/live16.log. Three confirmed stops: car 23795 at 29.02 and 29.06 s, car 24192 at 27.45 s. Parking errors were -0.234 and -0.229 m longitudinal, +0.137 and +0.136 m lateral and 1.19 and 1.10 degrees yaw for 23795; -0.203 m, +0.144 m and 1.12 degrees for 24192. jackPeakM was 0.1524-0.1526 and hubPeakM 0.1322-0.1327. jackOK, confirmed, fuelOK, tyresOK and repairOK were true. wheelVisual was prop_only on all four corners in both 23795 stops. The run stopped in RACING at 07:46:21Z with 1 DNF, 0 contacts, 12 samples below 7 m (minimum 6.129 m), frame p95 69.20 ms and focused=no in the report; the user reported the window stayed focused and returned to garage.
- Planner fix: raceSoloPlanner.lua L1125-1131 now measures passPreviewDistanceM from battle.observedLeadSpeedMps in every profile. The stable race profile ignored it before, so the remaining straight was known only after followingVehicleId existed. holdback.lua (14 checks) passes on installed files and fails on the old planner with `long straight runway nil`. The planner returns 300 m at station 23500, 40 m at 9000 and 5 m at 1000 before following starts. At station 23500 and gap 40 the first tick returns pass_out_of_reach, the planner measures 300 m and the next tick attacks with a pass phase. At short stations 1000 and 9000 the car stays in follow with no path (corner_forecast_loss and corner_forecast_none). A 5 m runway rejects gap 40 as pass_out_of_reach at both stations.
- Other checks passed: test.js (LuaJIT syntax 45 files, 97 assertions, 20 JSON pairs, build gt3-20261218-18), integration.js (62 combined, 10 vehicle, 12 box checks), audit.js L2, hud.mjs, ui.mjs, mesh.mjs (27,412 triangles), show.js, control.lua, corners.lua, pose.lua and parking.lua (max yaw 1.48 degrees, minimum centre gap 2.52 m). Installed wheel visibility, the earlier pass check and live pace need the user run.

### Build 16 installation and build 15 evidence

- C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T063227Z-2-1.json recorded two AI-driven stops. See pit.cars for car 23798, visits 1 and 2, stationarySec 29.01 and 29.02, confirmed true. The engine logged s=-211.45 at both service starts at C:/tmp/gt3-mission/tests/service16/pre-install.log L3010 and L3843, 1.45 m before box 1 at -210. The previous code accepted a 1.55 m longitudinal error and heading cosine above .96. The old report did not measure the actual angle or lift.
- L2997 “value=mapped=11 reason=material_check”, L3012 and L3846 “reason=crew_animation”, L3074 and L3858 “value=confirmed reason=service_readback”. Those events measure loading, timing and service state only. L3102 and L3923 show 46.699 and 46.667 km/h peaks. L3971 reports stopped. gates.D1 has three DNFs, p95 68.857 ms and focused=no. The second run at C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T065359Z-3-2.json also stopped, L4639, before service. L4818–4822 and L5595–5597 show subsequent garage warm-up seating and returns. L1820–1825 contain pre-existing duplicate Scintilla input errors.
- Backup C:/tmp/gt3-mission/backup-20261218-0258-pits/. Installed hashes and all test logs are in C:/tmp/gt3-mission/tests/service16/. The changed files match staged hashes. Weather remained untouched.
- baseline.log and parking.log use a simplified bicycle model with six boxes, three steering gains and two reference offsets. The maximum absolute yaw fell from 12.57° to 1.64° in 36 synthetic approaches. New maximum longitudinal and lateral errors were .160 m and .207 m. The controller now requires ±.48 m length, ±.36 m width and heading within 4° for service. Opponent clearance under live traffic still needs observation.
- jack.log simulated 160 mm lift, full return and support cutouts. actual.log covers axle midpoint, rise and off-mark rejection. corners.log checks tool contact and selective mesh restoration. pose.log checks scene teardown, materials and failure isolation. mesh.mjs.log checked 27,412 triangles including retained meshes. service16.png is a geometry preview. Engine lighting, surface interaction, suspension response and crew contact require a live stop.
- The vehicle controller uses bounded support across the car cluster during the hold. Jack geometry follows measured travel. This approximates four physical jacks. Wheel physics stays attached. Individually named wheel and tyre render meshes are temporarily hidden only when identifiable. Shared meshes stay visible and may overlap service props. If wheel axes are unavailable, the display uses nominal geometry. The report flags these fallbacks.
- Other installed checks passed in director.log, warmup.log, lock.log, booked.log, stint.log, test.js.log, integration.js.log, hud.mjs.log, ui.mjs.log and audit.js.log. No new game run was launched.

### Build 15 installation and build 14 evidence

- Changed files: ui/modules/apps/GT3RaceEvents/app.html, app.js, lua/common/gt3/pitLane.lua, lua/common/gt3/warmupDirector.lua (new), lua/ge/extensions/gt3SessionFlow.lua, lua/vehicle/extensions/gt3PitService.lua, gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua, lua/common/gt3/overhaulReport.lua, OVERHAUL_STATE.md and OVERHAUL_REPORT.md. Backup of the prior mod tree: C:/tmp/gt3-mission/backup-20261217-232852-warmup/.
- Checks under C:/tmp/gt3-mission/tests/warmup15/: check.mjs (LuaJIT syntax + HUD condition), run.mjs (box offset geometry, entry into boxes 2-5 with heading 0.982 and 3.35+ m lateral clearance, box exit to pit exit), warmup.mjs (state machine with stubs: release timing 5 s + 4.5 s gap, LANE_OUT, TRACK, APPROACH, LANE_IN, box return, repeat, pause teleport, stuck recovery, nil token), combined15-test.log (97 assertions, 20 JSON pairs, build gt3-20261218-15), integration13.log (62 combined checks, 10 vehicle checks, 12 service boxes), ui13.log, hud13.log, audit15.log (L2 PASS). combined13/audit.js fails only because it hardcodes the old build 13 tag.
- Follow-up fix: removed the extra `slot.car:reset(0)` from `stage()`; `map.safeTeleport` already resets each car. The temporary `green step` markers in `beamng.log` show `greenFlag()` completes in 0.9–2.3 ms (queue release, timing, pits, report, weekend, broadcast), so the ~1.7–2.0 s stall is the first RACING frame after it, not a Lua call in the green flag. `PhysicsAndVLUA` is about 1 ms on that frame and the stall is the same 1.5–2.2 s in reports from build 01 onward. The race HUD panels that are hidden during formation are shown for the first time at green, with `backdrop-filter` blur. Their blur is now off (intro/wipe bands too). `prepareRace` now treats damage up to 5 as the healthy warm-up baseline (same floor as `pitLane`), never resets while the grid teleport reset can still be pending, and repairs only real residual damage once through `obj:requestReset(RESET_PHYSICS)`. The `gridReset=true` flag is passed with the launch packet; markers were removed. Backup: C:/tmp/gt3-mission/backup-20261218-greenfix/.
- Offline only. The real game was not launched. Warm-up driving physics, race-start reset in engine, green-frame timing, pit HUD visibility and box entry dynamics need the user run.

### Build 14 installation and build 13 evidence

- C14 files and test logs are under C:/tmp/gt3-mission/tests/garage14/. See installed.txt for hashes. Backups are under C:/tmp/gt3-mission/backup-20261217-2211-weather/. The new file is lua/common/gt3/pitSchedule.lua. The two record files track this revision in their waiting, gates, runs, changes and blockers sections.
- before.log and adv.log compare the same surface and dry attack planner with 0.98 reserve. At 0.5 m intervals over 3040–3520 m, peak absolute curvature fell from 0.006812 to 0.004508 per metre. Minimum surveyed clearance fell from 3.165 to 1.343 m. The planner ceiling rose from 205.13 to 275.37 km/h. This is a local prediction. Traffic, load, braking and steering limits remain active. Full throttle and lap time need live evidence.
- dir.log exercised scheduled AI approaches on laps 1–5 and a service fixture. hud.mjs.log checked the garage intent payload, independent stop quantities and removal. integration.js.log checked schedule validation, service locks and other race systems. ui.mjs.log, test.js.log and audit.js.log passed offline. bay.png and box.png are offline template previews with sample values. No BeamNG run was launched or game report edited.
- C13 storm archive C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T021952Z-2-1.json. The engine recorded finished after 116.25 race seconds with all four cars retired on lap 1. gates.A2 records zero contacts and six gaps under 7 m, minimum 0.4054 m. gates.D1 records p95 172.869 ms and focused=no. This was a three-opponent run. It cannot certify the dry field or a wet transition. See C:/tmp/gt3-mission/tests/weather14/storm13.log L2935 “AI 24264 DNF (severe_crash_damage)”, L3077, L3225, L3917 and L3997 “build=gt3-20261217-13 value=settings/gt3-overhaul-20261218T021952Z-2-1.json reason=finished”.
- Weather bridge, weekend model, vehicle AI and both optional archives verified unchanged. No WeatherFX adapter or shaders installed.

### Build 13 installation and build 12 review

C13 is C:/tmp/gt3-mission/tests/combined13. The preserved engine log is C13/build12.log. Full run paths below are relative to C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/. All three archives identify gt3-20261217-12 in buildTag. The gate table shows the last measured values. **Every live gate for build 13 is UNMEASURED (needs user run).** Older installation notes refer to their own dates.

- C12-A, settings/gt3-overhaul-20261217T212443Z-4-1.json, status stopped. gates.A2 reports 13 cars, minimumGapM 6.3265 and below7m 17. This start crossed the 7 m floor.
- C12-B, settings/gt3-overhaul-20261217T212702Z-7-2.json, log L10441 “reason=finished”. laps 5, requestedOpponents 3, driver ai, weekend.settings.weather fixed. garage[].errorM is under 0.61 m for all four. launchExit records 16.349 m at 29.266 km/h, log L4916 “launch cut at 29 km/h after 3.8 s”. These are partial garage observations.
- P2 passes for this race. gates.P2.ai[].stopCount is 1 each. pit.cars[].visits[].stationarySec in ID order 32970, 33033, 33096, 33159 is 29.050, 27.404, 26.633, 27.490 s. Each visit reports confirmed, fuelOK, tyresOK, repairOK and exitGap.clear true. laneContacts and unsafeReleases are both 0. P1 requires a human stop. The six-opponent check remains pending.
- L6913 “value=mapped=11 reason=material_check”. L6932, L7774 and L8521 “reason=crew_animation”. These identify material bindings and nearby scene activation. They cannot demonstrate visual alignment. The only race_control changes in weekend.events are chequered. No yellow appears in those transitions. No inference about the new green release is made.
- C12-B gates.A2 reports 0 contacts, 0 samples below 7 m, minimumGapM 9.268, 3 finishers and 1 DNF. L9470 “impact+26 at 68 km/h”, L9558 “impact+490 at 56 km/h”, L9965 “retire:wheel_failure at 38 km/h”, L10008 “AI 32970 DNF (wheel_failure)”. dnfs records lap 5. Cause of the first impact is unresolved. The best marked clean lap in weekend.laps is 523.348 s, car 32970 lap 3. No matched human reference.
- gates.D1 reports 3077 samples, median 51.518 ms, p95 75.071 ms, PhysicsAndVLUAP95Ms 32.708, focused=no, dnfs 1. The log also contains car slot errors at L4494 and duplicate input action errors at L11018. No external mod was edited. weekend.replay reports 5661 frames in 48 chunks. Full playback and CSV parity remain unverified.
- C12-C, settings/gt3-overhaul-20261218T001554Z-8-3.json, status stopped. L10787–10789 “Failed to load extension: level not supported”. L10790 “value=stormy reason=internal”. weekend.samples at 10.566 s shows sector wetness 0.1144, 0.1042, 0.0957 and grip 0.97484. Expect simulation effects without MK sky or precipitation on this level.

#### Build 13 checks and use

- C13/test.js.log, integration.js.log, ui.mjs.log, hud.mjs.log and audit.js.log cover parsing, 97 assertions, 20 JSON pairs, 62 combined checks, 10 vehicle checks, 12 box positions, 291 HUD ticks, individual wheels, replay and the installed static route check. C13/mesh.mjs.log checks 28316 mesh triangles including normals, UVs, indices, material bindings and DDS paths. C13/show.js.log tracks 32 peak visible props, cleanup and the deliberate graphics failure fixture. C13/wide.log, controls.log, hazards.log, race.log, battle5.log, battle6.log and pit.log are offline AI and service regressions.
- Race setup and Car setup now share a navigation row with Race weekend. Open Standings for the season table and career. Select Replay & data or Latest replay from garage results for map playback, car and channel selection or CSV export. Career scoring and adaptive pace require driving yourself. Race options and replays persist under settings. Use the Garage button on short screens.
- During a stop the four wheel symbols change with the corresponding crew timers. They represent scheduled actions. Check service readback if the car reports a failed operation. Wait for the green signal and a clear lane. Wheels are visual service props. The car keeps its physical wheels and collision geometry. The preview files C13/rig.png and C13/states.png show offline poses and UI fixtures only.
- C13/installed.sha256 lists installed files. Rollback with BeamNG closed uses C:/tmp/gt3-mission/backup-20261217-2155-ui/ for the prior versions. The six new meshes are airjack, checklight, gunner, helmet, standing and takeoff. They can be removed on rollback. Build 12 AI code and settings are unchanged.

### Historical installation notes for build 12

- Installed 2026-12-17 from C:/tmp/gt3-mission/tests/combined12/stage into mods/unpacked/scintillagt3races. Build tag in lua/common/gt3/overhaulReport.lua L3: gt3-20261217-12. UI asset stamp: 2026-12-17-weekend-12. Installed hashes: combined12/installed.sha256.
- Rollback copy of the complete build 11: C:/tmp/gt3-mission/backup-20261217-build11-full (913 files, 582 MB).
- Installed new files: lua/common/gt3/gt3WeatherBridge.lua, raceWeekend.lua, weekendRules.lua, weekendTrials.lua, lua/vehicle/gt3/weekendCar.lua.
- Installed changed files: mission script.lua, overhaulReport.lua, pitDirector.lua, raceSoloBattle.lua, raceSoloBattlePath.lua, gt3RaceControl.lua, gt3SessionFlow.lua, nativeAi.lua, info.json, GT3RaceEvents app.html, app.js, session.css, GT3Timing/app.js, GT3Tower/app.js. Build 11 pit crew models, pit presentation, Recovery-10 and all earlier build changes are retained.
- Offline checks on installed files with Bun 1.4.2: combined12/test.js (LuaJIT syntax files=43, 97 assertions, 20 JSON pairs, build=gt3-20261217-12), combined12/integration.js (32 fixture checks, 62 combined checks, 10 vehicle checks, 12 service box checks), combined12/ui.mjs (replay, CSV, HUD flag and classification), tests/check.js (78 assertions, 14 JSON pairs), combined12/audit.js (PASS L2 installed static only, activeSourcesScanned=90), phase3/r10/hazards.js (22 hazard and 18 integration checks). App, Timing and Tower JS parsed; info.json parsed.
- Old tests/layout/audit.js L29 fails because it still expects the build 01 tag string gt3-p1-20261216-01 in overhaulReport.lua. That is a stale test, not a mod fault. combined12/audit.js is the current audit.
- No live run. BeamNG was not running during install. Log the next run against build gt3-20261217-12.

#### Installed features by phase

| Phase | Installed and available now | Status |
|---|---|---|
| 1 | 24h layout, rebuilt route, surface model, 13 grid slots, pit bay. | L1 passed on an earlier live build. L2 passes statically on build 12. |
| 2 | Player and AI pit lane, 50 km/h limiter, service boxes, refuel, tyre set, repairs, release checks, pit speeding and unsafe release penalties, AI strategy (fuel, wear, damage, scheduled, safety car), crew models, wheel props, nozzle lean and hose, stop and release cues. | P1 and P2 failed on earlier live builds. Crew visuals have offline scene and mesh checks only. |
| 3 | Traffic controller, pass commitments, side-by-side spacing, defending cover move, wider-line pass candidate (up to 4.25 m on surveyed straights with return road check), forward-first recovery, rejoin yielding, parked DNF exclusion from targets, service flag suppression, GP merge and corner tuning, downhill brake/throttle handoff, varied opponent wings. | A2, A3, A4, A5 unverified live. Scripted scenarios exist behind the tests settings file. |
| 4 | GT3 + Cup mixed grid toggle. Cup is a lower-power Scintilla (power 0.84, pace 0.945). Class positions in timing, tower and results, blue flags and Cup yields. | Basic implementation. A6 unmeasured. |
| 5 | Weather bridge with internal model: 3 sector wetness, drying line, events sunny, cloudy, lightRain, rainy, stormy and a 6 step cycle. Optional Dynamic Weather MK 1.2.2 backend for rain visuals. Forecast radio calls. Pit strategy uses weather. Day/night clock, lighting, temperature and automatic lights when full-day minutes are above 0. | W1, W2 unmeasured. No wet tyres. |
| 6 | Flags green, yellow, FCY, red, blue, chequered; red holds cars; track limits warnings then 5 s every third; straight rear contact 5 s; pit module penalties; damage levels for aero, engine, gearbox and suspension with pace and grip loss; repair in pits; classified results with class and penalties. | R1, R2, R3 unmeasured. Simplified rules. |
| 7 | Adaptive AI skill bounded 0.965 to 1.015 when you drive; championship with rounds, drop-lowest, points and standings; career with 4 tiers, points and unlocks; saved in settings/gt3-weekend-v1.json. Race replay recording in JSON chunks, replay page with map, channel chart, playback controls, car and camera choice, CSV export. Telemetry frame, input and hazard CSV export script exists outside the mod. | S1 to S4 unmeasured. Replay is 2D map and charts, not 3D. |
| 8 | Updated mod description and credits. Toasts and pose caching from earlier builds. | No new performance measurement. D1 failed earlier at 94.985 and 103.0735 ms p95. |
| 9 | Partial only: Race weekend and Replay & data buttons, seated-in-boxes garage status, RACE SETUP 24H label, class and penalty columns in results, bay seat retry. | G1 to G6 unmeasured. Full garage and rollout redesign not done. |

#### Incomplete, missing or experimental

- Phase 9 garage and rollout audit, UI pass at 1920x1080 and 1280x720, and clean results return are not done.
- Cup class is a power-limited Scintilla, not a second car model. No class-specific pit boxes.
- Weather has no wet tyre compound; wetness is 3 sectors, not per corner; the MK backend and its collision reload are untested in game. The internal backend has no rain visuals.
- Rules use time penalties for track limits and rear contact only; no drive-through or stop-go from weekend rules. Penalty fault detection is limited to straight rear impacts.
- Damage loss is a pace and grip factor, not a measured per-level lap time. Repair removes the level through the pit repair task.
- Championships, career and adaptive AI only score when you drive (Who drives = You). Standings, career and season persist in settings/gt3-weekend-v1.json.
- Replay records one frame per sample; playback is a 2D map with speed and input charts, not a 3D replay. CSV export is on the Replay & data page.
- Test scenarios and scripted A3, A4, A5, flags, penalties, damage, engine, gearbox and weather trials need settings/gt3-overhaul-tests.json with enabled=true and scenario name. They are off by default.
- Tyre wear is switched on outside the mod in settings/kagoni_tyre_calibration/KTS_user_preferences.json (wear_enabled=true).

#### Known bugs and limitations

- No live run exists for build gt3-20261217-12. Load and start are unverified in game.
- Earlier live failures remain open: A2 (contacts, DNFs, short following gaps), P2 (one AI missed its stop; stop time ceiling), D1 (p95 94.985 and 103.0735 ms, mixed focus, DNFs), D2 (original gap and contact gates).
- Crash and DNF causes are still not fully known; second log was truncated.
- The game log repeats pre-existing input action duplication errors (scintilla__gt3_abs_down) and 11 DDS format errors from earlier car assets. Not new in build 12.
- tests/layout/audit.js L29 is stale for the new build tag.

#### How to access

- Garage, Race setup: buttons Race weekend and Replay & data appear in Event options.
- Race weekend, Race options: Competition Mode Single race, Championship or Career; Rounds, Drop lowest, Class points, Continue or New; GT3 + Cup grid; Adaptive AI; Record race; Weather (fixed, sunny, cloudy, lightRain, rainy, stormy, cycle); Start hour; Full day in minutes (0 keeps mission lighting); Career tier.
- Standings & career page shows season table, career points and unlocked tier.
- Replay & data page lists saved races. Pick one, use play, pause, seek, speed, car and channel controls, then Export all cars as CSV.
- Saved files: settings/gt3-weekend-v1.json (options, series, career, replay list), settings/gt3-replay-<id>-<n>.json (recording chunks), settings/gt3-telemetry-<id>.csv (export).
- Tyre wear: already on through the KTS preferences file.

#### Rollback

Copy C:/tmp/gt3-mission/backup-20261217-build11-full back over mods/unpacked/scintillagt3races, or restore only the 19 files in combined12/installed.sha256 from that backup. Restart BeamNG after any rollback.

### Crew-11 installation and Phase 3 offline work

R11 is C:/tmp/gt3-mission/tests/phase3/r11. The latest engine archive is still settings/gt3-overhaul-20261217T185207Z-5-2.json with buildTag gt3-p3-20261217-09. The prior game log ends the mission at L13166. No live build 10 data exists. The user requested the staged visual installation now, so the next report will identify the combined build 11. Recovery, retirement filtering, flag logic and the driving planner are unchanged from build 10.

- The user can see the new models by following the stop board into the box and watching service in an exterior view. The two wheel props represent removal and fitting. The car keeps its physical wheels. The gun pulses at the centre-lock operations and the refueller leans in with a curved hose. There is no change to pit service time, control or physics.
- Staged and installed scene and mesh checks passed. R11/mesh.log L1 verifies UVs, normals, indices, material references and DDS files across 26320 triangles. R11/scene.log L1–5 covers repeated pose caching, up to 18 visible objects, two wheel props, stop and release cues, nearby AI, cleanup and deliberate asset failures. The injected error is a test of the graphics fallback. Actual appearance and performance require the user run.
- R11/check.log L2–9 covers LuaJIT syntax, garage start fixtures, 97 assertions and 20 in-memory JSON pairs. R11/hazards.log L1–5 repeats 22 hazard and 18 integration checks. R11/pit.log checks pit scheduling, service, penalties and release. R11/audit.log L8 is static L2 only.
- R11/candidate is an uninstalled Phase 3 pass planner. R11/traffic-before.log L5 reproduces an occupied side and unreachable_offset at 3.70 m on the other side at station 23500 m. R11/traffic-after.log L5 allows 4.25 m where additional road exists. The normal lane keeps priority when already usable. New lanes require a moving rival, grip, front and rear body clearance, verified road through the expected return and the existing pace and traffic checks. Corner candidates still require an advantage in the planner comparison.
- R11/sweep.lua samples the surveyed lane with synthetic cars at fixed speeds and ideal path tracking. R11/sweep.log L1–8 covers an ego speed of 46 m/s, lead speeds of 25 and 36 m/s and initial separations of 52 and 32 m respectively. Both plans return to zero offset. Minimum sampled body margin is 0.697 m and minimum lateral body separation during overlap is 0.768 m in these fixtures. An earlier candidate ran short of road during the slower closing pass with a 52 m separation. The corrected version rejects that case before commitment (L9). L10–15 also check short gaps, low grip, stationary traffic, downhill clearance and the ordinary lane. These checks exclude steering error and live physics. They cannot establish A3, actual corner speed or an improved lap time.
- R11/verify-r3.log, verify-r5.log and verify-r6.log exercise the candidate in the existing traffic, pass expiry, overlap and return fixtures. Keep the candidate outside the mod pending the build 11 review. The earlier metadata and CSV work remains separate.

### Pace-09 A and B live review

R10 is C:/tmp/gt3-mission/tests/phase3/r10. Log lines below refer to R10/live.log copied before shutdown. Report A is settings/gt3-overhaul-20261217T181636Z-4-1.json and B is settings/gt3-overhaul-20261217T185207Z-5-2.json in the BeamNG current folder. The SHA-256 of B matches settings/gt3-overhaul-last-run.json. Both have buildTag gt3-p3-20261217-09, driver ai, aiSkill pro and aiRacecraft clean. L2917 and L10144 show "value=7 reason=green". Both status fields say stopped and both gates.A2.finishedCars are 0. User confirmed focus, a restart and a return to garage. Engine focus disagrees in frames.samples[].focused for 4/1638 and 84/3962 samples respectively (review.log L1,8). This does not establish a results-screen return.

| Evidence | A | B |
|---|---|---|
| cars[1].lapTimes and name | L. Weber 539.144 then 534.606 s | L. Weber 538.899 then 545.451 s. Opening laps include the start |
| gates.A2.contacts, dnfs, below7m / samples and minimumGapM | 1 contact, 1 DNF, 101/13314 below 7 m, min 0.406 m | 0 contacts, 6 DNFs, 3/17667 below 7 m, min 6.024 m |
| followingGap.fastestBelow7m.kmh | 41.103 | 0.306. No race-speed breach shown here |
| gates.D1 count, medianMs, p95Ms, PhysicsAndVLUAP95Ms | 1634, 70.199, 94.985, 42.594 | 3878, 70.129, 103.0735, 40.946. Limit 98.8 ms in prompt D1 |
| gates.P2.ai[].stopCount, laneContacts, unsafeReleases | No completed stop, 3 interrupted visits (review.log L4–6) | 6 cars stopped once, 24166 retired on lap 4 without a stop. 0 lane contacts and 0 unsafe releases |
| Downhill, GT3-Racecraft, review.log L2,9 | L5158–8251, 204 samples across 12 passes, min marginM 0.52 | L10694–10855, 119 samples across 7 passes, min marginM 0.53 |

- Downhill observations come from 17 distance bins per complete pass. No adjacent thr ≥0.80 to brk ≥0.80 and no brk >0.10 to thr >0.80 before station 10805 in either sample set (review.mjs). A recorded trail=true at L5169, 5217, 8156, 8172 and 8180. B recorded none. These are sampled commands. Continuous smoothness, clean laps and the matched human pace comparison are unmeasured. cars[].wingRequested and wingLoaded agree in both runs, including opponent values 8, 6, 10, 7, 9, 8. A has 119 GP samples and both brake events were in follow mode (L8807,8824). B has no retained GP samples.
- A L3121–3188 and L4959–4961 place 24292 off line near station 2833 with low grip. Review.log L3 counts 8 starts of reverse_straight and 8 of reverse_steer_b. L5001 says "AI 24292 DNF (recovery_no_progress)". L6030 and L6039 still show "mode=attack opp=24292" for 24103 and 24229. L6036,6860–6872,6914 show the queue and L6869 says "car 24229 hit 24040 at 0 km/h". The retired target persisted. The contact involved active cars.
- B dnfs[] has severe_crash_damage for 24040, 24166, 24229, 24292 and 24355 plus wheel_failure for 24418. L11288–11291 say "The maximum of 15000 logs was reached". L12536–12584 and L12764–12805 retain the late incidents near stations 17418 and 17521. L12489 alone cannot date the retirement of 24166. The cause of every crash cannot be recovered. During green through summary, retained error lines were GELua.core_input_actions (2730 and 936) plus the 4 cut notices (review.log L3,10). The missing interval cannot certify absence of Lua errors.
- B pit.cars[].visits[] has stationarySec 26.8–27.4, confirmed, crewStarted, fuelOK and exitGap.clear on all 6 stops (review.log L11–16). after.tyreAction says fresh_set_requested. L8855 says "value=mapped=11 reason=material_check" in A. Neither confirms appearance or tyre response. The user reported a yellow during service. Build 09 has no per-stop flag record. The unchanged yellow function fired and stayed active in a simulated sector 2 service stop (before.log L1–2). No strategy changes this run.
- A2 and D1 fail on retirements, B also exceeds D1 timing. B P2 fails the every-car rule. Neither was human-driven. No new A1 adjustment or clean-lap claim. Prior P1 and D2 failures remain. These incomplete races cannot isolate a performance regression to the downhill change.

### Recovery-10 offline review

- hazards.js.log L1–5 covers 22 hazard and 18 integration checks. Before and after compare the same stopped visitor and forward-facing runoff cases. Track incidents during pit service still trigger a yellow. Parked exclusions are withdrawn on contact, movement, rotation or an encroaching body. Map.log L1–9 uses the real surface, logged coordinates and an assumed tangent heading, not a replay of the original car orientation. Directed recovery, gap holds and stalled fallback need live verification.
- check.js.log L2–9 records LuaJIT syntax on 38 files, vehicle setup fixtures, garage fixtures, 97 assertions and 20 JSON pairs without writing engine reports. audit.log L8 checks L2. See map.log, geometry.log, control.log, settle.log, r6-battle.js.log, r5-battle.js.log, r3-compare.js.log and pit.log for the installed regressions. An initial pit test command used the battle fixture with the pit loader. The correct battle and pit suites ran separately.
- Width probe only. R10/width.lua and width.log test constant lanes. R10/corridor.lua and corridor.log use grip-limited paths, 0.25 m increments and full footprint samples every 0.5 m with a 0.55 m reserve, no rivals. At 2833 m and 12 m/s, offsets of −3.25 and +3.75 m retained 0.71 and 0.59 m. At 23500 m and 46 m/s, −4.00 and +4.25 m retained 0.66 and 0.75 m. The same templates had no qualifying option at 10765 m. This bounds selected manoeuvres only. A global width increase or a flat-out target is unsupported. Track-wide pass selection remains pending.
- R10/visual was the staging source for Crew-11. pose.log L1–5 checks 40 repeated updates with 0 redundant object moves, staged wheel props, signal, refueller, fault handling and cleanup. polish.log L1 checks 26320 triangles across the set, UVs, indices and DDS references. Physical wheels remain in place. No game rendering verdict. R10/polish contains an uninstalled metadata revision preserving the credits and dependency links.
- R10/telemetry.mjs accepts the copied log and matching archives as arguments. Each run ID prefixes its inputs, frames and hazards CSVs. Missing data stays blank. These logs predate hazards[]. telemetry.log L1–8 records 323 and 119 retained control samples, 67 and 225 focused frames above the D1 threshold. PhysicsAndVLUA exceeded half the frame on 8 and 13 of those. This does not isolate the remaining cost. No performance gate or replay claim.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | service16/audit.js.log | Installed static route check | C16 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | Every AI stopped once, 26.633–29.050 s, 0 lane contacts, 0 unsafe releases | gates.P2 and pit.cars[].visits[] | C12-B | PASS |
| A1 | 523.348 s clean, no matched human reference | weekend.laps, 32970 lap 3 | C12-B | UNMEASURED (needs user run) |
| A2 | Prior six-opponent failure. Storm with three opponents had 4 DNFs and 6 gaps below 7 m | gates.A2 | Pace-09 B, C13 storm | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | Prior failure. Storm p95 172.869 ms, 4 DNFs, focused=no, three opponents | gates.D1 | C13 storm | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pace-09 A | 2026-12-17 | Race from garage, AI P1 Pro Clean, 5 laps requested and 6 opponents | Restart after a sand trap recovery and queue | A2 and D1 failed, P2 interrupted | settings/gt3-overhaul-20261217T181636Z-4-1.json | R10/live.log L2806–9764 |
| Pace-09 B | 2026-12-17 | Restart with same field | Stopped with 6 retirements | A2, P2 and D1 failed | settings/gt3-overhaul-20261217T185207Z-5-2.json | R10/live.log L10035–13089 |
| Recovery-10 | 2026-12-17 | Hazard handling in a race | Installed, offline checks only | Needs user run | No game report written | R10/hazards.js.log, check.js.log, map.log and audit.log |
| Staged work | 2026-12-17 | Pit scene, lateral space survey, telemetry export, metadata | Scratch only | No new gate verdict | No game report written | R10/pose.log, corridor.log, telemetry.log, polish.log |
| Crew-11 | 2026-12-17 | Requested installation of the staged pit presentation with Recovery-10 retained | Installed, no new user race | Live gates unchanged | No game report written | R11/scene.log, mesh.log, check.log, hazards.log and audit.log |
| Wide pass candidate | 2026-12-17 | Phase 3 surveyed straight and blocked-lane cases | Installed in Combined-12 | A3 remains unmeasured | No game report written | R11/traffic-before.log, traffic-after.log, sweep.log, verify-r3.log, verify-r5.log and verify-r6.log |
| Combined-12 | 2026-12-17 | User requested all staged work installed together. Backup of build 11, install of combined12 stage, offline checks, state and report update | Installed. Offline checks passed | No live gate rerun. A2, P2, D1 and D2 historical fails stand. A3-A6, W1-W2, R1-R3, S1-S4, G1-G6 UNMEASURED | No game report written | combined12/installed.sha256, test.js, integration.js, ui.mjs, audit.js and phase3/r10/hazards.js runs on 2026-12-17 |
| C12-A | 2026-12-17 | Opening run | Stopped | Not a full race | No promotion | 20261217T212443Z-4-1 |
| C12-B | 2026-12-17 | Five laps, three opponents, AI drives P1 | Finished, wheel failure for 32970 | P2 PASS, zero-DNF requirement failed | D1 focused=no | 20261217T212702Z-7-2 |
| C12-C | 2026-12-17 | Storm | Stopped | Internal fallback | W1 remains unmeasured | 20261218T001554Z-8-3 |
| C13 | 2026-12-17 | Pit presentation and interface | Installed offline | L2 static PASS | Live checks pending | C13/installed.sha256 |
| C13 storm | 2026-12-17 | 3 AI, storm, 4 DNFs | Finished | A2 D1 | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T021952Z-2-1.json | C:/tmp/gt3-mission/tests/weather14/storm13.log |
| C14 | 2026-12-17 | Garage, bookings and line | Installed offline | L2 static PASS, live pending | No game report | C:/tmp/gt3-mission/tests/garage14/installed.txt |
| C15 A | 2026-12-18 | 3 opponents, two AI stops | Stopped, 3 DNFs | No promotion | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T063227Z-2-1.json | C:/tmp/gt3-mission/tests/service16/pre-install.log |
| C15 B | 2026-12-18 | Restart | Stopped before service | No promotion | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T065359Z-3-2.json | C:/tmp/gt3-mission/tests/service16/pre-install.log |
| C16 | 2026-12-18 | Parking, support and crew | Installed offline | L2 static PASS, live pending | No game report | service16/installed.txt |

## Changes

### Recovery-10 changes

Backups checked against originals under C:/tmp/gt3-mission/backup-20261217-1600-p3/. Installed hashes in R10/installed.sha256. All staged paths below are external scratch copies.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua | 15, 524, 538, 3366–3371 | 650109, missing pit state | 650110 and validated visitor station in separated lane, obstructing DNF status | Pit yellow | Recovery-10 | Feed carries hazard context |
| Same script | 3054–3072, 3109–3123, 3166, 3179–3182 | Recovery grace and unreported parking, allowance 1.5 m | Store up to 256 hazard transitions with overflow count, notify peers after DNF, allowance 2 m and heading check | A L6030 and B L11288 | Recovery-10 | Preserve DNF location, parking and control transitions in the archive |
| lua/ge/extensions/gt3RaceControl.lua | 271–272, 309–311, 336–338, 371–373, 393, 403–405, 517, 600 | All stopped visitors eligible, every DNF exempt | Classify stops and active watch on both feeds, log flag transitions and forward recovery phases | False yellows and retained obstruction | Recovery-10 | Keep live warnings for track stops |
| lua/common/gt3/nativeRaceHealth.lua | 53–126, 141, 158, 229–261, 301 | No parked footprint test, reverse first | Project body and nearby ego, check approach traffic and merge path, yield or drive forward then retain pinned fallback | A L3164–5001 | Recovery-10 | Keep moving or obstructing cars visible, avoid unnecessary reverse |
| lua/vehicle/gt3/nativeAi.lua | 70, 5766–5769, 5786–5794, 5836 | 650109, all targets retained | 650110, session retirement registry and verified parked exclusion | A L6030–6039 | Recovery-10 | Drop a parked pass target only when clear |
| Same native AI | 5914–5937, 6351–6362 | Reverse command for any recovery | Forward-only escape, parking hold, phase reporting and low-speed probe | A L3164–5001 | Recovery-10 | Avoid Arcade reverse while yielding |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-09 | gt3-p3-20261217-10 | Identify evidence | Recovery-10 | Separate build tag |
| R10/visual/lua/common/gt3/pitPresentation.lua and visual/art/shapes/gt3/pitcrew/{fuel,marshal,operator,slick}.dae | 121–132, 175–230 and model geometry | Single tyre motion, rigid hose, repeated poses | Two wheel props, socket timing, nozzle lean, hose curve, pose caching, helmet, glove, tool and rim detail | User presentation request | Staged | Scene and mesh checks only |
| R10/polish/mod_info/MEVJ59AKQ/info.json | tag_line and message | One-lap copy | 24h layout, garage instructions, limitations and requirements | Phase 8 | Staged | No live metadata change |
| R10 scratch | New files | None | Evidence snapshots, staging scripts, regression fixtures, lateral probes and CSV exports | Evaluate and isolate changes | A, B and Recovery-10 | No test code in mod |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, runs, gates, evidence, changes, blockers and next run | Waiting for 09 | A and B evidence, installed 10, uninstalled candidates | Keep live and offline results distinct | Recovery-10 | Handoff updated |

### Crew-11 changes

Backups verified under C:/tmp/gt3-mission/backup-20261217-1619-crew/. R11/installed.sha256 lists the installed files. R11/candidate.sha256 covers the separate AI candidate.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitPresentation.lua | 121–132, 175–186, 190–206, 213–230 | Repeated transforms, single tyre, rigid hose | Cached pose, gun timing, used and replacement tyres, refueller lean and hose curve | User requested staged crew | Crew-11 | Visuals only |
| art/shapes/gt3/pitcrew/fuel.dae | 4, 11–12, 19–22, 24–31, 39–40 | Earlier refueller mesh | Staged harness, helmet and glove geometry with mapped UVs | Crew detail | Crew-11 | Refuelling model |
| art/shapes/gt3/pitcrew/marshal.dae | 4, 11, 19, 21–22, 24–31, 39 | Earlier signal marshal | Staged helmet, harness and gloves | Crew detail | Crew-11 | Stop board attendant |
| art/shapes/gt3/pitcrew/operator.dae | 4, 10–12, 18–22, 24–31, 38–40 | Earlier gun operator | Detailed centre-lock socket, tool, gloves, helmet and harness | Wheel service | Crew-11 | Articulated upper body mesh |
| art/shapes/gt3/pitcrew/slick.dae | 15–16, 20, 22 | Earlier rim | Staged rim accent and fasteners | Wheel service | Crew-11 | Used and replacement props |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-10 | gt3-p3-20261217-11 | Distinguish visual installation | Crew-11 | Future archives carry new build tag |
| R11/candidate/lua/common/gt3/raceSoloBattle.lua | 1407–1409, 1441–1449, 1481–1482, 1566, 1614–1623 | Fixed reach | Conditional extra offset and return check on straights and corner candidates | Reproduced unreachable_offset | Wide pass candidate | Offline only |
| R11/candidate/lua/common/gt3/raceSoloBattlePath.lua | 4–6, 298–316, 333–339, 353, 372–378 | Uniform clearance checks | Reserve the return, check rear road width, reject uncertain junctions | Failed early narrowing experiment | Wide pass candidate | Offline only |
| R11 scratch | New files | None | Stage copy, mesh and scene checks, passing simulations, hashes and logs | Verify installed and candidate work separately | Crew-11 | No fixtures shipped |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Header, L2, runs, checks, change tables, blockers and next action | Waiting for 10 | Installed 11 and separate passing experiment | Record evidence and pending validation | Crew-11 | No live gate promoted |

### Combined-12 changes

Source stage: C:/tmp/gt3-mission/tests/combined12/stage. Installed hashes: combined12/installed.sha256. Rollback: C:/tmp/gt3-mission/backup-20261217-build11-full.

| File | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua, raceSoloBattlePath.lua | Build 11 planner | Wide pass candidate: WIDE_OFFSET 4.25, M.roomToClear, rear corner margin, wideLane flag | Install staged Phase 3 work | Combined-12 | Wider line on surveyed straights when 3.7 m is not enough |
| lua/common/gt3/gt3WeatherBridge.lua | None | Internal wetness model, 3 sectors, drying line, events and cycle, optional MK backend, clock and lights | Phase 5 | Combined-12 | Weather and time of day affect grip, pace and lights |
| lua/common/gt3/raceWeekend.lua, weekendRules.lua, lua/vehicle/gt3/weekendCar.lua | None | Race weekend state, series, career, classes, adaptive skill, penalties, flags, damage loss, replay and CSV | Phases 4, 6, 7 | Combined-12 | Weekend options and car modifiers |
| lua/common/gt3/weekendTrials.lua | None | Settings-only trials for A3, A4, A5, flags, weather, damage, engine, gearbox, penalties | Phase 3-6 tests | Combined-12 | Off unless test settings file is enabled |
| mission script.lua, gt3SessionFlow.lua, gt3RaceControl.lua, pitDirector.lua, nativeAi.lua | Build 11 | Weekend hooks, feed fields, class and penalty sums, weather in pit strategy, red flag hold, car grip and power | Integrate weekend | Combined-12 | Mission, HUD and cars use weekend state |
| lua/common/gt3/overhaulReport.lua | gt3-p3-20261217-11 | gt3-20261217-12 and service_box placement | Tag build | Combined-12 | Archives carry combined tag |
| mod_info/MEVJ59AKQ/info.json | Build 11 text | Build 12 description | Phase 8 | Combined-12 | Version 3.1, credits and links kept |
| ui/modules/apps/GT3RaceEvents/app.html, app.js, session.css | Build 11 UI | Race weekend and Replay & data pages, standings, replay player, CSV export, class and penalty columns, seated status | Phases 7-9 | Combined-12 | New garage UI. Not viewed in game |
| ui/modules/apps/GT3Timing/app.js, GT3Tower/app.js | Build 11 | Class name with class position | Phase 4 | Combined-12 | Class position in timing and tower |
| OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Build 11 | Build 12 state, checks, features, limits and rollback | Record state | Combined-12 | No live gate promoted |

### Build 13 file changes

Line ranges use old start,count → new start,count. A missing count means one line. New geometry uses the source file line range.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Build 12 notes | Build 13 features | Describe the changes in the mod menu | JSON parsed | C13 offline |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 12 | Build 13 | Match archives to installed code | Tag checked | C13 offline |
| lua/common/gt3/pitPresentation.lua | 135,0 → 136,14 / 152 → 166,9 / 168 → 190,10 / 186,0 → 218,3 / 188,2 → 222,11 / 198 → 241 / 210,0 → 254,10 / 214,4 → 267,5 / 219,3 → 273,3 / 227 → 281,2 | Linked static poses | Pivoted heads and tools, jacks, hose, inspection and release | Synchronise the visible stages with service | Scene and failure isolation fixtures passed | C13 offline |
| art/shapes/gt3/pitcrew/airjack.dae | new 1–21 | No separate mesh | Smooth shaded, UV mapped airjack model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/board.dae | 13,2 → 13,2 / 16,3 → 16,3 | Build 11 mesh | Smooth shaded, UV mapped board model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/checklight.dae | new 1–17 | No separate mesh | Smooth shaded, UV mapped checklight model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/fuel.dae | 4,2 → 4,2 / 7,2 → 7 / 10,0 → 10 / 12,2 → 12,2 / 15,2 → 15 / 18,0 → 18 / 20,3 → 20,3 / 24,8 → 24,8 / 33 → 33 / 35,2 → 35 / 38,0 → 38 / 40 → 40 | Build 11 mesh | Smooth shaded, UV mapped fuel model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/gunner.dae | new 1–37 | No separate mesh | Smooth shaded, UV mapped gunner model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/helmet.dae | new 1–33 | No separate mesh | Smooth shaded, UV mapped helmet model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/kneel.dae | 4 → 4 / 8 → 8,2 / 12,3 → 13,4 / 17 → 19 / 19 → 21,2 / 24 → 27,2 | Build 11 mesh | Smooth shaded, UV mapped kneel model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/marshal.dae | 4,2 → 4,2 / 7,2 → 7 / 11,3 → 10,3 / 15,2 → 14 / 19,4 → 17,4 / 24,8 → 22,7 / 33 → 30 / 35,2 → 32 / 39,2 → 35,2 | Build 11 mesh | Smooth shaded, UV mapped marshal model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/operator.dae | 4 → 4 / 10,3 → 10,2 / 18,5 → 17,4 / 24,8 → 22,7 / 38,3 → 35,2 | Build 11 mesh | Smooth shaded, UV mapped operator model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/release.dae | 11,2 → 11,2 / 14,3 → 14,3 | Build 11 mesh | Smooth shaded, UV mapped release model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/slick.dae | 4 → 4 / 9 → 9,2 / 14,3 → 15,4 / 18 → 20 / 20,3 → 22,4 / 28 → 31,2 | Build 11 mesh | Smooth shaded, UV mapped slick model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/standing.dae | new 1–29 | No separate mesh | Smooth shaded, UV mapped standing model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/stop.dae | 11,2 → 11,2 / 14,3 → 14,3 | Build 11 mesh | Smooth shaded, UV mapped stop model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/takeoff.dae | new 1–29 | No separate mesh | Smooth shaded, UV mapped takeoff model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| ui/modules/apps/GT3Cluster/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3CrewChief/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Draft/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Health/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Leaderboard/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Pilot/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3RaceControl/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3RaceEvents/app.html | 2,2 → 2,2 / 12 → 12 / 20,0 → 21,2 / 31 → 33 / 42 → 44 / 167 → 169 / 181 → 183 / 196 → 198 / 200,0 → 203 / 251 → 254 / 253 → 256 / 612,0 → 616 | Older navigation and service card | Weekend shortcut, small-screen fallback, replay link and individual indicators | Expose controls and reduce race clutter | Template and HUD fixtures passed | C13 offline |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12 / 70 → 70 / 743 → 743,2 / 757 → 758,2 / 765 → 767,12 | Common tyre flash | Staggered timers, meter and clearance feedback | Identify individual work stages | HUD checks passed | C13 offline |
| ui/modules/apps/GT3RaceEvents/session.css | 1175,0 → 1176,96 | Two-tab layout and common flash | Three tabs, contrast, compact styles, wheel and job states | Fit controls and prioritise driving cues | Offline layout preview | C13 offline |
| ui/modules/apps/GT3Relative/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Shared/gt3-theme.css | 2 → 2 / 16,2 → 16,2 / 24 → 24 / 28 → 28 / 30 → 30 / 34,2 → 34,2 / 42,0 → 43,28 | Previous shared palette | HUD surfaces, focus rings, type and reduced motion | Improve legibility across apps | Styles linked | C13 offline |
| ui/modules/apps/GT3Ticker/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Timing/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Tower/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3TrackMap/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections above Historical evidence | Build 12 pending | C12 archives and C13 checks | Preserve run provenance | Live review pending | C13 offline |

### Build 14 file changes

Old start,count → installed start,count. A missing count means one line.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| ui/modules/apps/GT3RaceEvents/app.html | 3 → 3, 7,2 → 7,2, 64 → 64,18, 70,0 → 88, 82 → 100, 84,2 → 102,2, 103 → 121, 110 → 128, 118 → 136, 149,2 → 167,2, 152,2 → 170,2, 199,0 → 218,29, 207 → 254, 212,15 → 258,0, 253 → 285,2, 273 → 306, 387,3 → 420,3, 396 → 429, 399 → 432 | Native dropdowns and single stop | Inline selectors, route and elevation, per-lap service | Make race and setup options reachable | Select individual visits before the finish | C14 |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12, 599 → 599, 719,0 → 720,75, 723,0 → 799, 1035 → 1111, 1055,0 → 1132,4, 1071 → 1151, 1075 → 1155, 1078 → 1158, 1090 → 1170, 1891,0 → 1972,4, 1902 → 1986 | Child-scope preset values and one draft | Parent-scope preset editing and independent stop drafts | Avoid lost selections | Save, remove and edit bookings with fuel forecast | C14 |
| ui/modules/apps/GT3RaceEvents/session.css | 1271,0 → 1272,113 | Narrow overlay | Scrollable controls, overview and pit editor | Keep strategy accessible | Compact layout for smaller windows | C14 |
| lua/common/gt3/pitDirector.lua | 3,0 → 4, 58 → 59,10, 62,0 → 73,9, 68,0 → 88, 73,0 → 94, 185 → 206,10, 217,0 → 248, 351,0 → 383, 407 → 439,4 | Single call or auto | Use scheduled visits for the player car at pit approach | Link service to lap | Own AI follows the schedule. Opponents retain automatic strategy | C14 |
| lua/common/gt3/pitSchedule.lua | New 1–63 | Absent | Validate, sort, save and activate stops | Reject stale, duplicate and final laps | Guard service and support future changes | C14 |
| lua/ge/extensions/gt3SessionFlow.lua | 3,0 → 4, 270,0 → 272, 297,0 → 300, 563 → 566, 871,0 → 875,2, 2219,0 → 2225, 2403,0 → 2410,5 | Single request | Garage intent list, broadcast and session command | Persist across garage visits | Live edits stay in this race | C14 |
| lua/common/gt3/nativeSurface650.lua | 162,0 → 163,20, 188,0 → 209 | Centre path at the fast GP right | Cubic lateral spline from 3040 to 3520 m gated by the verified route hash | Use more road with smooth joins | Dry planner minimum ceiling 205.13 to 275.37 km/h | C14 |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 13 tag | gt3-20261217-14 | Identify evidence | Separate prior reports | C14 |
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Development build 13 | Garage and pit instructions for build 14 | Explain new controls | Visible in mod description | C14 |

### Build 15 file changes

Line ranges are mod file lines. New file uses 1–310. Backup is C:/tmp/gt3-mission/backup-20261217-232852-warmup/.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| ui/modules/apps/GT3RaceEvents/app.html | 3, 5 | CSS stamp 2026-12-17-weekend-12; pit HUD hidden when session.green | Stamp 2026-12-18-garage-15; HUD shown during green when pit view is open | Pit HUD did not show during the race | HUD stays visible while pitting | C15 offline |
| ui/modules/apps/GT3RaceEvents/app.js | 12 | Stamp 2026-12-17-weekend-12 | Stamp 2026-12-18-garage-15 | Refresh cached UI assets | New HTML/JS loads | C15 offline |
| lua/common/gt3/pitLane.lua | 8–27, 103–137 | 30 m diagonal box slide; 7.5 m/s near box; stop margin 0.35; apron hold | 9 m blend, 5 m flat box line; gain 7.5; 6.0 m/s near box; stop margin 1.5; look-ahead at flat section | Cars cut diagonally across the apron and stopped misaligned | Lane-centred entry/exit and aligned stop in box | C15 offline lane check |
| lua/common/gt3/warmupDirector.lua | New 1–310 | No warm-up controller | Per-car BOX_WAIT, LANE_OUT, TRACK, APPROACH, LANE_IN state machine with release gaps, stuck recovery, pause and repeat | AI warm-up during garage | AI cars leave, lap, return and can go out again | C15 stub test |
| lua/ge/extensions/gt3SessionFlow.lua | warm-up hooks, requestStart, update, finish/stop | No warm-up lifecycle or damage reset | Start/update/pause warm-up; teleport AI to boxes on wait; no extra grid reset in stage | Warm-up control without duplicate rolling-start reset | AI warm-up pauses at start; safeTeleport alone resets cars at grid | C15 offline |
| lua/vehicle/extensions/gt3PitService.lua | 3, 102–125, 148 | Fuel only during stop; no baseline | Per-run raceFuel baseline; prepareRace repairs remaining damage, resets fuel and tyres; resetTyres/setFuel helpers | Restore fuel, fresh tyres and clean damage at race start | Race start repairs damage only if safeTeleport left any, then resets fuel and tyres | C15 offline |
| gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua | 1591–1598 | No race-start service reset | Queue prepareRace for each formation car with player setup fuel and compound | Reset all cars at race start | AI and player fuel/tyres reset | C15 offline |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-20261217-14 | gt3-20261218-15 | Identify build | Archives carry new tag | C15 offline |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | Build 14 pending | Build 15 changes, checks and pending live items | Record exact state | Handoff updated | C15 offline |

### Build 16 file changes

Old start,count → installed start,count. A missing count means one line. Model changes cover the whole geometry.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| art/shapes/gt3/pitcrew/sleeve16.dae | new 1–25 | Absent | Upper arm and elbow pad | Move independently | Shoulder follows suit | C16 |
| art/shapes/gt3/pitcrew/glove16.dae | new 1–33 | Absent | Forearm, cuff and glove | Articulate wrist | Follows tool and tyre grip | C16 |
| art/shapes/gt3/pitcrew/collar16.dae | new 1–25 | Absent | Sliding sleeve | Show actual ram extension | Sleeve follows car height | C16 |
| art/shapes/gt3/pitcrew/operator.dae | 1–37 → 1–33 | Oval torso | Tailored suit, radio, seam panels | Improve silhouette | Separate shoulder anchors | C16 |
| art/shapes/gt3/pitcrew/kneel.dae | 1–29 → 1–29 | Static leg forms | Kneeling legs, boots and pads | Lower centre of effort | Grounded stance | C16 |
| art/shapes/gt3/pitcrew/standing.dae | 1–29 → 1–29 | Standing primitives | Boots, cuffs and coveralls | Support fuel and inspection poses | Foot contact | C16 |
| art/shapes/gt3/pitcrew/helmet.dae | 1–33 → 1–37 | Round shell | Profiled full-face shell and wraparound visor | Improve head detail | Separate radio and chin guard | C16 |
| art/shapes/gt3/pitcrew/gunner.dae | 1–37 → 1–33 | Arms fused to tool | Independent socket and impact wrench | Anchor to nut | Measured wheel alignment | C16 |
| art/shapes/gt3/pitcrew/fuel.dae | 1–41 → 1–45 | Old suit and hose | Fitted suit and coupling | Coordinate hose | Refuelling posture | C16 |
| art/shapes/gt3/pitcrew/marshal.dae | 1–37 → 1–33 | Old signal suit | Fitted suit and wand | Match crew kit | Inspection and release | C16 |
| art/shapes/gt3/pitcrew/airjack.dae | 1–21 → 1–25 | One static prop | Foot and piston | Separate ground and car motion | Extends with matching collar | C16 |
| lua/common/gt3/pitLane.lua | 8,5 → 8,3, 16,9 → 14,2, 99 → 90, 123,0 → 115,2, 128,0 → 122,11, 133 → 137,4, 135,0 → 143,3 | 4 m turn, 1.5 m early stop | Longer entry and exit curves, reduced approach speed and heading correction | Stop straight | 36 offline approaches, max yaw 1.65 degrees rounded up | C16 |
| lua/common/gt3/pitDirector.lua | 155,0 → 156,37, 161,0 → 199,7, 167,0 → 212, 172 → 217,20, 318 → 382,6, 403 → 472,7, 420 → 495,11, 458,4 → 543,2 | Root marker and service timer | Measured wheel centre, support commands and readback, tighter missed-stop handling | Match visible car to box | Records position, lift and return | C16 |
| lua/common/gt3/pitPresentation.lua | 18,0 → 19,66, 20,0 → 87, 75 → 142,13, 77 → 156, 80,2 → 159,2, 83 → 162, 85 → 164, 153,0 → 233,3, 184,0 → 267, 186 → 269, 190,4 → 273,11, 195 → 285,5, 198,2 → 292,16, 202 → 310, 204 → 312,9, 206,9 → 321,0, 216,16 → 323,19, 233,9 → 343,32, 243,7 → 376,12, 253,0 → 392,2, 340,0 → 481, 350,0 → 492 | Estimated corners and rigid tools | Wheel axes, two-link arms, jointed jacks and conditional mesh swap | Match car and work | Restores individual alpha on interruption | C16 |
| lua/vehicle/extensions/gt3PitService.lua | 23,0 → 24,2, 178,0 → 181 | Freeze and limiter | Pass support command only during service hold | Release on timeout | Clears support on stop | C16 |
| vehicles/scintilla/lua/controller/gt3PitLimiter.lua | 82,0 → 83,62, 83,0 → 146 | Speed controller only | Bounded cluster acceleration during locked service | Raise and lower vehicle | Cutout on motion, unfreeze and heartbeat loss | C16 |
| lua/vehicle/gt3/nativeAi.lua | 6460,0 → 6461,3 | Root-node steering | Use measured axle offset | Match stop reference | Shared box target | C16 |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12, 838 → 838,5, 852 → 856, 869,2 → 873,2 | Duration only | Lift height in mm and revised alignment cues | Report physical movement | Check warning on failed raise | C16 |
| ui/modules/apps/GT3RaceEvents/app.html | 3 → 3 | Garage 15 cache key | Service 16 cache key | Load updated JS and CSS | Versioned HUD | C16 |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 15 | gt3-20261218-16 | Identify evidence | Fresh report tag | C16 |
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Development 14 | Development 16 | Describe service | Updated mod listing | C16 |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | C15 pending | C15 evidence and C16 installation | Record changes | Live checks pending | C16 |

## Open blockers

Build 16 requires in-game verification. Gate evidence remains historical. Human P1, full-field performance, actual jack height, wheel visibility and adjacent box clearance are open. Keep prior attempt limits. Weather is deferred.

## Next action

Match buildTag and runId after the first fresh stop. Check pit.cars[].visits[] fields parking, jackPeakM, hubPeakM, jackOK, jackDownM, wheelVisual, confirmed and releaseSec against GT3-Pit box_pose, jack_raised or jack_unverified, jack_down and service_readback. Review any GT3-Pit or Lua errors.

---

## Historical evidence

Older instructions below only apply to their original builds.

### Pace-08 live review

R9 = C:/tmp/gt3-mission/tests/phase3/r9/. The archive C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T174108Z-4-1.json matched gt3-overhaul-last-run.json by SHA-256 at review. Log references below use R9/live.log, captured from current/beamng.log before shutdown. L2821 and L2932 show the request and green on gt3-p3-20261217-08. L5620 says “reason=stopped”. The report has status=stopped, endPhase=RACING, raceSec=831.720, laps=5 requested, gates.A2.finishedCars=0. The user confirmed focus and return to garage. The record cannot verify a normal results screen.

- **GP merge verified for the observed passes.** R9/review.log L4–10 aggregates L4119–4229. All 6 opponents logged 12 clear, non-pit samples apiece. Speed rose at every sample, from 149.4–150.6 to 218.7–220.1 km/h. All 72 samples have brake=0.000. L4176 has “throttle=0.974 brake=0.000 pit=false mode=clear”. The other 71 show full requested power. The retired car never reached this sector. These are sampled commands before final pedal guards.
- **Setup verified.** cars[0..6].wingRequested and wingLoaded match at 8, 8, 6, 10, 7, 9, 8. This verifies the loaded values only. One lap per opponent cannot isolate the drag or cornering benefit.
- **A1 UNMEASURED.** cars[1..6].lapTimes[0] ranges from 538.192 s (L. Weber) to 553.036 s (S. Novak), spread 2.758% of fastest (R9/review.log L4–10). For context, settings/gt3-overhaul-20261217T152019Z-4-1.json cars[0].lapTimes[0] was 540.462 s. The fastest observed opening lap was 2.269 s quicker, with a different leader and a retirement. Neither the recorded human comparison nor clean multi-lap medians are available.
- **Trail braking active, smoothness incomplete.** R9/review.log L10 sums 3789 trailSteps and 309 exitSteps over 1048 regular samples, with positive trailSteps in 510 windows. L3484 shows “trailSteps=14”. L3493 has “s=10835.8 brake=0.280 trailSteps=0”. Counters establish activation, not a continuous pressure trace. The crash cannot be attributed to the trail filter or wing alone.
- **A2 FAIL.** gates.A2 has samples=10276, minimumGapM=8.8843, below7m=0, contacts=0, dnfs=1, followClearChanges=571 and quickReversals=52. followingGap.allModesMinM=4.394 includes other modes. The qualifying streak remains 0/5. dnfs[0] identifies AI-driven 24096, lap 1, severe_crash_damage. In clear air L3531–3534 shows “thr=0.00 brk=0.11”, then “thr=1.00 brk=0.00”, then “thr=0.00 brk=0.99” and yaw reaching -0.77. L3498–3499 shows surface_drop at 136 km/h and station=10844. L3544–3545 shows “damage 1881 (+1879)” at station=10859. L3586 records the retirement. The old off field measures battle offset, so the exact tracking error is unknown.
- **P2 incomplete.** gates.P2.ai[].stopCount and L5612–5618 show zero stops. Crew rendering and the staggered strategy were not exercised. Earlier P1 and P2 failures remain.
- **D1 FAIL.** gates.D1 has medianMs=72.2698, p95Ms=102.5609 against 98.8 ms, PhysicsAndVLUAP95Ms=43.2259 and count=1179. L5619 says “focused=no”. Of frames.total=1236, 57 samples were marked unfocused between t=1124.096 and 1232.009 (R9/review.log L2). The 1121st focused sample sorted by frameMs confirms the reported p95. R9/review.log L1 counts 546 error lines from GELua.core_input_actions during L2821–5621, including duplicate Scintilla actions at L5382. No other error source appeared in that interval.

### Pace-09 offline review

The incident motivated one change to AI corner entry. The survey did not change. The GP merge geometry and wing setup remain installed. The planner now keeps the apex minimum when its preview extends past the apex, tests coasting before adding power between brake applications and reduces power while yaw diverges. It discounts short-lived compression support only on the measured downhill bend. The first offline candidate affected unrelated corners and was narrowed before installation. There is no imposed speed cap or change to damage rules.

- R9/plan-before.log and plan-installed.log at station 10805 show a nominal 168 to 160 km/h target. R9/delta.log compares 5074 plan rows, 7 lower ceilings and 40 targets reduced by more than 0.05 km/h. Peak target reduction was 7.554 km/h at 10790 m. This comparison concerns the envelope, not live lap time.
- R9/before.log and corner-installed.log, final three rows. The ideal-line simulation tried five entries at each of 0.050, 0.075 and 0.100 s. Brake-to-power pulses with a slower corner ahead fell from 3+1+2 to 0+0+0. Power-to-hard-brake transitions fell from 5+4+3 to 3+4+3. Peak brake still reached 1.00. Mean segment time increased from 3.130–3.160 to 3.220–3.240 s. The fixture has no suspension, full tyre dynamics or wheel torque actuator. This cannot certify stability.
- R9/settle-before.log and settle-after.log L3–6 show the synthetic 177 km/h entry after a 0.11 brake command changed from full throttle to coast. The yaw divergence and apex probes also suppressed premature power. Settled exit remained 1.00 and emergency braking was unchanged. R9/control-installed.log and car-installed.log L1–2 retain the merge, traffic, grip, stop and slide checks. R9/geometry-installed.log retains 889 clearance checks. R9/probes.log verifies 17 downhill bins and 12 merge bins. Race diagnostics enable the new downhill trace of commands sent to input.event.
- R9/check.log verifies LuaJIT syntax, engine configuration fixture, garage starts, 97 assertions and 20 in-memory JSON pairs. R9/audit.log L8 passes static L2. R9/traffic.log, commit.log and merge.log cover the traffic regressions. Build 09 requires a live run.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R9/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pace-09 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | 11 stops, longest stationary 54.55 s including 28.15 s hold, no recorded unsafe releases or lane contacts | pit.cars[0].visits[0], gates.P2, L8633 | AI-05 live | FAIL |
| A1 | Opening laps 538.192–553.036 s, no matched human reference or clean medians | cars[1..6].lapTimes[0] | Pace-08 live | UNMEASURED |
| A2 | Zero contacts or follow gaps below 7 m, 1 DNF, stopped | gates.A2, R9/live.log L3586. Streak 0/5 | Pace-08 live | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | p95 102.561 ms, focused=no, stopped, 1 DNF | gates.D1 and R9/live.log L5619–5621 | Pace-08 live | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pace-08 live | 2026-12-17 | 5 laps requested, 6 opponents, AI P1 Pro Clean. User confirmed focus and garage. Engine focus mixed | Stopped during racing. One lap for each opponent, player car retired | A2 and D1 FAIL, A1 and P2 incomplete | settings/gt3-overhaul-20261217T174108Z-4-1.json | R9/live.log L2821–5622 |
| Pace-09 | 2026-12-17 | Downhill brake and throttle handoff | Installed, offline only | Live trial pending | No game report written | R9/check.log, settle-after.log, corner-installed.log, delta.log |

## Changes

### Phase 3 downhill braking

Backups verified under C:/tmp/gt3-mission/backup-20261217-1403-pace/ before editing. R9/installed.sha256 records the installed result.

| File | New lines | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloPlanner.lua | 4, 75, 147–154, 161–162 | Revision 08, uniform compression credit | Revision 09, reset brake history and taper vertical support at 10765–10840 m | Avoid relying on transient compression in the recorded run-off | Pace-09 | Earlier downhill braking |
| lua/common/gt3/raceSoloPlanner.lua | 1076–1080, 1247–1270, 1400 | Preview could skip apex and reapply full power | Retain apex minimum, coast forecast after braking and yaw-sensitive power release | L3531–3534 alternating pedals | Pace-09 | Fewer synthetic throttle pulses, reports bendHold |
| lua/vehicle/gt3/nativeAi.lua | 6297–6312 | Sparse summaries, tactical offset | Distance bins with final input commands, yaw, line and body margins | Check actual approach | Pace-09 | Diagnostics only |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-08 | gt3-p3-20261217-09 | Separate new evidence | Pace-09 | Reject stale reports |
| R9 scratch | New files | None | Live log snapshot, review, planner and telemetry probes, stage scripts and regression logs | Verify before installation | Pace-08 live and Pace-09 | No test files shipped |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, gates, runs, evidence, changes, blockers and handoff | Awaiting build 08 | Partial race and installed 09 | Retain failures and distinguish offline results | Pace-09 | New run pending |

## Open blockers

- The solo crash and interrupted race prevent A2 and D1 acceptance. A1 needs a recorded human reference and clean AI laps. A3–A5 have no live verdict.
- The run ended before service. P1, P2 and D2 retain earlier failures. External duplicate input actions are outside the mod. The reported focus discrepancy remains unresolved.

## Next action

Review the focused five-lap build 09 archive and log for the downhill turn, GP merge, finishes, pit visits, contacts and performance.

---

## Archived pace, pit and traffic reports

Earlier build status and instructions below are historical. Use the build 09 test above.

### Pace-08 offline evidence

The user reported braking where the Nordschleife returns to the GP straight and requested more race pace and setup variety. The previous live archive settings/gt3-overhaul-20261217T152019Z-4-1.json has buildTag gt3-p3-20261217-05. R6/live.log L14421 is an example of the old GT3-Racecraft sample without a station. It cannot identify where a car lifted. No new live verdict is available.

**Using the changes.** Normal race grids apply rear wing settings to the opponent group in spawn order. M/script.lua L2032 defines 8, 6, 10, 7, 9, 8, repeated for larger grids. The intended tradeoff is drag against rear grip. Player setup, livery parts and pressures are preserved. A missing configuration keeps the original car. Matched validation retains identical cars. An absent wingLoaded means JBeam did not provide a readable value. The live speed and balance effect of these settings remains unmeasured. With diagnostics enabled, the merge samples include the planner command before the final driveCar overrides, with a separate pit indicator. The regular counters show controller activity between samples.

**Reproduction and checks.** R8 = C:/tmp/gt3-mission/tests/phase3/r8/. The Fengari tests use the installed surface and calibration with a fixture for map verification. The ideal-line driving comparison integrates the controller command with a simplified acceleration model and no wheel torque actuator or other cars. It cannot establish lap pace, tyre behaviour or a safe live speed.

- R8/before.log L95 shows `24865  target 125 max 125 k  12.1` in km/h and curvature per km. The profile traced the short centreline jog. R8/geometry.log L1–2 reports 889 body samples at 0.25 m (geo.lua), left and right clearances 3.167 and 3.406 m, maximum deviation 1.708 m, peak curvature 0.001668/m and minimum planned speed 284.255 km/h across the repair. This is a ceiling. A different source hash kept the original survey.
- R8/drive-before.log and drive-after.log L1–2, car.lua cases from 24780 to 24965 m at 46 and 56 m/s entry. Brake ticks above 0.015 changed from 25 and 34 to zero in both cases. Both now have minThrottle=1.00. The modelled 46 m/s case ended at 208.34 km/h. L4–7 measure largest single brake release in a bend at dt=0.050 s. Drops changed from 0.384 to 0.256, 0.450 to 0.450, 0.371 to 0.227 and 0.450 to 0.273. The 24400 m case retains the original peak drop. Some cases spend an additional step on the brake.
- R8/sweep.log L1 compares support enabled against disabled on the new line under ideal conditions. Of 5074 plan rows, 18 corner ceilings and 26 target speeds rose. The largest corner ceiling gain was 0.992 km/h at 2860 m. No blanket lap gain is inferred. R8/control.log L1–4 tests the merge, traffic, low grip, slide, GP turn and stop at four control intervals. R8/probe.log L1 checks aero response bounds and 12 merge sample bins.
- R8/check.log L1–9 checks 38 LuaJIT syntax files, engine configuration loader with mock vehicle data, unchanged liveries and fallback, garage starts, 97 assertions and 20 in-memory JSON pairs. R8/audit.log L8 has PASS L2 installed static only. R8/traffic.log, commit.log and merge.log retain the traffic checks. No BeamNG launch or settings write.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R8/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pace-08 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | 11 stops, longest stationary 54.55 s including 28.15 s hold, no recorded unsafe releases or lane contacts | pit.cars[0].visits[0], gates.P2, L8633 | AI-05 live | FAIL |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=24, minimumGapM=4.024, contacts=0, dnfs=0 | 5 laps, 6 opponents, streak 0/5 | AI-05 live | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=103.503, focused=no, finished, duplicate input errors | R6/live.log L2957,11274,12675 | AI-05 live | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pace-08 | 2026-12-17 | GP merge, corner speed, trail braking and opponent wings | Offline checks only | A1 unmeasured, A2, P2, D1 pending retest | No game report written | R8/geometry.log, control.log, drive-after.log, check.log |

## Changes

### Race pace and grid tuning

Backups verified before editing under C:/tmp/gt3-mission/backup-20261217-1322-pace/. M is gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla. The build is installed in the unpacked race mod. R8/installed.sha256 identifies the resulting files.

| File | New lines | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/nativeSurface650.lua | 22–41, 91–95, 178–188 | Centreline kink | Hash-bound horizontal quintic from 24800 to 25020 m matching both end derivatives | Remove the spurious bend | Pace-08 | Steering, projection and force planning share a continuous line. Road edges and altitude unchanged |
| lua/common/gt3/raceSoloPlanner.lua | 4–5, 178–187 | Traffic revision and binary straight allowance | Pace revision and tapered clearance, vertical and curvature allowance | Reduce target steps | Pace-08 | Original risk limits and force solve remain |
| lua/common/gt3/raceSoloPlanner.lua | 282–323, 354–366, 880, 917–918, 999–1009 | Attack-only margin recovery, fixed exit reserve | Loaded stable bends, bounded approach braking and slip-dependent exit | Spend available grip | Pace-08 | Conditional on support, clear road and usable load |
| lua/common/gt3/raceSoloPlanner.lua | 1317–1348, 1361 | Fixed pressure release and small-demand pedal spike | Grip-sensitive trail release with bounded residual pressure | Reduce brake steps on turn-in | Pace-08 | Unchanged emergency, traffic, edge and recovery priority |
| M/script.lua | 16–25, 212–213, 829, 1773–1779, 2030–2056, 2064–2068, 2116 | Named configs, validation-only spawn wrapper | Resolve bundled livery, vary wing in memory, recover filename, request aero measurement | Physical setup differences | Pace-08 | No writes to car files or player setup |
| lua/vehicle/gt3/nativeAi.lua | 6092–6096, 6149–6163, 6273–6288 | Optional draft-only aero and sparse samples | Bounded measured aero on race approaches, trail and exit counters, GP samples every 25 m | Verify pace and adjust for lost downforce | Pace-08 | Preview cannot exceed the calibrated aero model |
| lua/common/gt3/overhaulReport.lua | 3, 154–159 | Build 07, no per-car wing | Build 08, requested and loaded wing | Detect clamping and stale runs | Pace-08 | Missing data stays absent |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, gates, runs, evidence, test, changes, next action | Pit-07 handoff | Pace-08 handoff and historical results | Track open gates | Pace-08 | No new live pass |
| R8 scratch folder | New files | None | Lua and Bun probes, edit scripts, logs and hashes | Compare before and after | Pace-08 | No test scenarios shipped |

## Open blockers

- The previous live A2, P2 and D1 failures remain until retested. P2 exit flags and true rejoin clearance need separate review. The combined build has no live pit texture or scheduling evidence.
- External duplicate Scintilla input actions remain out of scope. P1 and D2 retain prior failures. A1 and A3–A5 remain unmeasured.
- Pace-08 requires a focused live run. A1 still requires a clean recorded human reference in matching conditions. The offline sweep does not establish a lap-time change.

## Next action

Review the new build tag and race log after the focused five-lap race. Inspect the GP merge in clear air, wing readback, pit strategy and textures, traffic, contacts and frame time.

---

## Archived pit and traffic reports

Earlier build status and test instructions below are historical. Use the race pace test above.

### Pit strategy and texture installation

The user requested both staged fixes together. Build gt3-p3-20261217-07 installs them on top of AI-06. The last game report at install time still had runId=20261217T152019Z-4-1 and buildTag=gt3-p3-20261217-05. There is no new live verdict.

Normal AI stops for a five-lap race are staggered by physical box number. Boxes 1, 4 and 7 are due from lap 2, boxes 2 and 5 from lap 3, and boxes 3 and 6 from lap 4. Low fuel, wear, damage or neutralisation can bring a stop forward. The strategy reserves 0.65 laps of estimated fuel when more than one lap remains, otherwise 0.3 (pitLane.lua L54–60). Manual plans, speed limiter, apron clearance, traffic holds and stationary timing are unchanged. The crew and boards use the original material names with BC1 textures.

**Offline evidence.** R7 = C:/tmp/gt3-mission/tests/phase3/r7/. The installed pit modules and 11 textures match the staged files by SHA-256.

- R7/wave.log L1–9 matches R6/wave-after.log byte for byte. In the synthetic seven-car test all cars stopped once and stationary times ranged from 26.8 to 27.8 s. The separate fuel fixture had no extra fuel stops. The corresponding R6/wave-before.log recorded a 55.1 s maximum and 4 repeats. R7/order.log L1 covers 147 decisions with varied grid positions.
- R7/dds.log L1–12 verifies the 11 installed BC1/DXT1 files, all 8 mip levels per file, material names and decoded colours against backups. R7/scene.log L1–4 covers crew motion and fallback, including an intentionally injected failure. Actual texture loading and camera appearance require a live stop.
- R7/check.log L2–8 shows both garage fixtures, 95 assertions, zero disk report writes and 20 in-memory JSON pairs. R7/director.log, lock.log and traffic.log cover service, limiter and overlap regression tests. R7/audit.log L8 records the installed static L2 result.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R7/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pit-07 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | 11 stops, longest stationary 54.55 s including 28.15 s hold, no recorded unsafe releases or lane contacts | pit.cars[0].visits[0], gates.P2, L8633 | AI-05 live | FAIL |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=24, minimumGapM=4.024, contacts=0, dnfs=0 | 5 laps, 6 opponents, streak 0/5 | AI-05 live | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=103.503, focused=no, finished, duplicate input errors | R6/live.log L2957,11274,12675 | AI-05 live | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pit-07 | 2026-12-17 | Combined pit strategy and BC1 texture installation | Offline checks passed | Live P2, graphics, A2 and D1 pending | No game report written | R7/wave.log, order.log, dds.log, scene.log, check.log, audit.log |

## Changes

### Combined pit installation

Backup C:/tmp/gt3-mission/backup-20261217-1313-pit/ contains 16 verified pre-existing files with relative paths preserved.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 186 | Grid slot | Physical box number | Keep wave assignment tied to the apron | Pit-07 | Same plan after grid reorder |
| lua/common/gt3/pitLane.lua | 54–60 | Two waves, 0.3-lap reserve | Three waves, 0.65-lap reserve with multiple laps left | Reduce holds and fuel repeats | Pit-07 | Retains urgent stops and checks |
| art/shapes/gt3/pitcrew/ssc_pit_{carbon,cloth,gold,ice,led,mint,orange,red,rubber,silver,visor}.dds | Entire binary files | Uncompressed BGRA | BC1/DXT1 mip chains | Build 05 DDS decoder errors | Pit-07 | Same material paths and mesh UVs |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-06 | gt3-p3-20261217-07 | Distinguish combined install | Pit-07 | Reject stale evidence |
| R7/dds.js, order.js, order.lua, pit.js, report.lua, check.js, audit.js and logs | New scratch files | None | Texture, schedule and regression checks | Validate installed files | Pit-07 | Offline only |
| R7/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, session, runs, evidence, changes and handoff | Both fixes staged | Installed together as requested | Track status | Pit-07 | Prior results retained |

## Open blockers

- The previous live A2, P2 and D1 failures remain until retested. P2 exit flags and true rejoin clearance need separate review. The combined build has no live pit texture or scheduling evidence.
- External duplicate Scintilla input actions remain out of scope. P1 and D2 retain prior failures. A1 and A3–A5 remain unmeasured.

## Next action

Review the focused five-lap run on gt3-p3-20261217-07 for pit scheduling, texture loading, traffic and performance.

---

## Archived Phase 3 traffic report

Earlier build status and test instructions below are historical. Use the combined test above.

### AI-05 full-field review

R6 = C:/tmp/gt3-mission/tests/phase3/r6/. R6/live.log is a saved C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Raw report C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T152019Z-4-1.json matched settings/gt3-overhaul-last-run.json byte for byte (R6/review.log L1). Report buildTag=gt3-p3-20261217-05, laps=5, requestedOpponents=6, carCount=7, driver=ai, aiSkill=pro, aiRacecraft=clean, gridSlot=1, setup.fuel=40. L2885 says “value=7 reason=green”. L12667 says “Flowgraph state started: Finish Screen” and L12677 “reason=finished”. User confirmed focus and garage return.

**A2 FAIL.** gates.A2 has samples=22049, below7m=24, minimumGapM=4.024, contacts=0, dnfs=0, finishedCars=3, followClearChanges=1538 and quickReversals=168. The two affected cars' minimumFollow fields show 24165 at 30.971 km/h (4.024 m, receivedSec=27.225) and 24354 at 28.517 km/h (4.057 m, receivedSec=30.431). These are receipt times. L2919 and L2922 both show “mode=hold_lane” with “pass=pass” in the opening traffic. The old report does not give speed for every short gap. Retain all measured follow-mode breaches. No qualifying success in the streak. Four cars had four lap times at result capture and finished=false. They are neither counted as five-lap finishers nor relabelled DNFs. No retained race incident lines in R6/review.log L2. The damage entry L14425 is after results.

**P2 FAIL.** gates.P2 reports laneContacts=0 and unsafeReleases=0. See pit.cars[].visits[], pit.events and L12668–12674. R6/review.log L6–7 confirms all 11 services, box releases and merge decisions. L8581 reads “value=26.400000393391 reason=service_end” and L8633 reads “value=54.550000812858 reason=release”. Car 24102 visit 0 had serviceSec=26.4, holdSec=28.15 and stationarySec=54.55 versus the 45 s ceiling. The apron hold propagated through boxes 1, 3, 5 and 7 (L8421–8464 and L8626–8633, apronHoldM fields). There were four extra strategy_fuel events for 1–2 L. Eight exitGap.clear flags were false even though mergeGaps.clear was true. The current exit check still references lane.merge=145 at lane.exit=208 (pitDirector.lua L337–351 and pitLane.lua L4). These flags warrant a rejoin audit and are not direct vehicle-to-vehicle clearances.

Source R6/review.log L8–14 groups cars[].lapTimes, below7m, pit.cars[].visits[].stationarySec and exitGap.clear by ID.

| Car | Laps recorded | Below 7 m | Stationary seconds | Exit checks |
|---|---|---|---|---|
| 24102 | 5 | 0 | 54.55 | clear |
| 24165 | 4 | 17 | 41.25, 28.70 | flagged, clear |
| 24228 | 5 | 0 | 41.40 | flagged |
| 24291 | 4 | 0 | 34.65, 28.85 | flagged, flagged |
| 24354 | 4 | 7 | 32.80, 25.40 | flagged, clear |
| 24417 | 5 | 0 | 26.40 | flagged |
| 24480 | 4 | 0 | 26.20, 25.40 | flagged, flagged |

**D1 FAIL.** L12675 “frames=4149 focused=no p95Ms=103.50290000002 physicsP95Ms=47.566899999993 dnfs=0 contacts=0”. gates.D1.medianMs=69.8432. The user confirmed focus. R6/review.log L3–5 independently recomputed the p95 from 4,149 focused samples after excluding 16 samples at t=2535.048–2550.114 s. This exceeds section 6's 98.8 ms target. The focus discrepancy prevents a fully focused benchmark. R6/review.log L2 counts 3,666 duplicate input action errors (e.g. L2957), 11 DDS errors (e.g. L8497), and no Lua exception in the retained race window. L11274 “The maximum of 15000 logs was reached” means the log is incomplete. The input definitions are outside this mod. No external files changed.

### AI-06 evidence

- R6/before.log vs after.log L4–15 shows a synthetic 35 m/s return previously accepted at 4.024 and 6.99 m. The revised planner holds the lane until a gap opens, still accepting 12 m. R6/after.log L16–28 tests both sides at 8.6, 13 and 35 m/s, rear clearance and no new attack while abreast. This is a reproducible risk, not proof of the precise trajectory in the live race.
- R6/traffic.log L36–38 confirms no sub-7 m result in the 36 earlier braking-merge cases, minimum 10.403 m. R6/previous.log L11–15 retains pass, obstacle and abort checks. R6/check.log L2–8 covers Lua syntax, both garage configurations, 95 assertions and 20 in-memory JSON pairs, zero disk report writes. R6/audit.log L8 confirms static L2.
- Separate candidate in R6 only. R6/wave-before.log vs wave-after.log L1–9 shows the longest stationary time in the seven-car synthetic pit test changing from 55.1 to 27.8 s. The separate fuel fixture reduced four repeat stops to zero. R6/pit-check.log covers safety, scheduling, task bounds and service. No apron threshold or timer was changed. No live result is claimed for either candidate.

## Waiting for user runs

**Phase 3 traffic retest on gt3-p3-20261217-06.** The traffic changes take effect automatically. Keep the same race settings for comparison.

1. Fully quit and relaunch BeamNG. From the mission menu open Scintilla GT3 Races on gheo_nordschleife_2026. Apply Race, 5 laps, 6 AI opponents, Pro, Clean. Wait for 6 opponents and your car.
2. Set Who drives to AI, rolling P1, 40 L (AI-05 setup.fuel), dry track, Supersoft and Soaked preheat. Enable race diagnostics and the race-control feed. Leave pit decisions automatic with no manual stop request.
3. Start the rolling race from the garage. Keep the game focused and let the AI race. Continue through results to the garage or exit normally if blocked. Report focus, outcome and visible issues. Wait for review before another start.
4. Review the new archive, settings/gt3-overhaul-last-run.json and beamng.log. Check followingGap including fastestBelow7m, each car's finish flag, incidents, pit visits, frame times and errors. A2 requires five consecutive clean qualifying races. Keep the staged pit strategy and texture changes separate per section 5 rule 3.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R6/audit.log L8, PASS L2 installed static only | Route and calibration consistency | AI-06 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | 11 stops, longest stationary 54.55 s including 28.15 s hold, no recorded unsafe releases or lane contacts | pit.cars[0].visits[0], gates.P2, L8633 | AI-05 live | FAIL |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=24, minimumGapM=4.024, contacts=0, dnfs=0 | 5 laps, 6 opponents, streak 0/5 | AI-05 live | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=103.503, focused=no, finished, duplicate input errors | R6/live.log L2957,11274,12675 | AI-05 live | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| AI-05 live | 2026-12-17 | 5 laps, 6 opponents, Pro Clean, AI P1. User focused and returned to garage, engine focused=no | Finished, 3 cars flagged finished, 0 contacts and DNFs | A2 P2 D1 FAIL | settings/gt3-overhaul-20261217T152019Z-4-1.json | R6/live.log L2772–12677 with truncation at L11274 |
| AI-06 | 2026-12-17 | AI overlap and gap tests, garage, timer and route | Offline checks passed | Live A2 pending | No game report written | R6/before.log, after.log, traffic.log, previous.log, check.log, audit.log |
| P2 candidate | 2026-12-17 | Scheduling and fuel fixtures in scratch | Staged only | P2 still failed | No game report written | R6/wave-before.log, wave-after.log, pit-check.log |

## Changes

### Phase 3 traffic after side-by-side driving

Backup C:/tmp/gt3-mission/backup-20261217-1246-p3/ contains all five pre-existing files with verified pre-edit hashes and relative paths intact.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua | 522–549,1833–1835,1851,1958–1971 | New pass possible during overlap, no current return gap test | Hold lane when abreast, check current space on return, open a slot behind moving traffic | Opening traffic gap violations | AI-06 | Existing pass and hazard checks retained |
| lua/common/gt3/raceSoloBattlePath.lua | 247,252,382,413 | Collision margin only | Use projected return gap on both path checks | Avoid cutting into traffic | AI-06 | Test approaching and trailing cars |
| lua/common/gt3/overhaulReport.lua | 3,234–242 | Build 05, minimum only | Build 06, fastestBelow7m per car and overall | Identify fast breaches even when slow gap is smallest | AI-06 | Original sample and violation counts unchanged |
| R6/live.log, review.js, review.log | New scratch files | None | Archived log and report cross-check | Preserve truncated evidence | AI-05 live | Field and focus audit |
| R6/battle.js, situations.lua, checks.lua, commit.lua, report.lua, check.js, audit.js and test logs | New scratch files | None | Regression and overlap fixtures | Compare pre/post | AI-06 | Offline only |
| R6/stage.js, pitDirector.lua, pitLane.lua, pit.js, director.lua, wave.lua, stint.lua, wave-before.log, wave-after.log, pit-check.log | New scratch files | None | Stagger normal AI stops by box over three laps, add fuel reserve and compare | Diagnose long apron hold and repeats | P2 candidate | Staged only, no live pit edits |
| R6/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, status, evidence, handoff | Build 05 pending | AI-05 review and AI-06 installed | Preserve gate history | AI-06 | Retest pending |

## Open blockers

- A2 failed this qualifying attempt. Live traffic changes await retest. P2 failed the stationary limit and exit flags need separate review. D1 exceeded the threshold with engine focus loss and a truncated log.
- The staged pit scheduling and compressed pit texture fixes remain outside the mod. External Scintilla duplicate actions are out of scope. P1 and D2 retain prior failures. A1 and A3–A5 remain unmeasured.

## Next action

Review the focused five-lap AI report and log for gt3-p3-20261217-06 before changing another subsystem.

---

## Archived Phase 3 pass planning report

Earlier instructions below are historical. Use the current test above.

## Waiting for user runs

**First qualifying attempt on gt3-p3-20261217-05.** Passing changes are automatic. This run tests AI behaviour with the current pit assets.

1. Fully close and relaunch BeamNG. From the mission menu open Scintilla GT3 Races on gheo_nordschleife_2026. Set Race, 5 laps, 6 AI opponents, Pro, Clean. Apply settings and wait for the event to reload.
2. Confirm 5 laps and 6 opponents plus your car before starting. Set Who drives to AI, rolling P1, 60 L, Supersoft, Soaked preheat, dry conditions. Enable race diagnostics and the race-control feed. Cancel the manual pit request under Pit strategy, leaving stops automatic.
3. Start the rolling race from the garage. Keep the window focused and let the AI drive. Continue through results to the garage or exit normally if blocked. Report focus, outcome and any incidents. Wait for review before another start.
4. Review settings/gt3-overhaul-last-run.json and its archive plus beamng.log. Check A2 contacts, incidents, DNFs, following gaps, passes and mode changes. Check every AI pit visit, release and rejoin for P2. Check D1 samples, frame times, errors and finish. A2 requires five consecutive qualifying races, so only the first result can be earned here. P1 still requires a human driver.

### AI-04 race evidence

R5 = C:/tmp/gt3-mission/tests/phase3/r5/. R5/live.log is a snapshot of C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Raw report C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T084556Z-4-1.json matched settings/gt3-overhaul-last-run.json by SHA-256 (R5/review.log L1–2). buildTag=gt3-p3-20261217-04, status=finished. L1714 says “rebuilding event: 2 laps, 1 opponents, pro skill, rolling start”. Report laps=2, requestedOpponents=1, carCount=2, driver=ai, gridSlot=1, aiSkill=pro, aiRacecraft=clean, setup.fuel=40. L2431 confirms “value=2 reason=green”. The three requested gates remain unmeasured because this configuration was ineligible.

- **A2.** gates.A2.finishedCars=2, contacts=0, dnfs=0, samples=1552, below7m=0, minimumGapM=32.89716. All follow samples are from cars[1].id=24239. followingGap.allModesMinM=-4.76574 includes non-follow modes and is not a same-lane clearance measurement. No incident, contact or recovery entries within L2375–3419 (R5/review.log L3). L3467–3477 contains recovery after finish. gates.A2.followClearChanges=68, quickReversals=10. L2476 records “mode=attack opp=-” with “front=129.5”, L2546 “mode=attack opp=24176 gap=122.4 fgap=119.9”, L2603 “mode=attack opp=-” with “front=111.5”. Sparse samples cannot establish that this was a single continuous pass. No qualifying A2 race yet.
- **P2.** L2430 “value=Box 01 · +20 L · medium · repair reason=requested”. L3415–3416 record stop_count values 0 for 24239 and 1 for 24176. gates.P2.ai and pit.cars agree. gates.P2.laneContacts=0 and unsafeReleases=0. pit.cars[0].visits[0] has stationarySec=29.01450, peakKmh=46.67218, overspeedSec=0, limiterConfirmed=true, confirmed=true, releaseGaps.clear, mergeGaps.clear and exitGap.clear true. L2974 “value=confirmed reason=service_readback”, L2980 “value=29.014501214027 reason=release”, L2999 “value=open reason=rejoin”. No numeric rear gap is recorded for this clear rejoin. The normal due rule in lua/common/gt3/pitLane.lua L54 applies from 5 laps. The other AI made no stop in this shorter race.
- **D1.** Engine and user confirm focus. frames.hz=1 and frames.count=frames.total=1171. gates.D1.medianMs=32.6404, p95Ms=51.0060, PhysicsAndVLUAP95Ms=15.4184, dnfs=0, result=finished. L3414 “Flowgraph state started: Finish Screen”, L3417 “frames=1171 focused=yes p95Ms=51.006000000029 physicsP95Ms=15.418400000044 dnfs=0 contacts=0”, L3419 “reason=finished”. User confirmed garage return. No repeat of hotlapping.lua:567 or Lua exception in this log. R5/review.log L3–7 counts 36 GELua duplicate input-action errors and 11 engine DDS errors in the run window. L2499 cites both Scintilla action files. No external car assets were edited. The p95 is below the 98.8 ms threshold in section 6 only for this smaller field.
- **Pit graphics.** L2920 “value=mapped=11 reason=material_check” and L2956 “reason=crew_animation” verify mapping and start. L2923–2984 report “only RGB formats are supported!” on all 11 uncompressed DDS files. Registration did not prove decoding. R5/bc1.log L1–12 verifies the staged BC1 replacements by decoding each mip level. They are outside the live mod to isolate the single AI change per section 5 rule 3.

### AI-05 implementation and verification

New pass commitments use the road-relative gap, closing speed, attainable acceleration, remaining straight and forecast pace. An out-of-reach target must remain beyond the margin before a checked return. The cooldown does not prevent a response to an imminent catch or stationary obstruction.

R5/before.log vs R5/commit.log L4–10 reproduce premature pull-outs on a synthetic straight. The 60, 90 and 120 m slow-closing cases now stay on line. The 14 and 19 m passes, 70 m fast approach and 80 m stopped obstruction still choose paths. R5/commit.log L11–15 covers bounded acceleration, expiry, cooldown, handoff, side-by-side and third-car clearance. R5/traffic.log L36–38 shows 0/36 braking merges below 7 m, minimum 10.403 m and preserved finish callbacks. R5/lifecycle.log L1 checks the timing lifecycle. R5/check.log L2–8 records 38 Lua syntax checks, both garage configurations, 94 assertions, 20 in-memory report pairs and zero disk report writes. R5/audit.log L8 confirms L2. See R5/director.log, envelopes.log, lock.log and scene.log for pit regressions. All AI-05 tests are offline. The smaller race does not demonstrate a change in full-field behaviour.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R5/audit.log L8, PASS L2 installed static only | Route and calibration consistency | AI-05 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | gates.P2.laps=2, stops 1 and 0, laneContacts=0, unsafeReleases=0 | Five laps required | AI-04 live | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=0, minimumGapM=32.897, contacts=0, dnfs=0 | 2 laps, 1 opponent, no qualifying result | AI-04 live | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=51.006, focused=yes, finished, input errors | R5/live.log L2499,3414–3419, nonqualifying race | AI-04 live | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| AI-04 live | 2026-12-17 | 2 laps, 1 opponent, Pro Clean, AI player. Engine and user focused, user returned to garage | Both finished. Earlier timing error absent. Field and length ineligible | A2, P2, D1 unmeasured | settings/gt3-overhaul-20261217T084556Z-4-1.json | R5/live.log L1714,2375–3419 |
| AI-05 | 2026-12-17 | Pass planning, timer, pit and garage regression fixtures | Offline checks passed | Live validation pending | No game report written | R5/before.log, commit.log, traffic.log, check.log, audit.log |

## Changes

### Phase 3 pass planning

Pre-edit backups of all five existing files are under C:/tmp/gt3-mission/backup-20261217-1049-phase3/ with relative paths intact and matching hashes. R5 is the scratch directory above.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceTraffic.lua | 49–88 | Progress and lost-target checks | Relative gain over 2.5 s, 10 m exit margin and 0.75 s grace | Avoid committing to unreachable cars | AI-05 | Preserve overlap and brief closing changes |
| lua/common/gt3/raceSoloBattle.lua | 86,898–904,984–1002,1014–1015,1115–1126,1656 | Long preview could trigger immediate attack and stale steering on abort | Road-relative pass window, retry control, measured lane hold and cleared rejection | Reduce unnecessary pull-outs | AI-05 | Keep collision and escape paths available |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-04 | gt3-p3-20261217-05 | Identify new races | AI-05 | Separate evidence |
| R5/live.log, review.log | New snapshot and counts | None | Archived review | Preserve log across restarts | AI-04 live | Run evidence above |
| R5/battle.js, commit.lua, check.js, audit.js, report.lua and regression logs | New scratch files | None | Installed controller and garage checks | Measure before and after | AI-05 | Offline only |
| R5/bc1.js, bc1/*.dds, bc1.log | New scratch files | None | Compressed copies and local decode checks | Engine rejected uncompressed art | AI-04 live | Staged only |
| R5/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and hashes, gates, history and handoff | Combined build awaiting review | Live review and pending AI-05 test | Track eligibility | AI-05 | Retain prior gate history |

## Open blockers

- A2, P2 and D1 require a five-lap race with six opponents. No qualifying run has been counted. AI-05 needs live validation. The earlier timing exception did not recur in the smaller field. Rapid mode changes still need monitoring.
- Pit textures require separate deployment and in-engine checks. The Scintilla input action duplicates remain outside the authorised mod. P1 and D2 retain earlier failures. A1 and A3–A5 still need the human reference and scripted scenarios.

## Next action

Review the first focused five-lap six-opponent AI race on gt3-p3-20261217-05 before another start.

---

## Archived Phase 3 timing and traffic report

Earlier instructions and staging status below are historical. Use the current test above.

## Waiting for user runs

**First Phase 3 race on gt3-p3-20261217-04.** The timer and traffic changes take effect automatically.

1. Fully quit and relaunch BeamNG. Open Scintilla GT3 Races on gheo_nordschleife_2026 from the mission menu. Choose Race, 5 laps, 6 AI opponents, Pro and Clean. Apply and wait for all opponents.
2. Set Who drives to AI, rolling P1, 60 L, Supersoft and Soaked preheat with dry conditions. Enable diagnostics and the race-control feed. Cancel any manual pit request to leave pit strategy automatic.
3. Start from the garage, keep the game focused and let the AI race without intervention. Finish through results and return to the garage, or exit normally if blocked. Report focus, outcome, visible issues and any crew texture observations. Wait for review before starting another race.
4. Check settings/gt3-overhaul-last-run.json, its archive and beamng.log against the build above. Review gates.A2, followingGap, pit.cars, gates.P2, frames, finish state, GT3-Pit material_check and any Lua errors including hotlapping.lua. The A2 gate requires five consecutive qualifying races. This AI race cannot satisfy the separate human P1 retest.

### Phase 3 installation

Both staged fixes were installed together at the user's express request. This supersedes the earlier plan to test each in a separate build. The pit texture revision remains in place. No new live evidence was available at install time. The latest report still had runId=20261217T080701Z-3-2 and buildTag=gt3-p3-20261217-02. Prior gate results stand.

R4 = C:/tmp/gt3-mission/tests/phase3/r4/. Each installed Lua candidate matched the corresponding R3 file by SHA-256. R4/staged.log and installed.log also matched byte for byte. All results here use offline fixtures.

- R4/before.log vs installed.log L25–26 and L36–37 show follow/clear switches falling from 2 and 6 to 0 in both boundary tests. Merges below 7 m fell from 16/36 to 0/36 and minimum clearance rose from 1.892 to 10.403 m. Parallel, separating and lost-target tests passed. L12–15 cover traffic, stopped hazards, stale passes, overlap and reset.
- L38 shows stock timer callbacks on the owned route falling from 4 to 0, with both native finish hooks and all 4 stock callbacks on the other route preserved. R4/lifecycle.log L1 covers 8 timer combinations through start, suspend, resume, vehicle switch, finish and stop using mocked engine APIs.
- R4/check.log L2–8 records 38 Lua syntax checks, both garage configurations, 94 assertions and 20 in-memory JSON pairs with zero disk report writes. R4/audit.log L8 confirms static L2. R4/director.log, lock.log, envelopes.log, scene.log and validate.log cover pit logic, limiter, crew and assets. The scene test intentionally injects a graphics failure.

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R4/audit.log L8, PASS L2 installed static only | Route and calibration consistency | AI-04 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | gates.P2.laps=2, laneContacts=0, unsafeReleases=0 | Five laps required | Pit-UI AI | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=42, contacts=0, dnfs=0 | Nonqualifying field and duration | Pit-UI AI | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | frames.p95Ms=78.4211, focused=no, timer errors | R3/live.log L4287,38896, laps=2 | Pit-UI AI | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| AI-04 | 2026-12-17 | Install requested Phase 3 timing and traffic changes together | Offline tests passed | Live A2, P2, D1 pending | No game report written | R4/installed.log, lifecycle.log, check.log, audit.log |

## Changes

### Installed Phase 3 fixes

Backup C:/tmp/gt3-mission/backup-20261217-0439-phase3/ preserves the six pre-existing files with verified pre-edit hashes. R3 and R4 are scratch directories under C:/tmp/gt3-mission/tests/phase3/.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua | 320–326,336,344 | Short lateral sweep | Project convergence up to 2.5 s, check longitudinal overlap and pass occupancy into follow | Anticipate braking merges | AI-04 | Reserve space before overlap |
| lua/common/gt3/raceTraffic.lua | 15,29–33 | Independent closing and release checks | Share occupied state and require continuous clearance | Reduce repeated mode switches | AI-04 | Retain conflicting leader until clear |
| lua/ge/extensions/gameplay/race/race.lua | 7–11,347,486,652,1097 | Stock timer follows spectated car | Guard stock hotlap lifecycle with gt3TimingOwned | Avoid comparing unrelated checkpoints | AI-04 | Keep GT3 timing and other route hooks |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-03 | gt3-p3-20261217-04 | Identify combined build | AI-04 | Separate live reports |
| R4/audit.js, check.js, report.lua, lifecycle.js and logs | New scratch files | Prior build tests | Installed build, route and lifecycle fixtures | Check regressions | AI-04 | Offline evidence above |
| R4/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and hashes, status, gates, runs, evidence and handoff | Staged candidates | Combined install | User requested both fixes | AI-04 | Preserve previous evidence |

## Open blockers

- The live gap and hotlapping exception remain unverified. A1–A5, P2 and D1 are unmeasured. A matched pace reference, defence, recovery, condition-specific behaviour and scripted scenarios remain open.
- P1 retains its earlier failure pending a completed human stop. Crew textures still need live confirmation. D2 remains failed at the original repair limit.

## Next action

Review the first focused five-lap AI race on gt3-p3-20261217-04 before changing the controller again.

---

## Archived pit texture report

Earlier instructions and staging status below are historical. Use the current test above.

## Waiting for user runs

**One human pit test on gt3-p3-20261217-03.** Use this run to check the presentation and collect the pending P1 repair evidence.

1. Fully quit and reopen BeamNG. Open Scintilla GT3 Races on gheo_nordschleife_2026 from the mission menu. Set Race, 2 laps, 1 AI, Pro, Clean. Apply and wait for the opponent.
2. After applying settings, set Who drives to You, rolling P1, 60 L, Supersoft, Soaked preheat, dry track, race diagnostics and race-control feed Enabled. In garage Event options → Pit strategy choose +20 L, Medium, Repair, then Box this lap.
3. Check that Who drives still reads You. Start the rolling race from the garage. Keep the window focused. On lap 1 take the right pit entry after the final bends before the timing line. Slow below 50 km/h before the limit line. Follow the cyan arrows to the amber box under 01. Use the top view and distance to centre the car and stop on the marks.
4. Hold the brakes through STOP and any traffic hold. Use chase view to check the crew if desired. Leave on GO, respect the limiter and blue warnings, and merge left when clear. Finish lap 2 or exit normally if blocked. Return to the garage. Report focus, HUD, board, crew colours, movement and release. The new GT3-Pit material_check line should say mapped=11. Wait for report and log review before another start.
5. Avoid switching cars during the race because of the stock timing error. Review this run before the separate timing and AI traffic builds.

### Pit run review and Phase 3 investigation

R3 = C:/tmp/gt3-mission/tests/phase3/r3/. R3/live.log is the saved C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Report paths in Runs are relative to that current/ folder. Both starts used buildTag=gt3-p3-20261217-02. settings/gt3-overhaul-last-run.json matched the second archive by SHA-256.

- Human archive 20261217T080519Z-2-1 has driver=human, raceSec=21.933, focused=yes, status=stopped and player stopCount=0. Log L1855 says “player driver: human” and L1916 says “value=0 reason=stop_count”.
- Archive 20261217T080701Z-3-2 has driver=ai, playerId=23391, laps=2, requestedOpponents=3, aiSkill=pro, aiRacecraft=clean, status=stopped, endPhase=RACING. L2138 and L2145 say “driver choice ai” and L2202 says “player driver: ai”. The player car is pit.cars[2], ai=true, box=1, stopCount=1, penaltySec=0. gates.P1 is absent. The earlier P1 failure stands. The repair has no completed human retest.
- In pit.cars[2].visits[0], limiterConfirmed=true, limiterReadbacks=70, peakKmh=46.7101 against pit.limitKmh=50, overspeedSec=0, stationarySec=29.0700, confirmed=true, fuelAddedL=19.9997, fuelOK/tyresOK/repairChecked/repairOK=true. L2996 says “value=confirmed reason=service_readback”, L3007 “value=29.070001274347 reason=release”, L3045 “value=open reason=rejoin”. releaseGaps.clear, mergeGaps.clear and exitGap.clear are true. before and after show medium, condition=100, damage=2.68216. after.tyreAction=fresh_set_requested, tasks.repairSec=0. This verifies the request and inspection. It cannot prove a damaged component was repaired or show a compound change.
- visualsStarted and crewStarted are true. L2947 says “value=1 reason=box_models_started” and L2970 “value=1.2000000178814 reason=crew_animation”. L2946/2955/2962/2968/2969/2974/2986/3009 record the COLLADA imports. User saw missing textures. The prior meshes had no TEXCOORD input and the material file had no baseColorMap. Trigger and import evidence does not verify motion quality or final appearance.
- User confirms focus and garage return. L38896 records “frames=1237 focused=no p95Ms=78.421100000014 physicsP95Ms=35.514799999987 dnfs=0 contacts=0”. frames.total=1264, frames.count=1237, frames.medianMs=51.3943. The 27 frames.samples entries with focused=no fall at t≈969–981 and 1248–1261 s. L38898 ends “reason=stopped”. The 2-lap run does not measure D1.
- gates.A2 has contacts=0, dnfs=0, finishedCars=0, quickReversals=47, below7m=42. cars[3].id=23760 and cars[3].below7m=42. followingGap.minM=0.89844 at kmh=62.6086, receivedSec=15.0856. L2252 has “mode=hold_lane” and L2260 “mode=follow” for this car. The exact cause of the minimum is unresolved. gates.P2.laneContacts=0, unsafeReleases=0, laps=2. Neither A2 nor P2 receives a qualifying result.
- R3/live.log L4287 “hotlapping.lua"]:567: attempt to index a nil value”, L4293 checkpoint 1269, L4296 cp=1268, L4302–4304 digestEvents at race.lua:1106 for car 23760. L7711–38852 repeat the exception. The stock timer compares a missing checkpoint in the best lap. The GT3 route already owns its timing. The stock callback follows the currently selected car, which can mix car histories.

### Verification and staged work

- R3/validate.log L1–9 verifies all 8 meshes, 21,160 UV triangles and 11 DDS bindings against the original positions and normals. R3/scene.log L1–4 covers crew movement, hold, GO, deletion, material lookup and missing/failed assets. The graphics failure is injected. R3/check.log L2–8 records 38 syntax checks, both garage setups, 94 assertions, 20 in-memory JSON pairs and zero disk report writes. See R3/director.log, lock.log and envelopes.log for pit regressions. R3/audit.log L8 is the static L2 result.
- R3/current.log and candidate.log L25–26 show follow/clear switches of 2 and 6 falling to 0 and 0 in fixed-distance boundary tests. L36–37 show 16 of 36 braking merges below 7 m with the installed logic, worst 1.892 m. The staged predictor had 0 of 36, worst 10.403 m, with parallel, separating and lost-target checks. R3/corner.lua supplies synthetic local-frame motion, a delayed controller and straight-line braking, not live telemetry.
- L38 shows the separate timing candidate reducing stock callbacks on the owned route from 4 to 0 while preserving both native finish hooks and 4 stock callbacks on a different route. This exercises dispatch only. Neither candidate is in the live mod. Keep live changes isolated per section 5 rule 3.

## Gates

Field and laps describe the pending pit presentation test. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | R3/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pit-UV | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | gates.P2.laps=2, laneContacts=0, unsafeReleases=0 | Five laps required | Pit-UI AI | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | gates.A2.below7m=42, contacts=0, dnfs=0 | Nonqualifying field and duration | Pit-UI AI | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | frames.p95Ms=78.4211, focused=no, timer errors | R3/live.log L4287,38896, laps=2 | Pit-UI AI | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pit-UI human | 2026-12-17 | Human, focused per engine | Stopped before service | P1 retest unavailable | settings/gt3-overhaul-20261217T080519Z-2-1.json | R3/live.log L1855–1920 |
| Pit-UI AI | 2026-12-17 | 2 laps, 3 opponents, Pro Clean, AI player. User reports focused and back in garage. Engine focused=no | Pit visit confirmed, crew untextured, race stopped | P1 ineligible, A2 gap violations, timer error | settings/gt3-overhaul-20261217T080701Z-3-2.json | R3/live.log L2138–38899 |
| Pit-UV | 2026-12-17 | Textures, materials, garage and pit regression | Offline checks passed | P1 retest pending | No game report written | R3/validate.log, scene.log, check.log, audit.log |
| AI-candidate | 2026-12-17 | Traffic and timing, separate offline candidates only | Fixture results below | No live gate change | No game report written | R3/current.log, candidate.log |

## Changes

### Pit textures and offline Phase 3 candidates

Backup C:/tmp/gt3-mission/backup-20261217-0430/ contains the 13 pre-existing files with original paths and matching hashes. Art = art/shapes/gt3/pitcrew/. New DDS files were created exclusively. R3 files are outside the mod.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Art/board.dae, marshal.dae, stop.dae, kneel.dae, operator.dae, slick.dae, fuel.dae, release.dae | Images, effects, UV sources, triangle inputs and material bindings | Flat colours | Local images and projected UVs | Missing surface detail | Pit-UV | No geometry changes |
| Art/ssc_pit.materials.json | All stages | Constant colour | White tint and mapped base colour | Resolve PBR maps | Pit-UV | Colours carried by DDS |
| Art/ssc_pit_{carbon,cloth,gold,ice,led,mint,orange,red,rubber,silver,visor}.dds | Entire new files | None | Mipmapped material patterns | Surface detail | Pit-UV | Cloth, rubber, panels, metal and lights |
| lua/common/gt3/pitPresentation.lua | 205–224,246–249 | Unchecked loader | Protected binding and file diagnostic | Distinguish material errors from model creation | Pit-UV | Logs material_check once and keeps graphics fallback |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-02 | gt3-p3-20261217-03 | Separate retest | Pit-UV | Reject stale report |
| R3/live.log, texture.js, validate.js, setup.js, audit.js, check.js, report.lua, scene.lua, run.js, validation and pit logs | New scratch files | None | Log snapshot, asset generator and regression fixtures | Review and test | Pit-UV | Evidence above |
| R3/raceSoloBattle.lua, raceTraffic.lua | 320–344 and follow() | Short lateral horizon and separate sweep timers | Predict converging lanes and share release timer | A2 gap and mode reversals | AI-candidate | Offline only |
| R3/race.lua | stockHotlap and four call sites | Stock hotlap stream on owned route | Respect gt3TimingOwned | Avoid mixed checkpoint streams | AI-candidate | Offline only |
| R3/candidate.js, combined.js, compare.js, traffic.lua, more.lua, bounds.lua, corner.lua, timing.lua, before.log, current.log, candidate.log | New scratch files | None | Comparison harness | Test timing and traffic without mixing live changes | AI-candidate | Results above |
| R3/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, session, gates, runs, evidence, changes and handoff | Pit presentation pending | Separate human and AI starts, texture retest next | Preserve evidence | Pit-UV | No gate relaxed |

## Open blockers

- P1 retains the Pit-01 failure. No human visit for repair 1 yet. Material registration, crew appearance and motion need live confirmation. D2 remains failed at its prior repair limit.
- Resolve the stock hotlapping error before the long AI validation. Test the staged traffic changes separately. P2, D1 and A1–A5 remain unmeasured. The near-gap event and prior crash are unresolved. A matched human reference, defence, recovery, situation-specific driving and scripted tests remain open.

## Next action

Review the focused human pit stop, HUD and materials on gt3-p3-20261217-03 before advancing the separate Phase 3 timing and traffic candidates.

---

## Archived presentation report

The earlier instructions and build tags below are historical.

### Pit box and service presentation

The first Phase 3 traffic changes and first P1 repair remain installed. This revision changes driver guidance, rendering and reporting. The current vehicle retains its wheels and ride height. Crew and spare tyres are non-colliding props. The service controller remains responsible for the actual fuel, tyres, repairs, timing and release. The pit plan can also be edited or cancelled via Request pit / Edit stop while racing on track.

Presentation = C:/tmp/gt3-mission/tests/pitPresentation/ . [HUD preview](C:/tmp/gt3-mission/tests/pitPresentation/hud-v2.png) and [mesh preview](C:/tmp/gt3-mission/tests/pitPresentation/crew.png) use mock data and offline rendering. These are not BeamNG screenshots.

- Presentation/check.log L2,4–8 records 38 Lua files, both garage fixtures, 94 assertions, zero disk report writes and 20 in-memory JSON pairs on gt3-p3-20261217-02. Presentation/audit.log L8 records the L2 static result.
- Presentation/hud.log L1–2 covers strategy, speed, alignment, 291 service ticks, traffic holds, penalties, interruptions, a missed stop and teardown. Presentation/artcheck.log L1–9 checks the mesh and material set.
- Presentation/scene.log L1–3 records a peak of 14 props in the fixture, STOP through a hold, release, AI and cleanup. The models_unavailable line is an injected error to check that lane markers survive a graphics failure. Presentation/envelopes.log L7 covers six AI in the pit fixture.
- No live race for this revision. Inspect settings/gt3-overhaul-last-run.json, its archive, pit.cars[].visits[] (visualsStarted, crewStarted), and beamng.log GT3-Pit reasons box_models_started, crew_animation, models_unavailable, paint_unavailable, service_readback, release and rejoin plus Lua errors. Flags show which code ran. Driver feedback is needed for visibility, material loading, camera placement and focus.

## Gates

Field and laps describe the pending pit presentation test. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | Presentation/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pit-UI | PASS |
| P1 | Limit 50, peak 53.601 km/h, +10 s. Stationary 29.126 s, service confirmed, HUD confirmed | gates.P1.visits[0], penaltySec and log L7010 | Pit-01 live | FAIL |
| P2 | Reviewed run only 2 laps | gates.P2.laps, five laps required | Pit-01 live | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | — | consecutive races, contacts, crashes, DNFs, gap m | — | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=97.9826, focused=yes, dnfs=0, one lap with errors | ms, errors, DNFs, results | P1-R3 comparison only | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pit-UI | 2026-12-17 | Pit strategy, alignment, crew, service, cleanup and regression fixtures | Offline checks passed | Live P1 retest and visuals pending | No game report written | Presentation/check.log, hud.log, artcheck.log, scene.log, envelopes.log, audit.log |

## Changes

Pre-edit copies are under C:/tmp/gt3-mission/backup-20261217-0327-pit/ with relative paths intact. App = ui/modules/apps/GT3RaceEvents/. Art = art/shapes/gt3/pitcrew/. Presentation paths refer to the scratch test directory above.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 3,239,370–393,406–444,468 | Dots, line guides and basic phase data | Presentation lifecycle, pose, heading, limit and merge distance, plan, elapsed work and results | Use the same controller for the scene and HUD | Pit-UI | Adds visit flags and cleans up on reset |
| lua/common/gt3/pitPresentation.lua | 1–256 new | None | Lane arrows, stop rectangle, number board, crew, spares, hose, STOP and GO, error handling | Locate the stall and show progress | Pit-UI | Simulation-time animation with paint fallback |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-01 | gt3-p3-20261217-02 | Identify live evidence | Pit-UI | Reject stale reports |
| App/app.html | 3,5–85 | Basic plan and pit status | Strategy controls, alignment diagram, service jobs and release | Guide the stop | Pit-UI | Shows pending and completed work |
| App/app.js | 12,605–698 | Basic pit data mapping | Plan estimates, alignment, speed, hold and release states, cache revision | Connect HUD to director | Pit-UI | Shows corrections and task timing |
| App/session.css | 1005–1129, line ending normalization elsewhere | Prior pit styles | Compact and reduced-motion styles, job and tyre indicators | Fit in race view | Pit-UI | Responsive panels |
| Art/board.dae, stop.dae, release.dae | Entire new files | None | Number, STOP and GO boards | Mark stall and release | Pit-UI | World props |
| Art/marshal.dae, kneel.dae, operator.dae, slick.dae, fuel.dae, ssc_pit.materials.json | Entire new files | None | Original models and material definitions | Show service | Pit-UI | Local non-colliding artwork |
| Presentation/models.js, hook.js, install.js, prepare.js, artcheck.js, audit.js, check.js, report.lua, run.js, scene.lua, director.lua, lock.lua, envelopes.lua, hud.js and associated logs | Entire new files | None | Generation, integration and offline fixtures | Exercise controller, rendering, models and UI | Pit-UI | Evidence above |
| Presentation/preview.js, preview.html, smoke.png, hud.png, hud-v2.png, narrow.png, crew.png, edge-test/ | New scratch outputs | None | Offline mockups and renderer profile | Inspect geometry and layout | Pit-UI | No live claims |
| Presentation/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, headings, L2, runs, evidence, handoff and history | AI test next | Human pit check first | User requested pit improvements | Pit-UI | Prior verdicts preserved |

## Open blockers

- No live Phase 3 evidence yet. A2 needs five consecutive qualifying races with no AI-caused contacts, solo crashes, DNF or following-gap violation at race speed. The prior crash remains open until verified in BeamNG.
- A1 still needs a matched clean human reference and corner pace work. The active-defense rules, slide and rejoin controller, condition-specific driving and scripted A3–A5 scenarios remain for later Phase 3 milestones.
- D2 remains failed at its original repair limit. P1 failed on pit build 01. The first repair has no live retest. P2 remains unmeasured. D1 and the wider race-control gates remain open.
- Box placement, crew visibility, materials and in-game performance await live verification.

## Next action

Review the focused human pit test report and log for gt3-p3-20261217-02 before the AI traffic run.

---

## Archived Phase 3 traffic report

Earlier run instructions are historical. Follow the current handoff above.

## Waiting for user runs

**First A2 race, with P2 observations.** Use the garage on a fresh BeamNG launch so the vehicle Lua and report writer load the same revision.

1. Fully quit and relaunch BeamNG. Open Scintilla GT3 Races from the mission menu on gheo_nordschleife_2026. Choose Race, 5 laps, 6 AI opponents, Pro and Clean. Apply settings and wait for 6 AI + you.
2. Set Who drives to AI, rolling position P1, race diagnostics and race-control feed Enabled. Use 60 L, Supersoft and Soaked preheat. Leave pit decisions automatic, cancelling any existing manual stop request. Keep the normal dry conditions.
3. Begin the rolling race from the garage. Keep the window focused, let the AI drive and avoid manual interventions. Finish and return to the garage, or exit normally if blocked. Report focus, outcome and any visible issue. Wait for review before another start.
4. The original A2 gate requires five consecutive qualifying races. The first test can only contribute one result. Inspect each AI pit visit separately for P2. The deferred P1 retest requires a human driver.

### Phase 3 · AI traffic and passing decisions

The user moved the work to Phase 3 before live verification of pit build 02. Its changes remain installed. D2 and P1 retain their failing verdicts. P2 and A1–A5 are unmeasured. The first Phase 3 build isolates traffic decisions and their reporting under the one-subsystem rule. No scripted scenario is active.

**Live evidence before this change**

- settings/gt3-overhaul-20261217T063146Z-9-6.json, followingGap, recorded samples=8821, below7m=10, minM=5.2311996073886, car=24326, kmh=112.51114679872. This completed human pit race supplied a traffic baseline. It was not a qualifying five-lap AI test.
- settings/gt3-overhaul-20261217T070832Z-10-7.json identifies buildTag=gt3-p2-20261217-01, status=stopped, laps=2, driver=ai, focused=no, dnfCount=1, dnfs[0].id=24263 and reason=severe_crash_damage. Phase3/pre-phase3.log L9874–9876 confirms "focused=no" and "dnfs=1 contacts=0 reason=summary". Error-level entries L9269–9270 and L9823–9824 say "Ignoring ffbId" and concern force feedback. No Lua errors were found between the request and stop.
- In that snapshot L9725–9726 reports "damage 992 (+989)" and "station=12973 m". L9750, L9754 and L9804 show "t=-4.00 kmh=196" at "off=+0.0" in attack, then "t=-3.00 kmh=194" at "off=-3.0", then "reason=outside_tracking_envelope". This documents a lateral transition before loss of control. It cannot isolate the cause of the crash.

**Implementation and offline evidence**

Phase3/ means C:/tmp/gt3-mission/tests/phase3/. The histories below are synthetic. The driver model uses a simplified acceleration response to the actual battle planner outputs. It cannot measure BeamNG physics, human pace, passes completed or race reliability.

- Phase3/before.log L4–7 gives "frames=80 transitions=0 caps=0", "matched gap=12 mode=clear speedCap=nil" and "minimum=5.9236436687697 transitions=50" during the braking case. The previous closing-speed test dropped the constraint at matched speeds. The independent planner timer could hold an old cap even after a change of lane.
- Phase3/combined.log L4–11 gives "frames=80 transitions=0 caps=80 emergency=0", "matched gap=12 mode=follow speedCap=32.88" and "dt=0.05 minimum=15.049888912651 transitions=0". Braking runs at dt=0.025, 0.075, 0.1 and 0.15 also held above 15 m in this model. L6 gives "stopped at 200m mode=follow cap=57.854668376768 demand=10". L12–15 cover cut-ins, stale targets, overlap, separated roads, stopping, handoffs, resets and 100 straight transition bounds. The straight distance check uses a zero initial slope. The existing surface and footprint checks still run on the proposed path.
- Phase3/check.log L2–8 records "LuaJIT syntax files=37", "planner revision=2026-12-17-traffic-01", the garage and mixed-field fixtures, "PASS assertions=94 disk report writes=0" and "PASS in-memory BeamNG pretty JSON pairs=20 build=gt3-p3-20261217-01". Phase3/audit.log L8 says "PASS L2 installed static only".
- Look for buildTag=gt3-p3-20261217-01 and baseBuildTag=gt3-p2-20261217-02 for a multi-lap race. Compare gates.A2.minimumGapM, below7m, finishedCars, reportedCars, contacts, dnfs, followClearChanges, quickReversals and predictionSamples against followingGap, cars[].traffic, lapTimes, GT3-Racecraft, GT3-Incident and GT3-Contact. A quick reversal is a follow/clear change followed by its reverse in under 0.65 s. Traffic counters use the last vehicle batch received. The gap floor remains 7 m, and the report records raw observations without awarding a pass.

## Gates

Field and laps describe the pending AI run. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | Phase3/audit.log L8, PASS L2 installed static only | Route and calibration consistency | AI-01 | PASS |
| P1 | Limit 50, peak 53.601 km/h, +10 s. Stationary 29.126 s, service confirmed, HUD confirmed | gates.P1.visits[0], penaltySec and log L7010 | Pit-01 live | FAIL |
| P2 | Reviewed run only 2 laps | gates.P2.laps, five laps required | Pit-01 live | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | — | consecutive races, contacts, crashes, DNFs, gap m | — | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=97.9826, focused=yes, dnfs=0, one lap with errors | ms, errors, DNFs, results | P1-R3 comparison only | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pit-01 additional stop | 2026-12-17 | 2 laps requested, 3 opponents, AI, focused=no | Stopped with one DNF | Ineligible for A2 or P2 | settings/gt3-overhaul-20261217T070832Z-10-7.json | Phase3/pre-phase3.log L9725–9726, 9874–9876 |
| AI-01 | 2026-12-17 | Traffic controller, passing, counters, garage and layout offline | Offline checks passed | Live A1–A5 pending | No game report written | Phase3/before.log, combined.log, check.log, audit.log |

## Changes

### Phase 3 traffic changes

Existing files backed up and verified under C:/tmp/gt3-mission/backup-20261217-0311/. Phase3 is the scratch directory C:/tmp/gt3-mission/tests/phase3/. Lines refer to the installed revision.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceTraffic.lua | All | Absent | 2.5 s lead forecast, confirmed deceleration, separate engage/release thresholds, stopping reserve, lane transition and pass expiry functions | Matched leader was dropped | AI-01 | Per-opponent longitudinal state |
| lua/common/gt3/raceSoloBattle.lua | 16, 80, 280–411, 2110–2111 | Closing-only awareness and binary pace-matching branch | Carry predictions across observations, retain physical gap and emergency demand | Train spacing and toggling | AI-01 | Keeps genuine conflicts at matched speed |
| lua/common/gt3/raceSoloBattle.lua | 834–836, 1081–1091, 1140, 1300, 1421–1425 | Timed missing checks at a fixed increment, shortened pull-out to opponent distance | Elapsed-time expiry, progress and overlap checks, checked return, speed-based lane-change distance | Stale targets and compressed pull-out | AI-01 | Reject late turn-in when the transition cannot fit |
| lua/common/gt3/raceSoloPlanner.lua | 4–5, 1089–1093 | Independent 0.9 s hold for all caps | Use battle release timing on predictive traffic and label planner revisions | Avoid double hold | AI-01 | No leftover cap after clearing an observed car |
| lua/vehicle/gt3/nativeAi.lua | 5852–5864, 5876–5878 | Gap batches only | Add direct mode switches, reversals and predictive sample totals | Audit traffic stability | AI-01 | Per-vehicle totals without extra map queries |
| lua/ge/extensions/gt3SessionFlow.lua | 2882–2884 | Gap-only bridge | Forward counters alongside samples | Route traffic reports | AI-01 | Uses existing run ownership check |
| lua/common/gt3/overhaulReport.lua | 3, 136, 214–219, 355–367 | Separate previous phase tags and no A2 rollup | Unified AI build, parent build, car counters and A2 summary | Link evidence to version | AI-01 | Keeps D2 and pit records |
| Phase3/drive.js, traffic.lua, more.lua, bounds.lua, combined.js, suite.js, trace.js, trace.lua, check.js, prepare.js, audit.js, report.lua, snapshots, logs, installed.sha256 | New | Absent | Baseline comparison, planner checks and garage tests | Verify before live run | AI-01 | Offline only |
| Phase3/record.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, header, gates, runs, evidence, instructions and history | Pit retest next | AI traffic milestone | User moved on | AI-01 | Retain previous verdicts |

## Open blockers

- No live Phase 3 evidence yet. A2 needs five consecutive qualifying races with no AI-caused contacts, solo crashes, DNF or following-gap violation at race speed. The prior crash remains open until verified in BeamNG.
- A1 still needs a matched clean human reference and corner pace work. The active-defense rules, slide and rejoin controller, condition-specific driving and scripted A3–A5 scenarios remain for later Phase 3 milestones.
- D2 remains failed at its original repair limit. P1 failed on pit build 01. The first repair has no live retest. P2 remains unmeasured. D1 and the wider race-control gates remain open.

## Next action

Review the first focused five-lap AI report and log under gt3-p3-20261217-01 before changing the next subsystem.

---

## Archived Phase 2 pit report

Earlier build details and results follow. Use the Phase 3 run instructions above.

## Using pit strategy

Use Edit stop to revise a request before entry or Cancel stop to withdraw it. Inspect skips the physical repair. The limiter engages at pit entry and restores the previous setting after the limit zone. A blue message means wait before merging. Follow the HUD to the stop-go point if penalised. Speeding and unsafe release each add 10 s under pitDirector.lua L112–120. Remaining time applies at the finish. Crew calls use existing audio and exact text captions.

### P1 live review · 20261217T063146Z-9-6

**P1 FAIL on gt3-p2-20261217-01. P2 UNMEASURED (needs user run).** R1 below means the first repair for P1. It is separate from the race-control gate R1. Evidence folder ReviewPit is C:/tmp/gt3-mission/tests/pit/20261217T063146Z-9-6/. Line references to beamng.log use the saved snapshot there.

- BeamNG current/settings/gt3-overhaul-20261217T063146Z-9-6.json matched current/settings/gt3-overhaul-last-run.json byte for byte at review. ReviewPit/verify.log L1 records SHA256 9d3dbef84b6a2e57d46f9fa518a6ca0a3e29abe8af0f91d22afcb67d826f60a5. GT3-Perf L6011 and L7956 match runId and buildTag, with reason=requested and reason=finished. L7955 reports "frames=1583 focused=yes p95Ms=65.182599999844 physicsP95Ms=26.673699999719 dnfs=0 contacts=0". The user confirmed focus, visible limiter and service HUD, and return to the garage.
- Actual report fields are driver=human, laps=2, aiSkill=pro, aiRacecraft=clean, gridSlot=3, requestedOpponents=3, setup.fuel=40 and tyres.compound=supersoft. The field and fuel differed from the suggested setup. P1 has no field-size requirement. ReviewPit/verify.log L2–3 shows all four finished both laps and zero error-level lines during L6006–7957. Warnings L6016–6023 concern launch globals. After results L8222–8224 report "Ignoring ffbId" mismatches. Earlier same-build starts were stopped per verify.log L6–10 and GT3-Perf L2761, 4290, 4636, 5004 and 5430. None recorded service.
- The following visit fields are from gates.P1.visits[0], cross-checked against pit.cars[id=24263].visits[0]. gates.P1.stopCount=1. GT3-Pit L7008 records "s=-479.01 value=87.981682907149 reason=entry". pit.limitInM=-435 and entryM=-479.00811384637 give 44.008 m of braking distance. limiterConfirmed=true and limiterReadbacks=59 prove engagement. peakKmh=53.600655037738 exceeded gates.P1.limitKmh=50. speeding=true and gates.P1.penaltySec=10 agree with GT3-Penalty L7010 "value=10 reason=speeding" and GT3-Pit L7093 "value=53.600655037738 reason=limit_exit". The exact peak location was unavailable. overspeedSec is the final consecutive interval, not a cumulative measure.
- serviceSec=29.083001278341 and stationarySec=29.126001283526 meet the 25–45 s requirement. GT3-Pit L7070–7071 confirm both. fuelAddedL=19.99879354, tasks.fuelSec=4, tasks.tyreSec=10, after.compound=medium, after.condition=100, after.tyreAction=fresh_set_requested, fuelOK=true, tyresOK=true and confirmed=true. L7056 says "thermalWheels=4" and L7059 "value=confirmed reason=service_readback". The pre-service sample already reported medium and 100, so this run cannot demonstrate reversal of wear or a compound change. repairChecked=true, before.damage=2.688623667, tasks.repairSec=0 and repairOK=true. Damage stayed below the intervention threshold. Physical repair remains unproven.
- releaseGaps.clear=true, mergeGaps.clear=true and exitGap.clear=true match L7096 "value=true reason=merge_clear" and L7100 "value=open reason=rejoin". gates.P2.laps=2, laneContacts=0, unsafeReleases=0, and each gates.P2.ai[].stopCount=0. This run cannot score the five-lap AI gate.

### Pit build gt3-p2-20261217-02 · offline checks

- The limiter's acceleration feedback could ask for power during braking in the full-throttle model. The director now admits an aligned requested car earlier on the pit branch. The vehicle caps power before adding brake. The posted zone, speed, sanction and service time requirements are unchanged. ReviewPit/lock.log L1–5 records "simulated 87.9817 km/h approach cases=20 peakKmh=48.627030795065" and brake restoration. This is a synthetic sweep with 65 m available, not a reconstruction of the user's throttle inputs. ReviewPit/director.log L3–6 verifies speeding, stop-go, merge, cancellations, adjacent road exclusion and unchanged unbooked detection.
- An initial traffic simulation deadlocked when an exiting car stopped across the next occupied box. The release check now holds the rear car inside its box until the departure arc clears. A temporary centre-distance diagnostic also flagged side-by-side cars. ReviewPit/envelopes.lua checks simultaneous oriented 5.4 m × 2.4 m rectangles. ReviewPit/envelopes.log L1–7 records six simulated AI stops over laps 2 and 3 with stationarySec from 25.0 to 38.1 and "minimum separating margin=1.6319032798379". ReviewPit/motion.log L1 records "bicycle path boxes=13 maxLateralErrorM=0.27487939470905 limitPeakKmh=47.020806045341". These approximations cannot establish in-game clearance.
- ReviewPit/check.log L4–8 verifies build selection, "PASS both gates in human 5 lap / 6 AI fixture", "PASS assertions=92 disk report writes=0" and "PASS in-memory BeamNG pretty JSON pairs=20". ReviewPit/audit.log L8 gives "PASS L2 installed static only". P1 repair attempt 1 awaits live measurement. P2 has no qualifying run yet.

## Gates

Field and laps describe the reviewed pit build 01 race. The installed build is 02. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | ReviewPit/audit.log L8, PASS L2 installed static only | Route and calibration consistency | Pit-02 | PASS |
| P1 | Limit 50, peak 53.601 km/h, +10 s. Stationary 29.126 s, service confirmed, HUD confirmed | gates.P1.visits[0], penaltySec and log L7010 | Pit-01 live | FAIL |
| P2 | Reviewed run only 2 laps | gates.P2.laps, five laps required | Pit-01 live | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | — | consecutive races, contacts, crashes, DNFs, gap m | — | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=97.9826, focused=yes, dnfs=0, one lap with errors | ms, errors, DNFs, results | P1-R3 comparison only | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Pit-01 live | 2026-12-17 | 2 laps, human, 3 AI Pro, focused yes, garage confirmed | Service 29.083 s, stationary 29.126 s, speed 53.601 km/h | P1 speeding | settings/gt3-overhaul-20261217T063146Z-9-6.json | ReviewPit/beamng.log L6011, 7008–7010, 7056–7071, 7093–7100, 7955–7957 |
| Pit-02 | 2026-12-17 | First P1 repair, AI traffic, mixed gate recording | Offline checks passed | Live P1 retest and P2 pending | No game report written | ReviewPit/check.log, audit.log, lock.log, director.log, envelopes.log |
| Additional start | 2026-12-17 | driver=ai, laps=2, carCount=4 | Started on pit build 01 during review and replaced latest JSON | Ineligible for P1 or P2 | settings/gt3-overhaul-20261217T070832Z-10-7.json | ReviewPit/additional.log L9217–9218, 9323, reason=green |

## Changes

### Phase 2 changes

Original paths copied and checked under C:/tmp/gt3-mission/backup-20261216-221342/. The additional pre-integration snapshot C:/tmp/gt3-mission/backup-20261217-0138-pit/ includes the separate recovery edits and new pit files. New paths had no predecessor. Common = lua/common/gt3, GE = lua/ge/extensions, App = ui/modules/apps/GT3RaceEvents, Mission = gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua. Pit = C:/tmp/gt3-mission/tests/pit. The car limiter controller was read and remains unchanged.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Common/pitSurvey.lua | All | Absent | GP survey points | Locate lane and return | Pit-01 | Shared position reference |
| Common/pitLane.lua | All | Absent | Projection, boxes, steering, tasks, strategy, gaps | Use the same geometry for each driver | Pit-01 | Pure pit decisions |
| Common/pitDirector.lua | All | Absent | Per-visit states, release, telemetry, radio, penalties, gate summaries | Coordinate pit traffic | Pit-01 | Records service and unresolved work |
| lua/vehicle/extensions/gt3PitService.lua | All, especially 10–15 and 146–149 | Absent | Fuel tank writes, tyre service, numeric freeze, controller restoration, timeout | Apply tasks to the car | Pit-01 | Readbacks and automatic cleanup |
| Common/overhaulReport.lua | 3–4, 10, 135–138 | Single tag 03, then separate 05 | Per-race pit build and base tag | Keep recovery and pit evidence identifiable | Pit-01 | Matching log and JSON |
| GE/gt3SessionFlow.lua | 3, 326, 335–342, 411 | Route timing radius | Include pit apron in multi-lap timing planes | Count crossings during a visit | Pit-01 | Keeps plane order and direction |
| GE/gt3SessionFlow.lua | 547, 1511, 1833–1839, 2293, 2303, 2340–2348, 2681–2683, 2903–2906 | No pit lifecycle | Plan, start, update, finish, reply, fuel and contact hooks | Integrate race sessions | Pit-01 | Finish before report save |
| lua/vehicle/gt3/nativeAi.lua | 570–572, 6342–6359, 6391 | Normal drive only | Approach cap and directed lane driving | Drive to assigned box and rejoin | Pit-01 | Commands expire outside a visit |
| GE/gt3CrewChief.lua | 1533–1541 | No pit call | Recorded cues and plan captions | Announce plan and release | Pit-01 | Respects mute |
| Mission | 2490–2496, 3234–3236, 3318–3319, 3376–3385 | Stuck relaunch and raw finish order | Exempt commanded stops, account for outstanding time | Avoid false relaunch and rank penalties | Pit-01 | Adjusted results when due |
| GE/gameplay/race/race.lua | 626, 761 | No pit carry | Clear on start and add outstanding seconds at finish | Apply unserved penalties | Pit-01 | Official elapsed time includes debt |
| App/app.js | 12, 598–639, 1557–1558 | No pit controls | Plan, commands, advice, cleanup and cache stamp | Make requests editable | Pit-01 | Garage and live HUD bindings |
| App/app.html | 3, 5–25, 113 | No pit controls | Plan editor, HUD strip and Event options button | Guide player | Pit-01 | Service and release visible |
| App/session.css | 1004–1027 | No pit styles | Position above garage and HUD, style traffic and clear | Keep controls accessible | Pit-01 | Stacking verified offline |
| Pit/survey.js, entry.js, lane.js, timing.js, integrate.js, fix.js, review.js, tests/layout/audit-p2.js | New | Absent | Survey, edits and audit helpers | Reproduce geometry checks | Pit-01 | Scratch only |
| Pit/run.js, director.lua, motion.lua, vehicle.lua, lock.lua, hud.js, build.js, check.js, report.lua, audit.js, record.js, logs and hashes | New | Absent | Offline cases, serializer, evidence and change record | Test the pit subsystem | Pit-01 | No game data writes |
| OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Session, gates, runs, steps, changes, blockers, next action | Phase 1 stop | Phase 2 pending and archived stop | Record new user scope | Pit-01 | D2 verdict retained |

### Pit repair 1 and P2 preparation

Pre-edit copies verified in C:/tmp/gt3-mission/backup-20261217-0301-p1r1/. ReviewPit paths are under C:/tmp/gt3-mission/tests/pit/20261217T063146Z-9-6/. No game report, car controller or map edits.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 123, 219–222, 246, 259–270 | Capture 8 m before reference, peak only | Allow 32 m lead for aligned booked cars, retain original late cutoff, record entry and first limit speeds, peak position and longest overspeed | L7008–7010 | Pit-02 | More braking distance and auditable limit crossing |
| lua/vehicle/extensions/gt3PitService.lua | 130–144 | Brake above 13.65 m/s with independent throttle feedback | Taper existing throttle override toward 13.55 m/s, preserve stronger brake input | Power under braking in approach simulation | Pit-02 | Brake and throttle assists act in separate speed ranges |
| lua/common/gt3/pitLane.lua | 87–105 | Release checked moving lane only | Include occupied apron ahead within 27 m | Blocked pair in fixture | Pit-02 | Front car leaves first |
| lua/common/gt3/pitDirector.lua | 275–280, 308–314 | Recompute stationary time from session clock | Continue accumulated service interval through hold and record apron gap | Avoid subtraction rounding and identify queues | Pit-02 | Measures whole wait without clamping |
| lua/common/gt3/overhaulReport.lua | 4 | Pit build 01 | Pit build 02 | Separate retest | Pit-02 | Single-lap base tag unchanged |
| ReviewPit/verify.js, beamng.log, verify.log | New | Absent | Snapshot and archive comparison | Preserve live evidence | Pit-01 live | P1 failure isolated |
| ReviewPit/build.js, check.js, audit.js, run.js, report.lua, lock.lua, motion.lua, director.lua, probe.lua, entrycheck.lua, traffic.lua, trafficdebug.lua, trace.lua, trafficgap.lua, clearance.js, envelopes.lua, logs, installed.sha256 | New | Absent | Approach, traffic and mixed field checks | Test changes in memory | Pit-02 | Offline evidence |
| ReviewPit/record.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, session, gates, runs, review, changes, next action | First run pending | P1 live verdict and combined run | Preserve attempt history | Pit-02 | P2 pending |

## Open blockers

- P1 failed on pit build 01 with a speeding penalty. Repair attempt 1 on build 02 requires a focused player stop. P2 requires five laps with every AI completing service in 25–45 seconds, zero pit contacts and no unsafe release. Check actual tyre and damage readbacks, service times including holds, and all release and rejoin gaps.
- D2 remains failed after the original three attempts. No D2 retry is included. D1 remains unverified. The current pit work does not prove broader R2 enforcement or safety car deployment.

## Next action

Run the combined five-lap race above and verify the resulting archive, run ID, build tag and log before another change.

---

## Archived Phase 1 stop report

The following report describes the installation at the earlier stop. Its instructions are historical.

**D2 failed after the third repair.** The completed single-file race passed the layout check but missed the spacing and contact limits. The mod on disk has been restored to gt3-p1-20261216-03. Both versions failed D2. Phase 2 has not started.

## Installed features and limitations

The Scintilla GT3 Races mission selects the surveyed 24h layout on gheo_nordschleife_2026. The garage uses the existing Race setup and rolling-start controls. The restored build uses a two-column grid. A running game may retain build 04 in memory until a full restart. No further race is requested.

Race diagnostics record the build ID, positions, timing, focused frame samples, gaps, contacts and retirement flags. The latest JSON is in BeamNG's current/settings/gt3-overhaul-last-run.json. Match its runId and buildTag to the archived gt3-overhaul-<runId>.json and the GT3-Perf lines before interpreting a run. Results can open with cars still on course. Check cars[].finished and lapTimes separately from dnfCount.

[Full run history and earlier evidence](OVERHAUL_STATE.md) includes baseline and prior attempts. The run table, gate verdicts, final evidence and change history below cover work through the stop. Unmeasured gates have no qualifying run.
 
## Gates

Live verdicts describe build 04. The disk installation is restored to build 03. D2 failed on both. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | Layout/checked-20261217T015043Z-7-4.log and rollback-l2.log L8 | route and calibration consistency | Build 04 and restored 03 | PASS |
| P1 | — | limiter, service seconds, tasks | — | UNMEASURED (needs user run) |
| P2 | — | AI stops, seconds, contacts, release gaps | — | UNMEASURED (needs user run) |
| A1 | — | clean pace vs human and field, % | — | UNMEASURED (needs user run) |
| A2 | — | consecutive races, contacts, crashes, DNFs, gap m | — | UNMEASURED (needs user run) |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | gates.D1.p95Ms=97.9826, focused=yes, dnfs=0, one lap with errors | ms, errors, DNFs, results | P1-R3 comparison only | UNMEASURED (needs user run) |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Historical run 2 | 2026-12-13 | Earlier instrumentation | Rejected, previous contact test damaged a car | Original G2, G4, G5 | MISSION_REPORT.md L20–32, L78–91 | See that report's raw log references |
| Saved result | 2026-12-16 | Last classification on disk | Two crash DNFs, lap count conflict | No overhaul verdict | settings/gt3-session-intent.json, lastRun | Prior beamng.log excerpts below |
| PRE | 2026-12-16 | Last logged start before log rotation | Contact followed by mission stop | No overhaul verdict | None | Prior beamng.log 56257.71001–56306.52387 |
| OFF | 2026-12-16 | Bun, Fengari, LuaJIT syntax, JSON | Offline checks passed | No live gates tested | No game report written | C:/tmp/gt3-mission/tests/check.log |
| P0 | 2026-12-16 | Original route, 1 lap, 6 AI Pro | Finished, user confirmed focus and garage return, engine flag disagrees | Original G2, G3, G4 | settings/gt3-overhaul-20261216T192204Z-4-1.json | Tests/baseline-20261216T192204Z-4-1.log |
| P1 offline | 2026-12-16 | Installed route and Lua validation | L2 PASS | No live gates tested | No game report written | Layout/audit.log, surface.log, check.log, build.log |
| P1 live | 2026-12-16 | 24h layout, 1 lap 6 AI Pro | L1 PASS, D2 FAIL | Original G2 G3 G4 | settings/gt3-overhaul-20261216T201822Z-4-1.json | Tests/phase1-20261216T201822Z-4-1.log |
| P1-R1 offline | 2026-12-16 | D2 repair attempt 1 | L2 PASS, live gates pending | — | No game report written | Layout/audit-r1.log, surface-r1.log, approach-r1.log |
| P1-R1 stopped | 2026-12-16 | Build 02 earlier start | Stopped, diagnostic only | Incomplete | settings/gt3-overhaul-20261217T002103Z-4-1.json | Tests/phase1-20261217T002324Z-5-2.log L3906 |
| P1-R1 live | 2026-12-16 | Repeat P1 settings, lost focus, returned to garage | L1 PASS, D2 FAIL | Original G2 and G4 | settings/gt3-overhaul-20261217T002324Z-5-2.json | Tests/phase1-20261217T002324Z-5-2.log L4259–9775 |
| P1-R2 offline | 2026-12-16 | D2 repair attempt 2 | L2 PASS | — | No game report written | Layout/audit-r2.log, surface-r2.log, approach-r2.log |
| P1-R2 live | 2026-12-16 | Repeat P1 settings, focused, returned to garage | L1 PASS, D2 FAIL | Original G2 and G4 | settings/gt3-overhaul-20261217T004931Z-4-1.json | Tests/phase1-20261217T004931Z-4-1.log L2682–8369 |
| P1-R3 offline | 2026-12-16 | D2 repair attempt 3 | L2 PASS | — | No game report written | Layout/audit-r3.log, surface-r3.log, roll-r3.log, approach-r3.log |
| P1-R3 stopped | 2026-12-16 | Same build, three earlier starts | Excluded | Incomplete | See stopped archive table below | Log L3157, 5916, 6517 |
| P1-R3 live | 2026-12-16 | Focused, returned to garage | L1 PASS, D2 FAIL | Original G2 and G3 | settings/gt3-overhaul-20261217T015043Z-7-4.json | Tests/phase1-20261217T015043Z-7-4.log L6779–8896 |
| P1-R3 rollback | 2026-12-16 | Build 03 restored | L2 PASS | No new live run | No game report written | Layout/rollback-r3.log and rollback-l2.log |

### Phase 1 live verdict for gt3-p1-20261216-04

**L1 PASS. D2 FAIL on original G2 and G3. Stop after repair 3 of 3.** The user confirmed uninterrupted focus and return to the garage. The engine agrees on focus. The single-file grid cleared the barriers at placement. Spacing later fell below the floor and two cars made contact.

#### Evidence for the completed race

- Archive `C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T015043Z-7-4.json` matched `settings/gt3-overhaul-last-run.json` with SHA256 `a89fb1c9a9fc6a11c06f4276d8deecbe635bd5d10304eb636684f05cf26cc36e`. The original `beamng.log` was copied to `C:/tmp/gt3-mission/tests/phase1-20261217T015043Z-7-4.log` (Log). Tests means `C:/tmp/gt3-mission/tests/`, Layout means its `layout/` subfolder. Review is `Layout/live2-20261217T015043Z-7-4.log`. Cross-check is `Layout/verdict-20261217T015043Z-7-4.log`.
- Tests/phase1-20261217T015043Z-7-4-audit.log L1–14 gives `expectedBuild=gt3-p1-20261216-04 newestCodeUtc=2026-12-17T01:31:55.196Z`. Log L6787, 6897, 8710–8713 and 8896 give `608.84670 ... run=20261217T015043Z-7-4 build=gt3-p1-20261216-04 ... reason=requested`, `625.06795 ... t=16.280 ... value=7 reason=green`, `1384.86672 ... Flowgraph state started: Finish Screen`, `1384.88766 ... reason=finished` and `1399.00348 ... camera cockpit`. Only L6787–8713 count for race events.
- Archive fields give `status=finished mode=race laps=missionLaps=timingLaps=1 carCount=7 aiSkill=pro aiRacecraft=clean driver=ai gridSlot=3 diagnostics=true tyres.compound=supersoft tyres.preheatMode=soaked`.

| Check | Verdict | Measurement and source |
|---|---|---|
| L1 | PASS | Log L2766 `Verified 51 collision landmarks, maximum height error 0.00014m`. L6779 `value=-666.921,-2540.134,390.907 layout=Nordschleife_GP_NoArena_24h nodes=1268 lengthM=25368.885760421 formationM=25108.885760421 prefabId=24697 present=true reason=start_line`. Review L4–6 matched garage, launchExit and grid to individual logged positions, route targets and body bounds. `pitErrorM=0.060864149993018 staticPitWallMarginM=0.3240334032300307 pitExitMarginM=4.735604761470782` and `grid=7 maxErrorM=0.6332859927772 minDot=0.99994649469593 minGridWallMarginM=5.049226573407194 minPairClearanceM=27.68784818979296`. These are estimated clearances at placement. |
| W1 | PASS | Archive gates.D2 `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=7.7073602`. MISSION_PROMPT.md L43 uses 8 s from staging. |
| W2 | PASS | gates.D2 `rollAttempts=1 formationLost=false`. Log L6818 `formation pace 110 km/h over 260 m of roll`. |
| W3 | PASS | gates.D2.plus10, Review L7 `minKmh=197.9937160316 sampleSec=10.0201736`. |
| G1 | PASS | gates.D2 `requestToGreenSec=16.2798044 elapsedAtGreen=0 sample2Sec=2.0787016`. Review L8 `plus2MinKmh=116.37596044907`. |
| G2 | FAIL | Archive followingGap `samples=14803 medianRatio=2.4367854158498 below7m=99 minM=-0.07715108146533 car=24459 kmh=48.911772734464 receivedSec=576.6520231`. The median clears 0.75. The minimum violates the 7 m body-gap floor. Only follow mode counts. |
| G3 | FAIL | Archive `contactCount=1 gates.D2.contacts=1`, contacts entry `a=24522 b=24459 kmh=20.4 phase=RACING raceTime=12.700000189245`. Log L6927 `644.49621 ... GT3-Contact ... car 24522 hit 24459 at 20 km/h`. L6928–6929 and 6970–6971 record impacts at stations 330 m and 335 m in the GP short hairpin. |
| G4 | PASS | Original retirement gate in MISSION_PROMPT.md L49. Archive `dnfCount=0 gates.D2.dnfs=0`, empty dnfs, no car.dnf and no matching Governor DNF lines. Cross-check L1–9 verifies classifications, retirements and finish counts separately. |

**Finish coverage.** Review L10 prints G4 false because the older offline checker also required every car to complete a lap. That extra requirement is separate from the specified zero-retirement gate. The report writer reads script retirements and race-state DNF flags in overhaulReport.lua L256–274, 332–343. Cross-check L8 gives `G4 retirements only true official finishes 3 unfinished 4`. Archive cars[].finished and lapTimes and settings/gt3-session-intent.json lastRun.classification agree. Rossi, Weber and Jager finished. Carter, Burton, Voss and Novak were unfinished. Log L8309–8312 still shows `car 24333 ... kmh=196`, `24396 ... kmh=169`, `24459 ... kmh=141`, `24522 ... kmh=124` just before the finish screen. No retirement or extra finish was inferred.

**Spacing diagnosis.** Cross-check L1–7 projects cars[].minimumFollow.posAtReceipt. Five minima were received near the first hairpin, between `receiptStationM 322.39` and `339.81`. Voss's minimum was received later at `batchReceiptSec 576.6520231 receiptStationM 18306.70 Hohe Acht Apex`. Receipt locations are approximate. A negative longitudinal gap alone does not establish a second collision. The first-hairpin incident is separately corroborated by Log L6927.

**Earlier starts excluded.** The same build produced three stopped archives under settings. Cross-check L10–12 and Log L3156–3157, 5915–5916 and 6516–6517 confirm `reason=stopped` for each. These are separate starts within the same repair attempt. Their events are excluded from the completed race.

| Archive | followingGap.below7m | contactCount | dnfCount |
|---|---:|---:|---:|
| gt3-overhaul-20261217T014441Z-4-1.json | 36 | 0 | 2 |
| gt3-overhaul-20261217T014530Z-5-2.json | 116 | 1 | 1 |
| gt3-overhaul-20261217T014938Z-6-3.json | 24 | 1 | 3 |

**D1 UNMEASURED.** Log L8711 `frames=758 focused=yes p95Ms=97.982599999909 physicsP95Ms=55.132400000048 dnfs=0 contacts=1 reason=summary`. Review L2–3 `samplesYes=758 samplesNo=0`, `medianMs=67.397400000004`. This was one lap. D1 requires five laps and zero Lua errors. Review L2 and Cross-check L9 give `logErrors=324 duplicateInputs=312` and `Lua errors 312 scene errors 12` during the race. Log L7502–7513 includes `Failed to find Sceneobject in SceneOctree` and `Render octree fixed`. The full audit L3–8 records `logLines=9292 GT3=3018 tail=400 LuaErrorLines=1967`, including 1950 duplicate input errors, 13 slotSystem, 2 map and 2 jbeam.fillSlots errors.

#### Rollback and stop

The previous completed build 03 recorded `followingGap.minM=0.59599425487063 below7m=87 contactCount=0 dnfCount=2` in settings/gt3-overhaul-20261217T004931Z-4-1.json. Build 04 reduced retirements but worsened the minimum gap and contact count. Section 5 rules 3 and 7 require rollback and a stop after the third repair. The exact build 03 files were restored, including its original build tag. Build 03 itself failed G2 and G4. No build 05 was made. The latest live evidence remains the build 04 archive.

Layout/rollback-r3.log L1–11 lists the SHA256 changes and confirms `PASS backed up 11 files, restored 10 exact build 03 files`. Layout/rollback-l2.log L7–8 shows `routeSHA=801e66f25ceeb75313cace18c725287f25c792d6917b0de16b13dd185069ada0` and `PASS L2 installed static only`. Layout/rollback-check.log L2–5 gives `LuaJIT syntax files=33`, `PASS assertions=78 disk report writes=0` and `build=gt3-p1-20261216-03`. Layout/rollback-surface.log L8–10 verifies the original formation and prefab. These results verify the files on disk. BeamNG was left running in the garage.

## Changes

Backup root is `C:/tmp/gt3-mission/backup-20261216-150129/`. Existing files were copied before modification with their relative paths. The original settings are under `user-before/`. Pre-edit hashes matched the backup. A post-edit byte comparison returned `other files byte-identical=850`, `gt3-race-control.json unchanged=true` and `gt3-session-intent.json unchanged=true`. New files had no original. No game, map, weather archive, car mod or previous mission document was edited.

Line numbers refer to the resulting files. **Mission** is `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua`, **Flow** is `lua/ge/extensions/gt3SessionFlow.lua`, **Vehicle** is `lua/vehicle/gt3/nativeAi.lua`, **Writer** is `lua/common/gt3/overhaulReport.lua`. **Tests** means `C:/tmp/gt3-mission/tests/`.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Writer | 1–73 | Absent | Build ID, protected JSON saves, focus and timing sampler | Preserve run identity and engine measurements | OFF / P0 | In-memory checks pass, disk and runtime unmeasured |
| Writer | 74–154 | Absent | Per-request metadata, grid, green and contact snapshots | Keep event settings and start evidence | OFF / P0 | Separate each requested run |
| Writer | 156–216 | Absent | Gap ratios, official lap and HUD history, DNF sources | Avoid stale samples and destructive progress reads | OFF / P0 | Retain final timing even after graph teardown |
| Writer | 217–303 | Absent | Stage sampling, focused frame summaries, final report | Capture D1 and D2 evidence before reset | OFF / P0 | No automatic live verdict |
| Flow | 12–25 | No observer | Guarded module load and event calls | Isolate a report failure | OFF / P0 | Garage and control flow continue on test faults |
| Flow | 1055, 1426 | Start and stage only | Observe accepted request and actual placement | Exclude rejected settings | OFF / P0 | Create run and grid snapshot |
| Flow | 1459–1460, 1475 | Release command with pace delay | Also send run ID and mark green | Correlate vehicle samples | OFF / P0 | Same pace delay and release |
| Flow | 1793–1795 | Sim and real deltas | Forward raw frame delta to observer | Avoid capped real-time measurements | OFF / P0 | Existing session clock retained |
| Flow | 2248–2249, 2258 | Finish and cleanup | Save once on finish, fail or stop | Preserve counters before restaging | OFF / P0 | Stop after finish leaves results intact |
| Flow | 2825–2829, 2846 | Text diagnostics and mission contact counter | Gap receiver and copy of debounced contacts | Cover launch through race | OFF / P0 | Includes phase and time |
| Mission | 2021, 2260 | Finish without state, update without raw delta | Pass state name and dtRaw | Distinguish failure and record elapsed time | OFF / P0 | No launch or route changes |
| Vehicle | 5821–5822 | Session pace only | Arm or clear per-run gap buffer | Reject leftovers from prior race | OFF / P0 | Active on AI green command only |
| Vehicle | 5841–5864, 6049 | Diagnostic gap line at intervals | Observe planner steps and send minima and batches | Detect short body-gap dips | OFF / P0 | No additional opponent scan or pedal command |
| Tests/package.json, bun.lock, node_modules, .bun-cache | Manifest L1 and generated dependencies | Absent | Local Fengari and luaparse install | Run offline outside the mod | OFF | Reproducible dependency lock |
| Tests/check.js | 1–127 | Absent | JSON inventory, Lua loader, pure checks, memory serializer | Check modules without game writes | OFF | See check.log |
| Tests/report.lua | 1–189 | Absent | Mocked lifecycle and fault tests | Verify reporting and isolation | OFF | No game reports created |
| Tests/baseline.js | 1–61 | Absent | Read-only archive, timing and log validator | Reject stale evidence | PRE | No matching report yet |
| Tests/check.log, Tests/preflight.log | Generated stdout | Absent | Offline results and timestamped preflight | Preserve evidence | OFF / PRE | Referenced above |
| OVERHAUL_STATE.md | Entire file | Absent | Gate register, evidence, changes, run steps | Resume from disk | P0 | Waiting for baseline |

### Phase 1 change log

The backup at `C:/tmp/gt3-mission/backup-20261216-153348/` includes the prior state and all modified files. Layout/installed.log has the original and resulting SHA256 of each mod file. Layout/lines.log gives the affected line spans. Layout/evidence.log L1 reports `changed=24 matchingStage=true unchanged=830 excludingState`. This is a single layout change with placement reporting, pending the first P1 live run. **M** is the 001-Scintilla mission directory, **S** is levels/gheo_nordschleife_2026/scenarios, **GE** is lua/ge/extensions, **Common** is lua/common/gt3 and **Apps** is ui/modules/apps. The Phase 0 change log above is historical.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/info.json | 25, 82, 133–145 | Nordschleife trigger and start text | GP marker and 24h text | Move menu entry to the GP start | P1 | Same mission and settings |
| M/race.race.json | 2–76335 | 1039-node T13 route and seats | 1268-node closed route, tangent normals, GP grid and anchor | Follow the selected layout | P1 | Timing and grid share the GP origin |
| M/surface_model.json | 19–5416 | Original route profile and hashes | GP pavement, shared survey, reindexed repairs, formation offset and rescreened line | Supply physical route inputs | P1 | Native guards pass offline, runtimeValidated=false |
| M/script.lua | 275–342, 417–459, 1501, 1525, 1794, 1811, 1861 | T13 sectors, old node ranges, duplicated kink lists and heading window | GP sectors, rebased shared ranges and one kink list | Preserve the physical corners | P1 | Warm-up and race use matching positions |
| M/coast_calibration.json | 18–26 | Gear bins without route identity | Existing physical bins with route and line hashes | Retain measured resistance | P1 | Live transfer unverified |
| M/matched_coast_calibration.json | 14–300 | Absolute telemetry paths | Run basenames and measurement hashes with layout provenance | Remove machine-local sources | P1 | Same measured values |
| M/steering_calibration.json | 13–92 | Unbound static points | Same points linked to route both here and in surface | Keep axle data consistent | P1 | No fabricated driving samples |
| M/solo_pace_calibration.json | 3–141 | Original station windows and line hash | Windows shifted along the common road and new hash | Keep reserves at measured bends | P1 | No GP pace measurement claimed |
| Common/raceSoloPlanner.lua | 42–48, 784–785, 802 | Old station coordinates and examples | Same keepout locations in new station units | Preserve the road positions | P1 | Decision logic and thresholds unchanged |
| S/gt3_ai_model.json | 2–7627 | Pure Nord route, obsolete sources and qualifying target | 24h geometry, advisory sectors, turns and straight windows | Rebuild route-dependent model | P1 | No lap forecast inherited |
| S/trail_brake_zones.json | 3–18685 | Other installation and old road order | New route source, ordered GP branches, shared loop and curvature zones | Match the advisory model | P1 | Matched station and apex indices |
| M/deco_bay_v2.prefab | 24–685 | Shutter off the marker axis | Centred shutter and shifted bay props | Align player and mapped doorway | P1 | Preserves stepped slats |
| GE/gt3SessionFlow.lua | 83–91, 332, 572–595, 822, 864–888, 1115, 1265, 1356 | Original pit marker, relative exit turn and fixed formation distance | Map-owned closure prefab, centred GP pit seat, lane bearing, survey formation distance and exit observation | Load the 24h layout through the garage | P1 | Flowgraph owns layout lifetime, unchanged launch sequence |
| Common/overhaulReport.lua | 3, 96–184 | P0 tag and basic target snapshots | P1 tag, prefab presence, start, pit, warm-up, rollout, grid errors and headings | Collect L1 evidence | P1 | New per-run fields and GT3-Session lines |
| GE/gt3RaceControl.lua | 77, 181, 843–849 | 1039 nodes, original title and 41600 progress steps | 1268 nodes, 24H and 50738 steps | Match the circuit | P1 | Half-metre progress quantization |
| GE/gt3HudDemo.lua | 30 | 1039 | 1268 | Keep demo consistent | P1 | Correct fallback |
| GE/gameplay/race/race.lua | 492 | Comment naming obsolete count | Route-independent comment | Remove stale count | P1 | No timing logic change |
| Apps/GT3RaceEvents/app.js | 12–22, 53, 58 | Prior stamp, outline, 20760 m, 48 regions, old profile and count | GP stamp, 24h outline, length, surveyed width range, elevation, regions and node count | Refresh garage and results | P1 | Uses current circuit geometry |
| Apps/GT3RaceEvents/app.html | 3, 55, 391, 427 | Old stylesheet stamp, start dots and name | Matching stamp, GP start dots and 24H name | Align overlays | P1 | Both markers on new line |
| Apps/GT3RaceControl/app.js | 14, 23, 30 | Cached template, old count and title | Versioned template, 1268 and 24H | Update main feed fallback | P1 | Matches GE |
| Apps/GT3RaceControl/app.html | 310, 318 | T13 race map | New visible and measurement paths | Match feed progress | P1 | Same outline as garage |
| Apps/GT3TrackMap/app.js | 8, 16, 20 | Cached template, old count and title | Versioned template, 1268 and 24H | Update standalone fallback | P1 | Matches GE |
| Apps/GT3TrackMap/app.html | 67, 75 | T13 race map | New visible and measurement paths | Match feed progress | P1 | Same outline as garage |
| Apps/GT3Tower/app.js | 25, 199 | Old name and divisor | 24H and 1268 | Keep alternate feed aligned | P1 | Correct node fraction |
| Tests/baseline-audit.log and saved game log | Entire files | Absent | Baseline output and log snapshot | Preserve the P0 evidence | P0 | No report modified |
| Layout/mesh.js, geo.js, probe.js, build.js and local package files | Entire files | Absent | Map extraction, spatial tests and candidate builder | Reproduce the survey and generated data | P1 | Generated files staged outside the mod |
| Layout/audit.js, surface.js, check-stage.js, evidence.js and logs | Entire files | Absent | Static checker, Lua probes, staging checks and hash comparison | Prove L2 and preserve the findings | P1 | No game, report or settings writes |
| OVERHAUL_STATE.md | Header, gates, runs, evidence, changes, blockers and next action | Awaiting P0 | Recorded P0 and P1 offline work | Resume at the live check | P1 | L1 and D2 pending |

### Phase 1 D2 repair change log

The backup is `C:/tmp/gt3-mission/backup-20261216-1634-run1/`. Layout/install-r1.log records the ten byte-verified replacements. The existing state file was backed up separately in the same directory. File aliases match the preceding table. The run column identifies the pending live retry.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76131–76315 | Row pitch 15 m, stagger 3 m | Pitch 28 m, stagger 14 m | Give cars merging longitudinal space | P1-R1 | Pole, lanes and anchor retained |
| M/surface_model.json | 20–785 | Original GP reference, hashes and grid metadata | Smooth inside offset between 1880 and 2190 m, refreshed derivatives, hashes, validation and grid dimensions | Address repeated outer-edge losses | P1-R1 | Extra right-side room, surveyed edges unchanged |
| M/solo_pace_calibration.json | 3–159 | No S approach windows | GP risk [1960,2160,0.50] and braking [1870,2060,0.10] with source run and new hashes | Budget for the observed grip loss | P1-R1 | Tested with existing planner, live effect unknown |
| M/coast_calibration.json | 23–24 | Previous route and line hashes | New linkage | Keep data consistent | P1-R1 | Physical measurements unchanged |
| M/matched_coast_calibration.json | 298–299 | Previous hashes | New linkage | Match current geometry | P1-R1 | Existing coast bins retained |
| M/steering_calibration.json | 89–90 | Previous hashes | New linkage | Match embedded calibration | P1-R1 | Axle measurements retained |
| S/gt3_ai_model.json | 9–5693 | Prior hashes and GP normals | Rebuilt from updated profile | Track the shifted line | P1-R1 | Advisory data aligned |
| S/trail_brake_zones.json | 8–9 | Previous hashes | New linkage | Match route references | P1-R1 | Existing apex stations retained |
| GE/gt3SessionFlow.lua | 1325–1329, 2120 | Fixed 90 m tail and 400 m timeout input | Survey through final occupied slot, use active formation distance | Cover changed row spacing | P1-R1 | Uses actual grid size |
| Common/overhaulReport.lua | 3, 228–238 | Build 01 and aggregate gap only | Build 02 and per-car below-floor count and minimum with receipt time and location | Locate close following without changing measurement | P1-R1 | Preserves all samples and thresholds |
| Tests/phase1-* and Layout/live1.js, live1-*.log, phase1-live-audit-*.log | New | Absent | Read-only report check, log copy, geometry and regression analysis | Preserve original run | P1 live | No edits to game reports |
| Layout/prepare-r1.js, build-r1.js, formation-r1.js, stage-r1/ | New | Absent | Derived candidate and formation survey | Reproduce the layout repair | P1-R1 | Original generator and stage retained |
| Layout/audit-r1.js, surface-r1.js, check-r1.js, report-r1.lua, make-approach.js, approach-r1.js, approach-r1.lua and corresponding logs | New | Absent | Static, reporting, projection and planner checks | Validate repair before live use | P1-R1 | No live gate awarded |
| OVERHAUL_STATE.md | Header, gates, runs, live review, changes, next action | Awaiting initial Phase 1 | L1 passed, D2 failed, first repair pending | Preserve evidence and retry count | P1-R1 | Awaiting a live run |

### Phase 1 D2 repair attempt 2 change log

Backup `C:/tmp/gt3-mission/backup-20261216-203817/` includes the state and every edited mod file. M is the mission directory, S is `levels/gheo_nordschleife_2026/scenarios`, Common is `lua/common/gt3`. Exact file hashes and changed spans are in Layout/install-r2.log. P1-R2 means the installed candidate for the next race.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76131–76315 | 28 m pitch, 14 m stagger | Restored 15 m pitch, 3 m stagger | Revert wider grid after G2 worsened | P1-R2 | Original Phase 1 slots, unchanged nodes and anchor |
| M/surface_model.json | 142, 145–148, 259, 339–340 | Build 02 hashes and 28/14 | Restored route and updated calibration hashes, 15/3 | Keep formation and surface references consistent | P1-R2 | Survey covers occupied rows |
| M/solo_pace_calibration.json | 109–130, 141–162, 194–222 | Schumacher S only on GP link, previous route hash | Added risk windows [240,495,.32], [785,1150,.52], [1480,1780,.50], [3150,3410,.55] and brake reserves [120,400,.10], [675,1080,.10], [1390,1680,.10], [3050,3325,.11], source runs and route hash | Address compression and departures | P1-R2 | Lower approach forecasts, live effect unmeasured |
| M/coast_calibration.json | 23 | Route 12c93a80… | Route 801e66f2… | Grid rollback | P1-R2 | Coast data preserved |
| M/matched_coast_calibration.json | 298 | Route 12c93a80… | Route 801e66f2… | Grid rollback | P1-R2 | Matched data preserved |
| M/steering_calibration.json | 89 | Route 12c93a80… | Route 801e66f2… | Match embedded calibration | P1-R2 | Steering points preserved |
| S/gt3_ai_model.json | 9 | Route 12c93a80… | Route 801e66f2… | Match restored route | P1-R2 | Advisory samples preserved |
| S/trail_brake_zones.json | 8 | Route 12c93a80… | Route 801e66f2… | Match restored route | P1-R2 | Zones preserved |
| Common/overhaulReport.lua | 3 | Build 02 | Build 03 | Distinguish next report | P1-R2 | No metric changes |
| Tests/phase1-20261217T002324Z-5-2*.log, Layout/live2.js, live2-*.log, inspect-r2.js, r2-input.log, before-r2.log | New | Absent | Log copy and offline analysis, including empty event lists | Check both starts separately | P1-R1 live | Source reports untouched |
| Layout/prepare-r2.js, stage-r2/, install-r2.js and logs | New | Absent | Restore slots, prepare and verify candidate | Limit changes to verified files | P1-R2 | Backup matches checked before writes |
| Layout/audit-r2.js, surface-r2.js, check-r2.js, approach-r2.js, approach-r2.lua and logs | New | Absent | Route, projection, report and planner tests | Verify installed data and preserved line | P1-R2 | Offline results only |
| OVERHAUL_STATE.md | Header, gates, runs, verdict, waiting, changes, blockers and next action | Awaiting build 02 | Build 02 failed D2, build 03 pending | Preserve evidence | P1-R2 | Tracks remaining attempts |

### Phase 1 D2 repair attempt 3 change log

Backup `C:/tmp/gt3-mission/backup-20261216-212913/` includes every edited file. Layout/install-r3.log L1–11 lists exact hashes. M is the mission directory, S is the level scenarios directory, Common is `lua/common/gt3`, GE is `lua/ge/extensions`. P1-R3 denotes the new build.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76115–76329 | Two columns, staggered 15/3 m | Centered single file at 32.5 m intervals with pole and formation anchor 260 m from line | Remove the first-turn merge from the starting layout | P1-R3 | New start positions, identical route nodes and order |
| M/surface_model.json | 142, 145–148, 259, 338–340 | Prior hashes, 400 m roll, 15/3 m | Refreshed references, 260 m roll, 32.5 m spacing, 50 m green target | Cover final slot and load release point from profile | P1-R3 | Consistent geometry and calibration |
| GE/gt3SessionFlow.lua | old 91–92, new 863–864, 1324–1327, 1385, 2114, 2118 | Fixed 190 m green target, staggered depth, leader two slots ahead | Profile release point, depth by occupied rows, immediate predecessor | Follow single-file slot order | P1-R3 | Countdown and lost-formation guard use same distance |
| M/solo_pace_calibration.json | 109–181, 214–262 | Risk [240,495,.32] and brake [120,400,.10], old linkage | Remove both, add risk [2720,2950,.50], [10725,11040,.58], [11125,11530,.60] and brake [2590,2865,.10], [10600,10910,.11], [11000,11425,.11], update sources and hash | Roll back first hairpin change and address observed departures | P1-R3 | Lower planned approaches at three affected sectors |
| M/coast_calibration.json | 23 | Route 801e66f2… | Route 089574b9… | Match new slots | P1-R3 | Physical data retained |
| M/matched_coast_calibration.json | 298 | Route 801e66f2… | Route 089574b9… | Match new slots | P1-R3 | Coast bins retained |
| M/steering_calibration.json | 89 | Route 801e66f2… | Route 089574b9… | Match embedded steering | P1-R3 | Points retained |
| S/gt3_ai_model.json | 9 | Route 801e66f2… | Route 089574b9… | Updated route reference | P1-R3 | Advisory samples retained |
| S/trail_brake_zones.json | 8 | Route 801e66f2… | Route 089574b9… | Updated route reference | P1-R3 | Existing zones retained |
| Common/overhaulReport.lua | 3 | Build 03 | Build 04 | Distinguish next race | P1-R3 | Reporting logic retained |
| Tests/phase1-20261217T004931Z-4-1*.log, Layout/live2-20261217T004931Z-4-1.log, inspect-r3.js, r3-input.log, before-r3.log | New | Absent | Log copy, regression, projections, static audit | Preserve live evidence | P1-R2 live | Original report unchanged |
| Layout/prepare-r3.js, stage-r3/, install-r3.js and logs | New | Absent | Reproducible candidate and installation | Verify backups and stage | P1-R3 | Only listed mod files updated |
| Layout/audit-r3.js, surface-r3.js, check-r3.js, approach-r3.js, approach-r3.lua, roll-r3.js, roll-r3.lua and logs | New | Absent | Route, session, planner and report checks | Validate stage and installation | P1-R3 | No live result inferred |
| Layout/record-r3.js and OVERHAUL_STATE.md | New script, state header, gates, runs, verdict, changes, waiting, blockers and next action | Awaiting build 03 | Build 03 rejected for D2, build 04 pending | Preserve results and attempt limit | P1-R3 | Final D2 attempt awaiting live evidence |

### Phase 1 rollback after D2 repair 3

The rejected build and prior state are in `C:/tmp/gt3-mission/backup-20261216-220605/`. The restore source is `C:/tmp/gt3-mission/backup-20261216-212913/`. The installation manifest was checked against both sides before writing. Lines refer to the restored files. Each row is the rollback for P1-R3 under §5 rule 3.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76115–76329 | Single file | Two columns, 15 m pitch and 3 m stagger | G2 and G3 regression | P1-R3 rollback | Restores build 03 slots and anchor |
| M/surface_model.json | 142, 145–148, 259, 338–340 | Build 04 linkage, 260 m roll | Build 03 linkage, 400 m roll | Restore consistent placement | P1-R3 rollback | Two-column survey |
| M/solo_pace_calibration.json | 109–226 | Build 04 local inputs | Exact build 03 inputs and sources | Revert trial as a unit | P1-R3 rollback | Original approach forecasts restored |
| M/coast_calibration.json | 23 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Consistent coast reference |
| M/matched_coast_calibration.json | 298 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Consistent matched reference |
| M/steering_calibration.json | 89 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches embedded steering |
| S/gt3_ai_model.json | 9 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches grid file |
| S/trail_brake_zones.json | 8 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches grid file |
| GE/gt3SessionFlow.lua | 91–92, 865–866, 1325–1329, 1387, 2116, 2120 | Single file and 50 m green | Two lanes and 190 m green | Match restored grid | P1-R3 rollback | Earlier rollout logic restored |
| Common/overhaulReport.lua | 3 | Build 04 | Build 03 | Identify exact restored version | P1-R3 rollback | Existing reports unchanged |
| Tests/phase1-20261217T015043Z-7-4*.log, Layout/live2-20261217T015043Z-7-4.log, checked-20261217T015043Z-7-4.log, verdict-r3.js, verdict-20261217T015043Z-7-4.log | New | Absent | Snapshot, audit, independent retirement and contact review | Separate finished race from stops | P1-R3 live | G4 and completion coverage recorded separately |
| Layout/rollback-r3.js, rollback-r3.log, rollback-l2.log, rollback-check.log, rollback-surface.log | New | Absent | Hash checks, backup, restore and offline verification | Preserve both versions | P1-R3 rollback | Restore verified |
| Layout/record-stop.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and report, state header, gates, runs, evidence, changes, blockers and next action | Awaiting final attempt | Stop record, report and evidence | Three-attempt limit | P1-R3 live | No further run queued |

## Open blockers

- Phase 1 D2 failed after the maximum three repair attempts. Build 04 failed G2 and G3. The restored build 03 previously failed G2 and G4. No passing build is available. Phase 2 and AI changes remain blocked.
- D1 lacks the qualifying focused five-lap run and a clean error log. Four cars had no official finish in the completed build 04 race. Later phases remain unmeasured.

## Next action

Stop under §5 rule 7 and retain the evidence until the user revises the attempt limit or provides a different scope.
