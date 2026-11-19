/* global angular, bngApi */
/*
 * GT3 Draft Meter - slipstream state, gap and fill level (v4).
 * Tracks the gap trend so the driver can see if the gap is closing.
 *
 * Data in: guihooks.trigger('GT3RaceState', payload).player.draft
 */
angular.module('beamng.apps').directive('gt3Draft', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    templateUrl: '/ui/modules/apps/GT3Draft/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope, element) {
      var DASH = '\u2014';
      var STALE_MS = 1500;
      var DESIGN_H = 44;
      var BARS = 16;

      var hud = scope.hud = {
        feed: false, has: false, active: false,
        label: 'CLEAN AIR', gap: DASH, level: 0, seg: 0,
        bars: [], trend: '', trendCls: '',
        frame: {}
      };
      for (var i = 0; i < BARS; i++) hud.bars.push(false);

      function isNum(v) { return typeof v === 'number' && isFinite(v); }

      function updateFrame() {
        var el = element[0];
        var h = el.clientHeight || DESIGN_H;
        var w = el.clientWidth || 400;
        var s = Math.max(0.4, Math.min(3, h / DESIGN_H));
        hud.frame = {width: (w / s) + 'px', height: (h / s) + 'px', transform: 'scale(' + s + ')'};
      }

      var prevGap = null, prevT = 0;
      function applyDraft(d) {
        if (!d || !d.state) {
          hud.has = false; hud.active = false; hud.label = 'CLEAN AIR'; hud.gap = DASH;
          hud.level = 0; hud.seg = 0; hud.trend = ''; hud.trendCls = ''; prevGap = null;
          for (var j = 0; j < BARS; j++) hud.bars[j] = false;
          return;
        }
        var st = String(d.state).toLowerCase();
        var gap = isNum(d.gap) ? d.gap : null;
        var level = isNum(d.level) ? Math.max(0, Math.min(1, d.level)) : (st === 'slipstream' ? 1 : st === 'approaching' ? 0.5 : 0);
        hud.has = true;
        hud.active = st === 'slipstream' || st === 'approaching';
        hud.label = st === 'slipstream' ? 'SLIPSTREAM' : st === 'approaching' ? 'CLOSING' : 'CLEAN AIR';
        hud.gap = gap == null ? DASH : gap.toFixed(1);
        hud.level = Math.round(level * 100);
        hud.seg = Math.round(level * BARS);
        for (var i = 0; i < BARS; i++) hud.bars[i] = i < hud.seg;

        // gap trend over ~1 s
        var now = Date.now();
        if (gap != null && prevGap != null && now - prevT > 700) {
          var diff = prevGap - gap;
          if (Math.abs(diff) < 0.05) { hud.trend = 'HOLDING'; hud.trendCls = ''; }
          else if (diff > 0) { hud.trend = 'CLOSING'; hud.trendCls = 'closing'; }
          else { hud.trend = 'DROPPING'; hud.trendCls = 'dropping'; }
          prevGap = gap; prevT = now;
        } else if (gap != null && prevGap == null) {
          prevGap = gap; prevT = now;
        }
      }

      var lastMessage = 0;
      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          try {
            lastMessage = Date.now();
            hud.feed = true;
            applyDraft(data.player && data.player.draft);
          } catch (e) {
            if (window.console) console.warn('[GT3Draft] payload error', e);
          }
        });
      });

      function wake() {
        bngApi.engineLua("if not extensions.gt3RaceControl then extensions.load('gt3RaceControl') end; " +
          "if extensions.gt3RaceControl and extensions.gt3RaceControl.publish then extensions.gt3RaceControl.publish() end");
      }
      wake();
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false; hud.has = false; hud.active = false;
          hud.level = 0; hud.seg = 0; hud.trend = ''; hud.trendCls = '';
          for (var i = 0; i < BARS; i++) hud.bars[i] = false;
          prevGap = null;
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
