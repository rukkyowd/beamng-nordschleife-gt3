/* global angular, bngApi */
/*
 * GT3 Position Tower - vertical broadcast running order (v4).
 *
 * Data in: guihooks.trigger('GT3RaceState', payload)
 * Columns: POS | # | DRIVER | GAP to leader, with 40 s position-change arrows,
 * lap-down markers, a sector-ticked lap progress bar and a player window.
 */
angular.module('beamng.apps').directive('gt3Tower', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Tower/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var VISIBLE_ROWS = 8;
      var ROW_H = 28;
      var BASE_H = 86;            // head 58 + progress 3 + foot 25
      var DELTA_MS = 40000;

      var hud = scope.hud = {
        feed: false, live: false,
        trackName: 'NORDSCHLEIFE', series: 'GT3', raceName: 'RACE 01',
        lap: null, laps: null, lapFrac: null, lapRoll: false,
        flag: 'green',
        field: [], total: 0, moreCars: 0,
        sectorFracs: [1 / 3, 2 / 3],
        fl: null,
        designH: BASE_H + VISIBLE_ROWS * ROW_H,
        frame: {}
      };

      /* ---------------------------------------------------------------- format */
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function fmtGap(g) {
        if (!isNum(g)) return DASH;
        if (g >= 60) {
          var m = Math.floor(g / 60);
          return m + ':' + (g - m * 60 < 10 ? '0' : '') + (g - m * 60).toFixed(1);
        }
        // Tenths from a full second, thousandths for close combat.
        return '+' + (g >= 1 ? g.toFixed(1) : g.toFixed(3));
      }

      function updateFrame() {
        var el = element[0];
        var designH = hud.designH || (BASE_H + VISIBLE_ROWS * ROW_H);
        var h = el.clientHeight || designH;
        var w = el.clientWidth || 300;
        var s = Math.max(0.4, Math.min(1.75, h / designH));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* ---------------------------------------------------------------- payload */
      var prev = {pos: {}, lap: null, startPos: null};
      // Rows are rebuilt from copies every payload, so transient markers are
      // kept per car id with an expiry instead of on the row itself.
      var deltaState = {};   // id -> {text, cls, until}
      var flashState = {};   // id -> until

      function markDelta(id, delta) {
        if (!delta) return;
        deltaState[id] = {
          text: (delta > 0 ? '\u25B2' : '\u25BC') + Math.abs(delta),
          cls: delta > 0 ? 'gained' : 'lost',
          until: Date.now() + DELTA_MS
        };
      }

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

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on copies of the rows, never on the payload itself. The
      // copy projects only the fields this tower reads: a generic clone of
      // every row costs milliseconds per broadcast on a slow machine.
      function copyRow(c) {
        return {
          id: c.id, pos: c.pos, no: c.no, name: c.name, isPlayer: c.isPlayer,
          gap: c.gap, lap: c.lap, lapFrac: c.lapFrac, node: c.node, bestLap: c.bestLap,
          inPit: c.inPit, blueFlag: c.blueFlag, dnf: c.dnf, dq: c.dq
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
        var n = field.length;
        var leaderLap = n && isNum(field[0].lap) ? field[0].lap : 0;

        hud.total = isNum(data.session && data.session.cars) ? data.session.cars : n;
        var meIdx = -1;
        field.forEach(function (c, i) { c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId); if (c.isMe && meIdx < 0) meIdx = i; });

        var lapChanged = isNum(hud.lap) && prev.lap != null && hud.lap !== prev.lap;
        if (!prev.startPos) {
          prev.startPos = {};
          field.forEach(function (c, i) { prev.startPos[c.id] = i + 1; });
        }

        field.forEach(function (c, i) {
          c.index = i;
          c.lapDeficit = isNum(c.lap) && leaderLap - c.lap > 0 ? leaderLap - c.lap : 0;
          c.gapText = c.dq ? 'DQ' : c.dnf ? 'DNF' : (i === 0 ? 'LEADER' : (c.lapDeficit ? c.lapDeficit + 'L' : fmtGap(c.gap)));
          if (lapChanged && prev.startPos[c.id] != null) markDelta(c.id, prev.startPos[c.id] - (i + 1));
          else if (prev.pos[c.id] != null && prev.pos[c.id] !== i + 1) {
            markDelta(c.id, prev.pos[c.id] - (i + 1));
            flashState[c.id] = Date.now() + 900;
          }
          prev.pos[c.id] = i + 1;
        });
        applyTransient(field);

        var slots = {};
        if (n <= VISIBLE_ROWS) { field.forEach(function (c, i) { slots[c.id] = i; }); }
        else if (meIdx < 0 || meIdx < VISIBLE_ROWS) { field.slice(0, VISIBLE_ROWS).forEach(function (c, i) { slots[c.id] = i; }); }
        else {
          slots[field[0].id] = 0;
          var start = Math.max(1, Math.min(meIdx - 3, n - (VISIBLE_ROWS - 1)));
          for (var k = 0; k < VISIBLE_ROWS - 1; k++) slots[field[start + k].id] = k + 1;
        }
        field.forEach(function (c) {
          c.slot = slots[c.id] != null ? slots[c.id] : -1;
          c.top = c.slot >= 0 ? c.slot * ROW_H : VISIBLE_ROWS * ROW_H + 20;
        });

        hud.field = field;
        hud.moreCars = Math.max(0, hud.total - Math.min(n, VISIBLE_ROWS));
        var shown = Math.min(Math.max(n, 1), VISIBLE_ROWS);
        hud.bodyH = shown * ROW_H;
        hud.designH = BASE_H + hud.bodyH;
        hud.me = meIdx >= 0 ? field[meIdx] : null;
        var fl = null, best = null;
        for (var bi = 0; bi < field.length; bi++) {
          var b = field[bi];
          if (!isNum(b.bestLap) || b.bestLap <= 0) continue;
          if (!best || b.bestLap < best) { best = b.bestLap; fl = {id: b.id}; }
          else if (Math.abs(b.bestLap - best) < 0.0005) fl = {id: b.id};
        }
        hud.fl = fl;
        return field;
      }

      var lastMessage = 0;
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var s = data.session || {};
            // Session identity is constant; only re-case it when it changes.
            if (s.track && s.track !== hud.trackRaw) { hud.trackRaw = s.track; hud.trackName = String(s.track).toUpperCase(); }
            if (s.series && s.series !== hud.seriesRaw) { hud.seriesRaw = s.series; hud.series = String(s.series).toUpperCase(); }
            if (s.name && s.name !== hud.nameRaw) { hud.nameRaw = s.name; hud.raceName = String(s.name).toUpperCase(); }
            if (Array.isArray(s.sectorFracs) && s.sectorFracs.length > 2) {
              // Only replace the strip when the split fractions actually move:
              // a new array every payload re-renders the ticks for nothing.
              var fracs = s.sectorFracs;
              if (hud.sectorFracs.length !== fracs.length - 1 ||
                  hud.sectorFracs[0] !== fracs[1] || hud.sectorFracs[1] !== fracs[2]) {
                hud.sectorFracs = fracs.slice(1);
              }
            }
            hud.laps = isNum(s.laps) ? s.laps : null;
            var lap = isNum(s.lap) ? s.lap : null;
            if (lap !== hud.lap) {
              hud.lap = lap; hud.lapRoll = false;
              $timeout(function () { hud.lapRoll = true; }, 0);
            }
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            hud.flag = (data.flags && data.flags.session) || (hud.live ? 'green' : (finished ? 'cheq' : hud.flag || 'green'));
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var field = applyStandings(data, playerId);
            if (hud.me && isNum(hud.me.lapFrac)) hud.lapFrac = hud.me.lapFrac;
            else if (hud.me && isNum(hud.me.node)) hud.lapFrac = hud.me.node / ((s.nodeCount) || 1039);
            prev.lap = hud.lap;
          } catch (e) {
            if (window.console) console.warn('[GT3Tower] payload error', e);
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
