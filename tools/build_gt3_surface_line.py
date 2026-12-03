"""Closed minimum-bending line constrained by measured road and barriers.

Produces an offline candidate and explicit acceptance evidence. It never enables
a runtime controller merely because an optimization or a unit test passed.
"""
import json
import hashlib
from pathlib import Path
import numpy as np
from scipy import sparse
from scipy.interpolate import CubicSpline
from scipy.optimize import OptimizeResult,minimize
from gt3_surface_model import load_collision,CollisionSurface,surface_directory,barriers_path
from gt3_line_geometry import load_barrier_survey,barrier_interval,uniform_arc_samples,longitudinal_footprint_offsets,footprint_box_center,front_reference_body_frame
from gt3_wall_geometry import wall_intersections

ROOT=Path(__file__).resolve().parents[1]
DIRECTORY=surface_directory()
OUT=ROOT/'reports/surface_model'

def input_fingerprint(out=None,directory=None):
    out=out or OUT;directory=directory or DIRECTORY
    files=[out/'corridor.json',barriers_path(directory),directory/'vehicle_dimensions.json',out/'steering_calibration.json']
    return hashlib.sha256(b'front_kinematic_body_footprint_v3'+b''.join(hashlib.sha256(p.read_bytes()).digest() for p in files)).hexdigest()

def line_objective(center,left,pace_weight=0,apex_weights=None):
    n=len(center);rows=np.repeat(np.arange(n),3)
    cols=np.column_stack(((np.arange(n)-1)%n,np.arange(n),(np.arange(n)+1)%n)).ravel()
    ds=float(np.mean(np.linalg.norm(np.roll(center,-1,axis=0)-center,axis=1)))
    d1=sparse.csr_matrix((np.tile([-.5/ds,0,.5/ds],n),(rows,cols)),shape=(n,n))
    d2=sparse.csr_matrix((np.tile([1.,-2.,1.],n)/ds**2,(rows,cols)),shape=(n,n))
    operators=[d@sparse.diags(left[:,k]) for d,k in ((d1,0),(d1,1),(d2,0),(d2,1))]
    base=[d@center[:,k] for d,k in ((d1,0),(d1,1),(d2,0),(d2,1))]
    weights=np.ones(n) if apex_weights is None else np.asarray(apex_weights)
    if weights.shape!=(n,) or not np.all(np.isfinite(weights)) or np.any(weights<=0):
        raise ValueError('Expected one finite positive pace weight per station')
    # Below this curvature, a straight has a finite cost per metre because
    # engine speed and acceleration still limit travel time.
    straight_curvature_sq=.0025**2
    def objective(offset):
        u,v,w,z=[a@offset+b for a,b in zip(operators,base)]
        q=np.maximum(u*u+v*v,1e-8);cross=u*z-v*w
        # Integral kappa^2 ds, accounting for the line's ACTUAL arc length.
        # Fixed-station second differences alone incorrectly prefer shrinking
        # a circular line inward, even though its physical curvature increases.
        cost=1000*ds*np.sum(cross*cross/q**2.5)+1e-3*(offset@offset)
        cross_gradient=2000*cross/q**2.5
        tangent_gradient=-2500*cross*cross/q**3.5
        if pace_weight:
            curve_sq=cross*cross/q**3
            corner=curve_sq+straight_curvature_sq
            rate=corner**.25
            root_q=np.sqrt(q)
            pace=pace_weight*weights
            cost+=ds*np.sum(pace*root_q*rate)
            slope=.25*corner**(-.75)
            cross_gradient+=pace*root_q*slope*2*cross/q**3
            tangent_gradient+=pace*(.5*rate/root_q-3*root_q*slope*curve_sq/q)
        partials=[cross_gradient*z+2*u*tangent_gradient,
                  -cross_gradient*w+2*v*tangent_gradient,
                  -cross_gradient*v,cross_gradient*u]
        gradient=2e-3*offset
        for a,partial in zip(operators,partials):gradient=gradient+ds*(a.T@partial)
        return cost,gradient
    return objective

def optimize_line(center,left,low,high,initial=None,*,pace_weight=0,apex_weights=None):
    objective=line_objective(center,left,pace_weight,apex_weights)
    n=len(center)
    initial=np.clip(np.zeros(n) if initial is None else initial,low,high)
    result=minimize(objective,initial,jac=True,bounds=list(zip(low,high)),method='L-BFGS-B',
        options=dict(maxiter=5000,ftol=1e-8,gtol=1e-5,maxcor=30))
    return result,objective(initial)[0]

def make_line(out=None,directory=None,*,pace_weight=0,apex_weights=None,initial=None,offsets=None):
    out=out or OUT;directory=directory or DIRECTORY
    corridor=json.loads((out/'corridor.json').read_text())
    dimensions=json.loads((directory/'vehicle_dimensions.json').read_text())
    steering=json.loads((out/'steering_calibration.json').read_text())
    front_to_rear_axle=steering['frontReferenceToRearAxleM']
    barrier_file,barriers=load_barrier_survey(directory)
    assert len(barriers)==len(corridor['stations']),'Incomplete barrier survey'
    triangles,materials,sources=load_collision(directory);surface=CollisionSurface(triangles,materials)
    rows=corridor['stations'];center=np.array([r['navigationPosXYZ'] for r in rows]);tangent=np.array([r['tangentXYZ'] for r in rows])
    left=np.column_stack((-tangent[:,1],tangent[:,0],np.zeros(len(rows))));left/=np.linalg.norm(left,axis=1)[:,None]
    low=[];high=[];ambiguous=[];margin=dimensions['widthM']/2+.5
    # Account for the rectangle's curved sweep before optimization. The final
    # dense check below still decides whether this sampled approximation fits.
    ds=corridor['stationStepM']
    center_k=np.linalg.norm(np.roll(tangent,-1,axis=0)-np.roll(tangent,1,axis=0),axis=1)/(2*ds)
    sweep_reserve=.08+.5*(dimensions['lengthM']/2)**2*center_k
    prior_bad_path=out/'line_footprint_violations.json'
    prior_bad=json.loads(prior_bad_path.read_text()) if prior_bad_path.exists() else []
    refinements=np.zeros((len(rows),2))
    for failure in prior_bad:
        if failure.get('lineReference')!='front':continue
        index=int(round(failure['stationM']/ds))%len(rows)
        side=0 if failure['side']==-1 else 1
        for delta in (-1,0,1):refinements[(index+delta)%len(rows),side]=.2
    for i,row in enumerate(rows):
        a,b=row['roadInterval']['low'],row['roadInterval']['high']
        nav_width=row['navigationLeftM']-row['navigationRightM']
        # Wide connected tarmac at junctions/pits does not prove legal race bounds.
        if b-a>1.6*nav_width:
            ambiguous.append(i);a=max(a,row['navigationRightM']);b=min(b,row['navigationLeftM'])
        survey=barriers[round(row['stationM'],3)]
        a,b,_=barrier_interval(center[i],left[i],survey,a,b)
        low.append(a+margin+sweep_reserve[i]);high.append(b-margin-sweep_reserve[i])
    low=np.array(low);high=np.array(high)
    fingerprint=input_fingerprint(out,directory);constraint_file=out/'line_constraints.json'
    if constraint_file.exists():
        prior=json.loads(constraint_file.read_text())
        if prior['inputFingerprint']==fingerprint:
            low=np.maximum(low,np.array(prior['low']));high=np.minimum(high,np.array(prior['high']))
    # Each failed dense check tightens the persisted bound further. Taking
    # max(base + .2, previous) alone stalled permanently after the first pass.
    low+=refinements[:,0];high-=refinements[:,1]
    # A violating spline can sit well inside a loose bound. Tightening that
    # bound alone need not move the next optimizer seed at all. Cut relative
    # to the actual failed line so each refinement makes geometric progress.
    prior_line_path=out/'line_candidate.json'
    if prior_line_path.exists():
        prior_line_data=json.loads(prior_line_path.read_text())
        if prior_line_data.get('inputFingerprint')==fingerprint and prior_line_data.get('lineReference')=='front':
            previous_offsets=np.array([r['offsetM'] for r in prior_line_data['stations']])
            for failure in prior_bad:
                if failure.get('lineReference')!='front':continue
                index=int(round(failure['stationM']/ds))%len(rows)
                for delta in (-1,0,1):
                    j=(index+delta)%len(rows)
                    move=max(.1,float(failure.get('requiredOffsetShiftM',.1)))
                    if failure['side']==1:high[j]=min(high[j],previous_offsets[j]-move)
                    else:low[j]=max(low[j],previous_offsets[j]+move)
    assert np.all(low<=high),'Vehicle cannot fit within measured corridor at some stations'
    constraint_file.write_text(json.dumps(dict(inputFingerprint=fingerprint,low=low.tolist(),high=high.tolist()),separators=(',',':')))
    seed=initial
    prior_line=out/'line_candidate.json'
    if prior_line.exists():
        prior=json.loads(prior_line.read_text())
        if prior.get('inputFingerprint')==fingerprint:seed=np.array([r['offsetM'] for r in prior['stations']])
    if offsets is None:
        result,original_cost=optimize_line(center,left,low,high,seed,pace_weight=pace_weight,apex_weights=apex_weights)
    else:
        offsets=np.asarray(offsets)
        if offsets.shape!=low.shape or not np.all(np.isfinite(offsets)):
            raise ValueError('Expected one finite line offset per station')
        offsets=np.clip(offsets,low,high)
        original_cost=line_objective(center,left)(offsets)[0]
        result=OptimizeResult(x=offsets,success=True,nit=0,fun=original_cost,
            message='Local blend selected by calibrated traversal time')
    offset=result.x;positions=center+left*offset[:,None]
    for i,position in enumerate(positions):
        hit=surface.vertical_hit(position)
        assert hit and hit['material'] in ('asph','karussel'),f'Candidate left physical road at station {i}'
        position[2]=hit['z']
    s=np.array([r['stationM'] for r in rows]);length=corridor['lengthM']
    spline=CubicSpline(np.r_[s,length],np.vstack((positions,positions[0])),axis=0,bc_type='periodic')
    dense_arc,dense_s,arc_parameter,arc_distance=uniform_arc_samples(spline,length,.5)
    dense=spline(dense_s);derivative=spline(dense_s,1)
    direction=derivative/np.linalg.norm(derivative,axis=1)[:,None]
    d2=spline(dense_s,2)
    curvature_vector=(d2-direction*np.sum(direction*d2,axis=1)[:,None])/np.sum(derivative*derivative,axis=1)[:,None]
    curvature=np.linalg.norm(np.cross(derivative,d2),axis=1)/np.linalg.norm(derivative,axis=1)**3
    bad=[];seam_supports=0;max_height_error=0;wall_bad=[];dense_normals=np.zeros_like(dense)
    # Sampled swept rectangle, including a0.5m lateral tracking allowance.
    for i in range(len(dense_s)):
        if i%5000==0:print(f'Dense footprint {i}/{len(dense_s)}',flush=True)
        center_hit=surface.vertical_hit(dense[i])
        road_up=np.array(center_hit['normal']) if center_hit else np.array([0.,0.,1.])
        road_left=np.cross(road_up,direction[i]);road_left/=np.linalg.norm(road_left)
        kL=float(np.dot(curvature_vector[i],road_left))
        fwd,lateral=front_reference_body_frame(direction[i],road_up,kL,front_to_rear_axle)
        for longitudinal in longitudinal_footprint_offsets(dimensions['lengthM'],'front'):
            for side in (-1,1):
                probe=dense[i]+fwd*longitudinal+lateral*(side*margin)
                hit=surface.support_hit(probe)
                if hit and hit.get('enclosedMeshSeam'):seam_supports+=1
                if not hit or hit['material'] not in ('asph','karussel'):
                    # Measure the lateral distance from this failed probe back
                    # to drivable asphalt, so the repair cut(s) restore
                    # feasibility in one pass instead of 0.1 m per pass.
                    shift=.1;t=0.
                    while t<margin+1.:
                        t+=.05
                        candidate=surface.support_hit(probe-lateral*side*t)
                        if candidate and candidate['material'] in ('asph','karussel'):
                            shift=t+.08;break
                    bad.append(dict(lineReference='front',stationM=float(dense_s[i]),lineDistanceM=float(dense_arc[i]),longitudinalM=float(longitudinal),side=side,
                                    material=hit and hit['material'],requiredOffsetShiftM=shift,shiftSource='asphalt_march'));break
            else:continue
            break
        center_hit=surface.vertical_hit(dense[i])
        if center_hit:
            dense_normals[i]=center_hit['normal']
            max_height_error=max(max_height_error,abs(center_hit['z']-dense[i,2]))
            walls=wall_intersections(surface,footprint_box_center(dense[i],fwd,dimensions['lengthM'],'front'),fwd,np.array(center_hit['normal']),
                                     dimensions['widthM']+1.,dimensions['lengthM'],dimensions['heightM'])
            if walls:
                wall_center=surface.triangles[walls[0]].mean(axis=0)
                side=1 if np.dot(wall_center-dense[i],lateral)>=0 else -1
                normal=surface.normals[walls[0]]
                body_center=footprint_box_center(dense[i],fwd,dimensions['lengthM'],'front')+road_up*dimensions['heightM']*.5
                distance=abs(float(np.dot(body_center-surface.triangles[walls[0],0],normal)))
                support=dimensions['lengthM']*.5*abs(float(np.dot(fwd,normal)))+margin*abs(float(np.dot(lateral,normal)))+dimensions['heightM']*.5*abs(float(np.dot(road_up,normal)))
                road_normal=np.array([-direction[i,1],direction[i,0],0.]);road_normal/=np.linalg.norm(road_normal)
                shift=max(.1,(support-distance+.08)/max(.25,abs(float(np.dot(road_normal,normal)))))
                failure=dict(requiredOffsetShiftM=shift,lineReference='front' ,stationM=float(dense_s[i]),lineDistanceM=float(dense_arc[i]),side=side,
                             kind='wall_box_intersection',triangle=walls[0])
                wall_bad.append(failure)
    node_derivative=spline(s,1);node_direction=node_derivative/np.linalg.norm(node_derivative,axis=1)[:,None]
    second=spline(s,2)
    node_curvature=(second-node_direction*np.sum(node_direction*second,axis=1)[:,None])/np.sum(node_derivative*node_derivative,axis=1)[:,None]
    stations=[]
    node_arc=np.interp(s,arc_parameter,arc_distance)
    segment_lengths=np.diff(np.r_[node_arc,arc_distance[-1]])
    for i,row in enumerate(rows):
        hit=surface.vertical_hit(positions[i]);normal=np.array(hit['normal']);local_left=np.cross(normal,node_direction[i]);local_left/=np.linalg.norm(local_left)
        stations.append(dict(stationM=row['stationM'],lineDistanceM=float(node_arc[i]),posXYZ=positions[i].tolist(),tangentXYZ=node_direction[i].tolist(),
            normalXYZ=normal.tolist(),leftXYZ=local_left.tolist(),offsetM=float(offset[i]),minOffsetM=float(low[i]),maxOffsetM=float(high[i]),
            lateralCurvature=float(np.dot(node_curvature[i],local_left)),normalCurvature=float(np.dot(node_curvature[i],normal)),
            material=hit['material'],junctionBoundsUnverified=i in ambiguous))
    result_report=dict(schemaVersion=1,lineReference='front',chassisOrientation='rear_axle_kinematic',frontReferenceToRearAxleM=front_to_rear_axle,inputFingerprint=fingerprint,level=corridor['level'],vehicle=dimensions,lengthM=length,
        clearanceM=.5,geometrySweepReserveM=sweep_reserve.tolist(),lineLengthM=float(arc_distance[-1]),segmentLengthsM=segment_lengths.tolist(),
        barrierSource=str(barrier_file),barrierSha256=hashlib.sha256(barrier_file.read_bytes()).hexdigest(),
        refinementStations=int(np.count_nonzero(refinements.sum(axis=1))),
        optimizer=dict(success=bool(result.success),message=str(result.message),iterations=result.nit,
            initialBendingCost=original_cost,finalBendingCost=float(result.fun),
            paceWeight=pace_weight),
        validation=dict(enclosedMeshSeamSupportSamples=seam_supports,meshSeamSupportRadiusM=.02,denseStepM=.5,denseSamples=len(dense_s),footprintViolations=len(bad),
            wallFootprintViolations=len(wall_bad),firstWallFootprintViolations=wall_bad[:30],
            firstFootprintViolations=bad[:30],maxSplineSurfaceHeightErrorM=max_height_error,
            maxSpatialCurvaturePerM=float(curvature.max()),
            samplingBasis='actual spline arc length; stationM remains navigation correspondence',
            maxCurvatureGradientPerM2=float(np.max(abs(np.gradient(curvature,dense_arc)))),
            unresolvedJunctionStations=len(ambiguous),loopPositionErrorM=float(np.linalg.norm(spline(0)-spline(length))),
            loopTangentError=float(np.linalg.norm(spline(0,1)-spline(length,1)))),
        runtimeEnabled=False,stations=stations,
        limitations=['The line objective balances bending, distance and apex pace. The full speed envelope ranks validated candidates.',
            'Dense rectangle checks approximate sampled footprint; vehicle dynamics and tracking remain to validate.',
            'Wide asphalt junctions use navigation bounds pending race-limit verification; flagged explicitly.',
            'Spline heights approximate the collision surface between points; surface errors are reported.'])
    (out/'line_candidate.json').write_text(json.dumps(result_report,separators=(',',':')))
    dense_left=np.cross(dense_normals,direction)
    dense_left/=np.maximum(1e-12,np.linalg.norm(dense_left,axis=1))[:,None]
    (out/'line_uniform_arc.json').write_text(json.dumps(dict(stepM=.5,lengthM=float(arc_distance[-1]),
        samples=[dict(lineDistanceM=float(dense_arc[i]),stationM=float(dense_s[i]),posXYZ=dense[i].tolist(),
                      tangentXYZ=direction[i].tolist(),normalXYZ=dense_normals[i].tolist(),
                      curvaturePerM=float(curvature[i]),lateralCurvature=float(np.dot(curvature_vector[i],dense_left[i])),
                      normalCurvature=float(np.dot(curvature_vector[i],dense_normals[i])),
                      pitchRad=float(np.arcsin(np.clip(direction[i,2],-1,1))),
                      bankAngleRad=float(np.arcsin(np.clip(dense_left[i,2],-1,1))))
                 for i in range(len(dense_s))]),separators=(',',':')))
    (out/'line_footprint_violations.json').write_text(json.dumps(bad+wall_bad,separators=(',',':')))
    print(json.dumps({
        'optimizer': result_report['optimizer'],
        'geometry': {key:result_report['validation'][key] for key in
                     ('denseSamples','footprintViolations','wallFootprintViolations','maxSplineSurfaceHeightErrorM')},
    },indent=2),flush=True)

if __name__=='__main__':make_line()
