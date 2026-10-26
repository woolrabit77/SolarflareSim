# 파일별 최종 검사 결과 — 2026-10-26

전체 43개 스크립트를 별도 사본에서 1회 실행했다. 성공한 기존 검사는 반복하지 않았으며 수정한 상태 저장·배치 경로·화면만 추가 확인했다. 기존 렌더 전용 2개는 명시적으로 제외되었다. 최초 시간 초과와 로그 분류 오탐은 원래 results.json과 각 로그에 보존했다.

| 파일 | 최종 결과 |
|---|---|
| shield_lab_tests.gd | VERIFICATION: 23 passed, 0 failed · focused optimized cell 22.532 s |
| run_tests.gd | VERIFICATION: 72 passed, 0 failed · 수정 범위 추가 확인 |
| approximate_flow_regression.gd | APPROXIMATE FLOW: 2 passed, 0 failed |
| continuous_regressions.gd | VERIFICATION: 13 passed, 0 failed |
| continuous_view_tests.gd | VERIFICATION: 33 passed, 0 failed |
| coupled_integration_tests.gd | VERIFICATION: 10 passed, 0 failed |
| coupled_render_capture.gd | SKIPPED: rendered capture requires a non-headless run |
| coupled_review_regression.gd | VERIFICATION: 3 passed, 0 failed |
| event_failure_state.gd | EVENT FAILURE STATE: 2 passed, 0 failed |
| event_mhd_contract.gd | EVENT MHD: 10 passed, 0 failed |
| event_native_format.gd | EVENT NATIVE: 3 passed, 0 failed |
| event_observer_match.gd | EVENT OBSERVER: 8 passed, 0 failed |
| event_position_precision.gd | EVENT POSITION: 3 passed, 0 failed; max printed offset 381.259 m |
| event_review_regressions.gd | EVENT REVIEW: 6 passed, 0 failed |
| flow_detail_tests.gd | VERIFICATION: 11 passed, 0 failed |
| flow_regression_tests.gd | VERIFICATION: 6 passed, 0 failed |
| flow_view_tests.gd | VERIFICATION: 11 passed, 0 failed |
| matched_event_tests.gd | VERIFICATION: 9 passed, 0 failed |
| matched_orbit_tests.gd | VERIFICATION: 4 passed, 0 failed |
| mhd_completed_capture.gd | SKIPPED: rendered capture requires a non-headless run |
| mhd_completed_output.gd | VERIFICATION: 4 passed, 0 failed |
| mhd_progress_tests.gd | VERIFICATION: 3 passed, 0 failed |
| mhd_publish_regression.gd | VERIFICATION: 3 passed, 0 failed |
| native_acceleration_tests.gd | VERIFICATION: 25 passed, 0 failed · 수정 범위 추가 확인 |
| native_smoke.gd | 정상 종료 · CUDA Float64 일치 (안내 문자열 ERROR:의 오탐 수정) |
| observational_comparison.gd | 정상 종료 (개별 통계 출력 없음) |
| particle_display_changes.gd | PARTICLE DISPLAY CHANGES: 8 passed, 0 failed |
| particle_gate_tests.gd | VERIFICATION: 5 passed, 0 failed |
| particle_line_pause.gd | PARTICLE LINE PAUSE: 3 passed, 0 failed |
| particle_line_playback.gd | PARTICLE LINE PLAYBACK: 5 passed, 0 failed |
| particle_retirement_tests.gd | VERIFICATION: 10 passed, 0 failed · 수정 범위 추가 확인 |
| popup_keyboard_regression.gd | VERIFICATION: 4 passed, 0 failed |
| popup_playback_tests.gd | VERIFICATION: 14 passed, 0 failed |
| precision_regression_tests.gd | VERIFICATION: 6 passed, 0 failed |
| precision_ui_tests.gd | VERIFICATION: 12 passed, 0 failed |
| research_regressions.gd | VERIFICATION: 7 passed, 0 failed |
| research_replay_tests.gd | VERIFICATION: 26 passed, 0 failed |
| shield_lab_ui_tests.gd | VERIFICATION: 18 passed, 0 failed · 수정 범위 추가 확인 |
| solar_source_tests.gd | VERIFICATION: 32 passed, 0 failed |
| unified_color_cache_regressions.gd | UNIFIED COLOR CACHE: 3 passed, 0 failed |
| unified_review_regressions.gd | UNIFIED REVIEW: 10 passed, 0 failed |
| unified_visualization_tests.gd | UNIFIED: 19 passed, 0 failed |
| worker_lifecycle_tests.gd | VERIFICATION: 5 passed, 0 failed |

추가 통계 경계 검사: statistics-focused.log — 3 passed, 0 failed.
새 화면 OpenGL 렌더 캡처: render-final.log — 4장 저장, ERROR/SCRIPT ERROR 없음.
최적화 후 강한 실제 칸: OFF 54, ON 0, η 100%, wall 22.532 s. 원래 계산과 가중 플럭스 일치.

Windows 실행 파일: 기본/--classic 시작과 정상 종료 코드 0, 엔진 오류 0. classic-route.log 경로 검사 1 passed, 0 failed.
