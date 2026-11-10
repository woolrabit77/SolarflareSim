# 11. Godot 시각화 연결·수명주기 검증

상태 `ready-for-agent` · 선행 티켓 10 · 검증 V05·V12

프레임 크기·빈도·지연을 측정해 실시간 전달 방식을 고른다. run/generation/step/epoch가 붙은 스냅샷·장 일괄 질의·완료/오류 메시지 경계를 구현한다.

**완료 조건**  
느린 프레임에서 완료/오류가 보존되고, reset 뒤 과거 결과가 게시되지 않는다. 같은 step의 CLI/UI 결과와 epoch가 일치하며 창 닫기·취소 후 worker가 종료한다.

**검증 명령**  
`& $enginePath --headless --path . --script res://tests/worker_lifecycle_tests.gd`  
기존 검사에 새 연결 경로·CLI 비교 사례를 추가하고 실제 UI에서도 한 번 확인한다. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
