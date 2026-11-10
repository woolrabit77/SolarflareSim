# 3단계 프롬프트 — Headless Rust 라이브러리와 CLI 검증

아래 본문을 작업 지시로 사용한다.

---

1·2단계 산출물과 `docs/rust-headless/README.md`를 읽고, 확정된 범위의 연산을 순수 Rust CPU 라이브러리로 구현하라. 라이브러리를 호출하는 CLI와 Godot 없는 테스트를 함께 구축하라. 실제 구현 전에 현재 작업 상태와 티켓 선행 조건을 확인한다.

1. workspace를 `sim-core`, `sim-io`, `sim-cli`로 구성한다. Godot 어댑터는 별도 crate로 나중에 추가한다. Rust toolchain·edition·최소 버전·의존성 버전과 lockfile을 기록한다. virtual workspace의 resolver를 명시하고, 기본 빌드 대상은 코어/입출력/CLI로 둔다. 필요 없는 엔진·GPU·네이티브 빌드 의존성을 추가하지 않는다.
2. 계산 API를 먼저 작게 확정한다. 아래는 시그니처 설계 예시이며 완성된 컴파일 코드는 아니다. 타입은 2단계 계약에 맞춘다.

   ```text
   Simulation::new(config: SimulationConfig, input: InitialState)
       -> Result<Simulation, SimulationError>
   Simulation::step(&mut self) -> Result<StepOutcome, SimulationError>
   Simulation::advance_steps(&mut self, count: u32)
       -> Result<AdvanceOutcome, SimulationError>
   Simulation::display_snapshot(&self, request: SnapshotRequest) -> DisplaySnapshot
   Simulation::checkpoint(&self) -> SimulationCheckpoint
   Simulation::restore(checkpoint: SimulationCheckpoint)
       -> Result<Simulation, SimulationError>
   ```

   dt는 검증된 설정에서 가져온다. step 실패 시 상태, batch의 부분 성공, `completed_steps`, 취소 적용 경계를 정의한다. 기존 OFF/ON 복원 계약을 유지하고 성공하지 않은 물리 시간을 진행하지 않는다. API는 벽시계나 프레임 delta를 물리 시간으로 쓰지 않는다.
3. 변경 전에 1단계 계획에 따라 작은 기준 fixture를 생성한다. 기존 Godot/C 경로로 생성하는 도구는 비교용으로 한정하고 Rust 테스트 실행 시에는 Godot을 기동하지 않는다. 초기 조건·step별 주입열·중간 상태·최종 값에 출처, 실제 backend, 입력/코드 해시를 붙인다.
4. 다음 순서로 작은 티켓을 완료한다. 각 단위에서 의미 있는 실패 테스트 → 구현 → 차이 검사 → 리뷰를 수행한다.

   - 수학: `em.gd`의 Float64 벡터, 자기장 식, Boris 속도 갱신.
   - 장 모델: `fields.gd`, `solar_source.gd`, `confined_field.gd`와 의존하는 표·계산.
   - 한 입자 step: substep 제한, 경계 교차, 흡수, 계산 영역 이탈, 오류.
   - 입자군: 초기화·주입, RNG, 제거 순서, 계측, 압력 probe, 위도 집계.
   - OFF/ON 쌍: 측정 창, 실패 복원, 연속 실행 상태.
   - 실험: `cell_job.gd`, `experiment.gd` 등의 dt 재시도, 신뢰 판정, 집계, CI, 최소 모멘트.

   의존하는 `shadow_pressure.gd`, `trapped_validation.gd` 등의 확정 범위를 빠뜨리지 않는다. 미이전 모드는 명시적인 미지원 오류를 반환하고 다른 계산으로 조용히 대체하지 않는다.
5. 처음에는 고정 입력 fixture로 계산기를 비교하고 이후 RNG 호환성을 검증한다. RNG 알고리즘 이름뿐 아니라 초기화, 정수→float 변환, 정규분포, 내부 캐시, 기각 시 소비, OFF/ON의 대응을 확인한다. 독립 생성의 재현성을 달성하지 못하면 최종 완료로 처리하지 않는다. 새 RNG 채택은 별도 사양 변경으로 다룬다.
6. CLI를 만든다. 다음은 목표 인터페이스이며 현재 존재하는 명령이 아니다.

   ```text
   sim-cli validate --config case.json
   sim-cli run --config case.json --steps 1000 --output result.json
   sim-cli compare --actual result.json --expected fixture.json --tolerances tolerances.json
   sim-cli checkpoint --config case.json --steps 400 --output state.checkpoint
   sim-cli resume --checkpoint state.checkpoint --steps 600 --output resumed.json
   ```

   `--steps`는 추가 step 수로 정의한다. 성공/설정 오류/계산 실패/불일치/취소의 종료 코드를 문서화한다. JSON 결과와 사람용 로그를 분리하고 입력 오류는 계산 전에 거부한다. 결과에는 schema, 물리 모델·단위·설정/입력/코드 지문, seed/RNG, 실제 backend, 완료 step 수, 물리 시간, 신뢰 상태를 저장한다.
7. 비교기는 메타데이터와 값을 함께 검사한다. 설정·초기 조건·입력 자료가 다른 결과를 비교 성공으로 판정하지 않는다. 이전 전후의 코드 지문·backend처럼 의도적으로 달라지는 출처 필드는 비교 manifest에 두 값을 명시한다. 물리량별 atol/rtol, 정확히 같아야 하는 항목, 상태가 있는 결측값, NaN/Inf, 순서 규칙은 1단계 계획에서 가져온다. 불일치 위치와 최대 오차를 출력하고 실패 후 예상값이나 허용 오차를 임의로 바꾸지 않는다.
8. 검증을 다음 층으로 나눈다.

   - 수학·물리: 장이 없을 때의 운동, 일정한 E/B, 양·음 전하, dt 수렴, 2D 위치와 3성분 속도.
   - 차이 검사: 초기화, 한 step, 여러 step, 경계 사건, 흡수, 압력 probe, 퇴역, 수치 오류.
   - 상태: OFF/ON 한쪽 실패 시 복원, RNG/ID/측정 창 복원, 1000 step과 400+저장/복원+600 step의 일치.
   - 실험: 같은 seed 묶음의 쌍 집계, 가중치, CI, 표본 부족/신뢰 부족, 최소 모멘트 산정 제외 조건.
   - CLI: 잘못된 설정, 손상되거나 지원하지 않는 checkpoint, 비교 실패, 출력 쓰기 실패, 종료 코드.
   - 실행 독립성: Godot과 기존 DLL이 없는 환경에서 core/CLI build/test/run.

9. Rust checkpoint는 완전한 상태 저장을 검증한다. 기존 완료 칸 checkpoint는 사양·코드·입력 지문 정합성을 유지하고, Rust로 옮겼다는 이유로 예전 결과를 같은 실행의 중간 결과에 섞지 않는다. 명시적 이전 시 이전 출처와 새 실행 출처를 구분한다.
10. 우선 직렬 구현으로 통과시킨다. 병렬화는 별도 티켓에서 실행 순서, RNG 스트림, 합산 순서, worker 수 1/2/4의 결과를 검증한다. CPU와 기존 C/CUDA 성능은 동일 조건의 release 실행으로 따로 측정하고 속도 목표 달성은 측정한 범위에서만 보고한다.

구현 후 기본 확인 명령 예시다. `rust/`에서 실행하며 생성한 구성에 맞춰 확정한다.

```text
cargo fmt --all -- --check
cargo clippy -p sim-core -p sim-io -p sim-cli --all-targets -- -D warnings
cargo test -p sim-core -p sim-io -p sim-cli --locked
cargo build -p sim-cli --release --locked
cargo tree -p sim-core
cargo tree -p sim-cli
```

의존성 그래프뿐 아니라 build.rs, 외부 프로세스 호출, 동적 라이브러리 로드도 조사한다. 추가 crate를 받을 수 있는지와 Godot이 필요 없는지는 별개로 기록한다.

산출물은 Rust 구현, fixtures, `docs/rust-headless/cli.md`, `validation-results.md`, 필요한 성능 표다. 완료 조건은 외부 Rust 사용자가 라이브러리를 호출할 수 있고, Godot 없는 CLI 실행과 확정 범위의 모든 수용 검증이 통과하는 것이다. 작은 Boris 데모만으로 실험계 전체의 이전을 완료했다고 하지 않는다. 기존 물리 검증의 실패·미검증은 계속 명시한다. 마지막으로 code-review를 수행하고 이 단계에서 멈춘다.
