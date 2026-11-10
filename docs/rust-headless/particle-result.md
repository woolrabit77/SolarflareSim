# 04 단일 입자 적분 이전 결과

2026-11-10 기준으로 Boris 갱신, 적응 substep, 행성·위성 충돌, 측정·경계 사건과 퇴역을 순수 Rust로 옮겼다. 기준은 03·05 완료 commit dea8ad71과 공식 Windows x86_64 표준 정밀도 Godot 4.7.2다. [기준 자료와 지문](../../rust/fixtures/manifest-stage4.json) · [완료 감사](evidence/stage4-audit.md)

## 실행 경계

ParticleIntegrator::new는 설정·OFF/ON 선택·Projector를 받는다. 복원한 실제 영역은 with_domain으로 전달한다. OFF에서는 기존 Particle 초기화와 동일하게 유효 압력 override를 제거한다. FieldContext·계수·설정은 생성 후 읽기 전용이다.

advance(&Particle, time_s, dt)는 입력을 복제해 진행하고 AdvanceReport를 반환한다. 기존 데이터 계약의 StepOutcome과 함께 사건 순서, 퇴역 원인, 선택한 h와 중점 평가 횟수를 제공한다. 잘못된 시각·dt·입자 데이터는 구조화된 오류다. dt=0은 기존 동작대로 위치와 상태를 진행시키지 않으며 최종 영역 판정은 유지한다.

AdvanceReport의 사건과 수치는 해당 호출의 임시 결과다. StepOutcome::Failed에서는 부분 측정값을 확정하면 안 된다. 오류 결과에 입자 변경본을 반환하지 않으며 입력은 유지된다. 전역 누적과 OFF/ON 쌍의 commit·rollback은 다음 06번 티켓이 담당한다.

## 보존한 계산과 사건

| 기능 | 구현과 검증한 계약 |
|---|---|
| Boris | 반 전기 가속 → 자기 회전 → 반 전기 가속. p/v/initial_v는 f64 xyz, 중점·최종 위치만 z=0 |
| 적응 h | 남은 dt·gyro·행성/인공 원천 거리·경계 길이와 속도로 제한. 중점에서 최대 12번 평가하며 기존 1.001 허용 인자를 유지 |
| 중점 재시도 | 마지막 평가 후 h가 다시 줄어드는 경우에도 원본과 같은 중점·E/B를 사용. 관찰된 자료에서는 최대 2회 평가 |
| 충돌 | 행성 선분-원 교차와 움직이는 위성의 상대 선분 교차. 빠른 횡단·접선·표면 정지·내부 시작·영역 밖 위성 흡수를 포함 |
| 충돌 우선순위 | 가장 이른 분율 선택. 정확한 동률은 행성. 유효 설정의 실제 앞선 두 표면과 별도의 동률 분율 단위 검사 |
| 처리 순서 | probe → 최초 노출 → 최초 경계·진단 → 최초 내부 껍질 → 측정 → 충돌. 이 순서를 시각순으로 다시 정렬하지 않음 |
| 계측 | probe 정방향 재통과를 반복 계수. 측정은 최초 교차이며 Both에서 이온, Electrons에서 전자를 계수 |
| 경계·껍질 | 32회 이분법, 낮쪽 노출 제한, 최초 교차 플래그, 자기 위도·낮/밤·법선장/속도 비율·null 진단 의미 |
| 퇴역·오류 | 영역 이탈과 substep 초과 retire를 구별. 같은 초과가 error 정책이면 실패. underflow·0.1c 초과와 비유한 속도 오류 문자열을 보존 |
| 수명 | residence_limit_s = 3×영역 길이/유입 속도. retirement_before_advance가 시작 시각의 ≥ 경계를 판정. 실제 Godot step의 직전·동일·직후와 대조 |

충돌한 마지막 이동에서는 위치를 충돌 분율로 자르면서 그 substep의 새 속도를 사용한다. 기존 elapsed는 완료된 앞선 substep만 더한다. 이 정의를 보존하고, 새 사건의 time_s는 해당 분율의 시각을 별도로 기록한다.

DomainExit는 충돌 없이 영역을 벗어났을 때만 기록한다. 위성 흡수 지점이 영역 밖인 경우에도 종료 원인은 흡수다. 사건의 substep은 0부터 시작하는 이동 인덱스다. 예산 초과 진단은 실행을 시작하지 못한 다음 인덱스에 붙는다. dt=0에서 이미 밖인 경우에는 인덱스 0을 쓴다.

내부 껍질·경계 교차와 같은 필드 질의는 confined.rs, 선분/위성 교차와 첫 충돌 선택은 particle.rs에 있다. Boris 식은 em.rs의 공개 함수다. 퇴역 원인은 DomainExit/SubstepBudget/ResidenceTime이며, 충돌과 실패는 별도의 outcome이다. 후보가 위성 경계 안에 있는지도 기존 판정으로 질의할 수 있다.

## 고정 자료와 비교 결과

godot-particle-v5.json에 40개 경로, 120번 호출, 23,935개의 선택된 substep, 37개 사건과 수명 경계 검사 3개를 고정했다. 자유 비행·vz, 양/음 전하·이온/전자, 4가지 원천 형상, 고정/GEO 위성, gate/planet_disk/planet_exposure, Local/Solar 정상·폭풍 전선, 흡수·접선·중복 교차·오류 뒤 임시 사건을 포함한다.

기준 producer는 원래 GDScript의 advance_particle 본문을 그대로 읽어 관찰 호출만 추가한 사본을 사용한다. 모든 입력에서 원본 함수와 사본의 출력이 완전히 같은지 확인한다. 원래 입력이 바뀌지 않았는지도 검사한다. 추가된 DomainExit·예산 진단은 기존 종료 상태를 근거로 한 관찰 정보다.

Rust 검사는 매 호출의 독립 재생과, Rust의 직전 결과를 다음 호출로 이어가는 누적 경로를 모두 비교한다. 명시된 속도 반전 제어만 누적 경로에 동일하게 적용한다. 사건 종류·순서·substep 인덱스·중점 평가 횟수는 정확히 같고, 위치·속도·시각·분율·h·계측값은 단위별 기준으로 비교한다.

| 항목 | 실제 결과와 허용식 |
|---|---|
| 위치 | 최대 절대 차이 약 1.38×10⁻²⁵ m. 성분별 10⁻⁵ m + 10⁻¹¹×abs(ref) 이하 |
| 속도 | 최대 절대 차이 약 1.94×10⁻¹⁹ m/s. 성분별 10⁻⁶ m/s + 10⁻¹¹×abs(ref) 이하 |
| 가중 수·탐침 수 | max(10⁻¹⁵, abs(ref)×10⁻¹²) 이하 |
| 단일 사건 에너지 | 상대 10⁻¹⁰ 이하, 기준 0이면 정확한 0 |
| 탐침 운동량 | 상대 10⁻¹² 이하, 기준 0이면 정확한 0. 1.67×10⁻⁵¹ kg·m/s 사례도 비교 |
| 나머지 진단 | 각도·경계 진단 10⁻⁹ 절대 + 10⁻¹¹ 상대, 시각/분율 10⁻¹² 절대 + 10⁻¹¹ 상대, h는 10⁻¹⁶ 절대 + 10⁻¹¹ 상대 |
| 지속 필드 | ID·종·플래그·옵션 유무 정확 일치. 질량·전하·가중치·출생 시각·initial_v·source_y는 비트 일치 |

추가 해석 검사는 E=B=0 자유 비행, E=0 자기장에서 에너지 보존과 step 절반에 따른 위상 수렴이다. z=0과 살아 있는 vz를 함께 확인했다. 현재 수치 비교의 직접 실행 범위는 Windows GNU Rust와 위 Godot 빌드의 Debug/Release다.

## 재생

저장소 루트에서 tools/Test-RustData.ps1 -CoreTest particle_oracle를 실행한다. Cargo를 직접 쓸 때는 rust 폴더에서 cargo test --locked -p sim-core --test particle_oracle -- --nocapture를 실행한다. 전체 회귀는 tools/Test-RustData.ps1, Release는 -Release다.

Godot 기준을 재생할 때는 먼저 Python으로 .scratch/rust-headless/make_particle_trace.py를 실행한 뒤 --headless --path . --script res://tools/rust_particle_oracle.gd를 전달한다. .scratch/rust-headless/verify_particle.py는 원본과 이전 fixture 지문, 실제 원본/관찰사본 재생, v5 바이트 보존을 함께 확인한다. 기존 v5와 다르면 producer가 실패하며 덮어쓰지 않는다.

초기 조사에서 fixture가 설정 Dictionary를 공유해 뒤의 species 설정이 앞 경로의 메타데이터를 바꾸는 오류를 발견했다. 설정을 깊게 복제했고 해당 v1 자료를 제외했다. 추가 사례·진단 규칙을 고정한 v5가 최종 자료이며 중간 자료는 scratch에만 남겼다.

정적 리뷰에서 충돌과 영역 이탈의 중복 진단, 마지막 이동 인덱스, 퇴역 enum 검증, 누적 경로와 미시적 운동량 허용치를 보완했다. [Debug 로그](evidence/stage4-rust-tests.log) · [Release 로그](evidence/stage4-rust-release-tests.log) · [수치·사건 비교 로그](evidence/stage4-particle-comparison.log)
