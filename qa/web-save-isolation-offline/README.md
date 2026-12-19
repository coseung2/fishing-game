# Private Web save QA: portable offline kit

This is a **synthetic test kit**, not a browser launcher, a game export, a migration tool, or a fix for data already lost. It exercises the existing five composed fresh/reopen and denial scenarios under Node with signed test fixtures, a SQLite database in RAM, and fake DOM, Web Locks, IndexedDB, and Engine. It does not open a listener, touch a browser profile, install packages, write a save, or fetch game files.

## Run the offline suite

Use an approved Linux machine with a normal `/proc/self/fd` mount and Node 24 with built-in `node:sqlite`. Node 24.24.0 was used in the earlier verified experiments. This kit uses Linux no-follow descriptors and device/inode checks; it does not support Windows or claim Windows validation.

1. Receive this package and the exact SHA-256 of `SHA256SUMS` from the reviewer through an independent trusted channel. Check that digest before trusting the entry script. No npm packages or downloads are needed.
2. On a dedicated, operator-approved temporary volume, the reviewer creates a fresh mode-0700 `sanbit-qa-parent-<6–40 alphanumeric characters>` and one immediate mode-0700 `stock-source-<6–40 alphanumeric characters>` child, preferably with `mktemp -d`. Choose an ordinary canonical absolute Linux path with no symlinks; never use a game, browser, or personal profile location. Stage only the two exact source files in the child, both owned by the runner, single-link, mode 0400, on the same filesystem. These are authorized source text, not a compiled export:

   | Staged name | Repository source | Exact bytes | SHA-256 |
   |---|---|---:|---|
   | `SaveSession.html` | `fishing_3d/tools/SaveSession.html` | 23,352 | `67a378b3e2964f523ebea66aaf2c6e8b3da7ab55014e8b08bc89f04dbc5f3801` |
   | `export_presets.cfg` | `fishing_3d/export_presets.cfg` | 2,497 | `3269555596e0003c71914260fd8ced74a72aa1509e82783b424624eedb6832b7` |

   The stock fixture source remains `1d08d0cb1fd7de627c54577fd77df3ae67113360`, tree `96169e614f50fb69cb447e44c487ad99035ab517`. A newer main does not silently replace these pins.
3. The reviewer independently verifies the approved temp root, child directory and files, and supplies the four environment values below. The kit cannot authorize itself. The reviewer signs the exact compact JSON payload with Ed25519; the payload uses alphabetically sorted keys, no extra whitespace, plain JSON numbers for timestamps/UID, and these exact fields:

   | Field | Value |
   |---|---|
   | `schema`, `purpose` | `sanbit-offline-shell-test-custody-v1`, `offline-only-no-profile` |
   | `bundle_sha256` | independently reviewed SHA-256 of `SHA256SUMS` |
   | `source_commit` | exact commit in step 2 |
   | `parent`, `parent_inode` | approved canonical absolute temporary parent and decimal `device:inode` (GNU stat format `%d:%i`) |
   | `slot`, `slot_inode` | immediate source child basename and its decimal `device:inode` |
   | `owner_uid` | the actual Linux UID of the runner and both directories |
   | `issued_ms`, `expires_ms` | UTC Unix milliseconds, current and no more than 24 hours apart |

   Set `SANBIT_QA_BUNDLE_SHA256` to the manifest digest, `SANBIT_QA_CUSTODY_SHA256` to the independently pinned signed payload SHA-256, `SANBIT_QA_REVIEW_KEY` to the independently pinned raw 32-byte Ed25519 public key in lowercase hex, and `SANBIT_QA_CUSTODY_ENVELOPE` to compact JSON with exactly `payload` (the signed JSON string) and `signature` (64-byte Ed25519 signature in lowercase hex). Never put the reviewer’s private key in the package or use values read from the fixture to approve it.

Once those values are available, the single entry is:

```sh
node --disable-warning=ExperimentalWarning portable_qa.mjs --synthetic-only
```

An admitted attempt prints `SANBIT_OFFLINE_COMPOSITION_SYNTHETIC_ONLY`, then the exact five TAP test cases. The portable kit was not executed through this command during packaging. Bad or missing prerequisites stop with HOLD before meaningful test work; the command never opens or starts anything live. The optional internal `allocateSyntheticChild` preparation helper only makes a new random child of the already approved parent. The suite does not call it or write anything.

## Real private QA is separate and still not included

A later independently authorized real run must use the separately reviewed **v2.1 lifecycle**, not the old v2 launcher or this offline subset. It needs the exact official Godot 4.6.1 Web Protected unmodified stock output and independently pinned export manifest, the separately enrolled durable issuer and its externally pinned key/atomic state, an independently verified dedicated owned browser adapter/context and exclusive distinct IPv4 origin, service workers blocked, and a controller-injected capability that is never passed to the legacy origin. No authentication/authority service, browser adapter, game output, user profile or listener is in this kit.

For a real cold reopen also require independent evidence the prior owned browser process tree truly exited, and the signed current expected v1/v2 primary and backup states, exact hashes and lengths or independently witnessed absence. The real v2.1 controller must synchronously stop injecting, then prove its exact owned context closed and its in-flight route requests drained before releasing the port. If cleanup is unproved, keep the listener quarantined. A Playwright context closure is not by itself process-tree exit. The earlier lifecycle tests mocked these boundaries; actual stock browser behavior remains unverified. See the [pinned Playwright context-closing implementation](https://github.com/microsoft/playwright/blob/v1.64.1/packages/playwright-core/src/client/browserContext.ts).
