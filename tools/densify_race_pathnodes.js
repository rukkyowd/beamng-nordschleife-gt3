// ============================================================================
// densify_race_pathnodes.js
// Rebuilds gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/
// race.race.json from the verified high-res track spline
// (tools/track_high_res_spline.json, 1039 pts @ 20m, sector + aggression data).
//
// WHY: the current race file has only 222 pathnodes (~92m apart). The vanilla
// AI plan is built from exactly this chain, so a sparse chain means a sparse
// AI plan: coarse lookahead, flattened corners, false zigzag curvature spikes.
// The dense spline (4.6x denser) becomes the AI plan instead.
//
// WHAT IT DOES
//  - backs up the current race.race.json (race.race.json.bak-densify-TIMESTAMP)
//  - pathnodes: one per spline point, pos/width from spline, customFields
//    (sectorName, aiAggression, turnForceCoef) mapped from hand-tuned sectors
//  - segments: closed loop i -> i+1, last -> 0
//  - useAsSplit on lap-sector boundary nodes (every sec change) + node 0
//  - keeps every other top-level race property (startPositions, authors, ...)
//  - prints: unmatched sector-name report, new curvature distribution, and a
//    generated SECTOR_TUNINGS block for script.lua (written to
//    tools/sector_tunings.generated.lua)
//
// RUN:  node tools/densify_race_pathnodes.js
// ============================================================================

'use strict';
const fs = require('fs');
const path = require('path');

const MISSION_DIR = path.join(__dirname, '..', 'gameplay', 'missions', 'gheo_nordschleife_2026', 'aiRace', '001-Scintilla');
const RACE_JSON   = path.join(MISSION_DIR, 'race.race.json');
const SPLINE_JSON = path.join(__dirname, 'track_high_res_spline.json');
const OUT_TUNINGS = path.join(__dirname, 'sector_tunings.generated.lua');

const race   = JSON.parse(fs.readFileSync(RACE_JSON, 'utf8'));
const spline = JSON.parse(fs.readFileSync(SPLINE_JSON, 'utf8'));

if (!Array.isArray(race.pathnodes) || race.pathnodes.length === 0) throw new Error('race.race.json has no pathnodes');
if (!Array.isArray(spline) || spline.length < 10) throw new Error('track_high_res_spline.json invalid');
console.log(`[densify] source race pathnodes: ${race.pathnodes.length} | spline points: ${spline.length}`);

// ---------------------------------------------------------------------------
// Hand-tuned sector parameters from script.lua SECTOR_TUNINGS.
// Matched to spline sector names by normalized-substring, with umlaut aliases
// (the spline uses Ã¶/Ã¼, the Lua table uses oe/ue spellings).
// ---------------------------------------------------------------------------
const OLD_SECTORS = [
  { name: 'T13 Straight Launch',     keys: ['t13', 'zielgerade'],    tf:4.50, fric: 2.00, kv: 0.42 },
  { name: 'Nordkehre T1',            keys: ['nordkehre'],            tf:3.20, fric: 1.30, kv: 0.48 },
  { name: 'Hatzenbach S-Curves',     keys: ['hatzenbach'],           tf:4.00, fric: 1.60, kv: 0.44 },
  { name: 'Hocheichen Bridge',       keys: ['hocheichen'],           tf:3.50, fric: 1.35, kv: 0.48 },
  { name: 'Quiddelbacher Crest',     keys: ['quiddelbach'],          tf:2.80, fric: 1.15, kv: 0.55 },
  { name: 'Flugplatz Fast Sweeps',   keys: ['flugplatz'],            tf:4.50, fric: 1.95, kv: 0.40 },
  { name: 'Schwedenkreuz Blind Sweep', keys: ['schwedenkreuz'],      tf:4.00, fric: 1.80, kv: 0.46 },
  { name: 'Aremberg Heavy Braking',  keys: ['aremberg'],             tf:3.20, fric: 1.30, kv: 0.48 },
  { name: 'Poststrasse Plunge',      keys: ['poststrasse', 'poststrase', 'poststraße'], tf: 4.00, fric: 1.95, kv: 0.42 },
  { name: 'Fuchsroehre Compression', keys: ['fuchsroehre', 'fuchsrohr'], tf: 4.50, fric: 2.10, kv: 0.38 },
  { name: 'Adenauer Forst Chicane',  keys: ['adenauer'],             tf:3.00, fric: 1.25, kv: 0.48 },
  { name: 'Metzgesfeld Flowing',     keys: ['metzges'],              tf:3.80, fric: 1.65, kv: 0.44 },
  { name: 'Kallenhard Triple Right', keys: ['kallenhard', 'drei-fach', 'dreifach'], tf: 3.60, fric: 1.40, kv: 0.46 },
  { name: 'Wehrseifen Hairpin',      keys: ['wehrseifen'],           tf:3.00, fric: 1.25, kv: 0.48 },
  { name: 'Breidscheid Bridge',      keys: ['breidscheid'],          tf:3.50, fric: 1.45, kv: 0.46 },
  { name: 'Ex-Muehle Uphill Climb',  keys: ['muehle', 'muhle'],               tf:3.80, fric: 1.65, kv: 0.44 },
  { name: 'Lauda-Linksknick',        keys: ['lauda'],                tf:4.50, fric: 2.00, kv: 0.40 },
  { name: 'Bergwerk Blind Right',    keys: ['bergwerk'],             tf:3.40, fric: 1.35, kv: 0.48 },
  { name: 'Kesselchen 3km Uphill',   keys: ['kesselchen'],           tf:4.50, fric: 2.10, kv: 0.38 },
  { name: 'Mutkurve Fast Blind Sweep', keys: ['mutkurve'],           tf:4.50, fric: 2.00, kv: 0.40 },
  { name: 'Klostertal S-Curves',     keys: ['klostertal'],           tf:4.00, fric: 1.80, kv: 0.42 },
  { name: 'Steilstrecke Braking',    keys: ['steilstrecke'],         tf:3.20, fric: 1.30, kv: 0.48 },
  { name: 'Karussell Banked',        keys: ['karussell'],            tf:3.20, fric: 1.35, kv: 0.48 },
  { name: 'Hohe Acht Apex',          keys: ['hohe acht', 'hoheacht'], tf: 3.60, fric: 1.45, kv: 0.46 },
  { name: 'Hedwigshoehe Crest Flow', keys: ['hedwigsh'],             tf:3.80, fric: 1.70, kv: 0.44 },
  { name: 'Wippermann Curb Chicane', keys: ['wippermann'],           tf:3.60, fric: 1.50, kv: 0.46 },
  { name: 'Eschbach Downhill',       keys: ['eschbach'],             tf:3.60, fric: 1.50, kv: 0.46 },
  { name: 'Bruennchen Double Rights', keys: ['bruch', 'brunnchen', 'brÃ¼nnchen'], tf: 3.60, fric: 1.45, kv: 0.46 },
  { name: 'Eiskurve Off-Camber',     keys: ['eiskurve'],             tf:3.60, fric: 1.45, kv: 0.46 },
  { name: 'Pflanzgarten 1',          keys: ['pflanzgarten'],         tf:4.00, fric: 1.70, kv: 0.48 },
  { name: 'Sprunghuegel Airborne',   keys: ['sprungh'],              tf:2.50, fric: 1.15, kv: 0.58 },
  { name: 'Stefan-Bellof-S High-G',  keys: ['bellof', 'stefan'],     tf:4.50, fric: 1.90, kv: 0.42 },
  { name: 'Schwalbenschwanz Uphill', keys: ['schwalben'],            tf:4.50, fric: 1.95, kv: 0.40 },
  { name: 'Galgenkopf Launch Sweeper', keys: ['galgenkopf'],         tf:4.50, fric: 1.95, kv: 0.40 },
  { name: 'Doettinger Hoehe Straight', keys: ['doettinger', 'dÃ¶ttinger', 'dottinger-'], tf: 4.50, fric: 2.10, kv: 0.38 },
  { name: 'Tiergarten 290km/h Braking', keys: ['tiergarten'],        tf:3.50, fric: 1.45, kv: 0.46 },
  { name: 'Hohenrain Final Chicane', keys: ['hohenrain'],            tf:3.20, fric: 1.30, kv: 0.48 },
];
const DEFAULT_SECTOR = { name: 'DEFAULT', tf: 4.00, fric: 1.85, kv: 0.42 };

// normalize: lowercase + strip diacritics
function norm(s) {
  return s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
}
function matchSector(secName) {
  const n = norm(secName);
  for (const s of OLD_SECTORS) {
    for (const k of s.keys) {
      if (n.includes(norm(k))) return s;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Build sector runs: consecutive spline points sharing `sec`
// ---------------------------------------------------------------------------
const runs = [];
for (let i = 0; i < spline.length; i++) {
  const sec = spline[i].sec || 'unknown';
  const last = runs[runs.length - 1];
  if (last && last.sec === sec) { last.to = i; }
  else { runs.push({ sec, from: i, to: i, agg: spline[i].agg }); }
}
console.log(`[densify] sector runs on the spline chain: ${runs.length}`);

const unmatched = new Set();
function sectorParams(secName, agg) {
  const m = matchSector(secName);
  if (!m) { unmatched.add(secName); return { ...DEFAULT_SECTOR, agg: agg }; }
  return { name: m.name, agg, tf: m.tf, fric: m.fric, kv: m.kv };
}

// ---------------------------------------------------------------------------
// Build new pathnodes + segments
// ---------------------------------------------------------------------------
const CF_SCHEMA = {
  names: ['aiAggression', 'aggression', 'turnForceCoef', 'resetParameters', 'effectRadius', 'sectorName'],
  tags: [],
  types: { aiAggression: 'number', aggression: 'number', turnForceCoef: 'number', resetParameters: 'string', effectRadius: 'number', sectorName: 'string' },
};

const N = spline.length;
const isSplitBoundary = (i) => i === 0 || spline[i].sec !== spline[(i - 1 + spline.length) % spline.length].sec;

const newNodes = [];
for (let i = 0; i < N; i++) {
  const p = spline[i];
  // heading toward next point -> left normal for the pathnode normal field
  const nx = spline[(i + 1) % N], pv = spline[(i - 1 + N) % N];
  const dx = nx.x - pv.x, dy = nx.y - pv.y;
  const len = Math.hypot(dx, dy) || 1;
  const params = sectorParams(p.sec || 'unknown', p.agg != null ? p.agg : 2.0);
  newNodes.push({
    name: `Pathnode ${i}`,
    pos: [Number(p.x.toFixed(3)), Number(p.y.toFixed(3)), Number(p.z.toFixed(3))],
    radius: 16,
    navRadiusScale: 1,
    normal: [Number((dy / len).toFixed(6)), Number((-dx / len).toFixed(6)), 0],
    mode: 'manual',
    recovery: -1,
    reverseRecovery: -1,
    sidePadding: [1, 3],
    visible: true,
    oldId: i,
    useAsSplit: true, // preserved from the original race file (every node was a timing split)
    customFields: {
      names: CF_SCHEMA.names.slice(),
      tags: [],
      types: { ...CF_SCHEMA.types },
      values: {
        aiAggression: params.agg,
        aggression: params.agg,
        turnForceCoef: params.tf,
        resetParameters: 'false',
        effectRadius: 25,
        sectorName: params.name === 'DEFAULT' ? (p.sec || 'unknown') : params.name,
      },
    },
  });
}

const newSegments = [];
for (let i = 0; i < N; i++) {
  const to = (i + 1) % N;
  newSegments.push({
    name: `Segment ${i}->${to}`,
    mode: 'waypoint',
    from: i,
    to,
    oldId: race.pathnodes.length + race.segments.length + i,
    capsules: {},
  });
}

// Split metadata preservation: remember previous useAsSplit nodes in old file
const oldSplits = race.pathnodes.map((n, i) => (n.useAsSplit ? i : -1)).filter(i => i >= 0);
console.log(`[densify] old split nodes: ${oldSplits.length} | new split (sector boundaries): ${newNodes.filter(n => n.useAsSplit).length}`);

// ---------------------------------------------------------------------------
// Rewrite race file (backup first)
// ---------------------------------------------------------------------------
const stamp = new Date().toISOString().replace(/[-:T]/g, '').slice(0, 14);
const backupPath = RACE_JSON + `.bak-densify-${stamp}`;
fs.copyFileSync(RACE_JSON, backupPath);
console.log(`[densify] backup written: ${path.basename(backupPath)}`);

if (race.simplifyAiPath === true) {
  console.log('[densify] NOTE: simplifyAiPath=true detected; setting to false so the dense AI path is not collapsed.');
  race.simplifyAiPath = false;
}

race.pathnodes = newNodes;
race.segments = newSegments;
race.startNode = 0;
race.endNode = N - 1;

fs.writeFileSync(RACE_JSON, JSON.stringify(race, null, 2), 'utf8');
console.log(`[densify] race.race.json rewritten: ${N} pathnodes / ${newSegments.length} segments`);

// ---------------------------------------------------------------------------
// Generated SECTOR_TUNINGS for script.lua (one row per spline sector run)
// ---------------------------------------------------------------------------
const rows = [];
for (const r of runs) {
  const params = sectorParams(r.sec, r.agg != null ? r.agg : 2.0);
  rows.push(
    `  { from = ${String(r.from).padStart(4)}, to = ${String(r.to).padStart(4)}, name = "${params.name === 'DEFAULT' ? r.sec.replace(/"/g, '') : params.name}",` +
    ` agg = ${Number(params.agg).toFixed(2)}, tf = ${params.tf.toFixed(2)}, kv = ${params.kv.toFixed(2)}, fric = ${params.fric.toFixed(2)} },`
  );
}
const tuningsBlock = [
  '-- AUTO-GENERATED by tools/densify_race_pathnodes.js for the 1039-node dense plan.',
  `-- ${rows.length} sector runs from the spline chain; indexes are new node ids.`,
  'local SECTOR_TUNINGS = {',
  ...rows,
  '}',
].join('\n');
fs.writeFileSync(OUT_TUNINGS, tuningsBlock, 'utf8');
console.log(`[densify] generated tuning block: ${path.basename(OUT_TUNINGS)} (${rows.length} rows)`);

if (unmatched.size > 0) {
  console.log('[densify] WARN: spline sectors with NO match in the hand-tuned table (defaults tf: 4.00 fric=1.85 kv=0.42 used):');
  for (const u of unmatched) console.log(`   - "${u}"`);
} else {
  console.log('[densify] all spline sector names matched the hand-tuned table.');
}

// ---------------------------------------------------------------------------
// Curvature re-calibration report on the NEW 20m chain
// (PERE_* constants in script.lua must be updated from these numbers)
// ---------------------------------------------------------------------------
function planarCurv(a, b, c) {
  const v1x = b.x - a.x, v1y = b.y - a.y, v2x = c.x - b.x, v2y = c.y - b.y;
  const cr = Math.abs(v1x * v2y - v1y * v2x);
  const l1 = Math.hypot(v1x, v1y), l2 = Math.hypot(v2x, v2y);
  return cr / (l1 * l2 + 1e-30);
}
const curv = [];
for (let i = 0; i < N; i++) {
  curv.push(planarCurv(spline[i], spline[(i + 1) % N], spline[(i + 2) % N]));
}
const BWD = 120; // same calibrated window
const fwd = [];
for (let i = 0; i < N; i++) {
  let walked = 0, best = curv[i], j = i;
  while (walked < BWD) {
    j = (j + 1) % N;
    walked += Math.hypot(spline[j].x - spline[(j - 1 + N) % N].x, spline[j].y - spline[(j - 1 + N) % N].y);
    if (curv[j] > best) best = curv[j];
  }
  fwd.push(best);
}
const sorted = [...fwd].sort((a, b) => a - b);
const pct = (arr, p) => arr[Math.floor(p * (arr.length - 1))];
console.log('--- forward-max curvature distribution on the dense chain (120m window) ---');
console.log(`  raw last-node k: max=${Math.max(...curv).toFixed(4)} p95=${pct(curv, .95).toFixed(4)} p75=${pct(curv, .75).toFixed(4)} p50=${pct(curv, .5).toFixed(4)} min=${Math.min(...curv).toFixed(4)}`);
console.log(`  fwd(120m) k:     max=${sorted[sorted.length-1].toFixed(4)} p95=${pct(sorted, .95).toFixed(4)} p75=${pct(sorted, .75).toFixed(4)} p50=${pct(sorted, .5).toFixed(4)} p25=${pct(sorted, .25).toFixed(4)} min=${sorted[0].toFixed(4)}`);

const doett = runs.find(r => /d|fttinger|doettinger|straight/i.test(r.sec));
if (doett) {
  let m = 0;
  for (let i = doett.from; i <= doett.to; i++) m = Math.max(m, fwd[i]);
  console.log(`  [${doett.sec}] fwd-max: ${m.toFixed(4)}  (should be well below threshold)`);
}
console.log('[densify] done. Copy the generated tuning block into script.lua and recalibrate PERE_* constants.');
