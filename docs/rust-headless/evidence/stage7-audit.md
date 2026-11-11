# 07 완료 감사

2026-11-11. 기준 ae36593a(06 완료) 이후의 단일 seed/칸 이식을 감사했다. 아래는 코드 경로와 실제 실행 증거를 요구사항별로 대응한 결과다.

| 요구사항 | 직접 증거 | 판정 |
|---|---|---|
| 워밍업·측정 창과 마지막 고정 dt | run_cell→measure_once→PairedRun. local_gate의 비정수 창, zero_window/zero_samples, disk/exposure/Both/Solar/storm과 Godot 전체 행 대조 | 완료 |
| 같은 seed의 dt 재시도 최대 2번 | 7개 정책 fixture와 actual_retirement_retry 실제 궤적. 0.5→0.25→0.125, 최종 행·총 작업량·전체 attempts 대조 | 완료 |
| 0 분모와 정확한 5% 경계 | 퇴역/통과 0/0, 1/0, 4/100, 5/100, 6/100. NaN/INF 의미 및 정상/부족 문자열 정확 비교 | 완료 |
| 지표·노출·위도·탐침 계측 | 12개 실제 칸 전체 수치/배열 비교. surface bin 18개, branch별 면적시간과 플럭스, entry_events 포함 | 완료 |
| 가중치 5/2와 6지역 | 독립 Godot entry producer의 3개 집계·2개 감소율. 24개 ±45/±60 경계 양옆/경계·day/night. 노출 1000/500과 shell 300/240, 0 분모 | 완료 |
| 99/100, 완료 여부와 1% | assess 8개와 trace 12묶음/1199후보. 99개 부족, 100개 완료, 측정 1/100 허용·2/100 거부, 불완료 우선 판정 | 완료 |
| 실제 재추적 종료·미해결 | 이동 후 측정, 행성·위성 흡수, 영역 이탈은 완료. 시간·수명·substep·적분 오류·잘못된 기원은 완료로 재분류하지 않음. Godot outcomes 배열 순서/시각 비교, Rust stop_reasons 별도 확인 | 완료 |
| 호스트 추적 예산 | begin_trace를 준비 후 한 번 호출. 같은 호스트에서 만료된 예산을 두 번 다시 시작해 각각 2개 완료 후 미해결. 0초/2회 경계 중단 주입. 코어에 벽시계 접근 없음 | 완료 |
| 압력 수렴·미수렴·신뢰 계승 | 6개 정책과 actual_shadow 실제 입자 칸. 최소 2회/최대 3회, 2% 미만, 유효 압력/탐침 geometry/설정 이력과 일치. 어느 반복의 신뢰 부족도 최종 유지 | 완료 |
| 실패 부분 행 배제와 진행 기록 | CellRunResult의 Err에는 측정 행이 없음. 취소 후 확정 4 step/2초, 앞선 재시도 이력/work, 그림자 이전 반복+현재 실패 prefix를 CellProgress로 보존 | 완료 |
| 입력 오류·종료 보장 | 미래 출생, 음수/비유한 창, invalid 표 검증. f64 시계가 늘지 않는 유효 dt 설정은 오류. trace는 같은 현상을 미해결 처리 | 완료 |
| Godot 기준과 허용치 | immutable v3/entry-v1 재생 종료 0, 재생 전후 바이트 동일. 코드에서 모든 키·배열·정수/판정/순서 확인 및 단위별 f64 허용치 적용. 추가 제어 메타데이터만 별도 | 완료 |
| 기존 구현·회귀 보존 | 원본 165개 SHA-256과 이전 fixture 해시 보존. Debug/Release 각각 52개 = 기존41+07의11. 실패0 | 완료 |

## Standards

독립 리뷰에서 추적별 타이머 초기화 신호, 취소·오류 진행량, 미래 출생 표본 거부를 지적했다. begin_trace, 별도 CellProgress, 시각 관계 검사 및 각각의 통합 검사를 추가했다. 수정 후 읽기 전용 재검토에서 추가 핵심 결함은 발견되지 않았다. 코드 냄새에 관한 추가 조치는 없었다.

## Spec

독립 사양 리뷰는 V06의 6지역·가중치 통제 검증이 부족하다고 지적했다. 원본 entry_summary/entry_metrics로 별도 고정 자료를 만들고 실제 칸과 같은 summarize_entry 경계에서 대조했다. 수정 후 추가 사양 누락이나 핵심 결함은 발견되지 않았다.

초기 지적은 Standards 3건·Spec 1건이며 모두 수정 후 재검토했다. 최종 미해결 지적은 두 축 모두 0건이다. 독립 리뷰는 정적 확인이며 실행 성공은 아래 로그로 별도 증명한다.

## 실행 증거와 제한

- [Godot 칸 재생](stage7-godot-cell.log), [유입 재생](stage7-godot-entry.log), [fixture·코드 지문](../../../rust/fixtures/manifest-stage7.json).
- [수치 관찰](stage7-cell-comparison.log), [Debug 전체](stage7-rust-tests.log), [Release 전체](stage7-rust-release-tests.log).
- [공개 API·단위·재생 안내](../cell-result.md), [구현 경계](../cell-plan.md).

초기 red 검사에서는 없는 공개 API를 확인했고, 중간 검사에서 fixture 버전 변경 중 파일 부재를 발견했다. 최종 v3를 고정한 후 새 API·진행 진단·지역 검증을 모두 포함한 집중 검사와 전체 Debug/Release가 통과했다. 최종 전체 성공 후에는 테스트를 재실행하지 않았다.

타이머의 실제 단조 시계와 CLI 실행기 연결은 호스트 책임으로 10번에 남는다. 현재는 동일 중단 경계 주입을 검증했다. seed 집계·신뢰 구간·최소 모멘트, 완료 칸 재개와 시각화는 08~11 범위다. 원래 물리 모델의 전체 과학 기준 실험/F1~F6는 이번 이식 검증에서 다시 수행하지 않았다.
