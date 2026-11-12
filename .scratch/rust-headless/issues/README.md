# Rust 분리 작업 목록

1단계 분석에서 도출한 11개 로컬 티켓이다. **01~08은 완료**했으며 다음 작업은 09 실험 계획·완료 칸 재사용이다. 상태 `ready-for-agent`는 작업 내용이 정의되었다는 뜻이며, 실행은 표의 선행 티켓이 완료된 뒤에 시작한다. [2단계 결과](../../../docs/rust-headless/data-contract.md) · [03·05 결과](../../../docs/rust-headless/field-source-result.md) · [04 결과](../../../docs/rust-headless/particle-result.md) · [06 결과](../../../docs/rust-headless/paired-result.md) · [07 결과](../../../docs/rust-headless/cell-result.md) · [08 결과](../../../docs/rust-headless/summary-result.md)

| 번호 | 작업 | 선행 | 인수 검사 |
|---|---|---|---|
| 01 | [기존 기준 입력·출력 고정](01-oracle.md) | 없음 | V01–V05 |
| 02 | [설정·입자·저장 타입 왕복](02-types.md) | 01 | V01·V03·V09 |
| 03 | [장 평가와 이론값 이식](03-fields.md) | 02 | V01·V02·V10 |
| 04 | [단일 입자의 적분·사건 이식](04-particle.md) | 03 | V02·V04·V06 |
| 05 | [초기화·주입 난수열 복원](05-injection.md) | 02 | V03 |
| 06 | [OFF/ON 원자적 갱신·재시작](06-paired.md) | 04, 05 | V02·V04·V05·V09 |
| 07 | [차폐 실험 한 칸 실행](07-cell.md) | 06 | V06·V07 |
| 08 | [OMNI 조건·집계·최소 모멘트](08-aggregate.md) | 03 | V08·V10 |
| 09 | [실험 계획·완료 칸 재사용](09-resume.md) | 07, 08 | V07–V10 |
| 10 | [Godot 없는 CLI 인수 검사](10-cli.md) | 06, 09 | V09–V11 |
| 11 | [Godot 시각화 연결·수명주기 검증](11-view.md) | 10 | V05·V12 |

02는 [데이터 구조 분리 프롬프트](../../../docs/rust-headless/02-data-model.md), 03~10은 [라이브러리·CLI 프롬프트](../../../docs/rust-headless/03-core-and-cli.md), 11은 [시각화 연결 프롬프트](../../../docs/rust-headless/04-visualization-interface.md)와 함께 사용한다. 각 티켓의 Rust 명령은 후속 구현에서 만들어야 할 테스트 이름을 지정한다. 1단계에서 실행한 기존 검사는 [실행 기록](../../../docs/rust-headless/evidence/runtime-checks.json)에 있다.
