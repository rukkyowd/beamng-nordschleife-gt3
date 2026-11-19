const fs = require('fs');
const path = require('path');

const trackNodes = JSON.parse(fs.readFileSync('tools/track_nodes_data.json', 'utf8'));
const htmlPath = 'reports/nordschleife_race_map.html';
let html = fs.readFileSync(htmlPath, 'utf8');

// Parse current datasets
const splineMatch = html.match(/const SPLINE_DATA = (\[.*?\]);\n/);
const cornersMatch = html.match(/const CORNERS_DATA = (\[.*?\]);\n/);

if (!splineMatch || !cornersMatch) {
  console.error('Could not match datasets');
  process.exit(1);
}

const spline = JSON.parse(splineMatch[1]);
const corners = JSON.parse(cornersMatch[1]);

// Augment spline with offsetM from nearest track node
for (const pt of spline) {
  let bestDist = Infinity;
  let bestNode = trackNodes[0];
  for (const n of trackNodes) {
    const dx = n.pos[0] - pt.x;
    const dy = n.pos[1] - pt.y;
    const d2 = dx * dx + dy * dy;
    if (d2 < bestDist) {
      bestDist = d2;
      bestNode = n;
    }
  }
  pt.offsetM = bestNode.offsetM;
}

// Augment corners with offsetM, agg, turnForce from nearest track node
for (const c of corners) {
  let bestDist = Infinity;
  let bestNode = trackNodes[0];
  for (const n of trackNodes) {
    const dx = n.pos[0] - c.x;
    const dy = n.pos[1] - c.y;
    const d2 = dx * dx + dy * dy;
    if (d2 < bestDist) {
      bestDist = d2;
      bestNode = n;
    }
  }
  c.offsetM = bestNode.offsetM;
  c.agg = bestNode.agg;
  c.turnForce = bestNode.turnForce;
  delete c.gear;
}

// Replace header text
html = html.replace(
  'Exact decal road geometry: 20.792 km continuous loop, 41 official numbered corner sectors, gear recommendations',
  'Exact decal road geometry: 20.792 km continuous loop, 41 official numbered corner sectors, minimum curvature Out-In-Out racing line geometry'
);

// Replace Button
html = html.replace(
  '<button onclick="setColorMode(\'gear\')" id="btnColorGear" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Recommended Gear</button>',
  '<button onclick="setColorMode(\'offset\')" id="btnColorOffset" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Racing Line Offset</button>'
);

// Replace Cockpit Telemetry
html = html.replace(
  '<span class="text-xs text-[var(--muted-foreground)] font-medium">Gear / Aggro</span>\n                <span id="cockpitGear" class="px-2 py-0.5 rounded-md text-xs font-black bg-blue-500/20 text-blue-400 border border-blue-500/30">GEAR 4</span>',
  '<span class="text-xs text-[var(--muted-foreground)] font-medium">Apex Offset</span>\n                <span id="cockpitOffset" class="px-2 py-0.5 rounded-md text-xs font-black bg-sky-500/20 text-sky-400 border border-sky-500/30">0.0 m</span>'
);

// Replace Inspect Tag
html = html.replace(
  '<span id="inspectGearTag" class="text-xs px-2 py-0.5 rounded-full font-bold bg-amber-500/20 text-amber-400 border border-amber-500/30">Gear 4</span>',
  '<span id="inspectOffsetTag" class="text-xs px-2 py-0.5 rounded-full font-bold bg-sky-500/20 text-sky-400 border border-sky-500/30">Offset: 0.0 m</span>'
);

// Replace sector breakdown paragraph
html = html.replace(
  '<p class="text-xs text-[var(--muted-foreground)]">Complete sector breakdown correlating German corner nomenclature, English technical descriptions, target gears, aggression setpoints, and track altitude.</p>',
  '<p class="text-xs text-[var(--muted-foreground)]">Complete sector breakdown correlating German corner nomenclature, English technical descriptions, racing line apex offset, aggression setpoints, and track altitude.</p>'
);

// Replace Table Header
html = html.replace(
  '<th class="py-2.5 px-3 text-center">Gear</th>',
  '<th class="py-2.5 px-3 text-center">Apex Offset</th>'
);

// Replace datasets in script
const newDatasets = 'const SPLINE_DATA = ' + JSON.stringify(spline) + ';\n' +
  '    const NODES_DATA = ' + JSON.stringify(trackNodes) + ';\n' +
  '    const CORNERS_DATA = ' + JSON.stringify(corners) + ';\n';

html = html.replace(/const SPLINE_DATA = \[.*?\];\n    const NODES_DATA = \[.*?\];\n    const CORNERS_DATA = \[.*?\];\n/, newDatasets);

// Color helper function replacements
const oldColorFuncs = [
  '    function getGearColor(g) {',
  "      if (g === 1) return '#22c55e'; // Green",
  "      if (g === 2) return '#3b82f6'; // Blue",
  "      if (g === 3) return '#eab308'; // Yellow",
  "      if (g === 4) return '#f97316'; // Orange",
  "      if (g === 5) return '#a855f7'; // Purple",
  "      return '#ef4444'; // Red (6th)",
  '    }',
  '',
  '    function getElevColor(z) {',
  '      const norm = Math.max(0, Math.min(1, (z - 117.5) / (401.6 - 117.5)));',
  "      if (norm < 0.33) return '#06b6d4';",
  "      if (norm < 0.66) return '#10b981';",
  "      return '#ec4899';",
  '    }',
  '',
  '    function getPtColor(pt) {',
  "      if (currentColorMode === 'aggression') return getAggColor(pt.agg);",
  "      if (currentColorMode === 'gear') return getGearColor(pt.gear);",
  '      return getElevColor(pt.z);',
  '    }'
].join('\n');

const newColorFuncs = [
  '    function getOffsetColor(off) {',
  "      if (off === undefined || off === null) return '#94a3b8';",
  "      if (Math.abs(off) < 0.35) return '#94a3b8'; // Slate/Centerline",
  "      if (off >= 1.5) return '#38bdf8'; // Sky Blue (Wide Outside Sweep)",
  "      if (off > 0) return '#818cf8'; // Indigo (Mild Outside)",
  "      if (off <= -1.5) return '#f43f5e'; // Rose (Deep Inside Apex Curb)",
  "      return '#fb923c'; // Orange (Mild Inside)",
  '    }',
  '',
  '    function getElevColor(z) {',
  '      const norm = Math.max(0, Math.min(1, (z - 117.5) / (401.6 - 117.5)));',
  "      if (norm < 0.33) return '#06b6d4';",
  "      if (norm < 0.66) return '#10b981';",
  "      return '#ec4899';",
  '    }',
  '',
  '    function getPtColor(pt) {',
  "      if (currentColorMode === 'aggression') return getAggColor(pt.agg);",
  "      if (currentColorMode === 'offset') return getOffsetColor(pt.offsetM);",
  '      return getElevColor(pt.z);',
  '    }'
].join('\n');

html = html.replace(oldColorFuncs, newColorFuncs);

// Corner tooltip and badge fill
html = html.replace(
  'g.onmouseenter = (e) => showTooltip(e, `#${c.id} ${c.name}`, `${c.en} | Gear ${c.gear} | ${(c.s / 1000).toFixed(2)} km`);',
  'g.onmouseenter = (e) => showTooltip(e, `#${c.id} ${c.name}`, `${c.en} | Offset: ${c.offsetM >= 0 ? "+" : ""}${(c.offsetM||0).toFixed(2)}m | ${(c.s / 1000).toFixed(2)} km`);'
);
html = html.replace(
  "circle.setAttribute('fill', getGearColor(c.gear));",
  "circle.setAttribute('fill', getOffsetColor(c.offsetM));"
);

// Legend
const oldLegendGear = [
  "      } else if (currentColorMode === 'gear') {",
  '        c.innerHTML = `',
  '          <span class="font-bold text-[var(--foreground)]">Recommended Gear (from Cornering Map):</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-green-500"></span> 1st Gear</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-blue-500"></span> 2nd Gear</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-yellow-500"></span> 3rd Gear</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-orange-500"></span> 4th Gear</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-purple-500"></span> 5th Gear</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-red-500"></span> 6th Gear (Flat Out)</span>',
  '        `;'
].join('\n');

const newLegendOffset = [
  "      } else if (currentColorMode === 'offset') {",
  '        c.innerHTML = `',
  '          <span class="font-bold text-[var(--foreground)]">Racing Line Lateral Displacement (Out-In-Out):</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-sky-400"></span> Wide Outside (+1.5m to +3.5m)</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-indigo-400"></span> Mild Outside (+0.3m to +1.5m)</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-slate-400"></span> Centerline (0.0m)</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-amber-400"></span> Mild Inside (-0.3m to -1.5m)</span>',
  '          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-rose-500"></span> Inside Apex / Curb (-1.5m to -3.5m)</span>',
  '        `;'
].join('\n');

html = html.replace(oldLegendGear, newLegendOffset);

// Inspect modal code
const oldInspectCode = [
  '      document.getElementById(\'inspectGearTag\').textContent = `Gear ${c.gear}`;',
  '      document.getElementById(\'inspectGearTag\').className = `text-xs px-2 py-0.5 rounded-full font-bold border ${',
  "        c.gear <= 2 ? 'bg-blue-500/20 text-blue-400 border-blue-500/30' :",
  "        c.gear === 3 ? 'bg-yellow-500/20 text-yellow-400 border-yellow-500/30' :",
  "        c.gear === 4 ? 'bg-orange-500/20 text-orange-400 border-orange-500/30' :",
  "        'bg-red-500/20 text-red-400 border-red-500/30'",
  '      }`;'
].join('\n');

const newInspectCode = [
  '      const off = c.offsetM || 0;',
  '      const offLabel = Math.abs(off) < 0.2 ? "Centerline (0.0m)" : (off < 0 ? `${Math.abs(off).toFixed(2)}m (Inside Curb)` : `+${off.toFixed(2)}m (Wide Outside)`);',
  '      document.getElementById(\'inspectOffsetTag\').textContent = `Apex: ${offLabel}`;',
  '      document.getElementById(\'inspectOffsetTag\').className = `text-xs px-2 py-0.5 rounded-full font-bold border ${',
  "        off < -1.5 ? 'bg-rose-500/20 text-rose-400 border-rose-500/30' :",
  "        off < 0 ? 'bg-amber-500/20 text-amber-400 border-amber-500/30' :",
  "        off > 1.5 ? 'bg-sky-500/20 text-sky-400 border-sky-500/30' :",
  "        off > 0 ? 'bg-indigo-500/20 text-indigo-400 border-indigo-500/30' :",
  "        'bg-slate-500/20 text-slate-400 border-slate-500/30'",
  '      }`;'
].join('\n');

html = html.replace(oldInspectCode, newInspectCode);

// setColorMode
const oldSetColorMode = [
  '    function setColorMode(mode) {',
  '      currentColorMode = mode;',
  "      document.getElementById('btnColorAgg').className = mode === 'aggression' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-red-500/20 text-red-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  "      document.getElementById('btnColorGear').className = mode === 'gear' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-yellow-500/20 text-yellow-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  "      document.getElementById('btnColorElev').className = mode === 'elevation' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-emerald-500/20 text-emerald-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  '      renderTrack();',
  '    }'
].join('\n');

const newSetColorMode = [
  '    function setColorMode(mode) {',
  '      currentColorMode = mode;',
  "      document.getElementById('btnColorAgg').className = mode === 'aggression' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-red-500/20 text-red-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  "      document.getElementById('btnColorOffset').className = mode === 'offset' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/20 text-sky-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  "      document.getElementById('btnColorElev').className = mode === 'elevation' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-emerald-500/20 text-emerald-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';",
  '      renderTrack();',
  '    }'
].join('\n');

html = html.replace(oldSetColorMode, newSetColorMode);

// Table row generation
const oldTableRow = [
  '        const gearBadge = `<span class="px-2 py-0.5 rounded-md font-bold text-xs" style="background: ${getGearColor(c.gear)}25; color: ${getGearColor(c.gear)}">Gear ${c.gear}</span>`;',
  '',
  '        tr.innerHTML = `',
  '          <td class="py-2.5 px-3 text-center font-bold text-sky-400 font-mono">#${c.id}</td>',
  '          <td class="py-2.5 px-3 font-semibold text-[var(--foreground)]">${c.name}</td>',
  '          <td class="py-2.5 px-3 text-[var(--muted-foreground)]">${c.en}</td>',
  '          <td class="py-2.5 px-3 text-center">${gearBadge}</td>'
].join('\n');

const newTableRow = [
  '        const off = c.offsetM || 0;',
  '        const offBadge = Math.abs(off) < 0.2',
  '          ? `<span class="px-2 py-0.5 rounded-md font-mono text-xs bg-slate-500/20 text-slate-400">0.0 m</span>`',
  '          : off < 0',
  '          ? `<span class="px-2 py-0.5 rounded-md font-mono text-xs bg-rose-500/20 text-rose-400">${off.toFixed(2)} m (In)</span>`',
  '          : `<span class="px-2 py-0.5 rounded-md font-mono text-xs bg-sky-500/20 text-sky-400">+${off.toFixed(2)} m (Out)</span>`;',
  '',
  '        tr.innerHTML = `',
  '          <td class="py-2.5 px-3 text-center font-bold text-sky-400 font-mono">#${c.id}</td>',
  '          <td class="py-2.5 px-3 font-semibold text-[var(--foreground)]">${c.name}</td>',
  '          <td class="py-2.5 px-3 text-[var(--muted-foreground)]">${c.en}</td>',
  '          <td class="py-2.5 px-3 text-center">${offBadge}</td>'
].join('\n');

html = html.replace(oldTableRow, newTableRow);

// Simulation cockpit
const oldSimCockpit = [
  '      const curGear = p1.gear;',
  '',
  '      let simSpeed = 110 + (interpAgg - 1.60) * (295 - 110) / (2.0 - 1.60);',
  '      if (interpAgg >= 1.95) simSpeed += (Math.sin(p * 50) * 8);',
  '',
  '      const latG = (interpAgg >= 1.85) ? 0.4 + Math.abs(Math.sin(p * 20)) * 0.4 : 1.5 + Math.abs(Math.sin(p * 35)) * 0.5;',
  '',
  '      document.getElementById(\'cockpitSpeed\').textContent = Math.round(simSpeed);',
  '      document.getElementById(\'speedBar\').style.width = `${Math.min(100, (simSpeed / 300) * 100)}%`;',
  '      document.getElementById(\'cockpitGear\').textContent = `GEAR ${curGear}`;',
  '      document.getElementById(\'cockpitGear\').style.background = `${getGearColor(curGear)}25`;',
  '      document.getElementById(\'cockpitGear\').style.color = getGearColor(curGear);'
].join('\n');

const newSimCockpit = [
  '      const curOff = p1.offsetM !== undefined ? (p1.offsetM + ((p2.offsetM || p1.offsetM) - p1.offsetM) * segT) : 0;',
  '',
  '      let simSpeed = 110 + (interpAgg - 1.60) * (295 - 110) / (2.0 - 1.60);',
  '      if (interpAgg >= 1.95) simSpeed += (Math.sin(p * 50) * 8);',
  '',
  '      const latG = (interpAgg >= 1.85) ? 0.4 + Math.abs(Math.sin(p * 20)) * 0.4 : 1.5 + Math.abs(Math.sin(p * 35)) * 0.5;',
  '',
  '      document.getElementById(\'cockpitSpeed\').textContent = Math.round(simSpeed);',
  '      document.getElementById(\'speedBar\').style.width = `${Math.min(100, (simSpeed / 300) * 100)}%`;',
  '      const offLabel = Math.abs(curOff) < 0.2 ? "0.0 m" : (curOff < 0 ? `${curOff.toFixed(1)}m In` : `+${curOff.toFixed(1)}m Out`);',
  '      document.getElementById(\'cockpitOffset\').textContent = offLabel;',
  '      document.getElementById(\'cockpitOffset\').style.background = `${getOffsetColor(curOff)}25`;',
  '      document.getElementById(\'cockpitOffset\').style.color = getOffsetColor(curOff);'
].join('\n');

html = html.replace(oldSimCockpit, newSimCockpit);

// Write updated HTML
fs.writeFileSync(htmlPath, html, 'utf8');
console.log('Successfully updated reports/nordschleife_race_map.html');

// Copy to artifact directory
const artifactPath = 'C:/Users/Paul/.gemini/antigravity/brain/53124ecb-027d-428e-8fee-db61ca9d5119/nordschleife_race_map.html';
fs.writeFileSync(artifactPath, html, 'utf8');
console.log('Successfully copied to artifact path:', artifactPath);
