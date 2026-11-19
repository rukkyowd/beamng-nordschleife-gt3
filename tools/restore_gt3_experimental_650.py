"""Restore the archived 410.25s experimental envelope without new optimizations."""
import hashlib,json,copy
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline
ROOT=Path(__file__).resolve().parents[1];REPORT=ROOT/'reports/surface_model'
ARCHIVE=REPORT/'before_geometry_consistency';MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def restore():
    speed=json.loads((ARCHIVE/'speed_candidate.json').read_text());cap=json.loads((ARCHIVE/'capability.json').read_text())
    assert abs(speed['idealizedSteadyLapTimeSeconds']-410.2502007683654)<1e-9
    assert sha(ARCHIVE/'capability.json')==speed['capabilitySha256']
    line=json.loads((ARCHIVE/'line_candidate.json').read_text());corridor=json.loads((REPORT/'corridor.json').read_text())
    assert len(speed['stations'])==len(line['stations'])==len(corridor['stations'])
    axis=np.array([r['stationM'] for r in speed['stations']]);positions=np.array([r['posXYZ'] for r in speed['stations']])
    spline=CubicSpline(np.r_[axis,line['lengthM']],np.vstack((positions,positions[0])),axis=0,bc_type='periodic')
    d1=spline(axis,1);directions=d1/np.linalg.norm(d1,axis=1)[:,None];d2=spline(axis,2)
    curvature=(d2-directions*np.sum(directions*d2,axis=1)[:,None])/np.sum(d1*d1,axis=1)[:,None]
    line['archivedValidation']=line.pop('validation');line['validation']={'runtimeValidated':False,'restoredGeometryNotRevalidated':True}
    line['restoredFromSpeedEnvelope']=dict(idealizedSteadyLapTimeSeconds=speed['idealizedSteadyLapTimeSeconds'],recordedOriginalLineSha256=speed['lineSha256'],sourceSpeedSha256=sha(ARCHIVE/'speed_candidate.json'),note='Exact archived speed-envelope positions; original matching line document was not retained. Normals/bounds from nearest saved line, derivatives reconstructed.')
    stations=[]
    for i,(r,road) in enumerate(zip(line['stations'],corridor['stations'])):
        assert abs(r['stationM']-axis[i])<1e-8
        up=np.array(r['normalXYZ']);left=np.cross(up,directions[i]);left/=np.linalg.norm(left)
        r.update(posXYZ=positions[i].tolist(),tangentXYZ=directions[i].tolist(),lateralCurvature=float(curvature[i]@left),normalCurvature=float(curvature[i]@up))
        nav=np.array(road['tangentXYZ']);navleft=np.array([-nav[1],nav[0],0]);navleft/=np.linalg.norm(navleft)
        stations.append(dict(s=float(axis[i]),center=road['navigationPosXYZ'],left=navleft.tolist(),up=up.tolist(),preferred=positions[i].tolist(),preferredDerivative=d1[i].tolist(),preferredTangent=directions[i].tolist(),low=r['minOffsetM'],high=r['maxOffsetM'],roadLow=road['roadInterval']['low'],roadHigh=road['roadInterval']['high'],kL=r['lateralCurvature'],kN=r['normalCurvature'],junction=r['junctionBoundsUnverified']))
    (REPORT/'line_candidate.json').write_text(json.dumps(line,separators=(',',':')))
    (REPORT/'capability.json').write_bytes((ARCHIVE/'capability.json').read_bytes())
    (REPORT/'speed_candidate.json').write_bytes((ARCHIVE/'speed_candidate.json').read_bytes())
    baseline=dict(id='650_20261110',idealizedSteadyLapTimeSeconds=speed['idealizedSteadyLapTimeSeconds'],sourceSpeedSha256=sha(ARCHIVE/'speed_candidate.json'),originalLineSha256Recorded=speed['lineSha256'],coordinatesRestoredExactly=True,runtimeSourceReconstructed=True)
    old=json.loads((REPORT/'before_front_reference/surface_model.json').read_text())
    model=dict(schemaVersion=1,kind='gt3_physical_surface',level=line['level'],vehicleModel='scintilla',vehicleConfig='sro_gt3_sequential',vehicle=cap['vehicle'],lengthM=line['lengthM'],stepM=corridor['stationStepM'],lineReference='legacy_baseline',restoredBaseline=baseline,downforceCoefficient=cap['aeroDownforceModel']['conservativeCoefficient'],calibratedMaxSpeedMps=cap['aeroDownforceModel']['calibratedSpeedRangeMps'][1],minimumNormalLoadG=old['minimumNormalLoadG'],frictionBins=[dict(speedMps=(r['minSpeedMps']+r['maxSpeedMps'])/2,mu=r['rawFrictionEstimateP10']) for r in cap['forceBins'] if r['samples']>=30 and r['runs']>=2],sourceHashes={'line_candidate.json':sha(REPORT/'line_candidate.json'),'capability.json':sha(REPORT/'capability.json'),'speed_candidate.json':sha(REPORT/'speed_candidate.json')},validation={'restoredBaseline':True,'runtimeValidated':False,'archivedValidation':line['archivedValidation']},stations=stations,limits=['410.25 seconds is the archived offline estimate, not an achieved lap.','Exact saved envelope coordinates restored; missing original runtime provider reconstructed.','New connector, calibrated steering and pedal feedforward are absent from this baseline provider.','Stability and current body/corridor clearance remain unverified.'])
    (MISSION/'surface_model.json').write_text(json.dumps(model,separators=(',',':')))
    manifest=dict(baseline=baseline,archive=str(ARCHIVE),modelSha256=sha(MISSION/'surface_model.json'),lineSha256=sha(REPORT/'line_candidate.json'),speedSha256=sha(REPORT/'speed_candidate.json'),aeroCoefficient=model['downforceCoefficient'],switches={'surfaceLine':True,'surfaceForce':True,'connector':False,'calibratedSteering':False,'brakeFeedforward':False})
    (ROOT/'reports/restored_experimental_650/RESTORED.json').write_text(json.dumps(manifest,indent=2));print(json.dumps(manifest,indent=2))
if __name__=='__main__':restore()
