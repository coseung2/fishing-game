# 새 어종 추가하기

1. 재사용이 허용된 옆모습 사진을 고르고 저작자와 라이선스를 확인한다. CC BY-SA처럼 결과물에 같은 조건을 요구하는 사진은 쓰지 않는다.
2. `<이름>.json`에 사진을 폭 2000px로 맞춘 기준의 좌표를 적는다. 지느러미를 뺀 등선과 배선, 몸통 반폭, 눈, 입, 지느러미 다각형, 출처가 필요하다.
3. Blender 4.5에서 만든다.

   ```sh
   blender -b --factory-startup -P tools/fish/build_fish.py -- tools/fish/<이름>.json <사진> <출력 폴더>
   ```

4. GLB와 webp 3장을 `catch/models/`로 옮겨 가져오고, webp는 밉맵을 켠다.
5. `catalog.json` **맨 끝**에 행을 더한다. 행 순서가 저장 ID이므로 순서를 바꾸거나 지우지 않는다.
   - `nominal_cm`: 보통 크기. 치어, 성어, 대물, 트로피 기준이 여기서 나온다.
   - `young_model`: 어릴 때 무늬가 아주 다르면 치어용 모델을 따로 지정한다.
   - `looks`: 크기군별 색과 무늬 조정.
   - `vary`: 같은 종 안의 개체 차이. `build` 체형, `shift` 무늬 위치, `marks` 부위별 무늬 진하기, `blotch` 얼룩, `freckle` 점, `warmth` 색감.
6. `Credits.txt`에 출처를 적고 `FishModelTrial`, `SizeClassTrial`, `IndividualTrial`을 실행한다.

기존 5종의 원본 그림은 `sources/`에 있다. 나머지 사진은 저장소에 넣지 않고 JSON에 주소만 남긴다.
