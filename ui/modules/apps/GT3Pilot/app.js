/* global angular, bngApi */
/*
 * GT3 AI Pilot - split out of GT3 Race Control v3 (v2 pilot telemetry, collapsible).
 * Data in: guihooks.trigger('GT3RaceState', payload) -> vehicles[] / focusedVehicleId
 */
angular.module('beamng.apps').directive('gt3Pilot', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Pilot/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var DESIGN_H = 430;

      var hud = scope.hud = {
        feed: false,
        pilotOpen: false, pilot: null, vehicles: [], selected: null, autoFollow: true,
        enabled: true, bridgeError: null,
        frame: {}
      };

      function isNum(v) { return typeof v === 'number' && isFinite(v); }
      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 330;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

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
            applyPilot(data);
          } catch (e) {
            if (window.console) console.warn('[GT3Pilot] payload error', e);
          }
        });
      });

      /* panel actions */
      var pilotTelemetryClient = 'GT3Pilot:' + ((element[0] && element[0].id) || Math.random().toString(36).slice(2));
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
        var labels = {flat_out: 'FLAT OUT', braking: 'BRAKING', coasting: 'COASTING', partial_throttle: 'PARTIAL THROTTLE', lift: 'SWEEPER (AERO LIFT)', trail_brake: 'TRAIL BRAKING', threshold_brake: 'THRESHOLD BRAKE'};
        if (plan && plan.reason === 'traffic_closing') return 'TRAFFIC LIFT';
        return plan ? labels[plan.zone] || plan.zone : 'STAGING / AWAITING TELEMETRY';
      };
      scope.tactic = function (plan) {
        var native = {racing_line: 'RACING LINE', hold_lane: 'SIDE-BY-SIDE', hold_lane_clearance: 'CLEARING OVERLAP', cover_inside: 'DEFENDING INSIDE', return_line: 'RETURNING TO LINE'};
        if (plan && native[plan.racecraft]) return native[plan.racecraft];
        var labels = {free: 'CLEAN AIR', draft: 'SLIPSTREAM DRAFT', pass_prepare: 'PASS PREPARATION', dive_inside: 'INSIDE OVERLAP', cutback: 'CUTBACK', concede: 'CONCEDING', blue_flag: 'BLUE FLAG - HOLD LINE', hazard_avoid: 'AVOIDING HAZARD', hazard_stop: 'HAZARD AHEAD', spin_hold: 'SPIN - BRAKE HOLD', rejoin_wait: 'WAITING FOR SAFE REJOIN', rejoining: 'REJOINING', corridor_blocked: 'NO SAFE CORRIDOR', traffic_unknown: 'TRAFFIC DATA STALE', side_by_side: 'SIDE-BY-SIDE', defend: 'DEFENDING', follow: 'FOLLOWING'};
        return plan ? labels[plan.racecraft] || plan.racecraft : 'AWAITING SNAPSHOT';
      };
      scope.pct = function (v) { return isNum(v) ? Math.round(v * 100) : 0; };
      scope.steerPct = function (v) { return isNum(v) ? Math.max(0, Math.min(100, v * 50 + 50)) : 50; };
      scope.num = function (v, d) { return isNum(v) ? v.toFixed(d || 0) : DASH; };
      scope.kmh = function (ms) { return isNum(ms) ? Math.round(ms * 3.6) : DASH; };
      scope.fmtLap = fmtLap;
      scope.fmtGap = function (g) {
        if (!isNum(g)) return DASH;
        if (g >= 60) return Math.floor(g / 60) + ':' + (g % 60 < 10 ? '0' : '') + (g % 60).toFixed(1);
        return g >= 1 ? g.toFixed(1) : g.toFixed(3);
      };
      function fmtLap(sec) {
        if (!isNum(sec) || sec <= 0) return DASH;
        var m = Math.floor(sec / 60), s = sec - m * 60;
        return m + ':' + (s < 10 ? '0' : '') + s.toFixed(3);
      }
      scope.pilotReload = function () {
        bngApi.engineLua("if extensions.gt3RaceControl and extensions.gt3RaceControl.setEnabled then extensions.gt3RaceControl.setEnabled(true) end");
      };

      /* watchdog + lifecycle */
      var lastMessage = 0;
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.pilot = null;
        }
        updateFrame();
      }, 1000);
      var onResize = function () { scope.$evalAsync(updateFrame); };
      window.addEventListener('resize', onResize);
      $timeout(updateFrame, 0);

      scope.$on('$destroy', function () {
        requestPilotTelemetry(false);
        $interval.cancel(timer);
        window.removeEventListener('resize', onResize);
      });
    }
  };
}]);
