"""Extract physical surface corridors from exported collision triangles."""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import numpy as np
from gt3_surface_model import load_collision, CollisionSurface, connected_drivable, surface_directory

ROOT=Path(__file__).resolve().parents[1]

def ribbon_stations(ribbon,step,start_position):
    edges=ribbon['edges'];center=np.array([e['middle'] for e in edges])
    left=np.array([e['left'] for e in edges]);right=np.array([e['right'] for e in edges])
    if np.linalg.norm(center[-1]-center[0])<.01:center=center[:-1];left=left[:-1];right=right[:-1]
    closed=np.vstack((center,center[0]));s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(closed,axis=0),axis=1))]
    ab=closed[1:]-closed[:-1];fraction=np.clip(np.sum((start_position-closed[:-1])*ab,axis=1)/np.sum(ab*ab,axis=1),0,1)
    projections=closed[:-1]+fraction[:,None]*ab
    nearest=np.argmin(np.linalg.norm(projections-start_position,axis=1));origin=s[nearest]+fraction[nearest]*(s[nearest+1]-s[nearest])
    count=int(np.ceil(s[-1]/step));stations=np.arange(count)*s[-1]/count
    sample=(stations+origin)%s[-1]
    def interpolate(values):
        values=np.vstack((values,values[0]));return np.column_stack([np.interp(sample,s,values[:,k]) for k in range(3)])
    positions=interpolate(center)
    tangents=np.roll(positions,-1,axis=0)-np.roll(positions,1,axis=0);tangents/=np.linalg.norm(tangents,axis=1)[:,None]
    return stations,positions,tangents,interpolate(left),interpolate(right),float(s[-1]),float(origin)

def build(directory,output,step=5,mission_path=None,*,survey_output=None):
    directory=Path(directory);output=Path(output)
    ribbon=json.loads((directory/'navigation_ribbon.json').read_text())
    mission=json.loads((mission_path or (ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json')).read_text())
    nodes=mission['pathnodes'];nodes=nodes.get('sorted',[]) if isinstance(nodes,dict) else nodes
    start=np.array(nodes[0]['pos'])
    stations,positions,tangents,left,right,length,origin=ribbon_stations(ribbon,step,start)
    triangles,materials,sources=load_collision(directory);surface=CollisionSurface(triangles,materials)
    rows=[]
    for i,(station,position,tangent) in enumerate(zip(stations,positions,tangents)):
        segments=surface.cross_section(position,tangent)
        corridor=connected_drivable(segments)
        hit=surface.vertical_hit(position)
        normal=np.array(hit['normal']) if hit else None
        left_direction=np.array([-tangent[1],tangent[0],0]);left_direction/=np.linalg.norm(left_direction)
        row=dict(stationM=float(station),navigationPosXYZ=position.tolist(),tangentXYZ=tangent.tolist(),
            navigationLeftM=float(np.dot(left[i]-position,left_direction)),
            navigationRightM=float(np.dot(right[i]-position,left_direction)),
            surfaceHit=hit,roadInterval=corridor,materialSegments=segments,
            bankRad=float(np.arctan2(-np.dot(normal,left_direction),normal[2])) if hit else None,
            grade=float(tangent[2]),status='measured_surface' if corridor and hit else 'unresolved_surface')
        if corridor:
            row['physicalWidthM']=corridor['high']-corridor['low']
            row['asphaltBeyondNavigationLeftM']=corridor['high']-row['navigationLeftM']
            row['asphaltBeyondNavigationRightM']=row['navigationRightM']-corridor['low']
        rows.append(row)
        if i%500==0:print(f'Physical sections {i}/{len(stations)}',flush=True)
    result=dict(schemaVersion=1,level=ribbon['level'],stationStepM=length/len(stations),lengthM=length,
        originOnNavigationRibbonM=origin,coordinateFrame='BeamNG world XYZ; cross-section offsets positive left in lap direction',
        geometrySource='engine-exported collision detail triangles + recorded TSStatic world transform',
        sourceFiles={str(p):hashlib.sha256(p.read_bytes()).hexdigest() for p in
                     [directory/'navigation_ribbon.json',directory/'collision_scene.json',directory/'exports.json',*[Path(s) for s in sources]]},
        materialTriangles=dict(collections.Counter(str(m) for m in materials)),
        unresolvedStations=sum(r['status']!='measured_surface' for r in rows),stations=rows,
        limits=['Material-defined asphalt/Karussell corridor; curb and grass excluded.',
                'Collision surface boundaries are verified against exported triangles; barriers require separate GE lateral ray survey.',
                'Station cross-sections alone do not prove the swept vehicle footprint stays inside between stations.'])
    output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps(result,separators=(',',':')))
    survey=[dict(stationM=r['stationM'],posXYZ=[*r['navigationPosXYZ'][:2],r['surfaceHit']['z']],
                 tangentXYZ=r['tangentXYZ'],normalXYZ=r['surfaceHit']['normal']) for r in rows if r['surfaceHit']]
    (survey_output or directory/'barrier_survey_input.json').write_text(json.dumps(survey,separators=(',',':')))
    print(json.dumps({k:result[k] for k in ('lengthM','stationStepM','unresolvedStations','materialTriangles')}))

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--directory',type=Path,default=surface_directory())
    p.add_argument('--output',type=Path,default=ROOT/'reports/surface_model/corridor.json')
    p.add_argument('--step',type=float,default=5)
    p.add_argument('--mission',type=Path,default=None,
        help='race.race.json whose first pathnode anchors station 0 (default: Nordschleife 001-Scintilla)')
    p.add_argument('--survey-output',type=Path,help='write ray origins alongside an isolated rebuild')
    a=p.parse_args();build(a.directory,a.output,a.step,a.mission,survey_output=a.survey_output)
