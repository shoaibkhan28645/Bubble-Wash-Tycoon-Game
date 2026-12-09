# Main Street Tycoon for Android (Godot 4.7)

The Android version of the web game in the folder above. The web game stays the source of the data, models, sounds
and fonts; this project copies them in and reuses them. The plan is in the "Godot Android port strategy" doc.

## Build

Needs Godot 4.7.2 with its export templates, the Android SDK (platform 36, build-tools 36.1.0) and Java 17 or newer.

```sh
npm run dev                  # the web game, for the next step (in another terminal)
npm run godot:scene          # exports the Roadside lot (code-built scenery) to godot/exported/
npm run godot:sync           # copies data, models, sounds and fonts into godot/, ready for Godot
cd godot
godot --headless --import
godot --headless --export-release "Android" build/main-street-tycoon.apk
```

Signing keys are never committed: export with `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD` set.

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

`-- --density=2.75` draws the 3D picture at the share a 440 dpi phone gets (55%), `-- --profile` adds each slow
frame's parts to the log, and `-- --phone-test` runs the phone test from the start (on a phone: Settings, Phone
test). It plays itself for 2 minutes, changing one thing every 10 s (hard shadows, no shadows, the rules on their own
thread, no smoothing, one pixel a point, no cars, no people, no words on screen, no sparks, no 3D at all), and logs how fast each
part ran (frames a second, the slowest frame, the scripts', rules' and drawing's milliseconds, the draw calls) and how
much memory it took, as the system counts it (`MemoryProbe`: Godot can't open /proc on Android, so `cat` reads it).

The rules step at the start of each frame on the main thread. They can step on a thread of their own instead
(`rules_beside` in `scripts/roadside.gd`), while the main one finishes the frame, but on an Adreno 618 phone that
thread took anywhere from 4 to 14 ms a step for the same work (it seems to be kept on the slow cores), while the main
thread's work stayed steady. Each car asks the road rules whether to wait, and how far it may drive, every 40 ms
(every third frame at 60 a second, the cars taking turns).

## Tests

`npm run godot:test` checks the GDScript rules against the web game's (golden cases written by
`scripts/godot-golden.ts`) and plays the trial slice with the autopilot.
