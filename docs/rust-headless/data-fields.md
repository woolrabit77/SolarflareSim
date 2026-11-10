# 필드별 Rust 대응표

데이터 계약서의 부록이다. 경로는 Rust 구조체의 필드다. flatten 필드는 기존 Dictionary 키를 그대로 사용한다. 모든 물리 수치는 f64, 고정 벡터는 xyz다. 위치는 행성 중심 자오면 x/y와 z=0, 속도는 xyz를 유지한다. native 블록은 아래 슬롯표와 field-map.md의 원전 대응을 함께 읽는다.

| 기존 키 / Rust 경로 | 단위 | Rust 타입 | 누락·범위·지속 정책 | 검증 |
|---|---|---|---|---|
| x_m / CustomSource.x_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| y_m / CustomSource.y_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| radius_m / CustomSource.radius_m | m | f64 | 필수, 신규 기본값 6.371e6, 저장 지속 | legacy_roundtrip |
| moment_am2 / CustomSource.moment_am2 | A·m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| angle_deg / CustomSource.angle_deg | deg | f64 | 필수, 저장 지속 | legacy_roundtrip |
| elevation_deg / CustomSource.elevation_deg | deg | f64 | 필수, 저장 지속 | legacy_roundtrip |
| custom_sources / PhysicsConfig.custom_sources | 무차원/정수/상태/구조 | Vec<CustomSource> | 필수, 신규 기본값 [], Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| density_1au_m3 / PhysicsConfig.density_1au_m3 | m⁻³ | f64 | 필수, 신규 기본값 5e6, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| distance_au / PhysicsConfig.distance_au | AU | f64 | 필수, 신규 기본값 1.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| domain_downstream_r / PhysicsConfig.domain_downstream_r | Rp | f64 | 필수, 신규 기본값 10.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| domain_halfheight_r / PhysicsConfig.domain_halfheight_r | Rp | f64 | 필수, 신규 기본값 12.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| domain_upstream_r / PhysicsConfig.domain_upstream_r | Rp | f64 | 필수, 신규 기본값 18.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| electron_temperature_1au_k / PhysicsConfig.electron_temperature_1au_k | K | f64 | 필수, 신규 기본값 1.5e5, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| field_model / PhysicsConfig.field_model | 무차원/정수/상태/구조 | FieldModel | 필수, 신규 기본값 "vacuum", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| geometry / PhysicsConfig.geometry | 무차원/정수/상태/구조 | Geometry | 필수, 신규 기본값 "Dipole", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| imf_1au_t / PhysicsConfig.imf_1au_t | T | f64 | 필수, 신규 기본값 5e-9, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| imf_angle_deg / PhysicsConfig.imf_angle_deg | deg | f64 | 필수, 신규 기본값 45.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| imf_elevation_deg / PhysicsConfig.imf_elevation_deg | deg | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| ion_charge_c / PhysicsConfig.ion_charge_c | C | f64 | 필수, 신규 기본값 EM.QE, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| ion_mass_kg / PhysicsConfig.ion_mass_kg | kg | f64 | 필수, 신규 기본값 EM.MP, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| mass_kg / PhysicsConfig.mass_kg | kg | f64 | 필수, 신규 기본값 5.9722e24, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| measurement_halfheight_r / PhysicsConfig.measurement_halfheight_r | Rp | f64 | 필수, 신규 기본값 2.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| measurement_kind / PhysicsConfig.measurement_kind | 무차원/정수/상태/구조 | MeasurementKind | 필수, 신규 기본값 "gate", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| measurement_x_r / PhysicsConfig.measurement_x_r | Rp | f64 | 필수, 신규 기본값 -1.1, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| orbit_phase_deg / PhysicsConfig.orbit_phase_deg | deg | f64 | 필수, 신규 기본값 180.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| placement / PhysicsConfig.placement | 무차원/정수/상태/구조 | Placement | 필수, 신규 기본값 "Fixed axis", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet / PhysicsConfig.planet | 무차원/정수/상태/구조 | Planet | 필수, 신규 기본값 "Earth", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet_angle_deg / PhysicsConfig.planet_angle_deg | deg | f64 | 필수, 신규 기본값 79.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet_b_t / PhysicsConfig.planet_b_t | T | f64 | 필수, 신규 기본값 30e-6, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet_elevation_deg / PhysicsConfig.planet_elevation_deg | deg | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet_field_enabled / PhysicsConfig.planet_field_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 true, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| pressure_probe_enabled / PhysicsConfig.pressure_probe_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| pressure_probe_halfheight_m / PhysicsConfig.pressure_probe_halfheight_m | m | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| pressure_probe_x_m / PhysicsConfig.pressure_probe_x_m | m | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| radius_m / PhysicsConfig.radius_m | m | f64 | 필수, 신규 기본값 6.371e6, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| reconnection_entry / PhysicsConfig.reconnection_entry | 무차원/정수/상태/구조 | Reconnection | 필수, 신규 기본값 "off", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_ampere_turns / PhysicsConfig.sat_ampere_turns | A·turn | f64 | 필수, 신규 기본값 1e8, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_angle_deg / PhysicsConfig.sat_angle_deg | deg | f64 | 필수, 신규 기본값 90.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_distance_m / PhysicsConfig.sat_distance_m | m | f64 | 필수, 신규 기본값 6.0 * 6.371e6, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_elevation_deg / PhysicsConfig.sat_elevation_deg | deg | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_moment_am2 / PhysicsConfig.sat_moment_am2 | A·m² | f64 | 필수, 신규 기본값 1e16, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_radius_m / PhysicsConfig.sat_radius_m | m | f64 | 필수, 신규 기본값 1e5, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| sat_y_m / PhysicsConfig.sat_y_m | m | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| satellite_absorbing / PhysicsConfig.satellite_absorbing | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| satellite_enabled / PhysicsConfig.satellite_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 true, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| shadow_pressure_enabled / PhysicsConfig.shadow_pressure_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| shield_on / PhysicsConfig.shield_on | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 true, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| source_mode / PhysicsConfig.source_mode | 무차원/정수/상태/구조 | SourceMode | 필수, 신규 기본값 "Solar launch", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| species / PhysicsConfig.species | 무차원/정수/상태/구조 | Population | 필수, 신규 기본값 "Protons", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| speed_m_s / PhysicsConfig.speed_m_s | m/s | f64 | 필수, 신규 기본값 4e5, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| start_at_arrival / PhysicsConfig.start_at_arrival | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 true, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_b_factor / PhysicsConfig.storm_b_factor | 무차원/정수/상태/구조 | f64 | 필수, 신규 기본값 3.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_density_factor / PhysicsConfig.storm_density_factor | 무차원/정수/상태/구조 | f64 | 필수, 신규 기본값 4.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_duration_s / PhysicsConfig.storm_duration_s | s | f64 | 필수, 신규 기본값 80.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_enabled / PhysicsConfig.storm_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_imf_angle_deg / PhysicsConfig.storm_imf_angle_deg | deg | f64 | 필수, 신규 기본값 135.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_speed_m_s / PhysicsConfig.storm_speed_m_s | m/s | f64 | 필수, 신규 기본값 9e5, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_start_s / PhysicsConfig.storm_start_s | s | f64 | 필수, 신규 기본값 20.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| storm_temperature_factor / PhysicsConfig.storm_temperature_factor | 무차원/정수/상태/구조 | f64 | 필수, 신규 기본값 3.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| temperature_1au_k / PhysicsConfig.temperature_1au_k | K | f64 | 필수, 신규 기본값 1e5, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| wind_angle_deg / PhysicsConfig.wind_angle_deg | deg | f64 | 필수, 신규 기본값 0.0, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| planet_effective_pressure_pa / PhysicsConfig.planet_effective_pressure_pa | Pa | Option<f64> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| omni_selected_utc_s / PhysicsConfig.omni_selected_utc_s | s | Option<f64> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| omni_utc_s / PhysicsConfig.omni_utc_s | s | Option<f64> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| dt_s / NumericalConfig.dt_s | s | f64 | 필수, 신규 기본값 0.05, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| experiment_mode / NumericalConfig.experiment_mode | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| gyro_limit_rad / NumericalConfig.gyro_limit_rad | rad | f64 | 필수, 신규 기본값 0.3, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| max_substeps / NumericalConfig.max_substeps | 무차원/정수/상태/구조 | u64 | 필수, 신규 기본값 2048, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| seed / NumericalConfig.seed | 무차원/정수/상태/구조 | u64 | 필수, 신규 기본값 20261015, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| tracers / NumericalConfig.tracers | 무차원/정수/상태/구조 | u64 | 필수, 신규 기본값 160, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| substep_overflow / NumericalConfig.substep_overflow | 무차원/정수/상태/구조 | Option<OverflowPolicy> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| collect_trapped_candidates / NumericalConfig.collect_trapped_candidates | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| validate_trapped_candidates / NumericalConfig.validate_trapped_candidates | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| compute_backend / ExecutionConfig.compute_backend | 무차원/정수/상태/구조 | Backend | 필수, 신규 기본값 "Auto", Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| profile_multi / ExecutionConfig.profile_multi | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| batch_native_enabled / ExecutionConfig.batch_native_enabled | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| batch_discard_on_error / ExecutionConfig.batch_discard_on_error | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, Config.validate 범위·교차 제약, 저장 지속 | legacy_roundtrip |
| physics / SimulationConfig.physics | 무차원/정수/상태/구조 | PhysicsConfig | 필수, 저장 지속 | legacy_roundtrip |
| numerical / SimulationConfig.numerical | 무차원/정수/상태/구조 | NumericalConfig | 필수, 저장 지속 | legacy_roundtrip |
| execution / SimulationConfig.execution | 무차원/정수/상태/구조 | ExecutionConfig | 필수, 저장 지속 | legacy_roundtrip |
| xmin / Domain.xmin | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| xmax / Domain.xmax | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| height / Domain.height | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| planet_field_enabled / SatellitePatch.planet_field_enabled | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 신규 기본값 true, 저장 지속 | legacy_roundtrip |
| satellite_enabled / SatellitePatch.satellite_enabled | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 신규 기본값 true, 저장 지속 | legacy_roundtrip |
| sat_distance_m / SatellitePatch.sat_distance_m | m | Option<f64> | 선택적, 누락 보존, 신규 기본값 6.0 * 6.371e6, 저장 지속 | legacy_roundtrip |
| sat_y_m / SatellitePatch.sat_y_m | m | Option<f64> | 선택적, 누락 보존, 신규 기본값 0.0, 저장 지속 | legacy_roundtrip |
| sat_radius_m / SatellitePatch.sat_radius_m | m | Option<f64> | 선택적, 누락 보존, 신규 기본값 1e5, 저장 지속 | legacy_roundtrip |
| sat_moment_am2 / SatellitePatch.sat_moment_am2 | A·m² | Option<f64> | 선택적, 누락 보존, 신규 기본값 1e16, 저장 지속 | legacy_roundtrip |
| sat_angle_deg / SatellitePatch.sat_angle_deg | deg | Option<f64> | 선택적, 누락 보존, 신규 기본값 90.0, 저장 지속 | legacy_roundtrip |
| sat_elevation_deg / SatellitePatch.sat_elevation_deg | deg | Option<f64> | 선택적, 누락 보존, 신규 기본값 0.0, 저장 지속 | legacy_roundtrip |
| sat_ampere_turns / SatellitePatch.sat_ampere_turns | A·turn | Option<f64> | 선택적, 누락 보존, 신규 기본값 1e8, 저장 지속 | legacy_roundtrip |
| geometry / SatellitePatch.geometry | 무차원/정수/상태/구조 | Option<Geometry> | 선택적, 누락 보존, 신규 기본값 "Dipole", 저장 지속 | legacy_roundtrip |
| placement / SatellitePatch.placement | 무차원/정수/상태/구조 | Option<Placement> | 선택적, 누락 보존, 신규 기본값 "Fixed axis", 저장 지속 | legacy_roundtrip |
| orbit_phase_deg / SatellitePatch.orbit_phase_deg | deg | Option<f64> | 선택적, 누락 보존, 신규 기본값 180.0, 저장 지속 | legacy_roundtrip |
| custom_sources / SatellitePatch.custom_sources | 무차원/정수/상태/구조 | Option<Vec<CustomSource>> | 선택적, 누락 보존, 신규 기본값 [], 저장 지속 | legacy_roundtrip |
| born_time_s / Particle.born_time_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| charge / Particle.charge | C | f64 | 필수, 저장 지속 | legacy_roundtrip |
| id / Particle.id | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| initial_v / Particle.initial_v | m/s | Vector3 | 필수, 저장 지속 | legacy_roundtrip |
| kind / Particle.kind | 무차원/정수/상태/구조 | ParticleSpecies | 필수, 저장 지속 | legacy_roundtrip |
| mass / Particle.mass | kg | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measured / Particle.measured | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| p / Particle.p | m | Vector3 | 필수, 저장 지속 | legacy_roundtrip |
| source_y_m / Particle.source_y_m | m | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| v / Particle.v | m/s | Vector3 | 필수, 저장 지속 | legacy_roundtrip |
| weight / Particle.weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| entry_shell_seen / Particle.entry_shell_seen | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_boundary_seen / Particle.entry_boundary_seen | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_exposure_seen / Particle.entry_exposure_seen | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_boundary_theta_deg / Particle.entry_boundary_theta_deg | deg | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_boundary_bn_ratio / Particle.entry_boundary_bn_ratio | 무차원/정수/상태/구조 | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_boundary_vz_fraction / Particle.entry_boundary_vz_fraction | 무차원/정수/상태/구조 | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| latitude_deg / EntryEvent.latitude_deg | deg | f64 | 필수, 저장 지속 | legacy_roundtrip |
| day / EntryEvent.day | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| weight / EntryEvent.weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| boundary_theta_deg / EntryEvent.boundary_theta_deg | deg | Option<f64> | 필수 nullable, null 키 보존, 저장 지속 | legacy_roundtrip |
| boundary_bn_ratio / EntryEvent.boundary_bn_ratio | 무차원/정수/상태/구조 | Option<f64> | 필수 nullable, null 키 보존, 저장 지속 | legacy_roundtrip |
| boundary_vz_fraction / EntryEvent.boundary_vz_fraction | 무차원/정수/상태/구조 | Option<f64> | 필수 nullable, null 키 보존, 저장 지속 | legacy_roundtrip |
| time_s / OverflowSample.time_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| particle / OverflowSample.particle | 무차원/정수/상태/구조 | Particle | 필수, 저장 지속 | legacy_roundtrip |
| crossings / MeasurementState.crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| deflection_sum / MeasurementState.deflection_sum | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| energy_j / MeasurementState.energy_j | J | f64 | 필수, 저장 지속 | legacy_roundtrip |
| entry_events / MeasurementState.entry_events | 무차원/정수/상태/구조 | Vec<EntryEvent> | 필수, 저장 지속 | legacy_roundtrip |
| entry_exposure_tracers / MeasurementState.entry_exposure_tracers | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| entry_exposure_weight / MeasurementState.entry_exposure_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| entry_shell_weight / MeasurementState.entry_shell_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| impact_points / MeasurementState.impact_points | m | Vec<[f64; 2]> | 필수, 저장 지속 | legacy_roundtrip |
| impacts / MeasurementState.impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| latitude_energy / MeasurementState.latitude_energy | 무차원/정수/상태/구조 | [f64; 18] | 필수, 저장 지속 | legacy_roundtrip |
| latitude_number / MeasurementState.latitude_number | 무차원/정수/상태/구조 | [f64; 18] | 필수, 저장 지속 | legacy_roundtrip |
| latitude_samples / MeasurementState.latitude_samples | 무차원/정수/상태/구조 | [u32; 18] | 필수, 저장 지속 | legacy_roundtrip |
| max_gyro / MeasurementState.max_gyro | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measured_area_time / MeasurementState.measured_area_time | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measured_energy_sq / MeasurementState.measured_energy_sq | J² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measured_number_sq / MeasurementState.measured_number_sq | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measurement_epoch_s / MeasurementState.measurement_epoch_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| number / MeasurementState.number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| overflow_retired / MeasurementState.overflow_retired | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| pressure_probe_crossings / MeasurementState.pressure_probe_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| pressure_probe_momentum / MeasurementState.pressure_probe_momentum | kg·m/s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| pressure_probe_number / MeasurementState.pressure_probe_number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_boundary_overflows / MeasurementState.satellite_boundary_overflows | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_boundary_unmeasured_overflows / MeasurementState.satellite_boundary_unmeasured_overflows | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_impacts / MeasurementState.satellite_impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_overflow_samples / MeasurementState.satellite_overflow_samples | 무차원/정수/상태/구조 | Vec<OverflowSample> | 필수, 저장 지속 | legacy_roundtrip |
| compute_backend_actual / BranchState.compute_backend_actual | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| emission_remainder / BranchState.emission_remainder | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| expired_tracers / BranchState.expired_tracers | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| injected / BranchState.injected | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| next_id / BranchState.next_id | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| particles / BranchState.particles | 무차원/정수/상태/구조 | Vec<Particle> | 필수, 저장 지속 | legacy_roundtrip |
| rng_state / BranchState.rng_state | 무차원/정수/상태/구조 | RngState | 필수, 저장 지속 | legacy_roundtrip |
| time_s / BranchState.time_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measurement / BranchState.measurement | 무차원/정수/상태/구조 | MeasurementState | 필수, 저장 지속 | legacy_roundtrip |
| time_s / LiveEvent.time_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measurement_epoch_s / LiveEvent.measurement_epoch_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| step_index / LiveEvent.step_index | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| patch / LiveEvent.patch | 무차원/정수/상태/구조 | SatellitePatch | 필수, 저장 지속 | legacy_roundtrip |
| config / SimulationState.config | 무차원/정수/상태/구조 | SimulationConfig | 필수, 저장 지속 | legacy_roundtrip |
| fixed_domain / SimulationState.fixed_domain | m | Domain | 필수, 저장 지속 | legacy_roundtrip |
| off / SimulationState.off | 무차원/정수/상태/구조 | BranchState | 필수, 저장 지속 | legacy_roundtrip |
| on / SimulationState.on | 무차원/정수/상태/구조 | BranchState | 필수, 저장 지속 | legacy_roundtrip |
| step_index / SimulationState.step_index | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| analytical_segments / SimulationState.analytical_segments | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| live_events / SimulationState.live_events | 무차원/정수/상태/구조 | Vec<LiveEvent> | 필수, 저장 지속 | legacy_roundtrip |
| schema / SimulationCheckpoint.schema | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| state / SimulationCheckpoint.state | 무차원/정수/상태/구조 | SimulationState | 필수, 저장 지속 | legacy_roundtrip |
| revision / DisplaySnapshot.revision | 무차원/정수/상태/구조 | u64 | 필수, 표시용 읽기 전용 | legacy_roundtrip |
| step_index / DisplaySnapshot.step_index | 무차원/정수/상태/구조 | u64 | 필수, 표시용 읽기 전용 | legacy_roundtrip |
| time_s / DisplaySnapshot.time_s | s | f64 | 필수, 표시용 읽기 전용 | legacy_roundtrip |
| off_positions_m / DisplaySnapshot.off_positions_m | m | Vec<[f64; 2]> | 필수, 표시용 읽기 전용 | legacy_roundtrip |
| on_positions_m / DisplaySnapshot.on_positions_m | m | Vec<[f64; 2]> | 필수, 표시용 읽기 전용 | legacy_roundtrip |
| alive / ParticleAdvance.alive | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| overflow / ParticleAdvance.overflow | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| count / ParticleAdvance.count | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| deflection / ParticleAdvance.deflection | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| elapsed / ParticleAdvance.elapsed | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| energy / ParticleAdvance.energy | J | f64 | 필수, 저장 지속 | legacy_roundtrip |
| entry_event / ParticleAdvance.entry_event | 무차원/정수/상태/구조 | CrossingEvent | 필수, 저장 지속 | legacy_roundtrip |
| exposure_event / ParticleAdvance.exposure_event | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| gyro / ParticleAdvance.gyro | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| hit / ParticleAdvance.hit | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| number / ParticleAdvance.number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| particle / ParticleAdvance.particle | 무차원/정수/상태/구조 | Particle | 필수, 저장 지속 | legacy_roundtrip |
| probe_count / ParticleAdvance.probe_count | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| probe_momentum / ParticleAdvance.probe_momentum | kg·m/s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| probe_number / ParticleAdvance.probe_number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_hit / ParticleAdvance.satellite_hit | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| error / SimulationError.error | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| experiment_kind / ExperimentSpec.experiment_kind | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| metric_key / ExperimentSpec.metric_key | 무차원/정수/상태/구조 | Option<String> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| export_base / ExperimentSpec.export_base | 무차원/정수/상태/구조 | Option<String> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| base / ExperimentSpec.base | 무차원/정수/상태/구조 | SimulationConfig | 필수, 저장 지속 | legacy_roundtrip |
| geometries / ExperimentSpec.geometries | 무차원/정수/상태/구조 | Vec<Geometry> | 필수, 저장 지속 | legacy_roundtrip |
| distances_m / ExperimentSpec.distances_m | m | Vec<f64> | 필수, 저장 지속 | legacy_roundtrip |
| levels / ExperimentSpec.levels | 무차원/정수/상태/구조 | Vec<String> | 필수, 저장 지속 | legacy_roundtrip |
| moments / ExperimentSpec.moments | 무차원/정수/상태/구조 | Vec<f64> | 필수, 저장 지속 | legacy_roundtrip |
| gate_halfheight_r / ExperimentSpec.gate_halfheight_r | Rp | f64 | 필수, 저장 지속 | legacy_roundtrip |
| tracers / ExperimentSpec.tracers | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 신규 기본값 160, 저장 지속 | legacy_roundtrip |
| target_crossings / ExperimentSpec.target_crossings | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| seeds / ExperimentSpec.seeds | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| target_pct / ExperimentSpec.target_pct | %p | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| conditions / ExperimentSpec.conditions | 무차원/정수/상태/구조 | Option<Vec<Condition>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| event_times / ExperimentSpec.event_times | 무차원/정수/상태/구조 | Option<Vec<f64>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| exclude / ExperimentSpec.exclude | 무차원/정수/상태/구조 | Option<Vec<Exclusion>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| both_models / ExperimentSpec.both_models | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| preview / ExperimentSpec.preview | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| reference_budget_reduced_seeds / ExperimentSpec.reference_budget_reduced_seeds | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| field_model / Condition.field_model | 무차원/정수/상태/구조 | Option<FieldModel> | 선택적, 누락 보존, 신규 기본값 "vacuum", 저장 지속 | legacy_roundtrip |
| measurement_kind / Condition.measurement_kind | 무차원/정수/상태/구조 | Option<MeasurementKind> | 선택적, 누락 보존, 신규 기본값 "gate", 저장 지속 | legacy_roundtrip |
| planet_field_enabled / Condition.planet_field_enabled | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 신규 기본값 true, 저장 지속 | legacy_roundtrip |
| satellite_absorbing / Condition.satellite_absorbing | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 신규 기본값 false, 저장 지속 | legacy_roundtrip |
| reconnection_entry / Condition.reconnection_entry | 무차원/정수/상태/구조 | Option<Reconnection> | 선택적, 누락 보존, 신규 기본값 "off", 저장 지속 | legacy_roundtrip |
| shadow_pressure_enabled / Condition.shadow_pressure_enabled | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 신규 기본값 false, 저장 지속 | legacy_roundtrip |
| comparison / Condition.comparison | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| geometry / Exclusion.geometry | 무차원/정수/상태/구조 | Option<Geometry> | 선택적, 누락 보존, 신규 기본값 "Dipole", 저장 지속 | legacy_roundtrip |
| level / Exclusion.level | 무차원/정수/상태/구조 | Option<String> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| distance_m / Exclusion.distance_m | m | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| id / TraceEnd.id | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| start_s / TraceEnd.start_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| end_s / TraceEnd.end_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| outcome / TraceEnd.outcome | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| accepted / TrappedAssessment.accepted | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| completed / TrappedAssessment.completed | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| reach_fraction / TrappedAssessment.reach_fraction | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| reached / TrappedAssessment.reached | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| samples / TrappedAssessment.samples | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| status / TrappedAssessment.status | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| dt_s / TrappedAssessment.dt_s | s | Option<f64> | 선택적, 누락 보존, 신규 기본값 0.05, 저장 지속 | legacy_roundtrip |
| wall_s / TrappedAssessment.wall_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| wall_limit_s / TrappedAssessment.wall_limit_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| max_substeps / TrappedAssessment.max_substeps | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 신규 기본값 2048, 저장 지속 | legacy_roundtrip |
| scope / TrappedAssessment.scope | 무차원/정수/상태/구조 | Option<String> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| outcomes / TrappedAssessment.outcomes | 무차원/정수/상태/구조 | Option<Vec<TraceEnd>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| crossings / Retry.crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| dt_s / Retry.dt_s | s | f64 | 필수, 신규 기본값 0.05, 저장 지속 | legacy_roundtrip |
| raw_retired / Retry.raw_retired | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| retired / Retry.retired | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| retirement_ratio / Retry.retirement_ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_boundary_overflows / Retry.satellite_boundary_overflows | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_trapped / Retry.satellite_trapped | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| trapped_validation / Retry.trapped_validation | 무차원/정수/상태/구조 | TrappedAssessment | 필수, 저장 지속 | legacy_roundtrip |
| trapped_validation_samples / Retry.trapped_validation_samples | 무차원/정수/상태/구조 | Option<Vec<OverflowSample>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| energy_flux_w_m2 / LatitudeBin.energy_flux_w_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| energy_j / LatitudeBin.energy_j | J | f64 | 필수, 저장 지속 | legacy_roundtrip |
| latitude_deg / LatitudeBin.latitude_deg | deg | f64 | 필수, 저장 지속 | legacy_roundtrip |
| number / LatitudeBin.number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| particle_flux_m2_s / LatitudeBin.particle_flux_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| samples / LatitudeBin.samples | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| count / Region.count | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| weight / Region.weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| events / EntrySummary.events | 무차원/정수/상태/구조 | Vec<EntryEvent> | 필수, 저장 지속 | legacy_roundtrip |
| exposure_tracers / EntrySummary.exposure_tracers | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| exposure_weight / EntrySummary.exposure_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| ratio / EntrySummary.ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| regions / EntrySummary.regions | 무차원/정수/상태/구조 | BTreeMap<RegionName, Region> | 필수, 저장 지속 | legacy_roundtrip |
| shell_tracers / EntrySummary.shell_tracers | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| shell_weight / EntrySummary.shell_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| x_m / ProbeGeometry.x_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| halfheight_m / ProbeGeometry.halfheight_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_tail_inside / ProbeGeometry.satellite_tail_inside | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| effective_pressure_pa / Pressure.effective_pressure_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| momentum_ratio / Pressure.momentum_ratio | kg·m/s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| number_ratio / Pressure.number_ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| upstream_dynamic_pa / Pressure.upstream_dynamic_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| upstream_thermal_pa / Pressure.upstream_thermal_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| upstream_magnetic_pa / Pressure.upstream_magnetic_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| index / ShadowIteration.index | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| r0_m / ShadowIteration.r0_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| proposed_r0_m / ShadowIteration.proposed_r0_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| relative_change / ShadowIteration.relative_change | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| probe / ShadowIteration.probe | 무차원/정수/상태/구조 | ProbeGeometry | 필수, 저장 지속 | legacy_roundtrip |
| pressure / ShadowIteration.pressure | 무차원/정수/상태/구조 | Pressure | 필수, 저장 지속 | legacy_roundtrip |
| off_probe_crossings / ShadowIteration.off_probe_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_probe_crossings / ShadowIteration.on_probe_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| overflow_retired / ShadowIteration.overflow_retired | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| retry_count / ShadowIteration.retry_count | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| numerically_reliable / ShadowIteration.numerically_reliable | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| off_weight / RegionReduction.off_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_weight / RegionReduction.on_weight | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_ratio / RegionReduction.off_ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_ratio / RegionReduction.on_ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| eta_pct / RegionReduction.eta_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| eta_weight_pct / RegionReduction.eta_weight_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| cell_index / CellMeta.cell_index | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| geometry / CellMeta.geometry | 무차원/정수/상태/구조 | Geometry | 필수, 신규 기본값 "Dipole", 저장 지속 | legacy_roundtrip |
| distance_m / CellMeta.distance_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| level / CellMeta.level | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| moment / CellMeta.moment | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| seed / CellMeta.seed | 무차원/정수/상태/구조 | u64 | 필수, 신규 기본값 20261015, 저장 지속 | legacy_roundtrip |
| seed_index / CellMeta.seed_index | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| expected_seeds / CellMeta.expected_seeds | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| planet / CellMeta.planet | 무차원/정수/상태/구조 | Planet | 필수, 신규 기본값 "Earth", 저장 지속 | legacy_roundtrip |
| planet_radius_m / CellMeta.planet_radius_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| distance_au / CellMeta.distance_au | AU | f64 | 필수, 신규 기본값 1.0, 저장 지속 | legacy_roundtrip |
| field_model / CellMeta.field_model | 무차원/정수/상태/구조 | FieldModel | 필수, 신규 기본값 "vacuum", 저장 지속 | legacy_roundtrip |
| measurement_kind / CellMeta.measurement_kind | 무차원/정수/상태/구조 | MeasurementKind | 필수, 신규 기본값 "gate", 저장 지속 | legacy_roundtrip |
| reconnection_entry / CellMeta.reconnection_entry | 무차원/정수/상태/구조 | Reconnection | 필수, 신규 기본값 "off", 저장 지속 | legacy_roundtrip |
| shadow_pressure_enabled / CellMeta.shadow_pressure_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 false, 저장 지속 | legacy_roundtrip |
| omni_utc_s / CellMeta.omni_utc_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| shue_rp / CellMeta.shue_rp | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| planet_field_enabled / CellMeta.planet_field_enabled | 무차원/정수/상태/구조 | bool | 필수, 신규 기본값 true, 저장 지속 | legacy_roundtrip |
| preview / CellMeta.preview | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| sample_label / CellMeta.sample_label | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| comparison / CellMeta.comparison | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| area_time_m2_s / CellMeasurements.area_time_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| attempts / CellMeasurements.attempts | 무차원/정수/상태/구조 | Vec<Retry> | 필수, 저장 지속 | legacy_roundtrip |
| backend / CellMeasurements.backend | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| domain_halfheight_r / CellMeasurements.domain_halfheight_r | Rp | f64 | 필수, 신규 기본값 12.0, 저장 지속 | legacy_roundtrip |
| eta_disk_particle_pct / CellMeasurements.eta_disk_particle_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| eta_energy_pct / CellMeasurements.eta_energy_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| eta_particle_pct / CellMeasurements.eta_particle_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| eta_surface_energy_pct / CellMeasurements.eta_surface_energy_pct | %p | f64 | 필수, 저장 지속 | legacy_roundtrip |
| final_dt_s / CellMeasurements.final_dt_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measure_s / CellMeasurements.measure_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| measurement_area_m2 / CellMeasurements.measurement_area_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| numerical_status / CellMeasurements.numerical_status | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| numerically_reliable / CellMeasurements.numerically_reliable | 무차원/정수/상태/구조 | bool | 필수, 저장 지속 | legacy_roundtrip |
| off_crossings / CellMeasurements.off_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| off_energy_flux_w_m2 / CellMeasurements.off_energy_flux_w_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_energy_j / CellMeasurements.off_energy_j | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_entry / CellMeasurements.off_entry | 무차원/정수/상태/구조 | EntrySummary | 필수, 저장 지속 | legacy_roundtrip |
| off_impacts / CellMeasurements.off_impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| off_number / CellMeasurements.off_number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_number_sq / CellMeasurements.off_number_sq | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_particle_flux_m2_s / CellMeasurements.off_particle_flux_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_probe_crossings / CellMeasurements.off_probe_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| off_probe_momentum_flux_pa / CellMeasurements.off_probe_momentum_flux_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_probe_number_flux_m2_s / CellMeasurements.off_probe_number_flux_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_satellite_impacts / CellMeasurements.off_satellite_impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| off_standoff_m / CellMeasurements.off_standoff_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_surface_energy_flux_w_m2 / CellMeasurements.off_surface_energy_flux_w_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_surface_energy_j / CellMeasurements.off_surface_energy_j | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| off_surface_latitudes / CellMeasurements.off_surface_latitudes | 무차원/정수/상태/구조 | [LatitudeBin; 18] | 필수, 저장 지속 | legacy_roundtrip |
| off_surface_samples / CellMeasurements.off_surface_samples | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_area_time_m2_s / CellMeasurements.on_area_time_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_crossings / CellMeasurements.on_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_energy_flux_w_m2 / CellMeasurements.on_energy_flux_w_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_energy_j / CellMeasurements.on_energy_j | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_entry / CellMeasurements.on_entry | 무차원/정수/상태/구조 | EntrySummary | 필수, 저장 지속 | legacy_roundtrip |
| on_impacts / CellMeasurements.on_impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_number / CellMeasurements.on_number | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_number_sq / CellMeasurements.on_number_sq | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_particle_flux_m2_s / CellMeasurements.on_particle_flux_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_probe_crossings / CellMeasurements.on_probe_crossings | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_probe_momentum_flux_pa / CellMeasurements.on_probe_momentum_flux_pa | Pa | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_probe_number_flux_m2_s / CellMeasurements.on_probe_number_flux_m2_s | m²·s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_satellite_impacts / CellMeasurements.on_satellite_impacts | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| on_standoff_m / CellMeasurements.on_standoff_m | m | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_surface_energy_flux_w_m2 / CellMeasurements.on_surface_energy_flux_w_m2 | m² | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_surface_energy_j / CellMeasurements.on_surface_energy_j | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| on_surface_latitudes / CellMeasurements.on_surface_latitudes | 무차원/정수/상태/구조 | [LatitudeBin; 18] | 필수, 저장 지속 | legacy_roundtrip |
| on_surface_samples / CellMeasurements.on_surface_samples | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| overflow_retired / CellMeasurements.overflow_retired | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| overflow_retired_raw / CellMeasurements.overflow_retired_raw | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| particle_steps / CellMeasurements.particle_steps | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| retirement_ratio / CellMeasurements.retirement_ratio | 무차원/정수/상태/구조 | f64 | 필수, 저장 지속 | legacy_roundtrip |
| retry_count / CellMeasurements.retry_count | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_boundary_overflows / CellMeasurements.satellite_boundary_overflows | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| satellite_trapped / CellMeasurements.satellite_trapped | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| trapped_validation / CellMeasurements.trapped_validation | 무차원/정수/상태/구조 | TrappedAssessment | 필수, 저장 지속 | legacy_roundtrip |
| trapped_validation_samples / CellMeasurements.trapped_validation_samples | 무차원/정수/상태/구조 | Vec<OverflowSample> | 필수, 저장 지속 | legacy_roundtrip |
| warm_s / CellMeasurements.warm_s | s | f64 | 필수, 저장 지속 | legacy_roundtrip |
| wall_s / CellMeasurements.wall_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| profile_kernel_s / CellMeasurements.profile_kernel_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| standoff_change_m / CellMeasurements.standoff_change_m | m | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| off_entry_ratio / CellMeasurements.off_entry_ratio | 무차원/정수/상태/구조 | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| on_entry_ratio / CellMeasurements.on_entry_ratio | 무차원/정수/상태/구조 | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| eta_entry_pct / CellMeasurements.eta_entry_pct | %p | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| eta_entry_weight_pct / CellMeasurements.eta_entry_weight_pct | %p | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| off_geo_exposed / CellMeasurements.off_geo_exposed | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| on_geo_exposed / CellMeasurements.on_geo_exposed | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| shadow_converged / CellMeasurements.shadow_converged | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| shadow_status / CellMeasurements.shadow_status | 무차원/정수/상태/구조 | Option<String> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| shadow_iterations / CellMeasurements.shadow_iterations | 무차원/정수/상태/구조 | Option<Vec<ShadowIteration>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| entry_region_reductions / CellMeasurements.entry_region_reductions | 무차원/정수/상태/구조 | Option<BTreeMap<RegionName, RegionReduction>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| meta / CompletedCell.meta | 무차원/정수/상태/구조 | CellMeta | 필수, 저장 지속 | legacy_roundtrip |
| measurements / CompletedCell.measurements | 무차원/정수/상태/구조 | CellMeasurements | 필수, 저장 지속 | legacy_roundtrip |
| meta / FailedCell.meta | 무차원/정수/상태/구조 | CellMeta | 필수, 저장 지속 | legacy_roundtrip |
| error / FailedCell.error | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| attempts / FailedCell.attempts | 무차원/정수/상태/구조 | Option<Vec<Retry>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| shadow_iterations / FailedCell.shadow_iterations | 무차원/정수/상태/구조 | Option<Vec<ShadowIteration>> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| overlap / FailedCell.overlap | 무차원/정수/상태/구조 | Option<bool> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| wall_s / FailedCell.wall_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| particle_steps / FailedCell.particle_steps | 무차원/정수/상태/구조 | Option<u64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |
| spec / ExperimentCheckpoint.spec | 무차원/정수/상태/구조 | ExperimentSpec | 필수, 저장 지속 | legacy_roundtrip |
| results / ExperimentCheckpoint.results | 무차원/정수/상태/구조 | Vec<CellResult> | 필수, 저장 지속 | legacy_roundtrip |
| total / ExperimentCheckpoint.total | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| sequence / ExperimentCheckpoint.sequence | 무차원/정수/상태/구조 | u64 | 필수, 저장 지속 | legacy_roundtrip |
| status / ExperimentCheckpoint.status | 무차원/정수/상태/구조 | String | 필수, 저장 지속 | legacy_roundtrip |
| source_sha256 / ExperimentCheckpoint.source_sha256 | 무차원/정수/상태/구조 | BTreeMap<String, String> | 필수, 저장 지속 | legacy_roundtrip |
| elapsed_s / ExperimentCheckpoint.elapsed_s | s | Option<f64> | 선택적, 누락 보존, 저장 지속 | legacy_roundtrip |

## 레거시 네이티브 슬롯

core 공개 API는 이 인덱스를 사용하지 않는다. io 어댑터가 정확한 길이·bool 코드·정수 표현 범위를 검사한다. Float64의 정수 슬롯은 0..2⁵³−1, core ID는 0..i64::MAX이다. 무한 경계는 양의 ∞, source_y 부재는 NaN이다.

| 레이아웃 | 슬롯/범위 | Rust 필드 |
|---|---|---|
| Constants | 0 | radius_m |
| Constants | 1 | planet_b_t |
| Constants | 2 | planet_angle_deg |
| Constants | 3 | planet_elevation_deg |
| Constants | 4 | distance_au |
| Constants | 5 | speed_m_s |
| Constants | 6 | density_1au_m3 |
| Constants | 7 | temperature_1au_k |
| Constants | 8 | electron_temperature_1au_k |
| Constants | 9 | imf_1au_t |
| Constants | 10 | imf_angle_deg |
| Constants | 11 | imf_elevation_deg |
| Constants | 12 | wind_angle_deg |
| Constants | 13 | ion_mass_kg |
| Constants | 14 | ion_charge_c |
| Constants | 15 | sat_moment_am2 |
| Constants | 16 | sat_angle_deg |
| Constants | 17 | sat_elevation_deg |
| Constants | 18 | sat_radius_m |
| Constants | 19 | sat_ampere_turns |
| Constants | 20 | sat_distance_m |
| Constants | 21 | sat_y_m |
| Constants | 22 | placement |
| Constants | 23 | orbit_phase_deg |
| Constants | 24 | mass_kg |
| Constants | 25 | geometry |
| Constants | 26 | planet_field_enabled |
| Constants | 27 | satellite_enabled |
| Constants | 28 | artificial_field |
| Constants | 29 | solar_launch |
| Constants | 30 | storm_enabled |
| Constants | 31 | storm_start_s |
| Constants | 32 | storm_duration_s |
| Constants | 33 | storm_speed_m_s |
| Constants | 34 | storm_density_factor |
| Constants | 35 | storm_b_factor |
| Constants | 36 | storm_temperature_factor |
| Constants | 37 | storm_imf_angle_deg |
| Constants | 38 | xmin |
| Constants | 39 | xmax |
| Constants | 40 | height |
| Constants | 41 | time_s |
| Constants | 42 | dt_s |
| Constants | 43 | gyro_limit_rad |
| Constants | 44 | max_substeps |
| Constants | 45 | measurement_x_r |
| Constants | 46 | measurement_halfheight_r |
| Constants | 47 | electrons_only |
| Constants | 48 | active_count |
| Constants | 49 | source_count |
| Constants | 50 | confined |
| Constants | 57 | shue_alpha |
| Constants | 58 | exposure_enabled |
| Constants | 59 | exposure_offset_m |
| Constants | 298 | probe_enabled |
| Constants | 299 | probe_x_m |
| Constants | 300 | probe_halfheight_m |
| Constants | 301 | satellite_absorbing |
| ParticleRecord | 0 | px |
| ParticleRecord | 1 | py |
| ParticleRecord | 2 | pz |
| ParticleRecord | 3 | vx |
| ParticleRecord | 4 | vy |
| ParticleRecord | 5 | vz |
| ParticleRecord | 6 | initial_vx |
| ParticleRecord | 7 | initial_vy |
| ParticleRecord | 8 | initial_vz |
| ParticleRecord | 9 | mass |
| ParticleRecord | 10 | charge |
| ParticleRecord | 11 | weight |
| ParticleRecord | 12 | electron |
| ParticleRecord | 13 | measured |
| ParticleRecord | 14 | id |
| ParticleRecord | 15 | error_code |
| ParticleRecord | 16 | alive |
| ParticleRecord | 17 | hit |
| ParticleRecord | 18 | number |
| ParticleRecord | 19 | energy_j |
| ParticleRecord | 20 | crossings |
| ParticleRecord | 21 | deflection_deg |
| ParticleRecord | 22 | max_gyro_rad |
| ParticleRecord | 23 | elapsed_s |
| ParticleRecord | 24 | entry_shell_seen |
| ParticleRecord | 25 | entry_boundary_seen |
| ParticleRecord | 26 | boundary_theta_deg |
| ParticleRecord | 27 | boundary_bn_ratio |
| ParticleRecord | 28 | boundary_vz_fraction |
| ParticleRecord | 29 | shell_event |
| ParticleRecord | 30 | latitude_deg |
| ParticleRecord | 31 | day |
| ParticleRecord | 32 | entry_exposure_seen |
| ParticleRecord | 33 | exposure_event |
| ParticleRecord | 34 | reserved |
| ParticleRecord | 35 | probe_number |
| ParticleRecord | 36 | probe_momentum |
| ParticleRecord | 37 | probe_count |
| ParticleRecord | 38 | satellite_hit |
| BatchHeader | 0 | steps |
| BatchHeader | 1 | initial |
| BatchHeader | 2 | injections |
| BatchHeader | 3 | capacity |
| BatchHeader | 4 | event_capacity |
| BatchHeader | 5 | error |
| BatchHeader | 6 | events |
| BatchHeader | 7 | survivors |
| BatchHeader | 8 | expired |
| BatchHeader | 9 | injected |
| BatchHeader | 10 | particle_steps |
| BatchHeader | 11 | max_gyro |
| BatchHeader | 12 | time_s |
| BatchHeader | 13 | reserved_13 |
| BatchHeader | 14 | reserved_14 |
| BatchHeader | 15 | reserved_15 |
| Constants | 51..56 | standoff_m[2][3], quiet/storm/absent |
| Constants | 60..93 | image_positions[17][2] |
| Constants | 94..297 | image_moments[4][17][3], 4 phase blocks |
| BatchParticle | 0..38 + 39 + 40 | ParticleRecord + born_time_s + source_y_m |
| BatchEvent | 0 + 1..41 | Injection.step / Outcome.start_s + BatchParticle |
| sources | 각 6 | CustomSource x_m/y_m/radius_m/moment_am2/angle_deg/elevation_deg |

실제 범위와 의미 원전은 [1단계 필드표](field-map.md), [타입 검증](../../rust/crates/sim-core/src/validate.rs), [슬롯 검증](../../rust/crates/sim-io/src/native.rs)에 있다. 이 표의 시간 키는 명시적으로 UTC인 키를 제외하고 계산 초다. 각도는 deg/rad를 접미사대로 유지한다. 값 변환 시 실제 영역을 저장하고 Rp·AU를 SI로 임의 재계산하지 않는다.
