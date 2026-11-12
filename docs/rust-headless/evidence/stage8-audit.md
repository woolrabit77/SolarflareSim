# 08 완료 감사

2026-11-12. 512f8519(07 완료) 이후의 OMNI·집계·최소 모멘트 이식을 검토했다. 검증의 기준은 기존 Godot 함수와 동결한 입력이며, 물리 실험의 성공 여부와 이식 동등성을 구분한다.

| 요구사항 | 직접 증거 | 판정 |
|---|---|---|
| 단일·복수 seed, CI | single_counting/student_three/student_df_cap/identical_zero_on_seeds. 기존 t95 표·단일 counting·복수 Student t 및 counting 열 전체 대조 | 완료 |
| ON=0·음수 raw CI·0 분모 | zero_on/negative_raw_ci/no_baseline_count와 counting 직접 경계. raw/display CI 및 NaN/INF 의미 보존 | 완료 |
| 제외·불완전 묶음 | missing_seed/preview/unreliable/nonconverged/error/nonfinite. 유효 seed 수·제외/오류 수·횟수·eligible_minimum 정확 비교 | 완료 |
| 그룹 차원·지표별 분모 | 14개 조건 차원 분리 사례와 6개 Metric. UTC/반경/AU·측정·장·재결합·그림자·행성 장·대조·모멘트 분리. surface는 표면 표본 수로 CI 계산 | 완료 |
| 직렬 순서와 07 연결 | ordered_sum의 큰 값 상쇄 순서, 07 실제 행 4개와 CellResult→SummaryInput→집계 연결 비교 | 완료 |
| 첫 시험 CI 모멘트·로그 보간 | first_tested/interpolated/mean_only/excluded_neighbor/interpolation_blocked/no_valid/unreached. 상태·제외 수·최대 시험값·목표 포함 | 완료 |
| 정확한 정수·계획 무결성 | 정수 토큰/wire 및 안전한 정수형 float 수용, bool/소수/2^53 초과 float 거부. 중복 seed/index/cell·계획 초과/불일치·모든 품질 분기의 잘못된 count 거부 | 완료 |
| OMNI 품질·결측 | 원자료 145행 중 31행의 null 표식을 0으로 바꾸지 않고 품질 단계에서 제외. 114행을 원본 valid_rows 및 합성 quality filter와 대조 | 완료 |
| UTC·최대압·대표 행 | 없는 시각 거부/중복 요청 제거, 정확한 UTC, 대표 시각 동률, 빈 표, 최대 동압 1426591800초를 원본과 대조 | 완료 |
| SI·좌표·정상상태 적용 | 114개 apply_row와 Shue 값, zero B, Earth/1AU·품질 오류. 전자 온도 가정·storm off·scope 문구 보존. 비유한 값과 잘못된 UTC의 필터 조합도 거부 | 완료 |
| 표본·물리 비교 | 별도 8개 entry_assessment 사례의 49/50·10%·수치/분모 부족·남향 비교. 잘못된 원시 가중치/ratio가 합격하지 않는 추가 검사 | 완료 |
| DTO 키·metric·단위 | 모든 요약/최소 값·판정과 키 대조. 조건 identity로 배열 대응. 원래 export_results와 같은 minimum metric_key. 실제 CSV 파일 작성은 10 범위 | 완료 |
| 원본·고정 자료 보존 | source 165개와 이전 fixture 해시, 두 producer 재생 종료0 및 신규 v2/entry-v1 바이트 동일. manifest-stage8.json | 완료 |
| 전체 회귀 | Debug·Release 각각 62개 = 기존52+신규10, 실패0. core에 파일·Godot·native 실행 의존성 추가 없음 | 완료 |

## Standards

독립 품질 리뷰에서 계획보다 많은 seed, 품질 필터에 가려진 비유한 OMNI, 제외/오류 행의 잘못된 count, 다른 필터에 가려진 잘못된 UTC, 잘못된 entry 가중치의 물리 합격을 지적했다. 검사 순서·상한·가중치 검증을 수정하고 조합 회귀를 추가했다. 수정 후 정적 재검토에서 미해결 핵심 결함은 발견되지 않았다.

## Spec

독립 사양 리뷰는 안전 범위 밖 실수형 정수의 반올림 위험과 계획보다 많은 seed를 지적했다. 큰 정수 토큰은 보존하고 안전 범위 밖 float는 거부하며, 계획 초과 seed를 차단했다. 수정 후 추가 사양 누락이나 핵심 결함은 발견되지 않았다.

초기 지적은 Standards 5건·Spec 2건이며 일부는 같은 seed 계획 문제다. 두 축 모두 최종 미해결 0건이다. 독립 리뷰는 읽기 전용 정적 검토이고 실행 성공은 아래 로그로 확인했다.

## 실행 증거와 범위

- [Godot 집계/OMNI](stage8-godot-summary.log), [유입 비교](stage8-godot-entry.log), [고정 자료·지문](../../../rust/fixtures/manifest-stage8.json).
- [집중 수치 관찰](stage8-summary-comparison.log), [Debug 전체](stage8-rust-tests.log), [Release 전체](stage8-rust-release-tests.log).
- [공개 API·단위·사용법](../summary-result.md), [이식 경계](../summary-plan.md).

초기 red는 없는 API를 확인했고, 이어 OMNI flag가 integral float인 점과 원자료의 품질 제외 null을 발견해 파싱 경계를 보완했다. 최종 집중 10개와 전체 Debug/Release가 모두 통과했다. 최종 전체 성공 이후에는 테스트를 재실행하지 않았다.

실험 계획 생성·완료 칸 재사용은 09, CLI와 CSV 파일 작성은 10, 화면 연결은 11 범위다. 전체 과학 기준 실험/F1~F6는 실행하지 않았고 기존 미완료·미달 결과를 통과로 바꾸지 않았다. 현재 검증 플랫폼은 Windows GNU Rust와 동결한 공식 Godot 빌드다.
