-- Garage warm-up: each AI car leaves its box, drives a warm-up lap, returns
-- to its box and waits before it can go out again. The player car stays parked.
local lane=require('gt3/pitLane')
local surface=require('gt3/nativeSurface650')
local M={}
local min,max,abs=math.min,math.max,math.abs
local WARMUP_SPEED=33.0        -- 120 km/h cap
local INITIAL_DELAY=5.0
local RELEASE_GAP=4.5
local BOX_HOLD=10.0
local STUCK_SEC=25.0
local APPROACH_ZONE=1100

local function logEvent(ctx,c,tag,reason,value)
  log('I',tag,string.format('car=%d t=%.2f run=%s value=%s reason=%s',
    c.id,ctx.time,ctx.run,tostring(value or ''),reason))
end

local function queue(car,run,value)
  if not car then return end
  car:queueLuaCommand(string.format([[
    if not extensions.gt3PitService then extensions.load('gt3PitService') end
    local pit=extensions.gt3PitService
    if pit then pit.command(%q,%s) end
  ]],run,serialize(value or {})))
end

local function queueStop(car,run)
  if not car then return end
  car:queueLuaCommand(string.format([[
    if extensions.gt3PitService then pcall(extensions.gt3PitService.stop,%q) end
    if ai then ai.gt3PitApproach=nil; ai.gt3PitDrive=nil end
  ]],run))
end

local function queueRelease(car,ctx,box)
  if not car then return end
  car:queueLuaCommand(string.format([[
    controller.setFreeze(false)
    if ai then
      if ai.setParameters then ai.setParameters({gt3StandaloneSoloEnabled=true}) end
      if ai.setSpeedMode then ai.setSpeedMode('off') end
      if ai.setMode and ai.mode~='manual' then ai.setMode('manual') end
      if ai.setGt3SessionPace then ai.setGt3SessionPace('warmup', %.3f, nil, nil, %d, 0) end
    end
    if not extensions.gt3PitService then extensions.load('gt3PitService') end
    local pit=extensions.gt3PitService
    if pit then pit.command(%q,{limit=true,hold=false,drive={box=%s}}) end
  ]],WARMUP_SPEED,ctx.token,ctx.run,box and string.format('%.3f',box) or 'nil'))
end

local function queueHold(car,ctx)
  if not car then return end
  car:queueLuaCommand(string.format([[
    if extensions.gt3PitService then extensions.gt3PitService.stop(%q) end
    if ai then
      if ai.setGt3SessionPace then ai.setGt3SessionPace('warmup',0) end
      if ai.setMode then ai.setMode('disabled') end
      ai.gt3PitDrive=nil; ai.gt3PitApproach=nil
    end
    controller.setFreeze(true)
    electrics.values.parkingbrake=1
    electrics.values.brake=1
    electrics.values.throttle=0
  ]],ctx.run))
end

local function seatOf(s,id)
  return s.garageSlots and s.garageSlots[id]
end

local function teleportToBox(s,id)
  local seat=seatOf(s,id)
  local car=be:getObjectByID(id)
  if not car or not seat then return false end
  local a,b=seat.pos,seat.rot
  local ok=pcall(map.safeTeleport,id,a.x,a.y,a.z,b.x,b.y,b.z,b.w,true,nil,false,true,true)
  return ok
end

local function laneGap(field,id,at)
  local gap
  for oid,o in pairs(field) do
    if oid~=id and o.s and abs(o.side or 0)<3.7 and o.s>at then
      local d=o.s-at
      if d<45 then gap=min(gap or math.huge,d) end
    end
  end
  return gap
end

local function setBoxWait(ctx,c,delay)
  c.phase='BOX_WAIT'
  c.timer=delay
  c.stuck=0
  c.holdAge=0
end

function M.start(s)
  if not s or s.phase~='GARAGE_WARMUP' or s.eventFormat=='qualifying' then return end
  if not s.warmupGrid or #s.warmupGrid==0 then return end
  local token=math.floor(tonumber(s.token) or 0)
  local ctx={token=token,run=tostring(token),time=0,clock=0,cars={},byId={},releaseCooldown=0}
  local index=0
  for _,seat in ipairs(s.warmupGrid) do
    local id=seat.id
    local car=be:getObjectByID(id)
    if car then
      car:queueLuaCommand(string.format([[
        if not extensions.gt3PitService then extensions.load('gt3PitService') end
        local pit=extensions.gt3PitService
        if pit and pit.captureBaseline then pit.captureBaseline(%q) end
      ]],ctx.run))
    end
    local c={id=id,slot=seat.slot,box=lane.box(seat.slot),phase='BOX_WAIT',
      timer=INITIAL_DELAY+index*RELEASE_GAP,lap=0,stuck=0,holdAge=0}
    ctx.cars[#ctx.cars+1]=c
    ctx.byId[id]=c
    if car then queueHold(car,ctx) end
    index=index+1
    logEvent(ctx,c,'GT3-Bay','warmup_seated',c.box)
    logEvent(ctx,c,'GT3-Garage','warmup_seated',c.box)
  end
  s.warmupDirector=ctx
end

function M.pause(s,reason)
  local ctx=s and s.warmupDirector
  if not ctx then return end
  for _,c in ipairs(ctx.cars) do
    teleportToBox(s,c.id)
    local car=be:getObjectByID(c.id)
    if car then
      queueHold(car,ctx)
      logEvent(ctx,c,'GT3-Garage',reason or 'warmup_pause','box')
    end
  end
  s.warmupDirector=nil
end

function M.stop(s)
  if s then s.warmupDirector=nil end
end

local function recoverToBox(s,ctx,c,reason)
  teleportToBox(s,c.id)
  local car=be:getObjectByID(c.id)
  if car then queueHold(car,ctx) end
  setBoxWait(ctx,c,INITIAL_DELAY)
  logEvent(ctx,c,'GT3-Garage',reason,c.box)
  logEvent(ctx,c,'GT3-Bay','warmup_recover',c.box)
end

local function updateCar(s,ctx,c,car,field,dt,length)
  local speed=c.speed or 0
  if c.phase~='BOX_WAIT' then
    if speed<.5 then c.stuck=(c.stuck or 0)+dt else c.stuck=0 end
    if c.stuck>STUCK_SEC then recoverToBox(s,ctx,c,'warmup_stuck'); return end
  end
  if c.phase=='BOX_WAIT' then
    c.timer=(c.timer or 0)-dt
    c.holdAge=(c.holdAge or 0)+dt
    if c.timer<=0 and ctx.releaseCooldown<=0 and c.s then
      local clear=lane.clear(field,c.id,c.box,false)
      if clear then
        c.phase='LANE_OUT'
        c.releaseAt=ctx.time
        c.stuck=0
        ctx.releaseCooldown=RELEASE_GAP
        queueRelease(car,ctx,c.box)
        logEvent(ctx,c,'GT3-Garage','box_exit',c.box)
        logEvent(ctx,c,'GT3-Bay','box_exit',c.box)
        return
      else
        c.timer=.5
      end
    end
    if c.holdAge>=.5 then
      c.holdAge=0
      queue(car,ctx.run,{hold=true})
    end
    return
  end
  if c.phase=='LANE_OUT' then
    local at=c.s
    if not at then
      queue(car,ctx.run,{limit=true,hold=false,drive={box=c.box}})
      return
    end
    local gap=laneGap(field,c.id,at)
    local limit=at<lane.limitOut
    queue(car,ctx.run,{limit=limit,hold=false,drive={box=c.box},gap=gap})
    if at>=lane.exit then
      queueStop(car,ctx.run)
      c.phase='TRACK'
      c.trackStart=ctx.time
      c.stuck=0
      c.armAfter=nil
      logEvent(ctx,c,'GT3-Garage','pit_exit',at)
      logEvent(ctx,c,'GT3-Bay','pit_exit',at)
    end
    return
  end
  if c.phase=='TRACK' then
    local frame=surface.project(car:getPosition())
    local station=frame and frame.s
    c.station=station
    if station and length and ctx.time-(c.trackStart or 0)>15
      and (not c.armAfter or ctx.time>=c.armAfter)
      and station>length-APPROACH_ZONE and station<length-400 then
      c.phase='APPROACH'
      c.stuck=0
      logEvent(ctx,c,'GT3-Garage','warmup_approach',station)
    end
    return
  end
  if c.phase=='APPROACH' then
    local pos,dir=car:getPosition(),car:getDirectionVector()
    local at,side,heading=lane.project(pos,dir)
    local frame=surface.project(pos)
    local station=frame and frame.s
    if station and length then c.toEntry=length-station+lane.entry end
    if at and at>lane.entry+35 and abs(side or 0)>4 then
      c.phase='TRACK'
      c.armAfter=ctx.time+40
      c.stuck=0
      queueStop(car,ctx.run)
      logEvent(ctx,c,'GT3-Garage','warmup_missed_entry',at)
      return
    end
    if at and at>=-605 then
      if (at>=lane.entry-32 and abs(side or 0)<2.75 and (heading or 0)>.9)
        or (at>=lane.entry-8 and abs(side or 0)<3.3 and (heading or 0)>.72) then
        c.phase='LANE_IN'
        c.stuck=0
        local gap=laneGap(field,c.id,at)
        queue(car,ctx.run,{limit=true,hold=false,drive={box=c.box,stop=c.box,gap=gap}})
        logEvent(ctx,c,'GT3-Bay','pit_entry',at)
        logEvent(ctx,c,'GT3-Garage','warmup_pit_entry',at)
      else
        local gap=laneGap(field,c.id,at)
        local limit=at>=lane.entry and at<lane.limitOut
        queue(car,ctx.run,{limit=limit,hold=false,drive={},gap=gap})
      end
      return
    end
    local toEntry=c.toEntry or 1000
    local cap=min(WARMUP_SPEED+5,math.sqrt(22*22+2*1.5*max(0,toEntry-40)))
    queue(car,ctx.run,{cap=cap,hold=false})
    return
  end
  if c.phase=='LANE_IN' then
    local at,side,heading=c.s,c.side,c.heading
    if not at then
      queue(car,ctx.run,{limit=true,hold=false,drive={box=c.box,stop=c.box}})
      return
    end
    if at>c.box+1.55 then
      c.phase='LANE_OUT'
      c.stuck=0
      queue(car,ctx.run,{limit=true,hold=false,drive={box=c.box}})
      logEvent(ctx,c,'GT3-Garage','warmup_missed_box',at)
      logEvent(ctx,c,'GT3-Bay','missed_box',at)
      return
    end
    local aligned=lane.inBox(at,side or 0,heading or 0,c.box)
    if aligned and speed<.22 then
      c.lap=(c.lap or 0)+1
      setBoxWait(ctx,c,BOX_HOLD+((c.slot or 2)%3)*2)
      queueHold(car,ctx)
      logEvent(ctx,c,'GT3-Garage','box_return',c.lap)
      logEvent(ctx,c,'GT3-Bay','box_return',c.box)
      return
    end
    local gap=laneGap(field,c.id,at)
    queue(car,ctx.run,{limit=true,hold=false,drive={box=c.box,stop=c.box,gap=gap}})
  end
end

function M.update(s,dt)
  local ctx=s and s.warmupDirector
  if not ctx or dt<=0 then return end
  ctx.time=ctx.time+dt
  ctx.clock=ctx.clock+dt
  if ctx.clock<.1 then return end
  local step,clock=ctx.clock,0
  ctx.clock=clock
  ctx.releaseCooldown=max(0,ctx.releaseCooldown-step)
  local field,cars={},{}
  for _,id in ipairs(s.ids or {}) do
    local car=be:getObjectByID(id)
    if car then
      cars[id]=car
      local at,side,heading=lane.project(car:getPosition(),car:getDirectionVector())
      field[id]={s=at,side=side,heading=heading,speed=car:getVelocity():length()}
    end
  end
  local length=s.routeLengthM or (surface.profile and surface.profile.lengthM) or 25368.88576042124
  for _,c in ipairs(ctx.cars) do
    local car=cars[c.id]
    if car then
      local pose=field[c.id]
      c.s,c.side,c.heading=pose and pose.s,pose and pose.side,pose and pose.heading
      c.speed=pose and pose.speed or 0
      updateCar(s,ctx,c,car,field,step,length)
    end
  end
end

return M
