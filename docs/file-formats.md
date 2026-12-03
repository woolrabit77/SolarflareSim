# 파일 형식 명세

이 문서는 Solar Wind Lab이 읽고 쓰는 파일의 정확한 구조를 설명합니다. 근거 코드는 `scripts/controller/data_io.gd`(설정), `scripts/shield/recorder.gd`(기록), `scripts/shield/graph_export.gd`(그래프 CSV)입니다.

<!-- 갱신 안내: 채널 목록(recorder.gd CHANNELS)이나 SCHEMA_VERSION, 설정 키(config.gd defaults)가 바뀌면 해당 절의 표를 고치세요. -->

공통 사항입니다.

- 모든 텍스트 파일은 **UTF-8(BOM 없음)** 입니다.
- 모든 물리량은 **SI 단위**입니다(m, s, kg, T, K, Pa, J, A·m²). 각도는 도(°)입니다. 예외는 키 이름에 `_r`이 붙은 길이로 **행성 반지름(Rp) 단위**이고, 채널 `surface_mean_energy_ev`의 단위는 eV입니다.
- 설정 JSON은 탭 들여쓰기, 키 알파벳순 정렬로 씁니다. 기록·반복 실행 JSON은 크기를 줄이려고 **들여쓰기 없이 한 줄**로, 숫자는 전체 정밀도로 씁니다. 유한하지 않은 숫자(NaN, 무한대)는 **`null`**(CSV에서는 빈 칸)입니다.
- 모든 내보내기(CSV, JSON, PNG)는 **원자적**입니다. 같은 폴더의 임시 파일(`*.tmp-write.<확장자>`)에 먼저 완전히 쓴 뒤 이름을 바꾸므로, 실패해도 기존 파일은 그대로이고 임시 파일은 지워집니다.
- 파일 이름의 `<stamp>`는 `YYYY-MM-DDTHH-MM-SS-<밀리초 카운터>` 형식입니다(예: `2026-11-16T09-30-01-81234`).
- 저장 폴더는 기본적으로 실행 파일 옆의 `exports/`(쓸 수 없으면 사용자 데이터 폴더의 `exports/`)이며 사용자가 고른 폴더가 있으면 그 폴더입니다.

## 1. 설정 JSON (`shield-settings.json`)

기본 경로는 `exports/shield-settings.json`이며 “파일” 항목에서 바꿀 수 있습니다.

```json
{
	"config": { "...": "..." },
	"schema": "solar-wind-config/1"
}
```

| 필드 | 형식 | 설명 |
| --- | --- | --- |
| `schema` | 문자열 | 반드시 `"solar-wind-config/1"`. 다르면 “Unsupported configuration schema” 오류로 거부됩니다. |
| `config` | 객체 | 아래의 설정 키. 불러올 때 이전 버전 값을 채우거나 제거한 뒤 검증합니다. |

### `config` 키

저장 시에는 실험실이 실제 계산에 쓰는 값(주입 영역·추적 입자 수·dt 정규화 후)이 기록됩니다. 불러올 때 **모든 키가 있어야** 하고(없으면 `Missing setting: <키>`), 숫자는 유한해야 하며 범위 안이어야 합니다(밖이면 `Out of supported range: <키>`).

| 키 | 형식 | 단위 | 범위·허용값 | 설명 |
| --- | --- | --- | --- | --- |
| `source_mode` | 문자열 | | `Solar launch`, `Local boundary` | 실험실은 항상 `Solar launch` |
| `start_at_arrival` | 불 | | | 태양풍 도달 시점에서 시작 |
| `compute_backend` | 문자열 | | `Auto`, `CUDA GPU`, `Native CPU`, `GDScript` | 실험실은 `Native CPU`로 고정 |
| `measurement_kind` | 문자열 | | `gate`, `planet_disk` | 측정 종류 |
| `planet_field_enabled` | 불 | | | 행성 고유 자기장 포함 |
| `satellite_enabled` | 불 | | | 위성 사용(실험실은 항상 true) |
| `satellite_absorbing` | 불 | | | 위성 몸체가 입자를 흡수 |
| `experiment_mode` | 불 | | | 실험실은 false |
| `planet` | 문자열 | | `Mercury`, `Venus`, `Earth`, `Mars`, `Jupiter`, `Saturn`, `Uranus`, `Neptune`, `Custom` | 화면에서는 지구·화성·금성·사용자 정의 |
| `radius_m` | 수 | m | 1e3 ~ 1e9 | 행성 반지름 |
| `mass_kg` | 수 | kg | 1e15 ~ 1e30 | 행성 질량 |
| `distance_au` | 수 | AU | 0.1 ~ 100 | 태양 거리 |
| `planet_b_t` | 수 | T | 0 ~ 0.1 | 행성 쌍극자 적도 자기장 |
| `planet_angle_deg`, `planet_elevation_deg` | 수 | ° | | 행성 자기축 방향 |
| `density_1au_m3` | 수 | m⁻³ | 1 ~ 1e12 | 1 AU 기준 태양풍 밀도 |
| `speed_m_s` | 수 | m/s | 1e3 ~ 5e6 | 태양풍 속도 |
| `temperature_1au_k`, `electron_temperature_1au_k` | 수 | K | 1 ~ 1e8 / 1 ~ 1e7 | 이온·전자 온도 |
| `wind_angle_deg` | 수 | ° | −75 ~ 75 | 태양풍 입사각 |
| `imf_1au_t` | 수 | T | 0 ~ 1e-4 | IMF 세기 |
| `imf_angle_deg`, `imf_elevation_deg` | 수 | ° | | IMF 방향 |
| `species` | 문자열 | | `Protons`, `Electrons`, `Both` | 실험실은 `Protons` |
| `ion_mass_kg`, `ion_charge_c` | 수 | kg, C | 양성자 질량·전하의 0.1~100배 / 0.1~30배 | |
| `shield_on` | 불 | | | 위성 장 ON/OFF |
| `geometry` | 문자열 | | `Dipole`, `Toroidal`, `Multipole`, `Custom` | 위성 형상 |
| `sat_distance_m` | 수 | m | 1e3 ~ 1e11 | 행성 중심에서 태양 방향 거리 |
| `sat_y_m` | 수 | m | ±1e11 | 축에서의 옆 방향 변위 |
| `sat_radius_m` | 수 | m | 1 ~ 1e9 | 위성 반지름 |
| `sat_moment_am2` | 수 | A·m² | 0 ~ 1e30 | 위성 자기 모멘트 |
| `sat_angle_deg`, `sat_elevation_deg` | 수 | ° | | 위성 자기축 방향 |
| `sat_ampere_turns` | 수 | A | ±1e15 | 토로이드 암페어 회수 |
| `placement` | 문자열 | | `Fixed axis`, `L1 region`, `GEO orbit` | 실험실은 `Fixed axis` |
| `orbit_phase_deg` | 수 | ° | | 정지궤도 위상 |
| `custom_sources` | 배열 | | 최대 32개 | 사용자 원천. 각 항목 `x_m, y_m, radius_m, moment_am2, angle_deg, elevation_deg` |
| `dt_s` | 수 | s | 1e-8 ~ 10 | 계산 단계(실험실은 0.5) |
| `gyro_limit_rad` | 수 | rad | 0.01 ~ 0.5 | 한 하위 단계의 최대 자이로 각 |
| `max_substeps` | 정수 | | 8 ~ 8192 | 한 단계의 최대 하위 단계 수 |
| `substep_overflow` | 문자열 | | `retire` | 한도를 넘은 입자를 계산에서 제외함 |
| `tracers` | 정수 | | 16 ~ 2000 | 추적 입자 수 |
| `seed` | 정수 | | 0 ~ 2147483647 | 난수 seed |
| `domain_upstream_r`, `domain_downstream_r`, `domain_halfheight_r` | 수 | Rp | 3~1000 / 2~1000 / 3~1000 | 주입 영역의 상류·하류·반높이 |
| `box_halfheight_override_r`, `box_upstream_override_r`, `box_downstream_override_r` | 수 | Rp | 0 ~ 1000 | 영역 직접 지정(0 = 자동) |
| `box_tracers_override` | 정수 | | 0 ~ 2000 | 추적 입자 수 직접 지정(0 = 자동) |
| `measurement_x_r` | 수 | Rp | −999 ~ 999 | 측정면의 x 위치 |
| `measurement_halfheight_r` | 수 | Rp | 0.01 ~ 1000 | 측정면 반폭(영역 반높이 이하) |
| `storm_enabled` | 불 | | | 실험실은 false |
| `storm_start_s`, `storm_duration_s`, `storm_speed_m_s`, `storm_density_factor`, `storm_b_factor`, `storm_temperature_factor`, `storm_imf_angle_deg` | 수 | | | 폭풍 슬랩(실험실에서는 사용하지 않음) |
| `omni_utc_s` | 수 | s | | (선택) “2015-03-17 최대” 프리셋일 때 사용한 OMNI 표본의 UTC 시각(Unix 초) |

그 밖에 위의 목록에 없는 키는 무시되거나 오류가 됩니다. 제거된 옛 키(`field_model`, `reconnection_entry`, `shadow_pressure_enabled`, `pressure_probe_*`, `planet_effective_pressure_pa`, `collect_trapped_candidates`)는 읽을 때 자동으로 버려집니다.

추가 검증: 위성은 행성 표면 밖이어야 하고, 측정면은 영역 안에 있어야 하며, `L1 region`·`GEO orbit`는 `Earth`에서만 가능합니다.

## 2. 기록 JSON (`record-<stamp>.json`)

앱이 내보내고 “비교”에서 다시 불러오는 완전한 기록입니다.

<!-- BEGIN:constants-formats -->
- 기록 형식: `schema` = `"solar-wind-recording"`, `version` = 1, `minor` = 1
- 반복 실행 형식: `schema` = `"solar-wind-ensemble"` (`version`, `minor`은 같음)
- 한 기록의 표본은 최대 **20,000개**, 비교에 한 번에 불러오는 기록은 최대 **7개**입니다.
- 이동평균 창 기본값 12표본(1~1000), 근접 영역 A·B·C 반경 기본값 2, 4, 8 Rp
- 그래프의 기본 채널: `zone_density_ratio_b_ma`, `zone_density_ratio_a_ma`, `upstream_flux_ref_m2_s_ma`
<!-- END:constants-formats -->

### 최상위 필드

| 필드 | 형식 | 설명 |
| --- | --- | --- |
| `schema` | 문자열 | `"solar-wind-recording"` (불러올 때 필수 일치. 반복 실행 파일은 `"solar-wind-ensemble"`) |
| `version` | 정수 | 형식의 **주 버전**. 불러올 때 현재 값과 같아야 합니다. |
| `minor` | 정수 | 부 버전. 채널·필드가 *추가*되면 올라갑니다. 0 = 초기 채널 집합(22개), 1 = 표면 도달·비율·영역·이동평균·오차 채널과 `settings`, `schedule`, 이벤트 `source`가 추가됨. 주 버전이 같으면 어떤 부 버전도 읽고, 없으면 0으로 봅니다. |
| `app_version` | 문자열 | 파일을 만든 앱의 버전(`scripts/shield/app_info.gd`의 `VERSION`) |
| `godot` | 문자열 | 엔진 버전 문자열 |
| `model` | 문자열 | `"prescribed-field-2D3V-nonrelativistic"` |
| `state` | 문자열 | `idle`, `warmup`, `recording`, `done`, `cancelled`, `error` |
| `error` | 문자열 | 오류 메시지(없으면 빈 문자열) |
| `seed` | 정수 | 난수 seed |
| `backend` | 문자열 | 계산 백엔드 이름 |
| `fast_mode` | 불 | 고속 모드로 기록했는지 |
| `dt_s`, `duration_s`, `interval_s`, `warmup_s` | 수 | 계산 단계, 실제 기록 길이(= 표본 간격 × (표본 수 − 1)), 표본 간격, 준비 구간(모두 s) |
| `record_start_time_s` | 수 | 기록 시작 시점의 태양 방출 기준 시각(s) |
| `wall_s` | 수 | 기록에 걸린 실제 시간(s) |
| `config` | 객체 | 기록 시작 시점의 설정(1절의 `config`와 같은 키) |
| `settings` | 객체 | 기록 옵션 `{smooth_window, gate_fraction, zones_rp: [A, B, C]}` |
| `schedule` | 배열 | 위성 스케줄(아래) |
| `channels` | 배열 | 열 정의 목록(아래). 기본 내보내기는 **선택한 채널**(과 그 `_relerr` 열)만 담습니다. |
| `exported_channels` | 문자열 | `"selected"`(선택한 채널만) 또는 `"all"`(모든 채널). 없으면 전부로 봅니다(이전 파일). |
| `summary` | 배열 | 결과 요약 `[{key, value, sd, relative_uncertainty, upper_limit, reference_tracers, tracers, samples, verdict, verdict_text, advice}]`(반복 실행은 `runs`도). `verdict`는 `good`(≤10 %), `ref`(10~30 %), `poor`(>30 %, 또는 입자 0개이면서 상류 기준 입자가 30개 미만), `none`(도달 없음: 비율·표면·측정면·근접 영역 채널이 0인데 상류 기준 입자 `reference_tracers`가 30개 이상), `na`. `none`이면 `upper_limit`가 95 % 상한(3 / `reference_tracers`를 채널 단위로 환산: 비율은 3/N, 입자 플럭스는 3/N × 상류 기준 플럭스, 에너지 채널은 없음=`null`)입니다. 없을 수 있습니다. |
| `events` | 배열 | 위성 전환 이벤트(아래) |
| `sample_count` | 정수 | `rows`의 개수 |
| `note` | 문자열 | 설명 문구 |
| `rows` | 배열 | 표본 목록(아래) |

### `channels[]`

각 항목은 `{"key", "label", "unit", "kind"}`(측정 채널은 `desc`, `group`, `role`, `default`, `more_is_exposure`도 가짐)입니다. `kind`는 `state`(표본 시각의 값), `cumulative`(기록 시작부터 누적), `interval`(직전 표본 이후)입니다. `role`은 `""`, `"smoothed"`(이동평균 `_ma`), `"uncertainty"`(상대 오차)입니다. 처음 세 항목은 항상 보조 열 `time_s`(s), `elapsed_s`(s), `shield_on`(불)이고(`desc` 포함), 이어서 아래 순서로 측정 채널이 옵니다(모든 채널을 내보냈을 때. 선택만 내보내면 그 부분 집합이 같은 순서로 옵니다). 각 채널의 의미와 단위는 [사용 설명서](manual.md)의 채널 표에 있습니다.

<!-- BEGIN:channel-keys -->
```
time_s, elapsed_s, shield_on, particle_flux_m2_s, energy_flux_w_m2,
interval_particle_flux_m2_s, interval_energy_flux_w_m2, number_crossed, d_number_crossed,
energy_crossed_j, d_energy_crossed_j, crossing_tracers, d_crossing_tracers, impacts, d_impacts,
satellite_impacts, d_satellite_impacts, active_tracers, injected_tracers, d_injected_tracers,
expired_tracers, d_expired_tracers, overflow_retired, max_gyro_angle_rad, dynamic_pressure_pa,
upstream_flux_ref_m2_s, upstream_flux_ref_cum_m2_s, upstream_flux_ref_relerr,
surface_flux_m2_s, surface_flux_cum_m2_s, surface_energy_flux_w_m2,
surface_energy_flux_cum_w_m2, surface_flux_day_m2_s, surface_flux_night_m2_s,
surface_energy_flux_day_w_m2, surface_energy_flux_night_w_m2, surface_flux_lat_low_m2_s,
surface_flux_lat_mid_m2_s, surface_flux_lat_high_m2_s, surface_mean_energy_ev,
surface_flux_relerr, surface_flux_cum_relerr, surface_flux_day_relerr,
surface_flux_night_relerr, inflow_ratio, inflow_ratio_cum, inflow_ratio_relerr,
inflow_ratio_cum_relerr, gate_flux_ratio, gate_flux_ratio_cum, gate_flux_relerr,
zone_density_ratio_a, zone_density_ratio_b, zone_density_ratio_c, zone_tracers_a,
zone_tracers_b, zone_tracers_c, zone_density_ratio_a_relerr, zone_density_ratio_b_relerr,
zone_density_ratio_c_relerr, interval_particle_flux_m2_s_ma, interval_energy_flux_w_m2_ma,
d_number_crossed_ma, d_energy_crossed_j_ma, d_crossing_tracers_ma, d_impacts_ma,
d_satellite_impacts_ma, d_injected_tracers_ma, d_expired_tracers_ma, upstream_flux_ref_m2_s_ma,
surface_flux_m2_s_ma, surface_energy_flux_w_m2_ma, surface_flux_day_m2_s_ma,
surface_flux_night_m2_s_ma, surface_energy_flux_day_w_m2_ma, surface_energy_flux_night_w_m2_ma,
surface_flux_lat_low_m2_s_ma, surface_flux_lat_mid_m2_s_ma, surface_flux_lat_high_m2_s_ma,
surface_mean_energy_ev_ma, inflow_ratio_ma, gate_flux_ratio_ma, zone_density_ratio_a_ma,
zone_density_ratio_b_ma, zone_density_ratio_c_ma
```

보조 열 3개 + 측정 채널 82개 = **85개 열**입니다.
<!-- END:channel-keys -->

### `schedule[]`

기록에 쓴 위성 스케줄입니다. 항목은 `{elapsed_s, actual_s, step, set, applied, changed}`입니다.

| 필드 | 설명 |
| --- | --- |
| `elapsed_s` | 사용자가 요청한 시각(기록 시작부터, s) |
| `actual_s`, `step` | 계산 단계 경계로 맞춘 실제 시각과 단계 번호(`actual_s = step × dt_s`) |
| `set` | 바꿀 값. 지금은 `{"shield_on": true/false}`만 |
| `applied`, `changed` | 적용되었는지 / 실제로 상태가 바뀌었는지 |

### `events[]`

| 필드 | 형식 | 설명 |
| --- | --- | --- |
| `time_s`, `elapsed_s` | 수 | 이벤트 시각(태양 방출 기준 / 기록 시작 기준, s) |
| `step_index` | 정수 | 계산 단계 번호 |
| `shield_on` | 불 | 이벤트 직후의 위성 상태 |
| `kind` | 문자열 | `shield`(위성 스위치) 또는 `parameter`(설정 변경) |
| `source` | 문자열 | `manual`(사용자 조작) 또는 `schedule`(스케줄) |
| `requested_s` | 수 | `source`가 `schedule`일 때 요청 시각 |

### `rows[]`

각 표본은 `channels`의 모든 key를 가진 객체입니다(선택한 채널만 내보낸 파일은 그 채널만. 비교는 없는 채널을 빈 값으로 읽습니다). `shield_on`은 불, 나머지는 수이며 계산할 수 없는 값은 `null`입니다. 첫 표본의 구간 채널은 `null` 또는 0입니다. 표본은 최대 개수까지(위 상수) 저장됩니다.

### 불러올 때의 검사

비교에서 파일을 불러올 때 다음을 검사하고, 실패하면 한국어 오류 메시지를 보여 주며 그 파일은 건너뜁니다.

1. JSON 객체일 것
2. `schema`가 `solar-wind-recording` 또는 `solar-wind-ensemble`일 것
3. `version`이 지원하는 값일 것(`minor`는 검사하지 않음)
4. `channels`가 비어 있지 않은 배열이고 각 항목에 문자열 `key`가 있으며, `elapsed_s`와 알려진 측정 채널이 하나 이상 있을 것
5. `rows`가 배열일 것. `elapsed_s`가 유한하지 않은 행은 버리고, 남은 표본이 없으면 거부합니다.

`null`과 숫자가 아닌 셀은 NaN(그래프의 끊김)으로 읽습니다. 모르는 추가 필드와 모르는 채널은 무시하므로 앞으로 필드가 늘어도 이 버전은 읽을 수 있습니다. 이전 부 버전 파일(채널이 적음)도 그대로 읽힙니다.

## 3. 기록 CSV (`record-<stamp>.csv`)

- 맨 앞에 `#`으로 시작하는 **설명 줄**이 있습니다(파일 종류·기록 조건, `[열 설명]`: `열 이름 | 이름 | 단위 | 종류 | 설명`을 열마다 한 줄, `[결과 요약]`: `채널 | 값 | 표준편차 | 상대 불확도 | 근거 추적 입자 수 | 판정 | 제안`을 채널마다 한 줄. 판정이 `도달 없음`이면 상대 불확도 칸에 95 % 상한 `< X`가 들어갑니다). 읽는 쪽은 `#`으로 시작하는 줄을 건너뜁니다. 설명 줄이 없는 이전 파일도 같은 방식으로 읽힙니다.
- 그다음 한 줄이 머리글, 이후 한 줄이 한 표본입니다. 구분자는 쉼표, 줄 끝은 `\n`입니다.
- 머리글 셀은 `key [단위]` 형식이며 열 순서는 JSON의 `channels`와 같습니다. 기본 내보내기는 `time_s`, `elapsed_s`, `shield_on` 뒤에 **선택한 채널과 그 상대 오차 열**만 둡니다(표 순서). 모든 채널을 내보내면 아래 머리글과 같습니다. 단위 문자열은 `m^-2 s^-1`처럼 공백을 포함할 수 있습니다.
- `shield_on`은 `1`/`0`, 숫자는 최단 표현의 실수, 계산할 수 없는 값은 **빈 칸**입니다.
- CSV에는 설정·스케줄·이벤트가 없습니다. 그것은 JSON에서 확인하세요.

모든 채널을 내보냈을 때의 머리글(한 줄):

<!-- BEGIN:csv-header -->
```
time_s [s],elapsed_s [s],shield_on [1],particle_flux_m2_s [m^-2 s^-1],energy_flux_w_m2 [W m^-2],interval_particle_flux_m2_s [m^-2 s^-1],interval_energy_flux_w_m2 [W m^-2],number_crossed [1],d_number_crossed [1],energy_crossed_j [J],d_energy_crossed_j [J],crossing_tracers [1],d_crossing_tracers [1],impacts [1],d_impacts [1],satellite_impacts [1],d_satellite_impacts [1],active_tracers [1],injected_tracers [1],d_injected_tracers [1],expired_tracers [1],d_expired_tracers [1],overflow_retired [1],max_gyro_angle_rad [rad],dynamic_pressure_pa [Pa],upstream_flux_ref_m2_s [m^-2 s^-1],upstream_flux_ref_cum_m2_s [m^-2 s^-1],upstream_flux_ref_relerr [1],surface_flux_m2_s [m^-2 s^-1],surface_flux_cum_m2_s [m^-2 s^-1],surface_energy_flux_w_m2 [W m^-2],surface_energy_flux_cum_w_m2 [W m^-2],surface_flux_day_m2_s [m^-2 s^-1],surface_flux_night_m2_s [m^-2 s^-1],surface_energy_flux_day_w_m2 [W m^-2],surface_energy_flux_night_w_m2 [W m^-2],surface_flux_lat_low_m2_s [m^-2 s^-1],surface_flux_lat_mid_m2_s [m^-2 s^-1],surface_flux_lat_high_m2_s [m^-2 s^-1],surface_mean_energy_ev [eV],surface_flux_relerr [1],surface_flux_cum_relerr [1],surface_flux_day_relerr [1],surface_flux_night_relerr [1],inflow_ratio [1],inflow_ratio_cum [1],inflow_ratio_relerr [1],inflow_ratio_cum_relerr [1],gate_flux_ratio [1],gate_flux_ratio_cum [1],gate_flux_relerr [1],zone_density_ratio_a [1],zone_density_ratio_b [1],zone_density_ratio_c [1],zone_tracers_a [1],zone_tracers_b [1],zone_tracers_c [1],zone_density_ratio_a_relerr [1],zone_density_ratio_b_relerr [1],zone_density_ratio_c_relerr [1],interval_particle_flux_m2_s_ma [m^-2 s^-1],interval_energy_flux_w_m2_ma [W m^-2],d_number_crossed_ma [1],d_energy_crossed_j_ma [J],d_crossing_tracers_ma [1],d_impacts_ma [1],d_satellite_impacts_ma [1],d_injected_tracers_ma [1],d_expired_tracers_ma [1],upstream_flux_ref_m2_s_ma [m^-2 s^-1],surface_flux_m2_s_ma [m^-2 s^-1],surface_energy_flux_w_m2_ma [W m^-2],surface_flux_day_m2_s_ma [m^-2 s^-1],surface_flux_night_m2_s_ma [m^-2 s^-1],surface_energy_flux_day_w_m2_ma [W m^-2],surface_energy_flux_night_w_m2_ma [W m^-2],surface_flux_lat_low_m2_s_ma [m^-2 s^-1],surface_flux_lat_mid_m2_s_ma [m^-2 s^-1],surface_flux_lat_high_m2_s_ma [m^-2 s^-1],surface_mean_energy_ev_ma [eV],inflow_ratio_ma [1],gate_flux_ratio_ma [1],zone_density_ratio_a_ma [1],zone_density_ratio_b_ma [1],zone_density_ratio_c_ma [1]
```
<!-- END:csv-header -->

## 4. 반복 실행 파일 (`ensemble-<stamp>.json` / `.csv`)

같은 설정·스케줄로 seed를 `seed, seed+간격, …`으로 바꿔 N번 기록한 결과의 통계입니다.

**JSON** (`schema` = `"solar-wind-ensemble"`)은 기록 JSON과 같은 최상위 필드를 가지며 `rows`가 **평균**입니다. 추가 필드는 다음과 같습니다.

| 필드 | 설명 |
| --- | --- |
| `n_runs`, `n_ok` | 요청한 실행 수 / 정상 종료한 실행 수 |
| `seeds` | 사용한 seed 목록 |
| `failed` | 실패한 실행 `[{index, seed, error}]` |
| `concurrency` | 동시에 실행한 수 |
| `std_rows` | 표본 표준편차(자유도 n−1, 유한한 값이 2개 미만이면 `null`) |
| `sem_rows` | 표준오차(`std/√n`) |
| `min_rows`, `max_rows` | 표본별 최솟값 / 최댓값 |
| `runs` | (선택) 실행별 `[{index, seed, state, error, wall_s, rows}]` |

모든 `*_rows`는 `rows`와 같은 개수와 같은 열을 가집니다. 비교 탭은 `rows`를 평균 선으로, `std_rows`를 띠로 그립니다.

**CSV**는 기록 CSV와 같이 `#` 설명 줄로 시작하고(열마다 `key_std` 설명 포함, 결과 요약은 실행 사이의 표준편차 기준), 채널마다 평균 열 `key [단위]` 바로 뒤에 표준편차 열 `key_std [단위]`가 붙습니다(`time_s`, `elapsed_s`, `shield_on` 뒤로 내보낸 채널 수 × 2개 열). 기본은 선택한 채널만이고, JSON의 모든 `*_rows`와 `runs[].rows`도 같은 채널만 담습니다. 빈 칸은 유한한 값이 없다는 뜻입니다.

## 5. 환경설정 (`shield-lab-prefs.json`)

사용자 데이터 폴더(`%APPDATA%\Godot\app_userdata\Solar Wind Lab\`)에 있으며 환경 변수 `SHIELD_LAB_PREFS`로 위치를 바꿀 수 있습니다. 앱이 읽고 쓰는 내부 파일이므로 직접 편집할 필요는 없습니다. `version`(현재 1)과 `dark`, `ui_scale`, `window`, `splits`, `nav`, `tab`, `channels`, `export_all_channels`(CSV·JSON에 모든 채널을 담을지), `layers`, `dirs`, `recorder`, `speed`, `settings_path`, `dirty`, `config` 필드를 가지며, 읽을 때 **필드마다 검사**해서 잘못된 값은 기본값으로 바꾸고 나머지는 살립니다. 파일이 없거나 손상되면 기본값으로 시작합니다.

## 6. 그래프 CSV (이론 탭의 “데이터 CSV”)

머리글은 `kind,series,color,x,y,low_95,high_95,label`이며 곡선 점은 `series` 이름과 함께, 기준선은 `kind = reference`로 저장됩니다. 이 파일은 비교로 불러올 수 없습니다.

## 7. 그래프·화면 PNG

그래프 PNG는 밝은 배경에 선택한 채널마다 그래프 하나를 위아래로 쌓은 한 장입니다. 화면 PNG(`view-*.png`)는 시뮬레이션 화면 캡처입니다. 보고서용 그림이며 데이터 용도가 아닙니다.

## 8. 호환성 정책

- 의미가 바뀌는 변경은 `schema` 이름 끝의 번호(`solar-wind-config/1`)나 기록의 `version`을 올립니다. 앱은 모르는 번호를 거부합니다.
- 필드·채널을 *추가*하는 변경은 `minor`만 올립니다. 읽는 쪽은 모르는 필드를 무시해야 합니다.
