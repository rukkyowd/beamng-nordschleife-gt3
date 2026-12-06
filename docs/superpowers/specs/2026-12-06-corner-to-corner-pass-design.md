# Corner-to-corner pass forecast, with defence armed by gap and closing rate

Date: 2026-12-06
Status: approved 2026-12-06
Approach: C from the 2026-12-06 brainstorm, with B's commitment rules and a
rewritten defence trigger. A (pace asymmetry) is a separate follow-up.

## Intent

The field becomes a train: cars queue nose to tail and nobody passes. The cause
is not the attack mode being off and not the cars being unwilling. It is the
gate that decides whether a pass is worth attempting.

Measured, from the staged three-car run `20261206T180624Z_66274292` (caps
42/43/44 m/s, 40 simulated seconds, stations 18400–20420, census committed in
`389eab0`):

- The fastest car (44 m/s) closed a 40.7 m deficit to 0.8 m, spent 5.5 s
  alongside in `hold_lane`, committed four passes, and was **never ahead in
  1,238 paired samples**. It finished 0.8 m behind the middle car and 66.7 m
  clear of the slow car.
- Its rejections: `insufficient_pass_distance` **180**, `no_exit_advantage`
  **0**. The slowest car, which is genuinely not faster than the car ahead,
  accounted for 587 `no_exit_advantage`. The gate is behaving correctly; it is
  answering the wrong question.

The question it answers today is "will I gain the gap plus a margin in metres
before the end of this runway", where the runway is a short preview distance and
both cars are modelled at a fixed speed. With a 0.7 m/s advantage that takes
hundreds of metres, so the answer on every straight is no. Real racing converts
that same advantage by carrying it through a corner and down the exit, where the
gain is in *time to a downstream station*, not in metres of a short straight.

The second half of the problem is that the car in front never fights. In the
same run the leader was in `clear` for 1,127 of 1,238 samples while a car sat
0.8 m behind it, and only reacted once the attacker was already alongside. A
pass forecast with nobody defending passes trivially and looks wrong, so
defence is part of this change rather than a later one.

## Goals

1. A pass attempt is decided by predicted **arrival time at a downstream
   comparison station** (a corner exit plus its following straight), for the
   attacking line against the rival's predicted arrival there, instead of by
   metres gained on the current runway.
2. The forecast can trigger from a realistic distance: the comparison corner may
   be up to roughly `clamp(speed*5, 250, 650)` m ahead, not only the 120–180 m
   the corner look-ahead uses today.
3. "Better exit" and "late braking" become the two ranked candidates the
   forecast chooses between, using the existing `late_apex` and `inside_brake`
   corner paths.
4. A pass commits when the predicted margin and exit-speed advantage clear fixed
   thresholds, and is re-verified every decision interval until overlap; the
   existing abort, tracking, keepout, road-margin and flag rules are unchanged.
5. The car in front arms one defensive move from **gap and closing rate**,
   covers the inside of the next bend, holds it through braking, and returns
   once clear — using the existing cover path, hold and return logic.
6. Both halves are measurable from the committed census: new counters for the
   corner forecast and for defence arming, and the census stays in the shipping
   build.

## Non-goals

- No change to dirty-air or wake physics. Measured effect at race gaps is
  already near zero and the preview factor stayed at 1.000.
- No tyre, fuel or engine-map strategy, and no per-car pace spread. That is
  approach A and it is a separate design.
- No new driver aids, no cockpit setting automation.
- No UI, no commentary, no grid scaling beyond three cars.
- No change to the shipped `stable` solo pace profile or its reserves.
- No new corner geometry: `cornerAhead`, `cornerPath`, `compareAtStation`,
  `linkedCornerExit` and the pass/merge/abort machinery are reused as they are.

## Anti-goals

- A pass that only works because the rival brakes abnormally, or that relies on
  contact, a keepout violation, or a road margin below the settled minimum.
- A change that makes the train *faster* by making the leader defend pointlessly
  on every straight.
- Relaxing any existing clearance, road-margin, overlap or flag gate to raise
  the pass count.
- Solo lap-time regression. The pass logic must not touch clear-air pace.

## Constraints

- Gate: `python tools/run_checks.py -q` must stay at 82 checks, 0 failed. A
  change to `raceSoloPlanner.lua` requires a `revision` bump plus
  `python tools/check_planner_revision.py --stamp`; this design intends to need
  neither, since `compareAtStation` and `passEntrySpeed` are reused unchanged.
- The census in `raceSoloBattle.lua` stays, with its counter names stable
  enough to compare runs across this change.
- `raceSoloBattle.lua`, `nativeRacecraft.lua` and `nativeAi.lua` are CRLF; edit
  with `newline=''`.
- Another workstream holds uncommitted changes to `docs/UI.md`, the
  `GT3RaceEvents` app, `gt3SessionFlow.lua`, the mission `script.lua` and three
  `tools/test_*` files. Do not stage or commit those.
- Controller cost: per-car P95 must stay under 15 ms and the grid wall/sim
  ratio under the existing budget (4.65 for six cars, 3.10 for four). The
  forecast adds plan comparisons, so cost is measured, not assumed.
- Recorded runs must carry `paceProfile` and `plannerRevision` as they do today.

## Approaches considered

**A — grid asymmetry.** Give each car a measured pace difference (tyre age,
fuel, engine map, driver profile). Cheap and physical, and it is what makes a
pass possible at all. Rejected as the *whole* answer because the staged run
already had a real 2.1% spread and still produced zero completed passes: the
spread engages the machinery and then the runway test refuses every attempt.
Worth doing later as the source of durable differences between cars.

**B — commit on space and timing, not pace.** Trigger the attack when a lane is
free and there is runway, committing to a side. Commits and holds work today
(four commitments, 5.5 s overlap, no contact), but a commit with no completion
test becomes a dive, and with cars at 1.04 reserve that is what put two of three
attack laps in the barrier at Fuchsroehre. Its commitment and abort rules are
adopted inside C; its gate is not.

**C — corner-to-corner forecast.** Judge the pass by predicted time to a
downstream station across a corner and its exit. Chosen: it is the only option
that turns the measured 0.7 m/s advantage into a decision, it uses machinery
that already exists and already passes its own fixtures, and it is where "late
braking" and "better exit" live. Defence by gap and closing rate is included
because the forecast's rival model assumes the rival holds the preferred line,
and a rival who covers must invalidate the forecast rather than be ignored.

## Design

### 1. The forecast replaces the runway-gain test

Today, in `updatePassPath`, when closing is low the code builds
`forecast.predictedGainM` from `gainAtDistance(runway)` and rejects with
`insufficient_pass_distance` when it is below
`ahead.forward + ego.length*.5 + MERGE_CLEARANCE`.

Replace that decision with a comparison of arrival **times** at a station:

- Let `corner = cornerAhead(surface, reference.s, .005, range)` with
  `range = clamp(ego.speed*5, 250, 650)`, falling back to `.0032` for shallow
  corners, exactly as today but over the longer range. `corner.comparisonDistance`
  (currently `exit + 45`) is the comparison station.
- `referenceProgress = compareAtStation(surface, reference.s,
  corner.comparisonDistance, ego.speed, condition, nil, following, ...)` is the
  rival's predicted arrival (it is already computed this way today).
- For each candidate path (straight lane change, `late_apex`, `inside_brake`),
  `prediction = compareAtStation(..., path, ...)` is the ego's predicted arrival
  on that line, with the same condition, drive authority, aero scale, driver,
  grip reserve, pace profile and attack support that produced
  `referenceProgress`.
- `compareAtStation` with `following` caps the ego's modelled speed at
  `lead + (gap - desiredGap)*.7`, so `referenceProgress.seconds` is an ego held
  behind the rival but still starting from **the ego's station**. The rival has
  a head start of `gap` metres, so its real arrival is earlier by about
  `gap/leadSpeed` (0.28 s at 12 m and 43 m/s):
  `rivalArrivalSeconds = referenceProgress.seconds - gap/max(5, following.leadSpeedMps)`,
  `winSeconds = rivalArrivalSeconds - prediction.seconds`. Require
  `winSeconds >= 0.15` and
  `prediction.exitSpeedMps >= referenceProgress.exitSpeedMps + 0.30`.
  Without the subtraction every pass looks a quarter-second better than it is,
  which against a 0.15 s threshold would pass dives.
- Commit the candidate with the largest `winSeconds`. Record
  `M.departureForecast.cornerSeconds`, `.cornerWinSeconds`, `.cornerStation`
  and the chosen `kind` for the census and telemetry.

The merge margin is the existing `MERGE_CLEARANCE`; the 0.15 s and 0.30 m/s
thresholds are starting points to calibrate in the first staged runs, not
physics.

### 2. Trigger range and the straight fallback

- The corner look-ahead used for the decision becomes
  `clamp(ego.speed*5, 250, 650)` when `awareness` (attack pace) is set, and
  `clamp(ego.speed*3.5, 200, 450)` otherwise. The existing 120–180 m
  `cornerRange` stays for `linkedCornerExit` and for the near `setupCorner`
  case, which is what stages the exit before the car arrives.
- The straight runway test is kept **only** when no corner is inside that range.
  In that case it must also require a genuine straight-line advantage:
  `observation.clearAirPaceMps - following.leadSpeedMps >= 0.5` m/s, and it
  keeps its current `insufficient_pass_distance` name so old and new runs stay
  comparable.
- A long straight whose next corner is inside the range is therefore decided at
  that corner, which is where a pass on a straight actually ends.

### 3. Candidates and ranking

The candidate set is the existing one: the straight lane change from
`battlePath.build`, and `cornerPath(..., 'late_apex')` and
`cornerPath(..., 'inside_brake')`. `late_apex` is the "better exit" candidate
and `inside_brake` the "late braking" one; no new path shape is introduced. Each
candidate is filtered by the existing `battlePath.check` (road, traffic,
steering, grip) before it is scored, so an unsafe line is rejected by the same
code that rejects one today. Rank by `winSeconds`, then by exit speed, then by
road clearance.

### 4. Commitment, re-verification and abort

- On commit, `M.pass` is set exactly as today, with `path.kind` preserved so the
  merge, hold-lane, tracking-loss, keepout and flag logic all keep working.
- Every decision interval (`M.pathCheckIn`, 0.25 s) the committed path is
  re-checked by the existing `battlePath.check`, and the forecast is recomputed
  only when the check returns `road_clearance` or `traffic_clearance`, or when
  the rival's lateral offset has changed by more than 0.5 m (i.e. it covered).
- If the rival covers the committed side, the existing `threatenedOpening` /
  replan branch runs first with the same side, then with the other side. The
  forecast must be recomputed for the new side, because the comparison station's
  exit speed depends on which side of the corner the car takes.
- Abort rules are unchanged: keepout, tracking loss, overlap rules, flags,
  stopped-opponent escape, and the abort-lane hold.

### 5. Defence armed by gap and closing rate

Today `nativeRacecraft.update` sets `threat` from
`defenseThreat(ego,car) >= THREAT_SCORE`. That function returns 0 whenever
`closing <= 3` m/s, so a car matching the leader's pace can never arm it, which
is exactly the staged run's 1,127 `clear` samples with a car 0.8 m behind. The
floor is the cause, not the score.

Change arming to a gap and closing test, keeping the score as a secondary
trigger:

- `gapBehind` = bumper gap from `vehicleRelation` to the nearest car behind on
  the same road level.
- `closingRate` = `pursuerSpeed - egoSpeed`, low-pass filtered over 0.5 s.
- Arm when `gapBehind <= clamp(ego.speed*1.2, 25, 60)` **and**
  `closingRate >= 0.3` m/s for 0.5 s **and** `isDefensibleStraight(plan, ego, 40)`
  **and** the existing lane and road-margin checks pass.
- Do not arm when the defender's clear-air pace exceeds the pursuer's by more
  than 0.5 m/s: a car that is pulling away should drive its own line, not cover.
- The new test is evaluated in front of `defenseThreat`, which keeps its 3 m/s
  floor so the native path's behaviour does not change. `defenseThreat` remains
  a secondary trigger for genuine closing attacks.
- This arming drives the **battle layer's** cover (`M.cover` in
  `raceSoloBattle`), which is the one the standalone pilot follows.
  `nativeAi`'s `plan.gt3DefenseTarget` from `_gt3Racecraft.update` serves the
  native plan path; while the standalone pilot owns the car it must not also be
  armed, or two offsets fight. Gate the native cover off when the standalone
  battle is active.
- One move per straight, direction locked through braking (`defendHold`), hold
  the lane while the attacker is alongside (`hold_lane`), return after one
  second of continuous clearance. All existing.
- New census counters: `defend_arm_gap`, `defend_arm_closing`, `defend_arm_straight`,
  `defend_arm_pace`, `defend_armed`, `defend_held`, `defend_returned`.
- When the defender covers, the attacker's committed lane is invalidated by the
  lateral-offset change test in §4, so the two halves interact through one
  mechanism rather than two special cases.

### 6. Instrumentation is permanent

The census committed in `389eab0` stays in the shipping build. This design adds:
`corner_forecast_none` (no corner in range and no straight advantage),
`corner_forecast_win` (committed on a corner), `corner_forecast_loss` (corner
found, margin short), `corner_forecast_exit` (margin met, exit speed short), and
the defence counters above. Telemetry gets `departureForecast.cornerWinSeconds`
and `cornerStation`, and `racecraftMode` already carries the defence mode.

## Measurement and acceptance

Staged three-car runs, same fixture as the spike (`--grid-cars 3`, per-car
`gt3ValidationPaceLimitMps` caps 42/43/44, then 42/43/45 for a larger edge),
40 s and 120 s. The spread source is the validation cap, deliberately: a
physical per-car difference is approach A and out of scope, and the spike showed
a 2.1% cap spread is already enough to engage the machinery, so it is enough to
test whether completion now happens.

1. **Pass completion.** At least one order change with a completed merge in a
   40 s staged run at a 1 m/s advantage, and at least two in a 120 s run. This
   is the headline gate; today it is zero.
2. **Rejection profile.** `insufficient_pass_distance` is no longer the dominant
   counter for the fastest car; `corner_forecast_*` accounts for the rest.
   `no_exit_advantage` stays near zero for a faster car and stays high for a
   slower one.
3. **Close racing.** Overlap seconds and time within one second of another car
   both rise against the spike baseline (5.5 s overlap, 0 completed passes).
4. **Defence.** `defend_armed` fires at least once when an attacker closes from
   more than 25 m, the cover completes and returns, and the attacker's forecast
   is recomputed rather than ignored.
5. **Safety, unchanged.** Zero contact, zero added damage, zero off-track
   samples, minimum road margin at least the settled `MIN_ROAD_MARGIN` in the
   measured zone.
6. **Cost.** Per-car controller P95 under 15 ms; grid wall/sim ratio inside the
   existing budget.
7. **No solo regression.** A stable solo lap within 0.5 s of 419.6 s with the
   same planner revision, and the 82-check gate green.
8. **Spawn order.** Both car assignments, so the pass is not an artefact of who
   started where.

## Calls made during the builder check

- **Rival head start** subtracted from `referenceProgress`, as in §1. This was
  an error in the first draft and would have passed dives.
- **Rival pace model** stays the ego's own plan on the preferred line, capped by
  `following.leadSpeedMps`. It is a deliberate simplification: it understates a
  pass on a genuinely slower rival and overstates one on a faster rival, so the
  win margin is calibrated against it rather than trusted as physics. A rival
  whose lateral offset moves more than 0.5 m is treated as covering, which
  invalidates the forecast instead of being ignored.
- **One cover authority**: the battle layer's cover when the standalone pilot is
  active, native `gt3DefenseTarget` otherwise.
- **Player car is another rival, with no special case.** The gap and closing
  test and the corner forecast read every object, so a human-driven car arms
  defence and is passed by the same rules. There is no ownership-aware guard in
  the commit test and no separate sportsmanship path; if the human needs one it
  is a follow-up, decided on evidence from racing them.

## What is left to the builder

- Calibrating the 0.15 s margin, the 0.30 m/s exit advantage, the closing-rate
  threshold and its filter, and the arming gaps against the first runs.
- Deciding whether `inside_brake` needs the overlap-before-turn-in guard relaxed
  on which corner radii, based on the measured rejections in the new census.
- Measuring the added controller cost and, if needed, caching
  `compareAtStation` per station and candidate within a decision interval.
- Choosing which staged fixture proves the "following wins" case, so the change
  is not graded only on passes produced.
