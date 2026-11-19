import json,math
from pathlib import Path
import numpy as np
from lupa.luajit21 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]
model=json.loads((ROOT/'reports/surface_model/steering_calibration.json').read_text())
lua=LuaRuntime(unpack_returned_tuples=True);controller=lua.execute((ROOT/'lua/common/gt3/nativeSteering.lua').read_text());m=lua.table_from(model,recursive=True)
for p in model['points']:assert abs(controller.inputForAngle(m,p['wheelAngleRad'])-p['input'])<1e-10
assert controller.inputForAngle(m,10)==-1 and controller.inputForAngle(m,-10)==1
assert controller.control(m,lua.table_from(dict(speed=0))) is None
points=model['points'];inputs=[p['input'] for p in points];angles=[p['wheelAngleRad'] for p in points]
L=model['wheelbaseM'];a=model['frontReferenceToRearAxleM'];cases=[]
for speed,radius in [(15,50),(25,100),(50,300),(60,0)]:
    x,y,heading,delta,yaw=0.,1.,.03,0.,0.
    for i in range(1600):
        d=np.array([math.cos(heading),math.sin(heading)]);left=np.array([-d[1],d[0]]);front=np.array([x,y])+a*d
        if radius:
            center=np.array([0.,radius]);radial=front-center;normal=radial/np.linalg.norm(radial);target=center+normal*math.hypot(radius,a);tangent=np.array([-normal[1],normal[0]])
            error=float((front-target)@np.array([-tangent[1],tangent[0]]));k=1/math.hypot(radius,a)
        else:tangent=np.array([1.,0.]);error=float(front[1]);k=0.
        h=math.atan2(float(tangent@left),float(tangent@d))
        u,diag=controller.control(m,lua.table_from(dict(speed=speed,curvature=k,headingError=h,crossTrackError=error,yawRate=yaw)))
        assert -1<=u<=1
        desired=float(np.interp(u,inputs,angles));delta+=(desired-delta)*.01/.08
        yaw=max(-14.7/speed,min(14.7/speed,speed*math.tan(delta)/L))
        heading+=yaw*.01;x+=speed*math.cos(heading)*.01;y+=speed*math.sin(heading)*.01
    assert abs(error)<.15,(speed,radius,error)
    cases.append(dict(speedMps=speed,rearRadiusM=radius,finalErrorM=error))
(ROOT/'reports/surface_model/steering_bench.json').write_text(json.dumps(dict(cases=cases,limitations='Kinematic bicycle with actuator lag and lateral-acceleration bound; does not validate BeamNG tyre dynamics.'),indent=2))
print('PASS measured inverse/sign/saturation, low-speed exclusion, straight and three circle tracking benchmarks',cases)
