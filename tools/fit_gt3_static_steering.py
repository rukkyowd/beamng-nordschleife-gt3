import json,math,hashlib
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'reports/surface_model'
source=max(OUT.glob('steering_2026*.json'),key=lambda p:p.stat().st_mtime)
data=json.loads(source.read_text());refs_path=OUT/'steering_reference_measurement.json';refs=json.loads(refs_path.read_text());groups={}
for r in data['rows']:
    if r['speedMps']>.25 or r['damage']>10 or r.get('brake',0)<.99:continue
    wheels={w['name']:w for w in r['wheels']}
    if any(w['downForce']<300 for w in wheels.values()):continue
    assert abs(r['input']-r['command'])<.001
    angle=math.atan(np.mean([math.tan(math.radians(wheels[k]['headingDeg'])) for k in ['FL','FR']]))
    groups.setdefault(r['command'],[]).append(float(angle))
assert all(k in groups for k in [-1,-.75,-.5,-.25,-.1,0,.1,.25,.5,.75,1])
zero=float(np.mean(groups[0]));points=[dict(input=k,wheelAngleRad=float(np.mean(v))-zero,repeatSpanRad=max(v)-min(v),samples=len(v)) for k,v in sorted(groups.items())]
assert all(a['wheelAngleRad']>b['wheelAngleRad'] for a,b in zip(points,points[1:]))
rear=(refs['wheelFore']['RR']+refs['wheelFore']['RL'])/2
front=(refs['wheelFore']['FR']+refs['wheelFore']['FL'])/2
model=dict(frontFromOriginM=refs['frontFromOriginM'],referenceOriginToRearAxleM=-rear,kind='physical_axle_static_calibration',vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',wheelbaseM=front-rear,frontReferenceToRearAxleM=refs['frontFromOriginM']-rear,points=points,source=source.name,sourceSha256=hashlib.sha256(source.read_bytes()).hexdigest(),referenceSha256=hashlib.sha256(refs_path.read_bytes()).hexdigest(),runtimeEnabled=False,limitations=['Static axle steering includes loaded toe/compliance and measured hysteresis.','Dynamic tyre slip and steering response still require live validation.'])
path=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/steering_calibration.json';path.write_text(json.dumps(model,indent=2));(OUT/'steering_calibration.json').write_text(json.dumps(model,indent=2))
print(json.dumps(dict(points=len(points),wheelbaseM=front-rear,frontReferenceToRearAxleM=model['frontReferenceToRearAxleM'])))
