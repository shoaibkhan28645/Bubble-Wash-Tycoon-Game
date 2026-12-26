import { Vector3, type Scene } from 'three';
import { town, type TownLayout, type PadDef, type Point, type Rect, type Tuning } from '../core/config';
import type { GameState } from '../core/gameState';
import type { Particles } from '../render/effects/particles';
import type { SoundManager } from '../audio/sound';
import { PadModel } from '../render/models/padModel';
import type { Label, WorldLabels } from '../ui/worldLabels';
import { startBuild } from './construction';
import { formatCash, padDrain, padRefund } from './economy';
import { allGoalsDone, goalsSummary } from './townGoals';
import { goalText } from '../ui/goalsBar';
import { icon } from '../ui/icons';
import { t } from '../ui/strings';
import { perkHere } from './perks';

/** A price as it reads beside a coin: "450", "2.4K" (the coin says it's money). */
const coins = (amount: number): string => formatCash(Math.ceil(amount));

/**
 * The card under a pad: what it builds, what's left to pay beside a coin (or a padlock, for one that
 * isn't on sale yet), and a few words: how to buy it, or what it's waiting for.
 */
function padCard(name: string, cost: number, kind: 'open' | 'locked', hint: string): { el: HTMLElement; hint: HTMLElement } {
  const el = document.createElement('div');
  el.className = kind === 'locked' ? 'pad-label pad-locked' : 'pad-label';
  const title = document.createElement('span');
  title.className = 'pad-name';
  title.textContent = name;
  const price = document.createElement('span');
  price.className = 'pad-price';
  price.innerHTML = icon(kind === 'locked' ? 'lock' : 'cash', 24);
  const amount = document.createElement('span');
  amount.className = 'pad-amount';
  amount.textContent = coins(cost);
  price.appendChild(amount);
  const words = document.createElement('span');
  words.className = 'pad-hint';
  words.textContent = hint;
  el.append(title, price, words);
  return { el, hint: words };
}

const COIN_SECONDS = 0.07;
/** GDD minute 10: the big tunnel pad is shown early, locked, as the next big goal (once the dryer exists). */
const PREVIEW = { pad: 'tunnel', after: 'dryer' };
const DRAIN_SOUND_SECONDS = 0.09;

interface ActivePad {
  def: PadDef;
  at: Point;
  model: PadModel;
  label: Label;
  price: HTMLElement;
}

/**
 * Unlock pads, shown one at a time in the GDD's order. Standing on the pad
 * drains cash into it; partial payments are kept (and saved). Bigger
 * buildings then go under construction for a while (`buildSeconds`), and
 * the next pad shows meanwhile.
 */
export class PadSystem {
  private current: ActivePad | null = null;
  private preview: { model: PadModel; label: Label } | null = null;
  /** The land for the next town, next in line but waiting on the town goals: shown locked, with the goals left. */
  private land: { model: PadModel; label: Label; goals: HTMLElement; shown: string } | null = null;
  private waitTimer = 0;
  private coinTimer = 0;
  private soundTimer = 0;

  constructor(
    private readonly scene: Scene,
    private readonly layout: TownLayout,
    private readonly tuning: Tuning['pads'],
    private readonly state: GameState,
    private readonly effects: Particles,
    private readonly sound: SoundManager,
    private readonly labels: WorldLabels,
    private readonly onBuilt: (id: string) => void,
    /** A paid-for pad went under construction. */
    private readonly onConstruction: (id: string) => void,
  ) {}

  /** The pad on show now, for the camera to keep in view. */
  get footprint(): Rect | null {
    if (!this.current) return null;
    const { x, z } = this.current.at;
    return { minX: x - 1.5, maxX: x + 1.5, minZ: z - 1.5, maxZ: z + 1.5 };
  }

  /** Name of the pad on show (for the finish-it-now offer). */
  get nextName(): string {
    return this.current?.def.name ?? '';
  }

  /** The price of the pad on show (null: none on show), for rush jobs' pay. */
  get nextCost(): number | null {
    return this.current?.def.cost ?? null;
  }

  /** The pad being paid for now, and what's still owed (for the tutorial hand). */
  get next(): { at: Point; owed: number } | null {
    if (!this.current) return null;
    return { at: this.current.at, owed: this.current.def.cost - (this.state.padPaid[this.current.def.id] ?? 0) };
  }

  /**
   * The next pad is out of reach but close: what's paid in plus the player's
   * cash covers at least `fraction` of its cost (the rewarded ad covers the rest).
   */
  nearlyAffordable(fraction: number): boolean {
    const next = this.next;
    if (!next || !this.current) return false;
    const short = next.owed - this.state.cash;
    return short > 0 && short <= this.current.def.cost * (1 - fraction);
  }

  /** Rewarded ad: the player's cash goes in, the ad covers what's left, and the pad is built. */
  finishNow(): void {
    const next = this.next;
    if (!next) return;
    this.state.cash = Math.max(0, this.state.cash - next.owed);
    this.build();
  }

  /** Next pad in order that isn't built (or being built) and has a place on this lot; the truck waits for the town goals. */
  private nextPad(): PadDef | undefined {
    const pad = town().pads.find((p) => !this.state.unlocked.includes(p.id) && !this.state.building[p.id] && this.layout.pads[p.id]);
    return pad?.afterGoals && !allGoalsDone(this.state) ? undefined : pad;
  }

  /** A building's construction is done: it opens, with the usual fanfare. */
  finishConstruction(id: string): void {
    const def = town().pads.find((pad) => pad.id === id);
    const at = this.layout.buildAt[id] ?? this.layout.pads[id];
    if (def && at && !this.state.unlocked.includes(id)) this.complete(def, at, false);
  }

  update(dt: number, player: Point): void {
    this.updatePreview(dt);
    this.updateLand(dt);
    if (!this.current) {
      this.waitTimer -= dt;
      // GDD 0:40: the first pad glows only after the first car's cash is collected.
      const firstPadWaits = this.state.unlocked.length === 1 && !this.state.flags.includes('collected');
      if (this.waitTimer <= 0 && !firstPadWaits) this.showNext();
      return;
    }
    const pad = this.current;
    const paid = this.state.padPaid[pad.def.id] ?? 0;
    const standing = Math.abs(player.x - pad.at.x) < this.tuning.radius && Math.abs(player.z - pad.at.z) < this.tuning.radius;
    pad.model.update(dt, standing);
    if (!standing) return;

    const amount = padDrain(pad.def.cost, paid, this.state.cash, dt, this.tuning);
    if (amount > 0) {
      this.state.cash -= amount;
      this.state.padPaid[pad.def.id] = paid + amount;
      this.refresh();
      this.feedback(dt, player, pad.at);
    }
    if (paid + amount >= pad.def.cost) this.build();
  }

  /** Shows the locked tunnel pad as a goal until it's the next one to buy. */
  private updatePreview(dt: number): void {
    const def = town().pads.find((p) => p.id === PREVIEW.pad);
    const at = this.layout.pads[PREVIEW.pad];
    const want =
      !!def &&
      !!at &&
      this.state.unlocked.includes(PREVIEW.after) &&
      !this.state.unlocked.includes(PREVIEW.pad) &&
      !this.state.building[PREVIEW.pad] &&
      this.current?.def.id !== PREVIEW.pad;
    if (want && !this.preview && def && at) {
      const model = new PadModel(2.3, 0x9aa3ad);
      model.group.position.set(at.x, 0, at.z);
      this.scene.add(model.group);
      const { el } = padCard(def.name, def.cost, 'locked', t('locked'));
      this.preview = { model, label: this.labels.add(el, new Vector3(at.x, 0.2, at.z + 1.6)) };
    } else if (!want && this.preview) {
      this.scene.remove(this.preview.model.group);
      this.preview.model.dispose();
      this.labels.remove(this.preview.label);
      this.preview = null;
    }
    this.preview?.model.update(dt, false);
  }

  /**
   * Everything else is built (or going up) and the land is next, but not every
   * town goal is reached: the land shows locked, saying how many goals are
   * reached and which comes next, so the player knows what's left to do.
   */
  private updateLand(dt: number): void {
    const next = town().pads.find((p) => !this.state.unlocked.includes(p.id) && !this.state.building[p.id] && this.layout.pads[p.id]);
    const at = next ? this.layout.pads[next.id] : undefined;
    const want = !this.current && !!next?.afterGoals && !!at && !allGoalsDone(this.state);
    if (want && !this.land && next && at) {
      const model = new PadModel(2.3, 0x9aa3ad);
      model.group.position.set(at.x, 0, at.z);
      this.scene.add(model.group);
      const { el, hint: goals } = padCard(next.name, next.cost, 'locked', '');
      this.land = { model, label: this.labels.add(el, new Vector3(at.x, 0.2, at.z + 1.6)), goals, shown: '' };
    } else if (!want && this.land) {
      this.scene.remove(this.land.model.group);
      this.land.model.dispose();
      this.labels.remove(this.land.label);
      this.land = null;
    }
    if (!this.land) return;
    this.land.model.update(dt, false);
    const summary = goalsSummary(this.state);
    const text = t('landLocked', { done: summary.done, total: summary.total, next: summary.next ? goalText(summary.next) : '' });
    if (text !== this.land.shown) {
      this.land.shown = text;
      this.land.goals.textContent = text;
    }
  }

  private showNext(): void {
    const def = this.nextPad();
    if (!def) return;
    const at = this.layout.pads[def.id]!;
    if (def.cost <= 0) {
      this.current = null;
      this.complete(def, at);
      return;
    }
    const refund = padRefund(def.cost, this.state.padPaid[def.id] ?? 0);
    if (refund > 0) {
      this.state.cash += refund;
      this.state.padPaid[def.id] = def.cost;
    }
    const model = new PadModel();
    model.group.position.set(at.x, 0, at.z);
    this.scene.add(model.group);
    const { el: price } = padCard(def.name, def.cost, 'open', t('padHop'));
    const label = this.labels.add(price, new Vector3(at.x, 0.2, at.z + 1.6));
    this.current = { def, at, model, label, price };
    this.refresh();
  }

  private refresh(): void {
    const pad = this.current;
    if (!pad) return;
    const paid = this.state.padPaid[pad.def.id] ?? 0;
    pad.model.setProgress(paid / pad.def.cost);
    pad.price.querySelector('.pad-amount')!.textContent = coins(pad.def.cost - paid);
  }

  private feedback(dt: number, player: Point, at: Point): void {
    this.coinTimer -= dt;
    if (this.coinTimer <= 0) {
      this.effects.fly('bill', new Vector3(player.x, 1.2, player.z), new Vector3(at.x, 0.1, at.z), 0.3);
      this.coinTimer = COIN_SECONDS;
    }
    this.soundTimer -= dt;
    if (this.soundTimer <= 0) {
      this.sound.play('chip');
      this.soundTimer = DRAIN_SOUND_SECONDS;
    }
  }

  private build(): void {
    const pad = this.current;
    if (!pad) return;
    this.scene.remove(pad.model.group);
    pad.model.dispose();
    this.labels.remove(pad.label);
    this.current = null;
    if (pad.def.buildSeconds) {
      delete this.state.padPaid[pad.def.id];
      // The Hard Hat: builds finish sooner (src/systems/perks.ts).
      startBuild(this.state, pad.def.id, pad.def.buildSeconds * (1 - perkHere(this.state, 'buildTime')), Date.now());
      this.sound.play('upgrade');
      this.waitTimer = this.tuning.revealDelay;
      this.onConstruction(pad.def.id);
      return;
    }
    this.complete(pad.def, pad.at);
  }

  private complete(def: PadDef, at: Point, revealNext = true): void {
    this.state.unlocked.push(def.id);
    delete this.state.padPaid[def.id];
    if (def.cost > 0) {
      this.effects.burst('sparkle', new Vector3(at.x, 0.5, at.z), 28, 6, 1.5);
      this.effects.burst('confetti', new Vector3(at.x, 1.2, at.z), 40, 7, 1.5);
      this.sound.play('build');
    }
    if (revealNext) this.waitTimer = this.tuning.revealDelay;
    this.onBuilt(def.id);
  }
}
