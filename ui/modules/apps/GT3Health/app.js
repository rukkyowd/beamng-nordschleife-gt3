/* global angular */
/*
 * GT3 Race Health - one row per car. Data in: the v4 race state payload
 * ('GT3RaceState') that gt3RaceControl builds from the mission's getRaceState.
 * Rows come from its `standings`, which carry position, number, name, DNF and
 * the per-car contact count. Contacts come from the always-on probe, so the
 * panel works with race diagnostics off.
 */
angular.module('beamng.apps').directive('gt3Health', ['$interval', function ($interval) {
  return {
    templateUrl: '/ui/modules/apps/GT3Health/app.html',
    restrict: 'EA',
    replace: true,
    scope: true,
    link: function (scope) {
      var STALE_MS = 2000;
      var hud = scope.hud = {feed: false, rows: [], cars: 0, contactCount: 0, grid: false};
      var lastMessage = 0;

      function statusOf(v, grid) {
        if (v.dnf) return 'DNF';
        if ((v.contacts || 0) > 0) return 'CONTACT';
        return grid ? 'GRID' : 'RUNNING';
      }

      scope.$on('GT3RaceState', function (_, data) {
        scope.$evalAsync(function () {
          if (!data || typeof data !== 'object') return;
          var list = Array.isArray(data.standings) ? data.standings : [];
          var grid = !!(data.session && data.session.state === 'grid');
          lastMessage = Date.now();
          hud.grid = grid;
          hud.rows = list.map(function (v) {
            return {
              id: v.id, position: v.pos, number: v.no, name: v.name,
              player: v.isPlayer === true, status: statusOf(v, grid),
              contacts: v.contacts || 0, gap: v.gap,
              reason: v.retirementReason || ''
            };
          });
          hud.cars = hud.rows.length;
          hud.contactCount = Number(data.contactCount) || 0;
          hud.feed = hud.rows.length > 0;
        });
      });

      /* A feed that stops must not leave old health on the screen. */
      var timer = $interval(function () {
        if (hud.feed && Date.now() - lastMessage > STALE_MS) {
          hud.feed = false;
          hud.rows = [];
          hud.cars = 0;
        }
      }, 1000);

      scope.$on('$destroy', function () {
        $interval.cancel(timer);
      });
    }
  };
}]);
