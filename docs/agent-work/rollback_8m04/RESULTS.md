# Rollback to recorded8:04.36 controls

Reviewed runs20261109T193459Z_208142 and20261109T193612Z_281446. Optimizer enabled in both; repeated launch/Hatzenbach losses, and latest multiple spins through Fuchsroehre. Initial loss precedes set-speed changes. Optimizer count is0 at many spin samples, but prior far-line changes and other experimental model changes confound causality. Do not claim optimizer alone proved responsible.

Current AI received gt3LineModelEnabled=false. Physics paused and telemetry closed failed_experimental_package. Full current-module rollback requires fresh controller load.

Restored exact source hashes from archived8:04.36 for nativeAi.lua, nativeGripPlanner.lua, nativeRoadGuard.lua and mission script. Experimental source preserved in experimental_backup/. Calibration tools/model artifacts retained but old mission/controller do not apply them. No new tuning layered onto rollback. The archived baseline contains its original force model; corrected-axis/coast experiments are no longer active in fresh controller. This restores demonstrated behavior, not a claim that every baseline limitation is solved.

Next test must use fresh car/controller. Current damaged car remains paused; source restoration alone cannot undo its damage or replace its loaded Lua module. Repeat clean8:04-level behavior before further single-variable experiments. No live lap-time gain claimed for rollback.
