# Client startup failure

- Date: 2026-10-03, Asia/Seoul (KST).
- Symptom and impact: the checked-in client failed to parse before displaying the game.
- Evidence: Godot 4.6.2 editor import reported `Expected closing ")" after call arguments` at `scripts/Main.gd:389`; the import process still returned exit code 0.
- Confirmed cause: the server IP argument parser contained a literal truncated source fragment (`...[truncated]`) instead of a completed call.
- Response: restored the `--server-ip` argument lookup. A second compile failure in `ReferenceScreen.LIGHT_DIR` called `.normalized()` in a constant expression; replaced it with the equivalent unit vector.
- Follow-on findings: new-game reset used an obsolete world position and never initialized the region's collision/fishing detector. Initializing the existing region scene exposed `is_instance_of(node, class_name_string)` in `RegionMap`, which requires a Script/class rather than a string. Restored the catalog spawn, initialized the region, and supplied the three actual renderer Scripts.
- Recovery: current rendered visual snapshots and the main-menu/new-game/save-load smoke run without script errors. Automated engine-input checks confirm a ready region and walkable spawn, casting, catches, exhibition and persistence. Some legacy headless smokes still report ObjectDB resources at immediate shutdown; that separate cleanup issue is not claimed resolved.
- Prevention: inspect Godot output for script errors as well as exit status, and validate client startup separately from dedicated-server export.
