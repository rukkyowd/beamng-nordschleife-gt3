/* global angular, StreamsManager */
/*
 * GT3 Instrument Cluster - race-panel cluster (v4).
 *
 * Input: electrics + engineInfo streams of the current vehicle. No race Lua
 * required, so the cluster works in any session, not only the GT3 mission.
 * The GT3 driver-aid controllers publish gt3ABSLevel / gt3TCLevel /
 * gt3EngineMap / gt3PitLimiter on the electrics values table.
 */
angular.module('beamng.apps').directive('gt3Cluster', ['$timeout', function ($timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Cluster/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var DESIGN_H = 106;
      var SPEED_MAX = 320;      // GT3 top speed scale, km/h
      var LIGHTS = 10;

      var hud = scope.hud = {
        speed: DASH, rpm: DASH, gear: DASH,
        speedPct: 0, rpmPct: 0,
        speedArc: 0, rpmArc: 0,
        lights: [], gearPulse: false, hasData: false,
        aids: {abs: DASH, tc: DASH, map: DASH, hasAbs: false, hasTc: false, hasMap: false},
        fuel: DASH, fuelPct: null, fuelLow: false, fuelCritical: false, limiter: false,
        fuelPerLap: null, fuelToEnd: null, fuelShort: false,
        lap: null, laps: null,
        frame: {}
      };
      for (var i = 0; i < LIGHTS; i++) hud.lights.push(0);
      hud.speedArc = 2 * Math.PI * 25;   // empty ring until the first stream frame
      hud.rpmArc = hud.speedArc;

      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 400;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      function isNum(v) { return typeof v === 'number' && isFinite(v); }

      /* ------------------------------------------------------- fuel-to-end plan */
      var fuelState = { lap: null, laps: null, frac: null, lastFuel: null, startFuel: null, samples: [] };
      function updateFuelPlan() {
        if (fuelState.laps == null || fuelState.lap == null) {
          hud.fuelPerLap = null; hud.fuelToEnd = null; hud.fuelShort = false;
          return;
        }
        var perLap = null;
        if (fuelState.samples.length) {
          perLap = fuelState.samples.reduce(function (a, b) { return a + b; }, 0) / fuelState.samples.length;
        }
        hud.fuelPerLap = perLap == null ? null : perLap.toFixed(1);
        var frac = isNum(fuelState.frac) ? fuelState.frac : 1;
        var left = Math.max(0, fuelState.laps - fuelState.lap + (1 - frac));
        if (perLap != null && fuelState.lastFuel != null) {
          var need = perLap * left;
          hud.fuelToEnd = need.toFixed(1);
          hud.fuelShort = fuelState.lastFuel < need;
        } else {
          hud.fuelToEnd = null; hud.fuelShort = false;
        }
      }
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          var s = data.session || {};
          var lap = isNum(s.lap) ? s.lap : null;
          var laps = isNum(s.laps) ? s.laps : null;
          var player = data.player || {};
          fuelState.laps = laps;
          fuelState.frac = isNum(player.lapFrac) ? player.lapFrac : null;
          if (lap != null) {
            if (fuelState.lap != null && lap > fuelState.lap && fuelState.startFuel != null && fuelState.lastFuel != null) {
              var used = fuelState.startFuel - fuelState.lastFuel;
              if (used > 0.05 && used < 30) {
                fuelState.samples.push(used);
                if (fuelState.samples.length > 5) fuelState.samples.shift();
              }
            }
            if (fuelState.lap !== lap) {
              fuelState.lap = lap;
              fuelState.startFuel = fuelState.lastFuel;
            }
          }
          hud.lap = lap; hud.laps = laps;
          updateFuelPlan();
        });
      });

      /* SVG ring geometry: r = 25, circumference = 2*pi*r */
      var CIRC = 2 * Math.PI * 25;
      hud.circ = CIRC;
      function arcOffset(pct) { return CIRC * (1 - Math.max(0, Math.min(1, pct))); }

      var lastRpmShown = -1, lastSpeedShown = -1, lastGear = null, lastAidKey = '', lastTickMs = 0;
      var haveStreams = typeof StreamsManager !== 'undefined' && StreamsManager && StreamsManager.add;
      if (haveStreams) StreamsManager.add(['electrics', 'engineInfo']);
      scope.$on('streamsUpdate', function (_, streams) {
        var now = Date.now();
        if (now - lastTickMs < 33) return;
        lastTickMs = now;
        var e = streams && streams.electrics;
        if (!e) return;
        var spd = isNum(e.wheelspeed) ? Math.abs(e.wheelspeed) * 3.6 : (isNum(e.airspeed) ? Math.abs(e.airspeed) * 3.6 : null);
        var rpm = isNum(e.rpmTacho) ? e.rpmTacho : (isNum(e.rpm) ? e.rpm : null);
        var info = streams.engineInfo;
        var maxRpm = (info && isNum(info[1]) && info[1] > 2000) ? info[1] : (isNum(e.maxrpm) && e.maxrpm > 2000 ? e.maxrpm : 8400);
        var gear = isNum(e.gearIndex) ? e.gearIndex : (isNum(e.gear) ? e.gear : (typeof e.gear === 'string' ? e.gear : null));
        var spdR = spd == null ? null : Math.round(spd);
        var rpmR = rpm == null ? null : Math.round(rpm / 10) * 10;

        var aidKey = [e.gt3ABSLevel, e.gt3TCLevel, e.gt3EngineMap, e.gt3PitLimiter,
          isNum(e.fuelVolume) ? e.fuelVolume.toFixed(1) : '-',
          isNum(e.fuelCapacity) ? Math.round(e.fuelCapacity) : '-'].join('|');

        var gearChanged = gear !== lastGear;
        if (spdR === lastSpeedShown && rpmR === lastRpmShown && !gearChanged && aidKey === lastAidKey) return;
        lastSpeedShown = spdR; lastRpmShown = rpmR; lastGear = gear; lastAidKey = aidKey;

        scope.$evalAsync(function () {
          hud.hasData = true;
          hud.speed = spdR == null ? DASH : spdR;
          hud.rpm = rpmR == null ? DASH : rpmR;

          var speedPct = spd == null ? 0 : Math.max(0, Math.min(1, spd / SPEED_MAX));
          var rpmPct = rpm == null ? 0 : Math.max(0, Math.min(1, rpm / maxRpm));
          hud.speedPct = Math.round(speedPct * 100);
          hud.rpmPct = Math.round(rpmPct * 100);
          hud.speedArc = arcOffset(speedPct);
          hud.rpmArc = arcOffset(rpmPct);

          // shift lights: dark until 70 % of the range, then progressive
          var lo = 0.70;
          var lit = rpm == null ? 0 : Math.round(Math.max(0, Math.min(1, (rpmPct - lo) / (0.97 - lo))) * LIGHTS);
          for (var i = 0; i < LIGHTS; i++) {
            hud.lights[i] = i < lit ? (i >= LIGHTS - 2 ? 3 : i >= LIGHTS - 4 ? 2 : 1) : 0;
          }

          if (gearChanged) {
            hud.gear = typeof gear === 'number' ? (gear < 0 ? 'R' : gear === 0 ? 'N' : gear)
              : (gear == null ? DASH : String(gear).toUpperCase());
            hud.gearPulse = false;
            $timeout(function () { hud.gearPulse = true; }, 0);
          }

          var a = hud.aids;
          a.abs = isNum(e.gt3ABSLevel) ? e.gt3ABSLevel : (isNum(e.hasABS) ? e.hasABS : DASH);
          a.tc = isNum(e.gt3TCLevel) ? e.gt3TCLevel : (isNum(e.hasTCS) ? e.hasTCS : DASH);
          a.map = isNum(e.gt3EngineMap) ? e.gt3EngineMap : DASH;
          a.hasAbs = a.abs !== DASH;
          a.hasTc = a.tc !== DASH;
          a.hasMap = a.map !== DASH;

          hud.fuel = isNum(e.fuelVolume) ? (e.fuelVolume < 10 ? e.fuelVolume.toFixed(1) : Math.round(e.fuelVolume)) : DASH;
          hud.fuelPct = (isNum(e.fuelVolume) && isNum(e.fuelCapacity) && e.fuelCapacity > 0)
            ? Math.max(0, Math.min(1, e.fuelVolume / e.fuelCapacity)) : null;
          hud.fuelLow = hud.fuelPct != null && hud.fuelPct <= 0.15;
          hud.fuelCritical = hud.fuelPct != null && hud.fuelPct <= 0.07;
          if (isNum(e.fuelVolume)) {
            fuelState.lastFuel = e.fuelVolume;
            if (fuelState.lap != null && fuelState.startFuel == null) fuelState.startFuel = e.fuelVolume;
            updateFuelPlan();
          }
          hud.hasLimiter = e.gt3PitLimiter != null;
          hud.limiter = isNum(e.gt3PitLimiter) ? e.gt3PitLimiter > 0 : e.gt3PitLimiter === true;
        });
      });

      scope.$on('$destroy', function () {
        if (haveStreams && StreamsManager.remove) StreamsManager.remove(['electrics', 'engineInfo']);
      });

      $timeout(updateFrame, 0);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      scope.$on('$destroy', function () { window.removeEventListener('resize', onResize); });
    }
  };
}]);
