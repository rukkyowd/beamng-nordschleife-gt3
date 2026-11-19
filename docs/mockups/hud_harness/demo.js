/* Harness demo driver: broadcasts GT3RaceState at 10 Hz with a simulated
   20-car field (8 in the tower window), laps, flags, overtakes and events.
   Mirrors what gt3RaceControl.publish() will send once wired. */
(function () {
  'use strict';

  var ME = 104;
  var field = [
    { id: 101, no: 9,  name: 'M. J\u00c4GER',   cc: 'DE', gap: 0.000, fl: true  },
    { id: 102, no: 5,  name: 'L. MORETTI', cc: 'IT', gap: 4.188, fl: false },
    { id: 103, no: 11, name: 'T. CARTER',  cc: 'GB', gap: 8.795, fl: false },
    { id: ME,  no: 48, name: 'R. VOSS',    cc: 'DE', gap: 9.204, fl: false },
    { id: 105, no: 22, name: 'K. BURTON',  cc: 'GB', gap: 12.910, fl: false },
    { id: 106, no: 24, name: 'A. MILLER',  cc: 'US', gap: 18.640, fl: false },
    { id: 107, no: 20, name: 'J. DAY',     cc: 'AU', gap: 24.118, fl: false },
    { id: 108, no: 12, name: 'R. SIEG',    cc: 'DE', gap: 31.402, fl: false }
  ];

  var st = {};
  var timer = null;
  var paused = false;

  function resetState() {
    st = {
      t: 0,
      lap: 2,
      laps: 4,
      lapF: 0.54,
      flag: 'green',
      nextOvertake: 6,
      yellowUntil: 0,
      events: []
    };
  }

  function myIdx() {
    for (var i = 0; i < field.length; i++) { if (field[i].id === ME) return i; }
    return -1;
  }

  function overtake() {
    var i = myIdx();
    if (i <= 0) { st.nextOvertake = st.t + 10; return; }
    var j = i - 1;
    var me = field[i], other = field[j];
    var otherGap = other.gap;
    field[i] = other;
    field[j] = me;
    me.gap = Math.max(0.4, otherGap - 0.36);
    other.gap = otherGap + 0.36;
    st.events.push({
      text: '#' + other.no + ' ' + other.name + ' PASSED \u2014 BATTLE FOR P' + (j + 1)
    });
    st.nextOvertake = st.t + 14 + Math.random() * 8;
  }

  function tick() {
    var dt = 0.1;
    st.t += dt;
    st.lapF += dt / 90; // visual lap pace for the demo
    if (st.lapF >= 1) {
      st.lapF -= 1;
      st.lap += 1;
      st.events.push({ text: 'LAP ' + st.lap + ' BEGINS \u2014 GREEN FLAG' });
      if (st.lap > st.laps) {
        // loop the demo back around
        st.lap = 2;
        st.lapF = 0.05;
        st.flag = 'green';
        st.yellowUntil = 0;
        field.forEach(function (c, i) { c.gap = i === 0 ? 0 : c.gap * 0.8; });
      } else if (st.lap === st.laps) {
        st.events.push({ text: 'FINAL LAP \u2014 PUSH TO THE LINE' });
      }
    }

    // gentle gap drift so the tower breathes
    field.forEach(function (c) {
      if (c.id !== field[0].id) {
        c.gap = Math.max(0.2, c.gap + Math.sin(st.t * 0.4 + c.id) * 0.004);
      }
    });

    // scripted yellow / green
    if (st.flag === 'green' && st.t > 16 && st.yellowUntil === 0) {
      st.flag = 'yellow';
      st.yellowUntil = st.t + 6;
      st.events.push({ text: 'YELLOW FLAG S2 \u2014 CAR STOPPED AT KALLENHARD' });
    } else if (st.flag === 'yellow' && st.t > st.yellowUntil) {
      st.flag = 'green';
      st.events.push({ text: 'TRACK CLEAR \u2014 GREEN FLAG' });
    }

    // scripted overtakes (position wipe fires in the app on pos change)
    if (st.t >= st.nextOvertake && st.flag === 'green') overtake();

    if (st.t % 12 < dt) {
      var sectors = ['SCHWEDENKREUZ', 'KALLENHARD', 'BREIDSHEID', 'KARUSSELL', 'D\u00d6TTINGER H\u00d6HE'];
      st.events.push({ text: 'RACE CONTROL \u2014 SECTOR REPORT: ' + sectors[Math.floor(st.t / 12) % sectors.length] });
    }
  }

  function nodeOf(frac) { return Math.floor(frac * 1039); }

  function buildPayload() {
    var standings = field.map(function (c, i) {
      return {
        id: c.id, pos: i + 1, no: c.no, name: c.name, cc: c.cc,
        gap: i === 0 ? 0 : c.gap, fl: c.fl,
        node: nodeOf(Math.max(0, st.lapF - (c.gap * 0.004) % 1))
      };
    });

    var i = myIdx();
    var ahead = i > 0 ? field[i - 1] : null;
    var aheadGap = ahead ? field[i].gap - ahead.gap : 99;
    var brk = Math.max(0, Math.min(1, Math.sin(st.t * 0.7) * 0.9 - 0.2));
    var thr = Math.max(0, 1 - brk * 1.4);
    var g = Math.abs(Math.sin(st.t * 0.5) * 1.85);
    var rc = aheadGap < 0.75 ? 'draft' : (aheadGap < 1.8 ? 'follow' : 'free');
    var zone = brk > 0.5 ? 'threshold_brake' : (brk > 0.1 ? 'trail_brake' : 'flat_out');
    var spd = 62 + Math.sin(st.t * 0.35) * 12 - brk * 28; // m/s

    return {
      enabled: true,
      focusedVehicleId: ME,
      totalCars: 20,
      session: {
        mission: '001-Scintilla',
        sessionTime: 1500 + st.t,
        lap: st.lap,
        laps: st.laps,
        green: st.flag === 'green'
      },
      flag: st.flag,
      standings: standings,
      events: st.events.length ? [st.events.shift()] : [],
      vehicles: [{
        id: ME,
        competing: true,
        isPlayer: false,
        name: 'R. VOSS',
        node: nodeOf(st.lapF),
        speed: spd,
        lap: st.lap,
        lapProgress: st.lapF,
        phase: 'racing',
        plan: {
          node: nodeOf(st.lapF),
          zone: zone,
          racecraft: rc,
          lateralG: g,
          frictionUtilization: Math.round(82 + Math.sin(st.t * 0.9) * 14) / 100,
          entrySpeed: 45,
          reason: 'harness'
        },
        actuator: {
          active: true,
          throttle: thr,
          brake: brk,
          steering: Math.sin(st.t * 0.8) * 0.6
        }
      }]
    };
  }

  function broadcast(payload) {
    var injector = angular.element(document.querySelector('[ng-app]')).injector();
    if (!injector) return;
    var root = injector.get('$rootScope');
    if (root.$$phase) {
      root.$broadcast('GT3RaceState', payload);
    } else {
      root.$apply(function () { root.$broadcast('GT3RaceState', payload); });
    }
  }

  function status() {
    var el = document.getElementById('demostatus');
    if (el) {
      el.textContent = 'LAP ' + st.lap + '/' + st.laps + ' \u00b7 FLAG ' + st.flag.toUpperCase() +
        ' \u00b7 P' + (myIdx() + 1) + ' \u00b7 T+' + Math.floor(st.t) + 's';
    }
  }

  function loop() {
    if (paused) return;
    tick();
    broadcast(buildPayload());
    status();
  }

  window.Demo = {
    start: function () {
      resetState();
      if (timer) clearInterval(timer);
      timer = setInterval(loop, 100);
    },
    reset: function () { this.start(); },
    pause: function () { paused = !paused; }
  };

  window.addEventListener('load', function () {
    // give Angular a beat to finish bootstrapping the directive
    setTimeout(function () { window.Demo.start(); }, 300);
  });
})();
