# WP0 baseline — FROZEN

This is the comparison point for the WP2 lift ladder and WP4. Do not retune against a
different run: the numbers below are only comparable to runs recorded the same way. The absolute
pace reference is the 430.464 s calibration lap in the next section, not the 441.313 s lap the
package originally quoted.

## Identity

| | |
|---|---|
| run | `20261204T192532Z_245718` |
| capture | `gt3_fulltelemetry_20261204T192532Z_245718_veh_<id>.jsonl` |
| report | `reports/wp0_baseline/20261204T192532Z_245718/` (`summary.json`, `census_<car>.json`) |
| planner revision | `2026-12-04-lastresort` (the approved `outside_tracking_envelope` / brake-authority revision, nothing newer) |
| mission | `gheo_nordschleife_2026/aiRace/001-Scintilla`, production defaults, no validation overrides |
| start | rolling formation start from the surveyed grid, released by `gt3SessionFlow:greenFlag()` |
| field | 3 cars |

## Comparison reference (not this lap)

Every pace delta is scored against the **7:10.5 solo pace-calibration lap**:

| | |
|---|---|
| lap | **430.464 s** (7:10.464) |
| run | `20261201T172127Z_4398711`, car 163548 |
| sectors | 151.250 / 146.421 / 132.794 |
| config | `--single --standalone-solo --solo-pace-calibration`, standing start, single car |
| damage | zero added engine damage |
| repeat | 430.560 s `20261203T031959Z_10117079` (151.200 / 146.650 / 132.710) |

The recorder state is not recorded for these laps (the archives hold `status.json` only), so a
field-lap delta against them includes both the start procedure and the recorder. **441.313 s**
(650086) and **440.650 s** (exit-power) predate the solo pace calibration and are 10.85 s and
10.19 s slower: history, not the reference.

## The lap

Car **38084** (player slot) completed lap 1 in **432.950 s**, sectors
**156.950 / 144.600 / 131.400**.

The other two cars did not complete a lap: 38204 retired at ~430 s and 38267 at ~140 s.
Neither has a whole-lap census, and 38267's brake time is dominated by the parked hold
(1 % full throttle for the whole capture), so neither is quoted as a baseline.

## Whole-lap brake census (car 38084, 25 Hz, 447.9 s window containing the timed lap)

| measure | value |
|---|---|
| brake applied | 94.32 s (21.1 % of the window) |
| applications | 137 |
| median application | 0.36 s |
| longest application | 3.44 s |
| dabs under 0.30 s | 59 |
| dabs under 0.15 s | 38 |
| full throttle | 44.8 % |
| partial throttle | 136.7 s |
| coast | 16.56 s |
| power | 337.0 s |
| brake onset to corner (median) | 55.2 m |
| peak speed | 285 km/h |

Where the brake came from:

| reason | seconds |
|---|---|
| `trajectory_brake/added` | 88.2 |
| `outside_tracking_envelope/added` | 2.4 |
| `trajectory_coast/added` | 1.6 |
| `unknown/added` | 0.88 |
| `trajectory_drive/added` | 0.64 |
| `battle_collision_brake/added` | 0.52 |
| `formation_pace/added` | 0.08 |

Two things this already settles. The brake is the planner's own trajectory plan, not a
recovery guard: `outside_tracking_envelope` now costs 2.4 s where the pre-fix runs spent
24.6 s there and spun off the road. And 59 of 137 applications are under 0.30 s, which is
the "stabbing instead of lifting" signature the lift ladder in WP2 targets.

## How this lines up with the other numbers

| run | lap | start | field | recorder | vs 430.464 |
|---|---|---|---|---|---|
| calibration reference `…4398711` | 430.464 | standing | 1 | not recorded | — |
| this baseline `…245718` | **432.950** | rolling | 3 | 2 × 25 Hz + 1 × 5 Hz | **+2.486** |
| `flying laps` | 424.200 / 424.650 | rolling | 3 | off | −6.264 / −6.214 |
| old benchmark `…50555163` | 441.313 | standing | 1 | off | +10.849 |

**Against the 430.464 s calibration lap (2.486 s slower).** This lap is a flying start with a
2 × 25 Hz + 1 × 5 Hz recorder and two opponents; the reference is a standing start in a single
car. A flying lap should be *quicker* over 20.8 km, so the field and recorder path costs at least
2.486 s here, and more once the launch the reference pays is counted. That is a measurement
condition, not a driver loss — and it is why this baseline must not be quoted as "faster than the
benchmark": the old 441.313 s comparison (8.36 s faster) was scored against a lap the project had
already beaten by 11 s.

**Against 424.200 / 424.650 s (8.75 s and 8.30 s slower).** Same start type, same field size,
identical planner revision — so this is not a driver change and must not be read as one. The
material difference is the recorder: those runs had telemetry off, this one serialised two cars
at 25 Hz plus a third at 5 Hz and ran the sim at 0.45× real time, which lengthens frame time and
coarsens the control cadence. Treat the 8.4–8.8 s as measurement condition plus run-to-run
variation. Those two laps are also 6.264 s and 6.214 s quicker than the 430.464 s standing-start
reference, which the flying start and the recorder being off account for.

**Consequence for WP2 and WP4:** measure with the same recorder configuration as this run
(`script.gt3FullHzLimit = 1`, three-car field, rolling start). A lift-ladder run recorded with
the recorder off is not comparable to 432.950 s.

## Dec 5 field laps re-scored against the reference

All five are rolling-start laps, so a few seconds of every negative delta is the launch the
standing-start reference pays and these do not. Damage and off-track are from each run's timed
window.

| Run | Config | Lap | vs 430.464 | Sectors | Added damage / off-track |
|---|---|---:|---:|---|---|
| `20261205T065554Z_41667300` (MEASURE 1) | 3 cars, attack, 2 × 25 Hz + 1 × 5 Hz | **421.050** | **−9.414** | 145.750 / 144.450 / 130.850 | 0 / 0 |
| `20261205T172241Z_606828` (WP5) | 3 cars, attack + traffic awareness | 424.200 | −6.264 | 146.200 / 145.200 / 132.800 | 0 / 0 |
| `20261205T063715Z_40547875` (best solo) | 1 car, attack | 421.130 | −9.334 | 145.535 / 144.718 / 130.877 | 0 / 0 |
| `20261205T080512Z_45824949` (MEASURE 2) | 3 cars, attack + WP4 | 465.350 | +34.886 | 189.800 / 144.500 / 131.050 | 0 / 0 |
| `20261204T192532Z_245718` (WP0) | 3 cars, last resort | 432.950 | +2.486 | 156.950 / 144.600 / 131.400 | frozen |

Sector deltas against the reference's 151.250 / 146.421 / 132.794: MEASURE 1 −5.500 / −1.971 /
−1.944, WP5 −5.050 / −1.221 / +0.006, MEASURE 2 +38.550 / −1.921 / −1.744.

Reading: the survivable Dec 5 field laps are **6–9.4 s quicker than the standing-start calibration
lap even after paying for a field and two 25 Hz recorders**, and every sector of MEASURE 1 and WP5
is quicker except WP5's third sector, which matches the reference to +0.006 s. MEASURE 2's 34.9 s
is entirely its first sector (Hatzenbach, 39.20 s under 5 km/h behind a stopped car), and its other
two sectors match MEASURE 1 to 0.05 s and 0.20 s. The gaps to the 420.000 s gate and the 416.903 s
model gate are unchanged by this re-scoring; only their reference moved.

## Freeze

- WP0's baseline is **432.950 s** (sectors 156.950 / 144.600 / 131.400) with the census above,
  frozen as the comparison point for the **WP2 lift ladder** and **WP4**.
- Absolute pace is scored against the **430.464 s** calibration lap. The two numbers answer
  different questions — recorder-matched field progress versus absolute pace — and must not be
  swapped for one another.
- The **grip-model rebuild stays last**, behind **MEASURE 1** (after WP2) and **MEASURE 2**
  (after WP4), so the baseline above and the 430.464 s / 404.76 s model stay comparable.
- No planner or tyre change landed in this pass beyond the already-approved
  `outside_tracking_envelope` / brake-authority revision.

## Single-AI pace attempt (supersedes the frozen number above as "pace")

The single-AI pace reference since Dec 1 is the **430.464 s** calibration lap above. The reference
is meant to be one AI running alone. Two attempts at that, both
`20261204T194901Z_1654706` and `20261204T200254Z_2487195`, failed to complete a lap:

| run | revision | reached | spin | ended |
|---|---|---|---|---|
| `194901Z_1654706` | `lastresort` | Karussell entry, 167 km/h | 65° at node 685 | wedged at node 702, damage 2.7 → 4981 |
| `200254Z_2487195` | `karussell` | Karussell interior | 87.7° | stopped at node 703 (Hohe Acht), damage 2.7 → 4699 |

Three findings:

1. The Caracciola-Karussell is the blocker, not the general pace. A car that completed the
   lap in the field run took the same section at 130–180 km/h with 9° of slip; both solo runs
   spun there. The banked section is where the planner's geometry stops matching the surface.
2. `2026-12-04-karussell` moved the failure later but did not remove it, so the entry speed into
   the banked section is still wrong.
3. Deactivating the two opponents mid-race is not a clean solo: in `200254Z_2487195` the car
   needed 300 s to reach node 215 where the field run reached it at 144 s. A solo reference has
   to come from a real one-car session, not a field with two cars switched off.

### The Karussell spin itself: cause found and fixed in the planner

`20261204T200254Z_2487195` shows the mechanism frame by frame. The car entered the banking at
163 km/h, the rear stepped out to 12°, then 18° — and `standaloneSoloPlanner.steeringLimit` was
0.09-0.10 rad, because a sliding car was only granted `min(.035,|slip|*.20)` of extra countersteer.
The planner had already computed the correct countersteer angle and then clamped it to about five
degrees, so the car could not catch its own slide; it rotated to 85° and the last-resort branch
added full lock far too late.

Fixed in `raceSoloPlanner` revision `2026-12-04-countersteer`: countersteer authority follows the
slide up to lock (`M.countersteerLock=.34`, `M.countersteerGain=1.6`), which is a steering
allowance only — no speed ceiling anywhere. `tools/test_race_solo_planner.py` now asserts that an
11° slide gets at least 0.2 rad of allowance and that the wheel actually counters it.

### Why there is still no lap number

Every configuration that would put one car alone on the track fails earlier than the Karussell:

| configuration | outcome |
|---|---|
| 3-car field, opponents untouched | player collides with a teammate (`battle_collision_brake` → `wheel_failure`, damage 13 045) before 70 s in both attempts |
| opponents `setActive(0)` at green | session resets to GARAGE_WARMUP ~40 s in |
| opponents retired with `retireAi` | retired car stands on the racing line; player hits it (damage 3 → 11 282) |
| retire + deactivate | player held by `battle_stop_hold` at a standstill |
| roster trimmed to one car in the garage | `requestStart` accepted, then `STAGING_ROLLING` forever with `halted=true, stable=false` |
| `gt3ValidationGridSize=1` | `openGarage` returns before creating `sessionFlow`, so there is no garage at all |
| `missionTypeData.racerCount=0` | ignored; the mission still spawns three cars |

So **432.950 s remains the only verified lap**, it predates the countersteer fix, and the
single-AI pace is still unmeasured. Getting it needs a supported one-car session in
`gt3SessionFlow`, not another attempt to bolt one onto a three-car grid.

## Open defects exposed by this run

- Two of three cars retired (38204 at ~430 s, 38267 at ~140 s). Attrition like that will
  contaminate every later comparison, so it needs to be fixed before the lift ladder's
  results are trusted, not after.
- Brake onset minimum is 0.4 m: at least one application starts when the car is already at the
  corner. That is early-braking-of-a-different-kind and will show up in WP1.
- The banked Karussell spins the car in every solo attempt. The geometry model treats it like a
  flat corner, so entry speed and steering there are wrong regardless of the recovery guard.
