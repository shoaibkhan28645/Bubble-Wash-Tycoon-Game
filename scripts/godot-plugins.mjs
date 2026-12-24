// Builds the Android library the game's ads go through (Poing Studios' AdMob library, MIT) from its source, at the
// version below, into godot/addons/tycoon_services/bin (not committed). Needed once before a build with ads.
//   ANDROID_HOME=<Android SDK> JAVA_HOME=<JDK 17> node scripts/godot-plugins.mjs
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const SOURCE = 'https://github.com/poingstudios/godot-admob-android';
/** v4.1.0, by its commit: a tag can be moved. */
const COMMIT = '24a33b9700ef1daa40ef570a7cd9dae9c72e7f66';
const GODOT = '4.7.2';
const OUT = resolve('godot/addons/tycoon_services/bin');

const run = (command, args, cwd) => {
  const r = spawnSync(command, args, { cwd, stdio: 'inherit' });
  if (r.error) throw r.error;
  if (r.status !== 0) throw new Error(`${command} ${args[0]} failed (${r.status})`);
};
const dir = mkdtempSync(join(tmpdir(), 'admob-'));
try {
  run('git', ['init', '-q'], dir);
  run('git', ['fetch', '-q', '--depth', '1', SOURCE, COMMIT], dir);
  run('git', ['checkout', '-q', 'FETCH_HEAD'], dir);
  run('sh', ['gradlew', '--no-daemon', '--console=plain', '-q', `-PgodotVersion=${GODOT}`, ':src:core:assembleRelease', ':src:ads:assembleRelease'], dir);
  mkdirSync(OUT, { recursive: true });
  for (const part of ['core', 'ads']) {
    const file = `poing-godot-admob-${part}-release.aar`;
    copyFileSync(join(dir, 'src', part, 'build/outputs/aar', file), join(OUT, file));
    console.log(`${OUT}/${file}`);
  }
} finally {
  rmSync(dir, { recursive: true, force: true });
}
