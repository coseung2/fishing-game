# Fishing Game

## 실행

Windows에서 `Play.cmd`를 더블클릭하면 설치된 Godot 4.6으로 게임이 열립니다.

- WASD 이동 · 물가에서 F 또는 마우스 홀드로 캐스팅 준비, 떼면 투척
- F/좌클릭 훅셋 · 좌클릭 홀드 릴 감기 · 마우스 방향 대응 · 우클릭 로드 들기 · 휠 드래그
- Q/E 미끼 · C/Shift+C 수심 · 2 수족관 · 화면 하단 버튼으로 전시/판매/확장/교배
- F10 소리 · F11 전체화면 · Esc 저장 후 메뉴

전체 목표는 진행 중입니다. 최신 검증과 남은 작업은 `NEXT_SESSION_HANDOFF.md`의 2026-10-03 기록을 참고하세요.

Production target for a Godot fishing aquarium game.

## Current Root

- Active project root: `C:\Users\심보승\Desktop\Projects\fishing game`
- Godot project: `godot_fishing_aquarium`
- GitHub backup: https://github.com/coseung2/fishing-game
- Old Obsidian Vault copy: `C:\Users\심보승\Desktop\Obsidian Vault\fishing game` should be treated as obsolete/archive unless explicitly re-verified.

## Read First

1. `README.md` - current root, source of truth, and document map.
2. `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` - asset pipeline handoff for Hermes and future agents.
3. `NEXT_SESSION_HANDOFF.md` - compact session-start state.
4. `TODO.md` - next executable actions.

## Source Of Truth

- `godot_fishing_aquarium/` is the playable game project.
- `art_sources/PRODUCTION_ASSET_PLAN.json` is the production asset manifest.
- `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` describes image generation, postprocessing, RunPod/LTX, and modular fish/breeding asset flow.
- Generated or local-only work folders such as `reports/`, `outputs/`, `runpod_jobs/`, and `art_sources/generated/` are intentionally ignored by git.

## Current Bottleneck

Production work should focus on gameplay polish, fishing UX clarity, modular fish/breeding assets, and verification discipline.

Use this command for non-completion verification:

```powershell
python tools\run_verification.py --strict-assets --assert-targets
```

Use strict completion only when handoff and goal documents are intentionally updated:

```powershell
python tools\run_verification.py --strict-completion
```

## Document Roles

- `CHANGELOG.md` records factual project history.
- `TODO.md` should contain only current next actions.
- `NEXT_SESSION_HANDOFF.md` is the compressed startup brief for the next session.
- Asset production details belong in `docs/HERMES_ASSET_PIPELINE_HANDOFF.md` or the asset manifest, not duplicated across every handoff note.
