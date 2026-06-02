# Phase 3 · 5 · 6 — 계획명세 (GPT-5.5 Codex Approved)

> 최종 승인일: 2026-06-02, GPT-5.4-codex **APPROVED**

## 개요
- **프로젝트**: Fishing Aquarium Tycoon (Godot 4.6.2, gl_compatibility, _draw() 기반)
- **선행 완료**: Phase 1 (WaterDepthLayer wave line), Phase 2 (7단계 컬러맵), Phase 4 (1인칭 뷰 멀티 wave + 수심색)
- **Godot 4 API 주의**: `clampf()`→`clamp()`, `smoothstep(edge0, edge1, x)`

## 실행 순서
```
Phase 3 (fallback depth) → Phase 5 (WaterSurfaceEffect) → Phase 6 (transition)
```

각 Phase 완료 후 `rtk hermes chat -q '...' --provider openai-codex --model gpt-5.4-codex -Q` 검수

---

## Phase 3 — Fallback 경로 물 시각화 개선

### 작업
1. `_cached_map_data` 변수 추가 (Main.gd)
2. depth_layer 기반 물색 rect로 fallback 개선
3. 캐시 없으면 기존 하드코딩 rect 유지

### 위험도: 매우 낮음

---

## Phase 5 — WaterSurfaceEffect 독립 노드

### 새 파일
`scripts/views/WaterSurfaceEffect.gd` (class_name WaterSurfaceEffect)

### 설계
- `set_map_data()`에서 물 타일 수집 + ripple seeds 생성 (30% limit, 400 max arcs)
- `_process()`: FPS < 30 시 격프레임 스킵
- `_draw()`: 반투명 draw_arc 잔물결
- `z_index = -179` (WaterDepthLayer -180보다 위)
- Main.gd: `_create_world_map_layer()` + `_update_region_world_nodes()`에 연동

### 위험도: 중간 (성능 예산 보호됨)

---

## Phase 6 — 지역 전환 물색 천이

### WaterDepthLayer.gd 변경
- `_current_palette` 영구 저장 (transition 완료 후 유지)
- `_get_current_palette()`: transition 중 lerp, 아니면 _current_palette 반환
- `transition_palette(region_key, duration)`: _from=_get_current_palette(), _to=_palette_for_region()
- `_process()`: transition 완료 시 `_current_palette = _to_palette`
- `_palette_for_region()`: polar/equatorial/temperate 3종

### Main.gd apply_region() 호출 순서 (★중요)
```gdscript
depth_overlay.transition_palette(region_key, 0.5)  # 1순위
depth_overlay.set_map_data(map_data)                # 2순위
```

### 위험도: 낮음

---

## 승인 이력
| 버전 | 결과 | 이슈 |
|------|------|------|
| v1 | NOT APPROVED | z_index 역전, 호출순서 오류, clampf(), map_data null, 성능예산, 메서드명 |
| v2 | NOT APPROVED | palette revert, smoothstep 인자수 |
| v3 | **APPROVED** ✅ | wave_speed 변수 누락 수정 |
