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

`scripts/main.gd` takes tuning switches after `--` (`--sun=0.45 --ambient=0.18`). The light scales in it were measured
by rendering the same view in both versions (Godot renders here with `xvfb-run` and `--write-movie`).
