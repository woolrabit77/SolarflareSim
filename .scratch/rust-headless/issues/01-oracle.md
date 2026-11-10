# 01. 기존 기준 입력·출력 고정

상태 `complete` · 선행 티켓 없음 · 검증 V01–V05

완료 증거는 [2단계 검증 기록](../../../docs/rust-headless/evidence/stage2-validation.md)과 rust/fixtures/manifest.json이다. 고정 자료 재생과 실제 저장 형식 이전 검사가 통과했다.

동일 초기 입자에서 위치·속도·사건을 읽는 시점과 난수 소비 시점을 고정한다. Godot 빌드, 원본 SHA-256, 실제 backend, 단위, 수집 명령을 표본과 함께 기록한다.

**완료 조건**  
Local/Solar, 두 종, 기각 후보, 충돌 및 오류를 각각 포함한다. 같은 입력을 두 번 재생하면 이산 사건과 난수 상태가 일치하고 고정 입자 fixture는 난수 생성 없이 재생된다.

**검증 명령**  
`& $enginePath --headless --path . --script res://tests/shield_multistep_tests.gd`  
기존 기준 실행. 신규 추출기의 경로와 입력별 재생 명령을 manifest에 추가한다. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
