'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const root = path.resolve(__dirname, '..');
const editor = path.join(root, 'flowEditor/RaceScenario/customNodes');
const mission = path.join(root, 'gameplay/missions/ks_nord/flowgraph/001-scintilla-gt3-nordschleife/customNodes');
const failures = [];
const checks = [];

function check(condition, message) {
  checks.push(message);
  if (!condition) failures.push(message);
}
function read(relative) { return fs.readFileSync(path.join(root, relative), 'utf8'); }
function hash(file) { return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex'); }

const forbidden = [
  'tools/gt3_python_bridge.py', 'tools/gt3_train_policy.py', 'tools/gt3_train_critic.py',
  'tools/gt3_build_rl_transitions.py', 'tools/gt3_build_training_dataset.py',
  'flowEditor/RaceScenario/customNodes/gt3PythonBridge.lua'
];
for (const relative of forbidden) check(!fs.existsSync(path.join(root, relative)), `removed ${relative}`);
const toolNames = fs.readdirSync(path.join(root, 'tools'));
check(!toolNames.some(name => /^gt3_(policy|critic)_.*\.json(?:\.|$)/.test(name)), 'no policy/critic JSON artifacts');

const protectedFiles = [
  'flowEditor/RaceScenario/customNodes/getCompletePathNode.lua',
  'flowEditor/RaceScenario/customNodes/getRankStringNode.lua',
  'flowEditor/RaceScenario/customNodes/racerIdValidatorNode.lua',
  'flowEditor/RaceScenario/customNodes/vehicleOnRoadNode.lua',
  'tools/add_target_speed_by_corridor.py'
];
for (const relative of protectedFiles) check(fs.existsSync(path.join(root, relative)), `protected file exists ${relative}`);

const corridorSource = read('lua/common/gt3/corridors.lua');
for (const identity of ['normal', 'inside_attack', 'outside_attack', 'defensive_inside_hold', 'outside_side_by_side', 'center_safe_abort', 'exit_open', 'recovery']) {
  check(corridorSource.includes(`${identity} = identity(`), `geometric corridor ${identity}`);
}
const speedSource = read('lua/common/gt3/speedPlanner.lua');
check(speedSource.includes('targetSpeedByCorridor'), 'runtime consumes targetSpeedByCorridor');
check(speedSource.includes('pair_survival_velocity'), 'speed planner applies survival constraint');
const phaseSource = read('lua/common/gt3/cornerPhase.lua');
check(phaseSource.includes('if not brakeAllowed then brake = 0 end'), 'phase sequencer hard-gates brake');
check(phaseSource.includes("state = 'flat_out'"), 'exclusive flat-out state');
const vehicleSource = read('lua/vehicle/extensions/gt3PathAuthority.lua');
check(vehicleSource.includes("ai.setSpeedMode('off')"), 'native fixed-speed controller disabled');
check(vehicleSource.includes('route.plan_index = 0'), 'route offset sentinel is zero');
check(vehicleSource.includes('electrics.values.brakeOverride = clamp'), 'vehicle extension owns brake override');
check(!vehicleSource.includes('driveUsingPath'), 'no live driveUsingPath lane changes');
const racecraftSource = read('flowEditor/RaceScenario/customNodes/gt3RacecraftDirector.lua');
check(racecraftSource.includes("clusterResolution = 'snapshot_resolve_consume'"), 'three-wide snapshot resolution');
check(racecraftSource.includes('passingLanePersistsFromStation'), 'pass geometry starts at current station');
const telemetrySource = read('flowEditor/RaceScenario/customNodes/gt3TelemetryLogger.lua');
for (const field of ['commandedCorridorOffsetM', 'actualCorridorOffsetM', 'commandedSpeedMps', 'actualSpeedMps', 'sequencerState', 'brakeOutsideSanctionedPhaseViolation', 'brakeBelowCommandViolation', 'commandedSpeedCollapseViolation', 'sideFlipViolation', 'aggressionTarget', 'aggressionRiskScore', 'aggressionReason']) {
  check(telemetrySource.includes(field), `telemetry field ${field}`);
}
const aggressionSource = read('lua/common/gt3/aggressionPlanner.lua');
check(aggressionSource.includes('PHASE_BIAS') && aggressionSource.includes('ROLE_BIAS') && aggressionSource.includes('CORRIDOR_BIAS'), 'dynamic aggression consumes phase, role and corridor');
check(aggressionSource.includes('minPredictedSideClearanceM') && aggressionSource.includes("legalityState == 'illegal'"), 'dynamic aggression consumes traffic clearance and legality');
const nodeFiles = ['aggressionModifierNode.lua', 'gt3PathAuthority.lua', 'gt3RacecraftDirector.lua', 'gt3SlipController.lua', 'gt3TelemetryLogger.lua'];
const allActiveLua = [
  ...nodeFiles.map(name => read(`flowEditor/RaceScenario/customNodes/${name}`)),
  ...fs.readdirSync(path.join(root, 'lua/common/gt3')).filter(name => name.endsWith('.lua')).map(name => read(`lua/common/gt3/${name}`)),
  vehicleSource
].join('\n');
check(!/PythonBridge|UDP|criticShadow|policy_trained/i.test(allActiveLua), 'active Lua has no RL/UDP bridge dependency');
check(!read('flowEditor/RaceScenario/customNodes/getCompletePathNode.lua').includes('targetSpeedByCorridor'), 'protected path node not migrated to new pace data');
JSON.parse(read('levels/ks_nord/scenarios/gt3_ai_model.json'));
JSON.parse(read('flowEditor/RaceScenario/race.flow.json'));
JSON.parse(read('gameplay/missions/ks_nord/aiRace/001-scintilla-gt3-nordschleife/info.json'));
JSON.parse(read('gameplay/missions/ks_nord/aiRace/001-scintilla-gt3-nordschleife/race.race.json'));
JSON.parse(read('gameplay/missions/ks_nord/aiRace/001-scintilla-gt3-nordschleife/racers.vehGroup.json'));
check(true, 'core JSON parses');

if (failures.length) {
  console.error(`FAIL ${failures.length}/${checks.length}`);
  for (const failure of failures) console.error(`- ${failure}`);
  process.exit(1);
}
console.log(`PASS ${checks.length}/${checks.length} deterministic GT3 static gates`);
