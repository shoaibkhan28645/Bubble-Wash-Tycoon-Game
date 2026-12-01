import { InstancedMesh, Object3D, Vector3, type Scene } from 'three';
import type { GameState } from '../core/gameState';
import { town, type TownLayout, type Point, type Tuning } from '../core/config';
import type { Particles } from '../render/effects/particles';
import type { SoundManager } from '../audio/sound';
import { blobShadow } from '../render/models/actors';
import { instancedToyMaterial } from '../render/models/build';
import { BUNDLE, bundleGeometry } from '../render/models/money';
import { boostHere, perkHere } from './perks';

const MAX_BILLS = 32;
const COLUMNS = [
  [-0.24, -0.15],
  [0.24, -0.15],
  [-0.24, 0.15],
  [0.24, 0.15],
] as const;


interface Pile {
  id: string;
  at: Point;
  mesh: InstancedMesh;
  shown: number;
}

/**
 * Physical cash piles. Washes drop money on a pile (capped until a cashier
 * is hired); walking over a pile vacuums it into the player's cash.
 */
export class CashSystem {
  private readonly piles = new Map<string, Pile>();
  private readonly dummy = new Object3D();
  /** Piles the hero has picked up (the Golden Mogul's lucky double counts them). */
  private pickups = 0;

  constructor(
    private readonly scene: Scene,
    private readonly layout: TownLayout,
    private readonly tuning: Tuning['cash'],
    private readonly state: GameState,
    private readonly effects: Particles,
    private readonly sound: SoundManager,
  ) {
    // Every pile is made now (hidden while empty), so its look is ready before the first cash lands on it.
    for (const id of new Set([...Object.keys(layout.piles), ...Object.keys(state.piles)])) this.refresh(this.pile(id));
  }

  /**
   * Adds pay to a pile. Until the cashier is hired a pile caps (GDD: 500) and
   * anything over is lost; after that there is no cap.
   */
  add(pileId: string, amount: number): void {
    // A whole set worn (and placed) together: everything in its town pays more (src/systems/perks.ts).
    amount = Math.round(amount * boostHere(this.state, 'setPay'));
    const current = this.state.piles[pileId] ?? 0;
    const cap = this.pileCap();
    this.state.piles[pileId] = Math.min(cap, current + amount);
    this.refresh(this.pile(pileId));
  }

  /** Past the cap, cash keeps piling up once someone minds the money: the cashier, or a pad that keeps a till (the farm's stand helper). */
  private unlimited(): boolean {
    return this.state.unlocked.includes('cashier') || town().pads.some((p) => p.effects.till && this.state.unlocked.includes(p.id));
  }

  /** What a pile holds at most: cash over it is lost (infinite once someone minds the money). */
  pileCap(): number {
    return this.unlimited() ? Number.POSITIVE_INFINITY : this.tuning.pileCap;
  }

  /** The pile holding the most cash, for the cashier to walk to, and how much it holds. */
  fullestPile(): { id: string; at: Point; cash: number } | null {
    let best: Pile | null = null;
    for (const pile of this.piles.values()) {
      if ((this.state.piles[pile.id] ?? 0) <= 0) continue;
      if (!best || (this.state.piles[pile.id] ?? 0) > (this.state.piles[best.id] ?? 0)) best = pile;
    }
    return best && { id: best.id, at: best.at, cash: this.state.piles[best.id] ?? 0 };
  }

  /**
   * Vacuums up any pile within reach of `collector` into the player's cash. True if anything was collected.
   * The hero (`byHero`) reaches further, and gets more for it, with some of the shop's perks (src/systems/perks.ts).
   */
  update(collector: Point, byHero = false): boolean {
    let collected = false;
    const reach = byHero ? Math.max(this.tuning.collectRadius + perkHere(this.state, 'reach'), perkHere(this.state, 'magnet')) : this.tuning.collectRadius;
    for (const pile of this.piles.values()) {
      let amount = this.state.piles[pile.id] ?? 0;
      if (amount <= 0) continue;
      if (Math.hypot(collector.x - pile.at.x, collector.z - pile.at.z) > reach) continue;
      collected = true;
      if (byHero) {
        amount = Math.round(amount * (1 + perkHere(this.state, 'pickupValue')));
        // Every so many piles picked up, one is doubled (0.1: every 10th).
        const lucky = perkHere(this.state, 'tenthDouble');
        this.pickups++;
        if (lucky > 0 && this.pickups % Math.max(2, Math.round(1 / lucky)) === 0) {
          amount *= 2;
          this.effects.burst('confetti', new Vector3(collector.x, 1.6, collector.z), 18, 3, 0.5);
        }
      }
      this.state.cash += amount;
      delete this.state.piles[pile.id];
      const from = new Vector3(pile.at.x, 0.4, pile.at.z);
      const to = new Vector3(collector.x, 1.2, collector.z);
      for (let i = 0; i < Math.min(8, pile.shown); i++) {
        from.y = 0.2 + i * 0.1;
        this.effects.fly('bill', from, to, 0.25 + i * 0.03);
      }
      this.sound.play('coins');
      this.refresh(pile);
    }
    return collected;
  }

  private pile(id: string): Pile {
    let pile = this.piles.get(id);
    if (pile) return pile;
    const at = this.layout.piles[id] ?? { x: 0, z: 0 };
    const mesh = new InstancedMesh(bundleGeometry(), instancedToyMaterial, MAX_BILLS);
    mesh.position.set(at.x, 0, at.z);
    mesh.count = 0;
    mesh.add(blobShadow(1.3, 1));
    mesh.name = 'cash';
    this.scene.add(mesh);
    pile = { id, at, mesh, shown: 0 };
    this.piles.set(id, pile);
    return pile;
  }

  private refresh(pile: Pile): void {
    const amount = this.state.piles[pile.id] ?? 0;
    // A full stack at the cap; past it (cashier hired) the stack just stays full.
    const bills = amount <= 0 ? 0 : Math.min(MAX_BILLS, Math.max(1, Math.ceil((amount / this.tuning.pileCap) * MAX_BILLS)));
    for (let i = pile.shown; i < bills; i++) {
      const [x, z] = COLUMNS[i % COLUMNS.length]!;
      this.dummy.position.set(x, BUNDLE.height / 2 + Math.floor(i / COLUMNS.length) * (BUNDLE.height + 0.014), z);
      this.dummy.rotation.set(0, Math.sin(i * 12.9898) * 0.25, 0);
      this.dummy.updateMatrix();
      pile.mesh.setMatrixAt(i, this.dummy.matrix);
    }
    if (bills !== pile.shown) pile.mesh.boundingSphere = null; // grown or emptied: worked out again when next drawn
    pile.mesh.count = bills;
    pile.mesh.instanceMatrix.needsUpdate = true;
    // An empty pile isn't drawn at all (an instanced mesh with no bills still costs a draw).
    pile.mesh.visible = bills > 0;
    pile.mesh.children[0]!.visible = bills > 0;
    pile.shown = bills;
  }
}
