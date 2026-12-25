# Mist Valley submission-budget candidate

Exact base f8503a6f1cc1b95641edb0b1249e42b1ce7edc3f (scenery/breakwater). Scope only Mist-specific code and tests; Jeju, breakwater, shared ScanDress/MapBase, map JSON, baked data and its keys remain unchanged. This is not RTX visual approval.

## Exact generated geometry CPU proxy

Godot 4.6.1 headless with diagnostic-only photoreal enable, exact original source-generated poses and verified original baked parts. Original GPU buffers supplied from captured CPU records because dummy rendering server cannot provide actual GPU readback. Conservative 70° vertical FOV camera frustum, configured visibility, actual geometry triangle arrays; main, mirror and two single-radius 72m shadow estimates. Actual RTX cascade counts, occlusion, draw overhead, timing and VRAM remain separate.

| View | Before M | After M | Change | Main / mirror / two shadow bounds after M | Main draw candidates before→after | Mirror draw candidates before→after |
|---|---:|---:|---:|---|---|---|
| above | 39.683 | 24.631 | -37.9% | 15.595 / 5.342 / 2.478 / 1.215 | 1974→2299 | 1152→1047 |
| bank_down | 29.252 | 18.640 | -36.3% | 4.511 / 7.779 / 3.236 / 3.115 | 171→242 | 1337→1148 |
| bridge | 38.293 | 26.242 | -31.5% | 14.157 / 5.923 / 3.179 / 2.983 | 1380→1635 | 979→871 |
| down | 40.448 | 28.128 | -30.5% | 15.895 / 6.730 / 2.845 / 2.659 | 1716→2017 | 1269→1123 |
| falls_near | 33.625 | 26.667 | -20.7% | 16.341 / 4.861 / 2.928 / 2.537 | 1406→1642 | 702→628 |
| fry | 28.596 | 19.623 | -31.4% | 6.515 / 6.988 / 3.134 / 2.987 | 379→511 | 1143→976 |
| fry2 | 26.593 | 17.531 | -34.1% | 4.728 / 7.084 / 2.921 / 2.799 | 274→375 | 1189→1035 |
| pavilion | 30.322 | 23.992 | -20.9% | 14.146 / 3.512 / 3.254 / 3.080 | 1196→1329 | 457→404 |
| pool | 35.200 | 24.622 | -30.1% | 12.514 / 6.604 / 2.845 / 2.659 | 1263→1470 | 1151→1008 |
| riffle | 32.848 | 25.247 | -23.1% | 13.182 / 5.913 / 3.143 / 3.009 | 1217→1431 | 972→868 |
| spawn | 36.788 | 26.571 | -27.8% | 14.721 / 6.347 / 2.845 / 2.659 | 1520→1788 | 1101→973 |
| wood | 27.384 | 20.250 | -26.1% | 11.111 / 3.683 / 2.869 / 2.586 | 738→803 | 425→368 |

Worst proxy down 40.449M→28.128M, still above 20M; not actual RTX. 11 standing views plus above. Node count 16,414→21,853, unknown bounds 0. The denser-partition candidate created 23,065 nodes, slight extra triangle savings; final split only for ≥10 instances, 1,212 fewer nodes. Main draw candidates still increase, mirror falls; use actual RTX p95 for acceptance. Observed baseline build 38.618s vs final 62.583s in cloud diagnostic runs (not controlled loading comparison).

## Geometry and placement invariants

- Tree: original scanned solid trees six species, same poses, L0 and original near materials, source buffer preflight with all-or-nothing fallback (never accept zero or invalid buffer). One-time static original GPU buffer read, no dynamic updates; diagnostic exact CPU buffer injection 505 eye tiles→3260 eye nodes, 505 shadow/505 mirror/168 far tiles, fallback 0. Old high/mid mesh selection and ≥12m root-relative near protection; use original L3 for camera far ≥145m, mirror ≥95m, shade ≥54m. Static final 7,998/7,998 and six raw GLB mesh/material identity 518/518 passed. CPU far original L3 shape differs (far-only; RTX visual comparison required).
- Cover: grass bank/inland 1,197/5,896, meadow125, fern4,772, herb106, shrub396 original poses and near/mid assets retained; original shoreline reflected, low-value inland omitted from mirror, near shrub shadow retained; lower grass and some meadow only when actual projected area ≥70% and extent ≥90%. Three grass far431/403/429 vs 920/917/920; meadow two accepted261/257 vs570, one rejected. All other mid meshes untouched. Original near shell/LOD ranges use shared conservative AABB and guard; no collider creation changes.
- Stones: original packed 123,891 placements across 921 source rows, exact 16-float transform/color multiset, original tier 420/90/20–22; class groups 1,316. No deletion, large stones unchanged distance, existing smaller stones use lower existing mesh earlier and shadow cull, common conservative bounds and near 2.5m protection. Original baked RNG and all source buffer records exact. Diagnostic full ground source trial 70,049/70,049.
- All 11 existing water plates retained in actual map audit, all original baked parts loaded. Exact f850 baseline vs final diagnostic A/B matched 683 collision shape/poses and collision masks, 2,886 terrain/drawn-height/cast grid points, 12 camera points, construction and motion RNG, and original baked stone data (all SHA/values identical). No common/bake/key changes.

## Acceptance

Use real 1080p RTX in the same 12 views; compare median/p95/VRAM and triangles, especially spawn/above/falls/fry. Inspect near leaves/rocks, middle forest silhouettes, reflection band, shadow contact and walking. Actual RTX 35–46M triangles, medians 29/30/28/24 ms reported by Local are not our CPU estimates. No merge/deploy.
