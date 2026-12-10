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
assert.strictEqual(scope.cameraReady('cockpit'), false, 'the cockpit waits for the car');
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
scope.togglePreview();

// The cockpit is the garage front door: two screens, a closed card, and a
// click that opens the right-hand drawer on the wide Pit box.
app.send(session({camera: 'cockpit', ready: true}));
assert.strictEqual(scope.garageCardOpen, false, 'the card must start closed');
assert.ok(scope.garageCameras.some(function (c) { return c.mode === 'cockpit'; }),
  'the camera rail must offer the cockpit');
assert.strictEqual(scope.cameraReady('cockpit'), true);
calls = [];
scope.openGarageCard('setup');
assert.strictEqual(scope.garageCardOpen, true, 'a car screen must open the card');
assert.strictEqual(scope.garageCardFocus, 'setup', 'the car screen opens the setup sheet');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setCamera(7,"pit")') >= 0,
  'a screen click must seat the wide pit box: ' + calls.join(' | '));
scope.closeGarageCard();
assert.strictEqual(scope.garageCardOpen, false, 'View bay must close the card');
calls = [];
scope.openGarageCard('session');
assert.strictEqual(scope.garageCardFocus, 'session', 'the session screen opens the brief');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setCamera(7,"pit")') >= 0,
  'the session screen must ease to the pit box too');
// A fresh session starts closed, whatever the previous card did.
app.send(session({token: 8, camera: 'cockpit'}));
assert.strictEqual(scope.garageCardOpen, false, 'a fresh session must start closed');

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

// Tyres: the payload drives the card and a click reaches the engine through
// KTS, with 'auto' standing in for the per-wheel preheat target.
app.send(session({tyres: {available: true, compound: 'soft', preheatMode: 'quick', preheatTemp: 105}}));
assert.strictEqual(scope.tyres.available, true);
assert.strictEqual(scope.tyres.compound, 'soft');
assert.strictEqual(scope.tyres.preheatMode, 'quick');
assert.strictEqual(scope.tyres.preheatTemp, 105);
// The as-it-sits panel reads the same state: compound tone, preheat label and
// the position of an explicit target in the 60-200 C range.
assert.strictEqual(scope.compoundTone('supersoft'), 'ty-supersoft');
assert.strictEqual(scope.compoundTone(null), 'ty-none');
assert.strictEqual(scope.preheatLabel(), 'Quick \u00B7 105 \u00B0C');
calls = [];
scope.setTyreCompound('hard');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setCompound(7,"hard")') >= 0,
  'a compound click must send only the compound: ' + calls.join(' | '));
assert.strictEqual(calls.length, 1, 'a compound click must not resend preheat: ' + calls.join(' | '));
calls = [];
scope.stepPreheatTemp(5);
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setPreheatTemp(7,110)') >= 0,
  'the preheat stepper must send only the target: ' + calls.join(' | '));
assert.strictEqual(calls.length, 1, 'a temperature step must not resend the compound');
calls = [];
scope.setTyreCompound('intermediate');
assert.strictEqual(calls.length, 0, 'an unknown compound must not be sent');
// The rail is inert without KTS, and says so through `available`.
app.send(session({tyres: {available: false, compound: 'medium', preheatMode: 'soaked', preheatTemp: null}}));
calls = [];
scope.setTyreCompound('soft');
scope.setTyrePreheat('quick');
assert.strictEqual(calls.length, 0, 'KTS-less tyres must not send engine calls');
// No explicit target travels as 'auto' so Lua can fall back to the per-wheel one.
app.send(session({tyres: {available: true, compound: 'medium', preheatMode: 'soaked', preheatTemp: 105}}));
scope.tyres.preheatTemp = null;
calls = [];
scope.setTyrePreheat('cold');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setPreheatMode(7,"cold")') >= 0,
  'a preheat click must send only the mode: ' + calls.join(' | '));
assert.strictEqual(calls.length, 1, 'a preheat click must not resend the compound');
// Stepping and then clearing returns to the per-wheel default.
scope.tyres.preheatTemp = 110;
calls = [];
scope.clearPreheatTemp();
assert.strictEqual(scope.tyres.preheatTemp, null);
assert.strictEqual(scope.preheatLabel(), 'Cold \u00B7 auto');
assert.ok(calls.indexOf('extensions.gt3SessionFlow.setPreheatTemp(7,"auto")') >= 0,
  'clearing the target must send auto: ' + calls.join(' | '));

// A lap on another compound is a different car: no versus-previous delta, and
// the card names the compound it declined to compare.
app.send(session({
  tyres: {available: true, compound: 'medium', preheatMode: 'soaked', preheatTemp: null},
  garage: {setup: {fuel: 40, bias: 60, tc: 7, abs: 3, frontPressure: 29, rearPressure: 29, wing: 8}},
  lastRun: {compound: 'soft', driver: 'human', bestLap: 420, fuelUsed: 8, setup: {}},
  history: [{track: 'nord', driver: 'human', bestLap: 418, fuelUsed: 8, compound: 'soft'}]
}));
assert.strictEqual(scope.runView.lapDeltaText, '', 'a lap on another compound must not produce a delta');
assert.strictEqual(scope.runView.fuelDeltaText, '', 'a lap on another compound must not produce a fuel delta');
assert.ok(/Soft/.test(scope.runView.compoundText),
  'the card must name the compound it skipped: ' + scope.runView.compoundText);
// Same compound compares as before.
app.send(session({
  tyres: {available: true, compound: 'soft', preheatMode: 'quick', preheatTemp: 105},
  lastRun: {compound: 'soft', driver: 'human', bestLap: 420, fuelUsed: 8, setup: {}},
  history: [{track: 'nord', driver: 'human', bestLap: 418, fuelUsed: 8, compound: 'soft'}]
}));
assert.ok(/vs previous/.test(scope.runView.lapDeltaText), 'the same compound must still compare');
assert.strictEqual(scope.runView.compoundText, '');

console.log('PASS garage rail: payload state, seven modes, targets, angles, preview, auto-dim, dump, tyres');
