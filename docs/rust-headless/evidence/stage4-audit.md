# 04번 완료 감사

| 요구 | 최종 증거 | 판정 |
|---|---|---|
| 정상 진입점 | ParticleIntegrator::new/with_domain와 advance, 기존 StepOutcome·새 AdvanceReport | 충족 |
| Boris·2D3V | em.rs 순서 보존, 자유 비행·자기장 에너지/위상 해석 검사, z=0/vz 동시 검사 | 충족 |
| 적응 substep | 23,935개 h와 재시도 횟수, 독립/누적 경로 모두 비교. 실제 중점 재평가 사례 포함 | 충족 |
| 충돌 | 행성·고정/이동 위성, 빠른 횡단·접선·정지·내부 시작, 두 표면 우선과 동률 분율 검사 | 충족 |
| 사건 순서 | Godot 관찰사본의 37개 사건, probe/노출/경계/껍질/측정/흡수·퇴역·오류의 정확한 종류·순서·인덱스 | 충족 |
| 재통과·최초 통과 | 같은 경로의 probe 정/역/재정방향, 측정/노출/껍질 플래그 유지, Both/Electrons 계수 | 충족 |
| 퇴역 | DomainExit/SubstepBudget/ResidenceTime을 enum으로 직접 대조, 충돌·오류에서는 None | 충족 |
| 실패 원자성 | underflow·속도·예산 오류, probe/측정 뒤 오류의 임시 사건, 입력 불변 및 오류에 변경 입자 없음 | 충족 |
| 고정 기준 | v5의 40경로·120호출, 원본과 관찰사본 출력 동일·입력 불변 검사, 도착 전선·OFF 흡수 포함 | 충족 |
| 누적 수치 | Rust 결과를 이어 재생. 최대 위치 약1.38×10⁻²⁵ m, 속도 약1.94×10⁻¹⁹ m/s | 충족 |
| 단위별 허용치 | 위치/속도 기존 기준, 가중 수1e−12, 단일 에너지1e−10·탐침 운동량1e−12 상대. 극소 비영 값 포함 | 충족 |
| 기존 계약 보존 | field7 + injection7 + legacy9 + particle6 = Debug/Release 각각29개 통과. 라이브러리·문서 검사도 통과 | 충족 |
| 엔진 독립과 출처 | 코어 production dependency 추가 없음. 원본165파일과 02·03 고정 fixture 지문 보존 | 충족 |
| 검토 | Standards/Spec 독립 정적 리뷰 지적을 반영하고 재검토에서 추가 핵심 결함 없음 | 충족 |

실제 실행 환경은 Godot 4.7.2 공식 Windows x86_64 표준 정밀도와 Windows GNU rustc 1.99.1이다. 물리 모델의 별도 개선, 전역 측정 누적, OFF/ON 확정 및 체크포인트 재시작은 후속 티켓의 범위다.

[실행·원전·파일 지문](../../../rust/fixtures/manifest-stage4.json) · [Godot 출력](stage4-godot-particle.log) · [Debug](stage4-rust-tests.log) · [Release](stage4-rust-release-tests.log) · [수치와 사건](stage4-particle-comparison.log) · [구현·재생 설명](../particle-result.md)
