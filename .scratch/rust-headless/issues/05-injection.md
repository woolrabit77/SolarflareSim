# 05. 초기화·주입 난수열 복원

상태 `complete` · 선행 티켓 02 · 검증 V03

실제 Godot step의 후보·주입열, 8쌍의 난수·극단 상태, 12설정의 64구간·중간 복원이 비트 일치했다. injection_oracle 검사 7개가 통과했다. [구현과 검증](../../../docs/rust-headless/field-source-result.md)

확인된 Godot 빌드와 호출 순서에 맞춰 RNG 상태, 정규분포, 초기화 및 후속 주입을 구현한다. 후보 시도와 채택, ID, 종, 소수 잔량을 각각 기록한다.

**완료 조건**  
8쌍의 기초 표본에서 출력 비트·다음 상태가 일치한다. 초기 상태 및 1·64 step 생성 fixture에서 기각을 포함해 ID·상태·주입열이 일치하고 중간 복원 뒤 동일하게 이어진다.

**검증 명령**  
`cargo test --locked -p sim-core --test injection_oracle`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
