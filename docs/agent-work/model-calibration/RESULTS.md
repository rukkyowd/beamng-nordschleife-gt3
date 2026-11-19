# Capability and line-model development

Work performed directly, no workers. Existing8:04.36 source snapshot preserved. New runtime nativeAi backup in baseline/.

## Calibration artifacts

Reusable tools/build_gt3_capability_report.py processed two set-speed references and three controlled runs. reports/model_calibration/capability.json contains18gear/speed bins of observed acceleration, braking, tire load and planner budgets, plus11same-world-position challenges to predicted physical ceilings. Sources/config/provenance retained. Stable filters require<2.5deg slip,>.25m native body reserve and four wheel loads>300N, excluding±5s of>8deg slips. These are observed-force lower bounds, not measured maximum grip or a fitted aerodynamic model. Data do not establish a global additional grip multiplier.

Largest geometry challenge: a clean reference at77.44m/s near the same position as a predicted61.66m/s ceiling, with yaw/speed curvature.00213 versus native.00364/m. Spatial match2.62m and different paths/filtering do not certify an alternative speed limit. No speed floor copied from reference.

## Coasting measurement

Freeroam ScintillaGT3 was placed at a recorded Dottiger straight pose, native AI steering retained, throttle/brake forced0 only for10–13s. First probecoast_20261109T185618Z produced stable undamaged coast windows but later stop handling entered reverse and damaged the car; only pre-damage10.8–12.8s used. Probe tool corrected to disable/freeze at near-zero speed. Second probecoast_20261109T185904Z ended stopped with damage aggregate unchanged. Initial teleport velocity transients excluded; metadata requested speed was not achieved exactly in first probe, so observed speeds govern calibration.

Third gear40–45m/s has31/37accepted samples in separate probes. Minimum per-run10th-percentile grade-corrected resistance2.1719m/s^2. Applied predictor entry.78596m/s^2 (=50%low quantile minus.3), deliberately conservative. Strict matching on actual Scintilla model/config basename, gear and speed; no extrapolation. Profile in mission/coast_calibration.json. Recent online measurement supersedes profile. No other gear/speed bin invented. Surface/banking, warm/cold engine and setup differences limit generalization; this does not complete a full coast map.

## Native model integration

Separate lateral/braking axes fix retained in production backward friction ellipse. New bounded future-line coordinate descent operates before steering target, curvature and backward speed recalculation. It can move feasible far-future nodes at <=.25m/s/2cm per call, only reducing squared curvature cost without increasing affected peak curvature. Preserves near field, traffic-offset plans, unsettled motion and existing road corridor. No width expansion or manual speed floor. NativeLinePlanner now REQUIRES explicit gt3LineModelEnabled=true; mission does not enable it by default after failed live test. This is an implementation candidate, not validated faster racing line.

## Validation result

Fresh missionrun20261109T190405Z_1621400 AI38400 loaded separate_axes_spatial_line_v1 and measured coast profile. Native line optimizer active in initial candidate. Damage rose from.60790 to12,986,270 near nodes5–7; slip>70deg. Test paused, telemetry closed at14.04s with validation_damage_increase. No completed-lap pace result; cannot isolate line optimizer versus other model changes. Disabled optimizer by default afterward. Current simulator remains paused with damaged test car; no valid pace comparison.

Ten checks pass: future-line objective/corridor/near-field and opt-out; coast calibration math/config/gear/speed; coast forecast; friction ellipse; native source/solver;1039node governor; acceleration scope; steering preview; sampler; retirement entry. Runtime evidence and profiler outputs retained.

## Not complete

A faster stable lap has not been demonstrated. Need isolated clean launch investigation and repeatable model A/B, broader speed/gear coast measurements, sustained tire-capacity/aero validation and actual tire-path/edge survey before promoting the line optimizer or stronger corner capability. Observational bins and reference-path comparisons are not permission to suppress genuine corner/traffic braking. This pass builds/calibrates and tests the model candidate; it does not satisfy the overall faster-AI goal yet.
