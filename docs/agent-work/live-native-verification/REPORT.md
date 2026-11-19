# Live driving verification — November 6, 2026

**Overall result: failed. The race AI is not accepted as fixed.**

The actual running scenario was restarted through its native mission manager and started through the existing start-screen option. No external autonomy driver, forced Set speed, physics edits, teleports or BeamNGpy driving controller was used. The original mission human remained separate from the authorized AI participant. Implementation and verification used Sol without workers.

## Loading failure found and repaired

The original running car repeatedly logged “Road guard unavailable.” The governor changes were loaded, but the modified lua/vehicle/ai.lua was not the active module. That duplicate virtual path competes with the Peregrinus AI mod.

Moved the modified native AI to lua/vehicle/gt3/nativeAi.lua. The mission explicitly requires this unique module before configuring its opponents, disables the previous instance, and updates the global AI and package cache used by the vehicle main update loop. A failed load freezes the participant and logs the error. The global ai.lua override is removed. Both installed-game and other-mod source files remain untouched.

Added the existing gt3RaceControl extension's implementation to refresh the active mission's governor methods/cache while preserving authoritative participant IDs and race progress. Its normal on-load behavior does not automatically restart a challenge. Temporary verification restart/start actions were removed from the saved source after execution. The extension can refresh the stateless guard helper in already opted-in participants.

Live confirmation: vehicle 57968 logged “Loaded mission-owned native AI guard version 1” at game-log time 900.92388. Subsequent native diagnostics are present. The previous unavailable warnings belong to old vehicle 38072, before this test.

## Reported approach: encouraging sampled result

Between the governor's node-94 and node-117 events:

| Game-log time | Speed km/h | Throttle | Brake | Estimated body clearance m |
| --- | ---: | ---: | ---: | ---: |
| 990.13326 | 176.1 | 0.97 | 0.00 | 2.22 |
| 992.28036 | 202.2 | 0.99 | 0.00 | 2.13 |
| 994.55191 | 215.0 | 0.99 | 0.00 | 1.33 |
| 996.47156 | 220.8 | 0.98 | 0.00 | 1.92 |

Node 117 was reached at 224.8 km/h. Native speed mode was nil, rather than Set. These are two-second samples, not proof of continuous zero braking or no curb contacts between samples. Clearance is estimated from native AI road geometry, not surveyed curb/barrier meshes. The “lastLoggedNode” field is the latest governor event, not an exact station for every telemetry sample.

## Extended run: failure

The AI subsequently reached 264.0 km/h before Schwedenkreuz. At game-log time 1023.21898 it was traveling 213.1 km/h against a 211.5 km/h native target, with an estimated 1.37 m body clearance. By 1025.44029 it was outside the AI road corridor: grip fell to 0.32 and estimated clearance was -5.76 m. It later stopped off track near the node-202 event while still attempting to accelerate.

Earlier target-shortening corrections reached approximately 22–23 m at high speed. These changes are not represented by a newly computed speed envelope for that corrected steering sightline. This is a concrete concern for the next fix, not a proven sole cause of the departure. More risk or target speed should not be substituted for diagnosing steering/trajectory consistency.

Emergency stop with numeric string vehicle_id failed because the tool treated it as an invalid vehicle name. Retrying without an ID succeeded through the authenticated GELua bridge: “Emergency stop applied through lua.” No external autonomy session was running; BeamNGpy remained disconnected. The test was stopped after the failure.

## Verification and artifacts

All passed after the loader changes:

- python tools/test_native_governor.py: actual 1,039-node governor, unique-module activation before launch, synchronized path fields, reset/stop and optional APIs.
- python tools/test_native_road_guard.py: full native AI LuaJIT compilation, guard math, mirrored sightlines and actual production longitudinal solvers.
- python tools/test_native_live_loader.py: mission-cache refresh, preserved state, human exclusion and unrelated-mission isolation.

baseline.zip preserves the relevant files from before this turn. telemetry.json and live-evidence.log preserve bounded live evidence. The earlier native-ai.diff remains a historical comparison at the old file location; the modified module now lives under the unique path above.

Next acceptance: correct the mismatch between the steering sightline and its speed budget, collect higher-rate heading/steering/slip observations, then repeat this approach and Schwedenkreuz under observation. No full-lap pass, reliable curb avoidance, or general race-performance acceptance is claimed. The workspace is not a Git repository.
