"""Render the measured speed comparison; no inferred speed floors."""
import collections
import hashlib
import json
from pathlib import Path
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'reports/low_target_investigation'
p=json.loads((OUT/'all_examples.json').read_text())
nodes=p['nodes']
plt.style.use('dark_background')
fig,axes=plt.subplots(2,2,figsize=(15,9),layout='constrained')
for ax,(lo,hi,title) in zip(axes.flat,[(200,280,'Poststrasse / Fuchsroehre'),(420,460,'Breidscheid'),
                                      (780,835,'Bruennchen / Eiskurve'),(980,1030,'Doettinger Hoehe / Antoniusbuche')]):
    indexed={n['node']:n for n in nodes}
    x=list(range(lo,hi+1))
    for field,label,color,style in [('normalKph','Controlled actual','#63c9ef','-'),
                                  ('normalTargetKph','Controlled target','#f7ac55','--')]:
        ax.plot(x,[indexed.get(i,{}).get(field,float('nan')) for i in x],style,color=color,label=label,lw=1.7)
    selected=[n for n in nodes if lo<=n['node']<=hi and n['qualifiedSamples']>=3]
    ax.scatter([n['node'] for n in selected],[n['qualifiedReferenceKph'] for n in selected],
               color='#89e69c',s=15,label='Screened set-speed observations',zorder=4)
    old=[]
    for n in nodes:
        if not lo<=n['node']<=hi:continue
        for r in n['referenceByRun']:
            if r['run']=='20261107T180036Z_462458' and r['screenedSamples']>=3:
                old.append((n['node'],r['screenedMedianKph']))
    ax.scatter([n for n,v in old],[v for n,v in old],edgecolors='#e58ee7',facecolors='none',
               marker='s',s=32,label='Earlier sample lap (Nov 7)',zorder=5)
    ax.set(title=title,xlabel='Mission node (not native path index)',ylabel='Speed (km/h)')
    ax.grid(alpha=.18);ax.set_xlim(lo,hi)
handles,labels=axes.flat[0].get_legend_handles_labels()
fig.legend(handles,labels,loc='outside lower center',ncol=2,fontsize=10)
fig.suptitle('Set-speed pace evidence against three controlled laps',fontsize=18)
fig.savefig(OUT/'speed_comparison.png',dpi=150)
plt.close(fig)

partial=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current/gt3_fulltelemetry_20261109T205952Z_162472_veh_38073.jsonl'
partialSummary={}
if partial.exists():
    samples=[]
    for line in partial.open():
        try:r=json.loads(line)
        except ValueError:continue
        if r.get('type')=='sample':samples.append(r)
    if samples:
        r=samples[-1]
        partialSummary=dict(file=str(partial),samples=len(samples),last={k:r.get(k) for k in
            ('simTime','nearestNodeId','sectorName','speedKph','targetSpeed','brake')},
            maxAbsSlipDeg=max(abs(r.get('bodySlipAngleDeg') or 0) for r in samples),
            note='Partial 70-second run; kept separate from three completed controlled laps. Null speedMode is unset, not evidence of set-speed.')
        (OUT/'latest_partial.json').write_text(json.dumps(partialSummary,indent=2))

lines=['# Low-target investigation','',
'Compared six recorded runs: three mixed set-speed references (including the agreed Nov 7 sample) and three completed normal-mode controls. '
'Matched 689 mission nodes across 39 mission sector labels. The latest partial run is recorded separately in latest_partial.json. '
'These are telemetry comparisons, not a video review or a new live validation.','',
'## What the earlier sample establishes','',
'The Nov 7 sample alone has 162 matched nodes with at least three screened samples exceeding the controlled median by more than 8 km/h. '
'It is meaningful evidence against individual low targets. It is not a prescription to disable every brake request.','',
'| Mission node | Mission sector label | Earlier sample km/h | Screened set km/h | Controlled km/h | Controlled target km/h |',
'|---:|---|---:|---:|---:|---:|']
for i in (240,245,439,441,800,806,996,1015):
    n=next(n for n in nodes if n['node']==i)
    old=next((r['screenedMedianKph'] for r in n['referenceByRun'] if r['run']=='20261107T180036Z_462458'),None)
    old=f'{old:.1f}' if old is not None else 'unavailable'
    lines.append(f"| {i} | {n['sector']} | {old} | {n['qualifiedReferenceKph']:.1f} | {n['normalKph']:.1f} | {n['normalTargetKph']:.1f} |")
lines += ['', 'Medians use samples within the same mission-node interval; they do not imply identical tire paths. '
'The JSON preserves every matched node, per-reference-run medians, brake fraction, throttle, limiting reason, future-point coordinates and matching evidence. '
'Screening checks local slip, wheel load, estimated road clearance and a ±5 s incident window; it does not certify cumulative vehicle damage or safe speed.', '',
'## Three causes, with different remedies','',
'1. **Artificial force-budget loss — source corrected in isolation.** Our .75 braking reserve was passed as both longitudinal and lateral capacity. '
'At 9 m/s² lateral demand, a true 10 m/s² lateral budget and 7.5 m/s² longitudinal budget incorrectly produced zero available braking. '
'Separate axes give 3.27 m/s² with the elliptical model. The correction changes seven source lines in nativeAi.lua. '
'It preserves local corner ceilings, the .75 straight-line braking reserve, traffic/stop constraints, steering and coast calibration. '
'The line optimizer remains disconnected. This restores a previously investigated correction without the failed optimizer package.','',
'Production-solver replay on 845 sampled braking plans gives these median first-point target changes. '
'It reconstructs captured physical ceilings, sets traffic/stop restrictions to infinity for sensitivity testing, and keeps the captured endpoint. '
'It is not a live lap, pedal prediction or promised pace gain:','',
'| Sector | Replay samples | Median target increase km/h |','|---|---:|---:|']
for s in ('Fuchsroehre Compression Dip','Bruennchen Double Rights','Eiskurve Off-Camber','Kesselchen 3km Uphill Power'):
    r=p['forceAxisReplay'][s]
    lines.append(f"| {s} | {r['samples']} | {r['medianFirstPointTargetDeltaKph']:.2f} |")
lines += ['',
'2. **Planned geometry differs from the faster actual path.** At request node 996, the normal plan binds to native path index 979 '
'(not mission node 979), approximately 74 m from the car. Its curvature is 0.003590/m and horizontal ceiling 230.6 km/h. '
'A screened set-speed sample within 1.23 m of that planned future point reached 280.1 km/h with yaw/speed curvature 0.001899/m. '
'That is a candidate to inspect node spacing, planned offsets, curvature smoothing and the actual tire path. '
'It does not justify a global curvature reduction; yaw curvature has different filtering and transient behavior.','',
'3. **Cornering capability may be underestimated even where curvature agrees.** At request node 439, future native index 450 '
'has curvature 0.007779/m and a 154.0 km/h ceiling. A screened sample within 2.11 m reached 231.4 km/h, '
'with yaw/speed curvature 0.007930/m and sampled body lateral acceleration 2.06 g. '
'This challenges the force model, rather than proving every restriction is a curvature spike. '
'Check wheel normal loads/peak forces, bank angle, transient sideslip and sustained acceleration before fitting speed-dependent capability. '
'The friction coefficient logged as measuredGrip is an AI estimate, not a measured maximum tire-force envelope.','',
'The report has 306 future-point spatial matches; 90 exceed the corresponding horizontal ceiling by more than 8 km/h. '
'These overlap across adjacent request nodes and are not 90 independent corners. '
'Among matched nodes, the majority limiting reason is horizontal curvature at 611 nodes and horizon endpoint at 78. '
'Some targets already rise while actual speed remains low, showing momentum loss from earlier restrictions.','',
'## Required sequence for the remaining fix','',
'- Validate the isolated force-axis correction against the archived 8:04.36 lap before adding another controller change. Compare actual speed, native target, brake duration, line error, slip, damage and estimated edge overrun at the same nodes. '
'Accept it only if the pace gain does not restore grass excursions or crashes.',
'- For geometry mismatches, inspect the native point triplets and the faster recorded tire path at the exported world coordinates. '
'Correct demonstrably stale or over-curved line geometry inside verified asphalt boundaries. Keep the failed line optimizer disabled.',
'- For similar-curvature capability mismatches, fit a bounded speed/load-dependent lateral-force model from repeated settled samples, separating banking, aero load, braking and damage. '
'Use observed force bins as achieved lower bounds, not certified grip maxima. Aggression must not substitute for this calibration.',
'- Re-evaluate throttle/coast/brake against the corrected future speed envelope. Full throttle is appropriate when the forecast stays feasible; lift is appropriate when measured drag suffices. '
'Brake only for a remaining physical, traffic or stopping requirement. No sector-wide brake suppression or unconditional speed floors were added.','',
'## Verification and deployment state','',
'Passed: production linear/elliptical force evaluators, native LuaJIT syntax and speed solvers including traffic/stop constraints, '
'coast feasibility, acceleration scope, steering preview, and investigation replay/world-matching checks. '
'The pre-change source is in before_fix/nativeAi.lua. The running controller was not hot-reloaded. '
'MCP returned no loaded vehicles during review, so the source correction has not been live-validated. '
'Existing partial telemetry predates this correction.','',
'![Speed comparison](speed_comparison.png)','']
(OUT/'REVIEW.md').write_text('\n'.join(lines),encoding='utf-8')
hashes={str(path.relative_to(ROOT)):hashlib.sha256(path.read_bytes()).hexdigest() for path in
        [ROOT/'lua/vehicle/gt3/nativeAi.lua',OUT/'before_fix/nativeAi.lua',OUT/'all_examples.json']}
(OUT/'source_hashes.json').write_text(json.dumps(hashes,indent=2))
print('Rendered REVIEW.md, speed_comparison.png, latest_partial.json and source_hashes.json')
