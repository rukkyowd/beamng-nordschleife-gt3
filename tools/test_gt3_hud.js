// Exercise installed split apps and combined HUD using one shared broadcast.
const fs = require('fs');
const vm = require('vm');
const assert = require('assert');
let now = 10000;
function mount(name) {
  let factory;
  const handlers = {}, ticks = [];
  let timers = [];
  const interval = f => { ticks.push(f); return f; };
  interval.cancel = () => {};
  const timeout = (f, delay) => {
    const t = {f, at: now + (delay || 0)};
    if (!delay) { f(); return t; }
    timers.push(t);
    return t;
  };
  timeout.cancel = t => {
    if (!t) return;
    const i = timers.indexOf(t);
    if (i >= 0) timers.splice(i, 1);
  };
  const context = {
    Date: {now: () => now}, console,
    window: {console, addEventListener: () => {}, removeEventListener: () => {}},
    angular: {module: () => ({directive: (_, f) => { factory = f; }})},
    bngApi: {engineLua: () => {}},
    StreamsManager: {add: () => {}, remove: () => {}}
  };
  vm.runInNewContext(fs.readFileSync(`ui/modules/apps/${name}/app.js`, 'utf8'), context);
  if (Array.isArray(factory)) factory = factory[factory.length - 1];
  const scope = {$on: (event, f) => { handlers[event] = f; }, $evalAsync: f => f()};
  factory(interval, timeout).link(scope, [{clientHeight: 430, clientWidth: 1000, querySelector: () => null}]);
  function advance(ms) {
    now += ms;
    for (let guard = 0; guard < 200; guard++) {
      let idx = -1, best = Infinity;
      for (let i = 0; i < timers.length; i++) {
        if (timers[i].at <= now && timers[i].at < best) { best = timers[i].at; idx = i; }
      }
      if (idx < 0) break;
      const t = timers.splice(idx, 1)[0];
      t.f();
    }
  }
  return {scope, send: data => handlers.GT3RaceState(null, data), tick: () => ticks.forEach(f => f()), advance,
          stream: streams => handlers.streamsUpdate && handlers.streamsUpdate(null, streams)};
}
const timing = mount('GT3Timing'), tower = mount('GT3Tower');
const combined = mount('GT3RaceControl'), pilot = mount('GT3Pilot');
const leaderboard = mount('GT3Leaderboard');
const apps = [timing, tower, combined, pilot, leaderboard];
const data = {
  session: {cars: 3, state: 'racing', sessionTime: 100, laps: 3}, playerId: 30,
  standings: [
    {id: 30, pos: 3, isPlayer: true, gap: 3.5, lastLap: 443.04},
    {id: 10, pos: 1, gap: 0}, {id: 20, pos: 2, gap: 2}
  ],
  vehicles: [{id: 30, isPlayer: true}, {id: 10, competing: true}], focusedVehicleId: 30
};
const original = JSON.stringify(data);
// Timing must work before the tower, without borrowing its annotations.
apps.forEach(app => app.send(data));
assert.equal(timing.scope.hud.me.index + 1, 3, 'timing independently derives displayed position');
assert.equal(tower.scope.hud.field.find(c => c.isMe).index + 1, 3);
assert.equal(combined.scope.hud.me.index + 1, 3);
assert.equal(leaderboard.scope.hud.me.index + 1, 3, 'live layout leaderboard agrees with timing');
assert.equal(timing.scope.hud.ahead.id, 20);
assert.equal(timing.scope.hud.aheadGap, '1.5');
assert.equal(timing.scope.hud.lastLap, '7:23.040');
assert.equal(JSON.stringify(data), original, 'broadcast rows remain unmodified');
apps.slice().reverse().forEach(app => app.send(data));
assert.equal(timing.scope.hud.me.index + 1, 3, 'listener order does not change position');
data.standings[0].interval = 1.75;
apps.forEach(app => app.send(data));
for (const app of [timing, combined]) assert.equal(app.scope.hud.aheadGap, '1.8', 'adjacent interval is not reconstructed from independent leader gap estimates');
data.playerId=20;data.standings[0].isPlayer=false;
apps.forEach(app => app.send(data));
for (const app of [timing, combined]) assert.equal(app.scope.hud.behindGap, '1.8', 'behind gap uses following car interval');
data.playerId=30;data.standings[0].isPlayer=true;
for (const app of [pilot, combined]) {
  assert.equal(app.scope.hud.pilot.id, 10, 'human focus is excluded from AI pilot selection');
  app.send({vehicles: [{id: 40, competing: true}], focusedVehicleId: 40});
  assert.equal(app.scope.hud.pilot.id, 40, 'deleted selection follows the new racer');
  app.send({vehicles: []});
  assert.equal(app.scope.hud.pilot, null, 'empty roster clears pilot');
  assert.equal(app.scope.zone({reason: 'traffic_closing', zone: 'lift'}), 'TRAFFIC LIFT');
  assert.equal(app.scope.tactic({racecraft: 'draft'}), 'SLIPSTREAM DRAFT');
  assert.equal(app.scope.zone({zone: 'braking'}), 'BRAKING');
  assert.equal(app.scope.zone({zone: 'partial_throttle'}), 'PARTIAL THROTTLE');
  assert.equal(app.scope.tactic({racecraft: 'hold_lane'}), 'SIDE-BY-SIDE');
  app.send({vehicles: [{id: 30, isPlayer: true, aiControlled: true}, {id: 10}], focusedVehicleId: 30});
  assert.equal(app.scope.hud.pilot.id, 30, 'AI-controlled supplied car follows camera focus');
  app.send({vehicles: [{id: 30, isPlayer: true, aiControlled: false}, {id: 10}], focusedVehicleId: 30});
  assert.equal(app.scope.hud.pilot.id, 10, 'human control still excludes supplied car');
  app.send(data);
}
assert.equal(pilot.scope.tactic(null), 'AWAITING SNAPSHOT', 'pilot drawer has an explicit no-snapshot state');
assert.equal(pilot.scope.steerPct(null), 50, 'missing steering rests on the centerline');
assert.equal(pilot.scope.num(null, 1), '\u2014', 'missing pilot metrics render as an em dash');
assert.equal(pilot.scope.pct(0.42), 42);

// Row tags and the new strip states are driven only by published fields.
const relative = mount('GT3Relative'), draft = mount('GT3Draft');
const ticker = mount('GT3Ticker'), cluster = mount('GT3Cluster');
const tags = JSON.parse(JSON.stringify(data));
tags.standings[0].inPit = true;
tags.standings[0].blueFlag = true;
relative.send(tags);
leaderboard.send(tags);
assert.equal(relative.scope.hud.me.inPit, true, 'relative keeps the pit tag');
assert.equal(relative.scope.hud.me.blueFlag, true, 'relative keeps the blue-flag tag');
assert.equal(leaderboard.scope.hud.me.inPit, true, 'leaderboard keeps the pit tag');
const base = JSON.parse(JSON.stringify(tags));
base.standings[0].pos = 3;
relative.send(base);
const moved = JSON.parse(JSON.stringify(base));
moved.standings[0].pos = 1;
relative.send(moved);
assert.equal(relative.scope.hud.posDelta, '\u25B2 2', 'a double pass reports the position gain');
assert.equal(relative.scope.hud.posChanged, true, 'a position change highlights the row');

const flagged = JSON.parse(JSON.stringify(data));
flagged.session.state = 'racing';
flagged.session.lap = 2;
flagged.session.laps = 4;
flagged.flags = {session: 'yellow'};
flagged.standings[0].sectors = [100, 101, 102];
flagged.standings[0].sectorBest = [100, 100, 100];
timing.send(flagged);
assert.equal(timing.scope.hud.flag, 'yellow', 'timing strip follows the flag');
assert.equal(timing.scope.hud.flagText, 'YELLOW FLAG');
assert.equal(timing.scope.hud.lap, 2, 'timing strip shows the current lap');
assert.equal(timing.scope.hud.laps, 4, 'timing strip shows the lap count');
assert.equal(timing.scope.hud.sectors[1].slow, true, 'a sector off the personal best is marked slow');
assert.equal(timing.scope.hud.sectors[0].best, true, 'a matched personal best is marked best');

draft.send(data);
assert.equal(draft.scope.hud.active, false, 'no draft target is clean air');
assert.equal(draft.scope.hud.label, 'CLEAN AIR');
draft.send({player: {draft: {state: 'slipstream', gap: 0.6, level: 0.8}}});
assert.equal(draft.scope.hud.active, true, 'slipstream activates the meter');
assert.equal(draft.scope.hud.label, 'SLIPSTREAM');
assert.equal(draft.scope.hud.gap, '0.6');
assert.equal(draft.scope.hud.seg, 13, 'draft level fills the bar');

ticker.send({session: {state: 'racing', lap: 2, laps: 4},
  events: [{type: 'yellow', text: 'YELLOW FLAG SECTOR 2', t: 77}]});
assert.equal(ticker.scope.hud.holding, true, 'a real message holds the ticker');
assert.equal(ticker.scope.hud.tag, 'FLAG');
assert.equal(ticker.scope.hud.cls, 'yellow', 'flag messages use the flag colour');
assert.equal(ticker.scope.hud.msg, 'YELLOW FLAG SECTOR 2');

// A flag preempts an informational hold, then the idle line speaks for the flag.
const preempt = mount('GT3Ticker');
preempt.send({session: {state: 'racing', lap: 2, laps: 4},
  events: [{type: 'info', text: 'PIT LANE OPEN', t: 10, key: 'info-1'}]});
assert.equal(preempt.scope.hud.holding, true);
assert.equal(preempt.scope.hud.msg, 'PIT LANE OPEN');
preempt.send({session: {state: 'racing', lap: 2, laps: 4}, flags: {session: 'yellow'},
  events: [{type: 'yellow', text: 'YELLOW FLAG SECTOR 2', t: 11, key: 'yellow-1'}]});
assert.equal(preempt.scope.hud.msg, 'YELLOW FLAG SECTOR 2', 'yellow preempts an info hold');
assert.equal(preempt.scope.hud.cls, 'yellow');
assert.equal(preempt.scope.hud.holding, true, 'the preempted message restarts the hold clock');
preempt.advance(7000);
assert.equal(preempt.scope.hud.holding, false, 'hold expires to the idle line');
assert.equal(preempt.scope.hud.msg, 'YELLOW FLAG \u2014 CAUTION ON TRACK', 'idle line follows the current yellow flag');
assert.equal(preempt.scope.hud.cls, 'yellow');

// Stable event keys are never replayed, even in the fallback text/lap shape.
preempt.send({session: {state: 'racing', lap: 2, laps: 4}, flags: {session: 'yellow'},
  events: [{type: 'yellow', text: 'YELLOW FLAG SECTOR 2', t: 12, key: 'yellow-1'}]});
assert.equal(preempt.scope.hud.holding, false, 'same event key is ignored');
assert.equal(preempt.scope.hud.msg, 'YELLOW FLAG \u2014 CAUTION ON TRACK');

const dedupe = mount('GT3Ticker');
const dupPayload = {session: {state: 'racing', lap: 2, laps: 4},
  events: [{type: 'info', text: 'PIT LANE OPEN', t: 20, key: 'dup-1'}]};
dedupe.send(dupPayload);
dedupe.send(dupPayload);
dedupe.advance(7000);
assert.equal(dedupe.scope.hud.holding, false, 'duplicate key does not queue a second hold');

// Race Events: first green payload must not wipe, finish time preference and
// the once-per-session card / leader blue-flag guard.
const raceEvents = mount('GT3RaceEvents');
raceEvents.send({session: {state: 'racing', cars: 2, sessionTime: 20, laps: 3},
  playerId: 1, flags: {session: 'green'},
  standings: [{id: 1, pos: 1, lap: 1, isPlayer: true}, {id: 2, pos: 2, lap: 1}]});
assert.equal(raceEvents.scope.hud.wipes.length, 0, 'first payload with green does not wipe');

const finishA = mount('GT3RaceEvents');
finishA.send({session: {state: 'finished', cars: 2, laps: 3, lap: 3, sessionTime: 500, finishTime: 470},
  player: {id: 1, totalTime: 480}, playerId: 1,
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485, bestLap: 440, lastLap: 450}, {id: 2, pos: 2, lap: 3}]});
assert.equal(finishA.scope.hud.finish.totalTime, '7:50.000', 'finishTime wins over player/session totals');

const finishB = mount('GT3RaceEvents');
finishB.send({session: {state: 'finished', cars: 2, laps: 3, lap: 3, sessionTime: 500},
  player: {id: 1, totalTime: 480}, playerId: 1,
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}, {id: 2, pos: 2, lap: 3}]});
assert.equal(finishB.scope.hud.finish.totalTime, '8:00.000', 'player totalTime is the next preference');

const finishC = mount('GT3RaceEvents');
finishC.send({session: {state: 'finished', cars: 2, laps: 3, lap: 3, sessionTime: 500},
  playerId: 1,
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}, {id: 2, pos: 2, lap: 3}]});
assert.equal(finishC.scope.hud.finish.totalTime, '8:20.000', 'sessionTime beats the standing totalTime fallback');

const finishD = mount('GT3RaceEvents');
finishD.send({session: {state: 'finished', cars: 2, laps: 3, lap: 3},
  playerId: 1,
  standings: [{id: 1, pos: 1, lap: 3, isPlayer: true, totalTime: 485}, {id: 2, pos: 2, lap: 3}]});
assert.equal(finishD.scope.hud.finish.totalTime, '8:05.000', 'the player standing totalTime is the last fallback');

const once = mount('GT3RaceEvents');
const finishedPayload = {session: {state: 'finished', cars: 2, laps: 3, lap: 3, sessionTime: 500, finishTime: 470},
  playerId: 1, standings: [{id: 1, pos: 1, lap: 3, isPlayer: true}, {id: 2, pos: 2, lap: 3}]};
once.send(finishedPayload);
assert.ok(once.scope.hud.finish, 'finish card appears');
once.scope.dismissFinish();
assert.equal(once.scope.hud.finish, null);
once.send(finishedPayload);
assert.equal(once.scope.hud.finish, null, 'finish card is not shown twice in one session');
once.send({session: {state: 'racing', cars: 2, laps: 3, lap: 1, sessionTime: 5},
  playerId: 1, standings: [{id: 1, pos: 1, lap: 1, isPlayer: true}, {id: 2, pos: 2, lap: 1}]});
assert.equal(once.scope.hud.finish, null, 'restart clears the finish card');
once.send(finishedPayload);
assert.ok(once.scope.hud.finish, 'a restarted session can show a new finish card');

const blueLeader = mount('GT3RaceEvents');
blueLeader.send({session: {state: 'racing', cars: 2, sessionTime: 60},
  playerId: 1,
  standings: [{id: 1, pos: 1, lap: 2, isPlayer: true}, {id: 2, pos: 2, lap: 3}]});
assert.equal(blueLeader.scope.hud.wipes.length, 0, 'the leader never gets a blue flag');

const blueLapped = mount('GT3RaceEvents');
blueLapped.send({session: {state: 'racing', cars: 2, sessionTime: 60},
  playerId: 1,
  standings: [{id: 2, pos: 1, lap: 3}, {id: 1, pos: 2, lap: 2, isPlayer: true}]});
assert.ok(blueLapped.scope.hud.wipes.some(w => w.color === 'blue'), 'lapped P2 still gets the blue flag');

// The publisher sends the fastest-lap trace only when the reference lap
// changes and at least every 5 s, so the timing panel must keep using the last
// trace it received on the payloads in between.
const traceTiming = mount('GT3Timing');
const withTrace = JSON.parse(JSON.stringify(data));
withTrace.standings[0].lapElapsed = 100;
withTrace.standings[0].lapFrac = 0.5;
withTrace.standings[0].referenceTrace = [{f: 0, t: 0}, {f: 0.5, t: 71}, {f: 1, t: 142}];
withTrace.standings[0].referenceLapNo = 1;
withTrace.standings[0].referenceLapTime = 142;
traceTiming.send(withTrace);
assert.ok(traceTiming.scope.hud.liveDelta, 'live delta is computed from the reference trace');
const noTrace = JSON.parse(JSON.stringify(withTrace));
delete noTrace.standings[0].referenceTrace;
noTrace.standings[0].lapElapsed = 101;
traceTiming.send(noTrace);
assert.ok(traceTiming.scope.hud.liveDelta, 'the last reference trace survives a payload that omits it');
const newTrace = JSON.parse(JSON.stringify(withTrace));
newTrace.standings[0].lapElapsed = 105;
newTrace.standings[0].referenceTrace = [{f: 0, t: 0}, {f: 0.5, t: 70}, {f: 1, t: 140}];
newTrace.standings[0].referenceLapNo = 2;
newTrace.standings[0].referenceLapTime = 140;
traceTiming.send(newTrace);
assert.equal(traceTiming.scope.hud.liveDelta, '+35.00', 'a new reference lap replaces the cached trace');
const clearedTrace = JSON.parse(JSON.stringify(withTrace));
clearedTrace.standings[0].referenceLapNo = undefined;
clearedTrace.standings[0].referenceLapTime = undefined;
traceTiming.send(clearedTrace);
assert.equal(traceTiming.scope.hud.liveDelta, '', 'a reset reference lap drops the cached trace');

cluster.stream({electrics: {wheelspeed: 60, rpmTacho: 7000, gearIndex: 4, fuelVolume: 5,
  fuelCapacity: 100, gt3ABSLevel: 1, gt3TCLevel: 3, gt3EngineMap: 1, gt3PitLimiter: 1},
  engineInfo: [0, 8400]});
assert.equal(cluster.scope.hud.speed, 216, 'cluster converts m/s to km/h');
assert.equal(cluster.scope.hud.gear, 4);
assert.equal(cluster.scope.hud.fuel, '5.0', 'low fuel keeps one decimal');
assert.equal(cluster.scope.hud.fuelCritical, true, '5 % fuel is critical');
assert.equal(cluster.scope.hud.aids.abs, 1, 'cluster shows the ABS level');
assert.equal(cluster.scope.hud.limiter, true, 'cluster shows the pit limiter');
now += 2000;
apps.forEach(app => app.tick());
for (const app of apps) assert.equal(app.scope.hud.feed, false, 'stale broadcast is not live');
assert.equal(pilot.scope.hud.pilot, null, 'stale pilot disappears');

// The parked grid is not a race: no green flag, no lap number, no zero gaps.
const grid = {
  session: {cars: 3, state: 'grid', laps: 3}, playerId: 30, flags: {session: 'grid'},
  standings: [{id: 10, pos: 1, no: 2, name: 'L. Weber'},
    {id: 30, pos: 2, isPlayer: true, no: 1, name: 'A. Rossi'},
    {id: 20, pos: 3, no: 9, name: 'M. Jager'}]
};
tower.send(grid);
leaderboard.send(grid);
assert.equal(tower.scope.hud.flag, 'grid', 'the tower shows a neutral grid flag');
assert.equal(tower.scope.hud.lap, null, 'the grid has no lap number');
assert.equal(tower.scope.hud.field.find(c => c.id === 30).gapText, '\u2014', 'the tower has no zero gap on the grid');
assert.equal(leaderboard.scope.hud.flag, 'grid', 'the leaderboard shows the grid flag');
assert.equal(leaderboard.scope.hud.flagText, 'GRID');
assert.equal(leaderboard.scope.hud.rows.find(c => c.id === 30).gapText, '\u2014', 'the leaderboard has no zero gap on the grid');
console.log('PASS real split/combined HUD: independent position, shared payload isolation, gaps/lap formatting, pilot selection and stale feed');
