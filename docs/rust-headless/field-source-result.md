# 03 장 평가·05 주입 생성기 이전 결과

2026-11-10 기준으로 순수 Rust의 장 평가·이론값과 주입 생성기를 구현했다. 기준 엔진은 Godot 4.7.2, 원본 commit은 ab3223f16이다. [새 기준 자료와 원본 지문](../../rust/fixtures/manifest-stage3.json) · [검사 로그](evidence/stage3-rust-tests.log) · [Release 검사 로그](evidence/stage3-rust-release-tests.log)

## 구현된 공개 경계

| 코드 | 책임과 보존한 규칙 |
|---|---|
| sim-core/em.rs | 고정 xyz 벡터 연산·방향·구 내부/외부 쌍극자·토로이드·자기압. Godot이 해석한 상수의 실제 f64 비트 |
| sim-core/solar.rs | 태양 표면부터의 비행 거리, 정상/폭풍 도달, 첫 도달, 다음 유입과 남은 시간 |
| sim-core/fields.rs | FieldContext와 Wind, 고정 영역, GEO/L1/고정 위성 위치, IMF·대류 전기장, 행성/위성/결합 장, 경계 길이 척도, 기존 화면의 추정량 |
| sim-core/projector.rs | 명시적으로 전달받는 17개 영상·128개 표본·34×128 행렬, 중심/비중심 원천의 투영과 재결합 보정 |
| sim-core/confined.rs | 압력 균형 반경, quiet/storm/absent 위상, nested 위성, Shue 경계 포함·법선, 노출 길이·폭·거리. 계수와 경계는 생성 뒤 불변, 노출 도형은 세 위상별 캐시 |
| sim-core/scaling.rs | 상류 총압, 균형 장, 자기 거품, 요구 모멘트, 행성 경계·충격파, 그림자, 관성 길이·회전 반경, 영역 분류와 로그 간격 요구 곡선 |
| sim-core/rng.rs | PCG32 초기화·상태 복원, Godot 표준 정밀도 범위/정규 샘플링 |
| sim-core/injection.rs | SourceState 초기 모집단·후속 주입, 후보 순서·종·ID·양의 flux 채택·행성 내부 기각·분수 잔량, SourceCheckpoint |
| sim-io/field_oracle.rs | 표를 읽어 차원과 유한성을 확인한 뒤 Projector에 전달. Godot 기준 자료의 무손실 디코딩 |

물리 코어의 production dependency는 serde다. Godot 바인딩·네이티브 커널·CUDA를 호출하지 않는다. 코어의 통합 테스트는 dev-dependency인 sim-io를 이용해 고정 자료를 읽는다. 정식 CLI의 파일 실행 연결은 10번 티켓에서 이 API를 호출한다.

기본 장 컨텍스트는 FieldContext::new이며, 복원한 실제 영역은 with_domain으로 전달한다. OFF/ON 입자 실행을 준비할 때는 for_branch를 쓰고 조회에 같은 branch의 shield 인수를 전달한다. 이 생성 경로는 기존 Particle 초기화처럼 OFF의 planet_effective_pressure_pa를 제거한다. raw 장 컨텍스트와 branch 초기화의 의미는 기존 Godot과 대응한다.

장 값의 시간은 계산 초, 위치는 행성 중심 m, 속도는 m/s, E는 V/m, B는 T다. 노출 곡선과 요구 곡선은 f64 점을 반환한다. Godot에서 마지막에 적용하던 Vector2 표시 반올림과 번역된 이론 설명은 화면 어댑터의 책임이다. 영역 분류는 RegimeId와 물리 길이로 반환한다.

입자 적분의 Boris 갱신·경계 교차 사건 처리와 쌍의 확정/복원은 각각 04·06번 티켓에 이어진다. 이번 source API의 emit은 생성기 상태만 진행한다. 이후 입자 적분이 실패하면 호출자가 SourceCheckpoint를 복원한다. 실제 Godot 오류 사례에서도 이 호출 순서로 대조했다.

## 수치 동등성

| 고정 자료 | 범위 | 결과 |
|---|---|---|
| godot-field-v1.json | 진공/가둔 × 4종 형상 × Local/Solar, 위성 ON/OFF, 폭풍 전후 512조회 | 최대 B 절대 차이 0 T, E 차이 0 V/m |
| godot-field-extended-v1.json | 14설정 1,092조회. 기울어진 축, GEO/L1, 북/남 IMF·재결합, 유효 압력, 넓어진 실제 영역, 소멸/0인 원천, 경계 양쪽 | 최대 B 절대 차이 3.308722450212111×10⁻²⁴ T, E 차이 0 V/m |
| godot-branch-fields-v1.json | 실제 Particle.new의 OFF/ON과 유효 압력 2개, 16조회 | B/E 차이 0, 원래 branch의 반경·포함 판정 일치 |
| extended의 summary/curve | 설정별 상류 압력·장·온도, 균형 반경/모멘트, 충격파·그림자·영역 분류·요구 곡선 | 유한값 허용치 내, NaN/∞ 및 분류 일치 |

총 1,620개 조회에서 장 세 레이어, wind의 세 성분, 밀도·온도·압력, 도달 시각, 길이 척도를 비교한다. 추가 자료는 경계 반경·내부 여부, 노출 길이·폭·거리·법선과 추정량도 비교한다.

허용식은 성분별 abs(actual−expected) ≤ atol + 10⁻¹¹×abs(expected)다. B의 atol은 10⁻¹⁸ T, E는 10⁻¹² V/m, 시각은 10⁻¹² s, 경계·도형 길이는 10⁻⁸ m다. 이론량은 코드의 테스트에 명시된 단위별 절대 허용치를 함께 적용한다. NaN과 ∞는 별도 상태로 판정하며, bool과 enum은 정확히 비교한다. 원전은 [검증 계획](validation-plan.md)과 field_oracle.rs의 명시적 허용치다.

정확한 경계면 자체는 1 m의 반경과 바로 인접한 f64 표현값으로 검사한다. Godot의 r ≤ boundary_radius 포함 규칙을 보존했다. 일정한 IMF와 대류 전기장의 해석 사례, 누락·잘못된 차원·비유한 계수표, Godot의 최대 이온 전하, phase 캐시 재사용도 별도 검사한다.

## 난수·주입 동등성

| 고정 자료 | 비교 범위 |
|---|---|
| 1단계 rng-probe.json | seed 20261015, 혼합 randfn/range 8쌍, 각 출력 f64 바이트와 호출 뒤 signed RNG 상태 |
| 2단계 godot-v1.json | Local/Solar 초기 입자와 실제 step의 주입, 충돌/오류 사례의 source 진행·복원 |
| godot-injection64-v1.json | seed 0/20261015/2147483647 × Local/Solar, Both, 64 step |
| godot-injection-extended-v1.json | Protons/Electrons/Both × Local/Solar, 2가 이온·4배 이온 질량, 폭풍 도착 전·시작·끝·일시적 부재, 64 step |
| godot-rng-edges-v1.json | raw 상태 0/1/−1/i64::MIN/i64::MAX, 지수 0과 정규분포 epsilon 경로 |

64 step 자료는 12개 설정의 768회 생성 구간, 초기 후보 160개와 step 후보 728개를 포함한다. step 후보 298개가 기각된다. Godot의 원래 initialize_population와 step을 실행하고 sample_particle을 계측한다. 테스트용 입자 적분만 생존 결과를 반환하며, 후보의 accepted와 실제 생존 ID 목록을 초기화와 각 step 뒤에 대조한다. 기각 정책과 실제 source 루프를 함께 검증한다.

모든 후보의 ID·종·채택 여부·난수 전후 상태, 입자 스칼라와 p/v/initial_v/source_y의 f64 비트를 정확히 비교한다. 32 step 후 SourceCheckpoint로 복원한 이후에도 같은 결과다. 주입 잔량 비트, 다음 ID와 최종 RNG 상태도 같다. 잘못된 시각·영역·잔량·ID 고갈·후보 예산은 상태 변경 전에 오류를 반환한다.

표준 Godot의 real_t가 f32인 난수 진입점에서 중간 반올림을 보존했다. 특히 정규분포 식의 −2.0 리터럴이 sqrt와 곱을 f64로 승격하는 순서가 필요했다. 전자 전하 상수는 GDScript의 십진 해석이 Rust 리터럴과 1 ULP 달랐으므로, EM과 설정 검증 모두 실제 Godot 상수의 동일한 비트를 사용한다.

비트 동등성을 직접 확인한 대상은 이 자료의 공식 Windows x86_64 Godot 표준 정밀도 빌드와 Windows GNU Rust다. 다른 플랫폼과 double-precision Godot 빌드는 해당 빌드에서 기준 자료를 다시 비교해야 한다. RNG를 새 알고리즘으로 바꾸거나 과학적 허용 오차로 출력 불일치를 통과시키는 경로는 없다.

## 재현과 검토

저장소 루트에서 tools/Test-RustData.ps1 -CoreTest field_oracle 또는 -CoreTest injection_oracle로 개별 검사를 실행한다. 같은 명령의 Cargo 형태는 rust 폴더에서 cargo test --locked -p sim-core --test field_oracle와 injection_oracle다. 전체는 tools/Test-RustData.ps1, Release는 -Release다.

Godot producer는 tools/rust_field_oracle.gd, rust_field_extended_oracle.gd, rust_branch_field_oracle.gd, rust_injection_oracle.gd, rust_injection_extended_oracle.gd, rust_rng_edge_oracle.gd다. --headless --path . --script res://tools/파일명으로 실행한다. 기존 frozen 파일과 다르면 종료 코드 1로 거부한다. [명령·종료 코드·실행 시간](../../rust/fixtures/manifest-stage3.json)

두 축의 정적 검토에서 경계 등호, 상수 상한, 변경 가능한 반경과 계수, 노출 캐시, branch 압력, 원래 주입 루프와 실제 채택 대조를 확인·보완했다. 관련 회귀 검사를 포함했다. 검증 결과를 [완료 감사](evidence/stage3-audit.md)에 요구별로 연결했다.

과거 manifest.json의 Cargo.lock 해시는 2단계 당시 자료다. 이번 테스트의 dev-dependency 추가로 바뀐 lock과 현재 Rust 소스의 해시는 manifest-stage3.json에 따로 기록한다. 기존 고정 입자·재시작 fixture와 조사한 원본 165개 파일은 그대로 보존됐다.

난수 구현의 대조 원전은 다음과 같다. [Godot RNG 진입점](https://raw.githubusercontent.com/godotengine/godot/ed1daf0bf001b61586d9930840f2f1394092c079/core/math/random_number_generator.h), [샘플링 식](https://raw.githubusercontent.com/godotengine/godot/ed1daf0bf001b61586d9930840f2f1394092c079/core/math/random_pcg.h), [PCG32 상태 전이](https://raw.githubusercontent.com/godotengine/godot/ed1daf0bf001b61586d9930840f2f1394092c079/thirdparty/misc/pcg.cpp), [기본 sequence](https://raw.githubusercontent.com/godotengine/godot/ed1daf0bf001b61586d9930840f2f1394092c079/thirdparty/misc/pcg.h)
