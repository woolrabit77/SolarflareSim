# 02. 설정·입자·저장 타입 왕복

상태 `complete` · 선행 티켓 01 · 검증 V01·V03·V09

완료 증거는 [데이터 계약](../../../docs/rust-headless/data-contract.md)과 [검증 기록](../../../docs/rust-headless/evidence/stage2-validation.md)이다. Rust 통합 검사 9개가 통과했다.

필드표에서 Config, 단위 있는 좌표, Particle, 누적량, 재시작 상태와 표시 DTO를 정의한다. 구형 설정 기본값과 유한하지 않은 값, signed RNG 상태를 버전 있는 외부 표현에 대응한다.

**완료 조건**  
기존 fixture에서 필드·순서·정밀도 왕복이 통과한다. 2⁵³를 넘는 ID와 음수 RNG 상태가 보존되고, 손상된 길이와 미지원 schema는 원인을 반환한다.

**검증 명령**  
`cargo test --locked -p sim-io --test legacy_roundtrip`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
