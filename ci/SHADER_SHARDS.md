# Optional ShaderCheck shard diagnostics (not desktop acceptance)

This is an opt-in investigation of a lost software-renderer job. It does NOT replace or change the combined desktop gate, look sheets, export, branch protection, or CI workflow. No shard has been drawn in the restricted development cloud. A diagnostic aggregate is not equivalent to the combined 191-shader run: simultaneous quads, camera distance, fog volumes, sky/frame counts, screen/depth-dependent interactions, and Splash/pipeline work differ. The ordinary ShaderCheck command and its full-count marker remain unchanged. Each shard uses the same graph/setup code for only its selected files, including inline Splash separately; counts are ordered setup and observed frame callbacks, not individual GPU execution receipts.

## Prepare on an expressly approved software-Vulkan Linux runner

Use a clean checkout of the exact diagnostic commit with project Git LFS hydrated. Use a separate NEW work copy; do not modify the checkout, reuse operating profiles, or run on the user's Local computer. Check disk for source + import (~4 GiB plus engine and evidence, recommend reserve at least 8 GiB before preparing). Confirm 8 GiB-class effective available memory, lavapipe and Xvfb, local UNIX sockets and enough independent job time. The diagnostic runner fails closed if display/known memory/disk headroom is inadequate; no run on unsupported provider assumptions. It reads effective cgroup-v2 headroom when available and host MemAvailable. Use existing approved runner provisioning; this candidate installs no software or credentials, creates no runner, and dispatches nothing.

For one approved runner with sufficient disk, prepare once using the existing official engine pin/copy/import gate helpers (not a render test). From the exact clean repository root, set DIAG_WORK to a new isolated absolute work path, then:

    python3 -I - <<'PY'
    import os, sys
    from pathlib import Path
    sys.path.insert(0, str(Path.cwd() / "ci"))
    import godot_gate as g
    work = Path(os.environ["DIAG_WORK"]).resolve()
    work.mkdir(exist_ok=False)
    g.copy_project(work)
    g.install(work, None, templates=False)
    run = g.runner(work, g.gate_env(work))
    run("--version", marker=g.VERSION_MARKER)
    run("--import", limit=600)
    project = work / "fishing_3d"
    (project / ".godot/.gate-engine").write_text(g.BUILD + "\n")
    (project / "override.cfg").write_text("[application]\nrun/flush_stdout_on_print=true\n[rendering]\ntextures/default_filters/anisotropic_filtering_level=0\n")
    PY

Remove indentation when entering the shell command. This example was not run in the restricted cloud. The stamp is only an engine/cache assertion, not source authentication. The shard runner checks exact clean repository commit/tree, all actual tracked project blobs including LFS pointer sizes/SHA256, canonical inventory, known Godot-generated sidecar defaults and UID fields, and absence of arbitrary extra prepared files. Actual sidecars are fingerprinted; matching prepared inputs needed for aggregate. Do not hand-edit imported cache or fabricate stamp. Use clean import or trusted exact-engine cache refreshed by official importer; source verification does not cryptographically authenticate imported GPU binaries. Require official 4.8.stable.official.6b1d9928d executable SHA256. Explicit lavapipe ICD JSON whose library names libvulkan_lvp required and actual real Vulkan device/software adapter checked. No headless fallback counts.

## Run independent shards

Use one common 32-lowercase-hex run ID (e.g. Python uuid.uuid4().hex), exact expected commit, and independent output directories. One invocation runs one process under Xvfb, a new HOME/XDG/profile+Mesa cache per shard; it does not retry, import, export, or invoke ordinary trials. Default 600s wall time per shader subprocess (allowed 30–900s), sampled current process-group RSS limit 6,144 MiB (allowed 1,024–6,144), at least 1 GiB headroom above limit and 1 GiB disk available at launch. May lower memory/timeout on a smaller runner, but failure remains evidence, not pass. Sampling every second is a watchdog, NOT a reserved/kernel-enforced limit; can miss spikes or fail to execute when starved. RSS sums resident pages (shared counted more than once), CPU is accumulated live group CPU, not PSS, host usage, lifetime CPU, or precise peak. Mesa cache per shard with 256M requested cache cap; shader log cap 16 MiB sampled, not guaranteed hard limit. Real cgroup/job enforcement must be provided by approved runner infrastructure, not assumed here.

    python3 -I ci/shader_shards.py run --commit "$EXACT_SHA" --run-id "$COMMON_RUN_ID" --shard 1 --project "$DIAG_WORK/fishing_3d" --engine "$DIAG_WORK/Godot_v4.8-stable_linux.x86_64" --icd /usr/share/vulkan/icd.d/lvp_icd.x86_64.json --output /path/to/new/evidence --timeout 600 --rss-limit-mib 6144

Use actual lavapipe ICD path from approved runner inventory. Repeat separately for shards 2, 3, 4 only after reviewing resource conditions (or separate approved independent jobs). No blind retry; same shard output directory exclusive. Sorted canonical res:// catalog SHA256 d78c76f89f57a2a49f7e8c7e7010b1dd25ab1a2731c21828be06b97eb48a5736, 191 files. Ranges start inclusive, end exclusive [0,48), [48,96), [96,144), [144,191). Runtime checks exact catalog and subset digest, commit/run tags and real device. No duplicate/missing/invalid/combined/inventory-only receipt counts.

## Persist and upload evidence after EACH shard, not after all four

Under output/shard-N:
- started.json: durable scope/engine/limits before preflight.
- preflight.json: actual prepared inputs, launch command, available memory/disk/ICD evidence (only if passed).
- shader.log: raw merged stream directly written as child runs; bounded progress mirror in console.
- heartbeat.jsonl: sampled resource/timing/log size, flushed/fsynced periodically; raw log also fsynced.
- receipt.json: atomic terminal result (pass/failed, scope/exits/reason/log and preflight hashes; re-parsed ordered paths, original modes, frame/layout/Splash/sky/callback evidence).
- Do not upload profile/cache/app data. A SIGTERM to Python process cleans its child group and returns 143. SIGKILL/runner disappearance cannot guarantee final receipt or upload. Persisted earlier shard artifacts survive; current incomplete/lost shard is not green.

Design for a separate MANUAL-ONLY workflow (not added to repository): one job per shard, fail-fast disabled, inputs fixed exact SHA/common run ID; no automatic pull_request trigger, tokens or deployment, no existing workflow edits. Each job uses exact prepared runner, invokes immediately before upload. Proposed upload step (not enabled):

    - name: Preserve shard evidence
      if: always()
      uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9
      with:
        name: shader-diag-<common-run-id>-shard-<n>
        path: |
          evidence/shard-<n>/started.json
          evidence/shard-<n>/preflight.json
          evidence/shard-<n>/shader.log
          evidence/shard-<n>/heartbeat.jsonl
          evidence/shard-<n>/receipt.json
        if-no-files-found: warn
        retention-days: 14

This cannot rescue a lost runner; previous successfully uploaded independent artifacts survive. For serial manual runner operation, upload each receipt/artifact immediately before next shard; no waiting for aggregate.

Collect four exact shard artifact directories under one evidence folder on the same exact clean commit. Aggregate reads/re-hashes raw log, heartbeat, preflight and started files, validates canonical identities/resources/modes/paths/order/frame receipt again rather than trusting summary, rejects absent/mismatched/partial/failed/duplicate/extra shards and a forged receipt that contradicts logs. Trust boundary: consistency and integrity checking, not cryptographic authentication of maliciously fabricated log+metadata; independently verify real Actions artifact source, run/job IDs and exact commit.

    python3 -I ci/shader_shards.py aggregate --commit "$EXACT_SHA" --run-id "$COMMON_RUN_ID" --output /path/to/collected/evidence

Output state diagnostic_only, combined_gate:false. Never use aggregate as desktop acceptance. Normal CI and Windows RTX requirements remain separate.

## Development verification

python3 -m unittest discover -s ci -p test_shader_shards.py uses synthetic logs and child subprocesses only. Native Godot headless inventory and explicit invalid scopes/dummy renderer rejection cannot count as actual draws. Restricted cloud lacks a usable display and AF_UNIX socket permission. No actual shard real renderer timing, real 191 render, GPU or Windows verification completed here.
