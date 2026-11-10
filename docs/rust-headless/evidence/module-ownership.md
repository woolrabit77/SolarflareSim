# 72개 애플리케이션 스크립트의 이전 범위

경로는 `scripts/<디렉터리>/<이름>.gd`다. 한 행에는 같은 소유자에게 넘어가는 파일을 모았다. 혼합 파일의 구체적인 함수·상태 경계는 [분석 표](../analysis.md), 파일별 선언과 직접 리소스 참조는 [정적 색인](source-index.md)에서 찾을 수 있다.

| 디렉터리 | 파일 이름 | 분리 후 소유자와 책임 |
|---|---|---|
| physics | em, solar_source | core에서 수학·도달·주입 시각 계산 |
| physics | fields, particle_engine | core에서 장 컨텍스트·RNG·동역학·진단 상태 관리 |
| physics | native_accelerator | 기존 DLL 호출·배열 포장을 비교용 Godot 어댑터로 유지 |
| model | config | core의 검증된 설정·물리 영역 및 io의 구형 설정 변환 |
| shield | curved_shield_fit, confined_field, scaling, omni_storm | core의 이론량·관측 조건·장. 파일 표 로딩은 io |
| shield | cell_job, experiment, entry_assessment, shadow_pressure, trapped_validation | core의 칸 구성·측정·신뢰·집계. 호스트가 워커 수명·시계·취소 신호 공급 |
| shield | checkpoint_store | io에서 완료 칸 지문과 포맷 검증, 호스트가 파일 교체와 저장 일정 관리 |
| controller | simulation | core의 paired run 및 호스트의 재생·녹화·프레임 예산으로 분리 |
| controller | data_io | io가 설정·녹화 형식을 소유. Godot Variant 디코딩은 이전용 어댑터 |
| controller | physics_job, physics_runner, sweep | 워커와 스윕 호스트. core의 paired run·장 조회 결과를 소비 |
| shield | lab_runner, shield_lab, shield_view | 실시간 스케줄·입력·색상·화면 좌표. 준비 설정, 장 표본, 과학 집계는 core에 질의 |
| shield | chart, graph_export, report_bundle, format | 그래프 표시·편집 가능한 결과물 출력·라벨. 계산 결과 DTO 소비 |
| shield | reference_report, reference_run, validate_fidelity | 기존 보고·기준 캠페인·물리 검증 실행기 유지. 기준 파일·기존 호출은 비교용 |
| controller | mhd_job, mhd_completion_job, mhd_package_check | BATSRUS 실행·파일 검사·완료 처리 호스트. 외부 해석기 유지 |
| model | event_mhd_case, mhd_output | 외부 MHD 입출력·변환. 연구 데이터의 단위·시간 계약은 후속 |
| controller | research_load_job, research_player | 연구 파일 읽기와 재생 호스트 유지. 데이터 샘플링 이전은 후속 |
| model | research_dataset, matched_event, mhd_observer_match | 격자·시각·궤도 보간과 관측 비교를 후속 Rust 범위로 기록 |
| model | result_context, result_palette, number_format | 결과 선택 및 화면 서식 어댑터 |
| ui | coupled_controls, immersive_main, language, main, research_controls, unified_workspace | 화면 진입 및 탐색·언어·사용자 입력을 Godot에 유지 |
| view | field_geometry, field_overlay, wind_paths, trajectory_overlay | 장 곡선·궤적의 표시 도형. 물리량은 core 조회 결과 사용 |
| view | continuous_view, heatmap, latitude_plot, matched_event_plot, planet_renderer, plot, research_probe_plot, research_view, result_plot, simulation_view, solar_system_view, sun_renderer | 표시·카메라·결과 선택·렌더링을 Godot에 유지 |
| view | research_geometry_job | 연구 격자의 화면 도형 생성 유지. 원 격자 보간 규칙은 후속 연구 범위 |
| diagnostics | event_case_results, event_render_capture, mhd_line_capture, particle_line_capture, unified_render_capture | 결과 수집·화면 캡처용 실행기 유지 |

네이티브 커널, Scene 진입점, 빌드 도구와 테스트는 이 72개에 포함되지 않는다. [원본 파일 지문](source-manifest.json)과 [기존 검사별 단언](test-contract-index.md)에서 별도로 추적한다.
