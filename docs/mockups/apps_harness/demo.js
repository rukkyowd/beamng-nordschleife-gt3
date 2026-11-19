/* GT3 HUD v4 harness feed: broadcasts GT3RaceState at 10 Hz plus an electrics
   stream, mirroring lua/ge/extensions/gt3RaceControl.lua + the vehicle aids. */
(function () {
  'use strict';

  var ME = 104;
  var LAP_LEN = 20832;             // Nordschleife Nordschleife lap, metres (approx)
  var NODES = 1039;
  var field = [
    { id: 101, no: 9,  name: 'M. J\u00c4GER',   last: 471.203, best: 469.884, pos0: 1 },
    { id: 102, no: 5,  name: 'L. MORETTI',      last: 472.910, best: 471.115, pos0: 2 },
    { id: 103, no: 11, name: 'T. CARTER',       last: 474.402, best: 472.008, pos0: 3 },
    { id: ME,  no: 48, name: 'R. VOSS',         last: 475.118, best: 473.221, pos0: 4 },
    { id: 105, no: 22, name: 'K. BURTON',       last: 476.884, best: 474.552, pos0: 5, pit: true },
    { id: 106, no: 24, name: 'A. MILLER',       last: 478.221, best: 476.004, pos0: 6 },
    { id: 107, no: 20, name: 'J. DAY',          last: 479.902, best: 477.310, pos0: 7 },
    { id: 108, no: 12, name: 'R. SIEG',         last: 481.004, best: 478.887, pos0: 8 },
    { id: 109, no: 77, name: 'P. NOWAK',        last: 482.771, best: 480.115, pos0: 9 },
    { id: 110, no: 33, name: 'H. TANAKA',       last: 484.020, best: 481.660, pos0: 10 },
    { id: 111, no: 55, name: 'D. ROSSI',        last: 485.998, best: 483.204, pos0: 11 },
    { id: 112, no: 3,  name: 'S. LINDQVIST',    last: 488.310, best: 485.771, pos0: 12 },
    { id: 113, no: 88, name: 'C. DUBOIS',       last: 492.442, best: 489.008, pos0: 13 },
    { id: 114, no: 31, name: 'E. MARTIN',       last: 495.887, best: 492.115, pos0: 14, lapped: true, blue: true }
  ];

  var st = { t: 0, lapF: 0.54, lap: 2, laps: 4, flag: 'green', events: [] };
  var swapped = false, announced = false;
  var timer = null;

  function tick(dt) {
    st.t += dt;
    // one scripted overtake so the position-change arrows are visible
    if (!swapped && st.t > 4) { swapped = true; var a = field[2]; field[2] = field[3]; field[3] = a; }
    if (!announced && st.t > 4.2) { announced = true; st.events.push({t: st.t, type: 'battle', text: 'POSITION GAINED \u2014 P3'}); }
    st.lapF += dt / 480;
    if (st.lapF >= 1) { st.lapF -= 1; st.lap += 1; }
    if (st.lap > st.laps) { st.lap = 1; st.lapF = 0.05; }
  }

  function sectorsFor(i) {
    var s1 = 152 + (i % 5) * 0.42, s2 = 168 + (i % 3) * 0.31, s3 = 149 + (i % 7) * 0.22;
    return [s1, s2, s3];
  }

  function buildPayload() {
    var standings = field.map(function (c, i) {
      var gap = i === 0 ? 0 : c.lapped ? (i - 0) * 4.2 : (i * 1.35) + Math.sin(st.t * 0.3 + i) * 0.25;
      var lapF = Math.max(0, (st.lapF - (i * 0.006) - (c.lapped ? 0.42 : 0)) % 1);
      return {
        id: c.id, pos: i + 1, no: c.no, name: c.name,
        gap: gap,
        interval: i === 0 ? 0 : 0.9 + (i % 4) * 0.42,
        lap: c.lapped ? Math.max(1, st.lap - 1) : st.lap,
        lapFrac: lapF,
        node: Math.floor(lapF * NODES),
        lastLap: c.last, bestLap: c.best, bestLapNo: st.lap - 1,
        sectors: sectorsFor(i),
        lapElapsed: 180 + (i * 7) % 120,
        inPit: c.pit || undefined,
        blueFlag: c.blue || undefined,
        isPlayer: c.id === ME || undefined
      };
    });

    return {
      version: 4,
      session: {
        track: 'NORDSCHLEIFE', series: 'GT3', name: 'RACE 01',
        lap: st.lap, laps: st.laps, sessionTime: 1512 + st.t,
        state: 'racing', cars: field.length, nodeCount: NODES,
        sectorFracs: [0, 1 / 3, 2 / 3], sectorCount: 3
      },
      playerId: ME,
      standings: standings,
      fastestLap: { id: 101, no: 9, name: 'M. J\u00c4GER', time: 469.884, lap: 2 },
      flags: { session: st.flag },
      events: st.events.length ? [st.events.shift()] : [],
      focusedVehicleId: 105,
      player: {
        id: ME, pos: 4, lap: st.lap,
        draft: { state: 'slipstream', gap: 0.62, level: 0.92 }
      },
      vehicles: [
        { id: 101, no: 9, name: 'M. J\u00c4GER', pos: 1, lap: st.lap, gap: 0, lastLap: 471.203, bestLap: 469.884, speed: 82, status: 'DRAFTING' },
        { id: 105, no: 22, name: 'K. BURTON', pos: 5, lap: st.lap, gap: 5.1, lastLap: 476.884, bestLap: 474.552, speed: 78, status: 'ATTACKING' }
      ]
    };
  }

  function streams() {
    return {
      electrics: {
        wheelspeed: 78.4, rpmTacho: 7150, maxrpm: 8400, gearIndex: 5, airspeed: 78.6,
        gt3ABSLevel: 1, gt3TCLevel: 3, gt3EngineMap: 1, hasABS: 1, hasTCS: 3,
        fuelVolume: 55, fuelCapacity: 100, gt3PitLimiter: 0, absActive: 0, tcsActive: 1
      },
      engineInfo: [0, 8400, 0]
    };
  }

  function broadcast() {
    var injector = angular.element(document.querySelector('[ng-app]')).injector();
    if (!injector) return;
    var root = injector.get('$rootScope');
    var payload = buildPayload();
    var s = streams();
    if (root.$$phase) { root.$broadcast('GT3RaceState', payload); root.$broadcast('streamsUpdate', s); }
    else {
      root.$apply(function () {
        root.$broadcast('GT3RaceState', payload);
        root.$broadcast('streamsUpdate', s);
      });
    }
    var el = document.getElementById('status');
    if (el) el.textContent = 'LAP ' + st.lap + '/' + st.laps + ' \u00b7 P4 \u00b7 T+' + Math.floor(st.t) + 's';
  }

  function loop() { tick(0.1); broadcast(); }

  window.addEventListener('load', function () {
    setTimeout(function () {
      loop();
      timer = setInterval(loop, 100);
    }, 250);
  });
})();
