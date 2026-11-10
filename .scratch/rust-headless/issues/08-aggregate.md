# 08. OMNI 조건·집계·최소 모멘트

상태 `ready-for-agent` · 선행 티켓 03 · 검증 V08·V10

오라클 칸 결과로 그룹 키, 누락/미리보기, CI와 최소 모멘트를 구현하고 UTC에 따른 OMNI 입력 선택과 단위를 검증한다.

**완료 조건**  
단일·복수 seed 및 ON=0 기준에서 유효 행 수, raw CI, 최소 시험점과 로그 보간치가 일치한다. UTC·반경이 다른 행은 올바르게 분리된다.

**검증 명령**  
`cargo test --locked -p sim-core --test experiment_summary`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
