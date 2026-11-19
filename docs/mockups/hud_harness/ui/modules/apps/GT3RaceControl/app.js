/* global angular, bngApi */
angular.module('beamng.apps').directive('gt3RaceControl', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3RaceControl/app.html',
    restrict: 'EA',
    replace: true,
    link: function (scope, element) {
      var TOTAL_NODES = 1039;

      // Exact Nordschleife 40-sector table from script.lua for instant node->sector lookup
      var SECTORS = [
        { from: 0, to: 14, name: 'T13 Straight Launch' },
        { from: 15, to: 27, name: 'Nordkehre T1' },
        { from: 28, to: 77, name: 'Hatzenbach S-Curves' },
        { from: 78, to: 92, name: 'Hocheichen Bridge' },
        { from: 93, to: 117, name: 'Quiddelbacher Crest' },
        { from: 118, to: 152, name: 'Flugplatz Fast Sweeps' },
        { from: 153, to: 177, name: 'Kottenborn' },
        { from: 178, to: 210, name: 'Schwedenkreuz Blind Sweep' },
        { from: 211, to: 232, name: 'Aremberg Heavy Braking' },
        { from: 233, to: 252, name: 'Poststrasse Plunge' },
        { from: 253, to: 302, name: 'Fuchsroehre Compression Dip' },
        { from: 303, to: 332, name: 'Adenauer Forst Chicane' },
        { from: 333, to: 362, name: 'Metzgesfeld Flowing Curves' },
        { from: 363, to: 410, name: 'Kallenhard Triple Right' },
        { from: 411, to: 432, name: 'Wehrseifen Hairpin' },
        { from: 433, to: 452, name: 'Breidscheid Bridge' },
        { from: 453, to: 472, name: 'Ex-Muehle Uphill Climb' },
        { from: 473, to: 497, name: 'Lauda-Linksknick Full Throttle' },
        { from: 498, to: 522, name: 'Bergwerk Blind Right' },
        { from: 523, to: 602, name: 'Kesselchen 3km Uphill Power' },
        { from: 603, to: 630, name: 'Mutkurve Fast Blind Sweep' },
        { from: 631, to: 657, name: 'Klostertal S-Curves' },
        { from: 658, to: 677, name: 'Steilstrecke Braking' },
        { from: 678, to: 702, name: 'Caracciola-Karussell Banked' },
        { from: 703, to: 725, name: 'Hohe Acht Apex' },
        { from: 726, to: 742, name: 'Hedwigshoehe Crest Flow' },
        { from: 743, to: 767, name: 'Wippermann Curb Chicane' },
        { from: 768, to: 787, name: 'Eschbach Downhill' },
        { from: 788, to: 817, name: 'Bruennchen Double Rights' },
        { from: 818, to: 840, name: 'Eiskurve Off-Camber' },
        { from: 841, to: 860, name: 'Pflanzgarten 1 Fast' },
        { from: 861, to: 877, name: 'Sprunghuegel Airborne Jump' },
        { from: 878, to: 902, name: 'Pflanzgarten 2 Technical' },
        { from: 903, to: 927, name: 'Schwalbenschwanz Uphill' },
        { from: 928, to: 947, name: 'Kleines Karussell Banked' },
        { from: 948, to: 972, name: 'Galgenkopf Launch Sweeper' },
        { from: 973, to: 1007, name: 'Doettinger Hoehe Straight' },
        { from: 1008, to: 1022, name: 'Antoniusbuche' },
        { from: 1023, to: 1032, name: 'Tiergarten 290km/h Braking' },
        { from: 1033, to: 1038, name: 'Hohenrain Final Chicane' }
      ];

      var ZONE_LABELS = {
        flat_out: 'FLAT OUT',
        lift: 'AERO LIFT',
        trail_brake: 'TRAIL BRAKING',
        threshold_brake: 'THRESHOLD BRAKE'
      };

      var TACTIC_LABELS = {
        free: 'CLEAN AIR',
        draft: 'SLIPSTREAM DRAFT',
        pass_prepare: 'PASS PREPARATION',
        dive_inside: 'INSIDE OVERLAP',
        cutback: 'CUTBACK',
        concede: 'CONCEDING',
        blue_flag: 'BLUE FLAG - HOLD LINE',
        hazard_avoid: 'AVOIDING HAZARD',
        hazard_stop: 'HAZARD AHEAD',
        spin_hold: 'SPIN - BRAKE HOLD',
        rejoin_wait: 'WAITING FOR SAFE REJOIN',
        rejoining: 'REJOINING',
        corridor_blocked: 'NO SAFE CORRIDOR',
        traffic_unknown: 'TRAFFIC DATA STALE',
        side_by_side: 'SIDE-BY-SIDE',
        defend: 'DEFENDING',
        follow: 'FOLLOWING'
      };

      // UI & View State
      scope.ui = {
        live: true,
        introPlay: false,
        finishShow: false,
        dockOpen: false,
        simMode: false,
        showPilotStrip: true,
        scale: 1,
        lapRoll: false,
        flHot: false,
        gearShift: false
      };

      scope.connected = false;
      scope.enabled = true;
      scope.autoFollow = true;
      scope.selectedId = null;

      // Normalized HUD Data Model (safe defaults when telemetry is absent)
      scope.hud = {
        flag: 'green',
        lap: null,
        totalLaps: null,
        lapPct: 0,
        sessionName: 'NORDSCHLEIFE',
        sessionSub: 'RACE 01 · GT3',
        clockStr: '--:--:--',
        pos: null,
        totalCars: null,
        posDeltaText: '—',
        posDeltaCls: '',
        ahead: { name: '—', no: '', gap: '—' },
        behind: { name: '—', no: '', gap: '—' },
        fl: { time: '--:--.---', driver: '—', lap: '' },
        tower: [],
        moreCars: 0,
        draft: { state: 'CLEAN AIR', gap: '—', bars: 0, full: false },
        cluster: {
          rpm: 0,
          rpmPct: 0,
          shiftLights: [0, 0, 0, 0, 0, 0, 0, 0], // 0: off, 1: green, 2: warn, 3: hot
          gear: 'N',
          speedKmh: 0
        },
        pilot: {
          active: false,
          healthText: 'WAITING FOR TELEMETRY',
          sectorName: '—',
          node: null,
          zone: 'STAGING / AWAITING TELEMETRY',
          tactic: 'CLEAN AIR',
          lateralG: null,
          gripPct: null,
          apexKmh: null,
          throttlePct: 0,
          brakePct: 0,
          steerPct: 50
        },
        ticker: {
          text: 'WAITING FOR GT3 RACE CONTROL TELEMETRY...',
          lapText: 'STAGED'
        },
        finish: {
          pos: 1,
          total: 1,
          driver: 'SCINTILLA GT3',
          bestLap: '--:--.---',
          totalTime: '--:--.---',
          laps: 1
        }
      };

      // Broadcast Wipes State
      scope.wipes = {
        pos: { run: false, oldPos: 2, newPos: 1, gain: true, sub: '' },
        fl: { run: false, time: '--:--.---', driver: '', sub: '' },
        final: { run: false, tag: 'FINAL LAP' },
        flag: { run: false, color: 'yellow', tag: 'YELLOW FLAG', main: 'SECTOR 1', sub: '' }
      };

      // SVG Map Geometry Cache
      var trackPathEl = null;
      var trackPathLen = 0;
      scope.mapTicks = [];
      scope.mapDots = {
        me: { cx: 75.7, cy: 170.3, visible: false },
        ahead: { cx: 75.7, cy: 170.3, visible: false },
        behind: { cx: 75.7, cy: 170.3, visible: false }
      };

      var lastMessageTime = 0;
      var wipeTimers = {};
      var deltaTimer = null;
      var prevGear = null;

      // ---------- Helper Functions ----------
      scope.fmtLap = function (sec) {
        if (sec === null || sec === undefined || isNaN(sec) || sec <= 0) return '--:--.---';
        var m = Math.floor(sec / 60);
        var s = sec - m * 60;
        var sStr = s < 10 ? '0' + s.toFixed(3) : s.toFixed(3);
        return m + ':' + sStr;
      };

      scope.fmtClock = function (sec) {
        if (sec === null || sec === undefined || isNaN(sec) || sec < 0) return '--:--:--';
        var t = Math.floor(sec);
        var h = Math.floor(t / 3600);
        var m = Math.floor((t % 3600) / 60);
        var s = t % 60;
        return (h < 10 ? '0' : '') + h + ':' + (m < 10 ? '0' : '') + m + ':' + (s < 10 ? '0' : '') + s;
      };

      function getSectorName(nodeIdx) {
        if (nodeIdx === null || nodeIdx === undefined || isNaN(nodeIdx)) return '—';
        for (var i = 0; i < SECTORS.length; i++) {
          if (nodeIdx >= SECTORS[i].from && nodeIdx <= SECTORS[i].to) {
            return SECTORS[i].name;
          }
        }
        return 'Nordschleife';
      }

      function initTrackMap() {
        if (trackPathEl && trackPathLen > 0) return true;
        var svgEl = element[0].querySelector('.gt3-map-path');
        if (!svgEl || typeof svgEl.getTotalLength !== 'function') return false;
        var len = svgEl.getTotalLength();
        if (!len || len <= 0) return false;
        trackPathEl = svgEl;
        trackPathLen = len;

        var marks = [
          { f: 0, r: 2.4 },
          { f: 1 / 3, r: 1.4 },
          { f: 2 / 3, r: 1.4 }
        ];
        scope.mapTicks = marks.map(function (m) {
          var pt = trackPathEl.getPointAtLength(m.f * trackPathLen);
          return { cx: pt.x.toFixed(2), cy: pt.y.toFixed(2), r: m.r };
        });
        return true;
      }

      function setMapDot(dotObj, frac, visible) {
        dotObj.visible = !!visible;
        if (!visible || !initTrackMap()) return;
        var f = ((frac % 1) + 1) % 1;
        var pt = trackPathEl.getPointAtLength(f * trackPathLen);
        dotObj.cx = pt.x.toFixed(2);
        dotObj.cy = pt.y.toFixed(2);
      }

      // ---------- Broadcast Wipes & Animations ----------
      function triggerWipe(key, duration) {
        scope.wipes[key].run = false;
        $timeout(function () {
          scope.wipes[key].run = true;
        }, 20);
        if (wipeTimers[key]) $timeout.cancel(wipeTimers[key]);
        wipeTimers[key] = $timeout(function () {
          scope.wipes[key].run = false;
        }, duration || 2900);
      }

      scope.firePositionWipe = function (oldPos, newPos, otherName, otherNo) {
        var gain = newPos < oldPos;
        scope.wipes.pos.oldPos = oldPos;
        scope.wipes.pos.newPos = newPos;
        scope.wipes.pos.gain = gain;
        var label = (otherNo ? '#' + otherNo + ' ' : '') + (otherName || 'OPPONENT');
        scope.wipes.pos.sub = label + (gain ? ' PASSED' : ' PASSED YOU');
        triggerWipe('pos', 2900);

        var delta = Math.abs(newPos - oldPos);
        scope.hud.posDeltaText = (gain ? '▲ ' : '▼ ') + delta;
        scope.hud.posDeltaCls = (gain ? 'up' : 'dn') + ' flash';
        if (deltaTimer) $timeout.cancel(deltaTimer);
        deltaTimer = $timeout(function () {
          scope.hud.posDeltaText = '—';
          scope.hud.posDeltaCls = '';
        }, 4500);
      };

      scope.fireFastestLapWipe = function (timeSec, driverStr, lapNum) {
        var formatted = typeof timeSec === 'number' ? scope.fmtLap(timeSec) : timeSec;
        scope.hud.fl.time = formatted;
        scope.hud.fl.driver = driverStr || '#1 SCINTILLA GT3';
        scope.hud.fl.lap = lapNum ? 'LAP ' + lapNum : 'SESSION BEST';

        scope.wipes.fl.time = formatted;
        scope.wipes.fl.driver = scope.hud.fl.driver;
        scope.wipes.fl.sub = 'SESSION BEST' + (lapNum ? ' · LAP ' + lapNum : '');
        scope.ui.flHot = true;
        $timeout(function () { scope.ui.flHot = false; }, 2500);
        triggerWipe('fl', 2900);
        scope.setTicker('FASTEST LAP — ' + scope.hud.fl.driver + ' ' + formatted);
      };

      scope.fireFinalLapWipe = function (totalLaps) {
        var tot = totalLaps || scope.hud.totalLaps || 1;
        scope.wipes.final.tag = 'LAP ' + tot + ' / ' + tot;
        triggerWipe('final', 2900);
        scope.setTicker('FINAL LAP — PUSH TO THE LINE');
      };

      scope.fireFlagWipe = function (color, tag, mainText, subText) {
        scope.hud.flag = color;
        scope.wipes.flag.color = color;
        scope.wipes.flag.tag = tag;
        scope.wipes.flag.main = mainText || 'TRACK STATUS';
        scope.wipes.flag.sub = subText || '';
        triggerWipe('flag', 2900);
        scope.setTicker(tag + ' — ' + (mainText || '') + (subText ? ' · ' + subText : ''));
      };

      scope.playIntro = function () {
        scope.ui.introPlay = false;
        scope.ui.live = false;
        $timeout(function () {
          scope.ui.introPlay = true;
        }, 20);
        $timeout(function () {
          scope.ui.live = true;
        }, 2350);
        $timeout(function () {
          scope.ui.introPlay = false;
        }, 3500);
      };

      scope.setTicker = function (msg) {
        if (!msg || scope.hud.ticker.text === msg) return;
        scope.hud.ticker.text = msg;
      };

      function updateClusterState(speedMs, rpmVal, gearVal) {
        var spdKmh = Math.max(0, Math.round((speedMs || 0) * 3.6));
        scope.hud.cluster.speedKmh = spdKmh;

        // Derive realistic GT3 RPM & Gear if vehicle electrics aren't directly in the payload
        var g = gearVal;
        if (g === undefined || g === null) {
          if (spdKmh < 3) g = 'N';
          else if (spdKmh < 68) g = 1;
          else if (spdKmh < 112) g = 2;
          else if (spdKmh < 152) g = 3;
          else if (spdKmh < 192) g = 4;
          else if (spdKmh < 236) g = 5;
          else g = 6;
        }
        if (prevGear !== null && prevGear !== g) {
          scope.ui.gearShift = true;
          $timeout(function () { scope.ui.gearShift = false; }, 280);
        }
        prevGear = g;
        scope.hud.cluster.gear = g;

        var rpm = rpmVal;
        if (rpm === undefined || rpm === null) {
          if (spdKmh < 3) {
            rpm = 1850;
          } else {
            var gearMin = [0, 0, 62, 105, 145, 185, 228][g] || 0;
            var gearSpan = [1, 68, 52, 48, 48, 52, 65][g] || 55;
            var ratio = Math.max(0, Math.min(1, (spdKmh - gearMin) / gearSpan));
            rpm = Math.round(5600 + ratio * 2780);
          }
        }
        scope.hud.cluster.rpm = Math.round(rpm);
        var rpmNorm = Math.max(0, Math.min(1, (rpm - 5500) / 2900));
        scope.hud.cluster.rpmPct = Math.round(rpmNorm * 100);

        var litCount = Math.round(rpmNorm * 8);
        var lights = [];
        for (var i = 0; i < 8; i++) {
          if (i < litCount) {
            lights.push(i >= 7 ? 3 : (i >= 5 ? 2 : 1));
          } else {
            lights.push(0);
          }
        }
        scope.hud.cluster.shiftLights = lights;
      }

      function updateDraftBar(racecraft, aheadGapSec) {
        var gapNum = parseFloat(aheadGapSec);
        var hasGap = !isNaN(gapNum) && gapNum >= 0;

        if (racecraft === 'draft' || (hasGap && gapNum <= 0.75)) {
          scope.hud.draft.state = 'SLIPSTREAM';
          scope.hud.draft.gap = hasGap ? gapNum.toFixed(1) + 's' : 'ACTIVE';
          scope.hud.draft.bars = 14;
          scope.hud.draft.full = true;
        } else if (racecraft === 'pass_prepare' || racecraft === 'follow' || (hasGap && gapNum <= 1.8)) {
          var bars = hasGap ? Math.max(3, Math.min(13, Math.round((2.2 - gapNum) * 6))) : 8;
          scope.hud.draft.state = 'APPROACHING';
          scope.hud.draft.gap = hasGap ? gapNum.toFixed(1) + 's' : 'CLOSE';
          scope.hud.draft.bars = bars;
          scope.hud.draft.full = false;
        } else {
          scope.hud.draft.state = 'CLEAN AIR';
          scope.hud.draft.gap = hasGap && gapNum < 30 ? gapNum.toFixed(1) + 's' : '—';
          scope.hud.draft.bars = 2;
          scope.hud.draft.full = false;
        }
      }

      // ---------- Live Bridge Payload Ingestion ----------
      function applyLivePayload(data) {
        if (!data || typeof data !== 'object') return;
        lastMessageTime = Date.now();
        scope.connected = true;
        scope.enabled = data.enabled !== false;

        // 1. Extract Vehicles
        var rawVehicles = Array.isArray(data.vehicles) ? data.vehicles : Object.values(data.vehicles || {});
        var competing = rawVehicles.filter(function (v) { return v && v.competing !== false; });

        // Focus selection
        var focused = competing.find(function (v) { return v.id === scope.selectedId; });
        if (scope.autoFollow || !focused) {
          focused = competing.find(function (v) { return v.id === data.focusedVehicleId; }) ||
                    competing.find(function (v) { return !v.isPlayer; }) ||
                    competing[0] || null;
        }
        scope.selectedId = focused ? focused.id : null;

        // 2. Session & Lap Info
        var sess = data.session || {};
        var newLap = sess.lap || (focused && focused.lap) || (competing.length ? 1 : null);
        var totLaps = sess.laps || sess.totalLaps || (focused && focused.totalLaps) || (newLap ? 1 : null);

        if (newLap && scope.hud.lap !== null && newLap !== scope.hud.lap) {
          scope.ui.lapRoll = true;
          $timeout(function () { scope.ui.lapRoll = false; }, 450);
          if (totLaps && newLap === totLaps && totLaps > 1) {
            scope.fireFinalLapWipe(totLaps);
          }
        }
        scope.hud.lap = newLap;
        scope.hud.totalLaps = totLaps;
        scope.hud.clockStr = scope.fmtClock(sess.sessionTime || data.sessionTime || (focused && focused.elapsedTime));
        scope.hud.ticker.lapText = newLap ? ('LAP ' + newLap + (totLaps ? '/' + totLaps : '')) : 'LIVE';

        // 3. Flag State
        var newFlag = (data.flags && data.flags.session) || data.flag || 'green';
        if (newFlag !== scope.hud.flag) {
          if (newFlag === 'yellow') {
            scope.fireFlagWipe('yellow', 'YELLOW FLAG', 'CAUTION ON COURSE', '');
          } else if (newFlag === 'green' && scope.hud.flag !== 'green') {
            scope.fireFlagWipe('green', 'GREEN FLAG', 'TRACK CLEAR', 'RACING RESUMES');
          } else {
            scope.hud.flag = newFlag;
          }
        }

        // 4. Standings / Tower Construction
        var standings = Array.isArray(data.standings) ? data.standings : [];
        var towerRows = [];

        if (standings.length > 0) {
          towerRows = standings.slice(0, 8).map(function (s, idx) {
            var isMe = (focused && s.id === focused.id) || !!s.followed || !!s.isPlayer;
            var gapStr = idx === 0 ? 'LEADER' : (typeof s.gap === 'number' ? '+' + s.gap.toFixed(3) : (s.gap || '—'));
            return {
              id: s.id,
              pos: s.pos || (idx + 1),
              no: s.no || s.carNumber || (s.id ? (s.id % 99) + 1 : idx + 1),
              name: s.name || ('CAR #' + s.id),
              cc: s.cc || 'GT3',
              gap: gapStr,
              rawGap: typeof s.gap === 'number' ? s.gap : null,
              me: isMe,
              fl: !!s.fl,
              node: s.node
            };
          });
        } else if (competing.length > 0) {
          // Graceful fallback for v2.0 single/multi vehicle array without standings table
          towerRows = competing.slice(0, 8).map(function (v, idx) {
            var isMe = focused && v.id === focused.id;
            return {
              id: v.id,
              pos: v.pos || (idx + 1),
              no: v.carNumber || ((v.id % 99) + 1),
              name: v.name || (v.isPlayer ? 'PLAYER GT3' : 'SCINTILLA AI #' + v.id),
              cc: v.isPlayer ? 'YOU' : 'AI',
              gap: idx === 0 ? 'LEADER' : (typeof v.gap === 'number' ? '+' + v.gap.toFixed(3) : '—'),
              rawGap: typeof v.gap === 'number' ? v.gap : null,
              me: isMe,
              fl: false,
              node: v.node || (v.plan && v.plan.node) || 0
            };
          });
        }

        scope.hud.tower = towerRows;
        var totalField = data.totalCars || standings.length || competing.length || null;
        scope.hud.totalCars = totalField;
        scope.hud.moreCars = totalField && totalField > towerRows.length ? (totalField - towerRows.length) : 0;

        // 5. Position & Ahead/Behind Splits
        var myIdx = towerRows.findIndex(function (r) { return r.me; });
        if (myIdx === -1 && towerRows.length > 0) myIdx = 0;

        if (myIdx !== -1) {
          var meRow = towerRows[myIdx];
          var prevPos = scope.hud.pos;
          var newPos = meRow.pos || (myIdx + 1);
          if (prevPos !== null && prevPos !== newPos && towerRows.length > 1) {
            var swapped = towerRows[prevPos - 1] || towerRows[0];
            scope.firePositionWipe(prevPos, newPos, swapped ? swapped.name : 'OPPONENT', swapped ? swapped.no : '');
          }
          scope.hud.pos = newPos;

          var aheadRow = myIdx > 0 ? towerRows[myIdx - 1] : null;
          var behindRow = myIdx < towerRows.length - 1 ? towerRows[myIdx + 1] : null;

          scope.hud.ahead.name = aheadRow ? aheadRow.name : '—';
          scope.hud.ahead.no = aheadRow ? '#' + aheadRow.no : '';
          scope.hud.ahead.gap = (aheadRow && meRow.rawGap !== null && aheadRow.rawGap !== null)
            ? (meRow.rawGap - aheadRow.rawGap).toFixed(3)
            : '—';

          scope.hud.behind.name = behindRow ? behindRow.name : '—';
          scope.hud.behind.no = behindRow ? '#' + behindRow.no : '';
          scope.hud.behind.gap = (behindRow && behindRow.rawGap !== null && meRow.rawGap !== null)
            ? (behindRow.rawGap - meRow.rawGap).toFixed(3)
            : '—';
        } else {
          scope.hud.pos = null;
          scope.hud.ahead = { name: '—', no: '', gap: '—' };
          scope.hud.behind = { name: '—', no: '', gap: '—' };
        }

        // 6. Focused Vehicle Telemetry, Governor & Track Map Progress
        if (focused) {
          var plan = focused.plan || {};
          var act = focused.actuator || {};
          var curNode = focused.node !== undefined ? focused.node : (plan.node !== undefined ? plan.node : null);

          var lapFrac = focused.lapProgress !== undefined
            ? focused.lapProgress
            : (curNode !== null ? Math.max(0, Math.min(1, curNode / TOTAL_NODES)) : 0);

          scope.hud.lapPct = Math.round(lapFrac * 100);
          setMapDot(scope.mapDots.me, lapFrac, true);
          setMapDot(scope.mapDots.ahead, lapFrac + 0.025, towerRows.length > 1 && myIdx > 0);
          setMapDot(scope.mapDots.behind, lapFrac - 0.025, towerRows.length > 1 && myIdx < towerRows.length - 1);

          updateClusterState(focused.speed || 0, focused.rpm, focused.gear);
          updateDraftBar(plan.racecraft, scope.hud.ahead.gap);

          var zoneText = plan.reason === 'traffic_closing'
            ? 'TRAFFIC LIFT'
            : (ZONE_LABELS[plan.zone] || plan.zone || 'ACTIVE PACE');
          var tacticText = TACTIC_LABELS[plan.racecraft] || plan.racecraft || 'CLEAN AIR';
          var secName = getSectorName(curNode);

          scope.hud.pilot = {
            active: !!act.active,
            healthText: !scope.enabled ? 'PILOT DISABLED' : (focused.phase === 'staged' ? 'GRID HOLD' : 'PILOT ACTIVE'),
            sectorName: secName,
            node: curNode,
            zone: zoneText,
            tactic: tacticText,
            lateralG: plan.lateralG !== undefined ? plan.lateralG : null,
            gripPct: plan.frictionUtilization !== undefined ? plan.frictionUtilization : null,
            apexKmh: plan.entrySpeed !== undefined ? plan.entrySpeed * 3.6 : null,
            throttlePct: Math.round((act.throttle || 0) * 100),
            brakePct: Math.round((act.brake || 0) * 100),
            steerPct: Math.round(((act.steering || 0) * 50) + 50)
          };

          // Feed live events or sector transitions to the Race Control Ticker
          if (Array.isArray(data.events) && data.events.length > 0) {
            var latestEv = data.events[0];
            if (latestEv && latestEv.text) scope.setTicker(latestEv.text);
          } else if (curNode !== null) {
            scope.setTicker('SECTOR: ' + secName.toUpperCase() + ' (NODE ' + curNode + ') — ' + zoneText + ' · ' + tacticText);
          }
        } else {
          setMapDot(scope.mapDots.me, 0, false);
          setMapDot(scope.mapDots.ahead, 0, false);
          setMapDot(scope.mapDots.behind, 0, false);
        }
      }

      // ---------- Interactive Actions ----------
      scope.selectCar = function (id) {
        scope.autoFollow = false;
        scope.selectedId = id;
        scope.refresh();
      };

      scope.togglePilot = function () {
        if (typeof bngApi !== 'undefined') {
          bngApi.engineLua('if extensions.gt3RaceControl then extensions.gt3RaceControl.setEnabled(' + (!scope.enabled) + ') end');
        }
      };

      scope.refresh = function () {
        if (typeof bngApi !== 'undefined') {
          bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
        }
      };

      // ---------- Built-in Broadcast Simulation Mode (for testing wipes & UI without live grid) ----------
      var simState = {
        t: 0,
        lap: 2,
        totalLaps: 4,
        lapF: 0.54,
        flBest: 492.441,
        field: [
          { id: 101, no: 9,  name: 'M. JÄGER',   cc: 'DE', gap: 0.000, me: false, fl: true  },
          { id: 102, no: 5,  name: 'L. MORETTI', cc: 'IT', gap: 4.188, me: false, fl: false },
          { id: 103, no: 11, name: 'T. CARTER',  cc: 'GB', gap: 8.795, me: false, fl: false },
          { id: 104, no: 48, name: 'R. VOSS',    cc: 'DE', gap: 9.204, me: true,  fl: false },
          { id: 105, no: 22, name: 'K. BURTON',  cc: 'GB', gap: 12.910, me: false, fl: false },
          { id: 106, no: 24, name: 'A. MILLER',  cc: 'US', gap: 18.640, me: false, fl: false },
          { id: 107, no: 20, name: 'J. DAY',     cc: 'AU', gap: 24.118, me: false, fl: false },
          { id: 108, no: 12, name: 'R. SIEG',    cc: 'DE', gap: 31.402, me: false, fl: false }
        ]
      };

      function syncSimTower() {
        scope.hud.lap = simState.lap;
        scope.hud.totalLaps = simState.totalLaps;
        scope.hud.totalCars = 20;
        scope.hud.moreCars = 12;
        scope.hud.fl.time = scope.fmtLap(simState.flBest);
        scope.hud.fl.driver = '#9 M. JÄGER';
        scope.hud.fl.lap = 'LAP 2';

        scope.hud.tower = simState.field.map(function (c, i) {
          return {
            id: c.id,
            pos: i + 1,
            no: c.no,
            name: c.name,
            cc: c.cc,
            gap: i === 0 ? 'LEADER' : '+' + c.gap.toFixed(3),
            rawGap: c.gap,
            me: c.me,
            fl: c.fl
          };
        });

        var idx = simState.field.findIndex(function (c) { return c.me; });
        var me = simState.field[idx];
        var ahead = simState.field[idx - 1];
        var behind = simState.field[idx + 1];

        scope.hud.pos = idx + 1;
        scope.hud.ahead.name = ahead ? ahead.name : '—';
        scope.hud.ahead.no = ahead ? '#' + ahead.no : '';
        scope.hud.ahead.gap = ahead ? Math.max(0.002, me.gap - ahead.gap).toFixed(3) : '—';

        scope.hud.behind.name = behind ? behind.name : '—';
        scope.hud.behind.no = behind ? '#' + behind.no : '';
        scope.hud.behind.gap = behind ? Math.max(0.002, behind.gap - me.gap).toFixed(3) : '—';
        scope.hud.ticker.lapText = 'LAP ' + simState.lap + '/' + simState.totalLaps;
      }

      scope.toggleSim = function () {
        scope.ui.simMode = !scope.ui.simMode;
        if (scope.ui.simMode) {
          syncSimTower();
          scope.setTicker('SIMULATION FEED ACTIVE — NORDSCHLEIFE GT3 BROADCAST');
        }
      };

      scope.simMove = function (delta) {
        if (!scope.ui.simMode) scope.toggleSim();
        var idx = simState.field.findIndex(function (c) { return c.me; });
        var j = idx + delta;
        if (j < 0 || j >= simState.field.length) return;
        var me = simState.field[idx];
        var other = simState.field[j];
        var otherGap = other.gap;
        simState.field[idx] = other;
        simState.field[j] = me;
        if (delta < 0) {
          me.gap = Math.max(0.4, otherGap - 0.36);
          other.gap = otherGap + 0.36;
        } else {
          me.gap = otherGap + 0.36;
          other.gap = Math.max(0.4, otherGap - 0.36);
        }
        syncSimTower();
        scope.firePositionWipe(idx + 1, j + 1, other.name, other.no);
      };

      scope.simNextLap = function () {
        if (!scope.ui.simMode) scope.toggleSim();
        simState.lap = simState.lap >= simState.totalLaps ? 1 : simState.lap + 1;
        simState.lapF = 0.02;
        scope.ui.lapRoll = true;
        $timeout(function () { scope.ui.lapRoll = false; }, 450);
        syncSimTower();
        if (simState.lap === simState.totalLaps) {
          scope.fireFinalLapWipe(simState.totalLaps);
        } else {
          scope.setTicker('LAP ' + simState.lap + ' OF ' + simState.totalLaps + ' — GREEN FLAG');
        }
      };

      scope.simFastestLap = function () {
        if (!scope.ui.simMode) scope.toggleSim();
        simState.flBest -= (0.4 + Math.random() * 1.8);
        scope.fireFastestLapWipe(simState.flBest, '#9 M. JÄGER', simState.lap);
      };

      scope.simFinish = function () {
        if (!scope.ui.simMode) scope.toggleSim();
        var idx = simState.field.findIndex(function (c) { return c.me; });
        scope.hud.finish = {
          pos: idx + 1,
          total: 20,
          driver: '#48 R. VOSS · SCINTILLA GT3',
          bestLap: scope.fmtLap(simState.flBest),
          totalTime: scope.fmtLap(1984.882),
          laps: simState.totalLaps
        };
        scope.hud.flag = 'cheq';
        scope.ui.finishShow = true;
      };

      // ---------- Listeners & Timers ----------
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!scope.ui.simMode) {
            applyLivePayload(data);
          }
        });
      });

      var mainTick = $interval(function () {
        initTrackMap();

        if (scope.ui.simMode) {
          simState.t += 0.1;
          var spd = 188 + Math.sin(simState.t * 0.35) * 42 + Math.sin(simState.t * 1.6) * 6;
          updateClusterState(spd / 3.6, null, null);
          simState.lapF = (simState.lapF + 0.0003) % 1;
          var curNode = Math.floor(simState.lapF * TOTAL_NODES);

          scope.hud.lapPct = Math.round(simState.lapF * 100);
          scope.hud.clockStr = scope.fmtClock(2538 + simState.t);
          setMapDot(scope.mapDots.me, simState.lapF, true);
          setMapDot(scope.mapDots.ahead, simState.lapF + 0.03, true);
          setMapDot(scope.mapDots.behind, simState.lapF - 0.03, true);

          var thr = Math.max(0, Math.min(100, Math.round(65 + Math.sin(simState.t * 0.7) * 45)));
          var brk = thr < 25 ? Math.round((25 - thr) * 3.5) : 0;
          scope.hud.pilot = {
            active: true,
            healthText: 'SIMULATED GOVERNOR',
            sectorName: getSectorName(curNode),
            node: curNode,
            zone: brk > 40 ? 'THRESHOLD BRAKE' : (brk > 5 ? 'TRAIL BRAKING' : 'FLAT OUT'),
            tactic: 'SLIPSTREAM DRAFT',
            lateralG: Math.abs(Math.sin(simState.t * 0.5) * 1.85),
            gripPct: Math.round(82 + Math.sin(simState.t * 0.9) * 14),
            apexKmh: 164,
            throttlePct: thr,
            brakePct: brk,
            steerPct: Math.round(50 + Math.sin(simState.t * 0.8) * 32)
          };
          updateDraftBar('draft', scope.hud.ahead.gap);
          return;
        }

        if (Date.now() - lastMessageTime > 1600) {
          scope.connected = false;
        }
        scope.refresh();
      }, 125);

      $timeout(function () {
        initTrackMap();
        scope.refresh();
      }, 100);

      scope.$on('$destroy', function () {
        $interval.cancel(mainTick);
      });
    }
  };
}]);