'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const app = require('../ui/modules/apps/GT3CrewChief/app.js');

let passed = 0;
let failed = 0;
function test(name, body) {
  try {
    body();
    passed++;
    console.log('  ok   ' + name);
  } catch (error) {
    failed++;
    console.error('  FAIL ' + name + ': ' + error.message);
  }
}

const base = {
  now: 10000, raceTime: 10, state: 'racing', playerId: 1, pos: 1,
  spatial: { side: '', commit: false, backingOut: false }
};
const split = { lap: 2, sector: 1, at: 10, time: 137.4, previousBest: 137.7 };
const frame = (extra) => ({ ...base, ...extra });
const find = (calls, id) => calls.find(call => call.id === id);
function started() {
  const director = new app.RadioDirector();
  director.tick(frame());
  return director;
}

test('managed spotter never clears a side call that did not play', () => {
  const radio = new app.RadioDirector(true);
  radio.tick(base);
  const queued = find(radio.tick(frame({ spatial: { side: 'left' } })), 'racecraft.side');
  assert(queued);
  assert(!find(radio.tick(frame({ now: 12000 })), 'racecraft.clear'));
});
test('managed spotter clears the direction the engine actually played', () => {
  const radio = new app.RadioDirector(true);
  radio.tick(base);
  const queued = find(radio.tick(frame({ spatial: { side: 'left' } })), 'racecraft.side');
  radio.acknowledge(queued);
  const clear = find(radio.tick(frame({ now: 12000 })), 'racecraft.clear');
  assert.deepEqual(clear.clips, ['cc4.spotter.clearLeft.1']);
  radio.acknowledge(clear);
  assert(!find(radio.tick(frame({ now: 14000 })), 'racecraft.clear'));
});
test('an old playback acknowledgment cannot transfer side state to another driver', () => {
  const radio = new app.RadioDirector(true);
  radio.tick(base);
  const queued = find(radio.tick(frame({ spatial: { side: 'right' } })), 'racecraft.side');
  radio.tick(frame({ playerId: 7 }));
  radio.acknowledge(queued);
  assert(!find(radio.tick(frame({ playerId: 7, now: 12000 })), 'racecraft.clear'));
});
test('an unplayed still-there reminder cannot create a new side alert', () => {
  const radio = new app.RadioDirector(true);
  radio.tick(base);
  const frameOnLeft = frame({ spatial: { side: 'left' } });
  radio.acknowledge(find(radio.tick(frameOnLeft), 'racecraft.side'));
  assert(find(radio.tick({ ...frameOnLeft, now: 13500 }), 'racecraft.still'));
  assert(!find(radio.tick({ ...frameOnLeft, now: 15100 }), 'racecraft.side'));
});
test('green fires immediately on entry', () => assert.equal(new app.RadioDirector().tick(frame({ raceTime: 0 }))[0].priority, 100));
test('joining a running session does not announce a second green', () => assert(!find(new app.RadioDirector().tick(base), 'start.green')));
test('green fires once for repeated racing frames', () => assert.equal(started().tick(base).length, 0));
test('green remains immediate during mute', () => assert.equal(new app.RadioDirector().tick(frame({ muted: true, raceTime: 0 }))[0].id, 'start.green'));
test('chequered is immediate', () => assert(find(started().tick(frame({ state: 'finished' })), 'finish.chequered').immediate));
test('chequered revalidation rejects a restart', () => assert(!find(started().tick(frame({ state: 'finished' })), 'finish.chequered').hold(base)));
test('fastest lap is immediate', () => {
  const call = find(started().tick(frame({ fastestLap: { id: 1, lap: 2, time: 422 } })), 'pace.fastest');
  assert(call.immediate);
});
test('another driver does not trigger personal fastest audio', () => {
  assert.equal(started().tick(frame({ fastestLap: { id: 2, lap: 2, time: 422 } })).length, 0);
});
test('blue flag has priority 100 and validates against current flag', () => {
  const call = find(started().tick(frame({ blueFlag: true })), 'safety.blue');
  assert.equal(call.priority, 100);
  assert(!call.hold(base));
});
test('yellow requires an active caution', () => {
  const call = find(started().tick(frame({ flag: 'yellow' })), 'safety.hazard');
  assert.equal(call.priority, 100);
  assert(!call.hold(frame({ flag: 'green' })));
});
test('yellow and puncture register independently and revalidate on repair', () => {
  const vehicleHealth = { generation: 1, wheels: { FL: { deflated: true } } };
  const calls = started().tick(frame({ flag: 'yellow', vehicleHealth }));
  assert(find(calls, 'safety.hazard'));
  const call = find(calls, 'safety.damage.tyre.FL');
  assert.deepEqual(call.clips, ['cc4.dmg.lfPuncture.1']);
  assert(call.hold(frame({ vehicleHealth })));
  assert(!call.hold(frame({ vehicleHealth: null })));
  assert(!call.hold(frame({ vehicleHealth: { ...vehicleHealth, generation: 2 } })));
  assert(!call.hold(frame({ vehicleHealth: { generation: 1, wheels: { FL: { deflated: false } } } })));
});
test('health query distinguishes all puncture corners, broken wheels and heat', () => {
  const wheels = { FL: { broken: true } };
  assert.deepEqual(app.healthQueryClips({ wheels, brakeTemp: 800 }), ['phrase.wheelDamage', 'phrase.brakesHot']);
  for (const [corner, id] of Object.entries({ FL: 'lf', FR: 'rf', RL: 'lr', RR: 'rr' })) {
    assert.deepEqual(app.healthQueryClips({ wheels: { [corner]: { deflated: true } } }), ['cc4.dmg.' + id + 'Puncture.1']);
  }
  assert.deepEqual(app.healthQueryClips(null), ['phrase.healthUnavailable']);
  assert.deepEqual(app.healthQueryClips({ wheels: {} }), ['phrase.healthUnavailable']);
});
test('unheard damage retries and acknowledged damage waits for a new incident', () => {
  const director = new app.RadioDirector(true);
  const vehicleHealth = { generation: 1, wheels: { FL: { broken: true }, RR: { deflated: true } } };
  const damageId = 'safety.damage.wheel.FL';
  assert(find(director.tick(frame({ vehicleHealth })), damageId));
  assert(!find(director.tick(frame({ now: 11000, vehicleHealth })), damageId));
  const retry = director.tick(frame({ now: 13200, vehicleHealth }));
  assert(find(retry, 'safety.damage.tyre.RR'));
  director.acknowledge(find(retry, damageId));
  assert(!find(director.tick(frame({ now: 17000, vehicleHealth })), damageId));
  director.tick(frame({ now: 17500, vehicleHealth: { generation: 1, wheels: { FL: { broken: false } } } }));
  assert(find(director.tick(frame({ now: 18000, vehicleHealth })), damageId));
});
test('overheating outranks spotting and traffic stays quiet alongside', () => {
  const calls = started().tick(frame({ waterTemp: 106, spatial: { side: 'left' }, pos: 2 }));
  assert.deepEqual(calls.map(call => call.priority), [80, 70]);
});
test('water call invalidates on recovery', () => {
  const call = find(started().tick(frame({ waterTemp: 106 })), 'reliability.engine');
  assert(!call.hold(frame({ waterTemp: 103 })));
});
test('overheating cooldown is category-wide', () => {
  const d = started();
  d.tick(frame({ waterTemp: 106 }));
  assert.equal(d.tick(frame({ now: 10600, brakeEfficiency: .75 })).length, 0);
});
test('a brake temperature spike leaves the timing transmission available', () => {
  const calls = started().tick(frame({ brakeTempMax: 800, sectorCrossing: split, leaderSector: 136.7 }));
  assert(find(calls, 'lap_delta.split'));
  assert(!calls.some(call => call.priority >= 80));
});
test('measured brake fade is a reliability warning and revalidates on recovery', () => {
  const call = find(started().tick(frame({ brakeEfficiency: .79 })), 'reliability.brakeFade');
  assert.equal(call.priority, 80);
  assert(call.hold(frame({ brakeEfficiency: .79 })));
  assert(!call.hold(frame({ brakeEfficiency: .85 })));
  assert(!call.hold(base));
});
test('mute filters spotting and traffic', () => {
  assert.equal(started().tick(frame({ muted: true, pos: 2, spatial: { side: 'left' } })).length, 0);
});
test('broadcast preserves flags and drops coaching', () => {
  const calls = started().tick(frame({ broadcast: true, blueFlag: true, waterTemp: 108, spatial: { side: 'left' }, pos: 2 }));
  assert.deepEqual(calls.map(call => call.id), ['safety.blue']);
});

for (const [side, suffix] of [['left', 'Left'], ['right', 'Right']]) {
  test(side + ' traffic uses directional CC4 clip', () => {
    const call = find(started().tick(frame({ spatial: { side } })), 'racecraft.side');
    assert.deepEqual(call.clips, ['cc4.spotter.car' + suffix + '.1']);
  });
  test(side + ' warning is dropped after clearance', () => {
    const call = find(started().tick(frame({ spatial: { side } })), 'racecraft.side');
    assert(!call.hold(base));
  });
  test(side + ' clear waits for the 1.5 second cooldown', () => {
    const d = started();
    d.tick(frame({ spatial: { side } }));
    assert(!find(d.tick(frame({ now: 11000 })), 'racecraft.clear'));
    const call = find(d.tick(frame({ now: 11500 })), 'racecraft.clear');
    assert.deepEqual(call.clips, ['cc4.spotter.clear' + suffix + '.1']);
  });
  test(side + ' sustained overlap gets one still-there reminder', () => {
    const d = started();
    const spatial = { side };
    d.tick(frame({ spatial }));
    assert(!find(d.tick(frame({ now: 13000, spatial })), 'racecraft.still'));
    assert(find(d.tick(frame({ now: 13500, spatial })), 'racecraft.still'));
    assert(!find(d.tick(frame({ now: 13600, spatial })), 'racecraft.still'));
  });
}

test('two lanes occupied calls hold your line', () => {
  const call = find(started().tick(frame({ spatial: { side: 'both' } })), 'racecraft.side');
  assert.deepEqual(call.clips, ['cc4.spotter.holdYourLine.1']);
});
test('a new occupied side bypasses the previous side cooldown', () => {
  const d = new app.RadioDirector(true);
  d.tick(base);
  d.acknowledge(find(d.tick(frame({ spatial: { side: 'left' } })), 'racecraft.side'));
  const both = find(d.tick(frame({ now: 10300, spatial: { side: 'both' } })), 'racecraft.side');
  assert(both.immediate && both.clips[0] === 'cc4.spotter.holdYourLine.1');
  assert(!find(d.tick(frame({ now: 10400, spatial: { side: 'both' } })), 'racecraft.side'));
  const right = find(d.tick(frame({ now: 10500, spatial: { side: 'right' } })), 'racecraft.side');
  assert(right.immediate && right.clips[0] === 'cc4.spotter.carRight.1');
  assert(!both.hold(frame({ spatial: { side: 'right' } })));
});
test('commit is discarded if the opening closes', () => {
  const call = find(started().tick(frame({ spatial: { side: '', commit: true } })), 'racecraft.commit');
  assert(!call.hold(base));
});
test('retreat has its own racecraft clip', () => {
  const call = find(started().tick(frame({ spatial: { side: '', backingOut: true } })), 'racecraft.backingOut');
  assert.deepEqual(call.clips, ['phrase.backingOut']);
});
test('raw radar ignores another bridge deck', () => {
  const spatial = app.spatialContext({ playerId: 1, cars: { 2: { forward: 0, lateral: -2, height: 3, align: 1 } } }, null, 1);
  assert.equal(spatial.side, '');
});
test('raw radar rejects opposite direction', () => {
  const spatial = app.spatialContext({ playerId: 1, cars: { 2: { forward: 0, lateral: -2, height: 1, align: -1 } } }, null, 1);
  assert.equal(spatial.side, '');
});
test('raw radar ignores an old camera target', () => {
  assert.equal(app.spatialContext({ playerId: 3, cars: {} }, null, 1), null);
});

for (const sector of [1, 2, 3]) {
  test('sector ' + sector + ' speaks both references on crossing', () => {
    const call = find(started().tick(frame({ sectorCrossing: { ...split, sector }, leaderSector: 136.7 })), 'lap_delta.split');
    assert.deepEqual(call.clips.slice(0, 2), ['word.sector', 'num.' + sector]);
    assert(call.clips.includes('phrase.vsPersonalBest'));
    assert(call.clips.includes('phrase.vsLeader'));
    assert(call.clips.includes('word.faster') && call.clips.includes('word.slower'));
  });
  test('sector ' + sector + ' does not repeat across frames', () => {
    const d = started();
    const c = frame({ sectorCrossing: { ...split, sector }, leaderSector: 136.7 });
    assert(find(d.tick(c), 'lap_delta.split'));
    assert(!find(d.tick({ ...c, now: 10100 }), 'lap_delta.split'));
  });
  test('sector ' + sector + ' purple is immediate while muted', () => {
    const call = find(started().tick(frame({ sectorCrossing: { ...split, sector }, fieldSector: 140, leaderSector: 139, muted: true })), 'lap_delta.purple');
    assert(call.immediate);
    assert.deepEqual(call.clips, ['cc4.sector.s' + sector + 'Purple.1']);
  });
  test('sector ' + sector + ' purple carries both comparisons in one transmission', () => {
    const d = started();
    const c = frame({ sectorCrossing: { ...split, sector }, fieldSector: 140, leaderSector: 139 });
    const calls = d.tick(c);
    const purple = find(calls, 'lap_delta.purple');
    assert(purple.immediate && purple.priority === 100);
    assert.equal(purple.clips[0], 'cc4.sector.s' + sector + 'Purple.1');
    assert(purple.clips.includes('phrase.vsPersonalBest') && purple.clips.includes('phrase.vsLeader'));
    assert(!find(calls, 'lap_delta.split') && !find(d.tick({ ...c, now: 10100 }), 'lap_delta.purple'));
  });
}
test('mid-sector fraction does not synthesize a split', () => {
  assert.equal(started().tick(frame({ lapFrac: .55 })).length, 0);
});
test('old crossing is stale', () => {
  assert.equal(started().tick(frame({ raceTime: 14, sectorCrossing: split, leaderSector: 136 })).length, 0);
});
test('queued sector drops when superseded', () => {
  const call = find(started().tick(frame({ sectorCrossing: split })), 'lap_delta.split');
  assert(!call.hold(frame({ sectorCrossing: { ...split, sector: 2 } })));
});
test('lap coaching fires once at the completed lap', () => {
  const d = started(), c = frame({ lastLap: 430, bestLap: 420, lastLapNo: 1 });
  assert(find(d.tick(c), 'pace.completedLap'));
  assert(!find(d.tick(c), 'pace.completedLap'));
});
test('gap validation rejects a materially changed reading', () => {
  const d = new app.RadioDirector();
  d.tick(frame({ pos: 2 }));
  const call = find(d.tick(frame({ pos: 2, interval: 1 })), 'traffic.gap');
  assert(!call.hold(frame({ pos: 2, interval: 2 })));
  assert(!call.hold(frame({ pos: 2, interval: 1, spatial: { side: 'left' } })));
});
test('midrace call reads measured fuel once and validates it before playback', () => {
  const d = started();
  d.tick(frame({ laps: 5, playerLapCount: 3, lastLapNo: 2, fuelPct: .49 }));
  const c = frame({ laps: 5, playerLapCount: 4, lastLapNo: 3, fuelPct: .42 });
  const call = find(d.tick(c), 'distance.midraceFuel');
  assert.deepEqual(call.clips, ['word.fuel', 'num.40', 'num.2', 'word.percent']);
  assert(call.hold(c));
  assert(!call.hold({ ...c, fuelPct: .31 }));
  assert(!find(d.tick(c), 'distance.midraceFuel'));
});
test('the final lap follows the driver even when the leader is a lap ahead', () => {
  const d = started();
  assert(!find(d.tick(frame({ laps: 5, lap: 5, leaderLap: 5, playerLapCount: 4 })), 'distance.finalLap'));
  const c = frame({ laps: 5, leaderLap: 5, playerLapCount: 5 });
  const call = find(d.tick(c), 'distance.finalLap');
  assert.deepEqual(call.clips, ['phrase.finalLap']);
  assert(!call.hold({ ...c, state: 'finished' }));
  assert(!find(d.tick(c), 'distance.finalLap'));
});
test('every crew chief manifest entry resolves to speech audio', () => {
  const dir = path.join(__dirname, '../ui/modules/apps/GT3CrewChief/audio/crewchief_en');
  const clips = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'))).clips;
  for (const [id, entry] of Object.entries(clips)) {
    assert(['recording', 'speech'].includes(entry.audio), id);
    assert.notEqual(entry.file, 'radio_start.wav', id);
    assert(entry.ms > 0, id);
    const wav = fs.readFileSync(path.join(dir, entry.file));
    assert(wav.length > 44 && wav.toString('ascii', 0, 4) === 'RIFF' &&
      wav.toString('ascii', 8, 12) === 'WAVE', id);
  }
  const ids = ['cc4.spotter.carLeft.1', 'cc4.spotter.carRight.1', 'cc4.spotter.clearLeft.1',
    'cc4.spotter.clearRight.1', 'cc4.spotter.holdYourLine.1', 'cc4.spotter.stillThere.1', 'phrase.backingOut',
    'phrase.commitPass', 'phrase.yellow', 'phrase.brakeFade', 'word.sector', 'phrase.vsPersonalBest', 'phrase.vsLeader',
    'word.faster', 'word.slower'];
  ids.forEach(id => assert(fs.statSync(path.join(dir, clips[id].file)).size > 44, id));
});

const fixture = [
  'log=function() end',
  'played={}; events={}; transmissions={}; stopped=0',
  'FS={fileExists=function() return true end}',
  'guihooks={trigger=function(e,data) if e=="GT3RadioValidate" then table.insert(events,data.token) elseif e=="GT3RadioTransmission" and data.active then table.insert(transmissions,data) end end}',
  'jsonReadFile=function() local clips={} for i=1,25 do clips["x."..i]={file="x."..i..".wav",ms=100} end for _,id in ipairs({"word.sector","num.3","num.point"}) do clips[id]={file=id..".wav",ms=100} end return {clips=clips} end',
  'Engine={Audio={intercomPlayPacenote=function(c) table.insert(played,c.filename:match("([^/]+)%.wav$")); return #played end, intercomStopPacenote=function() stopped=stopped+1 end}}',
  'cc=assert(loadfile("lua/ge/extensions/gt3CrewChief.lua"))(); cc.setDirectorManaged(true)',
  'function gate(value) for i=1,40 do local n=debug.getupvalue(cc.submit,i); if n=="isHighG" then debug.setupvalue(cc.submit,i,value); return end end error("missing gate") end',
  'function step(ms) cc.onUpdate(ms/1000) end'
].join(String.fromCharCode(10));

const luaTests = {
  'engine plays higher priority first': 'cc.submit(nil,"x.1",30); cc.submit(nil,"x.2",80); step(1); assert(played[1]=="x.2")',
  'engine holds equal-priority arrival order': 'cc.submit(nil,"x.1",70); cc.submit(nil,"x.2",70); step(1); assert(played[1]=="x.1")',
  'engine rejects unlisted clip ids': 'assert(cc.submit(nil,"x.999",70)==0); step(1); assert(#played==0)',
  'engine rejects incomplete transmissions without speaking a partial value': 'assert(cc.submit(nil,"x.1,x.999,x.2",70)==0); step(1); assert(#played==0)',
  'engine caps the ready queue at 16 calls': 'for i=1,20 do cc.submit(nil,"x."..i,70) end; assert(cc.submit(nil,"x.25",30)==0); step(1); assert(played[1]=="x.1")',
  'engine validates just before starting': 'cc.submit("1_1","x.1",70); step(1); assert(events[1]=="1_1" and #played==0); cc.confirm("1_1",true); step(1); assert(played[1]=="x.1")',
  'only a successful first clip acknowledges a managed transmission': 'cc.submit("1_4","x.1,x.2",70); step(1); assert(#transmissions==0); cc.confirm("1_4",true); step(1); assert(transmissions[1].token=="1_4"); step(140); step(801); assert(transmissions[2].id=="x.2" and transmissions[2].token==nil)',
  'failed audio playback leaves the transmission unacknowledged': 'cc.submit("1_4","x.1",70); step(1); cc.confirm("1_4",true); Engine.Audio.intercomPlayPacenote=function() return nil end; step(1); assert(#transmissions==0)',
  'failed audio playback drops remaining atoms': 'cc.submit(nil,"x.1,x.2",70); local play=Engine.Audio.intercomPlayPacenote; Engine.Audio.intercomPlayPacenote=function() return false end; step(1); Engine.Audio.intercomPlayPacenote=play; step(1000); assert(#played==0 and #transmissions==0)',
  'engine drops rejected validation': 'cc.submit("1_1","x.1",70); step(1); cc.confirm("1_1",false); step(10); assert(#played==0)',
  'engine expires ready entries at three seconds': 'cc.submit(nil,"x.1",50); step(3000); assert(#played==0)',
  'engine preempts after a fifteen-point jump': 'cc.submit(nil,"x.1",70); step(1); cc.submit(nil,"x.2",85); step(1); assert(stopped==1 and played[2]=="x.2")',
  'engine keeps current clip below the preemption margin': 'cc.submit(nil,"x.1",70); step(1); cc.submit(nil,"x.2",84); step(1); assert(stopped==0 and #played==1)',
  'engine allows safety to preempt safety': 'cc.submit(nil,"x.1",100); step(1); cc.submit(nil,"x.2",100); step(1); assert(stopped==1 and played[2]=="x.2")',
  'engine defers low-priority calls through high G': 'gate(true); cc.submit(nil,"x.1",50); step(1000); assert(#played==0); gate(false); step(1); assert(played[1]=="x.1")',
  'engine discards high-G deferral after two seconds': 'gate(true); cc.submit(nil,"x.1",50); step(2000); gate(false); step(1); assert(#played==0)',
  'spotter bypasses high-G deferment by priority': 'gate(true); cc.submit(nil,"x.1",70); step(1); assert(played[1]=="x.1")',
  'digits and words form a single readout with short gaps': 'assert(cc.submit(nil,"word.sector,num.3,num.point",50)==535); step(1); step(136); step(63); assert(#played==1); step(3); assert(played[2]=="num.3"); step(136); step(66); assert(played[3]=="num.point")',
  'phrase changes and separate calls retain breathing room': 'assert(cc.submit(nil,"x.1,x.2",70)==590); cc.submit(nil,"x.3",70); step(1); step(136); step(317); assert(#played==1); step(3); assert(played[2]=="x.2"); step(136); step(445); assert(#played==2); step(5); assert(played[3]=="x.3")',
  'validated safety can interrupt between words': 'cc.submit(nil,"word.sector,num.3",50); step(1); step(136); cc.submit("1_1","x.1",100); step(1); assert(events[1]=="1_1"); cc.confirm("1_1",true); step(1); assert(played[2]=="x.1"); step(1000); assert(#played==2)',
  'engine audio gaps use monotonic elapsed time during uneven updates': 'local runtime=100; Engine.Platform={getRuntime=function() return runtime end}; cc.submit(nil,"x.1,x.2",70); step(1); runtime=100.30; step(300); runtime=100.42; step(900); assert(#played==1); runtime=100.46; step(5); assert(#played==2)'
};

const run = spawnSync('python', ['-c', [
  'import json,sys',
  'from lupa.luajit21 import LuaRuntime',
  'spec=json.load(sys.stdin)',
  'for name,body in spec["tests"].items():',
  ' try:',
  '  lua=LuaRuntime()',
  '  lua.execute(spec["fixture"])',
  '  lua.execute(body)',
  '  print(json.dumps([name,None]))',
  ' except Exception as error:',
  '  print(json.dumps([name,str(error)]))'
].join(String.fromCharCode(10))], {
  input: JSON.stringify({ fixture, tests: luaTests }),
  encoding: 'utf8',
  cwd: path.join(__dirname, '..')
});
if (run.status !== 0) {
  test('LuaJIT test runner', () => assert.fail(run.stderr || String(run.error)));
} else {
  run.stdout.trim().split(String.fromCharCode(10)).forEach(line => {
    const [name, error] = JSON.parse(line);
    test(name, () => assert.equal(error, null));
  });
}

console.log(passed + ' passed, ' + failed + ' failed');
process.exitCode = failed ? 1 : 0;
