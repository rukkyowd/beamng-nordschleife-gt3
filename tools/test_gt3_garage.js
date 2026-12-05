// Exercise the garage camera rail: payload -> rail state, clicks -> engine calls.
const fs = require('fs');
const vm = require('vm');
const assert = require('assert');

let now = 10000;
let calls = [];

function mount(name) {
  let factory;
  const handlers = {};
  const ticks = [];
  const timers = [];
  const interval = f => { ticks.push(f); return f; };
  interval.cancel = () => {};
  const timeout = (f, delay) => {
    const t = {f, at: now + (delay || 0), cancelled: false};
    if (!delay) { f(); return t; }
    timers.push(t);
    return t;
  };
  timeout.cancel = t => { if (t) t.cancelled = true; };
  const context = {
    Date: {now: () => now},
    console,
    JSON,
    Math,
    window: {
      console,
      addEventListener: () => {},
      removeEventListener: () => {},
      document: {hidden: false, addEventListener: () => {}, removeEventListener: () => {}}
    },
    angular: {
      module: () => ({directive: (_, f) => { factory = f; }}),
      copy: value => JSON.parse(JSON.stringify(value))
    },
    bngApi: {engineLua: code => { calls.push(String(code)); }},
    StreamsManager: {add: () => {}, remove: () => {}}
  };
  vm.runInNewContext(fs.readFileSync(`ui/modules/apps/${name}/app.js`, 'utf8'), context);
  if (Array.isArray(factory)) factory = factory[factory.length - 1];
  const scope = {$on: (event, f) => { handlers[event] = f; }, $evalAsync: f => f()};
  const element = [{clientHeight: 1080, clientWidth: 1920, querySelector: () => null}];
  factory(interval, timeout).link(scope, element);
  function advance(ms) {
    now += ms;
    for (let guard = 0; guard < 200; guard++) {
      let idx = -1, best = Infinity;
      for (let i = 0; i < timers.length; i++) {
        if (!timers[i].cancelled && timers[i].at <= now && timers[i].at < best) { best = timers[i].at; idx = i; }
      }
      if (idx < 0) break;
      const t = timers.splice(idx, 1)[0];
      t.f();
    }
  }
  return {scope, advance, send: data => handlers.GT3SessionFlow(null, data)};
}

const app = mount('GT3RaceEvents');
const scope = app.scope;

function session(overrides) {
  return Object.assign({
    token: 7,
    phase: 'GARAGE_WARMUP',
    ready: true,
    waiting: false,
    camera: 'pit',
    cameraAngle: 1,
    setup: {fuel: 40, bias: 60, tc: 7, abs: 3, frontPressure: 29, rearPressure: 29, wing: 8},
    gridSlot: 1,
    gridSize: 1,
    field: [{id: 11, player: true, speed: 0, state: 'stopped'}],
    followCar: null
  }, overrides || {});
}

app.send(session({camera: 'frame', cameraAngle: 3}));
assert.strictEqual(scope.garageCamera, 'frame', 'the payload must drive the rail');
assert.strictEqual(scope.garageAngle, 3, 'the payload must drive the framing angle');

// The rail exists in every phase of the garage, and only pit/detail work before
// the car is ready.
app.send(session({ready: false, camera: 'pit'}));
assert.strictEqual(scope.cameraReady('pit'), true);
assert.strictEqual(scope.cameraReady('frame'), true);
assert.strictEqual(scope.cameraReady('trackside'), false);
assert.strictEqual(scope.cameraReady('chase'), false);
assert.ok(/ready/.test(scope.cameraHint({mode: 'trackside', label: 'Trackside'})),
  'a disabled mode must say why');
app.send(session({ready: true, camera: 'pit'}));

// Camera clicks.
calls = [];
scope.setGarageCamera('trackside');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setCamera(7,"trackside")') >= 0,
  'a camera click must reach the engine: ' + calls.join(' | '));

// Target chips: Me, Leader, Next.
scope.followMe();
assert.ok(calls.indexOf('extensions.gt3SessionFlow.followCar(7,11)') >= 0,
  'Me must target the player car: ' + calls.join(' | '));
scope.followLeaderCar();
assert.ok(calls.indexOf('extensions.gt3SessionFlow.followLeader(7)') >= 0,
  'Leader must ask the engine for the furthest car');
scope.followNextCar();
assert.ok(calls.indexOf('extensions.gt3SessionFlow.followNext(7)') >= 0,
  'Next must cycle the field');

// The target chip lights up only for the player's car.
app.send(session({camera: 'trackside', followCar: 11}));
assert.strictEqual(scope.targetIsPlayer(), true);
app.send(session({camera: 'trackside', followCar: 12}));
assert.strictEqual(scope.targetIsPlayer(), false);

// Framing angles.
app.send(session({camera: 'frame', cameraAngle: 1}));
calls = [];
scope.setGarageAngle(2);
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setCameraAngle(7,2)') >= 0,
  'an angle click must reach the engine');
assert.strictEqual(scope.garageAngle, 2);
calls = [];
scope.setGarageAngle(9);
assert.strictEqual(calls.length, 0, 'an unknown angle must not be sent');

// Preview is a local view change: it must not re-send the camera.
calls = [];
scope.togglePreview();
assert.strictEqual(scope.previewOnly, true);
assert.strictEqual(calls.length, 0, 'the preview toggle must not touch the camera');

// The rail auto-dims after four seconds and wakes on interaction.
app.advance(4100);
assert.strictEqual(scope.railDim, true, 'the rail must dim when idle');
scope.wakeRail();
assert.strictEqual(scope.railDim, false, 'interaction must wake the rail');

// Diagnostics dump.
calls = [];
scope.dumpGarageLog();
assert.ok(calls.indexOf('extensions.gt3SessionFlow.dumpLog()') >= 0,
  'the diagnostics dump must reach the engine log');

console.log('PASS garage rail: payload state, six modes, targets, angles, preview, auto-dim, dump');
