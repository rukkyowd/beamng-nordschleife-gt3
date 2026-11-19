const fs = require('fs');
const path = require('path');

const DEFAULT_SOURCE = 'C:\\Users\\Paul\\AppData\\Local\\BeamNG\\BeamNG.drive\\current\\mods\\unpacked\\ks_nord_v20231124_v2\\levels\\ks_nord\\main\\MissionGroup\\items.level.json';
const DEFAULT_OUTPUT = path.join('levels', 'ks_nord', 'scenarios', 'trail_brake_zones.json');

const CONSTANTS = {
  TRAIL_BRAKE_ENABLED: true,
  TRAIL_BRAKE_MAX_ADD: 0.35,
  TRAIL_BRAKE_ENTRY_LOOKAHEAD: 90,
  TRAIL_BRAKE_RELEASE_DISTANCE: 45,
  TRAIL_BRAKE_MIN_CURVATURE: 0.004,
};

const CURVATURE_WINDOW = 2;
const MERGE_DISTANCE = 80;
const DUPLICATE_SAMPLE_DISTANCE = 0.5;

function round(value, decimals = 3) {
  const factor = 10 ** decimals;
  return Math.round(value * factor) / factor;
}

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

function toPoint(node) {
  return {
    x: Number(node[0]),
    y: Number(node[1]),
    z: Number(node[2]),
    width: Number(node[3] ?? 0),
  };
}

function dist2d(a, b) {
  const dx = a.x - b.x;
  const dy = a.y - b.y;
  return Math.sqrt((dx * dx) + (dy * dy));
}

function dist3d(a, b) {
  const dx = a.x - b.x;
  const dy = a.y - b.y;
  const dz = a.z - b.z;
  return Math.sqrt((dx * dx) + (dy * dy) + (dz * dz));
}

function readLineDelimitedJson(filePath) {
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  const objects = [];

  for (let lineNo = 0; lineNo < lines.length; lineNo += 1) {
    const line = lines[lineNo].trim();
    if (!line) continue;

    try {
      objects.push(JSON.parse(line));
    } catch (err) {
      throw new Error(`Failed to parse ${filePath}:${lineNo + 1}: ${err.message}`);
    }
  }

  return objects;
}

function getDriveableRoads(objects) {
  return objects
    .filter((obj) => obj.class === 'DecalRoad' && Number(obj.drivability) === 1 && Array.isArray(obj.nodes))
    .map((obj, index) => ({
      index,
      persistentId: obj.persistentId,
      name: obj.name || obj.persistentId || `DecalRoad ${index}`,
      material: obj.material,
      nodeCount: obj.nodes.length,
      nodes: obj.nodes.map(toPoint),
    }));
}

function stitchRoads(roads) {
  if (roads.length !== 3) {
    throw new Error(`Expected exactly 3 driveable DecalRoads, found ${roads.length}`);
  }

  const firstRoad = roads.reduce((best, road) => (road.nodeCount > best.nodeCount ? road : best), roads[0]);
  const ordered = [firstRoad];
  const used = new Set([firstRoad.index]);

  while (ordered.length < roads.length) {
    const currentLast = ordered[ordered.length - 1].nodes[ordered[ordered.length - 1].nodes.length - 1];
    let bestRoad = null;
    let bestGap = Infinity;

    for (const road of roads) {
      if (used.has(road.index)) continue;

      const gap = dist3d(currentLast, road.nodes[0]);
      if (gap < bestGap) {
        bestGap = gap;
        bestRoad = road;
      }
    }

    if (!bestRoad) break;
    bestRoad.stitchGapFromPrevious = bestGap;
    ordered.push(bestRoad);
    used.add(bestRoad.index);
  }

  return ordered;
}

function buildSamples(orderedRoads) {
  const samples = [];
  let station = 0;
  let lastPoint = null;

  orderedRoads.forEach((road, orderIndex) => {
    road.nodes.forEach((node, nodeIndex) => {
      if (lastPoint) {
        const segmentLength = dist3d(lastPoint, node);
        if (segmentLength <= DUPLICATE_SAMPLE_DISTANCE) return;
        station += segmentLength;
      }

      samples.push({
        index: samples.length,
        roadOrder: orderIndex,
        roadPersistentId: road.persistentId,
        nodeIndex,
        station: round(station, 3),
        x: round(node.x, 3),
        y: round(node.y, 3),
        z: round(node.z, 3),
        width: round(node.width, 3),
      });
      lastPoint = node;
    });
  });

  return samples;
}

function signedAngle(a, b, c) {
  const abx = b.x - a.x;
  const aby = b.y - a.y;
  const bcx = c.x - b.x;
  const bcy = c.y - b.y;
  const cross = (abx * bcy) - (aby * bcx);
  const dot = (abx * bcx) + (aby * bcy);
  return Math.atan2(cross, dot);
}

function curvatureAt(samples, index) {
  const prev = samples[index - CURVATURE_WINDOW];
  const cur = samples[index];
  const next = samples[index + CURVATURE_WINDOW];
  if (!prev || !cur || !next) return 0;

  const span = dist2d(prev, cur) + dist2d(cur, next);
  if (span <= 0.01) return 0;

  return Math.abs(signedAngle(prev, cur, next)) / span;
}

function findCurvatureCandidates(samples) {
  const curvature = samples.map((_, index) => curvatureAt(samples, index));
  const candidates = [];

  for (let i = CURVATURE_WINDOW; i < samples.length - CURVATURE_WINDOW; i += 1) {
    const current = curvature[i];
    if (current < CONSTANTS.TRAIL_BRAKE_MIN_CURVATURE) continue;
    if (current < curvature[i - 1] || current < curvature[i + 1]) continue;

    candidates.push({
      index: i,
      station: samples[i].station,
      curvature: current,
    });
  }

  return candidates;
}

function mergeCandidates(candidates) {
  const zones = [];

  for (const candidate of candidates) {
    const last = zones[zones.length - 1];
    if (last && candidate.station - last.station <= MERGE_DISTANCE) {
      if (candidate.curvature > last.curvature) {
        zones[zones.length - 1] = candidate;
      }
    } else {
      zones.push(candidate);
    }
  }

  return zones;
}

function buildZones(samples, mergedCandidates) {
  const totalLength = samples[samples.length - 1].station;

  return mergedCandidates.map((candidate, zoneIndex) => {
    const sample = samples[candidate.index];
    const strength = clamp((candidate.curvature - CONSTANTS.TRAIL_BRAKE_MIN_CURVATURE) / 0.02, 0, 1);
    const entryDistance = CONSTANTS.TRAIL_BRAKE_ENTRY_LOOKAHEAD + (140 * strength);
    const entryStation = clamp(sample.station - entryDistance, 0, totalLength);
    const releaseStation = clamp(sample.station + CONSTANTS.TRAIL_BRAKE_RELEASE_DISTANCE, 0, totalLength);

    return {
      id: zoneIndex + 1,
      entryStation: round(entryStation, 3),
      apexStation: round(sample.station, 3),
      releaseStation: round(releaseStation, 3),
      strength: round(strength, 4),
      curvature: round(candidate.curvature, 6),
      sampleIndex: sample.index,
      position: {
        x: sample.x,
        y: sample.y,
        z: sample.z,
      },
    };
  });
}

function main() {
  const sourcePath = path.resolve(process.argv[2] || DEFAULT_SOURCE);
  const outputPath = path.resolve(process.argv[3] || DEFAULT_OUTPUT);

  const objects = readLineDelimitedJson(sourcePath);
  const roads = getDriveableRoads(objects);
  const orderedRoads = stitchRoads(roads);
  const samples = buildSamples(orderedRoads);
  const candidates = findCurvatureCandidates(samples);
  const mergedCandidates = mergeCandidates(candidates);
  const zones = buildZones(samples, mergedCandidates);

  const output = {
    version: 1,
    source: sourcePath,
    generatedBy: 'tools/generate_trail_brake_zones.js',
    constants: CONSTANTS,
    roadOrder: orderedRoads.map((road) => ({
      persistentId: road.persistentId,
      material: road.material,
      nodeCount: road.nodeCount,
      stitchGapFromPrevious: round(road.stitchGapFromPrevious || 0, 3),
    })),
    totalLength: round(samples[samples.length - 1].station, 3),
    samples,
    zones,
  };

  fs.mkdirSync(path.dirname(outputPath), { recursive: true });
  fs.writeFileSync(outputPath, `${JSON.stringify(output, null, 2)}\n`, 'utf8');

  console.log(`Parsed ${objects.length} objects from ${sourcePath}`);
  console.log(`Found ${roads.length} driveable DecalRoads`);
  console.log(`Stitched roads: ${orderedRoads.map((road) => road.nodeCount).join(' -> ')} nodes`);
  console.log(`Generated ${samples.length} samples, total length ${output.totalLength}m`);
  console.log(`Curvature candidates: ${candidates.length}, brake zones: ${zones.length}`);
  console.log(`Wrote ${outputPath}`);
}

main();
