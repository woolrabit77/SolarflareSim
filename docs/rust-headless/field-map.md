# 2단계용 데이터·상태 인수인계

입자계는 행성 중심 국소 자오면에서 태양 방향이 −x, 북쪽이 +y, 면 밖이 z다. 물리 위치 m와 속도 m/s를 Float64로 유지한다. 표시에서는 x,y를 Rp로 나눈다. 연구 자료는 별도 좌표 식별자와 UTC/계산 초/정상상태 시간 기준을 보존한다. 위치 z=0 제약은 국소 입자계에만 적용한다.

## 설정과 파생 입력

기본 설정의 원전은 `scripts/model/config.gd:20–46`, 이전 파일 migration은 48–63, 허용 범위·교차 필드 제약은 90 이하이다. 아래 묶음 내의 값은 입력 순서와 의미를 보존한다.

| 키 또는 키 집합 | 의미·단위와 목적지 |
|---|---|
| planet, radius_m, mass_kg, distance_au, planet_b_t, planet_angle_deg, planet_elevation_deg | 행성 프리셋 이름·반경 m·질량 kg·태양 거리 AU·표면장 T·축 방위와 고도 deg. core 설정 |
| source_mode, start_at_arrival, storm_enabled, storm_start_s, storm_duration_s, storm_speed_m_s | 시작 원천·첫 도달 시각으로 시작 여부, 폭풍 활성·시작/길이 s·속도 m/s. 구형 source_mode 누락은 Local boundary, start_at_arrival 누락은 false |
| density_1au_m3, temperature_1au_k, electron_temperature_1au_k, speed_m_s, wind_angle_deg | 1 AU 수밀도 m⁻³, 이온·전자 K, 속도 m/s, 유입각 deg |
| imf_1au_t, imf_angle_deg, imf_elevation_deg, storm_imf_angle_deg, storm_density_factor, storm_b_factor, storm_temperature_factor | 상류 IMF T·각도 deg, 폭풍 시 배율은 무차원. 시간창 [시작, 종료) |
| species, ion_mass_kg, ion_charge_c | Protons/Electrons/Both, 설정 이온 질량 kg·전하 C. 전자 질량/전하는 EM 상수에서 별도 결정 |
| geometry, placement, orbit_phase_deg, sat_distance_m, sat_y_m, sat_radius_m, sat_moment_am2, sat_angle_deg, sat_elevation_deg, sat_ampere_turns, custom_sources | 형상과 위치 모드, 위상과 축 deg, 거리/크기 m, A·m², A·turn. 사용자 원천은 주어진 순서의 최대 32개 |
| planet_field_enabled, satellite_enabled, satellite_absorbing, shield_on | 행성장·위성 존재·고체 흡수·표시/선택 관련 제어. 쌍의 인공장 ON/OFF는 Particle 생성자의 enabled 인수로 따로 전달된다. 위성이 존재하고 흡수 설정이 켜지면 OFF branch도 고체 위성 충돌을 검사 |
| field_model, measurement_kind, reconnection_entry, shadow_pressure_enabled | vacuum/confined, gate/planet_disk/planet_exposure, off/literature, ON 유효 압력 반복. 각 조합의 Config.validate 오류를 보존 |
| pressure_probe_enabled, pressure_probe_x_m, pressure_probe_halfheight_m, planet_effective_pressure_pa | 압력 탐침 위치·절반 높이 m와 양의 유한 Pa. 마지막 값은 선택적이며 OFF branch가 지운다 |
| dt_s, gyro_limit_rad, max_substeps, tracers, seed, experiment_mode | macro dt s, 허용 회전 rad, 정수 substep 예산·표본 설정·초기 seed·실험 모드. 정상 설정 seed는 0..2147483647. RNG 내부 상태는 별개 64비트 |
| domain_upstream_r, domain_downstream_r, domain_halfheight_r, measurement_x_r, measurement_halfheight_r | 행성 반경 배수. 실제 영역 xmin/xmax/height는 m. live patch 뒤에는 설정으로 재계산한 영역보다 넓을 수 있어 실제 영역을 저장 |
| compute_backend, profile_multi, batch_native_enabled, batch_discard_on_error | 요청 backend·계측·배치 사용·오류 시 칸 폐기 가능 여부. 호스트/실행 정책. 실제 수행 backend는 출력 메타데이터 |
| substep_overflow, collect_trapped_candidates, validate_trapped_candidates | 기본 error 또는 실험 retire, 포획 후보 채집·재추적. 계산 및 판정이 달라지므로 실행 사양에 포함 |
| omni_selected_utc_s, omni_utc_s, event_times | 선택 요청과 실제 채택된 관측 행의 UTC 초. 자료 파일 SHA와 함께 기록 |
| geometries, distances_m, levels, moments, seeds, target_crossings, target_pct, gate_halfheight_r, conditions, both_models, exclude, preview, reference_budget_reduced_seeds | 실험 인덱스·seed 조합/표본계획·목표 %, 격자 모멘트 A·m², 측정 반폭 Rp, 제외·비교 조건. `experiment.gd:127`이 순서와 cell_index를 부여 |

## 레거시 네이티브 슬롯

원전은 `scripts/physics/native_accelerator.gd:40,68,79,94,140`, `native/kernel_model.h`, `native/batch_kernel.h:8`이다. 범위 양끝을 포함한다. 물리 코어에는 이름 있는 타입으로 넘기고 legacy converter가 index와 길이를 소유한다.

| 상수 c 슬롯 | 순서대로 담는 값 |
|---|---|
| 0–4 | 행성 반경 m, 표면장 T, 축 방위/고도 deg, 거리 AU |
| 5–14 | 속도 m/s, 1AU 수밀도 m⁻³, 이온 K, 전자 K, IMF T, IMF 방위/고도 deg, 바람각 deg, 이온 질량 kg, 전하 C |
| 15–25 | 위성 모멘트, 방위, 고도, 반경, A·turn, 거리, y, placement 코드(Fixed/L1/GEO), 위상 deg, 행성 질량, geometry 코드(Dipole/Toroidal/Multipole/Custom) |
| 26–29 | 행성장·위성 존재·이 branch의 인공장·Solar launch 각 0/1 |
| 30–37 | 폭풍 사용, 시작 s, 길이 s, 속도, 밀도/장/온도 배율, IMF 각도 |
| 38–49 | xmin, xmax, halfheight(m), 현재 시각 s, dt s, gyro rad, 최대 substeps, 측정 x/Rp, halfheight/Rp, 전자 전용 여부, 활성 입자 수, 사용자 원천 수 |
| 50–59 | confined 여부, 행성 r₀ quiet/storm/absent, 위성 r₀ quiet/storm/absent (m), α, 노출 측정 여부, 노출 오프셋 0.3Rp(m) |
| 60–93 | 17개 영상의 정규화 x,y |
| 94–144 / 145–195 / 196–246 / 247–297 | 행성 quiet/storm, 위성 quiet/storm의 영상 모멘트. 블록당 17×3 A·m² |
| 298–301 | 탐침 활성, x m, 절반 높이 m, 고체 위성 흡수 활성 |
| 별도 sources | 원천당 x m, y m, 반경 m, 모멘트 A·m², 방위 deg, 고도 deg |

| 입자 p 슬롯 | 의미 |
|---|---|
| 0–8 | p(m), v(m/s), initial_v(m/s), 각각 xyz |
| 9–14 | 질량 kg, 전하 C, 대표 입자수 weight, 전자 여부, 최초 측정 완료 여부, ID |
| 15–23 | 오류 코드, 생존, 행성 충돌, 가중 통과 수, 에너지 J, 실제 표본 통과 수, 편향각 deg, 최대 gyro 각 rad, 경과 s |
| 24–28 | 껍질·경계 최초 통과 여부, 경계각 deg, ｜B·n｜/｜B｜, ｜vz｜/｜v｜ |
| 29–33 | 이번 껍질 사건, 자기 위도 deg, 낮쪽 여부, 기존 노출 통과 여부, 이번 노출 사건 |
| 34 / 35–38 | 34는 현재 읽고 쓰는 물리 필드가 없는 슬롯. 탐침 가중 수, 가중 x 운동량 kg·m/s, 탐침 통과 횟수, 위성 충돌 |
| 배치 39–40 | born_time_s, source_y_m. source_y가 없으면 NaN 표식. 배치 stride 41 |
| 배치 이벤트 42칸 | 1개 선두 값 + 41칸. 주입 큐 선두는 step offset, 반환 사건 선두는 해당 macro step 시작 시각 s |

배치 헤더 16칸 중 0–4는 steps/초기 수/주입 수/상태 용량/사건 용량, 5–12는 오류/사건 수/생존 수/만료 수/주입 수/particle_steps/최대 gyro/끝 시각이다. 13–15는 예약이다. 이어서 step별 시도 수, 상태 버퍼, 주입 버퍼, 사건 버퍼가 온다. 슬롯에 정수·bool도 double로 들어가므로 2단계 변환기는 부호·정수성·정확 표현 가능 범위를 검사한다. 내부 ID와 직렬화된 RNG state는 정수로 보존한다.

## 재시작 상태의 소유자

| 소유 상태 | 이름·단위와 지속 정책 |
|---|---|
| 입자 | 기본 p/v/initial_v, mass, charge, weight, kind, id, measured, born_time_s, source_y_m. 최초 껍질/경계/노출 플래그와 경계 진단은 위 p 표의 24–28,32. 구형 born_time_s 누락 시 복원 시각으로 채움. source_y_m 부재와 0 구별 |
| 각 OFF/ON 엔진 | particles의 순서, time_s, measurement_epoch_s, next_id, rng_state(부호 있는 64비트 십진 문자열), emission_remainder(다음 주입까지 남겨둔 분수 누적량), injected_tracers, expired_tracers |
| 계측 | measured_number, measured_energy_j, measured_tracers, measured_number_sq, measured_energy_sq, measured_area_time(m²·s), deflection_sum_deg, max_gyro_angle(rad), impacts, satellite_impacts, impact_points(최근 최대 256개, m), latitude_number/energy/samples(18개) |
| 유입·퇴역 진단 | entry_exposure_weight/tracers, entry_shell_weight, entry_events(위도·낮밤·weight·경계진단), overflow_retired, satellite_boundary_overflows, satellite_boundary_unmeasured_overflows, satellite_overflow_samples(최대 100, 시각+완전 입자), pressure_probe_number/momentum/crossings |
| 쌍 | config, fixed_domain, live_events, step_index, analytical_segments와 두 엔진 복원 상태. 쌍의 마지막 오류와 재생 상태는 별도. `simulation.gd:166`과 `particle_engine.gd:508`에 내장 snapshot의 실제 키가 있다. 예를 들어 내부 measured_energy_j는 snapshot의 energy_j로 저장 |
| 파생/호스트 | 영상 계수, 노출 캐시, backend 객체는 config·영역·같은 표 해시로 재생성. 네이티브 배치의 임시 메모리 표현은 checkpoint()에서 즉시 rollback할 때만 필요. display revision, worker token·debt, history·녹화 phase/메모리 한도는 재생·게시 어댑터가 소유 |
| 실험 결과·실행기 | cell_index, seed/seed_index, 전체 조건, 기대 seed 수·측정창, OFF/ON 물리량·표본·신뢰 판정, 재시도·그림자·포획 추적 이력, 오류·출처. 완료된 행과 사양/지문/전체 개수/sequence를 저장. 취소된 진행 칸은 재시작 시 다시 계산 |

0개 표본, 계산 가능한 물리값 0, ∞인 경계, 관측 부재, 실패는 각각 다른 상태다. `data_io.gd:21`의 일반 JSON 정리는 비유한 값을 null로 합친다. 기존 녹화는 `solar-wind-recording/1`의 config_base64, origin_base64, frame별 state_base64에 정확한 상태를 담는다. `shield-experiment-checkpoint/1`은 spec/results의 Variant bytes를 따로 검증한다. `reference_run.gd:104`의 기존 JSON/.bak 스냅샷도 다른 형식이다. 입력 schema와 원본 해시를 확인한 뒤 그 포맷 전용 경로로 읽는다. 손실된 null의 의미를 복구할 근거가 없는 행은 명시적으로 이전 불가로 분류한다.
