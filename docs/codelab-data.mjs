import {readCSV} from './evidence/csv.mjs';

export const rate = 120;
export const period = 1e9 / rate;
export const modes = ['fixed', 'inherit'];
export const fields = ['step', 'time_s', 'airspeed_kt', 'altitude_ft', 'latitude_deg',
  'longitude_deg', 'roll_deg', 'pitch_deg', 'heading_deg'];
export const timings = ['dispatch_ns', 'round_trip_ns', 'completion_ns'];
export const filename = (mode, trial) => `loaded-${trial}-priority-${mode}.csv`;

export async function loadArchive(name) {
  const trials = await Promise.all(modes.flatMap((mode) => [1, 2, 3].map((trial) =>
    readCSV(new URL(`evidence/priority-${name}/${filename(mode, trial)}`, import.meta.url)))));
  return dataset(trials, 720);
}

export function dataset(trials, expectedSteps) {
  if (!Number.isSafeInteger(expectedSteps) || expectedSteps < rate * 2 || trials.length !== 6) {
    throw new Error('Expected three complete trials for each mode, at least two seconds each.');
  }
  trials.forEach((rows, index) => {
    const name = filename(modes[Math.floor(index / 3)], index % 3 + 1);
    if (rows.length !== expectedSteps) throw new Error(`${name}: expected ${expectedSteps} samples, found ${rows.length}.`);
    rows.forEach((row, step) => {
      if (Object.keys(row).join(',') !== [...fields, ...timings].join(',') || row.step !== step ||
          timings.some((key) => !Number.isSafeInteger(row[key]) || row[key] < 0) ||
          row.dispatch_ns + row.round_trip_ns !== row.completion_ns) {
        throw new Error(`${name}: invalid row at step ${step}.`);
      }
    });
  });
  const stateMatch = trials.every((rows) => rows.every((row, step) =>
    fields.every((key) => row[key] === trials[0][step][key])));
  return {
    stateMatch,
    row: (mode, trial, step) => trials[modes.indexOf(mode) * 3 + trial - 1][step],
    timed: (mode) => trials.slice(modes.indexOf(mode) * 3, modes.indexOf(mode) * 3 + 3)
      .flatMap((rows, index) => rows.slice(rate).map((row) => ({...row, trial: index + 1}))),
  };
}

export function assess(rows, field = 'completion_ns', budget = period) {
  const late = budget === period ? (ns) => ns * rate > 1e9 : (ns) => ns > budget;
  return rows.filter((row) => late(row[field]));
}
