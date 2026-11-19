# GT3 pace and line diagnostics — 2026-11-08

Implemented directly, without delegation. Previous nativeAi.lua and telemetry
sampler are preserved in baseline/ beside this report.

The first completed traversal of run 20261108T210318Z_382763 (vehicle 38069)
took 501.56 seconds between node-zero crossings, versus 536.68 seconds in
the user-selected mixed set-speed reference 20261107T180036Z_462458.
This is not a controlled comparison: the reference includes spins and mode changes.

In samples above 10 m/s, with body slip below 3 degrees, brake <= .05,
and target exceeding actual speed by 5 m/s, median throttle was .9998 at
Galgenkopf, .9986 at Schwalbenschwanz, and .9620 at Kesselchen. More throttle
cannot explain all remaining pace losses. Kesselchen was 2.64 seconds slower
by sector elapsed time and had 5.88 seconds above 10% brake in the newer lap.

Change: GT3 positive-speed-error acceleration taper now uses .15 times target
speed instead of .25. At a 240 km/h target this narrows the taper window from
60 to 36 km/h. Negative-error braking and traction/stability reductions remain
native. No friction, aero, corner limits or clearance overrides were increased.
This changes acceleration demand, not the planned corner-speed target.

New sample fields: nativePlanPoints (up to 13 points with road centers, widths,
and speeds), nativeTargetPosXYZ/Segment, nativeLineOffsetM,
nativeLineHeadingErrorRad, requestedThrottle/Brake, traction/oversteer/understeer
throttle coefficients, applied throttle/brake coefficients, raw throttle/brake,
controllerSpeedErrorMps, accelerationTaperWindowMps, controllerAccelerationCoef.
Wheel records now include hubPosXYZ, tireWidth when available, and radius.
Hub trajectories are not contact-patch or swept-body clearance measurements.
Native road widths are not surveyed curb/barrier positions.

Validation: native AI LuaJIT compilation, full telemetry sampler, native governor,
pace envelope and production taper-branch checks. No live A/B validation yet.
Changes apply when the vehicle AI/logger reload; no running lap was reset.

Next controlled pass: fresh undamaged car, speed override off, same config.
Compare Kesselchen braking locations and sector times, native target versus
actual speed, line/heading error, and stability/traction reductions. Investigate
low targets separately from pedal cuts; use wheel paths and verified surface
geometry before changing curb clearance. Corner capability with aero remains
unmeasured; do not extrapolate a safe speed from aggression or throttle alone.
