# Aquarium placed PBR: isolated #38 regression

Run this on Linux x86-64 from the repository root, using the official stock Godot **4.6.1.stable.official.14d19694e** editor (not an export template):

```sh
python3 -I ci/qa/aquarium_placed_pbr/run.py \
  --project fishing_3d \
  --godot /absolute/path/to/Godot_v4.6.1-stable_linux.x86_64
```

Python 3.11+ is required. Use the exact game inputs from #38 head `a544a6ef7087ab183b3acb7a8255600fc100d8a2`; the test files can be applied on top of that commit. The runner checks their raw Git blob hashes, the editor SHA-512 and the executable's reported build. It needs only these inputs (not a fully hydrated checkout, PCK, CDN, cached import, template or game export):

- `scripts/aquarium/AquariumDecor.gd`, `scripts/aquarium/AquariumDecorJournal.gd`, `assets/AquariumDecorMeshes.gd`, `assets/AquariumPresentation.gd` and the genuine `Gowun.ttf`;
- the three original `assets/aquarium/ornaments/*.glb` plus their matching committed `.glb.import` sidecars, exactly as recorded in #38.

All paths above are relative to `--project`. It can be a sparse directory containing only those exact paths. Do not pass the path to a save folder or modify the working game to simulate a missing asset. The runner copies allowlisted inputs into new private `/tmp` folders and performs a real editor `--headless --import` in them. Existing imports or alternate root links cannot substitute for these bytes. It assigns separate fresh HOME/XDG profiles to import and trial. The trial refuses an existing profile and writes only its new journal fixture(s); it never opens the ordinary catch or aquarium save. No app scene or browser is launched.

| Case | Plant | Stone | Wood |
|---|---|---|---|
| `all` | original PBR | original PBR | original PBR |
| `missing-plant` | missing fallback | wrong but valid imported model → fallback | original PBR |
| `missing-stone` | original PBR | missing fallback | wrong but valid imported model → fallback |
| `missing-wood` | wrong but valid imported model → fallback | original PBR | missing fallback |

Each original is checked alone and alongside both others. In the positive cases actual committed `Ornament_<id>` nodes must use the native imported mesh and its original active `StandardMaterial3D` object, with no node/surface material override and the expected linked textures. The negative cases must select the existing procedural mesh and underwater shader only for the missing or incompatible kind; wrong-model fixtures are successfully imported real GLBs, not simply missing resources. A fresh controller reads the same synthetic v1 rows again without changing bytes, placement, tank hierarchy or layer. A green run prints four `AQUARIUM_PLACED_PBR … 0 failures` receipts and `AQUARIUM_PLACED_PBR_COMPLETE`. The exact #38 game-input fixture yielded **245 checks, zero failures**; an isolated historical pre-fix controller with the same genuine imports deliberately failed the positive assertions for each prop alone and all together.

This is a **headless material-selection regression**, not full Lake gameplay, cold game-session persistence, a production export, a Windows/Web/device result or rendered appearance proof. It does not validate whether the old tinted placement preview matches the new silhouette, how the loss of animated caustics looks in use, memory load, or the release pipeline's pinned source/artifact policy. It does not alter mandatory CI gates.
