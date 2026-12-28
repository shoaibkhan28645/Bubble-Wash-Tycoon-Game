// Golden answers for the Godot version's rules: runs the web game's own TypeScript rules on fixed inputs and saves
// what they answer to godot/tests/golden/golden.json. The Godot tests (godot/tests/golden.gd) run the GDScript
// translations on the same inputs and must give the same answers, so a translation mistake shows up at once.
//   npm run godot:golden
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { CARS, JOBS, STAGES, TUNING, UPGRADES, fixedSolids, type Point } from '../src/core/config';
import { readFileSync } from 'node:fs';
import { addProgress, carOfDay, claimable, claimCalendar, claimMission, daysToGift, pickMissions, rollDay, type MissionKind, type MissionTown } from '../src/systems/daily';
import * as wardrobe from '../src/systems/wardrobe';
import { nextGift } from '../src/systems/wardrobe';
import { perkValue } from '../src/systems/perks';
import { nextRank, rankFor, perk as rankPerk, townValue } from '../src/systems/career';
import { JOURNEY, previousStop, stopStatus } from '../src/systems/journey';
import { itemFor } from '../src/systems/suggestions';
import { interstitialAllowed } from '../src/systems/ads';
import { padStep } from '../src/systems/progress';
import { claimContract, countTask, refreshBoard, tasksFor } from '../src/systems/contracts';
import { checkGoals, goalProgress } from '../src/systems/townGoals';
import { town, SHOP } from '../src/core/config';
import { ROADSIDE } from '../src/core/towns';
import { WILLOWBROOK } from '../src/core/willowbrook';
import { Pedestrians } from '../src/systems/pedestrians';
import { benchSeats } from '../src/systems/waitingDrivers';
import { basePay, JobBoard, roundPay, secondsToNext, streakMultiplier, type JobSpot } from '../src/systems/jobs';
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
  upgradeScale,
  washSeconds,
  type Outcome,
} from '../src/systems/economy';
import { comboMultiplier, rollTicket } from '../src/systems/tickets';
import { smoothRouteMarked } from '../src/systems/vehicles';
import { guideTarget, helpTarget, type GuideView } from '../src/systems/guide';
import { newGame } from '../src/core/gameState';
import { parseSave, serialize } from '../src/core/migrate';
import { finishGems, halveBuild, secondsLeft, soonestBuild } from '../src/systems/construction';
import { IncomeTracker, offlineEarnings } from '../src/systems/offline';
import { backgroundIncome, empireOfflineEarnings } from '../src/core/empire';
import { Crops, StandStock, type CrateCarrier, type GoodId } from '../src/systems/crops';
import { ANIMALS, Livestock } from '../src/systems/animals';
import { BarnStore } from '../src/systems/barn';
import { Bakery } from '../src/systems/bakery';
import { Deliveries } from '../src/systems/deliveries';
import { WalkUps } from '../src/systems/walkups';
import { FarmTraffic, type LegPlan } from '../src/systems/farmTraffic';
import { aroundCar, carIn } from '../src/systems/roadRules';
import { NavGrid } from '../src/systems/nav';
import { STARLIGHT } from '../src/core/starlight';
import type { ParkLayout } from '../src/core/config';
import { ParkCrowd, eveningAt, type ParkVisitor, type Ride } from '../src/systems/park';
import { ParkSupplies, STALL_SUPPLY, type ParkSupply, type SupplyStall } from '../src/systems/parkSupplies';
import { Litter } from '../src/systems/litter';
import { shelfBonus, winPlush } from '../src/systems/prizes';
import { Track, type TrackStyle } from '../src/render/track';
import { PARK_SOLIDS } from '../src/render/models/park';
import { Quaternion, Vector3 } from 'three';
import { SKYPORT } from '../src/core/skyport';
import { seatAt } from '../src/render/models/airport';
import type { AirportLayout } from '../src/core/config';
import { Airfield, flightPay, ringAt, type Flight, type Phase } from '../src/systems/airport';
import { Passengers, type PaxAvatar, type PaxState } from '../src/systems/passengers';
import { Airline } from '../src/systems/airline';
import { Fog, Tower } from '../src/systems/tower';
import { Celebrity, WISHES } from '../src/systems/vip';
import { ease, eastLimit, mayTurn, swingOut, westLimit, type Lane, type RoadUser } from '../src/systems/road';
import type { Carrier } from '../src/systems/carry';
import type { WalkUpCounter } from '../src/systems/walkups';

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
  // Supplies running low, a car at the pump, the first upgrade.
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, shelf: { x: 6, z: 4 }, lowStation: { x: -4.5, z: -3 }, carrying: false, lowOnSoap: true },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, shelf: { x: 6, z: 4 }, lowStation: { x: -4.5, z: -3 }, carrying: true, lowOnSoap: true },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, shelf: { x: 6, z: 4 }, lowStation: { x: 9, z: -3 }, carrying: false, lowOnSoap: false },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, shelf: { x: 6, z: 4 }, lowStation: { x: 9, z: -3 }, carrying: true, lowOnSoap: false },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 50 }, fuelCar: { x: 12, z: -9 } },
  { firstCar: null, pile: { x: -1.4, z: 5.7 }, pileCash: 100, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, upgrade: { x: -6, z: -1 }, waiting: { at: { x: 12, z: -9 }, kind: 'pump' } },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: { at: { x: 1.5, z: -3 }, owed: 900 }, waiting: { at: { x: 14, z: 8 }, kind: 'counter' }, lowStation: { x: -4.5, z: -3 }, shelf: { x: 6, z: 4 } },
  { firstCar: null, pile: null, pileCash: 0, pileCap: 500, pad: null, waiting: { at: { x: 2, z: 2 }, kind: 'tunnel' } },
];
const states = [
  { flags: [], cash: 0, unlocked: ['bay1'] },
  { flags: ['washed'], cash: 0, unlocked: ['bay1'] },
  { flags: ['washed', 'collected'], cash: 60, unlocked: ['bay1'] },
  { flags: ['washed', 'collected'], cash: 10, unlocked: ['bay1', 'register'] },
  { flags: ['washed', 'collected'], cash: 100, unlocked: ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant'] },
  { flags: ['washed', 'collected', 'supplied'], cash: 100, unlocked: ['bay1', 'register', 'washer', 'bay2', 'pump1'] },
  { flags: ['washed', 'collected', 'supplied', 'fueled'], cash: 100, unlocked: ['bay1', 'register', 'washer', 'bay2', 'pump1'] },
  { flags: ['washed', 'collected', 'upgraded'], cash: 100, unlocked: ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant', 'runner'] },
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

// (src/core/jobs.ts clearOf; that module draws, so it isn't imported here.)
const clearOf = (p: Point, rects: { minX: number; maxX: number; minZ: number; maxZ: number }[], margin = 0.45): boolean =>
  rects.every((r) => p.x < r.minX - margin || p.x > r.maxX + margin || p.z < r.minZ - margin || p.z > r.maxZ + margin);

// Rush jobs: the sums, then the board played through on fixed random numbers (a keen hero who walks straight to
// each job, and one who never does), every event compared.
for (const amount of [0, 7, 49.4, 50.5, 99, 151, 1534, 12345.6, 987654]) add('round_pay', [amount], roundPay(amount));
const nexts = [null, { cost: 1000, owed: 0 }, { cost: 1000, owed: 900 }, { cost: 90000, owed: 80000 }];
for (const next of nexts) {
  for (const incomePerMinute of [0, 30, 300, 5000]) {
    add('job_sums', [next, incomePerMinute], {
      toNext: (() => { const s = secondsToNext({ next, incomePerMinute }); return Number.isFinite(s) ? s : 'inf'; })(),
      pay: basePay(JOBS.tuning, { next, incomePerMinute }),
    });
  }
}
for (const n of [0, 1, 2, 3, 4, 5, 9]) add('streak_multiplier', [n], streakMultiplier(JOBS.tuning, n));
{
  const layoutJson = JSON.parse(readFileSync('src/data/towns/roadside/layout.json', 'utf8')) as { jobSpots: Record<string, JobSpot[]> };
  let seed = 12345;
  const randoms: number[] = [];
  for (let i = 0; i < 3000; i++) {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    randoms.push(seed / 2147483648);
  }
  const walk = { minX: -12, maxX: 12, minZ: -22, maxZ: 28 };
  const solids = [{ minX: -8, maxX: -5.5, minZ: 9, maxZ: 11 }, { minX: 1, maxX: 3, minZ: 13, maxZ: 16 }];
  const scenarios = [
    { name: 'keen', keen: true, built: ['bay2', 'soap', 'mart'], income: 300, next: { cost: 1000, owed: 900 }, steps: 3000, done: null, pauseFrom: -1, pauseTo: -1, limits: false },
    { name: 'idle', keen: false, built: ['bay2', 'soap', 'mart'], income: 300, next: { cost: 1000, owed: 900 }, steps: 6000, done: null, pauseFrom: -1, pauseTo: -1, limits: false },
    { name: 'golden', keen: true, built: ['bay2', 'soap', 'mart'], income: 2000, next: null, steps: 3000, done: 4, pauseFrom: 400, pauseTo: 600, limits: true },
    { name: 'far', keen: true, built: ['soap'], income: 20, next: { cost: 90000, owed: 80000 }, steps: 3000, done: null, pauseFrom: -1, pauseTo: -1, limits: true },
    { name: 'near', keen: true, built: ['bay2', 'soap', 'mart'], income: 3000, next: { cost: 1000, owed: 900 }, steps: 1500, done: null, pauseFrom: -1, pauseTo: -1, limits: false },
  ];
  for (const sc of scenarios) {
    let i = 0;
    const board = new JobBoard(JOBS.jobs, JOBS.tuning, () => randoms[i++ % randoms.length]!);
    let hero = { x: 0, z: 0 };
    const speed = 4;
    const dt = 0.1;
    const events: unknown[] = [];
    let done = 0;
    for (let step = 0; step < sc.steps; step++) {
      const ctx = {
        town: 'carWash' as const,
        hero,
        heroSpeed: speed,
        incomePerMinute: sc.income,
        next: sc.next,
        built: (id: string) => sc.built.includes(id),
        spots: layoutJson.jobSpots,
        allowed: true,
        paused: step >= sc.pauseFrom && step < sc.pauseTo,
        blocked: false,
        ...(sc.done !== null ? { done: sc.done + done } : {}),
        ...(sc.limits ? {
          reachable: (p: Point) => p.x > walk.minX + 0.6 && p.x < walk.maxX - 0.6 && p.z > walk.minZ + 0.6 && p.z < walk.maxZ - 0.6,
          free: (p: Point) => clearOf(p, solids),
        } : {}),
      };
      for (const e of board.update(dt, ctx)) {
        const j = e.job;
        const pt = (p: Point | null) => (p ? [p.x, p.z] : null);
        if (e.kind === 'done') done++;
        events.push({
          step, kind: e.kind, id: j.def.id, pay: j.pay, golden: j.golden, multiplier: j.multiplier, limit: j.limit, left: j.left,
          from: pt(j.from), to: pt(j.to), items: j.items.map(pt), ...(e.kind === 'picked' ? { at: pt(e.at) } : {}),
        });
      }
      const target = sc.keen ? board.target(hero) : null;
      if (target) {
        const d = Math.hypot(target.x - hero.x, target.z - hero.z);
        const stride = speed * dt;
        hero = d <= stride ? { x: target.x, z: target.z } : { x: hero.x + ((target.x - hero.x) / d) * stride, z: hero.z + ((target.z - hero.z) / d) * stride };
      }
    }
    add('job_board', [sc, randoms, layoutJson.jobSpots, walk, solids], { events, streak: board.streak, ignored: board.ignored });
  }
}

// The Car of the Day, for a run of dates (a hash of the date picks it).
for (let day = 0; day < 40; day++) {
  const d = new Date(Date.UTC(2026, 11, 1 + day * 9));
  const date = d.toISOString().slice(0, 10);
  add('car_of_day', [date], carOfDay(date).id);
}

// Daily missions: the day's three for a run of dates, for what's built and the kind of town.
{
  const builds = [['bay1'], ['bay1', 'register', 'washer', 'bay2'], ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant', 'soap', 'mart'], ['bay1', 'register', 'washer', 'bay2', 'pump1', 'mart', 'tunnel', 'garage', 'cart', 'bumper']];
  for (let day = 0; day < 24; day++) {
    const date = new Date(Date.UTC(2026, 11, 1 + day * 5)).toISOString().slice(0, 10);
    const built = builds[day % builds.length]!;
    const kind: MissionTown = (['carWash', 'carWash', 'park', 'farm', 'airport'] as const)[day % 5]!;
    add('pick_missions', [date, built, kind], pickMissions(date, built, kind));
  }
}

// A few days of play: rolling the day (and travelling away and back), counting, claiming, the calendar.
{
  const g = newGame();
  g.unlocked.push('register', 'washer', 'bay2', 'pump1', 'mart');
  const log: unknown[] = [];
  const steps: unknown[] = [];
  const kinds = ['wash', 'handWash', 'earn', 'tips', 'upgrade', 'snack', 'fuel', 'combo', 'jobs', 'vip'];
  for (let day = 0; day < 9; day++) {
    const date = new Date(Date.UTC(2026, 11, 3 + day)).toISOString().slice(0, 10);
    const town = day === 4 ? 'park' : 'carWash';
    steps.push(['roll', date, town]);
    log.push(rollDay(g, date, town as MissionTown));
    for (let i = 0; i < 30; i++) {
      const kind = kinds[(day * 7 + i * 3) % kinds.length]!;
      const amount = kind === 'earn' ? 37 * (i + 1) : 1;
      steps.push(['add', kind, amount]);
      log.push(addProgress(g, kind as MissionKind, amount));
    }
    for (let i = 0; i < 3; i++) {
      steps.push(['claim', i]);
      log.push(claimMission(g, i));
    }
    if (day !== 2) {
      steps.push(['calendar', date]);
      log.push([daysToGift(g, date), claimCalendar(g, date), claimCalendar(g, date), claimable(g, date)]);
    }
  }
  add('daily_run', [steps], { log, daily: g.daily, gems: g.gems });
}

// The weekly gift: the cheapest thing not owned yet.
{
  const g = newGame();
  const out: string[] = [];
  for (let i = 0; i < 8; i++) {
    const gift = nextGift(g);
    out.push(gift?.id ?? '');
    if (gift) g.wardrobe.owned.push(gift.id);
  }
  add('next_gift', [], out);
}

// The shop: hundreds of things tried at random (bought, raised, worn, put away, kept as loadouts, earned), and what's
// saved after each.
for (const start of [4242, 99]) {
  let seed = start;
  const rand = (n: number): number => Math.floor(((seed = (seed * 48271) % 2147483647) / 2147483647) * n);
  const ids = [...[...SHOP.outfits, ...SHOP.hats, ...SHOP.trails, ...SHOP.brands, ...SHOP.decor].map((i) => i.id), 'nothing'];
  const id = (): string => ids[rand(ids.length)]!;
  const days = ['2026-12-09', '2026-12-10', '2027-01-01', '2028-02-29'];
  const towns = ['roadside', 'willowbrook'];
  const flags = [...new Set([...SHOP.outfits, ...SHOP.hats, ...SHOP.trails, ...SHOP.brands, ...SHOP.decor].flatMap((i) => (i.earn?.flag ? [i.earn.flag] : [])))];
  const ops: [string, ...(string | number)[]][] = [];
  for (let i = 0; i < 400; i++) {
    const day = days[Math.floor(i / 100)]!;
    const what = rand(17);
    if (what < 5) ops.push(['buy', id(), day]);
    else if (what < 7) ops.push(['level', id()]);
    else if (what === 7) ops.push(['equip', id()]);
    else if (what === 8) ops.push(['unequip', ['hat', 'trail', 'brand'][rand(3)]!]);
    else if (what === 9) ops.push(['toggle', id()]);
    else if (what === 10) ops.push(['save', rand(4), ['Main Street', 'Farm'][rand(2)]!, towns[rand(2)]!]);
    else if (what === 11) ops.push(['wear', rand(4)]);
    else if (what === 12) ops.push(['roll', day]);
    else if (what === 13) ops.push(['gems', rand(400)]);
    else if (what === 14) ops.push(['earn', flags[rand(flags.length)] ?? '', rand(3), [0, 10000, 250000, 5e7][rand(4)]!]);
    else if (what === 15) ops.push(['title', ['', ...SHOP.sets.map((s) => s.id)][rand(SHOP.sets.length + 1)]!]);
    else ops.push(['ad', day]);
  }
  // (Everything owned at the end, so the sets are finished.)
  for (const i of ids) ops.push(['gems', 2000], ['buy', i, '']);
  ops.push(['earn', '', 0, 0]);
  const g = newGame();
  const counts = [...new Set([...SHOP.outfits, ...SHOP.hats, ...SHOP.trails, ...SHOP.brands, ...SHOP.decor].flatMap((i) => (i.earn?.count ? [i.earn.count] : [])))];
  const log: unknown[] = [];
  for (const [op, a, b, c] of ops) {
    let result: unknown = null;
    const [text, day] = [String(a), String(b)];
    if (op === 'buy') result = [wardrobe.priceOf(g, text, day), wardrobe.buy(g, text, day)];
    else if (op === 'level') result = [wardrobe.levelUpCost(g, text) ?? -1, wardrobe.levelUp(g, text)];
    else if (op === 'equip') result = wardrobe.equip(g, text);
    else if (op === 'unequip') wardrobe.unequip(g, text as 'hat');
    else if (op === 'toggle') result = wardrobe.toggleDecor(g, text);
    else if (op === 'save') wardrobe.saveLoadout(g, Number(a), String(b), String(c));
    else if (op === 'wear') result = [wardrobe.wearLoadout(g, Number(a)), [0, 1, 2, 3].map((i) => wardrobe.loadoutWorn(g, i))];
    else if (op === 'roll') {
      wardrobe.rollFeatured(g, text);
      result = [wardrobe.featuredToday(g, text).map((i) => i.id), wardrobe.featuredAffordable(g, text)];
    } else if (op === 'gems') g.gems += Number(a);
    else if (op === 'earn') {
      if (text) g.flags.push(text);
      for (const n of counts) g.counts[n] = (g.counts[n] ?? 0) + Number(b);
      g.counts.bestNetWorth = Math.max(g.counts.bestNetWorth ?? 0, Number(c));
      const got = wardrobe.collectEarned(g);
      result = [got.items.map((i) => i.id), got.sets.map((s) => s.id)];
    } else if (op === 'title') result = [wardrobe.chooseTitle(g, text), wardrobe.shownTitle(g) ?? ''];
    else result = [wardrobe.claimAdGems(g, text), wardrobe.adGemsLeft(g, text)];
    const look = wardrobe.heroLook(g);
    log.push(JSON.parse(JSON.stringify({
      result,
      gems: g.gems,
      wardrobe: g.wardrobe,
      look: [look.outfit.id, look.hat?.id ?? '', look.trail?.id ?? ''],
      brand: wardrobe.brandColours(g) ?? {},
      decor: wardrobe.townDecor(g, 'roadside', text).map((d) => d.id),
      collection: wardrobe.collection(g),
      sets: SHOP.sets.map((s) => wardrobe.setProgress(g, s)),
      auto: wardrobe.autoLoadout(g, 'roadside'),
    })));
  }
  add('shop_run', [ops, counts], log);
}

// Construction timers: what's left, the gems to finish, the ad's half (once), and which finishes first.
for (const seconds of [0, 1, 119.5, 120, 120.01, 700, 7200]) {
  add('finish_gems', [seconds], finishGems(seconds));
  for (const now of [0, 500_000]) {
    const build = { endsAt: now + seconds * 1000, halved: false };
    const at = now + 250;
    add('halve_build', [{ ...build }, at], [halveBuild(build, at), { ...build }, secondsLeft(build, at), halveBuild(build, at + 1000), { ...build }]);
  }
}
for (const ends of [[], [5], [9, 3, 7], [4, 4]]) {
  const g = newGame();
  ends.forEach((endsAt, i) => (g.building[`pad${i}`] = { endsAt, halved: false }));
  add('soonest_build', [ends], soonestBuild(g)?.id ?? '');
}

// Perks: what's worn (levels, sets, decorations up or put away) and the rank reached, every kind's capped total.
{
  const all = [...SHOP.outfits, ...SHOP.hats, ...SHOP.trails, ...SHOP.brands, ...SHOP.decor].map((i) => i.id);
  const kinds = ['walk', 'walkLoaded', 'handWork', 'carry', 'staffWalk', 'staffCarry', 'staffWork', 'setPay', 'tips', 'rushPay', 'rushTime', 'contracts', 'carOfDay', 'arrivals', 'patience', 'pickupValue', 'tenthDouble', 'vipPay', 'magnet', 'reach', 'buildTime', 'offline', 'martSpend'];
  const wardrobes: { equipped: Record<string, string>; owned: string[]; hidden: string[]; levels: Record<string, number>; best: number }[] = [
    { equipped: {}, owned: [], hidden: [], levels: {}, best: 0 },
    { equipped: { hat: 'cap' }, owned: ['cap'], hidden: [], levels: {}, best: 0 },
    { equipped: { hat: 'cap' }, owned: [], hidden: [], levels: {}, best: 0 },
    { equipped: { hat: 'cap' }, owned: ['cap'], hidden: [], levels: {}, best: 10000 },
    { equipped: { hat: 'cap' }, owned: ['cap'], hidden: [], levels: { cap: 3 }, best: 150000 },
  ];
  for (let i = 0; i < 24; i++) {
    const pick = (list: { id: string }[], k: number) => list[(i * k + 3) % list.length]!.id;
    const owned = all.filter((_, j) => (j * 7 + i) % 3 !== 0);
    const levels: Record<string, number> = {};
    for (const id of owned) if ((id.length + i) % 4 === 0) levels[id] = 1 + ((id.length + i) % 5);
    wardrobes.push({
      equipped: { outfit: pick(SHOP.outfits, 5), hat: pick(SHOP.hats, 7), trail: pick(SHOP.trails, 3), brand: pick(SHOP.brands, 2) },
      owned,
      hidden: SHOP.decor.filter((_, j) => (j + i) % 4 === 0).map((d) => d.id),
      levels,
      best: [0, 10000, 250000][i % 3]!,
    });
  }
  // Every Car Wash Crew item on, for its set's bonus.
  const crew = SHOP.sets[0]!;
  wardrobes.push({ equipped: { outfit: crew.items[0]!, hat: crew.items[1]!, trail: crew.items[2]! }, owned: all, hidden: [], levels: {}, best: 0 });
  for (const w of wardrobes) {
    const state = newGame();
    state.wardrobe.equipped = w.equipped;
    state.wardrobe.owned = w.owned;
    state.wardrobe.hidden = w.hidden;
    state.wardrobe.levels = w.levels;
    state.counts.bestNetWorth = w.best;
    const out: Record<string, number> = {};
    for (const k of kinds) out[k] = perkValue(state, k as Parameters<typeof perkValue>[1], 'roadside');
    add('perk_values', [w, kinds], out);
  }
  for (const worth of [0, 9999, 10000, 99999, 100000, 5e6]) add('rank_for', [worth], { id: rankFor(worth).id, walk: rankPerk({ ...newGame(), counts: { bestNetWorth: worth } }, 'walk'), slots: rankPerk({ ...newGame(), counts: { bestNetWorth: worth } }, 'contractSlots') });
  for (const worth of [0, 1, 5000, 9999, 10000, 55000, 99999, 100000, 5e6]) {
    const next = nextRank({ ...newGame(), counts: { bestNetWorth: worth } });
    add('next_rank', [worth], next && [next.rank.id, next.progress]);
  }
  for (const at of ['roadside', 'willowbrook'])
    for (const [pad, effects] of [['register', undefined], ['washer', {}], ['mart', undefined], ['bay2', undefined], ['truck', { travel: 'willowbrook' }], ['x', { travel: 'nowhere' }], ['last', { endOfContent: true }]] as const)
      add('pad_step', [at, pad, effects ?? {}], padStep(at, pad, effects as never) ?? '');
  // The journey: where every town stands, whichever the hero's in, owns, has bought the land for, and this build has.
  for (const here of ['roadside', 'willowbrook'])
    for (const owned of [[], ['roadside'], ['willowbrook', 'starlight']])
      for (const exists of [['roadside'], ['roadside', 'willowbrook', 'starlight']])
        for (const land of [[], ['willowbrook'], ['starlight', 'skyport']]) {
          const g = newGame();
          g.currentTown = here;
          for (const id of owned) g.towns[id] = {} as never;
          add('stop_status', [here, owned, exists, land], JOURNEY.map((s) => [stopStatus(s, g, (id) => exists.includes(id), land.includes(s.id)), previousStop(s)?.id ?? '']));
        }
  // What to suggest wearing for a perk: owned, bought, saved up for, or nothing.
  const worn = [...SHOP.outfits, ...SHOP.hats, ...SHOP.trails, ...SHOP.brands].map((i) => i.id);
  for (const here of ['roadside', 'willowbrook', 'skyport'])
    for (const kind of ['carry', 'patience', 'walk', 'tips'] as const)
      for (let i = 0; i < 12; i++) {
        const g = newGame();
        g.currentTown = here;
        g.wardrobe.owned = i < 4 ? [] : worn.filter((_, j) => (j * 5 + i) % 4 === 0);
        const pick = (list: { id: string }[], k: number) => list.map((x) => x.id).filter((id) => g.wardrobe.owned.includes(id))[k % 2];
        const on = i % 2 ? { outfit: pick(SHOP.outfits, i), hat: pick(SHOP.hats, i + 1), trail: pick(SHOP.trails, i) } : {};
        g.wardrobe.equipped = Object.fromEntries(Object.entries(on).filter(([, id]) => id)) as never;
        g.gems = [0, 60, 150, 5000][i % 4]!;
        const sale = worn[(i * 7) % worn.length]!;
        g.wardrobe.featured = { date: '2026-12-09', ids: [], sale };
        const found = itemFor(g, kind, '2026-12-09');
        add('item_for', [here, kind, g.wardrobe.owned, g.wardrobe.equipped, g.gems, sale], found && [found.item.id, found.offer]);
      }
  const roadside = town();
  for (let i = 0; i < 8; i++) {
    const unlocked = roadside.pads.slice(0, 2 + i * 3).map((p) => p.id);
    const t = { unlocked, building: i % 2 ? { [roadside.pads[3 + i * 2]!.id]: { endsAt: 1, halved: false } } : {}, padPaid: { [roadside.pads[4 + i * 2]!.id]: 12.5 * i }, levels: { 'bay1.speed': i, 'player.carry': i % 3, 'pump1.speed': 2 * i }, piles: { register: 40 * i, fuel: 3.25 } };
    add('town_value', [t], townValue(roadside, t as never));
  }
}

// Contracts: a board played through on fixed random numbers (deals, tasks counted, time running out, claims).
{
  let r = 0;
  const randoms = Array.from({ length: 200 }, (_, i) => ((i * 7919) % 1000) / 1000);
  const rand = () => randoms[r++ % randoms.length]!;
  const state = newGame();
  state.unlocked = ['bay1', 'register', 'washer', 'bay2', 'pump1', 'attendant', 'soap', 'mart', 'clerk', 'dryer', 'board'];
  const t0 = 1765000000000;
  const steps: unknown[] = [];
  const ops: [string, number, string?][] = [
    ['refresh', 0], ['task', 1000, 'wash'], ['task', 2000, 'wash:sedan'], ['task', 2000, 'fuel'], ['refresh', 60000],
    ...Array.from({ length: 150 }, (_, i): [string, number, string] => ['task', 3000 + i * 200, ['wash', 'wash:sedan', 'fuel', 'snack', 'combo', 'wash:pickup', 'wash:suv'][i % 7]!]),
    ['claim', 40000, '0'], ['claim', 40000, '1'], ['claim', 40000, '2'], ['refresh', 41000], ['refresh', 40000 + 10 * 60000],
    ['refresh', 4 * 3600000], ['task', 4 * 3600000 + 1, 'wash'], ['refresh', 9 * 3600000],
  ];
  for (const [op, dt, arg] of ops) {
    const now = t0 + dt;
    let result: unknown = null;
    if (op === 'refresh') result = refreshBoard(state, now, rand);
    else if (op === 'task') result = countTask(state, arg!, now);
    else result = claimContract(state, Number(arg), now);
    steps.push({ op, result, slots: JSON.parse(JSON.stringify(state.contracts.slots)), cash: state.cash, gems: state.gems, counts: { ...state.counts } });
  }
  add('contracts_run', [state.unlocked, randoms, ops, t0], steps);
  for (const car of [
    { def: { id: 'sedan' }, served: ['wash'], stages: [] },
    { def: { id: 'pickup' }, served: ['fuel', 'snack', 'wash'], stages: [{ id: 'prerinse' }, { id: 'wax' }] },
    { def: { id: 'vip' }, served: ['fuel'], stages: [{ id: 'detail' }] },
    { def: { id: 'suv' }, served: [], stages: [] },
  ]) add('tasks_for', [car.def.id, car.served, car.stages], tasksFor(car));
}

// Town goals: how far along each is, and which are reached, for a few states.
for (let i = 0; i < 6; i++) {
  const state = newGame();
  state.unlocked = town().pads.slice(0, 1 + i * 4).map((p) => p.id);
  state.building = i === 3 ? { tunnel: { endsAt: 1, halved: false } } : {};
  state.counts = { carWashes: i * 2, jobs: i % 2, contract: i, combo: i * 9 };
  state.stars = 3.5 + i * 0.2;
  state.goals = { done: i > 2 ? ['crew'] : [], claimed: [] };
  const progress = town().goals.goals.map((g) => goalProgress(state, g));
  const fresh = checkGoals(state);
  add('town_goals', [{ unlocked: state.unlocked, building: state.building, counts: state.counts, stars: state.stars, done: i > 2 ? ['crew'] : [] }], { progress, fresh, stars: state.franchiseStars });
}

// Saves: reading (with each broken field repaired) and writing back. Only version-17 saves and text that isn't a save:
// the web game brings older saves up to date, the Android game (which started at 17) has none to read.
const played = {
  ...newGame(),
  cash: 1234.5678,
  gems: 7,
  unlocked: ['bay1', 'register', 'washer'],
  levels: { 'bay1.speed': 2, 'washer.speed': 1 },
  padPaid: { bay2: 40.25 },
  building: { washer: { endsAt: 1765000000123, halved: true } },
  piles: { register: 88.5 },
  stars: 4.236,
  autoRate: 51.019,
  supplies: { 'shelf.soap': 0, 'bay1.soap': 3 },
  flags: ['washed', 'collected'],
  playSeconds: 754.9,
  boostSeconds: 12.2,
  counts: { jobs: 31, combo: 4 },
  franchiseStars: 2,
  savedAt: 1765000000000,
  towns: { willowbrook: { ...newGame(), unlocked: ['coop'], stars: 3.5, plots: { a: 1765000000999 }, goals: { done: ['g1'], claimed: [] } } },
  daily: { date: '2026-12-09', missions: ['wash', 'collect'], goals: [10, 500], progress: [3, 120], claimed: [false, true], loginDay: 2, loginDate: '2026-12-09', carOfDayDate: '2026-12-08' },
  contracts: { slots: [{ kind: 'wash', goal: 20, progress: 4, endsAt: 1765000600000, cash: 300, gems: 1 }], doubledDate: '2026-12-09' },
};
const broken = `{"version":17,"savedAt":-5,"cash":"lots","gems":12.7,"currentTown":"willowbrook",
"towns":{"willowbrook":{"unlocked":["ignored"]},"starlight":7,"roadside":{"unlocked":["bay1","bay1",3,"register"],
"levels":{"bay1.speed":2,"x":1.5,"y":-1,"z":"3"},"stars":9,"autoRate":-1,"padPaid":{"washer":20,"bay2":0,"q":"5"},
"piles":[1,2],"building":{"washer":{"endsAt":1700000000000,"halved":1},"bad":{"endsAt":"x"},"worse":3},
"supplies":{"shelf.soap":0,"bay1.soap":2.5,"x":-1},"plots":{"a":12.6,"b":-3,"c":1e400},
"goals":{"done":["g1",5,"g1"],"claimed":"no"},
"deliveries":{"orders":[{"id":3,"good":"milk","qty":2.7,"pay":40,"buyer":"cafe","endsAt":5,"van":"van1","loaded":9,"special":"fair","gems":1.5},
{"id":2.5,"good":"milk","buyer":"cafe"},{"id":7,"good":"eggs","buyer":"x","special":5,"gems":"2","van":4,"qty":0},5],
"trips":{"van1":{"order":3,"leftAt":1,"backAt":2},"van2":{"order":"3","leftAt":1,"backAt":2},"van3":{"order":4,"leftAt":1}},
"nextId":2,"refillAt":-1,"buyerDay":"2026-12-09","fairDay":3}}},
"unlocked":"bay1","levels":null,"staff":["cow","cow",false],"stars":0.5,"autoRate":"x","padPaid":{"bay2":1e400},
"flags":["washed",null,"collected","washed"],"playSeconds":1e400,
"daily":{"date":"2026-12-09","missions":["a","b"],"goals":[1,2],"progress":[0,1],"claimed":[true],"loginDay":9.7,"loginDate":"2026-1-1","carOfDayDate":"2026-12-08"},
"boostSeconds":30.2,"contracts":{"slots":[{"kind":"wash","goal":5,"progress":-1,"endsAt":100,"cash":50,"gems":2.9},7,{"goal":1}],"doubledDate":"x"},
"counts":{"jobs":4,"combo":2.5,"bad":-1},"franchiseStars":3.9,
"wardrobe":{"owned":["hat1","hat1",2],"equipped":{"head":"hat1","body":"","feet":3},"hidden":"x","title":5,
"featured":{"date":"2026-12-09","ids":["a"],"sale":"a"},"ad":{"count":2.6},"seen":"2026-12-09",
"levels":{"hat1":2,"hat2":1,"hat3":3,"hat4":"3","hat5":2.5},
"loadouts":[{"name":"A very long loadout name that goes past the limit","items":{"head":"hat1","x":""},"town":"roadside","auto":true},5,{"name":3},{"auto":"yes"},{},{}]}}`;
const daily = `{"version":17,"daily":{"date":"2026-12-09","missions":["a",4,"b"],"goals":[1,-2],"progress":[0,"x"],"claimed":[true,1],"loginDay":3},"wardrobe":7,"contracts":[]}`;
const newer = JSON.stringify({ ...JSON.parse(serialize(played)), version: 18, futureField: { x: 1 } });
// Closed on the farm: which town the missions are for, and the car wash's set of the day (with some that can't be read).
const set = '"date":"2026-12-09","missions":["wash"],"goals":[15],"progress":[4],"claimed":[false]';
const away = `{"version":17,"daily":{${set},"town":"farm","stash":{"carWash":{${set}},"park":{${set.replace('[4]', '[]')}},"airport":7,"moon":{${set}}}}}`;
for (const text of ['', 'not json', '[1,2]', 'null', '"text"', '{"version":17}', serialize(newGame()), serialize(played), broken, daily, away, newer]) {
  const { state, status } = parseSave(text);
  add('save_parse', [text], { status, save: JSON.parse(serialize(state)) });
}

// Offline earnings.
const T0 = 1765000000000;
// Full-screen ads: when one may play (no ad yet is null).
for (const played of [0, 299, 300, 5000])
  for (const session of [0, 59, 60, 400])
    for (const since of [null, 0, 179, 180, 1000])
      add('interstitial_allowed', [T0, since === null ? null : T0 - since * 1000, T0 - session * 1000, played], interstitialAllowed(T0, since === null ? Number.NEGATIVE_INFINITY : T0 - since * 1000, T0 - session * 1000, played));
for (const rate of [0, -3, 45.5, 600, 9000]) {
  for (const away of [-60, 0, 30, 59.9, 60, 600, 1200, 5000, 1e6]) {
    for (const [manager, cap] of [[false, 0], [true, 0], [true, 2], [false, 9]] as const) add('offline_earnings', [rate, T0, T0 + away * 1000, manager, cap], offlineEarnings(rate, T0, T0 + away * 1000, TUNING.offline, manager, cap));
  }
}
add('offline_earnings', [300, 0, T0, false, 0], offlineEarnings(300, 0, T0, TUNING.offline, false, 0));
// The income tracker: payments at game-clock seconds, read at others ([at, amount] or [at] to read).
const incomeRuns: [number, number[][]][] = [
  [0, [[0], [5, 30], [12, 45.25], [12], [300], [599, 10], [600], [601], [1300], [1300, 7], [1400]]],
  [120.5, [[0], [1], [2, 50], [60], [599.5], [610, 3.3], [1210], [1211]]],
];
for (const [fallback, steps] of incomeRuns) {
  const tracker = new IncomeTracker(TUNING.offline.incomeWindowSeconds, fallback);
  const reads: number[] = [];
  for (const step of steps) {
    if (step.length === 2) tracker.add(step[0]!, step[1]!);
    else reads.push(tracker.perMinute(step[0]!));
  }
  add('income_tracker', [fallback, steps], reads);
}
const towny = (unlocked: string[], autoRate: number, levels: Record<string, number> = {}) => ({ ...newGame(), unlocked, autoRate, levels });
const empires = [
  { ...newGame(), autoRate: 120.5 },
  { ...newGame(), autoRate: 9999, unlocked: ['bay1', 'manager'], levels: { 'manager.offlineHours': 1 } },
  { ...newGame(), autoRate: 300, towns: { willowbrook: towny(['coop'], 2000), starlight: towny(['manager'], 2e7, { 'manager.offlineHours': 3 }) } },
  { ...newGame(), currentTown: 'willowbrook', autoRate: 0, towns: { roadside: towny(['manager'], 50000) } },
];
const plainTowns = (st: (typeof empires)[number]) => ({ currentTown: st.currentTown, town: { unlocked: st.unlocked, levels: st.levels, autoRate: st.autoRate }, towns: Object.fromEntries(Object.entries(st.towns).map(([id, t]) => [id, { unlocked: t.unlocked, levels: t.levels, autoRate: t.autoRate }])) });
for (const st of empires) {
  for (const away of [0, 61, 1500, 3000, 99999]) add('empire_earnings', [plainTowns(st), T0, T0 + away * 1000], empireOfflineEarnings(st, T0, T0 + away * 1000));
  add('background_income', [plainTowns(st)], backgroundIncome(st));
}

// Upgrade prices by key, in each town (the hero's own follow the town).
for (const key of ['bay1.speed', 'bay2.queue', 'soap.storage', 'player.carry', 'player.scrub', 'manager.offlineHours', 'runner.staffCarry', 'tunnel.quality', 'carousel.seats']) {
  const [target, kind] = key.split('.') as [string, string];
  for (const townId of ['roadside', 'willowbrook', 'starlight']) {
    for (const level of [0, 1, 5, 9]) add('upgrade_cost_of', [key, level, townId], upgradeCost(UPGRADES.kinds[kind]!, upgradeScale(target, townId), level, UPGRADES.growth));
  }
}

// People out for a stroll, a few minutes of them: where each one is every two seconds, with a car parked across a
// pavement for a while.
{
  const { layout } = ROADSIDE;
  const visits = (layout.benchVisits ?? []).map((v) => {
    const piece = layout.town.find((p) => p.model === 'prop_bench' && Math.hypot(p.x - v.bench.x, p.z - v.bench.z) < 0.1);
    return { from: v.from, via: v.via, seats: benchSeats(v.bench, piece?.rot ?? 0) };
  });
  const parked = { minX: -31, maxX: -28, minZ: -20.4, maxZ: -18.6 };
  for (const start of [12345, 777, 2024]) {
    let seed = start;
    const randoms = Array.from({ length: 1000 }, () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
    let drawn = 0;
    const rand = (): number => randoms[drawn++ % randoms.length]!;
    let step = 0;
    const walkers: { root: { visible: boolean; position: { x: number; z: number; set(x: number, y: number, z: number): void }; rotation: { y: number } }; holding: boolean; seated: boolean; update(): void }[] = [];
    const people = new Pedestrians(
      layout.walkways,
      () => {
        const w = { root: { visible: false, position: { x: 0, z: 0, set(x: number, _y: number, z: number) { this.x = x; this.z = z; } }, rotation: { y: 0 } }, holding: false, seated: false, update: () => {} };
        walkers.push(w);
        return w as never;
      },
      rand,
      () => (step >= 400 && step < 1200 ? [parked] : []),
      visits,
    );
    const seen: unknown[] = [];
    for (; step < 4000; step++) {
      people.update(0.05);
      if (step % 40 === 0) {
        // (In no set order: the two keep their people differently.)
        const out = walkers.filter((w) => w.root.visible).map((w) => [w.root.position.x, w.root.position.z, w.holding, w.seated]);
        seen.push(out.sort((a, b) => Number(a[0]) - Number(b[0]) || Number(a[1]) - Number(b[1])));
      }
    }
    add('strollers', [randoms, parked], seen);
  }
}

// Walking round a vehicle in the way.
{
  const cars = [
    { minX: 1, maxX: 3, minZ: -10, maxZ: -5.8 },
    { minX: 13.5, maxX: 17.7, minZ: 6.8, maxZ: 8.8 },
  ];
  const ways: [Point, Point][] = [
    [{ x: 0.6, z: -8 }, { x: 6, z: -8 }],
    [{ x: 2, z: -11 }, { x: 2, z: 0 }],
    [{ x: 0, z: -4 }, { x: 5, z: -12 }],
    [{ x: 12, z: 7.8 }, { x: 25, z: 8.4 }],
    [{ x: 15, z: 5 }, { x: 15.2, z: 12 }],
    [{ x: 20, z: 20 }, { x: 25, z: 21 }],
    [{ x: 0.7, z: -7 }, { x: 0.8, z: -9 }],
  ];
  for (const [at, to] of ways) {
    const hit = carIn(at, to, cars);
    add('car_in', [[at.x, at.z], [to.x, to.z], cars], hit ? cars.indexOf(hit) : -1);
    for (const car of cars) add('around_car', [[at.x, at.z], [to.x, to.z], car], aroundCar(at, to, car).map((p) => [p.x, p.z]));
  }
}

// The farm's stores and growing things, all at once: two people carrying goods about to a timetable (who's where, for
// how many steps), with the clock running faster than they walk so crops ripen, hens lay and orders run out.
class Back {
  stack: GoodId[] = [];
  timer = 0;
  position: Point = { x: 0, z: 0 };
  constructor(
    private readonly most: number,
    private readonly speed: number,
  ) {}
  handSpeed = (): number => this.speed;
  capacity = (): number => this.most;
  get full(): boolean {
    return this.stack.length >= this.most;
  }
  count(good: GoodId): number {
    return this.stack.filter((g) => g === good).length;
  }
  push(good: GoodId): void {
    this.stack.push(good);
  }
  remove(good: GoodId): boolean {
    const i = this.stack.lastIndexOf(good);
    if (i < 0) return false;
    this.stack.splice(i, 1);
    return true;
  }
}
const seeded = (start: number, n = 1000): number[] => {
  let seed = start;
  return Array.from({ length: n }, () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
};
{
  const { layout } = WILLOWBROOK;
  const mid = (r: { minX: number; maxX: number; minZ: number; maxZ: number }): number[] => [(r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2];
  const spots: Record<string, number[]> = {
    stand: mid(layout.counters.stand!.zone),
    market: mid(layout.counters.market!.zone),
    barn: mid(layout.machines.barnDoor),
    eggs: mid(layout.pens.henhouse!.zone),
    milk: mid(layout.pens.cowbarn!.zone),
    feed: mid(layout.feeders.feedstore!.zone),
    bread: mid(layout.bakery.zone),
    van: mid(layout.vans.van!.bay),
    tanker: mid(layout.vans.tanker!.bay),
    nowhere: [0, 0],
  };
  for (const [field, { plots }] of Object.entries(layout.fields)) plots.forEach((p, i) => (spots[`${field}.${i}`] = [p.x + 0.4, p.z - 0.3]));
  const first = ['field1.0', 'field1.1', 'field1.2', 'field1.3', 'stand', 'eggs', 'stand', 'milk', 'tanker', 'field2.0', 'field2.1', 'field2.2', 'feed', 'field2.3', 'field2.4', 'barn', 'orchard.0', 'orchard.1', 'barn', 'bread', 'van', 'market', 'nowhere'];
  const second = ['field2.5', 'field2.4', 'field2.3', 'barn', 'orchard.5', 'orchard.4', 'orchard.3', 'barn', 'milk', 'milk', 'tanker', 'stand', 'eggs', 'eggs', 'van', 'field2.0', 'field2.1', 'barn', 'bread', 'bread', 'van', 'market', 'field1.5', 'field1.4', 'stand'];
  const tour = (names: string[], seconds: number): [number, number, number][] => names.map((n) => [spots[n]![0]!, spots[n]![1]!, Math.round(seconds * 20)]);
  // Saturday the 13th of December 2025 at noon (the county fair is on), a Tuesday, and just before midnight.
  const starts = [Date.UTC(2025, 11, 13, 12), Date.UTC(2025, 11, 9, 9, 30), Date.UTC(2025, 11, 12, 23, 58)];
  for (const [n, start] of starts.entries()) {
    const auto = n !== 1;
    const script = {
      start,
      auto,
      randoms: seeded(4321 + n),
      tours: [tour(first, n === 2 ? 3 : 5), tour(second, 4)],
      most: [n === 0 ? 3 : 6, 4],
      speeds: [1, 1.2],
      // Clock seconds that pass in one second of walking about; and a night away after so many steps.
      rate: n === 2 ? 1 : 4,
      steps: 4800,
      away: [2400, 7 * 3600_000 * (n + 1)],
      // Orders the hero gives the vans on the board (when nobody drives): every so many steps, the first that fits.
      pick: 100,
      basket: 90,
    };
    const state = newGame();
    const backs = script.most.map((m, i) => new Back(m, script.speeds[i]!));
    const carriers = backs as unknown as CrateCarrier[];
    let drawn = 0;
    const rand = (): number => script.randoms[drawn++ % script.randoms.length]!;
    const log: string[] = [];
    const who = (c: CrateCarrier): number => carriers.indexOf(c);
    const crops = new Crops(state, layout, (field) => (field === 'orchard' ? 1.5 : 1.25), (c, plot) => log.push(`pick ${who(c)} ${plot.id}`));
    crops.addField('field1', 'veg');
    crops.addField('field2', 'corn');
    crops.addField('orchard', 'apple');
    let now = start;
    const livestock = new Livestock(state, layout, (pen) => (pen === 'henhouse' ? 6 : 2), (c, pen) => log.push(`pack ${who(c)} ${pen.id}`), (c) => log.push(`feed ${who(c)}`));
    livestock.addPen('henhouse', now);
    livestock.addPen('cowbarn', now);
    livestock.addFeeder('feedstore');
    const stock = new StandStock(state, () => 2, (c, id) => log.push(`drop ${who(c)} ${id}`));
    const barn = new BarnStore(state, layout.machines.barnDoor, () => 40);
    const bakery = new Bakery(state, layout.bakery, barn, () => 1.25, (c, good) => log.push(`bake ${who(c)} ${good}`));
    bakery.start(now);
    barn.keep = (good) => (good === 'corn' || good === 'apple' ? TUNING.bakery.reserve : 0);
    const vans = ['van', 'tanker'];
    const deliveries = new Deliveries(state, () => vans, () => ['veg', 'corn', 'eggs', 'milk', 'apple', 'bread', 'pie'], () => script.auto, (order, van) => log.push(`paid ${order.pay} ${van}`), rand);
    deliveries.onHand = (good) => barn.count(good) + bakery.made(good) + (good === 'eggs' ? livestock.packs('henhouse') : 0) + (good === 'milk' ? livestock.packs('cowbarn') : 0) + crops.plots.filter((p) => p.crop === good && crops.ripe(p, now)).length;
    deliveries.onDropped = (order) => log.push(`dropped ${order.good} ${order.loaded} ${barn.store(order.good as GoodId, order.loaded)}`);
    deliveries.tripScale = (van) => (van === 'van' ? 0.9 : 1);
    const stands = ['stand', 'market'].map((id) => ({ id, zone: layout.counters[id]!.zone }));
    const at = backs.map(() => ({ i: 0, left: 0 }));
    const seen: unknown[] = [];
    for (let step = 0; step < script.steps; step++) {
      const dt = 0.05;
      now += dt * 1000 * script.rate + (step === script.away[0] ? script.away[1]! : 0);
      backs.forEach((back, b) => {
        const tourOf = script.tours[b]!;
        const spot = tourOf[at[b]!.i % tourOf.length]!;
        back.position = { x: spot[0], z: spot[1] };
        if (++at[b]!.left >= spot[2]) at[b] = { i: at[b]!.i + 1, left: 0 };
      });
      crops.update(dt, now, carriers);
      livestock.update(dt, now, carriers);
      bakery.update(dt, now, carriers);
      deliveries.update(now);
      for (const van of vans) deliveries.load(van, layout.vans[van]!.bay, carriers, (c) => log.push(`load ${who(c)} ${van}`));
      barn.update(dt, carriers, new Set(), { id: step % 2 === 0 ? 'stand' : 'market', stock }, vans.map((v) => ({ wants: () => deliveries.wants(v), fill: () => deliveries.fill(v) })));
      stock.update(stands, carriers);
      if (!script.auto && step % script.pick === 0) {
        for (const van of vans) for (const order of deliveries.orders) if (deliveries.assign(order.id, van)) log.push(`sent ${order.id} ${van}`);
      }
      if (step % script.basket === 0) log.push(`basket ${stock.takeBasket(step % (2 * script.basket) === 0 ? 'stand' : 'market').join(',')}`);
      for (const back of backs) back.timer = Math.max(0, back.timer - dt);
      if (step % 120 === 0) {
        const s = { stacks: backs.map((b) => [...b.stack]), supplies: { ...state.supplies }, plots: { ...state.plots }, deliveries: state.deliveries, trips: vans.map((v) => deliveries.tripProgress(v, now) ?? -1), grown: crops.plots.map((p) => crops.growth(p, now)), log: log.splice(0) };
        seen.push(JSON.parse(JSON.stringify(s)));
      }
    }
    add('farm_stores', [script], seen);
  }
}

// Villagers at the stand and the market: who comes, lines up, is served or gives up, with the counters worked now and
// then, a vehicle crossing the way in, and the stand running out for a while.
{
  const { layout } = WILLOWBROOK;
  for (const [n, start] of [99, 31337].entries()) {
    const script = {
      randoms: seeded(start),
      steps: 9600,
      // (Not a step the gaps in a line are whole numbers of, or rounding decides which frame someone gets there.)
      dt: 0.047,
      rush: n === 1 ? 2 : 1,
      patience: n === 0 ? 0.25 : -0.6,
      // [from step, to step, how hard each counter is worked, by the hero]
      work: [[0, 1200, 0, 0, 0], [1200, 4000, 1, 0.8, 1], [4000, 6500, 0.4, 0, 0], [6500, 9600, 1.1, 1, 0]],
      dry: [5000, 5600],
      car: { minX: 2.7, maxX: 4.7, minZ: -15, maxZ: -12.5 },
      carAt: [2000, 3500],
    };
    const state = newGame();
    let drawn = 0;
    let step = 0;
    const rand = (): number => script.randoms[drawn++ % script.randoms.length]!;
    const log: unknown[] = [];
    const walkups = new WalkUps(layout, state, TUNING.villagers as never, () => 0.2, () => script.patience, null, ({ visitor, counter }) => log.push([step, 'served', counter.id, visitor.patience, visitor.basePay, visitor.manual]), (visitor) => log.push([step, 'left', visitor.at.x]), rand);
    walkups.addCounter('stand', 'stand', null);
    walkups.open = true;
    walkups.parkFirst();
    walkups.stocked = (c) => c.id !== 'stand' || step < script.dry[0]! || step >= script.dry[1]!;
    walkups.vehicles = () => (step >= script.carAt[0]! && step < script.carAt[1]! ? [script.car] : []);
    if (script.rush > 1) walkups.rush = { dirt: 'dusty', payMultiplier: script.rush };
    const states = ['arriving', 'queued', 'waiting', 'leaving', 'angry'];
    const seen: unknown[] = [];
    for (; step < script.steps; step++) {
      if (step === 3000) walkups.addCounter('market', 'stall', null);
      const w = script.work.find(([from, to]) => step >= from! && step < to!)!;
      const busy = walkups.update(script.dt, (c) => ({ rate: w[c.id === 'stand' ? 2 : 3]!, byPlayer: w[4] === 1 }));
      if (step % 100 === 0) seen.push([busy, walkups.counters.map((c) => [c.line.length, c.coming]), walkups.visitors.map((v) => [v.at.x, v.at.z, states.indexOf(v.state), v.patience, v.progress]), log.splice(0)]);
    }
    add('walkups', [script], seen);
  }
}

// The farm's vehicles sharing its tracks: the van and the tanker out and home, the pickup to the barn and back, the
// feed truck's visit, with people walking in front of them.
{
  const { layout } = WILLOWBROOK;
  const leg = (path: Point[]): LegPlan[] => [{ path }];
  const drives: Record<string, { size: [number, number]; legs: LegPlan[]; speed: number; claim: boolean; at: number[] }> = {
    van: { size: [4.16, 1.85], legs: [{ path: layout.vans.van!.route, through: true }], speed: 0, claim: false, at: [0, 900] },
    vanBack: { size: [4.16, 1.85], legs: leg(layout.vans.van!.back), speed: 7, claim: false, at: [300, 1500] },
    tanker: { size: [5.73, 1.95], legs: [{ path: layout.vans.tanker!.route, through: true }], speed: 0, claim: false, at: [20, 1100] },
    tankerBack: { size: [5.73, 1.95], legs: leg(layout.vans.tanker!.back), speed: 7, claim: false, at: [250, 1450] },
    pickup: { size: [3.85, 1.8], legs: leg(layout.machines.pickupOut), speed: 0, claim: true, at: [10, 1000] },
    pickupBack: { size: [3.85, 1.8], legs: layout.machines.pickupBack, speed: 0, claim: true, at: [420, 1700] },
    feedtruck: { size: [5.03, 2.0], legs: layout.machines.feedTruckVisit, speed: 7, claim: false, at: [60, 1200] },
  };
  for (const [name, d] of Object.entries(drives)) add('drive_seconds', [name, d.legs, d.speed], new FarmTraffic(() => [], layout.narrows).seconds(d.legs, d.speed));
  // People to and fro across the tracks: [from, to, steps each way].
  const walkers: [number[], number[], number][] = [[[0, -8.4], [4.6, -8.2], 60], [[2.4, -14], [2.2, 4], 260], [[7, 5.4], [7.2, 9], 75], [[34, 0], [28, 7.8], 130]];
  for (const people of [[], walkers]) {
    let step = 0;
    const where = (): Point[] =>
      people.map(([a, b, n]) => {
        const k = Math.abs(((step / n) % 2) - 1);
        return { x: a[0]! + (b[0]! - a[0]!) * k, z: a[1]! + (b[1]! - a[1]!) * k };
      });
    const traffic = new FarmTraffic(where, layout.narrows);
    const drivers = Object.fromEntries(Object.entries(drives).map(([name, d]) => [name, traffic.add(name, ...d.size)]));
    const seen: unknown[] = [];
    for (; step < 3600; step++) {
      traffic.tick();
      for (const [name, d] of Object.entries(drives)) {
        const driver = drivers[name]!;
        if (d.at.includes(step)) traffic.plan(driver, d.legs, d.speed, d.claim);
        if (driver.visible && traffic.drive(driver, 0.05)) traffic.hide(driver);
      }
      if (step % 30 === 0) seen.push([traffic.drivers.map((d) => (d.visible ? [d.position.x, d.position.z, Math.sin(d.facing), Math.cos(d.facing), d.speed, d.signal] : [])), traffic.clear(drivers.pickup!, layout.machines.pickupBack)]);
    }
    add('farm_traffic', [drives, layout.narrows, people], seen);
  }
}

// Where people can walk, cell by cell, and the way out from awkward places (behind a counter, where the ground may lie
// right on the edge of what's blocked): both towns, for helpers and for the hero.
{
  const stand = { x: -2.27, z: -14.35 };
  const grounds = [
    {
      layout: WILLOWBROOK.layout,
      // The farm as the hero finds it: the stand's counter, shelf and sign, the well.
      props: [[-3.6, -0.4, -13.9, -13.3], [-3.5, -0.5, -15.3, -14.8], [-4.55, -3.85, -13.5, -13.1], [-2.75, -0.85, -6.35, -4.45]],
      trips: [[stand, { x: -2.8, z: -12.2 }], [stand, { x: -9.6, z: -12.4 }], [{ x: -1.8, z: -5.4 }, stand], [{ x: 9.5, z: -11 }, { x: 4.4, z: -3.6 }]],
    },
    { layout: ROADSIDE.layout, props: [], trips: [[{ x: 0, z: 0 }, { x: 8, z: 12 }], [{ x: -7, z: 3 }, { x: 11, z: -9 }]] },
  ] as { layout: typeof WILLOWBROOK.layout; props: number[][]; trips: [Point, Point][] }[];
  for (const { layout, props, trips } of grounds) {
    const solids = [...props.map(([minX, maxX, minZ, maxZ]) => ({ minX: minX!, maxX: maxX!, minZ: minZ!, maxZ: maxZ! })), ...fixedSolids(layout)];
    for (const bounds of [layout.walk, { minX: -16.3, maxX: 6, minZ: -16.5, maxZ: -2 }]) {
      for (const radius of [0.3, 0.35, 0.45]) {
        const nav = new NavGrid(bounds, solids, radius);
        const rows: string[] = [];
        for (let z = bounds.minZ + 0.25; z < bounds.maxZ; z += 0.5) {
          let row = '';
          for (let x = bounds.minX + 0.25; x < bounds.maxX; x += 0.5) row += nav.isFree({ x, z }) ? '.' : '#';
          rows.push(row);
        }
        add('walkable_cells', [bounds, solids, radius], rows);
        // (Two ways round may be as short as each other: the length is what must agree.)
        for (const [from, to] of trips) {
          let length = 0;
          let at = from;
          for (const p of nav.findPath(from, to)) {
            length += Math.hypot(p.x - at.x, p.z - at.z);
            at = p;
          }
          add('way_length', [bounds, solids, radius, from, to], length);
        }
      }
    }
  }
}

// The park: its visitors keep to the paving (the way there's length agrees, as above; and how much of it is on the grass).
{
  const layout = STARLIGHT.layout as ParkLayout;
  const solids = fixedSolids(layout);
  for (const [id, boxes] of Object.entries(PARK_SOLIDS)) {
    const at = layout.rides[id]?.at ?? layout.buildAt[id] ?? layout.pads[id];
    if (at) for (const [hw, hd, dx = 0, dz = 0] of boxes) solids.push({ minX: at.x + dx - hw, maxX: at.x + dx + hw, minZ: at.z + dz - hd, maxZ: at.z + dz + hd });
  }
  const paved = [...layout.paths, layout.plaza];
  const nav = new NavGrid(layout.walk, solids, 0.35, { paved, offPath: 2.5 });
  const stops: Point[] = [...Object.values(layout.rides).flatMap((r) => [r.enter, r.exit.at(-1)!]), ...Object.values(layout.counters).flatMap((c) => [c.enter.at(-1)!, c.exit.at(-1)!]), layout.leave, ...layout.benches.benches!.seats.slice(0, 1)];
  for (let i = 0; i < stops.length; i++) {
    for (const j of [(i * 7 + 3) % stops.length, (i * 5 + 11) % stops.length, (i + 1) % stops.length]) {
      if (i === j) continue;
      let length = 0;
      let at = stops[i]!;
      for (const p of nav.findPath(at, stops[j]!)) {
        length += Math.hypot(p.x - at.x, p.z - at.z);
        at = p;
      }
      add('way_length', [layout.walk, solids, 0.35, stops[i]!, stops[j]!, paved, 2.5], length);
    }
  }
  for (const t of [0, 100, 199.9, 200, 205, 210, 240, 269, 271, 279.5, 280, 481, 555]) add('evening_at', [t], eveningAt(t, TUNING.park.evening));
  for (const n of [0, 3, 4, 7, 8, 12]) add('shelf_bonus', [n], shelfBonus(n));
  for (const id of ['flume', 'coaster']) {
    const track = new Track(layout.rides[id]!.track!, id as TrackStyle);
    const at = new Vector3();
    const turn = new Quaternion();
    for (let k = 0; k < 25; k++) {
      const s = track.distanceAt((k / 24) * track.lapSeconds);
      track.frame(s + 1.6, at, turn);
      add('track_frame', [id, (k / 24) * track.lapSeconds, 1.6], [s, ...at.toArray(), ...new Vector3(1, 0, 0).applyQuaternion(turn).toArray(), ...new Vector3(0, 1, 0).applyQuaternion(turn).toArray()]);
    }
    add('track_nearest', [id, 2.8, 25.8], track.nearest({ x: 2.8, z: 25.8 }));
  }
}

// A day in the park, twice: visitors alone and in groups, a coach, a school trip and the Visitor of the Day; tickets,
// stalls and their supplies, litter, plush toys, benches; rides built as it goes, launched by the hero, an operator or by
// themselves, wearing out, serviced and mended; a storm, a rush, the mascot, and nobody behind the counters for a while.
{
  const layout = STARLIGHT.layout as ParkLayout;
  const mid = (r: { minX: number; maxX: number; minZ: number; maxZ: number }): number[] => [(r.minX + r.maxX) / 2, (r.minZ + r.maxZ) / 2];
  const door = mid(layout.shed!.door);
  const at = (id: string): number[] => mid(layout.counters[id]!.zone);
  for (const n of [0, 1]) {
    const script = {
      randoms: seeded(777 + n * 1234, 5000),
      steps: 13000,
      dt: 0.047,
      stars: n === 0 ? 3.2 : 4.6,
      // [step, what, pad, kind]
      builds: [
        [0, 'counter', 'booth', 'booth'], [0, 'ride', 'carousel', 'carousel'], [400, 'counter', 'cart', 'cart'], [900, 'benches', 'benches', ''],
        [1200, 'ride', 'bumper', 'bumper'], [1800, 'shed', 'shed', ''], [2400, 'counter', 'ringtoss', 'ringtoss'], [3000, 'ride', 'teacups', 'teacups'],
        [3600, 'counter', 'burger', 'burger'], [4200, 'ride', 'boats', 'boats'], [4900, 'ride', 'haunted', 'haunted'], [5600, 'ride', 'flume', 'flume'],
        [6400, 'counter', 'giftshop', 'giftshop'], [7000, 'ride', 'coaster', 'coaster'],
      ] as [number, string, string, string][],
      // [from step, to step, how hard each counter's worked, by the hero]
      work: [[0, 1500, 1, 0], [1500, 1501 + n * 900, 0, 0], [1501 + n * 900, 9000, 1.6, 1], [9000, 9400, 0, 0], [9400, 13000, 1.3, 0]],
      // The hero's at each lever in turn, this long out of so long; the operator's a stop ahead; out for full loads from here to there.
      hero: [300, 700],
      staff: [500, 900],
      waitFull: [5000, 6500],
      wearScale: 3 + n * 2,
      storm: [7600, 8600],
      rush: [2000, 2900, 2],
      calm: [-4.5, 11, 3000, 8000],
      // Arrivals: step, what, how many.
      extra: [[2600, 'group', 9], [5200, 'trip', 12], [6800, 'vip', 1], [10000, 'group', 7]] as [number, string, number][],
      bus: [layout.busStop!.stop.x, layout.busStop!.stop.z],
      bins: 8000,
      truck: 640,
      tours: [
        [[...door, 60], [...at('cart'), 80], [...door, 50], [...at('ringtoss'), 70], [...at('burger'), 90]],
        [[...door, 90], [...at('burger'), 60], [...at('giftshop'), 90], [0, 0, 100]],
      ],
      most: [3, 5],
      pick: [[1.2, 0.4], 300],
    };
    const state = newGame();
    state.stars = script.stars;
    let drawn = 0;
    let step = 0;
    const rand = (): number => script.randoms[drawn++ % script.randoms.length]!;
    let log: unknown[] = [];
    const steps = ['walking', 'line', 'boarding', 'seated', 'offRide', 'toRest', 'resting', 'idle', 'regroup', 'leaving'];
    const phases = ['loading', 'running', 'unloading'];
    const supplies = new ParkSupplies(state);
    const litter = new Litter(rand);
    const backs = script.most.map((m) => new Back(m, 1));
    const carriers = backs as unknown as Carrier<ParkSupply>[];
    const crowd = new ParkCrowd(layout, state, () => 0.15 + n * 0.3, () => 0.2 - litter.patiencePenalty, null, (from, to) => (from.x === to.x && from.z === to.z ? [to] : [{ x: (from.x + to.x) / 2 + 1, z: (from.z + to.z) / 2 }, to]), {
      onServed: (v, c) => {
        supplies.use(c);
        log.push([step, 'served', c.id, v.patience, v.basePay, v.manual]);
        if (c.kind === 'ringtoss') log.push([step, 'plush', winPlush(state, rand)?.id ?? '']);
      },
      onGaveUp: (v, where) => log.push([step, 'left', where, v.at.x]),
      onLaunch: (r, l) => log.push([step, 'launch', r.id, l.riders, l.full, l.perfect, l.by, l.serviced]),
      onPerfectDay: (v) => log.push([step, 'perfect', v.wished]),
      onBroken: (r) => log.push([step, 'broke', r.id]),
      onFixed: (r, byHero) => log.push([step, 'fixed', r.id, byHero]),
      onServiced: (r, byHero) => log.push([step, 'serviced', r.id, byHero]),
      onLitter: (p) => {
        const piece = litter.drop(p, step >= script.bins);
        if (piece) log.push([step, 'litter', piece.at.x, piece.at.z, piece.kind]);
      },
      onWishes: (v) => log.push([step, 'wishes', [...v.wishes]]),
    }, rand);
    crowd.open = true;
    const stalls = (): SupplyStall[] => crowd.counters.filter((c) => STALL_SUPPLY[c.kind]).map((c) => ({ id: c.id, kind: c.kind, zone: c.zone }));
    crowd.stocked = (c) => supplies.hasStock(c);
    crowd.canBreak = () => !crowd.rides.some((r) => r.broken);
    const work = (c: WalkUpCounter): { rate: number; byPlayer: boolean } => {
      const w = script.work.find(([from, to]) => step >= from! && step < to!)!;
      return { rate: w[2]!, byPlayer: w[3] === 1 && crowd.counters.indexOf(c) === Math.floor(step / 200) % crowd.counters.length };
    };
    crowd.served = (c) => work(c).rate > 0;
    const turn = ([on, of]: number[], ahead: number): number => (step % of! < on! ? (Math.floor(step / of!) + ahead) % crowd.rides.length : -1);
    const lever = (r: Ride): { hero: boolean; staff: boolean; mechanic: boolean; waitFull: boolean } => {
      const i = crowd.rides.indexOf(r);
      const hero = turn(script.hero, 0) === i;
      return { hero, staff: !hero && turn(script.staff, 1) === i, mechanic: r.broken && step % 1500 < 400, waitFull: step >= script.waitFull[0]! && step < script.waitFull[1]! };
    };
    const tour = backs.map(() => ({ i: 0, left: 0 }));
    const seen: unknown[] = [];
    for (; step < script.steps; step++) {
      for (const [when, what, id, kind] of script.builds) {
        if (when !== step) continue;
        if (what === 'counter') {
          crowd.addCounter(id, kind, null);
          const stall = stalls().find((s) => s.id === id);
          if (stall) supplies.fillStall(stall);
        } else if (what === 'ride') {
          const ride = crowd.addRide(id, kind)!;
          ride.wearScale = script.wearScale;
          // (A hair's turn, so no two seats are exactly as far from the steps and rounding doesn't pick one.)
          ride.seatAt = (i) => ride.around(ride.def.seatStart + (i * 2 * Math.PI) / ride.seats.length + ride.angle + 0.013, ride.def.seatRadius);
          if (step > 0) crowd.openRide(id);
        } else if (what === 'benches') crowd.addBenches(id);
        else supplies.openShed(stalls());
      }
      if (step === 0) crowd.parkFirst();
      if (step === 6000) for (const r of crowd.rides) r.setSeats(r.def.seats + 2);
      for (const [when, what, many] of script.extra) {
        if (when !== step) continue;
        const stop = { x: script.bus[0]!, z: script.bus[1]! };
        if (what === 'group') crowd.spawnGroup(stop, many);
        else if (what === 'trip') crowd.spawnTrip(stop, many);
        else crowd.spawnVip();
      }
      crowd.storm = step >= script.storm[0]! && step < script.storm[1]!;
      crowd.rush = step >= script.rush[0]! && step < script.rush[1]! ? { dirt: 'dusty', payMultiplier: script.rush[2]! } : null;
      crowd.calm = step >= script.calm[2]! && step < script.calm[3]! ? { x: script.calm[0]!, z: script.calm[1]! } : null;
      const busy = crowd.update(script.dt, work, lever);
      backs.forEach((back, b) => {
        const spots = script.tours[b]!;
        const spot = spots[tour[b]!.i % spots.length]!;
        back.position = { x: spot[0]!, z: spot[1]! };
        if (++tour[b]!.left >= spot[2]!) tour[b] = { i: tour[b]!.i + 1, left: 0 };
        back.timer = Math.max(0, back.timer - script.dt);
      });
      supplies.update(carriers, stalls(), layout.shed!.door);
      if (step % script.truck === 0 && supplies.wantsTruck) log.push([step, 'truck', supplies.deliver()]);
      if (step % (script.pick[1] as number) === 0) {
        const [x, z] = litter.nearest({ x: 0, z: 5 }) ? [litter.nearest({ x: 0, z: 5 })!.at.x, litter.nearest({ x: 0, z: 5 })!.at.z] : [0, 0];
        log.push([step, 'mess', litter.messAt({ x: 0, z: 5 }), litter.pickUp({ x, z }, 1.2).length]);
      }
      if (step % 100 === 0) {
        const v = (p: ParkVisitor): unknown[] => [p.at.x, p.at.z, p.y, steps.indexOf(p.step), p.patience, p.path.length, p.wishes.length, p.child];
        seen.push(JSON.parse(JSON.stringify([busy, drawn, crowd.counters.map((c) => [c.line.length, c.coming, c.outOfStock]), crowd.rides.map((r) => [phases.indexOf(r.phase), r.line.length, r.coming, r.seated, r.boarding, Math.sin(r.angle), r.wear, r.fixing, r.bonusRuns, crowd.openingLeft(r.id)]), crowd.visitors.map(v), backs.map((b) => [...b.stack]), log])));
        log = [];
      }
    }
    add('park_day', [script], seen);
  }
}

// The airport's small sums: the ramp pad's ring, and what a flight pays.
for (const seconds of [0, 0.03, 0.07, 0.5, 1.1, 1.21, 1.59, 1.6, 1.65, 33.3]) {
  const { radius, onTarget } = ringAt(seconds, TUNING.airport.ring);
  add('ring_at', [seconds], { radius, on_target: onTarget });
}
for (const [boarded, seats] of [[12, 12], [7, 12], [24, 24], [1, 36]] as const) {
  for (const late of [false, true]) {
    for (const [meals, needsMeals] of [[0, 0], [4, 4], [3, 4]] as const) {
      for (const [streak, marshalled] of [[0, true], [4, false], [25, true]] as const) {
        const fare = 240000 * 1.37;
        add('flight_pay', [boarded, seats, late, marshalled, meals, needsMeals, fare, streak], flightPay({ boarded, full: boarded >= seats, late, marshalled, meals, needsMeals }, fare, streak, TUNING.airport).pay);
      }
    }
  }
}

// The airport's road: who may go how far, swing out or turn round.
{
  const rolls = seeded(71, 4000);
  let i = 0;
  const roll = (): number => rolls[i++]!;
  const lanes: Lane[] = ['west', 'east', 'both', 'bay'];
  for (let n = 0; n < 60; n++) {
    const users: RoadUser[] = Array.from({ length: 2 + Math.floor(roll() * 5) }, () => ({ x: roll() * 90 - 45, half: 1.5 + roll() * 3, lane: lanes[Math.floor(roll() * 4)]!, speed: roll() * 8 }));
    const me = users[0]!;
    const [speed, wanted] = [roll() * 8, roll() * 10];
    const far = (x: number): number | null => (Number.isFinite(x) ? x : null);
    add('air_road', [users.map((u) => [u.x, u.half, lanes.indexOf(u.lane), u.speed]), speed, wanted], [far(westLimit(users, me)), far(eastLimit(users, me)), swingOut(users, me), mayTurn(users, me), ease(speed, wanted, 0.047)]);
  }
}

// Mogul Air, the tower's cards and its fog, and a celebrity: the same choices, one after another.
for (const seed of [5, 6, 7]) {
  const rolls = seeded(seed, 700);
  let i = 0;
  const random = (): number => rolls[i++ % rolls.length]!;
  const store: Record<string, number> = {};
  const airline = new Airline(TUNING.airport.airline, store, random, TUNING.airport.hangar);
  const trips: unknown[] = [];
  for (let n = 0; n < 60; n++) {
    const k = n % 2;
    airline.wears = n > 10;
    const next = airline.next(k);
    const chosen = airline.choose(n % 5 === 0 ? airline.cities[Math.floor(random() * 12)]!.id : next.id, k);
    airline.depart(1 + (n % 3) * 0.2, k);
    const home = [airline.awayOf(k), airline.update(20, k), airline.update(400, k), airline.update(1, k)];
    const back = airline.homecoming(1.1, k);
    if (airline.worn(k) && n % 3 === 0) airline.service(k);
    trips.push([next.id, chosen?.id ?? '', home, back ? { ...back, city: back.city.id } : null, airline.openedCount, airline.souvenirCount, airline.fullSets, airline.fareBonus, airline.wearOf(k), airline.freshOf(k), airline.worn(k), airline.unlocked(3)]);
  }
  add('airline', [rolls], [trips, store]);
  i = 0;
  const tower = new Tower(TUNING.airport.tower, 7, random);
  const cards: unknown[] = [];
  for (let n = 0; n < 40; n++) {
    if (n % 3 === 1) tower.choose(n % 4);
    if (n % 7 === 1) tower.choose(n % 4);
    if (n === 30) tower.closeHops();
    const chosen = tower.chosen ?? -1;
    cards.push([chosen, tower.best(), tower.take(n % 2 === 0), tower.cards.map((c) => ({ ...c }))]);
  }
  const fog = new Fog(TUNING.airport.fog, random);
  const banks: unknown[] = [];
  for (let n = 0; n < 900; n++) {
    const turned = fog.update(0.9);
    if (turned || n % 50 === 0) banks.push([n, !!turned, fog.down, fog.level, fog.timer]);
  }
  add('air_tower', [rolls], [cards, banks]);
}
for (const [pay, order] of [[1, [0, 1, 2]], [1.35, [2, 2, 0, 1, 0]], [2.5, [1, 0]]] as [number, number[]][]) {
  const star = new Celebrity(TUNING.airport.vip, pay);
  const seen: unknown[] = [];
  for (const w of order) seen.push([star.grant(WISHES[w]!), star.update(20), star.patience, star.happy, star.done]);
  for (let n = 0; n < 3; n++) seen.push([star.grant('limo'), star.update(20), star.patience, star.happy, star.done]);
  add('celebrity', [pay, order], seen);
}

// A day at the airport, three times: planes and passengers. In time everything's built: more gates, the café, security,
// duty-free, seats, the pier's own lane, the stands (called for), the second runway; fog comes down now and then.
{
  const layout = SKYPORT.layout as AirportLayout;
  const phases: Phase[] = ['approach', 'rollout', 'taxiIn', 'parked', 'pushback', 'taxiOut', 'hold', 'lineup', 'takeoff', 'climb'];
  const states: PaxState[] = ['queue', 'toCounter', 'counter', 'toLounge', 'lounge', 'boarding', 'leaving'];
  const days = [
    { steps: 11000, dt: 0.047, seed: 21, builds: { 0: 'gate1', 1200: 'gate2', 2400: 'cafe', 3300: 'gate3', 4200: 'dutyfree', 4800: 'seats', 5600: 'gate4', 6100: 'mogul', 6600: 'vip', 7000: 'pier', 7600: 'cargo', 8300: 'runway2' }, desk: 1.2, shops: [900, 500], arrive: 45, turn: [4, 2], fog: [2500, 400], speed: 1 },
    { steps: 9000, dt: 0.047, seed: 33, builds: { 0: 'gate1', 100: 'gate3', 200: 'gate4', 300: 'pier', 400: 'dutyfree', 500: 'cafe', 600: 'mogul', 700: 'mogul2', 800: 'cargo', 900: 'jetwash', 1000: 'skyqueen', 1100: 'gate2', 1200: 'hangar' }, desk: 2.5, shops: [600, 450], arrive: 22, turn: [8, 1], fog: [4000, 700], speed: 1.5 },
    { steps: 9000, dt: 0.047, seed: 47, builds: { 0: 'gate1', 50: 'gate2', 60: 'seats', 100: 'gate3', 150: 'gate4', 200: 'mogul', 250: 'mogul2', 300: 'vip', 350: 'cargo', 400: 'jetwash', 450: 'skyqueen', 500: 'runway2', 550: 'cafe' }, desk: 0.6, shops: [500, 500], arrive: 30, turn: [2, 3], fog: [100000, 1], speed: 1 },
  ];
  for (const day of days) {
    const script = { ...day, builds: Object.entries(day.builds).map(([at, what]) => [Number(at), what] as [number, string]), randoms: seeded(day.seed, 3000) };
    let step = 0;
    let drawn = 0;
    const random = (): number => script.randoms[drawn++ % script.randoms.length]!;
    let log: unknown[] = [];
    const note = (...what: unknown[]): void => void log.push([step, ...what]);
    const tower = new Tower(TUNING.airport.tower, 7, random);
    const gates: string[] = [];
    const field = new Airfield(
      layout,
      TUNING.airport,
      7,
      {
        onTouchdown: (f) => note('down', f.gate, f.livery),
        onParked: (f) => {
          note('parked', f.gate, f.clock);
          f.needsFuel = step > 3000;
          f.needsCases = f.kind === 'prop' ? 0 : Math.round(3 * (f.card?.cases ?? 1));
          f.marshalled = f.id % 3 === 0;
          if (f.seats === 0) f.clearedFor = 0;
        },
        onPushback: (f) => note('back', f.gate, f.boarded),
        onAirborne: (f) => note('up', f.gate),
        onGone: (f) => note('gone', f.gate, f.late),
      },
      random,
    );
    field.terms = (gate) => (step > 1500 ? { ...tower.take(gate === 'gate1') } : null);
    const pax = new Passengers(
      layout,
      TUNING.airport,
      field,
      () => gates,
      () => ({ root: { position: { x: 0, y: 0, z: 0, set: () => 0 }, rotation: { y: 0 }, visible: true }, seated: false, update: () => {} }) as PaxAvatar,
      {
        onCheckedIn: (p) => note('in', p.gate, p.spot, p.manual, [...p.plan]),
        onServed: (p, at, manual) => note('served', at, p.gate, manual),
        onGaveUp: (p) => note('left', p.x),
        onBoarded: (p, f) => note('aboard', p.gate, f.boarded),
      },
      (from, to) => (from.x === to.x && from.z === to.z ? [to] : [{ x: (from.x + to.x) / 2 + 1, z: (from.z + to.z) / 2 }, to]),
    );
    pax.random = random;
    pax.gateSpeed = (gate) => (gate === 'gate2' ? 1.4 : 1);
    pax.screened = (gate) => gate === 'gate3' || gate === 'gate4';
    const seen: unknown[] = [];
    for (; step < script.steps; step++) {
      for (const [at, what] of script.builds) {
        if (at !== step) continue;
        if (what.startsWith('gate')) {
          gates.push(what);
          field.openGate(what, step ? 1.5 : 0);
        } else if (what === 'cafe' || what === 'dutyfree') pax.open[what] = true;
        else if (what === 'seats') {
          pax.seats = seatAt;
          pax.reseat();
        } else if (what === 'pier') pax.pierLane = true;
        else if (what === 'runway2') {
          field.runway2 = true;
          tower.closeHops();
        } else if (what === 'skyqueen') {
          field.openGate(what, 0, true);
          field.park(what);
        } else field.openGate(what, 2, what !== 'cargo');
      }
      if (step === 0) {
        field.send('gate1', 0.5);
        for (let i = 0; i < 6; i++) pax.spawn(layout.kerb[0]!, 0.2, true);
      }
      if (step % script.arrive === 0) note('taxi', pax.spawn(layout.kerb[(step / script.arrive) % 2]!, 0.2));
      if (step % 150 === 0) note('bus', pax.arrive(layout.shuttle.stop, 0.1));
      field.paused = step % script.fog[0]! > script.fog[0]! - script.fog[1]!;
      for (const [k, stand] of ['mogul', 'mogul2', 'vip', 'jetwash', 'hangar', 'skyqueen'].entries()) if (step % 1300 === 200 * k + 50) field.call(stand);
      for (const f of field.flights) {
        if (f.phase !== 'parked' || f.cleared) continue;
        f.fuel = Math.min(1, f.fuel + script.dt / 3);
        if (step % 30 === 0) f.cases += 1;
        if (f.seats === 0) f.cleared = f.parkedFor > 9;
        else {
          f.boarding ||= f.parkedFor > script.turn[0]!;
          if (f.readyFor > script.turn[1]!) {
            f.cleared = true;
            f.perfect = ringAt(f.readyFor, TUNING.airport.ring).onTarget;
            note('cleared', f.gate, f.perfect, f.clock);
          }
        }
      }
      const by = (every: number): { rate: number; byPlayer: boolean } => ({ rate: step % 1000 < every ? 1 : 0, byPlayer: step % 2000 < 1000 });
      pax.update(script.dt, { rate: step % 700 < 560 ? script.desk : 0, byPlayer: step < 2000 }, script.speed, (id) => by(script.shops[id === 'cafe' ? 0 : 1]!));
      field.update(script.dt * script.speed);
      if (step % 100 === 0) {
        const f = (p: Flight): unknown[] => [p.gate, phases.indexOf(p.phase), p.x, p.y, p.z, Math.sin(p.heading), p.pitch, p.bank, p.speed, p.engines, p.boarded, p.walking, p.waiting, p.clock, p.readyFor, p.travelled, p.kind];
        seen.push(JSON.parse(JSON.stringify([drawn, field.flights.map(f), pax.all.map((p) => [states.indexOf(p.state), p.x, p.y, p.z, Math.sin(p.avatar!.root.rotation.y), p.avatar!.seated, p.patience, p.path.length, p.gate ?? '', p.spot]), pax.progress, pax.counters.cafe.line.length, pax.counters.security.progress, gates.map((g) => pax.room(g)), pax.canArrive, field.calling('vip'), log])));
        log = [];
      }
    }
    add('airport_day', [script], seen);
  }
}

const dir = join('godot', 'tests', 'golden');
mkdirSync(dir, { recursive: true });
writeFileSync(join(dir, 'golden.json'), JSON.stringify(out));
console.log(`Golden answers: ${Object.entries(out).map(([k, v]) => `${k} ${v.length}`).join(', ')} -> ${dir}/golden.json`);
