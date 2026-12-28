# Main Street Tycoon for Android (Godot 4.7)

The Android version of the web game in the folder above. The web game stays the source of the data, models, sounds
and fonts; this project copies them in and reuses them. The plan is in the "Godot Android port strategy" doc.

## Build

Needs Godot 4.7.2 with its export templates, the Android SDK (platform 36, build-tools 36.1.0) and Java 17 or newer.

```sh
npm run dev                  # the web game, for the next step (in another terminal)
npm run godot:scene          # exports the Roadside lot (code-built scenery) to godot/exported/
npm run godot:wardrobe       # exports the Bubble Shop's hats and decorations, and their tile pictures, beside it
npm run godot:sync           # copies data, models, sounds and fonts into godot/, ready for Godot
npm run godot:apk            # exports godot/build/main-street-tycoon.apk, then plays what was packed to check nothing's missing
```

Set `GODOT` to Godot's program if it isn't on the path. Signing keys are never committed: export with `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD` set.

## What the sync step fixes for Godot

- Models are unpacked from meshopt and their vertices written as plain floats: Godot 4.7 reads neither meshopt nor
  KHR_mesh_quantization.
- Vertex colours are written sRGB-encoded: the Compatibility renderer decodes vertex colours as sRGB.
- Each file is marked once done, so running the sync again never changes it twice.

## Matching the web game's look

The light scales in `scripts/scene/look.gd` were measured by rendering the same view in both versions (Godot renders
here with `xvfb-run`). To watch the game play itself and save the screen at set seconds:

```sh
xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 405x720 --fixed-fps 30 -- --autopilot --shots=/tmp/shots:5,30,90
```

These runs (and `-- --phone-test`, and `-- --fresh`) play a new game and save nothing; a plain run plays the saved
game. `-- --density=2.75` draws the 3D picture at the share a 440 dpi phone gets (55%), `-- --profile` adds each slow
frame's parts to the log, and `-- --phone-test` runs the phone test from the start (on a phone: Settings, Phone
test). It plays itself for 2 minutes, changing one thing every 10 s (hard shadows, no shadows, cars driving every
frame, no smoothing, one pixel a point, no cars, no people, no words on screen, no sparks, no 3D at all), and logs how
fast each part ran (frames a second, the slowest frame, the scripts', rules' and drawing's milliseconds, the draw calls) and how
much memory it took, as the system counts it (`MemoryProbe`: Godot can't open /proc on Android, so `cat` reads it).

The rules step at the start of each frame on the main thread. (On a thread of their own, tried up to 0.2.9, an Adreno
618 phone took anywhere from 4 to 14 ms a step for the same work, the thread seemingly kept on the slow cores, while
the main thread's work stayed steady.) At 60 frames a second each car drives every other frame, both frames' time at
once, half the cars one frame and half the next, as with the rules at 30 steps a second (the tests' rate); the car
views draw them on in between. A car asks the road rules whether to wait, and how far it may drive, every other time
it drives.

## Saves

The save is `user://save.json` (on a phone, the app's own files), in the web game's format, version 17
(`scripts/rules/save_format.gd`, from `src/core/migrate.ts`): a save reads the same in both, and a broken field goes
back to a new game's while the rest are kept. `SaveStore` (`scripts/scene/save_store.gd`) saves every 30 s of play,
whenever the rules ask (a pad built or begun, a milestone), when the game is put away and when it closes, each time to
`save.json.part` first and then renamed over the old save, so a save cut off half way leaves the last one whole. A file
that isn't a save is moved to `save.unreadable.json` and a new game begun; a save from before version 17, or a file
that won't open, is never written over (the game plays without saving).

Offline earnings (`scripts/rules/offline.gd`, from `src/systems/offline.ts`) are paid at start for the time since the
last save, and when the game comes back after 2 minutes or more in the background (Android often keeps it open), then
saved at once so they're never paid twice. The game log notes each save and how long it took.

## The four towns

Each town is a set of rules (`TownRules`: `RoadsideRules`, `FarmRules`, `ParkRules`, `AirportRules`), which know nothing
of the drawing, and a view (`TownView`: `RoadsideView`, `FarmView`, `ParkView`, `AirportView`) that shows what they say.
The rules come from the web game's `src/core/*Game.ts` and `src/systems`, and the golden tests hold them to it. The land is
exported from the running web game to `godot/exported/<town>_start.glb`; what's laid later (Skyport's wing, pier and
second runway) to `<town>_later.glb`. Models with moving parts are one mesh each, their joints turned in the shader
(`JointedModel`, `shaders/joints.gdshaderinc`), and planes the same (`PlaneView`).

A test run can start in any town, on the save a web bot arrived there with:

```sh
godot --path . -- --fresh --save=res://tests/skyport_arrival.json --town=skyport --built=all --cash=9e9 --hero=-15,5
```

`--no-hud` leaves the interface out, `--day=185` sets the time of day (Starlight and Skyport), and `--storm`, `--festival`,
`--trip`, `--fill` (Starlight), `--fog` and `--vip` (Skyport) bring on what else can happen.

Two things differ from the web game on purpose, both at Skyport: suitcases carried off on the hero's back always have a
hint to their plane, and go to the sorter once it's there (the web game can leave a jet waiting for them for good); and
Mogul Air's upgrades come out with its office (the web game waits for a pad that doesn't exist).

## The Bubble Shop

`ShopView` (`scripts/scene/shop_view.gd`) is the web's `src/ui/shopPanel.ts`: opening it points the 3D picture at the
hero (`CloseUp`) and draws it only as big as the shop's window; a tab with no window draws no 3D at all. `Dresser`
puts what's worn on the hero, the staff's polos and the lot, in the shop and out of it. The gem boosts are in
`scripts/rules/boosts.gd`. Gems only for now: the ads that also pay for them come with the Android services.

## Suggestions, the rank and the map

`Suggestions` (`scripts/rules/suggestions.gd`) points to the shop when it would help (hands full, customers leaving, a
set one thing short), at most every two minutes. The hero's rank sits beside the gems and opens the empire map
(`EmpireMap`): `Empire.TOWNS` lists the towns this version has; the rest show as locked or coming soon. The buttons
down the right edge (`DailyView`) come and go as in the web's `src/ui/sideBar.ts`.

## Ads

`Ads` (`scripts/rules/ads.gd`) holds the rules: rewarded ads only from a labelled button (the boosts, the crew's
earnings while away, a golden job, one contract a day, gems in the shop), and full-screen ones only as a card closes,
never in a new player's first five minutes and at least three minutes after any other. What shows them is its
`backend`: until one is put in, the game offers no ads and boosts cost gems. `--pretend-ads` (test runs only) puts in
one whose ads are over at once.

On Android the backend is `AdMob` (`scripts/platform/admob.gd`): Google's consent form first where the law wants one,
and no ad asked for until that's settled; then one ad of each kind kept loaded. It talks to Poing Studios' Android
library, which `npm run godot:plugins` builds from source into `addons/tycoon_services/bin` (it needs the Android SDK
in `ANDROID_HOME` and JDK 17 in `JAVA_HOME`); the export plugin beside it puts it into the build. A build without the
library works, and offers no ads. The ads are Google's test ads until the project settings hold real ids
(`tycoon/ads/app_id`, and `tycoon/ads/units` with `rewarded` and `interstitial`): never tap real ones while testing.
`tests/admob_test.gd` runs all of it against a stand-in for the library.

## Purchases

The Android version also sells gem packs and a "no ads" pack (`Purchases`, `scripts/rules/purchases.gd`), in the shop
under Today. The products are made in the Play Console with these ids, as one-time products; their prices are set
there and shown as Google writes them:

| Id | What it gives |
| --- | --- |
| `no_ads` | no full-screen ads, and every ad's reward without watching (kept for good) |
| `gems_small` | 200 gems |
| `gems_medium` | 700 gems |
| `gems_large` | 2,000 gems |

A payment pays once: its gems and its mark go into the save together, and only then is Google told it's used up.
On Android the backend is `PlayBilling` (`scripts/platform/play_billing.gd`), through Godot's own Google Play Billing
library, which `npm run godot:plugins` builds too. It only sells in a copy that came from Google Play.

The trial version (a package name that ends in `.trial`) has a pretend store instead: every price says TEST, nothing
is paid, and "no ads" lasts until the game is closed. Any other package name gets Google's store. `tests/play_billing_test.gd` runs the real connection against a stand-in for the library.

## Analytics

`Stats` (`scripts/rules/stats.gd`) tells its `backend` the steps a player reaches, each once, and what they do in the
shop and with ads, by the web game's names. Nothing is sent until a backend is put in.

## Tests

`npm run godot:test` checks the GDScript rules against the web game's (golden cases written by
`scripts/godot-golden.ts`: the rules, reading and writing saves, offline earnings), plays the trial slice with the
autopilot, then saves that game, reads it back and plays on (and tries a new, a broken and a too-old save file).

`godot --headless --script res://tests/rules_bench.gd` plays 300 s with the autopilot at 60 frames a second and prints
the rules' milliseconds a frame (each 30 s, with the cars out), the slowest frame, frames where two cars overlap, angry
customers and what got built. It's no pass or fail: run it before and after a change to the rules and compare
(0.2.10: 0.35 ms a frame, 24 shallow overlapping frames, none deep). `BENCH_HZ` and `BENCH_SEED` change the run.
