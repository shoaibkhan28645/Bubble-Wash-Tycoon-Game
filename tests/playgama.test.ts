import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { SAVE_KEY, bridgeBackend, initBridge } from '../src/platform/playgama';
import { Ads } from '../src/systems/ads';

/** A stand-in for Playgama Bridge: just what the game uses, with its events. */
function fakeBridge(opts: { platform?: string; rewarded?: boolean; interstitial?: boolean } = {}) {
  const listeners = new Map<string, Set<(...args: unknown[]) => void>>();
  const emitter = {
    on: (name: string, cb: (...args: unknown[]) => void) => void (listeners.get(name) ?? listeners.set(name, new Set()).get(name)!).add(cb),
    off: (name: string, cb: (...args: unknown[]) => void) => void listeners.get(name)?.delete(cb),
  };
  const emit = (name: string, ...args: unknown[]) => listeners.get(name)?.forEach((cb) => cb(...args));
  const store = new Map<string, unknown>();
  const calls: string[] = [];
  const bridge = {
    EVENT_NAME: { AUDIO_STATE_CHANGED: 'audio', PAUSE_STATE_CHANGED: 'pause', REWARDED_STATE_CHANGED: 'rewarded', INTERSTITIAL_STATE_CHANGED: 'interstitial' },
    PLATFORM_ID: { YOUTUBE: 'youtube' },
    platform: { ...emitter, id: opts.platform ?? 'playgama', language: 'en', isAudioEnabled: true, isPaused: false, sendMessage: async (m: string) => void calls.push(m) },
    storage: {
      get: async (keys: string[], tryParseJson: boolean) => {
        calls.push(`get:${String(tryParseJson)}`);
        return keys.map((k) => store.get(k) ?? null);
      },
      set: async (keys: string[], values: unknown[]) => keys.forEach((k, i) => store.set(k, values[i])),
    },
    advertisement: {
      ...emitter,
      isRewardedSupported: opts.rewarded ?? true,
      isInterstitialSupported: opts.interstitial ?? true,
      showRewarded: (placement: string) => void calls.push(`rewarded:${placement}`),
      showInterstitial: () => void calls.push('interstitial'),
    },
  };
  return { bridge, emit, store, calls };
}

type Bridge = Parameters<typeof bridgeBackend>[0];

describe('the Playgama Bridge backend', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('keeps the save as one string under one key, never parsed by Bridge', async () => {
    const { bridge, store, calls } = fakeBridge();
    const backend = bridgeBackend(bridge as unknown as Bridge);
    expect(await backend.loadData()).toBe('');
    const save = JSON.stringify({ version: 16, cash: 42 });
    await backend.saveData(save);
    expect(store.get(SAVE_KEY)).toBe(save);
    expect(await backend.loadData()).toBe(save);
    expect(calls).toContain('get:false');
  });

  it("tells the platform the game's ready (game_ready)", () => {
    const { bridge, calls } = fakeBridge();
    bridgeBackend(bridge as unknown as Bridge).gameReady();
    expect(calls).toContain('game_ready');
  });

  it("follows Bridge's pause and sound", () => {
    const { bridge, emit } = fakeBridge();
    const backend = bridgeBackend(bridge as unknown as Bridge);
    const seen: string[] = [];
    backend.onPause(() => seen.push('pause'));
    backend.onResume(() => seen.push('resume'));
    backend.onAudioEnabledChange((on) => seen.push(on ? 'sound on' : 'sound off'));
    emit('pause', true);
    emit('audio', false);
    emit('pause', false);
    emit('audio', true);
    expect(seen).toEqual(['pause', 'sound off', 'resume', 'sound on']);
  });

  it("rewards only when the ad says it's earned, not for closing it", async () => {
    const { bridge, emit } = fakeBridge();
    const backend = bridgeBackend(bridge as unknown as Bridge);
    const skipped = backend.requestRewardedAd('speed-boost');
    emit('rewarded', 'opened');
    emit('rewarded', 'closed');
    expect(await skipped).toBe(false);
    const watched = backend.requestRewardedAd('speed-boost');
    emit('rewarded', 'opened');
    emit('rewarded', 'rewarded');
    emit('rewarded', 'closed');
    expect(await watched).toBe(true);
    const failed = backend.requestRewardedAd('gems');
    emit('rewarded', 'failed');
    expect(await failed).toBe(false);
  });

  it('has no rewarded ads (and hides their buttons) where Bridge has none', async () => {
    const { bridge, calls } = fakeBridge({ rewarded: false });
    const backend = bridgeBackend(bridge as unknown as Bridge);
    expect(backend.rewardedSupported()).toBe(false);
    expect(await backend.requestRewardedAd('gems')).toBe(false);
    expect(calls.some((c) => c.startsWith('rewarded:'))).toBe(false);
  });

  it('waits for an interstitial that opens, and carries on when Bridge skips one', async () => {
    const { bridge, emit } = fakeBridge();
    const backend = bridgeBackend(bridge as unknown as Bridge);
    let done = false;
    const shown = backend.requestInterstitialAd().then((played) => ((done = true), played));
    emit('interstitial', 'opened');
    await vi.advanceTimersByTimeAsync(5000);
    expect(done).toBe(false);
    emit('interstitial', 'closed');
    await expect(shown).resolves.toBe(true);
    // Too soon after the last: Bridge shows nothing, and the game doesn't wait for it (nor count it as shown).
    const skipped = backend.requestInterstitialAd();
    await vi.advanceTimersByTimeAsync(2000);
    await expect(skipped).resolves.toBe(false);
  });

  it('shows its own mute button on Playgama, not on YouTube', () => {
    expect(bridgeBackend(fakeBridge().bridge as unknown as Bridge).muteButton()).toBe(true);
    expect(bridgeBackend(fakeBridge({ platform: 'youtube' }).bridge as unknown as Bridge).muteButton()).toBe(false);
  });

  it('asks Bridge for interstitials within the game\'s lighter limits: after the first helper, three minutes apart', async () => {
    const backend = bridgeBackend(fakeBridge().bridge as unknown as Bridge);
    expect(backend.timesInterstitials?.()).toBe(true);
    let now = 0;
    let hired = false;
    let plays = true;
    const asked: number[] = [];
    const ads = new Ads(
      { requestRewardedAd: async () => true, requestInterstitialAd: async () => (asked.push(now), plays), timesInterstitials: () => true },
      () => 0,
      () => now,
      () => hired,
    );
    // A new player's first card (the till, 18 seconds in on 1.4.3): no ad before the first helper.
    now = 18_000;
    await ads.betweenScreens();
    expect(asked).toEqual([]);
    // The crew card, under a minute in: the first one.
    hired = true;
    now = 50_000;
    await ads.betweenScreens();
    expect(asked).toEqual([50_000]);
    // Then none for three minutes, however many cards close.
    now = 50_000 + 179_000;
    await ads.betweenScreens();
    expect(asked).toEqual([50_000]);
    now = 50_000 + 180_000;
    plays = false;
    await ads.betweenScreens();
    // Bridge skipped that one (its own gap): the next pause may ask again.
    now += 1000;
    plays = true;
    await ads.betweenScreens();
    expect(asked).toEqual([50_000, 230_000, 231_000]);
  });

  it('carries on without a slow Bridge, then sends game_ready once it starts', async () => {
    const { bridge, calls } = fakeBridge();
    let start: () => void = () => {};
    (bridge as unknown as { initialize: () => Promise<void> }).initialize = () => new Promise<void>((resolve) => (start = resolve));
    const b = bridge as unknown as Bridge;
    const ready = initBridge(b);
    await vi.advanceTimersByTimeAsync(10_000);
    await expect(ready).resolves.toBe(false);
    const backend = bridgeBackend(b);
    backend.gameReady();
    expect(calls).not.toContain('game_ready');
    // The save waits a little longer for it, and is read once it's up.
    const save = backend.loadData();
    await vi.advanceTimersByTimeAsync(3000);
    start();
    await expect(save).resolves.toBe('');
    expect(calls).toContain('game_ready');
  });

  it('reads no save from a Bridge that never starts (the session then saves nothing, rather than lose one)', async () => {
    const { bridge, calls } = fakeBridge();
    (bridge as unknown as { initialize: () => Promise<void> }).initialize = () => new Promise<void>(() => {});
    const b = bridge as unknown as Bridge;
    void initBridge(b);
    await vi.advanceTimersByTimeAsync(10_000);
    const save = bridgeBackend(b).loadData();
    const failed = expect(save).rejects.toThrow('Bridge not started');
    await vi.advanceTimersByTimeAsync(10_000);
    await failed;
    expect(calls.some((c) => c.startsWith('get:'))).toBe(false);
  });

  it('sends progress steps to Playgama as custom events', () => {
    const { bridge } = fakeBridge();
    const sent: unknown[] = [];
    (bridge as unknown as { analytics: unknown }).analytics = { send: (name: string, data: unknown) => sent.push([name, data]) };
    bridgeBackend(bridge as unknown as Bridge).trackEvent?.('progression_completed', { step_id: 'first_wash', step_index: 1 });
    expect(sent).toEqual([['progression_completed', { step_id: 'first_wash', step_index: 1 }]]);
  });
});
