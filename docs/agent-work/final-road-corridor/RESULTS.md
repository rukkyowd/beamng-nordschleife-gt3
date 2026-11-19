# Final native road corridor

Request: avoid two wheels dropping into grass and improve stable pace.

Evidence: continuation20261109T043632Z_1286752 (already damaged before capture) at Kottenborn node173/sim88.24 had about15deg slip and native left-body clearance approximately0m. At node175/sim89.36 all wheels reported changed material20 versus prior10, with negative native left clearance. Material IDs are not independently verified as grass; this supports departure, not an initiating curb strike diagnosis. Existing damage confounds dynamics.

Source bug: after the spring-integrator road margins, error smoothing can move n.pos and clamp only n.lateralXnorm to +/-fullhalfWidth. This omits body-width reserve and does not actually move pos back. Uniform error distribution in the alternate path can also move final points. Native margins therefore are not a final invariant.

Implemented nativeRoadGuard.enforcePlan before final calculateTarget in both planner branches, after error distribution. Reconciles actual future-node positions with current body-width/clearance and lane bounds; pinched lanes cannot widen road bounds. Preserves actual-car anchor node1. Rebuilds native segment vectors and lengths before curvature/speed planning. Existing configured clearances retained; no speed target or pedal cap added. roadCorridorCorrections is logged. This addresses native corridor consistency, not surveyed asphalt/curb/barrier perception or physical tire contact guarantees.

Checks: new production corridor regression covers near-edge points shifted by smoothing, segment reconstruction, valid-point/anchor preservation, pinched road, idempotence and non-GT3 opt-out. Native LuaJIT/source+solver, governor, actual retirement entry and full sampler pass.

Live mission became active with new run20261109T044002Z_1496444 during work. Read-only query showed continued driving near node178 and missing roadCorridorCorrections, confirming previous controller remains loaded. Did not hot-swap planner or reset that lap. New correction requires fresh mission/vehicle AI load. Live avoidance and pace gains remain unverified. No claim of full grass/barrier awareness or safe maximum corner speed is supported.
