# GT3 steering preview change

The Peregrinus target calculator multiplies configured base max(speed*kv,minDist) by clamp(speed/30,1,2), then caps80m before curvature/temporal rules. At240km/h with kv.65 the base43.33m becomes86.67m/capped80m. This is an additional steering gain beyond kv and is a plausible contributor to corner cutting and persistent tracking offset; causality is not established by source inspection alone.

GT3 caller now pre-divides the base by that same factor. This removes only the duplicate speed gain, keeping native/Peregrinus curvature, traffic, temporal slew and segment-minimum logic. Actual target can still exceed configured base due to minimum segment length. Does not change speed/acceleration targets, friction, aggression or pedals. Non-GT3 unchanged. Shadow-only corridor remains shadow-only.

Added steeringLookAheadM and steeringSpeedMultiplierCancelled diagnostics. Backups in baseline/.

Checks: real native LuaJIT/source+solver, governor, sampler, grip policy, and test executing production Peregrinus target-prefix with GT3 policy across speeds/traffic counts. All passed.

Current run20261109T050856Z_1068345 was active during implementation; no reset or live controller mutation. New steering behavior needs a fresh AI/controller load and controlled validation. It is not a demonstrated grass-awareness fix or pace improvement. Next compare planned-line deviation, wheel edge crossings, steering oscillation and sector time with same car and speed mode. Reject if oscillation or stability regresses. Previous set-speed pre-crash data remains an observed pace reference, not a safe maximum prescription.
