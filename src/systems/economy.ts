import { NEEDS, TUNING, UPGRADES, stageById, stationDef, town, type CarDef, type Dirt, type StageDef, type UpgradeKind } from '../core/config';
import { comboMultiplier, type Need } from './tickets';

/** Price of one wash: base pay × (1 + stage bonuses) × quality. */
export function carPay(car: CarDef, stages: readonly StageDef[], quality = 1): number {
  return ticketPay(car, stages, ['wash'], quality);
}

/**
 * What a customer's ticket comes to: each need served (needs.json), times
 * quality, times the combo bonus for several needs served in one visit. The
 * wash pays base pay with its stage bonuses; fuel and a snack each pay a
 * share of base pay.
 */
export function ticketPay(
  payer: Pick<CarDef, 'basePay' | 'payMultiplier'>,
  stages: readonly StageDef[],
  served: readonly Need[],
  quality = 1,
  /** The snack's share multiplied (the Tube Dancer: the Mini-Mart takes more). */
  snackBoost = 1,
): number {
  const base = payer.basePay * (payer.payMultiplier ?? 1);
  const bonus = stages.reduce((sum, stage) => sum + stage.payBonus, 0);
  let total = 0;
  // In needs.json order, so a bill always adds up the same way.
  for (const [id, need] of Object.entries(NEEDS)) {
    if (served.includes(id)) total += need.stagePay ? base * (1 + bonus) : base * (need.payFactor ?? 0) * (id === 'snack' ? snackBoost : 1);
  }
  return Math.round(total * quality * comboMultiplier(served.length));
}

/** Seconds of hand scrubbing a car needs. */
export function washSeconds(
  dirt: Dirt,
  stages: readonly StageDef[],
  wash: { baseSeconds: number; minSeconds: number; dirtMultiplier: Record<Dirt, number> },
): number {
  const reduction = stages.reduce((sum, stage) => sum + stage.timeReduction, 0);
  const seconds = wash.baseSeconds * wash.dirtMultiplier[dirt] * Math.max(0, 1 - reduction);
  return Math.max(wash.minSeconds, seconds);
}

/**
 * Cash moved into an unlock pad this frame. Drains at a rate that fills any
 * pad in about `fillSeconds`, never faster than the player can pay.
 */
export function padDrain(
  cost: number,
  paid: number,
  cash: number,
  dt: number,
  pads: { fillSeconds: number; minDrainPerSecond: number },
): number {
  const rate = Math.max(cost / pads.fillSeconds, pads.minDrainPerSecond);
  return Math.max(0, Math.min(cost - paid, cash, rate * dt));
}

/** Built stages, optionally only those done at one kind of station. */
export function builtStages(unlocked: readonly string[], station?: StageDef['station']): StageDef[] {
  const stages: StageDef[] = [];
  for (const pad of town().pads) {
    const id = pad.effects.stage;
    const stage = id && unlocked.includes(pad.id) ? stageById(id) : undefined;
    if (stage && (!station || stage.station === station)) stages.push(stage);
  }
  return stages;
}

const UNITS: [number, string][] = [
  [1e12, 'T'],
  [1e9, 'B'],
  [1e6, 'M'],
  [1e3, 'K'],
];

/** $999, $1.2K, $15K, $3.4M, $2.5B, $1.1T. Rounds down so the player never sees more than they have. */
export function formatCash(amount: number): string {
  const value = Math.max(0, Math.floor(amount));
  for (const [size, unit] of UNITS) {
    if (value >= size) {
      const scaled = value / size;
      const digits = scaled < 10 ? 1 : 0;
      const factor = 10 ** digits;
      return `${(Math.floor(scaled * factor) / factor).toFixed(digits).replace(/\.0$/, '')}${unit}`;
    }
  }
  return `${value}`;
}

/**
 * The sign money is shown with. The interface draws it as the game's green banknote (ui/icons.ts), so an
 * amount never names a currency.
 */
export const MONEY = '💵';

/** An amount of money for the interface: the green note, then "1.2K". */
export function money(amount: number): string {
  return `${MONEY}${formatCash(amount)}`;
}

// ---- Upgrades ------------------------------------------------------------

/** What brings an upgrade spot (and what's upgraded there) when it isn't the pad of its own name. */
const UPGRADES_COME_WITH: Record<string, string> = {
  // The staff room opens once the register is built (minute 2).
  staffRoom: 'register',
  // Mogul Air's come with its office.
  mogul: 'mogulair',
};

/** The pad that brings an upgrade spot, or whatever's upgraded there ("gate1", "mogul"). */
export function upgradesComeWith(id: string): string {
  return UPGRADES_COME_WITH[id] ?? id;
}

/**
 * How an upgrade target's prices scale (upgrades.json `costScale`). The
 * hero's own upgrades are bought again in every town, priced for that town
 * (`heroScale`): about half its first purchase.
 */
export function upgradeScale(target: string, townId: string): number {
  return (UPGRADES.costScale[target] ?? 1) * (target === 'player' ? (UPGRADES.heroScale?.[townId] ?? 1) : 1);
}

/** Cost of buying the next level: base × target scale × growth^level (GDD: 1.15× per level). */
export function upgradeCost(kind: UpgradeKind, scale: number, level: number, growth: number): number {
  return Math.round(kind.base * scale * growth ** level);
}

/**
 * Multiplier from an upgrade at a level. A pay upgrade (`bonus`) multiplies
 * pay, at most twice over: quality 1 + 0.1 × L. A speed upgrade (`faster`)
 * multiplies time, at most halving it: 1 / (1 + 0.1 × L). Others multiply
 * their factor in each level (wear 0.85^L).
 */
export function levelFactor(kind: UpgradeKind | undefined, level: number): number {
  if (!kind) return 1;
  if (kind.bonus !== undefined) return 1 + kind.bonus * level;
  if (kind.faster !== undefined) return 1 / (1 + kind.faster * level);
  return kind.factor === undefined ? 1 : kind.factor ** level;
}

/** Amount added by a "step" upgrade at a level, e.g. carry +1 per level. */
export function levelStep(kind: UpgradeKind | undefined, level: number): number {
  return (kind?.step ?? 0) * level;
}

/** Waiting spots in a bay's line: the base plus one every N queue levels. */
export function queueSpots(base: number, kind: UpgradeKind | undefined, level: number): number {
  return base + (kind?.every ? Math.floor(level / kind.every) : 0);
}

// ---- Customers -----------------------------------------------------------

export type Outcome = 'happy' | 'okay' | 'angry';

/** GDD: cars served with more than half their patience left tip 20%. */
export function tipFor(pay: number, patienceLeft: number, rules: { tipThreshold: number; tipBonus: number }): number {
  return patienceLeft > rules.tipThreshold ? Math.round(pay * rules.tipBonus) : 0;
}

/** Star rating (1–5) moves up with happy customers and down with angry ones. */
export function nextStars(
  stars: number,
  outcome: Outcome,
  rules: { min: number; max: number; happy: number; okay: number; angry: number },
): number {
  return Math.min(rules.max, Math.max(rules.min, stars + rules[outcome]));
}

/** Seconds between new cars: faster with more stars (and the roadside sign later). */
export function spawnSeconds(base: number, stars: number, perStar: number, arrivalBonus = 0): number {
  const rate = Math.max(0.2, 1 + (stars - 3) * perStar) * (1 + arrivalBonus);
  return base / rate;
}

/** Seconds a station needs for one customer at full work rate, with speed (and, for a wash by hand, scrub) upgrades. */
export function jobSeconds(
  stationId: string,
  kind: string,
  dirt: Dirt,
  state: { unlocked: readonly string[]; levels: Record<string, number> },
  byPlayer: boolean,
): number {
  const speed = levelFactor(UPGRADES.kinds.speed, state.levels[`${stationId}.speed`] ?? 0);
  const { seconds } = stationDef(kind);
  if (seconds !== null) return seconds * speed;
  const scrub = byPlayer ? levelFactor(UPGRADES.kinds.scrub, state.levels['player.scrub'] ?? 0) : 1;
  return washSeconds(dirt, builtStages(state.unlocked, 'bay'), TUNING.wash) * speed * scrub;
}

/** A random number in a [low, high] range from the tuning data. */
export function between(range: readonly number[], rand: () => number): number {
  const [low = 0, high = low] = range;
  return low + rand() * (high - low);
}
