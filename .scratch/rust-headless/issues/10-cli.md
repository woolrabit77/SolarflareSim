# 10. Godot 없는 CLI 인수 검사

상태 `ready-for-agent` · 선행 티켓 06, 09 · 검증 V09–V11

CPU 직렬 라이브러리를 쓰는 CLI에서 설정 검증, 시뮬레이션·실험, 저장 및 결과 비교를 연결한다. 독립 환경에서 의존성과 실제 로드를 검사한다.

**완료 조건**  
Godot·DLL·GPU 없는 환경에서 고정 입력과 seed 초기화 경로 모두 완주한다. 동일 입력의 CLI와 라이브러리 결과가 같고, 손상 입력은 비정상 종료 및 구체적 오류를 낸다.

**검증 명령**  
`cargo test --locked -p sim-cli --test standalone`  
신규 통합 검사. release 바이너리로 검증 계획 V11도 실행한다. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
