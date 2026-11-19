# Braking-preview implementation and validation

User authorized direct Sol implementation, no workers. Baseline script/native AI files retained under baseline/.

Added mission-specific nativePaceEnvelope using the 1039 pathnode positions. It previews 250–650m (speed-dependent), estimates planar curvature, and back-propagates a reserved tire-grip braking envelope before native throttle/brake planning. It does not replace steering targets, override pedals, alter tire physics or apply a global speed cap. It is inactive outside opted-in mission driving. Explicit UI set-speed mode bypasses it; speed-control experiments remain logged.

The new safetyTargetSpeed and safetyTargetNode channels distinguish the additional target from geometry and traffic targets. Validation tests cover circular-road friction demand, remote-corner braking, opt-in scope, UI bypass and invalid route cleanup. Governor, road-guard/native speed-solver, telemetry and live-loader regression checks also passed.

Game process had closed during interruption. Relaunched existing BeamNG installation, waited for map/mission restoration, and started live validation run 20261107T203908Z_139578. AI 38068. At 15s, node 15, target was bounded to 36.17 m/s by upcoming node 19 and actual body slip was 0.03 degrees. This proves activation, not completed-lap stability or pace improvement. External polling and automatic end-of-race analysis are running.

Pending: complete normal-speed-mode lap; inspect repeated T13/Kallenhard/Kesselchen failures and the braking profile. Do not claim all issues fixed based on this implementation or activation sample.
