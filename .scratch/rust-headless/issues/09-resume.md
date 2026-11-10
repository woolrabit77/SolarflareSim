# 09. 실험 계획·완료 칸 재사용

상태 `ready-for-agent` · 선행 티켓 07, 08 · 검증 V07–V10

계획된 cell_index와 입력·소스 지문에 맞춰 완료 칸 저장·재개·취소를 구현한다. 중간 입자 상태의 재시작과 별개 파일로 기록한다.

**완료 조건**  
두 칸 중 한 칸 뒤에 중단·재개한 결과와 연속 실행이 일치한다. 변조, 중복 index, 다른 fingerprint의 행은 거부한다. 출력 행과 CLI 오류에는 원인이 남는다.

**검증 명령**  
`cargo test --locked -p sim-io --test experiment_resume`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
