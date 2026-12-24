// Copies what the Godot (Android) version shares with the web game into godot/: the game data, the models (unpacked
// from meshopt, which Godot's importer doesn't read), the music and sounds, the fonts, and the words. The web game stays the
// one source: change a price or a model here, run this, and both versions have it. The copies are not committed.
//   node scripts/sync-godot.mjs
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { unpackModels } from './plain-models.mjs';

const GODOT = 'godot';
/** Source folder in the web game → folder in the Godot project, and which files to take. */
const SHARED = [
  { from: 'src/data', to: 'data', keep: (f) => f.endsWith('.json') },
  { from: 'public/models', to: 'models', keep: (f) => f.endsWith('.glb') },
  { from: 'public/audio', to: 'audio', keep: (f) => f.endsWith('.mp3') },
  { from: 'src/ui/fonts', to: 'fonts', keep: (f) => f.endsWith('.woff2') },
];

function count(dir) {
  return readdirSync(dir).reduce((n, name) => n + (statSync(join(dir, name)).isDirectory() ? count(join(dir, name)) : 1), 0);
}

for (const { from, to, keep } of SHARED) {
  const target = join(GODOT, to);
  // Only what the web game no longer has is removed. Godot's own files beside them stay: an .import for each asset, and
  // the pictures it takes out of the models (without them an exported game can't load those models).
  if (existsSync(target)) {
    for (const name of readdirSync(target, { recursive: true })) {
      const path = join(target, String(name));
      if (statSync(path).isFile() && keep(path) && !existsSync(join(from, String(name)))) rmSync(path);
    }
  }
  mkdirSync(target, { recursive: true });
  cpSync(from, target, { recursive: true, filter: (src) => statSync(src).isDirectory() || keep(src) });
  console.log(`${from} -> ${target}: ${count(target)} files`);
}

// The game's words (the English table of src/ui/strings.ts), as data.
const words = /^const EN = (\{.*?^\}) as const;/ms.exec(readFileSync('src/ui/strings.ts', 'utf8'));
if (!words) throw new Error('No English table found in src/ui/strings.ts');
const table = new Function(`return ${words[1]}`)();
writeFileSync(join(GODOT, 'data', 'strings.json'), JSON.stringify(table, null, 1) + '\n');
console.log(`src/ui/strings.ts -> ${join(GODOT, 'data', 'strings.json')}: ${Object.keys(table).length} strings`);

const { count: unpacked } = await unpackModels(join(GODOT, 'models'));
console.log(`Unpacked ${unpacked} models for Godot`);

/** The largest value of each integer type, for turning a normalized integer back into its -1..1 or 0..1 value. */
const RANGE = new Map([
  [Int8Array, 127],
  [Uint8Array, 255],
  [Int16Array, 32767],
  [Uint16Array, 65535],
]);
/** Attributes core glTF allows as integers: everything else is turned into floats. */
const INTEGER_OK = /^(JOINTS_\d+)$/;

/** linear → sRGB, for one colour channel (0–1). */
const encode = (c) => (c <= 0.0031308 ? c * 12.92 : 1.055 * Math.pow(c, 1 / 2.4) - 0.055);

/**
 * Makes a GLB file ready for Godot, once (the file is marked, so a second sync leaves it alone):
 * - Godot's importer doesn't read KHR_mesh_quantization (vertex data kept as small integers, undone by the node's
 *   transform), so every quantized attribute is written out as plain floats: the same shapes, a little larger.
 * - Vertex colours are written sRGB-encoded: glTF's are linear, but Godot's Compatibility renderer decodes vertex
 *   colours as sRGB (its `vertex_color_is_srgb` switch makes no difference there). Unencoded, the planters and
 *   posts came out darker and more saturated than on the web.
 */
async function prepare(dir) {
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
  let count = 0;
  for (const file of readdirSync(dir, { recursive: true }).map(String).filter((f) => f.endsWith('.glb'))) {
    const path = join(dir, file);
    const doc = await io.read(path);
    const root = doc.getRoot();
    if (root.getExtras().godotReady) continue;
    const done = new Set();
    const toFloat = (semantic, accessor) => {
      if (!accessor || done.has(accessor) || INTEGER_OK.test(semantic)) return;
      done.add(accessor);
      const array = accessor.getArray();
      const max = RANGE.get(array.constructor) ?? 1;
      const normalized = accessor.getNormalized();
      const out = new Float32Array(array.length);
      for (let i = 0; i < array.length; i++) out[i] = array instanceof Float32Array || !normalized ? array[i] : Math.max(array[i] / max, -1);
      // Colours: red, green and blue encoded; alpha (a fourth channel) stays as it is.
      if (/^COLOR_\d+$/.test(semantic)) {
        const size = accessor.getElementSize();
        for (let i = 0; i < out.length; i++) if (size < 4 || i % 4 !== 3) out[i] = encode(out[i]);
      }
      accessor.setArray(out).setNormalized(false);
    };
    for (const mesh of root.listMeshes()) {
      for (const prim of mesh.listPrimitives()) {
        for (const semantic of prim.listSemantics()) toFloat(semantic, prim.getAttribute(semantic));
        for (const target of prim.listTargets()) for (const semantic of target.listSemantics()) toFloat(semantic, target.getAttribute(semantic));
      }
    }
    for (const ext of root.listExtensionsUsed()) if (ext.extensionName === 'KHR_mesh_quantization') ext.dispose();
    root.setExtras({ ...root.getExtras(), godotReady: true });
    await io.write(path, doc);
    count++;
  }
  return count;
}

// The models, and the scenery exported from the web game (scripts/export-godot-scene.cjs), which keeps the
// quantized vertices of the models it was built from.
for (const folder of ['models', 'exported']) {
  if (existsSync(join(GODOT, folder))) console.log(`Made ready for Godot: ${await prepare(join(GODOT, folder))} files in ${folder}/`);
}
