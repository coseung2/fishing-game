# 산빛 저수지 그래픽 적용 계획

[GLSL Studies 기준 리비전](https://github.com/gokayfem/glsl-studies/tree/fbd8580b87b6b29578f3a4a0f9249128a7de64c9)에서 경로 1,123개(.glsl, 변형·공용 포함)를 분류하고 아래 예제의 표현 방식을 검토했다. 원본 장면이나 함수를 복사하지 않고 Godot 좌표계에 맞게 다시 구현한다. 원문 재사용 시 MIT 및 THIRD_PARTY_NOTICES 확인.

| 참고 예제 | 적용 범위 | 확인할 동작 |
|---|---|---|
| liquids 14 Rain rings / 01 Impact splash | 입수·입질·회수 | 이전 파동이 지워지지 않고 물방울은 수면으로 복귀 |
| liquids 07 Kelvin ship wake | 파이팅 | 이동 반대쪽 V자 흔적, 잠수·정지 시 감쇠 |
| animal 13 Fish scales | 획득·관상 | 머리와 꼬리는 제외하고 멀리서 무늬 감쇠 |
| water 209 Caustic lace | 수족관 | 배경과 물고기에 흐르는 빛, 획득 화면 제외 |
| volume 253 Height fog | 저수지 | 낮은 시선의 먼 수면에만 옅은 안개 |
| leaves 10 Grass blade | 호안 | 뿌리 고정, 끝이 바람에 흔들림. 젖은 지면과 연결 |

웹 단일 스레드·Compatibility 유지. 화면 전체 레이마칭이나 다중 패스는 제외한다. G로 기존 그림자·반사 해상도와 추가 효과를 함께 조절한다. 저장 형식과 낚시 판정은 변경하지 않는다. 회귀 검사는 Smoke, TechniqueTrial, CatchTrial 및 그래픽 실행, Web 내보내기로 한다.
