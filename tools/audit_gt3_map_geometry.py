"""Read-only map ribbon comparison at restrictive native planner points."""
import json
import math
from pathlib import Path
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
path=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current/gt3_nordschleife_geometry_live.json'
road=json.loads(path.read_text())
edges=road['edges']
center=np.array([e['middle'] for e in edges])
stations=np.r_[0,np.cumsum(np.linalg.norm(np.diff(center,axis=0),axis=1))]

def point(station):
    return np.array([np.interp(station,stations,center[:,axis]) for axis in range(3)])

def curvature(a,b,c):
    ab=b[:2]-a[:2];bc=c[:2]-b[:2];ac=c[:2]-a[:2]
    denominator=np.linalg.norm(ab)*np.linalg.norm(bc)*np.linalg.norm(ac)
    return 2*abs(ab[0]*bc[1]-ab[1]*bc[0])/denominator if denominator>1e-9 else None

data=json.loads((ROOT/'reports/low_target_investigation/all_examples.json').read_text())
rows=[]
for n in data['nodes']:
    b=n.get('representativeBinding')
    if not b:continue
    pos=np.array(b['posXYZ']);i=int(np.argmin(np.linalg.norm(center-pos,axis=1)))
    left=np.array(edges[i]['left']);right=np.array(edges[i]['right']);across=right-left
    width=float(np.linalg.norm(across))
    acrossXY=across.copy();acrossXY[2]=0
    rows.append(dict(requestNode=n['node'],sector=n['sector'],nativePathIndex=b['pathIndex'],
        mapEdgeIndex=i,mapStationM=float(stations[i]),mapWidthM=width,
        centerDistanceM=float(np.linalg.norm(center[i]-pos)),
        plannedAcrossRoadOffsetM=float(np.dot(pos-center[i],across/width)),
        ribbonCrossfallDeg=math.degrees(math.atan2(across[2],np.linalg.norm(acrossXY))),
        nativeCurvaturePerM=abs(b['curvature'] or 0),
        mapPlanarCurvaturePerM={str(window):curvature(point(stations[i]-window),center[i],point(stations[i]+window))
                               for window in (5,10,20,40)},
        setSpeedMatch=n.get('bindingPointSetSpeedMatch')))
result=dict(source=str(path),exportedUtc=road['exportedUtc'],edgeCount=len(edges),
    longitudinalLengthM=float(stations[-1]),comparisons=rows,
    limitations=['aiRoad navigation ribbon is not verified asphalt, curb or collision geometry.',
                 'Nearest cross-section matching may be ambiguous at junctions; no route-continuity constraint.',
                 'Planar centerline curvature at several distance scales differs from optimized line curvature and dynamic yaw curvature.',
                 'Decal edge crossfall is not a verified contact-surface normal. No speed or corridor changes applied.'])
output=ROOT/'reports/low_target_investigation/map_geometry_audit.json'
output.write_text(json.dumps(result,indent=2))
print(json.dumps({**{k:v for k,v in result.items() if k!='comparisons'},
    'selected':[r for r in rows if r['requestNode'] in (240,245,439,441,800,806,996,1015)]},indent=2))
