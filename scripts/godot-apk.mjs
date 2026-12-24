// Exports the Android game, then runs what was packed (without a picture, the whole town built, the autopilot playing)
// and fails if anything it needs was left out: a file Godot finds in its own cache here can be missing from the APK.
//   GODOT=<binary> node scripts/godot-apk.mjs [name.apk]   (signing: GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER, _PASSWORD)
import { spawnSync } from 'node:child_process';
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
const played = run(GODOT, ['--headless', '--fixed-fps', '10', '--quit-after', '900', '--path', join(dir, 'assets'), '--', '--fresh', '--built=all', '--autopilot'], '.', 90);
rmSync(dir, { recursive: true, force: true });
const missing = bad(played.text);
if (missing.length > 0 || !/24 pads built/.test(played.text)) {
  console.error(`FAIL: the packed game doesn't run cleanly:\n${missing.slice(0, 12).join('\n') || played.text.slice(-1500)}`);
  process.exit(1);
}
console.log(`PASS: ${apk} (${(statSync(apk).size / 1e6).toFixed(1)} MB), played 90 s with nothing missing`);
