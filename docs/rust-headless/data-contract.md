# 2단계 데이터 계약

기준은 1단계의 main@ab3223f16과 Godot 4.7.2다. 기존 Godot 초기화·주입·적분·저장기를 실행해 얻은 자료를 Rust가 읽는다. [기준 자료와 지문](../../rust/fixtures/manifest.json), [전체 394개 필드 대응](data-fields.md), [물리 의미와 슬롯 원전](field-map.md)을 함께 사용한다.

## 설정과 상태의 소유권

sim-core는 serde만 의존한다. PhysicsConfig는 장·원천·경계·측정 정의, NumericalConfig는 dt·seed·표본·substep·퇴역 정책, ExecutionConfig는 요청 backend·계측 정책을 담는다. 실행 설정은 설정 왕복과 출처 확인을 위해 함께 운반한다. 물리 함수에 실행 설정을 전달하는 경계는 3단계에서 정의한다. Node·색·화면 배율·벽시계는 코어 설정에 없다.

ParticleSpecies, Population, FieldModel, SourceMode, Geometry, Placement, Planet, MeasurementKind, Reconnection, OverflowPolicy, StepOutcome, CellResult가 유효한 범주를 표현한다. 번역 가능한 판정 설명은 문자열로 보존하며 실제 수용 판정은 accepted/numerically_reliable/shadow_converged와 표본수로 판단한다. 동적 JSON은 sim-io에서만 해석한다. core 상태에 자유 형식 JSON 사전이 없다.

SimulationState는 OFF/ON BranchState·실제 Domain·설정 변경 LiveEvent를 소유한다. 각 branch는 RNG·ID·순서 있는 Particle·잔여 주입량·MeasurementState를 보존한다. DisplaySnapshot은 계산 초·step·revision과 m 단위 좌표를 복사하며 원본을 바꾸지 않는다. SimulationCheckpoint의 정보는 버전 있는 solar-wind-state/1 envelope로 저장한다. ExperimentCheckpoint는 사양과 완료된 CellResult·지문을 저장한다. 진행 중인 칸은 다시 계산한다.

파생 영상 계수·장 캐시는 동일 설정과 표 해시로 다시 만든다. 네이티브 batch 임시 버퍼와 worker token, history·화면 녹화 프레임 예산은 호스트 소유다. 기존 표시용 telemetry·CSV/PNG·전체 녹화 타임라인은 이 단계 코어 상태에 넣지 않는다. 변환 도구는 녹화의 마지막 완료 프레임을 선택하며 provenance에 이 선택을 기록한다. 원본 녹화 전체를 유지한다.

## 좌표·정수·부동소수점

위치는 행성 중심의 x/y 자오면에서 m, z=0이다. 태양 방향은 −x, 북쪽은 +y다. 속도는 [f64;3]이며 vz를 유지한다. 설정의 AU·Rp·deg는 접미사 의미를 유지한다. 도메인은 실제 xmin/xmax/height(m)를 저장한다. 계산 시각과 UTC는 각각 time_s와 omni_utc_s로 구분한다.

정상 설정 seed는 0..2147483647이다. ID/다음 ID는 0..i64::MAX, RNG 상태는 signed i64 십진 문자열이다. 2⁵³+1 ID도 일반 저장 경로에서는 정확하다. C ABI의 double ID 슬롯은 0..2⁵³−1로 제한하며 더 큰 값은 오류로 반환한다. 소수 ID·불명 enum·잘못된 길이를 반올림하지 않는다.

정확한 JSON은 float를 f: 뒤에 little-endian 8바이트의 16진수로, 정수를 i: 뒤 십진 문자열로 저장한다. 문자열이 f:/i:/s:로 시작하면 s:를 한 번 붙인다. 따라서 −0, subnormal, 큰 유한값, NaN 비트, ∞가 십진 JSON 파싱에 영향을 받지 않는다. schema는 명시적으로 검사한다. 이 포맷은 Godot Variant 바이트를 Rust에서 직접 파싱할 필요를 없앤다.

| 위치 | 비유한 값의 의미와 처리 |
|---|---|
| 입자 위치·속도·질량·시간·일반 설정·계측 누적량 | 유효한 상태에는 허용하지 않음. 구조화된 필드 오류 |
| off/on_standoff_m와 native r₀ | NaN은 해당 경계 미정의, +∞는 무한 경계. 비트를 그대로 저장 |
| 비율·플럭스·감소율·CI | 0분모 또는 표본 부재는 NaN. 표본수·field_model·measurement_kind와 함께 해석하며 유효한 0과 구분 |
| EntryEvent.boundary_* | null은 경계 진단 부재. 세 키를 null 그대로 보존 |
| source_y_m | 누락은 미기록. native 40번의 NaN과 대응. 0 m와 구분 |
| 계산 실패·신뢰 부족·미수렴·미완료 | StepOutcome/CellResult 오류, 신뢰 bool과 원인 문자열·재시도 이력을 함께 저장 |

## 변환과 호환 정책

현재 설정 Dictionary의 모든 기본 키와 실제 추가 설정은 config.rs에 대응한다. 구형 설정 누락은 Config.migrate와 같은 Local boundary·start_at_arrival=false·GDScript 등을 적용한다. 그 외 필수 키, 미지원 enum 및 알려지지 않은 키는 거부한다. 새 schema는 명시적 변환을 추가한 뒤 허용한다.

기존 녹화 solar-wind-recording/1과 shield-experiment-checkpoint/1은 Export-RustLegacy.gd로 읽는다. 기존 loader의 payload 검증과 objects-disabled Variant decoder를 사용한다. 녹화는 Simulation.restore가 누락된 birth·계측 필드를 기존 규칙으로 보완한 뒤 snapshot한다. 실험 파일은 소스 지문·checksum·파일 sequence를 기존 Store.read로 검증한다. 코드 지문이 다른 파일은 거부하며 원인을 출력한다.

중립 결과에 원본 SHA-256·Godot hash·프레임 선택을 보존한다. Rust의 decode_imported_state/experiment와 encode_imported_state/experiment는 이 provenance도 왕복한다. 새 상태를 직접 저장하는 encode_checkpoint/experiment는 가져오기 메타데이터가 필요 없는 진입점이다. checkpoint_base·원본 파일 경로·saved_at은 출처 도구의 호스트 정보이며 과학 상태에 넣지 않는다.

일반 JSON에서 이미 null로 손실된 NaN과 ∞는 복구하지 않는다. lossless payload가 없는 파일은 이 도구가 거부한다. 필수 상태를 추측해 채우는 별도 경로는 없다.

native.rs는 상수 302칸, 입자 39칸, 배치 입자 41칸, 배치 사건 42칸, 헤더 16칸의 이름 있는 표현을 제공한다. 영상 좌표 17×2와 모멘트 4×17×3은 고정 배열이다. source 6칸은 CustomSource의 순서에 해당한다. 예약 슬롯은 0으로 검사한다. 단계 3에서 실제 native 호출을 대체할 때 이 어댑터를 비교 자료로 사용한다.

## 재생과 검증

저장소 루트에서 기존 tools/Find-Godot.ps1로 엔진 경로를 얻는다. Godot을 호출할 때 --headless --path . 뒤에 다음 --script를 지정한다.

- res://tools/rust_oracle.gd는 고정 파일과 새 계산을 비교한다. Local/Solar, 두 종, 기각, 충돌, 오류 및 복원을 포함한다. 두 seed 실행의 완전한 결과와 고정 입력의 무난수 적분을 검사한다. --freeze는 파일이 없을 때만 생성하며 다른 기존 기준을 덮어쓰지 않는다.
- res://tests/rust_legacy_export_tests.gd는 실제 recording Variant/Base64와 checksum 있는 완료 칸 파일을 만들어 기존 검증기를 통한 변환을 검사한다.
- res://tools/Export-RustLegacy.gd -- recording INPUT OUTPUT 또는 -- experiment INPUT OUTPUT으로 이전한다. 출력은 새 파일이어야 한다.
- tools/Test-RustData.ps1은 cargo test --locked --workspace를 실행한다. Rust가 설치된 환경에서는 rust 폴더에서 같은 Cargo 명령을 직접 쓸 수 있다. 프로젝트 전용 Windows GNU 도구가 있으면 한글 경로 링커 문제를 피하도록 TEMP에서 빌드한다.

검사는 Rust가 Godot 기대값 전체를 읽고 다시 만든 JSON의 필드·배열 순서·숫자 비트를 비교한다. 별도로 2⁵³ 초과 ID·i64::MIN RNG·−0·최소 정규수·최대 유한값, 누락 migration, 비유한 누적값·미래 출생·오류 schema·배열 길이·enum·정수 overflow, native 슬롯, null·∞ 의미, 중복 cell_index, 빈 입자군과 표시 불변성, 기존 파일 provenance를 검사한다. [실제 실행 기록](evidence/stage2-validation.md)

2단계의 Rust 코어는 데이터 구조와 입력 검증을 제공한다. 물리 알고리즘·RNG 생성기의 Rust 이식과 1000 step 중단/재개 동등성은 03~06번 티켓의 수용 조건이다.
