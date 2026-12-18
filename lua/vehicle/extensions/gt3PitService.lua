-- Vehicle-local service. Commands are tied to a run and a single visit.
local M={}
local state,previousLimiter,previousBrake,brakeSet,held,lastWork,raceFuel,raceFuelRun
local function limiter()
  return controller.getController('gt3PitLimiter')
end
local function enable(c,on)
  if c and c.pitLimiter_on_off and c.enabled~=on then c.pitLimiter_on_off() end
end
local function hold(value)
  -- BeamNG checks mode == 1. A repair reset can clear this lock.
  if value and (not held or not controller.isFrozen) then controller.setFreeze(1)
  elseif not value and held then controller.setFreeze(0) end
  held=value
end
local function releaseBrake()
  if brakeSet and electrics.values.brakeOverride==brakeSet then electrics.values.brakeOverride=previousBrake end
  previousBrake,brakeSet=nil,nil
end
function M.stop(run)
  if run and (not state or state.run~=run) then return end
  if previousLimiter~=nil then enable(limiter(),previousLimiter) end
  previousLimiter=nil
  local c=limiter()
  if c and c.setJack then c.setJack(nil) end
  hold(false)
  releaseBrake()
  if ai then ai.gt3PitDrive=nil; ai.gt3PitApproach=nil end
  state=nil
end
local function tanks()
  local capacity,list=0,{}
  for _,tank in pairs(energyStorage.getStorages()) do
    if tank.setRemainingVolume and (tank.capacity or 0)>0 then
      list[#list+1]=tank
      capacity=capacity+tank.capacity
    end
  end
  return capacity,list
end
local function kts()
  return extensions and rawget(extensions,'luukstyrethermalsandwear')
end
local function snapshot(k)
  if k and k.forzaRewindCaptureState then
    local ok,v=pcall(k.forzaRewindCaptureState)
    if ok and type(v)=='table' and type(v.tyreData)=='table' then return v end
  end
end
local function data()
  local k=kts()
  local snap=snapshot(k)
  local least
  for _,v in pairs(snap and snap.tyreData or {}) do
    if type(v.condition)=='number' then least=math.min(least or 100,v.condition) end
  end
  local c=limiter()
  return {fuel=tonumber(electrics.values.fuelVolume),capacity=tanks(),damage=tonumber(beamstate.damage),
    condition=least,compound=k and k.getSlickCompoundPreset and k.getSlickCompoundPreset(),
    limiter=c and c.enabled==true or false}
end
local function send(run,kind,value)
  obj:queueGameEngineLua(string.format('if extensions.gt3SessionFlow then extensions.gt3SessionFlow.pitReply(%q,%d,%q,%s) end',
    run,obj:getID(),kind,serialize(value)))
end
function M.read(run) send(run,'data',data()) end
local function resetTyres()
  local k=kts()
  if not k then return 'unavailable' end
  local fresh=false
  if k.resetTyres then
    local ok,res=pcall(k.resetTyres)
    fresh=ok and res~=false
  elseif k.forzaRewindRestoreState then
    local snap=snapshot(k)
    if snap then
      local changed=false
      for _,t in pairs(snap.tyreData) do
        if type(t.condition)=='number' then t.condition=100; changed=true end
      end
      if changed then
        local ok,res=pcall(k.forzaRewindRestoreState,snap)
        fresh=ok and res~=false
      end
    end
  end
  return fresh and 'fresh_set_requested' or 'compound_only'
end
local function setFuel(target)
  local cap,list=tanks()
  if not target or cap<=0 then return end
  target=math.min(cap,math.max(0,target))
  for _,tank in ipairs(list) do tank:setRemainingVolume(target*tank.capacity/cap) end
end
local function fit(compound)
  local k=kts()
  if not k or not k.setSlickCompoundPreset then return 'unavailable' end
  local fresh=resetTyres()
  k.setSlickCompoundPreset(compound)
  if k.preheatTyres then pcall(k.preheatTyres,'soaked') end
  return fresh
end
-- Remember the pre-warm-up fuel level so the race start restores it.
function M.captureBaseline(run)
  if raceFuelRun~=run then raceFuelRun,raceFuel=run,nil end
  if raceFuel==nil then raceFuel=tonumber(electrics.values.fuelVolume) end
end
-- The warm-up contacts leave every healthy car near 2.7 damage. pitLane
-- treats damage up to 5 as noise; the same floor decides whether a race-start
-- repair is real. map.safeTeleport owns the grid reset: never reset while it
-- is pending and never reset a healthy car.
local DAMAGE_FLOOR=5
local resetPending=false
local raceRepair=nil
local function aboveFloor(damage)
  return type(damage)=='number' and damage>DAMAGE_FLOOR+.05
end
local function requestReset()
  if resetPending or not (obj and obj.requestReset) then return false end
  resetPending=true
  local ok=pcall(obj.requestReset,obj,RESET_PHYSICS or 0)
  if not ok then resetPending=false end
  return ok
end
-- Fresh tyres, the pre-warm-up fuel level and a clean driver state for the race.
function M.prepareRace(run,opts)
  opts=opts or {}
  local damageBefore=tonumber(beamstate.damage) or 0
  local repaired=false
  local gridReset=opts.gridReset==true
  -- A launch packet follows map.safeTeleport, whose reset can still be in
  -- flight. In that case the damage is checked after it lands (updateGFX);
  -- prepareRace itself sends no reset at all.
  if not gridReset and aboveFloor(damageBefore) then
    repaired=requestReset()
  end
  local damageAfter=tonumber(beamstate.damage) or 0
  local fuel=opts.fuelL or raceFuel or tonumber(electrics.values.fuelVolume)
  setFuel(fuel)
  local k=kts()
  local action='unavailable'
  if k then
    action=resetTyres()
    if k.setSlickCompoundPreset then pcall(k.setSlickCompoundPreset,opts.compound or 'medium') end
  end
  if gridReset then
    raceRepair={run=run,wait=.5,compound=opts.compound or 'medium'}
  end
  log('I','GT3-Garage',string.format('car=%d t=%.2f run=%s value=%s reason=race_reset fuel=%.1f damage=%.2f->%.2f repaired=%s',
    objectId,os.clock(),tostring(run),action,tonumber(electrics.values.fuelVolume) or -1,
    damageBefore,damageAfter,tostring(repaired)))
  send(run,'race_reset',{fuel=tonumber(electrics.values.fuelVolume),damage=damageAfter,
    damageBefore=damageBefore,repaired=repaired,gridResetPending=gridReset,
    tyreAction=action,compound=opts.compound or 'medium'})
end
function M.service(run,task)
  if not state or state.run~=run or not held or obj:getVelocity():length()>.3 or lastWork==task.key then return end
  lastWork=task.key
  if task.setup then
    local aids=controller.getController('gt3DriverAids')
    if aids and aids.applyGarageSetup then
      aids.applyGarageSetup({tc=task.setup.tc,abs=task.setup.abs,bias=task.setup.bias})
    end
  end
  setFuel(task.targetFuel)
  local ok,result=pcall(fit,task.compound)
  state.work={key=task.key,tyreAction=ok and result or 'error',delay=0}
end
function M.command(run,value)
  if not state or state.run~=run then
    M.stop()
    state={run=run}
  end
  state.ttl=1.25
  state.value=value
  local c=limiter()
  if value.limit and previousLimiter==nil and c then previousLimiter=c.enabled==true end
  if value.limit then enable(c,true)
  elseif previousLimiter~=nil then enable(c,previousLimiter); previousLimiter=nil end
  hold(value.hold==true)
  if c and c.setJack then c.setJack(held and value.jack or nil) end
  if ai then
    ai.gt3PitApproach=value.cap
    ai.gt3PitDrive=value.drive
  end
end
function M.updateGFX(dt)
  if raceRepair then
    raceRepair.wait=(raceRepair.wait or 0)-(dt or 0)
    if raceRepair.wait<=0 then
      local pending=raceRepair
      raceRepair=nil
      -- Wait one step only when no reset of ours is still pending. A healthy
      -- post-teleport car is below the floor and sends no second reset.
      if not resetPending then
        local damage=tonumber(beamstate.damage) or 0
        if aboveFloor(damage) then
          local repaired=requestReset()
          local after=tonumber(beamstate.damage) or 0
          log('I','GT3-Garage',string.format('car=%d t=%.2f run=%s value=%s reason=race_repair fuel=%.1f damage=%.2f->%.2f repaired=%s',
            objectId,os.clock(),tostring(pending.run),repaired and 'reset_requested' or 'unavailable',
            tonumber(electrics.values.fuelVolume) or -1,damage,after,tostring(repaired)))
          send(pending.run,'race_reset',{fuel=tonumber(electrics.values.fuelVolume),damage=after,
            damageBefore=damage,repaired=repaired,tyreAction='unchanged',compound=pending.compound})
        end
      end
    end
  end
  if not state or not dt or dt<=0 then return end
  state.ttl=state.ttl-dt
  if state.ttl<=0 then M.stop();return end
  local v=state.value
  local speed=obj:getVelocity():length()
  -- Leave room for the next physics step and the throttle limiter's lag.
  -- Maintain any stronger manual or assist brake request.
  local brakeStart=13.55
  if v.limit then
    -- The limiter recomputes its override before this hook each frame.
    -- Its acceleration feedback can request power under hard braking.
    local cap=electrics.values.throttleOverride
    local c=limiter()
    if cap and c and c.enabled then
      electrics.values.throttleOverride=math.min(cap,math.max(0,(brakeStart-speed)*.48))
    end
  end
  if v.limit and speed>brakeStart then
    if not brakeSet then previousBrake=electrics.values.brakeOverride end
    brakeSet=math.min(1,math.max(input.brake or 0,previousBrake or 0,(speed-brakeStart)*.5))
    electrics.values.brakeOverride=brakeSet
  else releaseBrake() end
  if state.work then
    local work=state.work
    work.delay=work.delay+dt
    if work.delay>.6 then
      local result=data()
      result.key,result.tyreAction=work.key,work.tyreAction
      send(state.run,'work',result)
      state.work=nil
    end
  end
end
function M.onReset()
  resetPending=false
  if state and state.value.hold then controller.setFreeze(1) end
end
function M.onExtensionUnloaded() M.stop() end
return M
