# 자기 방패 물리 신뢰도 작업 결과

상태: 중단 확인 · 부분 결과로 종료 정리. 기록 2026-10-26T23:50:16+00:00.

구현과 지정 검증을 수행했다. 내부 게이트의 거의 0 조건은 미달로 남겼다. 장을 가둔 처방으로 기존 과대평가가 해소됐다는 근거는 얻지 못했다. 미실행·미완료 입자 조건은 미확인으로 표시한다.

## 1. 가둔 모델과 A-4

- 진공 기본 경로와 기존 수치: `run_tests` 72/0, `native_acceleration_tests` 25/0, `shield_lab_tests` 22/0. 기존 작은 칸 OFF 54·ON 0·가중 입자 수 3.1786321193158561×10²²를 유지했다.
- 가둔 경계 외부는 IMF와 상류 대류 E, 내부는 원천·영상 장과 E=0이다. 평면 접선 코 장 2배·평면 법선 장 소거, GDScript/Native CPU/실제 CUDA 경로 일치 검사를 통과했다.
- 지구 장 ON 내부 x=−1.1 Rp: 최종 dt=0.25 s, 퇴역 0개인데도 OFF/ON 각 6/6개 통과. 작은 칸 기준 ≤1개에 미달이며 새 검사 실패를 유지했다.
- 곡면 64점 |Bn|/|B|: 중앙값 0.560583, 95백분위 0.905288. 평면 영상 처방은 곡면 전체에서 Bn=0을 만족하지 않는다.
- IMF=0 냉각 빔의 최대 상대 에너지 변화 3.44×10⁻¹⁵. IMF=5 nT에서 첫 반사 이후 상류 대류 E에 의한 변화까지 포함한 최대값 1.37295는 E=0 보존 오차와 구분했다.

[장·에너지·내부 게이트 상세 검증](SHIELD_FIDELITY_VALIDATION.md)

## 2. 지구 자기권 노출

노출면 OFF 플럭스 1.63923e+12 m⁻²s⁻¹, 상류 플럭스×투영 폭/곡선 길이의 기대값 1.57918e+12 m⁻²s⁻¹이다. 계수 표준오차 1.79929e+11이며 95% 범위의 일치 기준을 통과했다. OFF/ON 각 83개 통과, 수치 퇴역 합계 6개다. 이는 경계 직전의 유입 확인이며, 내부 침투 기준의 미달을 없애지 않는다.

원자료: `validation/shield-exposure-probe.json`, `validation/shield-inner-gate-refinement.json`.

## 3. 실측 기준 사례

OMNI 2015-03-17 원 측정 플래그가 확인된 114행을 쓰고 31행은 제외했다. Shue 경험식과의 절대 상대 차이는 중앙값 8.40845%, 최대 15.9267%로 중앙값 ≤10% 기준을 통과했다. 동압 최대 19.35941 nPa의 11:30 UTC에서 압력 균형 6.55761 Rp, Shue 7.33156 Rp였다. Shue는 관측 횡단에 맞춘 경험식이며 이 사건의 직접 관측 경계를 대조한 값은 아니다. 전자 온도 150,000 K를 가정했다.

![OMNI 코 거리 시계열](validation/shield-omni-20150317.png)

같은 사건의 짧은 냉각 빔 진단에서 64개 중 63개가 2 s 안에 처음 반사됐고 퇴역은 0개였다. 반사 반경/국소 Shue 경계 반경 중앙값 0.999101, 축 근처 −x/r₀ 중앙값 0.998380이다. 관측된 열적 입자 분포의 검증은 아니다.

달 사례는 Wieser et al. (2010), DOI [10.1029/2009GL041721](https://doi.org/10.1029/2009GL041721), Gerasimovic 부근의 Crisium 대척점이다. 공개 논문의 표면 약100 nT·30 km 고도 약20 nT·영역 지름 약360 km·입사580 eV·동압1.0–1.5 nPa를 근사했다.

| 관측량 / 계산량 | 문헌 | 진공 | 가둔 |
|---|---:|---:|---:|
| 150–600 eV ENA 감소 | >50% | ENA 미계산 | ENA 미계산 |
| 양성자 플럭스 감소, seed 5 | 같은 관측량 아님 | 0.00691797% | 0% |
| 표면 전 냉각 빔 반사 | 같은 분모 관측 없음 | 0/1000 | 0/1000 |

ENA와 양성자는 다른 관측량이다. 일정 중성화 수율을 추가 가정한 대용량 해석에서도 두 모델 모두 약50%p 어긋난다. 진공의 명목상 약0.007%p 우위는 seed 평균의 95% 반폭 약0.329%p보다 작아 순위를 뒷받침하지 않는다. 전자–이온 분리 전기장·표면 중성화·계측 응답의 누락을 남긴 실패 사례다. [입력·가정·논문 출처](SHIELD_FIDELITY_VALIDATION.md)

## 4. 12 Rp·조용함의 세 모멘트 비교

행성 장 OFF, 측정면 반폭 2 Rp, 각 모델·모멘트 seed 5개. 필수 비교 30/30칸이다.

| 모멘트 A·m² | 진공 전체 칸 참고 평균 η | 가둔 전체 칸 참고 평균 η | 수치 유효 seed 진공 / 가둔 |
|---:|---:|---:|---:|
| 1e+20 | 77.0877% | 82.5232% | 0/5 / 5/5 |
| 3e+21 | 100% | 100% | 0/5 / 0/5 |
| 3e+22 | 100% | 100% | 0/5 / 0/5 |

10²⁰ A·m² 가둔 모델의 수치 유효 평균은82.52325%, Student t 95% 구간80.46–84.59%다. 다른 다섯 조건의25개 seed는 퇴역 비율이5%를 넘어 정량 평균·최소 모멘트에서 제외됐다. 이 표의 참고100%를 차폐 성능의 확정값으로 쓰지 않는다. 여섯 조건 모두 유체 영역이며 시험 입자 해석 신뢰도는 낮음이다.

지시서의 이론 필요 모멘트1.45×10²¹은 반폭1 Rp에서 1.44811e+21 A·m²로 재현된다. 요청된 반폭2 Rp에서는 3.27373e+21 A·m²다. 보호 폭의 차이이며 모델 개선 효과가 아니다. 작은 모멘트의 가둔η가 여전히 약83%여서 과대평가 해소는 확인되지 않았다.

## 5. 기준 실행 범위와 시간

마지막 저장본의 검증된 누적 벽시계 4.165185시간 (14994.665초). 완료 95/1740칸, 미완료 1645칸이다. 완료 칸 중 수치 퇴역 기준 통과 45칸, 제외 50칸. 원래 전체 격자의 종료 여부와 한도 내 부분 실행을 구분한다.

실행 세션 소실과 Godot 프로세스0개를 확인했다. 마지막 저장 후 실제 종료 시각·원인은 미확인이며, 6시간 정상 종료를 확인한 것으로 쓰지 않는다. 원래 절대 기한이 지난 뒤여서 추가 입자 계산은 하지 않았다. 원본 체크포인트를 고치지 않고 별도 run-status.json에 SHA256과 중단 관측을 보존했다.

완료 입자 칸은 필수 비교30칸과 격자65칸이다. 수집된 격자 조건은 Dipole·12.00 Rp·Quiet이다. 그 밖의 미실행·미완료 입자η와 최소 모멘트는 미확인이다. 해석 이론점만으로 이를 채우지 않는다.

| 허용 축소 단계 | 예상 칸 수 | 예상 시간 |
|---|---:|---:|
| 전체 8모멘트 | 2880 | 110.325시간 |
| L1 극심함 제외 | 2640 | 104.543시간 |
| L1 강함 추가 제외 | 2400 | 85.329시간 |
| 다중극자 L1 추가 제외 | 2280 | 58.783시간 |
| 모멘트 8→6점 | 1710 | 45.337시간 |

모든 허용 축소 뒤에도 예상45.337시간이라 정량 표본을 약화하거나 추가 조건을 버리지 않고 6시간 실행 한도를 설정해 부분 결과를 보존했다. 별도 세 모멘트 비교30칸을 더해 선택1710+비교30=1740칸이다. 초기 상한이 있던7개 칸은 별도 보존하고 현재 집계에 섞지 않았다. 최초 실행·계획 수정·재시작 간격까지 한도에 포함하도록 구현했다.

seed5·OFF 기대 통과400·tracers300, dt0.5→0.25→0.125 s의 최대2회 재실행이다. 수치 신뢰 부족 및 불완전 seed 점을 최소값에서 제외했다. 최소 모멘트는 CI하한 기준·평균 로그 보간·평면 그림자 이론을 별도로 기록했다. 선택된114개 및 원래 축 전체192개 해석점은 입자 계산을 대신하지 않는다. 토로이드는 모든 조건에서 외부장 없음이다.

[최소 모멘트·조건별 적용 영역·제외 칸 표](SHIELD_REFERENCE_RUN.md), 원자료 `validation/shield-reference/`.

## 6. 파일별 검사와 전달

검사 스크립트 45개: 실행 통과 42개, 기존 headless 렌더 생략 2개, 신규 물리 기준 실패 1개다. 첫 회귀에서 기록 메타데이터 enum을 거부한3개를 수정한 뒤 관련 검사만 재실행했다. 최초 로그와 수정 후 로그를 모두 보존했다. 성공한 전체 검사를 반복하지 않았다.

| 파일 | 최종 결과 |
|---|---|
| `shield_lab_tests.gd` | 통과 · VERIFICATION: 22 passed, 0 failed |
| `run_tests.gd` | 통과 · VERIFICATION: 72 passed, 0 failed |
| `approximate_flow_regression.gd` | 통과 · APPROXIMATE FLOW: 2 passed, 0 failed |
| `continuous_regressions.gd` | 통과 · VERIFICATION: 13 passed, 0 failed |
| `continuous_view_tests.gd` | 통과 · VERIFICATION: 33 passed, 0 failed |
| `coupled_integration_tests.gd` | 통과 · VERIFICATION: 10 passed, 0 failed |
| `coupled_render_capture.gd` | 생략 · SKIPPED: rendered capture requires a non-headless run |
| `coupled_review_regression.gd` | 통과 · VERIFICATION: 3 passed, 0 failed |
| `event_failure_state.gd` | 통과 · EVENT FAILURE STATE: 2 passed, 0 failed |
| `event_mhd_contract.gd` | 통과 · EVENT MHD: 10 passed, 0 failed |
| `event_native_format.gd` | 통과 · EVENT NATIVE: 3 passed, 0 failed |
| `event_observer_match.gd` | 통과 · EVENT OBSERVER: 8 passed, 0 failed |
| `event_position_precision.gd` | 통과 · EVENT POSITION: 3 passed, 0 failed; max printed offset 381.259 m |
| `event_review_regressions.gd` | 통과 · EVENT REVIEW: 6 passed, 0 failed |
| `flow_detail_tests.gd` | 통과 · VERIFICATION: 11 passed, 0 failed |
| `flow_regression_tests.gd` | 통과 · VERIFICATION: 6 passed, 0 failed |
| `flow_view_tests.gd` | 통과 · VERIFICATION: 11 passed, 0 failed |
| `matched_event_tests.gd` | 통과 · VERIFICATION: 9 passed, 0 failed |
| `matched_orbit_tests.gd` | 통과 · VERIFICATION: 4 passed, 0 failed |
| `mhd_completed_capture.gd` | 생략 · SKIPPED: rendered capture requires a non-headless run |
| `mhd_completed_output.gd` | 통과 · VERIFICATION: 4 passed, 0 failed |
| `mhd_progress_tests.gd` | 통과 · VERIFICATION: 3 passed, 0 failed |
| `mhd_publish_regression.gd` | 통과 · VERIFICATION: 3 passed, 0 failed |
| `native_acceleration_tests.gd` | 통과 · VERIFICATION: 25 passed, 0 failed |
| `native_smoke.gd` | 통과 ·  |
| `observational_comparison.gd` | 통과 ·  |
| `particle_display_changes.gd` | 통과 · PARTICLE DISPLAY CHANGES: 8 passed, 0 failed |
| `particle_gate_tests.gd` | 통과 · VERIFICATION: 5 passed, 0 failed |
| `particle_line_pause.gd` | 통과 · PARTICLE LINE PAUSE: 3 passed, 0 failed |
| `particle_line_playback.gd` | 통과 · PARTICLE LINE PLAYBACK: 5 passed, 0 failed |
| `particle_retirement_tests.gd` | 통과 · VERIFICATION: 10 passed, 0 failed |
| `popup_keyboard_regression.gd` | 통과 · VERIFICATION: 4 passed, 0 failed |
| `popup_playback_tests.gd` | 통과 · VERIFICATION: 14 passed, 0 failed |
| `precision_regression_tests.gd` | 통과 · VERIFICATION: 6 passed, 0 failed |
| `precision_ui_tests.gd` | 통과 · VERIFICATION: 12 passed, 0 failed |
| `research_regressions.gd` | 통과 · VERIFICATION: 7 passed, 0 failed |
| `research_replay_tests.gd` | 통과 · VERIFICATION: 26 passed, 0 failed |
| `shield_fidelity_tests.gd` | 실패 유지 · VERIFICATION: 37 passed, 1 failed |
| `shield_lab_ui_tests.gd` | 통과 · VERIFICATION: 18 passed, 0 failed |
| `solar_source_tests.gd` | 통과 · VERIFICATION: 32 passed, 0 failed |
| `unified_color_cache_regressions.gd` | 통과 · UNIFIED COLOR CACHE: 3 passed, 0 failed |
| `unified_review_regressions.gd` | 통과 · UNIFIED REVIEW: 10 passed, 0 failed |
| `unified_visualization_tests.gd` | 통과 · UNIFIED: 19 passed, 0 failed |
| `worker_lifecycle_tests.gd` | 통과 · VERIFICATION: 5 passed, 0 failed |
| `shield_sampling_tests.gd` | 통과 · VERIFICATION: 27 passed, 0 failed |

배포 파일은 `build/SolarWindLab.exe`다. 실험실·`--classic` 두 시작 검사 exit0, 배포 DLL과 원본 DLL의 SHA256이 같다. EXE SHA256: `3e954c7df0761eb7466c688ac0b3d77199c4cafb472aa0fbdb14ac42ef64420a`. headless 시작은 스크립트 적재 확인이며 실제 화면·조작의 시각 검증을 뜻하지 않는다. [검사 범위와 전체 로그](SHIELD_FIDELITY_TESTS.md), [독립 Standards/Spec 검토](SHIELD_FIDELITY_REVIEW.md).

## 7. 남은 한계와 미확인

- 위치2D·속도3성분으로 경도 방향 이동과 3D 우회를 재현하지 않는다.
- 고정α=0.58 Shue 함수형과 평면 영상 쌍극자를 결합했다. 큰 곡면 법선 장이 남고 자가 일관 전류·재결합·경계층을 계산하지 않는다. 위성 코가 행성 경계 안이면 위성 진공 규칙을 쓰는 중첩 근사다.
- 운동론의 전자–이온 분리 전기장, 표면 중성화, 충격파·자기초 감속이 없다. 냉각 빔과 prescribed E 에너지 진단을 관측 입자 분포 검증으로 확대하지 않는다.
- 내부 게이트 침투의 성분·궤적별 원인 분해, 불완전 격자의 입자η·최소 모멘트, 두 렌더 캡처 및 실제 화면·사용자 조작은 미확인이다.
- 수치 유효성과 물리 타당성은 다르다. 유체 영역은 가둔 모델 우선, 비자화 산란은 진공을 한쪽 경계로, 전이는 두 값의 범위로만 읽는다. 통계 구간은 물리 모형 오차를 포함하지 않는다.

압축 계수나α를 관측에 맞춰 조절하지 않았고 실패 기준도 낮추지 않았다. 기존 진공 기본값과 고전 화면을 유지했다.
