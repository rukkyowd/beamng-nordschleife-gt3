"""Attacking thresholds and one early defensive cover, without reactive blocking."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path=.....'/lua/common/?.lua;'..package.path",Path(__file__).resolve().parents[1].as_posix())
lua.globals().policy=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeRacecraft.lua').read_text())
lua.execute('''
local p={gt3RaceEnabled=true,gt3RacecraftAttack=false,gt3RacecraftDefend=true,gt3RoadEdgeClearance=.5}
local plan={planCount=4}
for i=1,4 do plan[i]={posOrig={x=i*25,y=i>2 and 10 or 0,z=0},length=25,halfWidth=4,lateralXnorm=0,normal={x=0,y=1,z=0}} end
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},speed=30,width=2.2,length=4.5}
local rear={pos={x=-8,y=0,z=0},vel={x=35,y=0,z=0},width=2.2,length=4.5}
local target
policy.reset()
for i=1,75 do target=policy.update(plan,ego,p,{rear},1/60) end
assert(target>1.8 and target<=2.4 and policy.state.mode=='cover_inside')
local before=target
for i=1,90 do target=policy.update(plan,ego,p,{},1/60) end
assert(target==before,'defense stays locked during cooldown')
ego.pos.y=before
rear.pos.x=0;rear.pos.y=-2
plan[3].posOrig.y=-10
for i=1,75 do target=policy.update(plan,ego,p,{rear},1/60) end
assert(target==before and policy.state.mode=='hold_lane','hold existing lane when opponent overlaps, never switch to the new inside')
policy.reset();ego.pos.y=0;assert(policy.update(plan,ego,p,{rear},.1)==0 and policy.side==nil,'hold current neutral lane, no fresh defensive block beside overlapping car')
rear.pos.y=4;policy.update(plan,ego,p,{rear},.1);assert(policy.state.mode=='hold_lane','clearance margin retains passing path before full lateral separation')
rear.pos.y=6;policy.update(plan,ego,p,{rear},.1);assert(policy.state.mode~='hold_lane','distant adjacent vehicle does not hold lane forever')
rear.pos.y=0
rear.pos.x=-4.4;rear.pos.y=0
assert(policy.update(plan,ego,p,{rear},.1)==0 and policy.side==nil,'retain current lane without late blocking move at one car length')
rear.pos.x=-25
for i=1,60 do policy.update(plan,ego,p,{rear},1/60) end
assert(policy.side==nil,'distant closing car cannot initiate defense')
rear.pos.x=-8
policy.reset()
rear.pos.x=0;rear.pos.y=2;policy.update(plan,ego,p,{rear},.1)
rear.pos.x=-8;rear.pos.y=0
assert(policy.update(plan,ego,p,{rear},.1)==0 and policy.state.mode=='hold_lane_clearance'
  and policy.side==nil and policy.defendHold==0,'clearance hold must not start a delayed defense')
for i=1,120 do target=policy.update(plan,ego,p,{rear},1/60) end
assert(target<-.6,'left-hand cover follows upcoming bend')
for i=1,180 do target=policy.update(plan,ego,p,{},1/60) end
assert(target==nil and policy.state.mode=='racing_line','return smoothly when threat clears')
p.gt3RacecraftAttack=true
local speed,time=policy.passMargins(p)
assert(speed==.6 and time==.15,'attack accepts a modest viable speed/time advantage')
assert(policy.allowPassAcceleration(40,0,100,true),'a viable lateral move can commit while attacking')
assert(not policy.allowPassAcceleration(40,31,100,true),'a pass in a braking zone reserves the combined grip demand')
assert(policy.allowPassAcceleration(40,31,100,false),'ordinary lane checks keep the existing grip budget')
local passPlan={planCount=5}
for i=1,5 do passPlan[i]={halfWidth=4,length=20,curvature=.002,gt3HorizontalSpeed=45,gt3VerticalSpeed=45} end
assert(policy.canCommitOnApproach(passPlan,ego),'the open lane offers enough road to complete the initial move')
passPlan[3].curvature=.012
assert(not policy.canCommitOnApproach(passPlan,ego),'loaded turn-in blocks a fresh pass')
passPlan[3].curvature=.002
passPlan[2].gt3VerticalSpeed=20
assert(not policy.canCommitOnApproach(passPlan,ego),'a nearby crest requiring hard braking blocks the pass')
passPlan[2].gt3VerticalSpeed=45
passPlan[3].halfWidth=3
assert(not policy.canCommitOnApproach(passPlan,ego),'the selected lane cannot narrow to an unsafe squeeze')
passPlan[3].halfWidth=4
passPlan.planCount=3
assert(not policy.canCommitOnApproach(passPlan,ego),'remaining preview must cover the full transition')
local blocked={targetSpeed=30,trafficTargetSpeed=29.8,originaltargetSpeed=50}
assert(policy.allowPassThrottle(p,blocked,0,1,1,.2),'traffic braking and saturated throttle must permit a viable attack')
blocked.originaltargetSpeed=25
assert(not policy.allowPassThrottle(p,blocked,0,.3,1,.2),'geometry braking must not be overridden as an attack')
policy.reset();rear.id=77;rear.pos.x=15;rear.vel.x=25
assert(policy.commitPass({rear},ego))
assert(policy.holdPass({rear},ego,9),'commitment exceeds old eight-second limit')
assert(policy.holdPass({},ego,.5),'a transient missing snapshot must preserve the selected lane')
assert(policy.holdPass({rear},ego,.1) and policy.passUnseen==0,'a fresh snapshot clears the observation timer')

rear.pos.x=0
assert(policy.holdPass({rear},ego,4),'passing lane holds beyond timeout while cars overlap')
assert(policy.holdPass({},ego,1.0),'a longer observation gap during overlap preserves the passing lane')
rear.pos.x=-15
assert(not policy.holdPass({rear},ego,.1),'passing lane releases after opponent fully clears')
assert(policy.passReleaseReason=='opponent_clear_behind')
rear.pos.x=15;policy.commitPass({rear},ego)
assert(not policy.holdPass({},ego,.8) and policy.passReleaseReason=='opponent_observation_expired',
  'a genuinely departed opponent cannot pin the passing lane')

rear.pos.x=12;rear.pos.y=0;rear.vel={x=29,y=0,z=0}
assert(not policy.followingLimit({rear},ego,7),'closing under 2 m/s is ignored')
rear.vel.x=25
local follow=policy.followingLimit({rear},ego,7)
assert(follow and follow.speedMps>30 and follow.brakeFraction==0,'a catch with stopping room stays on race pace')
rear.pos.x=6
follow=policy.followingLimit({rear},ego,7)
assert(follow and follow.speedMps<30 and follow.speedMps>25 and follow.brakeFraction>0,'match a slower car before rear contact')
rear.pos.x=3.2
follow=policy.followingLimit({rear},ego,7)
assert(follow and follow.brakeFraction==1,'an imminent same-lane catch uses the braking budget')
rear.pos.x=6
rear.pos.y=3
assert(not policy.followingLimit({rear},ego,7),'laterally clear pass has no following limit')
rear.pos.x=1.4;rear.pos.y=1.5;rear.vel.x=25
local overlapping=policy.followingLimit({rear},ego,7)
assert(overlapping and overlapping.brakeFraction>0,
  'a closing car with intersecting body width remains a threat once it begins to overlap')
rear.pos.y=2.7
assert(not policy.followingLimit({rear},ego,7),'full lateral separation clears the hazard at the same longitudinal overlap')
rear.pos.x=25;rear.vel={x=20,y=-2,z=0};ego.vel={x=30,y=0,z=0}
assert(policy.followingLimit({rear},ego,7),'converging offset car is anticipated before current overlap')
rear.vel.y=2
assert(not policy.followingLimit({rear},ego,7),'diverging clear pass stays unrestricted')
rear.pos.y=0;rear.pos.x=-5
assert(not policy.followingLimit({rear},ego,7),'car behind never restricts acceleration')
p.gt3RacecraftAttack=false
speed,time=policy.passMargins(p);assert(speed==2 and time==1)
p.gt3RaceEnabled=false
assert(policy.update(plan,ego,p,{rear},.1)==nil)
''')
print('PASS useful attack thresholds, inside cover, slew bound, alongside hold, late-block rejection, return and stock opt-out')

lua.execute("""
local grade=.2;local norm=math.sqrt(1+grade*grade)
local ego={pos={x=0,y=0,z=0},dirVec={x=1/norm,y=0,z=grade/norm},rightVec={x=0,y=1,z=0},upVec={x=-grade/norm,y=0,z=1/norm},vel={x=30/norm,y=0,z=30*grade/norm},speed=30,width=2.2,length=4.5}
local car={id=9,pos={x=20,y=0,z=4},vel={x=20/norm,y=0,z=20*grade/norm},width=2.2,length=4.5}
assert(policy.withinRoadHeight(ego,car.pos,3),'same uphill road despite4m global-height difference')
assert(policy.followingLimit({car},ego,7),'do not lose the slower uphill opponent')
car.pos.z=11;assert(not policy.followingLimit({car},ego,7),'stacked road remains separated')
policy.reset();policy.commitPass({car},ego);assert(policy.passOpponent==nil,'no pass commitment to overpass')
car.pos.z=4;policy.commitPass({car},ego);assert(policy.passOpponent==9)
car.pos.z=11;assert(not policy.holdPass({car},ego,.1),'release a departed road level')
ego.upVec={x=-2*grade/norm,y=0,z=2/norm};car.pos.z=4
assert(policy.withinRoadHeight(ego,car.pos,3),'up-vector scale invariance')
""")
print('PASS grade-aware following/pass awareness, stacked-road rejection and nonunit normal invariance')

lua.execute("""
policy.setRoadProjection(function(p)if p.station then return {s=p.station,preferred={p.x,p.y,p.z}}end end,1000)
local ego={pos={x=0,y=0,z=0,station=980},upVec={x=0,y=0,z=1}}
local car={x=20,y=0,z=6,station=20}
assert(policy.roadRelation(ego,car)==true and policy.withinRoadHeight(ego,car,3),'closed-course wrap/crest preserves nearby same-road opponent')
car.station=500
assert(policy.roadRelation(ego,car)==false and not policy.withinRoadHeight(ego,car,3),'known separate branch is rejected')
car.z=0;assert(policy.roadRelation(ego,car)==nil,'at-grade crossing is not proven clear by remote station IDs')
car.z=6;car.station=nil
assert(policy.roadRelation(ego,car)==nil,'unknown topology is explicit, clear-air caller must retain it')
policy.setRoadProjection(nil,nil);assert(policy.roadRelation(ego,car)==nil)
""")
print('PASS surveyed topology, closed-course wrap and explicit unknown-road relation')

lua.execute("""
policy.setRoadProjection(nil,nil);policy.reset()
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},upVec={x=0,y=0,z=1},speed=11.8,width=2.2,length=4.71}
local p={gt3RaceEnabled=true,gt3RacecraftDefend=true};local plan={planCount=3,{curvature=0,length=25},{posOrig={x=25,y=0,z=0},halfWidth=5,lateralXnorm=0,length=25},{posOrig={x=50,y=10,z=0}}}
local car={pos={x=-3,y=2.5,z=0},width=2.2,length=4.71}
policy.update(plan,ego,p,{car},.05)
assert(policy.state.alongside and policy.state.mode=='hold_lane','slowdown below12mps must not erase alongside awareness')
car.pos.x=-14;car.pos.y=0;policy.reset();policy.update(plan,ego,p,{car},.05)
assert(policy.side==nil,'no new slow-speed defensive cover')
""")
print('PASS low-speed alongside continuity and separate defensive-initiation speed gate')

lua.execute("""
policy.reset();policy.setRoadProjection(nil,nil)
local ego={pos={x=5,y=1.7,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},upVec={x=0,y=0,z=1},speed=10,width=2.2,length=4.7}
local plan={planCount=3,{posOrig={x=0,y=0,z=0},length=20},{posOrig={x=20,y=0,z=0},normal={x=0,y=1,z=0},halfWidth=5,lateralXnorm=0,length=20},{posOrig={x=40,y=0,z=0}}}
local p={gt3RaceEnabled=true};local car={pos={x=4,y=-1,z=0},length=4.7,width=2.2}
local target=policy.update(plan,ego,p,{car},.05)
assert(math.abs(target-1.7)<1e-9,'hold actual current lane, not native centerward intent')
plan[2].lateralXnorm=-1;ego.pos.y=1.6
target=policy.update(plan,ego,p,{car},.05);assert(math.abs(target-1.7)<1e-9,'do not recapture a converging lane target')
for i=1,10 do target=policy.update(plan,ego,p,{},.05);assert(target~=nil)end
for i=1,12 do target=policy.update(plan,ego,p,{},.05)end
assert(target==nil,'release after continuous clearance')
""")
print('PASS actual lane target, alongside persistence and clearance hysteresis')

lua.execute("""
policy.reset();local ego={pos={x=5,y=.3,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},upVec={x=0,y=0,z=1},speed=30,width=2.2,length=4.7}
local plan={planCount=3,{posOrig={x=0,y=0,z=0},length=20},{posOrig={x=20,y=0,z=0},normal={x=0,y=1,z=0},halfWidth=5,lateralXnorm=0,length=20},{posOrig={x=40,y=0,z=0}}}
policy.side=1;policy.base=0;policy.offset=.7
local car={pos={x=4,y=2.8,z=0},length=4.7,width=2.2}
local target=policy.update(plan,ego,{gt3RaceEnabled=true},{car},.05)
assert(math.abs(target-.3)<1e-9,'unfinished defensive target must not keep moving into alongside opponent')
assert(not policy.allowPassLateralForce(.7)and policy.allowPassLateralForce(-.7),'block inward tactical force but permit outward clearance')
car.pos.x=-3.35;policy.reset();policy.update(plan,ego,{gt3RaceEnabled=true},{car},.05)
assert(policy.state.alongside,'body-centre overlap catches rear quarter before contact')
""")
print('PASS unfinished defensive movement stops at actual lane, inward-pass exclusion, outward clearance and symmetric body overlap')

lua.execute('''
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},
 upVec={x=0,y=0,z=1},vel={x=31.4,y=0,z=0},speed=31.4,width=2.232,length=4.71}
local plan={planCount=3,{posOrig={x=0,y=0,z=0},length=25,curvature=0},
 {posOrig={x=25,y=0,z=0},normal={x=0,y=1,z=0},halfWidth=5,lateralXnorm=0,length=25},
 {posOrig={x=50,y=0,z=0}}}
local p={gt3RaceEnabled=true,gt3RacecraftAttack=true}
-- 161600 collision: first holds captured while body centres were about6.5m
-- apart and lateral separation only .84m for the leader/.05m for the attacker.
for _,side in ipairs({-1,1})do
 policy.reset()
 local rear={pos={x=-6.5-ego.length*.5,y=side*.84,z=0},width=2.232,length=4.71}
 assert(policy.update(plan,ego,p,{rear},.05)==nil and not policy.state.alongside,'near collinear rear car does not freeze passing lanes')
 assert(policy.allowPassLateralForce(-1) and policy.allowPassLateralForce(1),'native pull-out remains available on both sides')
 local lead={pos={x=6.5-ego.length*.5,y=side*.05,z=0},vel={x=31.4,y=0,z=0},width=2.232,length=4.71}
 ego.speed=39.3;ego.vel.x=39.3
 assert(policy.update(plan,ego,p,{lead},.05)==nil and not policy.state.alongside)
 local following=policy.followingLimit({lead},ego,7)
 assert(following and following.speedMps<ego.speed,'closing protection remains armed while the attacker chooses a lateral path')
 lead.pos.y=side*2.5
 assert(policy.update(plan,ego,p,{lead},.05)==0 and policy.state.alongside,'real lateral overlap still holds the actual lane')
 ego.speed=31.4;ego.vel.x=31.4
end
''')
print('PASS recorded close-tow geometry preserves pull-out and closing protection, with symmetric true alongside hold')

lua.execute('''
local p={gt3RaceEnabled=true,gt3RacecraftDefend=true,gt3RoadEdgeClearance=.5}
local plan={planCount=4}
for i=1,4 do plan[i]={posOrig={x=i*25,y=i>2 and 10 or 0,z=0},length=25,halfWidth=4,lateralXnorm=0,normal={x=0,y=1,z=0},curvature=0} end
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},speed=55.5,width=2.2,length=4.5}
local rear={pos={x=-8,y=0,z=0},vel={x=60,y=0,z=0},width=2.2,length=4.5}
policy.reset()
local target
for i=1,75 do target=policy.update(plan,ego,p,{rear},1/60) end
assert(target~=nil and policy.state.mode=='cover_inside','high-speed 200 km/h straightaway successfully initiates defense')

-- In an S-curve complex with high curvature, defense must be rejected
policy.reset()
plan[2].curvature = 0.005 -- sharp bend in corridor
for i=1,75 do target=policy.update(plan,ego,p,{rear},1/60) end
assert(target==nil and policy.state.mode=='racing_line','S-curve or chicane corridor rejects defensive swerve')
''')
print('PASS high-speed straightaway defense and S-curve corridor rejection')


lua.execute('''
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=-1,z=0},
  speed=55,width=2.2,length=4.7}
local follower={pos={x=-8,y=0,z=0},vel={x=60,y=0,z=0},width=2.2,length=4.7}
local p={gt3RaceEnabled=true,gt3RacecraftDefend=true}
local plan={planCount=4}
for i=1,4 do
  plan[i]={posOrig={x=(i-1)*25,y=0,z=0},normal={x=0,y=1,z=0},
    length=25,curvature=0,halfWidth=5,lateralXnorm=0}
end
for _,side in ipairs({-1,1}) do
  policy.reset()
  plan[3].posOrig.y=side*4
  plan[4].posOrig.y=side*10
  local target=policy.update(plan,ego,p,{follower},.1)
  assert(target*side>0,'offset along the native lane normal must point toward the physical inside')
end
policy.reset()
plan[3].posOrig.y,plan[4].posOrig.y=0,0
ego.pos.y,follower.pos.y=2.7,2.7
assert(policy.update(plan,ego,p,{follower},.1)==nil,'an off-centre car does not invent a turn on a straight')
plan.planCount=2
plan[2].length=5
assert(not policy.isDefensibleStraight(plan,ego,40),'short data cannot establish a clear 40 m corridor')
follower.pos.x=-6.7
assert(policy.defenseThreat(ego,follower)==0,'body overlap prevents starting a new defensive move')
''')
lua.execute('''
policy.reset();policy.setRoadProjection(nil,nil)
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},
  upVec={x=0,y=0,z=1},vel={x=30,y=0,z=0},speed=30,width=2.2,length=4.5}
local lead={id=31,pos={x=20,y=0,z=0},vel={x=30,y=0,z=0},width=2.2,length=4.5}
assert(policy.overtakeTarget(ego,lead),'a caught car at identical speed is still an overtake target')
assert(policy.closeTargetAhead({lead},ego),'the lane search sees a matched-pace target')
assert(policy.commitPass({lead},ego) and policy.passOpponent==31,
  'a matched-pace pass commits instead of waiting for closing speed')
policy.reset()
lead.pos.x=70
assert(not policy.overtakeTarget(ego,lead),'a car beyond the overtaking window is not a target')
lead.pos.x=20;lead.vel.x=33
assert(not policy.overtakeTarget(ego,lead),'a car pulling clearly away is not a target')
lead.vel.x=30;lead.pos.y=4
assert(not policy.overtakeTarget(ego,lead),'a car in a separate lane is not an overtake target')
lead.pos.y=0
local closing={id=32,pos={x=24,y=0,z=0},vel={x=24,y=0,z=0},width=2.2,length=4.5}
policy.reset()
assert(policy.commitPass({lead,closing},ego) and policy.passOpponent==32,
  'a closing car is preferred over a matched-pace car further back')
local pA={gt3RaceEnabled=true,gt3RacecraftAttack=true}
local open={targetSpeed=30,trafficTargetSpeed=math.huge,originaltargetSpeed=30}
assert(policy.allowPassThrottle(pA,open,1,1,1,.2,true),
  'a matched-pace attack is not blocked by the throttle delta gate')
assert(not policy.allowPassThrottle(pA,open,1,1,1,.2,false),
  'without a pass target the throttle delta gate still applies')
''')
print('PASS matched-pace overtake target, commit and closing-car priority')

print('PASS physical inside in native lane coordinates, off-centre straight and overlap protection')
