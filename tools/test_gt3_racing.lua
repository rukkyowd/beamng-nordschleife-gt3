local planner=require('gt3/racePlanner')
local calibration=require('gt3/raceProfiles')
local p=calibration.resolve(1)
local function circle(radius,count)
 local model={stationSamples={}}
 for i=0,count-1 do
  local a=2*math.pi*i/count
  model.stationSamples[#model.stationSamples+1]={position={x=radius*math.cos(a),y=radius*math.sin(a),z=0},normal={x=0,y=0,z=1},widthEstimate=10}
 end
 return assert(planner.build(model))
end
local track=circle(300,200);local s=track.samples[1];local pr={index=1,along=0,sample=s}
assert(math.abs(s.kappa-1/300)<0.00001)
assert(math.abs(s.left.z)<1e-6)
assert(math.abs(planner.delta(track,track.length-3,2)-5)<0.01)
assert(planner.cornerSpeed(s,p)>planner.cornerSpeed(s,calibration.resolve(1,{aeroFrictionCoef=0})))
local flat=planner.plan(track,pr,20,p,{})
assert(flat.zone=='flat_out' and flat.throttle==1 and flat.brake==0)
local lift=planner.plan(track,pr,95,p,{})
assert(lift.zone=='lift' and lift.brake==0 and lift.throttle>=0.75 and lift.throttle<=0.85)
assert(math.abs(lift.friction-(p.tireMu+p.aeroFrictionCoef*95*95))<1e-8)
local over=planner.plan(track,pr,110,p,{})
assert(over.zone=='threshold_brake' and over.brake==1)
local crest={normal={z=1},left={z=0},grade=0,kappa=1/300,verticalKappa=-0.008}
assert(planner.cornerSpeed(crest,p)<planner.cornerSpeed(s,p))
local straight={normal={z=1},left={z=0},grade=0,kappa=0,verticalKappa=0}
assert(planner.cornerSpeed(straight,p)>p.maxSpeed-0.01,'straight/singular denominator finite')
assert(not calibration.validate({risk=1.7}),'removed risk rejected')
assert(not calibration.validate({tireMu=0/0}))
assert(not calibration.validate({tireMu=math.huge}))
assert(not calibration.validate({tireMu=100}))
assert(calibration.resolve(1).tireMu==calibration.resolve(5).tireMu,'no profiles')
-- Controlled spatial fixture: all bends are real planner inputs, without authored zone flags.
local t=circle(300,200)
for _,n in ipairs(t.samples) do n.kappa=0;n.effectiveKappa=0;n.verticalKappa=0;n.radius=1e9 end
for i=12,18 do t.samples[i].kappa=0.025;t.samples[i].effectiveKappa=0.025;t.samples[i].radius=40 end
local braking=planner.plan(t,{index=1,along=0,sample=t.samples[1]},75,p,{})
assert(braking.zone=='threshold_brake','future hairpin cannot be hidden by straight')
local far=planner.plan(t,{index=1,along=0,sample=t.samples[1]},30,p,{})
assert(far.zone=='flat_out','full throttle before braking marker')
local ego={id=1,pr={station=100,lateral=0,sample=straight},speed=40,progress=40,lateralSpeed=0,halfWidth=1,halfLength=2.3}
local other={id=2,pr={station=112,lateral=0,sample=straight},speed=0,progress=0,lateralSpeed=0,halfWidth=1,halfLength=2.3}
assert(planner.traffic(ego,{other},track,p).emergency,'stopped car')
other.pr.station=100;other.pr.lateral=3;other.progress=40
assert(not planner.traffic(ego,{other},track,p).emergency,'parallel clearance')
assert(planner.traffic(ego,{other},track,p).mode=='side_by_side')
other.lateralSpeed=-3
assert(planner.traffic(ego,{other},track,p).emergency,'lateral convergence')
other.pr.station=130;other.pr.lateral=0;other.lateralSpeed=0
assert(planner.traffic(ego,{other},track,p).mode=='draft')
other.pr.station=120;other.progress=38
assert(planner.traffic(ego,{other},track,p).mode=='pass_prepare')
local rearCar={id=3,pr={station=85,lateral=0,sample=straight},speed=45,progress=45,lateralSpeed=0,halfWidth=1,halfLength=2.3}
local egoFast={id=1,pr={station=100,lateral=0,sample=straight},speed=55,progress=55,lateralSpeed=0,halfWidth=1,halfLength=2.3}
assert(planner.traffic(egoFast,{rearCar},track,p).rearAttacker)
local steeringTracker=require('gt3/steeringTracker')
local steerState=steeringTracker.createState()
local s1=track.samples[1]
local egoCentered={
 pos={x=s1.pos.x,y=s1.pos.y,z=s1.pos.z},
 frontPos={x=s1.pos.x+s1.tangent.x*1.6,y=s1.pos.y+s1.tangent.y*1.6,z=s1.pos.z},
 dirVec={x=s1.tangent.x,y=s1.tangent.y,z=s1.tangent.z},
 rightVec={x=-s1.left.x,y=-s1.left.y,z=0},
 yawRate=-40*s1.kappa,speed=40
}
local cmd,tele=steeringTracker.step(track,steerState,egoCentered,{desiredLineOffsetM=0},p,0.02)
assert(tele.status=='tracking')
assert(tele.deltaFF<0,'left turn commands negative steer angle feedforward')
local egoLeft={
 pos={x=s1.pos.x+s1.left.x*2,y=s1.pos.y+s1.left.y*2,z=s1.pos.z},
 frontPos={x=s1.pos.x+s1.left.x*2+s1.tangent.x*1.6,y=s1.pos.y+s1.left.y*2+s1.tangent.y*1.6,z=s1.pos.z},
 dirVec={x=s1.tangent.x,y=s1.tangent.y,z=s1.tangent.z},
 rightVec={x=-s1.left.x,y=-s1.left.y,z=0},
 yawRate=0,speed=40
}
steeringTracker.resetState(steerState)
local cmdR,teleR=steeringTracker.step(track,steerState,egoLeft,{desiredLineOffsetM=0},p,0.02)
assert(teleR.eRight>0,'target line is to the right of vehicle')
assert(teleR.deltaCross>0,'Stanley cross track commands steer right')
print('PASS geometry, physical calibration, nominal sweeper, braking horizon, swept traffic, and standalone steering tracker')
_testCircle=track
