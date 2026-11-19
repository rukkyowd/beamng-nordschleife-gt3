"""Preserve survey evidence and world-space triangles outside the temp folder."""
import hashlib
import json
import shutil
from pathlib import Path
import numpy as np
from gt3_surface_model import load_collision

ROOT=Path(__file__).resolve().parents[1]
directory=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current/temp/gt3_surface_model'
output=ROOT/'reports/surface_model/sources';output.mkdir(parents=True,exist_ok=True)
files=['navigation_ribbon.json','collision_scene.json','exports.json','shape_info.json','barriers.jsonl',
       'vehicle_dimensions.json','export_validation.json','mount_repair.json']
if (directory/'barriers_with_mesh.jsonl').exists():files.append('barriers_with_mesh.jsonl')
for name in files:shutil.copy2(directory/name,output/name)
triangles,materials,sources=load_collision(directory)
cache=output/'collision_triangles.npz'
np.savez_compressed(cache,triangles=triangles,materials=materials)
manifest=dict(sources={},archived={},triangleCache=str(cache),
              coordinateFrame='BeamNG world XYZ; scene transform already applied')
for path in sorted(directory.glob('collision_*.gltf')):
    for p in (path,path.with_suffix('.bin')):manifest['sources'][str(p)]=hashlib.sha256(p.read_bytes()).hexdigest()
source=Path.home()/'AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/Gheo_Nordschleife_2026V05112026/levels/Gheo_Nordschleife_2026/art/shapes/Nords_Colmesh/Nordschleife_Colmesh.cdae'
manifest['sources'][str(source)]=hashlib.sha256(source.read_bytes()).hexdigest()
for path in output.iterdir():
    if path.is_file() and path.name!='manifest.json':manifest['archived'][path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
(output/'manifest.json').write_text(json.dumps(manifest,indent=2))
print(json.dumps(dict(archived=len(manifest['archived']),triangles=len(triangles),cacheBytes=cache.stat().st_size)))
