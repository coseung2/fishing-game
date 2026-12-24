# 후지 수목 중간 밀도 RTX A/B 후보

- Exact parent / rollback: d417a0be0c95a103562ca2ce5aac57f415db48b1.
- 별도 detached worktree; 기존 delivered branch 및 공용 파일 변경 없음.
- 사용자/Local 변경 기준: 기존 CPU 3M 상계는 계측하되 실제 1080p median frame ≤20ms 측정 후보 허용. p95·VRAM 별도 보고. 실제 시각 판정은 아직 HOLD, RTX 실측 미검증.
- 실제 physical maple leaf 5.015–5.796cm 유지. Hero L0–L3, grove close, far envelope actual serialized mesh arrays exact d417 unchanged. Near/mid nested actual leaf IDs, 원 소켓·부모 가지 및 geometry 유지; 임포스터는 65m 이전 없음.
- Maple grove near 13,992 tri (4,776 wood +9,216 leaf /1,536 leaves), mid7,994 (3,170+4,824 /804 leaves). Pine near13,784 (5,984+7,800 /1,950 needles), mid7,994 (3,894+4,100 /1,025 needles). Far 742/552 tri unchanged.
- 전체 5,315 near/mid actual units: socket bracket≤5.21mm, 0 disconnected, positive-volume/topology/winding defects 0. Maple G/R median .09747 both, four actual pigments retained (near334/556/498/148; mid170/288/284/62). Compared d417 mid median .18249 tint imbalance resolved.
- Original 3M CPU pre-discard gate is not relaxed: first actual 11-view result peak5,451,334 maple_crown only exceed (1/11), other views <=2,506,816. This is NOT FPS. Maximum mirror1,698,318, max single-shadow bound871,672. Final exact shader rerun same geometry separately recorded.
- Near→mid measured max absolute area loss: maple <=13.9% (IoU≥.828), pine <=20.3% (IoU≥.777; old .8 threshold still FAIL). New 25% area criterion is tracked separately from original strict ±8%/IoU .8.
- Far original unweighted 13m diagonal gain38.1% maple/35.0% pine exceeds25. Height-derived, smooth 7→13m actual envelope face normalization only in far shader after65m, no camera-specific exception. 7m unchanged; adaptive 7/10/13m 8-yaw far max abs area21.87%, with low IoU .36–.46 still visual HOLD. CPU matches shader texel hash and face weights.
- Exact 4.6.1 TreeTrial 504/504, shader errors0. All final reports and raw SHA/size manifest separate, no push/merge.

## 재현
Start exact d417 tree assets with all raw GLB+atlas present, copy them to alternate output:
`grove_density.py --assets ALT --near-cap 14000 --mid-cap 8000` then
`grove_transition.py --assets ALT`.
Existing dense atlas, hero and close/far geometry unchanged. New sparse atlas is actual selected mid source foliage and twig silhouettes from same real models and existing CC0 bark, no external material/model added.
`grove_density_check.py --baseline BASE --assets ALT --json REPORT`.

## 최종 동결
최종 height-adaptive shader Godot4.6.1 TreeTrial 504/504 (shader error0), full-world 11-view 원래 3M gate peak5,451,334 / 1 view exceed, 기존 수치 동일. 최종 actual 7/10/13m ×8 yaw 모든 18 전환 group area≤25% PASS; 원래 strict mask는 FAIL 그대로. 75→135m 15m step 정규화 max area 변화 maple15.759%, pine11.906%, 모두25% 이하. 실제 movement/median/p95/VRAM은 RTX 실기 요청.
