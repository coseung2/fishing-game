# 푸른여 상부 조타석 후보

- 범위: 기존 선상맵의 지붕에 추가하는 플라이브리지 시각 모듈. 기존 OpenSea, Angling, Lake, 공용 소품은 수정하지 않는다. 충돌·오르내리기·조작은 통합 담당이 만든다.
- 참고 자료(사진 자체를 복제/번들하지 않음): [국내 낚시 어선 및 조타실 사례, 해양수산부 귀어귀촌 자료](https://www.sealife.go.kr/cmm/fms/getPdf.do?atchFileId=FILE_000000000000000&fileSn=28#page=2), [국내 실매물 플라이브리지 28피트](https://playboat.kr/toyota-ponam28-iii/), [스포츠피싱 플라이브리지와 사다리](https://www.jecmarine.com/wp-content/uploads/2014/07/BlueWater-Mag-OBrien-47-highlighted.pdf#page=4). 형태 참고에만 사용하고 상표·사진 미포함.
- 직접 만든 절차 메시, 랜덤 고정 시드의 색/노멀/거칠기 텍스처. 새 외부 에셋·바이너리·LFS 없음.
- 지붕 중심 기준: 실제 feat/sea-boil ca1da320의 CharterBoat.gd _roof() 기준 상면 높이 3.365m, 중심 z 2.62m, 상면 3.06×4.28m. 플랫폼 2.85×3.97m는 상면에 들어가고 난간 중심 x ±1.39m도 들어간다. 새 치수가 다르면 실제 지붕 원점을 넘기고 폭·깊이 적합성을 다시 확인한다.
- 지붕 로컬 -Z가 선수, +Z가 선미. ca1da320에서 중앙 마스트 다리 x±.34, z2.95→2.70, 레이더 (0,4.30,2.50) 반경 .312, 크로스트리 y4.785가 조타·스탠드 영역과 겹친다. 구명뗏목 중심 (.78,3.625,3.55), 반경 .236도 볼스터/접근 구역에 겹친다. 마스트·레이더·안테나·구명뗏목은 통합 담당이 위치를 조정하고 저층 난간 x±1.40은 상부 난간과 중복을 제거하되 외측 집어등 x±1.70 및 브래킷·배선은 유지한다. 선미 정면 호스와 사다리 하단 접점 간섭은 통합 확인 대상으로 남긴다. 사다리 브래킷 상단은 지붕 트림, 하단은 갑판 위 .20m 벽면에 붙여 후면 창을 피했다. 본 후보는 원래 모델을 수정하지 않는다.

## 호출

```gdscript
const UpperHelm=preload("res://maps/photoreal/UpperHelm.gd")
var helm:=UpperHelm.build(boat_root, Vector3(0,3.365,2.62),1.05)
var anchors:=UpperHelm.get_anchors(Vector3(0,3.365,2.62),1.05)
# 실제 게임의 속도/RPM 값 연결은 통합 담당.
helm.get_node("SpeedGauge/Needle").rotation.z = deg_to_rad(220.0 - 260.0 * speed_ratio)
helm.get_node("RPMGauge/Needle").rotation.z = deg_to_rad(220.0 - 260.0 * rpm_ratio)
# Wheel은 고정된 경사 베이스를 보존하며 local Z 회전, 레버는 local X.
```

stand/eye/ladder_foot/ladder_landing, wheel/throttle/speed/rpm pivot 및 부모 기준 회전축은 get_anchors()로 반환. 바닥 단차는 .068m, 눈높이 1.62m. 사진 촬영 전 선미 거치대 선회/캐스트 시야, 지붕 사다리 접근·퇴출, 서서 보는 전방 시야, 캔버스 아래 머리 여유, 기존 레이더와 마스트 간섭을 검사. 조타석 상부 구조물의 범위는 원래 선미 캐스트 공간으로 돌출시키지 않는다. 실제 긴 낚싯대 궤적은 게임 통합 후 확인.

## 검증 상태

Godot 4.6.1 격리 프로젝트에서 실제 스크립트 인스턴스 생성, UpperHelmTrial 553/553 checks, 131 meshes/35,460 tris. 실제 저장소의 CharterBoat 신규 소스 ca1da320 치수 검토 완료. 설치 전 기존 옥상 기물을 재배치해야 하므로 머지 승인 아님. Forward+/RTX 실기·프레임타임·기존 게임 캐스트/충돌/시각 블라인드 리뷰는 통합 이후 필요.
