# 2단계 프롬프트 — 엔진 독립 데이터 구조

아래 본문을 작업 지시로 사용한다.

---

1단계의 분석과 사양을 바탕으로 Godot 데이터 표현을 순수 Rust 타입으로 분리하라. `docs/rust-headless/README.md`, `analysis.md`, `spec.md`, `validation-plan.md`와 현재 지시서를 먼저 읽어라. 선행 산출물이 없거나 미확정 의미가 있으면 그 부분부터 보완하고 추측으로 타입을 확정하지 않는다.

이 단계의 변경은 타입·검증·변환·필요한 crate 뼈대와 테스트까지다. 물리 적분 알고리즘과 화면 실행 경로 전환은 다음 단계에서 한다.

1. 다음 형식으로 전체 필드 대응표를 만든다.

   `기존 경로/키/슬롯 | 의미 | SI 단위 | 좌표·축 | 범위 | 기본값/누락 의미 | Rust 타입 | 지속 여부 | 변환 방법 | 검증 fixture`

   `config.gd` 기본값·검증·migration, 입자의 동적 키, snapshot/restore, 네이티브 상수·입자·배치·이벤트 슬롯을 모두 확인한다. 예시 타입에 없는 실제 필드를 누락하지 않는다.
2. 코어 타입은 실제 사용 범위에 맞춰 설계한다. 예: `SimulationConfig`, `Particle`, `ParticleSpecies`, `FieldModel`, `Geometry`, `Domain`, `MeasurementState`, `StepOutcome`, `SimulationError`, `CellResult`. 알려진 상태는 enum으로 표현한다. `HashMap<String, Value>`나 `serde_json::Value`를 코어 상태의 대체물로 쓰지 않는다.
3. 물리 벡터는 `[f64; 3]` 또는 f64 필드를 가진 작은 타입으로 만들고 필요한 덧셈·내적·외적만 제공한다. `Vec<f64>`는 길이가 동적인 배열에 쓴다. 위치 2D/속도 3D 규칙과 degree/radian 변환 경계를 문서화한다. 화면용 Vector2로 왕복해 정밀도가 줄어드는 경로를 제거한다.
4. 설정을 물리·수치·표시·실행 설정으로 나눈다. 물리 코어에는 화면 배율·색·Node 경로·벽시계 예산을 넣지 않는다. 알고리즘에 실제 영향을 주는 max_substeps·퇴역 정책 등은 수치 설정에 남긴다. 입력 검증은 변환 후 실행 전 수행한다.
5. 상태를 구분한다.

   - `SimulationState`: 계산을 진행하는 완전한 소유 상태.
   - `DisplaySnapshot`: 물리 시각·revision이 붙은 읽기 전용 표시 데이터.
   - `SimulationCheckpoint`: RNG, 주입 잔여량, 다음 ID, 누적값·보정항, 측정 플래그, OFF/ON 상태 등 재시작에 필요한 전체 상태.
   - `ExperimentCheckpoint`: 사양·완료 칸·각 결과·실행 출처. 진행 중 칸 재개를 지원하는지는 별도 명시.

6. NaN/Inf의 의미를 필드마다 분류한다. 계산 오류, 표본 부족, 아직 측정 안 됨, 무한 경계가 서로 다르면 enum/상태+값으로 구분한다. 내부 계산에 필요한 비유한 값의 의미는 보존하고, JSON에서 단순 null로 바꿔 의미가 사라지지 않게 한다.
7. ID·seed·RNG state의 기존 부호/비트 표현을 조사한다. Rust 정수형과 JSON 10진 문자열 간 범위·음수 처리 규칙을 명시한다. checkpoint의 Float64 비트 보존이 필요하면 비트 표현이나 명시한 이진 포맷을 쓰고 일반 표시 JSON과 분리한다.
8. 기존 Dictionary/배열 변환은 코어 외부 어댑터에 둔다. `TryFrom` 또는 동등한 검증 가능한 변환을 사용하며 배열 길이·enum 코드·범위 오류를 구조화해 반환한다. 302 상수/39 입자 슬롯이라는 현재 레이아웃을 읽고 배치 추가 슬롯까지 매핑한다. 무의미한 index 상수를 새 코어 공개 API로 노출하지 않는다.
9. 변환 검사를 작성한다. 대표·경계 설정, 빈 배열, 잘못된 길이/코드, 큰 ID·seed, 매우 작은/큰 유한 값, 비유한 의미, 전체 입자 필드 round-trip을 포함한다. Godot round-trip 검사는 레거시 어댑터 검사로 분리하고 코어 테스트는 Godot 없이 실행한다.
10. 저장 포맷에 schema version과 migration 정책을 정한다. 기존 Variant bytes는 Rust JSON parser로 바로 읽을 수 있다고 가정하지 않는다. 별도 레거시 exporter로 중립 포맷을 생성하는 방안과 기존 파일을 읽기 전용으로 보존하는 방안을 설계한다. 원본 및 변환 후 해시·출처를 유지한다.

산출물:

- `docs/rust-headless/data-contract.md`: 모든 이전 필드, 단위·좌표·정밀도, 누락·비유한 값 정책.
- `rust/crates/sim-core/`: 엔진 독립 타입·검증·수학 기초 타입.
- `rust/crates/sim-io/`: 필요한 DTO·codec·레거시 변환 경계. 코어를 역으로 의존시키지 않는다.
- 변환 fixture·검사와 실제 실행 결과.

완료 조건: 이전 대상의 모든 필드가 대응표와 구현에서 연결되고, 생략 필드는 이유가 있다. 필수 상태의 round-trip이 통과하고 코어 의존성에 Godot 타입·라이브러리·네이티브 C/CUDA 호출이 없다. 알고리즘 이전이나 화면 전환을 완료했다고 보고하지 말고 다음 단계의 준비 상태를 보고하라.
