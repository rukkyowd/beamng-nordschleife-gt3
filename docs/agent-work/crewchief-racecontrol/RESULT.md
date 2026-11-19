# Crew Chief & Race Control Overhaul — Final Result

Status: completed (2026-11-17)
Owner: orchestrator
Reference Plan: `docs/agent-work/crewchief-racecontrol/PLAN.md`
Baseline Backup: `docs/agent-work/crewchief-racecontrol/backup_20261116_234515/`

---

## Executive Summary

The entire GT3 Crew Chief and Race Control system was overhauled to eliminate robotic canned phrases, priority conflicts, missed tactical calls during cornering, runaway ducking volumes, inappropriate driver chatter during autonomous AI pace testing, missing yellow flags, and pilot telemetry polling saturation.

All 4 workstreams (A, B, C, D) and integration contracts are complete and verified with 100% test pass rate across all suites.

---

## Workstream Breakdown

### Workstream A: Lua Radio Engine (`lua/ge/extensions/gt3CrewChief.lua`)
- **4-Argument Signature**: `M.play(idsCsv, gapMs, priority, bypassGate)`. Legacy boolean 3rd argument translates automatically to `priority=100, bypassGate=true`.
- **Priority Queue & Preemption**: Queue ordered descending by priority (0..100), then arrival order. Preemption triggers when incoming `priority >= 100` (safety) or `priority >= playing.priority + 15`. Lower priority queued items are dropped on preemption.
- **High-G Gating Overhaul**: Raised lateral threshold to `1.45 G` and longitudinal threshold to `-1.15 G` (braking). Releases when G falls below `0.95 / -0.45` for 300 ms. Only gates calls with `priority < 80`. Up to 4 deferred calls are queued and release when the gate opens or after a 2.5 s timeout (no silent drops).
- **Safe Audio Ducking**: Queries original channel volume before ducking; only restores channels whose volume was successfully read (never blindly forces 1.0).
- **Exact Clip Normalization**: `normalizeClips` replaces `fuseClips`. Preserves exact gap decimals, lap numbers, lap times, fuel percentages, and position numbers without falling back to generic canned phrases.
- **Driving Mode Support**: Exposes `setDrivingMode('auto'|'driver'|'broadcast')` and `getDrivingMode()`. In broadcast mode, suppresses autonomous driver coaching (spotter, hazard/landmark radar, delta coaching, setup acknowledgements, spin/recovery chatter).

### Workstream B: UI Radio (`ui/modules/apps/GT3CrewChief/`)
- **Driving Mode & Auto Detection**: `buildContext` derives `broadcast: true` when `session.aiMode`, `player.aiControlled`, standings row `aiControlled`, or vehicle row `aiControlled` is true.
- **HUD Mode Control**: Interactive `MODE` chip in `app.html` cycles `AUTO -> DRIVER -> PACE`. Selection is persisted in `localStorage['gt3.crewchief.mode']` and forwarded to Lua engine.
- **Status Display**: Shows `PACE` in the radio status indicator while in broadcast mode.
- **Director Filtering**: Tags driver-only coaching calls with `mode: 'driver'`. In broadcast mode, `scan` skips driver-only calls, and `prune` clears any existing queued driver-only calls upon mode switch.
- **Intercom Player Contract**: `IntercomPlayer.play` forwards numeric priority and `bypassGate` when provided, preserving the 2-argument shape for legacy/console calls.
- **Mute Refinement**: UI mute toggle sets 60 s mute; keybind retains 20 s quick mute.

### Workstream C: Race Control Payload & Yellow Flags (`lua/ge/extensions/gt3RaceControl.lua`)
- **Payload Additions**:
  - `session.finishTime`, `session.finished`, `session.green`, `session.aiMode`.
  - `player.aiControlled`, `player.finished`, `player.totalTime`.
  - `standings[].aiControlled`, `standings[].finished`, `standings[].totalTime`.
  - `events[].key` (stable deduplication id), `events[].lap`.
- **Stopped-Car Local Yellow State Machine**:
  - Detection: Active racing, `raceTime > 15 s`, not finished, car `speed < 8 km/h` for 3 s continuous.
  - Active flag: `flags.session = 'yellow'`, `flags.local = true`, `flags.sector = clamp(floor(lapFrac * 3) + 1, 1, 3)`, `flags.text = '#<no> <name> STOPPED · SECTOR <n>'`.
  - Keyed event: `pushEvent(events, 'yellow:<carId>:<stopEpisode>', 'yellow', playerLap)`.
  - Clear condition: All watched cars exceed 15 km/h for 5 s (or leave track); emits `green:yellow:<stopEpisode>`.
  - Finish priority: Chequered flag always takes precedence (`flags.session = 'cheq'`).
- **Pilot Polling Throttling**: Requests telemetry only for focused car + 2 immediate neighbours (max 3 cars/s) instead of the entire AI grid. Polling skips finished/inactive sessions and wraps `queueLuaCommand` in `pcall`.
- **Deduplication**: Consolidated state into a single `bridgePrev` table.

### Workstream D: Race-Control HUD (`ui/modules/apps/GT3Ticker/`, `GT3RaceEvents/`, `GT3RaceControl/`)
- **Ticker Flag Preemption**: Flag changes immediately preempt active 7 s message holds. Idle line dynamically reflects active flag status (`YELLOW / RED / GREEN / SESSION COMPLETE`).
- **Event Deduplication**: Deduplicates event stream by `events[].key`.
- **Race Events Finish Card**: Prefers `session.finishTime`, falling back to `player.totalTime` and `sessionTime`. Renders once per race session and resets cleanly on race restart.
- **Blue Flag Protection**: Blue flag wipe does not trigger for the race leader.
- **Combined GT3RaceControl App**: 9 s auto-clear for ticker messages to active flag/status, updated finish fields, and payload isolation.

---

## Verification & Test Results

All test suites pass cleanly:

| Test Suite | Command | Results |
| --- | --- | --- |
| Crew Chief Director & Assets | `node tools/test_gt3_crewchief.js` | 38 passed, 0 failed |
| Crew Chief Intercom Contract | `node tools/test_gt3_crewchief_intercom.js` | 11 passed, 0 failed |
| Crew Chief Directive Lifecycle | `node tools/test_gt3_crewchief_directive.js` | 10 passed, 0 failed |
| Crew Chief Lua Engine Contract | `node tools/test_gt3_crewchief_lua.js` | 12 passed, 0 failed |
| Race Control Lua Engine & Yellows | `node tools/test_gt3_racecontrol_lua.js` | 12 passed, 0 failed |
| GT3 HUD Suite (Split Apps) | `node tools/test_gt3_hud.js` | PASS |
| GT3 Combined Race UI | `node tools/test_gt3_race_ui.js` | PASS |
| Lua Syntax Check | `node tools/check_lua_syntax.js lua/ge/extensions/gt3CrewChief.lua lua/ge/extensions/gt3RaceControl.lua` | ok (both files) |
| UI JavaScript Syntax Check | `node --check ui/modules/apps/GT3CrewChief/app.js ui/modules/apps/GT3RaceControl/app.js ui/modules/apps/GT3Ticker/app.js ui/modules/apps/GT3RaceEvents/app.js` | ok (all files) |

---

## Documentation Updates

- `docs/CREWCHIEF.md`: Updated with priority ladder, 4-arg `M.play` API, driving modes (`AUTO / DRIVER / PACE`), preemption rules, high-G gate thresholds, exact clip normalization, and test suite references.
- `docs/STATE.md`: Added Crew Chief & Race Control overhaul section documenting engine changes, flag state machine, pilot polling cap, and HUD updates.
- `docs/UI.md`: Documented payload additions (v4.1), local yellow hysteresis, flag preemption, finish card timing, and pilot polling limits.
