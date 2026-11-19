"""Check the native velocity reference against actual front-point motion."""
import argparse,json,math,statistics
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('capture',type=Path);p.add_argument('--output',type=Path,required=True);a=p.parse_args()
d=json.loads(a.capture.read_text());rows=d['rows'];out=[]
cross=lambda u,v:[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
dot=lambda u,v:sum(x*y for x,y in zip(u,v))
for before,r,after in zip(rows,rows[1:],rows[2:]):
    dt=after['time']-before['time']
    if dt<=0:continue
    front_v=[(v-u)/dt for u,v in zip(before['front'],after['front'])]
    origin_v=[(v-u)/dt for u,v in zip(before['origin'],after['origin'])]
    left=cross(r['up'],r['direction'])
    lever=dot([f-o for f,o in zip(r['front'],r['origin'])],r['direction'])
    # Compare lateral components: the longitudinal acceleration lag of the
    # engine smoother must not masquerade as a velocity-reference offset.
    expected=r['yawRate']*lever
    front_heading=math.atan2(dot(front_v,left),dot(front_v,r['direction']))
    corrected_heading=math.atan2(dot(r['smoothVelocity'],left)+expected,dot(r['smoothVelocity'],r['direction']))
    out.append(dict(time=r['time'],yawRate=r['yawRate'],frontFromOriginM=lever,
        measuredFrontMinusOriginLateralMps=dot([f-o for f,o in zip(front_v,origin_v)],left),
        expectedFrontMinusOriginLateralMps=expected,
        frontVsSmoothLateralErrorMps=dot([f-v for f,v in zip(front_v,r['smoothVelocity'])],left),
        correctedFrontVsSmoothLateralErrorMps=dot([f-v for f,v in zip(front_v,r['smoothVelocity'])],left)-expected,
        originVsSmoothLateralErrorMps=dot([o-v for o,v in zip(origin_v,r['smoothVelocity'])],left),
        bodyVsFrontHeadingErrorDeg=math.degrees(front_heading),
        correctedVsFrontHeadingErrorDeg=math.degrees(math.atan2(math.sin(front_heading-corrected_heading),math.cos(front_heading-corrected_heading)))))
screened=[r for r in out if abs(r['yawRate'])>.08]
summary={'samples':len(out),'turningSamples':len(screened)}
for key in ('frontVsSmoothLateralErrorMps','correctedFrontVsSmoothLateralErrorMps','originVsSmoothLateralErrorMps','bodyVsFrontHeadingErrorDeg','correctedVsFrontHeadingErrorDeg'):
    summary[key+'Rms']=math.sqrt(statistics.mean(r[key]**2 for r in screened)) if screened else None
summary['limitation']='Read-only finite-difference reference audit; does not prove controller stability or pace.'
a.output.write_text(json.dumps(dict(summary=summary,rows=out),indent=2)+'\n')
print(json.dumps(summary,indent=2))
