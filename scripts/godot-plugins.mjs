// Builds the Android libraries the game's ads and purchases go through from their sources, at the versions below, into
// godot/addons/tycoon_services/bin (not committed). Needed once before a build with ads and purchases.
//   ANDROID_HOME=<Android SDK> JAVA_HOME=<JDK 17> node scripts/godot-plugins.mjs [ads|purchases]
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join, resolve } from 'node:path';

const GODOT = '4.7.2';
const OUT = resolve('godot/addons/tycoon_services/bin');
/** Each by its commit: a tag can be moved. */
const LIBRARIES = {
  // Poing Studios' AdMob library (MIT), v4.1.0.
  ads: {
    source: 'https://github.com/poingstudios/godot-admob-android',
    commit: '24a33b9700ef1daa40ef570a7cd9dae9c72e7f66',
    tasks: [`-PgodotVersion=${GODOT}`, ':src:core:assembleRelease', ':src:ads:assembleRelease'],
    files: ['src/core/build/outputs/aar/poing-godot-admob-core-release.aar', 'src/ads/build/outputs/aar/poing-godot-admob-ads-release.aar'],
  },
  // Godot's own Google Play Billing library (MIT), 3.3.0.
  purchases: {
    source: 'https://github.com/godot-sdk-integrations/godot-google-play-billing',
    commit: 'e494f370ee591fa11823ad2749a070ed1149de99',
    tasks: [':godot-google-play-billing:assembleRelease'],
    files: ['godot-google-play-billing/build/outputs/aar/GodotGooglePlayBilling-release.aar'],
  },
};

const run = (command, args, cwd) => {
  const r = spawnSync(command, args, { cwd, stdio: 'inherit' });
  if (r.error) throw r.error;
  if (r.status !== 0) throw new Error(`${command} ${args[0]} failed (${r.status})`);
};
const wanted = process.argv[2] ? [process.argv[2]] : Object.keys(LIBRARIES);
for (const name of wanted) {
  const library = LIBRARIES[name];
  if (!library) throw new Error(`No library "${name}": ${Object.keys(LIBRARIES).join(' or ')}`);
  const dir = mkdtempSync(join(tmpdir(), `godot-${name}-`));
  try {
    run('git', ['init', '-q'], dir);
    run('git', ['fetch', '-q', '--depth', '1', library.source, library.commit], dir);
    run('git', ['checkout', '-q', 'FETCH_HEAD'], dir);
    run('sh', ['gradlew', '--no-daemon', '--console=plain', '-q', ...library.tasks], dir);
    mkdirSync(OUT, { recursive: true });
    for (const file of library.files) {
      copyFileSync(join(dir, file), join(OUT, basename(file)));
      console.log(join(OUT, basename(file)));
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
