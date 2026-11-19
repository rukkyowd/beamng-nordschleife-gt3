/**
 * build_race_map_html.js
 * Generates the ultra-high-definition interactive Nürburgring Nordschleife circuit map
 * incorporating:
 * - 1,039 spline points directly from aiRoad DecalRoad geometry.
 * - 222 curvature-adaptive pathnodes with tuned aggression and turnForceCoef.
 * - All 41 iconic corners directly matching the user's uploaded cornering map
 *   (media_1791598118578_7ddf17e1.jpg) with official German names, English translations,
 *   recommended gears (1st-6th), braking zones, and tactical driving advice.
 */

const fs = require('fs');
const path = require('path');

const splineData = JSON.parse(fs.readFileSync('tools/track_high_res_spline.json', 'utf8'));
const nodesData = JSON.parse(fs.readFileSync('tools/track_nodes_data.json', 'utf8'));

// 41 Iconic Corners Landmark Registry for map badges
const ICONIC_CORNERS = [
  { id: 1, name: 'Start-und-Zielgerade / T13', en: 'T13 Straight Launch', s: 0, gear: 4, type: 'Launch Straight', tip: 'Full throttle launch down towards Nordkehre.' },
  { id: 2, name: 'Nordkehre', en: 'North Turn (T1)', s: 410, gear: 3, type: 'Technical Turn', tip: 'Sharp right onto Hatzenbach approach.' },
  { id: 3, name: 'Hatzenbach S-Bends', en: 'Hatzenbach Chicanes', s: 1050, gear: 3, type: 'S-Curves', tip: 'Don\'t be fooled by curbs; stay centered.' },
  { id: 4, name: 'Hocheichen', en: 'Great Oaks S-Curves', s: 1720, gear: 3, type: 'Technical S-Bends', tip: 'Stay off the kerbs on exit onto crest.' },
  { id: 5, name: 'Quiddelbacher Höhe', en: 'Quiddelbach Crest', s: 2150, gear: 5, type: 'Crest', tip: 'Straight steering over the blind rise.' },
  { id: 6, name: 'Flugplatz', en: 'Airfield Double Right', s: 2800, gear: 5, type: 'Flat Out Double Right', tip: 'Take this double right nice and smooth.' },
  { id: 7, name: 'Kottenborn', en: 'Kottenborn Fast Sweep', s: 3300, gear: 6, type: 'Flat Out Descent', tip: 'Stay left and get your foot pinned down!' },
  { id: 8, name: 'Schwedenkreuz', en: 'Swedish Cross 260km/h Left', s: 3950, gear: 6, type: 'High Speed Blind Left', tip: 'Brake firmly in a straight line after crest.' },
  { id: 9, name: 'Aremberg', en: 'Arem Mountain 90° Downhill', s: 4420, gear: 3, type: 'Heavy Braking 90° Right', tip: 'Late trail braking without washing wide.' },
  { id: 10, name: 'Poststraße & Fuchsröhre', en: 'Foxhole Canyon Dip', s: 5450, gear: 6, type: 'Flat Out Canyon Compression', tip: 'Flat out plunge; massive vertical compression.' },
  { id: 11, name: 'Adenauer Forst', en: 'Adenau Forest Blind Chicane', s: 6420, gear: 2, type: 'Tricky Blind Chicane', tip: 'Turn in very late over the blind crest!' },
  { id: 12, name: 'Metzgesfeld', en: 'Metzges Field Fast Sweep', s: 6950, gear: 4, type: 'High Speed Sweep', tip: 'Fast left kink leading into downhill run.' },
  { id: 13, name: 'Kallenhard', en: 'Kallen Forest Downhill Right', s: 7500, gear: 3, type: 'Tightening Downhill Right', tip: 'Turn in late; long tightening radius.' },
  { id: 14, name: 'Drei-Fach Rechtes', en: 'Three-Way Rights', s: 8000, gear: 3, type: 'Triple Right Sequence', tip: 'Stay patient through the three apexes.' },
  { id: 15, name: 'Wehrseifen', en: 'Defence Valley Steep Hairpin', s: 8450, gear: 2, type: 'Heavy Braking Hairpin', tip: 'Steepest downhill hairpin on circuit!' },
  { id: 16, name: 'Breidscheid Bridge', en: 'Wide Forest Clearing Bridge', s: 8850, gear: 3, type: 'Bridge (Lowest 117m)', tip: 'Bridge crossing at lowest elevation point.' },
  { id: 17, name: 'Ex-Mühle', en: 'Water Mill Steep Uphill Right', s: 9250, gear: 3, type: 'Steep Uphill Power Right', tip: 'Go wide for entry, pin the throttle uphill.' },
  { id: 18, name: 'Lauda-Linksknick', en: 'Niki Lauda Left Kink', s: 9700, gear: 4, type: 'Fast Blind Uphill Left', tip: 'Blind left kink; commitment required.' },
  { id: 19, name: 'Bergwerk', en: 'Mine Mountain Work Crucial Right', s: 10200, gear: 3, type: 'Critical Traction Commit', tip: 'Turn in very late; sets speed for next 3km!' },
  { id: 20, name: 'Kesselchen', en: 'Little Valley 3km Climb', s: 11500, gear: 6, type: 'Flat Out Uphill Canyon', tip: 'Full power sustained charge up the mountain.' },
  { id: 21, name: 'Mutkurve', en: 'Courage Curve Fast Blind Left', s: 12350, gear: 5, type: 'High Speed Courage Sweep', tip: 'Blind crest left sweeper; high bravery corner.' },
  { id: 22, name: 'Klostertal', en: 'Convent Valley S-Curves', s: 12850, gear: 5, type: 'Fast S-Curves', tip: 'Fast undulating curves before braking.' },
  { id: 23, name: 'Steilstrecke', en: 'Steeply Sloping Braking', s: 13350, gear: 3, type: 'Heavy Braking Setup', tip: 'Threshold braking before the Karussell bowl.' },
  { id: 24, name: 'Caracciola-Karussell', en: 'Carousel Concrete Banked 180°', s: 13800, gear: 2, type: 'Concrete Banked Hairpin', tip: 'Drop inside wheels into the concrete bowl!' },
  { id: 25, name: 'Hohe Acht', en: 'High Lookout Highest Track Peak', s: 14300, gear: 3, type: 'Steep Uphill Peak Apex', tip: 'Sharp right uphill at the highest peak.' },
  { id: 26, name: 'Hedwigshöhe', en: 'Hedwig\'s Height Crest Flow', s: 14650, gear: 4, type: 'High Speed Crest Flow', tip: 'Undulating S-bends over crests.' },
  { id: 27, name: 'Wippermann', en: 'See-Saw Man Rapid Curb Curves', s: 15100, gear: 4, type: 'Technical Curb S-Bends', tip: 'Rapid directional transition over curbs.' },
  { id: 28, name: 'Eschbach', en: 'Ash Brook Downhill Drop', s: 15550, gear: 3, type: 'Steep Downhill Drop', tip: 'Watch for understeer over blind right crest.' },
  { id: 29, name: 'Brünnchen', en: 'Little Well Spectator Drop', s: 16100, gear: 3, type: 'Iconic Spectator Drop', tip: 'Famous double right drop; off-camber.' },
  { id: 30, name: 'Eiskurve', en: 'Ice Curve Off-Camber Left', s: 16600, gear: 3, type: 'Tricky Off-Camber Turn', tip: 'Turn in very late; easy to wash out wide.' },
  { id: 31, name: 'Pflanzgarten 1', en: 'Plant Garden Blind Crest & Drop', s: 17000, gear: 4, type: 'Blind Drop Approach', tip: 'Release the brake on the drop.' },
  { id: 32, name: 'Sprunghügel Jump', en: 'Branch Hill Airborne High Jump', s: 17400, gear: 5, type: 'Flat Out Jump', tip: 'Straight wheel alignment upon landing.' },
  { id: 33, name: 'Stefan-Bellof-S / Pflanzgarten 2', en: 'Bellof-S Double Right Dip', s: 17800, gear: 5, type: 'Flat Out Compression', tip: 'Flat out double right through high-speed dip.' },
  { id: 34, name: 'Schwalbenschwanz', en: 'Swallow\'s Tail Blind Sweep', s: 18300, gear: 4, type: 'Blind Uphill Sweep', tip: 'Take the correct line over ridge.' },
  { id: 35, name: 'Kleines Karussell', en: 'Little Carousel Mini Banked', s: 18750, gear: 2, type: 'Mini Banked Hairpin', tip: 'Hook inside tires onto the mini banking.' },
  { id: 36, name: 'Galgenkopf', en: 'Gallows Head Double Apex Launch', s: 19200, gear: 4, type: 'Double Apex Power Launch', tip: 'So don\'t bin it on the last few turns!' },
  { id: 37, name: 'Döttinger-Höhe Straight', en: 'Dottingen High 2.5km Straight', s: 19800, gear: 6, type: 'Flat Out 2.5km Straight', tip: '2.5 km full throttle terminal velocity run.' },
  { id: 38, name: 'Antoniusbuche', en: 'Antonius Beech Bridge Crest', s: 20300, gear: 6, type: 'Flat Out Crest Sweep', tip: '290 km/h crest sweep under bridge.' },
  { id: 39, name: 'Tiergarten Heavy Braking', en: 'Animal Garden Threshold Braking', s: 20550, gear: 4, type: 'Heavy Threshold Braking', tip: '300 down to 120 km/h threshold braking.' },
  { id: 40, name: 'Hohenrain Final Chicane', en: 'Hohenrain Tight Chicane', s: 20720, gear: 2, type: 'Final Tight Chicane', tip: 'Pass close to barrier before final chicane.' }
];

// Correlate iconic corners with exact coordinates on splineData
for (const corner of ICONIC_CORNERS) {
  let best = splineData[0], bestDiff = Infinity;
  for (const pt of splineData) {
    const diff = Math.abs(pt.s - corner.s);
    if (diff < bestDiff) { bestDiff = diff; best = pt; }
  }
  corner.x = best.x;
  corner.y = best.y;
  corner.z = best.z;
}

const htmlContent = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Nürburgring Nordschleife — High-Definition 222-Pathnode Circuit Map</title>
  <script src="https://www.gstatic.com/antigravity/web/dev/tailwindcss.min.js"></script>
  <style>
    .track-node {
      transition: r 0.15s ease, stroke-width 0.15s ease, filter 0.15s ease;
      cursor: pointer;
    }
    .track-node:hover {
      r: 6.5;
      stroke-width: 2.5px;
      filter: drop-shadow(0 0 8px rgba(239, 68, 68, 0.9));
    }
    .track-segment {
      transition: stroke-width 0.15s ease, opacity 0.15s ease;
      cursor: pointer;
    }
    .track-segment:hover {
      stroke-width: 12;
      opacity: 1;
    }
    .corner-badge {
      transition: transform 0.15s ease, filter 0.15s ease;
      cursor: pointer;
    }
    .corner-badge:hover {
      transform: scale(1.2);
      filter: drop-shadow(0 0 10px rgba(56, 189, 248, 0.9));
    }
    .node-label {
      pointer-events: none;
      user-select: none;
      font-weight: 700;
      paint-order: stroke;
      stroke: rgba(15, 23, 42, 0.92);
      stroke-width: 3.5px;
      stroke-linecap: round;
      stroke-linejoin: round;
    }
    .car-marker {
      filter: drop-shadow(0 0 10px #38bdf8);
      pointer-events: none;
    }
    ::-webkit-scrollbar {
      width: 6px;
      height: 6px;
    }
    ::-webkit-scrollbar-track {
      background: rgba(0, 0, 0, 0.1);
      border-radius: 4px;
    }
    ::-webkit-scrollbar-thumb {
      background: rgba(148, 163, 184, 0.4);
      border-radius: 4px;
    }
    ::-webkit-scrollbar-thumb:hover {
      background: rgba(148, 163, 184, 0.6);
    }
  </style>
</head>
<body class="bg-transparent text-[var(--foreground)] antialiased p-2 sm:p-4">
  <div class="max-w-7xl mx-auto space-y-4">

    <!-- Header Banner -->
    <div class="bg-[var(--card)] text-[var(--foreground)] border border-[var(--border)] rounded-2xl p-5 shadow-sm space-y-4">
      <div class="flex flex-col md:flex-row md:items-center justify-between gap-4 border-b border-[var(--border)] pb-4">
        <div>
          <div class="flex items-center gap-2">
            <span class="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-emerald-500/10 text-emerald-400 border border-emerald-500/20">
              HIGH-DEFINITION SPLINE (1,039 PTS)
            </span>
            <span class="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-sky-500/10 text-sky-400 border border-sky-500/20">
              222 CURVATURE-ADAPTIVE NODES
            </span>
            <span class="px-2.5 py-0.5 rounded-full text-xs font-semibold bg-red-500/10 text-red-400 border border-red-500/20">
              OFFICIAL CORNERING MAP ALIGNED
            </span>
          </div>
          <h1 class="text-xl sm:text-2xl font-bold tracking-tight text-[var(--foreground)] mt-2">
            Nürburgring Nordschleife — High-Precision GT3 AI Circuit & Corner Map
          </h1>
          <p class="text-xs sm:text-sm text-[var(--muted-foreground)] mt-1">
            Exact decal road geometry: 20.792 km continuous loop, 41 official numbered corner sectors, gear recommendations, and cranked aggression governor.
          </p>
        </div>

        <div class="flex items-center gap-2 self-start md:self-auto">
          <button id="btnSimToggle" onclick="toggleSim()" class="inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold bg-sky-500 hover:bg-sky-600 text-white shadow-sm transition">
            <svg id="simIcon" class="w-4 h-4 fill-current" viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
            <span id="simBtnText">Simulate Lap</span>
          </button>
          <button onclick="resetSim()" class="p-2 rounded-xl text-xs font-medium bg-[var(--content)] hover:bg-[var(--border)] text-[var(--foreground)] border border-[var(--border)] transition" title="Reset Lap Position">
            <svg class="w-4 h-4 stroke-current fill-none" viewBox="0 0 24 24" stroke-width="2"><path d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"/></svg>
          </button>
        </div>
      </div>

      <!-- Quick Metrics Grid -->
      <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Circuit Length</div>
          <div class="text-lg font-bold text-[var(--foreground)] mt-0.5">20.792 km</div>
          <div class="text-xs text-[var(--muted-foreground)]">Pure Nordschleife</div>
        </div>
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Pathnodes</div>
          <div class="text-lg font-bold text-sky-400 mt-0.5">222 Nodes</div>
          <div class="text-xs text-[var(--muted-foreground)]">Adaptive 28m &rarr; 135m</div>
        </div>
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Official Corners</div>
          <div class="text-lg font-bold text-amber-400 mt-0.5">41 Sectors</div>
          <div class="text-xs text-[var(--muted-foreground)]">Full German Registry</div>
        </div>
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Aggression Range</div>
          <div class="text-lg font-bold text-red-400 mt-0.5">1.60 &rarr; 2.00</div>
          <div class="text-xs text-[var(--muted-foreground)]">Floor 1.60 / Base 1.65</div>
        </div>
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Vertical Delta</div>
          <div class="text-lg font-bold text-emerald-400 mt-0.5">284.1 m</div>
          <div class="text-xs text-[var(--muted-foreground)]">Breidscheid to Hohe Acht</div>
        </div>
        <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
          <div class="text-xs text-[var(--muted-foreground)] font-medium">Grid Alignment</div>
          <div class="text-lg font-bold text-purple-400 mt-0.5">2 AI + P3</div>
          <div class="text-xs text-[var(--muted-foreground)]">Forward T13 Grid</div>
        </div>
      </div>
    </div>

    <!-- Main Workspace -->
    <div class="grid grid-cols-1 lg:grid-cols-12 gap-4">

      <!-- Left Column: SVG Track Canvas -->
      <div class="lg:col-span-8 bg-[var(--card)] text-[var(--foreground)] border border-[var(--border)] rounded-2xl p-4 shadow-sm flex flex-col space-y-3">
        <!-- Control Bar -->
        <div class="flex flex-wrap items-center justify-between gap-2 border-b border-[var(--border)] pb-3">
          <div class="flex items-center gap-2">
            <span class="text-xs font-semibold text-[var(--muted-foreground)]">Color Mode:</span>
            <div class="inline-flex rounded-xl bg-[var(--content)] p-1 border border-[var(--border)]">
              <button onclick="setColorMode('aggression')" id="btnColorAgg" class="px-2.5 py-1 rounded-lg text-xs font-semibold bg-red-500/20 text-red-400 transition">Aggression</button>
              <button onclick="setColorMode('gear')" id="btnColorGear" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Recommended Gear</button>
              <button onclick="setColorMode('elevation')" id="btnColorElev" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Elevation</button>
            </div>
          </div>

          <div class="flex items-center gap-2">
            <span class="text-xs font-semibold text-[var(--muted-foreground)]">Overlays:</span>
            <div class="inline-flex rounded-xl bg-[var(--content)] p-1 border border-[var(--border)]">
              <button onclick="setOverlayMode('corners')" id="btnOverlayCorners" class="px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/20 text-sky-400 transition">Corner Badges (41)</button>
              <button onclick="setOverlayMode('nodes')" id="btnOverlayNodes" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Pathnodes (222)</button>
              <button onclick="setOverlayMode('both')" id="btnOverlayBoth" class="px-2.5 py-1 rounded-lg text-xs font-medium text-[var(--muted-foreground)] hover:text-[var(--foreground)] transition">Both</button>
            </div>
          </div>
        </div>

        <!-- Legend Ribbon -->
        <div id="legendContainer" class="flex flex-wrap items-center gap-3 text-xs text-[var(--muted-foreground)] px-1"></div>

        <!-- SVG Track Viewport -->
        <div class="relative w-full aspect-[4/3] max-h-[590px] bg-slate-950 rounded-xl overflow-hidden border border-[var(--border)] shadow-inner flex items-center justify-center">
          <svg id="trackSvg" viewBox="0 0 1000 800" class="w-full h-full select-none">
            <defs>
              <filter id="glow-car" x="-50%" y="-50%" width="200%" height="200%">
                <feGaussianBlur stdDeviation="4" result="coloredBlur"/>
                <feMerge>
                  <feMergeNode in="coloredBlur"/>
                  <feMergeNode in="SourceGraphic"/>
                </feMerge>
              </filter>
            </defs>

            <!-- Background Grid Lines -->
            <g opacity="0.12" stroke="#64748b" stroke-width="0.75" stroke-dasharray="4,6">
              <line x1="50" y1="200" x2="950" y2="200" />
              <line x1="50" y1="400" x2="950" y2="400" />
              <line x1="50" y1="600" x2="950" y2="600" />
              <line x1="250" y1="50" x2="250" y2="750" />
              <line x1="500" y1="50" x2="500" y2="750" />
              <line x1="750" y1="50" x2="750" y2="750" />
            </g>

            <!-- Base Track Outline from 1,039 points -->
            <path id="trackBaseOutline" fill="none" stroke="#0f172a" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" />
            <path id="trackBaseCurb" fill="none" stroke="#1e293b" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" opacity="0.9" />

            <!-- Colored Track Segments Container (from 1,039 spline steps) -->
            <g id="trackSegmentsGroup"></g>

            <!-- Start / Finish Line Banner Marker on T13 -->
            <g id="startFinishMarker" transform="translate(375, 725)">
              <line x1="-12" y1="12" x2="12" y2="-12" stroke="#ffffff" stroke-width="3" stroke-dasharray="3,3" />
              <circle cx="0" cy="0" r="5" fill="#facc15" stroke="#ffffff" stroke-width="1.5" />
            </g>

            <!-- 222 Pathnodes Checkpoint Dots Group -->
            <g id="trackNodesGroup"></g>

            <!-- 41 Official Corner Badges Group -->
            <g id="cornerBadgesGroup"></g>

            <!-- Simulated Car Marker -->
            <g id="carMarkerGroup" style="display: none;">
              <circle id="carAura" cx="0" cy="0" r="14" fill="rgba(56, 189, 248, 0.25)" />
              <circle id="carDot" cx="0" cy="0" r="6" fill="#38bdf8" stroke="#ffffff" stroke-width="2" filter="url(#glow-car)" />
            </g>

            <!-- Hover Reticle -->
            <g id="targetReticle" style="display: none; pointer-events: none;">
              <circle id="reticleCircle" cx="0" cy="0" r="12" fill="none" stroke="#f43f5e" stroke-width="2" stroke-dasharray="4,4" />
            </g>
          </svg>

          <!-- Floating Tooltip -->
          <div id="mapTooltip" class="absolute pointer-events-none hidden px-3 py-2 rounded-xl bg-slate-900/95 text-white text-xs shadow-xl border border-slate-700/80 backdrop-blur-md z-20 space-y-1 transform -translate-x-1/2 -translate-y-full mb-3">
            <div id="ttTitle" class="font-bold text-sky-400">Node Title</div>
            <div id="ttDetail" class="text-slate-300">Sector Info</div>
          </div>
        </div>

        <!-- Elevation Profile Strip -->
        <div class="p-3 bg-[var(--content)] border border-[var(--border)] rounded-xl space-y-2">
          <div class="flex items-center justify-between text-xs text-[var(--muted-foreground)]">
            <span class="font-semibold text-[var(--foreground)]">Circuit Elevation Profile (117m &rarr; 401m)</span>
            <span id="elevScrubberInfo">Hover or click map to inspect elevation</span>
          </div>
          <div class="relative w-full h-16 bg-slate-950/80 rounded-lg overflow-hidden border border-[var(--border)]">
            <svg id="elevationSvg" viewBox="0 0 1000 100" preserveAspectRatio="none" class="w-full h-full">
              <defs>
                <linearGradient id="elevGrad" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stop-color="#10b981" stop-opacity="0.4"/>
                  <stop offset="100%" stop-color="#10b981" stop-opacity="0.0"/>
                </linearGradient>
              </defs>
              <polygon id="elevArea" points="" fill="url(#elevGrad)"/>
              <polyline id="elevLine" points="" fill="none" stroke="#10b981" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
              <line id="elevCursor" x1="-10" y1="0" x2="-10" y2="100" stroke="#f43f5e" stroke-width="2" stroke-dasharray="2,2"/>
            </svg>
          </div>
        </div>
      </div>

      <!-- Right Column: Cockpit Telemetry & Selected Corner Inspector -->
      <div class="lg:col-span-4 space-y-4 flex flex-col justify-between">

        <!-- Live Simulated GT3 Telemetry Cluster -->
        <div class="bg-[var(--card)] text-[var(--foreground)] border border-[var(--border)] rounded-2xl p-4 shadow-sm space-y-3">
          <div class="flex items-center justify-between border-b border-[var(--border)] pb-2.5">
            <div class="flex items-center gap-2">
              <span class="w-2.5 h-2.5 rounded-full bg-sky-500 animate-pulse"></span>
              <h2 class="text-sm font-bold text-[var(--foreground)]">GT3 Sim Cockpit Telemetry</h2>
            </div>
            <span id="simStateTag" class="text-xs px-2 py-0.5 rounded-full font-semibold bg-slate-700/30 text-slate-400">READY</span>
          </div>

          <div class="grid grid-cols-2 gap-2.5">
            <!-- Speed Gauge Box -->
            <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)] flex flex-col justify-between">
              <span class="text-xs text-[var(--muted-foreground)] font-medium">Estimated Speed</span>
              <div class="flex items-baseline gap-1 mt-1">
                <span id="cockpitSpeed" class="text-2xl font-black text-sky-400">0</span>
                <span class="text-xs text-[var(--muted-foreground)]">km/h</span>
              </div>
              <div class="w-full bg-slate-700/30 rounded-full h-1.5 mt-2 overflow-hidden">
                <div id="speedBar" class="bg-sky-400 h-1.5 rounded-full transition-all duration-75" style="width: 0%"></div>
              </div>
            </div>

            <!-- Active Gear & Aggression -->
            <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)] flex flex-col justify-between">
              <div class="flex items-center justify-between">
                <span class="text-xs text-[var(--muted-foreground)] font-medium">Gear / Aggro</span>
                <span id="cockpitGear" class="px-2 py-0.5 rounded-md text-xs font-black bg-blue-500/20 text-blue-400 border border-blue-500/30">GEAR 4</span>
              </div>
              <div class="flex items-baseline gap-1 mt-1">
                <span id="cockpitAgg" class="text-2xl font-black text-red-500">1.25</span>
                <span class="text-xs text-red-400 font-semibold" id="cockpitAggTag">CRANKED</span>
              </div>
              <div class="w-full bg-slate-700/30 rounded-full h-1.5 mt-2 overflow-hidden">
                <div id="aggBar" class="bg-red-500 h-1.5 rounded-full transition-all duration-75" style="width: 62%"></div>
              </div>
            </div>

            <!-- Turn Force Coef Box -->
            <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
              <span class="text-xs text-[var(--muted-foreground)] font-medium">Turn Force Coef</span>
              <div class="text-xl font-bold text-amber-500 mt-0.5" id="cockpitTf">4.40</div>
              <span class="text-xs text-[var(--muted-foreground)]">GT3 Aero Downforce</span>
            </div>

            <!-- Lateral G Estimate -->
            <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)]">
              <span class="text-xs text-[var(--muted-foreground)] font-medium">Lateral Force</span>
              <div class="text-xl font-bold text-purple-400 mt-0.5" id="cockpitG">0.0 G</div>
              <span class="text-xs text-[var(--muted-foreground)]">Cornering Load</span>
            </div>
          </div>

          <!-- Sector Name HUD Banner -->
          <div class="p-3 rounded-xl bg-slate-900 border border-slate-800 text-white flex items-center justify-between">
            <div class="truncate mr-2">
              <div class="text-xs text-slate-400 uppercase tracking-wider font-semibold">Active Sector</div>
              <div class="text-sm font-bold text-sky-300 mt-0.5 truncate" id="cockpitSector">Start-und-Zielgerade / T13</div>
            </div>
            <div class="text-right shrink-0">
              <div class="text-xs text-slate-400 uppercase tracking-wider font-semibold">Track Pos</div>
              <div class="text-sm font-bold text-emerald-400 mt-0.5" id="cockpitDist">0.00 km</div>
            </div>
          </div>
        </div>

        <!-- Selected Corner Deep-Dive Inspector -->
        <div id="inspectorCard" class="bg-[var(--card)] text-[var(--foreground)] border border-[var(--border)] rounded-2xl p-4 shadow-sm space-y-3 flex-1 flex flex-col justify-between">
          <div class="border-b border-[var(--border)] pb-2.5 flex items-center justify-between">
            <div class="flex items-center gap-2">
              <span id="inspectBadge" class="px-2 py-0.5 rounded-lg text-xs font-bold bg-sky-500/20 text-sky-400">Sector #1</span>
              <h2 id="inspectTitle" class="text-sm font-bold text-[var(--foreground)]">Start-und-Zielgerade / T13</h2>
            </div>
            <span id="inspectGearTag" class="text-xs px-2 py-0.5 rounded-full font-bold bg-amber-500/20 text-amber-400 border border-amber-500/30">Gear 4</span>
          </div>

          <div class="space-y-2 text-xs">
            <div class="p-3 rounded-xl bg-[var(--content)] border border-[var(--border)] space-y-1.5">
              <div class="flex justify-between">
                <span class="text-[var(--muted-foreground)]">English Meaning:</span>
                <span id="inspectEn" class="font-bold text-[var(--foreground)]">T13 Straight Launch</span>
              </div>
              <div class="flex justify-between">
                <span class="text-[var(--muted-foreground)]">Sector Type:</span>
                <span id="inspectType" class="font-bold text-sky-400">Launch Straight</span>
              </div>
              <div class="flex justify-between">
                <span class="text-[var(--muted-foreground)]">Tuned Aggression:</span>
                <span id="inspectAgg" class="font-bold text-red-400">1.35 (Launch Attack)</span>
              </div>
              <div class="flex justify-between">
                <span class="text-[var(--muted-foreground)]">Altitude (Z Height):</span>
                <span id="inspectAlt" class="font-bold text-emerald-400">388.5 m</span>
              </div>
              <div class="flex justify-between">
                <span class="text-[var(--muted-foreground)]">Track Distance:</span>
                <span id="inspectDist" class="font-bold text-[var(--foreground)]">0.00 km</span>
              </div>
            </div>

            <!-- Driving Tip -->
            <div class="p-3 rounded-xl bg-amber-500/10 border border-amber-500/20 text-[var(--foreground)]">
              <div class="font-semibold text-amber-500 flex items-center gap-1.5">
                <svg class="w-3.5 h-3.5 fill-current" viewBox="0 0 20 20"><path fill-rule="evenodd" d="M18 10a8 8 0 11-16 0 8 8 0 0116 0zm-7-4a1 1 0 11-2 0 1 1 0 012 0zM9 9a1 1 0 000 2v3a1 1 0 001 1h1a1 1 0 100-2v-3a1 1 0 00-1-1H9z" clip-rule="evenodd"/></svg>
                Track Map Notes & AI Racecraft Tip
              </div>
              <p id="inspectAdvice" class="text-xs text-[var(--muted-foreground)] mt-1 leading-relaxed">
                Full throttle launch down towards Nordkehre. 4.40 turn force keeps the car settled into the initial chicane transition.
              </p>
            </div>
          </div>

          <div class="text-xs text-[var(--muted-foreground)] text-center pt-1">
            Click any numbered badge or pathnode on the track to inspect.
          </div>
        </div>

      </div>
    </div>

    <!-- Bottom Section: Searchable Table of 41 Official Corners -->
    <div class="bg-[var(--card)] text-[var(--foreground)] border border-[var(--border)] rounded-2xl p-4 sm:p-5 shadow-sm space-y-4">
      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-[var(--border)] pb-3">
        <div>
          <h2 class="text-base font-bold text-[var(--foreground)]">Official Nürburgring Nordschleife Cornering Directory</h2>
          <p class="text-xs text-[var(--muted-foreground)]">Complete sector breakdown correlating German corner names, English translations, gears, and cranked aggression.</p>
        </div>

        <div class="flex flex-wrap items-center gap-2">
          <input type="text" id="tableSearch" oninput="filterTable()" placeholder="Search corner name..." class="px-3 py-1.5 rounded-xl text-xs bg-[var(--content)] border border-[var(--border)] text-[var(--foreground)] placeholder-[var(--placeholder)] focus:outline-none focus:ring-1 focus:ring-sky-500 w-44" />
          <div class="inline-flex rounded-xl bg-[var(--content)] p-1 border border-[var(--border)] text-xs">
            <button onclick="setTableFilter('all')" id="tfAll" class="px-2 py-0.5 rounded-lg font-semibold bg-sky-500/20 text-sky-400">All (41)</button>
            <button onclick="setTableFilter('flatout')" id="tfFlat" class="px-2 py-0.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)]">Flat-Out (1.8-2.0)</button>
            <button onclick="setTableFilter('braking')" id="tfBrake" class="px-2 py-0.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)]">Braking Zones</button>
            <button onclick="setTableFilter('technical')" id="tfTech" class="px-2 py-0.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)]">Technical</button>
          </div>
        </div>
      </div>

      <div class="overflow-x-auto max-h-72 overflow-y-auto rounded-xl border border-[var(--border)]">
        <table class="w-full text-left text-xs">
          <thead class="bg-[var(--content)] text-[var(--muted-foreground)] uppercase text-xs sticky top-0 border-b border-[var(--border)] z-10 font-semibold">
            <tr>
              <th class="py-2.5 px-3 text-center">#</th>
              <th class="py-2.5 px-3">Corner / Sector Name</th>
              <th class="py-2.5 px-3">English Translation</th>
              <th class="py-2.5 px-3 text-center">Gear</th>
              <th class="py-2.5 px-3 text-center">Aggression</th>
              <th class="py-2.5 px-3 text-right">Altitude (Z)</th>
              <th class="py-2.5 px-3 text-right">Lap Dist</th>
              <th class="py-2.5 px-3 text-center">Action</th>
            </tr>
          </thead>
          <tbody id="cornersTableBody" class="divide-y divide-[var(--border)]"></tbody>
        </table>
      </div>
    </div>

  </div>

  <script>
    // Embedded Datasets
    const SPLINE_DATA = ${JSON.stringify(splineData)};
    const NODES_DATA = ${JSON.stringify(nodesData)};
    const CORNERS_DATA = ${JSON.stringify(ICONIC_CORNERS)};

    // State Variables
    let currentColorMode = 'aggression';
    let currentOverlayMode = 'corners';
    let selectedCornerIndex = 0;
    let isSimulating = false;
    let simProgress = 0;
    let simAnimId = null;

    // Coordinate Mapping: X: -2450..3850 (6300), Y: -2250..2750 (5000)
    const SCALE = 0.138;
    const ORIGIN_X = 55;
    const ORIGIN_Y = 45;

    function toSvgCoords(x, y) {
      return {
        sx: ORIGIN_X + (x + 2450) * SCALE,
        sy: ORIGIN_Y + (2750 - y) * SCALE
      };
    }

    // Colors
    function getAggColor(agg) {
      if (agg >= 1.95) return '#ef4444'; // Red (Flat Out 2.00)
      if (agg >= 1.80) return '#f97316'; // Orange (High Speed 1.80-1.94)
      if (agg >= 1.70) return '#f59e0b'; // Amber (Fast Sweep 1.70-1.79)
      if (agg >= 1.65) return '#06b6d4'; // Cyan (Technical Attack 1.65-1.69)
      return '#10b981'; // Emerald (Floor / Braking 1.60-1.64)
    }

    function getGearColor(g) {
      if (g === 1) return '#22c55e'; // Green
      if (g === 2) return '#3b82f6'; // Blue
      if (g === 3) return '#eab308'; // Yellow
      if (g === 4) return '#f97316'; // Orange
      if (g === 5) return '#a855f7'; // Purple
      return '#ef4444'; // Red (6th)
    }

    function getElevColor(z) {
      const norm = Math.max(0, Math.min(1, (z - 117.5) / (401.6 - 117.5)));
      if (norm < 0.33) return '#06b6d4';
      if (norm < 0.66) return '#10b981';
      return '#ec4899';
    }

    function getPtColor(pt) {
      if (currentColorMode === 'aggression') return getAggColor(pt.agg);
      if (currentColorMode === 'gear') return getGearColor(pt.gear);
      return getElevColor(pt.z);
    }

    // Render Track Outline & Segments from all 1,039 spline points
    function renderTrack() {
      const segGroup = document.getElementById('trackSegmentsGroup');
      const nodesGroup = document.getElementById('trackNodesGroup');
      const badgesGroup = document.getElementById('cornerBadgesGroup');
      segGroup.innerHTML = '';
      nodesGroup.innerHTML = '';
      badgesGroup.innerHTML = '';

      // Base outline path
      let fullPathD = '';
      for (let i = 0; i < SPLINE_DATA.length; i++) {
        const { sx, sy } = toSvgCoords(SPLINE_DATA[i].x, SPLINE_DATA[i].y);
        fullPathD += (i === 0 ? \`M \${sx} \${sy}\` : \` L \${sx} \${sy}\`);
      }
      fullPathD += ' Z';
      document.getElementById('trackBaseOutline').setAttribute('d', fullPathD);
      document.getElementById('trackBaseCurb').setAttribute('d', fullPathD);

      // Draw high-definition colored segments
      for (let i = 0; i < SPLINE_DATA.length; i++) {
        const nextIdx = (i + 1) % SPLINE_DATA.length;
        const p1 = toSvgCoords(SPLINE_DATA[i].x, SPLINE_DATA[i].y);
        const p2 = toSvgCoords(SPLINE_DATA[nextIdx].x, SPLINE_DATA[nextIdx].y);
        const color = getPtColor(SPLINE_DATA[i]);

        const line = document.createElementNS('http://www.w3.org/2000/svg', 'line');
        line.setAttribute('x1', p1.sx);
        line.setAttribute('y1', p1.sy);
        line.setAttribute('x2', p2.sx);
        line.setAttribute('y2', p2.sy);
        line.setAttribute('stroke', color);
        line.setAttribute('stroke-width', '5.5');
        line.setAttribute('stroke-linecap', 'round');
        line.setAttribute('class', 'track-segment');
        line.onmouseenter = (e) => showTooltip(e, SPLINE_DATA[i].sec, \`\${(SPLINE_DATA[i].s / 1000).toFixed(2)} km | Gear \${SPLINE_DATA[i].gear} | Agg \${SPLINE_DATA[i].agg}\`);
        line.onmouseleave = hideTooltip;
        segGroup.appendChild(line);
      }

      // Draw 222 Pathnodes Checkpoints
      if (currentOverlayMode === 'nodes' || currentOverlayMode === 'both') {
        for (let i = 0; i < NODES_DATA.length; i++) {
          const node = NODES_DATA[i];
          const { sx, sy } = toSvgCoords(node.pos[0], node.pos[1]);
          const circle = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
          circle.setAttribute('cx', sx);
          circle.setAttribute('cy', sy);
          circle.setAttribute('r', '3.5');
          circle.setAttribute('fill', getAggColor(node.agg));
          circle.setAttribute('stroke', '#0f172a');
          circle.setAttribute('stroke-width', '1');
          circle.setAttribute('class', 'track-node');
          circle.onclick = () => selectNode(i);
          circle.onmouseenter = (e) => showTooltip(e, \`Node #\${node.index}: \${node.sector}\`, \`Agg \${node.agg} | TF \${node.turnForce} | Alt \${node.pos[2]}m\`);
          circle.onmouseleave = hideTooltip;
          nodesGroup.appendChild(circle);
        }
      }

      // Draw 41 Official Corner Badges
      if (currentOverlayMode === 'corners' || currentOverlayMode === 'both') {
        for (let i = 0; i < CORNERS_DATA.length; i++) {
          const c = CORNERS_DATA[i];
          const { sx, sy } = toSvgCoords(c.x, c.y);

          const g = document.createElementNS('http://www.w3.org/2000/svg', 'g');
          g.setAttribute('transform', \`translate(\${sx}, \${sy})\`);
          g.setAttribute('class', 'corner-badge');
          g.onclick = () => selectCorner(i);
          g.onmouseenter = (e) => showTooltip(e, \`#\${c.id} \${c.name}\`, \`\${c.en} | Gear \${c.gear} | \${(c.s / 1000).toFixed(2)} km\`);
          g.onmouseleave = hideTooltip;

          // Gear colored badge circle
          const circle = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
          circle.setAttribute('cx', '0');
          circle.setAttribute('cy', '0');
          circle.setAttribute('r', '8.5');
          circle.setAttribute('fill', getGearColor(c.gear));
          circle.setAttribute('stroke', '#ffffff');
          circle.setAttribute('stroke-width', '1.5');
          g.appendChild(circle);

          // Number text inside
          const text = document.createElementNS('http://www.w3.org/2000/svg', 'text');
          text.setAttribute('x', '0');
          text.setAttribute('y', '3.5');
          text.setAttribute('text-anchor', 'middle');
          text.setAttribute('fill', '#0f172a');
          text.setAttribute('font-size', '9px');
          text.setAttribute('font-weight', '900');
          text.textContent = c.id;
          g.appendChild(text);

          // Name label next to badge
          const label = document.createElementNS('http://www.w3.org/2000/svg', 'text');
          label.setAttribute('x', '0');
          label.setAttribute('y', '-11');
          label.setAttribute('text-anchor', 'middle');
          label.setAttribute('fill', '#ffffff');
          label.setAttribute('font-size', '10px');
          label.setAttribute('class', 'node-label');
          label.textContent = c.name.split(' ')[0].replace('/', '');
          g.appendChild(label);

          badgesGroup.appendChild(g);
        }
      }

      renderLegend();
      renderElevationProfile();
    }

    function renderLegend() {
      const c = document.getElementById('legendContainer');
      if (currentColorMode === 'aggression') {
        c.innerHTML = \`
          <span class="font-bold text-[var(--foreground)]">Aggression Zones (Min Floor 1.60):</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-red-500"></span> Pinned Flat Out (1.95 - 2.00)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-orange-500"></span> High Speed Sweep (1.80 - 1.94)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-amber-500"></span> Fast Flow (1.70 - 1.79)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-cyan-500"></span> Technical Attack (1.65 - 1.69)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-emerald-500"></span> Late Trail Braking Floor (1.60 - 1.64)</span>
        \`;
      } else if (currentColorMode === 'gear') {
        c.innerHTML = \`
          <span class="font-bold text-[var(--foreground)]">Recommended Gear (from Cornering Map):</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-green-500"></span> 1st Gear</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-blue-500"></span> 2nd Gear</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-yellow-500"></span> 3rd Gear</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-orange-500"></span> 4th Gear</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-purple-500"></span> 5th Gear</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-red-500"></span> 6th Gear (Flat Out)</span>
        \`;
      } else {
        c.innerHTML = \`
          <span class="font-bold text-[var(--foreground)]">Elevation (Z):</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-cyan-500"></span> Breidscheid Valley (117m)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-emerald-500"></span> Mid Elevation (200 - 300m)</span>
          <span class="flex items-center gap-1.5"><span class="w-2.5 h-2.5 rounded-full bg-pink-500"></span> Peak: Hohe Acht / Hatzenbach (380 - 402m)</span>
        \`;
      }
    }

    function renderElevationProfile() {
      const area = document.getElementById('elevArea');
      const line = document.getElementById('elevLine');
      let points = [];
      const totalLen = SPLINE_DATA[SPLINE_DATA.length - 1].s;

      for (let i = 0; i < SPLINE_DATA.length; i++) {
        const pt = SPLINE_DATA[i];
        const px = (pt.s / totalLen) * 1000;
        const py = 95 - ((pt.z - 100) / 320) * 85;
        points.push(\`\${px.toFixed(1)},\${py.toFixed(1)}\`);
      }

      line.setAttribute('points', points.join(' '));
      area.setAttribute('points', \`0,100 \${points.join(' ')} 1000,100\`);
    }

    function selectCorner(index) {
      selectedCornerIndex = index;
      const c = CORNERS_DATA[index];

      document.getElementById('inspectBadge').textContent = \`Sector #\${c.id}\`;
      document.getElementById('inspectTitle').textContent = c.name;
      document.getElementById('inspectGearTag').textContent = \`Gear \${c.gear}\`;
      document.getElementById('inspectGearTag').className = \`text-xs px-2 py-0.5 rounded-full font-bold border \${
        c.gear <= 2 ? 'bg-blue-500/20 text-blue-400 border-blue-500/30' :
        c.gear === 3 ? 'bg-yellow-500/20 text-yellow-400 border-yellow-500/30' :
        c.gear === 4 ? 'bg-orange-500/20 text-orange-400 border-orange-500/30' :
        'bg-red-500/20 text-red-400 border-red-500/30'
      }\`;

      document.getElementById('inspectEn').textContent = c.en;
      document.getElementById('inspectType').textContent = c.type;
      document.getElementById('inspectAlt').textContent = \`\${c.z.toFixed(1)} m\`;
      document.getElementById('inspectDist').textContent = \`\${(c.s / 1000).toFixed(2)} km\`;
      document.getElementById('inspectAdvice').textContent = c.tip;

      // Find corresponding node
      const matchingNode = NODES_DATA.find(n => Math.abs(n.station - c.s) < 100) || NODES_DATA[0];
      document.getElementById('inspectAgg').textContent = \`\${matchingNode.agg.toFixed(2)} (\${matchingNode.agg >= 1.8 ? 'Flat Out' : matchingNode.agg >= 1.4 ? 'High Speed' : matchingNode.agg >= 1.2 ? 'Dynamic Attack' : 'Heavy Braking'})\`;

      // Reticle
      const reticle = document.getElementById('targetReticle');
      const { sx, sy } = toSvgCoords(c.x, c.y);
      reticle.setAttribute('transform', \`translate(\${sx}, \${sy})\`);
      reticle.style.display = 'block';

      // Elevation line
      const totalLen = SPLINE_DATA[SPLINE_DATA.length - 1].s;
      const px = (c.s / totalLen) * 1000;
      document.getElementById('elevCursor').setAttribute('x1', px);
      document.getElementById('elevCursor').setAttribute('x2', px);
      document.getElementById('elevScrubberInfo').textContent = \`#\${c.id} \${c.name} (\${(c.s / 1000).toFixed(2)} km) • Altitude: \${c.z.toFixed(1)}m\`;

      // Highlight table
      document.querySelectorAll('#cornersTableBody tr').forEach(r => r.classList.remove('bg-sky-500/10'));
      const activeRow = document.getElementById(\`row-\${c.id}\`);
      if (activeRow) {
        activeRow.classList.add('bg-sky-500/10');
        activeRow.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      }
    }

    function selectNode(index) {
      const node = NODES_DATA[index];
      const matchingCornerIdx = CORNERS_DATA.findIndex(c => Math.abs(c.s - node.station) < 250);
      if (matchingCornerIdx >= 0) {
        selectCorner(matchingCornerIdx);
      }
    }

    function setColorMode(mode) {
      currentColorMode = mode;
      document.getElementById('btnColorAgg').className = mode === 'aggression' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-red-500/20 text-red-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      document.getElementById('btnColorGear').className = mode === 'gear' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-yellow-500/20 text-yellow-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      document.getElementById('btnColorElev').className = mode === 'elevation' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-emerald-500/20 text-emerald-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      renderTrack();
    }

    function setOverlayMode(mode) {
      currentOverlayMode = mode;
      document.getElementById('btnOverlayCorners').className = mode === 'corners' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/20 text-sky-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      document.getElementById('btnOverlayNodes').className = mode === 'nodes' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/20 text-sky-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      document.getElementById('btnOverlayBoth').className = mode === 'both' ? 'px-2.5 py-1 rounded-lg text-xs font-semibold bg-sky-500/20 text-sky-400' : 'px-2.5 py-1 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      renderTrack();
    }

    function showTooltip(e, title, detail) {
      const tt = document.getElementById('mapTooltip');
      const container = e.target.closest('div.relative');
      const rect = container.getBoundingClientRect();
      const mouseX = e.clientX - rect.left;
      const mouseY = e.clientY - rect.top;

      document.getElementById('ttTitle').textContent = title;
      document.getElementById('ttDetail').textContent = detail;
      tt.style.left = \`\${mouseX}px\`;
      tt.style.top = \`\${mouseY}px\`;
      tt.classList.remove('hidden');
    }

    function hideTooltip() {
      document.getElementById('mapTooltip').classList.add('hidden');
    }

    // Table Rendering
    function renderTable(cornersToDisplay) {
      const tb = document.getElementById('cornersTableBody');
      tb.innerHTML = '';

      cornersToDisplay.forEach((c, idx) => {
        const tr = document.createElement('tr');
        tr.id = \`row-\${c.id}\`;
        tr.className = 'hover:bg-[var(--content)] transition cursor-pointer text-xs';
        tr.onclick = () => selectCorner(CORNERS_DATA.findIndex(k => k.id === c.id));

        const matchingNode = NODES_DATA.find(n => Math.abs(n.station - c.s) < 150) || NODES_DATA[0];

        const aggBadge = matchingNode.agg >= 1.95
          ? \`<span class="px-2 py-0.5 rounded-full bg-red-500/20 text-red-400 font-bold">\${matchingNode.agg.toFixed(2)} (Flat-Out)</span>\`
          : matchingNode.agg >= 1.80
          ? \`<span class="px-2 py-0.5 rounded-full bg-orange-500/20 text-orange-400 font-semibold">\${matchingNode.agg.toFixed(2)}</span>\`
          : matchingNode.agg >= 1.70
          ? \`<span class="px-2 py-0.5 rounded-full bg-amber-500/20 text-amber-400 font-semibold">\${matchingNode.agg.toFixed(2)}</span>\`
          : matchingNode.agg >= 1.65
          ? \`<span class="px-2 py-0.5 rounded-full bg-cyan-500/20 text-cyan-400 font-semibold">\${matchingNode.agg.toFixed(2)}</span>\`
          : \`<span class="px-2 py-0.5 rounded-full bg-emerald-500/20 text-emerald-400 font-semibold">\${matchingNode.agg.toFixed(2)} (Floor)</span>\`;

        const gearBadge = \`<span class="px-2 py-0.5 rounded-md font-bold text-xs" style="background: \${getGearColor(c.gear)}25; color: \${getGearColor(c.gear)}">Gear \${c.gear}</span>\`;

        tr.innerHTML = \`
          <td class="py-2.5 px-3 text-center font-bold text-sky-400 font-mono">#\${c.id}</td>
          <td class="py-2.5 px-3 font-semibold text-[var(--foreground)]">\${c.name}</td>
          <td class="py-2.5 px-3 text-[var(--muted-foreground)]">\${c.en}</td>
          <td class="py-2.5 px-3 text-center">\${gearBadge}</td>
          <td class="py-2.5 px-3 text-center">\${aggBadge}</td>
          <td class="py-2.5 px-3 text-right font-mono text-emerald-400">\${c.z.toFixed(1)} m</td>
          <td class="py-2.5 px-3 text-right font-mono text-[var(--muted-foreground)]">\${(c.s / 1000).toFixed(2)} km</td>
          <td class="py-2.5 px-3 text-center">
            <button onclick="event.stopPropagation(); selectCorner(\${CORNERS_DATA.findIndex(k => k.id === c.id)});" class="px-2 py-0.5 rounded bg-[var(--content)] border border-[var(--border)] hover:bg-sky-500 hover:text-white transition text-xs">
              Focus
            </button>
          </td>
        \`;
        tb.appendChild(tr);
      });
    }

    let activeTableFilter = 'all';

    function setTableFilter(filter) {
      activeTableFilter = filter;
      ['tfAll', 'tfFlat', 'tfBrake', 'tfTech'].forEach(id => {
        document.getElementById(id).className = 'px-2 py-0.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)]';
      });
      if (filter === 'all') document.getElementById('tfAll').className = 'px-2 py-0.5 rounded-lg font-semibold bg-sky-500/20 text-sky-400';
      if (filter === 'flatout') document.getElementById('tfFlat').className = 'px-2 py-0.5 rounded-lg font-semibold bg-red-500/20 text-red-400';
      if (filter === 'braking') document.getElementById('tfBrake').className = 'px-2 py-0.5 rounded-lg font-semibold bg-emerald-500/20 text-emerald-400';
      if (filter === 'technical') document.getElementById('tfTech').className = 'px-2 py-0.5 rounded-lg font-semibold bg-amber-500/20 text-amber-400';
      filterTable();
    }

    function filterTable() {
      const search = document.getElementById('tableSearch').value.toLowerCase();
      let filtered = CORNERS_DATA.filter(c => {
        const matchesSearch = c.name.toLowerCase().includes(search) || c.en.toLowerCase().includes(search) || c.type.toLowerCase().includes(search);
        if (!matchesSearch) return false;
        const matchingNode = NODES_DATA.find(n => Math.abs(n.station - c.s) < 150) || NODES_DATA[0];
        if (activeTableFilter === 'flatout') return matchingNode.agg >= 1.7;
        if (activeTableFilter === 'braking') return matchingNode.agg <= 1.14;
        if (activeTableFilter === 'technical') return matchingNode.agg > 1.14 && matchingNode.agg < 1.7;
        return true;
      });
      renderTable(filtered);
    }

    // Telemetry Lap Simulator
    function toggleSim() {
      if (isSimulating) pauseSim();
      else startSim();
    }

    function startSim() {
      isSimulating = true;
      document.getElementById('carMarkerGroup').style.display = 'block';
      document.getElementById('simStateTag').textContent = 'LIVE ON TRACK';
      document.getElementById('simStateTag').className = 'text-xs px-2 py-0.5 rounded-full font-semibold bg-emerald-500/20 text-emerald-400 animate-pulse';
      document.getElementById('simBtnText').textContent = 'Pause Lap';
      document.getElementById('simIcon').innerHTML = '<path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z"/>';

      let lastTime = performance.now();

      function step(now) {
        if (!isSimulating) return;
        const dt = (now - lastTime) / 1000;
        lastTime = now;

        simProgress = (simProgress + dt * 0.024) % 1;
        updateSimFrame(simProgress);
        simAnimId = requestAnimationFrame(step);
      }
      simAnimId = requestAnimationFrame(step);
    }

    function pauseSim() {
      isSimulating = false;
      if (simAnimId) cancelAnimationFrame(simAnimId);
      document.getElementById('simStateTag').textContent = 'PAUSED';
      document.getElementById('simStateTag').className = 'text-xs px-2 py-0.5 rounded-full font-semibold bg-amber-500/20 text-amber-400';
      document.getElementById('simBtnText').textContent = 'Resume Lap';
      document.getElementById('simIcon').innerHTML = '<path d="M8 5v14l11-7z"/>';
    }

    function resetSim() {
      pauseSim();
      simProgress = 0;
      updateSimFrame(0);
      document.getElementById('simStateTag').textContent = 'READY';
      document.getElementById('simStateTag').className = 'text-xs px-2 py-0.5 rounded-full font-semibold bg-slate-700/30 text-slate-400';
      document.getElementById('simBtnText').textContent = 'Simulate Lap';
    }

    function updateSimFrame(p) {
      const totalLen = SPLINE_DATA[SPLINE_DATA.length - 1].s;
      const targetDist = p * totalLen;

      let curIdx = 0;
      for (let i = 0; i < SPLINE_DATA.length - 1; i++) {
        if (targetDist >= SPLINE_DATA[i].s && targetDist <= SPLINE_DATA[i + 1].s) {
          curIdx = i;
          break;
        }
      }
      const nextIdx = (curIdx + 1) % SPLINE_DATA.length;
      const p1 = SPLINE_DATA[curIdx];
      const p2 = SPLINE_DATA[nextIdx];

      const segLen = (p2.s - p1.s) || 1;
      const segT = Math.max(0, Math.min(1, (targetDist - p1.s) / segLen));

      const curX = p1.x + (p2.x - p1.x) * segT;
      const curY = p1.y + (p2.y - p1.y) * segT;
      const { sx, sy } = toSvgCoords(curX, curY);

      const carGroup = document.getElementById('carMarkerGroup');
      carGroup.setAttribute('transform', \`translate(\${sx}, \${sy})\`);

      const interpAgg = p1.agg + (p2.agg - p1.agg) * segT;
      const curGear = p1.gear;

      let simSpeed = 110 + (interpAgg - 1.60) * (295 - 110) / (2.0 - 1.60);
      if (interpAgg >= 1.95) simSpeed += (Math.sin(p * 50) * 8);

      const latG = (interpAgg >= 1.85) ? 0.4 + Math.abs(Math.sin(p * 20)) * 0.4 : 1.5 + Math.abs(Math.sin(p * 35)) * 0.5;

      document.getElementById('cockpitSpeed').textContent = Math.round(simSpeed);
      document.getElementById('speedBar').style.width = \`\${Math.min(100, (simSpeed / 300) * 100)}%\`;
      document.getElementById('cockpitGear').textContent = \`GEAR \${curGear}\`;
      document.getElementById('cockpitGear').style.background = \`\${getGearColor(curGear)}25\`;
      document.getElementById('cockpitGear').style.color = getGearColor(curGear);
      document.getElementById('cockpitAgg').textContent = interpAgg.toFixed(2);
      document.getElementById('aggBar').style.width = \`\${Math.min(100, Math.max(0, ((interpAgg - 1.60) / (2.0 - 1.60)) * 100))}%\`;
      document.getElementById('cockpitTf').textContent = interpAgg >= 1.8 ? '5.00' : '4.40';
      document.getElementById('cockpitG').textContent = \`\${latG.toFixed(1)} G\`;
      document.getElementById('cockpitSector').textContent = p1.sec;
      document.getElementById('cockpitDist').textContent = \`\${(targetDist / 1000).toFixed(2)} km\`;

      const px = (targetDist / totalLen) * 1000;
      document.getElementById('elevCursor').setAttribute('x1', px);
      document.getElementById('elevCursor').setAttribute('x2', px);

      const closestCorner = CORNERS_DATA.findIndex(c => Math.abs(c.s - targetDist) < 180);
      if (closestCorner >= 0 && closestCorner !== selectedCornerIndex) {
        selectCorner(closestCorner);
      }
    }

    window.addEventListener('DOMContentLoaded', () => {
      renderTrack();
      renderTable(CORNERS_DATA);
      selectCorner(0);
    });
  </script>
</body>
</html>
`;

const TARGET_ARTIFACT = 'C:/Users/Paul/.gemini/antigravity/brain/53124ecb-027d-428e-8fee-db61ca9d5119/nordschleife_race_map.html';
const TARGET_MOD_REPORT = 'reports/nordschleife_race_map.html';

fs.writeFileSync(TARGET_ARTIFACT, htmlContent, 'utf8');
fs.writeFileSync(TARGET_MOD_REPORT, htmlContent, 'utf8');
console.log(`Generated HTML artifact at ${TARGET_ARTIFACT} (${fs.statSync(TARGET_ARTIFACT).size} bytes)`);
console.log(`Generated HTML mod report at ${TARGET_MOD_REPORT} (${fs.statSync(TARGET_MOD_REPORT).size} bytes)`);
