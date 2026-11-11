# 07. 차폐 실험 한 칸 실행

상태 `complete` · 선행 티켓 06 · 검증 V06·V07

Godot 실제 칸12·재시도7·그림자6·재추적12묶음/1199후보·판정8 및 별도 유입 집계를 대조했다. 새 통합11개를 포함한 Debug/Release 각각52개 통과. [결과](../../../docs/rust-headless/cell-result.md) · [완료 감사](../../../docs/rust-headless/evidence/stage7-audit.md)

한 seed의 준비·측정 창, dt 재시도, 지표/노출 계수와 반사·포획 추적의 판정을 옮긴다. 제한 시간은 호스트에서 주입해 같은 중단을 재생한다.

**완료 조건**  
0분모·5% 경계·두 번 재시도, 99/100 표본, 미해결 추적을 개별 검사한다. 그림자 수렴과 미수렴을 구분하고 실패한 부분 행은 통계에서 제외한다.

**검증 명령**  
`cargo test --locked -p sim-core --test shield_cell`  
신규 통합 검사. Godot 명령의 `$enginePath` 설정은 검증 계획을 따른다.

[분리 사양](../../../docs/rust-headless/spec.md) · [검증 계획](../../../docs/rust-headless/validation-plan.md) · [필드표](../../../docs/rust-headless/field-map.md)
