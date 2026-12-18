-- No repair/teleport. A broken wing or a heavy hit slows the car down but
-- does not stop the race; it retires only when it cannot drive.
local M={}
local min,max=math.min,math.max
-- Stock BeamNG AI uses 1000 aggregate beamstate damage to classify a crash.
-- Compare against the race car's starting reading, which is nonzero on spawn.
local SEVERE_CRASH_DAMAGE=1000
-- A broken wing support invalidates the aero balance. The car can still
-- circulate slowly; parking it turns a race into a parade of retirements.
local AERO_LIMP_SPEED=33.3 -- 120 km/h
-- A big hit that did not end the car still needs a settling period. A heavy
-- cumulative hit takes longer: bent suspension or steering can still be live
-- when the car is back at speed.
local IMPACT_LIMP_DAMAGE=250
local IMPACT_LIMP_SPEED=41.7 -- 150 km/h
local IMPACT_LIMP_HOLD=20
local HEAVY_IMPACT_DAMAGE=500
local HEAVY_IMPACT_HOLD=45
-- Repeated reverse/forward pedal cycles free a car pinned against something.
-- The car keeps its position and the race state; only pedals and steering
-- move. The first cycle starts after UNSTICK_START. A cycle uses the four
-- phases in order, but a phase that needs the space occupied by a car directly
-- behind (rearClear) or directly ahead (frontClear) is skipped. A failed
-- cycle pauses briefly and the next one steers the other way with more
-- throttle. The race ends only after the car has been stuck for
-- RECOVERY_GIVE_UP seconds.
local UNSTICK_START=3.5
local UNSTICK_PHASE_TIME=1.2
local UNSTICK_MOVE=1.5
local UNSTICK_STEER=.55
local UNSTICK_FORWARD_THROTTLE=.35
local UNSTICK_PAUSE=.8
local UNSTICK_CYCLES=4
local RECOVERY_GIVE_UP=45
local function phaseAllowed(phase,rearClear,frontClear)
  if phase==1 or phase==3 then return rearClear~=false end
  return frontClear~=false
end
local function setUnstickPhase(phase,pos,attempt)
  local index=max(0,(attempt or 1)-1)
  local forward=phase==2 or phase==4
  local direction=(attempt or 1)%2==1 and 1 or -1
  local magnitude=min(.85,UNSTICK_STEER+.10*index)
  local steer=0
  if phase==2 then steer=direction*magnitude
  elseif phase==3 or phase==4 then steer=-direction*magnitude end
  M.unstick={phase=phase,clock=0,start={x=pos.x,y=pos.y,z=pos.z},steer=steer,
    throttle=forward and min(.55,UNSTICK_FORWARD_THROTTLE+.06*index) or 0,
    brake=forward and 0 or 1,
    phaseName=phase==1 and 'reverse_straight' or phase==2 and 'forward_steer_a'
      or phase==3 and 'reverse_steer_b' or 'forward_steer_b'}
end
-- A retired car is still solid. Check the front, middle and rear of
-- the ACTUAL parked pose against the surveyed road including usable kerbs.
-- Cache only the unmoving pose. A displaced or touching car is visible again.
function M.parkedClear(cache,surface,car,ego)
  local pos,dir,vel=car.posMiddle,car.dirVec,car.vel
  if not surface or not cache or car.touching or not car.hasVelocity or not pos or not dir or not vel
    or vel.x^2+vel.y^2+vel.z^2>.04 or not surface.profile then return false end
  if not cache.x or (pos.x-cache.x)^2+(pos.y-cache.y)^2+(pos.z-cache.z)^2>.01
    or math.abs(dir.x-cache.dx)+math.abs(dir.y-cache.dy)>.02 then
    cache.x,cache.y,cache.z,cache.dx,cache.dy=pos.x,pos.y,pos.z,dir.x,dir.y
    cache.clear=false
    for i=-1,1 do
      local at=i*car.length*.5
      local x,y=pos.x+at*dir.x,pos.y+at*dir.y
      local row=surface.project({x=x,y=y,z=pos.z+at*dir.z})
      if not row or not row.left or not row.roadHigh or not row.roadLow then return false end
      local side=(x-row.center[1])*row.left[1]+(y-row.center[2])*row.left[2]
      local reach=car.width*.5+.65
      if side-reach<row.roadHigh+(row.exitKerbLeftM or 0)
        and side+reach>row.roadLow-(row.exitKerbRightM or 0) then return false end
    end
    cache.clear=true
  end
  if not cache.clear or not ego or not ego.pos then return false end
  local dx,dy=ego.pos.x-pos.x,ego.pos.y-pos.y
  if dx*dx+dy*dy<35^2 then
    local row=surface.project(ego.pos)
    if not row or not row.roadLow or not row.roadHigh then return false end
    local side=(ego.pos.x-row.center[1])*row.left[1]+(ego.pos.y-row.center[2])*row.left[2]
    if side<row.roadLow or side>row.roadHigh then return false end
  end
  return true
end

-- Aim diagonally back onto the surveyed line. A crossing or approaching
-- vehicle owns the lane until there is room to merge. Only evaluated
-- at walking pace or during an existing off-road recovery.
function M.escapePath(surface,pos,dir,objects,selfId,active)
  if not surface or not surface.profile then return end
  local row=surface.project(pos)
  if not row or not row.roadLow or not row.roadHigh or row.junction then return end
  local side=(pos.x-row.center[1])*row.left[1]+(pos.y-row.center[2])*row.left[2]
  local margin=min(row.roadHigh-side,side-row.roadLow)
  local error=(pos.x-row.preferred[1])*row.left[1]+(pos.y-row.preferred[2])*row.left[2]
  if active then
    if margin>1.4 and math.abs(error)<3 then return end
  elseif margin>1 or math.abs(error)<2 then return end
  local target=surface.sampleAtStation(row.s+14).preferred
  local dx,dy=target[1]-pos.x,target[2]-pos.y
  local forward=dir.x*dx+dir.y*dy
  if forward<1 then return end
  local steer=max(-.65,min(.65,1.35*(dx*dir.y-dy*dir.x)/max(5,forward)))
  for id,other in pairs(objects or {}) do
    if id~=selfId and other.id~=selfId and other.pos and other.active~=false then
      local x,y=other.pos.x-pos.x,other.pos.y-pos.y
      local v=other.vel
      local vx,vy=v and v.x or 0,v and v.y or 0
      local approach=x*row.tangent[1]+y*row.tangent[2]
      local speed=vx*row.tangent[1]+vy*row.tangent[2]
      local lateral=(other.pos.x-row.center[1])*row.left[1]+(other.pos.y-row.center[2])*row.left[2]
      -- A queue on another line is not a reason to wait. Test the
      -- actual merge corridor, including traffic alongside our rear.
      local t=max(0,min(1,(x*dx+y*dy)/max(1,dx*dx+dy*dy)))
      local overlap=(x-t*dx)^2+(y-t*dy)^2<3.4^2
      local closing=approach<2 and speed>2 and -approach<speed*2.8+7
        and lateral>row.roadLow-2 and lateral<row.roadHigh+2
      if math.abs(other.pos.z-pos.z)<15 and (closing or overlap) then
        return {wait=true,steer=0}
      end
    end
  end
  return {steer=steer}
end

function M.reset()
  M.failedTime,M.trappedTime,M.rolloverTime=0,0,0
  M.anchor,M.retired,M.initialImpactDamage=nil,nil,nil
  M.aeroBroken,M.moved=false,false
  M.damageState,M.paceLimit=nil,nil
  M.impactClock,M.impactLimitUntil,M.lastImpactDamage=0,0,nil
  M.impactWindowStart,M.impactWindowDamage=nil,nil
  M.unstick=nil
  M.unstickAttempted=false
  M.unstickCycle=0
  M.unstickAttempts=0
  M.unstickCooldown=0
  M.stuckTime=0
  M.freeTime=0
  M.escapeAge,M.escapeStall=0,0
  M.quietTime=0
end
M.reset()
function M.retire(reason)
  M.retired=M.retired or reason
  if M.retired then M.unstick=nil end
end
-- The governor asks before it retires a car for no progress. A running pedal
-- cycle, or the stuck timeout, keeps the car in the race. A car that has not
-- tried to move since it stopped (stuckTime 0, for example held at the grid)
-- keeps the old governor rule.
function M.recoveryReadyToRetire()
  if M.unstick then return false end
  if M.retired then return true end
  return M.stuckTime>=RECOVERY_GIVE_UP or M.stuckTime<=0
end
function M.update(dt,pos,speed,target,requestedThrottle,engines,damage,upZ,trafficHold,rearClear,frontClear,racing,escape)
  if M.retired then return M.retired end
  -- A stopped car under green is stuck even when the planner asks for no
  -- drive: it can hold a brake-only command, or stop planning at all
  -- (outside_tracking_envelope, road_projection). Those states used to reset
  -- the trapped clock every tick, so the unstick cycles never started.
  -- Without a green flag (garage, warm-up, roll, staging, countdown) the car
  -- is parked, not stuck.
  local stopped=speed<2
  local trying=target>=5 and requestedThrottle>=.25
  local green=(racing==true) and stopped
  M.impactClock=M.impactClock+dt
  if speed and speed>5 then
    M.moved=true
    M.freeTime=(M.freeTime or 0)+dt
    if M.freeTime>2 then M.unstickAttempted=false end
  else
    M.freeTime=0
  end
  M.rolloverTime=upZ and upZ<.2 and speed<2 and M.rolloverTime+dt or 0
  if M.rolloverTime>3 then M.retire('rollover');return M.retired end
  -- Verified Scintilla GT3 wing attachment groups, not aggregate impact energy.
  -- A detached support invalidates the calibrated aero balance. Keep the car
  -- in the race at a controlled speed instead of ending its race on the spot.
  if damage then
    local brokenAero=false
    for _,name in ipairs({'spoiler_L','spoiler_R','spoiler_trunk_L','spoiler_trunk_R'}) do
      if damage.brokenBreakGroups and damage.brokenBreakGroups[name] then
        brokenAero=true
      end
    end
    if brokenAero then M.aeroBroken=true end
    for _,wheel in pairs(damage.wheels or {}) do
      if wheel.isBroken or wheel.isTireDeflated then M.retired='wheel_failure';return M.retired end
    end
    local impact=damage.impactDamage
    if type(impact)=='number' and impact>=0 and impact<math.huge then
      M.initialImpactDamage=min(M.initialImpactDamage or impact,impact)
      -- Trigger the settling pace on the change in this sample, not on the
      -- running total, or one hit would hold the car back for the whole race.
      local previous=M.lastImpactDamage
      M.lastImpactDamage=impact
      -- A barrier strike can arrive over several frames. Accumulate the
      -- increase inside a short window so a 300-point hit is not missed just
      -- because no single sample moved 250.
      if previous and impact>previous then
        if not M.impactWindowStart or M.impactClock-M.impactWindowStart>.25 then
          M.impactWindowStart=M.impactClock
          M.impactWindowDamage=previous
        end
        if impact-M.impactWindowDamage>=IMPACT_LIMP_DAMAGE then
          local cumulative=impact-(M.initialImpactDamage or impact)
          M.impactLimitUntil=M.impactClock+(cumulative>=HEAVY_IMPACT_DAMAGE
            and HEAVY_IMPACT_HOLD or IMPACT_LIMP_HOLD)
          M.impactWindowStart=nil
        end
      end
      if impact-M.initialImpactDamage>=SEVERE_CRASH_DAMAGE then
        M.retire('severe_crash_damage')
        return M.retired
      end
    end
  end
  local count,broken=0,0
  for _,engine in pairs(engines or {}) do
    count=count+1;if engine.isBroken then broken=broken+1 end
  end
  M.failedTime=count>0 and count==broken and M.failedTime+dt or 0
  if M.failedTime>2 then M.retired='engine_failure';return M.retired end
  if not M.anchor then M.anchor={x=pos.x,y=pos.y,z=pos.z} end
  local distance=(pos.x-M.anchor.x)^2+(pos.y-M.anchor.y)^2+(pos.z-M.anchor.z)^2
  -- Give a drivable runoff a sustained forward attempt before rocking.
  -- The pinned-car phases remain available if the wheels make no progress.
  local escaping=M.unstick and M.unstick.phase>=5
  if racing and escape and (escaping or (not M.unstick and stopped and M.unstickAttempts==0))
    and (escaping or M.trappedTime>=.6) then
    local wait=trafficHold or escape.wait or frontClear==false
    if not wait then M.escapeAge=M.escapeAge+dt end
    M.escapeStall=(wait or speed>.6) and 0 or M.escapeStall+dt
    if not wait and M.escapeAge>=12 and speed>.6 then
      M.unstick=nil
      M.trappedTime,M.stuckTime,M.escapeAge,M.escapeStall=0,0,0,0
    elseif M.escapeStall<3 then
      M.unstick={phase=wait and 6 or 5,phaseName=wait and 'yield_rejoin' or 'forward_escape',
        steer=escape.steer,throttle=not wait and speed<6 and min(.48,.24+.08*M.escapeStall) or 0,
        brake=wait and .55 or (speed>8 and .15 or 0)}
      if distance>9 then
        M.anchor={x=pos.x,y=pos.y,z=pos.z}
        M.trappedTime,M.stuckTime=0,0
      elseif stopped and not wait then
        M.trappedTime,M.stuckTime=M.trappedTime+dt,M.stuckTime+dt
      end
    else
      M.unstick=nil
      M.unstickAttempted=true
      M.trappedTime=max(M.trappedTime,UNSTICK_START)
    end
  else
    if escaping then M.unstick=nil;M.trappedTime,M.stuckTime=0,0 end
    M.escapeAge,M.escapeStall=0,0
  end
  if M.unstick and M.unstick.phase>=5 then
    -- The directed escape owns this tick. Damage limits still update below.
  elseif distance>9 then
    M.trappedTime=0;M.stuckTime=0;M.quietTime=0;M.anchor={x=pos.x,y=pos.y,z=pos.z}
    M.unstickAttempted=false;M.unstick=nil;M.unstickCycle=0;M.unstickAttempts=0;M.unstickCooldown=0
  elseif trafficHold then
    -- Held by traffic, not by the scenery. Do not reverse into the car behind,
    -- and do not count this stop toward the no-progress retirement.
    M.trappedTime=0;M.stuckTime=0;M.unstick=nil;M.unstickAttempted=false;M.quietTime=0
    M.unstickCycle=0;M.unstickAttempts=0;M.unstickCooldown=0
    M.anchor={x=pos.x,y=pos.y,z=pos.z}
  else
    local trying=target>=5 and requestedThrottle>=.25
    -- The stuck clock starts when the car tries to move (or has an attempt
    -- running) and then keeps counting through brief brake ticks until the car
    -- really moves or is held by traffic. One lifted pedal cannot end it.
    if stopped and (trying or M.unstick or M.unstickAttempted or M.stuckTime>0 or green) then
      M.stuckTime=M.stuckTime+dt
    end
    if not M.unstick and not trying and not green then
      -- The planner stopped asking for drive without green. Reset only after
      -- a short grace, so one low-pedal frame cannot erase a real stop.
      M.quietTime=(M.quietTime or 0)+dt
      if M.quietTime>=.5 then
        -- The planner stopped asking for drive without green: the car is not
        -- stuck. Clear the whole stop record so a later green stop starts fresh.
        M.trappedTime=0;M.stuckTime=0;M.quietTime=0
        M.unstick=nil;M.unstickAttempted=false;M.unstickCycle=0
        M.unstickAttempts=0;M.unstickCooldown=0
        M.anchor={x=pos.x,y=pos.y,z=pos.z}
      end
    elseif stopped then
      M.quietTime=0;M.trappedTime=M.trappedTime+dt
    else
      M.quietTime=0
    end
    if M.unstickCooldown>0 then M.unstickCooldown=max(0,M.unstickCooldown-dt) end

    -- Back straight out, then steer forward one way and back the other way.
    -- A reverse move earns the forward rejoin phase; only a forward move ends
    -- the cycle. A phase whose space is blocked by a car is skipped, and a
    -- cycle where neither direction is clear waits for the next tick.
    if stopped and not M.unstick and M.unstickCycle<UNSTICK_CYCLES and M.unstickCooldown<=0
      and M.trappedTime>=UNSTICK_START then
      local start=phaseAllowed(1,rearClear,frontClear) and 1
        or (phaseAllowed(2,rearClear,frontClear) and 2 or nil)
      if start then
        M.unstickAttempts=M.unstickAttempts+1
        setUnstickPhase(start,pos,M.unstickAttempts)
      end
    end
    if M.unstick then
      local phase=M.unstick.phase
      local blocked=(phase==1 or phase==3) and rearClear==false
        or (phase==2 or phase==4) and frontClear==false
      if blocked then
        local skip=phase==1 and 2 or (phase==2 and 3) or (phase==3 and 4) or nil
        if skip and phaseAllowed(skip,rearClear,frontClear) then
          setUnstickPhase(skip,pos,M.unstickAttempts)
        else
          M.unstick=nil;M.unstickAttempted=true
          M.unstickCycle=M.unstickCycle+1
          M.unstickCooldown=UNSTICK_PAUSE
        end
      else
        M.unstick.clock=M.unstick.clock+dt
        local moved=(pos.x-M.unstick.start.x)^2+(pos.y-M.unstick.start.y)^2
          +(pos.z-M.unstick.start.z)^2
        if moved>=UNSTICK_MOVE*UNSTICK_MOVE then
          if phase==2 or phase==4 then
            -- The car moved forward and is free. Clear the stuck record so a
            -- later stop gets its own full recovery.
            M.unstick=nil;M.unstickAttempted=false;M.unstickCycle=0;M.unstickAttempts=0
            M.unstickCooldown=0
            M.trappedTime=0;M.stuckTime=0;M.anchor={x=pos.x,y=pos.y,z=pos.z}
          elseif phase==1 then
            setUnstickPhase(2,pos,M.unstickAttempts)
          else
            setUnstickPhase(4,pos,M.unstickAttempts)
          end
        elseif M.unstick.clock>=UNSTICK_PHASE_TIME then
          local nextPhase=phase<4 and phase+1 or nil
          if nextPhase and not phaseAllowed(nextPhase,rearClear,frontClear) then
            nextPhase=nextPhase<4 and nextPhase+1 or nil
            if nextPhase and not phaseAllowed(nextPhase,rearClear,frontClear) then nextPhase=nil end
          end
          if nextPhase then
            setUnstickPhase(nextPhase,pos,M.unstickAttempts)
          else
            M.unstick=nil;M.unstickAttempted=true
            M.unstickCycle=M.unstickCycle+1
            M.unstickCooldown=UNSTICK_PAUSE
          end
        end
      end
    end
    if M.stuckTime>RECOVERY_GIVE_UP then
      M.unstick=nil
      M.retired='recovery_no_progress'
      return M.retired
    end
  end
  M.damageState=nil
  if M.aeroBroken then
    M.damageState='aero_damage'
    M.paceLimit=AERO_LIMP_SPEED
  end
  if M.moved and M.impactClock<M.impactLimitUntil then
    M.damageState=M.damageState or 'impact_damage'
    M.paceLimit=min(M.paceLimit or IMPACT_LIMP_SPEED,IMPACT_LIMP_SPEED)
  end
  if not M.damageState then M.paceLimit=nil end
  return M.retired
end
function M.forwardOnlyPedals(speed,throttle,brake,parkingBrake)
  -- At walking speed the Arcade shift logic can turn brake into reverse drive.
  if speed<3 and brake>0 then
    return 0,0,math.max(parkingBrake,math.min(1,brake*3))
  end
  return throttle,brake,parkingBrake
end
function M.recoveryThrottle(throttle,speed,targetDot)
  if targetDot<0 and speed<8 then return math.min(throttle,.35) end
  return throttle
end
return M
