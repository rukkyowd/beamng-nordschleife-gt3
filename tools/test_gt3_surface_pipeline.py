"""Physical regressions for material corridor, line objective and force budgets."""
import math
import numpy as np
from scipy.interpolate import CubicSpline
from gt3_line_geometry import barrier_interval,uniform_arc_samples,project_samples
from gt3_wall_geometry import triangle_intersects_box
from gt3_surface_model import CollisionSurface,connected_drivable
from build_gt3_surface_line import line_objective,optimize_line
from gt3_speed_envelope import tire_budget,corner_ceiling,G

def quad(x0,x1,y0,y1,z=0):
    return [[[x0,y0,z],[x1,y0,z],[x1,y1,z]],[[x0,y0,z],[x1,y1,z],[x0,y1,z]]]

tri=np.array(quad(-10,10,-4,4)+quad(-10,10,4,4.5,.1)+quad(-10,10,4.5,8))
surface=CollisionSurface(tri,['asph','asph','curb','curb','grazz','grazz'])
assert surface.vertical_hit([0,0,0])['material']=='asph'
assert surface.vertical_hit([0,4.25,0])['material']=='curb'
cross=surface.cross_section([0,0,0],[1,0,0]);interval=connected_drivable(cross)
assert abs(interval['low']+4)<1e-8 and abs(interval['high']-4)<1e-8
gap=[dict(low=-4,high=1,zLow=0,zHigh=0,material='asph'),
     dict(low=2,high=4,zLow=0,zHigh=0,material='asph')]
assert connected_drivable(gap)['high']==1,'Disconnected tarmac must not bridge a grass/curb gap'

t=np.arange(80)*2*math.pi/80
center=np.column_stack((20*np.cos(t),20*np.sin(t),np.zeros(len(t))))
left=np.column_stack((-np.cos(t),-np.sin(t),np.zeros(len(t))))
objective=line_objective(center,left);offset=.1*np.sin(3*t)
value,gradient=objective(offset)
for i in (0,7,27,56):
    delta=np.zeros(len(t));delta[i]=1e-5
    finite=(objective(offset+delta)[0]-objective(offset-delta)[0])/(2e-5)
    assert abs(finite-gradient[i])<1e-4,(finite,gradient[i])
assert objective(-np.ones(len(t)))[0]<objective(np.ones(len(t)))[0], 'Outer circle must reduce physical bending energy'
solved,_=optimize_line(center,left,np.full(len(t),-1.),np.full(len(t),1.))
assert solved.success and np.mean(solved.x)<-.9
pace_objective=line_objective(center,left,6,np.linspace(.5,2,len(t)))
_,pace_gradient=pace_objective(offset)
for i in (0,7,27,56):
    delta=np.zeros(len(t));delta[i]=1e-5
    finite=(pace_objective(offset+delta)[0]-pace_objective(offset-delta)[0])/(2e-5)
    assert abs(finite-pace_gradient[i])<1e-4,(finite,pace_gradient[i])

station=dict(normalCurvature=0,lateralCurvature=.01,normalXYZ=[0,0,1],leftXYZ=[0,1,0])
stock,_=corner_ceiling(station,lambda v:1,0,100)
assert abs(stock-math.sqrt(G/.01))<1e-6
aero,_=corner_ceiling(station,lambda v:1,.002,100)
assert abs(aero-math.sqrt(G/(.01-.002)))<1e-6
crest=dict(station,normalCurvature=-.003)
assert corner_ceiling(crest,lambda v:1,.002,100)[0]<aero
compression=dict(station,normalCurvature=.003)
assert corner_ceiling(compression,lambda v:1,.002,100)[0]>aero
angle=.2
bank=dict(station,normalXYZ=[0,math.sin(angle),math.cos(angle)],leftXYZ=[0,math.cos(angle),-math.sin(angle)])
assert corner_ceiling(bank,lambda v:1,0,100)[0]>stock
normal,lateral,longitudinal=tire_budget(math.sqrt(G/.01),station,1,0)
assert abs(longitudinal)<1e-5 and abs(lateral-G)<1e-5
circle=CubicSpline(np.r_[t,2*math.pi],np.vstack((center,center[0])),axis=0,bc_type='periodic')
arc,parameter,_,integral=uniform_arc_samples(circle,2*math.pi,.5)
assert abs(integral[-1]-40*math.pi)<1e-4
assert np.max(abs(np.diff(arc)-.5))<1e-12
assert np.max(abs(np.linalg.norm(np.diff(circle(parameter),axis=0),axis=1)-.5))<2e-4
# Consumer center can differ from survey origin; hit position is authoritative.
survey=dict(posXYZ=[10,20,0],leftDirectionXYZ=[0,1,0],hits=[
 dict(side=1,verticalObstacle=True,posXYZ=[10,25,1],distanceM=5),
 dict(side=-1,verticalObstacle=True,posXYZ=[10,16,1],distanceM=4)])
assert barrier_interval([10,21,0],[0,1,0],survey,-20,20)==(-5.,4.,True)
survey['hits'][0].update(synthetic='legacy',posXYZ=[10,20,0])
assert barrier_interval([10,21,0],[0,1,0],survey,-20,20)==(-5.,4.,True)
low=np.array([-2.,-1.,.1]);high=np.array([2.,1.,1.2])
# Wall crossing the body even though all triangle vertices lie outside it.
wall=np.array([[-5,.9,0],[5,.9,0],[0,.9,3]])
assert triangle_intersects_box(wall,low,high)
assert not triangle_intersects_box(wall+[0,2,0],low,high)
assert not triangle_intersects_box(wall+[0,0,4],low,high)
square=np.array([[0,0,0],[10,0,0],[10,10,0],[0,10,0.]])
indices,fraction,points,distance,station=project_samples([[4.5,2,0],[-.3,5,0]],square,[0,10,20,30],40)
assert np.all(indices==[0,3]) and np.max(abs(station-[4.5,35]))<1e-10
assert np.max(abs(distance-[2,.3]))<1e-10
print('PASS material road/curb separation, disconnected gaps, actual arc-length line gradient/outer radius, aero, bank, crest and combined-force limit')

# Centre and front references must describe the same physical body when the
# reference point is translated by half the body length.
from gt3_line_geometry import longitudinal_footprint_offsets,footprint_box_center
p=np.array([4.,5.,6.]);direction=np.array([.8,.6,0.]);length=4.71
front=p+direction*length/2
center_probes=np.array([p+direction*x for x in longitudinal_footprint_offsets(length,'center')])
front_probes=np.array([front+direction*x for x in longitudinal_footprint_offsets(length,'front')])
assert np.max(abs(center_probes-front_probes))<1e-12
assert np.max(abs(footprint_box_center(front,direction,length,'front')-p))<1e-12
assert max(longitudinal_footprint_offsets(length,'front'))==0
print('PASS front/center reference equivalence, rearward full-body extent and collision-box center')

# An enclosed millimetre export seam has tyre support; an open road edge does not.
seam_triangles=[]
for x0,x1 in ((-1,-.003),(.003,1)):
    seam_triangles.extend([[[x0,-1,0],[x1,-1,0],[x1,1,0]],[[x0,-1,0],[x1,1,0],[x0,1,0]]])
seams=CollisionSurface(np.array(seam_triangles,dtype=float),np.array(['asph']*4))
assert seams.vertical_hit([0,0,0]) is None
assert seams.support_hit([0,0,0])['enclosedMeshSeam']
assert seams.support_hit([1.005,0,0]) is None
assert seams.support_hit([0,1.005,0]) is None
print('PASS enclosed mesh-seam tyre support and open-edge rejection')

from gt3_line_geometry import front_reference_body_frame
# A rear axle on a radius-R circle has a front reference at (a,0).
# Its front tangent rotates by beta; the reconstructed chassis stays along X.
for sign in (-1,1):
    rear_radius=30.;a=3.77;front_radius=np.hypot(rear_radius,a)
    tangent=np.array([rear_radius/front_radius,sign*a/front_radius,0.])
    body,left=front_reference_body_frame(tangent,[0,0,1],sign/front_radius,a)
    assert np.max(abs(body-np.array([1,0,0])))<1e-12
    assert np.max(abs(left-np.array([0,1,0])))<1e-12
print('PASS front-trajectory tangent to chassis orientation on left/right circular paths')
