# 04. 단일 입자의 적분·사건 이식

상태 `ready-for-agent` · 선행 티켓 03 · 검증 V02·V04·V06

명시한 한 입자와 장에서 적응 substep, Boris 갱신, 최초 교차와 퇴역을 구현한다. 기존 궤적의 사건 순서와 성분별 위치·속도를 관찰한다.

**완료 조건**  
충돌 동률, probe 재통과, shell 최초 교차에서 사건 순서와 원인이 일치한다. z=0에서 vz를 보존하며 각 성분이 검증 계획의 허용치를 만족한다.

**검증 명령**  
`cargo test --locked -p sim-core --test particle_oracle`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
