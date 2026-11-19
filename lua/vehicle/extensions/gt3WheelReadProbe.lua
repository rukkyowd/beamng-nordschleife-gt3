-- Explicit stationary diagnostic only; never auto-loaded by a mission.
local M={};local elapsed=0;local done=false
function M.onExtensionLoaded() enablePhysicsStepHook() end
function M.onPhysicsStep(dt)
  if done then return end
  elapsed=elapsed+dt
  if elapsed<.02 then return end
  for _,w in pairs(wheels.wheels or {}) do
    local first={w.obj:getSlipVelEnergyDownPeakForceDepthMats()}
    local second={w.obj:getSlipVelEnergyDownPeakForceDepthMats()}
    if (first[4] or 0)>100 then
      done=true
      local result={elapsed=elapsed,wheel=w.name,first=first,second=second,
        publishedDownForceRaw=w.downForceRaw,speedMps=obj:getVelocity():length()}
      obj:queueGameEngineLua('__gt3WheelReadProbe='..serialize(result))
      return
    end
  end
  if elapsed>1 then
    done=true;obj:queueGameEngineLua('__gt3WheelReadProbe={noPositiveLoadObserved=true}')
  end
end
return M
