// The upgrade rework: every upgrade pad shows its own list (the Mini-Mart's
// showed the pumps'), the upgrades taken out stay out, and a town's income
// a minute (what it earns while the hero is elsewhere) can't be blown up.
import { describe, expect, it } from 'vitest';
import { TUNING, UPGRADES } from '../src/core/config';
import { backgroundIncome, steadyRate } from '../src/core/empire';
import { newGame, newTownState } from '../src/core/gameState';
import { REMOVED_UPGRADES } from '../src/core/migrate';
import { STARLIGHT } from '../src/core/starlight';
import { SKYPORT } from '../src/core/skyport';
import { ROADSIDE } from '../src/core/towns';
import { WILLOWBROOK } from '../src/core/willowbrook';
import { gameJourney, playJourney, upgradesOnOffer } from '../src/sim/journey';
import { upgradesComeWith } from '../src/systems/economy';

const TOWNS = [ROADSIDE, WILLOWBROOK, STARLIGHT, SKYPORT];

describe('upgrade pads', () => {
  it('each have a list of their own, the Mini-Mart its checkout and clerk', () => {
    for (const town of TOWNS) {
      for (const pad of Object.keys(town.layout.upgradePads)) expect(UPGRADES.panels[pad]?.length, `${town.id} ${pad}`).toBeGreaterThan(0);
    }
    expect(UPGRADES.panels.mart).toEqual(['mart.speed', 'clerk.staffSpeed']);
    expect(UPGRADES.panels.mart).not.toContain('pump1.speed');
  });

  it('come out with a pad the town really has, and so does everything on their lists', () => {
    for (const town of TOWNS) {
      const pads = new Set(town.pads.map((p) => p.id));
      for (const spot of Object.keys(town.layout.upgradePads)) {
        expect(pads, `${town.id} ${spot}`).toContain(upgradesComeWith(spot));
        for (const key of UPGRADES.panels[spot] ?? []) {
          const target = key.split('.')[0]!;
          if (target !== 'player') expect(pads, `${town.id} ${key}`).toContain(upgradesComeWith(target));
        }
      }
    }
  });

  it("offer Mogul Air's faster trips and fares once its office is built, not before", () => {
    const before = new Set(SKYPORT.pads.slice(0, SKYPORT.pads.findIndex((p) => p.id === 'mogulair')).map((p) => p.id));
    const mogul = (unlocked: Set<string>): string[] => upgradesOnOffer(SKYPORT, unlocked).filter((k) => k.startsWith('mogul.'));
    expect(mogul(before)).toEqual([]);
    expect(mogul(new Set([...before, 'mogulair']))).toEqual(['mogul.speed', 'mogul.price']);
  });

  it('no longer offer walk speed, or quality anywhere but the wash itself', () => {
    const offered = Object.values(UPGRADES.panels).flat();
    for (const key of Object.keys(REMOVED_UPGRADES)) expect(offered).not.toContain(key);
    expect(UPGRADES.kinds.walk).toBeUndefined();
    const washQuality = offered.filter((k) => k.endsWith('.quality') && ROADSIDE.pads.some((p) => p.id === k.split('.')[0]));
    expect(washQuality.sort()).toEqual(['bay1.quality', 'bay2.quality', 'tunnel.quality']);
  });
});

describe("a town's income a minute", () => {
  const max = TUNING.offline.maxRate as Record<string, number>;

  it("holds a rate an old save blew up (a lucky golden VIP) to the most the town can make", () => {
    const town = { ...newTownState(), autoRate: 60000, unlocked: ['manager'] };
    expect(steadyRate('roadside', town)).toBe(max.roadside);
    const state = { ...newGame(), currentTown: 'willowbrook', towns: { roadside: town } };
    expect(backgroundIncome(state) * 60).toBeCloseTo(max.roadside!);
    // A real rate is left alone.
    expect(steadyRate('roadside', { ...town, autoRate: 2400 })).toBe(2400);
  });

  it("leaves room above a fully upgraded town's takings", () => {
    const legs = playJourney(gameJourney(ROADSIDE, WILLOWBROOK, STARLIGHT));
    legs.forEach((leg, i) => expect(max[TOWNS[i]!.id]!, leg.name).toBeGreaterThan(leg.endSteady * 1.5));
  });
});
