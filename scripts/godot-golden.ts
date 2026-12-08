// Golden answers for the Godot version's rules: runs the web game's own TypeScript rules on fixed inputs and saves
// what they answer to godot/tests/golden/golden.json. The Godot tests (godot/tests/golden.gd) run the GDScript
// translations on the same inputs and must give the same answers, so a translation mistake shows up at once.
//   npm run godot:golden
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { CARS, STAGES, TUNING, UPGRADES, type Point } from '../src/core/config';
import {
  builtStages,
  formatCash,
  jobSeconds,
  levelFactor,
  levelStep,
  nextStars,
  padDrain,
  queueSpots,
  spawnSeconds,
  ticketPay,
  tipFor,
  upgradeCost,
  washSeconds,
  type Outcome,
} from '../src/systems/economy';
import { comboMultiplier, rollTicket } from '../src/systems/tickets';
import { smoothRouteMarked } from '../src/systems/vehicles';
import { guideTarget, helpTarget, type GuideView } from '../src/systems/guide';
import { newGame } from '../src/core/gameState';

type Case = { args: unknown[]; expect: unknown };
const out: Record<string, Case[]> = {};
const add = (name: string, args: unknown[], expect: unknown): void => void (out[name] ??= []).push({ args, expect });

const stageSets = [[], ['prerinse'], ['prerinse', 'foam'], STAGES.map((s) => s.id)];
const stagesOf = (ids: string[]) => ids.map((id) => STAGES.find((s) => s.id === id)!);
const servedSets = [['wash'], ['fuel'], ['fuel', 'wash'], ['fuel', 'snack'], ['fuel', 'snack', 'wash'], []];

for (const car of CARS) {
  for (const ids of stageSets) {
    for (const served of servedSets) {
      for (const quality of [1, 1.3]) {
        for (const snack of [1, 1.5]) add('ticket_pay', [car.id, ids, served, quality, snack], ticketPay(car, stagesOf(ids), served, quality, snack));
      }
    }
  }
}
for (const dirt of ['dusty', 'muddy', 'swamp'] as const) {
  for (const ids of stageSets) add('wash_seconds', [dirt, ids], washSeconds(dirt, stagesOf(ids), TUNING.wash));
}
for (const cost of [52, 78, 300, 73000]) {
  for (const paid of [0, 30, cost - 1]) {
    for (const cash of [0, 5, 1000]) {
      for (const dt of [1 / 60, 0.1]) add('pad_drain', [cost, paid, cash, dt], padDrain(cost, paid, cash, dt, TUNING.pads));
    }
  }
}
const unlockedSets = [['bay1'], ['bay1', 'register', 'washer', 'bay2'], ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant', 'soap'], ['bay1', 'soap', 'dryer', 'wax', 'garage', 'tunnel']];
for (const unlocked of unlockedSets) {
  for (const station of [undefined, 'bay', 'dryer', 'wax', 'garage'] as const) add('built_stages', [unlocked, station ?? ''], builtStages(unlocked, station).map((s) => s.id));
}
for (const value of [0, 0.4, 9, 999, 1000, 1049, 1050, 9999, 10000, 15500, 999999, 1e6, 3.45e6, 2.5e9, 1.1e12, 123456789, -5]) add('format_cash', [value], formatCash(value));
for (const [name, kind] of Object.entries(UPGRADES.kinds)) {
  for (const level of [0, 1, 3, 10]) {
    add('level_factor', [name, level], levelFactor(kind, level));
    add('level_step', [name, level], levelStep(kind, level));
    for (const growth of [1.15, 1.2]) add('upgrade_cost', [name, 1.5, level, growth], upgradeCost(kind, 1.5, level, growth));
  }
}
for (const level of [0, 1, 2, 3, 5, 6, 9]) add('queue_spots', [TUNING.cars.queueSpots, level], queueSpots(TUNING.cars.queueSpots, UPGRADES.kinds.queue, level));
for (const pay of [10, 15, 37, 60]) {
  for (const left of [0, 0.3, 0.5, 0.51, 1]) add('tip_for', [pay, left], tipFor(pay, left, TUNING.customers));
}
for (const stars of [1, 2.95, 3, 4.98, 5]) {
  for (const outcome of ['happy', 'okay', 'angry'] as Outcome[]) add('next_stars', [stars, outcome], nextStars(stars, outcome, TUNING.stars));
  for (const bonus of [0, 0.25]) add('spawn_seconds', [stars, bonus], spawnSeconds(TUNING.cars.spawnSeconds, stars, TUNING.stars.arrivalPerStar, bonus));
}
for (const unlocked of unlockedSets) {
  for (const dirt of ['dusty', 'muddy', 'swamp'] as const) {
    for (const levels of [{}, { 'bay1.speed': 3, 'player.scrub': 2 }]) {
      for (const byPlayer of [false, true]) {
        for (const [id, kind] of [['bay1', 'bay'], ['dryer', 'dryer'], ['pump1', 'pump']]) add('job_seconds', [id, kind, dirt, unlocked, levels, byPlayer], jobSeconds(id!, kind!, dirt, { unlocked, levels }, byPlayer));
      }
    }
  }
}
for (let served = 0; served <= 6; served++) add('combo_multiplier', [served], comboMultiplier(served));
const serveSets = [['wash'], ['wash', 'fuel'], ['wash', 'fuel', 'snack']];
for (const serve of serveSets) {
  for (let r = 0; r < 1; r += 0.07) add('roll_ticket', [serve, r], rollTicket((need) => serve.includes(need), () => r));
}

// Routes cars drive on the Roadside lot: in off the road, into a bay, out to the side street and away.
const routes: Point[][] = [
  [{ x: -34, z: -14.8 }, { x: -6.1, z: -14.8 }, { x: -4.5, z: -13.2 }, { x: -4.5, z: -7.3 }],
  [{ x: -4.5, z: -3 }, { x: -4.5, z: 2.8 }, { x: 13, z: 2.8 }, { x: 13, z: 17.4 }, { x: 19.9, z: 17.4 }, { x: 21.5, z: 15.8 }, { x: 21.5, z: -13.2 }, { x: 23.1, z: -14.8 }, { x: 60, z: -14.8 }],
  [{ x: 0, z: 0 }, { x: 0, z: 0 }, { x: 3, z: 0 }, { x: 3, z: 0.5 }, { x: 3, z: 4 }],
  [{ x: 1, z: 1 }, { x: 1, z: 5 }, { x: 1, z: 9 }],
  [{ x: 1, z: 1 }],
  [{ x: 0, z: 0 }, { x: 0.3, z: 0.1 }, { x: 0.2, z: 0.6 }, { x: -2, z: 0.6 }],
];
for (const route of routes) {
  for (const radius of [2, 0.5]) add('smooth_route_marked', [route.map((p) => [p.x, p.z]), radius], (({ points, ends }) => ({ points: points.map((p) => [p.x, p.z]), ends }))(smoothRouteMarked(route, radius)));
}

// The tutorial's hand.
const views: Partial<GuideView>[] = [
  { firstCar: { x: -4.5, z: -3 }, pile: null, pad: null },
  { firstCar: null, pile: { x: -7.4, z: -0.2 }, pileCash: 60, pileCap: 500, pad: { at: { x: -1.4, z: 7.5 }, owed: 52 } },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: -1.4, z: 7.5 }, owed: 52 }, nextCar: { x: -4.5, z: -3 } },
  { firstCar: null, pile: { x: -1.4, z: 5.7 }, pileCash: 450, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, waiting: { at: { x: 2.7, z: -2.4 }, kind: 'bay' } },
  { firstCar: null, pile: { x: -1.4, z: 5.7 }, pileCash: 100, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, waiting: null },
  { firstCar: null, pile: { x: -1.4, z: 5.7 }, pileCash: 300, pileCap: Number.POSITIVE_INFINITY, pad: null, waiting: null },
];
const states = [
  { flags: [], cash: 0, unlocked: ['bay1'] },
  { flags: ['washed'], cash: 0, unlocked: ['bay1'] },
  { flags: ['washed', 'collected'], cash: 60, unlocked: ['bay1'] },
  { flags: ['washed', 'collected'], cash: 10, unlocked: ['bay1', 'register'] },
  { flags: ['washed', 'collected'], cash: 100, unlocked: ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant'] },
];
for (const s of states) {
  for (const v of views) {
    const view: GuideView = { firstCar: null, pile: null, pad: null, shelf: null, lowStation: null, carrying: false, lowOnSoap: false, waiting: null, fuelCar: null, nextCar: null, upgrade: null, ...v };
    const state = { ...newGame(), ...s };
    const pick = (step: { at: Point; text: string } | null) => (step ? { at: [step.at.x, step.at.z], text: step.text } : null);
    const plain = { ...v, pileCap: v.pileCap === Number.POSITIVE_INFINITY ? 'inf' : v.pileCap };
    add('guide_target', [s, plain], pick(guideTarget(state, view)));
    add('help_target', [s, plain], pick(helpTarget(state, view)));
  }
}

const dir = join('godot', 'tests', 'golden');
mkdirSync(dir, { recursive: true });
writeFileSync(join(dir, 'golden.json'), JSON.stringify(out));
console.log(`Golden answers: ${Object.entries(out).map(([k, v]) => `${k} ${v.length}`).join(', ')} -> ${dir}/golden.json`);
