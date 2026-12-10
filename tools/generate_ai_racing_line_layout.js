const fs = require('fs');
const path = require('path');

const DEFAULT_SOURCE = path.join('levels', 'gheo_nordschleife_2026', 'scenarios', 'nordschleife_optimized.race.json');
const DEFAULT_OUTPUT_SVG = path.join('levels', 'gheo_nordschleife_2026', 'scenarios', 'gt3_track_layout_ai_racing_line.svg');
const DEFAULT_OUTPUT_JSON = path.join('levels', 'gheo_nordschleife_2026', 'scenarios', 'gt3_track_layout_ai_racing_line.summary.json');

const WIDTH = 2200;
const HEIGHT = 1500;
const MARGIN = 80;
const CURVATURE_WINDOW = 2;
const CURVATURE_THRESHOLD = 0.0008;

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

function round(value, decimals = 2) {
  const factor = 10 ** decimals;
  return Math.round(value * factor) / factor;
}

function dist2d(a, b) {
  const dx = a.x - b.x;
  const dy = a.y - b.y;
  return Math.hypot(dx, dy);
}

function lerp(a, b, t) {
  return a + ((b - a) * t);
}

function signedAngle(a, b, c) {
  const abx = b.x - a.x;
  const aby = b.y - a.y;
  const bcx = c.x - b.x;
  const bcy = c.y - b.y;
  return Math.atan2(abx * bcy - aby * bcx, abx * bcx + aby * bcy);
}

function normalize(vx, vy) {
  const len = Math.hypot(vx, vy) || 1;
  return { x: vx / len, y: vy / len };
}

function toPoints(raceData) {
  const sourceNodes = raceData?.pathnodes || raceData?.path?.pathnodes?.sorted || [];
  return sourceNodes.map((node, index) => ({
    index,
    x: Number(node.pos?.[0] ?? node[0]),
    y: Number(node.pos?.[1] ?? node[1]),
    z: Number(node.pos?.[2] ?? node[2]),
  }));
}

function cumulativeStations(points) {
  const stations = [0];
  for (let i = 1; i < points.length; i += 1) {
    stations[i] = stations[i - 1] + dist2d(points[i - 1], points[i]);
  }
  return stations;
}

function curvatureAt(points, i) {
  if (i <= 0 || i >= points.length - 1) return 0;
  return Math.abs(signedAngle(points[i - 1], points[i], points[i + 1])) / Math.max(1, dist2d(points[i - 1], points[i + 1]));
}

function smoothCurvature(points) {
  return points.map((_, i) => {
    let total = 0;
    let count = 0;
    for (let j = i - CURVATURE_WINDOW; j <= i + CURVATURE_WINDOW; j += 1) {
      if (j < 0 || j >= points.length) continue;
      total += curvatureAt(points, j);
      count += 1;
    }
    return count ? total / count : 0;
  });
}

function classifyCornerSegments(points) {
  const curvatures = smoothCurvature(points);
  const segments = [];
  let start = null;

  for (let i = 0; i < curvatures.length; i += 1) {
    if (curvatures[i] > CURVATURE_THRESHOLD && start == null) {
      start = i;
    }
    if ((curvatures[i] <= CURVATURE_THRESHOLD || i === curvatures.length - 1) && start != null) {
      const end = curvatures[i] <= CURVATURE_THRESHOLD ? i - 1 : i;
      if (end > start) {
        let apex = start;
        for (let j = start; j <= end; j += 1) {
          if (curvatures[j] >= curvatures[apex]) apex = j;
        }
        const before = points[Math.max(0, start - 1)];
        const after = points[Math.min(points.length - 1, end + 1)];
        const entry = points[start];
        const apexPoint = points[apex];
        const exit = points[end];
        const turnVec = normalize(after.x - before.x, after.y - before.y);
        const entryVec = normalize(apexPoint.x - entry.x, apexPoint.y - entry.y);
        const exitVec = normalize(after.x - exit.x, after.y - exit.y);
        const cross = (entryVec.x * exitVec.y) - (entryVec.y * exitVec.x);
        const turnDirection = cross < 0 ? 'right' : 'left';
        const prevStraight = start > 0 ? dist2d(points[Math.max(0, start - 1)], points[start]) : 0;
        const nextStraight = end < points.length - 1 ? dist2d(points[end], points[Math.min(points.length - 1, end + 1)]) : 0;
        const classification = nextStraight > prevStraight ? 'late_apex' : 'early_apex';
        segments.push({
          id: segments.length + 1,
          start,
          end,
          apex,
          classification,
          turnDirection,
          turnVec,
          entryVec,
          exitVec,
          severity: curvatures[apex],
        });
      }
      start = null;
    }
  }

  return { curvatures, segments };
}

function pointPhaseAt(index, segments) {
  const segment = segments.find((s) => index >= s.start && index <= s.end);
  if (!segment) {
    return { phase: 'straight', cornerId: 0, classification: 'straight' };
  }
  const apexZone = Math.max(1, Math.floor((segment.end - segment.start) * 0.08));
  const approachLen = Math.max(1, segment.apex - segment.start);
  const exitLen = Math.max(1, segment.end - segment.apex);
  const speedManagementEnd = Math.max(segment.start + 1, segment.apex - Math.max(2, Math.floor(approachLen * 0.35)));
  if (index < speedManagementEnd) {
    return {
      phase: 'speed_management',
      speedMode: speedManagementMode(segment, approachLen, exitLen),
      cornerId: segment.id,
      classification: segment.classification,
      segment,
    };
  }
  if (index < segment.apex - apexZone) return { phase: 'turn_in', cornerId: segment.id, classification: segment.classification, segment };
  if (Math.abs(index - segment.apex) <= apexZone) return { phase: 'apex', cornerId: segment.id, classification: segment.classification, segment };
  return { phase: 'exit', cornerId: segment.id, classification: segment.classification, segment };
}

function speedManagementMode(segment, approachLen, exitLen) {
  const severity = segment.severity || 0;
  const approachScore = severity * 900;
  const exitScore = exitLen * 0.12;
  const approachPenalty = Math.max(0, approachLen - exitLen) * 0.04;
  const demand = approachScore - exitScore - approachPenalty;
  if (demand < 0.5) return 'flat_out';
  if (demand < 1.4) return 'lift';
  return 'brake';
}

function phaseColor(phase, speedMode) {
  switch (phase) {
    case 'speed_management':
      if (speedMode === 'flat_out') return '#94a3b8';
      if (speedMode === 'lift') return '#f59e0b';
      return '#ff4d4f';
    case 'turn_in': return '#00c2ff';
    case 'apex': return '#ffd60a';
    case 'exit': return '#34c759';
    default: return '#94a3b8';
  }
}

function projectLayout(points) {
  const xs = points.map((p) => p.x);
  const ys = points.map((p) => p.y);
  const minX = Math.min(...xs);
  const maxX = Math.max(...xs);
  const minY = Math.min(...ys);
  const maxY = Math.max(...ys);
  const scale = Math.min((WIDTH - 2 * MARGIN) / (maxX - minX || 1), (HEIGHT - 2 * MARGIN) / (maxY - minY || 1));
  const offsetX = MARGIN + ((WIDTH - 2 * MARGIN) - ((maxX - minX) * scale)) / 2;
  const offsetY = MARGIN + ((HEIGHT - 2 * MARGIN) - ((maxY - minY) * scale)) / 2;
  return points.map((p) => ({
    ...p,
    sx: round(offsetX + (p.x - minX) * scale, 2),
    sy: round(HEIGHT - (offsetY + (p.y - minY) * scale), 2),
  }));
}

function buildRacingLine(points) {
  const projected = projectLayout(points);
  const stations = cumulativeStations(projected);
  const { curvatures, segments } = classifyCornerSegments(projected);
  const line = [];
  const phases = [];
  const markers = [];
  const repairs = [];

  for (let i = 0; i < projected.length; i += 1) {
    const p = projected[i];
    const phaseInfo = pointPhaseAt(i, segments);
    const segment = phaseInfo.segment;
    const progress = segment ? (i - segment.start) / Math.max(1, segment.end - segment.start) : 0;
    let lateral = 0;
    let desiredPhase = phaseInfo.phase;
    let speedMode = phaseInfo.speedMode || 'none';

    if (segment) {
      const outside = 14;
      const inside = -14;
      const mid = lerp(outside, inside, Math.min(1, Math.max(0, progress / 0.45)));
      const apexBlend = Math.min(1, Math.max(0, (progress - 0.25) / 0.5));
      const exitBlend = Math.min(1, Math.max(0, (progress - 0.6) / 0.4));
      const turnDirection = segment.turnDirection === 'right' ? -1 : 1;
      const approachShape = lerp(0, turnDirection * outside, Math.min(1, progress / 0.2));
      const insideTarget = turnDirection * inside;
      const exitTarget = turnDirection * outside;
      if (phaseInfo.phase === 'speed_management') {
        lateral = approachShape;
      } else if (phaseInfo.phase === 'turn_in') {
        lateral = lerp(approachShape, insideTarget, apexBlend);
      } else if (phaseInfo.phase === 'apex') {
        lateral = insideTarget;
      } else if (phaseInfo.phase === 'exit') {
        lateral = lerp(insideTarget, exitTarget, exitBlend);
      }
    }

    const candidate = {
      x: p.sx + lateral * Math.cos(Math.atan2((projected[Math.min(i + 1, projected.length - 1)].y - projected[Math.max(i - 1, 0)].y), (projected[Math.min(i + 1, projected.length - 1)].x - projected[Math.max(i - 1, 0)].x)) + Math.PI / 2),
      y: p.sy + lateral * Math.sin(Math.atan2((projected[Math.min(i + 1, projected.length - 1)].y - projected[Math.max(i - 1, 0)].y), (projected[Math.min(i + 1, projected.length - 1)].x - projected[Math.max(i - 1, 0)].x)) + Math.PI / 2) * -1,
      station: stations[i],
      clamped: false,
      strength: Math.min(1, Math.abs(lateral) / 14),
      phase: phaseInfo.phase,
      speedMode: phaseInfo.speedMode || 'none',
      cornerId: phaseInfo.cornerId,
      classification: phaseInfo.classification,
    };

    if (i > 0 && dist2d(line[line.length - 1], candidate) < 1.5) {
      candidate.clamped = true;
      repairs.push({ station: candidate.station, reason: 'dedupe' });
    }

    line.push(candidate);
    phases.push({
      station: candidate.station,
      phase: candidate.phase,
      speedMode: candidate.speedMode,
      cornerId: candidate.cornerId,
      classification: candidate.classification,
      curvature: round(curvatures[i], 6),
    });

    if (phaseInfo.phase === 'speed_management' && !markers.some((m) => m.type === 'speed_management' && m.cornerId === phaseInfo.cornerId)) {
      markers.push({ type: 'speed_management', speedMode: phaseInfo.speedMode, cornerId: phaseInfo.cornerId, index: i, phase: phaseInfo, x: candidate.x, y: candidate.y });
    }
    if (phaseInfo.phase === 'turn_in' && !markers.some((m) => m.type === 'turn_in' && m.cornerId === phaseInfo.cornerId)) {
      markers.push({ type: 'turn_in', cornerId: phaseInfo.cornerId, index: i, phase: phaseInfo, x: candidate.x, y: candidate.y });
    }
    if (phaseInfo.phase === 'apex' && !markers.some((m) => m.type === 'apex' && m.cornerId === phaseInfo.cornerId)) {
      markers.push({ type: 'apex', cornerId: phaseInfo.cornerId, index: i, phase: phaseInfo, x: candidate.x, y: candidate.y });
    }
    if (phaseInfo.phase === 'exit' && !markers.some((m) => m.type === 'exit' && m.cornerId === phaseInfo.cornerId)) {
      markers.push({ type: 'exit', cornerId: phaseInfo.cornerId, index: i, phase: phaseInfo, x: candidate.x, y: candidate.y });
    }
  }

  return { projected, line, repairs, markers, phases, corners: segments, totalLength: stations[stations.length - 1] };
}

function pathToD(points) {
  if (!points.length) return '';
  return points.map((p, index) => `${index === 0 ? 'M' : 'L'} ${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(' ');
}

function splitByPhase(line) {
  const groups = [];
  let current = null;
  for (const point of line) {
    if (!current || current.phase !== point.phase || current.cornerId !== point.cornerId || current.speedMode !== point.speedMode) {
      current = { phase: point.phase, speedMode: point.speedMode, cornerId: point.cornerId, points: [] };
      groups.push(current);
    }
    current.points.push(point);
  }
  return groups;
}

function buildSvg(projected, line, markers, corners) {
  const trackPath = pathToD(projected.map((p) => ({ x: p.sx, y: p.sy })));
  const phaseGroups = splitByPhase(line);
  const roadStroke = '#94a3b8';

  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${WIDTH}" height="${HEIGHT}" viewBox="0 0 ${WIDTH} ${HEIGHT}" role="img" aria-label="AI racing line layout">
  <defs>
    <linearGradient id="bgGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#050B14"/>
      <stop offset="100%" stop-color="#0B1221"/>
    </linearGradient>
    <pattern id="dotGrid" width="40" height="40" patternUnits="userSpaceOnUse">
      <circle cx="2" cy="2" r="1.5" fill="rgba(255,255,255,0.03)" />
    </pattern>
    <filter id="glow" x="-20%" y="-20%" width="140%" height="140%">
      <feGaussianBlur stdDeviation="6" result="blur" />
      <feMerge><feMergeNode in="blur" /><feMergeNode in="SourceGraphic" /></feMerge>
    </filter>
    <filter id="markerGlow" x="-40%" y="-40%" width="180%" height="180%">
      <feGaussianBlur stdDeviation="4" result="blur" />
      <feMerge><feMergeNode in="blur" /><feMergeNode in="SourceGraphic" /></feMerge>
    </filter>
  </defs>
  <style>
    .bg { fill: url(#bgGrad); }
    .grid { fill: url(#dotGrid); }
    .title { fill: #f8fafc; font: 700 34px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    .subtitle { fill: #cbd5e1; font: 400 18px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    .small { fill: #94a3b8; font: 400 15px system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
  </style>
  <rect class="bg" width="100%" height="100%"/>
  <rect class="grid" width="100%" height="100%"/>
  <path d="${trackPath}" fill="none" stroke="${roadStroke}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" opacity="0.65"/>
  <path d="${trackPath}" fill="none" stroke="#020617" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" opacity="0.7"/>
  ${phaseGroups.map((group) => `<path d="${pathToD(group.points)}" fill="none" stroke="${phaseColor(group.phase, group.speedMode)}" stroke-width="${group.phase === 'apex' ? 8 : 6}" stroke-linecap="round" stroke-linejoin="round" filter="url(#glow)"><title>${group.phase}${group.speedMode ? ` ${group.speedMode}` : ''} corner ${group.cornerId}</title></path>`).join('\n  ')}
  ${markers.map((marker) => `<circle cx="${marker.x.toFixed(1)}" cy="${marker.y.toFixed(1)}" r="${marker.type === 'apex' ? 10 : 7}" fill="${phaseColor(marker.type, marker.speedMode)}" filter="url(#markerGlow)"><title>${marker.type}${marker.speedMode ? ` ${marker.speedMode}` : ''} corner ${marker.cornerId} ${marker.phase.classification}</title></circle>`).join('\n  ')}
  ${corners.map((corner) => {
    const labelX = projected[corner.apex]?.sx ?? 0;
    const labelY = projected[corner.apex]?.sy ?? 0;
    return `<text x="${labelX.toFixed(1)}" y="${(labelY - 18).toFixed(1)}" class="small" text-anchor="middle">${corner.classification.replace('_', ' ')} ${corner.turnDirection} apex</text>`;
  }).join('\n  ')}
  <circle cx="${line[0].x.toFixed(1)}" cy="${line[0].y.toFixed(1)}" r="7" fill="#22c55e"/>
  <circle cx="${line[line.length - 1].x.toFixed(1)}" cy="${line[line.length - 1].y.toFixed(1)}" r="7" fill="#ef4444"/>
  ${corners.map((corner) => `<path d="${pathToD(line.filter((p) => p.cornerId === corner.id).map((p) => ({ x: p.x, y: p.y })))}" fill="none" stroke="#ffffff" stroke-width="1" opacity="0.05"/>`).join('\n  ')}
  <text x="80" y="84" class="title">AI Racing Line Layout</text>
  <text x="80" y="114" class="subtitle">Preview of the generated AI line over the track layout</text>
  <text x="80" y="141" class="small">Speed management gray/gold/red, turn-in blue, apex gold, exit green; start in green, finish in red</text>
</svg>`;
}

function main() {
  const sourcePath = path.resolve(process.argv[2] || DEFAULT_SOURCE);
  const outputSvg = path.resolve(process.argv[3] || DEFAULT_OUTPUT_SVG);
  const outputJson = path.resolve(process.argv[4] || DEFAULT_OUTPUT_JSON);

  const raceData = readJson(sourcePath);
  const points = toPoints(raceData);
  if (points.length < 2) {
    throw new Error(`Expected at least 2 pathnodes in ${sourcePath}`);
  }

  const { projected, line, repairs, markers, phases, corners, totalLength } = buildRacingLine(points);
  const svg = buildSvg(projected, line, markers, corners);
  const cornerCount = corners.length;
  const earlyApexCount = corners.filter((corner) => corner.classification === 'early_apex').length;
  const lateApexCount = corners.filter((corner) => corner.classification === 'late_apex').length;
  const summary = {
    generatedAt: new Date().toISOString(),
    source: sourcePath,
    outputSvg,
    sourcePathNodes: points.length,
    projectedPoints: projected.length,
    aiLinePoints: line.length,
    repairedPoints: repairs.length,
    cornerCount,
    earlyApexCount,
    lateApexCount,
    phaseCounts: phases.reduce((acc, phase) => {
      acc[phase.phase] = (acc[phase.phase] || 0) + 1;
      return acc;
    }, {}),
    speedManagementCounts: phases.reduce((acc, phase) => {
      if (phase.phase !== 'speed_management') return acc;
      acc[phase.speedMode] = (acc[phase.speedMode] || 0) + 1;
      return acc;
    }, {}),
    totalLength: round(totalLength, 3),
  };

  fs.mkdirSync(path.dirname(outputSvg), { recursive: true });
  fs.writeFileSync(outputSvg, `${svg}\n`, 'utf8');
  fs.writeFileSync(outputJson, `${JSON.stringify(summary, null, 2)}\n`, 'utf8');

  console.log(`Wrote ${outputSvg}`);
  console.log(`Wrote ${outputJson}`);
}

main();
