# 07 차폐 실험 한 칸 실행 이식

06의 PairedRun 위에 한 seed의 워밍업·측정 창, dt 재시도, 계측 행, 포획 재추적과 그림자 압력 반복을 구현했다. 기존 Godot 소스와 기준 자료는 수정하지 않았다. 실패한 칸은 CellRunResult::Err이며 성공 행의 타입과 분리된다.

## 공개 경계와 보존한 동작

cell::run_cell(config, timing, projector, host)는 새 seed로 시작해 수치 재시도와 선택한 압력 반복까지 수행한다. cell::run_reliable_with와 cell_shadow::run_shadow_with는 기존 Godot Callable attempt와 같은 공개 정책 경계다. 내부 measure_once가 실제 입자 계산을 담당한다. 과학적 결과는 기존 CellMeasurements, 실패는 CellFailure다. 원본 행에 함께 있던 조건 라벨은 이미 알려진 SimulationConfig/CellMeta가 담당하며, 기준 자료 로더도 라벨과 입력의 일치를 확인한다.

워밍업 종료와 측정 종료의 1e-9 비교, 고정 dt의 마지막 step, Solar 빈 구간의 전파를 유지했다. 예를 들어 warm=10.25초, measure=80.25초, dt=0.5초이면 10.5초에 창을 초기화하고 90.5초에 끝낸다. 요청된 measure_s와 실제 누적 분모의 경과 시간을 혼동하지 않는다. 창 리셋은 06처럼 입자 measured/seen과 누적 퇴역을 보존한다.

각 branch의 가중 수·에너지·제곱합·표면 침적·18개 위도 bin·probe·노출 면적시간·stand-off·6지역 유입을 출력한다. 표면 면적은 두 자오선 반원을 1m 두께로 늘인 정의다. 내부 껍질 비율은 branch별 shell_weight/exposure_weight이며, shell 가중치 자체의 변화는 별도 값이다. 0 분모의 NaN과 퇴역/0통과의 INF를 정확한 wire codec으로 유지한다.

같은 seed와 창을 처음부터 dt, dt/2, dt/4로 최대 세 번 실행한다. 양쪽 통과 횟수의 합을 분모로 사용하고 퇴역 비율 <=0.05만 정상이다. 0/0은 0, 퇴역>0/0은 INF다. 오류는 추가 재시도 없이 실패하며, 완료한 시도의 작업량과 이력은 별도 진행 진단에 남긴다. 수치 신뢰가 정상이라는 표시는 충분한 통계 표본이나 물리 기준 통과를 뜻하지 않는다.

그림자 압력은 probe의 운동량비·수밀도비로 각각 동압·열압을 조절하고 자기압을 더한다. 최대 세 번, 두 번째부터 경계 반경의 상대 변화 <0.02일 때 수렴한다. 어느 반복에서든 수치 신뢰가 부족했다면 최종 결과도 부족으로 남는다. 미수렴은 성공 행 안의 별도 표지이며 08의 정량 집계가 제외할 수 있다. probe의 영역·중첩·경계 교차·근접 검사도 원본대로 수행한다.

## 재추적과 중단

cell::assess_trapped와 trace_candidates는 최소 100개, 모든 표본의 물리적 종료, 측정 도달률 <=0.01을 모두 만족해야 퇴역을 재분류한다. 재추적은 dt/8·최대 65536 substep이며, 실제 퇴역 위치·시각에서 시작한다. 측정면 도달, 위성/행성 흡수, 영역 이탈만 완료다. 시간 만료·수명 만료·수치 예산·적분 오류·취소는 미해결이다. 시작점이 위성 경계 밖인 경우도 완료가 아니다.

HostControl이 취소와 추적 시간 한도를 공급한다. begin_trace는 적분기를 준비한 뒤 표본 루프 앞에서 한 번 호출되어 매 재시도·압력 반복의 타이머를 새로 시작할 수 있다. 호스트는 기본 60초의 단조 시계를 여기서 시작하고 trace_timed_out에서 확인한다. 코어는 벽시계를 읽지 않는다. 검사는 0초 한도와 정확히 2회 진행 뒤 중단을 주입해 같은 경계를 재현한다. CLI 호스트의 실제 시계 연결은 10번 범위다.

TrappedAssessment.stop_reasons는 기존 unresolved 문자열의 원인을 더 자세히 제공한다. Godot에 없던 이 추가 진단은 기존 과학 필드와 분리해 검사한다. 미래 출생 표본·유효하지 않은 시각/창/표는 오류다. 유효한 dt라도 큰 물리 시각에서 f64 시계가 더 이상 증가하지 않으면 무한 반복 대신 오류/미해결을 반환한다.

CellMeasurements.execution과 CellFailure.progress의 CellProgress에는 확정한 macro step·전파 구간·최종 시각·입자 작업량·완료 시도 및 그림자 이력이 남는다. 재시도와 반복의 작업량은 합산하지만, final_time_s는 마지막 실행 시도의 확정 시각이다. 새 seed 재시도 때문에 이전 시도보다 작아질 수 있다. 기존 과학 JSON에는 이 메타데이터를 섞지 않는다. 호스트는 별도 제어 응답으로 직렬화할 수 있다.

## 고정 자료와 검증

godot-cell-v3.json은 원본 함수를 호출한 실제 칸 12개, 재시도 정책 7개, 그림자 정책 6개, 재추적 묶음 12개/후보 1199개, 판정 경계 8개다. 실제 워밍업·gate/disk/exposure·Both·Solar·폭풍 전선·3회 퇴역 재시도·입자 오류·압력 수렴 칸을 포함한다. 정책 입력은 고정 행을 쓰며 실제 입자 실행도 별도로 대조한다.

godot-cell-entry-v1.json은 3개 유입 집계와 2개 branch별 감소율을 고정한다. 24개 사건으로 ±45°·±60° 경계의 양옆과 정확한 경계, 낮·밤 6지역을 확인한다. 노출 5/껍질 2의 비율 0.4, 서로 다른 노출 1000/500과 껍질 300/240, 0 분모를 원본 entry_summary/entry_metrics와 비교한다.

모든 키·배열 길이·난수에 의해 결정된 결과·정수 횟수·문자열 판정·시도/추적/유입 사건 순서를 비교한다. NaN/INF의 위치와 의미는 유한값 허용치로 통과시키지 않는다. backend·벽시간/profile·추가 stop_reasons만 과학 대조에서 분리하며, 실제 backend는 Rust CPU Float64인지 검사한다.

허용치는 에너지 10^-10 상대, 운동량/압력 10^-12 상대(기준 0이면 정확한 0), 가중 수 max(10^-15, 10^-12 상대), 위치 10^-5m+10^-11 상대, 속도 10^-6m/s+10^-11 상대, 나머지 10^-12 절대+10^-11 상대다. 관찰된 차이는 면적시간 최대 4.7684×10^-7m²·s/약 1.1365×10^9(1m 두께), 입자 플럭스 2.9297×10^-3/약 5.3573×10^12, 에너지 플럭스 2.1684×10^-19W/m², 위도 3.9080×10^-14°였다. 모든 차이가 허용치 안이며 판정·횟수·배열 순서는 일치했다.

추가 통합 검사는 동일 호스트의 추적별 예산 재설정, 취소한 부분 칸 배제, 중간 재시도/그림자 실패의 확정 진행량 보존, 미래 출생 거부, 잘못된 창과 증가하지 않는 시계 오류를 포함한다.

07 통합 검사 11개를 포함해 전체 Debug·Release 각각 52개를 통과했다. 수정 후 최종 전체 실행은 각 한 번 성공했으며 추가 반복하지 않았다. 두 독립 리뷰의 지적은 수정 후 재검토를 받았다.

## 재생과 범위

저장소 루트에서 tools/Test-RustData.ps1 -CoreTest shield_cell을 실행한다. 전체 Debug는 tools/Test-RustData.ps1, Release는 -Release다. .scratch/rust-headless/verify_cell.py는 두 Godot producer를 재생하고 기존 165개 원본·이전 fixture·새 fixture 바이트 보존을 확인한다. 새 fixture가 다르면 producer는 덮어쓰지 않고 실패한다.

[고정 자료 지문](../../rust/fixtures/manifest-stage7.json) · [완료 감사](evidence/stage7-audit.md) · [수치 관찰](evidence/stage7-cell-comparison.log) · [Debug](evidence/stage7-rust-tests.log) · [Release](evidence/stage7-rust-release-tests.log) · [Godot 칸](evidence/stage7-godot-cell.log) · [Godot 유입](evidence/stage7-godot-entry.log)

07은 단일 seed/칸과 그 판정까지다. seed 집계·신뢰 구간·최소 모멘트와 완료 칸 재사용, 제품 CLI, 시각화 연결은 08~11에서 이어간다. 이식의 수치 동등성은 기존 모델의 물리 타당성이나 전체 기준 실험/F1~F6 통과를 뜻하지 않는다.
