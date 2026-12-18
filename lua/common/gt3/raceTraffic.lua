-- Same-lane longitudinal prediction. Callers supply road-frame speeds (m/s)
-- and actual bumper clearance (m). State belongs to one observed opponent.
local M={}
local min,max,sqrt=math.min,math.max,math.sqrt
local horizon=2.5

function M.transitionDistance(speed,shift,braking)
  -- The quintic blend's peak second derivative is 10/sqrt(3).
  -- Allow a fraction of available acceleration for lateral movement.
  -- The full path check still tests slope, road curvature, grip and traffic.
  local budget=max(1,min(6,.6*braking))
  return speed*sqrt((10/sqrt(3))*math.abs(shift)/budget)
end

function M.follow(previous,dt,speed,lead,gap,acceleration,braking,desired,occupied)
  -- Extrapolate only confirmed braking, then coast. A transient acceleration
  -- must never make the car assume the road ahead is about to clear.
  local decel=min(12,max(0,-(acceleration or 0)-.4))
  local duration=decel>0 and min(.7,lead/decel) or 0
  local loss=decel*duration*(horizon-.5*duration)
  local closing=speed-lead
  local projected=gap-closing*horizon-loss
  local reserve=2.5+7*min(1,speed/12)
  local goal=max(reserve,desired)
  local reaction=.4
  local approach=max(0,closing)
  local room=gap-reserve-approach*reaction
  local brakingNow=approach>.35 and room<=approach*approach/(2*braking)
  -- Carry the longer closing sweep into the same per-rival release timer.
  -- Otherwise small speed changes can repeatedly drop its constraint.
  local engaging=occupied or brakingNow or projected<=goal+1 or gap<goal
  local age=previous and previous.age+dt or 0
  local clear=not engaging and projected>goal+max(5,goal*.3) and gap>goal+3
  local free=clear and previous and previous.free+dt or 0
  -- Hold only against a continuously observed, conflicting car. A lane
  -- change, lost target or overtaking clearance ends this state immediately.
  if not engaging and (not previous or (age>=.65 and free>=.35)) then return end
  local target=lead-loss/horizon+max(-4.5,(gap-goal)/horizon)
  local stopping=sqrt((braking*reaction)^2+2*braking*max(0,gap-reserve))-braking*reaction
  target=max(0,min(target,lead+stopping))
  if previous then
    -- Smooth the return to power only. New restrictions take effect now.
    target=min(target,previous.cap+dt*max(4,min(9,(acceleration or 0)+2)))
  end
  local demand=brakingNow and min(braking,approach^2/(2*max(.25,room))+decel) or 0
  return {age=age,free=free,cap=target,demand=demand,predictedGap=projected,goal=goal}
end

-- Distance at which a pull-out can matter. Keep the long sight line for
-- braking, but do not mistake ego travel for gain on a moving rival.
function M.passReach(speed,lead,desired,observation)
  local closing=speed-lead
  local reach=max(14,desired)+max(0,closing)*horizon
  if not observation then return reach end
  local pace=observation.clearAirPaceMps or speed
  local drive=min(8,(observation.usableDriveMps2 or 0)*(observation.driveAuthority or 1))
  if pace<=speed or drive<=0 then return reach end
  -- Credit acceleration only over the available passing straight. Once at
  -- the forecast pace, carry the gain at constant speed for the remainder.
  local runway=observation.passPreviewDistanceM
  if not runway or runway<=0 then return reach end
  local t=min(horizon,runway/pace)
  local accelerating=min(t,(pace-speed)/drive)
  local gain=closing*horizon+drive*accelerating*(t-.5*accelerating)
  return max(14,desired)+max(0,gain)
end

-- A pass can make progress over several checks. Losing the target or
-- repeatedly failing to gain on a faster car must not keep it active forever.
function M.expired(pass,opponent,clock,overlap,reach)
  if pass.phase~='pass' then return end
  if pass.watchedId~=pass.id then
    pass.watchedId,pass.seenAt,pass.gainAt,pass.bestGap=pass.id,clock,clock,nil
    pass.outOfReachAt=nil
  end
  if not opponent then
    if clock-pass.seenAt>=.6 then return 'pass_target_lost' end
    return
  end
  pass.seenAt=clock
  -- Allow a margin and a brief change in closing speed at corner entry.
  -- Never abandon a side-by-side car or interrupt the checked return path.
  if reach and not overlap and opponent.forward>reach+10 then
    pass.outOfReachAt=pass.outOfReachAt or clock
    if clock-pass.outOfReachAt>=.75 then return 'pass_out_of_reach' end
  else
    pass.outOfReachAt=nil
  end
  if overlap or not pass.bestGap or opponent.forward<pass.bestGap-1 then
    pass.gainAt,pass.bestGap=clock,opponent.forward
  elseif opponent.forward>0 and clock-pass.gainAt>=4 then
    return 'pass_no_progress'
  end
end
return M
