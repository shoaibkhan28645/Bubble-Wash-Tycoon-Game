// Exports a town's built-in-code scenery (ground, roads, lot, trees, buildings) from the running web game to a GLB
// file the Godot version imports, so both versions draw the same lot. The moving parts (cars, people, cash, effects)
// are left out: Godot spawns its own. Repeated objects (trees, lamps) are written out one by one, plain materials
// replace three.js's Lambert and Phong ones (no metal, fully rough), and the view (camera and light) goes in a JSON
// file beside the model.
//   npm run dev                      (in another terminal)
//   node scripts/export-godot-scene.cjs [url] [out-name] [--save=file.json] [--only=name] [--cells=metres]
//   npm run godot:sync               (writes its vertices as plain floats, as Godot needs)
// `--save` starts the game from that save (another town); `--built` finishes everything there is to build; `--only` takes
// just the top-level groups with an object of one of those names in it (the land, without what the game puts on it), and
// `--leave` leaves out the objects of those names (what Godot moves); `--cells` bakes repeated objects into one mesh per
// square of that many metres, instead of a mesh each (a farm's four hundred plants in thirty draws), and with `--bake`
// everything else that's plainly painted too. Willowbrook, Skyport and what's laid at Skyport later on:
//   node scripts/export-godot-scene.cjs http://localhost:5190/ willowbrook_start --save=godot/tests/willowbrook_arrival.json --only=meadows --cells=18
//   node scripts/export-godot-scene.cjs http://localhost:5190/ skyport_start --save=godot/tests/skyport_arrival.json --only=airfield,sp_fence --cells=18 --bake --leave=sp_gaplane,sp_radar,sp_firetruck,sp_engine,sp_forklift,sp_ops,sp_fountain,sp_flag,sp_board
//   node scripts/export-godot-scene.cjs http://localhost:5190/ skyport_later --save=godot/tests/skyport_arrival.json --built --only=runway2,queen-stand,room-floor
const { chromium } = require('playwright');
const { mkdirSync, readFileSync, writeFileSync } = require('node:fs');
const { join } = require('node:path');

const options = Object.fromEntries(process.argv.slice(2).filter((a) => a.startsWith('--')).map((a) => a.slice(2).split('=')));
const plain = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const names = (list) => (list ? list.split(',') : []);
const url = plain[0] || 'http://localhost:5190/';
const name = plain[1] || 'roadside_start';
const out = join(__dirname, '..', 'godot', 'exported');

(async () => {
  const browser = await chromium.launch();
  // A 9:16 phone, the Godot project's shape (720 x 1280): the web game frames its camera for the screen's shape.
  const page = await browser.newPage({ viewport: { width: 360, height: 640 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  if (options.save) {
    const save = JSON.parse(readFileSync(options.save, 'utf8'));
    if ('built' in options) save.unlocked = require(`../src/data/towns/${save.currentTown}/pads.json`).map((pad) => pad.id);
    await page.addInitScript((text) => localStorage.setItem('bubble-wash-dev-save', text), JSON.stringify(save));
  }
  await page.goto(url, { waitUntil: 'load' });
  let ready = false;
  for (let i = 0; i < 240 && !ready; i++) {
    await page.waitForTimeout(500);
    ready = await page.evaluate(() => !!window.mogul?.game && !!document.querySelector('#loading')?.hidden);
  }
  if (!ready) throw new Error(`The game never finished loading at ${url}: ${errors.join('; ')}`);

  const result = await page.evaluate(async ({ only, leave, cells, bakeAll }) => {
    const THREE = await import('/node_modules/.vite/deps/three.js');
    const { GLTFExporter } = await import('/node_modules/three/examples/jsm/exporters/GLTFExporter.js');
    const { scene, camera } = window.mogul.game.stage;
    // Moving and passing things are the Godot game's own to draw.
    const moving = (o) => o.isLight || /^(person|car|cash|blob-shadows|box-shadows)$/.test(o.name) || /^(fx|carried):/.test(o.name);
    const keep = scene.children.filter((o) => o.visible && !moving(o) && (o.isGroup || o.isMesh) && (!only.length || only.some((name) => o.getObjectByName(name))));
    if (keep.length === 0) throw new Error(`Nothing to export${only.length ? `: no group has "${only.join('" or "')}"` : ''}`);
    const exportRoot = new THREE.Group();
    exportRoot.name = 'scenery';

    const materials = new Map();
    /** A plain material Godot reads well: three.js's Lambert or Phong look, as standard PBR with no metal, fully rough. */
    const toStandard = (m) => {
      if (!m || m.isMeshStandardMaterial || m.isMeshBasicMaterial) return m;
      if (materials.has(m)) return materials.get(m);
      const s = new THREE.MeshStandardMaterial({
        name: m.name,
        color: m.color,
        map: m.map ?? null,
        emissive: m.emissive ?? 0x000000,
        emissiveMap: m.emissiveMap ?? null,
        emissiveIntensity: m.emissiveIntensity ?? 1,
        vertexColors: m.vertexColors,
        transparent: m.transparent,
        opacity: m.opacity,
        alphaTest: m.alphaTest,
        side: m.side,
        metalness: 0,
        roughness: 1,
      });
      materials.set(m, s);
      return s;
    };
    let meshes = 0;
    let expanded = 0;
    /** Repeated objects baked together: "x,z" of the square and whether they cast a shadow -> their triangles. */
    const squares = new Map();
    const bake = (inst) => {
      const { position, normal, color } = inst.geometry.attributes;
      const index = inst.geometry.index;
      const at = new THREE.Matrix4();
      const turn = new THREE.Matrix3();
      const v = new THREE.Vector3();
      const tint = new THREE.Color();
      inst.updateWorldMatrix(true, false);
      for (let i = 0; i < inst.count; i++) {
        inst.getMatrixAt(i, at);
        at.premultiply(inst.matrixWorld);
        turn.getNormalMatrix(at);
        tint.copy(inst.material.color);
        if (inst.instanceColor) tint.multiply(new THREE.Color().fromArray(inst.instanceColor.array, i * 3));
        const key = `${Math.floor(at.elements[12] / cells)},${Math.floor(at.elements[14] / cells)}${inst.castShadow ? '' : ':flat'}`;
        if (!squares.has(key)) squares.set(key, { positions: [], normals: [], colors: [], indices: [] });
        const square = squares.get(key);
        const first = square.positions.length / 3;
        // (The getters turn the models' packed whole numbers back into metres.)
        for (let k = 0; k < position.count; k++) {
          square.positions.push(...v.fromBufferAttribute(position, k).applyMatrix4(at).toArray());
          square.normals.push(...v.fromBufferAttribute(normal, k).applyMatrix3(turn).normalize().toArray());
          square.colors.push(tint.r * (color ? color.getX(k) : 1), tint.g * (color ? color.getY(k) : 1), tint.b * (color ? color.getZ(k) : 1));
        }
        for (let k = 0; k < (index ? index.count : position.count); k++) square.indices.push(first + (index ? index.getX(k) : k));
      }
    };
    /** A plainly painted mesh's triangles, each to the square its middle is in. */
    const bakePainted = (mesh) => {
      const { position, normal, color } = mesh.geometry.attributes;
      const index = mesh.geometry.index;
      const turn = new THREE.Matrix3().getNormalMatrix(mesh.matrixWorld);
      const v = new THREE.Vector3();
      const n = new THREE.Vector3();
      const tint = mesh.material.color;
      const count = index ? index.count : position.count;
      const at = (k) => (index ? index.getX(k) : k);
      const where = new Map();
      for (let k = 0; k < count; k += 3) {
        const corners = [at(k), at(k + 1), at(k + 2)];
        const points = corners.map((i) => v.fromBufferAttribute(position, i).applyMatrix4(mesh.matrixWorld).toArray());
        const [x, z] = [0, 2].map((axis) => Math.floor((points[0][axis] + points[1][axis] + points[2][axis]) / 3 / cells));
        const key = `${x},${z}${mesh.castShadow ? '' : ':flat'}`;
        if (!squares.has(key)) squares.set(key, { positions: [], normals: [], colors: [], indices: [] });
        const square = squares.get(key);
        corners.forEach((i, c) => {
          const seen = `${key}/${i}`;
          if (!where.has(seen)) {
            where.set(seen, square.positions.length / 3);
            square.positions.push(...points[c]);
            square.normals.push(...n.fromBufferAttribute(normal, i).applyMatrix3(turn).normalize().toArray());
            square.colors.push(tint.r * color.getX(i), tint.g * color.getY(i), tint.b * color.getZ(i));
          }
          square.indices.push(where.get(seen));
        });
      }
    };
    for (const object of keep) {
      const copy = object.clone(true);
      const left = [];
      copy.traverse((n) => {
        if (leave.includes(n.name)) left.push(n);
      });
      for (const n of left) n.parent.remove(n);
      // Instanced meshes become one mesh per instance (Godot's importer doesn't read glTF instancing).
      const instanced = [];
      copy.traverse((n) => {
        if (n.isInstancedMesh) instanced.push(n);
      });
      for (const inst of instanced) {
        if (cells && !Array.isArray(inst.material) && !inst.material.map) {
          bake(inst);
          inst.parent.remove(inst);
          continue;
        }
        const group = new THREE.Group();
        group.name = inst.name || 'instances';
        group.position.copy(inst.position);
        group.quaternion.copy(inst.quaternion);
        group.scale.copy(inst.scale);
        const matrix = new THREE.Matrix4();
        const colour = new THREE.Color();
        for (let i = 0; i < inst.count; i++) {
          let material = inst.material;
          if (inst.instanceColor) {
            inst.getColorAt(i, colour);
            material = [].concat(inst.material).map((m) => {
              const c = m.clone();
              if (c.color) c.color.multiply(colour);
              return c;
            });
            if (!Array.isArray(inst.material)) material = material[0];
          }
          const mesh = new THREE.Mesh(inst.geometry, material);
          inst.getMatrixAt(i, matrix);
          matrix.decompose(mesh.position, mesh.quaternion, mesh.scale);
          mesh.name = `${group.name}_${i}`;
          group.add(mesh);
          expanded++;
        }
        inst.parent.add(group);
        inst.parent.remove(inst);
      }
      if (cells && bakeAll) {
        copy.updateMatrixWorld(true);
        const plain = [];
        copy.traverse((n) => {
          if (n.isMesh && !Array.isArray(n.material) && n.material.isMeshLambertMaterial && n.material.vertexColors && !n.material.map && !n.material.transparent) plain.push(n);
        });
        for (const mesh of plain) {
          bakePainted(mesh);
          mesh.parent.remove(mesh);
        }
      }
      copy.traverse((n) => {
        if (!n.isMesh) return;
        meshes++;
        n.material = Array.isArray(n.material) ? n.material.map(toStandard) : toStandard(n.material);
      });
      exportRoot.add(copy);
    }
    const painted = new THREE.MeshStandardMaterial({ vertexColors: true, metalness: 0, roughness: 1 });
    for (const [key, square] of squares) {
      const geometry = new THREE.BufferGeometry();
      for (const [attribute, values] of [['position', square.positions], ['normal', square.normals], ['color', square.colors]]) {
        geometry.setAttribute(attribute, new THREE.Float32BufferAttribute(values, 3));
      }
      geometry.setIndex(square.indices);
      const mesh = new THREE.Mesh(geometry, painted);
      mesh.name = `plants:${key}`;
      exportRoot.add(mesh);
      meshes++;
    }

    const glb = await new GLTFExporter().parseAsync(exportRoot, { binary: true, onlyVisible: true });
    const bytes = new Uint8Array(glb);
    let binary = '';
    for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));

    // The view: the camera as the web game frames the lot on a phone, and the town's light.
    const sky = scene.children.find((o) => o.isHemisphereLight);
    const sun = scene.children.find((o) => o.isDirectionalLight);
    const hex = (c) => `#${c.getHexString()}`;
    const view = {
      camera: { position: camera.position.toArray(), quaternion: camera.quaternion.toArray(), fov: camera.fov, near: camera.near, far: camera.far },
      sky: { color: hex(sky.color), ground: hex(sky.groundColor), intensity: sky.intensity },
      sun: { color: hex(sun.color), intensity: sun.intensity, position: sun.position.toArray(), target: sun.target.position.toArray() },
      background: scene.fog ? hex(scene.fog.color) : null,
      fog: scene.fog ? { near: scene.fog.near, far: scene.fog.far } : null,
    };
    return { glb: btoa(binary), view, kept: keep.map((o) => o.name || o.type), meshes, expanded, squares: squares.size, materials: materials.size };
  }, { only: names(options.only), leave: names(options.leave), cells: Number(options.cells ?? 0), bakeAll: 'bake' in options });

  mkdirSync(out, { recursive: true });
  writeFileSync(join(out, `${name}.glb`), Buffer.from(result.glb, 'base64'));
  writeFileSync(join(out, `${name}.json`), JSON.stringify(result.view, null, 2) + '\n');
  console.log(`Exported ${result.kept.join(', ')}: ${result.meshes} meshes (${result.expanded} from instances, ${result.squares} squares of plants), ${result.materials} materials -> godot/exported/${name}.glb`);
  if (errors.length) console.log('Page errors:', errors);
  await browser.close();
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
