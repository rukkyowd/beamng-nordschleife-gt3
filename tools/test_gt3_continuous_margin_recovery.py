"""Do not replace a smooth return with an instantaneous planning-margin snap."""
import runpy
from pathlib import Path
root=Path(__file__).resolve().parents[1];lua=runpy.run_path(str(root/'tools/test_gt3_ego_connection_anchor.py'))['lua']
lua.execute('''
local at=surface.sampleAtStation(45);local q,t,l=at.preferred,at.tangent,at.left
local ego={pos=vec(q[1]+6.4*l[1],q[2]+6.4*l[2],0),dirVec=vec(t[1],t[2],0),upVec=vec(0,0,1),speed=10,
 staticFrictionCoef=1.5,gt3FrontVelocity={10*t[1],10*t[2],0}}
local plan={planCount=4}
for i,station in ipairs({40,46,50,60}) do
 local s=surface.sampleAtStation(station);local p=s.preferred
 plan[i]={pathidx=i,pos=vec(p[1],p[2],p[3]),posOrig=vec(p[1],p[2],p[3]),normal=vec(s.left[1],s.left[2],0),vec=vec(0,0,0),dirVec=vec(0,0,0)}
end
local params={gt3RaceEnabled=true,gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true,gt3SurfaceLineJoinM=0,
 gt3FrontVelocityConnectionEnabled=true,gt3EgoAnchoredConnectionEnabled=true}
surface.applyLine(plan,ego,params)
assert(plan.gt3SurfaceConnectionEgoAnchored and plan.gt3SurfaceConnectionMarginRecoveryM>.3,
 tostring(plan.gt3SurfaceConnectionEgoAnchored)..' recovery='..tostring(plan.gt3SurfaceConnectionMarginRecoveryM))
local n=plan[2];local s=n.gt3SurfaceSample
local offset=(n.pos.x-s.center[1])*s.left[1]+(n.pos.y-s.center[2])*s.left[2]
assert(offset>s.high and offset<6.401,'retain only the observed initial margin violation in the near field')
assert(not n.gt3SurfaceClipped,'do not manufacture a near-field kink by snapping back to the margin')
assert(not plan.gt3SurfaceConnectionFeasible,'do not label a margin recovery as strict planning-corridor compliance')
assert(plan.gt3SurfaceConnectionRecoveryFeasible,'the smooth recovery has its own explicit feasibility result')
local recovery={lowAllowanceM=0,highAllowanceM=.4,bodyAllowanceM=0}
local lo,hi=surface.connectionBounds({low=-6,high=6},20,0,recovery)
assert(lo==-6 and hi==6.4)
lo,hi=surface.connectionBounds({low=-6,high=6},20,10,recovery)
assert(math.abs(hi-6.2)<1e-12)
for _,d in ipairs({-1,20,25})do lo,hi=surface.connectionBounds({low=-6,high=6},20,d,recovery);assert(lo==-6 and hi==6,'full existing margin outside the bounded recovery')end
local a,b=surface.connectionBounds({low=-6,high=6,preferred={0,0,0},center={0,0,0},left={0,1,0}},20,5,{lowAllowanceM=0,highAllowanceM=0,deltaXY={0,7}})
assert(a==-6 and b==6,'already compliant paths have no relaxed margin')
-- The actual initial body still fits the physical road; margin recovery does
-- not turn a no-contact observation into proof of broad corridor compliance.
local body=surface.footprint(ego.pos,ego.dirVec,vec(t[2],-t[1],0),2,4.71)
assert(body.complete and body.minClearanceL>0 and body.minClearanceR>0)
surface.annotatePlan(plan,ego,params)
assert(plan[2].gt3SurfaceForceGeometry=='actual_path','budget the actual recovery curve')
local _,normal,lateral,mu=surface.forceBudget(100,plan[2].gt3SurfaceForce)
assert(math.abs(lateral)<=mu*normal,'near-field force annotation must not see a clipped kink absent from the selected curve')
''')
print('PASS smooth bounded C2 margin recovery, full terminal margin, unmodified compliant paths and honest strict/recovery feasibility')
