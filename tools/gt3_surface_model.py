"""Collision-material geometry for GT3 planning (all distances in meters).

Exports come from BeamNG exportShapeToGltf, one collision detail per file.
Mesh coordinates are converted from glTF Y-up to BeamNG Z-up, then the
recorded scene transform is applied. Live collision hits verify this conversion.
"""
import collections
import hashlib
import json
import math
from pathlib import Path
import numpy as np

COMPONENTS={5121:np.dtype('u1'),5123:np.dtype('<u2'),5125:np.dtype('<u4'),5126:np.dtype('<f4')}
WIDTHS={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
DRIVABLE={'asph','karussel'}

def surface_directory():
    live=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current/temp/gt3_surface_model'
    archived=Path(__file__).resolve().parents[1]/'reports/surface_model/sources'
    return live if (live/'navigation_ribbon.json').exists() else archived

def barriers_path(directory=None):
    """Barrier survey augmented with mesh-fallback walls where the survey missed."""
    directory=directory or surface_directory()
    patched=directory/'barriers_with_mesh.jsonl'
    return patched if patched.exists() else directory/'barriers.jsonl'

def accessor(document,buffers,index):
    a=document['accessors'][index];v=document['bufferViews'][a['bufferView']]
    dtype=COMPONENTS[a['componentType']];width=WIDTHS[a['type']]
    stride=v.get('byteStride',dtype.itemsize*width)
    return np.ndarray((a['count'],width),dtype=dtype,buffer=buffers[v['buffer']],
        offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(stride,dtype.itemsize))

def load_collision(directory):
    directory=Path(directory)
    cache=directory/'collision_triangles.npz'
    if cache.exists():
        manifest=json.loads((directory/'manifest.json').read_text())
        assert hashlib.sha256(cache.read_bytes()).hexdigest()==manifest['archived'][cache.name], 'Collision cache hash mismatch'
        assert manifest['coordinateFrame']=='BeamNG world XYZ; scene transform already applied'
        with np.load(cache,allow_pickle=False) as data:
            return data['triangles'],data['materials'],[str(cache)]
    scene=json.loads((directory/'collision_scene.json').read_text())
    assert len(scene['objects'])==1,'Only the recorded single collision instance is supported'
    instance=scene['objects'][0]
    assert instance['scale']==[1,1,1]
    assert instance['rotationMatrix'].startswith('1, 0, 0, 255\n0, 1, 0, 255\n0, 0, 1, 255'), 'Scene rotation changed'
    translation=np.array(instance['position'])
    manifest=json.loads((directory/'exports.json').read_text())
    triangles=[];materials=[];sources=[]
    for entry in manifest['exports']:
        assert entry['ok'] and entry['result']=='true',entry
        path=directory/Path(entry['output']).name
        doc=json.loads(path.read_text());buffers=[(path.parent/b['uri']).read_bytes() for b in doc['buffers']]
        assert all(not any(k in n for k in ('matrix','rotation','translation','scale')) for n in doc['nodes']), 'Unexpected glTF transform'
        for mesh in doc['meshes']:
            for primitive in mesh['primitives']:
                assert primitive.get('mode',4)==4,'Triangle primitives required'
                positions=accessor(doc,buffers,primitive['attributes']['POSITION']).astype(float)
                # glTF (x,y,z) -> BeamNG (x,-z,y), confirmed against GE raycasts.
                positions=positions[:,[0,2,1]]*np.array([1,-1,1])+translation
                indices=accessor(doc,buffers,primitive['indices']).reshape(-1).astype(int)
                assert len(indices)%3==0 and indices.max()<len(positions)
                tri=positions[indices].reshape(-1,3,3)
                triangles.append(tri)
                materials.extend([doc['materials'][primitive['material']]['name']]*len(tri))
        sources.append(str(path))
    return np.concatenate(triangles),np.array(materials),sources

class CollisionSurface:
    def __init__(self,triangles,materials,tile=15):
        self.triangles=np.asarray(triangles);self.materials=np.asarray(materials);self.tile=tile
        normal=np.cross(self.triangles[:,1]-self.triangles[:,0],self.triangles[:,2]-self.triangles[:,0])
        length=np.linalg.norm(normal,axis=1)
        self.normals=normal/np.maximum(length[:,None],1e-15)
        low=np.floor(self.triangles[:,:,:2].min(axis=1)/tile).astype(int)
        high=np.floor(self.triangles[:,:,:2].max(axis=1)/tile).astype(int)
        self.grid=collections.defaultdict(list)
        for i,(a,b) in enumerate(zip(low,high)):
            for x in range(a[0],b[0]+1):
                for y in range(a[1],b[1]+1):self.grid[(x,y)].append(i)

    def candidates(self,position,radius):
        a=np.floor((np.asarray(position)[:2]-radius)/self.tile).astype(int)
        b=np.floor((np.asarray(position)[:2]+radius)/self.tile).astype(int)
        return np.array(list({i for x in range(a[0],b[0]+1) for y in range(a[1],b[1]+1)
                              for i in self.grid.get((x,y),[])}),dtype=int)

    def vertical_hit(self,position,tolerance=3):
        ids=self.candidates(position,.01)
        if not len(ids):return None
        tri=self.triangles[ids];a=tri[:,0];ab=tri[:,1]-a;ac=tri[:,2]-a
        den=ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
        valid=abs(den)>1e-12;safe=np.where(valid,den,1)
        p=np.asarray(position)-a
        u=(p[:,0]*ac[:,1]-p[:,1]*ac[:,0])/safe
        v=(ab[:,0]*p[:,1]-ab[:,1]*p[:,0])/safe
        z=a[:,2]+u*ab[:,2]+v*ac[:,2]
        valid &= (u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)&(abs(z-position[2])<=tolerance)
        good=np.flatnonzero(valid)
        if not len(good):return None
        j=good[np.argmin(abs(z[good]-position[2]))];i=ids[j]
        normal=self.normals[i]*(-1 if self.normals[i,2]<0 else 1)
        return dict(z=float(z[j]),normal=normal.tolist(),material=str(self.materials[i]),triangle=int(i))

    def support_hit(self,position,radius=.02):
        """Finite tyre support over enclosed export seams, never open edges."""
        direct=self.vertical_hit(position)
        if direct is not None:return direct
        point=np.asarray(position,dtype=float);hits=[];heights=[];supported=set()
        for index,(dx,dy) in enumerate(((1,0),(-1,0),(0,1),(0,-1),(.707,.707),(-.707,.707),(.707,-.707),(-.707,-.707))):
            probe=point+np.array([dx*radius,dy*radius,0])
            hit=self.vertical_hit(probe)
            if hit is None:continue
            if hit['material'] not in DRIVABLE:return None
            supported.add(index)
            normal=np.asarray(hit['normal'])
            if normal[2]<.5:return None
            heights.append(hit['z']-float(normal[:2]@(point-probe)[:2])/normal[2])
            hits.append(hit)
        if sum(a in supported and b in supported for a,b in ((0,1),(2,3),(4,7),(5,6)))<3:return None
        if max(heights)-min(heights)>.005:return None
        normals=np.array([h['normal'] for h in hits])
        if np.min(normals@normals[0])<.995:return None
        normal=normals.mean(axis=0);normal/=np.linalg.norm(normal)
        return dict(z=float(np.mean(heights)),normal=normal.tolist(),material=hits[0]['material'],
                    triangle=hits[0]['triangle'],enclosedMeshSeam=True,supportRadiusM=radius)

    def cross_section(self,position,tangent,radius=18):
        position=np.array(position,dtype=float);tangent=np.array(tangent,dtype=float);tangent[2]=0;tangent/=np.linalg.norm(tangent)
        left=np.array([-tangent[1],tangent[0],0])
        ids=self.candidates(position,radius)
        if not len(ids):return []
        tri=self.triangles[ids]-position
        along=tri@tangent;across=tri@left
        keep=(along.min(axis=1)<=1e-7)&(along.max(axis=1)>=-1e-7)&(abs(self.normals[ids,2])>.25)
        tri=tri[keep];along=along[keep];across=across[keep];ids=ids[keep]
        if not len(ids):return []
        us=[];zs=[];valids=[]
        for i,j in ((0,1),(1,2),(2,0)):
            den=along[:,j]-along[:,i];valid=abs(den)>1e-10
            t=-along[:,i]/np.where(valid,den,1)
            valid &= (t>=-1e-7)&(t<=1+1e-7)
            us.append(across[:,i]+t*(across[:,j]-across[:,i]))
            zs.append(position[2]+tri[:,i,2]+t*(tri[:,j,2]-tri[:,i,2]))
            valids.append(valid)
        us=np.array(us).T;zs=np.array(zs).T;valid=np.array(valids).T
        amin=np.argmin(np.where(valid,us,np.inf),axis=1);amax=np.argmax(np.where(valid,us,-np.inf),axis=1)
        rows=np.arange(len(ids));lo=us[rows,amin];hi=us[rows,amax]
        zlo=zs[rows,amin];zhi=zs[rows,amax]
        good=(valid.sum(axis=1)>=2)&(hi-lo>1e-6)&(hi>=-radius)&(lo<=radius)&(abs((zlo+zhi)*.5-position[2])<4)
        return [dict(low=float(lo[j]),high=float(hi[j]),zLow=float(zlo[j]),zHigh=float(zhi[j]),
                     material=str(self.materials[ids[j]]),triangle=int(ids[j])) for j in np.flatnonzero(good)]

def connected_drivable(segments):
    """Contiguous physical road interval containing the navigation center.

    Crossing a grass/curb gap is forbidden even if another asphalt strip exists.
    Material boundaries themselves are retained in the original segments.
    """
    road=sorted((s.copy() for s in segments if s['material'] in DRIVABLE),key=lambda s:s['low'])
    groups=[]
    for s in road:
        prior=groups[-1]['last'] if groups else None
        expected=(prior['zLow']+(s['low']-prior['low'])*(prior['zHigh']-prior['zLow'])/
                  max(1e-9,prior['high']-prior['low'])) if prior else 0
        if groups and s['low']<=groups[-1]['high']+.025 and abs(s['zLow']-expected)<.08:
            if s['high']>groups[-1]['high']:groups[-1].update(high=s['high'],zHigh=s['zHigh'],last=s)
        else:groups.append(dict(low=s['low'],high=s['high'],zLow=s['zLow'],zHigh=s['zHigh'],last=s))
    g=next((g for g in groups if g['low']<=.001 and g['high']>=-.001),None)
    return {k:v for k,v in g.items() if k!='last'} if g else None
