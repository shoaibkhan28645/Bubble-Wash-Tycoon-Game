// The only file that talks to the platform: YouTube (`ytgame`), or Playgama
// Bridge in the Playgama build. Everything else uses these typed functions,
// which never throw. Outside both a dev fallback is used.
import { createDevPlatform } from './devPlatform';
import { PLAYGAMA, bridgeBackend, initBridge } from './playgama';
import { TESTER } from './tester';
import type { DevControls, PlatformBackend } from './types';

const LOAD_ATTEMPTS = 3;
const LOAD_RETRY_MS = 500;
/** Our own save target; YouTube's hard limit is 3 MiB. */
const SAVE_WARN_BYTES = 50 * 1024;

const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

function youtubeBackend(yt: typeof ytgame): PlatformBackend {
  return {
    firstFrameReady: () => yt.game.firstFrameReady(),
    gameReady: () => yt.game.gameReady(),
    loadData: () => yt.game.loadData(),
    saveData: (data) => yt.game.saveData(data),
    isAudioEnabled: () => yt.system.isAudioEnabled(),
    onAudioEnabledChange: (callback) => void yt.system.onAudioEnabledChange(callback),
    onPause: (callback) => void yt.system.onPause(callback),
    onResume: (callback) => void yt.system.onResume(callback),
    getLanguage: () => yt.system.getLanguage(),
    rewardedSupported: () => true,
    muteButton: () => false,
    requestRewardedAd: (rewardId) => yt.ads.requestRewardedAd(rewardId),
    requestInterstitialAd: () => yt.ads.requestInterstitialAd(),
    sendScore: (value) => yt.engagement.sendScore({ value }),
    logError: () => yt.health.logError(),
    logWarning: () => yt.health.logWarning(),
  };
}

// The tester build always uses the stand-in: on itch.io the game runs inside a frame, YouTube's SDK takes any
// frame for YouTube, and loadData then waits for a YouTube that isn't there (the build leaves the SDK out too).
// (No window in the unit tests: they get the stand-in.)
const sdk = !TESTER && !PLAYGAMA && typeof window !== 'undefined' && window.ytgame?.IN_PLAYABLES_ENV ? window.ytgame : undefined;
// The Playgama build: Bridge's script is the page's first, so it's there whenever this runs.
const bridge = PLAYGAMA ? window.bridge : undefined;
const dev = sdk || bridge ? null : createDevPlatform();
const backend: PlatformBackend = sdk ? youtubeBackend(sdk) : bridge ? bridgeBackend(bridge) : dev!.backend;

/** True inside YouTube (including the Playables Test Suite). */
export const inYouTube = sdk !== undefined;
/** Fake pause/mute controls for the debug overlay; null on a real platform. */
export const devControls: DevControls | null = dev?.controls ?? null;

/**
 * Gets the platform ready: Playgama Bridge must finish starting before the game
 * loads anything or calls it (its Required step 2). Call first. Never throws.
 */
export async function init(): Promise<void> {
  // Slow to start (or failed): the game loads anyway, and uses Bridge once it's up (src/platform/playgama.ts).
  if (bridge && !(await initBridge(bridge))) logError(new Error('Playgama Bridge not started after 10 s; carrying on'));
}

export function logError(error: unknown): void {
  console.error(error);
  try {
    backend.logError();
  } catch {
    // Reporting must never cause another error.
  }
}

export function logWarning(message: unknown): void {
  console.warn(message);
  try {
    backend.logWarning();
  } catch {
    // As above.
  }
}

/** Report uncaught errors to YouTube's health dashboard. */
export function installErrorReporting(): void {
  window.addEventListener('error', (event) => logError(event.error ?? event.message));
  window.addEventListener('unhandledrejection', (event) => logError(event.reason));
}

export function firstFrameReady(): void {
  try {
    backend.firstFrameReady();
  } catch (error) {
    logError(error);
  }
}

export function gameReady(): void {
  try {
    backend.gameReady();
  } catch (error) {
    logError(error);
  }
}

/**
 * The saved string ("" for a new player), or null if loading kept failing.
 * On null the game must not save this session, or it would overwrite real progress.
 */
export async function loadData(): Promise<string | null> {
  for (let attempt = 1; attempt <= LOAD_ATTEMPTS; attempt++) {
    try {
      return await backend.loadData();
    } catch (error) {
      logWarning(error);
      if (attempt < LOAD_ATTEMPTS) await wait(LOAD_RETRY_MS * attempt);
    }
  }
  logError(new Error('loadData failed; saving disabled this session'));
  return null;
}

/** Resolves true when the save was accepted. */
export async function saveData(data: string): Promise<boolean> {
  if (data.length > SAVE_WARN_BYTES) logWarning(`Save is ${data.length} bytes`);
  try {
    await backend.saveData(data);
    return true;
  } catch (error) {
    logError(error);
    return false;
  }
}

export function isAudioEnabled(): boolean {
  try {
    return backend.isAudioEnabled();
  } catch (error) {
    logError(error);
    return true;
  }
}

export function onAudioEnabledChange(callback: (enabled: boolean) => void): void {
  backend.onAudioEnabledChange(callback);
}

export function onPause(callback: () => void): void {
  backend.onPause(callback);
}

export function onResume(callback: () => void): void {
  backend.onResume(callback);
}

/** BCP-47 tag from YouTube; "en" if unavailable. */
export async function getLanguage(): Promise<string> {
  try {
    return (await backend.getLanguage()) || 'en';
  } catch (error) {
    logWarning(error);
    return 'en';
  }
}

/** Rewarded ads can be shown here; when not, every "watch an ad" button is hidden (gems still work). */
export function rewardedAdsAvailable(): boolean {
  try {
    return backend.rewardedSupported();
  } catch {
    return false;
  }
}

/** The game shows its own mute button (the Playgama build, off YouTube). */
export function showsMuteButton(): boolean {
  try {
    return backend.muteButton();
  } catch {
    return false;
  }
}

/** Only call from a clearly labelled button the player tapped. Resolves true if earned. */
export async function requestRewardedAd(rewardId: string): Promise<boolean> {
  try {
    return await backend.requestRewardedAd(rewardId);
  } catch (error) {
    logWarning(error);
    return false;
  }
}

/**
 * Sends the game's one score (the best net worth). It must be the best
 * score kept in the save; anything else is ignored here.
 */
export async function sendScore(value: number): Promise<void> {
  const score = Math.floor(value);
  if (!(score >= 0) || score > Number.MAX_SAFE_INTEGER) return;
  try {
    await backend.sendScore(score);
  } catch (error) {
    logWarning(error);
  }
}

/** Tells the platform's stats about a step the player reached (src/systems/progress.ts). */
export function trackEvent(name: string, data: Record<string, string | number>): void {
  try {
    backend.trackEvent?.(name, data);
  } catch (error) {
    logWarning(error);
  }
}

/** The platform spaces interstitials itself too (Playgama Bridge): src/systems/ads.ts applies lighter limits on top. */
export function timesInterstitials(): boolean {
  try {
    return backend.timesInterstitials?.() ?? false;
  } catch {
    return false;
  }
}

/** Only call between two different screens, never during play. False when the platform showed nothing. */
export async function requestInterstitialAd(): Promise<boolean | void> {
  try {
    return await backend.requestInterstitialAd();
  } catch (error) {
    logWarning(error);
    return false;
  }
}
