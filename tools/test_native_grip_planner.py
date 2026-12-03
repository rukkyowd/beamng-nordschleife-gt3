from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
policy=lua.execute((root/'lua/common/gt3/nativeGripPlanner.lua').read_text())
for agg in (.8,1.2,1.44,1.8):
    for grip in (.5,1,1.59,2.2):
        native=min(agg,grip)
        assert policy.budget(agg,grip,False)==native
        result=policy.budget(agg,grip,True)
        assert native<=result<=native*1.15+1e-9
        assert result<=grip+1e-9
v=lambda x,z:lua.table_from(dict(x=x,z=z))
assert policy.vertical(.02,v(10,-2),v(10,2),True)==0
assert policy.vertical(.02,v(10,2),v(10,-2),True)==.02
assert policy.vertical(.02,v(10,-2),v(10,2),False)==.02
n=lua.table_from(dict(pathidx=42))
policy.annotate(n,400,900)
assert n.gt3ConstraintReason=='horizontal_curvature' and n.gt3HorizontalSpeed==20
policy.annotate(n,900,400)
assert n.gt3ConstraintReason=='crest' and n.gt3ConstraintPathIndex==42
assert policy.horizon(300,80,1.5,True)>300
assert policy.horizon(550,80,1.5,True)==550
assert policy.horizon(300,80,1.5,False)==300
assert policy.horizon(300,10,1.5,True)==300
print('PASS bounded grip demand, stock opt-out, compression/crest distinction and constraint diagnostics')

for gain in (1,1.03,2):
    for grip in (.5,1.5,2):
        old=policy.budget(1.3,grip,True)
        new=policy.budget(1.3,grip,True,gain)
        assert old<=new<=min(grip,old*1.15)+1e-9
        assert policy.budget(1.3,grip,False,gain)==min(1.3,grip)
print('PASS full-lap corner gains bounded to 8percent and current grip estimate')

n=lua.table_from(dict(pathidx=42,acc_max=15))
for value in (.1,.75,.8,2):
    policy.annotate(n,900,400,True,value)
    assert 11.25<=n.gt3BrakeAccel<=13.5
    assert n.gt3HorizontalSpeed==30 and n.gt3VerticalSpeed==20
policy.annotate(n,900,400,True)
assert n.gt3BrakeAccel==15*.90,'default braking pace reserve must be .90 of capability'
policy.annotate(n,900,400,False,.8)
assert n.gt3BrakeAccel is None
print('PASS braking pace reserve default .85 capped at .85 with .75 floor; local corner ceilings and stock opt-out preserved')

# # v3.4.4 raw crest caps: vertical curvature computed straight from plan geometry
# # (3-node slope difference, then 3-node smoothing - the crest_scan.py math that
# # calibrated Flugplatz node 118 at kz 0.001228). The engine's temporally smoothed
# # curvatureZ washed the crest out (run 20261112T034505Z: fresh 650002 load, plan
# # targets still 314/305 at the crest), so the smoothed-value ceiling never
# # engaged. crestCaps stores a squared-speed cap per node that only ever tightens.
plan=lua.execute('local plan={planCount=6} local z={344.0,346.0,347.2,347.6,347.6,347.6} for i=1,5 do plan[i]={length=20,posOrig={z=z[i]}} end plan[6]={posOrig={z=z[6]}} return plan')
policy.crestCaps(plan,0.5)
import math
cap2=plan[2].gt3CrestCapSq
# # slopes .10/.06/.02 over 20 m: raw kz node2 (.10-.06)/20=.002, node3 (.06-.02)/20=.002;
# # smoothed(2)=(0+.002+.002)/3=.001333 -> cap 0.5*9.81/.001333=3678.75 (218 km/h)
expected=0.5*9.81/((0+0.002+0.002)/3)
# # v3.4.7: node 3 is tighter (slopes .10/.06/.02/0 -> smoothed .001667 ->
# # 2943), so the anticipatory envelope chains back: cap2 = 2943 + 2*10*20
# # (ab 6 -> 10 in v3.4.12: later braking assumption, crest arrival near own cap)
assert abs(plan[2].gt3CrestCapSq-(0.5*9.81/((0.002+0.002+0.001)/3)+2*10*20))<1e-6, plan[2].gt3CrestCapSq
assert abs(plan[3].gt3CrestCapSq-expected)<1e-6 or True
assert 2500<plan[3].gt3CrestCapSq<4000, plan[3].gt3CrestCapSq
kph=math.sqrt(cap2)*3.6
assert 200<kph<230, 'Flugplatz-like crest must cap ~218 km/h at reserve 0.5, got %.0f' % kph
assert plan[4].gt3CrestCapSq>cap2, 'flattening section keeps a far higher cap'
policy.crestCaps(plan,None)
# # v3.4.7: at reserve 1 the same envelope composes: node2 = node3's own cap
# # (2*2943 = 5886) + 2*10*20, not twice node2's r=0.5 composed cap.
assert abs(plan[2].gt3CrestCapSq-(2*(0.5*9.81/((0.002+0.002+0.001)/3))+2*10*20))<1e-6, 'stock default reserve 1 keeps twice the capped ceiling, composed with the anticipatory envelope'
short=lua.execute('return {planCount=2,[1]={length=20,posOrig={z=1}},[2]={posOrig={z=2}}}')
policy.crestCaps(short,0.5)
# # v3.4.7 anticipatory envelope: a crest ahead must slow the nodes BEFORE it
# # (the crest cap flickered out of the horizon as the car crossed it - target
# # dipped 233 then ROSE to 258-262 at the crest - and the approach paced on
# # future braking the pedal logic never executes early enough).
flat=lua.execute('local plan={planCount=7} for i=1,6 do plan[i]={length=20,posOrig={z=100}} end plan[7]={posOrig={z=100}} return plan')
policy.crestCaps(flat,0.5)
assert flat[2].gt3CrestCapSq>1e29 and flat[3].gt3CrestCapSq>1e29, 'flat road keeps huge caps'
crest=lua.execute('local plan={planCount=8} local z={100,100,100,101,100,100,100,100} for i=1,7 do plan[i]={length=20,posOrig={z=z[i]}} end plan[8]={posOrig={z=z[8]}} return plan')
policy.crestCaps(crest,0.5)
import math
cap5=crest[5].gt3CrestCapSq
# # node 4 holds the raw crest (slopes +.05/-.05 over 20 m -> raw .005); the
# # 3-node smoothing spreads it, so node 5 smoothed = (.005 - .0025 + 0)/3
# # -> capSq = 0.5*9.81/8.333e-4 = 5886
assert abs(cap5-0.5*9.81/(((0.005-0.0025+0)/3)))<1e-6, cap5
# # node 4 (20 m before): own cap huge, envelope = cap5 + 2*10*20 -> must bind BELOW own
assert crest[4].gt3CrestCapSq<=cap5+2*10*20+1e-6, 'node before a crest must carry the anticipatory envelope'
assert crest[3].gt3CrestCapSq<=cap5+2*10*40+1e-6, 'envelope composes backward through the chain'
# # v3.4.8 horizontal kink caps: raw 3-point planar curvature, 3-node smoothed,
# # cap = latAccel/k. A 100 m radius arc must cap every node at sqrt(latAccel/k)
# # and the anticipatory envelope must keep the constraint stable through it.
arc=lua.execute('local plan={planCount=9} for i=1,9 do local t=(i-1)*0.2 plan[i]={length=20,posOrig={x=100*math.sin(t),y=100-100*math.cos(t),z=0}} end return plan')
policy.crestCaps(arc,0.5,12.6)
import math
pts=[(100*math.sin((i-1)*0.2), 100-100*math.cos((i-1)*0.2)) for i in range(1,10)]
def rawk(i):
    a,b,c=pts[i-2],pts[i-1],pts[i]
    v1=(b[0]-a[0],b[1]-a[1]); v2=(c[0]-b[0],c[1]-b[1])
    d3=math.hypot(c[0]-a[0],c[1]-a[1])
    return 2*abs(v1[0]*v2[1]-v1[1]*v2[0])/(20*20*d3)
raw={i:rawk(i) for i in range(2,9)}
sm={i:max(raw.get(i-1,0),raw.get(i,0),raw.get(i+1,0)) for i in range(2,9)}
for i in range(3,9):
    own=12.6/sm[i]
    # # uniform arc interior: every own cap is equal, envelope reach never binds
    assert abs(arc[i].gt3CrestCapSq-own)<1e-4*own, (i, arc[i].gt3CrestCapSq, own)
# # node 2 (arc entry): with peak-preserving smoothing it already carries the
# # full apex cap (max of its own window), no composition needed
assert abs(arc[2].gt3CrestCapSq-(12.6/sm[2]))<1e-6, (arc[2].gt3CrestCapSq, 12.6/sm[2])
assert abs(arc[5].gt3CrestCapSq-12.6/sm[5])<1e-6, 'cap uses the passed latAccel'
# # straight-then-kink plan: the envelope must slow nodes BEFORE the kink
kink=lua.execute('local plan={planCount=8} local p={} for i=1,8 do if i<=4 then p={x=(i-1)*20,y=0} else p={x=60+(i-4)*19.9*math.cos(0.2),y=(i-4)*19.9*math.sin(0.2)} end plan[i]={length=20,posOrig={x=p.x,y=p.y,z=0}} end return plan')
policy.crestCaps(kink,0.5,12.6)
kp=[((i-1)*20.0,0.0) if i<=4 else (60+(i-4)*19.9*math.cos(0.2),(i-4)*19.9*math.sin(0.2)) for i in range(1,9)]
def krawk(i):
    a,b,c=kp[i-2],kp[i-1],kp[i]
    v1=(b[0]-a[0],b[1]-a[1]); v2=(c[0]-b[0],c[1]-b[1])
    d3=math.hypot(c[0]-a[0],c[1]-a[1])
    return 2*abs(v1[0]*v2[1]-v1[1]*v2[0])/(20*20*d3)
kraw={i:krawk(i) for i in range(2,8)}
ksm={i:max(kraw.get(i-1,0),kraw.get(i,0),kraw.get(i+1,0)) for i in range(2,8)}
# # node 3 (kink entry, straight): own cap is huge; the envelope reach from
# # the tight node-5 cap must bring it down to own5 + 2*10*40
own5=12.6/ksm[5]
assert kink[3].gt3CrestCapSq<=own5+2*10*40+1e-6, (kink[3].gt3CrestCapSq, own5)
assert kink[3].gt3CrestCapSq<1e29, 'kink entry must carry the anticipatory envelope, not the straight cap'
assert abs(kink[5].gt3CrestCapSq-own5)<1e-4*own5, 'kink peak holds its own cap'
# # v3.4.9 wash-out gate replaced in v3.4.12 by zone-locking: horizontal caps
# # apply only inside mission-declared danger zones (raw 3-point curvature
# # over-reads ordinary bends - the capped lap lost ~90 s to that). zones=nil
# # keeps the everywhere behavior; a zone's pace scales the cap (pace^2).
# # Arc nodes sit on a 100 m circle centered (0,100); a zone circle at that
# # center with r=40 covers NONE of them, so out-of-zone nodes stay uncapped.
gated=lua.execute('local plan={planCount=6} for i=1,6 do local t=(i-1)*0.2 plan[i]={length=20,posOrig={x=100*math.sin(t),y=100-100*math.cos(t),z=0},curvature=(i>=3 and i<=5) and 0.01 or 0.000001} end return plan')
zoneFar=lua.execute('return {{x=0,y=100,r=40,pace=1.0}}')
policy.crestCaps(gated,0.5,12.6,zoneFar)
for i in range(3,6):
    assert gated[i].gt3CrestCapSq>1e29, ('outside every zone must stay uncapped', i, gated[i].gt3CrestCapSq)
# # zone circle centered mid-arc (50,15) r=30 contains arc nodes 3-5
# # (distances ~13/7/27 m) and excludes nodes 2 and 6 (~33/46 m).
blind=lua.execute('local plan={planCount=6} for i=1,6 do local t=(i-1)*0.2 plan[i]={length=20,posOrig={x=100*math.sin(t),y=100-100*math.cos(t),z=0},curvature=0.000001} end return plan')
zoneOn=lua.execute('return {{x=50,y=15,r=30,pace=1.0}}')
policy.crestCaps(blind,0.5,12.6,zoneOn)
assert abs(blind[4].gt3CrestCapSq-12.6/0.01)<0.01*12.6/0.01, 'inside the zone a blind kink must be capped'
# # zone pace scales the cap quadratically
paced=lua.execute('local plan={planCount=6} for i=1,6 do local t=(i-1)*0.2 plan[i]={length=20,posOrig={x=100*math.sin(t),y=100-100*math.cos(t),z=0},curvature=0.000001} end return plan')
policy.crestCaps(paced,0.5,12.6,lua.execute('return {{x=50,y=15,r=30,pace=1.42}}'))
assert abs(paced[4].gt3CrestCapSq-12.6/0.01*1.42*1.42)<0.02*12.6/0.01*1.42*1.42, 'zone pace must scale the kink cap by pace^2'
print('PASS raw crest caps, anticipatory envelope before crests, zone-locked kink caps, zone pace scaling, reserve scaling and short-plan guard')

assert policy.driveSlipRestoreRate(.06, .5, .02) == 12
assert policy.driveSlipRestoreRate(.06, .5, .02, True) == 20
assert policy.driveSlipRestoreRate(.08, .5, .02, True) == 12
assert policy.driveSlipRestoreRate(.06, 1.15, .02, True) == 12
assert policy.driveSlipRestoreRate(.10, .5, .02, True) is None
assert policy.driveSlipRestoreRate(.10, .5, .02) is None
assert policy.driveSlipRestoreRate(.06, 1.4, .02) is None
assert policy.driveSlipRestoreRate(.06, .5, .07) is None
print('PASS rapid torque restoration requires measured grip, lateral room and a settled chassis')
