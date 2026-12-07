/** The raw platform calls (YouTube's, Playgama Bridge's, or the stand-in's); youtube.ts wraps them with safe, typed functions. */
export interface PlatformBackend {
  firstFrameReady(): void;
  gameReady(): void;
  loadData(): Promise<string>;
  saveData(data: string): Promise<void>;
  isAudioEnabled(): boolean;
  onAudioEnabledChange(callback: (enabled: boolean) => void): void;
  onPause(callback: () => void): void;
  onResume(callback: () => void): void;
  getLanguage(): Promise<string>;
  /** Rewarded ads can be shown here (else the game hides every "watch an ad" button). */
  rewardedSupported(): boolean;
  requestRewardedAd(rewardId: string): Promise<boolean>;
  /** Resolves false when the platform showed nothing (too soon after its last ad); true or nothing when one played. */
  requestInterstitialAd(): Promise<boolean | void>;
  /** The platform spaces interstitials itself too (Bridge): the game's lighter limits apply on top of its own. */
  timesInterstitials?(): boolean;
  /** A progress step for the platform's stats (Playgama's telemetry); platforms without stats leave it out. */
  trackEvent?(name: string, data: Record<string, string | number>): void;
  /** The game shows its own mute button (Playgama asks for one; YouTube asks for none). */
  muteButton(): boolean;
  /** A whole number, at most Number.MAX_SAFE_INTEGER; YouTube shows the highest sent. */
  sendScore(value: number): Promise<void>;
  logError(): void;
  logWarning(): void;
}

/** Buttons for the ?debug overlay to fake what YouTube does. Null inside YouTube. */
export interface DevControls {
  pause(): void;
  resume(): void;
  isPaused(): boolean;
  setAudioEnabled(enabled: boolean): void;
  isAudioEnabled(): boolean;
  clearSave(): void;
}
