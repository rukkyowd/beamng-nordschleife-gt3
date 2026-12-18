local R=require('gt3/weekendRules')
local W=require('gt3/gt3WeatherBridge')
local surface=require('gt3/nativeSurface650')
local trials=require('gt3/weekendTrials')
local M={}
local min,max,abs=math.min,math.max,math.abs
local profileFile='settings/gt3-weekend-v1.json'
local function read(file)
  local ok,value=pcall(jsonReadFile,file)
  if ok and type(value)=='table' then return value end
end
local function write(file,data)
  local ok,result=pcall(jsonWriteFile,file,data,false)
  if not ok or result==false then
    log('W','GT3-Series','car=0 t=0 value='..file..' reason=save_failed')
    return false
  end
  return true
end
local function profile(s)
  if not s.weekProfile then
    local p=read(profileFile) or {}
    p.options=R.options(p.options)
    p.career=p.career or {starts=0,wins=0,points=0,unlocked=1}
    p.replays=p.replays or {}
    s.weekProfile=p
  end
  return s.weekProfile
end
local function announce(s,tag,reason,value,id)
  local run=s.weekend
  local row={sec=run and run.time or 0,id=id or s.script.playerVehicleId,value=value,reason=reason}
  log('I','GT3-'..tag,string.format('car=%s t=%.2f value=%s reason=%s',tostring(row.id),row.sec,tostring(value),reason))
  if run and #run.report.events<1024 then run.report.events[#run.report.events+1]=row end
end
local function radio(message)
  local chief=extensions and extensions.gt3CrewChief
  if chief and chief.onPitCall then chief.onPitCall(message,'plan') end
end
function M.view(s)
  local p=profile(s)
  local series=p.series
  return {options=p.options,career=p.career,skill=p.skill or 1,replays=p.replays,
    message=s.weekNotice,round=series and series.round,rounds=series and series.rounds,
    standings=series and R.standings(series) or {},test=s.testMode}
end
function M.configure(s,action,format,classes,adaptive,record,weather,hour,minutes,rounds,drops,points,tier)
  if not s or s.phase~='GARAGE_WARMUP' or s.waiting then return end
  local p=profile(s)
  local o=R.options({format=format,classes=classes,adaptive=adaptive,record=record,
    weather=weather,hour=hour,minutes=minutes,rounds=rounds,drops=drops,points=points,tier=tier})
  if o.tier>p.career.unlocked then o.tier=p.career.unlocked end
  if o.format=='series' then
    if action=='new' or not p.series then
      p.series={round=0,rounds=o.rounds,drops=o.drops,points=o.points,classes=o.classes,drivers={}}
    else
      local a=p.series
      o.rounds,o.drops,o.points,o.classes=a.rounds,a.drops,a.points,a.classes
    end
  end
  if o.format=='career' then o.classes=o.tier>=3 end
  p.options=o
  s.weekNotice=write(profileFile,p) and 'Race options saved' or 'Save failed. Options apply to this session only.'
  s:broadcast()
end
local function chunkFile(id,n) return 'settings/gt3-replay-'..id..'-'..n..'.json' end
local columns={'id','x','y','z','kmh','throttle','brake','steering','gear','tempC','damage','lap','sector','flag','wet','lapSec','penalty','aero','engine','gearbox','suspension','lights'}
local function flush(r)
  if #r.buffer==0 or r.failed then return end
  local n=r.replay.chunks+1
  if not write(chunkFile(r.id,n),r.buffer) then r.failed=true;return end
  r.replay.chunks=n
  r.buffer={}
end
function M.replay(s,index,n,export)
  if not s or (s.phase~='GARAGE_WARMUP' and s.phase~='FINISHED') then return end
  local entry=profile(s).replays[tonumber(index)]
  if not entry or not tostring(entry.id):match('^[%w%-]+$') then return end
  if export then
    local lines={'seconds,weather,clock,'..table.concat(columns,',')}
    for i=1,entry.chunks do
      local data=read(chunkFile(entry.id,i))
      if not data then s.weekNotice='Missing replay segment';s:broadcast();return end
      for _,frame in ipairs(data) do
        for _,row in ipairs(frame.cars) do
          local line={frame.t,frame.weather,frame.hour}
          for j=1,#columns do line[#line+1]=row[j] or '' end
          lines[#lines+1]=table.concat(line,',')
        end
      end
    end
    local file='settings/gt3-telemetry-'..entry.id..'.csv'
    local ok,result=pcall(writeFile,file,table.concat(lines,'\n')..'\n')
    s.weekNotice=ok and result~=false and file or 'Export failed'
    s:broadcast()
    return
  end
  n=math.floor(tonumber(n) or 1)
  if n>=1 and n<=entry.chunks then
    guihooks.trigger('GT3ReplayChunk',{id=entry.id,n=n,frames=read(chunkFile(entry.id,n)) or {},columns=columns})
  end
end
function M.setup(s)
  if not s.overhaulRun or not s.routeLengthM then return end
  local p=profile(s)
  local o=R.options(p.options)
  local test=read('settings/gt3-overhaul-tests.json')
  if test and test.enabled==true and s.driverMode=='ai' then
    s.testMode=trials.valid(test.scenario) and test.scenario or ({flags='flags',weather='weather',damage='damage',engine='engine',gearbox='gearbox',penalties='penalties'})[test.scenario]
  else s.testMode=nil end
  if s.testMode=='a5_wet' then o.weather='rainy' end
  if s.testMode=='weather' then o.weather='cycle';o.minutes=12 end
  if s.testMode or s.eventFormat=='qualifying' then o.format='race' end
  local data=s.overhaulRun.data
  local report={settings=o,events={},samples={},laps={},cars={},scenario=s.testMode}
  data.weekend=report
  local r={time=0,age=0,report=report,options=o,cars={},id=data.runId,buffer={},skill=p.skill or 1,
    replay={id=data.runId,frames=0,chunks=0,drivers={},date=data.date},global='green'}
  s.weekend=r
  r.weather=W.new(o)
  data.backend,data.weatherMode=r.weather.backend,o.weather
  announce(s,'Weather',r.weather.backend=='mkdw' and 'mkdw_1.2.2' or 'internal',o.weather)
end
function M.green(s)
  local r=s.weekend
  if not r then return end
  for i,slot in ipairs(s.slots or {}) do
    local id=slot.id
    local player=id==s.script.playerVehicleId
    local roster=(s.script.vehicleRosterMap or {})[id] or {}
    local class=R.class(i,#s.slots,r.options.classes)
    local entry={id=id,class=class,slot=i,penalty=0,warnings=0,name=roster.driverName or tostring(id)}
    r.report.cars[#r.report.cars+1]=entry
    r.replay.drivers[#r.replay.drivers+1]={id=id,name=entry.name,class=class,player=player}
    r.cars[id]={id=id,player=player,class=class,info=entry,penalty=0,raw={},lap=1,dirty=false,flag='green',level=R.levels()}
    if s.pits and s.pits.byId[id] then s.pits.byId[id].record.raceClass=class end
    announce(s,'Class','mixed_grid',class,id)
  end
  r.started=true
  announce(s,'Flag','rolling_start','green')
end
function M.reply(s,id,data)
  local r=s and s.weekend
  local c=r and r.cars[id]
  if not c or not data or (c.raw.t or -1)>=data.t then return end
  c.raw=data
  c.base=min(c.base or data.impact,data.impact)
  local damage=max(0,data.impact-c.base)
  c.level=R.levels({impact=damage,aero=data.aero,engine=data.engine,gearbox=data.gearbox})
  if c.injected then c.level=R.levels(c.injected) end
  local loss=R.loss(c.level)
  c.info.damage=c.level
  if abs(loss-(c.prevLoss or 0))>.015 then
    c.dirty=true;c.prevLoss=loss
    announce(s,'Damage','pace_loss_factor',loss,id)
  end
end
local function penalty(s,c,kind,seconds)
  c.dirty=true
  c.penalty=c.penalty+seconds
  c.info.penalty=c.penalty
  announce(s,'Penalty',kind,seconds,c.id)
  if c.player then radio(seconds>0 and (kind..' +'..seconds..' s') or 'Track limits warning') end
end
function M.contact(s,a,b)
  local r=s.weekend
  if not r or not r.started then return end
  local x,y=r.cars[a],r.cars[b]
  if not x or not y then return end
  x.dirty,y.dirty=true,true
  local offender=R.fault(x.last,y.last)
  local c=offender and r.cars[offender]
  if c and r.time>(c.cooldown or 0) then
    c.cooldown=r.time+8
    penalty(s,c,'rear_contact',5)
  else announce(s,'Penalty','contact_review',b,a) end
end
function M.classify(s,vehicles)
  local r=s and s.weekend
  if not r then return end
  local counts={}
  for _,v in ipairs(vehicles) do
    local c=r.cars[v.id]
    if c then
      counts[c.class]=(counts[c.class] or 0)+1
      v.raceClass,v.classPos,v.weekFlag=c.class,counts[c.class],c.flag
      v.damageLoss=R.loss(c.level)
      v.blueFlag=c.flag=='blue' or v.blueFlag
    end
  end
end
local function lap(s,r,c,v)
  if (v.lap or 1)>c.lap or (v.finished and not c.done) then
    local clean=not c.dirty and not v.inPit and not v.dnf and not v.invalidLap
    local sec=v.lastLap
    r.report.laps[#r.report.laps+1]={id=c.id,lap=c.lap,sec=sec,clean=clean,skill=r.skill,damage=R.loss(c.level)}
    if clean and type(sec)=='number' and sec>0 then c.cleanTime=sec;c.cleanLap=c.lap end
    c.done=v.finished;c.lap=v.lap;c.dirty=false
  end
  if v.inPit or v.dnf or v.invalidLap then c.dirty=true end
end
local function adapt(s,r)
  if not r.options.adaptive or s.driverMode=='ai' or s.testMode then return end
  local user=r.cars[s.script.playerVehicleId]
  if not user or not user.cleanLap or user.cleanLap==r.adapted then return end
  local laps={}
  for _,c in pairs(r.cars) do
    if not c.player and c.class==user.class and c.cleanLap==user.cleanLap then laps[#laps+1]=c.cleanTime end
  end
  if #laps==0 then return end
  table.sort(laps)
  local ai=laps[math.ceil(#laps*.5)]
  r.skill=R.adapt(r.skill,user.cleanTime,ai)
  r.adapted=user.cleanLap
  announce(s,'Series','clean_lap_skill',r.skill)
end
local function scenario(s,r)
  local mode,t=s.testMode,r.time
  if not mode then return end
  local c=r.cars[s.script.playerVehicleId]
  if not c then return end
  if mode=='flags' then
    r.global=t>=80 and t<86 and 'red' or t>=45 and t<65 and 'fcy' or 'green'
    c.testBlue=t>=28 and t<40
    c.testYellow=t>=10 and t<25
  elseif mode=='penalties' then
    local step=math.floor(t/15)
    if step>0 and step<=4 and step~=r.testStep then
      r.testStep=step
      penalty(s,c,({'track_limits','pit_speeding','unsafe_release','rear_contact'})[step],({5,10,10,5})[step])
    end
  end
end
local function trialDamage(s,c)
  local mode=s.testMode
  if (mode=='damage' or mode=='engine' or mode=='gearbox') and c.stage~=c.lap then
    c.stage=c.lap
    local a=mode=='damage' and ({0,.1,.25,.5,0})[c.lap] or 0
    local level=c.lap>=2 and .35 or 0
    c.injected={aero=a,engine=mode=='engine' and level or 0,gearbox=mode=='gearbox' and level or 0}
    c.level=R.levels(c.injected)
    announce(s,'Test','damage_lap',c.lap)
  end
end
local function track(s,r,v,c,dt)
  local timer=s.script.timing and s.script.timing[v.id]
  if timer and timer.invalidLap then c.dirty=true end
  local pit=s.pits and s.pits.byId[v.id]
  local visit=pit and pit.visit
  local excluded=v.inPit or v.finished or v.dnf or visit or (pit and pit.requested and pit.phase=='APPROACH')
  if visit and visit.confirmed and visit.tasks and visit.tasks.repair and visit.repairOK and c.repaired~=visit.key then
    c.repaired=visit.key;c.injected=nil;c.level=R.levels();c.base=c.raw.impact or 0
    announce(s,'Damage','repair_confirmed',visit.key,v.id)
  end
  local side=0
  if not excluded and surface.profile and v.speed>25 then
    local row=surface.project({x=v.x,y=v.y,z=v.z})
    if row and not row.junction and row.roadLow and row.roadHigh then
      side=(v.x-row.center[1])*row.left[1]+(v.y-row.center[2])*row.left[2]
      v.side=side
      local off=side>row.roadHigh+1.15+(row.exitKerbLeftM or 0) or side<row.roadLow-1.15-(row.exitKerbRightM or 0)
      c.off=off
      local seconds=R.limits(c,off,dt)
      if off then c.dirty=true end
      if seconds then
        c.info.warnings=c.warnings
        penalty(s,c,'track_limits',seconds)
      end
    else R.limits(c,false,dt) end
  else R.limits(c,false,dt) end
  local sector=min(3,1+math.floor((v.lapFrac or 0)*3))
  local w=r.weather
  local wet=abs(side)<1.7 and w.line[sector] or w.wet[sector]
  local loss=R.loss(c.level)
  local auto=w.minutes>0 or w.mode~='fixed'
  local night=w.brightness<.32
  local scale=1-wet*.28-(night and .035 or 0)
  local adaptive=r.options.adaptive and s.driverMode~='ai' and not c.player and r.skill or 1
  local cup=c.class=='Cup'
  local q={t=r.time,grip=(1-.22*wet)*(1-.12*c.level.suspension-.10*c.level.aero*min(1,(v.speed/220)^2)),condition=max(.55,scale*(1-c.level.aero*.17-c.level.suspension*.1)),
    power=(cup and .84 or 1)*(1-.32*c.level.engine-.16*c.level.gearbox),
    pace=(cup and .945 or 1)*adaptive*(1-loss)*(night and .975 or 1),
    flag=c.flag,lights=w.lights,autoLight=auto,gearbox=c.level.gearbox}
  if c.exercise then
    q.testSteer=c.exercise.steer
    q.pace=q.pace*(c.exercise.pace or 1)
  end
  local vehicle=be:getObjectByID(v.id)
  if vehicle and not v.dnf then
    vehicle:queueLuaCommand(string.format("require('gt3/weekendCar').sample(%d,%s)",s.token,serialize(q)))
  end
  c.info.grip=q.grip
  c.info.lights=c.raw.lights
  if c.player then
    r.live={flag=c.flag,global=r.global,wet=w.wet,line=w.line,event=w.event,nextEvent=w.nextEvent,eta=w.forecast,
      hour=w.minutes>0 and w.hour or nil,temp=w.minutes>0 and w.temp or nil,lights=w.lights,
      penalty=c.penalty+(pit and pit.record.penaltySec or 0),warnings=c.warnings or 0,
      damage=loss,class=c.class,rank=v.classPos,skill=adaptive,sector=sector,backend=w.backend,scenario=s.testMode}
  end
  return wet
end
local function row(v,c,wet)
  local d=c.raw
  return {v.id,v.x,v.y,v.z,v.speed,d.gas or '',d.brake or '',d.steer or '',d.gear or '',d.temp or '',
    d.impact or '',v.lap or 0,v.currentSector or 0,c.flag,wet,v.lapElapsed or 0,v.pitPenaltySec or 0,
    c.level.aero,c.level.engine,c.level.gearbox,c.level.suspension,d.lights or ''}
end
local function blue(r,v,c,rows,length)
  if c.testBlue then return true end
  if v.inPit or v.finished or v.dnf then return false end
  for _,other in ipairs(rows) do
    local peer=r.cars[other.id]
    if peer and other.id~=v.id and not other.dnf and not other.finished and not other.inPit then
      local gap=(v.progress-other.progress)%length
      if gap>5 and gap<85 and other.speed>v.speed+4 and
        ((other.progress-v.progress)>length*.75 or (c.class=='Cup' and peer.class=='GT3')) then return true end
    end
  end
  return false
end
function M.update(s,dt)
  local r=s.weekend
  if not r or not r.started or s.phase~='RACING' or dt<=0 then return end
  r.age=r.age+dt
  if r.age<.5 then return end
  local step=r.age;r.age=0;r.time=r.time+step
  local state=s.script:getRaceState()
  if not state or not state.vehicles then return end
  local rows=state.vehicles
  local w=r.weather
  W.update(w,step,r.time)
  if s.overhaulRun then s.overhaulRun.data.backend=w.backend end
  if w.event~=r.current then
    announce(s,'Weather','event',w.event)
    if r.current then radio(w.event=='cloudy' and 'Track drying' or 'Weather · '..w.event) end
    r.current=w.event;r.called=nil
  end
  if w.forecast and w.forecast<=180 and w.nextEvent~=r.called then
    r.called=w.nextEvent;radio(w.nextEvent..' in '..math.ceil(w.forecast/60)..' min')
  end
  local stopped=0
  for _,v in ipairs(rows) do
    local c=r.cars[v.id]
    if c then
      local pit=s.pits and s.pits.byId[v.id]
      c.stationary=not v.inPit and not (pit and pit.visit) and not v.dnf and not v.finished and v.speed<4 and (c.stationary or 0)+step or 0
      if c.stationary>5 and r.time>20 then stopped=stopped+1 end
    end
  end
  -- Multiple stranded cars trigger neutralisation. A blocked course is
  -- released under caution first so that recovered cars can move again.
  if stopped>=2 and r.time>(r.cooldown or 0) and not r.untilTime then
    r.untilTime=r.time+20;r.redUntil=stopped>=3 and r.time+6 or nil
  end
  if r.untilTime and r.time>=r.untilTime then r.untilTime=nil;r.cooldown=r.time+30 end
  r.global=r.redUntil and r.time<r.redUntil and 'red' or r.untilTime and 'fcy' or 'green'
  scenario(s,r)
  if s.testMode then trials.update(s,r,rows,announce) end
  s.safetyCarActive=r.global~='green'
  local control=extensions and extensions.gt3RaceControl
  local yellow=control and control.getLocalYellowSector and control.getLocalYellowSector()
  local frame={t=r.time,weather=w.event,hour=w.minutes>0 and w.hour or '',cars={}}
  for _,v in ipairs(rows) do
    local c=r.cars[v.id]
    if c then
      local position=control and control.getLocalYellowPosition and control.getLocalYellowPosition()
      local fraction=v.lapFrac or 0
      local distance=position and ((position-fraction+.5)%1-.5)*s.routeLengthM
      local warning=yellow and ((distance and distance>=-60 and distance<=600)
        or (not distance and yellow==min(3,1+math.floor(fraction*3))))
      local localYellow=not v.inPit and (c.testYellow or warning)
      local flag=R.flag(r.global,localYellow,blue(r,v,c,rows,s.routeLengthM or 25368),v.finished)
      if c.flag~=flag then
        announce(s,'Flag','race_control',flag,v.id)
        if c.player then radio('Flag · '..flag) end
        c.flag=flag
      end
      if flag=='red' or flag=='fcy' or flag=='yellow' then c.dirty=true end
      lap(s,r,c,v)
      if c.player and s.testMode then trialDamage(s,c) end
      local wet=track(s,r,v,c,step)
      if r.options.record and not r.failed then frame.cars[#frame.cars+1]=row(v,c,wet) end
      c.last=v
    end
  end
  adapt(s,r)
  if r.live then
    r.live.skill=r.skill
    guihooks.trigger('GT3WeekendLive',r.live)
  end
  if r.time>=(r.nextSample or 0) then
    r.nextSample=r.time+5
    local controls={}
    for _,v in ipairs(rows) do
      local car=r.cars[v.id]
      if car then controls[#controls+1]={id=v.id,grip=car.info.grip,lights=car.info.lights} end
    end
    r.report.samples[#r.report.samples+1]={controls=controls,sec=r.time,event=w.event,backend=w.backend,drops=w.drops,
      clock=w.minutes>0 and w.hour or nil,temp=w.temp,light=w.brightness,lights=w.lights,
      wet={w.wet[1],w.wet[2],w.wet[3]},line={w.line[1],w.line[2],w.line[3]},skill=r.skill,flag=r.global}
  end
  if #frame.cars>0 then
    r.buffer[#r.buffer+1]=frame;r.replay.frames=r.replay.frames+1
    if #r.buffer>=120 then flush(r) end
  end
end
function M.close(s,complete)
  local r=s.weekend
  if not r then return end
  local p=profile(s)
  for id,c in pairs(r.cars) do
    local car=be:getObjectByID(id)
    if car then car:queueLuaCommand("require('gt3/weekendCar').clear()") end
  end
  W.close(r.weather)
  guihooks.trigger('GT3WeekendLive',{})
  if complete and r.started and s.finishedState then
    local rows=s.finishedState.vehicles or {}
    M.classify(s,rows)
    for _,v in ipairs(rows) do
      local c=r.cars[v.id]
      if c then
        lap(s,r,c,v)
        c.info.classPos=v.classPos
        if v.finished then announce(s,'Flag','finish','chequered',v.id) end
      end
    end
    if not s.testMode and s.eventFormat~='qualifying' and s.driverMode~='ai' then
      if R.score(p,r.options,r.id,rows) then announce(s,'Series','classified',r.options.format) end
      if r.options.adaptive then p.skill=r.skill end
    end
  end
  if r.replay.frames>0 then
    flush(r)
    if not r.failed then
      table.insert(p.replays,1,r.replay)
      r.report.replay=r.replay
    end
  end
  if r.report.trial and r.report.trial.state=='active' then
    r.report.trial.state='interrupted'
  end
  if r.started then
    r.report.saved=write(profileFile,p)
    r.report.standings=p.series and R.standings(p.series) or nil
    r.report.career=p.career
  end
  s.weekend=nil;s.safetyCarActive=false
end
return M
