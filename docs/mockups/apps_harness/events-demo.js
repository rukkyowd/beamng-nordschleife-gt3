/* Race-events overlay harness: drives one position wipe, one fastest-lap wipe
   and the finish card so the animations can be screenshotted. */
(function () {
  'use strict';
  var ME = 104;
  var NODES = 1039;

  function payload(opts) {
    opts = opts || {};
    var cars = [
      { id: 101, no: 9, name: 'M. J\u00c4GER', pos: 1, gap: 0, lastLap: 471.203, bestLap: 469.884 },
      { id: 102, no: 5, name: 'L. MORETTI', pos: 2, gap: 1.4, lastLap: 472.910, bestLap: 471.115 },
      { id: 103, no: 11, name: 'T. CARTER', pos: 3, gap: 2.6, lastLap: 474.402, bestLap: 472.008 },
      { id: ME, no: 48, name: 'R. VOSS', pos: 4, gap: 3.8, lastLap: 475.118, bestLap: 473.221 },
      { id: 105, no: 22, name: 'K. BURTON', pos: 5, gap: 5.2, lastLap: 476.884, bestLap: 474.552 }
    ];
    if (opts.swap) {                       // player takes P3
      cars[2].pos = 4; cars[3].pos = 3;
      cars[2].gap = 3.6; cars[3].gap = 2.5;
    }
    if (opts.fastestLap) cars[1].bestLap = opts.fastestLap;

    return {
      version: 4,
      session: {
        track: 'NORDSCHLEIFE', series: 'GT3', name: 'RACE 01',
        lap: 3, laps: 4, sessionTime: 1820, state: opts.finished ? 'finished' : 'racing',
        cars: 5, nodeCount: NODES, sectorFracs: [0, 1 / 3, 2 / 3]
      },
      playerId: ME,
      standings: cars.map(function (c) {
        c.lapFrac = 0.62; c.node = Math.floor(0.62 * NODES);
        c.sectors = [152.1, 168.4, 149.9];
        if (c.id === ME) c.isPlayer = true;
        return c;
      }),
      fastestLap: { id: opts.fastestLap ? 102 : 101, no: opts.fastestLap ? 5 : 9,
        name: opts.fastestLap ? 'L. MORETTI' : 'M. J\u00c4GER', time: opts.fastestLap || 469.884, lap: 2 },
      flags: { session: opts.finished ? 'cheq' : 'green' },
      events: [],
      player: { id: ME, pos: opts.swap ? 3 : 4, draft: { state: 'approaching', gap: 1.4, level: 0.55 } }
    };
  }

  function broadcast(p) {
    var injector = angular.element(document.querySelector('[ng-app]')).injector();
    if (!injector) return;
    var root = injector.get('$rootScope');
    if (root.$$phase) root.$broadcast('GT3RaceState', p);
    else root.$apply(function () { root.$broadcast('GT3RaceState', p); });
  }

  window.addEventListener('load', function () {
    setTimeout(function () { broadcast(payload({})); }, 200);
    setTimeout(function () { broadcast(payload({ swap: true })); }, 900);          // position wipe
    setTimeout(function () { broadcast(payload({ swap: true, fastestLap: 468.412 })); }, 1600);  // fastest-lap wipe
    setTimeout(function () { broadcast(payload({ swap: true, fastestLap: 468.412, finished: true })); }, 3600); // finish card
  });
})();
