# Godot → Headless Rust 리팩토링 지침 및 단계별 프롬프트

작성 기준: 2026-11-06 현재 작업 폴더의 주요 소스 정적 확인. 이 문서는 실행할 작업 지침이며 Rust 구현이나 동등성 검증 완료 보고가 아니다.

2026-11-12 진행: 01~08 구현과 해당 인수 검사를 완료했다. 최신 완료 범위는 [OMNI·집계·최소 모멘트](summary-result.md), [차폐 한 칸 결과](cell-result.md)와 [작업 목록](../../.scratch/rust-headless/issues/README.md)에 기록했다. 실험 계획·재개, 제품 CLI와 시각화 전환은 후속 범위다.

2026-11-12 정리: 재실행으로 다시 얻을 수 있는 엔진·cargo 테스트 로그, 단계별 `manifest-stageN.json`, 완료한 1·2단계 프롬프트와 별도 계획 문서는 삭제했다. 삭제 전 상태는 커밋 f5d000d4에 있다. 링크가 없는 로그·manifest 이름은 그 커밋의 파일을 가리킨다.

목표는 **Godot 없이 빌드·실행·검증할 수 있는 Rust 연산 라이브러리**다. Godot은 입력과 시각화를 담당하고, CLI도 같은 라이브러리를 호출한다. 단순히 GDScript를 Godot Rust 바인딩으로 번역하는 것만으로는 이 목표를 달성하지 못한다.

## 사용하는 순서

04번 단일 입자 적분의 구현·Boris·substep·사건·퇴역 검증은 [이전 결과](particle-result.md)와 [완료 감사](evidence/stage4-audit.md)에 기록했다.

03번 장 평가와 05번 주입 생성기의 Rust 구현·수치 및 난수 비교는 [이전 결과](field-source-result.md)와 [완료 감사](evidence/stage3-audit.md)에 기록했다.

2단계의 구현과 왕복 검증 결과는 [데이터 계약](data-contract.md), [필드별 대응표](data-fields.md), [실행 기록](evidence/stage2-validation.md)에 있다.

현재 체크아웃의 1단계 분석 결과는 [기존 코드 분석](analysis.md), [분리 사양](spec.md), [필드와 단위](field-map.md), [검증 계획과 실측값](validation-plan.md)에 있다. 2단계를 시작할 때는 [선행 조건이 있는 후속 티켓](../../.scratch/rust-headless/issues/README.md)을 함께 사용한다.

아래 파일 하나를 해당 단계의 작업 채팅에 전달한다. 각 파일은 공통 규칙으로 이 README를 읽게 되어 있다.

| 단계 | 전달할 프롬프트 | 핵심 산출물 | 다음 단계 진입 조건 |
|---|---|---|---|
| 1 | 기존 코드 분석 | 의존성 지도, 범위표, 기준 결과 계획, 이전 사양·티켓 | 함수별 분리 경계와 보존할 동작 확정 |
| 2 | 데이터 구조 분리 | Rust 도메인 타입, 변환 규칙, 손실 검증 | 모든 이전 대상 필드가 추적되고 변환 검증 통과 |
| 3 | [Headless 라이브러리와 CLI](03-core-and-cli.md) | 순수 Rust 계산, CLI, 독립 테스트 | Godot 없는 실행과 기존 결과 비교 통과 |
| 4 | [시각화 API·IPC](04-visualization-interface.md) | 버전 있는 계약, 선택한 연결 방식, 통합 검증 | CLI·Godot 동일 입력 결과와 수명주기 검증 통과 |

각 단계는 앞 단계의 산출물을 읽고 이어 간다. 3단계는 내부 작업 단위별로 구현·테스트한다. 긴 작업을 한 번에 전면 재작성하지 않는다. UI 연결은 수치 동등성이 확인된 경로부터 전환한다.

## 현재 코드에서 확인한 출발점

아래는 조사 시작점이며 전체 코드 감사 결과는 아니다. 구현 시 현재 소스와 줄 번호를 다시 확인한다.

| 위치 | 확인한 내용 | 분리 방향 |
|---|---|---|
| `scripts/physics/em.gd` | SI 단위, Float64 벡터 함수, 쌍극자·Boris 계산 | 우선 이전할 작은 수학 모듈 |
| `scripts/physics/fields.gd`, `solar_source.gd` | 장·경계·태양풍 도달 계산 | 값으로 받은 설정·자료만 참조하는 계산 |
| `scripts/physics/particle_engine.gd` | `RefCounted`, 입자 Dictionary, `PackedFloat64Array`, Godot RNG, 주입·적분·통계·복원 | 엔진 독립 상태와 명시적 step API |
| `scripts/physics/native_accelerator.gd` | `ClassDB`로 네이티브 객체 생성, 평탄 배열 ABI | 기존 경로 비교 및 변환 어댑터 |
| `native/kernel_model.h`, `batch_kernel.h` | Float64 C 계산 및 다중 step 배치 | Rust 이전의 추가 기준 구현 |
| `native/accelerator.c` | GDExtension과 CPU/CUDA 실행 연결 | 코어 밖의 기존 어댑터 |
| `scripts/controller/simulation.gd` | OFF/ON 쌍, 실패 복원, 물리 시간과 재생·기록 제어 혼재 | 쌍의 계산 일관성과 UI 재생 제어 분리 |
| `scripts/shield/experiment.gd` | `Node`, 큐·worker·signal·파일 저장과 집계·최소 모멘트 계산 혼재 | 수학적 집계와 실험 실행기 분리 |
| `scripts/shield/cell_job.gd` | OFF/ON 칸 실행, dt 재시도, 신뢰 부족 판정 | 엔진 독립 실험 연산 |
| `scripts/shield/checkpoint_store.gd` | 해시 검사, Godot Variant bytes를 Base64로 저장 | 버전 있는 별도 저장 포맷과 명시적 변환 |
| `scripts/shield/lab_runner.gd` | worker 소유권, 시간 예산, 결과를 Vector2로 변환해 게시 | 스케줄링·화면 어댑터 |
| `scripts/controller/physics_job.gd` | 계산 결과와 같은 시각의 장 도형 생성 연결 | 순수 장 샘플링과 화면 도형 처리 경계 감사 |

현재 네이티브 계약에는 상수 슬롯 302개, 입자 stride 39개가 있고 배치에는 별도 헤더와 추가 슬롯이 있다. 이를 새 공개 API로 그대로 굳히지 않는다. 슬롯 의미를 먼저 표로 보존하고, 기존 경로 변환기에만 격리한다. `native/kernel_source.h`는 `tools/build-native.py`가 `kernel_model.h`에서 생성하므로 독립적인 물리 원본처럼 수정하지 않는다.

`particle_engine.gd`의 모델은 **공간 2차원·속도 3성분(2D3V)**이다. 위치 z를 0으로 유지하는 규칙과 vz의 효과를 각각 보존한다. 이를 리팩토링 중 3D 모델로 바꾸지 않는다.

## 권장 구조 — 1단계에서 확정할 제안

```text
Godot UI → sim-godot 어댑터 → sim-core
CLI      → sim-io          → sim-core
Godot UI → IPC 클라이언트 → CLI serve → sim-io → sim-core  [대안]
```

```text
rust/
  Cargo.toml                 # workspace
  Cargo.lock
  crates/
    sim-core/                # math, fields, particles, measurements, experiments
    sim-io/                  # 설정·결과·checkpoint 및 IPC DTO/codec
    sim-cli/                 # 파일, 명령행, 실행·취소·진행률
    sim-godot/               # 4단계에서 필요할 때만 생성
  fixtures/                  # 기존 경로에서 추출한 불변 입력·예상값·출처
```

`sim-core`는 표준 Rust 타입과 필요한 순수 Rust 의존성을 사용할 수 있다. `no_std`나 외부 crate 0개까지 요구하는 것은 아니다. 다만 Godot, C 커널, CUDA, 외부 MHD 실행 파일 없이 CPU 계산이 완결되어야 한다. 코어는 파일·프로세스·벽시계·Scene Tree에 접근하지 않는다. 설정, 장 표본, 물리 시간, 난수 상태는 명시적으로 받거나 소유한다.

처음에는 일반 struct와 `Vec<Particle>`로 검증하기 쉬운 구조를 만든다. SoA(성분별 배열), SIMD, 병렬 reduction, GPU는 성능 측정 후 별도 변경으로 다룬다. Rust로 옮긴다는 사실만으로 기존 C/CUDA보다 빠르다고 가정하지 않는다.

## 데이터 변환 기준

| 기존 표현 | 권장 코어 표현 | 주의점 |
|---|---|---|
| 물리 벡터 `PackedFloat64Array` | `[f64; 3]` 또는 작은 `Vec3d` | 길이 검사, 연산 순서, f32 변환 금지 |
| 화면 `Vector2/Vector3` | 화면 어댑터에서만 사용 | SI → 행성 반경 → 픽셀 변환은 표시 단계 |
| 설정 `Dictionary` | `SimulationConfig`와 하위 struct/enum | 기본값·누락·불법 값·구버전 migration 규칙 |
| 입자 Dictionary | `Particle` | 위치·속도 외 ID, 최초 속도, 무게, 출생 시각, 측정 플래그 등 전부 추적 |
| `Array[Dictionary]` | `Vec<T>` | 기존 순서·제거·집계 순서 보존 |
| Node·RefCounted 내부 상태 | 소유권이 명확한 `Simulation` | 상속·객체 ID를 물리 정체성으로 쓰지 않기 |
| Signal·Callable | 명시적 반환 이벤트 또는 호스트 명령 | Godot signal 방출은 어댑터 책임 |
| RNG 객체 | 버전 있는 PRNG 상태 | seed뿐 아니라 상태·샘플링 함수·호출 순서 필요 |
| `Time`, `_process(delta)` | 물리 step과 호스트 시간 예산 분리 | FPS가 계산식·난수 호출량을 결정하지 않기 |
| `FileAccess`, `res://` | `sim-io`와 호스트 파일 경로 | 코어는 파싱된 데이터만 받기 |

CoreState, DisplaySnapshot, Checkpoint는 서로 다르다. 화면 snapshot은 입자를 줄여 표시할 수 있지만 재시작용 checkpoint에는 모든 계산 상태가 필요하다. 실험의 완료 칸 목록을 저장하는 checkpoint와 진행 중인 한 칸의 입자 상태를 저장하는 checkpoint도 구분한다.

## 결과 보존과 검증 기준

1. **기준 고정:** commit, 수정 파일 해시, 설정, 입력 자료 해시, 실제 backend, Godot·컴파일러 버전, seed/난수 방식, 실행 명령을 남긴다. 수정 작업 폴더에서는 commit ID만으로 기준을 식별하지 않는다.
2. **난수와 적분 분리:** 기존 경로에서 초기 입자와 step별 주입 입력을 추출한 fixture로 적분을 먼저 비교한다. 이후 동일 PRNG·정규분포 변환·호출 순서를 이식하고 독립적인 장기 주입 실행을 검증한다. fixture 재생만 되는 구현은 최종 headless 완료가 아니다.
3. **동등성 계층:** ID·카운트·이벤트 종류·순서·상태 전이는 정확히 비교한다. 부동소수점은 물리량별 `abs(a-b) <= atol + rtol*max(abs(a),abs(b))`를 기본으로 하고 단위·0 근방·경계 사건을 고려해 구현 전에 허용 오차를 고정한다. 동일 조건에서 비트 일치를 요구하는 기존 검사는 유지한다. 언어·플랫폼 전체의 비트 일치를 근거 없이 약속하지 않는다.
4. **물리 검증 별도 유지:** 장이 없을 때의 직선 운동, 균일 B에서 속력, 전기장 가속, dt 수렴, 경계 통과·흡수, OFF/ON 실패 복원, 가중 통계·신뢰 구간, 표본 부족 판정을 검증한다. 기존 결과와 같다는 사실은 실제 물리 정확도가 개선되었다는 뜻이 아니다. 기존 실패·미검증 항목도 그대로 기록한다.
5. **완료 조건:** Godot 실행 파일·프로젝트·동적 라이브러리 없이 코어/CLI를 빌드·테스트·실행한다. Cargo 의존성 그래프와 build script까지 검사한다. 외부 crate 다운로드는 가능해도 Godot 설치가 필요해서는 안 된다.
6. **성능 별도 측정:** 같은 입력·작업량·출력 빈도로 release 계산 시간, peak memory, 변환·직렬화 시간, UI 지연을 구분한다. 적은 입자·완화된 오차·생략된 통계를 속도 향상으로 계산하지 않는다.

Godot은 RNG 내부 알고리즘을 구현 세부사항으로 명시한다. 따라서 Godot과 Rust에 같은 seed를 넣는 것만으로 동일 시퀀스가 보장되지는 않는다. 버전 고정과 실제 출력 fixture가 필요하다. [Godot RNG 문서](https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.html)

## 단계 실행 공통 규칙

- 이 문서는 리팩토링 절차다. 기존 장시간 기준 실험·성능 목표·물리 모델 확장을 자동으로 재개하는 지시가 아니다.
- 현재 `AGENTS.md`, `CLAUDE.md`, `docs/agents/`, `GLOSSARY.md`와 관련 사양을 확인한다. 기존 작업 변경은 보존하고 자동 커밋·reset·일괄 포맷하지 않는다.
- 실제 구현 전 `grill-with-docs`로 코드에서 답이 나오지 않는 설계 결정만 확인한다. 이미 정해진 범위는 재승인하지 않는다. 여러 세션이면 `to-spec` → `to-tickets`, 각 티켓은 `implement` 및 필요한 `tdd`, 완료 시 `code-review`를 사용한다. 필요한 스킬이 누락되면 누락을 알리고 실행 가능한 범위와 막힌 범위를 구분한다.
- 프로젝트의 기존 로컬 티켓 방식을 따른다. 이번 작업의 티켓 경로는 `.scratch/rust-headless/issues/`를 제안하며 외부 이슈를 자동 발행하지 않는다.
- 첫 이전 단위는 `em → fields/solar_source/confined → particle step → OFF/ON → experiment 집계·실행`을 제안한다. 관측 재생·MHD 실행·자료 변환·도형 계산 등은 1단계에서 모두 목록화하고 후속 이전/어댑터 유지/비대상을 명시한다. 작은 단위 완료를 전체 시뮬레이션 분리 완료로 보고하지 않는다.
- 수치 의미 변경, 성능 최적화, UI 재설계는 별도 티켓으로 분리한다. 기존 버그가 드러나면 기존 동작 fixture와 올바른 물리 검증을 구별해 보고한다.
- 단계 보고는 변경·산출물, 실행한 검증과 실제 결과, 실패·미확인, 다음 단계 조건 순서로 쓴다. 미실행 검사는 통과로 표시하지 않는다.

## 연결 방식 선택 기준

| 방식 | 적합한 상황 | 비용과 검증 |
|---|---|---|
| GDExtension 어댑터 | 같은 PC에서 잦은 실시간 표시 | 엔진/바인딩 버전 및 worker 수명주기 검증, 배치 변환 비용 |
| 별도 CLI 프로세스 + IPC | 장시간 연산의 프로세스 분리, 다른 시각화 도구 연결 | 프로세스 종료·재연결, 메시지 framing, 직렬화·복사 비용 |
| CLI 결과 파일 재생 | 처음 수치 동등성을 확인할 때 | 구현이 작지만 실시간 제어는 제공하지 않음 |

우선 파일 기반 CLI로 코어를 검증한다. 기존 Godot 화면의 실시간 연결은 얇은 GDExtension을 기본 후보로, 프로세스 격리가 중요하면 IPC를 선택한다. 두 실시간 전송 수단을 동시에 구현할 필요는 없다. 4단계에서 양쪽의 논리 계약을 정의하고 하나를 선택한다.

활성 Scene Tree 접근은 worker에서 수행하지 않는 것으로 설계한다. worker는 Rust 상태를 소유하고, Godot 주 스레드가 완성된 snapshot을 화면에 적용한다. [Godot 스레드 안전성 문서](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html)

코어/CLI만 기본 workspace 대상으로 둘 수 있다. Godot 어댑터 빌드는 별도 검사로 구분하되, 실제 의존성 분리는 Cargo 그래프로 확인한다. [Cargo workspace 문서](https://doc.rust-lang.org/cargo/reference/workspaces.html)

바인딩 선택 시 설치된 Godot 런타임과 대상으로 삼는 GDExtension API 버전을 각각 확인한다. `project.godot`의 feature 문자열만으로 실행 버전을 확정하지 않는다. [godot-rust 호환성 문서](https://godot-rust.github.io/book/toolchain/compatibility.html)
