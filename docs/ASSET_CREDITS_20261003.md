# Gameplay polish assets

- `assets/ui/production/nautical_panels_v01.png`: created with the built-in image generation tool for this project on 2026-10-03. Runtime uses four nine-slice regions, preserving the original source image.
- Art direction: four empty raster panels, walnut and brass borders with rope corners, midnight teal fabric and warm parchment, front-facing pixel artwork matching the illustrated lake and aquarium backgrounds. No baked text; Korean labels remain crisp runtime text.
- `assets/audio/composed/harbor_dawn.wav`, `fight_pulse.wav`, `shore_water.wav`: original deterministic synthesis rendered by `tools/compose_game_audio.py`; no downloaded samples. Respectively 24, 16 and 12 seconds, 32 kHz stereo PCM. Music tails wrap around the loop boundary.
- Existing fishing SFX in `assets/audio/sfx/` were reused and connected to gameplay. Their files were not replaced.

Technical references used for integration: [Godot AudioStreamWAV](https://docs.godotengine.org/en/stable/classes/class_audiostreamwav.html) and [texture-based UI borders](https://docs.godotengine.org/en/stable/classes/class_styleboxtexture.html).
