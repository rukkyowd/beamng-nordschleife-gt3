"""Offline speed/pedal envelope over the footprint-checked physical line."""
import argparse
import json
import hashlib
from pathlib import Path
import numpy as np
from scipy.optimize import brentq
from gt3_speed_envelope import tire_budget,corner_ceiling,G

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'reports/surface_model'

def build(mission=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla',*,report=None):
    report=report or OUT
    line=json.loads((report/'line_candidate.json').read_text());cap=json.loads((report/'capability.json').read_text())
    assert line['optimizer']['success'] and line['validation']['footprintViolations']==0,'Line is not geometrically accepted'
    assert line['validation'].get('wallFootprintViolations')==0,'Line lacks a passing collision-wall footprint check'
    rows=line['stations'];n=len(rows);model=cap['aeroDownforceModel']
    coefficient=model['conservativeCoefficient'];max_speed=model['calibratedSpeedRangeMps'][1]
    force_bins=[b for b in cap['forceBins'] if b['samples']>=30 and b['runs']>=2]
    centers=np.array([(b['minSpeedMps']+b['maxSpeedMps'])/2 for b in force_bins]);mu=np.array([b['rawFrictionEstimateP10']*.95 for b in force_bins])
    def mu_at(speed):return float(np.interp(speed,centers,mu))
    drive={}
    for b in cap['pedalBins']:
        observations=b['observations'];source='drive'
        straight=observations.get('straightDrive')
        if straight and straight['samples']>=8 and straight['runs']>=2:
            channel=straight;source='straightDriveConsensus'
        else:channel=observations.get('drive')
        if not channel or channel['samples']<5:
            channel=observations.get('driveAchieved');source='driveAchieved'
        if not channel or channel['samples']<5:continue
        value=float(np.median(list(channel['perRunP75'].values()))) if source=='straightDriveConsensus' else channel['p10'] if source=='drive' else channel['p90']
        if value<=0:continue
        key=b['minSpeedMps']+2.5
        if key not in drive or value>drive[key]['acceleration']:
            drive[key]=dict(acceleration=value,gear=b['gear'],source=source,samples=channel['samples'],runs=channel.get('runs'))
    drive_speeds=np.array(sorted(drive));drive_values=np.array([drive[x]['acceleration'] for x in drive_speeds])
    assert len(drive)>5
    def engine_at(speed):
        # No data-driven extrapolation below the first achieved force bin.
        return float(np.interp(speed,drive_speeds,drive_values)) if drive_speeds[0]-2.5<=speed<=drive_speeds[-1]+2.5 else 0.
    positions=np.array([r['posXYZ'] for r in rows])
    assert 'segmentLengthsM' in line,'Regenerate line with actual spline arc lengths'
    ds=np.array(line['segmentLengthsM']);assert len(ds)==n and np.all(ds>0)
    ceilings=[];reasons=[];without_aero=[]
    for r in rows:
        v,reason=corner_ceiling(r,mu_at,coefficient,max_speed);ceilings.append(v);reasons.append(reason)
        without_aero.append(corner_ceiling(r,mu_at,0,max_speed)[0])
    local=np.array(ceilings);speed=local.copy();reserve=.75
    binding=np.arange(n);binding_direction=['local_ceiling']*n
    def deceleration(v,i):
        _,_,available=tire_budget(v,rows[i],mu_at(v),coefficient)
        return reserve*available+G*rows[i]['tangentXYZ'][2]
    def acceleration(v,i):
        _,_,available=tire_budget(v,rows[i],mu_at(v),coefficient)
        return min(engine_at(v),available)-G*rows[i]['tangentXYZ'][2]
    def bound(current,next_speed,distance,force_here,force_next):
        def residual(v):return v*v-next_speed*next_speed-distance*(force_here(v)+force_next)
        if residual(current)<=0:return current
        if residual(0)>=0:return 0.
        return brentq(residual,0,current,xtol=1e-7)
    sweeps=0
    for sweep in range(30):
        before=speed.copy()
        for i in range(n-1,-1,-1):
            j=(i+1)%n
            updated=bound(speed[i],speed[j],ds[i],lambda v:deceleration(v,i),deceleration(speed[j],j))
            if updated<speed[i]-1e-6:binding[i]=binding[j];binding_direction[i]='braking_toward_ceiling'
            speed[i]=updated
        for i in range(n):
            j=(i+1)%n
            updated=bound(speed[j],speed[i],ds[i],lambda v:acceleration(v,j),acceleration(speed[i],i))
            if updated<speed[j]-1e-6:binding[j]=binding[i];binding_direction[j]='accelerating_from_ceiling'
            speed[j]=updated
        sweeps=sweep+1
        if np.max(abs(speed-before))<1e-5:break
    calibrated_coast=json.loads((mission/'coast_calibration.json').read_text())
    stations=[]
    for i,r in enumerate(rows):
        j=(i+1)%n;net=(speed[j]**2-speed[i]**2)/(2*ds[i]);required_force=net+G*r['tangentXYZ'][2]
        gear=drive[drive_speeds[np.argmin(abs(drive_speeds-speed[i]))]]['gear']
        coast=next((b['resistanceMps2'] for b in calibrated_coast['entries'] if b['gear']==gear and b['minSpeedMps']<=speed[i]<=b['maxSpeedMps']),None)
        coast_source='existing_calibration' if coast is not None else None
        if coast is None:
            coast=next((b['resistanceMps2'] for b in cap.get('coastEvidenceBins',[]) if b['gear']==gear and b['minSpeedMps']<=speed[i]<=b['maxSpeedMps']),None)
            if coast is not None:coast_source='screened_historical_candidate'
        if required_force<-.05:phase='coast' if coast is not None and -required_force<=coast else 'brake'
        elif required_force>.05:phase='accelerate'
        else:phase='maintain'
        normal,lateral,available=tire_budget(speed[i],r,mu_at(speed[i]),coefficient)
        stations.append(dict(stationM=r['stationM'],lineDistanceM=r['lineDistanceM'],posXYZ=r['posXYZ'],localCeilingKph=local[i]*3.6,
            noAeroCeilingKph=without_aero[i]*3.6,targetSpeedKph=speed[i]*3.6,ceilingReason=reasons[i],
            gearEvidence=gear,pedalPhase=phase,netAccelerationMps2=net,requiredLongitudinalForcePerMass=required_force,
            bindingCeilingStationM=rows[int(binding[i])]['stationM'],bindingDirection=binding_direction[i],
            bindingCeilingKph=local[int(binding[i])]*3.6,
            calibratedCoastResistanceMps2=coast,coastCalibrationAvailable=coast is not None,
            coastEvidenceSource=coast_source,
            predictedNormalLoadG=normal/G,requiredLateralG=lateral/G,tireMu=mu_at(speed[i]),
            availableLongitudinalAccelMps2=available,junctionBoundsUnverified=r['junctionBoundsUnverified']))
    moving=speed>0
    duration=float(np.sum(2*ds/np.maximum(speed+np.roll(speed,-1),1e-9)))
    evidence=[json.loads(l) for l in (report/'capability_evidence.jsonl').open()]
    minimum_observed_load=min(r['normalLoadAccelMps2']/G for r in evidence)
    result=dict(schemaVersion=1,level=line['level'],vehicle=cap['vehicle'],inputFingerprint=line['inputFingerprint'],
        lineSha256=hashlib.sha256((report/'line_candidate.json').read_bytes()).hexdigest(),
        capabilitySha256=hashlib.sha256((report/'capability.json').read_bytes()).hexdigest(),
        runtimeEnabled=False,lineLengthM=line['lineLengthM'],distanceBasis='integrated spline arc length',calibratedMaximumSpeedKph=max_speed*3.6,
        aerodynamicCoefficient=coefficient,frictionSource='speed-binned raw engine coefficient p10 *0.95; not an invented grip multiplier',
        brakingLongitudinalReserve=reserve,solverSweeps=sweeps,solverConverged=sweep<29,
        idealizedSteadyLapTimeSeconds=duration,minSpeedKph=float(speed.min()*3.6),maxSpeedKph=float(speed.max()*3.6),
        acceptance=dict(runtimeValidated=False,junctionBoundsUnverified=line['validation']['unresolvedJunctionStations'],
            historicalWheelLoadsProvisional=cap.get('dataQuality',{}).get('historicalWheelLoadsProvisional',True),
            coastCoveredStations=sum(r['coastCalibrationAvailable'] for r in stations),
            minimumObservedSettledLoadG=minimum_observed_load,
            stationsBelowObservedSettledLoad=int(sum(r['predictedNormalLoadG']<minimum_observed_load for r in stations))),
        engineForceBins=drive,stations=stations,
        limitations=['Offline candidate; idealized time is not a prediction of actual native AI tracking or achieved lap time.',
            'Maximum modeled speed is the evidence-domain boundary, not a physical vehicle top speed or runtime cap.',
            'Low-speed engine coverage can use achieved partial-throttle forces, which are lower bounds on full engine capability.',
            'Coasting is calibrated only for the existing narrow gear/speed bin. Unknown coast cases are explicitly marked.',
            'Drag is included in observed net engine force; independent drag vs tire combined-force separation remains incomplete.',
            'Wide asphalt junction race limits and runtime dynamics remain unverified.'])
    (report/'speed_candidate.json').write_text(json.dumps(result,separators=(',',':')))
    print(json.dumps({k:result[k] for k in ('solverSweeps','solverConverged','idealizedSteadyLapTimeSeconds','minSpeedKph','maxSpeedKph','runtimeEnabled')},indent=2))
    return result

def has_runnable_envelope(result):
    minimum = result.get('minSpeedKph', 0)
    duration = result.get('idealizedSteadyLapTimeSeconds', 0)
    return bool(result.get('solverConverged') and np.isfinite(minimum)
                and minimum > 0 and np.isfinite(duration) and duration > 0)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mission',type=Path,default=ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla',
        help='mission dir whose coast_calibration.json is used (default: Nordschleife 001-Scintilla)')
    args=p.parse_args();build(args.mission)
