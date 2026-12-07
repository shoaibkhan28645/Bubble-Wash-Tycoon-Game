import { Vector3 } from 'three';
import { TUNING, type Point } from '../core/config';
import type { GameState } from '../core/gameState';
import { t, type StringKey } from '../ui/strings';
import type { Label, WorldLabels } from '../ui/worldLabels';
import { icon } from '../ui/icons';

/** What the guide can see this frame. */
export interface GuideView {
  /** The car in bay 1 if it's waiting to be washed. */
  firstCar: Point | null;
  /** The fullest cash pile, if any has cash. */
  pile: Point | null;
  /** How much cash that pile holds. */
  pileCash?: number;
  /** What a pile holds at most (cash over it is lost); infinite once a cashier minds the money. */
  pileCap?: number;
  /** The next unlock pad and how much is still owed on it. */
  pad: { at: Point; owed: number } | null;
  shelf: Point | null;
  /** The station lowest on its supply (soap, towels, wax), if one is nearly out; and whether the hero's carrying it some. */
  lowStation: Point | null;
  carrying: boolean;
  /** What it's low on is soap (the bays'), not towels or wax. */
  lowOnSoap: boolean;
  /** A station where someone's been kept waiting a while with nobody to serve them (a car at the dryer, a shopper at the till). */
  waiting: { at: Point; kind: string } | null;
  /** The car at the first fuel pump, if it's waiting to be filled up. */
  fuelCar: Point | null;
  /** The nearest bay car waiting to be washed (the work that pays for the next build). */
  nextCar?: Point | null;
  /**
   * The first bay's upgrade pad, once there's a second bay, its first upgrade is affordable and the next
   * pad is a long way off (so it never holds up the first builds).
   */
  upgrade: Point | null;
}

/** Where the hand points, and what it says (GDD: one thing at a time, at most eight words). */
export interface GuideStep {
  at: Point;
  text: StringKey;
}

/**
 * The pad that ends the tutorial: the fuel attendant, the second helper (about minute 3). The first washer comes
 * in the first minute ("automation, the hook"); the hand goes on teaching the second bay and the pump after it.
 */
export const TUTORIAL_ENDS_WITH = 'attendant';

/** The first helper (the car wash's washer) is hired, here or in a town left behind: no ads before (src/systems/ads.ts). */
export function firstHelperHired(state: GameState): boolean {
  return state.unlocked.includes('washer') || Object.values(state.towns).some((town) => town.unlocked.includes('washer'));
}

/** The tutorial runs until the fuel attendant is hired. */
export function tutorialActive(state: GameState): boolean {
  // (Hired in the car wash: for a hero who's moved on, that's among the towns left behind.)
  const done = (unlocked: readonly string[]) => unlocked.includes(TUTORIAL_ENDS_WITH);
  return !done(state.unlocked) && !Object.values(state.towns).some((town) => done(town.unlocked));
}

/**
 * GDD Onboarding: the side buttons appear one by one as each becomes useful
 * (once the pad it waits for is built), and none that plays an ad in a new
 * player's first minutes.
 */
export function sideButtonOpen(state: GameState, action: string): boolean {
  const { sideButtons, adsAfterSeconds } = TUNING.onboarding;
  const after = (sideButtons as Record<string, string | undefined>)[action];
  // Opened by a pad built in any town (the car wash's, for a hero who's moved on).
  if (after && !state.unlocked.includes(after) && !Object.values(state.towns).some((town) => town.unlocked.includes(after))) return false;
  // The shelf, the boutique and putting things down play no ad; the rest offer one, so not in a new player's first minutes.
  return action === 'calendar' || action === 'missions' || action === 'shelf' || action === 'shop' || action === 'tower' || action === 'discard' || state.playSeconds >= adsAfterSeconds;
}

/**
 * Where the pointing hand should go, and what it says (GDD Onboarding: a
 * hand, an arrow and a few words are the only tutorial). Wash the first
 * car, collect the cash, keep the first bay stocked with soap, fill up the
 * first car at the pump, then build each pad once it's affordable. (The
 * first upgrade is shown after the tutorial: the first builds come quick.)
 */
export function guideTarget(state: GameState, view: GuideView): GuideStep | null {
  if (!tutorialActive(state)) return null;
  const has = (flag: string) => state.flags.includes(flag);
  const step = (at: Point | null, text: StringKey) => (at ? { at, text } : null);
  if (!has('washed')) return step(view.firstCar, 'guideWash');
  if (!has('collected')) return step(view.pile, 'guideCash');
  if (!has('supplied') && view.lowStation) return view.carrying ? step(view.lowStation, 'guideSoapBay') : step(view.shelf, 'guideShelf');
  if (!has('fueled') && view.fuelCar) return step(view.fuelCar, 'guideFuel');
  if (view.pad && state.cash >= view.pad.owed) return step(view.pad.at, 'guideBuild');
  // Saving up for the next build: the hand stays on the work that pays for it, so a new player is never left
  // wondering what to do (live stats: half the players who picked up their first cash left before building).
  if (view.pile) return step(view.pile, 'guideCash');
  if (view.nextCar) return step(view.nextCar, 'guideWash');
  return null;
}

/** What the hand says over a station kept waiting, by its kind. */
const WAITING_TEXT: Record<string, StringKey> = { bay: 'guideWash', pump: 'guideFuel', counter: 'guideTill' };

/**
 * After the tutorial, the hand still points at what holds the business up when nobody does it: a
 * station where someone's been kept waiting with nobody to serve them (a new station works only with
 * the hero there until its worker's hired, and one car stuck at the dryer holds up every bay behind
 * it), a station running out of its supply (until a runner's hired), and the staff's takings on the
 * cash pile (until a cashier's hired: first when the pile's nearly full, else once nothing else needs
 * the hero and it would pay for the next pad or is half full). All come after the tutorial's over, untaught.
 */
export function helpTarget(state: GameState, view: GuideView): GuideStep | null {
  // A pad that can be bought: the arrow shows it (buying takes a moment; else in a busy lot the hand would keep
  // the hero serving however much cash there was).
  if (view.pad && state.cash >= view.pad.owed) return null;
  // The staff's takings, piling up at the till: picked up when they'd pay for the next pad, or before the pile's
  // full and the rest is lost (live stats: players who hired their first helper stalled, cash sitting on the pile).
  const pile = view.pile && pileWorthPicking(state, view) ? { at: view.pile, text: 'guideCash' as const } : null;
  const pileFull = pile && (view.pileCash ?? 0) >= PILE_NEARLY_FULL * view.pileCap!;
  if (pileFull) return pile;
  // Once, while saving for something big: the first upgrade (a new thing to try, just after the tutorial).
  if (!state.flags.includes('upgraded') && view.upgrade) return { at: view.upgrade, text: 'guideUpgrade' };
  if (view.waiting) return { at: view.waiting.at, text: WAITING_TEXT[view.waiting.kind] ?? 'guideWork' };
  if (!state.unlocked.includes('runner') && view.lowStation) {
    if (view.carrying) return { at: view.lowStation, text: view.lowOnSoap ? 'guideSoapBay' : 'guideSupplyDrop' };
    if (view.shelf) return { at: view.shelf, text: view.lowOnSoap ? 'guideShelf' : 'guideSupplyShelf' };
  }
  return pile;
}

/** A pile this full of what it holds at most is picked up before anything else. */
const PILE_NEARLY_FULL = 0.8;

/**
 * A pile is worth the walk when it pays for the next pad (with the cash in hand) or is getting full. Not once a
 * cashier minds the money (no cap): banking it is theirs.
 */
function pileWorthPicking(state: GameState, view: GuideView): boolean {
  const cash = view.pileCash ?? 0;
  if (cash <= 0 || view.pileCap === undefined || !Number.isFinite(view.pileCap)) return false;
  if (view.pad && state.cash + cash >= view.pad.owed) return true;
  return cash >= view.pileCap / 2;
}

/** The bouncing hand over the guide's target, with its few words above (kept on screen). */
export class GuideHand {
  private readonly hand: Label;
  private readonly words: Label;
  private readonly at = new Vector3();
  private shown: StringKey | null = null;

  constructor(private readonly labels: WorldLabels) {
    const hand = document.createElement('div');
    hand.className = 'guide-hand';
    hand.innerHTML = icon('down', 44);
    hand.setAttribute('aria-hidden', 'true');
    this.hand = labels.add(hand, this.at);
    const words = document.createElement('div');
    words.className = 'guide-words';
    this.words = labels.add(words, this.at, true);
    this.hand.visible = this.words.visible = false;
  }

  point(step: GuideStep | null): void {
    this.hand.visible = this.words.visible = !!step;
    if (!step) return;
    this.at.set(step.at.x, TUNING.guide.height, step.at.z);
    if (step.text !== this.shown) {
      this.shown = step.text;
      this.words.el.textContent = t(step.text);
      this.labels.remeasure(this.words);
    }
  }
}
