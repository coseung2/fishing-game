# Portable handoff inventory and evidence

This directory is a standalone, offline-only package. It may sit under `qa/web-save-isolation-offline/` in a private review tree; there is no workflow enrollment, application/default preset change or release in this handoff.

| Module | Dependency closure | Evidence |
|---|---|---|
| `portable_qa.mjs` | Node fs, crypto and url; fixed SHA256SUMS and verified loaded source | New offline-only entry. Peer bytes are loaded from the validated package, not user paths. |
| `approved_temp_slot.mjs` | Node fs/crypto and Linux proc-fd | New independent signed source-slot policy. Holds the directory FD, no-follow traverses each ancestor, checks device/inode/owner/mode and exact two assets, checks single links and compares metadata before/after reading. Optional child creation is not in the test path. |
| `compose_private_qa.mjs` | Node crypto and in-memory `stock_stream.mjs`; separate exact input shells/presets | Derived from v2.1 composer `233d075b77bd24339b0640bd95df78def0c191bac703f61c449df6c6d65aab15`. The original synthetic app and algorithms are retained; the live lane and adapter execution are removed. |
| `stock_stream.mjs` | Node crypto and stream built-ins | In-memory transport logic from `7f024c0525156ad74c12dddb9b2cdc938eb148ab50aa14686d22b12c4816d5d0`. Retained-FD/game and directory operations removed; cannot listen. |
| `durable_lab_issuer.mjs` | Node crypto and `node:sqlite` RAM only | Exact transaction code from `d092ac3d97be088bd396fc36bf652a689d7eed3cdc7a99deee1340d3a443b11e`. Disk/open/enrollment filesystem backend removed. A real independent issuer is not included. |
| `fresh_lab_candidate.mjs`, `fresh_lab_browser.js`, `cold_owner_guard.mjs` | Exact input source strings for the composed test | Byte-identical source inputs. None is booted in an actual browser by this package. |
| `compose_private_qa_tests.mjs` | Built-in assert/test/VM/crypto/stream, plus verified modules above | Byte-identical composed test entry `596aab931a265881f46446640372116441f519ca1e8c6399bbdc04e8a4388a39`. |

The new path policy was checked against 2 valid lexical inputs and 20 rejected path/slot variants, including traversal, aliases, wrong leaf, encoded, Windows and newline inputs. Those were **source-only deterministic checks**, not a filesystem, inode-race, authorization, Node CLI, or composed suite rerun. An earlier Node v2 suite passed 5/5; the earlier synthetic disk issuer process/race test passed; and the earlier loopback stream sent exactly 544,000,000 bytes with SHA-256 `279824abb6148d72bbe5becc3379c48751c516a8ff84666f3ffb8d44d4de26cd` and 11 negative cases. All are historical results from different sealed code, not results for this portable suite. The v2.1 lifecycle independently passed 10 synthetic tests without a real listener or Chromium. It is separately sealed; no actual runner or live adapter is shipped here.

Input custody relies on a trusted reviewer and cooperative same-user host with Linux proc-fd semantics. It does not defend against a hostile administrator, compromised OS or process, or reviewer knowingly signing a profile. A route or issuer adapter cannot enter the runner via the receipt. Missing or mismatched identity is always a denial, not a fresh-play fallback.

Packaging verification: Node 24.24.0 parsed all 9 code files without linking/evaluating them; 2 lexical positives and 20 negatives passed independently. Neither the portable five-test entry nor real/disk/network operations were run for this package.
