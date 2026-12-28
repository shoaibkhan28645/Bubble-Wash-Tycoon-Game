// Saves what's solid at Skyport (the terminal's walls, the counters, the parked trucks, everything standing about) for
// the Godot version, as the running web game has it: what's there from the start, and what each thing bought adds or
// takes away. Reading it off the game saves working the same shapes out twice.
//   npm run dev                      (in another terminal)
//   node scripts/export-godot-airport.cjs [url]      -> godot/exported/airport_solids.json
//   npm run godot:sync
const { chromium } = require('playwright');
const { readFileSync, writeFileSync } = require('node:fs');
const { join } = require('node:path');

const url = process.argv[2] || 'http://localhost:5190/';
const root = join(__dirname, '..');
const save = readFileSync(join(root, 'godot', 'tests', 'skyport_arrival.json'), 'utf8');
const order = JSON.parse(readFileSync(join(root, 'src', 'data', 'towns', 'skyport', 'pads.json'), 'utf8')).map((p) => p.id);

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 360, height: 640 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.addInitScript((text) => localStorage.setItem('bubble-wash-dev-save', text), save);
  await page.goto(url, { waitUntil: 'load' });
  await page.waitForFunction(() => !!window.skyport && !!document.querySelector('#loading')?.hidden, null, { timeout: 120000 });
  const result = await page.evaluate(async (order) => {
    const { solids } = window.skyport;
    const { pads } = window.mogul.game.bot;
    const round = (x) => Math.round(x * 1e4) / 1e4;
    const flat = () => solids.map((r) => [r.minX, r.maxX, r.minZ, r.maxZ].map(round));
    const start = flat();
    const built = {};
    let before = start;
    for (const id of order.slice(2)) {
      pads.finishConstruction(id);
      const after = flat();
      const left = after.map((r) => r.join());
      const gone = [];
      for (const r of before) {
        const i = left.indexOf(r.join());
        if (i >= 0) left.splice(i, 1);
        else gone.push(r);
      }
      built[id] = { add: left.map((r) => r.split(',').map(Number)), gone };
      before = after;
    }
    return { start, built, total: before.length };
  }, order);
  await browser.close();
  if (errors.length > 0) throw new Error(errors.join('; '));
  const out = join(root, 'godot', 'exported', 'airport_solids.json');
  writeFileSync(out, JSON.stringify({ start: result.start, built: result.built }));
  console.log(`${result.start.length} solid from the start, ${result.total} at the end -> ${out}`);
  for (const [id, b] of Object.entries(result.built)) if (b.add.length + b.gone.length > 0) console.log(`  ${id}: +${b.add.length} -${b.gone.length}`);
})();
