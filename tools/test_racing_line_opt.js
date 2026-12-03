const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');

const itemsData = require('./ui/load-nordschleife-roads')();
const aiRoad = itemsData.find(item => item.name === 'aiRoad');
if (!aiRoad) {
  console.error('Could not find aiRoad');
  process.exit(1);
}

const rawNodes = aiRoad.nodes;
console.log(`Loaded ${rawNodes.length} DecalRoad raw nodes.`);

// Helper: Vector math
function dist3d(a, b) {
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
}

function normalize3d(v) {
  const len = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / len, v[1] / len, v[2] / len];
}

function crossProduct(a, b) {
  return [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0]
  ];
}

function dotProduct(a, b) {
  return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

// Catmull-Rom Spline
class ClosedCatmullRomSpline {
  constructor(pts) {
    this.pts = pts;
    this.N = pts.length;
    this.cumuDist = [0];
    for (let i = 0; i < this.N; i++) {
      const next = (i + 1) % this.N;
      const d = dist3d(pts[i], pts[next]);
      this.cumuDist.push(this.cumuDist[i] + d);
    }
    this.totalLength = this.cumuDist[this.N];
  }

  getPointAtStation(s) {
    let station = s % this.totalLength;
    if (station < 0) station += this.totalLength;

    let low = 0, high = this.N - 1;
    let i = 0;
    while (low <= high) {
      const mid = (low + high) >> 1;
      if (this.cumuDist[mid] <= station) {
        i = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }

    const segLen = this.cumuDist[i + 1] - this.cumuDist[i];
    const u = segLen > 1e-6 ? (station - this.cumuDist[i]) / segLen : 0;

    const p0 = this.pts[(i - 1 + this.N) % this.N];
    const p1 = this.pts[i];
    const p2 = this.pts[(i + 1) % this.N];
    const p3 = this.pts[(i + 2) % this.N];

    const u2 = u * u;
    const u3 = u2 * u;

    const b0 = 0.5 * (-u3 + 2 * u2 - u);
    const b1 = 0.5 * (3 * u3 - 5 * u2 + 2);
    const b2 = 0.5 * (-3 * u3 + 4 * u2 + u);
    const b3 = 0.5 * (u3 - u2);

    const x = p0[0] * b0 + p1[0] * b1 + p2[0] * b2 + p3[0] * b3;
    const y = p0[1] * b0 + p1[1] * b1 + p2[1] * b2 + p3[1] * b3;
    const z = p0[2] * b0 + p1[2] * b1 + p2[2] * b2 + p3[2] * b3;
    const w = (p0[3] || 8) * b0 + (p1[3] || 8) * b1 + (p2[3] || 8) * b2 + (p3[3] || 8) * b3;

    const db0 = 0.5 * (-3 * u2 + 4 * u - 1);
    const db1 = 0.5 * (9 * u2 - 10 * u);
    const db2 = 0.5 * (-9 * u2 + 8 * u + 1);
    const db3 = 0.5 * (3 * u2 - 2 * u);

    const tx = p0[0] * db0 + p1[0] * db1 + p2[0] * db2 + p3[0] * db3;
    const ty = p0[1] * db0 + p1[1] * db1 + p2[1] * db2 + p3[1] * db3;
    const tz = p0[2] * db0 + p1[2] * db1 + p2[2] * db2 + p3[2] * db3;

    const tangent = normalize3d([tx, ty, tz]);
    const right = normalize3d(crossProduct(tangent, [0, 0, 1]));
    const normal = crossProduct(right, tangent);

    return {
      station,
      pos: [x, y, z],
      width: Math.max(7.0, Math.min(16.0, w)),
      tangent,
      normal,
      right
    };
  }

  getCurvatureAtStation(s) {
    const pPrev = this.getPointAtStation(s - 12);
    const pMid = this.getPointAtStation(s);
    const pNext = this.getPointAtStation(s + 12);

    const v1 = [pMid.pos[0] - pPrev.pos[0], pMid.pos[1] - pPrev.pos[1]];
    const v2 = [pNext.pos[0] - pMid.pos[0], pNext.pos[1] - pMid.pos[1]];
    const l1 = Math.hypot(v1[0], v1[1]);
    const l2 = Math.hypot(v2[0], v2[1]);
    const cross = v1[0] * v2[1] - v1[1] * v2[0];
    const dot = v1[0] * v2[0] + v1[1] * v2[1];
    const angle = Math.atan2(cross, dot);
    return Math.abs(angle) / (0.5 * (l1 + l2));
  }
}

const spline = new ClosedCatmullRomSpline(rawNodes);
const totalLength = spline.totalLength;
console.log(`Total track length: ${totalLength.toFixed(1)} m`);

// Read current race.race.json to get exact current pathnode stations and settings
const curRace = JSON.parse(fs.readFileSync(path.join(__dirname, '../gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json'), 'utf8'));
const N = curRace.pathnodes.length;
console.log(`Optimizing ${N} pathnodes for Minimum Curvature Racing Line...`);

// Project every authored node onto the installed map's road. The current
// mission path is densified and does not match the old adaptive node count.
const cData = curRace.pathnodes.map(({ pos }) => {
  let bestStation = 0;
  let bestDistance = Infinity;
  for (let i = 0; i < rawNodes.length; i++) {
    const a = rawNodes[i], b = rawNodes[(i + 1) % rawNodes.length];
    const delta = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const offset = [pos[0] - a[0], pos[1] - a[1], pos[2] - a[2]];
    const lengthSq = dotProduct(delta, delta);
    if (lengthSq <= 1e-12) continue;
    const t = Math.max(0, Math.min(1, dotProduct(offset, delta) / lengthSq));
    const distance = (offset[0] - t * delta[0]) ** 2 +
      (offset[1] - t * delta[1]) ** 2 + (offset[2] - t * delta[2]) ** 2;
    if (distance < bestDistance) {
      bestDistance = distance;
      bestStation = spline.cumuDist[i] + t * Math.sqrt(lengthSq);
    }
  }
  return spline.getPointAtStation(bestStation);
});

// Calculate signed curvature at each node
// cross > 0: Left turn; cross < 0: Right turn
const signedK = [];
for (let i = 0; i < N; i++) {
  const pPrev = cData[(i - 1 + N) % N];
  const pMid = cData[i];
  const pNext = cData[(i + 1) % N];
  const v1 = [pMid.pos[0] - pPrev.pos[0], pMid.pos[1] - pPrev.pos[1]];
  const v2 = [pNext.pos[0] - pMid.pos[0], pNext.pos[1] - pMid.pos[1]];
  const l1 = Math.hypot(v1[0], v1[1]);
  const l2 = Math.hypot(v2[0], v2[1]);
  const cross = v1[0] * v2[1] - v1[1] * v2[0];
  const dot = v1[0] * v2[0] + v1[1] * v2[1];
  const angle = Math.atan2(cross, dot);
  signedK.push(angle / (0.5 * (l1 + l2)));
}

// Bounding limits: stay within 70% of half-width (at least 1.25m from grass)
const dBound = [];
for (let i = 0; i < N; i++) {
  const halfW = cData[i].width * 0.5;
  // Keep start grid straight (Nodes 0, 1, 2)
  if (i <= 2 || i >= N - 1) {
    dBound.push(0);
  } else {
    dBound.push(Math.max(0.5, Math.min(3.8, halfW * 0.70 - 0.5)));
  }
}

// Minimum Curvature Optimization via Projected Gradient Descent
// J(d) = sum_i || p_{i-1} - 2*p_i + p_{i+1} ||^2 + alpha * sum_i (d_{i+1} - d_i)^2
let d = new Float64Array(N); // initialize at centerline

// Precompute initial curvature energy
function computeEnergy(dArr) {
  let E = 0;
  for (let i = 0; i < N; i++) {
    const im1 = (i - 1 + N) % N;
    const ip1 = (i + 1) % N;
    const pm1 = [
      cData[im1].pos[0] + dArr[im1] * cData[im1].right[0],
      cData[im1].pos[1] + dArr[im1] * cData[im1].right[1],
      cData[im1].pos[2] + dArr[im1] * cData[im1].right[2]
    ];
    const pi = [
      cData[i].pos[0] + dArr[i] * cData[i].right[0],
      cData[i].pos[1] + dArr[i] * cData[i].right[1],
      cData[i].pos[2] + dArr[i] * cData[i].right[2]
    ];
    const pp1 = [
      cData[ip1].pos[0] + dArr[ip1] * cData[ip1].right[0],
      cData[ip1].pos[1] + dArr[ip1] * cData[ip1].right[1],
      cData[ip1].pos[2] + dArr[ip1] * cData[ip1].right[2]
    ];
    const ax = pm1[0] - 2 * pi[0] + pp1[0];
    const ay = pm1[1] - 2 * pi[1] + pp1[1];
    const az = pm1[2] - 2 * pi[2] + pp1[2];
    E += ax * ax + ay * ay + az * az;
  }
  return E;
}

const E_initial = computeEnergy(d);
console.log(`Initial centerline curvature energy: ${E_initial.toFixed(2)}`);

const alpha = 0.05; // smoothness regularization
const lr = 0.008; // learning rate
const momentum = 0.85;
const vel = new Float64Array(N);

for (let iter = 0; iter < 1500; iter++) {
  // Compute positions
  const P = [];
  for (let i = 0; i < N; i++) {
    P.push([
      cData[i].pos[0] + d[i] * cData[i].right[0],
      cData[i].pos[1] + d[i] * cData[i].right[1],
      cData[i].pos[2] + d[i] * cData[i].right[2]
    ]);
  }

  // Compute second differences a_i = P_{i-1} - 2*P_i + P_{i+1}
  const A = [];
  for (let i = 0; i < N; i++) {
    const im1 = (i - 1 + N) % N;
    const ip1 = (i + 1) % N;
    A.push([
      P[im1][0] - 2 * P[i][0] + P[ip1][0],
      P[im1][1] - 2 * P[i][1] + P[ip1][1],
      P[im1][2] - 2 * P[i][2] + P[ip1][2]
    ]);
  }

  // Compute gradient dJ/d_i
  // dJ/d_i = 2 * r_i . ( A_{i-1} - 2*A_i + A_{i+1} ) + 2*alpha*( 2*d_i - d_{i-1} - d_{i+1} )
  for (let i = 0; i < N; i++) {
    if (dBound[i] === 0) continue;
    const im1 = (i - 1 + N) % N;
    const ip1 = (i + 1) % N;

    const bTerm = [
      A[im1][0] - 2 * A[i][0] + A[ip1][0],
      A[im1][1] - 2 * A[i][1] + A[ip1][1],
      A[im1][2] - 2 * A[i][2] + A[ip1][2]
    ];

    const gradCurv = 2 * dotProduct(cData[i].right, bTerm);
    const gradSmooth = 2 * alpha * (2 * d[i] - d[im1] - d[ip1]);
    const grad = gradCurv + gradSmooth;

    vel[i] = momentum * vel[i] - lr * grad;
    d[i] += vel[i];

    // Project onto box bounds
    if (d[i] > dBound[i]) {
      d[i] = dBound[i];
      vel[i] = 0;
    } else if (d[i] < -dBound[i]) {
      d[i] = -dBound[i];
      vel[i] = 0;
    }
  }
}

const E_optimized = computeEnergy(d);
assert(Number.isFinite(E_optimized) && E_optimized < E_initial);
const reductionPercent = ((E_initial - E_optimized) / E_initial * 100).toFixed(1);
console.log(`Optimized racing line curvature energy: ${E_optimized.toFixed(2)} (${reductionPercent}% total curvature reduction!)`);

// Analyze key corners
console.log('\nKey Corner Racing Line Analysis:');
const sampleIndices = [4, 15, 28, 45, 80, 115, 140, 175, 205];
for (const idx of sampleIndices) {
  const node = curRace.pathnodes[idx];
  const secName = node.customFields.values.sectorName;
  const offsetM = d[idx].toFixed(2);
  const dir = d[idx] > 0.3 ? 'OUTSIDE RIGHT' : d[idx] < -0.3 ? 'INSIDE LEFT / APEX' : 'CENTER';
  console.log(`  [Node ${idx.toString().padStart(3, '0')}] ${secName.padEnd(45)} Offset: ${offsetM.padStart(6)} m (${dir})`);
}
