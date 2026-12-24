# 카심부 여울 앵글러 암반 발치 (후보 V2)

RTX 피드백: 시작 지점에서 기존 검은 판 3개가 판때기처럼 보인다. 실제 지점의 암반 형태·암색은 기존 카심부 레퍼런스(볼타 그란지 건기)와 dark_rock 스캔 출처를 그대로 따른다. 새 외부 사진·모델·텍스처는 가져오지 않았다.

- 기존 세 slab의 변환과 물리 BoxShape3D 크기를 그대로 둔다. 첫 암반 크기 5.4×.6×4.4m, 중앙 높이 .3m, yaw .25rad; 둘째 2.8×.5×2.4m, 중앙 높이 .18m, yaw −.3rad와 기존 roll; 셋째 3.2×.6×2.6m, 중앙 높이 .38m, yaw .5rad와 기존 pitch. 지형, 캐스트 차단, 어군, 소품, RNG는 수정하지 않는다.
- 시각 메시: 둘레 48개 정점, 상면 6개 동심 격자, 하부 8개 풍화/층리 링. 상면은 충돌 상면 아래로 최대 .012m, 모서리 x/z 각각 .010m 이내, 코너 최대 .01415m 후퇴. 두께층 아래쪽은 15.5cm까지 깎이고 5.5cm까지 밀려 나오는 자연 침식/파단 형태. 닫힌 바닥, 각 층의 개별 노멀로 깎인 사면을 입체화한다. 새 충돌을 추가하지 않는다.
- 2단 world triplanar 기존 dark_rock 스캔 ALBEDO/NORMAL/ARM. 물선은 완만한 거칠기 변화(건조 최소 .64, 젖음 최소 .38)로 처리하고 젖은 상면을 검은 유광 판으로 만들지 않는다. 출처/해시는 기존 fishing_3d/assets/photoreal/SOURCES.md에 있다.
- 전용 호출: scanned 경로에서만 기존 slab 호출과 같은 transform/size/material 인수로 `CasimbuShelfRock.replace_visual(world, xf, size, rock, id)`. 내부에서 `solid_at(xf,size)` 하나 호출한다. unscanned는 기존 slab 경로. 실제 암반 발자국 메타 casimbu_rock.
- Godot 4.6.1 격리 테스트 UpperHelm와 별도. 18,751/18,751 checks, 총 4,032 triangles, 585 실제 삼각형 광선 샘플 최대 시각/충돌 수직 단차 .010724m. 기존 발치 3곳 collision=.600m, visual=.599143/.590935/.594809m, eye=2.220m. 모든 메시간 닫힘/각 공유 변의 반대 방향, 양의 체적, 노멀 방향, 변환·충돌 동일성 확인.
- 기존 프로젝트에서 `--headless --audio-driver Dummy --script res://tests/CasimbuShelfRockTrial.gd`로 같은 시험을 재현 가능. 통합 후 실제 Walker/캐스트 회귀와 Forward+ 셰이더 검사 및 1080p RTX 고정 카메라 11뷰 확인 필요. 소프트웨어 구조 통과는 화면 승인 아님.

## V3 · actual RTX feedback
Base 01f8aa934876e3903cfd8ac603be17871130a5d0. Original three box colliders, transforms, standing top d=0.6 m, and all original top vertices unchanged; side ring resolution doubled from 48 to 96 with connected closed transition, short discontinuous beds, depth irregularity, undercuts and chipped faces. Real 6,336 triangles total (previous 4,032). Separate band normal groups avoid inverted average normals. First candidate with one smooth group failed 12 normal-agreement checks; corrected geometry passes actual Godot 4.6.1 29,119/29,119, 585 original support rays, maximum visual-to-collision gap 10.723889 mm (same as prior), identical three stance heights/visual tops. No physics, RNG, cast or common shader changes.
Shelf-only material blends existing dark_rock and seaside_rock attributed CC0 scans with actual PBR normal/ARM, neutral mineral-weathered patches, short irregular fracture strata and wet line. seaside_rock is a material proxy, not an Xingu field scan. Source 64×64 linear median sample estimates .01188 dark and .05235 weathered. Side mix 35–75%, top 8–28%, wet gradually darkens to .70, target dry-side median linear reflection .022–.035 (estimate, not measured image). Real RTX same locked pool_near/spawn and oblique near view for dry/wet and contact, p95/VRAM remain required.

## V4 · actual review shape targets

On unchanged support slabs, irregular overlapping rounded closed rock masses (5/3/3) cover the recessed river-side face; nominal corner arc radius 11–20cm, actual horizontal size 0.5–2m, all masses inside original collider and lower than stance. 9,504 triangles total, 43,414/43,414 Godot 4.6.1 checks (585 exact support rays, max gap 10.723889mm; all three stance positions unchanged). Weathered stone is the major dry surface; dark/wet region only at actual water datum. Conservative gross non-downward triangle area below maximum wet threshold: 2.603%, 9.706%, 1.367% per slab (each <30%). This is a geometry/material eligibility bound, not actual shadowed black pixel coverage. Existing CC0 scans/texture assets only. Actual RTX approval, visible material color, p95 and VRAM remain pending.
