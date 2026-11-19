local T=require('gt3/raceTrajectory')
local B=require('gt3/racePlanner')
local P=require('gt3/raceProfiles').resolve(1)
local function circle(r,sign,width)
 local m={stationSamples={}}
 local count=math.max(360,math.ceil(2*math.pi*r/30))
 for i=0,count-1 do local a=sign*i*2*math.pi/count
  m.stationSamples[#m.stationSamples+1]={position={x=r*math.cos(a),y=r*math.sin(a),z=0},normal={x=0,y=0,z=1},widthEstimate=width or 12}
 end
 return assert(B.build(m))
end
local function ego(track,index,speed,offset)
 local s=track.samples[index or 1];offset=offset or 0;speed=speed or 30
 local pos={x=s.pos.x+s.left.x*offset,y=s.pos.y+s.left.y*offset,z=s.pos.z}
 return {id=1,pos=pos,pr=B.project(track,pos),speed=speed,progress=speed,lateralSpeed=0,halfWidth=1,halfLength=2.3,
  dir=s.tangent,left=s.left,slipAngle=0,yawRate=speed*s.kappa,lateralAccel=speed*speed*math.abs(s.kappa)}
end
local function other(e,ds,lat,speed,id)
 return {id=id or 2,pr={station=e.pr.station+ds,lateral=lat,height=0,sample=e.pr.sample},
 speed=speed,progress=speed,lateralSpeed=0,halfWidth=1,halfLength=2.3}
end
local function traffic() return {wake=0,speedLimit=P.maxSpeed} end
local left,right=circle(100,1),circle(100,-1)
for _,track in ipairs({left,right}) do
 local e=ego(track,1,25,0)
 local path=T.path(track,e,{target=0},P)
 assert(math.abs(math.abs(path[10].sample.kappa)-0.01)<0.00015,'actual circle curvature')
 local mem=T.newState();local steer=T.steer(path,mem,e,P,0.1)
 assert(steer*track.samples[1].kappa<0,'mirrored steering direction')
 local measured={}
 for _,offset in ipairs({-3,3}) do
  local car=ego(track,1,25,offset)
  local pp=T.path(track,car,{target=offset},P)
  measured[offset]=T.envelope(pp,car,traffic(),P,{})
 end
 -- Equal surface penalty: smaller inside radius must be slower, not assumed outside.
 if track==left then assert(measured[3]<measured[-3]) else assert(measured[-3]<measured[3]) end
end
local straight=circle(10000,1,12);local e=ego(straight,1,40,0)
local p0=T.path(straight,e,{target=0},P);local p1=T.path(straight,e,{target=4},P)
local peak0,peak1=0,0
for i=2,#p1-1 do peak0=math.max(peak0,math.abs(p0[i].sample.kappa));peak1=math.max(peak1,math.abs(p1[i].sample.kappa)) end
assert(peak1>peak0*2,'lane transition curvature enters physical ceiling')
local clean=T.path(left,ego(left,1,25,0),{target=0},P)
local dirty=T.path(left,ego(left,1,25,-3),{target=-3},P)
assert(dirty[1].surface<clean[1].surface,'off-line grip model')
local normal=T.envelope(clean,ego(left),traffic(),P,{})
local damaged=T.envelope(clean,ego(left),traffic(),P,{grip=0.6,maxSpeed=22,aero=0.5})
assert(damaged<normal and damaged<=22,'damage limits actual target')
local light=T.envelope(clean,ego(left),traffic(),P,{massRatio=1})
local heavy=T.envelope(clean,ego(left),traffic(),P,{massRatio=1.1})
assert(heavy<light,'fuel mass reduces aero/brake acceleration')
local queue={other(e,25,0,38),other(e,50,0,10,3),other(e,75,0,0,4)}
local single=T.traffic(straight,e,{queue[1]},P)
local multi=T.traffic(straight,e,queue,P)
assert(multi.speedLimit<single.speedLimit,'look through queue to slowing traffic')
local side=other(e,0,3,40)
local radar=T.traffic(straight,e,{side},P)
assert(radar.side and not radar.emergency and radar.hi<=0.3+1e-9,'parallel footprint plus cushion')
side.lateralSpeed=-4
assert(T.traffic(straight,e,{side},P).emergency,'converging side car TTC')
local blocked=T.traffic(straight,e,{other(e,0,1,40),other(e,0,-1,40,3)},P)
assert(blocked.blocked,'two-sided squeeze has no feasible lane')
local hold=T.step(straight,T.newState(),e,{other(e,0,1,40),other(e,0,-1,40,3)},P,0.1,true,{})
assert(hold.brake==1 and hold.throttle==0,'infeasible lane brakes instead of clamp inversion')
local st=T.newState();local spin=ego(left,1,20,0);spin.slipAngle=2
local plan=T.step(left,st,spin,{},P,0.1,true,{})
assert(plan.recovery=='spin_hold' and plan.brake==1 and plan.throttle==0 and plan.steering==0)
local off=ego(left,1,0,7);st=T.newState()
for i=1,30 do plan=T.step(left,st,off,{},P,0.1,false,{}) end
assert(plan.recovery=='rejoin_wait' and plan.brake==1,'stale empty radar is never a rejoin gap')
local incoming=other(off,-50,0,40)
for i=1,20 do plan=T.step(left,st,off,{incoming},P,0.1,true,{}) end
assert(plan.recovery=='rejoin_wait','rear traffic blocks rejoin')
for i=1,15 do plan=T.step(left,st,off,{},P,0.1,true,{}) end
assert(plan.recovery=='rejoining' and plan.brakeEnvelope<=6,'fresh stable gap permits slow rejoin')
local rejoinPath=T.path(left,off,{target=4.4,recovery='rejoining'},P)
for i=2,#rejoinPath do
 assert(math.abs(rejoinPath[i].offset-rejoinPath[i-1].offset)/5<math.tan(math.rad(10)),'shallow merge')
end
local rear=other(e,-15,0,50);st=T.newState();e.lap=0;rear.lap=1
plan=T.step(straight,st,e,{rear},P,0.1,true,{})
assert(plan.racecraft=='blue_flag' and math.abs(plan.desiredLineOffsetM-e.pr.lateral)<0.01)
rear.lap=nil;st=T.newState();plan=T.step(straight,st,e,{rear},P,0.1,true,{})
assert(plan.racecraft~='blue_flag','closing speed alone is not a lap signal')
local draft=T.step(straight,T.newState(),e,{other(e,45,0,40)},P,0.1,true,{})
assert(draft.racecraft=='draft','straight wake alignment')
local attack=T.step(straight,T.newState(),e,{other(e,25,0,38)},P,0.1,true,{})
assert(attack.racecraft=='pass_prepare' and math.abs(attack.desiredLineOffsetM)>2,'feasible overtake preparation')
local bend=ego(left,1,20,0)
local defense=T.newState()
local defensive=T.step(left,defense,bend,{other(bend,-40,0,22)},P,0.1,true,{})
assert(defensive.racecraft=='defend','single pre-braking defense')
defense.brake=0.6;local line=defense.target
local locked=T.step(left,defense,bend,{},P,0.1,true,{})
assert(locked.racecraft=='defend' and locked.desiredLineOffsetM==line,'no defensive move under braking')
local cut=T.step(left,T.newState(),bend,{other(bend,25,-2,20)},P,0.1,true,{})
assert(cut.racecraft=='cutback','late inside line against wide opponent')
local hazard=T.step(straight,T.newState(),e,{other(e,12,0,0)},P,0.1,true,{})
assert(hazard.brake>0 and hazard.throttle==0,'stationary obstruction brakes')
local moving=other(e,15,0,30);moving.spinning=true
local yellow=T.step(straight,T.newState(),e,{moving},P,0.1,true,{})
assert(yellow.racecraft=='hazard_stop' or yellow.racecraft=='hazard_avoid','spinning vehicle recognized as hazard')
local curveEgo=ego(left,1,30,-3);local inside=other(curveEgo,1,0,60)
st=T.newState();st.target=-3
plan=T.step(left,st,curveEgo,{inside},P,0.1,true,{})
assert(plan.racecraft=='concede' and plan.desiredLineOffsetM<inside.pr.lateral,'outside concession holds its lane')
local over=ego(left,1,80,0);over.lateralAccel=4
plan=T.step(left,T.newState(),over,{},P,0.1,true,{})
assert(plan.throttle==0 and plan.brake>0,'hard physical ceiling wins over maintenance throttle')
local lower=T.newState();local higher=T.newState()
over.lateralAccel=2;local low=T.step(left,lower,over,{},P,0.1,true,{})
over.lateralAccel=14;local high=T.step(left,higher,over,{},P,0.1,true,{})
assert(high.brake<=low.brake,'trail pressure leaves lateral grip budget')
local catchEgo=ego(left,1,20,0);catchEgo.slipAngle=0.3;catchEgo.yawRate=1.2
plan=T.step(left,T.newState(),catchEgo,{},P,0.1,true,{})
assert(plan.yawCatch and plan.throttle<=0.45,'yaw and slip reserve')
local st2=T.newState();st2.throttle=1;catchEgo.rough=true
plan=T.step(left,st2,catchEgo,{},P,0.1,true,{})
assert(plan.throttle<=0.65,'unloaded/curb reserve')
-- Future geometric hairpin imposes braking well before the turn; no authored speed table.
local future=T.path(straight,e,{target=0},P)
for i=18,23 do future[i].sample.kappa=0.05;future[i].sample.effectiveKappa=0.05 end
local limited=T.envelope(future,e,traffic(),P,{})
assert(limited<70,'future tight turn bounds present speed')
-- Closed-loop bicycle smoke, using the actual executed path/controller, both directions.
for _,track in ipairs({left,right}) do
 local car=ego(track,1,22,0);local yaw=math.atan2(car.dir.y,car.dir.x);local mem=T.newState();local worst=0
 for tick=1,1000 do
  car.pr=B.project(track,car.pos,car.pr.index);car.progress=car.speed;car.lateralSpeed=0
  local out=T.step(track,mem,car,{},P,0.02,true,{})
  car.yawRate=-car.speed/P.wheelbase*math.tan(out.steering*P.maxSteerAngle)
  yaw=yaw+car.yawRate*0.02
  car.dir={x=math.cos(yaw),y=math.sin(yaw),z=0};car.left={x=-math.sin(yaw),y=math.cos(yaw),z=0}
  car.pos.x=car.pos.x+car.dir.x*car.speed*0.02;car.pos.y=car.pos.y+car.dir.y*car.speed*0.02
  worst=math.max(worst,math.abs(car.pr.lateral))
  assert(math.abs(out.steering)<=1 and out.throttle>=0 and out.brake<=1)
 end
 assert(worst<5,'kinematic tracking stays inside ribbon: '..worst)
end
print('PASS executed geometry, mirrored tracking, dynamic speed, queue/overlap, spin, rejoin, concession, blue flags, grip and damage')
