-- Session-scoped pit control. The report holds data only, never engine objects.
local lane=require('gt3/pitLane')
local presentation=require('gt3/pitPresentation')
local schedule=require('gt3/pitSchedule')
local M={}
local min,max,abs=math.min,math.max,math.abs
local function queue(car,method,run,arg)
  if not car then return end
  car:queueLuaCommand(string.format([[
    if not extensions.gt3PitService then extensions.load('gt3PitService') end
    local pit=extensions.gt3PitService
    if pit then pit.%s(%q,%s) end
  ]],method,run,serialize(arg or {})))
end
local function event(ctx,c,kind,value)
  local row={t=ctx.time,id=c.id,reason=kind,value=value,s=c.s}
  local events=ctx.report.events
  events[#events+1]=row
  log('I','GT3-Pit',string.format('car=%d t=%.3f run=%s s=%.2f value=%s reason=%s',
    c.id,ctx.time,ctx.run,c.s or 0,tostring(value),kind))
end
local function radio(ctx,c,message,cue)
  if not c.player then return end
  ctx.message,ctx.untilTime=message,ctx.time+6
  local chief=extensions.gt3CrewChief
  if chief and chief.onPitCall then chief.onPitCall(message,cue) end
end
local function planText(c)
  local p=c.plan
  return string.format('Box %02d · +%d L · %s · %s',c.number,p.litres,p.compound,p.repair and 'repair' or 'inspect')
end
local function command(ctx,c,car,value)
  queue(car,'command',ctx.run,value)
  c.control=true
end
local function release(ctx,c,car)
  if c.control then queue(car,'stop',ctx.run);c.control=false end
end
function M.begin(s)
  if s.eventFormat=='qualifying' then return end
  local report={limitKmh=lane.limit,limitInM=lane.limitIn,limitOutM=lane.limitOut,
    entryM=lane.entry,exitM=lane.exit,cars={},events={},contacts={},unsafeReleases=0}
  local run=s.overhaulRun and s.overhaulRun.data
  if run then run.pit=report end
  local ctx={report=report,run=run and run.runId or tostring(s.token),time=0,byId={},laps=s.raceLaps or 1,
    rate=s.getFuelRate and s:getFuelRate() or 9,clock=0,uiClock=0}
  s.pits=ctx
  local number=1
  for i,slot in ipairs(s.slots or {}) do
    local player=slot.id==s.script.playerVehicleId
    if not player then number=number+1 end
    local n=player and 1 or number
    local ai=not player or s.driverMode=='ai'
    local row={id=slot.id,ai=ai,box=n,boxM=lane.box(n),visits={},stopCount=0,penaltySec=0}
    local p=player and s.pitPlan or nil
    local c={id=slot.id,slot=i,number=n,player=player,ai=ai,box=row.boxM,record=row,
      phase='TRACK',data={},readAt=2+i*.23,plan=p or lane.plan(20,s.compound,true),requested=player and s.pitRequested==true or false}
    ctx.byId[c.id]=c
    if player then
      ctx.player=c
      c.stops=schedule.clean(s.pitStops,ctx.laps)
      c.manual=#c.stops>0
      row.schedule=c.stops
      if c.manual then
        c.plan=c.stops[1];c.requested=c.plan.lap==1
        event(ctx,c,'schedule_start',c.plan.lap)
      end
    end
    report.cars[#report.cars+1]=row
    if c.requested then event(ctx,c,'requested',planText(c)) end
  end
end
function M.schedule(s,laps,text)
  local list=schedule.save(s,laps,text)
  if not list or s.phase~='RACING' then return end
  local ctx=s.pits
  local c=ctx.player
  local stop=list[1]
  event(ctx,c,'schedule_changed',stop and stop.lap or 0)
  radio(ctx,c,stop and ('Box lap '..stop.lap..' · '..planText(c)) or 'Plan cleared','plan')
end
function M.request(s,enabled,litres,compound,repair)
  if s.eventFormat=='qualifying' then return end
  local ctx=s.pits
  if s.phase=='RACING' then
    local c=ctx and ctx.player
    if not c or (c.phase~='TRACK' and c.phase~='APPROACH') then return end
    c.manual=false;c.stops={}
    c.plan=lane.plan(litres,compound,repair)
    c.requested=enabled==true
    event(ctx,c,c.requested and 'requested' or 'cancelled',planText(c))
    radio(ctx,c,c.requested and planText(c) or 'Stop cancelled','plan')
  elseif s.phase=='GARAGE_WARMUP' and not s.waiting then
    s.pitStops={}
    s.pitPlan=lane.plan(litres,compound,repair)
    s.pitRequested=enabled==true
    s:broadcast()
  end
end
function M.reply(s,run,id,kind,value)
  local ctx=s and s.pits
  local c=ctx and ctx.run==run and ctx.byId[id]
  if not c or type(value)~='table' then return end
  if kind=='data' then
    c.data=value
    if c.visit and c.limit and value.limiter and c.s>=lane.limitIn then
      c.visit.limiterConfirmed=true
      c.visit.limiterReadbacks=(c.visit.limiterReadbacks or 0)+1
    end
  elseif kind=='work' and c.visit and c.visit.key==value.key and not c.visit.after then
    local v=c.visit
    v.after=value
    local t=v.tasks
    v.fuelAddedL=value.fuel and v.before.fuel and value.fuel-v.before.fuel
    if c.player and v.fuelAddedL and v.fuelAddedL>0 then ctx.refuelled=(ctx.refuelled or 0)+v.fuelAddedL end
    v.fuelOK=v.fuelAddedL~=nil and abs(v.fuelAddedL-t.fuelL)<.6
    v.tyresOK=value.compound==t.compound and value.condition~=nil and value.condition>=99
      and (value.tyreAction=='fresh_set_requested' or v.resetRequested==true)
    v.repairOK=not t.repair or (value.damage~=nil and value.damage<=5)
    v.confirmed=v.fuelOK and v.tyresOK and v.repairOK
    event(ctx,c,'service_readback',v.confirmed and 'confirmed' or 'unverified')
  end
end
function M.contact(s,a,b,kmh)
  local ctx=s.pits
  if not ctx then return end
  local x,y=ctx.byId[a],ctx.byId[b]
  if (x and x.visit) or (y and y.visit) then
    local hits=ctx.report.contacts
    hits[#hits+1]={a=a,b=b,kmh=kmh,t=ctx.time}
    event(ctx,x or y,'lane_contact',kmh)
  end
end
local function sanction(ctx,c,kind)
  local v=c.visit
  if v[kind] then return end
  v[kind]=true
  if kind=='unsafeRelease' then ctx.report.unsafeReleases=ctx.report.unsafeReleases+1 end
  c.record.penaltySec=c.record.penaltySec+10
  event(ctx,c,kind,10)
  log('I','GT3-Penalty',string.format('car=%d t=%.3f run=%s value=10 reason=%s',c.id,ctx.time,ctx.run,kind))
  radio(ctx,c,kind=='speeding' and 'Pit speeding · 10 s stop-go' or 'Unsafe release · 10 s penalty','hold')
end
local function enter(ctx,c,car)
  local v={entrySec=ctx.time,entryM=c.s,entryKmh=c.speed*3.6,lap=c.lap,peakKmh=0,stationarySec=0,
    limiterConfirmed=false,plan=c.plan,requested=c.requested,limitSamples=0}
  local visits=c.record.visits
  visits[#visits+1]=v
  v.key=ctx.run..'/'..c.id..'/'..#visits
  c.mergeAnnounced,c.blueAnnounced=nil,nil
  c.visit,c.phase,c.limit=v,'LANE',true
  queue(car,'read',ctx.run)
  event(ctx,c,'entry',c.speed*3.6)
  radio(ctx,c,c.requested and planText(c) or 'Pit lane · drive through','plan')
end
-- The root node is not necessarily at the centre of the wheelbase.
-- Derive a common target for the painted stop, steering, service and props.
local function wheelFrame(car,dir)
  if not car.getWheelCount or car:getWheelCount()~=4 then return end
  local origin=vec3(car:getPosition())
  local hubs={}
  local centre=vec3(0,0,0)
  for i=0,3 do
    local ids=car:getWheelAxisNodes(i)
    if not (ids and ids[1]) then return end
    local h=vec3(car:getNodePosition(ids[1]))
    if ids[2] then h=(h+vec3(car:getNodePosition(ids[2])))*.5 end
    hubs[i+1]=origin+h
    centre=centre+h*.25
  end
  local along=centre.x*dir.x+centre.y*dir.y
  local across=centre.y*dir.x-centre.x*dir.y
  if math.abs(along)>2.6 or math.abs(across)>.55 then return end
  centre=centre+origin
  local wheels={}
  for _,pt in ipairs(hubs) do
    local d=pt-centre
    local a=d.x*dir.x+d.y*dir.y
    local b=d.y*dir.x-d.x*dir.y
    if math.abs(a)<1 or math.abs(a)>1.72 or math.abs(b)<.52 or math.abs(b)>1.25 or math.abs(d.z)>.23 then return end
    local key=(a>0 and 'front' or 'rear')..(b>0 and 'L' or 'R')
    if wheels[key] then return end
    wheels[key]=pt
  end
  return {at=centre,wheels=wheels,along=along,across=across}
end
local function yaw(s,dir)
  local x,y=lane.point(s-.8)
  local u,w=lane.point(s+.8)
  local n=math.sqrt((w-y)^2+(u-x)^2)
  return math.deg(math.asin(max(-1,min(1,((w-y)*dir.x-(u-x)*dir.y)/max(.001,n)))))
end
local function work(ctx,c,car,dt)
  local v=c.visit
  if not v.tasks then
    v.tasks=lane.tasks(c.plan,c.data)
    v.before=c.data
    v.stopStartSec=ctx.time
    v.parking={longitudinalM=c.s-c.box,sideM=c.side-lane.boxSide,yawDeg=yaw(c.s,c.pose.direction),
      hubs=c.pose.axles~=nil}
    event(ctx,c,'box_pose',string.format('%.3fm/%.3fm/%.2fdeg/hubs=%s',v.parking.longitudinalM,
      v.parking.sideM,v.parking.yawDeg,tostring(v.parking.hubs)))
    v.restZ=c.pose.z
    v.hubRest=c.pose.axles and c.pose.axles.at.z
    v.jackPeakM=0
    c.phase='SERVICE'
    event(ctx,c,'stationary',v.tasks.duration)
    radio(ctx,c,'Car secured · service started','hold')
  end
  local t=v.tasks
  v.stationarySec=v.stationarySec+dt
  v.poseSample=ctx.time
  local elapsed=v.stationarySec
  c.task=lane.taskAt(t,elapsed)
  -- Repair only a stationary car in its own box. Keep the original fuel
  -- measurement across the physics reset and restore the garage tune.
  -- A repair reset must be complete before support is applied.
  local z=c.pose.z
  if z and v.restZ then
    if elapsed<.75 then v.restZ=z;v.hubRest=c.pose.axles and c.pose.axles.at.z end
    v.jackM=z-v.restZ
    v.jackPeakM=max(v.jackPeakM,v.jackM)
    if v.hubRest and c.pose.axles then
      v.hubRiseM=c.pose.axles.at.z-v.hubRest
      v.hubPeakM=max(v.hubPeakM or 0,v.hubRiseM)
    end
    if elapsed>=t.liftSec and v.jackOK==nil then
      v.jackOK=v.jackM>=.08 and v.jackM<.23 and (not v.hubRiseM or v.hubRiseM>.055)
      event(ctx,c,v.jackOK and 'jack_raised' or 'jack_unverified',v.jackM)
    end
    if elapsed>=t.duration-.25 and v.jackDownM==nil then
      v.jackDownM=v.jackM
      event(ctx,c,'jack_down',v.jackM)
    end
  end
  if elapsed>=.2 and not v.repairChecked then
    v.repairChecked=true
    if t.repair and t.repairSec>0 and car.reset then
      v.resetRequested=pcall(function() car:reset(0) end)
      event(ctx,c,'repair_requested',v.resetRequested)
    end
  end
  if elapsed>=14+max(t.fuelSec,t.repairSec) and not v.applied then
    v.applied=true
    queue(car,'service',ctx.run,{key=v.key,compound=t.compound,
      targetFuel=v.before.fuel and v.before.fuel+t.fuelL,setup=v.resetRequested and c.setup or nil})
    event(ctx,c,'service_requested',t.compound)
  end
  if elapsed>=t.duration then
    c.phase='RELEASE'
    c.task=nil
    v.serviceSec=elapsed
    c.record.stopCount=c.record.stopCount+1
    if not v.confirmed then v.confirmed=false end
    event(ctx,c,'service_end',elapsed)
  end
end
local function approach(s,ctx,c,car,frame)
  local tracker=s.script.progressTracker
  local progress=tracker and tracker.cars[c.id]
  local station=progress and progress.station
  if station and station>tracker.length-1250 and station<tracker.length-660 then
    c.armed=true
    c.toEntry=tracker.length-station+lane.entry
    local node=s.timingNode and s.timingNode.race
    local state=node and node.states and node.states[c.id]
    c.lap=state and state.currentLap+1 or math.max(1,math.floor((progress.offset or 0)/tracker.length)+1)
    if not c.considered then
      c.considered=true
      if c.manual then
        local due=schedule.nextStop(c.stops,c.lap)
        c.requested=due~=nil and due.lap==c.lap
        if c.requested then
          c.plan=due
          event(ctx,c,'scheduled_lap',c.lap)
          radio(ctx,c,'Box this lap · '..planText(c),'plan')
        end
      end
      if c.ai and not c.requested and not c.manual then
        local plan,why=lane.strategy(c.lap,ctx.laps,c.number,c.record.stopCount,c.data,ctx.rate,s.safetyCarActive)
        if plan then
          local w=s.weekend and s.weekend.weather
          if w and w.wet[1]>.30 then plan.compound='soft';why='wet_grip' end
          c.plan,c.requested=plan,true
          event(ctx,c,'strategy_'..why,planText(c))
          radio(ctx,c,planText(c),'plan')
        end
      end
      if c.requested then event(ctx,c,'approach',c.toEntry) end
    end
  end
  if not c.armed then return end
  if c.lap and c.lap>=ctx.laps and c.requested and not c.ai then
    c.requested=false
    radio(ctx,c,'Final lap · pit request closed','plan')
  end
  if not frame and (not station or station<tracker.length-1300 or station>tracker.length-590) then
    c.armed,c.considered,c.phase,c.toEntry=false,false,'TRACK',nil
    release(ctx,c,car)
    return
  end
  if c.requested then c.phase='APPROACH' end
  if frame then
    c.toEntry=lane.entry-c.s
    if frame.heading<.35 then
      c.armed,c.considered,c.phase,c.toEntry=false,false,'TRACK',nil
      release(ctx,c,car)
      return
    end
    if c.s>lane.entry+35 then
      if c.requested then event(ctx,c,'missed_entry',c.s) end
      if c.manual then c.requested=false;c.closedLap=c.lap end
      c.armed,c.considered,c.phase,c.toEntry=false,false,'TRACK',nil
      release(ctx,c,car)
      return
    end
    -- A booked car already aligned with the separated access road can
    -- start slowing sooner. Keep the original drive-through detection.
    local early=c.requested and c.s>=lane.entry-32 and abs(c.side)<2.75 and frame.heading>.9
    if early or (c.s>=lane.entry-8 and abs(c.side)<3.3 and frame.heading>.72) then
      enter(ctx,c,car)
      return
    end
  end
  if c.ai and c.requested then
    if frame and c.s>= -605 then
      command(ctx,c,car,{drive={}})
    else
      local dist=max(0,(c.toEntry or 0)-133)
      command(ctx,c,car,{cap=math.sqrt(22^2+10*dist)})
    end
  elseif c.control then release(ctx,c,car) end
end
local function updateCar(s,ctx,c,car,field,dt)
  local f=field[c.id]
  c.pose=f
  if f then c.s,c.side,c.speed=f.s,f.side,f.speed end
  if ctx.time>=c.readAt then
    queue(car,'read',ctx.run)
    c.readAt=ctx.time+(c.visit and 1 or 10)
  end
  if not c.visit then approach(s,ctx,c,car,f) end
  local v=c.visit
  if not v then return end
  if not f or c.s<min(lane.entry-18,v.entryM-10) or abs(c.side)>10 or (c.prev and abs(c.s-c.prev)>40) then
    v.aborted=true
    event(ctx,c,'lane_lost',c.s)
    c.task,c.toEntry=nil,nil
    c.phase,c.visit,c.armed,c.considered,c.prev,c.limit='TRACK',nil,false,false,nil,false
    release(ctx,c,car)
    return
  end
  c.prev=c.s
  c.limit=c.s<lane.limitOut
  local locked,stop,box=false,nil,nil
  local kmh=c.speed*3.6
  if c.s>=lane.limitIn and c.limit then
    if v.limitSamples==0 then
      v.firstLimitKmh,v.firstLimitM=kmh,c.s
      event(ctx,c,'limit_in',kmh)
    end
    if kmh>v.peakKmh then v.peakKmh,v.peakM=kmh,c.s end
    v.limitSamples=v.limitSamples+1
    if kmh>1 then
      v.movingSamples=(v.movingSamples or 0)+1
      v.meanMovingKmh=(v.meanMovingKmh or 0)+(kmh-(v.meanMovingKmh or 0))/v.movingSamples
    end
    v.overspeedSec=kmh>lane.limit+.5 and (v.overspeedSec or 0)+dt or 0
    v.longestOverspeedSec=max(v.longestOverspeedSec or 0,v.overspeedSec)
    if v.overspeedSec>.35 then sanction(ctx,c,'speeding') end
  end
  local inBox=lane.inBox(c.s,c.side,f.heading,c.box)
  if c.requested and not v.missed and c.s<c.box+32 then box=c.box end
  if c.phase=='RELEASE' and inBox then
    -- Continue the same measured interval instead of subtracting two
    -- large race timestamps on the frame the car is released.
    v.stationarySec=v.stationarySec+dt
    v.holdSec=v.stationarySec-v.serviceSec
  end
  if c.phase=='LANE' and c.requested then
    stop=c.box
    -- Never hold a stopped AI indefinitely if an obstructed entry missed
    -- the alignment window. An invalid stop cannot receive service.
    if c.ai and c.s>c.box-.55 and not inBox and c.speed<.22 then
      c.offMark=(c.offMark or 0)+dt
    else c.offMark=0 end
    if c.s>c.box+.48 or c.offMark>1.1 then
      v.missed=true
      c.phase,stop,box='EXIT',nil,nil
      event(ctx,c,'missed_box',c.s)
      radio(ctx,c,'Missed box · continue to exit','hold')
    elseif inBox and c.speed<.22 then
      locked=true
      work(ctx,c,car,dt)
    end
  elseif c.phase=='SERVICE' then
    if not inBox or c.speed>.5 then
      v.interrupted=true
      c.phase,c.task='EXIT',nil
      event(ctx,c,'service_interrupted',kmh)
    else
      locked=true
      work(ctx,c,car,dt)
    end
  end
  if c.phase=='RELEASE' then
    local clear,gaps=lane.clear(field,c.id,c.box,false)
    if not inBox then
      sanction(ctx,c,'unsafeRelease')
      c.phase='EXIT'
    elseif clear then
      v.releaseSec,v.releaseGaps=ctx.time,gaps
      c.phase,locked,stop='EXIT',false,nil
      event(ctx,c,'release',v.stationarySec)
      radio(ctx,c,v.confirmed and 'Service complete · clear to leave' or 'Check service readback · lane clear','clear')
    else
      locked=true
      if gaps.apronM then v.apronHoldM=gaps.apronM end
    end
  end
  if c.record.penaltySec>0 and c.s>0 and c.s<lane.limitOut then
    stop=42
    if abs(c.s-stop)<=3 and c.speed<.25 then
      locked=true
      c.phase='STOP_GO'
      c.record.penaltySec=max(0,c.record.penaltySec-dt)
      if c.record.penaltySec==0 then
        v.penaltyServed=true
        event(ctx,c,'penalty_served',c.s)
        c.phase='EXIT'
      end
    elseif c.s>stop+3 then stop=nil end
  end
  if c.s>=lane.limitOut then
    if not v.limitExitSec then
      v.limitExitSec=ctx.time
      event(ctx,c,'limit_exit',v.peakKmh)
    end
    local clear,gaps=lane.clear(field,c.id,lane.merge,true)
    if not v.mergeCommitted then
      c.phase=clear and 'CLEAR' or 'BLUE'
      if clear then c.blueAnnounced=false else c.mergeAnnounced=false end
      if not clear then stop=118 end
      if c.s>=122 then
        v.mergeCommitted=true
        v.mergeGaps=gaps
        if not clear then sanction(ctx,c,'unsafeRelease') end
        event(ctx,c,'merge_clear',clear)
      end
    end
    if c.s>=lane.exit then
      if c.manual then c.closedLap=v.lap end
      v.exitSec,v.exitM,v.exitGap=ctx.time,c.s,gaps
      event(ctx,c,'rejoin',gaps.rearM or 'open')
      c.phase,c.prev,c.visit,c.requested,c.armed,c.considered,c.limit='TRACK',nil,nil,false,false,false,false
      c.toEntry=nil
      release(ctx,c,car)
      return
    end
  end
  if c.phase=='BLUE' and not c.blueAnnounced then
    c.blueAnnounced=true
    radio(ctx,c,'Blue flag · wait for traffic','hold')
  elseif c.phase=='CLEAR' and not c.mergeAnnounced then
    c.mergeAnnounced=true
    radio(ctx,c,'Exit clear · merge left','clear')
  end
  local gap
  for id,o in pairs(field) do
    if id~=c.id and o.s>c.s and abs(o.side-c.side)<2.8 then gap=min(gap or math.huge,o.s-c.s) end
  end
  local axles=f.axles
  local support
  if locked and c.phase=='SERVICE' and v.tasks and v.stationarySec>=.8 and v.stationarySec<v.tasks.duration-.65 then
    support={key=v.key,elapsed=v.stationarySec,duration=v.tasks.duration}
  end
  command(ctx,c,car,{limit=c.limit,hold=locked,jack=support,drive=c.ai and {box=box,stop=stop,gap=gap,
    along=axles and axles.along,across=axles and axles.across,hold=locked} or nil})
end
function M.update(s,dt)
  local ctx=s.pits
  if not ctx or dt<=0 then return end
  ctx.time,ctx.clock=ctx.time+dt,ctx.clock+dt
  local player=ctx.player
  presentation.update(ctx)
  if ctx.clock<.05 then return end
  dt,ctx.clock=ctx.clock,0
  local field,cars={},{}
  for id,c in pairs(ctx.byId) do
    local car=be:getObjectByID(id)
    if car then
      cars[id]=car
      local direction=car:getDirectionVector()
      local at,side,heading=lane.project(car:getPosition(),direction)
      if at then
        local axles
        if c.visit and c.requested and math.abs(at-c.box)<31 then
          local ok,a=pcall(wheelFrame,car,direction)
          if ok and a then
            local s1,b1,h1=lane.project(a.at,direction)
            if s1 then at,side,heading,axles=s1,b1,h1,a end
          end
        end
        field[id]={s=at,side=side,heading=heading,direction=direction,axles=axles,z=car:getPosition().z,speed=car:getVelocity():length()}
      end
    else c.pose=nil end
  end
  for id,car in pairs(cars) do
    local c=ctx.byId[id]
    local timing=s.timingNode and s.timingNode.race
    local state=timing and timing.states and timing.states[id]
    if (s.script.retirements and s.script.retirements[id]) or (state and state.complete) then c.pose=nil;release(ctx,c,car)
    else
      c.setup=c.player and s.setup or nil
      updateCar(s,ctx,c,car,field,dt)
      if state then state.gt3PitPenaltySec=c.record.penaltySec end
    end
  end
  ctx.uiClock=ctx.uiClock+dt
  if player and ctx.uiClock>=(player.visit and .1 or .4) then
    ctx.uiClock=0
    local c=player
    local v=c.visit
    local current=max(schedule.current(s,c),(c.closedLap or 0)+1)
    local nextStop=schedule.nextStop(c.stops,current)
    local info={run=ctx.run,phase=c.phase,plan=nextStop or c.plan,box=c.number,requested=c.requested,ai=c.ai,
      pitStops=c.stops,lap=current,laps=ctx.laps,nextLap=nextStop and nextStop.lap,manual=c.manual,
      fuel=c.data.fuel,capacity=c.data.capacity,condition=c.data.condition,damage=c.data.damage,
      limit=c.limit,limitKmh=lane.limit,penalty=c.record.penaltySec,
      crew=ctx.time<(ctx.untilTime or 0) and ctx.message or nil,entry=c.toEntry}
    if v then
      info.kmh,info.distance,info.right=c.speed*3.6,c.box-c.s,c.side-lane.boxSide
      info.aligned=field[c.id]~=nil and lane.inBox(c.s,c.side,field[c.id].heading,c.box)
      info.task=c.task
      info.remaining=v.tasks and max(0,v.tasks.duration-v.stationarySec)
      info.stopGo=42-c.s
      info.exit=lane.limitOut-c.s
      info.limiter=c.data.limiter==true
      info.toLimit=lane.limitIn-c.s
      info.toMerge=118-c.s
      info.heading=c.pose and c.pose.heading
      if c.pose and c.pose.direction then
        info.yawDeg=yaw(c.s,c.pose.direction)
        info.jackM,info.jackOK=v.jackM,v.jackOK
      end
      info.missed,info.interrupted=v.missed,v.interrupted
      if v.tasks then
        info.tasks=v.tasks
        info.elapsed=v.serviceSec or v.stationarySec
        info.stationary=v.stationarySec
        info.hold=v.holdSec
        info.releaseAge=v.releaseSec and ctx.time-v.releaseSec
        info.fuelAdded=v.fuelAddedL
        info.fuelOK,info.tyresOK,info.repairOK=v.fuelOK,v.tyresOK,v.repairOK
      end
      info.confirmed=v.confirmed
    end
    guihooks.trigger('GT3PitState',info)
  end
end
function M.finish(s)
  local ctx=s.pits
  if not ctx then return end
  presentation.clear(ctx)
  for id,c in pairs(ctx.byId) do
    release(ctx,c,be:getObjectByID(id))
    event(ctx,c,'stop_count',c.record.stopCount)
  end
  local data=s.overhaulRun and s.overhaulRun.data
  if data and data.gates then
    local human=ctx.player and not ctx.player.ai and ctx.player.record
    if human then
      data.gates.P1={playerId=human.id,stopCount=human.stopCount,visits=human.visits,
        limitKmh=lane.limit,penaltySec=human.penaltySec}
    end
    local rows={}
    for _,row in ipairs(ctx.report.cars) do
      if row.ai then
        rows[#rows+1]={id=row.id,stopCount=row.stopCount,penaltySec=row.penaltySec}
      end
    end
    data.gates.P2={laps=ctx.laps,ai=rows,laneContacts=#ctx.report.contacts,unsafeReleases=ctx.report.unsafeReleases}
  end
  s.pits=nil
  s.pitRequested=false
  guihooks.trigger('GT3PitState',{})
end
return M
