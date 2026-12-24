// The Android version's Roadside exit test: the autopilot plays sixteen new games (tests/roadside_run.gd, a seed each, on
// a fake clock), and buys each pad, on average, within 10% of when the web game's bot does (tests/web_bot_times.json).
// The same seeds always play the same games, so it only changes when the game does.
// npm run godot:pads [-- <outDir>]     needs `godot` on the path (or GODOT=<path>); about 15 minutes on four cores.
import { spawn } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { join } from 'node:path';

const SEEDS = 16;
/** Long enough for every game to reach the landmark (at 36, two of the sixteen didn't, and the mean left them out). */
const MINUTES = 42;
/** How far off a pad's mean may be; and in minutes, for the first pads (the web bot's log is to a tenth of a minute). */
const NEAR = 0.1;
const NEAR_MINUTES = 0.1;

const godot = process.env.GODOT || 'godot';
const out = process.argv[2];
if (out) mkdirSync(out, { recursive: true });
const web = JSON.parse(readFileSync('godot/tests/web_bot_times.json', 'utf8'));
const mean = (list) => list.reduce((a, b) => a + b, 0) / list.length;

/** Plays one game; resolves to { pad id: minute bought }. */
const play = (seed) =>
  new Promise((resolve, reject) => {
    const run = spawn(godot, ['--headless', '--script', 'res://tests/roadside_run.gd'], { cwd: 'godot', env: { ...process.env, SEED: String(seed), MINUTES: String(MINUTES) } });
    let text = '';
    run.stdout.on('data', (d) => (text += d));
    run.stderr.on('data', (d) => (text += d));
    run.on('error', reject);
    run.on('close', (code) => {
      if (out) writeFileSync(join(out, `seed${seed}.txt`), text);
      if (code !== 0 || text.includes('SCRIPT ERROR')) return reject(new Error(`seed ${seed} went wrong (exit ${code}):\n${text.slice(-2000)}`));
      const bought = {};
      for (const [, at, id] of text.matchAll(/^ *([\d.]+) min {2}(\w+) +web bot/gm)) bought[id] ??= Number(at);
      resolve(bought);
    });
  });

const games = [];
const waiting = Array.from({ length: SEEDS }, (_, i) => i + 1);
await Promise.all(
  Array.from({ length: Math.min(SEEDS, cpus().length) }, async () => {
    while (waiting.length) games.push(await play(waiting.shift()));
  }),
);

let off = 0;
console.log('pad          web mean   Android mean        gap');
for (const [id, at] of Object.entries(web.roadside)) {
  const times = games.map((g) => g[id]).filter((t) => t !== undefined);
  // Most games have to get there: a mean of the few quick ones would flatter it.
  const enough = times.length > SEEDS / 2;
  const mine = times.length ? mean(times) : NaN;
  const near = enough && (Math.abs(mine - at) <= at * NEAR || Math.abs(mine - at) <= NEAR_MINUTES);
  if (!near) off++;
  console.log(`${id.padEnd(12)}${at.toFixed(2).padStart(8)}${mine.toFixed(2).padStart(10)} (${times.length} of ${SEEDS}) ${(((mine - at) / at) * 100).toFixed(0).padStart(4)}%${near ? '' : '  <- off'}`);
}
console.log(off ? `FAIL: ${off} pads more than 10% off the web bot` : 'PASS: every pad within 10% of the web bot');
process.exit(off ? 1 : 0);
