# Braking pace profile

Observed8:04.36 lap:500 settled moving samples with brake>.5, slip<3deg, lateralG<.4. Median kinematic longitudinalG -1.4285, planner braking budget median1.10994g. Grade, transients and selection affect this comparison: it does not establish guaranteed braking capacity. Under-target clean fast sections mostly98–100% throttle, so a larger throttle command would have limited effect.

Changed braking reserve from.75 to.80 of acceleration budget only in25 previously qualified corner-pace sectors. This is6.67% more assumed braking demand, not6.67% more grip or speed. Launch, Kallenhard and other nonqualified sectors retain.75. Same local corner ceilings, steering, tire/vehicle physics, traction/ABS cuts, accelerator profile and grip gains. Native backward planning sees later-braking feasibility. Gain capped at.80 in production helper and telemetry records brakingPaceReserve and per-node brakingAccelerationBudget.

Preserved8:04 source in baseline/. Checks passed: actual native integrator proves.80 yields later braking than.75 while remaining below stock and respecting stop endpoint; local-ceiling invariance and opt-out;1039sector selection and reset; governor, LuaJIT and sampler.

MCP available at end; foreground race inactive, no reset/controls changed. New profile requires fresh controller/mission load and full lap validation versus8:04.36. No large time improvement claimed. Reject if late braking reintroduces unloading/slip/edge contact. Prior catastrophic early-braking instability motivated reserve; this controlled increase is an experiment with retained reserve, not removal of all braking protection.
