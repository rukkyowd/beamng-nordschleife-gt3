"""Compile the surveyed model for mission-owned native AI (no pedal replay)."""
import hashlib
import json
import sys
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline

ROOT=Path(__file__).resolve().parents[1]
REPORT=ROOT/'reports/surface_model'
MISSION=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
sys.path.insert(0,str(ROOT/'tools'))
from gt3_line_geometry import load_barrier_survey,barrier_interval

def load_barriers():
    return load_barrier_survey()[1]

def compile_model(mission=None):
    line=json.loads((REPORT/'line_candidate.json').read_text());corridor=json.loads((REPORT/'corridor.json').read_text())
    cap=json.loads((REPORT/'capability.json').read_text())
    assert line.get('lineReference')=='front','Front-reference line validation required'
    assert line.get('chassisOrientation')=='rear_axle_kinematic','Chassis orientation validation required'
    assert line['optimizer']['success'] and line['validation']['footprintViolations']==0
    assert line['validation'].get('wallFootprintViolations')==0,'Collision-wall footprint check required'
    assert line['validation']['loopPositionErrorM']<1e-6 and line['validation']['loopTangentError']<1e-6
    barriers=load_barriers()
    evidence=[json.loads(l) for l in (REPORT/'capability_evidence.jsonl').open()]
    axis=np.array([r['stationM'] for r in line['stations']]);positions=np.array([r['posXYZ'] for r in line['stations']])
    spline=CubicSpline(np.r_[axis,line['lengthM']],np.vstack((positions,positions[0])),axis=0,bc_type='periodic')
    derivatives=spline(axis,1)
    stations=[];clamped=0
    for index,(road,r) in enumerate(zip(corridor['stations'],line['stations'])):
        t=np.array(road['tangentXYZ']);left=np.array([-t[1],t[0],0]);left/=np.linalg.norm(left)
        # Surveyed walls bound the physical road even where the connected
        # tarmac cross-section (junction aprons/pits) opens wider. Same ray
        # convention as build_gt3_surface_line: side 1 runs left (+offset,
        # clamps high), side -1 runs the opposite direction (clamps low).
        survey=barriers.get(round(r['stationM'],3))
        roadLow,roadHigh=road['roadInterval']['low'],road['roadInterval']['high']
        surveyClamped=False
        if survey:
            roadLow,roadHigh,surveyClamped=barrier_interval(road['navigationPosXYZ'],left,survey,roadLow,roadHigh)
        clamped+=1 if surveyClamped else 0
        stations.append(dict(s=r['stationM'],center=road['navigationPosXYZ'],left=left.tolist(),
            preferred=r['posXYZ'],preferredTangent=r['tangentXYZ'],preferredDerivative=derivatives[index].tolist(),up=r['normalXYZ'],
            low=r['minOffsetM'],high=r['maxOffsetM'],kL=r['lateralCurvature'],kN=r['normalCurvature'],
            roadLow=roadLow,roadHigh=roadHigh,roadSurveyClamped=surveyClamped,
            junction=r['junctionBoundsUnverified']))
    model=dict(schemaVersion=1,lineReference='front',chassisOrientation=line['chassisOrientation'],frontReferenceToRearAxleM=line['frontReferenceToRearAxleM'],kind='gt3_physical_surface',level=line['level'],vehicleModel='scintilla',
        vehicleConfig='sro_gt3_sequential',vehicle=cap['vehicle'],lengthM=line['lengthM'],lineLengthM=line['lineLengthM'],stepM=corridor['stationStepM'],
        downforceCoefficient=cap['aeroDownforceModel']['conservativeCoefficient'],
        calibratedMaxSpeedMps=cap['aeroDownforceModel']['calibratedSpeedRangeMps'][1],
        minimumNormalLoadG=min(r['normalLoadAccelMps2']/9.80665 for r in evidence),
        frictionBins=[dict(speedMps=(r['minSpeedMps']+r['maxSpeedMps'])/2,mu=r['rawFrictionEstimateP10'])
                      for r in cap['forceBins'] if r['samples']>=30 and r['runs']>=2],
        sourceHashes={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in
                      [REPORT/'corridor.json',REPORT/'line_candidate.json',REPORT/'capability.json',REPORT/'sources/manifest.json']},
        validation=dict(footprintSamples=line['validation']['denseSamples'],footprintViolations=0,wallFootprintViolations=0,
            samplingBasis=line['validation']['samplingBasis'],barrierSha256=line['barrierSha256'],
            junctionNavigationBoundsStations=line['validation']['unresolvedJunctionStations'],runtimeValidated=False),
        stations=stations,
        limits=['No speed targets or pedal commands are replayed from recorded runs.',
            'Aero load is held constant beyond the calibrated speed domain; it is not extrapolated upward.',
            'Cornering below the minimum screened normal load remains outside the calibration domain.',
            'Road-edge bounds are clamped with surveyed lateral barrier rays exactly where a wall was recorded; walls missed by the survey (e.g. wide junction aprons) remain unbounded.'])
    probePath=REPORT/'coast_probe_calibration.json'
    if probePath.exists():
        probes=json.loads(probePath.read_text());direct=probes.get('directAeroModel')
        if direct:
            model['downforceCoefficient']=direct['coefficient']
            model['calibratedMaxSpeedMps']=direct['calibratedMaxSpeedMps']
            model['aeroCalibration']=direct
            model['sourceHashes'][probePath.name]=hashlib.sha256(probePath.read_bytes()).hexdigest()
            model['limits'].extend(direct['assumptions'])
    steeringPath=(mission or MISSION)/'steering_calibration.json'
    if steeringPath.exists():
        steering=json.loads(steeringPath.read_text())
        assert steering['vehicleModel']==model['vehicleModel'] and steering['vehicleConfig']==model['vehicleConfig']
        model['steeringCalibration']=steering
        model['sourceHashes'][steeringPath.name]=hashlib.sha256(steeringPath.read_bytes()).hexdigest()
    output=(mission or MISSION)/'surface_model.json';output.write_text(json.dumps(model,separators=(',',':')))
    print(json.dumps(dict(output=str(output),stations=len(stations),collapsedStations=clamped,bytes=output.stat().st_size)))

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mission',type=Path,default=None,
        help='mission dir receiving surface_model.json (default: Nordschleife 001-Scintilla)')
    a=p.parse_args();compile_model(a.mission)
