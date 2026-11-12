# Rust 코어 성능 개선 계획

작성: 2026-11-12, 기준 커밋 aef2a237 (`Hoyeon's-branch`). 이 문서는 계획이며 아래 예상 효과는 **측정값이 아니다**. 코드를 읽고 찾은 비용 지점을 근거로 순서를 정했고, 실제 수치는 P0에서 처음 잰다.

## 목표와 제약

- **목표:** 차폐 실험 한 칸(`cell::run_cell`)과 전체 실험(`ExperimentRun`)의 벽시계 시간을 줄인다. 비교 기준은 현재 Rust 코어 자체와 기존 Native CPU 배치 경로다. CUDA 경로를 단일 스레드 Rust가 이길 것으로 기대하지 않는다.
- **제약:** 결과는 바뀌지 않아야 한다. 기존 71개 테스트(Godot 고정 자료 대조, 저장·재개 비트 일치)가 그대로 통과해야 한다. 그래서 fast-math, FMA 융합, 합산 순서 변경은 쓰지 않는다.
- **범위 밖:** 물리 모델 변경, 표본 수 축소, 근사 도입. 이런 변경은 `SHIELD_PERFORMANCE_GATES_PLAN`의 F1~F6 판정이 따로 필요하다.

## 지금 코드에서 확인한 비용 지점

| 위치 | 내용 |
|---|---|
| `paired.rs` `advance_branch` | 매 step마다 `old.clone()`으로 branch 전체(입자, `entry_events`, `impact_points` 포함)를 복사한다. 측정 창이 길수록 복사량이 계속 커진다. |
| `paired.rs` `advance_branch` | 살아 있는 입자를 `candidates`로 한 번, 결과를 `next.particles`로 또 한 번 옮긴다. |
| `particle.rs` `advance` | 입자 하나를 한 step 전진할 때마다 `Vec` 3개(`events`, `substeps`, `midpoint_attempts`)를 만들고, `Particle`을 2번 복제하고, `input.validate()`를 다시 돈다. 추적용 `Vec`은 오라클 테스트만 읽는다. |
| `particle.rs` substep 루프 | 중간점 재시도(최대 12회)마다 `wind()`와 `magnetic()`을 따로 부르는데, `magnetic(Combined)`이 안에서 `wind_vacuum`을 다시 계산한다. 같은 점의 태양풍을 두 번 구한다. |
| `fields.rs` | `planet_field`의 쌍극자 모멘트, `satellite_position`의 궤도 각속도(`powf(3.0).sqrt()`)처럼 실행 내내 일정한 값을 호출할 때마다 다시 계산한다. |
| `state.rs` `Particle` | 필드 약 20개, `Option` 6개인 구조체 배열이다. 적분에 필요한 값(위치, 속도, q/m)과 통계용 값이 섞여 있다. |
| 전체 | 스레드를 전혀 쓰지 않는다. OFF/ON 두 branch, branch 안의 입자, 실험의 칸이 모두 순차 실행이다. |
| `Cargo.toml` | release 프로필 설정이 없다(LTO, codegen-units 기본값). |

## 단계

각 단계는 독립 커밋이고, 끝날 때 "71개 테스트 통과 + 벤치 수치"만 기록한다. 단계별 감사 문서와 Debug/Release 중복 로그는 만들지 않는다. 효과가 5% 미만이면 되돌린다.

### P0 · 측정 기반 (먼저, 반나절)

- `sim-core/examples/bench_cell.rs`: 고정 설정 3개(vacuum 쌍극자, confined + projector, 강한 장으로 substep이 많은 경우)를 실행하고 step/s, substep/s, 칸당 시간을 출력한다. 외부 crate 없이 `std::time::Instant`만 쓴다(오프라인 빌드 유지).
- 같은 실행의 최종 체크포인트 SHA-256을 함께 출력한다. 이후 단계는 이 해시가 같아야 통과다.
- `[profile.release]`에 `lto = "fat"`, `codegen-units = 1`을 넣고 전후를 잰다.
- 같은 설정의 Native CPU 배치 시간을 한 번 재서 비교 기준으로 적는다.

### P1 · 복사와 할당 제거 (결과 불변, 가장 확실)

1. `advance`의 추적 기록을 선택 사항으로 바꾼다. 오라클 테스트만 추적 버퍼를 넘기고, 실행 경로는 기록하지 않는다.
2. `advance`가 `&mut Particle`을 직접 갱신하게 하고 복제 2회를 없앤다. `validate()`는 입자가 들어오는 경계(주입, 체크포인트 복원)에서만 부른다.
3. `advance_branch`의 전체 복사를 이중 버퍼로 바꾼다. 입자는 재사용하는 작업 버퍼에 쓰고 성공하면 교체하며, 측정값은 step 증분만 따로 모았다가 성공 시 더한다. 실패 시 되돌리는 동작(OFF 성공/ON 실패 복원)은 유지한다.

### P2 · 장 평가 중복 제거 (결과 불변)

1. 한 점의 E와 B를 한 번에 돌려주는 `FieldContext::sample(p, t, shield)`를 만들어 `wind_vacuum`을 한 번만 계산한다.
2. 실행 중 일정한 값(행성 쌍극자 모멘트, 궤도 각속도, 종별 q/m)을 `FieldContext`/`ParticleIntegrator` 생성 시 계산해 둔다.
3. 같은 시각의 `satellite_position`은 substep당 한 번만 구해 넘긴다.

주의: `powf(2.0)`을 `x * x`로 바꾸는 식의 수식 변경은 마지막 비트가 달라질 수 있다. P0의 해시와 Godot 고정 자료가 그대로일 때만 채택한다.

### P3 · 병렬화 (결과 불변, 효과가 가장 클 것으로 예상)

순서는 구현이 쉽고 안전한 것부터다. 모두 `std::thread::scope`로 하고 새 의존성은 넣지 않는다.

1. **칸 단위:** 실험의 칸은 서로 독립이다. `ExperimentRun`에 worker 수를 받아 여러 칸을 동시에 돌리고, 결과는 칸 index 순서로 기록한다. 체크포인트 형식과 재개 규칙은 그대로 둔다.
2. **OFF/ON branch:** 한 step의 두 branch를 2개 스레드로 나눈다.
3. **입자 단위:** `advance`는 입자별로 독립이므로 구간을 나눠 병렬로 전진시키고, `accumulate`는 원래 순서대로 한 스레드에서 한다. 합산 순서가 같아 결과가 같다.

칸 단위 병렬과 입자 단위 병렬을 동시에 켜면 스레드가 과하게 늘어나므로, 실험 실행은 칸 단위, 단일 칸 실행(화면 연동)은 입자 단위를 기본으로 한다.

### P4 · 자료 배치 (P1~P3 측정 후 판단)

- `Particle`을 적분용(위치, 속도, q/m, 가중치)과 기록용(id, 생성 시각, entry 표식)으로 나눈다.
- 그래도 substep 루프가 병목이면 적분용 값을 배열별로 저장(SoA)해 컴파일러 벡터화를 노린다. 직렬화 형식(`wire`)은 바꾸지 않고 경계에서 변환한다.

### P5 · 실제 사용 경로 연결

성능 개선은 Rust가 실제로 실행될 때만 의미가 있다. 기존 10단계(CLI)를 P0의 벤치 실행기를 확장하는 방식으로 얇게 만들고, 11단계(Godot 연결)는 실험 실행 경로부터 붙인다.

## 진행 순서 요약

P0 → P1 → P2 → P3(칸 → branch → 입자) → 측정 결과를 보고 P4 여부 결정 → P5. P3의 칸 단위 병렬은 P1·P2와 독립이라 먼저 해도 된다.
