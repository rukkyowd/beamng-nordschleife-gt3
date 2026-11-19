# Retirement and scenario bootstrap validation

Date2026-11-09 local. Direct work; no workers. Backups preserved.

Retirement check moved to updateGFX entry before map/route/ignition early returns and removed from driveToTarget so its timer runs once. The first live attempt exposed use of getSmoothRefVelocityXYZ as a vector; that API returns3numbers. Corrected to obj:getVelocity():length() and strengthened actual-entry regression mock to distinguish them. A paused vehicle-VM fault-injection test on AI38291 temporarily marked engines broken, executed25x.1s actual updateGFX callbacks, confirmed ok=true/engine_failure, restored engine flags and cleared test latch. This validates Lua control flow/API integration, not mechanical failure dynamics.

Bootstrap: tools/start_gt3_validation.py now explicitly loads core_multiSpawn and gameplay_seatOccupants, replaces the saved/fallback freeroam vehicle with ScintillaGT3, verifies active player jbeam, and selects provided mission vehicle index1. This prevents relying on empty settings or the existing Vivace. Mission init also loads those two dependencies. In-game loading was stalled by missing dependencies until loaded; Start Screen UI was later present in flowgraph but not visible in DOM, so the observed native start button callback (mgr2/fun1) was invoked through MCP.

Observed actual player36214 and AI38291 are both Scintilla; no Vivace remains in that latest validation roster. Prior loading error toast came from the velocity API error; it was not evidence the Scintilla config was absent.

Braking experiment: common/nativeGripPlanner annotates a GT3-only .75 acceleration-budget reserve for the backward braking integrator. Local corner ceilings, forward acceleration integration and checkpoint shadow policy unchanged. Native plan telemetry records brakingAccelerationBudget. tests/test_native_road_guard executes actual integrator to verify earlier braking and retained stopped endpoint.

Live run20261109T043341Z_1115590 AI38291 showed reserve loaded (e.g14m/s^2acceleration versus10.4braking), and stayed below3deg slip through sim7.24s, unlike previous >28deg at6.44s. Nevertheless damage rose from.60799 to7,941,990.5 near node7 by sim8.4s; test paused and capture closed validation_impact. It is NOT a clean successful launch or validated pace improvement. Remaining line/edge/control interaction requires another targeted investigation. Simulator left paused. No full lap completed.

Eight checks passed after final source edits: actual early-return entry, native solver/source, health policy, grip policy, sampler, governor, shadow preview, obstacle awareness.
