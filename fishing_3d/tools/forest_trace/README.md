# Forest travel diagnostic | Godot 4.8 / 4acde3a6

Default exact game source 4acde3a66a7b7959f3771fec862054b64243baa4; reviewed #424 cold-start-crash 99abc4cec06fc4e7aff6611ba3d6c169d8469319 and updated #424 1f1afd6443ab514485da5c084632d19e0b1b0723. Engine 4.8.stable.official.6b1d9928d. No product commit/PR, no asset/bake edits, no cache or save deletion. Instrumentation only in a dedicated diagnostic worktree. MapBase/ScanTrees/ScanCover are deliberately untouched, because modifying hashed source invalidates bakes; Baked.gd is not in SHARED/ALSO and its validation remains intact.

## Quick mode (Local Windows, 60s process budget)
Grab tools from exp/forest-trace, and use a separate exact-commit diagnostic worktree. The explicit --commit option is supported by install, quick and summarize (default is original main 4acde3a6). Never install directly on fix/cold-start-crash or any existing working tree. Example from repository root:

    git fetch origin exp/forest-trace
    git worktree add .claude/worktrees/forest-tools origin/exp/forest-trace
    git worktree add --detach .claude/worktrees/diag-forest-trace 4acde3a66a7b7959f3771fec862054b64243baa4
    $Trace = ".claude/worktrees/forest-tools/fishing_3d/tools/forest_trace/forest_trace.py"
    $Diag = ".claude/worktrees/diag-forest-trace"
    py -3 $Trace install $Diag
    py -3 $Trace install $Diag --apply
    py -3 $Trace quick $Diag mist_valley 2 --source sanbit_reservoir --godot "D:/Godot/Godot_v4.8-stable_win64_console.exe" --output builds/share/forest-mist-run01

To diagnose the #424 candidate, instead select an independent worktree and pass the SAME full SHA to every command:

    git fetch origin fix/cold-start-crash
    $Commit = "1f1afd6443ab514485da5c084632d19e0b1b0723"
    $Diag = ".claude/worktrees/diag-forest-cold424"
    git worktree add --detach $Diag $Commit
    py -3 $Trace install $Diag --commit $Commit
    py -3 $Trace install $Diag --commit $Commit --apply
    py -3 $Trace quick $Diag cypress_bayou 2 --source sanbit_reservoir --commit $Commit --godot "D:/Godot/Godot_v4.8-stable_win64_console.exe" --output builds/share/forest-cold424-run01
    py -3 $Trace summarize builds/share/forest-cold424-run01/quick.log --commit $Commit

Only 40-character lowercase commit hashes are accepted (no branch names, abbreviations or revision expressions); actual HEAD must equal the requested commit. The 4 original hook sources are read from Git objects and normalized SHA256 compared against one COMPLETE reviewed profile. New commits are supported only when all four source bytes match one complete reviewed profile and every anchor remains unique; unknown/mixed/changed sources fail closed without writing. This is hook-source equivalence only, not claim that all game code is equivalent. For known revisions the exact reviewed bundle is mandatory. Trace.gd embeds the real requested SHA at install, quick independently verifies patched bytes/source bundle and exact dirty paths (only its four scripts + two copied diagnostic files/UIDs); quick results and summarize reject mixed SHA. No change to bake source key logic. #424 Boot main-thread SkyShaders.ready() remains intact.

The tool branch itself contains no modified product files. Exact isolated base is patched at runtime; import the base project's real LFS assets and ensure its cache is completed before running. The launcher checks exact engine version, patched hashes and dirty tracked path set, then makes a NEW unique profile below fresh output directory, sets child APPDATA/LOCALAPPDATA/XDG data/config/cache, and Boot checks actual user:// is below that root before reading saves. A pre-existing output directory is rejected (use a fresh numbered path per invocation). No user profile deletion/overwrite. No headless quick run: actual Forward+ required. Boot startup, optional initial source positioning and all legs are included in the 60s budget. Supply one destination and N round trips (2*N completed real legs), default source Sanbit except Sanbit destination defaults Tidal. May pass --seconds 1..60. If budget expires, terminate only launched game process, retain flushed completed legs and report partial round trips/exit4; no fake success. Each leg requires normal Esc/arrow/Enter input path, expected map, play state, valid baked parts, 6 logical settle frames, fully hidden cover and first uncovered post-draw signal. There is no direct travel(), menu() or simulated physical W assertion.
Outputs: quick.log, quick-result.json (per-leg trigger→gate/uncovered-post-draw, exact completed/requested counts, elapsed, timeout, success) and independently flushed quick-progress.jsonl under the test profile. Boot/initial source positioning is reported and excluded from counted legs. Quick measures a draw signal, not actual screen scanout or player movement. Use manual trace and PresentMon for final 3s acceptance.

## Run manual full trace (Local Windows)
1. Create a clean separate worktree from exact SHA at .claude/worktrees/diag-forest-trace, with real LFS objects and imports complete. Keep ordinary unmodified source at same SHA as stock control. Never edit main or another agent's worktree.
2. Extract this ZIP outside repository. In PowerShell, dry run then apply:

    py -3 forest_trace.py install D:/fishing-game/.claude/worktrees/diag-forest-trace
    py -3 forest_trace.py install D:/fishing-game/.claude/worktrees/diag-forest-trace --apply

The guard requires exact HEAD, clean tracked and untracked files, normalized source SHA-256 (CRLF tolerated), unique anchors, no existing trace script. Only Lake.gd, Boot.gd, ui/TravelCover.gd, maps/Baked.gd and copied tools/TravelTrace.gd + tools/TravelQuick.gd are changed. Do not rebake. Stop if fingerprint rejects. Do not commit these hooks; discard only your dedicated worktree afterwards.

3. Run actual Boot.tscn (not direct map/Lake tests) using approved Local test, confirm isolated user://, never live saves. Windows Godot generally uses APPDATA; set a separate APPDATA for test child process and verify actual user data location in a disposable launch. Same profile graphics, save, time/weather and device for comparison. Import already complete. Example:

    & $Godot --path $Project --rendering-method forward_plus --resolution 1920x1080 --audio-driver Dummy --log-file $TraceLog

Append '-- --trace-disabled' to patched run for disabled A/A. Existing hidden.ps1 for non-presented diagnostics; invisible desktop does not prove displayed frame. Actual visible Local RTX measurement only by authorized Local worker. No real PC access by this harness author.
4. Start normal play, pause, choose destination with arrow keys, Enter. Test mist_valley, solgae_bend, sanbit_reservoir, tidal_flat control. Fixed ordered source->destination (for Sanbit choose e.g. Tidal->Sanbit and use same source all repetitions; record exact route). 5+ process-cold first visits per route, separate 5+ same-process revisits A->B->A, separate fresh-process warm disk cache. No deleting system/user caches; cold profile only isolated disposable test profile, label OS/driver cache uncontrolled. Randomized repeated paired order with A/A. In one repeat tap W after fade then release on movement; separate input-gate diagnostic hold W near lift until motion then release. Safe spawn with W unobstructed; no move = incomplete input trial, not necessarily loading failure. Do not start another trip until JSON prints (normally within 5s after fade). Input trigger time is game Enter callback; OS input dispatch earlier is separate.
5. Each trace emits FOREST_TRAVEL_TRACE JSON once after post-fade draw and W movement, or 5s timeout. Analyze:

    py -3 forest_trace.py summarize trace-a.log trace-b.log > phases.json

Exit 0 all valid; 2 no trace; 3 incomplete/invalid. Missing stages null. Preserve raw logs.

## Phase interpretation
- trigger / cover open / still / covered frame-pre/post draw: actual menu entry and UI state. Frame callbacks not actual OS presentation.
- catalog_create is synchronous factory, then thread launch/worker_make/join. Worker spans full map build including resource loads, MM and RS commands/waits. Worker wall != CPU execution != GPU time.
- bake key accepted/rejected / compressed read / ZSTD / bytes_to_var / parts count; same ordinary validation. Missing/empty/rejected invalid.
- retire/keep_shaders/remove/free/assign/add_ready are actual Lake calls. add_ready includes recursive scene entry and _ready; not pure renderer time. graphics_apply, arrive, warmup/chum, menu play separated.
- lift/give_back restores pace and root 3D, new_3d first pre/post draw callbacks, six logical process frames (not six displayed frames), cover input gate open, 450ms fade, fade done, uncovered callbacks. W event observed in Lake/cover and first actual horizontal coordinate delta >1mm from p.step independent. Movement may occur while cover still blocks event routing, because physical polling differs. Do not assume fade=interactive/present.
- View settings sampled once after graphics apply; confirm actual updated mirror resolution externally. No RS sync/get_buffer/readback, screenshots or GPU profiler in timed phase run. Sparse timestamp/lock markers, no per-node logging. A/A overhead still mandatory. Nested phase durations not additive.

## GPU/RS and OS presentation separate passes
- Stock --gpu-profile is separate diagnostic; repeated labels aggregated/averaged, not frame p95. For Native waits use Nsight Systems/Graphics or RenderDoc in separate trace/capture with Vulkan CPU/GPU ranges for main/mirror, texture upload/driver PSO, render-thread queues and fence waits. Same cache/map; capture overhead disqualifies acceptance. Source points: ScanTrees._batch 137–151, plant 189–213, plant_far 241–280; ScanCover.spread 146–181; MapBase.batch 356–367, make 74–80, reflect_lake 368–378. Measure CPU call stack samples for MM allocation/transform/buffer, reflection setup/updates, RS queue drain, shader waits; these are NOT measured unless profiler/stack shows them. Do not inject hooks into Baked.SHARED, suppress fingerprint check, or change quality. No fake GPU upload duration from GDScript wall. Use separate GPU profile ranges Render Directional/SpotLight Shadows, Render Opaque Pass, Render 3D Transparent Pass and fog; main/mirror timing separately if supported; no adding medians.
- PresentMon separate uninstrumented visible Local RTX acceptance. Use actual version --help and PID/time/displayed/present mode; QPC timestamps if supported. Pair trace start_ticks_us/start_unix_s/end_ticks_us/end_unix_s/PID with QPC-to-UTC calibration sampled outside timed run, report uncertainty and reject unmatched clocks. Never subtract raw QPC from Godot relative ticks. PresentMon cannot tell which pixels are new map; first truly uncovered displayed frame needs paired capture/video or high-speed screen recording in separate diagnostic and visible overlay confirmation. Frame-pre/post is not GPU completion/scanout. If no visual/clock evidence, actual first presentation remains unverified.
- Report raw per-trip durations and n, median/p95 and max trigger->visible/interactive, first W latency, 3s success count. Full-frame p50/p95 from 300+ presented frames after arrival, same 1080p camera/graphics/time/seed. A/A stock repeats and patched-disabled vs enabled, cache conditions separate. No pass based on CPU phases alone, no sum/subtract of pass medians or p95. Use stock acceptance and traces only for attribution if overhead significant.

## Verified on Dot cloud
Exact sources read from Git objects at both reviewed commits; all 33 unique anchors and normalized SHA hashes; Trace.gd parsed with stock Linux Godot4.8.0 --check-only; Python compilation and synthetic analyzer fixtures. Synthetic keyboard state machine fixture and subprocess timeout/partial tests; full game hooked parse, RTX, actual PresentMon, native MM/RS/PSO timing and visual equality not verified. No PC, product change, push/merge.

## #424 build breakdown
Quick result leg_times and summarize expose bake_file_io_ms (file exists/open/header/compressed bytes), bake_zstd_ms, bake_variant_ms (bytes_to_var), post_bake_build_wall_ms (bake_parts -> worker_make_end), worker_make_ms. The last two are nested wall durations, **not GPU upload time**. The post-bake remainder mixes resource/mesh/MM/collision construction, application code, rendering/physics queue waits and other work. New bake_keep_aggregate is only the private builder thread's Baked.keep hit/miss count, inclusive hit/miss microseconds and outer_us (outermost keep spans, no nested double counting). No per-part/per-instance logging, RS sync/get_buffer or change to Baked.for_place/key_of validation. No extra map/bake fingerprint edits.

Mesh creation, MultiMesh assignment/upload, collision creation independently remain null in regular source-run result; the materialization implementation resides in fingerprinted MapBase/CypressBayou/ScanTrees/GroundPatch/CypressTrees etc. Do not alter those sources and then call the rejected bake a hit. A separate validated probe/profiler is needed, with coverage and overhead explicitly reported. Existing quick remains the A/A baseline; record no new overhead claims until Local repeats.
