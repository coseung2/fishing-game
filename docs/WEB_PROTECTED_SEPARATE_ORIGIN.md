# Web Protected on a separate origin (optional)

This opt-in post-processing tool prepares an ordinary **Web Protected** export for a dedicated new web address. It is not the default preset, Points, a save migration, a way to restore a lost save, or a deployment. The original Web and Web Protected presets and the input export are unchanged. The derivative still uses the stock protected Web Lock and save code once admitted.

The first screen says **이 주소에서는 이전 주소의 기록을 볼 수 없고 옮기지 않습니다**. The old address and its saves remain separate. On the new address, a verified existing game workspace reopens normally, including a well-formed workspace with no catches. When this address has no observed workspace, two deliberate presses are required to start new. This is a fresh start, not proof that the browser never held data here: a complete local data wipe can look identical. A storage denial, unexpected namespace/schema, temporary/orphan file, failed read, or inactive tab is not evidence of an empty save; it does not boot a guest or a new game. If Godot itself cannot mount the protected storage, the stock owner boot fails closed.

The pinned Godot 4.6.1 WebGL build can persist a `shader_cache` directory even though it does not read or write binary shader cache files on Web. The preflight allows only the engine's known cache directory names and lowercase SHA-256 subdirectories with their required parents. It does not admit cache files, unknown paths, orphaned backups or staged writes. A failed preflight shows a fixed local reason code such as `SCHEMA`, `KEY`, `LAYOUT`, `SCRIPT` or `FEATURE`. That code does not contain a file name, path, raw error or save data. It is not sent anywhere by the gate.

## Build one private derivative from a genuine stock output

Use an authorized disposable **Linux or WSL** checkout and owner-only temporary folder; Node 24 was used in the controlled tests. Use the official Godot **4.6.1.stable.official.14d19694e** and its official nonthreaded Web release template, plus genuine original assets from the approved checkout. Bring these exact tools/assets through your already authorized custody, not this script. This tool neither installs programs nor exports Godot itself. Do not use any real browser profile for validation.

The template and preset scripts were authenticated on `deb6a00fddaa8307aa10c6dafa785e2d236b0d2d` (tree `25c12729f14eef16bfdefa878193e7c060d8c892`) and matched on `852f672ca679ee58afc90edcc22035da6ec0bb2d`. Keep the exact reviewed `fishing_3d/tools/SaveSession.html` (Git `ca2ad59b3edeb5e5692337ac83112b3fd3e6f9f0`). The builder accepts exactly two whole-file revisions of `fishing_3d/export_presets.cfg`: the historical one (Git `d278c72ef930667ce2288bd4ba14f3ef81f1cc85`) and main `c10b0532415210625175d87b91620f8b97ea90a2` (Git `84502055917265b4428d626aa1907b95b4b1d65f`). The only preset difference is `maps/Mountain.gdshader` in the three Web exclusion lists. This is metadata compatibility, not evidence about the current PCK or a newer real export. If the source hashes or export shape otherwise change, stop and review the new stock format rather than bypassing validation.

In the isolated checkout only, set `GODOT` to the approved absolute editor executable and start at the repository root. Set `SANBIT_NEW_ORIGIN` and `SANBIT_LEGACY_ORIGIN` to the independently approved actual origin tuples, with no trailing slash or path. No destination is built in. A new HTTPS address is the production form; an explicit numeric IPv4 loopback port is allowed for local QA only.

```sh
umask 077
qa="$(mktemp -d)"
mkdir -m 700 "$qa/stock-web-protected" "$qa/editor-home" "$qa/editor-data" "$qa/editor-config" "$qa/editor-cache"
export HOME="$qa/editor-home" XDG_DATA_HOME="$qa/editor-data" XDG_CONFIG_HOME="$qa/editor-config" XDG_CACHE_HOME="$qa/editor-cache"
"$GODOT" --version
# Make the exact official 4.6.1.stable Web templates available in this disposable XDG_DATA_HOME before continuing.
"$GODOT" --headless --path "$(pwd)/fishing_3d" --editor --import
"$GODOT" --headless --path "$(pwd)/fishing_3d" --export-release "Web Protected" "$qa/stock-web-protected/index.html"
node fishing_3d/tools/separate_origin_export.mjs \
  --stock-root "$qa/stock-web-protected" --output-parent "$qa" \
  --approved-origin "$SANBIT_NEW_ORIGIN" --legacy-origin "$SANBIT_LEGACY_ORIGIN"
```

For a disposable editor the usual approved template slot is `$XDG_DATA_HOME/godot/export_templates/4.6.1.stable/`. Stop if export/import fails, any required asset is a pointer, or the versions differ. Keep the raw output only as local stock reference. The builder compares `index.html` against the pinned ordinary shell with the [pinned Godot 4.6.1 export plugin substitutions](https://github.com/godotengine/godot/blob/14d19694e0c88a3f9e82d899a0400f27a24c176e/platform/web/export/export_plugin.cpp#L114-L190), rejects extensions/threads/PWA/alternates, and verifies the exact expected members, runtime file sizes and binary signatures. The stock preset inherits [Godot pool size 4 and Emscripten pool size 8](https://github.com/godotengine/godot/blob/14d19694e0c88a3f9e82d899a0400f27a24c176e/platform/web/export/export_plugin.cpp#L392-L393). It writes a freshly named directory and a receipt to stdout. Only the guarded `index.html` changes; each of the eight other outputs is hashed during copy, hashed again from its new file, and required to match. The receipt is evidence of byte preservation, not independent provenance for the original PCK. No re-encoding, PCK changes, or other HTML entry is copied. Keep the receipt and stock output outside anything served.

## Hosting and device gates (not authorized or verified here)

- The dedicated origin must never have served an old unguarded build, the stock HTML, Points, or a different application. Do not share it with a legacy writer or an existing service worker. A new path on the same origin is not isolation.
- If a later deployment is separately authorized, route the **exact approved Host/scheme/port and raw root path `/`** to the derivative index only. Serve only its eight exact artifacts on that origin, with correct MIME types (especially `application/wasm`) and same-origin resource policy; no wildcard host, alternate HTML, redirects to the stock shell, cross-origin asset fallback, query forwarding, or SPA rewrite. Deny iframe use at the host too, for example with a `frame-ancestors 'none'` response policy. Browsers normalize some raw-spelling aliases before page code can see them; raw-path and virtual-host rejection belongs at the server. No server/provider configuration is installed by the tool.
- The separate-origin guard checks the runtime origin/root, top frame, secure context and no active service worker before Web Lock, IndexedDB or runtime script. The no-engine storage check runs under the original `sanbit-reservoir:godot-userfs` owner lock. It performs one bounded **readonly** scan of the exact IDBFS namespace and record metadata; no game save parsing, backup repair, initialization, or write. Listing unavailability and an upgrade race fail closed. The stock lock stays held through opt-in/preflight to stock engine `begin('owner')`. This protects cooperating product pages on the new origin; it is not protection against arbitrary scripts, same-origin legacy copies or a compromised host.
- Before wider use, verify authenticated genuine stock export and the copied assets, then test the actual derivative on a real target browser/device with an isolated throwaway profile. Verify both explicit fresh start and normal cold reopen after a genuine catch and full browser process close, same-new-origin second-tab rejection, preserved ordinary V1/V2 entries and backups, and an old-address catch not changing the new address. Check an iframe, a wrong host/root and an observed denied/missing-metadata scenario before any JS/WASM/PCK requests. Check both user paths without enabling Points; no game/source/device result is assumed from a mock.

The separate test-only file may be run without the game, media, browser, listener or player data:

```sh
node --test fishing_3d/tests/SeparateOriginShellTrial.mjs
```

The Node suite uses the exact stock shell and both reviewed presets with synthetic files, DOM, locks, IndexedDB and engine. It also checks a cold reopen of the known WebGL directory layout without changing the six synthetic save file hashes. It does not attest that Godot was exported or run in this pass, actual host routing, rendering, Chrome/Edge support or prior-save recovery.
