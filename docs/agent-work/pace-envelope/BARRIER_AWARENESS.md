# Barrier-awareness correction

User screenshot Screenshot (41).png shows the car very close to/contacting the guardrail in the launch area. Low body slip and positive native-road clearance are not evidence that collision contact was avoided. Previous progress updates overstated what those channels established.

The laptop restarted. The previous live validation ended near node 654 at 344 simulated seconds. It was incomplete. No game restart or new live validation was attempted during this barrier-awareness change.

Implemented nativeObstacleAwareness: three static collision rays (center and both width margins), 0.55m above the planned path, following consecutive 3D native planned segments. Updates at most 10 Hz. Sensing covers up to 35–160m depending on speed but is bounded by available plan segments. A hit produces a braking/stop target with a reaction reserve before the existing native pedal controller. The steering target and tire physics are unchanged. The safety layer remains active for opted-in GT3 mission cars even during set-speed experiments; requested UI speed and actual safety target are separately logged.

Telemetry now exposes obstacleSensorAvailable, obstacleDistanceM, obstacleTargetSpeed, obstacleProbeCount, obstaclePreviewDistanceM and obstacleSensorAgeSim; an error reason is recorded if sensing fails. Sensing errors do not crash the native driver.

Limitations: these discrete rays are not a complete swept-body collision guarantee. Sparse collision meshes, rail gaps, road crests, banking or short native plan horizons can miss obstacles or produce false positives. A route aimed through a blocker may stop rather than finding a new route. Live verification must check the actual screenshot contact point, probe availability/hits, vehicle contacts/damage, branch selection and swept-body clearance. No claim that the barrier problem is solved or that the run was collision-free.

Checks passed: obstacle math/side-hit tests, native LuaJIT syntax and speed-solver regression, pace envelope, governor across all1039nodes, telemetry and live-loader isolation. A LuaJIT upvalue-limit failure discovered during development was corrected by retaining sensor state on the existing native module table.
