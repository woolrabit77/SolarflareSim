# 06. OFF/ON 원자적 갱신·재시작

상태 `ready-for-agent` · 선행 티켓 04, 05 · 검증 V02·V04·V05·V09

양 branch의 step·빈 공간 전파·측정 시작·위성 설정 변경·snapshot/restore를 제공한다. 관측 시점과 계산 확정 시점을 구분한다.

**완료 조건**  
ON 실패를 주입했을 때 OFF의 입자·누적값·난수·출처와 step이 원상 복원된다. 연속 1000 step과 400+복원+600의 확정 상태가 일치한다.

**검증 명령**  
`cargo test --locked -p sim-core --test paired_restart`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
