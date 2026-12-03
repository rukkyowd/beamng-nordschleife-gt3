/* global angular, bngApi */
/*
 * GT3 Live Timing - the player's race panel (v4).
 *
 * Position, gaps to the cars directly ahead and behind, last/best lap and the
 * three sector times, plus the running lap clock. Sits under the live strip.
 *
 * Data in: guihooks.trigger('GT3RaceState', payload)
 */
angular.module('beamng.apps').directive('gt3Timing', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Timing/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var DESIGN_H = 144;

      var hud = scope.hud = {
        feed: false, live: false,
        raceName: 'RACE 01', clock: DASH, remaining: null,
        flag: 'green', flagText: 'GREEN FLAG', localYellow: null, stripCls: '',
        me: null, ahead: null, behind: null,
        aheadGap: DASH, behindGap: DASH,
        liveDelta: '', liveDeltaCls: '',
        posDelta: '', posDeltaCls: '',
        total: 0, lap: null, laps: null,
        lastLap: DASH, bestLap: DASH, lapElapsed: DASH,
        sectors: [], sectorBest: [],
        fl: null,
        frame: {}
      };
      var FLAG_TEXT = { green: 'GREEN FLAG', yellow: 'YELLOW FLAG', red: 'RED FLAG', cheq: 'CHEQUERED', white: 'WHITE FLAG', blue: 'BLUE FLAG', grid: 'FORMATION' };

      /* ---------------------------------------------------------------- format */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return DASH;
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      function fmtSector(sec) {
        if (!isNum(sec) || sec <= 0) return DASH;
        var m = Math.floor(sec / 60);
        var s = sec - m * 60;
        return m > 0 ? m + ':' + (s < 10 ? '0' : '') + s.toFixed(3) : s.toFixed(3);
      }
      // Time in the reference lap at the same track fraction. The mission
      // samples the player's fastest lap every 0.5 s; linear interpolation
      // between samples is accurate enough for a live delta.
      function traceTimeAt(trace, frac) {
        if (!Array.isArray(trace) || trace.length < 2 || !isNum(frac)) return null;
        if (frac <= trace[0].f) return trace[0].t;
        for (var i = 1; i < trace.length; i++) {
          var b = trace[i], a = trace[i - 1];
          if (frac <= b.f) {
            var span = b.f - a.f;
            if (!(span > 0)) return b.t;
            return a.t + ((frac - a.f) / span) * (b.t - a.t);
          }
        }
        return trace[trace.length - 1].t;
      }
      function fmtSigned(sec, digits) {
        var a = Math.abs(sec).toFixed(digits);
        if (sec < 0) return '\u2212' + a;
        return '+' + a;
      }
      function fmtClock(sec) {
        if (!isNum(sec) || sec < 0) return DASH;
        sec = Math.floor(sec);
        return pad(Math.floor(sec / 3600), 2) + ':' + pad(Math.floor(sec % 3600 / 60), 2) + ':' + pad(sec % 60, 2);
      }
      function fmtGap(sec) {
        if (!isNum(sec)) return DASH;
        if (sec >= 60) {
          var m = Math.floor(sec / 60);
          return m + ':' + (sec - m * 60 < 10 ? '0' : '') + (sec - m * 60).toFixed(1);
        }
        // Broadcast precision: tenths once the gap is a full second, thousandths
        // only while cars are still nose-to-tail.
        return sec >= 1 ? sec.toFixed(1) : sec.toFixed(3);
      }
      scope.fmtLap = fmtLap;
      scope.fmtSector = fmtSector;

      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 400;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* ---------------------------------------------------------------- standings */
      var prev = {pos: null};
      var deltaTimer = null;
      var lastSectorSig = null;

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on copies of the rows, never on the payload itself. The
      // copy is an explicit projection of the fields this panel reads: a
      // generic for-in clone of every row costs several milliseconds per
      // broadcast on a slow machine, while a fixed shape stays flat.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          gap: c.gap, interval: c.interval, lap: c.lap, lapFrac: c.lapFrac,
          lastLap: c.lastLap, bestLap: c.bestLap, bestLapNo: c.bestLapNo,
          sectors: c.sectors, sectorBest: c.sectorBest, sectorCrossing: c.sectorCrossing,
          lapElapsed: c.lapElapsed, referenceTrace: c.referenceTrace,
          referenceLapNo: c.referenceLapNo, referenceLapTime: c.referenceLapTime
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

      /* ------------------------------------------------------- reference trace
         The publisher attaches the fastest-lap trace only when that reference
         lap changes and at least every 5 s, so hold the last one it sent and
         keep computing the live delta from it in between. Dropped when the
         monitored car changes or the session clock restarts. */
      var refTrace = null, refTraceKey = null, refTraceCar = null;
      function referenceTrace(row) {
        if (!row) return null;
        if (row.id !== refTraceCar) { refTraceCar = row.id; refTrace = null; refTraceKey = null; }
        // No reference lap published (new session, or the lap was reset): drop
        // the cached trace rather than measuring against the previous run.
        var key = (row.referenceLapNo || 0) + ':' + (row.referenceLapTime || 0);
        if (key === '0:0') { refTrace = null; refTraceKey = null; return null; }
        if (Array.isArray(row.referenceTrace) && row.referenceTrace.length > 1 && key !== refTraceKey) {
          refTrace = row.referenceTrace;
          refTraceKey = key;
        }
        return refTraceKey === key ? refTrace : null;
      }

      /* ------------------------------------------------------------ sector history
         Per-sector personal-best history, derived only from the sector
         crossings the publisher already sends (`sectorCrossing`). Kept in
         memory: the three most recent improvements per sector, dropped when
         the player changes or the session clock restarts. */
      var hist = {player: null, clock: null, entries: [[], [], []], seen: {}, seenOrder: [], version: 0};
      function resetHistory() {
        hist.entries = [[], [], []];
        hist.seen = {};
        hist.seenOrder = [];
        hist.version++;
      }
      function trackSectorHistory(me, sessionTime) {
        if (!me || me.id == null) return;
        if (hist.player !== me.id) { hist.player = me.id; resetHistory(); }
        if (isNum(sessionTime) && isNum(hist.clock) && sessionTime + 1 < hist.clock) resetHistory();
        if (isNum(sessionTime)) hist.clock = sessionTime;
        var cross = me.sectorCrossing;
        if (!cross || !isNum(cross.sector) || !isNum(cross.time) || cross.time <= 0) return;
        var idx = Math.floor(cross.sector) - 1;
        if (idx < 0 || idx > 2) return;
        var key = idx + ':' + (cross.lap != null ? cross.lap : '?') + ':' + cross.time.toFixed(3) +
          ':' + (isNum(cross.at) ? cross.at.toFixed(2) : '');
        if (hist.seen[key]) return;
        hist.seen[key] = true;
        hist.seenOrder.push(key);
        // Bounded dedupe set: an endurance session must not grow it forever.
        while (hist.seenOrder.length > 300) delete hist.seen[hist.seenOrder.shift()];
        // The first sector time is the baseline, not an improvement.
        if (!isNum(cross.previousBest)) return;
        var gain = cross.previousBest - cross.time;
        if (gain <= 0.0005) return;
        var list = hist.entries[idx];
        list.push({gain: gain, t: cross.time});
        while (list.length > 3) list.shift();
        hist.version++;
      }
      function sectorHistory(i) {
        var list = hist.entries[i] || [];
        if (!list.length) return {bars: [], title: ''};
        var bars = [], best = null, k;
        for (k = 0; k < list.length; k++) {
          if (best == null || list[k].t < best) best = list[k].t;
          // Bigger improvement, taller bar. Older improvements stay dim.
          bars.push({
            h: Math.max(3, Math.min(9, 3 + Math.round(list[k].gain * 6))),
            cls: k === list.length - 1 ? 'new' : ''
          });
        }
        var latest = list[list.length - 1];
        return {
          bars: bars,
          title: 'S' + (i + 1) + ' PB ' + fmtSector(best) + ' \u00B7 best ' +
            fmtSigned(-latest.gain, 3) + 's \u00B7 ' + list.length +
            (list.length === 1 ? ' improvement' : ' improvements')
        };
      }

      function applyStandings(data, playerId, field) {
        field = field || normField(data.standings);
        hud.total = isNum(data.session && data.session.cars) ? data.session.cars : field.length;
        var meIdx = -1;
        field.forEach(function (c, i) {
          c.index = i;
          c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId);
          if (c.isMe && meIdx < 0) meIdx = i;
        });
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        hud.ahead = meIdx > 0 ? field[meIdx - 1] : null;
        hud.behind = meIdx >= 0 && meIdx < field.length - 1 ? field[meIdx + 1] : null;

        function deltaTo(a, b) {
          if (!a || !b || !isNum(a.gap) || !isNum(b.gap)) return null;
          return Math.abs(b.gap - a.gap);
        }
        var aGap = hud.ahead && hud.me && isNum(hud.me.interval) ? hud.me.interval : deltaTo(hud.ahead, hud.me);
        hud.aheadGap = aGap == null ? DASH : fmtGap(aGap);
        var bGap = hud.me && hud.behind && isNum(hud.behind.interval) ? hud.behind.interval : deltaTo(hud.me, hud.behind);
        hud.behindGap = bGap == null ? DASH : fmtGap(bGap);

        if (hud.me) {
          hud.lastLap = fmtLap(hud.me.lastLap);
          hud.bestLap = fmtLap(hud.me.bestLap);
          hud.lapElapsed = isNum(hud.me.lapElapsed) ? fmtLap(hud.me.lapElapsed) : DASH;
          var refT = isNum(hud.me.lapElapsed) && hud.me.lapElapsed >= 3
            ? traceTimeAt(referenceTrace(hud.me), hud.me.lapFrac) : null;
          if (refT != null && Math.abs(hud.me.lapElapsed - refT) < 60) {
            var ld = hud.me.lapElapsed - refT;
            hud.liveDelta = fmtSigned(ld, 2);
            hud.liveDeltaCls = ld < -0.05 ? 'ahead' : (ld > 0.05 ? 'behind' : 'even');
          } else {
            hud.liveDelta = '';
            hud.liveDeltaCls = '';
          }
          var secs = Array.isArray(hud.me.sectors) ? hud.me.sectors : [];
          var best = Array.isArray(hud.me.sectorBest) ? hud.me.sectorBest : [];
          hud.hasSectors = [0, 1, 2].some(function (i) { return isNum(secs[i]) && secs[i] > 0; });
          trackSectorHistory(hud.me, data.session && data.session.sessionTime);
          // Best of the rest per sector in one pass instead of three scans.
          var otherBest = [Infinity, Infinity, Infinity];
          for (var ri = 0; ri < field.length; ri++) {
            var row = field[ri];
            if (row === hud.me || !row.sectorBest) continue;
            for (var si = 0; si < 3; si++) {
              var benchmark = row.sectorBest[si];
              if (isNum(benchmark) && benchmark > 0 && benchmark < otherBest[si]) otherBest[si] = benchmark;
            }
          }
          // The sector strip only changes when a split, a personal best, the
          // field best or the history does. Rebuild it then, not every 100 ms.
          var sectorSig = secs.join(',') + '|' + best.join(',') + '|' +
            otherBest.join(',') + '|' + hist.version;
          if (sectorSig !== lastSectorSig) {
            lastSectorSig = sectorSig;
            var histories = [sectorHistory(0), sectorHistory(1), sectorHistory(2)];
            hud.sectors = [0, 1, 2].map(function (i) {
              var diff = (isNum(secs[i]) && isNum(best[i])) ? secs[i] - best[i] : null;
              return {
                t: fmtSector(secs[i]),
                purple: isFinite(otherBest[i]) && isNum(secs[i]) && secs[i] < otherBest[i],
                best: diff != null && Math.abs(diff) < 0.0005,
                slow: diff != null && diff > 0.35,
                delta: diff == null ? '' : fmtSigned(diff, 2),
                deltaCls: diff == null ? '' : (diff < -0.0005 ? 'ahead' : (diff > 0.0005 ? 'behind' : 'even')),
                hist: histories[i].bars,
                histTitle: histories[i].title
              };
            });
          }

          var pos = meIdx + 1;
          if (prev.pos != null && pos !== prev.pos) {
            var gain = pos < prev.pos;
            hud.posDelta = (gain ? '\u25B2 ' : '\u25BC ') + Math.abs(pos - prev.pos);
            hud.posDeltaCls = gain ? 'up' : 'dn';
            $timeout.cancel(deltaTimer);
            deltaTimer = $timeout(function () { hud.posDelta = ''; hud.posDeltaCls = ''; }, 8000);
          }
          prev.pos = pos;
        } else {
          hud.lastLap = hud.bestLap = hud.lapElapsed = DASH;
          hud.liveDelta = ''; hud.liveDeltaCls = '';
          hud.sectors = [{t: DASH}, {t: DASH}, {t: DASH}];
          prev.pos = null;
        }
      }

      function applyFastestLap(data, field) {
        var fl = null;
        if (data.fastestLap && isNum(data.fastestLap.time)) {
          fl = data.fastestLap;
        } else {
          var best = null;
          field.forEach(function (c) { if (isNum(c.bestLap) && c.bestLap > 0 && (!best || c.bestLap < best.bestLap)) best = c; });
          if (best) fl = {id: best.id, time: best.bestLap, name: best.name, no: best.no, lap: best.bestLapNo};
        }
        hud.fl = fl;
      }

      /* ---------------------------------------------------------------- payload */
      var lastMessage = 0;
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var s = data.session || {};
            if (s.name && s.name !== hud.nameRaw) { hud.nameRaw = s.name; hud.raceName = String(s.name).toUpperCase(); }
            hud.clock = fmtClock(s.sessionTime);
            hud.remaining = isNum(s.remaining) ? fmtClock(s.remaining) : null;
            hud.lap = isNum(s.lap) ? s.lap : null;
            hud.laps = isNum(s.laps) ? s.laps : null;
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            hud.flag = (data.flags && data.flags.session) || (hud.live ? 'green' : (finished ? 'cheq' : 'green'));
            hud.localYellow = (data.flags && data.flags.local === true && isNum(data.flags.sector)) ? data.flags.sector : null;
            hud.stripCls = hud.localYellow ? 'local-yellow' : '';
            hud.flagText = hud.localYellow
              ? 'LOCAL YELLOW \u00B7 S' + hud.localYellow
              : (FLAG_TEXT[hud.flag] || String(hud.flag).toUpperCase());
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var field = normField(data.standings);
            applyStandings(data, playerId, field);
            applyFastestLap(data, field);
          } catch (e) {
            if (window.console) console.warn('[GT3Timing] payload error', e);
          }
        });
      });

      /* ---------------------------------------------------------------- watchdog */
      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false; prev.pos = null;
        }
        if (!hud.feed) wake();
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(updateFrame, 0);

      scope.$on('$destroy', function () {
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
      });
    }
  };
}]);
