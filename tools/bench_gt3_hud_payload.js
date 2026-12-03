/*
 * Per-broadcast HUD cost benchmark.
 *
 * Mounts every installed GT3 app exactly the way the game does (VM + stubbed
 * angular/bngApi/Date), then times how long each app spends handling one
 * 'GT3RaceState' broadcast. The payload is the v4 contract produced by
 * gt3RaceControl.buildV4 with a full six-car field, a ~900-sample fastest-lap
 * reference trace on the player row and pilot rows for every car.
 *
 * The listener runs through scope.$evalAsync, which the harness executes
 * immediately (as the existing HUD tests do), so the number below is the JS
 * work per broadcast, not the Angular digest or CEF paint that follows it.
 *
 *   node tools/bench_gt3_hud_payload.js [iterations]
 */
const fs = require('fs');
const path = require('path');

const APPS = fs.readdirSync('ui/modules/apps', { withFileTypes: true })
  .filter(e => e.isDirectory() && fs.existsSync(path.join('ui/modules/apps', e.name, 'app.js')))
  .map(e => e.name)
  .sort();

let now = 10000;
function mount(name) {
  let factory;
  const handlers = {}, ticks = [];
  const timers = [];
  const interval = f => { ticks.push(f); return f; };
  interval.cancel = () => {};
  const timeout = (f, delay) => {
    const t = { f, at: now + (delay || 0) };
    if (!delay) { f(); return t; }
    timers.push(t);
    return t;
  };
  timeout.cancel = t => {
    if (!t) return;
    const i = timers.indexOf(t);
    if (i >= 0) timers.splice(i, 1);
  };
  const angular = { module: () => ({ directive: (_, f) => { factory = f; } }) };
  const context = {
    Date: { now: () => now }, console,
    // CrewChief takes its root from `window`, so the window has to expose the
    // same angular the rest of the apps see.
    window: { console, angular, addEventListener: () => {}, removeEventListener: () => {} },
    angular,
    bngApi: { engineLua: () => {} },
    StreamsManager: { add: () => {}, remove: () => {} }
  };
  vmRun(name, context);
  if (Array.isArray(factory)) factory = factory[factory.length - 1];
  const scope = { $on: (event, f) => { handlers[event] = f; }, $evalAsync: f => f() };
  factory(interval, timeout).link(scope, [{ clientHeight: 430, clientWidth: 1000, querySelector: () => null }]);
  return {
    scope,
    send: data => handlers.GT3RaceState && handlers.GT3RaceState(null, data),
    tick: () => ticks.forEach(f => f())
  };
}
function vmRun(name, context) {
  const vm = require('vm');
  vm.runInNewContext(fs.readFileSync(path.join('ui/modules/apps', name, 'app.js'), 'utf8'), context);
}

/* --------------------------------------------------------------- payload ---- */
const CARS = [
  { id: 38204, no: 7, name: 'A. Rossi', style: 'qualifier', pos: 1 },
  { id: 38211, no: 46, name: 'L. Weber', style: 'attacker', pos: 2 },
  { id: 38218, no: 24, name: 'M. Jager', style: 'conservative', pos: 3 },
  { id: 38225, no: 88, name: 'T. Carter', style: 'qualifier', pos: 4 },
  { id: 38232, no: 17, name: 'K. Burton', style: 'consistent', pos: 5 },
  { id: 38239, no: 63, name: 'R. Voss', style: 'qualifier', pos: 6 }
];
const PLAYER_ID = 38239;

// A real 7:10 fastest lap sampled every 0.5 s by the mission (recordTiming).
const TRACE = [];
for (let i = 0; i <= 880; i++) TRACE.push({ f: +(i / 880).toFixed(4), t: +(i * 0.4893).toFixed(3) });

function payload(t) {
  const standings = CARS.map((car, i) => {
    const isPlayer = car.id === PLAYER_ID;
    const lap = 2;
    const lapFrac = (0.11 + i * 0.004 + t * 0.0004) % 1;
    const lapStart = 71.4 + i * 0.8;
    const lapElapsed = lapStart + t;
    return {
      id: car.id, pos: i + 1, no: car.no, name: car.name,
      gap: +(i * 1.35 + Math.sin(t + i) * 0.02).toFixed(3),
      interval: +(1.2 + i * 0.11).toFixed(3),
      lap, lapFrac, node: 520 + i * 3,
      lastLap: 430.65 + i * 0.4, bestLap: 430.65 + i * 0.4, bestLapNo: 1,
      sectors: [148.2 + i * 0.13, 146.5 + i * 0.1, 135.9 + i * 0.07],
      lastSectors: [151.25, 146.42, 132.79],
      sectorBest: [148.05, 146.3, 132.71],
      sectorCrossing: { lap, sector: 2, time: 146.5 + i * 0.1, previousBest: 146.9, at: t - 12 },
      lastLapNo: 1, lapElapsed, totalTime: null, finished: false,
      referenceTrace: isPlayer ? TRACE : undefined,
      referenceLapTime: isPlayer ? 430.65 : undefined,
      referenceLapNo: isPlayer ? 1 : undefined,
      aiControlled: true, inPit: i === 4 ? true : undefined,
      blueFlag: i === 5 ? true : undefined,
      isPlayer: isPlayer ? true : undefined
    };
  });
  const player = {
    id: PLAYER_ID, pos: 6, lap: 2, lastLap: 432.7, bestLap: 430.65, interval: 1.2,
    gapLeader: 6.2, lapElapsed: 143.2 + t, lapFrac: 0.31, referenceLapTime: 430.65,
    referenceLapNo: 1, lastSectors: [151.25, 146.42, 132.79], sectorBest: [148.05, 146.3, 132.71],
    aiControlled: true, finished: false, totalTime: null,
    draft: { state: 'approaching', gap: 1.2, level: 0.52 }
  };
  const vehicles = CARS.map(car => ({
    id: car.id, isPlayer: car.id === PLAYER_ID ? true : undefined, aiControlled: true,
    no: car.no, name: car.name, pos: car.pos, lap: 2, gap: car.pos * 1.35, interval: 1.2,
    lastLap: 432.7, bestLap: 430.65, speed: 61.4, phase: 'corner', status: car.pos === 2 ? 'ATTACKING' : undefined,
    plan: car.pos < 3 ? {
      targetSpeed: 61.2, zone: 'braking', curvatureDemand: 0.031, kappaAhead: 0.028,
      aggression: 1.42, safetyFactor: 1.05, turnForceCoef: 1.95, frictionMult: 1.01
    } : undefined,
    actuator: car.pos < 3 ? {
      throttle: 0.12, brake: 0.84, steering: -0.21, gear: 4, rpm: 6800, latG: 1.42
    } : undefined
  }));
  return {
    version: 4,
    session: {
      track: 'NORDSCHLEIFE', series: 'GT3', name: 'RACE 01', lap: 2, laps: 5,
      sessionTime: 512.4 + t, state: 'racing', finishTime: null, finished: false,
      green: true, rollingStart: true, phase: 'RACING', aiMode: true, cars: 6,
      nodeCount: 1039, sectorCount: 3, sectorFracs: [0, 1 / 3, 2 / 3]
    },
    playerId: PLAYER_ID,
    standings,
    fastestLap: { id: 38204, no: 7, name: 'A. Rossi', time: 430.65, lap: 1 },
    flags: { session: 'green' },
    events: [
      { type: 'info', text: 'GREEN FLAG', t: 470.2, key: 'green:s1' },
      { type: 'purple', text: 'FASTEST LAP S1', t: 451.7, key: 'purple:s1' }
    ],
    focusedVehicleId: PLAYER_ID,
    vehicles,
    player
  };
}

/* ------------------------------------------------------------------ bench ---- */
const iterations = Math.max(20, parseInt(process.argv[2], 10) || 300);
const results = [];
let totalPerBroadcast = 0;
for (const name of APPS) {
  const app = mount(name);
  // Warm-up: first payload builds every string / history buffer.
  for (let i = 0; i < 5; i++) app.send(payload(i));
  const started = process.hrtime.bigint();
  for (let i = 0; i < iterations; i++) app.send(payload(i * 0.1));
  const elapsed = Number(process.hrtime.bigint() - started) / 1e6;
  const ms = elapsed / iterations;
  results.push({ name, ms });
  totalPerBroadcast += ms;
}
results.sort((a, b) => b.ms - a.ms);
console.log(`GT3 HUD payload cost - ${APPS.length} apps, ${iterations} broadcasts each, six-car v4 payload`);
console.log('app'.padEnd(20) + 'ms per broadcast');
for (const r of results) console.log(r.name.padEnd(20) + r.ms.toFixed(4));
console.log('-'.repeat(34));
console.log('total'.padEnd(20) + totalPerBroadcast.toFixed(4) + `  (${(1000 / totalPerBroadcast).toFixed(0)} broadcasts/s of JS budget per 1 ms)`);

// Second pass: identical payload repeated. Anything that still costs time here
// is work the app could have skipped because nothing it displays changed.
let redundant = 0;
for (const r of results) {
  const app = mount(r.name);
  const data = payload(3);
  for (let i = 0; i < 5; i++) app.send(data);
  const started = process.hrtime.bigint();
  for (let i = 0; i < iterations; i++) app.send(data);
  redundant += Number(process.hrtime.bigint() - started) / 1e6 / iterations;
}
console.log('identical payload total'.padEnd(34) + redundant.toFixed(4));
