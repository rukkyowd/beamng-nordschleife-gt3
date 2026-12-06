# GOAL PROMPT — GT3 AI pace: faster, later braking, lift before brake, whole-track use

Paste into a fresh agent session. Self-contained: do not rely on chat memory.

## Objective

Make the Scintilla GT3 racing AI materially faster and more aggressive: brake later, lift off
the throttle instead of braking where lifting is enough, use the full pavement and the surveyed
exit-kerb spans instead of one fixed centre-of-lane path, and stop capping clean-air pace for
traffic that is not in the way.

Success is **closing the achieved-vs-model gap**, not just moving an absolute number:

- **Required:** achieved lap within **3 % of the installed model's time** (~12 s over the
  current 404.76 s, i.e. ≤ ~417 s) with zero added engine damage and zero off-track.
- **Interim absolute gate:** **≤ 420.000 s** official solo lap on the current model.
- **Stretch:** 404.76 s or better. Treat as asymptotic, not as the pass/fail line (see
  "Why not 404.76" below).

## Locked decisions (do not re-litigate)

| Decision | Value |
|---|---|
| Risk limit | Zero added damage; momentary pavement-edge and surveyed exit-kerb contact allowed |
| Contact surfaces | Pavement edge + **surveyed exit-kerb spans only**; no other kerb geometry |
| Target metric | Achieved-vs-model gap ≤ 3 %; interim absolute ≤ 420 s |
| Lift/brake boundary | Lift for required decel under ~2.5 m/s², trail throttle, brake above |
| Entry overspeed | Start +2 %; step to **+4 %** only after a clean run |
| Precedence on contact/damage | **Drop the overspeed first, keep the corridor** |
| Track use | Full corridor width to body-margin limits, bounded by the forecast corridor |
| Awareness | Both, traffic weighted heavier |
| Rollout | `stable` stays the production default; `attack` is opt-in per start and has not survived Hatzenbach in a solo car (44 s DNF, `20261206T002431Z_2558466`), so it cannot ship yet |
| Field scope | Every active AI car, identical profile |
| Crest/transient model | Geometry and survey immutable; crest optimism compensated in the plan only |
| Grip/force model | **May be rebuilt** from existing survey samples (see WP-M) |
| Driven runs | As many as needed; report every run ID |
| Doc debt | `test_gt3_driver_mode.py` call-site census — already fixed, 9 sites classified |

## Measured baseline

- **Comparison reference: the 7:10.5 solo pace-calibration lap — 430.464 s**
  (`20261201T172127Z_4398711`, car 163548, sectors 151.250 / 146.421 / 132.794, zero added engine
  damage; repeat 430.560 s `20261203T031959Z_10117079`). Single car, standing start,
  `--single --standalone-solo --solo-pace-calibration`. Every MEASURE delta is scored against this
  lap.
- **441.313 s (650086) is stale and is no longer the reference.** It predates the solo pace
  calibration, as does the 440.650 s exit-power lap. They are 10.85 s and 10.19 s slower than the
  calibration lap, so quoting either as "best verified solo" understates what the project had
  already driven by about 11 s. Keep both as history only.
- Installed model: **404.76 s**. Gap from the calibration reference **25.70 s (5.97 %)**; the old
  8.3 % figure was the gap from 441.313 s, i.e. from a benchmark already beaten. Section losses on
  the old 441.313 trace: 10.25 s (0–7 km), 11.66 s (7–14 km), 11.10 s (14 km–finish).
- Applied brake **44–52 s per lap**. Throttle census on an earlier build: 49 % partial, 26 % flat.
- Battle layer over 59,951 frames: clear 44.9 %, follow 34.7 %, formation 16.8 %, hold-lane 3.1 %,
  **attack 0.5 %, defend 0.0 %**.

## Why 404.76 is a stretch, not the gate

- The largest verified single-change lap gain in `docs/STATE.md` is **3.20 s** (650053); typical
  wins are 1.0–1.7 s. The 25.70 s gap is ~8× the best single result this project has produced.
- 404.76 is a **steady-state force solve**. Live telemetry contradicts it in transients: at the
  650097 stop the model implied **19.19 m/s²** of load where the wheel-load snapshot implied
  **8.98 m/s²** (650098 had to cap transient compression to survive that passage). At crests the
  model is optimistic, so part of the gap is not recoverable by driving better.

## Where the pace is actually lost

The single live speed authority is `lua/common/gt3/raceSoloPlanner.lua`, called from
`lua/vehicle/gt3/nativeAi.lua:~5896`, actuated by `driveCar()`. There is no competitor:
`nativePaceEnvelope` computes `safetySpeed` at `nativeAi.lua:6638` but the next lines set
`M.gt3SafetyActive=false` — counterfactual only. **The bottleneck is not too many models; it is
seven conservative discounts applied in series inside one planner.**

1. `cornerPace()` returns `speedScale` with a **0.96** floor (`0.995` ceiling); `speedCeiling()`
   returns `low * speedScale`. 0.96 in speed ≈ 0.92 of the modelled force.
2. `rowAt()` builds `gripReserve = min(reserve,.90) + extraGrip`, with
   `extraGrip = (.07 + .07*highGripPace) * paceConfidence`; `paceConfidence` needs grip
   condition ≥ .93, clearance ≥ 0.50 m, `kN ≥ -0.001`, else it decays to **0.90**. The mission
   sets `gt3SoloGripReserve=1.04` (`script.lua:115`), reachable only when every gate already passes.
3. **`braking()` returns `min(16, …)` m/s²** — the backward speed profile can never plan more than
   16 m/s² (1.63 g) of deceleration at any speed. This is the single largest cause of early braking.
4. `entryBlend = .55 * min(qualifyingPace, …)` — 45 % of the strongest available entry deceleration
   is discarded by design.
5. `availableDrive = min(localAccel*.90, drive)`; brake request normalised by `localAccel*.82`.
6. `if M.brake > .015 then throttle = 0 end`, slew up 14/s, release 9–13/s. No lift ladder:
   `longitudinalDecision()` goes drive → brake. `throttleThroughBend()` is the only lift path and
   is gated on `reserve > .97`, no battle, no path, speed ≥ 18, `projectedMargin ≥ .15`.
7. Clear air tracks `reference.preferred` with `lineOffset = battle.offsetM or 0` → **offset 0**.
   Corridor width, `row.low`/`row.high` and the exit-kerb spans are used only to *reduce* speed,
   never to drive a faster line.

Also in chain: `gt3CrestLoadReserve = 0.70` (`script.lua:517`), `gt3KinkZones` caps, per-car
`paceBias = ((id % 5) - 2) * .0075`.

Known inconsistency to settle: `nativeSurface650.gripCondition()` clamps reserve to
`max(.85, min(1, reserve))`, but the solo planner passes up to 1.04 into `forceBudget()`
(`nativeSurface650.lua:764`). Pick one meaning and apply it everywhere.

**Root cause of the conservative model:** `frictionBins` are compiled from
**`rawFrictionEstimateP10`** (`tools/compile_gt3_surface_runtime.py:98`) with
`downforceCoefficient = conservativeCoefficient`. The model is a 10th-percentile grip bound, then
multiplied by a 0.90–1.04 reserve, then by a 0.96 speed scale. The code already documents the
result: 1.53–1.64 G measured vs ~1.27 G budgeted at Kallenhard (`nativeSurface650.lua:759-763`).

## Work packages (dependency order; measure after each)

Two measurement checkpoints fix the order. **MEASURE 1** runs after WP2, while the model and the
430.464 s / 404.76 s baseline are still untouched, so the brake and lift deltas are directly
comparable. **MEASURE 2** runs after WP4. **WP-M must not start before MEASURE 1's numbers exist**,
and in practice runs after WP4 so that every driving change is measured against the original
baseline rather than against a model that moved under it.

**WP0 — Freeze the baseline.** One full-field run: every active AI car, production defaults, no
`--single` (a one-car run cannot measure traffic awareness or field racing). Extract per-station
lap delta vs the 430.464 s calibration trace, brake census (`tools/brake_census.py`: applications, applied time,
onset distance to the binding corner, peak pressure, sub-0.30 s dabs), full-throttle and coast
share, minimum corner speeds, `targetCeiling` vs achieved. Every later claim is measured against
this.

Harness facts learned the hard way:

- `tools/run_gt3_recovery_check.py` gates on the legacy start-screen `uiLayout.buttons`, which
  this build never creates — the mission now sits in `GARAGE_WARMUP`. The runner therefore raises
  "No staged production grid" and never starts. Start through the flow instead:
  `script:startFullTelemetry()` then `script.sessionFlow:requestStart()`, and poll
  `script.timing[id].lastLap` for the official lap.
- Baseline attempt `20261204T174313Z_3709767` (3 cars, 110.4 s, **no lap**): 95870 brake 28.0 s in
  33 applications (16 under 0.30 s), full throttle 14 %, coast 20.1 s; 95937 23.9 s / 32 / 14 /
  33 % / 2.4 s; 96000 25.8 s / 31 / 12 / 40 % / 3.2 s. Two cars passed 25° of body slip at nodes 70
  and 83 (82–93 km/h), the player-slot car was destroyed (engine damage 2.685 → 18622.7) with zero
  recorded car-to-car contact, and the mission returned to the garage at 110.5 s.
- Two 3-car runs **with** the 25 Hz recorder died by ~110 s (engine damage from 0 → 18622 and
  → 29653); the same 3-car field **without** the recorder completed lap 1. The recorder
  (3 cars × 25 Hz of full planner state, ~1 MB/s) is part of what destabilises a field run, and the
  project's harness only ever records one or two cars. Record at most two cars.
- The sim runs at **0.42–0.66× real time** in this session regardless of the recorder, so a lap
  costs 11–17 minutes of wall clock. Budget for that; do not read a slow clock as a hang.
- **Field lap 1 (recorder off, 3 cars):** 111923 **424.200 s** (sectors 145.55 / 147.20 / 131.45)
  and 111856 **424.650 s** (149.05 / 144.55 / 131.05). The third car (111986) retired with
  `recovery_no_progress` at 1.48 km — it never joined the race after the rolling start, which is
  its own defect to fix.
- 424.2 s is a **flying** lap off the rolling start, so it is not directly comparable to the
  430.464 s standing-start calibration lap; the flying start is worth several seconds, and the
  recorder was off, so that lap being 6.26 s quicker is start procedure and measurement condition,
  not a driver gain.
- Two planner fixes landed before that run (`raceSoloPlanner.revision = '2026-12-04-lastresort'`):
  the `outside_tracking_envelope` fallback now holds opposite lock instead of zeroing the wheel
  (it was turning 30° slides into 86° spins), and a rotating car keeps 65 % brake authority instead
  of 38 % while pressure may not build faster than 4/s. Both are pinned in
  `tools/test_race_solo_planner.py`.
- **WP0 is frozen.** `reports/wp0_baseline/20261204T192532Z_245718/` and
  `docs/agent-work/ai-pace/WP0_BASELINE.md` hold the reference: car 38084 completed lap 1 in
  **432.950 s** (sectors 156.950 / 144.600 / 131.400) with **94.32 s of brake in 137
  applications** (median 0.36 s, 59 dabs under 0.30 s, 38 under 0.15 s), 44.8 % full throttle,
  16.56 s of coast, onset median 55.2 m. 88.2 s of that brake is `trajectory_brake`; the recovery
  guard now costs 2.4 s where it cost 24.6 s before the fix.
- WP2 and WP4 compare against **432.950 s**, and must record the same way (`gt3FullHzLimit = 1`,
  three-car field, rolling start). The 424.200 / 424.650 s laps were recorded with the recorder off
  and are not the comparison point. The 430.464 s calibration lap is a standing start in one car,
  so the 2.486 s this baseline loses to it despite a flying start is field and recorder cost, not a
  driver loss.

**WP1 — Un-stack the brake plan.** Replace the flat `min(16, …)` clamp with the per-speed force
envelope from `forceBudget()`; raise the `braking()` reserve from `.86` toward `.94` gated on
`surfaceLoad`, `edgeDeficit`, `slip` (never unconditional); raise `entryBlend` from `.55` toward
`.85` on fully joined verified nodes only (keep conservative values on junctions, crests, tactical
paths, changing grip). No pedal-actuation change in this package.

**WP2 — Lift ladder.** Explicit zone between drive and brake: cut throttle and let the envelope
close while required decel is under ~2.5 m/s² or the overshoot is under ~2 m/s; start brake only
when coasting can no longer meet the ceiling. Extend `coastToleranceMps` from `.15–.45` to that
band, replace the fixed 14 m preview clamp with the distance the current decel actually needs,
trail rather than cut throttle on partial demand, and release residual pressure faster when the
preview clears. Emergency and collision paths untouched.

**WP3 — Later brake points.** Entry up to **+2 %** over the modelled ceiling (step to +4 % only
after a clean run) where `not junction`, `pavedClearance ≥ .35 m`, curvature agreement across the
three sampled rows, `edgeDeficit ≥ 0`, no active slide. The `outside_tracking_envelope` guard must
catch excursions; never remove it.

**WP4 — Whole-track line.** Clear-air lateral freedom inside the corridor: choose the offset that
maximises exit speed through the next corner within `[roadLow + bodyMargin, roadHigh - bodyMargin]`
using the existing `battlePath` offset machinery without a traffic opponent. Use surveyed exit-kerb
spans where present. Commanded target stays inside the forecast corridor by ≥ 0.15 m so contact is
an exception, not a plan. Never use unpaved or unsurveyed kerb geometry. Report commanded vs
achieved offset.

**WP5 — Awareness.** Require a real closing/overlap condition before `followingLimit` or the
battle cap binds; extend traffic preview distance; make pass initiation consider the exit of the
next corner, not just the current gap. Improve track-side preview (crest/edge/brake-zone) second.

**WP-M — Grip/force model rebuild (last implementation package, on purpose).**
Do not start this before MEASURE 1 (WP1 + WP2 numbers on the unchanged model), because a rebuilt
grip model moves the target time and ends the baseline's comparability.
Rebuild `frictionBins` from the existing survey samples with a **station-conditional** percentile
instead of a global P10: keep P10 where the station is a crest, a junction, a tactical path or
poorly joined; allow P25–P50 where the station is fully joined, `|kN|` small, clearance large and
the load is steady. Add the transient-load correction the 650098 finding supports (geometric
predicted load vs wheel-load measured). Compile through `tools/compile_gt3_surface_runtime.py` so
the hash/verification path, vehicle-config check and landmarks still gate the load. **Survey
geometry, corridor, preferred line and station list stay immutable.** Re-take the baseline lap
afterwards; from then on the metric is the achieved-vs-model gap, because the absolute model time
moves.

**WP6 — Verify.** `python tools/run_checks.py -q` green, then driven runs
(`python tools/run_gt3_recovery_check.py --single --standalone-solo --laps 1`). Report run IDs and
numbers.

## Acceptance criteria

| Metric | Baseline | Required |
|---|---|---|
| Achieved-vs-model gap | 5.97 % (430.464 vs 404.76 s) | ≤ 3 % |
| Official solo lap (current model) | 430.464 s (7:10.464) | ≤ 420.000 s |
| Applied brake per lap | 44–52 s | ≤ 38 s |
| Full-throttle share | 26 % (historical) | ≥ 40 % |
| Added engine damage | 0 | 0 (hard) |
| Off-track / suspension damage | 0 | 0 (hard) |
| Offline checks | 78 | all green |

## Guardrails

- Keep `outside_tracking_envelope`, the slip guard, the retirement hold and every collision path.
- Do not change vehicle physics, JBeam, the tyre model, the surveyed geometry, the corridor, the
  preferred line or the station set. Pedals, plan shape and the grip percentile only.
- Reversible from one parameter profile: `stable` reproduces today's exact behaviour, `attack` is
  the new behaviour.
- Precedence when features conflict with the damage gate: **overspeed first, then corridor**.
- Tests are the contract: never skip a check, weaken an assertion or suppress an error to go green.
  A check that fails for an unrelated reason gets reported, not edited.
- Report measured numbers, not intentions. "Later braking" requires brake-census data from a driven
  run; offline replays describe plan targets, not driven behaviour.
