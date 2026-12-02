// Exports a town's built-in-code scenery (ground, roads, lot, trees, buildings) from the running web game to a GLB
// file the Godot version imports, so both versions draw the same lot. The moving parts (cars, people, cash, effects)
// are left out: Godot spawns its own. Repeated objects (trees, lamps) are written out one by one, plain materials
// replace three.js's Lambert and Phong ones (no metal, fully rough), and the view (camera and light) goes in a JSON
// file beside the model.
//   npm run dev                      (in another terminal)
//   node scripts/export-godot-scene.cjs [url] [out-name]
//   npm run godot:sync               (writes its vertices as plain floats, as Godot needs)
const { chromium } = require('playwright');
const { mkdirSync, writeFileSync } = require('node:fs');
const { join } = require('node:path');

const url = process.argv[2] || 'http://localhost:5190/';
const name = process.argv[3] || 'roadside_start';
const out = join(__dirname, '..', 'godot', 'exported');

(async () => {
  const browser = await chromium.launch();
  // A 9:16 phone, the Godot project's shape (720 x 1280): the web game frames its camera for the screen's shape.
  const page = await browser.newPage({ viewport: { width: 360, height: 640 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto(url, { waitUntil: 'load' });
  let ready = false;
  for (let i = 0; i < 240 && !ready; i++) {
    await page.waitForTimeout(500);
    ready = await page.evaluate(() => !!window.mogul?.game && !!document.querySelector('#loading')?.hidden);
  }
  if (!ready) throw new Error(`The game never finished loading at ${url}: ${errors.join('; ')}`);

  const result = await page.evaluate(async () => {
    const THREE = await import('/node_modules/.vite/deps/three.js');
    const { GLTFExporter } = await import('/node_modules/three/examples/jsm/exporters/GLTFExporter.js');
    const { scene, camera } = window.mogul.game.stage;
    // Moving and passing things are the Godot game's own to draw.
    const moving = (o) => o.isLight || /^(person|car|cash|blob-shadows|box-shadows)$/.test(o.name) || /^(fx|carried):/.test(o.name);
    const keep = scene.children.filter((o) => o.visible && !moving(o) && (o.isGroup || o.isMesh));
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
    for (const object of keep) {
      const copy = object.clone(true);
      // Instanced meshes become one mesh per instance (Godot's importer doesn't read glTF instancing).
      const instanced = [];
      copy.traverse((n) => {
        if (n.isInstancedMesh) instanced.push(n);
      });
      for (const inst of instanced) {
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
      copy.traverse((n) => {
        if (!n.isMesh) return;
        meshes++;
        n.material = Array.isArray(n.material) ? n.material.map(toStandard) : toStandard(n.material);
      });
      exportRoot.add(copy);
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
    return { glb: btoa(binary), view, kept: keep.map((o) => o.name || o.type), meshes, expanded, materials: materials.size };
  });

  mkdirSync(out, { recursive: true });
  writeFileSync(join(out, `${name}.glb`), Buffer.from(result.glb, 'base64'));
  writeFileSync(join(out, `${name}.json`), JSON.stringify(result.view, null, 2) + '\n');
  console.log(`Exported ${result.kept.join(', ')}: ${result.meshes} meshes (${result.expanded} from instances), ${result.materials} materials -> godot/exported/${name}.glb`);
  if (errors.length) console.log('Page errors:', errors);
  await browser.close();
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
