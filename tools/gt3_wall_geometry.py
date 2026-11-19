"""Triangle/vehicle-box intersections; includes walls between sampled tires."""
import numpy as np


def triangle_intersects_box(triangle,low,high):
    polygon=[np.asarray(p,dtype=float) for p in triangle]
    for axis in range(3):
        for bound,sign in ((low[axis],1),(high[axis],-1)):
            clipped=[]
            if not polygon:return False
            previous=polygon[-1];dp=sign*(previous[axis]-bound)
            for current in polygon:
                dc=sign*(current[axis]-bound)
                if (dp>=0)!=(dc>=0):clipped.append(previous+(current-previous)*(dp/(dp-dc)))
                if dc>=0:clipped.append(current)
                previous,dp=current,dc
            polygon=clipped
    return bool(polygon)


def wall_intersections(surface,position,direction,up,width,length,height):
    up=np.asarray(up,dtype=float)
    forward=np.asarray(direction,dtype=float)-up*np.dot(direction,up)
    forward/=np.linalg.norm(forward);left=np.cross(up,forward);left/=np.linalg.norm(left)
    axes=np.column_stack((forward,left,up))
    ids=surface.candidates(position,float(np.hypot(width,length)*.5+1))
    ids=ids[np.abs(surface.normals[ids]@up)<.5]
    if not len(ids):return []
    local=(surface.triangles[ids]-position)@axes
    low=np.array([-length*.5,-width*.5,.1]);high=np.array([length*.5,width*.5,height])
    possible=np.all(local.max(axis=1)>=low,axis=1)&np.all(local.min(axis=1)<=high,axis=1)
    return [int(ids[i]) for i in np.flatnonzero(possible) if triangle_intersects_box(local[i],low,high)]
