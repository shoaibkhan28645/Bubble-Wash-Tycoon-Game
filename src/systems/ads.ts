// YouTube ads (GDD "Monetization", Tech Guide "Ads"): rewarded ads only when
// the player taps a clearly labelled button, never needed to progress;
// interstitials only between two screens, and rarely.
import { ADS } from '../core/config';

export interface AdBackend {
  requestRewardedAd(rewardId: string): Promise<boolean>;
  /** False when the platform showed nothing (too soon after its own last ad); true or nothing when one played. */
  requestInterstitialAd(): Promise<boolean | void>;
  /** The platform spaces interstitials itself too (Playgama Bridge): the game's lighter limits then apply on top. */
  timesInterstitials?(): boolean;
}

/**
 * The game's own interstitial limits: may one play now? At most one every three minutes counting any ad (rewarded
 * ones included), and never as a session starts.
 * - Where the platform spaces interstitials itself too (Playgama Bridge, by the portal's own rules), lighter limits
 *   on top of its: none before the first helper is hired (under a minute in), none in a session's first half
 *   minute. With Bridge alone, live stats showed the first ad 18 seconds in, before the first helper, where most
 *   players leave, and one player shown 34 in a session.
 * - Elsewhere (YouTube's own SDK) the game's are the only limits: never in a new player's first five minutes, and a
 *   minute's grace as a session starts (YouTube has just shown its own ad).
 */
export function interstitialAllowed(
  nowMs: number,
  lastAdMs: number,
  sessionStartMs: number,
  playSeconds: number,
  platform: { timesInterstitials: boolean; firstHelperHired: boolean } = { timesInterstitials: false, firstHelperHired: true },
): boolean {
  const rules = platform.timesInterstitials ? ADS.interstitialWithPlatform : ADS.interstitial;
  if (platform.timesInterstitials ? !platform.firstHelperHired : playSeconds < ADS.interstitial.newPlayerSeconds) return false;
  if (nowMs - sessionStartMs < rules.sessionGraceSeconds * 1000) return false;
  return nowMs - lastAdMs >= rules.minGapSeconds * 1000;
}

/** One ad at a time, and the bookkeeping for the interstitial limits. */
export class Ads {
  private lastAdMs = Number.NEGATIVE_INFINITY;
  private readonly sessionStartMs: number;
  private showing = false;

  constructor(
    private readonly backend: AdBackend,
    private readonly playSeconds: () => number,
    private readonly now: () => number = () => Date.now(),
    /** The player has hired their first helper (src/systems/guide.ts). */
    private readonly firstHelperHired: () => boolean = () => true,
  ) {
    this.sessionStartMs = now();
  }

  /** An ad is playing (buttons stay disabled meanwhile). */
  get busy(): boolean {
    return this.showing;
  }

  /** Plays a rewarded ad; true only if the player watched it to the end. */
  async rewarded(rewardId: string): Promise<boolean> {
    if (this.showing) return false;
    this.showing = true;
    try {
      return await this.backend.requestRewardedAd(rewardId);
    } finally {
      this.showing = false;
      this.lastAdMs = this.now();
    }
  }

  /**
   * Call when moving between two screens (a natural pause): an interstitial, if the game's limits allow one (and,
   * on Playgama, Bridge's own). Only an ad that played starts the gap to the next: one the platform skipped
   * doesn't, so the next pause can ask again.
   */
  async betweenScreens(): Promise<void> {
    if (this.showing) return;
    const platform = { timesInterstitials: this.backend.timesInterstitials?.() ?? false, firstHelperHired: this.firstHelperHired() };
    if (!interstitialAllowed(this.now(), this.lastAdMs, this.sessionStartMs, this.playSeconds(), platform)) return;
    this.showing = true;
    try {
      const shown = await this.backend.requestInterstitialAd();
      if (shown !== false) this.lastAdMs = this.now();
    } finally {
      this.showing = false;
    }
  }
}
