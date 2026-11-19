"""
mcp_track_scanner.py
Legacy geometry summary of the existing stationSamples artifact.

This script does not connect to MCP, survey physical road boundaries, solve a
racing line or validate vehicle capability. Use build_gt3_surface_corridor.py,
build_gt3_surface_line.py and build_gt3_surface_speed.py for the measured pipeline.
"""

import json
import math
import sys
from pathlib import Path

def dist3d(a, b):
    return math.sqrt((a['x'] - b['x'])**2 + (a['y'] - b['y'])**2 + (a['z'] - b['z'])**2)

def normalize(v):
    l = math.sqrt(v['x']**2 + v['y']**2 + v['z']**2)
    if l < 1e-9:
        return {'x': 0, 'y': 1, 'z': 0}
    return {'x': v['x'] / l, 'y': v['y'] / l, 'z': v['z'] / l}

def cross(a, b):
    return {
        'x': a['y'] * b['z'] - a['z'] * b['y'],
        'y': a['z'] * b['x'] - a['x'] * b['z'],
        'z': a['x'] * b['y'] - a['y'] * b['x']
    }

def compute_curvature_and_geometry(samples):
    n = len(samples)
    enriched = []
    
    for i in range(n):
        prev_p = samples[(i - 1) % n]['position']
        curr_p = samples[i]['position']
        next_p = samples[(i + 1) % n]['position']
        
        # Tangent vector
        tangent = normalize({
            'x': next_p['x'] - prev_p['x'],
            'y': next_p['y'] - prev_p['y'],
            'z': next_p['z'] - prev_p['z']
        })
        
        # Up normal
        normal = samples[i].get('normal', {'x': 0, 'y': 0, 'z': 1})
        normal = normalize(normal)
        
        # Left lateral vector
        left = normalize(cross(normal, tangent))
        
        # Curvature via circumcircle approximation
        d1 = dist3d(prev_p, curr_p)
        d2 = dist3d(curr_p, next_p)
        d3 = dist3d(prev_p, next_p)
        
        # Signed planar curvature in track plane
        dx1 = curr_p['x'] - prev_p['x']
        dy1 = curr_p['y'] - prev_p['y']
        dx2 = next_p['x'] - curr_p['x']
        dy2 = next_p['y'] - curr_p['y']
        cross_z = dx1 * dy2 - dy1 * dx2
        
        s = (d1 + d2 + d3) / 2.0
        area_sq = max(0.0, s * (s - d1) * (s - d2) * (s - d3))
        area = math.sqrt(area_sq)
        r = (d1 * d2 * d3) / (4.0 * area) if area > 1e-5 else 1e9
        kappa = (1.0 / r) * (1.0 if cross_z >= 0 else -1.0)
        
        width = samples[i].get('widthEstimate', 10.0)
        
        # Classification
        # Radius >= 160 m corresponds to |kappa| <= 1/160 ~= 0.00625
        is_sweeper = abs(kappa) <= (1.0 / 160.0) and abs(kappa) > 0.0003
        
        enriched.append({
            'position': curr_p,
            'tangent': tangent,
            'normal': normal,
            'left': left,
            'kappa': kappa,
            'radius': r,
            'widthEstimate': width,
            'grade': tangent['z'],
            'bank': left['z'],
            'isSweeper': is_sweeper
        })
        
    return enriched

def main():
    root = Path(__file__).resolve().parent.parent
    model_path = root / 'levels/gheo_nordschleife_2026/scenarios/gt3_ai_model.json'
    
    if not model_path.exists():
        print(f"Error: Track model not found at {model_path}")
        return 1
        
    data = json.loads(model_path.read_text(encoding='utf-8'))
    raw_samples = data.get('stationSamples', [])
    print(f"Processing track ribbon with {len(raw_samples)} samples...")
    
    analyzed = compute_curvature_and_geometry(raw_samples)
    sweepers = sum(1 for s in analyzed if s['isSweeper'])
    heavy_corners = sum(1 for s in analyzed if s['radius'] < 160.0)
    
    print("\n--- Track Model Geometry Analysis ---")
    print(f"Total Ribbon Points: {len(analyzed)}")
    print(f"High-Speed Aero Sweepers (r >= 160m): {sweepers}")
    print(f"Heavy Braking Corners (r < 160m):     {heavy_corners}")
    print(f"Longest Radius Measured:             {max(s['radius'] for s in analyzed):.1f} m")
    print(f"Tightest Hairpin Radius:             {min(s['radius'] for s in analyzed):.1f} m")
    print("Geometry summary only: no line optimization or vehicle-dynamics validation performed.")
    return 0

if __name__ == '__main__':
    sys.exit(main())
