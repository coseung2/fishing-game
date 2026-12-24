# 낙우송 호수 존보트: bf523647 후보 개선

기준 `bf52364759e1a34283a68ef3351e36d9baa179bf`의 이미 승인된 단일 존보트 스팟. 캐도 호수 [사진 H](../../../../../docs/references/cypress_bayou.md)는 알루미늄 보트의 주변 환경 참조(텍스처로 복제하지 않음). 동일한 `jon_edge` 눈 `(3.2,2.52,-.8)`, 회전 `(-26,-119,0)`와 조명/수면을 유지하고 동일한 RTX 1080p 컷으로 확인한다. 실기 시각 승인과 FPS/PresentMon p95/VRAM은 별도 게이트다.

## 고친 것 / 지킨 것

- 기존 평저, 떠 있는 형상과 실제 선수 계류고리를 유지. 길이 방향 41개, 높이 방향 13개 실제 닫힌 11mm 두께 압착판, 두 개의 부서지지 않는 압착 비드, 실제 8mm 안팎의 국소 덴트 및 좌우 20개 추가 리벳. 기존 속골·좌석·모서리·선수 및 총 외형은 그대로. 기존 선외기의 몸체를 별도 비금속 커버로 분리하고 고무 개스킷·환기 돌출부·래치·실체 하부 피벗/볼트·19단 고무 그립을 추가. 기존 샤프트/반환판/3엽 프로펠러/클램프/선수 눈은 원형 그대로 실제 3D 부품이다. 새 runtime RNG, physics, cast, 외부 모델이나 LFS 없음.
- 기존 `jon` pose 정확 `(6.2,.21,1.2)`, yaw `.08`, float `.7`, bow eye `(0,.235,-2.106)`, dock `(4.38,DECK+.095,-.6)`, 기존 Painter 10-link와 draw/seed 유지. 옛 시험의 `.0` 위치만 최신 Local 소스에 맞춰 `.21`로 바로잡는다. 다른 맵이나 roof/pile/wood/foliage 공통 재질을 변경하지 않는다.
- `JonFinish.gdshader` 및 `CypressProps.gd::mesh`의 `kind=='jon'` 경로만 새 PBR. 기존 스캔의 rust/green **색을 알루미늄이라고 주장하지 않는다**. [Rusty Metal 02](https://polyhaven.com/a/rusty_metal_02) 실제 사진 CC0의 grayscale 마모·노멀·ARM을 산화·긁힘 질감 프록시로 사용, 중립 알루미늄 반사색 및 금속성 .66–.97(실효 .93 기준 산화/흘수 감산), 거칠기 .32–.72, 도막 아닌 실제 금속 물성 적용. 스캔 고주파를 축 방향으로 늘리고 인접 샘플 차이로 좁은 방향성 긁힘만 추출, 넓은 띠 없이 실제 노멀 유지. 현 수면 y=0에 근처 금속만 얕은 젖음, 선체 낮은 부위의 과거 흘수선은 실제 스캔 산화 마스크로 제한. 철물, 부분 벗겨진 좌석 도장, 검은 작은 커버, 고무 각각 물성 분리. [Green Metal Rust](https://polyhaven.com/a/green_metal_rust)의 기존 CC0 노멀/ARM/색 미세 변화는 비선체 부품에 재사용한다. 면 전체의 거친 철 녹 주황색이나 플라스틱 단색은 피한다. 이는 실제 알루미늄 원판을 스캔한 PBR이라고 주장하는 자료가 아니다.
- ambientCG Metal050C도 CC0 알루미늄 긁힘으로 검색됐으나 공식 페이지에서 절차적(procedural)이라고 명시하므로 새 LFS를 추가할 실사 스캔보다 낫다고 판단하지 않아 사용하지 않았다.

## 실제 바이트와 출처

재사용 스캔의 원본 JPG SHA-256은 `assets/photoreal/SOURCES.md`. 이미 존재하는 실제 변환 WebP SHA-256:

|자산|색|GL 노멀|ARM|
|---|---|---|---|
|green_metal_rust|2cb3d1574f7882455127c3ff6cf6583dd632e0dde9d6f7b6a6e34ee6ef3365ca|4b41e7f8db0d11639d871347648bd2b68d0af21c662ee8bcf28a6d9628bdea5a|88f905931360c6283f3e6b92ef566301340e30cce599a7fb94d8b90749b61efe|
|rusty_metal_02|b7a48dc20d5d93e778e7ee44670d8ab2751142b7e1dc4a14a269a2e6162aaa8c|1d0523847224cf66c4559bc7bcc183699d915379627f5e68ee301b736f44b6aa|6c4d007bbe764cc6cdd238e35ff08a09d5a46a60853572927e3f9ba3a27b2f6b|

`jon.obj` 903,017 bytes SHA-256 `f09d1f09aa58eb9b06e8f305a1dc15b0db47ed046ac172c697cdfec22864ca3c`. 113개 닫힌 양의 체적 부품, 11,078 tris, 5 material slots(이전 76부품/5,282tris/3슬롯); 원래 OBJ AABB 양끝 `(-.78077,-.36696,-2.1205)` / `(.78077,.66656,2.538)` 5자리 그대로. 독립 실제 OBJ 측점: 우현 8.066mm, 좌현 8.670mm 국소 눌림. LFS 1,246/1,246 실제 파일 해소 확인, 신규 LFS 0.

빌드: `python tools/scenery/cypress/props/bake.py --only jon`. Godot 4.6.1 정확한 전체 프로젝트 import 및 `tools/scenery/cypress/props/Trial.gd`의 형태/재질/접지/20 collider/7 tread/float/rope/cast/RNG 시험과, 별도 실제 marina OBJ/재질 fresh-import 검사를 판정 자료로 남긴다.

## 실제 Godot 4.6.1 검사 결과

- 별도 정확한 marina OBJ·셰이더·기존 PBR만 복사한 프로젝트에서 Godot 4.6.1 `14d19694e` **fresh import 성공(exit 0)**. 실제 unique LOD0 104,492 tris. 실제 임포트 선체 눌림 우현 8.074mm, 좌현 8.654mm. 같은 기본 형상 치수·5개 jon finish isolation·실제 스캔 채널·법선/감기/접선 통과. 기존 full fixture 그대로 260/261; 단 하나는 이번 작업 전부터 존재하는 `bait_shop`의 오래된 기대 42,562 vs bf523647 원본 43,554 tris. 원본 및 작업 파일 모두 43,554 faces, 동일 SHA-256 `26ccdd40709e2aab2f846ed4f979394565b0a1b94097b3f49def8c1e346ab76c`, `git diff --quiet`; 해당 fixture를 **폐기 가능한 isolated 시험 복사본에서만** 정확한 43,554로 조정하고 재실행하면 261/261(exit 0). 이후 커밋 `05ed0fa5`가 저장소의 `tools/scenery/cypress/props/Trial.gd` 기대값도 실제 모델에 맞춰 43,554로 고쳐, 현재 시험 261/261은 그 값을 쓴다.
- 전체 프로젝트 import가 unrelated `open_water.ogg`에서 장시간 20% 정체해 중단. 그러나 위 fresh import의 exact byte-identical props artifacts만 이 private full worktree의 캐시에 복사하고 pinned Godot로 실제 소스 `tools/scenery/cypress/props/Trial.gd`를 직접 실행함. **406/407, exit 1**: 위와 동일한 기존 bait_shop stale fixture 단 1건 외 실패 없음. 즉 **146/146 전체 상호작용 계약 PASS**. `scanned=false/true` 각각 20 collider, 7 tread, construction RNG 3799426286101438904 / 1267223913345366553, motion RNG 7876114888984157585, boat track 328.216791152954 모두 기준과 일치. y=.21, yaw .08, float .7, 실제 선수 눈/rope 동기화, spawn/reset 및 cast 통과. 전체 프로젝트의 모든 에셋 import 완료로 주장하지 않는다.
- 새 셰이더의 pinned Godot 생성 UID `uid://b8lxd8aga7f4j` 포함. 기존 `jon.obj.import` 변경 없음. 신규 LFS 0, 다른 소품/공용 파일 변경 없음. RTX Forward+ 동일 `jon_edge` 실기 A/B, 금속 반사/물가 접촉/긁힘 외관, FPS/p95/VRAM은 미검증.
