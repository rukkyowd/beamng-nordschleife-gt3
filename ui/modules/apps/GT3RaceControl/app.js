/* global angular, bngApi, StreamsManager */
/*
 * GT3 Race Control v3 - broadcast HUD.
 *
 * Data in:
 *   GE Lua  -> guihooks.trigger('GT3RaceState', payload)   (see INTEGRATION.md for the contract)
 *   Streams -> electrics / engineInfo of the current vehicle (live cluster, needs no Lua)
 *
 * Every payload field is optional. A module with no data is hidden or shows an em dash.
 * Nothing in here throws on a missing field.
 */
angular.module('beamng.apps').directive('gt3RaceControl', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3RaceControl/app.html?v=2026-12-16-gp24h-01',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var VISIBLE_ROWS = 8;
      var ROW_H = 28;
      var NODE_COUNT = 1268;           // pathnodes in race.race.json
      var WIPE_MS = 2800;
      var TICKER_HOLD_MS = 9000;       // news holds, then returns to the flag line

      var hud = scope.hud = {
        feed: false,                   // GT3RaceState arriving
        live: false,
        trackName: 'NORDSCHLEIFE 24H', series: 'GT3', raceName: 'RACE 01',
        lap: null, laps: null, lapFrac: null, lapRoll: false, clock: DASH,
        flag: 'green',
        field: [], total: 0, moreCars: 0,
        me: null, ahead: null, behind: null,
        aheadGap: DASH, behindGap: DASH, posDelta: '', posDeltaCls: '',
        fl: null, flHot: false,
        ticker: '',
        dots: [], ticks: [],
        draft: null,
        cluster: {speed: DASH, rpm: DASH, gear: DASH, rpmPct: 0, lights: [0, 0, 0, 0, 0, 0, 0, 0], gearPulse: false, hasData: false},
        frame: {},
        wipes: [], finish: null, intro: null,
        pilotOpen: false, pilot: null, vehicles: [], selected: null, autoFollow: true, enabled: true, bridgeError: null
      };

      /* ------------------------------------------------------------------ formatting */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return '--:--.---';
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      function fmtClock(sec) {
        if (!isNum(sec) || sec < 0) return DASH;
        sec = Math.floor(sec);
        return pad(Math.floor(sec / 3600), 2) + ':' + pad(Math.floor(sec % 3600 / 60), 2) + ':' + pad(sec % 60, 2);
      }
      function fmtGapSec(g) {
        if (!isNum(g)) return DASH;
        if (g >= 60) { var m = Math.floor(g / 60); return m + ':' + (g - m * 60 < 10 ? '0' : '') + (g - m * 60).toFixed(1); }
        return g >= 1 ? g.toFixed(1) : g.toFixed(3);
      }
      scope.fmtLap = fmtLap;
      scope.gapText = function (c, i) {
        if (i === 0) return 'LEADER';
        if (c.gapLabel) return c.gapLabel;
        return isNum(c.gap) ? '+' + fmtGapSec(c.gap) : DASH;
      };
      function carName(c) { return c ? (c.name || ('CAR ' + (c.no != null ? c.no : c.id))) : DASH; }
      function carTag(c) { return c ? (c.no != null ? '#' + c.no + ' ' : '') + carName(c) : ''; }

      /* ------------------------------------------------------------------ frame scaling (design = 1080p) */
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || window.innerHeight || 1080;
        var w = el.clientWidth || window.innerWidth || 1920;
        var s = Math.max(0.55, Math.min(2.2, h / 1080));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* ------------------------------------------------------------------ wipes / finish / intro */
      var wipeSeq = 0, wipeQueue = [], wipeBusy = false;
      function nextWipe() {
        if (wipeBusy || !wipeQueue.length) return;
        wipeBusy = true;
        var w = wipeQueue.shift();
        w.seq = ++wipeSeq;
        hud.wipes = [w];
        $timeout(function () {
          hud.wipes = [];
          $timeout(function () { wipeBusy = false; nextWipe(); }, 120);
        }, WIPE_MS);
      }
      function wipe(w) {
        if (wipeQueue.length >= 3) wipeQueue.shift();
        wipeQueue.push(w);
        nextWipe();
      }
      var finishTimer = null;
      function showFinish(data) {
        hud.finish = data;
        $timeout.cancel(finishTimer);
        finishTimer = $timeout(function () { hud.finish = null; }, 20000);
      }
      scope.dismissFinish = function () { $timeout.cancel(finishTimer); hud.finish = null; };
      var introTimer = null;
      function playIntro(session) {
        hud.intro = {
          kicker: 'RACE CONTROL \u00B7 LIVE',
          title: hud.trackName,
          sub: [hud.series, hud.raceName, isNum(hud.laps) ? hud.laps + ' LAPS' : null, hud.total > 1 ? hud.total + ' CARS' : null]
            .filter(Boolean).join(' \u00B7 '),
          num: pad(String(hud.raceName).replace(/\D+/g, '') || '1', 2)
        };
        $timeout.cancel(introTimer);
        introTimer = $timeout(function () { hud.intro = null; }, 3400);
      }
      scope.replayIntro = function () { playIntro(); };

      /* ------------------------------------------------------------------ map */
      var pathEl = null, pathLen = 0;
      function ensurePath() {
        if (pathEl && pathLen) return true;
        pathEl = element[0].querySelector('.gt3-trackpath');
        if (!pathEl || !pathEl.getTotalLength) return false;
        try { pathLen = pathEl.getTotalLength(); } catch (e) { pathLen = 0; }
        return pathLen > 0;
      }
      function pointAt(frac) {
        var f = ((frac % 1) + 1) % 1;
        var p = pathEl.getPointAtLength(f * pathLen);
        return {x: +p.x.toFixed(2), y: +p.y.toFixed(2)};
      }
      function carFrac(c, nodeCount) {
        if (!c) return null;
        if (isNum(c.lapFrac)) return c.lapFrac;
        if (isNum(c.node)) return c.node / nodeCount;
        if (isNum(c.progress)) return (c.progress % nodeCount) / nodeCount;
        return null;
      }
      function buildTicks(fracs) {
        if (!ensurePath()) return;
        hud.ticks = (fracs || [0, 1 / 3, 2 / 3]).map(function (f, i) {
          var p = pointAt(f); return {x: p.x, y: p.y, r: i === 0 ? 2.4 : 1.4};
        });
      }
      function updateMap(nodeCount) {
        if (!ensurePath()) return;
        if (!hud.ticks.length) buildTicks();
        var dots = [];
        var meId = hud.me && hud.me.id, aId = hud.ahead && hud.ahead.id, bId = hud.behind && hud.behind.id;
        hud.field.forEach(function (c) {
          var f = carFrac(c, nodeCount);
          if (f == null) return;
          var p = pointAt(f);
          var cls = c.id === meId ? 'me' : c.id === aId ? 'ahead' : c.id === bId ? 'behind' : 'other';
          dots.push({id: c.id, x: p.x, y: p.y, cls: cls});
        });
        dots.sort(function (a, b) { return (a.cls === 'me') - (b.cls === 'me'); });   // player on top
        hud.dots = dots;
        hud.meDot = dots.filter(function (d) { return d.cls === 'me'; })[0] || null;
        var mf = carFrac(hud.me, nodeCount);
        hud.lapFrac = mf;
      }

      /* ------------------------------------------------------------------ payload handling */
      var prev = {pos: null, order: null, lap: null, flag: null, flTime: null, finished: false, state: null,
                  eventKey: null, lastPosWipe: 0, hadFeed: false};
      var deltaTimer = null, flTimer = null, tickerTimer = null;

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on shallow copies of the rows, never on the payload itself.
      // Rows are copied so the tower/map/timing can annotate them without the
      // shared broadcast being modified. Project only the fields this app
      // reads: a generic clone of every row costs milliseconds per broadcast.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          gap: c.gap, interval: c.interval, lap: c.lap, lapFrac: c.lapFrac, node: c.node,
          lastLap: c.lastLap, bestLap: c.bestLap, bestLapNo: c.bestLapNo,
          speed: c.speed, totalTime: c.totalTime, finished: c.finished,
          inPit: c.inPit, blueFlag: c.blueFlag
        };
      }
      function normField(list) {
        var arr = Array.isArray(list) ? list : Object.keys(list || {}).map(function (k) { return list[k]; });
        var out = [];
        for (var i = 0; i < arr.length; i++) {
          var c = arr[i];
          if (!c || c.id == null) continue;
          out.push(copyRow(c));
        }
        out.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });
        return out;
      }

      function applyStandings(data, playerId) {
        var field = normField(data.standings);
        hud.total = isNum(data.session && data.session.cars) ? data.session.cars : field.length;
        var meIdx = -1;
        field.forEach(function (c, i) { c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId); if (c.isMe && meIdx < 0) meIdx = i; });

        // visible window: leader + block around the player (or the top of the order when no player)
        var slots = {}, n = field.length;
        if (n <= VISIBLE_ROWS) { field.forEach(function (c, i) { slots[c.id] = i; }); }
        else if (meIdx < 0 || meIdx < VISIBLE_ROWS) { field.slice(0, VISIBLE_ROWS).forEach(function (c, i) { slots[c.id] = i; }); }
        else {
          slots[field[0].id] = 0;
          var start = Math.max(1, Math.min(meIdx - 3, n - (VISIBLE_ROWS - 1)));
          for (var k = 0; k < VISIBLE_ROWS - 1; k++) slots[field[start + k].id] = k + 1;
        }
        field.forEach(function (c, i) {
          c.index = i;
          c.slot = slots[c.id] != null ? slots[c.id] : -1;
          c.top = c.slot >= 0 ? c.slot * ROW_H : VISIBLE_ROWS * ROW_H + 20;
        });
        hud.field = field;
        hud.moreCars = Math.max(0, hud.total - Math.min(n, VISIBLE_ROWS));
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        hud.ahead = meIdx > 0 ? field[meIdx - 1] : null;
        hud.behind = meIdx >= 0 && meIdx < n - 1 ? field[meIdx + 1] : null;
        hud.aheadGap = hud.me && hud.ahead && isNum(hud.me.interval) ? fmtGapSec(hud.me.interval) : (hud.me && hud.ahead && isNum(hud.me.gap) && isNum(hud.ahead.gap) ? fmtGapSec(Math.max(0, hud.me.gap - hud.ahead.gap)) : DASH);
        hud.behindGap = hud.me && hud.behind && isNum(hud.behind.interval) ? fmtGapSec(hud.behind.interval) : (hud.me && hud.behind && isNum(hud.me.gap) && isNum(hud.behind.gap) ? fmtGapSec(Math.max(0, hud.behind.gap - hud.me.gap)) : DASH);
        return field;
      }

      function detectPosition(field, live) {
        if (!hud.me) { prev.pos = null; prev.order = field.map(function (c) { return c.id; }); return; }
        var pos = hud.me.index + 1;
        var order = field.map(function (c) { return c.id; });
        if (prev.pos != null && pos !== prev.pos && prev.order) {
          var gain = pos < prev.pos, oldIdx = prev.pos - 1, newIdx = pos - 1;
          var crossed = gain ? prev.order.slice(newIdx, oldIdx) : prev.order.slice(oldIdx + 1, newIdx + 1);
          var other = null;
          field.forEach(function (c) { if (!other && crossed.indexOf(c.id) >= 0) other = c; });
          var delta = Math.abs(pos - prev.pos);
          hud.posDelta = (gain ? '\u25B2 ' : '\u25BC ') + delta;
          hud.posDeltaCls = gain ? 'up' : 'dn';
          $timeout.cancel(deltaTimer);
          deltaTimer = $timeout(function () { hud.posDelta = ''; hud.posDeltaCls = ''; }, 4500);
          hud.me.flash = true;
          var meRef = hud.me;
          $timeout(function () { meRef.flash = false; }, 800);
          var now = Date.now();
          if (live && now - prev.lastPosWipe > 2500) {
            prev.lastPosWipe = now;
            wipe({kind: 'pos', oldPos: prev.pos, newPos: pos, gain: gain,
                  verdict: gain ? 'GAINED' : 'LOST',
                  sub: other ? carTag(other).toUpperCase() + (gain ? ' PASSED' : ' PASSED YOU') : ''});
          }
        }
        prev.pos = pos;
        prev.order = order;
      }

      function applyFastestLap(data, field, live) {
        var fl = null;
        if (data.fastestLap && isNum(data.fastestLap.time)) {
          var who = null;
          field.forEach(function (c) { if (c.id === data.fastestLap.id) who = c; });
          fl = {id: data.fastestLap.id, time: data.fastestLap.time, who: data.fastestLap.name ? ((data.fastestLap.no != null ? '#' + data.fastestLap.no + ' ' : '') + data.fastestLap.name) : carTag(who),
                lap: data.fastestLap.lap};
        } else {
          var best = null;
          field.forEach(function (c) { if (isNum(c.bestLap) && c.bestLap > 0 && (!best || c.bestLap < best.bestLap)) best = c; });
          if (best) fl = {id: best.id, time: best.bestLap, who: carTag(best), lap: best.bestLapNo};
        }
        if (fl) {
          fl.who = String(fl.who || '').toUpperCase();
          if (prev.flTime != null && fl.time < prev.flTime - 0.0005 && live) {
            hud.flHot = true;
            $timeout.cancel(flTimer);
            flTimer = $timeout(function () { hud.flHot = false; }, 2600);
            wipe({kind: 'fl', time: fmtLap(fl.time), who: fl.who, sub: 'SESSION BEST' + (isNum(fl.lap) ? ' \u00B7 LAP ' + fl.lap : '')});
          }
          prev.flTime = fl.time;
        }
        hud.fl = fl;
      }

      function applyEvents(data) {
        var ev = Array.isArray(data.events) ? data.events : [];
        if (!ev.length) return;
        var last = ev[ev.length - 1];
        var key = last.key != null && last.key !== ''
          ? 'k:' + String(last.key)
          : ((last.t != null ? last.t : '') + '|' + (last.text || last.type || ''));
        if (key !== prev.eventKey) {
          prev.eventKey = key;
          setTicker(last.text || last.type || '');
        }
      }

      /* ticker: broadcast the newest event, then fall back to the live flag */
      function tickerDefault() {
        if (hud.flag === 'yellow') return 'YELLOW FLAG \u2014 CAUTION ON TRACK';
        if (hud.flag === 'red') return 'RED FLAG \u2014 SESSION STOPPED';
        if (hud.flag === 'cheq') return 'SESSION COMPLETE \u2014 RESULTS PROVISIONAL';
        if (hud.live) return 'GREEN FLAG \u2014 RACING';
        return 'FORMATION \u2014 AWAITING GREEN FLAG';
      }

      function setTicker(text) {
        if (!text) return;
        hud.ticker = String(text).toUpperCase();
        $timeout.cancel(tickerTimer);
        tickerTimer = $timeout(function () { hud.ticker = tickerDefault(); }, TICKER_HOLD_MS);
      }

      // Explicit null checks: 0 is a valid published time and must not fall through.
      function finishTimeOf(data, s, me) {
        if (s.finishTime != null) return s.finishTime;
        if (data.player && data.player.totalTime != null) return data.player.totalTime;
        if (s.sessionTime != null) return s.sessionTime;
        if (me && me.totalTime != null) return me.totalTime;
        return null;
      }

      function applySession(data, field) {
        var s = data.session || {};
        if (s.track) hud.trackName = String(s.track).toUpperCase();
        if (s.series) hud.series = String(s.series).toUpperCase();
        if (s.name) hud.raceName = String(s.name).toUpperCase();
        var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
        var state = s.state || (finished ? 'finished' : (s.green === false ? 'grid' : 'racing'));
        var live = state === 'racing';
        var lap = isNum(s.lap) ? s.lap : null, laps = isNum(s.laps) ? s.laps : null;
        hud.laps = laps;
        if (lap !== hud.lap) {
          hud.lap = lap; hud.lapRoll = false;
          $timeout(function () { hud.lapRoll = true; }, 0);
        }
        hud.clock = fmtClock(s.sessionTime);
        hud.live = live;

        // intro: grid -> racing, or first sight of a young race
        if (!prev.hadFeed ? (live && isNum(s.sessionTime) && s.sessionTime < 15) : (prev.state === 'grid' && live)) playIntro(s);

        // flags
        var flag = (data.flags && data.flags.session) || (finished ? 'cheq' : (live ? 'green' : null));
        var flagChanged = !!(flag && flag !== prev.flag);
        if (flagChanged) {
          var f = data.flags || {};
          if (flag === 'yellow') wipe({kind: 'flag', color: 'yellow', tag: 'YELLOW FLAG', main: f.sector != null ? 'SECTOR ' + f.sector : 'CAUTION', sub: String(f.text || 'INCIDENT ON TRACK').toUpperCase()});
          else if (flag === 'red') wipe({kind: 'flag', color: 'red', tag: 'RED FLAG', main: 'SESSION STOPPED', sub: String(f.text || 'RETURN TO PITS').toUpperCase()});
          else if (flag === 'green' && prev.flag != null && prev.flag !== 'green' && prev.flag !== 'cheq') wipe({kind: 'flag', color: 'green', tag: 'GREEN FLAG', main: 'TRACK CLEAR', sub: 'RACING RESUMES'});
          prev.flag = flag;
        }
        hud.flag = flag || 'green';
        if (flagChanged) setTicker(tickerDefault());

        // final lap wipe
        if (live && laps && lap === laps && prev.lap != null && lap > prev.lap && laps > 1) {
          wipe({kind: 'final', tag: 'LAP ' + laps + ' / ' + laps});
          setTicker('FINAL LAP \u2014 PUSH TO THE LINE');
        } else if (live && lap != null && prev.lap != null && lap > prev.lap && !(laps && lap === laps)) {
          setTicker('LAP ' + lap + (laps ? ' OF ' + laps : '') + ' \u2014 ' + (hud.flag === 'yellow' ? 'YELLOW' : 'GREEN'));
        }
        prev.lap = lap;

        // finish card
        if (finished && !prev.finished) {
          var me = hud.me;
          showFinish({
            pos: me ? me.index + 1 : null, total: hud.total || null,
            driver: me ? carTag(me).toUpperCase() : '',
            best: me && isNum(me.bestLap) ? fmtLap(me.bestLap) : (hud.fl ? fmtLap(hud.fl.time) : fmtLap(null)),
            totalTime: fmtLap(finishTimeOf(data, s, me)),
            laps: laps != null ? laps : (lap != null ? lap : DASH),
            sub: hud.trackName + ' \u00B7 ' + hud.raceName + ' \u00B7 ' + hud.series
          });
        }
        if (!finished && prev.finished) hud.finish = null;
        prev.finished = finished;
        prev.state = state;
        return live;
      }

      function applyDraft(data) {
        var d = data.player && data.player.draft;
        if (!d || !d.state) { hud.draft = null; return; }
        var st = String(d.state).toLowerCase();
        var seg = isNum(d.level) ? Math.round(Math.max(0, Math.min(1, d.level)) * 14) : (st === 'slipstream' ? 14 : st === 'approaching' ? 7 : 2);
        hud.draft = {label: st.toUpperCase(), full: st === 'slipstream', gap: isNum(d.gap) ? d.gap.toFixed(1) + 's' : '', bars: [], seg: seg};
        for (var i = 0; i < 14; i++) hud.draft.bars.push(i < seg);
      }

      /* AI pilot diagnostics (kept from v2: the governor's own view of the focused AI car) */
      function applyPilot(data) {
        var list = Array.isArray(data.vehicles) ? data.vehicles : Object.keys(data.vehicles || {}).map(function (k) { return data.vehicles[k]; });
        hud.vehicles = list.filter(function (v) { return v && v.competing !== false && (v.aiControlled === true || !v.isPlayer); });
        hud.enabled = data.enabled !== false;
        hud.bridgeError = data.bridgeError || null;
        var cur = hud.vehicles.filter(function (v) { return v.id === hud.selected; })[0];
        if (hud.autoFollow || !cur) {
          cur = hud.vehicles.filter(function (v) { return v.id === data.focusedVehicleId; })[0] || hud.vehicles[0];
        }
        hud.pilot = cur || null;
        hud.selected = cur ? cur.id : null;
      }

      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var nodeCount = (data.session && data.session.nodeCount) || NODE_COUNT;
            var field = applyStandings(data, playerId);
            var live = applySession(data, field);
            detectPosition(field, live);
            applyFastestLap(data, field, live);
            applyEvents(data);
            applyDraft(data);
            applyPilot(data);
            if (data.session && data.session.sectorFracs && !hud.ticksFromPayload) { hud.ticksFromPayload = true; buildTicks(data.session.sectorFracs); }
            updateMap(nodeCount);
            if (!hud.ticker) hud.ticker = tickerDefault();
            prev.hadFeed = true;
          } catch (e) {
            // never let a malformed payload kill the HUD
            if (window.console) console.warn('[GT3RaceControl] payload error', e);
          }
        });
      });

      /* ------------------------------------------------------------------ live cluster (native streams, no Lua needed) */
      var lastRpmShown = -1, lastSpeedShown = -1, lastGear = null;
      var haveStreams = typeof StreamsManager !== 'undefined' && StreamsManager && StreamsManager.add;
      if (haveStreams) StreamsManager.add(['electrics', 'engineInfo']);
      scope.$on('streamsUpdate', function (_, streams) {
        var e = streams && streams.electrics;
        if (!e) return;
        var spd = isNum(e.wheelspeed) ? Math.abs(e.wheelspeed) * 3.6 : (isNum(e.airspeed) ? e.airspeed * 3.6 : null);
        var rpm = isNum(e.rpmTacho) ? e.rpmTacho : (isNum(e.rpm) ? e.rpm : null);
        var info = streams.engineInfo;
        var maxRpm = (info && isNum(info[1]) && info[1] > 2000) ? info[1] : (isNum(e.maxrpm) && e.maxrpm > 2000 ? e.maxrpm : 8400);
        var gear = isNum(e.gearIndex) ? e.gearIndex : (isNum(e.gear) ? e.gear : (typeof e.gear === 'string' ? e.gear : null));
        var spdR = spd == null ? null : Math.round(spd);
        var rpmR = rpm == null ? null : Math.round(rpm / 10) * 10;
        if (spdR === lastSpeedShown && rpmR === lastRpmShown && gear === lastGear) return;
        scope.$evalAsync(function () {
          var c = hud.cluster;
          c.hasData = true;
          c.speed = spdR == null ? DASH : spdR;
          c.rpm = rpmR == null ? DASH : rpmR;
          var lo = maxRpm * 0.70;
          var frac = rpm == null ? 0 : Math.max(0, Math.min(1, (rpm - lo) / (maxRpm * 0.97 - lo)));
          c.rpmPct = Math.max(3, Math.round(Math.max(0, Math.min(1, rpm == null ? 0 : rpm / maxRpm)) * 100));
          var lit = Math.round(frac * 8);
          for (var i = 0; i < 8; i++) c.lights[i] = i < lit ? (i >= 7 ? 3 : i >= 5 ? 2 : 1) : 0;
          if (gear !== lastGear) {
            c.gear = typeof gear === 'number' ? (gear < 0 ? 'R' : gear === 0 ? 'N' : gear) : (gear == null ? DASH : String(gear).toUpperCase());
            c.gearPulse = false; $timeout(function () { c.gearPulse = true; }, 0);
          }
        });
        lastSpeedShown = spdR; lastRpmShown = rpmR; lastGear = gear;
      });

      /* ------------------------------------------------------------------ pilot panel actions */
      var pilotTelemetryClient = 'GT3RaceControl:' + ((element[0] && element[0].id) || Math.random().toString(36).slice(2));
      function requestPilotTelemetry(enabled) {
        if (!bngApi || !bngApi.engineLua) return;
        bngApi.engineLua('if extensions.gt3RaceControl and extensions.gt3RaceControl.setPilotTelemetryClient then extensions.gt3RaceControl.setPilotTelemetryClient(' +
          JSON.stringify(pilotTelemetryClient) + ',' + (enabled ? 'true' : 'false') + ') end');
      }
      scope.togglePilot = function () {
        hud.pilotOpen = !hud.pilotOpen;
        requestPilotTelemetry(hud.pilotOpen);
      };
      scope.selectPilot = function (id) {
        hud.autoFollow = false; hud.selected = id;
        hud.pilot = hud.vehicles.filter(function (v) { return v.id === id; })[0] || null;
      };
      scope.zone = function (plan) {
        var native = {braking: 'BRAKING', coasting: 'COASTING', partial_throttle: 'PARTIAL THROTTLE'};
        if (plan && native[plan.zone]) return native[plan.zone];
        var labels = {flat_out: 'FLAT OUT', lift: 'SWEEPER (AERO LIFT)', trail_brake: 'TRAIL BRAKING', threshold_brake: 'THRESHOLD BRAKE'};
        if (plan && plan.reason === 'traffic_closing') return 'TRAFFIC LIFT';
        return plan ? labels[plan.zone] || plan.zone : 'STAGING / AWAITING TELEMETRY';
      };
      scope.tactic = function (plan) {
        var native = {racing_line: 'RACING LINE', hold_lane: 'SIDE-BY-SIDE', hold_lane_clearance: 'CLEARING OVERLAP', cover_inside: 'DEFENDING INSIDE', return_line: 'RETURNING TO LINE'};
        if (plan && native[plan.racecraft]) return native[plan.racecraft];
        var labels = {free: 'CLEAN AIR', draft: 'SLIPSTREAM DRAFT', pass_prepare: 'PASS PREPARATION', dive_inside: 'INSIDE OVERLAP', cutback: 'CUTBACK', concede: 'CONCEDING', blue_flag: 'BLUE FLAG - HOLD LINE', hazard_avoid: 'AVOIDING HAZARD', hazard_stop: 'HAZARD AHEAD', spin_hold: 'SPIN - BRAKE HOLD', rejoin_wait: 'WAITING FOR SAFE REJOIN', rejoining: 'REJOINING', corridor_blocked: 'NO SAFE CORRIDOR', traffic_unknown: 'TRAFFIC DATA STALE', side_by_side: 'SIDE-BY-SIDE', defend: 'DEFENDING', follow: 'FOLLOWING'};
        return plan ? labels[plan.racecraft] || plan.racecraft : 'CLEAN AIR';
      };
      scope.pct = function (v) { return isNum(v) ? Math.round(v * 100) : 0; };
      scope.steerPct = function (v) { return isNum(v) ? Math.max(0, Math.min(100, v * 50 + 50)) : 50; };
      scope.num = function (v, d) { return isNum(v) ? v.toFixed(d || 0) : DASH; };
      scope.kmh = function (ms) { return isNum(ms) ? Math.round(ms * 3.6) : DASH; };
      scope.pilotReload = function () {
        bngApi.engineLua("if extensions.gt3RaceControl and extensions.gt3RaceControl.setEnabled then extensions.gt3RaceControl.setEnabled(true) end");
      };

      /* ------------------------------------------------------------------ feed watchdog + lifecycle */
      var lastMessage = 0;
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false; hud.dots = []; hud.pilot = null;
          prev.hadFeed = false; prev.pos = null; prev.order = null; prev.lap = null; prev.flag = null; prev.state = null;
        }
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(function () { updateFrame(); buildTicks(); }, 0);

      scope.$on('$destroy', function () {
        requestPilotTelemetry(false);
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
        $timeout.cancel(tickerTimer);
        if (haveStreams && StreamsManager.remove) StreamsManager.remove(['electrics', 'engineInfo']);
      });
    }
  };
}]);
