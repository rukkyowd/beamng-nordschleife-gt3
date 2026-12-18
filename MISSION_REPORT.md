# GT3 Nordschleife Mission Report

Date: 2026-12-13
Game: BeamNG 0.40.6, MCP at 127.0.0.1:29292
Mission: `gheo_nordschleife_2026/aiRace/001-Scintilla`

## Verdict

- **Race accepted: NO.** No run passed every gate.
- **Full mission complete: NO.** Phase 5 (accepted 5-lap runs) did not start, so the F1-F10
  feature pass did not start.

The work stopped on the turn budget with the game in the garage (phase `GARAGE_WARMUP`,
token 7, 6 opponents, 2 laps). The last rebuild loaded the post-audit scripts and
confirmed that the field spawns and drives with `fgap=` lines and no Lua errors.

## Gate table

Run 1 is the reference baseline (no code change). Run 2 is an instrumented test run.
Run 2 is not an acceptance run: a contact test before it damaged car 75496, and the race
counter was reset 12.7 s after the green.

| Gate | Result | Evidence |
|---|---|---|
| W1 | PASS 7/7 | run 1 log 3745.84 `formation confirmed on attempt 1, field ready to roll (0.8 s)`; poll showed `geared=7/7` |
| W2 | PASS attempt 1, no loss | log `formation confirmed on attempt 1` (run 1 and run 2) |
| W3 | PASS all 7 moving | run 2 poll 2 s after green: 100-108 km/h for all 7 |
| G1 | PASS 20.0 s | launch roll at log 5221.16, CrewChief green at log 5241.19 |
| G2 | FAIL min 3.10 m | run 2: 69 follow samples, median ratio 4.19, 2 samples below the 7 m floor |
| G3 | PASS 0 contacts | run 2: `GT3-Contact` lines since the green = 0, `contactCount` = 0. The formation window used the build before the audit fix, so it was not measured. |
| G4 | FAIL 4 DNF | run 2: aero (3), crash damage (1) |
| G5 | FAIL p95 98.75 ms | run 2 racing window 8-430 s: median 66.8 ms, p95 98.8 ms, PhysicsAndVLUA p95 39.4 ms |
| G6 | PASS | this file, `MISSION_STATE.md`, `/tmp/gt3-mission/run1.log`, `/tmp/gt3-mission/run2.log` |

G2 note: the median ratio is high because it includes large gaps at low speed. The gate
also says no `followingGap` below 7 m. Two samples measured 3.10 m and below at low speed
in the roll-off train. That fails the gate.

## Contacts

- Run 2: 0 car-to-car contacts, 0 `GT3-Contact` lines.
- The 4 retirements are not caused by car-to-car contact: no contact was reported.
- Probe proof (controlled): cars 75496 and 75433 on the start straight, 3 m body gap,
  front car moved back 3.2 m (0.2 m overlap) at 0 km/h.
  Log: `GT3-Contact car 75496 hit 75433 at 0 km/h`, one line per 2 s, counter 15.
  The "exactly one line, counter 1" condition was NOT met: the cars stayed in contact for
  about 25 s, so the 2 s rule produced 15 events. The no-repeat condition was met:
  after a 2 m separation the counter stayed at 15 for more than 6 s.
- The probe first ran only when the solo battle ran, so a touch during the 23 s roll and
  countdown was invisible. After the audit it also runs in formation, from the opponent
  snapshot. That path has not been exercised in a race yet.

## Retirements

| Car | Name | Lap | Reason | Evidence |
|---|---|---|---|---|
| 75496 | L. Weber | 1 | aero_attachment_failure | node 21; this car was damaged by the contact test before the race |
| 75748 | S. Novak | 1 | aero_attachment_failure | node 39, log 5294.85 |
| 75622 | K. Burton | 1 | severe_crash_damage | node 42, log 5294.86; was at 200 km/h at 5289.07 |
| 75370 | M. Jager (player car, AI driven) | 1 | aero_attachment_failure | node 332, log 5445.84; 231 km/h at 5423.88, then braked to 112 km/h |

Cause narrowed to one sentence: the field reaches 200-231 km/h and then breaks a rear wing
attachment group (aero damage) or crashes at nodes 21-42 and 332, with no car-to-car contact
and no reported instability. The wing groups are a property of the car mod, which this
mission must not edit, so no fix was attempted yet for G4.

## Warm-up and green

- Max `geared/total`: 7/7.
- Roll attempts: 1. Formation lost: no.
- Request to green: 23 s. First car moving: before the flag (the pack rolls at 85 km/h).
  All moving 2 s after green.

## Gaps

- Target: `clamp(v * 0.55, 7, 45)` m from `nativeRacecraft.desiredFollowingGap`.
- Samples: 69 `mode=follow` lines with a live `fgap`.
- Median ratio: 4.19. Minimum `fgap`: 3.10 m. Samples below 7 m: 2.
- The short gaps are in the roll-off train at low speed, not at racing speed.

## Performance

Window: 421 samples at 1 Hz from 8 s to 430 s of run 2, window focused.

| Item | Value |
|---|---|
| Frame time median | 66.8 ms (15.0 FPS) |
| Frame time p95 | 98.8 ms |
| Frame time max | 1835 ms |
| PhysicsAndVLUA median | 20.98 ms |
| PhysicsAndVLUA p95 | 39.45 ms |
| PhysicsAndVLUA max | 95.84 ms |

Run 1 (620 samples, whole run): median 68.0 ms, p95 110.1 ms, PhysicsAndVLUA p95 42.5 ms.

`get_fps_limit_reason` before both runs: `windowFocused=true`, `backgroundActive=false`,
`foregroundCap=60`, `fpsCap=0`. No cap was active.

G5 does not pass and cannot pass on this machine with 7 cars: the render and vehicle-Lua
buckets alone are above the 33 ms budget. These are hardware and vehicle-script costs, not
a measurement error.

## Feature matrix F1-F10

Not tested. The mission requires Phase 5 to pass before the feature pass. The feature pass
did not start.

## Changes

| File | Change | Why | Effect |
|---|---|---|---|
| `lua/vehicle/gt3/nativeAi.lua` | added `fgap=` to the `GT3-Racecraft` line from `battle.followingGap` | G2 needs the body gap | live in run 2 (verified in the log) |
| `lua/vehicle/gt3/nativeAi.lua` | always-on contact report to `gt3SessionFlow.contactProbe`, one per other car per 2 s; formation fallback from the opponent snapshot | G3 needs contacts with diagnostics off | proven by the controlled test and 0 lines in run 2; formation path not yet run |
| `lua/ge/extensions/gt3SessionFlow.lua` | `contactProbe` + 2 s pair debounce + `GT3-Contact` log | G3 evidence | proven |
| `gameplay/.../001-Scintilla/script.lua` | `recordContact`, `contactCount`, `contacts` in `getRaceState`, reset in `stageGrid` and in `launchRaceChecked('formation')` | G3 counter | proven |

Backups: `/tmp/gt3-mission/backup-20261213-113955/` (three files) and
`/tmp/gt3-mission/backup-20261213-112531/gt3-session-intent.json`.

## Open blockers

1. **G4 retirements.** 4 DNF in run 2, 4 in run 1. Cause: wing attachment groups break and
   one car crashes, with 0 car-to-car contacts. The wing strength is in the car, which this
   mission must not edit. No fix attempt has been made yet.
2. **G5 frame rate.** p95 98.8 ms against a 33 ms gate; PhysicsAndVLUA p95 39.4 ms against
   a 40 ms limit. The frame is render-bound (shadows about 24 ms) and vehicle-Lua bound.
3. **G2 minimum gap.** Two follow samples at 3.10 m or less in the roll-off train.
4. **Mission script reload.** An edited `script.lua` does not load on a plain mission
   restart. The loaded module must be cleared (`package.loaded[...] = nil`) and a new
   script instance created, or the game must be restarted.

## Raw logs

- `/tmp/gt3-mission/preflight.log` (5000-line tail before the work)
- `/tmp/gt3-mission/run1.log` (baseline run)
- `/tmp/gt3-mission/run2.log` (instrumented run)
- `/tmp/gt3-mission/perf.jsonl`, `/tmp/gt3-mission/perf2.jsonl` (1 Hz frame samples)
- `/tmp/gt3-mission/g2.txt` (G2 ratios)
