# CI 실행 시간 근거 (2026-12-29 UTC)

최근 성공한 PR #414~#418의 5개 실행에서 45개 성공 작업, 866개 시험 명령을 읽었다. 아래 시간(초)은 GitHub Actions 로그의 시작 시각 간격이다. 로그 버퍼링 때문에 0초도 존재하며 CPU 시간이나 API 정밀 단계 종료 시각은 아니다. 실패·생략 작업은 측정 대상이 아니다. 원본 로그는 각 작업 링크에서 확인한다.

## 작업·단계별 시간 (초)

| PR / run | 작업 / job | 전체 | 준비 | 단계별 초 (실행 순서) |
|---|---|---:|---:|---|
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [contracts](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162694578791) | 24.4 | 0.7 | checkout 7.9, contract run 15.6, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [native-core](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162694579246) | 32.8 | 1.0 | checkout 1.3, install Rust 14.1, cache 2.4, core tests 11.6, build 0.8, seal 0.1, upload 1.4, postcache 0.1, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [import-seed](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162694579403) | 475.4 | 0.9 | light checkout 1.5, key 0.0, exact cache lookup 0.3, hydrated checkout 37.5, seed+validate 419.2, publish 15.6, post hydrated checkout 0.2, post lightweight checkout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [windows-export](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162699564610) | 113.4 | 1.1 | checkout 34.0, restore 18.4, export 58.4, upload 1.1, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [shader-check](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162699564704) | 722.8 | 1.1 | checkout 34.4, restore 27.9, shader cache 0.3, apt 13.6, run 642.0, upload 1.8, postcache 1.4, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [trials (2)](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162699564719) | 1471.8 | 1.2 | checkout 27.7, restore 15.9, gate 1425.7, upload 1.1, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [look](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162699564747) | 1291.8 | 1.0 | checkout 27.7, restore 16.8, shader cache 0.2, apt 13.5, run 1228.5, look upload 1.8, evidence upload 1.6, postcache 0.6, postcheckout 0.2 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [trials (1)](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162699564878) | 1215.4 | 2.8 | checkout 56.7, restore 32.2, native download 1.6, gate 1119.8, upload 2.2, postcheckout 0.1 |
| [#418](https://github.com/coseung2/fishing-game/actions/runs/52580055203) | [verify](https://github.com/coseung2/fishing-game/actions/runs/52580055203/job/162715121922) | 9.4 | 1.0 | preflight 0.0, checkout 5.6, evidence download 0.7, look download 1.0, native download 0.5, revalidation 0.5, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [import-seed](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162683609845) | 391.1 | 0.8 | light checkout 1.1, key 0.0, exact cache lookup 0.2, hydrated checkout 29.5, seed+validate 348.2, publish 10.9, post hydrated checkout 0.2, post lightweight checkout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [contracts](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162683610478) | 21.8 | 0.7 | checkout 6.4, contract run 14.6, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [native-core](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162683610509) | 65.8 | 1.0 | checkout 1.3, install Rust 18.1, cache 0.3, core tests 16.4, build 22.8, seal 0.1, upload 1.5, postcache 4.3, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [windows-export](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162687754117) | 117.8 | 1.0 | checkout 26.7, restore 23.8, export 65.3, upload 0.8, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [shader-check](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162687754196) | 620.4 | 1.0 | checkout 48.5, restore 28.6, shader cache 0.4, apt 13.7, run 523.9, upload 2.1, postcache 2.0, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [look](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162687754197) | 966.4 | 0.9 | checkout 26.7, restore 23.3, shader cache 0.2, apt 10.8, run 900.6, look upload 1.6, evidence upload 1.3, postcache 0.7, postcheckout 0.1 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [trials (1)](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162687754322) | 1257.6 | 1.6 | checkout 48.2, restore 27.9, native download 1.4, gate 1176.1, upload 2.0, postcheckout 0.3 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [trials (2)](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162687754383) | 1458.4 | 1.2 | checkout 26.0, restore 15.0, gate 1414.8, upload 1.1, postcheckout 0.2 |
| [#417](https://github.com/coseung2/fishing-game/actions/runs/52576968948) | [verify](https://github.com/coseung2/fishing-game/actions/runs/52576968948/job/162702996972) | 13.1 | 1.3 | preflight 0.0, checkout 6.4, evidence download 1.5, look download 2.2, native download 1.2, revalidation 0.3, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [import-seed](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162661287749) | 497.3 | 1.0 | light checkout 1.7, key 0.0, exact cache lookup 0.4, hydrated checkout 53.3, seed+validate 422.8, publish 17.6, post hydrated checkout 0.2, post lightweight checkout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [contracts](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162661288134) | 19.1 | 0.6 | checkout 5.5, contract run 12.9, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [native-core](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162661288202) | 61.8 | 1.1 | checkout 1.4, install Rust 15.1, cache 0.4, core tests 17.4, build 19.3, seal 0.1, upload 2.1, postcache 4.8, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [shader-check](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162666787943) | 838.5 | 0.9 | checkout 29.5, restore 15.9, shader cache 0.3, apt 14.1, run 775.1, upload 1.6, postcache 0.9, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [windows-export](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162666787968) | 110.6 | 0.8 | checkout 28.2, restore 23.8, export 56.8, upload 0.8, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [look](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162666788128) | 1298.5 | 1.0 | checkout 49.2, restore 24.1, shader cache 0.4, apt 13.0, run 1203.9, look upload 3.0, evidence upload 2.2, postcache 1.6, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [trials (1)](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162666788145) | 1232.1 | 2.5 | checkout 56.3, restore 45.9, native download 1.7, gate 1123.1, upload 2.4, postcheckout 0.1 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [trials (2)](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162666788159) | 1155.8 | 1.2 | checkout 49.3, restore 32.2, gate 1070.9, upload 2.0, postcheckout 0.2 |
| [#416](https://github.com/coseung2/fishing-game/actions/runs/52570576781) | [verify](https://github.com/coseung2/fishing-game/actions/runs/52570576781/job/162680836972) | 15.6 | 1.6 | preflight 0.0, checkout 8.3, evidence download 1.4, look download 2.2, native download 1.1, revalidation 0.7, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [import-seed](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162645803314) | 477.0 | 0.9 | light checkout 1.5, key 0.0, exact cache lookup 0.3, hydrated checkout 36.3, seed+validate 422.1, publish 15.4, post hydrated checkout 0.2, post lightweight checkout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [contracts](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162645803838) | 26.6 | 2.2 | checkout 9.8, contract run 14.4, postcheckout 0.1 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [native-core](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162645803882) | 71.2 | 1.0 | checkout 1.9, install Rust 16.2, cache 0.3, core tests 20.7, build 24.4, seal 0.1, upload 1.7, postcache 4.6, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [windows-export](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162650988784) | 122.4 | 1.4 | checkout 32.0, restore 22.1, export 65.9, upload 0.9, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [shader-check](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162650988840) | 762.0 | 1.0 | checkout 47.3, restore 22.5, shader cache 0.4, apt 12.5, run 673.9, upload 2.2, postcache 2.0, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [trials (2)](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162650988844) | 1088.5 | 1.5 | checkout 47.4, restore 24.2, gate 1013.6, upload 1.7, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [look](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162650988966) | 966.4 | 2.8 | checkout 30.3, restore 18.6, shader cache 0.2, apt 33.9, run 877.2, look upload 1.7, evidence upload 1.2, postcache 0.6, postcheckout 0.1 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [trials (1)](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162650989013) | 1212.6 | 2.2 | checkout 53.1, restore 31.2, native download 1.5, gate 1122.1, upload 2.2, postcheckout 0.2 |
| [#415](https://github.com/coseung2/fishing-game/actions/runs/52566139956) | [verify](https://github.com/coseung2/fishing-game/actions/runs/52566139956/job/162664093118) | 21.2 | 2.5 | preflight 0.7, checkout 10.1, evidence download 2.2, look download 3.5, native download 1.6, revalidation 0.4, postcheckout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [contracts](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162622393225) | 22.6 | 0.7 | checkout 6.8, contract run 14.9, postcheckout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [native-core](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162622393558) | 27.0 | 0.6 | checkout 0.9, install Rust 7.4, core tests 17.9, postcheckout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [import-seed](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162622393842) | 348.8 | 1.7 | light checkout 3.8, key 0.5, exact cache lookup 0.2, hydrated checkout 26.7, seed+validate 304.4, publish 11.3, post hydrated checkout 0.1, post lightweight checkout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [shader-check](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162626327798) | 770.8 | 0.9 | checkout 26.9, restore 15.6, shader cache 0.2, apt 12.7, run 711.9, upload 1.5, postcache 0.9, postcheckout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [windows-export](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162626327924) | 125.6 | 1.0 | checkout 27.2, restore 24.7, export 71.4, upload 0.9, postcheckout 0.3 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [look](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162626327982) | 975.7 | 2.3 | checkout 53.8, restore 33.3, shader cache 0.3, apt 31.0, run 847.8, look upload 3.1, evidence upload 2.0, postcache 1.8, postcheckout 0.1 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [trials (1)](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162626328019) | 1056.8 | 0.8 | checkout 27.8, restore 22.4, gate 1004.7, upload 1.0, postcheckout 0.2 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [trials (2)](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162626328141) | 1224.9 | 2.3 | checkout 54.4, restore 34.2, gate 1131.2, upload 2.7, postcheckout 0.1 |
| [#414](https://github.com/coseung2/fishing-game/actions/runs/52559424207) | [verify](https://github.com/coseung2/fishing-game/actions/runs/52559424207/job/162639772828) | 12.8 | 1.0 | preflight 0.0, checkout 6.5, evidence download 1.7, look download 3.0, revalidation 0.4, postcheckout 0.2 |

## 시험 명령별 시간 및 정확한 전후 배정

모든 Classic 시험 168개는 기존과 새 계획에 정확히 한 번씩 있다. 수족관 seed/reopen은 같은 묶음에서 순차 실행하고 native 4명령은 첫 묶음의 Classic 이후 실행한다. #414에는 네이티브 단계가 아직 없었다(빈 칸). 새 묶음의 실제 호스팅 실행은 아직 하지 않았다.

| 시험(파일 stem, 특수 단계 별도) | 이전 묶음 | 새 묶음 | #418 | #417 | #416 | #415 | #414 |
|---|---:|---:|---:|---:|---:|---:|---:|
| AquariumDecorTrial | 1 | 3 | 4.26 | 4.52 | 4.26 | 4.26 | 4.01 |
| AquariumGravelTrial | 1 | 3 | 0.26 | 0.51 | 0.26 | 0.26 | 0.26 |
| AquariumTanksTrial | 1 | 4 | 5.51 | 5.54 | 5.51 | 5.26 | 4.76 |
| BaitNotebookTrial | 1 | 3 | 66.56 | 75.71 | 66.56 | 66.82 | 55.31 |
| BakedPlacesTrial | 1 | 1 | 1.76 | 1.89 | 1.76 | 1.51 | 1.26 |
| BiteModelTrial | 1 | 4 | 0.76 | 0.79 | 0.76 | 0.76 | 0.76 |
| BoatRemoorTrial | 1 | 1 | 15.02 | 15.27 | 15.02 | 15.02 | 14.52 |
| BookHintsTrial | 1 | 1 | 0.26 | 0.3 | 0.26 | 0.26 | 0.26 |
| BycatchTrial | 1 | 4 | 8.52 | 11.57 | 8.77 | 8.77 | 8.02 |
| CasimbuBedBudgetTrial | 1 | 4 | 2.51 | 0.0 | 2.26 | 2.26 | 2.26 |
| CasimbuRulesTrial | 1 | 3 | 0.76 | 0.78 | 0.76 | 0.76 | 0.76 |
| CasimbuSightTrial | 1 | 1 | 1.01 | 1.01 | 1.01 | 1.01 | 1.01 |
| CastGestureTrial | 1 | 3 | 15.52 | 15.78 | 15.52 | 15.52 | 15.27 |
| CatchFeedbackTrial | 1 | 4 | 4.51 | 4.52 | 4.26 | 4.51 | 4.01 |
| CatchLogLakeTrial | 1 | 4 | 7.77 | 7.77 | 7.52 | 7.52 | 6.52 |
| CatchLogViewTrial | 1 | 3 | 0.76 | 0.76 | 0.76 | 0.76 | 0.76 |
| CatchTrial | 1 | 2 | 20.77 | 23.28 | 21.02 | 20.78 | 17.77 |
| ChromeCancelTrial | 1 | 4 | 4.01 | 4.27 | 4.01 | 4.01 | 3.51 |
| CypressBakedArrivalTrial | 1 | 2 | 28.79 | 33.8 | 29.04 | 28.79 | 25.28 |
| CypressOuterEcotopeTrial | 1 | 1 | 4.01 | 4.04 | 4.01 | 4.01 | 3.51 |
| DecorShoalsTrial | 1 | 3 | 6.27 | 6.52 | 6.27 | 6.27 | 5.27 |
| EcotopeTrial | 1 | 3 | 0.26 | 0.29 | 0.26 | 0.26 | 0.26 |
| FieldMapTrial | 1 | 4 | 0.76 | 0.95 | 0.76 | 0.76 | 0.76 |
| FirstHourPlacesTrial | 1 | 3 | 31.54 | 35.55 | 31.54 | 31.29 | 27.28 |
| FirstHourTrial | 1 | 1 | 9.02 | 9.58 | 9.27 | 9.02 | 7.77 |
| FirstLessonTrial | 1 | 1 | 28.28 | 28.79 | 28.79 | 28.53 | 26.78 |
| FirstSoundTrial | 1 | 2 | 11.77 | 11.78 | 11.52 | 11.27 | 9.52 |
| FishFaceTrial | 1 | 2 | 2.51 | 2.52 | 2.51 | 2.51 | 2.01 |
| GearOwnershipTrial | 1 | 2 | 4.51 | 4.52 | 4.26 | 4.26 | 3.76 |
| GroundbaitTrial | 1 | 3 | 6.52 | 6.77 | 6.52 | 6.52 | 5.51 |
| GyeonjiTrial | 1 | 2 | 49.8 | 50.3 | 49.8 | 49.8 | 47.29 |
| HarbourArrivalBakeTrial | 1 | 1 | 2.01 | 2.01 | 2.01 | 2.01 | 1.76 |
| HarbourNightTrial | 1 | 4 | 4.51 | 4.77 | 4.51 | 4.51 | 4.01 |
| HeroApproachTrial | 1 | 2 | 31.03 | 31.28 | 31.03 | 31.28 | 30.78 |
| HookStrainTrial | 1 | 3 | 12.02 | 10.52 | 12.02 | 11.77 | 10.27 |
| IndividualTrial | 1 | 2 | 100.63 | 96.48 | 98.12 | 100.13 | 87.86 |
| JejuRocksTrial | 1 | 1 | 13.52 | 17.52 | 13.52 | 13.52 | 12.77 |
| KeepnetCapacityLakeTrial | 1 | 3 | 4.76 | 4.77 | 4.51 | 4.51 | 4.26 |
| KeptShadersTrial | 1 | 2 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| LineCutPresentationTrial | 1 | 3 | 0.76 | 0.76 | 0.76 | 0.76 | 0.76 |
| LongDockRecoveryTrial | 1 | 1 | 72.81 | 71.81 | 71.31 | 71.06 | 70.3 |
| MapCatalogTrial | 1 | 4 | 72.06 | 77.57 | 72.07 | 76.82 | 71.06 |
| MarketTrial | 1 | 3 | 8.27 | 8.8 | 8.27 | 8.27 | 8.02 |
| MirrorAirTrial | 1 | 2 | 0.26 | 0.0 | 0.26 | 0.26 | 0.26 |
| MistSeatedLayoutTrial | 1 | 1 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| NegroWalkTrial | 1 | 3 | 38.78 | 38.54 | 38.28 | 38.53 | 38.28 |
| NextGoalTrial | 1 | 4 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| OutwardMeshTrial | 1 | 2 | 0.51 | 0.51 | 0.51 | 0.51 | 0.51 |
| PlainShapesTrial | 1 | 3 | 0.26 | 0.29 | 0.26 | 0.26 | 0.51 |
| PointerUxTrial | 1 | 3 | 4.01 | 4.01 | 4.01 | 4.01 | 3.51 |
| PortraitFrameTrial | 1 | 4 | 8.52 | 8.27 | 8.77 | 8.52 | 7.27 |
| QuietWaterTrial | 1 | 1 | 20.78 | 23.28 | 21.28 | 21.03 | 18.02 |
| RatedGearRouteTrial | 1 | 1 | 5.77 | 6.02 | 6.02 | 5.77 | — |
| ReelControlsTrial | 1 | 1 | 4.01 | 4.01 | 4.01 | 4.01 | 3.51 |
| RequestsTrial | 1 | 2 | 0.76 | 0.76 | 0.76 | 0.76 | 0.76 |
| RigGuideTrial | 1 | 1 | 0.76 | 0.76 | 0.76 | 0.76 | 0.76 |
| RustFightTrial | 1 | 1 | 5.01 | 5.02 | 5.01 | 5.01 | — |
| RustTerrainTrial | 1 | 2 | 7.77 | 7.77 | 7.77 | 7.77 | 7.01 |
| SanbitRareActivityTrial | 1 | 2 | 18.27 | 20.53 | 18.52 | 18.53 | 15.27 |
| SchoolMigrationTrial | 1 | 1 | 32.28 | 36.08 | 32.53 | 32.28 | 26.77 |
| SeaBoatTrial | 1 | 2 | 13.27 | 13.77 | 13.52 | 13.52 | 12.02 |
| ShaderNamesTrial | 1 | 4 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| ShopIntegrationTrial | 1 | 1 | 10.52 | 10.61 | 10.52 | 10.52 | 9.76 |
| ShopWalletTrial | 1 | 3 | 0.51 | 0.8 | 0.76 | 0.51 | 0.51 |
| SizeClassTrial | 1 | 4 | 33.3 | 30.35 | 33.8 | 34.05 | 26.29 |
| Smoke | 1 | 3 | 22.78 | 24.79 | 23.28 | 23.03 | 19.02 |
| SoundscapeTrial | 1 | 2 | 4.01 | 4.02 | 4.01 | 4.01 | 3.26 |
| SpinningTrial | 1 | 3 | 24.03 | 24.53 | 24.28 | 24.28 | 22.52 |
| StairWalkTrial | 1 | 4 | 12.02 | 12.02 | 12.02 | 12.02 | 12.02 |
| StationShopTrial | 1 | 4 | 1.01 | 1.01 | 1.01 | 1.01 | 1.01 |
| StreamFishingTrial | 1 | 3 | 4.26 | 4.26 | 4.51 | 4.26 | 3.76 |
| StylesTrial | 1 | 3 | 0.76 | 0.76 | 0.76 | 0.76 | 0.76 |
| TacklePickerTrial | 1 | 3 | 5.01 | 5.02 | 5.01 | 5.01 | 4.01 |
| TackleWearTrial | 1 | 3 | 4.26 | 4.51 | 4.51 | 4.26 | 3.76 |
| TeethTrial | 1 | 3 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| TidalLifeSetupTrial | 1 | 4 | 1.51 | 1.76 | 1.76 | 1.51 | 1.51 |
| TidalWeirEntryTrial | 1 | 2 | 9.76 | 11.48 | 10.02 | 9.77 | 8.26 |
| TidesTrial | 1 | 3 | 19.03 | 21.04 | 19.28 | 19.02 | 16.02 |
| TrailWalkTrial | 1 | 1 | 18.02 | 18.27 | 18.02 | 18.02 | 17.27 |
| TravelTipsTrial | 1 | 2 | 0.26 | 0.26 | 0.26 | 0.26 | 0.26 |
| TrollingNativeLandingMatrixTrial | 1 | 1 | 8.41 | 10.25 | 8.66 | 8.4 | — |
| TrollingTrial | 1 | 4 | 13.77 | 14.02 | 14.02 | 13.77 | 13.02 |
| TugHudTrial | 1 | 4 | 5.02 | 5.02 | 5.02 | 5.02 | 4.52 |
| UiKitTrial | 1 | 2 | 0.76 | 0.83 | 0.76 | 0.76 | 0.76 |
| WalkerWedgeTrial | 1 | 4 | 13.27 | 12.77 | 13.27 | 12.77 | 12.76 |
| WaterBlocksTrial | 1 | 4 | 3.01 | 3.26 | 3.26 | 3.26 | 2.76 |
| WormDigTrial | 1 | 3 | 32.29 | 35.47 | 32.55 | 32.3 | 30.1 |
| tools/CheckNative | 1 | 1 | 0.26 | 0.26 | 0.26 | 0.26 | — |
| AquariumDecorReadOnly_reopen | 2 | 4 | 11.9 | 11.58 | 9.06 | 8.43 | 8.39 |
| AquariumDecorReadOnly_seed | 2 | 4 | 10.29 | 10.03 | 7.02 | 6.52 | 8.02 |
| AquariumFeatureTrial | 2 | 4 | 69.08 | 69.07 | 41.88 | 37.78 | 46.8 |
| AquariumNavigatorTrial | 2 | 2 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| AudioToggleTrial | 2 | 2 | 6.02 | 5.77 | 4.51 | 4.01 | 4.76 |
| BaitsTrial | 2 | 4 | 31.54 | 31.29 | 20.78 | 18.77 | 22.02 |
| BayouBolesTrial | 2 | 2 | 3.27 | 3.27 | 2.51 | 2.26 | 2.51 |
| BoatNetWaterTrial | 2 | 2 | 9.78 | 9.53 | 7.77 | 7.26 | 8.27 |
| BoatTerminalWaterTrial | 2 | 4 | 18.53 | 18.28 | 16.77 | 16.27 | 17.02 |
| BookPagesTrial | 2 | 3 | 18.29 | 18.04 | 12.52 | 11.52 | 14.27 |
| CampTrial | 2 | 2 | 11.28 | 11.03 | 9.27 | 8.76 | 9.52 |
| CasimbuRiffleTrial | 2 | 3 | 2.52 | 2.52 | 1.76 | 1.51 | 1.76 |
| CasimbuSightMapTrial | 2 | 4 | 2.52 | 2.52 | 1.76 | 1.76 | 1.76 |
| CastDepthTrial | 2 | 3 | 10.27 | 10.02 | 8.77 | 8.26 | 9.02 |
| CastLineTrial | 2 | 4 | 16.53 | 16.53 | 15.27 | 14.77 | 15.27 |
| CatchJournalTrial | 2 | 4 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| CatchLogTrial | 2 | 3 | 1.52 | 1.27 | 1.01 | 1.01 | 1.01 |
| CatchPressureTrial | 2 | 1 | 5.02 | 5.02 | 3.76 | 3.26 | 4.01 |
| CheckedTreeTrial | 2 | 2 | 0.77 | 0.77 | 0.76 | 0.76 | 0.76 |
| CoverRunTrial | 2 | 3 | 112.09 | 112.09 | 62.3 | 58.03 | 74.81 |
| CypressOakPacketsTrial | 2 | 1 | 1.02 | 1.02 | 0.76 | 0.76 | 0.76 |
| CypressThreeRodsTrial | 2 | 4 | 13.53 | 13.53 | 8.52 | 8.01 | 9.52 |
| DirectFightTrial | 2 | 3 | 83.33 | 82.83 | 79.81 | 79.29 | 80.82 |
| ExtendedCollectionTrial | 2 | 2 | 7.53 | 7.27 | 5.26 | 4.76 | 5.77 |
| FightDecisionTrial | 2 | 3 | 13.03 | 12.53 | 7.77 | 7.26 | 9.02 |
| FirstHourRecoveryTrial | 2 | 1 | 13.54 | 13.28 | 9.52 | 8.52 | 10.77 |
| FirstLeapTrial | 2 | 1 | 0.52 | 0.52 | 0.26 | 0.26 | 0.51 |
| FirstOutingTrial | 2 | 1 | 9.03 | 8.78 | 6.27 | 5.51 | 7.02 |
| FirstStartTrial | 2 | 2 | 1.77 | 1.77 | 1.51 | 1.51 | 1.76 |
| FishModelTrial | 2 | 2 | 47.82 | 47.07 | 34.3 | 31.29 | 40.55 |
| GraphicsSettingsTrial | 2 | 2 | 8.77 | 8.77 | 6.01 | 5.26 | 6.51 |
| GullCriesTrial | 2 | 2 | 0.77 | 0.77 | 0.76 | 0.76 | 0.76 |
| HarborCacheTrial | 2 | 1 | 7.77 | 7.77 | 4.26 | 4.01 | 4.76 |
| HarbourImportMemoTrial | 2 | 3 | 2.27 | 2.27 | 1.51 | 1.51 | 1.76 |
| HarbourWoodsLayoutTrial | 2 | 2 | 1.52 | 1.52 | 1.01 | 1.01 | 1.01 |
| HomeWaterTrial | 2 | 3 | 18.04 | 17.29 | 12.28 | 11.02 | 13.53 |
| HooksTrial | 2 | 3 | 13.53 | 13.52 | 9.02 | 8.26 | 9.77 |
| JejuChumTrial | 2 | 2 | 21.79 | 21.78 | 13.77 | 12.27 | 14.77 |
| JejuWalkerLandingTrial | 2 | 4 | 32.79 | 35.29 | 28.03 | 29.02 | 28.53 |
| KeepnetTrial | 2 | 1 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| LakeLifeTrial | 2 | 1 | 5.52 | 5.27 | 4.01 | 3.51 | 4.26 |
| LiveWaterTrial | 2 | 4 | 0.52 | 0.51 | 0.51 | 0.51 | 0.51 |
| LureMovesTrial | 2 | 1 | 0.52 | 0.27 | 0.26 | 0.26 | 0.26 |
| MarketStallShadeTrial | 2 | 1 | 0.77 | 0.77 | 0.51 | 0.51 | 0.51 |
| MinnowBaitTrial | 2 | 2 | 10.27 | 10.02 | 8.77 | 8.01 | 8.77 |
| MistFallsCollisionTrial | 2 | 3 | 2.77 | 2.78 | 2.26 | 1.76 | 2.01 |
| NativeReelHudTrial | 2 | 4 | 0.77 | 0.77 | 0.51 | 0.51 | 0.51 |
| NegroWireTrial | 2 | 4 | 5.27 | 5.02 | 4.01 | 3.26 | 4.01 |
| OpenSeaTrial | 2 | 1 | 20.28 | 20.03 | 13.02 | 11.26 | 13.77 |
| PlaceRequestsTrial | 2 | 2 | 2.77 | 2.77 | 2.01 | 1.76 | 2.01 |
| PointerInputTrial | 2 | 2 | 0.27 | 0.27 | 0.26 | 0.26 | 0.26 |
| PointsAndHoursTrial | 2 | 2 | 1.27 | 1.27 | 1.01 | 1.01 | 1.01 |
| PurseTrial | 2 | 1 | 7.52 | 7.52 | 5.76 | 4.76 | 5.76 |
| QuitButtonTrial | 2 | 1 | 8.77 | 8.27 | 7.52 | 6.76 | 7.52 |
| ReelSettleTrial | 2 | 4 | 81.07 | 81.06 | 78.81 | 77.8 | 79.07 |
| ResumePositionTrial | 2 | 2 | 15.27 | 15.53 | 11.77 | 10.26 | 13.53 |
| RigsTrial | 2 | 4 | 0.77 | 0.77 | 0.76 | 0.51 | 0.0 |
| SanbitCatchProfileTrial | 2 | 3 | 1.52 | 1.52 | 1.01 | 1.01 | 1.01 |
| ScanDressTrial | 2 | 3 | 3.02 | 3.02 | 2.01 | 8.77 | 2.01 |
| SchoolsTrial | 2 | 1 | 11.27 | 11.02 | 7.77 | 0.0 | 8.52 |
| SeaBoilTrial | 2 | 1 | 6.52 | 6.52 | 4.01 | 3.51 | 4.26 |
| ShopAdapterTrial | 2 | 1 | 1.52 | 1.26 | 1.01 | 1.01 | 1.01 |
| ShopWalletAdmissionTrial | 2 | 4 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| SightFishTrial | 2 | 1 | 0.52 | 0.27 | 0.26 | 0.26 | 0.26 |
| SmeltTrial | 2 | 4 | 14.03 | 13.78 | 9.02 | 8.26 | 9.77 |
| SolbaramShoreTrial | 2 | 4 | 1.77 | 1.52 | 1.26 | 1.01 | 1.26 |
| SpinningBailTrial | 2 | 4 | 44.05 | 43.54 | 42.29 | 41.78 | 42.79 |
| SpotsTrial | 2 | 1 | 1.02 | 1.02 | 0.76 | 0.76 | 0.76 |
| StampTrial | 2 | 4 | 5.27 | 5.02 | 4.01 | 3.26 | 4.26 |
| StemPruneTrial | 2 | 1 | 1.52 | 1.52 | 1.26 | 1.01 | 1.26 |
| StrikeTrial | 2 | 1 | 6.02 | 5.77 | 4.76 | 4.26 | 5.01 |
| SurfaceFootstepsTrial | 2 | 1 | 30.04 | 29.79 | 28.78 | 28.27 | 29.03 |
| TackleSoundsTrial | 2 | 2 | 5.27 | 5.27 | 4.01 | 3.51 | 4.26 |
| TechniqueTrial | 2 | 1 | 12.27 | 12.27 | 7.51 | 7.01 | 9.02 |
| TidalFlatTrial | 2 | 4 | 46.04 | 45.79 | 27.02 | 25.02 | 29.77 |
| TidalOuterTrial | 2 | 4 | 10.52 | 10.27 | 6.51 | 6.01 | 7.26 |
| TideLevelTrial | 2 | 2 | 42.8 | 42.55 | 30.03 | 28.28 | 32.29 |
| TimeWeatherTrial | 2 | 2 | 6.77 | 6.77 | 5.01 | 4.26 | 5.27 |
| TravelCoverTrial | 2 | 2 | 5.02 | 5.02 | 4.01 | 3.26 | 4.26 |
| TrollingNativeTrial | 2 | 3 | 9.78 | 10.03 | 7.27 | 6.26 | 7.77 |
| TugFightTrial | 2 | 1 | 48.3 | 48.3 | 46.54 | 45.78 | 46.8 |
| TugSurfaceCueTrial | 2 | 1 | 37.04 | 37.04 | 35.53 | 35.52 | 36.28 |
| UpperHelmTrial | 2 | 4 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| WaterBlocksScanTrial | 2 | 3 | 0.52 | 0.52 | 0.26 | 0.26 | 0.26 |
| WeirTrial | 2 | 1 | 112.09 | 111.09 | 74.31 | 71.79 | 78.82 |
| YoyoTrial | 2 | 2 | 104.61 | 106.36 | 67.82 | 64.3 | 72.58 |

## 화면 검사 명령별 시간

임포트·버전은 두 새 조각에서 각각 실행한다. 기존 mist_valley의 no-cover 스킵 판정은 유지한다.

| 명령 | #418 | #417 | #416 | #415 | #414 |
|---|---:|---:|---:|---:|---:|
| --version | 0.273 | 0.303 | 0.269 | 0.732 | 0.477 |
| --import | 13.029 | 10.773 | 12.776 | 11.58 | 10.922 |
| tools/fish/preview.gd 1 | 13.792 | 9.943 | 13.273 | 16.777 | 12.092 |
| tools/fish/preview.gd 12 | 6.025 | 5.145 | 6.269 | 4.763 | 4.767 |
| tools/fish/preview.gd 65 | 3.523 | 3.013 | 3.769 | 3.012 | 2.761 |
| tools/fish/preview.gd 131 | 4.276 | 3.515 | 4.517 | 3.512 | 3.513 |
| tools/scenery/nature_preview.gd | 44.568 | 32.297 | 42.054 | 32.292 | 30.788 |
| tools/scenery/plant_sway_preview.gd | 8.524 | 5.52 | 7.271 | 5.518 | 5.513 |
| tools/scenery/place_kit_preview.gd sanbit_reservoir | 174.757 | 127.706 | 179.042 | 121.698 | 114.144 |
| tools/scenery/place_kit_preview.gd fuji_lake | 145.985 | 107.431 | 150.516 | 103.658 | 98.654 |
| tools/scenery/place_kit_preview.gd solgae_bend | 79.884 | 59.344 | 80.62 | 56.589 | 55.082 |
| tools/scenery/place_kit_preview.gd amazon_blackwater | 124.667 | 90.124 | 120.651 | 87.624 | 85.357 |
| tools/scenery/place_kit_preview.gd casimbu_riffle | 83.632 | 60.335 | 81.364 | 59.59 | 57.826 |
| tools/scenery/place_kit_preview.gd tidal_flat | 353.552 | 232.927 | 320.067 | 229.703 | 227.679 |
| tools/scenery/place_kit_preview.gd estuary_breakwater | 58.849 | 42.072 | 59.868 | 42.319 | 41.317 |
| tools/scenery/water_ab_probe.gd | 0.515 | 0.257 | 0.26 | 0.258 | 0.258 |
| tools/scenery/shore_swash_preview.gd | 94.231 | 85.289 | 103.039 | 81.187 | 81.667 |

## 동일 관측 간격을 새 배정에서 재합산

새 시험 묶음마다 기존 두 작업의 더 큰 잔여 준비 시간을 더했다. 새 화면 조각마다 기존 look의 잔여 준비 시간을 더했다. 실제 workflow 경과에서 기존 소비 작업 최장 시간을 새 최장치로 바꾸어 계산했다. 임포트·셰이더·export 및 당시 기타 대기 시간은 그대로 둔 가정이다. 실제 CI에서는 러너 할당·LFS/캐시 대역폭·shader cache 등에 따라 달라진다.

| PR | 새 trial 1/2/3/4 명령 시간 | 각 trial 추가 준비 | 새 look 1/2 명령 시간 | 각 look 추가 준비 | 실제 전체 | 예상 전체 | 예상 절약 |
|---|---|---:|---|---:|---:|---:|---:|
| #418 | 602.7 / 621.6 / 607.3 / 621.2 | 138.3 | 623.0 / 573.8 | 95.0 | 1998 | 1286.1 | 711.9 |
| #417 | 612.0 / 629.8 / 626.6 / 624.5 | 133.3 | 430.0 / 434.9 | 101.5 | 1880 | 1184.8 | 695.2 |
| #416 | 523.0 / 526.4 / 525.6 / 528.5 | 154.0 | 583.2 / 589.4 | 125.9 | 1834 | 1374.0 | 460.0 |
| #415 | 501.1 / 510.3 / 520.2 / 517.7 | 133.0 | 428.0 / 420.5 | 117.9 | 1733 | 1282.4 | 450.6 |
| #414 | 497.5 / 514.4 / 509.8 / 524.7 | 136.1 | 416.0 / 405.4 | 154.3 | 1606 | 1151.9 | 454.1 |

## 전후 검증

- 초기 기준 9a59b74a, 최신 기준 4acde3a66a7b7959f3771fec862054b64243baa4 둘에서 실제 소스를 각각 메모리에 불러와 명령 계획을 계산했다. 준비 단계(샤드별 버전·임포트·기동)만 추가되었다. 명령·인수·정규식 성공 마커·실패 제한·실행 프로필·렌더 설정을 포함한 정규화된 다중집합의 동일성을 확인했다.
- 174개 trial 명령 계획 SHA-256: `62ac738bc9a6c420570ce259384189c1ca9a8836107967fa3adf2ff298f0710e`.
- 15개 look 명령 계획 SHA-256: `617e951d15fff3e77ae71be5691b4ed0ab1646d429eae00339fc5cd218b4fdd3` (13 PNG, water AB parse 1, 실제 shore swash 1).
- shader-check 순차 191개 계획 SHA-256: `9cba2a671bd208ba37920caf7d657764f2f914d9014e568819d5157f640e3263`; export 계획 SHA-256: `e0f0436804f99ef33258564f72f6155afddbc8426d683b5e32f88fcf2b4fa83e`.
- 기존 로컬 tests/look/shaders-export 및 통합 CLI 계획, Rust core, native same-attempt receipt, 1648초/10GiB 가드, fight-video, exact import snapshot 유지.
- 원본 계약 30/30, 변경 계약 30/30, 독립 리뷰 필수 0건. 새 4 trial·2 look 실제 호스팅 실행/시간/전체 phase receipt는 Local이 PR을 열어 검증해야 한다.
