# Caddo Lake: 수면 위 낙우송과 육지의 참나무

6월 하순~7월의 캐도 호수, 맑은 저녁을 기준으로 했다. 기준 사진은 [맵 레퍼런스](../../../../../docs/references/cypress_bayou.md)의 C(부푼 밑동·가지의 모스), D(숲의 빈 공간)와 E(여름 수관)다. 사진 픽셀을 텍스처나 메시로 가져오지 않았다.

## 모델

|모델, 시드|L0|L1|L2|L3|
|---|---:|---:|---:|---:|
@TABLE@

수치는 한 그루의 모든 재질을 합친 삼각형이다. 낙우송(*Taxodium distichum*)은 높이 20.72/19.85 m 성목 두 종형, 물참나무(*Quercus nigra*)는 14.85 m다. 줄기, 큰 가지, 무릎뿌리의 모양과 시드는 1.0 그대로다(`grow.py`의 `skeleton`, `tube`).

- **잎(2.0에서 새로):** `leaves.py`가 잎을 모델링해 직교로 찍는다. 낙우송은 5~10 cm 깃털 같은 잔가지에 1~1.5 cm 바늘잎이 두 줄로 난 62 cm 가지 끝 네 가지, 물참나무는 4~8 cm 주걱 모양 잎이 달린 56 cm 가지 끝 네 가지다. 먼 단계용으로는 같은 가지 끝을 다시 모아 찍은 1.4~1.5 m 가지를 쓴다. 이 사진을 [공용 카드 방식](../../sprays/README.md)으로 원래 잔가지에 단다.
- **스패니시 모스:** 가는 줄기 120가닥에 굽은 잎을 단 커튼 12장을 찍어, 원래 자리 72곳과 모든 가지를 따라 늘어뜨린다(낙우송 한 그루에 680장 남짓). 나무마다 달린 양이 다르다.
- 1.0의 닫힌 입체 잎판(잔가지 하나가 판 하나)과 굵은 모스 줄기는 가까이서 30~80 cm짜리 초록 판으로 보여 걷어 냈다.
- 낙우송 껍질: [Metasequoia Bark](https://polyhaven.com/a/metasequoia_bark), Charlotte Baglioni, CC0. 근연 낙엽침엽수의 스캔이다. 물참나무 껍질은 [Jolcham Oak Bark 01](https://polyhaven.com/a/jolcham_oak_bark_01)(CC0)을 재사용한다. 출처와 해시는 [scan.json](../../../../assets/photoreal/cypress/trees/scan.json)에 있다.

## 맵 연결

`CypressTrees.wet(world, full, knees)`와 `inland(world, oaks)`는 맵이 정한 자리를 받아 그리기 노드만 만든다. 좌표 추첨 순서, `_trunks`, 캐스팅, 충돌은 맵 것이며 바뀌지 않았다. 나무 1,104그루가 모두 네 단계를 쓴다(22, 54, 100 m에서 바뀐다). 줄기와 잎 모두 거리 경계에서 단번에 바뀐다(화면 디더 없음). 반사 카메라는 54 m 안의 나무를 셋째 단계로, 그 밖은 화면과 같은 메시로 본다. 그림자는 72 m 안에서 전용 메시 하나가 맡는다. 100 m 바깥 원경(`CypressRidges.gd`)도 같은 나무의 먼 단계(`CypressTrees.far`)를 세운다.

## 재현과 검증

```sh
python tools/scenery/cypress/trees/leaves.py
python tools/scenery/cypress/trees/grow.py
python tools/scenery/cypress/trees/check.py --json tools/scenery/cypress/trees/geometry_checks.json
godot --headless --path . --import
godot --headless --path . --script res://tools/scenery/cypress/trees/TreeTrial.gd
godot --headless --path . --script res://tools/scenery/cypress/trees/StandBudget.gd
```

`check.py`는 줄기의 열린 간선과 뒤집힌 면이 0이고 부피가 양수인지, 단계가 바뀔 때 가리는 넓이가 -10%~+14% 안인지 본다. 지금 값은 [geometry_checks.json](geometry_checks.json)에 있다. 화면 판정과 프레임 시간은 Forward+ 캡처(`tools/scenery/look`)로 한다.
