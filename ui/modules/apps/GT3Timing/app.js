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
        flag: 'green', flagText: 'GREEN FLAG',
        me: null, ahead: null, behind: null,
        aheadGap: DASH, behindGap: DASH,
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
        return sec.toFixed(3);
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

      // guihooks broadcasts ONE payload object to every app on the bus, so a
      // listener that annotates a standing would corrupt the other panels.
      // Always work on shallow copies of the rows, never on the payload itself.
      function normField(list) {
        var arr = Array.isArray(list) ? list : Object.keys(list || {}).map(function (k) { return list[k]; });
        var out = [];
        for (var i = 0; i < arr.length; i++) {
          var c = arr[i];
          if (!c || c.id == null) continue;
          var copy = {};
          for (var k in c) { if (Object.prototype.hasOwnProperty.call(c, k)) copy[k] = c[k]; }
          out.push(copy);
        }
        out.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });
        return out;
      }

      function applyStandings(data, playerId) {
        var field = normField(data.standings);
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
          var secs = Array.isArray(hud.me.sectors) ? hud.me.sectors : [];
          var best = Array.isArray(hud.me.sectorBest) ? hud.me.sectorBest : [];
          hud.sectors = [0, 1, 2].map(function (i) {
            var diff = (isNum(secs[i]) && isNum(best[i])) ? secs[i] - best[i] : null;
            return {
              t: fmtSector(secs[i]),
              best: diff != null && Math.abs(diff) < 0.0005,
              slow: diff != null && diff > 0.35
            };
          });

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
            if (s.name) hud.raceName = String(s.name).toUpperCase();
            hud.clock = fmtClock(s.sessionTime);
            hud.remaining = isNum(s.remaining) ? fmtClock(s.remaining) : null;
            hud.lap = isNum(s.lap) ? s.lap : null;
            hud.laps = isNum(s.laps) ? s.laps : null;
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            hud.flag = (data.flags && data.flags.session) || (hud.live ? 'green' : (finished ? 'cheq' : 'green'));
            hud.flagText = FLAG_TEXT[hud.flag] || String(hud.flag).toUpperCase();
            var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
            var field = normField(data.standings);
            applyStandings(data, playerId);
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
