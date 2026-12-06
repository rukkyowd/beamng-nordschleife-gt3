# Corner-to-corner pass forecast and gap-armed defence — implementation plan

Spec: [2026-12-06-corner-to-corner-pass-design.md](../../superpowers/specs/2026-12-06-corner-to-corner-pass-design.md)
Baseline census: commit `389eab0`. Spike run `20261206T180624Z_66274292`.

## Order of work

Each step ends with a runnable check and its own commit. Steps 1–2 are the
forecast, 3–4 the defence, 5 the tests, 6 the live validation. Do not run the
live grid before step 6's unit checks pass.

## Step 1 — The corner forecast, computed but not yet deciding

**Files** — `lua/common/gt3/raceSoloBattle.lua`

Add a local `cornerPassForecast(surface, reference, ego, ahead, corner, candidate, compare, context)`
that returns `{winSeconds, exitSpeedMps, rivalSeconds, prediction}`:

- `referenceProgress = compare(surface, reference.s, corner.comparisonDistance, ego.speed, condition, nil, following, driveAuthority, aeroScale, driver, gripReserve, paceProfile, attackSupport)` — the call already made at ~1151.
- `prediction = compare(..., candidate, ...)` with the same context.
- `rivalSeconds = referenceProgress.seconds - following.gapM/max(5, following.leadSpeedMps)`.
- `winSeconds = rivalSeconds - prediction.seconds`.

Reuse the existing `corner`, `compare`, `referenceProgress` and `corner.comparisonDistance`; do not build a second plan pipeline.

**Check** — `node tools/check_lua_syntax.js lua/common/gt3/raceSoloBattle.lua`, then `python tools/run_checks.py -q` (82 checks, 0 failed), plus a scratch lupa call against the real surface that prints `winSeconds` for one known corner at two gaps and confirms it moves by `Δgap/rivalSpeed`.

**Accept** — the forecast reproduces the head-start arithmetic to within 0.02 s of hand calculation, and nothing in the driving path uses it yet.

## Step 2 — Make it the decision, keep the straight fallback

**Files** — `lua/common/gt3/raceSoloBattle.lua`

- In `updatePassPath`, the low-closing branch stops computing `predictedGainM` as the gate. It computes the corner forecast over the extended range `clamp(ego.speed*5, 250, 650)` (awareness) or `clamp(ego.speed*3.5, 200, 450)`, ranking the straight lane change, `late_apex` and `inside_brake` by `winSeconds`, then exit speed, then clearance.
- Commit when `winSeconds >= 0.15` and `prediction.exitSpeedMps >= referenceProgress.exitSpeedMps + 0.30`; otherwise reject with `corner_forecast_loss` or `corner_forecast_exit`.
- When no corner is inside the range, keep `gainAtDistance` **and** require `clearAirPaceMps - following.leadSpeedMps >= 0.5`; keep the `insufficient_pass_distance` name.
- Set `M.departureForecast.cornerSeconds`, `.cornerWinSeconds`, `.cornerStation`, and the chosen `kind`, so telemetry carries the decision.
- New census keys: `corner_forecast_none`, `corner_forecast_win`, `corner_forecast_loss`, `corner_forecast_exit`, `corner_straight_fallback`.
- One new parameter `gt3CornerPassForecastEnabled`, default `true` in the production mission, settable `false` for A/B control runs.

**Check** — syntax, gate, then the synthetic battle fixture in `tools/test_race_solo_battle.py` extended with a corner that wins at 10 m and loses at 40 m.

**Accept** — the same geometry flips on gap as predicted, `corner_forecast_win` increments on a commit, and a disabled flag restores the old rejections exactly.

## Step 3 — Defence armed by gap and closing rate

**Files** — `lua/common/gt3/raceSoloBattle.lua`

In the battle layer only (leave `nativeRacecraft.defenseThreat` and its 3 m/s floor alone):

- Compute the nearest car behind on the same road level: `gapBehind`, `closingRate` filtered over 0.5 s.
- Arm when `gapBehind <= clamp(ego.speed*1.2, 25, 60)`, `closingRate >= 0.3` for 0.5 s, `isDefensibleStraight(plan, ego, 40)`, and the existing lane and margin checks pass.
- Suppress when the defender's clear-air pace beats the pursuer's by more than 0.5 m/s.
- Drive the existing `M.cover` path, direction locked through braking, hold while alongside, return after 1 s of clearance.
- Counters: `defend_arm_gap`, `defend_arm_closing`, `defend_arm_straight`, `defend_arm_pace`, `defend_armed`, `defend_held`, `defend_returned`.

**Check** — synthetic fixture: a pursuer 30 m back closing 0.5 m/s arms cover; one closing 0 m/s at the same gap does not; one pacing away does not.

**Accept** — arming fires where the old score could not, and an armed cover is one move that returns.

## Step 4 — One cover authority

**Files** — `lua/vehicle/gt3/nativeAi.lua` (~3130)

Gate `plan.gt3DefenseTarget = M._gt3Racecraft.update(...)` off while the standalone pilot owns the car, so the battle cover is the only lateral command. Record which authority was active in telemetry.

**Check** — syntax, gate; a two-car fixture with the standalone pilot shows one non-zero cover target per car, not two.

**Accept** — no run shows both `gt3DefenseTarget` and battle `cover` offset non-zero on the same car.

## Step 5 — Tests

**Files** — `tools/test_race_solo_battle.py`, `tools/test_gt3_racecraft_policy.py` (compatibility only), the gate's counter pattern

- Forecast wins on a late apex, loses on the same line at a larger gap, loses with the exit-speed shortfall.
- Head-start subtraction: two gaps, identical geometry, `winSeconds` differs by `Δgap/leadSpeed`.
- Straight fallback refuses below 0.5 m/s of clear-air advantage.
- Defence arming and suppression cases.
- Census keys exist and are emitted in the battle table.

**Accept** — new checks pass, existing 82 stay green, no assertion weakened.

## Step 6 — Live validation

**Commands** — `python tools/start_gt3_validation.py --grid-cars 3 --restart-active`, wait for the staged grid, then
`python tools/run_gt3_recovery_check.py --standalone-ai --battle-path --battle-corner --grid-cars 3 --seconds 40`
and again with `--seconds 120`, then a control with the forecast parameter disabled.

Gates, from the design:

1. At least one completed pass (order change plus merge) in 40 s at a 1 m/s edge; two in 120 s.
2. `corner_forecast_*` replaces `insufficient_pass_distance` as the dominant counter for the fastest car.
3. Overlap seconds and time within one second both rise against the spike (5.5 s, zero passes).
4. `defend_armed` fires at least once against an approaching car, and the attacker replans.
5. Zero contact, zero added damage, zero off-track, road margin at least `MIN_ROAD_MARGIN`.
6. Controller P95 under 15 ms; grid wall/sim inside the existing budget.
7. Both spawn assignments.
8. Stable solo lap within 0.5 s of 419.6 s with the planner revision unchanged.

**Accept** — all eight reported with numbers, pass or fail, in a new section of `docs/STATE.md` plus a short results note under `docs/agent-work/corner-pass/`.

## Rollback

The change is one parameter (`gt3CornerPassForecastEnabled`) plus counters; disabling it restores the exact old decision path. Defence arming is separable: if it destabilises runs, ship the forecast first and the arming second, since the forecast does not depend on it.

## Cheap alternative tested and rejected (2026-12-06)

Before building the forecast, `passPreviewDistance` in `raceSoloPlanner` was
extended to the next surveyed corner (cap 1500 m) so the existing gain test
could see the whole straight, and the staged grid was re-run:
`20261206T184138Z_635859`, caps 42/43/44 m/s, 50 s, 2.2–2.3 km.

The fastest car committed five passes, spent 5.2 s alongside, was ahead in 0 of
1,397 paired samples, and finished 14.2 m behind the middle car.
`insufficient_pass_distance` rose from 180 to 244. The leader reached `defend`
for a single sample, which is not evidence of a working cover.

**The cause first written here was wrong.** It said `gainAtDistance` credits the
rival with the ego's pace, so the edge decays into the head start. Re-examined
against the run's own 307 rejection samples:

- Median runway to the next corner at those stations was **135 m**, not the
  1500 m cap. The extension only applies on a genuinely long straight, and the
  rejections did not happen there.
- Every high-speed rejection sits at stations **20,171–20,637** (the run to the
  Tiergarten kink), where ego speed and lead speed are both **43.25 m/s** — an
  edge of **0.02 m/s**, with clear-air pace 76.23 m/s held back by the
  validation cap of 44.
- Recorded gain (1.65 m median) is *at or above* what a constant-speed leader
  would give (0.00 m median), so the rival-acceleration term is not what
  blocks it.

So the binding facts are a near-zero speed edge and a short runway where the
attempts occur, and no runway length fixes either. The fixture's own speed cap
is what compresses the edge: `pace = min(clearAirPace, paceLimit)` turns the
car's real 76 m/s pace into a 0.75 m/s advantage. That matters for step 6 — an
acceptance run should create the spread with driver profiles, or without the
pace cap, rather than by capping speed, which flattens the very quantity the
straight test measures.

C is still the right change: a corner line wins *time* by arriving at a station
earlier, which does not need a straight-line speed edge at all.

The extension is reverted; the planner stays on
`revision=2026-12-06-cornerpace-wouldsupport`.

## Risks

- **Forecast learns the wrong rival.** The rival is modelled on the ego's own line capped at its speed; a genuinely faster rival is under-modelled. Mitigation: the 0.15 s margin, and the covering test invalidates the forecast on a 0.5 m lateral change.
- **Dive passes.** The head-start subtraction and the exit-speed requirement exist to prevent this; if live runs show contact, raise both before touching clearance gates.
- **Cost.** Two to four `compareAtStation` calls per 0.25 s decision interval per car. Measure first; cache per station and candidate only if P95 exceeds 15 ms.
- **Defence makes racing slower.** Cover moves cost the leader time; the "pacing away" suppression limits it. If lap time rises without more passes, reduce the arming gap rather than the pass margin.
