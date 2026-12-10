/* global angular, bngApi */
/*
 * GT3 Leaderboard - broadcast timing board (v4).
 *
 * Data in: guihooks.trigger('GT3RaceState', payload)
 *   standings[] { id, pos, no, name, gap, interval, lap, lastLap, bestLap, bestLapNo, isPlayer }
 *   session    { track, series, name, lap, laps, sessionTime, state, cars, nodeCount }
 *   flags      { session: 'green'|'yellow'|'red'|'cheq' }
 *
 * Layout follows the CMRT/ACC broadcast convention:
 *   POS | DRIVER | INT (to car ahead) | LAST | GAP (to leader) | BEST
 * Position changes stay visible for 40 s, and on every completed lap the
 * arrows switch to the change since the start of the race.
 * Every field is optional - a row with no timing data prints an em dash.
 */
angular.module('beamng.apps').directive('gt3Leaderboard', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Leaderboard/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var MAX_ROWS = 10;
      var ROW_H = 22;
      var DELTA_MS = 40000;      // CMRT keeps the position-change marker 40 s

      var hud = scope.hud = {
        feed: false, live: false,
        track: 'NORDSCHLEIFE', series: 'GT3', raceName: 'RACE 01',
        lap: null, laps: null,
        clock: DASH, cars: 0, flag: 'green', flagText: 'GREEN FLAG', localYellow: null,
        rows: [], moreCars: 0, me: null, leader: null,
        frame: {}
      };

      /* ---------------------------------------------------------------- format */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function pad(n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; }
      // Lap times repeat across broadcasts while a driver is on the same lap,
      // so cache the formatted text instead of re-running toFixed six times a
      // second for every car.
      var lapText = {}, lapTextCount = 0;
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return DASH;
        var cached = lapText[sec];
        if (cached !== undefined) return cached;
        var m = Math.floor(sec / 60), s = sec - m * 60;
        var text = m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
        if (lapTextCount > 512) { lapText = {}; lapTextCount = 0; }
        lapText[sec] = text; lapTextCount++;
        return text;
      }
      function fmtGap(sec) {
        if (!isNum(sec)) return DASH;
        if (sec >= 60) {
          var m = Math.floor(sec / 60);
          return m + ':' + (sec - m * 60 < 10 ? '0' : '') + (sec - m * 60).toFixed(1);
        }
        // Tenths from a full second, thousandths for close combat.
        return '+' + (sec >= 1 ? sec.toFixed(1) : sec.toFixed(3));
      }
      function fmtClock(sec) {
        if (!isNum(sec) || sec < 0) return DASH;
        sec = Math.floor(sec);
        return pad(Math.floor(sec / 3600), 2) + ':' + pad(Math.floor(sec % 3600 / 60), 2) + ':' + pad(sec % 60, 2);
      }
      scope.fmtLap = fmtLap;

      var FLAG_TEXT = { green: 'GREEN FLAG', yellow: 'YELLOW FLAG', red: 'RED FLAG', cheq: 'CHEQUERED', white: 'WHITE FLAG', blue: 'BLUE FLAG', grid: 'GRID' };

      /* ---------------------------------------------------------------- frame */
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || 314;
        var w = el.clientWidth || 420;
        var s = Math.max(0.4, Math.min(2.5, h / 314));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* ---------------------------------------------------------------- state */
      var prev = { pos: {}, order: [], lap: null, flag: null, startPos: null, lastLapNo: {} };
      // Transient row decoration must live OUTSIDE the row: rows are copies that
      // are rebuilt on every payload, so anything written onto a row is gone
      // 100 ms later. Keep it per car id with an expiry instead.
      var deltaState = {};   // id -> {text, cls, until}
      var flashState = {};   // id -> until

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on copies of the rows, never on the payload itself. The
      // copy projects only the fields this board reads: a generic clone of
      // every row costs milliseconds per broadcast on a slow machine.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          gap: c.gap, interval: c.interval, lap: c.lap,
          lastLap: c.lastLap, bestLap: c.bestLap, bestLapNo: c.bestLapNo,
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

      function markDelta(id, delta) {
        if (!delta) return;
        deltaState[id] = {
          text: (delta > 0 ? '\u25B2' : '\u25BC') + Math.abs(delta),
          cls: delta > 0 ? 'gained' : 'lost',
          until: Date.now() + DELTA_MS
        };
      }

      // paint the surviving markers onto a freshly copied field
      function applyTransient(field) {
        var now = Date.now();
        field.forEach(function (c) {
          var d = deltaState[c.id];
          if (d && d.until > now) { c.delta = d.text; c.deltaCls = d.cls; }
          else if (d) delete deltaState[c.id];
          var f = flashState[c.id];
          if (f && f > now) c.flash = true;
          else if (f) delete flashState[c.id];
        });
      }

      function applyStandings(data, playerId) {
        var field = normField(data.standings);
        var n = field.length;
        var leaderLap = n ? (isNum(field[0].lap) ? field[0].lap : 0) : 0;

        // best lap of the field -> purple, like the CMRT board. Collected in
        // the same pass that formats the rows.
        var fieldBest = null;
        field.forEach(function (c) {
          if (isNum(c.bestLap) && c.bestLap > 0 && (!fieldBest || c.bestLap < fieldBest)) fieldBest = c.bestLap;
        });
        field.forEach(function (c, i) {
          c.index = i;
          c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId);
          c.lapDeficit = isNum(c.lap) && leaderLap - c.lap > 0 ? leaderLap - c.lap : 0;
          c.intText = i === 0 ? DASH : (c.lapDeficit ? c.lapDeficit + 'L' : fmtGap(c.interval));
          c.gapText = i === 0 ? DASH : (c.lapDeficit ? c.lapDeficit + 'L' : fmtGap(c.gap));
          c.lastText = fmtLap(c.lastLap);
          c.bestText = fmtLap(c.bestLap);
          c.bestIsField = fieldBest != null && isNum(c.bestLap) && Math.abs(c.bestLap - fieldBest) < 0.0005;
        });

        // position-change arrows: 40 s marker during a lap, race delta on lap change
        var lapChanged = isNum(hud.lap) && prev.lap != null && isNum(data.session && data.session.lap) && data.session.lap !== prev.lap;
        if (!prev.startPos && n) {
          prev.startPos = {};
          field.forEach(function (c) { prev.startPos[c.id] = c.index + 1; });
        }
        field.forEach(function (c) {
          c.pos = c.index + 1;
          if (lapChanged) {
            if (prev.startPos && prev.startPos[c.id] != null) markDelta(c.id, prev.startPos[c.id] - c.pos);
          } else if (prev.pos[c.id] != null && prev.pos[c.id] !== c.pos) {
            markDelta(c.id, prev.pos[c.id] - c.pos);
            flashState[c.id] = Date.now() + 900;
          }
        });
        prev.pos = {};
        field.forEach(function (c) { prev.pos[c.id] = c.pos; });
        applyTransient(field);

        // window: leader pinned + a block around the player, like a TV tower
        var meIdx = -1;
        field.forEach(function (c, i) { if (c.isMe && meIdx < 0) meIdx = i; });
        var slots = {};
        if (n <= MAX_ROWS) {
          field.forEach(function (c, i) { slots[c.id] = i; });
        } else if (meIdx < 0 || meIdx < MAX_ROWS) {
          field.slice(0, MAX_ROWS).forEach(function (c, i) { slots[c.id] = i; });
        } else {
          slots[field[0].id] = 0;
          var start = Math.max(1, Math.min(meIdx - 4, n - (MAX_ROWS - 1)));
          for (var k = 0; k < MAX_ROWS - 1; k++) slots[field[start + k].id] = k + 1;
        }
        field.forEach(function (c) {
          c.slot = slots[c.id] != null ? slots[c.id] : -1;
          c.top = c.slot >= 0 ? c.slot * ROW_H : MAX_ROWS * ROW_H + 30;
        });

        hud.rows = field;
        hud.cars = isNum(data.session && data.session.cars) ? data.session.cars : n;
        hud.moreCars = Math.max(0, hud.cars - Math.min(n, MAX_ROWS));
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        hud.leader = field[0] || null;
        hud.bodyH = Math.min(Math.max(n, 1), MAX_ROWS) * ROW_H;
        hud.designH = 94 + hud.bodyH;      // head 30 + sub 22 + colhead 20 + foot 22
        return field;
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
            // These are constant for the session; upper-casing them on every
            // broadcast only allocates garbage.
            if (s.track && s.track !== hud.trackRaw) { hud.trackRaw = s.track; hud.track = String(s.track).toUpperCase(); }
            if (s.series && s.series !== hud.seriesRaw) { hud.seriesRaw = s.series; hud.series = String(s.series).toUpperCase(); }
            if (s.name && s.name !== hud.nameRaw) { hud.nameRaw = s.name; hud.raceName = String(s.name).toUpperCase(); }
            hud.lap = isNum(s.lap) ? s.lap : null;
            hud.laps = isNum(s.laps) ? s.laps : null;
            hud.clock = fmtClock(s.sessionTime);
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            applyStandings(data, playerId);
            hud.flag = (data.flags && data.flags.session) || (hud.live ? 'green' : (finished ? 'cheq' : 'grid'));
            hud.localYellow = (data.flags && data.flags.local === true && isNum(data.flags.sector)) ? data.flags.sector : null;
            hud.flagText = FLAG_TEXT[hud.flag] || String(hud.flag).toUpperCase();
            prev.lap = hud.lap;
          } catch (e) {
            if (window.console) console.warn('[GT3Leaderboard] payload error', e);
          }
        });
      });

      /* ---------------------------------------------------------------- feed watchdog */
      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.live = false;
          prev.pos = {}; prev.lap = null; prev.startPos = null;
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
        deltaState = {};
        flashState = {};
      });
    }
  };
}]);
