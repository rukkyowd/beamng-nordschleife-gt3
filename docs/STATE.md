# Mod State — Scintilla GT3 Nordschleife Racing

_Last updated 2026-12-10_

## Standalone solo controller

- The experimental controller owns steering, throttle and brake before
  the native waypoint and pedal planners in the solo validation path.
  It uses the model- and map-verified front-reference racing line,
  the measured steering curve, the tire and downforce force budget, and
  a forward acceleration forecast from the matching capability report.
  Steering tracks the rear axle, and longitudinal control shares the
  surveyed curvature, grade, banking and crest data. The game still owns
  grid staging, input routing, vehicle physics and official lap timing.
- Run 650093 (20261129T004921Z_28203090) took damage at about 26 s after
  the outer tires departed, which also lowered its observed grip. Rear
  axle pursuit reached about 49 s in 650094 (20261129T005226Z_28387899)
  before a growing slide. Curvature damping, an edge forecast and
  combined longitudinal/lateral force improved the next run.
- 650095 (20261129T005602Z_28603639) covered 12.238 km before leaving
  the tracking envelope. Engine damage stayed at baseline. Over the
  matched distance it was 8.31 s slower than the 7:20.65 lap. Body slip
  above 6 degrees fell from 30.56 s to 0.60 s, while applied brake
  increased from 55.88 s to 82.16 s. In the first 120 s almost all
  braking occurred below the computed backward speed envelope.
- 650096 tests power, coasting and braking against the same future
  speed envelope, instead of feeding the changing envelope slope directly
  into the pedal command. The edge control compares the actual predicted
  clearance with the clearance allowed by the surveyed reference line.
  Use `tools/run_gt3_recovery_check.py --single --standalone-solo --laps 1`
  to test a fresh start. The production mission now enables the pilot on
  every active AI car.

- Run 650096 (20261129T010249Z_29011390) was 2.40 s quicker than
  7:20.65 through the measured 12.24 km prefix, with 0.68 s of slip
  over 6 degrees. It stopped after leaving the tracking envelope.
  The following 650097 10.602 km start also stopped in this passage.
  At that point the geometric load prediction was 19.19 m/s² while
  the wheel-load snapshot implied 8.98 m/s². The taller contour
  compressed and unloaded the suspension faster than the steady force
  model assumed. 650098 caps transient compression in the forecast,
  retains bank/aero and negative crest loads, and uses actual wheel loads
  for the current throttle and brake.
- Run 20261129T011430Z_29712402, a stationary start at 10.602 km,
  reached the finish and continued to 0.772 km, completing the 235 s
  bounded check. It does not supply an official lap time.

- The same 650098 build started from the grid in
  20261129T012151Z_30153250. At 9.04 km it was 2.296 s quicker, with
  0.12 s above 6 degrees of body slip versus 24.96 s on 7:20.65.
  It nevertheless used 52.48 s of brake versus 44.12 s and took damage
  at checkpoint 514 around 10.3 km. The trace shows a rapid edge
  correction reversal on the fast approach.
- 650099 limits the wheel angle and slew at speed from the available
  lateral force and filters the edge correction. The standalone pilot
  remains experimental while the full-race stability checks continue.
- 20261130T202125Z_302406 (650101 build, solo path) reached station
  20,424 m of the lap at 245 km/h before the observer reported stale
  telemetry. It did not complete the final 0.4 km, so it is not an
  official lap, but it is the first solo run to reach the finish area.

## Multi-car standalone pilot and battle layer

- `--standalone-ai` enables the experimental trajectory pilot on every
  active car in `aiVehIds` instead of only `aiVehIds[1]`. It implies
  `gt3SoloBattleEnabled=true`.
- The battle layer (`lua/common/gt3/raceSoloBattle.lua`) is opt-in and
  only runs while the standalone pilot is active. It reuses
  `nativeRacecraft.vehicleRelation`, `trafficThreat` and `defenseThreat`
  for road-height checks and tactical intent. Each opponent has its own
  following cap and collision brake demand.
- Modes: `follow` (speed cap only), `attack` (commit to the roomier side,
  then hold that side while the opponent is within 110 m), `hold_lane`
  (side-by-side, no new lateral command), `defend` (short cover move
  toward the inside of the next bend) and `clear` (no traffic input).
- The planner receives a named battle input. The lowest active cap governs
  speed, including zero for a stopped leader. The controller uses the
  parking brake for the final part of a traffic stop and releases it as
  the leader opens the gap. The lateral offset stays within the surveyed
  bounds and ±3 m of the preferred line. `--no-battle` keeps native AI fallback
  near traffic.
- For a two-car comparison from the mission grid, run
  `python tools\run_gt3_recovery_check.py --standalone-ai --battle-path --battle-corner --solo-pace-calibration --paired-race --seconds 500 --laps 1`.
  The paired validation enrolls two staged Scintilla opponents in their existing
  grid slots. Add `--no-battle` and omit the two battle path flags for the control.
- Run exactly two cars with a scripted leader using
  `python tools\run_gt3_recovery_check.py --battle-fixture stopped --standalone-ai --seconds 34`.
  The `rolling` fixture starts with a moving leader target, and
  `--reverse-fixture-cars` swaps the vehicle roles. Run summaries record
  ownership, contact samples, damage, road clearance, and stop and restart times.
- `--battle-path` opts into surveyed passing and merge paths. The path
  checks road width and other cars before starting a pass and again during
  the move. `--battle-corner` adds experimental corner tactics. The late-apex
  fixture has completed clean passes and merges with both spawn assignments.
- `--laps 1` requires every watched car to complete a finish wrap. The
  report adds `standaloneBattle` and per-car `standaloneSoloPlanner.battle`
  telemetry (`mode`, `offsetM`, `speedCap`, `threat`, `opponentId`, `gap`).
- The production mission enables the standalone pilot, battle layer,
  surveyed pass and merge paths, corner tactics, controller-cost timing,
  and the verified solo pace calibration on every active AI car. The
  calibration is applied only when its surveyed-line hash matches the
  loaded surface model. Validation runs disable these production defaults
  before launch, so the native and uncalibrated controls remain available
  from the same staged grid. Surveyed passing uses grip checks when live
  tire condition is available. `--battle-grip-paths` explicitly requests
  the same checks for validation.

## 2026-11-28 solo brake preview and exit power

- The progressive brake preview accounts for the work done while pedal
  pressure builds, after allowing one more control update. It applies to
  clear, settled horizontal corners with surveyed force data. The older
  preview retains authority for crests, traffic, and unverified geometry.
- The first validation stopped when physics stopped advancing at a race
  clock of 1.10 s. The fresh repeat 20261129T000157Z_25358573 reached
  16.981 km in 1.10 s more than 650086. It spent 79.24 s above 2% applied
  brake versus 78.76 s on the matched benchmark distance. The preview
  calculation was used for 48.20 s. Engine damage increased near
  checkpoint 848 and the candidate remains off by default.
- On the 650086 benchmark, the oversteer coefficient fell below half
  during 18.64 s of nearly full power demand with less than half throttle
  delivered. About 5.12 s of those samples had both rear tires carrying
  at least 500 N, rear slip under 10%, body slip under 5.5 degrees and
  growing by less than 2 degrees/s, with the spin recovery inactive and
  the traction coefficient above 0.8. The solo exit-power trial restores
  a bounded part of the legacy cut when slip is actively unwinding.
  Brake preview, traction control and spin recovery retain their own
  behavior during this trial.

- The first exit-power run 20261129T001332Z_26053861 stopped with
  damage at checkpoint 61 and applied the candidate for 0.08 s before
  the stop. The fresh repeat 20261129T001544Z_26186090 finished in
  440.650 s versus 441.313 s on 650086. Official splits were 153.450,
  150.750, and 136.450 s. Engine damage finished at its initial
  2.685679 reading and the driver's gearbox stayed in Arcade mode.
  The fresh standing start test uses `--single --settled-exit-power --laps 1`.
  The new benchmark is 7:20.65 with the exit-power trial active.

- The exit-power lap applied the new recovery blend for 0.80 s across
  the full surveyed course. Compared at the same stations, time below half
  throttle with a nearly full request decreased by 1.76 s, while time
  above 2% applied brake increased by 2.36 s.
- Confirmation run 20261129T003038Z_27079966 crossed sector two in
  303.500 s, within 0.014 s of the reference through two sectors. It
  stopped on increased engine damage at checkpoint 848 after 374.92 s.
  Exit power stays opt-in and the progressive brake preview stays off
  by default. 440.650 s is the fastest verified lap in these trials.

## 2026-11-28 whole-course solo force planning

- The best full solo trace loses 10.25, 11.66, and 11.10 s to the surveyed
  offline model over 0–7 km, 7–14 km, and 14 km to finish. Those times use
  the same surveyed start and finish projection for both traces.
- The 7:21.31 lap recorded 48 brake applications of at most 0.28 s after
  the first 5 s, with 19 isolated by at least 0.35 s of released brake on
  both sides. In 40 cases the reported limit at peak pressure was within
  20 m. In 31 cases the binding planner waypoint changed within 0.32 s.
  This census includes short pressure cuts inside longer braking zones.
- The 650089 solo trial measures curvature on the selected continuous
  line join for the force planner and keeps discrete geometry where the
  join is clipped, too close to the edge, tactical, or at a junction.
  Raw crest limits and explicit stop and traffic limits remain in the
  solver. Use the validation runner with a fresh full-course
  `--single --solo-force-plan --laps 1` to enable the trial.
- The first trial, 20261128T213935Z_16806739, had a late-spawned opponent
  on track. Live traffic activated by 2.04 s. That run is invalid for
  solo pace comparison. The runner now deactivates opponents at final
  enrollment as well as at initial staging.
- The repeat, 20261128T214740Z_17292530, was 0.324 s slower than the
  7:21.31 benchmark over the first 17.87 km. Applied brake time was
  84.24 s versus 83.24 s, with 2.60 s fewer samples below half throttle
  while the speed controller requested nearly full throttle. The control
  20261128T214032Z_16863957 was stopped by its slip limit at checkpoint 722.
- The candidate race clock continued after a telemetry restart. The
  official time was 449.143 s in continuation 20261128T215757Z_17913764,
  with splits of 153.305, 151.189, and 144.650 s. Observed engine damage
  stayed at baseline. During the final straight the gearbox stayed in
  fourth at about 220 km/h under full throttle, with the controller in
  Realistic mode. A live probe confirmed all six forward gears and an
  intact gearbox. The 650090 session authority now returns the AI-owned
  car to Arcade mode if the setting changes while it is driving. The
  production whole-course geometry option remains disabled.
- A live test restored Arcade mode on the same finished car. On a fresh
  run with 650090, 20261128T220430Z_18312100, the car reached 277.21 km/h
  in sixth and retained Arcade mode through the capture. The geometry
  trial was 6.7 s slower over the first two official sectors than
  650086 and ended after an engine-damage increase near checkpoint 849.
  The gearbox fix remains enabled and the whole-course geometry trial
  stays opt-in. The full verified solo benchmark remains 441.313 s.

## 2026-11-28 solo pace and race validation

- The matched solo run on controller 650082 completed in 441.60 s in run
  20261128T081911Z_48414848. Its sectors were 153.35, 151.90, and 136.35 s.
  Controller 650081 took 444.40 s on the same surveyed line. The earlier
  650080 solo best was 443.90 s. Engine damage stayed at the initial
  reading through the 650082 finish.
- With the brakes released by a feasible coast preview, measured residual
  pressure above 2% fell from 6.76 to 6.16 s. The wheel-slip traction filter
  now executes on power. It had been skipped because its output variable
  already held a truthy default coefficient.
- The course-matched offline envelope for this line is 404.76 s. It is a
  steady solver reference. Telemetry shows that extra curvature introduced by
  a short return to the surveyed line can create a real brake demand even
  though the surveyed bend is shallower. At node 533 near Kesselchen, the
  controller asked for 11.18 m/s² of extra braking without a native brake
  request and selected a 40 m return. Controller 650085 tested longer
  returns. It gained 0.95 s through the first two official sectors, then
  hit the barrier at Hohe Acht in run 20261128T084133Z_49756977. The longer
  return policy was removed from the default. Controller 650086 restores
  the earlier selection and adds an opt-in solo test of how the return
  translates the car's heading from its current station to the plan anchor.
  In run 20261128T085451Z_50555163, the opt-in 9.3–11.3 km window
  took 32.66 s versus 33.42 s on 650082 by matching surveyed stations.
  Brake input above 2% fell from 2.84 s to 2.40 s in that window.
  The run finished in 441.313 s with no added engine damage. It gained
  1.737 s through sector two and lost 1.450 s in sector three versus 650082.
  The mission now selects this zone when it launches a solo grid.
- Solo sector testing now supports a stationary start on a verified surveyed
  station. It seeds the same mission governor checkpoint as a normal lap.
  Nordkehre stopped two full-lap attempts before the Pflanzgarten test window.
  Those attempts provide no evidence about the sector-three change.
- At 17.00–17.25 km, the 441.313 s lap gave up 0.93 s to the 441.60 s
  lap. The traces show repeated yaw corrections and early drive-torque cuts
  after brake release. In matched tests from 15.901 km, one control hit the
  barrier. The clean repeat took 19.882 s through 16.65–17.45 km. Reducing
  countersteer while the slide unwound completed cleanly but took 24.715 s,
  with 5.76 s of drive interruption versus 1.16 s on the clean control.
  The reduced countersteer experiment was removed.
- The earlier steering correction finished the same window in 20.052 s
  without added engine damage (20261128T190339Z_7450907). Peak body slip was
  15.15 degrees versus 11.91 on the clean control. The Pflanzgarten-only
  heading transport run stalled near checkpoint 848 without passing
  17.45 km (20261128T190549Z_7580660). The controller retains the
  full-lap verified 650086 setup, including heading transport at Kesselchen.
  The 441.313 s time remains the verified solo benchmark.
- At 16.76 km the clean control briefly commanded full native brake while
  the live target dropped to about 130 km/h. At about 135 km/h the target
  moved across actual speed twice and brake demand switched off, on, then
  off again. The short-lived target change preceded the torque cuts and
  provides a separate lead for the next brake-planning test.
- The 650083 race trial 20261128T083351Z_49295376 applied distinct corner
  reserves of 1.00, 0.985, and 0.970 on the three equal-spec cars. It paused
  at Nordkehre after a committed pass when body slip hit 52.46°. All three
  engine damage readings remained at baseline. Starting any fresh pass now
  requires the selected lane to cover the initial move without a hard brake
  or a tight bend. Committed cars keep their overlap rules. The revised
  multi-car behavior still needs a full live run.
- Managed Crew Chief now records which direction was actually spoken and
  revalidates queued calls against the current driver and session. The
  combined radio policy/intercom suite covers 71 cases.

## 2026-11-21 braking, racecraft, radio, and HUD

- Verified settled clear-air braking engages at 82% of the guard's estimated
  deceleration budget. The production Scintilla mission enables pedal slew.
  The current calibration applies at 10 pedal units/s and releases at 3.5/s.
  Traffic conflicts, explicit stops, and unsettled motion retain the protective paths.
  The surveyed surface force model applies the current tire condition and a
  single grip reserve. The mission-centerline envelope is diagnostic.
- Vehicle reactions require same-road geometry and an overlapping trajectory.
  Closing at 2 m/s or less does not trigger a traffic constraint. Defense
  requires a follower inside 1.5 car lengths closing above 3 m/s. A defensive
  move locks its offset for 3 s. Nearby cars with no scored conflict leave
  line tracking and clear-air approach pace enabled. A committed pass holds its side through overlap
  with one car length of exit clearance and a 12 s timeout for a separated move.
- The radio's game director is a frame-driven JS state machine. Lua validates
  transmissions with the current director before starting them and owns the
  priority queue, expiry, G-force gating, clip timing, and intercom. S1 and S2
  come from recorded timing boundaries. Timing records S3 on the finish-line
  crossing. The CC4 clips are preserved and the new comparisons and racecraft
  phrases use the neural pack.
- The two race layouts use the same positions. The 384 px right stack had
  zero gaps in the 1920 × 1080 browser harness. The radio panel measured 60 px
  while active and 0 px at zero opacity after eight seconds of silence.
- All 15 JavaScript suites passed, including 61 Crew Chief tests. All 61
  Python suites passed after four retired-path suites were migrated to the
  production mission lifecycle, surveyed force budget, and traffic policy.
  The repository syntax checker and LuaJIT accepted all 109 Lua sources.

### 2026-11-22 racecraft validation

- Revision 650063 selects the defensive side in the native plan's
  lane coordinates, using the road centre's direction and upcoming
  lateral displacement. An off-centre car no longer creates a false
  turn on a straight. Starting a new move requires a full 40 m road
  preview and separation outside body overlap.
- A committed pass also retains its lane through up to 0.75 s of
  missing opponent observations. Explicit clearance and verified
  separation onto another road level can end the commitment.
  Telemetry records the release reason, missing-observation duration,
  defense side, lane target, and remaining lock.
- The 650057 two-car baseline probe 20261122T165036Z_52068546 used a
  temporary leader speed limit to create closing speed. The attacker
  lost its second commitment 2.16 s in, with the other car still
  about 8 m ahead and the right edge clearance already below zero.
  The slip guard ended the capture with unchanged engine damage.
  Both cars used the normal race policy outside the imposed limit.
- The seeded 650063 probe 20261122T165935Z_52607027 did not establish
  the requested rolling speeds after teleporting. It later recorded
  damage for both cars near node 188 and supplies no inside-cover
  or clean-lap proof.
- In rolling probe 20261122T220125Z_1310281, revision 650063 selected
  the inside with a 3.0 s lock while it was still holding its previous
  lane for clearance. The follower made contact near node 170 before
  the leader could move. The path planner had removed the overlapping
  traffic observation before the following and pass controllers read it.
- Revision 650064 keeps those observations available. An imminent
  same-road catch now requests braking based on closing speed and
  bumper clearance. A new defense cannot start during a post-overlap
  lane hold. In rolling probe 20261122T220626Z_1611739 the follower
  requested full braking and held its right-side pass until the
  damage guard ended the run. The leader recorded a 0.63 increase in
  engine damage. The fixture set chassis speed directly without
  matching wheel rotation and does not establish a clean pass.
- In normal-grid run 20261122T220730Z_1675368, a temporary 42.8 m/s
  limit on the lead car created a repeatable catch. The pursuer held
  the right side from 92.56 s until 97.04 s, through overlap and until
  the leader was fully behind with a 10.46 m longitudinal centre gap.
  Neither car gained engine damage during
  the 108.9 s trace. The attacker crossed the modelled right-edge
  margin during the pass. The run produced no active inside defense.
- A second normal-grid run, 20261122T221219Z_1964442, stopped before the
  planned lead-car speed limit. The follower committed at 5.56 s and
  remained about 11.5 m behind longitudinally at the damage spike at
  7.48 s. The modelled right body clearance fell to 0.06 m before the
  spike. The lead car's damage stayed at baseline.
- Revision 650065 checks braking demand from the alternative path's
  geometry and lateral demand together before selecting a pass. The
  additional check uses the existing traffic-attack grip budget. In
  uncapped run 20261122T222051Z_2476305 the pursuer chose the left side
  at 5.24 s and completed the opening section with unchanged damage.
  The run stopped after a separate clear-air spin and damage near node
  723 at 327.92 s, with neither pass nor defense active.
- The uncapped 650063 run 20261122T214449Z_314955 completed official
  first laps of 444.05 s and 446.90 s with unchanged engine damage.
  The slip guard ended lap two at node 76 after 48.88° of body slip
  with no active pass or defense. This remains a clear-air stability
  case for the final braking and pace phase. The current revision
  still needs its three-lap verification.
- In that run Crew Chief played one leader comparison for the
  watched car at each of S1, S2 and S3. The first S1 clip started
  0.20 s after the timing crossing. The observer saved 214 timing
  and playback events, including the green and directional calls.
- In 20261122T222051Z_2476305 the watched car's S1 timing was
  158.50 s, with the first radio atom at 159.05 s and one leader
  comparison. The purple S2 clip aired 0.20 s after the crossing.
  No numerical S2 comparison aired. The car started hard braking
  shortly after that crossing. Measured wall-clock gaps between
  consecutive normal clips before S2 were 829–938 ms after accounting
  for the recorded clip durations.
- Purple comparisons now travel in a single transmission with the
  immediate purple announcement. A controlled game-UI replay delivered
  the complete 11-clip sequence with one validation and no duplicate
  purple, personal-best, or leader calls. Runs 20261122T223156Z_3141334
  and 20261122T223357Z_3262598 tested closings with both cars accelerating
  from rest on the track. The first ended at the slip guard and the
  second completed its time window with unchanged engine damage. Neither
  generated an eligible inside cover.
- The actual 1920 × 1080 game UI read the saved `aiRace` layout.
  Its timing panel was 460 px wide and the saved app list lacked
  Relative and Ticker. The packaged `aiRaceMission` layout registered
  all eight requested HUD apps. The game layout selection still
  used the saved generic key at that point. The mission now uses
  `aiRaceMission`. The actual 1920 × 1080 UI verified 384 px on all four
  right-hand panels, a gapless lower stack, 0.42 glass opacity with
  8 px blur, an unscaled 44 px top-centre event badge, and the radio
  panel transitioning from 60 px to zero height and opacity after silence.
- `tools/audit_gt3_racecraft.py` reports commitments, lane changes,
  defensive lock duration, and damage alongside official timing
  from each capture. Its separate evidence fields preserve the
  distinction between a clearance transition and an interrupted trace.

### 2026-11-21 race pace follow-up

- The settled clear-air approach uses the racing brake threshold when the next
  corner pulls the native target down. Unsettled or loaded approaches retain
  the protective threshold. Engagement and release interpolate across
  lateral load. Full-throttle eligibility still requires a positive speed
  margin and low lateral load.
- Joined lines can use surveyed aero headroom on a verified connection when
  the two curvature estimates agree. The connection gain is capped at 10%
  of speed and remains bounded by the measured surface force ceiling and
  original crest limit. Fully joined preferred-line corners with closely
  agreeing curvature can use additional measured force headroom, subject to
  the surveyed force boundary and tracking reserve. Tactical offsets use
  their actual driven geometry.
- Drive traction control uses longitudinal wheel slip during stable GT3
  power application. The native control remains available for missing wheel
  data or approaches outside that envelope. Actual brake application clears
  residual throttle from the command smoother. When the driven wheels
  have stopped spinning and the chassis is settled, the traction filter
  restores torque at 6/s. The settled release gate addresses 28.68 s
  of traction cuts in the 650050 leader's recorded lap.
  A settled exit with zero
  brake demand releases at up to 7.5 pedal units/s while pressure remains
  progressively trailed when the planner still asks for brake.
- Road-relative tracking now offsets excess yaw against the surveyed corner
  rate. This addresses alternating steering on a straight while preserving
  the yaw needed for a corner. Large slides retain native recovery.
- A clear, recently accepted line join is checked against the current swept
  body and force limit before reuse. Other joins still evaluate alternate
  lengths. A 120-case offline fixture measured 3.67 ms per reusable join,
  down from 11.29 ms. In-game control cadence still needs measurement.

### Live evidence

- Run 20261121T183602Z_346711, vehicle 38471, recorded a 457.88 s full lap.
  It reached node 972 at 436.12 s versus 431.8 s in the earlier comparison.
  This initial run missed the lap and checkpoint pace targets.
- The same lap had 8 of 1,195 applied guard-brake samples with a requested
  deceleration under 1 m/s², compared with the reported 1,017 of 1,734 baseline.
  The longest continuous straight low-pedal period was 0.16 s at 25 Hz,
  using curvature below 0.003 m⁻¹ and lateral G below 0.35 to identify straight
  samples. A second car slowed to recovery pace. This run preceded the
  racecraft changes and the final throttle and release-rate adjustment.
- Two-car runs 20261121T185342Z_1407480 and 20261121T190713Z_2218147
  covered the same race before and after a capture restart. The cars completed
  two laps each. Their fastest recorded laps were 459.25 s and 458.95 s. At the
  start of lap three the trailing car took damage at node 5, about 107 m from
  the leader. Line tracking had reported `traffic` while the car was on the
  racing line. This capture used the earlier proximity-only clear-air gate.
  The updated clear-air gate was used in the later rolling-line and racecraft captures.
- Updated clear-air and pedal calibration run 20261121T192539Z_3323673
  reached node 972 in 439.20 s for the leading car and 442.96 s for the
  trailing car. The leader's completed lap was 461.55 s. Its guard-brake
  count under 1 m/s² was 3 of 1,338 and its longest straight low-pedal
  interval was 0.12 s. The leading car hit the outside road edge at node 5
  on the next lap with the other racer 108 m away.
- A survey-matched 44 m rolling-line correction now adds clearance at that
  road edge. The archived triangle-mesh audit checked 2,460 poses across the
  two opening repairs with zero wall and support violations. Live validation
  is separate from this geometry evidence.
- After the rolling-line correction, run 20261121T194500Z_4485360 completed
  two clean laps per car. Second laps were 456.80 s and 455.05 s. On lap
  three a car spun under braking at Breidscheid and hit the right edge near
  node 446. The later revision 650046 completed three clean laps per car.
- Traction-only run 20261121T202121Z_6666237 finished a clean 464.35 s
  solo lap and reached node 972 at 442.30 s. It delivered more of the
  requested throttle in the opening sections, with no overall pace gain.
- The later-brake/aero run 20261121T203500Z_7484860 was stopped at node
  234. Steering reversals began on the approach to Flugplatz, with large
  alternating slip cutting the throttle even on open road. The new yaw
  damping targets the observed oscillation. Run 20261121T203919Z_7743900
  reduced the 95th-percentile absolute slip across nodes 107–133 from
  15.44° to 4.14° and reached node 130 at 169.3 km/h versus 136.9 km/h
  in the oscillating trial and 148.4 km/h in the traction-only trial.
  It completed the solo lap without added engine damage at about 449.96 s
  and passed node 972 by 427.96 s, improving on the 431.8 s reference.
- Production revision 650046, run 20261121T225408Z_2463828, completed
  three laps with each of two cars and preserved both baseline damage
  readings. The race timing recorded third laps of 444.60 s and
  444.10 s. Its lead car reached node 972 in 422.85 s on the first lap.
  The same car recorded 13 of 1,061 applied guard-brake samples below
  1 m/s² and a longest 0.12 s straight-line feather-brake interval.
  A full lap under 420 s still needs live verification.
- Run 20261121T234916Z_5771301 tested the optional torque-aware physical
  brake approach through one clean solo lap in 450.15 s. The production
  default leaves that option off. The subsequent aero re-solve completed
  a clean 448.80 s solo lap in run 20261122T000205Z_6540833.
- Run 20261122T001727Z_7462844 exercised a live pass after a temporary
  45 m/s lead-car cap on the straight beyond Flugplatz. The chasing car
  selected the right plan at 79.45 s, retained it during overlap, and
  cleared the opponent at 83.60 s. Both damage readings stayed at their
  respective baselines. The cap was restored once the new leader gained
  16.06 m. Engine radio events played commit, car left, and clear left.
- Uncapped run 20261122T002502Z_7917876 completed clean laps of
  447.00 s and 449.65 s. The leader reached node 972 in 425.60 s.
  Its 43 settled guard-brake onsets had a median raw demand of 0.83.
  Fourteen of 826 applied guard-brake samples were below 1 m/s² and
  the longest straight feather-brake interval was 0.16 s. On settled
  straights with over 3 m/s of target-speed headroom, the longest
  coast was 0.20 s.
  The watched car heard its leader comparison once at each crossing:
  2.5 s slower in S1, 0.5 s slower in S2, and 0.3 s faster in S3.
  S3 also played its purple announcement at the lap crossing.
- The higher near-field force ceiling in run 20261122T003957Z_8812384
  finished a clean 448.85 s solo lap. It was reverted to the previous
  surveyed corner limits before the torque-restoration trial.
- The 650052 torque-restoration trial finished a clean 450.85 s solo lap.
  Traction control held the coefficient below 0.90 for 7.72 s across
  232.28 s of sampled full-demand, low-slip running. Mean delivered
  throttle in those samples was 0.984. The lap trace also contained 24.52 s
  of residual applied brake after the preview cleared the request.
  The longest straight feather-brake interval was 0.12 s.
- Run 20261122T010446Z_10301163 replayed the archived 434.72 s run's
  sector settings on the current controller and kept its damage baseline.
  The watched car and the 650052 baseline both wrapped the nearest-node
  finish reference at 450.80 s in the complete trace. The replay's
  446.55 s HUD time belonged to a second car that the mission re-enrolled
  at launch. The harness now pins the solo roster during enrollment and
  saves mission timing by vehicle ID. The watched car reached node 850 at
  386.40 s and 15.9 km/h faster than the baseline at the same node.
  The normal mission sector settings were restored.
- Revision 650053 lets the clear-air guard use up to 0.80 of measured grip
  on a fully joined, settled, medium- or high-speed approach. It also
  releases residual pedal pressure faster when the preview clears braking
  and the car has speed headroom. The solo run 20261122T012356Z_11451968
  reached the same telemetry finish reference in 447.60 s, 3.20 s sooner
  than the 650052 baseline, with the same damage reading at start and finish.
- In the two-car 650053 run 20261122T022554Z_183355, both cars completed
  four laps with no increase in recorded engine damage. The fastest full
  rolling laps from the telemetry wraps were 441.44 s and 441.72 s.
  Car 38466 took damage late in lap five. Car 38211 finished lap five
  with its original damage reading.
- Revision 650054 rechecks early native brake requests on a settled,
  surveyed approach with speed headroom. It gradually reduces the
  engine-pull backstop as the racing brake estimate takes over.
  Run 20261122T075154Z_19746849 isolated car 59014 and recorded a
  clean 447.45 s mission lap. Its three measured splits were 156.10 s,
  154.60 s, and 136.75 s.
- Validation of the last pace calibration still requires a full lap
  below 420 s and repeated clean laps. Defense cooldown and hold behavior
  have dedicated policy tests.

### 2026-11-22 surveyed racing-line rebuild

- A 150 m station matching audit of the clean Hedwigshöhe solo lap
  finds the largest losses at Mutkurve (+1.53 s), Adenauer Forst
  (+1.22 s), and Steilstrecke (+1.19 s). At the Mutkurve entry, the
  near-field path approached 0.050 m⁻¹ of lateral curvature against
  about 0.028 m⁻¹ for the surveyed line and crossed the left-edge model.
  Tyre load and the path the car follows constrain the recoverable
  time. The station report and visual show measured speed
  independently of modeled speed.
- The archived 650054 lap logged 20.36 s of applied residual pressure
  during an accepted coast preview. Only 1.92 s of it was settled below
  0.8 G and 3° of body slip. The short settled spans distinguish the
  remaining pressure from steady straight-line feather braking.
- Revision 650066 terminates the old brake phase when a complete physical
  preview cancels native trim. A new approach must use the engagement
  threshold again. The regression covers brake, verified coast, then a
  demand above the release threshold and below the engagement threshold.
  All 76 suites and 109 Lua source checks passed.
- Two initial multi-car 650065 Hedwigshöhe probes stopped at the disk
  guard. Older closed and immutable telemetry was compressed in place,
  then verified byte-for-byte by SHA-256. The third run loaded the
  Hedwigshöhe geometry in both cars and keeps the archived model on disk.
- In run 20261122T225739Z_4684563 both cars cleared the first
  Hedwigshöhe passage without added engine damage. Peak absolute slip
  over nodes 715–725 was 15.14° and 14.61°. The follower still ran beyond
  the modelled left edge. The cars reached node 972 in 427.00 s and
  428.68 s and completed official first laps of 448.35 s and 449.85 s.
  Their longest settled straight feather-brake stretches were 0.12 s.
  Applied guard requests below 1 m/s² accounted for three of
  863 samples for the leader and two of 716 for the follower.
- The same run's follower took damage in lap two near node 724 with
  no defense or pass active. Before braking at node 718 it went from
  coast to full power for roughly 0.24 s. Coasting demand was 6.94–9.66
  m/s² and projected demand with full power exceeded the estimated
  12 m/s² brake budget. Revision 650067 keeps an existing brief lift
  through this case when the binding corner is within 1.2 s. An urgent
  demand still takes the hard-brake path, and the shared coast window
  caps the hold.
- The 650067 follow-up loaded the margin line in both cars, then
  restored the archived model on disk. Its first observed lift hold
  was 0.08 s at node 56. The first S1 crossing call started 0.20 s
  after the crossing. The minimum measured gap between its normal
  clips was 899 ms after subtracting the previous clip's duration.
- The node 715 replay used the checked-in selector geometry and
  recorded near-field position and motion. Revision 650068 chose a
  19.6 m join with 0.48 m of assessed clearance, versus the recorded
  12.93 m join. Added lateral curvature fell from 0.0302 to 0.0146 m⁻¹
  in the replay. The new selection only considers a smoother alternative
  on a fully joined clear-air line with at least 0.35 m of clearance.
  Both cars finished the live first-lap benchmark with no engine-damage
  increase. The official times were 446.60 s and 450.00 s, with 425.48 s
  and 428.56 s to node 972. Each car applied three sub-1 m/s² braking
  decisions. The race was stopped after the first-lap benchmark to run
  the wider-exit candidate.
- Revision 650069 adds up to 5% to the existing corner-speed target when
  the two curvature estimates agree within a ratio of 0.90–1.15 and the
  physical ceiling is within the measured aero speed range. The extra
  target keeps a 3% speed reserve below that ceiling. A join also needs
  0.35 m of swept-body clearance and no more than 0.003 m⁻¹ of added
  lateral curvature. The existing crest and speed limits still apply.
  The two-car trial of that allowance stopped at 327 s on lap one after
  the follower hit the Hedwigshöhe barrier. Neither car used an optional
  kerb join in the approach. From 650072 the extra uplift is explicit
  model opt-in, and the torque-restoration trial uses the baseline uplift.
- The exit-kerb screen found 86 of 4,161 stations in 27 short windows with
  0.178–0.700 m of candidate width. It checks the outside of easing bends
  for connected kerb triangles, shallow crossfall, and separation from
  surveyed walls over adjacent samples. The results are in
  `reports/surface_model/pace_search_20261122/hedwigshoehe_margin/exit_kerb_screen.json`.
  A 0.5 m collision-triangle recheck accepted 56 spans covering about
  280 m. The dense result is in `exit_kerb_dense_screen.json` alongside
  the first screen. Revision 650071 can load a separate model with room
  at 35 stations supported by dense spans on both sides. Clear-air joins
  can use the extra room when it restores swept-body clearance or reduces
  added curvature by more than 0.003 m⁻¹. They return to the surveyed
  spline with the same quintic connection. Kerb joins keep the native
  steering target and omit the pavement-based aero uplift. The archived
  model has no enabled kerbs.
  BeamNG handling and lap-time validation for the trial model remain open.
- The 650068 leader spent 11.2 s requesting full throttle with measured
  driven-wheel slip at or below 6.5%, traction control still trimmed,
  and the car settled below 0.8 g lateral and 3° of body slip. Of that
  time, 4.64 s had slip at or below 5%. Revision 650072 doubles the
  existing torque recovery rate in the narrower band with all four
  wheels loaded, full throttle requested, and clear pavement. The
  traction-control intervention threshold and loaded-exit behavior are
  unchanged. The release rate is recorded in native telemetry.
  The live 650072 trial observed the faster rate in both cars. Its first
  sectors were 154.30 s and 157.30 s. The guard stopped the run at
  328 s when the follower spun at Hedwigshöhe. The follow-up replay saw
  the same full-brake-to-power substitution before the spin, this time
  without the experimental corner-speed uplift.
- At 324.12 s in the 650071 trial, the follower requested native brake
  at full pedal. The preview replaced it with full throttle even though
  it projected 16.43 m/s² of deceleration under continued power against
  12.07 m/s² available. The pilot reached node 718 about 11 km/h faster
  than the same car role in the 650068 benchmark. Revision 650073 inserts
  a brief coast in this combination of a strong native brake request,
  positive coasting demand and a nearby force conflict. If the conflict
  persists through the coast window, the normal hard-bite phase starts.
  Replaying the recorded trajectory and reconstructed approach state
  changed the first three full-throttle frames to coast and the fourth
  to an 0.85 brake request. The replay is in
  `reports/pace_stability_recovery/20261123T034119Z_2561979/power_continuation_replay.json`.
  Both 650073 cars cleared Hedwigshöhe on lap one in the live follow-up.
  At 325.04 s, the follower coasted at 159.16 km/h with projected power
  demand at 14.12 m/s² against a budget of 12.11 m/s². The follower's
  engine-damage reading held through the corner. Both cars finished in
  448.70 s and 450.80 s. Their longest straight light-brake spans were
  0.08 s each. The first-lap benchmark times were 446.60 s and 450.00 s.
  The second laps were 446.70 s and 447.40 s with no engine-damage increase
  from either car's lap-two starting value. The watched follower heard
  one PB and one leader comparison at each of the three crossings, with
  0.25–0.35 s start latency and at least 825 ms between clips.
  Both cars completed three consecutive laps. The third-lap times were
  446.50 s and 446.85 s. The leader's engine-damage reading held for the
  entire race. The follower's reading rose by 0.222 on the opening lap
  and held through the remaining laps. Official timing and the guarded
  outcome are in `reports/pace_stability_recovery/20261123T041013Z_4296249`.
- The 650074 junction replay evaluated 233 first-lap frames. Thirty-four
  accepted a smoother connection within the narrower lane bounds. This
  included four frames at Adenauer Forst and eight at Mutkurve. The
  trial keeps the conservative width through the junction and only
  changes the join when the swept body clears it by at least 0.35 m and
  added curvature falls by more than 0.003 m⁻¹. The replay evidence is in
  `reports/pace_stability_recovery/20261123T041013Z_4296249/junction_smooth_join_replay.json`.
- The live 650074 smoother-join comparison completed three laps per car
  with both engine-damage readings at their launch values. Best rolling
  laps were 445.35 s and 445.85 s, gains of 1.15 s and 1.00 s over 650073.
  At 9.30–9.45 km the leader gained 0.12 s and averaged 186.0 km/h versus
  178.7 km/h. Neither revision applied brake in that window. The prior
  9.15–9.30 km window was 0.38 s quicker and recorded zero applied brake
  with 650074. A measured comparison of all 138 windows and the official
  timing are in `reports/pace_stability_recovery/20261123T045905Z_7227703`.
  Surveyed kerb permissions remain available, with no selected kerb join
  in the first lap of this capture.
- The backward speed profile now has an opt-in combined-force solver.
  It brackets a feasible braking-entry speed using the grip available at
  both ends of each segment, with the existing node and traffic caps.
  The prior pass could test a speed with no remaining cornering grip and
  discard a feasible intermediate entry. In 455 sampled 650074 frames,
  the replay raised one target by over 1 km/h and lowered 18 by over
  1 km/h where the old estimate exceeded the modeled force budget.
- A separate trial makes the live tyre-and-load ceiling authoritative on
  verified preferred-spline nodes within the measured speed range. It
  retains a 3% speed reserve and the independent crest limits. Kerb joins,
  tactical paths and unverified geometry retain their previous logic.
  In the fixed-geometry replay, six targets rose by over 1 km/h and eleven
  fell by over 1 km/h. Replay numbers describe plan targets, not driven
  speeds or lap-time gains. Both model options require live validation.

- Re-extracted all 4,161 cross-sections from the hashed collision archive.
  Every station matches the archived corridor records. The aero and friction
  refit used 14,948 surviving screened samples. The candidate comparison
  used the same archived capability inputs and forward/backward speed solver
  for every line, including the archived engine and coast bins.
- The minimum-bend rebuild modeled at 409.75 s and cleared all 41,442
  swept-body samples. Using quicker sections of the pace-weighted line
  brought the full model to 408.02 s. The blended line cleared all 41,430
  swept-body samples with the same 0.5 m lateral tracking allowance. The
  archived reference model was 410.25 s.
- The light pace weighting brought the modeled lap to 405.75 s. A second
  selection of faster sections reduced it to 404.54 s and cleared all
  41,428 swept-body samples with zero material or wall intersections.
  The shorter-window search modeled at 404.56 s. The wider-window
  search found no worthwhile substitutions. Candidate results and the
  speed, clearance, and line overlays are in
  `reports/surface_model/pace_search_20261122`.
- The compiled model requires a complete front-reference footprint audit.
  BeamNG validates the model hash, vehicle configuration and dimensions,
  and collision landmarks before using it. The first live load verified
  42 landmarks. Its telemetry uncovered a legacy baseline ID assumption
  that has been fixed and regression-tested. Candidate trials save and
  restore the installed model.
- The rebuilt minimum-bend line was active with surveyed force enabled
  through the first 287.92 s and no added engine damage. The storage
  guard ended the capture. Older validation runs were losslessly
  compressed and checked against their original SHA-256 hashes before
  the next full-distance trial.
- The 404.54 s model entered a two-car trial in run
  20261122T084248Z_22800613. The trailing car ran past the left-edge
  clearance from nodes 715–717, then reached 18.26° of body slip under
  braking at node 720. It hit the barrier at node 722. Its racecraft
  state was on the racing line throughout the incident. The installed
  model was restored, and the next geometry trial widens tracking room
  through that approach and apex.
- The Hedwigshöhe revision shifts 39 stations over 194 m and clears
  all 41,430 swept-body samples. It models at 404.76 s. In the first
  two-car trial, 20261122T153455Z_47527670, the leader re-applied full
  power between brake applications into Hatzenbach and reached 138.66
  km/h at station 340 m. The car lost rear grip at turn-in and hit the
  barrier at node 20. The run ended before reaching Hedwigshöhe. The
  original model was restored after the trial.
- The Hedwigshöhe revision completed a solo official lap in 448.10 s
  on controller 650057, run 20261122T153650Z_47642763, with no added
  engine damage. In the revised passage, peak absolute body slip over
  nodes 715–720 was 16.72°, against 19.00° in the crashed trial.
- A further opening-line variant with smooth adjustments at Hatzenbach
  and the 12.2 km wall passed 41,431 swept-body samples with no material
  or wall intersection and modeled at 405.05 s. An earlier variant with
  the same opening changes but an abrupt constraint repair elsewhere
  produced a zero-speed section. The line search and runtime compiler
  now require a converged, positive speed envelope.
- Controller 650058 tested a forecast-based release and a brake-phase
  hold on the same Hedwigshöhe line in run 20261122T155200Z_48552111.
  At node 500, measured light brake on low-slip straights fell from
  0.24 s to 0.12 s and full throttle increased by 2.32 s, but elapsed
  time rose by 1.28 s. The slip guard paused the car at node 722 with
  51.52° body slip and no added engine damage. The controller change
  was reverted.
- Controller 650059 tests greater brake authority only on settled,
  fully joined, clear-air straights above 165.6 km/h. It ramps the
  allowed fraction of measured static grip from 0.80 toward 0.90 and
  fades out the extra authority with lateral demand. Clean 650057
  threshold samples at Schwedenkreuz and Adenauer Forst sustained
  16.00–16.85 m/s² at the lower quartile, after subtracting the grade
  contribution. Its live check uses the proven installed line.
- The broad reserve trial 20261122T160224Z_49175971 completed a
  clean 449.10 s solo lap on the archived line, 1.65 s slower than
  650054 on the same setup. It spent 1.96 s less on the brake and
  2.72 s more at 95% or higher throttle through node 1038. The
  time loss occurred in sector 3. On the Aremberg approach it
  eliminated a measured 59.8% brake pulse and arrived at the main
  braking zone 5.4 km/h faster. Revision 650060 uses the extra
  brake reserve only in the existing Schwedenkreuz sector tuning.
- The localized 650060 trial 20261122T161632Z_50024382 moved the
  Aremberg braking point about 10 m deeper while retaining the earlier
  pulse. The 650061 trial 20261122T162242Z_50394448 deferred the
  pulse for four telemetry samples. When the projected full-throttle
  demand rose above 90% of the brake budget, the pulse returned at
  64% pedal. During that pulse the binding corner was still about
  180 m out and residual braking demand was below 70% of the budget.
  Both trials were deliberately paused after capturing the approach.
- The 650062 trial checks whether a brief lift can bridge this
  transition. It permits up to 0.24 s of coasting in the calibrated
  sector while the distant ceiling has measured braking reserve.
  Active braking, a nearby ceiling, urgent braking, and a conflicting
  object continue through the normal protection path.
- The 650062 test 20261122T162753Z_50705509 completed a 448.65 s
  solo lap with unchanged engine damage. At the same Aremberg preview
  station it carried 223.4 instead of 217.1 km/h and did not apply the
  earlier 59.8% brake pulse. The new coast and full-power deferral
  branches did not activate there on this pass. Through node 1038,
  the trial logged 1.96 s less braking and 2.48 s more full throttle.
  It was still 1.20 s slower than the same-line 650054 lap, with a
  1.45 s loss in sector 3. The previous driving policy and archived
  line were restored. The A/B trace and candidate code are saved in
  `reports/surface_model/pace_search_20261122/later_brake_trial`.
- The force-screened join experiment in revision 650055 completed a
  458.85 s live lap. Its changes were reverted before testing the rebuilt
  racing line with the 650054 driving policy.

## What this mod is
The `aiRace/001-Scintilla` mission on `gheo_nordschleife_2026` supplies a
Scintilla GT3 and spawns one opponent. In the default all-AI mode both
cars use the native controller and GT3 governor. RaceControl publishes
the live standings, timing, and driver state to the HUD.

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

## 2026-12-03 garage input, camera modes and diagnostics

- **Click-through fixed structurally.** The race panels are separate app slots
  stacked over the full-screen `GT3RaceEvents` overlay; hiding a panel with
  `visibility: hidden` does not remove its hit box, so the timing slot swallowed
  clicks on *Trackside* and the crew-chief/damage slots swallowed *Native
  tuning*. `gt3RaceEvents` is now the last entry in `aiRace`,
  `aiRaceMission` and `aiRaceMissionCompact`, and `session.css` sets
  `pointer-events: none` on `[id^="bng-app-slot_"]` while the garage or
  rolling-start view owns the screen.
- **Garage cameras.** `setCamera(token, mode)` accepts `pit`, `trackside` and
  `drone`. Trackside now frames the player's car when the whole field is parked
  (previously it returned early and the free camera never moved), retries
  `commands.setFreeCamera()` and reports when the switch does not engage. The
  drone mode selects the external `fpv_cam_drone` mod's `chaseDrone` camera and
  reports `camera drone unavailable` when the mod is missing.
- **Diagnostics.** Garage footer build stamp plus Lua-link dot (live / waiting /
  silent), a diagnostics drawer with the last payload JSON, last engine call,
  frame size, errors and a Copy button, guarded engine calls that log failures to
  `GT3-Garage`, and a cache-busted `templateUrl` / `session.css`.
- **Session logging.** `gt3SessionFlow` keeps the last 200 session lines in a
  ring buffer; `extensions.gt3SessionFlow.dumpLog()` writes them to
  `settings/gt3-session-log.txt`.
- **Native tuning** tries `menu.vehicleconfig.tuning`, falls back to
  `menu.vehicleconfig`, and logs which route opened.
- **Payload cost.** `gt3RaceControl` no longer duplicates `referenceTrace` on
  `player` (the row copy is the one the apps read), drops to 2 Hz when nothing
  moves, and logs the payload build time every 60 broadcasts.
- **Timing panel.** S1-S3 carry a small personal-best history sparkline derived
  from `sectorCrossing`; the panel keeps its 384x144 design size.
- **New tools.** `tools/layout_check.py` (paint-order/overlap guard),
  `tools/test_gt3_flow_sequences.py` (first load, restart chain, live countdown,
  route reload and guarded failure) and `tools/run_checks.py` (single PASS/FAIL
  summary for every check).
- **Verification.** Lua syntax, session-flow, mission, launch-lifecycle, HUD and
  race-UI checks pass. `python tools/test_gt3_player_identity.py` still fails in
  its own `updateVehicleIds` slice stub (`self:isAllAi` is not in the sliced
  chunk); this predates the change above. Nothing here was confirmed by an
  in-game run.


## 2026-12-03 continuous session - T1-T3 (intent record, driver choice, ownership)

- **Intent record.** `lua/ge/extensions/gt3SessionFlow.lua` keeps
  `settings/gt3-session-intent.json`: the effective setup, grid slot, camera,
  driver choice, driver-layout flag and the last run. It is read in `enter()`
  before the car's config is read, and only fields that differ from that config
  become garage changes (`M.intentChanges`), so a remembered setup costs no
  config reload. Every field is clamped to `setupLimits` on read; an invalid
  value is dropped, not applied. Writes happen on setup / slot / camera /
  driver change, on setup reset, and when a start is staged.
- **Driver choice.** The garage card carries a `Who drives` group (You / AI).
  `extensions.gt3SessionFlow.setDriverMode(token, mode)` accepts it only in
  `GARAGE_WARMUP` while no start is being applied, and the choice is persisted.
  The default is `human`.
- **Ownership stamp.** `script.lua` no longer has `ALL_AI_MODE`. It has
  `ALL_AI_EXHIBITION` (calibration / exhibition only, false) and a session
  stamp `self.playerDriver`, set to `'ai'` by every `launchRaceChecked` and
  flipped to `'human'` by `greenFlag` only when the garage choice is `human`.
  `C:isAllAi()` reads the stamp, so live-ownership sites follow the handoff
  while launch-time sites keep the value they were launched with.

  | Site | Meaning |
  | --- | --- |
  | telemetry `role` | launch-time |
  | `govClearance` | live ownership |
  | player enrolled in the AI roster | launch-time |
  | launch `ids` loop | launch-time |
  | launch TC level | launch-time |
  | `onVehicleReset` | live ownership |
  | `updateRacecraft` early return | live ownership |
  | `aiControlled` in `GT3RaceState` | live ownership |
  | `retireAi` player guard | live ownership |

  The `retireAi` guard skips retirement for the player's car unless that car is
  AI-driven in this session, so a human-driven player is never retired by the
  mission while an exhibition or AI-driven slot is.

- **Verification.** Offline checks cover driver ownership, setup persistence,
  in-place rollout retry, the finish-to-garage transition, and HUD layout stacking.
  The in-game visual and driven acceptance checks are tracked separately.

### Continuous session

`settings/gt3-session-intent.json` stores garage intent and the last run. The fuel history remains separate. Rollout retry clears gear, wheel and pose confirmations while keeping the current session token. A successful finish-to-garage transition creates a new token.

The session flow check exercises a gear timeout, one silent re-stage, a numbered blocker, and a retry with the same setup and slot. Layout checks include the driver's 720p profile.

### Garage to rolling start

The full-screen cover now only hides the grid teleport and placement; a start click never raises it, so the pit roll and the roll-up are watched live, and once the cars are on their slots it drops. Setup fields that need a config reload (wing, pressures) are applied in the garage one second after the last slider release, so Start has nothing to wait for; the start path only reloads keys that are still unapplied, and `resetSetup` puts the car's captured base config back. Rollout failures no longer set `error`: they publish named `blockers`, stop the loop with `halted`, and route to **Retry rollout** in place. `GT3SessionFlow` carries a `staging` block (`prepared`, `geared`, `total`, `minKmh`, `maxKmh`, `halted`) and the gantry reports `N of M in gear` or the settling speed band instead of a generic "staging" line. `Start Race` stays enabled through it.

A missing garage on load was a layout registration bug, not a payload bug: `aiRaceMissionDriver.uilayout.json` carried `"type": "aiRaceMissionCompact"`, and BeamNG looks a layout up by its `type`, so every `setUsedLayout('aiRaceMissionDriver')` logged `layout not found` and left the HUD with no apps. The layout now declares its own type, `enforceLayout` logs the layout that actually took, and `tools/layout_check.py` fails when a layout's type does not match its file name or is declared twice.

The garage records (`settings/gt3-session-intent.json`, `settings/gt3-scintilla-fuel.json`) are read through the file-local `readJson`: `jsonReadFile` returns nil for a missing file but can raise on content it cannot parse, and `getFuelRate` runs at the top of every broadcast, so an unreadable record would take the whole garage UI down with it. The fuel write is pcall'd for the same reason. `tools/test_gt3_session_flow.py` makes `settings/*` reads raise.

### Standstill escape round a stopped car

`raceSoloBattle` no longer refuses to plan a lane while the ego is under 8 m/s when the lane ahead is blocked by a car that cannot move. The blocked-lane exception now runs from a standstill, sizes the pull-out for the gap instead of race speed, and once that lane is committed replaces the zero stop hold with a 4 m/s crawl (`trafficPaceSource='crawl_around'`). A car the ego is merely following keeps the ordinary stop hold. Covered by `tools/test_race_solo_battle.py`, which fails with either the speed gate or the crawl release removed.

## 2026-12-04 qualifying pace (650104)

- An offline envelope model (planner force solve over `surface_model.json`,
  station by station) starts the surveyed line at **416.3 s** with the
  production `gt3SoloGripReserve=1.04`; the same model at the old .90 reserve
  is 422.5 s. The verified best driven lap is 440.65 s, so about **24 s is
  execution, not envelope**.
- Where the model has no grip left to give: corners are already planned at
  **99% of the fitted tyre + aero force** (`cornerPace` caps
  `gripReserve*lateralGripScale` at .99), and `useSurveyedCornerCeilings`
  replaces the legacy curvature ceiling with that solve. The remaining levers
  measured on the same model: reserve 1.10 = -1.2 s, measured grip +3% =
  -4.0 s, aero +10% = -0.9 s, aero +20% = -8.2 s.
- `gt3SoloPaceProfile` ships as **stable**; `attack` must be requested per
  start. Attack adds later braking on supported approaches and the
  lift-and-coast schedule, but its corner-pace extra is disabled
  (`raceSoloPlanner.M.cornerPaceExtra=0`) after the 2026-12-05 Hatzenbach
  bisect below.
- `corridorAt` now measures the edge correction with a **.15 m** floor and a
  .45 m cap instead of .25/.65. The surveyed line runs a median 1.06 m from
  the paved edge but **3 cm at the 10th percentile**, so the old floor held
  `edgeDeficit` negative across the fastest section of the lap, which also
  disables the attack lead, the coast tolerance and the lift support.
- Exit drive uses **95%** of the tyre's longitudinal capacity instead of 90%;
  the traction filter still cuts on real wheel slip.
- Not measured: none of this has been driven. `python tools/run_checks.py`
  passes 78/78. Next: `python tools/run_gt3_recovery_check.py --single
  --standalone-solo --laps 1` and watch brake time, slip above 6 degrees,
  engine damage and the official lap.

## 2026-12-05 production pace default

- The shipped pace is `stable`; `attack` must be requested per start. Attack
  does not survive Hatzenbach in a solo car: `20261206T002431Z_2558466`
  retired at 44.1 s at node 72 with +6989.9 aggregate damage, 8 off-track
  samples and a -2.74 m minimum margin, on the same 1.04 reserve and +0.015
  bias as the clean **421.129512 s** lap. The 421.050 s field and 421.129 s
  solo laps remain the best driven pace, not a repeatable default.
- The fallbacks select `stable`: `getStandaloneSettings`, the session
  fallback in `onStart`, `tools/start_gt3_validation.py`,
  `tools/run_gt3_solo_reference.py` and `tools/reload_gt3_validation.lua`.
  `tools/test_gt3_mission.py` asserts the production settings blob says
  `stable`; explicit `attack` and `stable` requests are both still asserted.
- Hatzenbach bisect: the regression is the corner-pace extra in
  `raceSoloPlanner.rowAt` — the grip request above .90 and the matching
  `attackPace`/`qualifyingPace` speed scales. Neutralising it with
  `M.cornerPaceExtra=0` lapped cleanly at **426.903 s** (147.600 / 146.481 /
  132.823), zero added damage, zero off-track, minimum margin +0.155 m, 93.96 s
  of brake in 148 applications, 44.84 % full throttle, run
  `20261206T005228Z_4234963`. The same setting with the extra on retired at
  node 72 after 44.1 s. The flag stays 0 until a safe replacement passes a
  driven run; with it off the 421.1 s laps are not reachable.
- Keepout gate: the extra is no longer a blanket switch. `cornerPaceMargin`
  (1 outside a keepout, 0 inside, 45 m ramp) scales the grip request above
  .90 and both speed-scale additions, so Hatzenbach keeps its un-boosted
  ceiling while the rest of the lap keeps the gain.
  `raceSoloPlanner.revision='2026-12-06-cornerpace-keepout'`. Solo
  `20261206T010832Z_5199257` lapped **421.968 s** (145.900 / 144.870 /
  131.199), zero added damage, zero off-track, minimum margin +0.194 m, 87.00 s
  of brake in 132 applications, 46.66 % full throttle, 13.96 s coast — 0.839 s
  off the 421.129 s best lap and 4.94 s quicker than the blanket-off split,
  with the keepouts protected. Repeat `20261206T012051Z_5938093` lapped
  **422.000 s** (145.800 / 145.300 / 130.900), also clean: zero added damage,
  zero off-track, minimum margin +0.177 m, 89.48 s of brake in 125
  applications, 46.33 % full throttle, 13.80 s coast. The two gated laps span
  0.032 s, so the pace repeats; both cleared Hatzenbach. Both are
  **first-lap-after-restart** figures - the session's freshest tyre state, not
  cold-tyre pace (see the two-lap check below).
- Two-lap check of that first-lap question, one recorder spanning both laps
  (`20261206T070330Z_26500560`, `stable`, tree unchanged apart from the tools):
  lap 1 **421.887 s** (145.793 / 144.895 / 131.200) and lap 2 **425.787 s**
  (147.563 / 146.175 / 132.050), **+3.900 s** on the second lap (+1.770 /
  +1.280 / +0.850 by sector). Both clean: zero added engine damage, zero
  off-track samples, minimum margin +0.216 m then +0.151 m, 140 and 135 brake
  applications (83.56 s and 87.96 s), 48.90 % and 48.64 % full throttle. A
  baseline engine damage of 2.6856 was already present at spawn (0.08 s) and
  never changed. The later lap is **not** on warmer rubber at the lap scale:
  the KTS thermal-layer mean runs 93.3 C front / 102.8 C rear in lap 1's
  opening minute, only 82.1 / 99.0 in lap 2's, and drifts down with the track
  section rather than steadily, to 76.9 / 90.9 by the end of lap 2, while
  condition drops from 99.2 % to 96.4 % mean (93.6 % at the
  end) and the applied grip multiplier falls 0.949 to 0.918 front and 0.999 to
  0.991 rear. What falls is the axle **mean** across a lap, not the peak: the
  rears still climb to 114.6/114.9 C mid-run (next bullet), so this is wear
  plus the front axle cooling, not a car that stayed cold. The engine
  `tireTemp` channel is flat at 24.64 C for both laps and does not track tyre
  state, so KTS carries it.
  `tools/run_gt3_solo_reference.py --laps N` now records consecutive laps and
  writes per-lap windows and tyre state to `laps.json` instead of stopping at
  the first lap. `M.cornerPaceExtra` is
  removed. The planner test pins the ceiling inside and outside a keepout, and
  now also pins `attackPace`/`qualifyingPace` — the two terms the braking
  reserve (`.025*attackPace`) and the entry blend (`.30*qualifyingPace`)
  consume — to zero inside a keepout and non-zero outside.
- Axle split in that same capture: only the **rears** get hot. Per-wheel KTS
  thermal-layer means over the full 855 s record the rears rising from 97.7 /
  98.0 C at the first sample (100.9 / 100.3 C averaged over the opening
  minute) to **114.6 C at t=318 s** (RL) and **114.9 C at t=293 s** (RR) -
  above the 105 C working window - with the applied multiplier reaching
  1.013-1.020. The fronts never beat their own first sample (FL 98.5, FR
  98.6 C at t=0.1 s, the `preheatTyres('soaked')` soak) and decay to 75.4 /
  74.3 C, multiplier 0.968 -> 0.893 and 0.971 -> 0.881.
  `nativeGripPlanner.thermalAuthority` takes the **minimum across the four
  wheels**, so the cold front axle sets planner grip and is the pace limiter;
  a hot rear axle buys nothing. Front heat has no drive-torque `slipEnergy`
  behind it, only lateral brush work at the 0.970 `consistent` corner reserve,
  and it loses to road-contact and groove-airflow cooling between corners.
- Front heat rate, fitted from that capture on fresh KTS snapshots only (3,419
  per wheel; `tyreStateAgeSim` republishes at 1 Hz, so raw pair-wise
  derivatives are noise). Front layer rate against front slip angle: under
  1 deg -0.65 C/s (60.1 % of the lap), 1-2 -0.17 (17.5 %), 2-3 +0.26 (11.3 %),
  3-4 +1.71 (6.3 %), 4-6 +1.61 median / +1.91 mean (4.4 %), 6-8 +1.15
  (0.3 %). Crossover sits at ~2.3 deg and the net front rate is -0.028 C/s,
  i.e. -11.8 C per 422 s lap, which is the observed 98.5 -> 77.8 C decay. The
  rears are near neutral (-0.004 / -0.007 C/s) and heat on 40 % of snapshots
  against the front's 28 %. There is no brake-to-tyre path in the model
  (`brakeConductance = 0.0` on the race profile), so the ~127 brake
  applications per lap add nothing to the front tread: contact-patch slip and
  deformation are the whole front heat budget.
- Launch soak for the front axle. The launch now calls
  `preheatTyres('soaked', nil, {cornerTargets={FL=120,FR=120}})`, which raises
  only the fronts - unlisted corners fall back to the per-profile
  `WORKING_TEMP`, so the rears keep the stock soak. Fronts start 112.1 /
  112.3 C at multiplier **1.000 / 1.001** (was 98.5 / 98.6 at 0.968), hold the
  working window for about 45 s and then rejoin the same cooling curve, but
  run 6-12 C hotter with 0.02-0.03 more multiplier for the rest of the lap and
  end at 0.975 instead of 0.889-0.897. Rears unchanged (97.7 / 97.9 at 0.980).
  Two clean laps on that build: **419.281 s** (144.743 / 144.115 / 130.423,
  `attempt_20261206T160216Z_610848`) and **419.513 s** (144.700 / 144.334 /
  130.479, `attempt_20261206T161755Z_119203`), zero added engine damage, zero
  off-track, minimum margin +0.196 m then +0.150 m, identity `stable` with
  `2026-12-06-cornerpace-keepout`. They span 0.232 s against 421.887 / 422.039
  on the default soak, so the ~2.5 s gain repeats across sessions rather than
  being one hot lap.
- Station losses (`tools/analyze_gt3_station_losses.py`, capture
  `20261206T012051Z_5938093`, model `e5ecd4e5`): **the per-corner brake/apex/
  exit ranking is not a loss ranking.** `exec` is measured against the
  planner's own target, and on this lap the targets sit far above the
  envelope: 59 bins (5.9 km) ask for more than 40 km/h over the model, worth
  -28 s of plan gain that the exec column hands straight back. Fuchsroehre
  exit is the clearest case - actual 141-237 km/h against a model 143-232 and a
  target 262-294 - so the "24 s of exit loss" is an artefact, not recoverable
  time. Do not optimise against the exit bucket.
- Honest split, actual against the model: **+16.27 s in corner zones, +0.23 s
  on straights** (16.45 s over the covered 20.06 km; 402.92 s driven against
  386.47 s modelled). Largest bins: Kesselchen 11500-11600 +0.74 s and
  11400-11500 +0.73 s, Hohenrain 19900-20000 +0.48 s, Sprunghuegel
  16300-16400 +0.41 s, Klostertal straight 12000-12100 +0.40 s (178 km/h
  against 221).
- Kesselchen 11400-11600 offline probe (same capture, sim 262.3-273.0 s): the
  plan targets 80-90 km/h where the model says 103-120, and the car follows
  its own target to within 3-5 km/h, so the deficit is **plan-side, not
  execution**. But the car pulls only 1.0-1.27 G lateral (mean 6.0 m/s2, p5
  -10.0) with wheel slip up to 0.28 and body slip under 1.7 deg.
- Kesselchen, why it is slow (same capture and stations):
  - `govFric` is **not** the cause and not a surface property. It is
    `staticFrictionCoefMult`, identical on every sample (window 1.120 mean and
    max; lap-wide 1.000-1.120, 1.12 being the ceiling, hit on 20 % of 100 m
    bins), a control parameter defaulting to .95 and clamped to >=.95 - not a
    measurement. It also **cancels out of the surface force budget**:
    `condition = staticFric/mult/rawMu` and
    `mu = rawMu*condition*mult*reserve` reduce to `mu = staticFric*reserve`.
  - The runtime preferred line is **not tighter**: `surface_model.json` against
    `speed_candidate.json` over station 12088-12348 gives identical preferred
    points (mean and maximum offset 0.0000 m, model/preferred curvature ratio
    1.00 on 17 corner samples). An earlier note claiming 12-17 % tighter was
    wrong - it compared runtime `kL` with a curvature implied by the model's
    target speed (`requiredLateralG`), which is a speed plan, not geometry.
  - What remains is the grip budget: `mu` ~1.29 (`staticFric` 1.386 x .93
    reserve) against model `tireMu` 1.32-1.37 and measured grip 1.19-1.66 (mean
    1.45). Re-solving the ceiling on the runtime `kL`/`kN` at mu 1.29 gives
    113.5 km/h at 12208 where the model targets 117.7, 92.5 vs 104.9 at 12228
    and 81.0 vs 89.8 at 12248 - a 4-9 % shortfall, and it does not account for
    all of the 1.47 s, which is concentrated in the braking part of the window
    (target 190 vs actual 186 at entry). The remaining levers are the .93
    reserve and the transient/braking schedule, not friction accounting.
- No code was changed for the decomposition or the probe.
- HEAD bisect: the committed driving stack (`53382b4` planner/battle/battlePath/
  nativeAi, guards at 650101) lapped cleanly at **427.150 s** (147.650 /
  146.750 / 132.750), zero added damage, zero off-track, minimum margin
  +0.140 m, run `20261206T003739Z_3346297`. The same tree's current revisions
  retired both profiles at 44 s, so the Hatzenbach regression is in the
  uncommitted planner/battle/nativeAi work, not in the surface or the profile.
  The working tree was restored from
  `docs/agent-work/ai-pace/rollback_20261206/` afterwards, and all 80 checks pass.
- A stored profile no longer overrides the default in either direction. The
  value is taken from the stored settings only when that start asked for one
  (`gt3SoloPaceProfileRequested`, set by `tools/start_gt3_validation.py` and
  `tools/reload_gt3_validation.lua`); the marker is cleared and the resolved
  value written back, so a request applies to that start only.
- Solo captures carry their planner identity again. `nativeAi` attached
  `standaloneSoloPlanner.paceProfile`/`plannerRevision` only when the profile
  was `attack`, so every shipped `stable` recording had neither field and the
  reference tool's identity gate could not pass. The solo step now derives
  `paceIdentity` (`stable` unless the garage requested `attack`) and writes it
  with `raceSoloPlanner.revision` on each active command; the driving path
  still keys the attack extras off the unchanged attack-only local. Verified
  by `python tools/run_gt3_solo_reference.py` on `20261206T153835Z_57405495`:
  **422.039 s** (145.937 / 145.020 / 131.083), zero added engine damage, zero
  off-track samples, minimum margin +0.160 m, 89.04 s of brake in 128
  applications, 46.27 % full throttle - `cleanOfficialLap` true with
  `activePaceProfiles` `['stable']` and `plannerRevisions`
  `['2026-12-06-cornerpace-keepout']` on the lap, and both missing-identity
  lists empty.

## 2026-12-06 garage compounds and preheat

- The garage now names the two tyre decisions Kagoni's Tyre Simulation already
  owns: **compound** (SS / S / M / H) and **launch preheat** (quick / soaked /
  cold, plus an explicit target), written through KTS's own
  `setSlickCompoundPreset` and `preheatTyres`. The compound is read back from
  the car (`getSlickCompoundPreset`) and adopted until the card saves one; only
  a click that changes it counts, so a preheat click cannot overwrite a compound
  the card has not read back yet. The preheat is the garage's plan: it defaults
  to the calibrated soak and is not taken from the KTS panel.
- The launch applies the session's preheat to the field and defaults to the
  calibrated `{FL=120, FR=120}` soak, so the measured gain is the default rather
  than something a value left in the KTS panel can remove.
- The choice is persisted in `settings/gt3-session-intent.json` (`compound`,
  `preheatMode`, `preheatTemp`, `compoundChosen`) and stamped into the run at
  `requestStart`, not at record time, because the garage reopens in
  `GARAGE_WARMUP` before the finish is recorded. `lastRun` and `history` carry
  the compound; the personal best is computed within one compound only, and the
  card refuses the versus-previous delta across compounds and says why.
- All four slick compounds keep `profile.id == 'race'`, so
  `nativeTirePeakBudget`'s `modelCurveProfile == 'race'` contract still holds.
  A tyre *class* change (SEMI-SLICK and its relatives) is what would disable
  the peak budget; the garage does not offer one yet.
- Verified offline only: `tools/test_gt3_session_flow.py` (choice, refusal,
  readback adoption, persistence, run stamp, cross-compound PB) and
  `tools/test_gt3_garage.js` (payload, clicks, KTS-less inert state, `auto`
  target, cross-compound delta refusal). No in-game run yet.

## 2026-12-06 pace identity, keepout census and measurement hygiene
- Field commands carry the pace identity too. The identity was suppressed
  whenever a session existed, so a matched three-car lap proved nothing about
  the profile or planner that drove it. `nativeAi` now derives the requested
  profile from the garage parameter, tags every active command with it and with
  `raceSoloPlanner.revision`, and records `gripReserveConfigured` - the reserve
  the step actually received, with the warmup phase's pinned .90 - because a
  comparison across two reserves is not a pace result. The reference gate now
  rejects a lap whose capture used a different reserve than the one requested,
  and a lap with recorder gaps (`maximumDroppedIntervals`).
- The keepout gate can be counted, not just trusted. Every plan row carries
  `cornerPaceKeepoutMargin` (1 clear, 0 fully inside), `cornerPaceSupport` and
  `cornerGripBonus`, and the harness totals samples blocked, faded, supported
  and bonused per lap. This is telemetry only, so `M.revision` moved to
  `2026-12-06-cornerpace-census`; `tools/check_planner_revision.py` stamps the
  planner's hash under its revision names and fails the checks gate when the
  file changes without a bump, which is what a recorded revision claim needs.
- What the keepout gate costs is still unattributed. The 421.130 s comparison
  lap recorded `attack` / `2026-12-04-qualifying-pace-control`, not a stable
  pre-keepout lap. `tools/compare_gt3_pace.py` measures the pair at +0.911 s
  total but only +0.319 s inside the keepout ranges, with three of those bins
  faster on the newer lap, and it refuses a cross-profile pair by default. The
  427.150 s committed-stack capture does have a usable window (14.20-441.36 s)
  but predates identity emission and predates everything in `1db5c35..HEAD`, so
  it cannot isolate the gate either. The pair that answers it is one stable lap
  on the pre-keepout planner and one on the current planner at the same reserve.
- The carcass tyre temperature is not a measurement. `tireTemp` from
  `obj.getWheelAvgTemperature` reads 24.64 C on all four wheels for the whole
  422 s lap - frozen at ambient, not the front/rear split the lap summary once
  implied (those figures were `tyreWorkingTempC` at 105.0 and the rear
  `appliedGripMultiplier` at 1.000). The recorder keeps the raw value in
  `tireTempCarcassC`, publishes `tireTemp` only once the getter moves 0.5 C, and
  names the reason otherwise; the harness now reports KTS opening, closing and
  peak working temperatures, which are the thermal channel to read.
- A ten-minute lap is comparable without a second lap. The 422.039 s lap's 100 m
  dwell profile is committed as `docs/agent-work/ai-pace/baseline_20261206.json`
  (209 bins, 422.040 s), and every lap now reports a baseline delta plus sector
  deltas. Lap 1 is labelled `first-lap-after-restart` rather than cold.
- The identity gate has offline tests: `tools/test_gt3_solo_reference_gate.py`
  exercises fourteen outcomes, including a missing profile, a missing revision,
  the wrong profile, recorder gaps, a reserve the capture never used and a
  second lap that lost its identity.
- One dropped bridge call no longer costs a lap: `observe` retries inside a
  120 s grace window and journals `bridgeRecovered` with the gap, instead of
  returning `bridge_unavailable` after four consecutive errors at 247 s.
- The Kagoni tyre simulation is a documented requirement and an install check:
  `tools/check_install.py` fails when no pack carries
  `lua/vehicle/extensions/**/luukstyrethermalsandwear`, because without it the
  planner grip falls back to a multiplier of 1 and the tyre channels go null.
- `tools/prune_gt3_captures.py` reconciles the capture folder. A dry run finds
  1,041 runs / 33.1 GiB, of which 943 runs / 26.5 GiB are neither cited by a
  report or STATE nor among the newest six; 42 run ids STATE cites already have
  no capture left, only a manifest.

## 2026-12-06 pace fields verified live and one comparison tool
- The new capture fields were verified on a recorded lap rather than by
  inspection. `20261206T170307Z_62477866`, vehicle 183392, **419.600 s**
  (144.650 / 144.500 / 130.450), `cleanOfficialLap` true: zero added engine
  damage, zero off-track, 10,490 timed samples with matching margin and damage
  coverage, minimum road-body margin +0.190 m. Every sample after the rollout
  carries `paceProfile` `stable`, `plannerRevision`
  `2026-12-06-cornerpace-census` and `gripReserveConfigured` 1.04 (10,887 of
  10,910 samples), `cornerPaceKeepoutMargin` on 10,710, and no recorder gaps.
  The harness reported that reserve from the capture, not from the garage
  receipt.
- That lap is the first clean official solo under the 420 s interim gate, at
  419.600 s. It is **one** lap at the default 1.04 reserve, so it does not yet
  establish the gate or a pace gain; the 100 m baseline reads -2.400 s against
  the 422.039 s lap over 208 bins, largest single bin +0.36 s at 13,800 m
  (Karussell exit).
- The keepout census is attack-only, which the first stable lap exposed:
  `cornerPaceKeepoutMargin` is emitted for every profile (1,060 blocked and 254
  faded samples inside keepouts on this lap), but `cornerPaceSupport` and
  `cornerGripBonus` sit inside the `paceProfile=='attack'` branch, so a stable
  lap reports them as zero and cannot show what the gate suppressed. Counting
  the support the keepout removed needs a would-support field emitted for both
  profiles, plus an attack lap to prove it.
- The carcass tyre getter is now visibly unusable rather than quietly wrong:
  this lap's `openingTempC`/`closingTempC`/`peakTempC` are null on every wheel,
  while the KTS channels read 105.0 C working temperature and 97.0 (front) /
  97.2 (rear) C mean layer at the finish.
- One comparison tool. `tools/compare_gt3_corner_pace.py` is gone; its corner
  speed, load and aero comparison now runs inside `tools/compare_gt3_pace.py`
  on the same 100 m grid as the lap delta (nearest sample to each bin midpoint,
  both laps cornering at |kL| >= 0.005/m, applied brake per third of the lap).
  The pair is still refused on a pace-profile or surface-hash mismatch, so the
  attack 421.130 s lap still cannot be compared against a stable lap.

## 2026-12-06 would-support on both profiles and what the gate removed
- The keepout census now answers the question it was added for. `cornerSupport`
  is only meaningful on the attack path, so a stable lap could report where the
  car drove but not what the gate took away. The support test (path clearance,
  junction, |kN|, projected margin, edge deficit, slip, driven load, speed and
  condition) is now evaluated on both profiles as `cornerPaceWouldSupport`,
  without the keepout term, and the attack-only `cornerPaceSupport` is that same
  result gated by `cornerPaceMargin>0`. The plan rows and pedals are unchanged:
  the extra computation only publishes what was already decided for attack.
  `M.revision` moved to `2026-12-06-cornerpace-wouldsupport`.
- The harness separates three numbers that were previously one:
  `cornerPaceWouldSupportSamples`, `cornerPaceKeepoutSuppressedSamples`
  (would-support inside a keepout, i.e. what the gate removed) and
  `cornerPaceKeepoutFadedSupportSamples` (would-support in the 45 m fade ramp).
  A tenth gate check builds a synthetic capture and asserts all of them,
  including the bonus counter, because a counter that never fires is
  indistinguishable from one that cannot.
- A clean attack lap proves support and suppression live. Run
  `20261206T172609Z_63859939`, vehicle 200544, **418.897 s**
  (144.570 / 144.044 / 130.284), `cleanOfficialLap` true, zero added damage and
  off-track, minimum margin +0.208 m: **1,764** would-support samples, **1,635**
  with attack support, **129** suppressed by a keepout and **28** faded, 1,050
  blocked / 253 fade station samples, revision `2026-12-05-traffic-awareness`
  and reserve 1.04 as recorded.
- `cornerGripBonus` still never fires, and it is not luck. The bonus branch needs
  `cornerWeight>0` (support, joined rows, |kL| in 0.0035-0.014, keepout margin)
  **and** `row.gripReserve*lateralGripScale < 0.99`; with `lateralGripScale` at
  most 1.06 and the row reserve at 0.90 the budget test passes, so the blocker is
  `joined` (adjacent rows joined, paved clearance >= 0.55 m, |kN| <= 0.0016,
  |dkL| <= 0.0015, no brake-reserve reduction). Zero bonus samples across three
  recorded attack segments means the corner-pace *gain* is not being applied on
  this track at all: the keepout gate is gating a mechanism that never engages.
  Instrumenting which `joined` term fails is the next step, and relaxing any of
  those thresholds is a driving change that needs its own measured pair.
- Attack is not currently safe to race. Two of three attack runs retired with
  `aero_attachment_failure` at 86.8 s and 90.3 s (Schwedenkreuz, engine damage
  10,947 and off-track samples), while the run without a `--grip-reserve`
  override completed cleanly. Both retirements used the override, so the
  override path and the profile are confounded: do not attribute either failure
  to the profile until a pair is run with the same reserve.
- Known gap: an attack lap records `attackRevision` and a stable lap records
  `revision`, so only the stable path's string tracks telemetry-only planner
  edits. This lap's attack evidence therefore names an attack contract that did
  not change, not an exact file.

## 2026-12-07 body-aware line, slip bleed and the pass forecast

- The best clean solo lap is **418.950 s** (`9bdb5da`): every sector faster
  than the 422.039 s `2026-12-06-cornerpace-keepout` lap, zero off-track
  samples, +0.229 m minimum body margin, and the capped three-car grid held
  +0.50 / +0.53 / +0.52 m with no negative samples. It was recorded on
  `2026-12-06-body-aware-line`; the working tree has since moved the revision
  to `2026-12-07-slip-brake-bleed` with no lap recorded on it, so 418.950 s
  must not be quoted against the newer string.
- It follows the first clean stable lap under the 420.000 s interim gate,
  `20261206T170307Z_62477866`, **419.600 s** (144.650 / 144.500 / 130.450) at
  the default 1.04 reserve with zero added damage, zero off-track and +0.190 m
  minimum margin, and the clean attack lap `20261206T172609Z_63859939` at
  **418.897 s** (1,764 would-support samples, 129 suppressed by a keepout,
  +0.208 m). Both are single laps, so the 420.000 s interim and 416.9028 s
  model gates still need a repeat at one reserve and one revision. Absolute
  pace is scored against the 430.464 s calibration lap
  (`20261201T172127Z_4398711`, repeat 430.560 s); 441.313 s is 10.85 s slower
  and remains history only.
- Braking is still the measured loss. The frozen WP0 field lap
  (`20261204T192532Z_245718`, 432.950 s) spent 94.32 s on the brake across 137
  applications - 59 under 0.30 s, 38 under 0.15 s, median 0.36 s, longest
  3.44 s - with a median brake onset 55.2 m before its corner and at least one
  application beginning 0.4 m from it. 88.2 s of that came from
  `trajectory_brake` and 2.4 s from `outside_tracking_envelope`, which cost
  24.6 s in the pre-fix runs.
- Neither brake candidate has a measured gain. The WP2 lift ladder recorded 41
  preview samples on the 421.130 s lap - 28 already below the binding corner
  speed, 13 outside the lift range - and zero activations on the 421.050 s
  field lap, so neither lap can be credited to it. The WP3 brake-entry margin
  retired in all three live attempts (`20261205T071450Z_42802875`,
  `20261205T071748Z_42980934`, `20261205T072309Z_43301683`) without one active
  sample; the shipped default stays the ordinary in-envelope preview.
- The banked Karussell failure is a corridor problem, not a speed one. Clean
  `20261205T063715Z_40547875` and failed `20261205T075408Z_45161192` entered at
  163.8 and 163.7 km/h; at 13,790 m both slip angles read about 2 deg and
  1 deg while road-lateral velocity was 4.99 and 1.44 m/s, and the +1 % WP3 run
  read 0.46 deg of slip while moving sideways at 10.02 m/s. Slip is the wrong
  first signal there; the transition needs an early corridor prediction from
  lateral velocity and measured normal load.
- The battle layer is no longer inert and still completes no pass. Staged
  `20261206T180624Z_66274292` (caps 42/43/44 m/s, 40 s, stations
  18,400-20,420) had the fastest car close 40.7 m to 0.8 m, spend 5.5 s in
  `hold_lane`, commit four passes and lead in 0 of 1,238 paired samples, with
  180 `insufficient_pass_distance` and 0 `no_exit_advantage` rejections while
  the leader sat in `clear` for 1,127 samples.
- The cheap fix was tried first and reverted. `20261206T184138Z_635859`
  extended `passPreviewDistance` to the next surveyed corner (cap 1500 m):
  five commitments, 5.2 s alongside, ahead in 0 of 1,397 samples, 14.2 m
  behind at the end, and `insufficient_pass_distance` up from 180 to 244. The
  rejections were not on long straights - median runway was 135 m and every
  high-speed rejection sat at 20,171-20,637 m where both cars ran 43.25 m/s
  (a 0.02 m/s edge) because the 44 m/s validation cap compresses a 76 m/s
  clear-air pace. The extension is reverted and that trial's planner stayed on
  `2026-12-06-cornerpace-wouldsupport`.
- The pass gate is now a corner forecast (`f563058`, `041b6a3`, `506b715`):
  with a corner inside `clamp(speed*5, 250, 650)` m, the pass is granted when
  the candidate arrives 0.15 s earlier than the head-start-adjusted rival with
  0.30 m/s more exit speed; `gt3CornerPassForecastEnabled=false` restores the
  exact old gate and `corner_forecast_*` counters name every outcome.
  `40c679a` stops a laterally clear, already faster rival from setting a
  following gap or a brake demand. Verified offline and in fixtures only.
- `9bdb5da` narrowed the line band instead of the pace: the band is the road
  edge less the body footprint, measured line lag and `MIN_ROAD_MARGIN`, over
  the tightest of the next 6, 12 and 18 m. At station 20,755 m a defence asked
  for 1.38 m where the road could not hold the car and a corner ran 0.69 m
  outside. No pace was given up - the reference lap in the same commit is the
  418.950 s one.
- Uncommitted in the working tree: `2026-12-07-slip-brake-bleed`, a pedal
  bleed from 0.14 to 0.185 of body slip plus an edge response armed on the
  forecast margin rather than on the deficit (`EDGE_ARM_MARGIN` 0.95,
  `EDGE_BRAKE_MARGIN` 0.15). Its comment records the failure it answers - a
  reference attempt holding 0.66 brake through a -10.5 deg slide at 182 km/h,
  +17,188 engine damage and 8.5 m off its line - but no lap has been recorded
  on it.
- Open: step 6 of `docs/agent-work/corner-pass/PLAN.md`. No live staged run has
  graded the forecast against its eight gates (a completed pass, the rejection
  profile, overlap and time within one second, `defend_armed`, zero
  contact/damage/off-track, controller P95 under 15 ms, both spawn assignments,
  and a stable solo lap within 0.5 s of 419.6 s). Until that is reported with
  numbers, overtaking is the least verified behaviour in the build.

## 2026-12-09 garage, bay and start follow-ups

- **Pre-race grid feed.** `getRaceState` now returns the parked grid before
  RACING: the player in the chosen slot, the AI filling the rest, with no lap or
  gap yet. The bridge sends `flags.session = 'grid'`, so the tower and
  leaderboard show a neutral GRID flag with no zero gaps. `GT3RaceEvents` keeps the formation stage through `LAUNCH`, and
  `session.css` shows the tower, leaderboard and ticker while hiding the
  race-only apps. The AWAITING RACE FEED wall is gone from the pull-out.
- **Bay art.** The prefab is `deco_bay_v2.prefab`: 13 `bay_slat.dae` slats, 17
  art props and 2 `PointLight`s. The number board (`bay_sign_v7.dae`), tool
  cabinet (`bay_cabinet_v7.dae`) and six stacked tyres (`bay_wheel_v8.dae`) are
  textured meshes; their materials are in
  `art/shapes/gt3/scintillagt3races_bay.materials.json` and the textures are
  generated by `tools/make_bay_art.py`. The name is unique because the base
  game already ships `/art/shapes/gt3/main.materials.json` (bay_white) and
  shadows a mod file with that path; `gt3/bayDoor` loads the unique file before
  the prefab spawns, so the shapes import with their materials. The floor lines, hangers, plinth, top plate and
  ceiling strips use centred vertex-colour copies of the slat box
  (`bay_art_*_v2.dae`). The first art pass used flat coloured boxes with a
  base-height origin, so the props sat high and read as black slabs. The
  shutter still owns exactly the 13 slats. The session spawns the prefab
  (`bayDoor.ensure`); `info.json` has `prefabActive=false`. Checked live from
  the Pit box and Drone cameras: 17 props; the Drone shows the textured board,
  cabinet, tyre stacks and floor lines, and the Pit box shows the board,
  cabinet and floor lines.
- **Launch starter.** `requestStart` queues `launchWake` (unfreeze and crank),
  and `release` restores the AI input allowance and sets ignition 3 for a
  stopped engine. The roll clock starts on actual movement, with the 1.5 s
  fallback; `launchDrive` forces `manual` for any non-manual garage camera. Four
  live launches in a row cut at about 30 km/h after 3.80-3.85 s; the sampler saw
  no still stretch after the car moved, every run reached the grid, and no retry
  card appeared. A launch after the textured rebuild also cut at 30.1 km/h
  after 3.85 s, and the game was left in the garage.
- **Door sound.** `tools/make_bay_door_sound.py` writes the roller WAV, and the
  Begin click plays it with the lift, so the browser gesture is present. The
  sound includes the slat rattles and the stop clunk.
- **Docs.** The garage card, camera pass and continuous-session specs are marked
  built; the bay spec carries the deco_bay prefab, the coloured art pass and the live
  Pit box look. `docs/UI.md` describes the launch grid feed and the door WAV.
- **Still open.** The door sound was not re-checked here (the user reports it
  works); the 720p and Driver HUD check.
