# Native pace restoration

Removed checkpoint-envelope enforcement in nativeAi.lua. The old estimate remains logged as safetyTargetSpeed/Node, with safetyEnvelopeMode=shadow and safetyEnvelopeWouldActivate. safetyEnvelopeActive is false. nativeTargetSpeedBeforeHelpers records the native target before obstacle braking. Native corner/traffic planning, obstacle braking and traction/stability control remain active.

Restored the original .25 acceleration taper: the .15 experiment showed no established benefit and is not compounded with this change. Existing clearance reverts remain intact.

Six checks passed: production shadow block, acceleration taper, native LuaJIT/road guard, full telemetry sampler, governor and obstacle awareness. Backup is in baseline/. Simulator MCP connection was refused, so no live application or pace validation was possible. Restart the challenge/vehicle AI to load the changed source. No lap-time improvement is claimed yet.

This removes a demonstrated additional restriction globally; it does not guarantee flat-out running where the native planner itself requests braking. The next capture distinguishes those remaining native targets from the shadow estimate without the checkpoint limiter affecting the pedals.
