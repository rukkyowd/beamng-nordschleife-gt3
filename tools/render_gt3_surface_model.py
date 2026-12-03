"""Render physical corridor, candidate line and load-aware speed evidence."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection
from scipy.spatial import cKDTree

ROOT=Path(__file__).resolve().parents[1]
ARCHIVE=ROOT/'reports/surface_model'
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--report',type=Path,default=ARCHIVE)
parser.add_argument('--reference',type=Path,help='Previous report directory for station-matched comparison')
args=parser.parse_args()
OUT=args.report
corridor=json.loads((OUT/'corridor.json').read_text());line=json.loads((OUT/'line_candidate.json').read_text())
speed=json.loads((OUT/'speed_candidate.json').read_text());cap=json.loads((OUT/'capability.json').read_text())
assert speed['lineSha256']==hashlib.sha256((OUT/'line_candidate.json').read_bytes()).hexdigest(),'Stale speed candidate'
assert speed['capabilitySha256']==hashlib.sha256((OUT/'capability.json').read_bytes()).hexdigest(),'Stale capability model'
c=np.array([r['navigationPosXYZ'] for r in corridor['stations']]);t=np.array([r['tangentXYZ'] for r in corridor['stations']])
left=np.column_stack((-t[:,1],t[:,0],np.zeros(len(t))));left/=np.linalg.norm(left,axis=1)[:,None]
bound_left=c+left*np.array([r['roadInterval']['high'] for r in corridor['stations']])[:,None]
bound_right=c+left*np.array([r['roadInterval']['low'] for r in corridor['stations']])[:,None]
usable_left=c+left*np.array([r['maxOffsetM'] for r in line['stations']])[:,None]
usable_right=c+left*np.array([r['minOffsetM'] for r in line['stations']])[:,None]
positions=np.array([r['posXYZ'] for r in line['stations']]);v=np.array([r['targetSpeedKph'] for r in speed['stations']])
s=np.array([r['stationM'] for r in line['stations']]);tree=cKDTree(c)
reference=None
if args.reference:
    reference=json.loads((args.reference/'speed_candidate.json').read_text())
    ref_stations=np.array([r['stationM'] for r in reference['stations']])
    if len(ref_stations)!=len(s) or not np.allclose(ref_stations,s,rtol=0,atol=.002):
        raise ValueError('Reference and candidate must use the same surveyed station axis')
    ref_positions=np.array([r['posXYZ'] for r in reference['stations']])
    ref_speed=np.array([r['targetSpeedKph'] for r in reference['stations']])
plt.style.use('dark_background')
fig=plt.figure(figsize=(16,11),layout='constrained');grid=fig.add_gridspec(3,3)
ax=fig.add_subplot(grid[:2,:2])
for bounds in (bound_left,bound_right):ax.plot(bounds[:,0],bounds[:,1],color='#b5b5b5',lw=.6,alpha=.65)
for bounds in (usable_left,usable_right):ax.plot(bounds[:,0],bounds[:,1],color='#dfaa68',lw=.4,alpha=.65)
segments=np.stack((positions[:,:2],np.roll(positions[:,:2],-1,axis=0)),axis=1)
lc=LineCollection(segments,cmap='turbo',norm=plt.Normalize(70,285),linewidth=1.5);lc.set_array(v);ax.add_collection(lc)
ax.autoscale();ax.set_aspect('equal');ax.set(title='Grey asphalt edges · orange permitted front-reference corridor',xlabel='World X (m)',ylabel='World Y (m)')
fig.colorbar(lc,ax=ax,label='Modeled steady-lap speed (km/h)',fraction=.025)
cases=[('T13 merge',[-230,-2110,393]),('Nordkehre wall clearance',line['stations'][62]['posXYZ']),('Doettinger Hoehe',[387,-1505.6,360.39])]
for slot,(label,position) in enumerate(cases):
    a=fig.add_subplot(grid[slot,2]);distance=np.linalg.norm(c[:,:2]-np.array(position)[:2],axis=1);mask=distance<120
    for bounds in (bound_left,bound_right):
        points=bounds.copy();points[~mask]=np.nan;a.plot(points[:,0],points[:,1],color='#dddddd',lw=1,label='Physical road edges')
    for bounds in (usable_left,usable_right):
        points=bounds.copy();points[~mask]=np.nan;a.plot(points[:,0],points[:,1],color='#dfaa68',lw=.7)
    points=c.copy();points[~mask]=np.nan;a.plot(points[:,0],points[:,1],'--',color='#6382a3',lw=.8)
    if reference:
        points=ref_positions.copy();points[~mask]=np.nan
        a.plot(points[:,0],points[:,1],'--',color='#c89ae6',lw=1,label='Archived line')
    points=positions.copy();points[~mask]=np.nan;a.plot(points[:,0],points[:,1],color='#87ed9d',lw=1.5)
    a.set_title(label);a.set_aspect('equal');a.grid(alpha=.15)
profile=fig.add_subplot(grid[2,:2]);profile.plot(s/1000,v,color='#87ed9d',lw=1,label='Forward/backward speed envelope')
if reference:
    profile.plot(s/1000,ref_speed,color='#c89ae6',lw=.65,alpha=.7,label='Archived speed envelope')
comparison=json.loads((ROOT/'reports/low_target_investigation/all_examples.json').read_text())
mission=json.loads((ROOT/'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json').read_text())
matched=[];earlier=[]
for row in comparison['nodes']:
    if row['node']>=len(mission['pathnodes']):continue
    _,index=tree.query(mission['pathnodes'][row['node']]['pos']);station=s[index]/1000
    matched.append((station,row['normalKph']))
    for ref in row['referenceByRun']:
        if ref['run']=='20261107T180036Z_462458' and ref['screenedSamples']>=3:
            earlier.append((station,ref['screenedMedianKph']))
profile.scatter([x for x,y in matched],[y for x,y in matched],s=3,color='#edb574',alpha=.65,label='Controlled actual speed at matched nodes')
profile.scatter([x for x,y in earlier],[y for x,y in earlier],s=4,color='#da8de7',alpha=.7,label='Earlier set-speed sample (screened)')
profile.set(xlabel='Surveyed station (km)',ylabel='Speed (km/h)',ylim=(40,300));profile.grid(alpha=.15);profile.legend(fontsize=8)
modeled=speed['idealizedSteadyLapTimeSeconds']
title=f'Nordschleife racing line | modeled lap {modeled:.2f} s'
if reference:
    title+=f" | archived model {reference['idealizedSteadyLapTimeSeconds']:.2f} s"
fig.suptitle(title,fontsize=16)
fig.savefig(OUT/'physical_corridor_line_speed.png',dpi=150);plt.close(fig)

with (OUT/'station_summary.csv').open('w',newline='') as file:
    fields=['stationM','lineDistanceM','posX','posY','posZ','physicalWidthM','navigationWidthM','bankDeg','offsetM','lateralCurvature',
            'normalCurvature','targetSpeedKph','localCeilingKph','predictedNormalLoadG','requiredLateralG','pedalPhase','coastCalibrationAvailable','junctionBoundsUnverified','bindingCeilingStationM','bindingDirection']
    writer=csv.DictWriter(file,fields);writer.writeheader()
    for r,l,e in zip(corridor['stations'],line['stations'],speed['stations']):
        writer.writerow(dict(stationM=r['stationM'],lineDistanceM=l['lineDistanceM'],posX=l['posXYZ'][0],posY=l['posXYZ'][1],posZ=l['posXYZ'][2],
            physicalWidthM=r['physicalWidthM'],navigationWidthM=r['navigationLeftM']-r['navigationRightM'],bankDeg=np.degrees(r['bankRad']),
            **{k:l[k] for k in ('offsetM','lateralCurvature','normalCurvature','junctionBoundsUnverified')},
            **{k:e[k] for k in ('targetSpeedKph','localCeilingKph','predictedNormalLoadG','requiredLateralG','pedalPhase','coastCalibrationAvailable','bindingCeilingStationM','bindingDirection')}))

checks=json.loads((ARCHIVE/'sources/export_validation.json').read_text())
summary=['# Physical map → line → speed model','',
'The calibrated speed envelope estimates travel time along each line. BeamNG lap times and controller behavior are recorded separately.','',
'## Geometry evidence','',
f"- Exported all12 Nordschleife collision details: {sum(corridor['materialTriangles'].values()):,} triangles with material labels."
' Asphalt/Karussell, curb, grass and astroturf are distinct physical mesh groups.',
f"- {len(corridor['stations']):,} cross-sections around {corridor['lengthM']/1000:.3f}km; spacing {corridor['stationStepM']:.3f}m; zero unresolved physical surface sections.",
f"- Live collision verification: {checks['samples']} points, {checks['misses']} misses, maximum height error {checks['maxHeightErrorM']*1000:.4f}mm.",
'- Barrier rays cover every station, both sides, at .25/.6/1.1m above the local banked road surface.',
'- Material-defined asphalt can extend outside or stop inside the navigation decal. Full measurements and differences are retained in corridor.json.',
'- Wide connected asphalt can include junctions/pits.124 stations retain navigation bounds pending race-limit verification; they are flagged, not declared surveyed legal track limits.','',
'## Line evidence','',
'The optimizer balances integrated curvature with distance and apex speed when a pace weight is enabled. The common forward and backward speed solver compares the resulting lines.',
f"- Applied pace weight {line['optimizer'].get('paceWeight',0):g}.",
f"- Fresh Scintilla GT3 dimensions: {cap['vehicle']['widthM']:.3f}m width, {cap['vehicle']['lengthM']:.3f}m length, {cap['vehicle']['nodeMassKg']:.2f}kg node mass.",
f"- Closed periodic spline: position and tangent closure errors {line['validation']['loopPositionErrorM']:.1g}m / {line['validation']['loopTangentError']:.1g}.",
f"- Candidate line arc length {line['lineLengthM']:.2f}m, distinct from navigation distance {line['lengthM']:.2f}m.",
f"- {line['validation']['denseSamples']:,} samples at0.5m of actual spline arc length: {line['validation']['footprintViolations']} material violations and {line['validation']['wallFootprintViolations']} collision-wall/body-box intersections, with0.5m lateral tracking allowance.",
f"- Maximum spline-to-road height difference {line['validation']['maxSplineSurfaceHeightErrorM']*100:.2f}cm; continuous steering dynamics still require runtime verification.",
'- Refinement bounds are persisted with an input fingerprint so regeneration does not discard successful clearance corrections.','',
'## Capability and speed evidence','',
f"Fit {cap['settledSamples']:,} screened samples from six runs, including the earlier set-speed reference. "
'Wheel normal loads are corrected for gravity and measured world acceleration using collision-surface normals before fitting the speed-squared aerodynamic residual.',
f"The fitted coefficient is {cap['aeroDownforceModel']['coefficient']:.7f}/m; the minimum per-run coefficient used for the candidate is {speed['aerodynamicCoefficient']:.7f}/m. "
f"Median fit residual is {cap['aeroDownforceModel']['residualMedianMps2']:.2f}m/s²; per-run p90 residuals are retained. "
'This is evidence of load growing with speed, not an independent measurement of maximum tire grip.',
'The candidate force model combines engine friction-coefficient estimates, predicted normal load, banking, crest/compression curvature and a separate longitudinal braking reserve. '
'Measured engine-force bins constrain the forward pass. Coasting remains calibrated only in the previously verified narrow third-gear range; missing coverage is explicit.',
f"The engine envelope uses {sum(v['source']=='straightDriveConsensus' for v in speed['engineForceBins'].values())} multi-run straight/full-throttle consensus bins, with achieved-force fallback labeled separately. No new sustained coast bins met the multi-run screen.",
f"Acceptance is incomplete: {speed['acceptance']['coastCoveredStations']} candidate stations currently match that coast bin, "
f"and {speed['acceptance']['stationsBelowObservedSettledLoad']} predicted stations fall below the minimum screened recorded normal load "
f"({speed['acceptance']['minimumObservedSettledLoadG']:.3f}g). These need diagnosis/calibration before enabling the candidate, rather than being treated as validated driving capability.",
f"The numerical steady-lap solver converged in {speed['solverSweeps']} sweeps. Its idealized time is {speed['idealizedSteadyLapTimeSeconds']:.2f}s. "
'That excludes tracking/controller errors and is NOT an achieved lap time or a promised gain. '
'The evidence speed-domain boundary is not a new runtime cap.','',
'## Files and reproduction','',
'- corridor.json: physical road intervals, material transitions, bank, elevation and navigation differences.',
'- line_candidate.json: periodic line, actual curvature components, dimensions, bounds and dense validation.',
'- line_uniform_arc.json: 0.5m line-distance samples with 3D position, normal, tangent, pitch, bank and curvature components.',
'- capability.json and capability_evidence.jsonl: fit, residuals, achieved force/gear bins and source runs.',
'- performance_challenges.json: position-matched faster passages, line-vs-force classification and inherited constraint locations. Historical thermal authority was not logged, so these are not condition-matched no-Kagoni validations.',
'- speed_candidate.json and station_summary.csv: speed, load, force demand, acceleration/coast/brake phase and unknowns.',
'- sources/: hashed survey records and a durable compressed collision-triangle cache, independent of the temporary export directory.',
'- tools/test_gt3_surface_pipeline.py: synthetic material gaps, actual arc-length gradient/outer-radius behavior, banking, aero, crests and combined-force checks.','',
'Next work: audit junction race bounds, validate force-envelope feasibility, integrate the accepted model into native planning with provenance/telemetry, '
'then verify controller behavior and measured pace. The full user goal remains active.','',
'![Physical corridor and line](physical_corridor_line_speed.png)','']
(OUT/'REVIEW.md').write_text('\n'.join(summary),encoding='utf-8')
print('Rendered physical_corridor_line_speed.png, station_summary.csv and REVIEW.md')
