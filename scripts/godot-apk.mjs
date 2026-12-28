// Exports the Android game, then runs what was packed (without a picture, each town whole built, the autopilot playing)
// and fails if anything it needs was left out: a file Godot finds in its own cache here can be missing from the APK.
//   GODOT=<binary> node scripts/godot-apk.mjs [name.apk]   (signing: GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER, _PASSWORD)
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const GODOT = process.env.GODOT || 'godot';
const apk = resolve('godot/build', process.argv[2] || 'main-street-tycoon.apk');
const run = (command, args, cwd, seconds) => {
  const r = spawnSync(command, args, { cwd, encoding: 'utf8', timeout: seconds * 1000, maxBuffer: 1 << 26 });
  if (r.error && r.error.code !== 'ETIMEDOUT') throw r.error;
  return { code: r.status, text: `${r.stdout}${r.stderr}` };
};
const BAD = /SCRIPT ERROR|Resource file not found|Failed loading|Can't load|Cannot open file|Parse Error/;
const bad = (text) => [...new Set(text.split('\n').filter((line) => BAD.test(line)))];

run(GODOT, ['--headless', '--import'], 'godot', 300);
// Godot's Android project, put in place once for each version of Godot (not committed).
const version = run(GODOT, ['--version'], '.', 30).text.trim().split('.').slice(0, 4).join('.');
const template = 'godot/android/.build_version';
const fresh = !existsSync(template) || readFileSync(template, 'utf8').trim() !== version;
const LIBRARIES = 'godot/addons/tycoon_services/bin';
if (!existsSync(LIBRARIES)) console.warn(`No ${LIBRARIES}: this build has no ads (npm run godot:plugins makes it)`);
// (The first build downloads Google's libraries.)
const made = run(GODOT, ['--headless', ...(fresh ? ['--install-android-build-template'] : []), '--export-release', 'Android', apk], 'godot', 1500);
if (made.code !== 0 || bad(made.text).length > 0) {
  console.error(bad(made.text).join('\n') || made.text.slice(-2000));
  process.exit(1);
}
const dir = mkdtempSync(join(tmpdir(), 'apk-'));
run('unzip', ['-q', apk, 'assets/*', '-d', dir], '.', 60);
// Each town at the same time, 90 s of the game.
const TOWNS = { roadside: 24, willowbrook: 28, starlight: 30, skyport: 34 };
const play = (town, pads) =>
  new Promise((done) => {
    const args = ['--headless', '--fixed-fps', '10', '--quit-after', '900', '--path', join(dir, 'assets'), '--', '--fresh', `--town=${town}`, '--built=all', '--autopilot'];
    const game = spawn(GODOT, args, { timeout: 120_000 });
    let text = '';
    for (const stream of [game.stdout, game.stderr]) stream.on('data', (d) => (text += d));
    game.on('close', () => {
      const missing = bad(text);
      const whole = missing.length === 0 && new RegExp(`${pads} pads built`).test(text);
      done(whole ? null : `${town}:\n${missing.slice(0, 12).join('\n') || text.slice(-1500)}`);
    });
  });
const failed = (await Promise.all(Object.entries(TOWNS).map(([town, pads]) => play(town, pads)))).filter(Boolean);
rmSync(dir, { recursive: true, force: true });
if (failed.length > 0) {
  console.error(`FAIL: the packed game doesn't run cleanly:\n${failed.join('\n')}`);
  process.exit(1);
}
console.log(`PASS: ${apk} (${(statSync(apk).size / 1e6).toFixed(1)} MB), played 90 s of each town with nothing missing`);
