/**
 * Brake-zone detector for the aiRoad centerline.
 *
 * This yields curvature-peak zones (58 on the current map). The committed
 * levels/gheo_nordschleife_2026/scenarios/trail_brake_zones.json does not come
 * from this detector: it is a 73-corner export of gt3_ai_model.json's curated
 * corner table, which uses apex stations with entry = apex - 85m, release =
 * apex + 45m and strength = 35 x line-measured curvature. Do not regenerate
 * over that file unless the curated table is being replaced on purpose.
 */

const fs = require('fs');
const path = require('path');

const DEFAULT_SOURCE = 'C:\\Users\\Paul\\AppData\\Local\\BeamNG\\BeamNG.drive\\current\\mods\\unpacked\\Gheo_Nordschleife_2026V05112026\\levels\\Gheo_Nordschleife_2026\\main\\MissionGroup\\OBJs\\Nav\\Nords\\items.level.json';
const DEFAULT_OUTPUT = path.join('levels', 'gheo_nordschleife_2026', 'scenarios', 'trail_brake_zones.json');

const CONSTANTS = {
  TRAIL_BRAKE_ENABLED: true,
  TRAIL_BRAKE_MAX_ADD: 0.35,
  TRAIL_BRAKE_ENTRY_LOOKAHEAD: 90,
  TRAIL_BRAKE_RELEASE_DISTANCE: 45,
  TRAIL_BRAKE_MIN_CURVATURE: 0.004,
};

const CURVATURE_WINDOW = 2;
const MERGE_DISTANCE = 80;
const STATION_STEP = 12;
// aiRoad node 54 is the T13 start-line zero the race and gt3_ai_model use.
const START_NODE_INDEX = 54;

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
  if (roads.length < 1) {
    throw new Error(`Expected at least 1 driveable DecalRoad, found ${roads.length}`);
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
  const points = [];
  orderedRoads.forEach((road, orderIndex) => {
    road.nodes.forEach((node) => points.push({ ...node, roadOrder: orderIndex, roadPersistentId: road.persistentId }));
  });

  // Launch laps from the start line and close the loop: the DecalRoad chain
  // stops at the last node, so the final segment back to node 0 is implicit.
  const startIndex = Math.min(START_NODE_INDEX, points.length - 1);
  const loop = points.slice(startIndex).concat(points.slice(0, startIndex));
  loop.push(loop[0]);

  const cumulative = [0];
  for (let i = 1; i < loop.length; i += 1) {
    cumulative.push(cumulative[i - 1] + dist3d(loop[i - 1], loop[i]));
  }
  const totalLength = cumulative[cumulative.length - 1];

  const samples = [];
  let segment = 0;
  for (let target = 0; target < totalLength; target += STATION_STEP) {
    while (segment < loop.length - 2 && cumulative[segment + 1] < target) segment += 1;

    const a = loop[segment];
    const b = loop[segment + 1];
    const segmentLength = cumulative[segment + 1] - cumulative[segment];
    const t = segmentLength > 0 ? (target - cumulative[segment]) / segmentLength : 0;

    samples.push({
      index: samples.length,
      roadOrder: a.roadOrder,
      roadPersistentId: a.roadPersistentId,
      nodeIndex: segment,
      station: round(target, 3),
      x: round(a.x + (b.x - a.x) * t, 3),
      y: round(a.y + (b.y - a.y) * t, 3),
      z: round(a.z + (b.z - a.z) * t, 3),
      width: round(a.width + (b.width - a.width) * t, 3),
    });
  }

  return { samples, totalLength };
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

function findCurvatureCandidates(samples, minCurvature = CONSTANTS.TRAIL_BRAKE_MIN_CURVATURE) {
  const curvature = samples.map((_, index) => curvatureAt(samples, index));
  const candidates = [];

  for (let i = CURVATURE_WINDOW; i < samples.length - CURVATURE_WINDOW; i += 1) {
    const current = curvature[i];
    if (current < minCurvature) continue;
    if (current < curvature[i - 1] || current < curvature[i + 1]) continue;

    candidates.push({
      index: i,
      station: samples[i].station,
      curvature: current,
    });
  }

  return candidates;
}

function mergeCandidates(candidates, mergeDistance = MERGE_DISTANCE) {
  const zones = [];

  for (const candidate of candidates) {
    const last = zones[zones.length - 1];
    if (last && candidate.station - last.station <= mergeDistance) {
      if (candidate.curvature > last.curvature) {
        zones[zones.length - 1] = candidate;
      }
    } else {
      zones.push(candidate);
    }
  }

  return zones;
}

function buildZones(samples, mergedCandidates, totalLength) {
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
  // The Gheo level also exposes GP and tourist link roads in the same file;
  // the Nordschleife lap itself is the single road named "aiRoad".
  const mainRoads = roads.filter((road) => /^aiRoad$/i.test(road.name || ''));
  const orderedRoads = stitchRoads(mainRoads.length ? mainRoads : roads);
  const { samples, totalLength } = buildSamples(orderedRoads);
  const candidates = findCurvatureCandidates(samples);
  const mergedCandidates = mergeCandidates(candidates);
  const zones = buildZones(samples, mergedCandidates, totalLength);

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
    totalLength: round(totalLength, 3),
    samples,
    zones,
  };

  fs.mkdirSync(path.dirname(outputPath), { recursive: true });
  fs.writeFileSync(outputPath, JSON.stringify(output, null, 2), 'utf8');

  console.log(`Parsed ${objects.length} objects from ${sourcePath}`);
  console.log(`Found ${roads.length} driveable DecalRoads`);
  console.log(`Stitched roads: ${orderedRoads.map((road) => road.nodeCount).join(' -> ')} nodes`);
  console.log(`Closed lap from node ${START_NODE_INDEX}, ${STATION_STEP}m station step`);
  console.log(`Generated ${samples.length} samples, total length ${output.totalLength}m`);
  console.log(`Curvature candidates: ${candidates.length}, brake zones: ${zones.length}`);
  console.log(`Wrote ${outputPath}`);
}

main();
