/* global angular, bngApi */
/*
 * GT3 Track Map - split out of GT3 Race Control v3.
 * Data in: guihooks.trigger('GT3RaceState', payload)
 */
angular.module('beamng.apps').directive('gt3TrackMap', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3TrackMap/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var DESIGN_H = 220;
      var NODE_COUNT = 1039;           // pathnodes in race.race.json

      var hud = scope.hud = {
        feed: false,
        trackName: 'NORDSCHLEIFE',
        lapFrac: null, lap: null, laps: null, pos: null, total: 0, gapLeader: null, gapText: '',
        sectorFracs: [1 / 3, 2 / 3],
        yellowSector: null, yellowLeft: null, yellowWidth: null,
        dots: [], ticks: [], meDot: null,
        frame: {}
      };

      /* frame scaling */
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 240;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* map */
      var pathEl = null, pathLen = 0, pathLUT = null, LUT_SIZE = 1000;
      function ensurePath() {
        if (pathEl && pathLen) return true;
        pathEl = element[0].querySelector('.gt3-trackpath');
        if (!pathEl || !pathEl.getTotalLength) return false;
        try { pathLen = pathEl.getTotalLength(); } catch (e) { pathLen = 0; }
        if (pathLen > 0 && !pathLUT) {
          pathLUT = new Array(LUT_SIZE);
          for (var i = 0; i < LUT_SIZE; i++) {
            var pt = pathEl.getPointAtLength((i / (LUT_SIZE - 1)) * pathLen);
            pathLUT[i] = { x: +pt.x.toFixed(2), y: +pt.y.toFixed(2) };
          }
        }
        return pathLen > 0;
      }
      function pointAt(frac) {
        var f = ((frac % 1) + 1) % 1;
        if (pathLUT) {
          var idx = Math.min(LUT_SIZE - 1, Math.max(0, Math.floor(f * (LUT_SIZE - 1))));
          return pathLUT[idx];
        }
        var p = pathEl.getPointAtLength(f * pathLen);
        return {x: +p.x.toFixed(2), y: +p.y.toFixed(2)};
      }
      function isNum(v) { return typeof v === 'number' && isFinite(v); }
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
          var p = pointAt(f); return {x: p.x, y: p.y, r: i === 0 ? 2.4 : 1.4, start: i === 0};
        });
      }
      function updateMap(nodeCount) {
        if (!ensurePath()) return;
        if (!hud.ticks.length) buildTicks();
        var dots = [];
        var meId = hud.me && hud.me.id, aId = hud.ahead && hud.ahead.id, bId = hud.behind && hud.behind.id;
        (hud.field || []).forEach(function (c) {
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

      /* payload */
      var prev = {ticksFromPayload: false};
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var s = data.session || {};
            if (s.track && s.track !== hud.trackRaw) { hud.trackRaw = s.track; hud.trackName = String(s.track).toUpperCase(); }
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            // The map only reads rows (it never annotates them), so it sorts a
            // reference list instead of cloning every property of every car on
            // every broadcast.
            var rawField = Array.isArray(data.standings) ? data.standings
              : Object.keys(data.standings || {}).map(function (k) { return data.standings[k]; });
            var field = [];
            for (var fi = 0; fi < rawField.length; fi++) {
              var row = rawField[fi];
              if (!row || row.id == null) continue;
              field.push(row);
            }
            field.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });
            var meIdx = -1;
            for (var mi = 0; mi < field.length; mi++) {
              var isMe = field[mi].isPlayer === true || (playerId != null && field[mi].id === playerId);
              if (isMe && meIdx < 0) meIdx = mi;
            }
            hud.field = field;
            hud.me = meIdx >= 0 ? field[meIdx] : null;
            hud.ahead = meIdx > 0 ? field[meIdx - 1] : null;
            hud.behind = meIdx >= 0 && meIdx < field.length - 1 ? field[meIdx + 1] : null;
            hud.lap = isNum(s.lap) ? s.lap : null;
            hud.laps = isNum(s.laps) ? s.laps : null;
            hud.pos = hud.me ? meIdx + 1 : null;
            hud.total = isNum(s.cars) ? s.cars : field.length;
            hud.gapLeader = hud.me && isNum(hud.me.gap) ? hud.me.gap : null;
            hud.gapText = hud.gapLeader == null ? ''
              : (hud.gapLeader <= 0.0005 ? 'LEADER'
                : (hud.gapLeader >= 60
                  ? '+' + Math.floor(hud.gapLeader / 60) + ':' + (hud.gapLeader % 60 < 10 ? '0' : '') + (hud.gapLeader % 60).toFixed(1)
                  : '+' + (hud.gapLeader >= 1 ? hud.gapLeader.toFixed(1) : hud.gapLeader.toFixed(3))));
            if (Array.isArray(s.sectorFracs) && s.sectorFracs.length > 2 &&
                (hud.sectorFracs.length !== s.sectorFracs.length - 1 ||
                 hud.sectorFracs[0] !== s.sectorFracs[1] || hud.sectorFracs[1] !== s.sectorFracs[2])) {
              hud.sectorFracs = s.sectorFracs.slice(1);
            }
            var fl = data.flags || {};
            if (fl.local === true && isNum(fl.sector)) {
              var n = Math.max(1, Math.min(isNum(s.sectorCount) ? s.sectorCount : 3, fl.sector));
              hud.yellowSector = n;
              hud.yellowLeft = (n - 1) * (100 / (isNum(s.sectorCount) ? s.sectorCount : 3));
              hud.yellowWidth = 100 / (isNum(s.sectorCount) ? s.sectorCount : 3);
            } else {
              hud.yellowSector = null; hud.yellowLeft = null; hud.yellowWidth = null;
            }
            if (s.sectorFracs && !prev.ticksFromPayload) { prev.ticksFromPayload = true; $timeout(function () { buildTicks(s.sectorFracs); }, 0); }
            updateMap((s.nodeCount) || NODE_COUNT);
          } catch (e) {
            if (window.console) console.warn('[GT3TrackMap] payload error', e);
          }
        });
      });

      /* feed watchdog + lifecycle */
      var lastMessage = 0;
      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.dots = []; hud.meDot = null;
        }
        if (!hud.feed) wake();
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(function () { updateFrame(); if (hud.dots.length) updateMap(NODE_COUNT); }); };
      window.addEventListener('resize', onResize);
      $timeout(function () { updateFrame(); buildTicks(); }, 0);

      scope.$on('$destroy', function () {
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
      });
    }
  };
}]);
