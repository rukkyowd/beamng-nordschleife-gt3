"""Shared survey frames and spline arc-length measurements (metres)."""
import json
import numpy as np
from scipy.integrate import cumulative_trapezoid
from scipy.spatial import cKDTree
from gt3_surface_model import barriers_path


def load_barrier_survey(directory=None):
    path=barriers_path(directory)
    rows={}
    for line in path.open(encoding='utf-8'):
        r=json.loads(line)
        if r.get('type')=='sample':rows[round(r['stationM'],3)]=r
    return path,rows


def barrier_interval(center,left,survey,low,high):
    """Project actual hits into the consumer's station frame, not the ray frame.

    Legacy synthetic hits accidentally stored the ray origin as posXYZ. Rebuild
    those hits from their documented distance convention rather than treating
    their stored origin as a zero-distance wall.
    """
    center=np.asarray(center);left=np.asarray(left);changed=False
    for hit in survey.get('hits',[]):
        if not hit.get('verticalObstacle'):continue
        point=np.asarray(hit['posXYZ'],dtype=float)
        if hit.get('synthetic') and not hit.get('worldHitPositionVerified'):
            origin=np.asarray(survey['posXYZ'],dtype=float)
            direction=np.asarray(survey['leftDirectionXYZ'],dtype=float)
            point=origin+direction*float(hit['distanceM'])*hit['side']
        offset=float(np.dot((point-center)[:2],left[:2]))
        if hit['side']==1:
            if offset<high:high=offset;changed=True
        else:
            if offset>low:low=offset;changed=True
    return low,high,changed


def spline_arc_table(spline,parameter_length,integration_step=.1):
    parameter=np.r_[np.arange(0,parameter_length,integration_step),parameter_length]
    speed=np.linalg.norm(spline(parameter,1),axis=1)
    if np.any(speed<1e-6):raise ValueError('Spline has a stationary point/cusp')
    arc=np.r_[0.,cumulative_trapezoid(speed,parameter)]
    return parameter,arc


def uniform_arc_samples(spline,parameter_length,step=.5):
    parameter,arc=spline_arc_table(spline,parameter_length)
    distances=np.arange(0,arc[-1],step)
    return distances,np.interp(distances,arc,parameter),parameter,arc


def project_samples(points,centers,station,length):
    """Closest segment, preserving fractional station rather than nearest node."""
    points=np.asarray(points);centers=np.asarray(centers);station=np.asarray(station)
    _,nearest=cKDTree(centers).query(points,k=min(4,len(centers)))
    if nearest.ndim==1:nearest=nearest[:,None]
    indices=np.concatenate((nearest,(nearest-1)%len(centers)),axis=1)
    start=centers[indices];delta=centers[(indices+1)%len(centers)]-start
    fraction=np.clip(np.sum((points[:,None,:]-start)*delta,axis=2)/np.maximum(1e-12,np.sum(delta*delta,axis=2)),0,1)
    projected=start+delta*fraction[:,:,None]
    d2=np.sum((points[:,None,:]-projected)**2,axis=2);best=np.argmin(d2,axis=1);row=np.arange(len(points))
    index=indices[row,best];t=fraction[row,best]
    ds=(station[(index+1)%len(station)]-station[index])%length
    return index,t,projected[row,best],np.sqrt(d2[row,best]),(station[index]+ds*t)%length


def longitudinal_footprint_offsets(length,reference):
    if length<=0:raise ValueError('Positive vehicle length required')
    if reference=='front':return (-length,-length/2,0.)
    if reference=='center':return (-length/2,0.,length/2)
    raise ValueError('Unknown footprint reference')

def footprint_box_center(position,direction,length,reference):
    longitudinal_footprint_offsets(length,reference)
    return np.asarray(position)-np.asarray(direction)*(length/2 if reference=='front' else 0.)


def front_reference_body_frame(tangent,up,lateral_curvature,front_to_rear_axle):
    """Rear-axle bicycle orientation for a front-reference trajectory.
    For a circular path sin(beta)=front_to_rear_axle * kappa_front.
    """
    up=np.asarray(up,dtype=float);up/=np.linalg.norm(up)
    forward=np.asarray(tangent,dtype=float)-up*np.dot(tangent,up)
    forward/=np.linalg.norm(forward);left=np.cross(up,forward)
    beta=np.arcsin(np.clip(front_to_rear_axle*lateral_curvature,-.99,.99))
    body=forward*np.cos(beta)-left*np.sin(beta)
    return body,np.cross(up,body)
