# Latest corridor validation failure

Latest runs20261109T045402Z_173901 (196samples/7.84s) and20261109T045454Z_226103 (1027samples/41.08s), AI38069. Both contain roadCorridorCorrections: final corridor implementation loaded.

In longer run, sim7.04/node5:63.02km/h,4.55deg body slip, native-line offset1.87m, steering.66, zero corridor corrections. At8.04/node6 slip52.22deg and7 corrections. At12.04 stationary near node7 with10 corrections; recovery continued until about25s. Later near nodes26–30 speed collapsed and large native-line deviation returned. These are failed live tests. Earliest loss is not attributable solely to the final clamp because reported corrections were0 before it. It also cannot be assumed innocent once it starts rewriting the path during recovery; no controlled comparison isolates its effect.

Disabled final-corridor application by default. nativeRoadGuard.enforcePlan now measures proposed corrections without changing native planned positions or segment data, unless gt3EnforceFinalCorridor is explicitly true. Telemetry exposes roadCorridorMode and proposed/applied counts. Mission does not set that experimental opt-in. This is a rollback of unvalidated control behavior, not a demonstrated driving fix. Applies on fresh vehicle AI/module load; no live hot swap.

Regression tests verify default shadow leaves path unchanged, explicit experimental enforcement, native LuaJIT/source/speed solver and governor. Latest mission was inactive at inspection. No live reset or controls changed.

Remaining root issue: initial braking/steering and line tracking near nodes3–7, then damaged-car recovery. A clean baseline with one controller change at a time is needed; no successful grass-awareness or faster stable lap claim is supported.
