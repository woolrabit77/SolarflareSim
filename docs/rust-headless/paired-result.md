# 06 OFF/ON 원자적 갱신과 재시작

PairedRun과 정확한 재시작 파일을 구현했다. OFF와 ON 중 하나라도 실패하면 입자 순서·위치·속도·플래그, RNG 내부 상태, next_id, 주입 나머지, 수명 만료·퇴역·계측 누적값, 실제 계산 backend, 물리 시각과 step이 이전 확정 상태를 유지한다. 기존 Godot 실행 경로는 바꾸지 않았다.

## 호출과 확정 경계

sim-core의 paired.rs에서 PairedRun::new/restore, state/checkpoint, step/advance_steps, in_transit/next_source_event/advance_transit, start_measurement/apply_satellite를 제공한다. 설정·고정 영역·순서 있는 branch 상태와 계수표를 PairedRun이 소유한다. 호출자는 state()로 읽고 checkpoint()로 독립 복사본을 받는다.

step은 branch별 복사본에서 수명 만료 → 주입 후보 예산 확인 → 난수 생성 → 모든 입자 적분 → 순서대로 집계까지 마친다. OFF와 ON이 모두 성공하고 다음 step 번호도 유효할 때만 두 상태를 게시한다. ON 실패 전에 OFF가 난수를 사용하고 측정값을 만들었어도 외부 상태에는 반영하지 않는다. 실패 입자의 임시 사건도 집계하지 않는다.

PairFailure는 branch, kind, particle_id(입자 적분 오류일 때), message, committed_step과 진행량을 반환한다. kind는 입자 적분·주입원·인구 예산·상태 검증·번호 한도·전파 오류를 구분한다. last_error/stopped_by_error는 호스트가 볼 수 있는 실행 상태다. 실패 후 재호출은 같은 과학적 상태에서 다시 계산한다. 성공한 paired step이 오류 상태를 지운다. restore는 과학적 상태를 복원하고 호스트 오류는 비운다. 오류 이력·UI running·녹화·프레임 지연은 재시작 파일에 포함하지 않는다.

advance_steps(n)은 각 macro step 전에 빈 Solar 구간을 다음 유입까지 전파한다. 성공 결과 AdvanceProgress는 해당 호출에서 완료한 completed_steps, 추가 analytical_segments, final_time_s와 전역 committed_step을 담는다. 중간 실패도 같은 진행량을 PairFailure.progress에 넣는다. 실패 이전에 완료한 전파와 step은 유지하며 원자성 단위는 macro step 한 쌍이다. n=0은 전파 없이 현재 경계를 반환한다. 직접 step()은 전파 없이 정확히 한 dt를 계산한다.

빈 Solar 영역의 advance_transit은 두 시각만 다음 유입 시각 이하로 옮기고 analytical_segments를 늘린다. RNG와 macro step은 그대로다. 되돌리기·이미 입자가 있는 경우는 false이며, 비유한 시각은 DataError다. Godot의 비유한 입력 false를 명시적 입력 오류로 표현했다.

측정 시작은 창의 누적기·위도 bin·충돌점·유입 사건을 초기화한다. 입자의 measured/seen 플래그와 주입·수명 만료 횟수는 유지한다. 기존 동작대로 overflow_retired, 위성 경계 퇴역 횟수와 최대 100개 후보도 유지한다. 위성 patch는 설정 검증·기존 영역 여유·두 적분기 재구성을 먼저 끝내고 설정과 측정 창, live_events를 함께 갱신한다. 같은 값은 no-op이고 1,024개 기록 한도는 Godot과 같다.

## 체크포인트 파일

sim-io의 encode/decode_run_checkpoint, save/load_run_checkpoint를 제공한다. schema는 solar-wind-run-checkpoint/1, 계산 모델은 prescribed-fields-2d3v-rust/1이다. payload에는 설정·고정 영역·OFF/ON의 모든 지속 상태·live_events·Projector 계수표를 함께 넣는다. confined 재개에 외부 계수표 파일이 필요하지 않다. 실제 새 계산 출처는 Rust CPU Float64다.

기존 wire codec의 f64 8바이트와 정수 문자열을 사용한다. SHA-256은 정렬된 JSON payload의 무결성을 검사한다. 로더는 256 MiB 크기 제한, schema·checksum·타입·설정·입자 고유 ID/생성 커서/출생 시각·동일 branch 시각·유한 누적값/진단·위도 bin·사건 연대기·계수표 차원을 확인한 후 새 실행을 만든다. checksum은 인증 서명이 아니다. 계산 정의를 바꾸는 변경은 MODEL_VERSION도 바꿔야 한다.

저장은 기존 파일을 덮어쓰지 않는 불변 파일 방식이다. 같은 폴더의 고유 임시 파일을 create_new로 열고 전체 기록·sync_all 후 hard link를 만들어 완성된 파일만 게시한다. 기존 대상·잘못된 부모 경로·동시 저장 충돌은 오류로 반환하며 기존 checkpoint와 실행 객체를 바꾸지 않는다. 최신 저장은 새 파일명을 사용한다.

이 게시 방식은 hard link가 지원되는 같은 파일시스템을 요구한다. Windows 로컬 파일시스템에서 검사했다. 프로세스 중단 전 임시 파일만 남으면 대상은 생성되지 않는다. 디렉터리 metadata의 전원 차단 내구성과 원격 파일시스템 동작은 이번 검증에 포함하지 않았다.

## Godot 대조와 재시작 검증

godot-paired-v2.json은 원본 simulation.gd/particle_engine.gd를 직접 호출해 만든 13개 시나리오, 38개 동작 결과다. Both 주입과 1,000스텝, Solar 자동/수동 전파, OFF/ON/두 번째 입자의 실패, 측정 창과 유효·동일·영역 밖 patch, confined 노출/껍질/표면, 위성 흡수, 성공한 하전 입자 branch 분기, 수명 만료, 퇴역 후보와 인구 예산을 포함한다. 설정과 각 snapshot은 깊게 복제했다.

Godot 자체의 연속 1,000스텝과 400+복원+600이 정확히 일치한다. Rust도 실제 파일에 저장·읽기한 400+600이 연속 실행과 전체 checkpoint JSON 기준으로 비트 일치한다. 모든 기록 경계에서도 계수표를 포함해 encode/decode 후 같은 다음 동작을 실행하고 전체 상태와 오류가 정확히 같은지 확인한다. 실패 직전/후 원본 비교는 출처 문자열까지 그대로 비교한다.

Godot/Rust 대조에서만 compute_backend_actual 문자열을 비교용 이름으로 통일한다. 모든 키·배열 길이·ID·종·난수·플래그·횟수·사건 배열 순서는 정확히 비교한다. 설정·고정 영역·입자 질량/전하/가중치/초기 속도/출생/원천 위치와 주입 나머지도 비트 비교한다. 나머지 f64는 위치 10^-5 m+10^-11 상대, 속도 10^-6 m/s+10^-11 상대, 에너지 10^-10 상대, 탐침 운동량 10^-12 상대(두 항목 모두 기준 0은 정확한 0), 가중 수 max(10^-15, 10^-12 상대), 나머지 10^-12 절대+10^-11 상대 허용치다. 초기 상태는 출처를 제외하고 wire 비트까지 일치해야 한다.

38개 결과에서 다른 f64 표현은 14개였다. 노출 길이×시간 누적의 최대 차이는 2.384185791015625×10^-7 m·s(약 2.018×10^9 m·s에 대한 1.2×10^-16 상대)였다. 반복 저장된 퇴역 후보의 y 위치 차이는 1.3767×10^-25 m, vy 차이는 1.9398×10^-19 m/s였다. 나머지 비교값은 비트 일치했다. 이는 위 빌드와 고정 표본에서의 결과이며 모든 플랫폼의 부동소수점 비트 일치를 주장하지 않는다.

추가 검사는 오류 후 같은 branch/입자 재실패, 복구 patch 후 오류 해제, 잘못된 epoch/step 번호 한도, 손상·미지원·중복 ID·미래 출생·비유한 진단·잘못된 표·잘린 파일·크기 초과 파일 거부, 기존 파일 보존, 동시 작성자 한 명만 완성 파일 게시를 포함한다. step 7에서 시작해 2회 성공 후 주입 ID 한도로 실패하는 부분 진행량과, Solar 빈 공간 전파 후 8회 진행/0회 요청도 확인한다.

## 재생과 범위

저장소 루트에서 tools/Test-RustData.ps1 -CoreTest paired_restart로 12개 통합 검사를 실행한다. 전체 Debug 회귀는 tools/Test-RustData.ps1, Release는 -Release다. Godot 기준 재생과 기존 165개 원본 및 이전 fixture 보존 감사는 .scratch/rust-headless/verify_paired.py를 실행한다. producer는 기존 v2가 달라지면 실패하고 덮어쓰지 않는다.

[고정 자료와 지문](../../rust/fixtures/manifest-stage6.json) · [완료 감사](evidence/stage6-audit.md) · [Godot 로그](evidence/stage6-godot-paired.log) · [수치 대조](evidence/stage6-paired-comparison.log) · [Debug](evidence/stage6-rust-tests.log) · [Release](evidence/stage6-rust-release-tests.log)

06번은 단일 paired 실행의 재시작까지다. 실험 한 칸·통계/최소 모멘트·완료 칸 재사용·제품 CLI·Godot 화면 연결은 07~11번에서 이어간다.
