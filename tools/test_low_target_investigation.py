"""Check replay units, endpoint semantics and world-position matching."""
from investigate_gt3_low_targets import solver_pair, replay, match_binding, cell

lua,old,new=solver_pair()
def row(curvature):
    points=[]
    for i in range(4):
        points.append(dict(posXYZ=[i*20,0,0],accelerationBudget=10,
            brakingAccelerationBudget=7.5,curvature=curvature,
            horizontalSpeedCeiling=30,crestSpeedCeiling=1000,
            targetSpeed=20 if i==3 else 30))
    return dict(nativePlanPoints=points)

assert abs(replay(row(0),lua,old,new))<1e-9
assert replay(row(.01),lua,old,new)>0
truncated=row(.01);truncated['nativePlanPointsTruncated']=True
assert replay(truncated,lua,old,new) is None
binding=dict(posXYZ=[10,0,0],curvature=.01,horizontalSpeedCeiling=20)
reference=dict(position=[11,0,0],run='sample',node=999,time=2,speed=100,
               actualCurvature=.005,lateralG=1)
match=match_binding(binding,{cell(reference['position']):[reference]})
assert match['node']==999 and match['distanceM']==1
assert match['horizontalCeilingKph']==72
assert match_binding(dict(binding,posXYZ=[100,0,0]),{cell(reference['position']):[reference]}) is None
print('PASS captured-plan replay: m/s endpoint, unchanged straight budget, separate axes, truncation and world matching')
