// The Playgama build (`npm run zip:playgama`, Vite's `playgama` mode): the game
// talks to the Playgama Bridge SDK (wiki.playgama.com/playgama/bridge-sdk), which
// runs it on Playgama, its partner sites and YouTube Playables. Bridge's script is
// the first one in the page (the build puts it there), so `window.bridge` is
// there before any game code; it must finish initialising before the game loads
// anything (Required step 2), which boot() waits for.
// PLAYGAMA is a constant Vite fixes at build time, so no other build has any of this.
import type {} from '@playgama/bridge/global';
import type { PlatformBackend } from './types';

export const PLAYGAMA = import.meta.env.MODE === 'playgama';

/** The one storage key: the whole save, as the JSON string the game already writes. */
export const SAVE_KEY = 'main-street-tycoon-save';

/** An interstitial Bridge doesn't start within this long was skipped (too soon after the last: Bridge decides). */
const INTERSTITIAL_START_MS = 1500;
/** After a reward's earned, the ad should close; if it never says so, the game carries on anyway. */
const REWARDED_CLOSE_MS = 30_000;
/** Bridge slower than this to start: the game starts loading anyway, and uses Bridge once it's up. */
const INIT_TIMEOUT_MS = 10_000;
/** Reading the save waits this much longer for a slow Bridge (else the session can't save, rather than lose one). */
const LOAD_WAIT_MS = 10_000;

type Bridge = NonNullable<typeof window.bridge>;

/**
 * Each Bridge still starting, and whether it started in the end. Live stats: about one player in fifty had Bridge
 * take over ten seconds; the game gave up on it for good then, and they played with no save and no ads.
 */
const starting = new WeakMap<Bridge, Promise<boolean>>();

/**
 * Starts Bridge; true once it's ready, false if it failed or is still starting after INIT_TIMEOUT_MS (then it
 * goes on starting: what needs it waits, below). Never throws.
 */
export async function initBridge(b: Bridge, timeoutMs = INIT_TIMEOUT_MS): Promise<boolean> {
  const started = Promise.resolve()
    .then(() => b.initialize())
    .then(
      () => true,
      (error: unknown) => {
        console.error(error);
        return false;
      },
    );
  starting.set(b, started);
  void started.then(() => starting.delete(b));
  return Promise.race([started, new Promise<boolean>((resolve) => setTimeout(() => resolve(false), timeoutMs))]);
}

/** Bridge has started (or was never asked to start here): true. Still starting: false, for up to `ms`. */
function startedWithin(b: Bridge, ms: number): Promise<boolean> {
  const pending = starting.get(b);
  if (!pending) return Promise.resolve(true);
  return Promise.race([pending, new Promise<boolean>((resolve) => setTimeout(() => resolve(false), ms))]);
}

export function bridgeBackend(b: Bridge): PlatformBackend {
  const { EVENT_NAME } = b;
  return {
    // Bridge's own loading screen is off (playgama-bridge-config.json); the game shows its own.
    firstFrameReady: () => {},
    // Sent once Bridge is up, if it's starting late (Playgama counts a play only from game_ready).
    gameReady: () => {
      const pending = starting.get(b);
      if (pending) void pending.then((ok) => ok && b.platform.sendMessage('game_ready'));
      else void b.platform.sendMessage('game_ready');
    },
    loadData: async () => {
      // A Bridge starting late gets a little longer: the save is read once, before anything else.
      if (!(await startedWithin(b, LOAD_WAIT_MS))) throw new Error('Bridge not started: save not read');
      // The save is a JSON string: kept as it is (Bridge would otherwise parse it).
      const [value] = (await b.storage.get([SAVE_KEY], false)) as unknown[];
      return typeof value === 'string' ? value : '';
    },
    saveData: (data) => b.storage.set([SAVE_KEY], [data]),
    isAudioEnabled: () => b.platform.isAudioEnabled,
    onAudioEnabledChange: (callback) => b.platform.on(EVENT_NAME.AUDIO_STATE_CHANGED, (enabled: boolean) => callback(enabled)),
    // Bridge pauses the game for a hidden tab, an ad, or the platform's own reasons.
    onPause: (callback) => {
      b.platform.on(EVENT_NAME.PAUSE_STATE_CHANGED, (paused: boolean) => paused && callback());
      if (b.platform.isPaused) callback();
    },
    onResume: (callback) => b.platform.on(EVENT_NAME.PAUSE_STATE_CHANGED, (paused: boolean) => !paused && callback()),
    getLanguage: async () => b.platform.language,
    rewardedSupported: () => b.advertisement.isRewardedSupported,
    // A reward only once the ad says it's earned ('rewarded'), never just for closing it.
    requestRewardedAd: (placement) =>
      new Promise<boolean>((resolve) => {
        const ads = b.advertisement;
        if (!ads.isRewardedSupported) {
          resolve(false);
          return;
        }
        let earned = false;
        let timer: ReturnType<typeof setTimeout> | undefined;
        const finish = (): void => {
          ads.off(EVENT_NAME.REWARDED_STATE_CHANGED, onState);
          clearTimeout(timer);
          resolve(earned);
        };
        const onState = (state: string): void => {
          if (state === 'rewarded') {
            earned = true;
            timer = setTimeout(finish, REWARDED_CLOSE_MS);
          } else if (state === 'closed' || state === 'failed') finish();
        };
        ads.on(EVENT_NAME.REWARDED_STATE_CHANGED, onState);
        ads.showRewarded(placement);
      }),
    // Bridge spaces interstitials too (its delay after game_ready and gap between ads, or the Playgama portal's own
    // rules): the game asks at natural pauses within its own lighter limits (src/systems/ads.ts), and Bridge decides.
    timesInterstitials: () => true,
    // Resolves true if one played, false if Bridge showed nothing (too soon after its last, or none here).
    requestInterstitialAd: () =>
      new Promise<boolean>((resolve) => {
        const ads = b.advertisement;
        if (!ads.isInterstitialSupported) {
          resolve(false);
          return;
        }
        let started = false;
        const finish = (): void => {
          ads.off(EVENT_NAME.INTERSTITIAL_STATE_CHANGED, onState);
          resolve(started);
        };
        const onState = (state: string): void => {
          if (state === 'loading' || state === 'opened') started = true;
          else if (state === 'closed' || state === 'failed') finish();
        };
        ads.on(EVENT_NAME.INTERSTITIAL_STATE_CHANGED, onState);
        ads.showInterstitial();
        setTimeout(() => !started && finish(), INTERSTITIAL_START_MS);
      }),
    // Playgama's stats (its telemetry): the steps a player reaches, as custom events.
    trackEvent: (name, data) => b.analytics.send(name, data),
    // Playgama asks for a mute button in the game (3.3.3); YouTube asks for none (it has its own).
    muteButton: () => b.platform.id !== b.PLATFORM_ID.YOUTUBE,
    // Bridge has no score or health reports the game uses.
    sendScore: async () => {},
    logError: () => {},
    logWarning: () => {},
  };
}
