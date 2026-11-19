/* global angular, bngApi, StreamsManager */
/*
 * GT3 Relative - the five cars around the player with signed gaps, plus the
 * live driver-aids strip (ABS / TC / map / fuel / pit limiter).
 *
 * Data in:
 *   guihooks.trigger('GT3RaceState', payload)   standings[] + playerId
 *   StreamsManager streams.electrics             gt3ABSLevel, gt3TCLevel,
 *                                                gt3EngineMap, fuelVolume, ...
 */
angular.module('beamng.apps').directive('gt3Relative', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Relative/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var ROW_H = 24;
      var SPAN = 2;               // cars shown above and below the player

      var hud = scope.hud = {
        feed: false, live: false,
        rows: [], me: null, aheadCount: 0, behindCount: 0,
        fuel: DASH, fuelPct: null, fuelLow: false, fuelCritical: false, limiter: false,
        aids: { abs: DASH, tc: DASH, map: DASH, absOn: false, tcOn: false },
        speed: DASH,
        posDelta: '', posDeltaCls: '', posChanged: false,
        frame: {}
      };
      var posFlashTimer = null, posDeltaTimer = null;

      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function fmtGap(sec) {
        if (!isNum(sec)) return DASH;
        return (sec >= 100 ? sec.toFixed(1) : sec.toFixed(3));
      }

      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || 168;
        var w = el.clientWidth || 400;
        var s = Math.max(0.4, Math.min(3, h / 168));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      /* ---------------------------------------------------------------- standings */
      var prevPos = null;
      function applyStandings(data) {
        // guihooks broadcasts ONE payload object to every app on the bus, so a
        // listener that annotates a standing would corrupt the other panels.
        // Copy the rows before writing anything onto them.
        var list = Array.isArray(data.standings) ? data.standings
          : Object.keys(data.standings || {}).map(function (k) { return data.standings[k]; });
        var field = [];
        for (var i = 0; i < list.length; i++) {
          var src = list[i];
          if (!src || src.id == null) continue;
          var copy = {};
          for (var k in src) { if (Object.prototype.hasOwnProperty.call(src, k)) copy[k] = src[k]; }
          field.push(copy);
        }
        field.sort(function (a, b) { return (isNum(a.pos) ? a.pos : 1e9) - (isNum(b.pos) ? b.pos : 1e9); });

        var playerId = data.playerId != null ? data.playerId : (data.player && data.player.id);
        var meIdx = -1;
        field.forEach(function (c, i) {
          c.isMe = (c.isPlayer === true) || (playerId != null && c.id === playerId);
          if (c.isMe && meIdx < 0) meIdx = i;
        });

        if (meIdx < 0) {
          hud.rows = field.slice(0, SPAN * 2 + 1);
          hud.me = null;
          hud.aheadCount = -1;
        } else {
          var lo = Math.max(0, meIdx - SPAN), hi = Math.min(field.length - 1, meIdx + SPAN);
          hud.rows = field.slice(lo, hi + 1);
          hud.me = field[meIdx];
          hud.aheadCount = meIdx - lo;
        }

        var me = hud.me;
        hud.rows.forEach(function (c) {
          c.pos = c.pos || 0;
          if (!me || c.id === me.id) {
            c.gapText = '\u2014'; c.gapCls = 'me';
            return;
          }
          var mineGap = isNum(me.gap) ? me.gap : 0;
          var theirs = isNum(c.gap) ? c.gap : mineGap;
          // A smaller gap-to-leader means the car is ahead of me, so a positive
          // delta here always reads "in front" (green), negative "behind" (red).
          var delta = mineGap - theirs;
          c.isAhead = delta > 0;
          c.gapCls = c.isAhead ? 'ahead' : 'behind';
          // laps down (or up) read as a lap count instead of seconds
          var lapDiff = (isNum(c.lap) && isNum(me.lap)) ? c.lap - me.lap : 0;
          if (lapDiff !== 0) {
            c.gapText = Math.abs(lapDiff) + 'L';
            c.gapCls = c.isAhead ? 'ahead lapped' : 'behind lapped';
          } else {
            c.gapText = (c.isAhead ? '+' : '-') + fmtGap(Math.abs(delta));
          }
        });

        if (me) {
          if (prevPos != null && me.pos !== prevPos) {
            var gain = me.pos < prevPos;
            hud.posDelta = (gain ? '\u25B2 ' : '\u25BC ') + Math.abs(me.pos - prevPos);
            hud.posDeltaCls = gain ? 'up' : 'dn';
            hud.posChanged = true;
            $timeout.cancel(posFlashTimer);
            posFlashTimer = $timeout(function () { hud.posChanged = false; }, 1200);
            $timeout.cancel(posDeltaTimer);
            posDeltaTimer = $timeout(function () { hud.posDelta = ''; hud.posDeltaCls = ''; }, 6000);
          }
          prevPos = me.pos;
        } else {
          hud.posChanged = false;
          hud.posDelta = '';
          hud.posDeltaCls = '';
          prevPos = null;
        }
      }

      /* ---------------------------------------------------------------- stream aids */
      var haveStreams = typeof StreamsManager !== 'undefined' && StreamsManager && StreamsManager.add;
      if (haveStreams) StreamsManager.add(['electrics']);
      scope.$on('streamsUpdate', function (_, streams) {
        var e = streams && streams.electrics;
        if (!e) return;
        scope.$evalAsync(function () {
          var a = hud.aids;
          // The GT3 driver-aid controllers publish their live levels on electrics.
          a.abs = isNum(e.gt3ABSLevel) ? e.gt3ABSLevel : (isNum(e.hasABS) ? e.hasABS : DASH);
          a.tc = isNum(e.gt3TCLevel) ? e.gt3TCLevel : (isNum(e.hasTCS) ? e.hasTCS : DASH);
          a.map = isNum(e.gt3EngineMap) ? e.gt3EngineMap : DASH;
          a.absOn = isNum(e.absActive) && e.absActive > 0;
          a.tcOn = isNum(e.tcsActive) && e.tcsActive > 0;
          a.hasAbs = a.abs !== DASH;
          a.hasTc = a.tc !== DASH;
          a.hasMap = a.map !== DASH;
          if (isNum(e.fuelVolume)) {
            hud.fuel = e.fuelVolume < 10 ? e.fuelVolume.toFixed(1) : Math.round(e.fuelVolume);
            if (isNum(e.fuelCapacity) && e.fuelCapacity > 0) hud.fuelPct = Math.max(0, Math.min(1, e.fuelVolume / e.fuelCapacity));
          }
          hud.fuelLow = hud.fuelPct != null && hud.fuelPct <= 0.15;
          hud.fuelCritical = hud.fuelPct != null && hud.fuelPct <= 0.07;
          if (isNum(e.gt3PitLimiter)) hud.limiter = e.gt3PitLimiter > 0;
          else if (typeof e.gt3PitLimiter === 'boolean') hud.limiter = e.gt3PitLimiter;
          var spd = isNum(e.wheelspeed) ? Math.abs(e.wheelspeed) * 3.6 : (isNum(e.airspeed) ? Math.abs(e.airspeed) * 3.6 : null);
          if (spd != null) hud.speed = Math.round(spd);
          hud.hasAids = a.abs !== DASH || a.tc !== DASH || a.map !== DASH;
        });
      });

      /* ---------------------------------------------------------------- payload */
      var lastMessage = 0;
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            var s = data.session || {};
            var finished = s.finished === true || s.state === 'finished' || (data.flags && data.flags.session === 'cheq');
            hud.live = s.state ? s.state === 'racing' : !finished;
            applyStandings(data);
          } catch (e) {
            if (window.console) console.warn('[GT3Relative] payload error', e);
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
          hud.feed = false; hud.live = false; prevPos = null;
          hud.posChanged = false; hud.posDelta = ''; hud.posDeltaCls = '';
        }
        if (!hud.feed) wake();
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(updateFrame, 0);

      scope.$on('$destroy', function () {
        $interval.cancel(timer);
        $timeout.cancel(posFlashTimer);
        $timeout.cancel(posDeltaTimer);
        window.removeEventListener('resize', onResize);
        if (haveStreams && StreamsManager.remove) StreamsManager.remove(['electrics']);
      });
    }
  };
}]);
