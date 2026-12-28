import { describe, expect, it } from 'vitest';
import { newDaily, newGame, newWardrobe, newTownState } from '../src/core/gameState';
import { MIGRATIONS, SAVE_VERSION, migrate, parseSave, serialize, type Migration } from '../src/core/migrate';
import { addProgress, rollDay, type MissionKind } from '../src/systems/daily';

// Every save version ever shipped gets a fixture here, and must keep loading.
const fixtures = import.meta.glob<string>('./fixtures/save-v*.json', {
  query: '?raw',
  import: 'default',
  eager: true,
});

describe('parseSave', () => {
  it('starts a new game when nothing is saved', () => {
    expect(parseSave('')).toEqual({ state: newGame(), status: 'new' });
  });

  it('round-trips a saved game', () => {
    const state = {
      ...newGame(),
      cash: 1234.5,
      gems: 7,
      unlocked: ['bay1', 'hose'],
      levels: { 'bay1.speed': 2 },
      staff: ['washer'],
      padPaid: { register: 40 },
      piles: { bay1: 25 },
      savedAt: 99,
    };
    expect(parseSave(serialize(state))).toEqual({ state, status: 'loaded' });
  });

  it('starts fresh on unreadable data instead of crashing', () => {
    for (const text of ['{not json', '42', '"text"', 'null', '[1,2]']) {
      expect(parseSave(text)).toEqual({ state: newGame(), status: 'corrupt' });
    }
  });

  it('repairs bad fields one by one and keeps the good ones', () => {
    const text = JSON.stringify({
      version: SAVE_VERSION,
      cash: -5,
      gems: 'lots',
      location: 0,
      unlocked: ['bay1', 3, 'bay1', 'hose'],
      levels: { 'bay1.speed': 2, broken: -1, half: 1.5, word: 'x' },
      staff: 'washer',
      padPaid: { hose: 20, bad: -3, word: 'x' },
      building: { mart: { endsAt: 5000, halved: 'yes' }, tunnel: { endsAt: 'soon' }, garage: 3 },
      piles: [5],
      savedAt: Number.NaN,
      daily: { date: 'yesterday', missions: ['wash'], goals: [], progress: [1], claimed: [true], loginDay: 99 },
      boostSeconds: -4,
    });
    expect(parseSave(text).state).toEqual({
      cash: 0,
      gems: 0,
      currentTown: 'roadside',
      towns: {},
      unlocked: ['bay1', 'hose'],
      levels: { 'bay1.speed': 2 },
      staff: [],
      padPaid: { hose: 20 },
      building: { mart: { endsAt: 5000, halved: false } },
      piles: {},
      stars: 3,
      autoRate: 0,
      supplies: {},
      plots: {},
      deliveries: { orders: [], trips: {}, nextId: 1, refillAt: 0, buyerDay: '', fairDay: '' },
      flags: [],
      playSeconds: 0,
      daily: { ...newDaily(), loginDay: 6 },
      boostSeconds: 0,
      contracts: { slots: [], doubledDate: '' },
      goals: { done: [], claimed: [] },
      counts: {},
      franchiseStars: 0,
      wardrobe: newWardrobe(),
      savedAt: 0,
    });
  });

  it('saves only ids, levels and counts, versioned', () => {
    const saved = JSON.parse(serialize(newGame()));
    expect(saved.version).toBe(SAVE_VERSION);
    expect(Object.keys(saved).sort()).toEqual([
      'autoRate',
      'boostSeconds',
      'building',
      'cash',
      'contracts',
      'counts',
      'currentTown',
      'daily',
      'deliveries',
      'flags',
      'franchiseStars',
      'gems',
      'goals',
      'levels',
      'padPaid',
      'piles',
      'playSeconds',
      'plots',
      'savedAt',
      'staff',
      'stars',
      'supplies',
      'towns',
      'unlocked',
      'version',
      'wardrobe',
    ]);
  });

  it('keeps a six-town empire under 64 KiB, what the platform saves on exit', () => {
    const state = newGame();
    const maxTown = (n: number) => {
      const town = newTownState();
      for (let i = 0; i < 40; i++) {
        town.unlocked.push(`town${n}.business${i}`);
        for (const kind of ['speed', 'quality', 'queue']) town.levels[`town${n}.station${i}.${kind}`] = 10;
        town.supplies[`town${n}.station${i}.supply`] = 24;
      }
      town.goals = { done: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'], claimed: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'] };
      return town;
    };
    Object.assign(state, maxTown(0));
    for (let n = 1; n < 6; n++) state.towns[`town${n}`] = maxTown(n);
    state.cash = 1e15;
    expect(serialize(state).length).toBeLessThan(64 * 1024);
  });

  it('keeps a full late-game save well under 50 KiB', () => {
    const state = newGame();
    for (let i = 0; i < 200; i++) {
      state.unlocked.push(`location${i % 6}.pad${i}`);
      state.levels[`location${i % 6}.station${i}.quality`] = 10;
    }
    state.cash = 1e15;
    expect(serialize(state).length).toBeLessThan(50 * 1024);
  });
});

describe('old saves', () => {
  it('has a fixture for every version up to the current one', () => {
    for (let v = 1; v <= SAVE_VERSION; v++) {
      expect(Object.keys(fixtures)).toContain(`./fixtures/save-v${v}.json`);
    }
  });

  it.each(Object.entries(fixtures))('%s still loads', (_name, text) => {
    const { state, status } = parseSave(text);
    expect(status).toBe('loaded');
    expect(state.unlocked.length).toBeGreaterThan(0);
    expect(state.cash).toBeGreaterThan(0);
    expect(state.padPaid).toBeTypeOf('object');
    expect(state.piles).toBeTypeOf('object');
  });

  it('upgrades a v1 save to the current version without losing progress', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v1.json']!);
    expect(state).toMatchObject({ cash: 4250, gems: 30, unlocked: ['bay1', 'hose', 'register', 'bay2', 'soap'], padPaid: {}, piles: {} });
    expect(state).toMatchObject({ stars: 3, autoRate: 0, supplies: {} });
  });

  it('keeps v2 piles and part-paid pads when upgrading to v3', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v2.json']!);
    expect(state).toMatchObject({ padPaid: { register: 35 }, piles: { bay1: 40 }, stars: 3 });
  });

  it('treats players from before v4 as past the tutorial', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v3.json']!);
    expect(state.flags).toEqual(['washed', 'collected', 'supplied']);
    expect(state.playSeconds).toBeGreaterThan(600);
  });

  it('gives players from before v5 an empty daily record (missions are dealt on load)', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v4.json']!);
    expect(state.daily).toEqual(newDaily());
    expect(state.boostSeconds).toBe(0);
  });

  it('keeps today\'s missions, the calendar and a running boost', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v5.json']!);
    expect(state.daily).toMatchObject({ date: '2026-10-28', progress: [12, 8, 400], claimed: [false, true, false], loginDay: 3 });
    expect(state.boostSeconds).toBe(75);
  });

  it('keeps which town the missions are for, and the other towns\' sets of the day', () => {
    const state = newGame();
    state.unlocked = ['bay1'];
    rollDay(state, '2026-10-28');
    addProgress(state, state.daily.missions[0] as MissionKind, 1);
    const wash = { missions: state.daily.missions, progress: state.daily.progress };
    rollDay(state, '2026-10-28', 'farm');
    addProgress(state, state.daily.missions[0] as MissionKind, 1);
    const farm = { missions: state.daily.missions, progress: state.daily.progress };
    // Closed on the farm and opened again: the farm's missions, with their progress, and nothing dealt afresh.
    const { state: loaded } = parseSave(serialize(state));
    expect(loaded.daily).toEqual(state.daily);
    expect(rollDay(loaded, '2026-10-28', 'farm')).toBe(false);
    expect(loaded.daily).toMatchObject({ town: 'farm', ...farm });
    // Back at the car wash the same day: its own set, as it was left.
    rollDay(loaded, '2026-10-28', 'carWash');
    expect(loaded.daily).toMatchObject({ town: 'carWash', ...wash });
  });

  it('drops a town\'s kept missions that don\'t add up, and towns it doesn\'t know', () => {
    const good = { date: '2026-10-28', missions: ['wash'], goals: [15], progress: [4], claimed: [false] };
    const daily = { ...newDaily(), town: 'moon', stash: { carWash: good, farm: { ...good, goals: [] }, park: 'x', moon: good } };
    const { state } = parseSave(JSON.stringify({ version: SAVE_VERSION, daily }));
    expect(state.daily.town).toBeUndefined();
    expect(state.daily.stash).toEqual({ carWash: good });
  });

  it('gives players from before v7 an empty contracts board and no goals yet', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v6.json']!);
    expect(state.contracts).toEqual({ slots: [], doubledDate: '' });
    expect(state.goals).toEqual({ done: [], claimed: [] });
    expect(state).toMatchObject({ counts: {}, franchiseStars: 0 });
    expect(state.building.tunnel).toEqual({ endsAt: 1793300000000, halved: true });
  });

  it('keeps the contracts board, goals, counts and franchise stars', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v7.json']!);
    expect(state.contracts.slots.map((s) => s.kind)).toEqual(['taxi', '', 'snacks']);
    expect(state.contracts.slots[0]).toMatchObject({ goal: 8, progress: 3, cash: 1300 });
    expect(state.contracts.doubledDate).toBe('2026-10-28');
    expect(state.goals).toEqual({ done: ['fuel', 'mart'], claimed: ['fuel'] });
    // Since v12 every goal reached has its star, claimed or not.
    expect(state).toMatchObject({ counts: { combo: 14, contract: 1 }, franchiseStars: 2 });
  });

  it('puts a v7 save into the first town, keeping all its progress', () => {
    const v7 = parseSave(fixtures['./fixtures/save-v7.json']!).state;
    expect(v7).toMatchObject({ currentTown: 'roadside', towns: {}, cash: 5400, stars: 4.1, autoRate: 90 });
    expect(v7.unlocked).toContain('mart');
    expect(v7).not.toHaveProperty('location');
  });

  it('keeps every town of a v8 empire', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v8.json']!);
    expect(state.currentTown).toBe('willowbrook');
    expect(state.unlocked).toEqual(['field1']);
    expect(state.towns.roadside).toMatchObject({ autoRate: 240, stars: 5, goals: { done: ['fuel', 'mart'], claimed: ['fuel'] } });
    expect(state.towns.roadside!.unlocked).toContain('manager');
  });

  it('gives every town of a v8 save its crop plots', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v8.json']!);
    expect(state.plots).toEqual({});
    expect(state.towns.roadside!.plots).toEqual({});
  });

  it("keeps a v9 farm's plots and the crates at its stand", () => {
    const { state } = parseSave(fixtures['./fixtures/save-v9.json']!);
    expect(state.plots).toEqual({ 'field1.0': 1793400020000, 'field1.3': 1793400010000 });
    expect(state.supplies).toEqual({ 'stand.veg': 3 });
    expect(parseSave(serialize(state)).state.plots).toEqual(state.plots);
    expect(parseSave(JSON.stringify({ version: 9, plots: { a: -5, b: 'x', c: 12.4 } })).state.plots).toEqual({ c: 12 });
  });

  it('keeps supplies between whole numbers (a plane away on its trip, the Sky Queen on her tour, a worn plane)', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v9.json']!);
    state.supplies = { 'queen.away': 59.1, 'queen.trip': 1, 'air.wear': 0.25, 'shelf.cola': 0, bad: -3, nan: Number.NaN };
    expect(parseSave(serialize(state)).state.supplies).toEqual({ 'queen.away': 59.1, 'queen.trip': 1, 'air.wear': 0.25, 'shelf.cola': 0 });
  });

  it('keeps a v10 farm\'s delivery orders and the vans on the road', () => {
    const { state } = parseSave(fixtures['./fixtures/save-v10.json']!);
    expect(state.deliveries.orders).toEqual([{ id: 4, good: 'eggs', qty: 8, pay: 1540, buyer: 'the village café', endsAt: 1793400300000, van: 'van', loaded: 3 }]);
    expect(state.deliveries.trips.tanker).toEqual({ order: 3, leftAt: 1793399980000, backAt: 1793400060000 });
    expect(state.deliveries.nextId).toBe(5);
    expect(state.towns.roadside!.deliveries.orders).toEqual([]);
    expect(parseSave(serialize(state)).state.deliveries).toEqual(state.deliveries);
  });

  it('refunds the upgrades v11 took out (walk speed, quality off the wash), in every town, and keeps the rest', () => {
    const v10 = JSON.parse(fixtures['./fixtures/save-v10.json']!);
    v10.levels = { 'player.walk': 2, 'stand.quality': 1 };
    v10.towns.roadside.levels = { 'dryer.quality': 1, 'pump1.quality': 2, 'bay1.quality': 3, 'player.walk': 1 };
    const { state } = parseSave(JSON.stringify(v10));
    // Willowbrook's walk (×40 for the hero there): 2000 + 2300; the car wash's: dryer 128, pumps 96 + 110, walk 50.
    expect(state.cash).toBe(v10.cash + 2000 + 2300 + 128 + 96 + 110 + 50);
    expect(state.levels).toEqual({ 'stand.quality': 1 });
    expect(state.towns.roadside!.levels).toEqual({ 'bay1.quality': 3 });
  });

  it('v12: a star for every goal reached (claimed or not), the land of a town already reached, landmarks done within 20 minutes', () => {
    const v11 = JSON.parse(fixtures['./fixtures/save-v11.json']!);
    // In Willowbrook (reached by the map, on stars), its farmland never bought; two farm goals reached, none claimed.
    v11.franchiseStars = 8;
    v11.goals = { done: ['henhouse', 'cowbarn'], claimed: [] };
    v11.building = { windmill: { endsAt: Date.now() + 4 * 3600_000, halved: false } };
    v11.towns.roadside.unlocked = ['bay1', 'register', 'landmark'];
    v11.towns.roadside.goals = { done: ['fuel', 'mart', 'contracts', 'stars', 'combos', 'tunnel', 'garage', 'landmark'], claimed: ['fuel', 'mart', 'contracts', 'stars', 'combos', 'tunnel', 'garage', 'landmark'] };
    const { state } = parseSave(JSON.stringify(v11));
    expect(state.franchiseStars).toBe(10);
    expect(state.towns.roadside!.unlocked).toContain('truck');
    expect(state.building.windmill!.endsAt).toBeLessThanOrEqual(Date.now() + 1200_000);
    // A town not reached keeps its land unbought.
    expect(state.unlocked).not.toContain('road');
  });

  it('v13: the cow barn holds three cows (two "more cows" levels): a third level is refunded', () => {
    const v12 = JSON.parse(fixtures['./fixtures/save-v12.json']!);
    v12.levels = { 'cowbarn.herd': 3, 'henhouse.flock': 4 };
    const before = v12.cash;
    const { state } = parseSave(JSON.stringify(v12));
    expect(state.levels).toEqual({ 'cowbarn.herd': 2, 'henhouse.flock': 4 });
    expect(state.cash).toBeGreaterThan(before);
  });

  it('drops broken orders and trips, and never reuses an order id', () => {
    const text = JSON.stringify({ version: 10, deliveries: { orders: [{ id: 9, good: 'milk', qty: 4, pay: 900, buyer: 'x', loaded: 7 }, { id: 'a' }, null], trips: { van: { order: 1 }, tanker: { order: 9, leftAt: 1, backAt: 2 } }, nextId: 2 } });
    const { deliveries } = parseSave(text).state;
    expect(deliveries.orders).toEqual([{ id: 9, good: 'milk', qty: 4, pay: 900, buyer: 'x', endsAt: 0, van: null, loaded: 4 }]);
    expect(Object.keys(deliveries.trips)).toEqual(['tanker']);
    expect(deliveries.nextId).toBe(10);
  });

  it("repairs a town's fields and drops a copy of the town being played", () => {
    const text = JSON.stringify({ version: 8, currentTown: 'roadside', towns: { roadside: { unlocked: ['x'] }, willowbrook: { stars: 99, unlocked: 'kiosk', piles: { a: -1 } }, bad: 4 } });
    const { towns } = parseSave(text).state;
    expect(Object.keys(towns)).toEqual(['willowbrook']);
    expect(towns.willowbrook).toEqual({ ...newTownState(), stars: 5 });
  });

  it('turns a broken contract into an empty slot', () => {
    const { state } = parseSave(JSON.stringify({ version: 7, contracts: { slots: [null, { kind: 'taxi', goal: 'x' }], doubledDate: 'soon' } }));
    expect(state.contracts.slots).toEqual([
      { kind: '', goal: 0, progress: 0, endsAt: 0, cash: 0, gems: 0 },
      { kind: 'taxi', goal: 0, progress: 0, endsAt: 0, cash: 0, gems: 0 },
    ]);
    expect(state.contracts.doubledDate).toBe('');
  });

  it('v14: an older save gets an empty wardrobe; a v14 one keeps what was bought and worn', () => {
    expect(parseSave(fixtures['./fixtures/save-v13.json']!).state.wardrobe).toEqual(newWardrobe());
    expect(parseSave(fixtures['./fixtures/save-v14.json']!).state.wardrobe).toEqual({
      ...newWardrobe(),
      owned: ['charcoal', 'cap', 'bubbles'],
      equipped: { outfit: 'charcoal', hat: 'cap', trail: 'bubbles' },
    });
  });

  it('v15: keeps the brand colour and the decorations put away', () => {
    expect(parseSave(fixtures['./fixtures/save-v15.json']!).state.wardrobe).toEqual({
      ...newWardrobe(),
      owned: ['charcoal', 'cap', 'bubbles', 'sunset', 'scarecrow', 'bunting'],
      equipped: { outfit: 'charcoal', hat: 'cap', trail: 'bubbles', brand: 'sunset' },
      hidden: ['bunting'],
    });
  });

  it("v16: keeps the title, today's featured things, the ads watched and when the shop was last opened", () => {
    expect(parseSave(fixtures['./fixtures/save-v16.json']!).state.wardrobe).toMatchObject({
      title: 'carwash',
      featured: { date: '2026-11-14', ids: ['tophat', 'fountain', 'mint'], sale: 'fountain' },
      ad: { date: '2026-11-14', count: 2 },
      seen: '2026-11-14',
    });
  });

  it('v17: keeps item levels and saved loadouts, and drops broken ones', () => {
    expect(parseSave(fixtures['./fixtures/save-v17.json']!).state.wardrobe).toMatchObject({
      levels: { cap: 2 },
      loadouts: [{ name: 'Car wash', items: { outfit: 'tan', hat: 'cap' }, town: 'roadside', auto: true }],
    });
    // A v16 save gets none of either.
    expect(parseSave(fixtures['./fixtures/save-v16.json']!).state.wardrobe).toMatchObject({ levels: {}, loadouts: [] });
    const load = (wardrobe: unknown) => parseSave(JSON.stringify({ version: SAVE_VERSION, wardrobe })).state.wardrobe;
    expect(load({ levels: { cap: 3, tan: 7, bubbles: 1 }, loadouts: [{ name: 5, items: { hat: 'cap', trail: 3 } }, 'x'] })).toMatchObject({
      levels: { cap: 3 },
      loadouts: [{ name: '', items: { hat: 'cap' }, town: '', auto: false }],
    });
  });

  it('repairs a broken wardrobe', () => {
    const load = (wardrobe: unknown) => parseSave(JSON.stringify({ version: SAVE_VERSION, wardrobe })).state.wardrobe;
    expect(load('lots')).toEqual(newWardrobe());
    expect(load({ owned: ['cap', 3, 'cap'], equipped: { hat: 'cap', trail: 7, outfit: '' }, hidden: 'x', title: 4, featured: { date: 'soon', ids: ['a', 1] }, ad: { count: -2 } })).toEqual({
      ...newWardrobe(),
      owned: ['cap'],
      equipped: { hat: 'cap' },
      featured: { date: '', ids: ['a'], sale: '' },
    });
  });

  it('clamps stars to 1–5', () => {
    expect(parseSave(JSON.stringify({ version: 3, stars: 9 })).state.stars).toBe(5);
    expect(parseSave(JSON.stringify({ version: 3, stars: 0.2 })).state.stars).toBe(1);
  });

  it('has a migration from every older version', () => {
    for (let v = 1; v < SAVE_VERSION; v++) expect(MIGRATIONS[v]).toBeTypeOf('function');
  });
});

describe('migrate', () => {
  // A pretend history: v1 called cash "money"; v2 added gems.
  const history: Record<number, Migration> = {
    1: ({ money, ...rest }) => ({ ...rest, cash: money }),
    2: (save) => ({ ...save, gems: 5 }),
  };

  it('runs every step from an old version up to the target', () => {
    const state = migrate({ version: 1, money: 300, unlocked: ['bay1'] }, history, 3);
    expect(state.cash).toBe(300);
    expect(state.gems).toBe(5);
    expect(state.unlocked).toEqual(['bay1']);
  });

  it('only runs the steps it needs', () => {
    expect(migrate({ version: 2, cash: 10 }, history, 3)).toMatchObject({ cash: 10, gems: 5 });
  });

  it('treats a save without a version as version 1', () => {
    expect(migrate({ money: 8 }, history, 3).cash).toBe(8);
  });

  it('keeps known fields from a newer version', () => {
    expect(migrate({ version: 99, cash: 50, futureThing: true }, history, 3).cash).toBe(50);
  });

  it('reports a missing step instead of losing the save', () => {
    const text = JSON.stringify({ version: 0, cash: 1 });
    expect(() => migrate({ version: 0 }, history, 3)).toThrow();
    // parseSave turns that into "failed", and boot then disables saving.
    expect(parseSave(text).status).toBe('failed');
  });
});
