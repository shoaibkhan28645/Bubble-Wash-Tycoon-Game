// Tables the Godot version reads that aren't data files in the web game, worked out by the web game's own code and saved
// to godot/data/: the park's ride tracks (every point, its heading, its up, when it's reached; what of them is solid;
// their meshes), the swan boats' way round the lake, what's solid of each building, and where the moving parts and seats
// of the ride models are; the airport's planes (their sizes, what's solid of them), the seats in its lounges, and what's
// solid there (scripts/export-godot-airport.cjs).
//   npm run godot:sync    (runs after the copying)
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { NodeIO, getBounds, type Node } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { BufferAttribute, CatmullRomCurve3, Vector3 } from 'three';
import { STARLIGHT } from '../src/core/starlight';
import { SKYPORT } from '../src/core/skyport';
import type { ParkLayout } from '../src/core/config';
import { Track, trackMesh, trackSolids, type TrackStyle } from '../src/render/track';
import { BOAT_LANE, BOAT_LOOP, PARK_SOLIDS } from '../src/render/models/park';
import { LIVERIES, PLANES, seatAt } from '../src/render/models/airport';
import { RIDES } from '../src/systems/park';

const OUT = join('godot', 'data');
mkdirSync(OUT, { recursive: true });
const round = (x: number, places = 5): number => Number(x.toFixed(places));
const list = (a: ArrayLike<number>, places = 4): number[] => Array.from(a, (x) => round(x, places));

/** Every node of a model that isn't a mesh, with where it is in its parent and which that is (none of them is turned). */
async function parts(file: string): Promise<Record<string, { at: number[]; in: string }>> {
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
  const doc = await io.read(file);
  const out: Record<string, { at: number[]; in: string }> = {};
  const walk = (node: Node, parent: string): void => {
    if (!node.getMesh()) out[node.getName()] = { at: parent ? list(node.getTranslation()) : [0, 0, 0], in: parent };
    for (const child of node.listChildren()) walk(child, node.getName());
  };
  for (const scene of doc.getRoot().listScenes()) for (const node of scene.listChildren()) walk(node, '');
  return out;
}

// The park.
{
  const layout = STARLIGHT.layout as ParkLayout;
  const tracks: Record<string, unknown> = {};
  const models: Record<string, unknown> = {};
  const files = readdirSync(join('godot', 'models', 'buildings'));
  for (const [id, def] of Object.entries(RIDES)) {
    const file = `${def.model.replace('pk_', 'park-')}.glb`;
    if (files.includes(file)) models[id] = await parts(join('godot', 'models', 'buildings', file));
    const spot = layout.rides[id]?.track;
    if (!def.track || !spot) continue;
    const track = new Track(spot, def.track as TrackStyle);
    const keepOut = layout.rides[id]!.deck ? [layout.rides[id]!.deck!] : [];
    const samples = Array.from({ length: track.count }, (_, i) => track.sample(i));
    const geometry = trackMesh(track, keepOut).geometry;
    const read = (name: string): number[] => list((geometry.getAttribute(name) as BufferAttribute).array, name === 'position' ? 4 : 3);
    tracks[id] = {
      style: track.style,
      length: track.length,
      step: track.step,
      marks: track.marks,
      lifts: spot.lifts ?? [],
      pool: spot.pool ?? {},
      lapSeconds: track.lapSeconds,
      // Seconds into a lap at each point (the last one's back at the start).
      clock: Array.from({ length: track.count + 1 }, (_, i) => round((track as unknown as { clock: number[] }).clock[i]!)),
      pos: samples.flatMap((s) => list(s.pos.toArray(), 5)),
      ahead: samples.flatMap((s) => list(s.ahead.toArray(), 5)),
      up: samples.flatMap((s) => list(s.up.toArray(), 5)),
      solids: trackSolids(track, keepOut).map((r) => [r.minX, r.maxX, r.minZ, r.maxZ]),
      mesh: { position: read('position'), normal: read('normal'), color: read('color'), index: Array.from(geometry.getIndex()!.array) },
    };
  }
  // The boats' loop: out past the two lanes' mouths and round the lake (src/render/models/park.ts planTrips).
  const lake = layout.lake!;
  const at = layout.rides.boats!.at;
  const berths = Object.entries(models.boats as Record<string, { at: number[] }>)
    .filter(([name]) => /^pk_boats_boat\d+$/.test(name))
    .map(([, p]) => p.at);
  const mouth = (side: number): Vector3 => {
    const homes = berths.filter((h) => Math.sign(h[2]!) === side);
    return new Vector3(at.x + Math.max(...homes.map((h) => h[0]!)) + BOAT_LANE, 0, at.z + homes[0]![2]!);
  };
  const loop = new CatmullRomCurve3([mouth(-1), mouth(1), ...BOAT_LOOP.map(([u, v]) => new Vector3(lake.x + u * lake.rx, 0, lake.z + v * lake.rz))], true, 'centripetal')
    .getSpacedPoints(160)
    .slice(0, -1);
  writeFileSync(join(OUT, 'park.json'), JSON.stringify({ solids: PARK_SOLIDS, tracks, boatLoop: loop.map((p) => [round(p.x), round(p.z)]), models }));
  console.log(`Worked out the park's tables -> ${join(OUT, 'park.json')}: ${Object.keys(tracks).length} tracks, ${Object.keys(models).length} rides' parts`);
}

// The airport.
{
  const { layout } = SKYPORT;
  const planes: Record<string, unknown> = {};
  for (const [kind, p] of Object.entries(PLANES)) planes[kind] = { ...p.size, ...p.solid, model: p.model, spinner: p.spinner, fans: p.fans, blur: p.blur, wheel: p.wheel, livery: p.livery, airstair: p.airstair, cargoDoor: p.cargoDoor };
  // Everyone's seat in each lounge, in the order they're taken.
  const seats: Record<string, number[][]> = {};
  for (const [key, gate] of Object.entries(layout.gates)) seats[key] = Array.from({ length: 24 }, (_, i) => seatAt(gate.lounge, i)).map((p) => [round(p.x), round(p.z)]);
  // The catering truck's outline on the ground (it comes and goes): [minX, maxX, minZ, maxZ] round its own middle.
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
  const files = readdirSync(join('godot', 'models', 'buildings')).filter((f) => f.startsWith('skyport-') && f.endsWith('.glb'));
  let catering: number[] = [];
  for (const file of files) {
    const doc = await io.read(join('godot', 'models', 'buildings', file));
    const node = doc.getRoot().listNodes().find((n) => n.getName() === 'sp_catering');
    if (!node) continue;
    const [x, , z] = node.getWorldTranslation();
    const { min, max } = getBounds(node);
    catering = [min[0] - x, max[0] - x, min[2] - z, max[2] - z].map((v) => round(v));
  }
  if (catering.length === 0) throw new Error("No catering truck in the airport's models");
  const solids = JSON.parse(readFileSync(join('godot', 'exported', 'airport_solids.json'), 'utf8')) as { start: number[][]; built: Record<string, unknown> };
  writeFileSync(join(OUT, 'airport.json'), JSON.stringify({ planes, liveries: LIVERIES, seats, catering, solids }));
  console.log(`Worked out the airport's tables -> ${join(OUT, 'airport.json')}: ${Object.keys(planes).length} planes, ${solids.start.length} solid things`);
}
