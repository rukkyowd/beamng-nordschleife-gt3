# Pace and recovery pass

Request: improve pace and fix observed failures. Implemented directly, no workers. Prior nativeAi.lua preserved in baseline/.

Changes:
- Added nativeRaceHealth: persistent mechanically broken engines retire after2s; no-progress recovery attempts retire after30s below2m/s without3m displacement. Intentional stops and forward progress reset the timer. No teleport/repair. A retirement holds brake/parking brake rather than continuing to rev/reverse.
- Throttle capped at35% only for low-speed target-behind recovery maneuvers, not forward racing or high-speed corrections.
- Suppressed the Peregrinus stylistic lateral-offset accumulation hook for opted-in GT3 racers. Native line optimization, traffic displacement and road bounds remain. The hook adds its current offset to each node on every integration; whether it was nonzero during the recorded failure is unverified, so suppression is not claimed as its proven cause/fix.
- Retirement reason and recovery timer exposed to full telemetry. Reset clears latches.

Geometry audit of first lap20261108T225334Z_229369:
Compared planned-point curvature versus corresponding road-center triplets at diagnosed limiting points during braking. Fuchsroehre median ratio1.026 (77 samples), maximum1.334; Kesselchen median1.080 (119), max1.636; Kallenhard median1.020 (129), max1.841 near slide. This rules out claiming that every low target is an isolated false geometry spike. Road-center geometry is not a surveyed optimal racing line. Native path indices differ from mission checkpoint IDs. Raw evidence reports/pace_recovery/line_geometry_audit.json.

Validation: health-policy tests (broken engine, trapped car, intentional stop, healthy progress and reverse throttle); real native source LuaJIT/solver, grip planner, full telemetry sampler, native governor. MCP live query refused connection (WinError10061), so no live settings were changed and no new lap validation was possible. Budget/corner speeds were not blindly increased.

Not complete: proven faster stable line at Kallenhard; high-fidelity curb/barrier corridor; diagnosis of grip-estimate drops; full clean-lap pace calibration. Existing shadow-only checkpoint cap and bounded grip planner retained. Do not describe this pass as fixing all racing problems or demonstrating a lap-time gain. Next live work needs a clean restart and damage baseline, native planned/actual line and wheel-path checks around the first line divergence, then comparative normal-mode sector testing.
