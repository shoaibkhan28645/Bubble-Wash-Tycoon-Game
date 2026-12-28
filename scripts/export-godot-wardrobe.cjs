// Exports the Bubble Shop's things from the web game for the Godot version, so both wear and put up the same models:
// - godot/exported/wardrobe.glb: every hat (nodes `hat_<id>`, in the head bone's own space) and each decoration of the
//   towns the Godot version has (nodes `decor_<id>`, at the spot's origin; the parts that move are named);
// - godot/exported/shop/<id>.png: the tile picture of each hat and decoration, as the web shop draws it.
//   npm run dev                      (in another terminal)
//   node scripts/export-godot-wardrobe.cjs [url]
//   npm run godot:sync               (writes its vertices as plain floats, as Godot needs)
const { chromium } = require('playwright');
const { mkdirSync, writeFileSync } = require('node:fs');
const { join } = require('node:path');

const url = process.argv[2] || 'http://localhost:5190/';
const out = join(__dirname, '..', 'godot', 'exported');
const TOWNS = ['roadside', 'willowbrook', 'starlight', 'skyport'];

(async () => {
  const browser = await chromium.launch();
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

  const result = await page.evaluate(async (towns) => {
    const THREE = await import('/node_modules/.vite/deps/three.js');
    const { GLTFExporter } = await import('/node_modules/three/examples/jsm/exporters/GLTFExporter.js');
    const { hatGeometry } = await import('/src/render/models/hats.ts');
    const { buildDecor } = await import('/src/render/models/decor.ts');
    const { thumbnailsFor } = await import('/src/render/thumbnails.ts');
    const { SHOP } = await import('/src/core/config.ts');
    const root = new THREE.Group();
    root.name = 'wardrobe';
    const paint = new THREE.MeshStandardMaterial({ name: 'toy', vertexColors: true, metalness: 0, roughness: 1 });
    const pictures = {};
    const thumbnails = thumbnailsFor(window.mogul.game.stage.renderer);
    for (const hat of SHOP.hats) {
      const geometry = hatGeometry(hat.id);
      if (!geometry) throw new Error(`No model for the hat ${hat.id}`);
      const mesh = new THREE.Mesh(geometry, paint);
      mesh.name = `hat_${hat.id}`;
      root.add(mesh);
      pictures[hat.id] = thumbnails.of({ hat: hat.id });
    }
    /** The statue's figure as it stands in its pose, no longer posable, and where its head is (for the hero's hat). */
    const cast = (statue) => {
      const model = statue.children[1];
      statue.updateMatrixWorld(true);
      const at = new THREE.Vector3();
      const still = [];
      model.traverse((m) => {
        if (!m.isMesh) return;
        const geometry = new THREE.BufferGeometry();
        const points = new Float32Array(m.geometry.attributes.position.count * 3);
        for (let i = 0; i < points.length / 3; i++) m.getVertexPosition(i, at).applyMatrix4(m.matrixWorld).toArray(points, i * 3);
        geometry.setAttribute('position', new THREE.BufferAttribute(points, 3));
        if (m.geometry.index) geometry.setIndex(Array.from(m.geometry.index.array));
        geometry.computeVertexNormals();
        still.push(new THREE.Mesh(geometry, paint));
      });
      const head = new THREE.Object3D();
      head.applyMatrix4(model.getObjectByName('head').matrixWorld);
      head.name = 'statue_head';
      statue.remove(model);
      still.forEach((m, i) => statue.add(Object.assign(m, { name: `gold_${i}` })));
      statue.add(head);
    };
    /** Names for the parts the game moves. */
    const NAMES = {
      tubeman: (o) => {
        for (let part = o, i = 0; (part = part.children.find((c) => c.isGroup)); i++) part.name = `segment_${i}`;
      },
      blower: (o) => (o.children[1].name = 'wheel'),
      scarecrow: (o) => (o.children[0].name = 'sway'),
      airballoon: (o) => ((o.name = 'afloat'), (o.children[1].name = 'flame')),
      fountain: (o) => (o.children[1].name = 'jet'),
      statue: cast,
      telescope: (o) => (o.children[1].name = 'scope'),
      globe: (o) => ((o.children[1].children[1].name = 'earth'), (o.children[2].name = 'orbit'), (o.children[2].children[0].rotation.z = -0.35)),
      biplane: (o) => (o.children[1].children[1].name = 'propeller'),
      monument: (o) => (o.children[1].name = 'top'),
      beehives: (o) => o.children.slice(1).forEach((bee, i) => (bee.name = `bee_${i}`)),
    };
    for (const decor of SHOP.decor) {
      pictures[decor.id] = thumbnails.of({ decor: decor.id, ...(decor.to ? { to: decor.to } : {}) });
      if (!towns.includes(decor.town)) continue;
      const built = buildDecor(decor.id, { to: decor.to ? { x: decor.to.x - decor.x, z: decor.to.z - decor.z } : undefined, hat: null });
      if (!built) throw new Error(`No model for the decoration ${decor.id}`);
      NAMES[decor.id]?.(built.object);
      built.object.traverse((n) => {
        if (n.isMesh) n.material = paint;
      });
      // (A turned object, the bunting's string, keeps its turn: it goes under a node of its own.)
      const holder = new THREE.Group();
      holder.name = `decor_${decor.id}`;
      holder.add(built.object);
      root.add(holder);
    }
    const glb = await new GLTFExporter().parseAsync(root, { binary: true, onlyVisible: true });
    const bytes = new Uint8Array(glb);
    let binary = '';
    for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
    return { glb: btoa(binary), pictures, nodes: root.children.map((c) => c.name) };
  }, TOWNS);

  mkdirSync(join(out, 'shop'), { recursive: true });
  writeFileSync(join(out, 'wardrobe.glb'), Buffer.from(result.glb, 'base64'));
  const missing = [];
  for (const [id, picture] of Object.entries(result.pictures)) {
    if (!picture) missing.push(id);
    else writeFileSync(join(out, 'shop', `${id}.png`), Buffer.from(picture.split(',')[1], 'base64'));
  }
  console.log(`Exported ${result.nodes.length} models (${result.nodes.join(', ')}) and ${Object.keys(result.pictures).length - missing.length} pictures`);
  if (missing.length) throw new Error(`No picture for ${missing.join(', ')}`);
  if (errors.length) console.log('Page errors:', errors);
  await browser.close();
})().catch((error) => {
  console.error(error);
  process.exit(1);
});
