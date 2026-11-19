'use strict';

// Offline validator for gt3_deterministic_racecraft_v2 JSONL. This tool is not
// part of the BeamNG runtime and has no training or inference functionality.
const fs = require('fs');
const path = require('path');

const input = process.argv.slice(2);
if (!input.length) {
  console.error('usage: node tools/gt3_telemetry_analyzer.js <telemetry.jsonl> [...]');
  process.exit(2);
}

const rows = [];
for (const filename of input) {
  for (const [index, line] of fs.readFileSync(filename, 'utf8').split(/\r?\n/).entries()) {
    if (!line.trim()) continue;
    try {
      const row = JSON.parse(line);
      if (row.schema === 'gt3_deterministic_racecraft_v2') rows.push(row);
    } catch (error) {
      console.error(`${path.basename(filename)}:${index + 1}: ${error.message}`);
      process.exitCode = 1;
    }
  }
}
if (!rows.length) {
  console.error('no gt3_deterministic_racecraft_v2 rows found');
  process.exit(1);
}

const trueCount = key => rows.filter(row => row[key] === true).length;
const finite = value => typeof value === 'number' && Number.isFinite(value);
const derivedBrakeBelowCommand = rows.filter(row => (row.brakeCommandFraction || 0) > 0.001 && (row.speedErrorMps || 0) <= 0.15 && row.sequencerState !== 'collision_emergency').length;
const reachedRaceSpeed = new Set();
let derivedTargetCollapse = 0;
for (const row of rows) {
  if ((row.actualSpeedMps || 0) > 15) reachedRaceSpeed.add(row.vehId);
  if (reachedRaceSpeed.has(row.vehId) && (row.commandedSpeedMps || Infinity) < 8 && row.sequencerState !== 'collision_emergency') derivedTargetCollapse++;
}
const violations = {
  side_flips: trueCount('sideFlipViolation'),
  brake_outside_phase: trueCount('brakeOutsideSanctionedPhaseViolation'),
  lift_outside_phase: trueCount('liftOutsideSanctionedPhaseViolation'),
  curb_rejoin_before_hold: trueCount('curbRejoinBeforeHoldViolation'),
  brake_below_commanded_speed: Math.max(trueCount('brakeBelowCommandViolation'), derivedBrakeBelowCommand),
  commanded_speed_collapse: Math.max(trueCount('commandedSpeedCollapseViolation'), derivedTargetCollapse)
};

const survivingPairs = rows.filter(row => row.pairSurvivalPossible === true && finite(row.minPredictedSideClearanceM));
const minimumClearance = survivingPairs.length ? Math.min(...survivingPairs.map(row => row.minPredictedSideClearanceM)) : null;
const stalePassRows = rows.filter(row => row.passState !== 'clear' && !finite(row.laneEvaluatedFromStation));
const threeWide = rows.filter(row => (row.clusterSize || 0) >= 3);
const badThreeWide = threeWide.filter(row => row.clusterResolution !== 'snapshot_resolve_consume');

const bins = new Map();
for (const row of rows) {
  if (!finite(row.station) || !finite(row.commandedSpeedMps) || !row.corridorIdentity) continue;
  const key = Math.round(row.station / 12);
  const bin = bins.get(key) || new Map();
  if (!bin.has(row.corridorIdentity)) bin.set(row.corridorIdentity, []);
  bin.get(row.corridorIdentity).push(row.commandedSpeedMps);
  bins.set(key, bin);
}
let differentiatedBins = 0;
for (const bin of bins.values()) {
  const means = [...bin.values()].map(values => values.reduce((a, b) => a + b, 0) / values.length);
  if (means.length >= 2 && Math.max(...means) - Math.min(...means) >= 0.5) differentiatedBins++;
}

const convergenceByVehicle = new Map();
for (const row of rows) {
  if (!finite(row.corridorOffsetAbsErrorM)) continue;
  const values = convergenceByVehicle.get(row.vehId) || [];
  values.push(row.corridorOffsetAbsErrorM);
  convergenceByVehicle.set(row.vehId, values);
}
let convergingVehicles = 0;
for (const values of convergenceByVehicle.values()) {
  const window = Math.max(1, Math.floor(values.length * 0.15));
  const first = values.slice(0, window).reduce((a, b) => a + b, 0) / window;
  const last = values.slice(-window).reduce((a, b) => a + b, 0) / window;
  if (last <= first + 0.10) convergingVehicles++;
}

const report = {
  rows: rows.length,
  vehicles: [...new Set(rows.map(row => row.vehId))].length,
  violations,
  surviving_pair_rows: survivingPairs.length,
  minimum_predicted_side_clearance_m: minimumClearance,
  stale_pass_geometry_rows: stalePassRows.length,
  three_wide_rows: threeWide.length,
  bad_three_wide_resolution_rows: badThreeWide.length,
  differentiated_corridor_speed_bins: differentiatedBins,
  converging_vehicles: convergingVehicles,
  convergence_vehicle_total: convergenceByVehicle.size
};
console.log(JSON.stringify(report, null, 2));

const hardFailure = Object.values(violations).some(value => value > 0)
  || stalePassRows.length > 0
  || badThreeWide.length > 0
  || (minimumClearance !== null && minimumClearance < 0.35);
if (hardFailure) process.exit(1);
