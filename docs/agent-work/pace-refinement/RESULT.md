# Pace refinement

Direct Sol implementation; no worker. Prior implementation is retained under baseline/.

Implemented bounded curvature smoothing (a raw peak can be reduced by at most 15%), closest-segment projection and sub-node progress, continuous current-position curvature interpolation, a 0.20s reaction allowance instead of the former 0.35s plus whole-node uncertainty, and straight-line braking reserve of 75% of raw grip acceleration instead of 65%. Lateral grip reserve remains 85%; tire physics and global speed caps were not changed.

Preview intervention now engages within 1.5m/s of the feasible envelope and releases beyond 3m/s of headroom. Native AI can accelerate without premature preview-induced coasting when below the envelope. Native geometry, traffic restrictions and the separate static-obstacle target remain authoritative even when this preview releases. No steering or pedal overrides were introduced. Static obstacle protection is unchanged.

Telemetry explicitly records safetyEnvelopeActive, safetyTargetSpeed and safetyTargetNode. Tests cover engagement/release hysteresis, node-boundary continuity, curvature/grip constraints, anticipatory corner braking, UI experiments and invalid-route cleanup. All six related regression suites passed.

Counterfactual replay uses the fixed recorded trajectory of run 20261107T204154Z_305530. It is not a physics simulation and cannot establish faster or safer lap times. Preview target restriction fractions at the recorded speeds changed:

| Sector | Previous | Refined |
|---|---:|---:|
| Quiddelbacher | 89.9% | 3.5% |
| Flugplatz | 95.8% | 3.0% |
| Poststrasse | 96.4% | 7.2% |
| Kallenhard | 65.4% | 0.1% |
| Kesselchen | 85.8% | 9.6% |

These low refined fractions reflect replay of an already-slowed trajectory: with higher actual speeds, the refined envelope engages sooner/more often. Do not interpret these numbers as permission to drive those sectors unrestricted. Especially Kallenhard must be retested because its prior stability gains depended on reduced entry demand.

Live MCP check failed with connection refused; no new live lap was executed and the simulator was not launched. Pending: damage-free normal-mode A/B lap, actual contacts/damage and static-probe verification at the launch barrier, sector transit time, entry/apex/exit speed, brake/lift duration and high-slip events. Retain or revert changes by measured sector results rather than the target replay alone. No lap-time improvement or complete stability fix is claimed.
