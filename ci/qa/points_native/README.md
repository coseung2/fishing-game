# Protected Points V3: private source review

> **폐기된 웹 버전 문서.** 출시 대상은 Windows 데스크톱(Forward+) 하나이며 웹 버전은 2026-12-21에 폐기했다. 이 문서는 웹 코드 제거 작업 전까지만 참고용으로 남긴다. 새 작업에 쓰지 않는다.

Points are fictional game credits, not money. This branch is for source review. It does not activate Points on ordinary Web or native builds, package or host a game, or establish that the real browser flow passes.

## Reproduce the native/script checks

Use an already authorized, detached, hydrated **local** checkout. The candidate must descend from #28 at `5aa38250d597c3d9224f7aec343d6e0106815dfb`; its exact composed `fishing_3d` tree is `92991c002813bc065fa43e50e579691c1f20fc39` (V3 source and strict catch witness). Obtain the exact reviewed **commit and root tree** IDs from the private review. Do not substitute a moving branch name, calculate your own approval from an unreviewed checkout, or use a fixture; an unreviewed or unavailable source stops the run.

Linux x86-64, Python 3.11+, Git and a vetted Node 22+ are required; source LFS payloads must already be hydrated. Use the official Godot Linux x86-64 editor `4.6.1.stable.official.14d19694e`; verify the release archive against upstream `SHA512-SUMS.txt`. No editor import or export template is needed in the original checkout for this command.

```sh
python3 -I -B ci/qa/points_native/run.py \
  --head "$REVIEWED_HEAD" --tree "$REVIEWED_ROOT_TREE" \
  --godot "$ABS_OFFICIAL_GODOT" --node "$ABS_VETTED_NODE"
```

The runner checks the official **unpacked** executable digest and version and verifies the copy against the committed tree, including the 252 original hydrated LFS files (9,777,434 bytes) measured by the inherited `ci/godot_web_gate.py`. It does not run Git LFS filters, which can write into an otherwise untouched checkout. It imports only a disposable project under `/tmp`. Every test profile gets fresh HOME and XDG directories; only the scripted genesis/controller/ledger restart sequences reuse their own test directory. Each of five later controller fault cases gets a separate copy of the six synthetic data files from the successful local controller reopen. There is no existing player path, Linux home data, Windows collector, download, browser launch or export. Stop on missing pins, missing/altered assets, error, timeout or missing pass marker; do not patch the gate into a fixture mode.

The existing Genesis, Checkpoint and Controller tests drive **scripted witnesses**; the ledger, legacy bait, protected-port and station-panel tests exercise local logic/UI. The separate exact Node files `SaveSessionTrial.mjs`, `WebWalletWitnessTrial.mjs` and `PointsSaveSessionTrial.mjs` expect 51 total and zero failures. This is not a live browser storage/ownership test, and the earlier scratch-only whole-Lake diagnostic is not part of this runner.

## Full-original browser preflight (not run by this script)

Only test a separately authorized local export built from that reviewed source. Independently verify these inputs before reserving the test origin or starting any browser:

1. Use the pinned original media inventory at #21 `6992d7fcb0159a3ac63035e4422350120cc5d6df`. Verify all **318** original binaries against the Git tree: **252** hydrated payload SHA-256/size matches (9,777,434 bytes total), plus 60 GLB, 5 BIN and 1 TTF matched byte-for-byte to their original Git objects. Counts, extensions, filenames or a big PCK alone are not evidence. The native runner's LFS check does not replace this complete inventory.
2. From a **new** verified source copy and isolated HOME/XDG, use the official pinned editor and checksum-verified matching templates. Run `"$ABS_OFFICIAL_GODOT" --headless --path "$FRESH_PROJECT" --import`, then `"$ABS_OFFICIAL_GODOT" --headless --path "$FRESH_PROJECT" --export-release 'Web Protected Points' "$PRIVATE_EXPORT/sanbit-protected-points.html"`. Require the dedicated `PointsSaveSession.html`, the exact single `sanbit-points-preset=v1` build marker, both compiled features `sanbit_guarded_profile_v1,sanbit_protected_points_v1`, the reserved basename and single-threaded stock Web Compatibility renderer. Preserve the generated JS, WASM, PCK, worklets and visual assets. No playback/telemetry hooks, debug or overlay project, fallback media, render/size/shadow/clock changes, or different template/bundle.
3. Inspect the import/export logs and full PCK inventory. Use the reviewed `pck_inventory.py` (Git blob `59fe3fd5bd5d8719907e6c3e75b469de726094e5` from the existing audit tooling), not a parser selected by a receipt. Use `python3 -B "$PINNED_PCK_AUDIT" "$PRIVATE_EXPORT/sanbit-protected-points.pck" --verify-payloads --json`. Match every expected authored material, image, rig, font and audio input to its direct payload or active import/remap target in the **same** PCK. Verify intact required scene/scripts and originals; list each intentional preset omission or unused platform variant (the existing filter excludes tooling, tests, library and Gallery). Reject stray QA hooks, missing active targets, or omissions in production media. A digest match for the files that happened to be packed does not prove coverage.
4. The independent reviewer of that full build supplies the exact approved receipt digest and logs for the named artifact set (hash and length of each generated file, reviewed head/tree, tool pins, verified original media/remap coverage and unchanged renderer). A self-written receipt or boolean is not approval. Use the existing separately approved private black-box tooling, not copied into this branch: Git blobs `b04347872b00fa5d378b6cab6a5e328c80cb8f14` (runner), `646f4f1737ff18eb1c8eed2b57ef25a88fb5ac98` (proof helper) and `0ceeed95d34a35ab81d00512cc1ef6174df6a2fd` (runbook). Its `verify` command checks a real receipt, exact original media and pack contents before any browser:

```sh
python3 -B "$APPROVED_QA/points_blackbox.py" verify \
  --web "$PRIVATE_EXPORT" --out "$NEW_PRIVATE_PREFLIGHT" \
  --checkout "$AUTHORIZED_DETACHED_CHECKOUT" --parser "$PINNED_PCK_AUDIT" \
  --receipt "$INDEPENDENT_BUILD_RECEIPT" --approved-receipt-sha256 "$REVIEWED_RECEIPT_SHA256"
```

`verify` only qualifies inputs. A substituted-media fixture, older real pack, wrapper, native export or reduced-render catch build cannot qualify. If the exact full build or suitable renderer is not available, report **blocked**.

## Future manual/black-box acceptance, not a release

Only the top-level `http://127.0.0.1:18744/sanbit-protected-points.html` in a fresh isolated, owned browser profile is eligible. No public hosting, old same-origin player data, loose fixture mode, or using an occupied port. Use genuine mouse/keys and the original WebGL2 game at 1280×720, DPR 1; do not inject game inputs/state, seed fish/credits, override GPU flags, force persistence or extend production deadlines.

- Start an owned session and make both visible Points activation/start actions. A second actual same-origin tab must be denied without engine loads or save access; prove the denial again after reopen. Stay on the owner for any read-only, completed-transaction digest checks.
- Catch **three** fish by actual casts, bites and reels. On each real catch card deliberately bag once, wait for its durable record acknowledgement and distinct **+8**, and verify **24** total. A pending card or scripted witness is not an earning.
- Walk to the real station, open it and confirm the 24-point reinforced line exactly once. Require durable balance **0**, selected line and visible **108** in the shop; in the field verify the selected item and a genuine new accepted cast. Pixels do not measure line force.
- Close that owned browser process and reopen with the **same disposable** origin/profile. Require the same three records, receipt/ledger state, balance and equipped item, no duplicate debit/grant and the same contender refusal. Do not use fixture/diagnostic results for an incomplete step.

For a later authorized run use the above command with `product` in place of `verify`, a separate fresh evidence directory and `--chrome "$ABS_VETTED_CHROMIUM"`. That flow remains **unverified**. Do not publish, deliver or deploy a build based on native/script checks or input verification.
