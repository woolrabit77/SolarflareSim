# Fidelity 전체 회귀 기록

Godot 4.7.2, 격리 복사본에서 tests/*.gd 45개를 실행했다. 42개 정상 실행 통과, 2개 명시적 headless 렌더 건너뜀, 1개 실패다. 원본 .runtime에는 쓰지 않았다.

기존 43개 스크립트는 실패 없이 마쳤다(그 안의 렌더 전용 2개는 명시적 건너뜀). 새 shield_fidelity_tests는 내부 게이트 기준 1건에 미달한다. 계수나 기대값을 낮추지 않았다.

처음 전체 실행에서 기록 재생 검사 3개가 새 문자열 telemetry를 거부했다. field_model/measurement_kind만 정해진 enum으로 읽도록 수정하고 해당 3개를 다시 실행했다. 최초 로그는 results.initial.json과 원 로그로 보존하고 재검사는 *.repaired.log에 남겼다. 이미 통과한 나머지는 반복하지 않았다.

| 파일 | 결과 | 상태 |
|---|---|---|
| shield_lab_tests.gd | VERIFICATION: 22 passed, 0 failed | 통과 |
| run_tests.gd | VERIFICATION: 72 passed, 0 failed | 통과 |
| approximate_flow_regression.gd | APPROXIMATE FLOW: 2 passed, 0 failed | 통과 |
| continuous_regressions.gd | VERIFICATION: 13 passed, 0 failed | 통과 |
| continuous_view_tests.gd | VERIFICATION: 33 passed, 0 failed | 통과 |
| coupled_integration_tests.gd | VERIFICATION: 10 passed, 0 failed | 통과 |
| coupled_render_capture.gd | SKIPPED: rendered capture requires a non-headless run | 기존 headless 건너뜀 |
| coupled_review_regression.gd | VERIFICATION: 3 passed, 0 failed | 통과 |
| event_failure_state.gd | EVENT FAILURE STATE: 2 passed, 0 failed | 통과 |
| event_mhd_contract.gd | EVENT MHD: 10 passed, 0 failed | 통과 |
| event_native_format.gd | EVENT NATIVE: 3 passed, 0 failed | 통과 |
| event_observer_match.gd | EVENT OBSERVER: 8 passed, 0 failed | 통과 |
| event_position_precision.gd | EVENT POSITION: 3 passed, 0 failed; max printed offset 381.259 m | 통과 |
| event_review_regressions.gd | EVENT REVIEW: 6 passed, 0 failed | 통과 |
| flow_detail_tests.gd | VERIFICATION: 11 passed, 0 failed | 통과 |
| flow_regression_tests.gd | VERIFICATION: 6 passed, 0 failed | 통과 |
| flow_view_tests.gd | VERIFICATION: 11 passed, 0 failed | 통과 |
| matched_event_tests.gd | VERIFICATION: 9 passed, 0 failed | 통과 |
| matched_orbit_tests.gd | VERIFICATION: 4 passed, 0 failed | 통과 |
| mhd_completed_capture.gd | SKIPPED: rendered capture requires a non-headless run | 기존 headless 건너뜀 |
| mhd_completed_output.gd | VERIFICATION: 4 passed, 0 failed | 통과 |
| mhd_progress_tests.gd | VERIFICATION: 3 passed, 0 failed | 통과 |
| mhd_publish_regression.gd | VERIFICATION: 3 passed, 0 failed | 통과 |
| native_acceleration_tests.gd | VERIFICATION: 25 passed, 0 failed | 통과 |
| native_smoke.gd | 정상 종료 및 오류 로그 없음 | 통과 |
| observational_comparison.gd | 정상 종료 및 오류 로그 없음 | 통과 |
| particle_display_changes.gd | PARTICLE DISPLAY CHANGES: 8 passed, 0 failed | 통과 |
| particle_gate_tests.gd | VERIFICATION: 5 passed, 0 failed | 통과 |
| particle_line_pause.gd | PARTICLE LINE PAUSE: 3 passed, 0 failed | 통과 |
| particle_line_playback.gd | PARTICLE LINE PLAYBACK: 5 passed, 0 failed | 통과 |
| particle_retirement_tests.gd | VERIFICATION: 10 passed, 0 failed | 통과 |
| popup_keyboard_regression.gd | VERIFICATION: 4 passed, 0 failed | 통과 |
| popup_playback_tests.gd | VERIFICATION: 14 passed, 0 failed | 통과 |
| precision_regression_tests.gd | VERIFICATION: 6 passed, 0 failed | 통과 |
| precision_ui_tests.gd | VERIFICATION: 12 passed, 0 failed | 통과 |
| research_regressions.gd | VERIFICATION: 7 passed, 0 failed | 통과 |
| research_replay_tests.gd | VERIFICATION: 26 passed, 0 failed | 통과 |
| shield_fidelity_tests.gd | VERIFICATION: 37 passed, 1 failed | 실패 |
| shield_lab_ui_tests.gd | VERIFICATION: 18 passed, 0 failed | 통과 |
| solar_source_tests.gd | VERIFICATION: 32 passed, 0 failed | 통과 |
| unified_color_cache_regressions.gd | UNIFIED COLOR CACHE: 3 passed, 0 failed | 통과 |
| unified_review_regressions.gd | UNIFIED REVIEW: 10 passed, 0 failed | 통과 |
| unified_visualization_tests.gd | UNIFIED: 19 passed, 0 failed | 통과 |
| worker_lifecycle_tests.gd | VERIFICATION: 5 passed, 0 failed | 통과 |
| shield_sampling_tests.gd | VERIFICATION: 27 passed, 0 failed | 통과 |

새 물리 검증의 실패: 지구 장 ON·가둔 모델·내부 x=−1.1 Rp에서 OFF/ON 각 6개가 통과했다. dt를 0.5→0.25 s로 줄여 수치 퇴역이 16→0이 되어도 통과 수는 그대로였다. 작은 칸에서 거의 0(≤1개)이라는 A-4 기준에 미달했다. 이 수치 신뢰 확인을 추가한 새 검사는 37통과·1실패다. 노출면 플럭스의 95% 검증, 영상장 해석 검산, GDScript/CPU/CUDA 및 첫 통과 검사는 통과했다. 상세 진단은 [검증 기록](SHIELD_FIDELITY_VALIDATION.md)에 있다.

native_smoke에서 실제 CUDA GPU Float64 활성화를 확인했다. 장 모델의 수치 경로 일치와 모델의 자연 현상 재현은 별개다. 새 화면은 headless 조작 18개가 통과했으며 물리 모형의 정량 적용을 보증하지 않는다.

검토: code-review 스킬의 Standards/Spec 두 독립 검토를 실시했다. 측정 정의 메타데이터, 주 Student t 구간과 별도 계수 구간, 관측점 성분, 미리보기 결과 라벨, 중첩 경고, 체크포인트 복구 문제를 보완했다. 최종 읽기 확인에서 추가 구체적 오류는 발견되지 않았다.

결과: `validation/shield-fidelity-regression-20261026/` (개별 실행 로그는 2026-11-12 삭제, 커밋 f5d000d4에 보존). JSON은 칸별 테스트 결과를 보존한다. 실행 시간은 참고 기록이며 30초 단언은 제거했다.
