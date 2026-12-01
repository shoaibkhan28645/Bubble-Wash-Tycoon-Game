// Milestone 5: who uses which lane, the valet, the tunnel conveyor, the
// garage, VIP pay and the tutorial hand.
import { describe, expect, it } from 'vitest';
import { stationDef, NEEDS, CARS, STAGES, TUNING } from '../src/core/config';
import { ROADSIDE } from '../src/core/towns';
import { newGame } from '../src/core/gameState';
import type { Car } from '../src/systems/cars';
import { jobSeconds } from '../src/systems/economy';
import { guideTarget, helpTarget, sideButtonOpen, tutorialActive, type GuideView } from '../src/systems/guide';
import { t } from '../src/ui/strings';
import { canUse, nextStop, pickRebalance, type Lane } from '../src/systems/lanes';
import { bill } from '../src/systems/traffic';
import { queueRoom, slotOf } from '../src/systems/arrivals';
import { Station } from '../src/systems/stations';
import { Tunnel } from '../src/systems/tunnel';

const def = (id: string) => CARS.find((c) => c.id === id)!;
const stage = (id: string) => STAGES.find((s) => s.id === id)!;

function queued(id = 'sedan', vip = false): Car {
  return { def: def(id), vip, state: 'queued' } as unknown as Car;
}

function lane(kind: string, queue: Car[], idle: boolean): Lane {
  return { kind, queue, idle };
}

describe('which lane a car may use', () => {
  it('swamp mud needs the tunnel; the VIP is washed by hand', () => {
    expect(canUse(queued('monster'), { kind: 'tunnel' })).toBe(true);
    expect(canUse(queued('monster'), { kind: 'bay' })).toBe(false);
    expect(canUse(queued('vip', true), { kind: 'bay' })).toBe(true);
    expect(canUse(queued('vip', true), { kind: 'tunnel' })).toBe(false);
    expect(canUse(queued('sedan'), { kind: 'tunnel' })).toBe(true);
    expect(canUse(queued('sedan'), { kind: 'bay' })).toBe(true);
  });
});

describe('valet rebalancing', () => {
  it('moves the front car of the longest line to an idle empty lane', () => {
    const a = queued();
    const short = lane('bay', [queued()], false);
    const long = lane('bay', [a, queued(), queued()], false);
    const empty = lane('bay', [], true);
    expect(pickRebalance([short, long, empty])).toEqual({ car: a, from: long, to: empty });
  });

  it('does nothing when no lane is idle', () => {
    expect(pickRebalance([lane('bay', [queued()], false), lane('bay', [], false)])).toBeNull();
  });

  it('never moves a monster truck into a bay, or a car still driving in', () => {
    const tunnel = lane('tunnel', [queued('monster')], false);
    expect(pickRebalance([tunnel, lane('bay', [], true)])).toBeNull();
    const driving = { ...queued(), state: 'arriving' } as unknown as Car;
    expect(pickRebalance([lane('bay', [driving], false), lane('bay', [], true)])).toBeNull();
  });

  it('skips a line whose front car cannot go there and tries the next', () => {
    const sedan = queued();
    const tunnelLine = lane('tunnel', [queued('monster'), queued('monster')], false);
    const bayLine = lane('bay', [sedan], false);
    expect(pickRebalance([tunnelLine, bayLine, lane('bay', [], true)])?.car).toBe(sedan);
  });
});

describe('after the wash', () => {
  const dryer = { kind: 'dryer' };
  const wax = { kind: 'wax' };
  const garage = { kind: 'garage' };
  const bay = { kind: 'bay' };
  const finishing = [dryer, wax, garage];

  it('goes dryer, wax, then the garage only if it wants detailing', () => {
    expect(nextStop(finishing, bay, false)).toBe(dryer);
    expect(nextStop(finishing, dryer, false)).toBe(wax);
    expect(nextStop(finishing, wax, false)).toBeUndefined();
    expect(nextStop(finishing, wax, true)).toBe(garage);
    expect(nextStop(finishing, garage, true)).toBeUndefined();
  });

  it('tunnel cars were dried by its blowers, so they go straight to wax', () => {
    expect(nextStop(finishing, { kind: 'tunnel' }, false)).toBe(wax);
  });
});

describe('pay', () => {
  const car = (payDef = def('sedan'), patience = 0) =>
    ({ payDef, stages: [stage('prerinse')], served: ['wash'], quality: 1, patience, patienceMax: 50 }) as Parameters<typeof bill>[0];

  it('base pay, plus a tip only when served before half patience is used', () => {
    expect(bill(car())).toEqual({ pay: 15, tip: 0 });
    expect(bill(car(def('sedan'), 40)).tip).toBeGreaterThan(0);
  });

  it('the golden VIP pays 5x the best regular car', () => {
    const best = def('sports');
    expect(bill(car({ ...def('vip'), basePay: best.basePay })).pay).toBe(5 * best.basePay);
  });

  it('detailing adds its share to the pay', () => {
    const detailed = { ...car(), stages: [stage('prerinse'), stage('detail')] };
    expect(bill(detailed).pay).toBe(Math.round(15 * (1 + stage('prerinse').payBonus + stage('detail').payBonus)));
  });

  it('fuel pays a share of base pay; fuel and a wash together pay the combo bonus', () => {
    const fuel = NEEDS.fuel!.payFactor!;
    expect(bill({ ...car(), stages: [], served: ['fuel'] }).pay).toBe(Math.round(15 * fuel));
    const combo = TUNING.tickets.combo[2]!;
    expect(bill({ ...car(), served: ['fuel', 'wash'] }).pay).toBe(Math.round(15 * (1 + fuel) * combo));
  });

  it('a car that got nothing pays nothing', () => {
    expect(bill({ ...car(), served: [] }).pay).toBe(0);
  });
});

describe('job times', () => {
  const state = newGame();

  it('garage, dryer and wax take their tuning seconds; speed upgrades shorten them', () => {
    expect(jobSeconds('garage', 'garage', 'dusty', state, false)).toBe(stationDef('garage').seconds!);
    const faster = { ...state, levels: { 'garage.speed': 2 } };
    expect(jobSeconds('garage', 'garage', 'dusty', faster, false)).toBeLessThan(stationDef('garage').seconds!);
  });

  it('muddier cars take longer in a bay', () => {
    expect(jobSeconds('bay1', 'bay', 'muddy', state, true)).toBeGreaterThan(jobSeconds('bay1', 'bay', 'dusty', state, true));
  });
});

/** A car on the tunnel's conveyor, without a 3D model. */
function rider(state: string, progress = 0): Car {
  return {
    state,
    progress,
    clean: 0,
    supplied: false,
    arrived: true,
    model: { mesh: { position: { x: 0, z: 0 } } },
    update() {},
  } as unknown as Car;
}

describe('brush tunnel', () => {
  const make = () => {
    const tunnel = new Tunnel(ROADSIDE.layout.pads.tunnel!, ROADSIDE.layout.tunnel, null);
    tunnel.supply = stationDef('tunnel').supply;
    return tunnel;
  };
  const noop = { onMoving() {}, onFinished() {}, onWaiting() {}, onDone() {} };
  const soap = (n: number) => ({ take: () => n-- > 0 });

  it('lets the next car in only once the one ahead is a third of the way through', () => {
    const tunnel = make();
    expect(tunnel.canAccept).toBe(true);
    tunnel.inside.push(rider('entering'));
    expect(tunnel.canAccept).toBe(false);
    tunnel.inside[0]!.state = 'waiting';
    tunnel.inside[0]!.progress = 0.2;
    expect(tunnel.canAccept).toBe(false);
    tunnel.inside[0]!.progress = 0.4;
    expect(tunnel.canAccept).toBe(true);
  });

  it('holds at most three cars', () => {
    const tunnel = make();
    tunnel.inside.push(rider('waiting', 0.9), rider('waiting', 0.6), rider('waiting', 0.4));
    expect(tunnel.canAccept).toBe(false);
    expect(tunnel.idle).toBe(false);
    expect(tunnel.needsWork).toBe(false);
  });

  it('carries a soaped car through on its own and reports it finished', () => {
    const tunnel = make();
    const car = rider('waiting');
    tunnel.inside.push(car);
    let finished = 0;
    for (let i = 0; i < 200 && !finished; i++) tunnel.run(0.1, 0, soap(1), { ...noop, onFinished: () => finished++ });
    expect(finished).toBe(1);
    expect(car.progress).toBe(1);
    expect(car.model.mesh.position.z).toBeCloseTo(tunnel.exit.z);
  });

  it('never lets a car ride up into one stopped ahead of it (waiting for soap)', () => {
    const tunnel = make();
    const front = rider('waiting', 0.4);
    const behind = rider('waiting', 0);
    behind.supplied = true;
    tunnel.inside.push(front, behind);
    for (let i = 0; i < 100; i++) tunnel.run(0.1, 0, soap(0), noop);
    expect(front.progress).toBe(0.4);
    expect(behind.progress).toBeCloseTo(0.4 - 1 / stationDef('tunnel').capacity!);
  });

  it('stops without soap, and while the front car waits at the exit', () => {
    const tunnel = make();
    const car = rider('waiting');
    tunnel.inside.push(car);
    tunnel.run(1, 0, soap(0), noop);
    expect(car.progress).toBe(0);
    const done = rider('done', 1);
    const behind = rider('waiting', 0.5);
    behind.supplied = true;
    const blocked = make();
    blocked.inside.push(done, behind);
    blocked.run(1, 0, soap(5), noop);
    expect(behind.progress).toBe(0.5);
  });
});

describe('tutorial hand', () => {
  const at = (x: number) => ({ x, z: 0 });
  const view: GuideView = {
    firstCar: at(1),
    pile: at(2),
    pad: { at: at(3), owed: 50 },
    shelf: at(4),
    lowStation: at(5),
    carrying: false,
    lowOnSoap: true,
    waiting: null,
    fuelCar: null,
    upgrade: null,
  };
  const where = (state: ReturnType<typeof newGame>, v: GuideView) => guideTarget(state, v)?.at ?? null;

  it('points at the car, then the cash, then the soap, then an affordable pad', () => {
    const state = newGame();
    expect(guideTarget(state, view)).toEqual({ at: at(1), text: 'guideWash' });
    state.flags.push('washed');
    expect(where(state, view)).toEqual(at(2));
    state.flags.push('collected');
    expect(where(state, view)).toEqual(at(4));
    expect(where(state, { ...view, carrying: true })).toEqual(at(5));
    state.flags.push('supplied');
    state.cash = 10;
    // Saving up: the hand stays on the work that pays for the build (the cash, else the next car), never idle.
    expect(guideTarget(state, view)).toEqual({ at: at(2), text: 'guideCash' });
    expect(guideTarget(state, { ...view, pile: null, nextCar: at(9) })).toEqual({ at: at(9), text: 'guideWash' });
    expect(guideTarget(state, { ...view, pile: null })).toBeNull();
    state.cash = 50;
    expect(guideTarget(state, view)).toEqual({ at: at(3), text: 'guideBuild' });
  });

  it('points at the first car at the fuel pump until the player has filled one up', () => {
    const state = newGame();
    state.flags.push('washed', 'collected', 'supplied');
    state.cash = 50;
    expect(where(state, { ...view, fuelCar: at(6) })).toEqual(at(6));
    state.flags.push('fueled');
    expect(where(state, { ...view, fuelCar: at(6) })).toEqual(at(3));
  });

  it('leaves the first upgrade out of the tutorial, so the first builds come quick', () => {
    const state = newGame();
    state.flags.push('washed', 'collected', 'supplied', 'fueled');
    state.cash = 50;
    expect(guideTarget(state, { ...view, upgrade: at(7) })).toEqual({ at: at(3), text: 'guideBuild' });
  });

  it('shows the first upgrade after the tutorial, while saving for the next pad, until one is bought', () => {
    const state = newGame();
    state.flags.push('washed', 'collected', 'supplied', 'fueled');
    state.unlocked.push('washer', 'attendant');
    state.cash = 30;
    expect(helpTarget(state, { ...view, upgrade: at(7), waiting: { at: at(8), kind: 'bay' } })).toEqual({ at: at(7), text: 'guideUpgrade' });
    state.flags.push('upgraded');
    expect(helpTarget(state, { ...view, upgrade: at(7), waiting: { at: at(8), kind: 'bay' } })).toEqual({ at: at(8), text: 'guideWash' });
  });

  it('says at most eight words at each step', () => {
    for (const key of ['guideWash', 'guideCash', 'guideShelf', 'guideSoapBay', 'guideFuel', 'guideUpgrade', 'guideBuild', 'guideTill', 'guideWork', 'guideSupplyShelf', 'guideSupplyDrop'] as const) {
      expect(t(key).split(' ').length).toBeLessThanOrEqual(8);
    }
  });

  it('goes on past the first washer (the second bay and the pump), and away once the fuel attendant is hired', () => {
    const state = newGame();
    state.unlocked.push('register', 'washer');
    expect(tutorialActive(state)).toBe(true);
    state.unlocked.push('bay2', 'pump1', 'attendant');
    expect(tutorialActive(state)).toBe(false);
    expect(guideTarget(state, view)).toBeNull();
  });

  it('stays away in the towns that come after (the attendant was hired in a town left behind)', () => {
    const state = newGame();
    expect(tutorialActive(state)).toBe(true);
    // Moved on: the car wash's pads are kept under its own name, and this town has its own.
    state.towns.roadside = { ...state.towns.roadside!, unlocked: ['bay2', 'washer', 'attendant'] } as (typeof state.towns)[string];
    state.unlocked = ['checkin', 'gate1'];
    expect(tutorialActive(state)).toBe(false);
  });

  it('after the tutorial, points at a station where someone is kept waiting, and at supplies running out until a runner is hired', () => {
    const state = newGame();
    state.unlocked.push('washer', 'attendant', 'soap', 'mart');
    // The shelf, then the station that's nearly out (with the words for towels or wax when it's not soap).
    expect(helpTarget(state, view)).toEqual({ at: at(4), text: 'guideShelf' });
    expect(helpTarget(state, { ...view, carrying: true })).toEqual({ at: at(5), text: 'guideSoapBay' });
    expect(helpTarget(state, { ...view, lowOnSoap: false })).toEqual({ at: at(4), text: 'guideSupplyShelf' });
    // Nothing nearly out: nothing.
    expect(helpTarget(state, { ...view, lowStation: null })).toBeNull();
    // Someone kept waiting at a station with nobody to serve them comes first: the till, a pump, the dryer.
    expect(helpTarget(state, { ...view, waiting: { at: at(8), kind: 'counter' } })).toEqual({ at: at(8), text: 'guideTill' });
    expect(helpTarget(state, { ...view, waiting: { at: at(8), kind: 'pump' } })).toEqual({ at: at(8), text: 'guideFuel' });
    expect(helpTarget(state, { ...view, waiting: { at: at(8), kind: 'dryer' } })).toEqual({ at: at(8), text: 'guideWork' });
    // A pad that can be bought: no hand (the arrow shows the pad), even with someone waiting.
    state.cash = 50;
    expect(helpTarget(state, { ...view, waiting: { at: at(8), kind: 'counter' } })).toBeNull();
    state.cash = 0;
    // Once there's a runner, the supplies are theirs.
    state.unlocked.push('runner');
    expect(helpTarget(state, view)).toBeNull();
  });

  it("after the tutorial, points at the staff's cash pile when it would pay for the next pad, or before it's full", () => {
    const state = newGame();
    state.unlocked.push('washer', 'attendant', 'runner');
    const piled = (cash: number): GuideView => ({ ...view, lowStation: null, pileCash: cash, pileCap: 500 });
    // A little cash, nothing to buy with it: the hero's left be.
    state.cash = 0;
    expect(helpTarget(state, piled(20))).toBeNull();
    // With the cash in hand it pays for the next pad (50 owed): pick it up.
    state.cash = 35;
    expect(helpTarget(state, piled(20))).toEqual({ at: at(2), text: 'guideCash' });
    // Half full, though there's nothing to buy yet.
    state.cash = 0;
    expect(helpTarget(state, { ...piled(260), pad: { at: at(3), owed: 5000 } })).toEqual({ at: at(2), text: 'guideCash' });
    // Someone kept waiting comes first, unless the pile's nearly full and about to lose cash.
    const waiting = { at: at(8), kind: 'counter' };
    expect(helpTarget(state, { ...piled(260), pad: { at: at(3), owed: 5000 }, waiting })).toEqual({ at: at(8), text: 'guideTill' });
    expect(helpTarget(state, { ...piled(420), pad: { at: at(3), owed: 5000 }, waiting })).toEqual({ at: at(2), text: 'guideCash' });
    // Once a cashier minds the money (no cap), banking it is theirs.
    expect(helpTarget(state, { ...piled(420), pileCap: Number.POSITIVE_INFINITY })).toBeNull();
  });
});

describe('location 1 has room for everything', () => {
  it('every pad has a place on the lot', () => {
    for (const pad of ROADSIDE.pads) expect(ROADSIDE.layout.pads[pad.id], pad.id).toBeDefined();
  });
});

describe('side buttons', () => {
  it('appear one by one: nothing at the start, ads only after the first minutes', () => {
    const state = newGame();
    state.unlocked.push('bay1');
    for (const action of ['calendar', 'missions', 'speed', 'convoy', 'refill', 'finish', 'build']) expect(sideButtonOpen(state, action), action).toBe(false);
    // Refill, finish-it-now and the build timer have no pad to wait for, only the no-ads time.
    state.playSeconds = TUNING.onboarding.adsAfterSeconds;
    expect(sideButtonOpen(state, 'refill')).toBe(true);
    expect(sideButtonOpen(state, 'speed')).toBe(false);
    state.unlocked.push('washer', 'bay2');
    expect(sideButtonOpen(state, 'speed')).toBe(true);
    // The calendar and the shop come with the second helper, after the tutorial (not in the first minute).
    expect(sideButtonOpen(state, 'calendar')).toBe(false);
    expect(sideButtonOpen(state, 'shop')).toBe(false);
    state.unlocked.push('pump1', 'attendant');
    expect(sideButtonOpen(state, 'calendar')).toBe(true);
    expect(sideButtonOpen(state, 'shop')).toBe(true);
    expect(sideButtonOpen(state, 'missions')).toBe(false);
    state.unlocked.push('mart', 'dryer');
    expect(sideButtonOpen(state, 'missions')).toBe(true);
    expect(sideButtonOpen(state, 'convoy')).toBe(true);
  });

  it('keep ad buttons hidden in the first minutes even when their pad is built', () => {
    const state = newGame();
    state.unlocked.push('bay1', 'bay2', 'dryer');
    state.playSeconds = TUNING.onboarding.adsAfterSeconds - 1;
    expect(sideButtonOpen(state, 'speed')).toBe(false);
    expect(sideButtonOpen(state, 'convoy')).toBe(false);
  });
});

describe('lines on the lot', () => {
  it('never reach the road: every waiting spot keeps a long car on the lot', () => {
    const bay = new Station('bay1', 'bay', ROADSIDE.layout.pads.bay1!, ROADSIDE.layout.bay, 0.9, null);
    const tunnel = new Tunnel(ROADSIDE.layout.pads.tunnel!, ROADSIDE.layout.tunnel, null);
    for (const lane of [bay, tunnel]) {
      const room = queueRoom(lane, ROADSIDE.layout);
      expect(room).toBeGreaterThan(0);
      for (let i = 0; i < room; i++) expect(slotOf(lane, i, ROADSIDE.layout).z - 1.9).toBeGreaterThanOrEqual(ROADSIDE.layout.lot.minZ - 0.05);
      // One more would stand on the road.
      expect(slotOf(lane, room, ROADSIDE.layout).z - 1.9).toBeLessThan(ROADSIDE.layout.lot.minZ - 0.05);
    }
  });
});
