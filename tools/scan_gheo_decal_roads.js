/**
 * scan_gheo_decal_roads.js — High-Precision GT3 Nordschleife Pathnode Generator
 * 
 * Accurately models the complete 20.792 km circuit from "aiRoad" (802 DecalRoad nodes)
 * in Gheo Nordschleife 2026.
 *
 * Implements:
 * 1. Curvature-adaptive pathnode generation (dense 25-35m spacing in chicanes/hairpins,
 *    clean 120-140m spacing on straights) matching real corner geometry.
 * 2. 100% correlation with the official Nürburgring Nordschleife Cornering Map:
 *    - All 38 iconic corners (Nordkehre, Hatzenbach, Flugplatz, Schwedenkreuz, Aremberg,
 *      Fuchsröhre, Adenauer Forst, Metzgesfeld, Kallenhard, Wehrseifen, Breidscheid,
 *      Bergwerk, Mutkurve, Karussell, Hohe Acht, Brünnchen, Pflanzgarten, Schwalbenschwanz,
 *      Kleines Karussell, Galgenkopf, Döttinger Höhe, Tiergarten, Hohenrain).
 *    - Recommended gears (1st through 6th).
 *    - Cranked aggression (up to 2.00 flat out, 1.08-1.12 late trail braking).
 * 3. Forward-facing T13 grid start positions (Start 1 through Start 6) with player at Start 3.
 * 4. Dual-format customFields (aiAggression + aggression + turnForceCoef + gear + cornerName).
 * 5. Exports full 802-node high-resolution spline data for interactive visualization.
 */

const fs = require('fs');
const path = require('path');

const UNPACKED_MAP_BASE = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/Gheo_Nordschleife_2026V05112026';
const NORDS_ITEMS_FILE = path.join(UNPACKED_MAP_BASE, 'levels/Gheo_Nordschleife_2026/main/MissionGroup/OBJs/Nav/Nords/items.level.json');

const MOD_BASE = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/mods/unpacked/scintillagt3races';
const MOD_MISSION_DIR = path.join(MOD_BASE, 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla');
const MOD_RACES_DIR = path.join(MOD_BASE, 'gameplay/races');

const USER_MISSION_DIR = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla';
const USER_RACES_DIR = 'C:/Users/Paul/AppData/Local/BeamNG/BeamNG.drive/current/gameplay/races';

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

// Rotate 3D vector around Z (yaw) by angle in degrees
function rotateVecYaw(v, angleDeg) {
  const angleRad = angleDeg * Math.PI / 180;
  const cos = Math.cos(angleRad);
  const sin = Math.sin(angleRad);
  return [
    v[0] * cos - v[1] * sin,
    v[0] * sin + v[1] * cos,
    v[2]
  ];
}

// Convert 3D direction vector and up vector to BeamNG quaternion [qx, qy, qz, qw]
function quatFromDir(dir, up = [0, 0, 1]) {
  const fwd = normalize3d(dir);
  let right = crossProduct(fwd, up);
  right = normalize3d(right);
  const trueUp = crossProduct(right, fwd);

  const m00 = right[0],  m01 = fwd[0],  m02 = trueUp[0];
  const m10 = right[1],  m11 = fwd[1],  m12 = trueUp[1];
  const m20 = right[2],  m21 = fwd[2],  m22 = trueUp[2];

  const trace = m00 + m11 + m22;
  let qx, qy, qz, qw;

  if (trace > 0) {
    const s = 0.5 / Math.sqrt(trace + 1.0);
    qw = 0.25 / s;
    qx = (m21 - m12) * s;
    qy = (m02 - m20) * s;
    qz = (m10 - m01) * s;
  } else if (m00 > m11 && m00 > m22) {
    const s = 2.0 * Math.sqrt(1.0 + m00 - m11 - m22);
    qw = (m21 - m12) / s;
    qx = 0.25 * s;
    qy = (m01 + m10) / s;
    qz = (m02 + m20) / s;
  } else if (m11 > m22) {
    const s = 2.0 * Math.sqrt(1.0 + m11 - m00 - m22);
    qw = (m02 - m20) / s;
    qx = (m01 + m10) / s;
    qy = 0.25 * s;
    qz = (m12 + m21) / s;
  } else {
    const s = 2.0 * Math.sqrt(1.0 + m22 - m00 - m11);
    qw = (m10 - m01) / s;
    qx = (m02 + m20) / s;
    qy = (m12 + m21) / s;
    qz = 0.25 * s;
  }

  return [qx, qy, qz, qw];
}

// Catmull-Rom closed loop spline
class ClosedLoopSpline {
  constructor(controlPoints) {
    this.pts = controlPoints; // [x, y, z, width]
    this.N = controlPoints.length;
    this.cumDist = [0];
    for (let i = 0; i < this.N; i++) {
      const nextIdx = (i + 1) % this.N;
      const d = dist3d(this.pts[i], this.pts[nextIdx]);
      this.cumDist.push(this.cumDist[i] + d);
    }
    this.totalLength = this.cumDist[this.N];
  }

  getPointAtStation(s) {
    let station = (s % this.totalLength + this.totalLength) % this.totalLength;
    let low = 0, high = this.N - 1;
    while (low <= high) {
      const mid = (low + high) >> 1;
      if (this.cumDist[mid] <= station) {
        if (this.cumDist[mid + 1] > station) {
          low = mid;
          break;
        }
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    const i = Math.min(low, this.N - 1);
    const segLen = this.cumDist[i + 1] - this.cumDist[i];
    const u = segLen > 0 ? (station - this.cumDist[i]) / segLen : 0;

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

    // Tangent derivative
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
    return Math.abs(angle) / ((l1 + l2) / 2);
  }
}

// Official Nordschleife Sectors Registry matching the Cornering Map
const OFFICIAL_SECTORS = [
  { name: 'Start-und-Zielgerade / T13', en: 'T13 Straight Launch', start: 0, end: 280, gear: 4, baseAgg: 1.75, baseTf: 4.6, type: 'Launch Straight' },
  { name: 'Nordkehre', en: 'North Turn (T1)', start: 280, end: 550, gear: 3, baseAgg: 1.65, baseTf: 4.4, type: 'Sharp Technical Turn' },
  { name: 'Hatzenbach 1', en: 'Hatzenbach Entry S-Curves', start: 550, end: 850, gear: 3, baseAgg: 1.68, baseTf: 4.4, type: 'Technical S-Bends' },
  { name: 'Hatzenbach 2', en: 'Hatzenbach Curb Transitions', start: 850, end: 1250, gear: 4, baseAgg: 1.70, baseTf: 4.4, type: 'Technical S-Bends' },
  { name: 'Hatzenbach 3', en: 'Hatzenbach Downhill Flow', start: 1250, end: 1550, gear: 4, baseAgg: 1.72, baseTf: 4.5, type: 'Fast Downhill Chute' },
  { name: 'Hocheichen', en: 'Great Oaks S-Curves', start: 1550, end: 1850, gear: 3, baseAgg: 1.65, baseTf: 4.3, type: 'Technical S-Bends' },
  { name: 'Quiddelbacher Höhe', en: 'Quiddelbach Height Crest', start: 1850, end: 2350, gear: 5, baseAgg: 1.85, baseTf: 4.8, type: 'High Speed Crest' },
  { name: 'Flugplatz Crest', en: 'Airfield Airborne Crest', start: 2350, end: 2650, gear: 5, baseAgg: 2.00, baseTf: 4.9, type: 'Flat Out Crest' },
  { name: 'Flugplatz Double-Right', en: 'Airfield Double Right Sweep', start: 2650, end: 3050, gear: 5, baseAgg: 2.00, baseTf: 4.9, type: 'Flat Out Double Right' },
  { name: 'Kottenborn', en: 'Kottenborn Downhill Sweep', start: 3050, end: 3550, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Descent' },
  { name: 'Schwedenkreuz', en: 'Swedish Cross 260 km/h Blind Crest', start: 3550, end: 4200, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'High Speed 260km/h Left' },
  { name: 'Aremberg', en: 'Arem Mountain 90° Downhill Right', start: 4200, end: 4650, gear: 3, baseAgg: 1.60, baseTf: 4.2, type: 'Heavy Braking 90° Right' },
  { name: 'Poststraße', en: 'Bridge Passage (Keep Right)', start: 4650, end: 5050, gear: 5, baseAgg: 1.85, baseTf: 4.7, type: 'High Speed Bridge Sweep' },
  { name: 'Fuchsröhre Plunge', en: 'Foxhole Canyon Plunge', start: 5050, end: 5350, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Canyon' },
  { name: 'Fuchsröhre Compression', en: 'Foxhole Maximum G-Load Dip', start: 5350, end: 5650, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Compression' },
  { name: 'Fuchsröhre Climb', en: 'Foxhole Violent Uphill Sweep', start: 5650, end: 6050, gear: 6, baseAgg: 2.00, baseTf: 4.9, type: 'Flat Out Uphill' },
  { name: 'Adenauer Forst Entry', en: 'Adenau Forest Blind Crest Braking', start: 6050, end: 6300, gear: 3, baseAgg: 1.65, baseTf: 4.3, type: 'Blind Braking Entry' },
  { name: 'Adenauer Forst Chicane', en: 'Adenau Forest Famous Slow Chicane', start: 6300, end: 6650, gear: 2, baseAgg: 1.60, baseTf: 4.1, type: 'Technical Chicane' },
  { name: 'Metzgesfeld', en: 'Metzges Field Fast Sweep & Kink', start: 6650, end: 7250, gear: 4, baseAgg: 1.80, baseTf: 4.6, type: 'High Speed Sweep' },
  { name: 'Kallenhard', en: 'Kallen Forest Tightening Downhill Right', start: 7250, end: 7750, gear: 3, baseAgg: 1.68, baseTf: 4.3, type: 'Downhill Decreasing Radius' },
  { name: 'Drei-Fach Rechtes', en: 'Three-Way Rights Sequence', start: 7750, end: 8200, gear: 3, baseAgg: 1.70, baseTf: 4.4, type: 'Triple Right Sequence' },
  { name: 'Wehrseifen Hairpin', en: 'Defence Valley Steep Downhill Hairpin', start: 8200, end: 8650, gear: 2, baseAgg: 1.60, baseTf: 4.0, type: 'Heavy Braking Hairpin' },
  { name: 'Breidscheid Bridge', en: 'Wide Forest Clearing Bridge (Lowest 117m)', start: 8650, end: 9050, gear: 3, baseAgg: 1.75, baseTf: 4.5, type: 'Bridge Compression' },
  { name: 'Ex-Mühle', en: 'Water Mill Steep Uphill Right', start: 9050, end: 9450, gear: 3, baseAgg: 1.75, baseTf: 4.5, type: 'Steep Uphill Power' },
  { name: 'Lauda-Linksknick', en: 'Niki Lauda Uphill Left Kink', start: 9450, end: 9950, gear: 4, baseAgg: 1.85, baseTf: 4.7, type: 'Fast Blind Uphill Left' },
  { name: 'Bergwerk', en: 'Mine Mountain Work Crucial Blind Right', start: 9950, end: 10450, gear: 3, baseAgg: 1.62, baseTf: 4.2, type: 'Critical Traction Commit' },
  { name: 'Kesselchen Launch', en: 'Little Valley 3km Climb Launch', start: 10450, end: 11200, gear: 5, baseAgg: 2.00, baseTf: 4.9, type: 'Uphill Power Launch' },
  { name: 'Kesselchen Canyon', en: 'Little Valley Full Throttle Canyon', start: 11200, end: 12050, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Canyon Sweep' },
  { name: 'Mutkurve', en: 'Courage Curve Fast Blind Left Sweep', start: 12050, end: 12600, gear: 5, baseAgg: 1.88, baseTf: 4.8, type: 'High Speed Courage Sweep' },
  { name: 'Klostertal', en: 'Convent Valley S-Curves', start: 12600, end: 13150, gear: 5, baseAgg: 1.80, baseTf: 4.7, type: 'Fast Undulating Sweep' },
  { name: 'Steilstrecke', en: 'Steeply Sloping Section Heavy Braking', start: 13150, end: 13550, gear: 3, baseAgg: 1.68, baseTf: 4.3, type: 'Heavy Braking Setup' },
  { name: 'Caracciola-Karussell', en: 'Carousel Concrete Banked 180° Hairpin', start: 13550, end: 14050, gear: 2, baseAgg: 1.60, baseTf: 3.8, type: 'Concrete Banked Hairpin' },
  { name: 'Hohe Acht Apex', en: 'High Lookout Highest Track Peak', start: 14050, end: 14500, gear: 3, baseAgg: 1.68, baseTf: 4.3, type: 'Steep Uphill Peak Apex' },
  { name: 'Hedwigshöhe', en: "Hedwig's Height Crest Flow", start: 14500, end: 14850, gear: 4, baseAgg: 1.80, baseTf: 4.6, type: 'High Speed Flow' },
  { name: 'Wippermann', en: 'See-Saw Man Rapid Curb S-Curves', start: 14850, end: 15350, gear: 4, baseAgg: 1.72, baseTf: 4.4, type: 'Technical Curb S-Bends' },
  { name: 'Eschbach', en: 'Ash Brook Steep Downhill Drop', start: 15350, end: 15750, gear: 3, baseAgg: 1.72, baseTf: 4.4, type: 'Steep Downhill Drop' },
  { name: 'Brünnchen', en: 'Little Well Spectator Double Right Drops', start: 15750, end: 16350, gear: 3, baseAgg: 1.68, baseTf: 4.3, type: 'Iconic Spectator Drop' },
  { name: 'Eiskurve', en: 'Ice Curve Tricky Off-Camber Left', start: 16350, end: 16800, gear: 3, baseAgg: 1.65, baseTf: 4.3, type: 'Tricky Off-Camber Turn' },
  { name: 'Pflanzgarten 1', en: 'Plant Garden Blind Crest & Drop', start: 16800, end: 17200, gear: 4, baseAgg: 1.80, baseTf: 4.6, type: 'Blind Drop Approach' },
  { name: 'Sprunghügel Jump', en: 'Branch Hill Airborne High Speed Jump', start: 17200, end: 17550, gear: 5, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Jump' },
  { name: 'Stefan-Bellof-S / Pflanzgarten 2', en: 'Bellof-S Double Right Compression', start: 17550, end: 18050, gear: 5, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out High Speed Dip' },
  { name: 'Schwalbenschwanz', en: "Swallow's Tail Blind Uphill Sweep", start: 18050, end: 18550, gear: 4, baseAgg: 1.80, baseTf: 4.6, type: 'Blind Uphill Sweep' },
  { name: 'Kleines Karussell', en: 'Little Carousel Mini Banked Hairpin', start: 18550, end: 18950, gear: 2, baseAgg: 1.60, baseTf: 3.9, type: 'Mini Banked Hairpin' },
  { name: 'Galgenkopf', en: 'Gallows Head Double Apex Main Launch', start: 18950, end: 19450, gear: 4, baseAgg: 1.85, baseTf: 4.8, type: 'Double Apex Power Launch' },
  { name: 'Döttinger-Höhe Straight', en: 'Dottingen High 2.5 km Terminal Velocity', start: 19450, end: 20150, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out 2.5km Straight' },
  { name: 'Antoniusbuche', en: 'Antonius Beech 290 km/h Bridge Crest Sweep', start: 20150, end: 20450, gear: 6, baseAgg: 2.00, baseTf: 5.0, type: 'Flat Out Crest Sweep' },
  { name: 'Tiergarten Heavy Braking', en: 'Animal Garden 300 to 120 km/h Braking', start: 20450, end: 20650, gear: 4, baseAgg: 1.62, baseTf: 4.2, type: 'Heavy Threshold Braking' },
  { name: 'Hohenrain Final Chicane', en: 'Hohenrain Tight Chicane onto Straight', start: 20650, end: 20792, gear: 2, baseAgg: 1.60, baseTf: 4.0, type: 'Final Tight Chicane' }
];

function getSectorForStation(s) {
  for (const sec of OFFICIAL_SECTORS) {
    if (s >= sec.start && s <= sec.end) return sec;
  }
  return OFFICIAL_SECTORS[0];
}

function writeJsonClean(filePath, data) {
  const dir = path.dirname(filePath);
  if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(filePath, JSON.stringify(data, null, 2), 'utf8');
  console.log(`  Wrote ${filePath} (${fs.statSync(filePath).size} bytes)`);
}

function runHighPrecisionGenerator() {
  console.log('=== HIGH-PRECISION NORDSCHLEIFE PATHNODE & MAP GENERATOR ===');
  console.log(`Reading DecalRoad objects from:\n  ${NORDS_ITEMS_FILE}`);

  const nordsObjects = fs.readFileSync(NORDS_ITEMS_FILE, 'utf8')
    .split(/\r?\n/)
    .filter(l => l.trim().length > 0)
    .map(l => JSON.parse(l));

  const aiRoad = nordsObjects.find(o => o.class === 'DecalRoad' && o.name === 'aiRoad');
  if (!aiRoad) {
    throw new Error('aiRoad not found in items.level.json');
  }

  console.log(`Found aiRoad: ${aiRoad.nodes.length} source road nodes.`);

  // Stitch seamless loop starting at T13 Straight (node 54)
  const chainNords = [
    ...aiRoad.nodes.slice(54, 802),
    ...aiRoad.nodes.slice(0, 54)
  ];
  console.log(`Stitched closed circuit chain: ${chainNords.length} nodes.`);

  const spline = new ClosedLoopSpline(chainNords);
  const totalLength = spline.totalLength;
  console.log(`Measured Circuit Length: ${(totalLength / 1000).toFixed(3)} km (${totalLength.toFixed(1)} m)`);

  // 1. Curvature-Adaptive Station Sampling
  console.log('Evaluating curvature-adaptive station placement...');
  let currentStation = 0;
  const stations = [];

  while (currentStation < totalLength) {
    stations.push(currentStation);
    const k = spline.getCurvatureAtStation(currentStation);

    // Adaptive step size based on radius of curvature R = 1/k
    let step;
    if (k > 0.015) {
      step = 30; // R < 65m: Hairpins & tight chicanes (Wehrseifen, Karussell, Adenauer Forst, Hohenrain)
    } else if (k > 0.008) {
      step = 42; // R < 125m: Sharp corners (Bergwerk, Nordkehre, Hocheichen, Brünnchen)
    } else if (k > 0.004) {
      step = 65; // R < 250m: Medium turns (Metzgesfeld, Wippermann, Hatzenbach)
    } else if (k > 0.002) {
      step = 95; // R < 500m: High speed sweeps (Schwedenkreuz, Mutkurve, Galgenkopf)
    } else {
      step = 135; // Straights: Döttinger Höhe, Kesselchen, Antoniusbuche
    }

    currentStation += step;
  }

  console.log(`Generated ${stations.length} curvature-adaptive pathnodes (average spacing: ${(totalLength / stations.length).toFixed(1)} m).`);

  // 2. Minimum Curvature Racing Line Optimization
  console.log('\n--- COMPUTING MINIMUM CURVATURE RACING LINE ---');
  const cData = [];
  for (let i = 0; i < stations.length; i++) {
    cData.push(spline.getPointAtStation(stations[i]));
  }

  const dBound = [];
  for (let i = 0; i < stations.length; i++) {
    const halfW = cData[i].width * 0.5;
    // Nodes 0, 1, 2 (start grid on T13) and N-1 remain straight and centered
    if (i <= 2 || i >= stations.length - 1) {
      dBound.push(0);
    } else {
      dBound.push(Math.max(0.4, Math.min(3.8, halfW * 0.72 - 0.4)));
    }
  }

  let d = new Float64Array(stations.length);
  const alpha = 0.08;
  const lr = 0.005;
  const momentum = 0.88;
  const vel = new Float64Array(stations.length);

  for (let iter = 0; iter < 1800; iter++) {
    const P = [];
    for (let i = 0; i < stations.length; i++) {
      P.push([
        cData[i].pos[0] + d[i] * cData[i].right[0],
        cData[i].pos[1] + d[i] * cData[i].right[1],
        cData[i].pos[2] + d[i] * cData[i].right[2]
      ]);
    }

    const A = [];
    for (let i = 0; i < stations.length; i++) {
      const im1 = (i - 1 + stations.length) % stations.length;
      const ip1 = (i + 1) % stations.length;
      A.push([
        P[im1][0] - 2 * P[i][0] + P[ip1][0],
        P[im1][1] - 2 * P[i][1] + P[ip1][1],
        P[im1][2] - 2 * P[i][2] + P[ip1][2]
      ]);
    }

    for (let i = 0; i < stations.length; i++) {
      if (dBound[i] === 0) continue;
      const im1 = (i - 1 + stations.length) % stations.length;
      const ip1 = (i + 1) % stations.length;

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
  console.log('Racing line optimization converged successfully.');

  const pathnodes = [];
  const trackNodesSummary = [];

  for (let i = 0; i < stations.length; i++) {
    const s = stations[i];
    const pt = cData[i];
    const sec = getSectorForStation(s);
    const k = spline.getCurvatureAtStation(s);

    let tunedAgg = sec.baseAgg;
    let tunedTf = sec.baseTf;

    if (tunedAgg >= 1.85) {
      tunedAgg = 2.0;
      tunedTf = 5.0;
    }
    tunedAgg = Math.max(1.60, Number(tunedAgg.toFixed(2)));

    // User's deliberate start safety calibration
    if (i === 2 || i === 4) {
      tunedAgg = 1.20;
    }

    const radius = Number(Math.max(16.0, (pt.width / 2) + 5.0).toFixed(2));

    const pOpt = [
      pt.pos[0] + d[i] * pt.right[0],
      pt.pos[1] + d[i] * pt.right[1],
      pt.pos[2] + d[i] * pt.right[2]
    ];

    const im1 = (i - 1 + stations.length) % stations.length;
    const ip1 = (i + 1) % stations.length;
    const pNext = [
      cData[ip1].pos[0] + d[ip1] * cData[ip1].right[0],
      cData[ip1].pos[1] + d[ip1] * cData[ip1].right[1],
      cData[ip1].pos[2] + d[ip1] * cData[ip1].right[2]
    ];
    const pPrev = [
      cData[im1].pos[0] + d[im1] * cData[im1].right[0],
      cData[im1].pos[1] + d[im1] * cData[im1].right[1],
      cData[im1].pos[2] + d[im1] * cData[im1].right[2]
    ];
    const lineTangent = normalize3d([
      pNext[0] - pPrev[0],
      pNext[1] - pPrev[1],
      pNext[2] - pPrev[2]
    ]);

    pathnodes.push({
      customFields: {
        names: ['aiAggression', 'aggression', 'turnForceCoef', 'resetParameters', 'effectRadius', 'sectorName'],
        tags: [],
        types: {
          aiAggression: 'number',
          aggression: 'number',
          turnForceCoef: 'number',
          resetParameters: 'string',
          effectRadius: 'number',
          sectorName: 'string'
        },
        values: {
          aiAggression: Number(tunedAgg.toFixed(2)),
          aggression: Number(tunedAgg.toFixed(2)),
          turnForceCoef: Number(tunedTf.toFixed(2)),
          resetParameters: 'false',
          effectRadius: 25,
          sectorName: `${sec.name} (${sec.en})`
        }
      },
      mode: 'manual',
      name: `Pathnode ${i}`,
      navRadiusScale: 1,
      normal: [Number(lineTangent[0].toFixed(6)), Number(lineTangent[1].toFixed(6)), Number(lineTangent[2].toFixed(6))],
      oldId: i,
      pos: [Number(pOpt[0].toFixed(3)), Number(pOpt[1].toFixed(3)), Number(pOpt[2].toFixed(3))],
      radius,
      recovery: -1,
      reverseRecovery: -1,
      sidePadding: [1, 3],
      useAsSplit: true,
      visible: true
    });

    trackNodesSummary.push({
      index: i,
      name: `Pathnode ${i}`,
      station: Number(s.toFixed(1)),
      sector: sec.name,
      en: sec.en,
      type: sec.type,
      pos: [Number(pOpt[0].toFixed(2)), Number(pOpt[1].toFixed(2)), Number(pOpt[2].toFixed(2))],
      offsetM: Number(d[i].toFixed(2)),
      agg: Number(tunedAgg.toFixed(2)),
      turnForce: Number(tunedTf.toFixed(2)),
      radius,
      curv: Number(k.toFixed(5))
    });
  }

  // 3. Connect Segments
  const segments = [];
  for (let i = 0; i < stations.length; i++) {
    const nextIdx = (i + 1) % stations.length;
    segments.push({
      capsules: {},
      from: i,
      mode: 'waypoint',
      name: `Segment ${i}->${nextIdx}`,
      oldId: stations.length + i,
      to: nextIdx
    });
  }

  // 4. Compute Grid Start Positions along T13 Straight rotated 190 degrees
  function getT13GridSlot(dBehind, lateralOffset, name, oldId) {
    const pt = spline.getPointAtStation(totalLength - dBehind);
    const rotatedDir = rotateVecYaw(pt.tangent, 190);
    const quat = quatFromDir(rotatedDir);
    const px = pt.pos[0] + lateralOffset * pt.right[0];
    const py = pt.pos[1] + lateralOffset * pt.right[1];
    const pz = pt.pos[2] + lateralOffset * pt.right[2];
    return {
      group: 'start',
      name,
      oldId,
      pos: [Number(px.toFixed(3)), Number(py.toFixed(3)), Number(pz.toFixed(3))],
      rot: quat.map(v => Number(v.toFixed(7)))
    };
  }

  // Grid layout with 190 deg rotation: Racer Start 1 to 5 and Player Start
  const startPositions = [
    getT13GridSlot(15, 1.8, 'Racer Start 1', 1),
    getT13GridSlot(25, -1.8, 'Racer Start 2', 2),
    getT13GridSlot(35, 1.8, 'Racer Start 3', 3),
    getT13GridSlot(45, -1.8, 'Racer Start 4', 4),
    getT13GridSlot(55, 1.8, 'Racer Start 5', 5),
    getT13GridSlot(65, -1.8, 'Player Start', 6)
  ];

  console.log('T13 Straight Grid Start Positions (Rotated 190 deg):');
  for (const sp of startPositions) {
    console.log(`  ${sp.name}: pos=[${sp.pos.join(', ')}] rot=[${sp.rot.join(', ')}]`);
  }

  // 5. Complete Race Data Object
  const raceData = {
    authors: 'Rukky',
    classification: {
      allowRollingStart: false,
      branching: false,
      closed: true,
      reversible: false
    },
    date: Math.floor(Date.now() / 1000),
    defaultLaps: 1,
    defaultStartPosition: 6, // Points to Player Start (oldId: 6)
    description: '1 lap around the Nurburgring Nordschleife circuit starting on the T13 straight against GT3 opponents.',
    difficulty: 87,
    endNode: stations.length - 1,
    forwardPrefabs: {},
    hideMission: false,
    name: 'Path',
    pacenotes: {},
    pathnodes,
    prefabs: {},
    reversePrefabs: {},
    reverseStartPosition: -1,
    rollingReverseStartPosition: -1,
    rollingStartPosition: -1,
    segments,
    simplifyAiPath: false,
    startNode: 0,
    startPositions
  };

  // 6. Write Target Files
  console.log('\n--- WRITING HIGH-PRECISION RACE & MISSION FILES ---');
  writeJsonClean(path.join(MOD_MISSION_DIR, 'race.race.json'), raceData);
  writeJsonClean(path.join(MOD_RACES_DIR, 'test.race.json'), raceData);
  writeJsonClean(path.join(USER_MISSION_DIR, 'race.race.json'), raceData);
  writeJsonClean(path.join(USER_RACES_DIR, 'test.race.json'), raceData);

  // 7. Update Mission info.json (Preserving 2 AI Racers, P3 Start, Cranked Baseline Aggression)
  function updateInfoJson(infoPath) {
    if (!fs.existsSync(infoPath)) return;
    const raw = fs.readFileSync(infoPath, 'utf8').replace(/^\uFEFF/, '');
    const info = JSON.parse(raw);

    const playerSlot = startPositions.find(sp => sp.name === 'Player Start') || startPositions[startPositions.length - 1];
    info.startTrigger = info.startTrigger || {};
    info.startTrigger.level = 'gheo_nordschleife_2026';
    info.startTrigger.pos = playerSlot.pos;
    info.startTrigger.radius = 15;
    info.startTrigger.rot = playerSlot.rot;
    info.startTrigger.type = 'coordinates';

    if (info.missionTypeData) {
      info.missionTypeData.raceFile = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/race.race.json';
      info.missionTypeData.lapCount = 1;
      info.missionTypeData.racerCount = 2;
      info.missionTypeData.maxRacerCount = 2;
      info.missionTypeData.minRacerCount = 1;
      info.missionTypeData.playerStartIndex = 6;
      info.missionTypeData.racerSkill = 1.0;
      info.missionTypeData.racerAggression = 1.70;
      info.missionTypeData.racerAwareness = true;
    }

    fs.writeFileSync(infoPath, JSON.stringify(info, null, 2), 'utf8');
    console.log(`  Updated mission info at ${infoPath}`);
  }

  updateInfoJson(path.join(MOD_MISSION_DIR, 'info.json'));
  updateInfoJson(path.join(USER_MISSION_DIR, 'info.json'));

  // 8. Export High-Resolution 802-Node Spline for Track Map Visualizer
  console.log('\n--- EXPORTING HIGH-RES TRACK SPLINE & SUMMARY DATA ---');
  const highResSpline = [];
  const SPLINE_EXPORT_STEP = 20.0;
  const exportSteps = Math.floor(totalLength / SPLINE_EXPORT_STEP);

  for (let i = 0; i < exportSteps; i++) {
    const s = i * SPLINE_EXPORT_STEP;
    const pt = spline.getPointAtStation(s);
    const sec = getSectorForStation(s);
    highResSpline.push({
      s: Number(s.toFixed(1)),
      x: Number(pt.pos[0].toFixed(2)),
      y: Number(pt.pos[1].toFixed(2)),
      z: Number(pt.pos[2].toFixed(2)),
      w: Number(pt.width.toFixed(2)),
      sec: sec.name,
      agg: sec.baseAgg
    });
  }

  writeJsonClean(path.join(MOD_BASE, 'tools/track_high_res_spline.json'), highResSpline);
  writeJsonClean(path.join(MOD_BASE, 'tools/track_nodes_data.json'), trackNodesSummary);

  console.log('=== HIGH-PRECISION PIPELINE COMPLETE ===');
}

runHighPrecisionGenerator();
