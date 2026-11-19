# Focused exit pace experiment

Controlled sources:20261109T155006Z_166198 (8:05.84),20261109T161513Z_280525 (8:07.08). Selected Hatzenbach/Hocheichen/Metzgesfeld: zero negative native body-clearance time in both; moving slip peaks2.55/3.39/1.57deg then2.15/3.18/1.64deg. Median estimated grip1.54/1.53/1.56, existing budgets1.46/1.46/1.48. Aggression is not a simple unused-speed knob here.

New per-sector exitPace opt-in enables positive-speed-error taper window .20*target instead of .25*target, bounded below by positive speed error so acceleration coefficient never exceeds1 from this change. Applies only when positive error is inside the original taper. Large errors, zero/negative errors and all other sectors keep the old behavior. At240km/h requested speed taper begins48km/h below target instead of60; coefficient can increase up to25% in the affected range, not a25% guaranteed throttle/speed gain. Native target, braking branch, grip, steering, traffic and traction/stability cuts unchanged. Sector command explicitly sends false outside opt-in sectors to prevent leakage.

Telemetry includes exitPaceActive and existing controllerAccelerationCoef/accelerationTaperWindowMps. Source backups in baseline/. Six checks passed: actual controller call+policy and mission selection, native source/solver, governor, sampler, steering preview, grip policy.

Native MCP connection refused at verification, so live application and lap-time validation were unavailable. Requires fresh vehicle AI/mission load. No faster lap claim. Compare same three sector times versus archived8:05.84/8:07.08 baseline and inspect edge tracking/slip; reject if stability regresses or times fail to improve. Launch, Kallenhard and other sectors are not changed.
