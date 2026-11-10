# 03. 장 평가와 이론값 이식

상태 `complete` · 선행 티켓 02 · 검증 V01·V02·V10

장·도형·이론 API와 표 로딩 경계를 구현했다. 고정 Godot 조회 1,620개와 field_oracle 검사 7개가 통과했다. [구현과 검증](../../../docs/rust-headless/field-source-result.md)

장·상류 상태·계수표를 명시적 입력으로 만들어 EM, Solar, Confined, 곡선 근사를 직렬 Rust에서 평가한다. CLI가 입력 자료를 읽어 전달한다.

**완료 조건**  
0인 장, 일정한 장, 경계 안팎, 폭풍 전후와 위성 ON/OFF에서 SI 단위 E/B 및 도달 시간이 V01/V02 fixture 허용치 안에 든다. 잘못된 표를 초기화할 때 오류가 난다.

**검증 명령**  
`cargo test --locked -p sim-core --test field_oracle`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
