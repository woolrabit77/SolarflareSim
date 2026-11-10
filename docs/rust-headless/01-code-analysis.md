# 1단계 프롬프트 — 기존 코드와 의존성 분석

아래 본문을 작업 지시로 사용한다.

---

이 프로젝트의 시뮬레이션 연산부를 Godot 없이 실행되는 순수 Rust crate로 분리하려 한다. 지금은 **분석·분리 사양·검증 계획 작성** 단계다. 런타임 소스는 수정하지 말고 조사 산출물을 작성하라.

먼저 `docs/rust-headless/README.md`의 공통 규칙과 현재 프로젝트 지시서를 읽어라. 주요 경로는 README에 있으나 현재 코드를 직접 확인하라. 아래 산출물 경로는 새로 만들 제안이며 기존 파일이 있으면 내용을 확인하고 갱신하라.

1. 현재 브랜치, commit, 작업 폴더 변경, 실행 진입 scene, 사용 중인 계산 backend를 조사한다. 실행하지 않았다면 backend는 구성상 후보와 런타임 확인 여부를 구분한다. 진행 중인 다른 계산이나 미커밋 결과를 변경하지 않는다.
2. `scripts/physics`, `scripts/controller`, `scripts/model`, `scripts/shield`, `scripts/view`, `native`, 테스트·빌드 도구의 호출 관계를 조사한다. Node 상속만 검색하지 말고 preload/load, Autoload, signal, Callable, Variant, Dictionary, PackedArray, RNG, 파일·시계·worker·클래스 생성의 간접 의존성도 추적한다.
3. 함수 또는 응집된 기능 단위로 다음 표를 채운다.

   `파일:줄 | 함수/상태 | 입력·출력 | 단위·좌표·정밀도 | 읽기·변경하는 상태 | Godot 의존성 | 부작용 | 호출자 | 분리 목적지 | 기존 테스트 | 이전 난도`

4. 각 기능을 A 순수 연산, B 연산과 엔진 호출 혼합, C 표시·입출력·실행 관리로 분류한다. B에는 정확한 분리 경계를 제시한다. 예를 들어 `experiment.gd`의 집계·최소 모멘트 계산과 Node 큐·signal·checkpoint 저장을 따로 분류한다.
5. `em.gd`와 `native/kernel_model.h`의 중복 물리식을 비교하고 실제 기준 경로를 결정한다. GDScript/Native CPU/CUDA 중 무엇을 검증했는지 각각 기록한다. 생성된 `kernel_source.h`의 원본을 추적하고, 기존 C를 호출하는 Rust wrapper를 최종 순수 Rust 구현으로 간주하지 않는다.
6. `particle_engine.gd`의 2D3V 제약, Float64, 적응 substep, 경계 사건 순서, 주입 난수 소비, 퇴역, 측정 창, 누적량을 조사한다. `simulation.gd`의 OFF/ON 실패 복원과 `cell_job.gd`의 dt 재시도·신뢰 판정도 명시한다.
7. 난수 재현성 계획을 만든다. 설치된 Godot의 실제 버전·빌드와 RNG 구현을 확인할 방법, 초기 입자와 step별 주입 fixture, Rust PRNG 및 정규분포 샘플링 동등성 시험을 분리한다. seed 일치만으로 충분하다고 결론 내리지 않는다.
8. checkpoint/녹화/재생의 저장 상태를 조사한다. 완료 칸 목록과 입자 재시작 상태를 구분하고 Godot Variant bytes, Base64, NaN/Inf, 64비트 ID/seed, 소스·입력 해시의 이전 위험을 기록한다.
9. 화면 `_process(delta)`·40 ms 작업 예산 같은 호스트 시간과 물리 dt의 관계를 조사한다. `physics_job.gd`의 장 도형 생성이 어떤 계산 상태·시각을 요구하는지도 추적한다. 순수 장 평가와 시각화 전용 후처리를 분리할 경계를 제안한다.
10. 전체 범위표를 작성한다. 입자·차폐뿐 아니라 MHD 실행, 관측 재생, 자료 보간, 도형 생성의 소유자를 기록하고 각 항목을 이번 이전/후속 이전/어댑터 유지/비대상으로 표시한다. 비대상은 이유와 남는 Godot 의존성을 적는다.
11. 검증 행렬을 만든다. 우선 다음 테스트에서 보존할 계약을 추출한다.

    - `tests/shield_multistep_tests.gd`, `tests/native_acceleration_tests.gd`
    - `tests/precision_regression_tests.gd`, `tests/worker_lifecycle_tests.gd`
    - `tests/shield_sampling_tests.gd`, `tests/shield_checkpoint_tests.gd`
    - `tests/shield_experiments_tests.gd`, `tests/shield_fidelity_tests.gd`

    파일 존재와 내용을 확인하고 추가로 필요한 테스트를 찾는다. 테스트가 있다는 사실과 현재 통과한다는 사실을 구분한다. 기준 fixture별 입력·관찰 시점·예상 출력·허용 오차·출처·재생 명령을 계획하고, 대규모 실험은 자동 실행하지 않는다.
12. 구현 전 결정할 질문은 코드에서 답이 나오지 않는 것만 묶어 제시한다. 권장 초안은 Float64/2D3V 유지, CPU 직렬 구현 먼저, CLI 파일 실행 먼저, UI 실시간 연결은 마지막이다. 장기 작업 사양과 의존 순서가 있는 작은 티켓으로 정리한다.

산출물:

- `docs/rust-headless/analysis.md`: 증거가 있는 의존성 표·호출 흐름·불확실성.
- `docs/rust-headless/spec.md`: 목표·범위·비목표·타입/실행 경계·수치 계약·완료 정의.
- `docs/rust-headless/validation-plan.md`: 기존 검사 대응표, fixture 계획, 오차 기준과 실행 비용.
- `.scratch/rust-headless/issues/`: 단계별 티켓, 선행 조건, 검증 명령, 완료 기준.

완료 조건: 이전 대상의 모든 진입점·지속 상태·외부 의존성에 목적지가 있고, 미조사 항목은 명시되어야 한다. 전체 시스템 분리 여부를 판단할 범위표가 있어야 하며, 2단계가 필드 의미나 단위를 추측할 필요가 없어야 한다. 코드로 확인한 사실과 설계 제안을 구분해 한국어로 보고하고 이 단계에서 멈춰라.
