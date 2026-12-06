/* GT3 garage harness feed: broadcasts GT3SessionFlow at 4 Hz, mirroring
   lua/ge/extensions/gt3SessionFlow.lua, and turns the rail's engine calls into
   local state changes so the page drives like the in-game card.

   Flags: ?notready=1 (car still settling), ?frame=1 (detail camera),
          ?preview=1 (open the fullscreen camera preview), ?trackside=1. */
(function () {
  'use strict';

  var query = location.search;
  function flag(name) { return query.indexOf(name) >= 0; }
  var ME = 38212;

  var state = {
    token: 7,
    phase: 'GARAGE_WARMUP',
    ready: !flag('notready'),
    waiting: flag('notready'),
    camera: flag('frame') ? 'frame' : flag('trackside') ? 'trackside' : 'pit',
    cameraAngle: flag('frame') ? 3 : 1,
    followCar: null,
    driverChoice: 'human',
    driverProfile: false,
    gridSlot: 1,
    gridSize: 6,
    setup: {fuel: 62, bias: 60, tc: 7, abs: 3, frontPressure: 29, rearPressure: 28, wing: 8},
    presets: [],
    field: [],
    lastRun: null,
    history: []
  };
  // The engine's two setups: what the car was built with, and the changes on
  // top of it. The card diffs, Undo and Revert all work against baseSetup.
  state.baseSetup = Object.assign({}, state.setup);
  state.changes = {};

  /* ?results=1 drives the debrief: a finished run with a full classification,
     one earlier run for the personal-best comparison, and a retirement. */
  if (flag('results')) {
    state.lastRun = {
      gridSlot: 3, finishPos: 2, bestLap: 101.234, lastLap: 102.107, fuelUsed: 58.4, laps: 4,
      track: 'N\u00dcRBURGRING NORDSCHLEIFE', driver: 'human', at: 1764970000, gridSize: 6,
      personalBest: 101.234, isPersonalBest: true,
      sectors: {1: 0.214, 2: 0.052, 3: 0.381},
      setup: {fuel: 62, bias: 60, tc: 7, abs: 3, frontPressure: 29, rearPressure: 28, wing: 8},
      classification: [
        {pos: 1, startPos: 2, no: 9, name: 'M. JAGER', gap: 0, bestLap: 100.512, status: 'Finished'},
        {pos: 2, startPos: 3, no: 48, name: 'R. VOSS', gap: 1.842, bestLap: 101.234, status: 'Finished', isPlayer: true, fastest: true},
        {pos: 3, startPos: 1, no: 22, name: 'K. BURTON', gap: 12.4, bestLap: 102.1, status: 'Finished'},
        {no: 5, startPos: 4, name: 'L. MORETTI', bestLap: 102.93, status: 'DNF', reason: 'crash', lap: 2},
        {no: 11, startPos: 5, name: 'T. CARTER', bestLap: 103.41, status: 'Unfinished', lap: 3},
        {no: 24, startPos: 6, name: 'A. MILLER', bestLap: 104.02, status: 'Unfinished', lap: 3, ai: true}
      ]
    };
    state.history = [{track: 'N\u00dcRBURGRING NORDSCHLEIFE', bestLap: 101.652, fuelUsed: 57.1,
      driver: 'human'}];
  }

  var field = [
    {id: ME, number: 48, name: 'R. VOSS', player: true},
    {id: 38213, number: 9, name: 'M. J\\u00c4GER'},
    {id: 38214, number: 5, name: 'L. MORETTI'},
    {id: 38215, number: 11, name: 'T. CARTER'},
    {id: 38216, number: 22, name: 'K. BURTON'},
    {id: 38217, number: 24, name: 'A. MILLER'}
  ];

  var clock = 0;
  var lastCall = null;

  function buildField() {
    return field.map(function (car, index) {
      return {
        id: car.id,
        number: car.number,
        name: car.name,
        player: car.player || undefined,
        pos: index + 1,
        speed: 18 + (index * 3) % 40,
        state: 'moving'
      };
    });
  }

  function payload() {
    return {
      version: 1,
      token: state.token,
      phase: state.phase,
      ready: state.ready,
      waiting: state.waiting,
      error: null,
      camera: state.camera,
      cameraAngle: state.cameraAngle,
      trackside: state.camera === 'trackside' || undefined,
      followCar: state.followCar,
      driverChoice: state.driverChoice,
      driverMode: state.driverChoice,
      setup: state.setup,
      setupDirty: false,
      edited: Object.keys(state.changes).length > 0,
      changes: state.changes,
      baseSetup: state.baseSetup,
      presets: state.presets,
      gridSlot: state.gridSlot,
      gridSize: state.gridSize,
      fuelRate: 2.6,
      intent: {gridSlot: state.gridSlot, camera: state.camera, driverMode: state.driverChoice, driverProfile: state.driverProfile},
      lastRun: state.lastRun,
      history: state.history,
      blockers: [],
      field: buildField(),
      staging: {prepared: true, geared: 6, total: 6}
    };
  }

  function applyEngineCall(code) {
    var match = /gt3SessionFlow\.(\w+)\(([^)]*)\)/.exec(code);
    if (!match) return;
    var method = match[1];
    var args = match[2].split(',').map(function (arg) {
      var text = arg.trim().replace(/^"|"$/g, '');
      return isNaN(Number(text)) || text === '' ? text : Number(text);
    });
    // args[0] is the session token; the interesting value follows it.
    var value = args[1];
    lastCall = code;
    if (method === 'setCamera' && typeof value === 'string') state.camera = value;
    else if (method === 'setCameraAngle') state.cameraAngle = value;
    else if (method === 'followCar') { state.followCar = value; state.camera = 'trackside'; }
    else if (method === 'followLeader' || method === 'followNext') state.followCar = 38213;
    else if (method === 'selectGrid' || method === 'setGridSlot') state.gridSlot = value;
    else if (method === 'toggleDriverProfile') state.driverProfile = !state.driverProfile;
    else if (method === 'changeSetup') {
      state.setup[args[1]] = args[2];
      if (args[2] === state.baseSetup[args[1]]) delete state.changes[args[1]];
      else state.changes[args[1]] = args[2];
    }
    else if (method === 'resetSetup') { state.setup = Object.assign({}, state.baseSetup); state.changes = {}; }
    else if (method === 'setDriverMode') state.driverChoice = value;
    else if (method === 'requestStart') state.phase = 'STAGING_ROLLING';
    var status = document.getElementById('status');
    var cameras = ['setCamera', 'setCameraAngle', 'followCar', 'followLeader', 'followNext'];
    if (status) {
      status.textContent = cameras.indexOf(method) >= 0
        ? 'engine: ' + method + ' \\u2192 ' + state.camera + (state.camera === 'frame' ? ' ' + state.cameraAngle : '')
        : 'engine: ' + method;
    }
  }

  window.bngApi = {engineLua: function (code) { applyEngineCall(String(code)); }};
  window.StreamsManager = {add: function () {}, remove: function () {}};

  // The app's HUD stage hides itself during the garage, but it still expects a
  // race feed: without one it shows "awaiting race feed" over the card.
  function raceFeed() {
    var cars = buildField();
    return {
      version: 4,
      session: {track: 'NORDSCHLEIFE', series: 'GT3', name: 'RACE 01', lap: 2, laps: 4,
        sessionTime: 1512, state: 'racing', cars: cars.length, nodeCount: 1039},
      playerId: ME,
      standings: cars.map(function (car, index) {
        return {id: car.id, pos: index + 1, no: car.number, name: car.name, gap: index * 1.4,
          lap: 2, lapFrac: (0.54 - index * 0.006) % 1};
      }),
      flags: {session: 'green'},
      vehicles: []
    };
  }

  function broadcast() {
    var injector = angular.element(document.querySelector('[ng-app]')).injector();
    if (!injector) return;
    var root = injector.get('$rootScope');
    var data = payload();
    var race = raceFeed();
    if (root.$$phase) { root.$broadcast('GT3SessionFlow', data); root.$broadcast('GT3RaceState', race); }
    else root.$apply(function () { root.$broadcast('GT3SessionFlow', data); root.$broadcast('GT3RaceState', race); });
    var status = document.getElementById('status');
    if (status && !lastCall) {
      status.textContent = 'GT3SessionFlow @ 4 Hz \\u00b7 ' + state.phase + ' \\u00b7 ' +
        state.camera + (state.camera === 'frame' ? ' ' + state.cameraAngle : '');
    }
  }

  window.addEventListener('load', function () {
    setTimeout(function () {
      broadcast();
      setInterval(function () {
        clock += 0.25;
        broadcast();
      }, 250);
      if (flag('preview')) {
        var tries = 0;
        var iv = setInterval(function () {
          var toggle = document.querySelector('.garage-preview-toggle');
          tries++;
          if (toggle) { clearInterval(iv); toggle.click(); }
          else if (tries > 40) clearInterval(iv);
        }, 100);
      }
    }, 250);
  });

  window.garageHarness = state;
})();
