const fs = require('fs');
const path = require('path');

const UNPACKED_MAP_BASE = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/Gheo_Nordschleife_2026V27082026';
const NORDS_ITEMS_FILE = path.join(UNPACKED_MAP_BASE, 'levels/Gheo_Nordschleife_2026/main/MissionGroup/obj/Nav/Nords/items.level.json');

const nordsObjects = fs.readFileSync(NORDS_ITEMS_FILE, 'utf8')
  .split(/\r?\n/)
  .filter(l => l.trim().length > 0)
  .map(l => JSON.parse(l));

const aiRoad = nordsObjects.find(o => o.class === 'DecalRoad' && o.name === 'aiRoad');
if (!aiRoad) {
  console.error('aiRoad not found');
  process.exit(1);
}

const chainNords = [
  ...aiRoad.nodes.slice(54, 802),
  ...aiRoad.nodes.slice(0, 54)
];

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

class ClosedLoopSpline {
  constructor(controlPoints) {
    this.pts = controlPoints;
    this.N = controlPoints.length;
    this.cumuDist = [0];
    for (let i = 0; i < this.N; i++) {
      const next = (i + 1) % this.N;
      const d = dist3d(controlPoints[i], controlPoints[next]);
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

const spline = new ClosedLoopSpline(chainNords);
const totalLength = spline.totalLength;

let currentStation = 0;
const stations = [];
while (currentStation < totalLength) {
  stations.push(currentStation);
  const k = spline.getCurvatureAtStation(currentStation);
  let step;
  if (k > 0.015) step = 30;
  else if (k > 0.008) step = 42;
  else if (k > 0.004) step = 65;
  else if (k > 0.002) step = 95;
  else step = 135;
  currentStation += step;
}

const N = stations.length;
console.log(`Generated ${N} adaptive stations on circuit.`);

// Sample data at each station
const cData = [];
for (let i = 0; i < N; i++) {
  cData.push(spline.getPointAtStation(stations[i]));
}

// Bounding limits: up to 72% of road half-width (at least 1.25m from grass)
const dBound = [];
for (let i = 0; i < N; i++) {
  const halfW = cData[i].width * 0.5;
  if (i <= 2 || i >= N - 1) {
    dBound.push(0); // keep start grid and finish line centered
  } else {
    dBound.push(Math.max(0.4, Math.min(3.8, halfW * 0.72 - 0.4)));
  }
}

// Energy function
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

let d = new Float64Array(N);
const E_init = computeEnergy(d);

const alpha = 0.08; // smoothness
const lr = 0.005;
const momentum = 0.88;
const vel = new Float64Array(N);

for (let iter = 0; iter < 1800; iter++) {
  const P = [];
  for (let i = 0; i < N; i++) {
    P.push([
      cData[i].pos[0] + d[i] * cData[i].right[0],
      cData[i].pos[1] + d[i] * cData[i].right[1],
      cData[i].pos[2] + d[i] * cData[i].right[2]
    ]);
  }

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

    if (d[i] > dBound[i]) {
      d[i] = dBound[i];
      vel[i] = 0;
    } else if (d[i] < -dBound[i]) {
      d[i] = -dBound[i];
      vel[i] = 0;
    }
  }
}

const E_opt = computeEnergy(d);
console.log(`Optimization Results:`);
console.log(`  Centerline Curvature Energy : ${E_init.toFixed(2)}`);
console.log(`  Racing Line Curvature Energy: ${E_opt.toFixed(2)}`);
console.log(`  Total Curvature Reduction   : ${((E_init - E_opt) / E_init * 100).toFixed(1)}%`);

let maxOffset = 0;
let avgOffset = 0;
for (let i = 0; i < N; i++) {
  const absOff = Math.abs(d[i]);
  if (absOff > maxOffset) maxOffset = absOff;
  avgOffset += absOff;
}
avgOffset /= N;
console.log(`  Max Lateral Apex Offset     : ${maxOffset.toFixed(2)} m`);
console.log(`  Mean Lateral Offset         : ${avgOffset.toFixed(2)} m`);
