# 06 완료 감사

2026-11-11. 기준 commit 41bd703 이후의 06번 구현을 대상으로 확인했다. 06의 범위는 단일 OFF/ON 실행의 원자적 갱신과 저장·재개다.

| 요구사항 | 현재 구현과 직접 증거 | 판정 |
|---|---|---|
| 두 branch가 모두 성공한 뒤 확정 | paired.rs의 staged advance_branch → 두 결과와 step 번호 확인 → 동시 게시 | 완료 |
| OFF 성공 후 ON 실패 복원 | rollback_on/on_second Godot 표본과 rollback_retry 검사. OFF의 난수 소비·ID 증가·측정 증가를 producer에서 먼저 확인. 실패 전후 전체 raw checkpoint 동일, 2회 재시도 branch/particle_id 동일 | 완료 |
| OFF 실패·인구 예산·번호 한도 | rollback_off/population_budget 및 index overflow. 입자·RNG·나머지·누적기·출처·시각·양쪽 step 유지 | 완료 |
| 최초 사건·측정·퇴역의 안정 순서 | 38개 결과의 키·배열·ID·플래그·난수·횟수 정확 비교. exposure/shell/planet/satellite/overflow/residence와 하전 OFF/ON 경로 포함 | 완료 |
| 빈 영역 전파·측정 재시작·위성 변경 | Solar 두 초기화 모드, 전파 clamp/역방향, 창 리셋과 valid/no-op/out-of-domain patch. 기존 measured/seen·overflow 누적 보존 | 완료 |
| 성공·부분 실패 진행량 및 관찰 오류 | AdvanceProgress와 PairFailureKind. step 7→9 후 실패에서 완료 2회/최종 45초 확인. Solar 자동 전파와 macro step 분리, 0회 요청 no-op | 완료 |
| 정확한 자체 포함 checkpoint | model/schema+wire payload+SHA-256. 설정·fixed_domain·두 branch·live_events·Projector 보존. 모든 기록 경계에서 encode/decode 후 다음 동작 동일 | 완료 |
| 실제 파일 400+재개+600 | uninterrupted_1000_equals_400_disk_resume_600에서 실제 저장/로드 후 전체 envelope(출처/표 포함) 비트 비교 | 완료 |
| Godot 기준 실행 동등성 | 원본 엔진 producer 재생 종료 0, 13개/38개 immutable fixture. Godot 자체 1000=400+600 정확 일치. Rust는 출처 이름만 정규화하고 정수/분기 정확 및 지정 f64 허용치 비교 | 완료 |
| 저장 실패·동시 게시 | 기존 파일 보존, 없는 부모 오류, 두 작성자 중 하나만 게시, 생성 파일이 완전한 두 입력 중 하나임을 로드로 확인. 실행 객체 raw state 유지 | 완료 |
| 손상·미지원 데이터 거부 | checksum/model/schema, 다른 branch 시각·중복 ID·미래 출생·비유한 진단·packed counter 범위·잘못된 표 차원·잘린 파일·256MiB 초과 거부 | 완료 |
| 기존 구현·fixture 보존 | verify_paired.py에서 원본 165개 SHA-256과 이전 fixture 해시 확인, Godot producer 실행 전후 v2 바이트 동일. manifest-stage6.json | 완료 |
| 엔진 독립·기존 회귀 | core production 의존성은 serde. file/checksum은 sim-io. Debug/Release 각각 41개(장 7+주입 7+paired 12+입자 6+codec 9) 통과, 실패 0. build.rs/새 Godot runtime 의존성 없음 | 완료 |

## 리뷰

사양·구현 품질의 두 리뷰에서 advance_steps의 호출별 진행량 누락이 확인됐다. 사양 리뷰는 오류 종류도 구조화하도록 지적했다. AdvanceProgress와 PairFailureKind, Solar 전파 정책 및 비영 step의 부분 실패 검사를 추가했다. 최종 자체 검토는 오류 경로의 게시 지점, integer 한도, RNG/출처 복원, 파일 생성·동시 저장·입력 검증 경계를 확인했다.

두 리뷰의 수정 후 독립 재검토는 이용량 제한으로 완료되지 않았다. 이를 독립 리뷰 통과로 기록하지 않는다. 수정본의 전체 Debug/Release 실행과 아래 직접 증거로 인수 조건을 확인했다.

## 실행 증거

- [Godot producer 재생](stage6-godot-paired.log): 종료 0, 고정 자료 보존.
- [집중 수치 관찰](stage6-paired-comparison.log): 38개 결과, 14개 다른 f64 표현. 이후 입력 비트와 가중값/운동량 허용치를 더 엄격히 한 최종 비교기는 아래 두 전체 실행에서 통과했다.
- [Debug 전체](stage6-rust-tests.log), [Release 전체](stage6-rust-release-tests.log): 각각 41 passed, 0 failed. 최종 코드 변경 뒤 각 1회 성공.
- [컴파일러·의존성](stage6-core-dependencies.log), [자료·코드 지문](../../../rust/fixtures/manifest-stage6.json).

초기 exporter의 타입 추론·멤버명 오류와 Rust 검사 파일 경로·dev dependency 설정 오류는 수정 후 위 실행을 수행했다. Godot v1 paired 초안은 추가 사례를 담은 v2로 대체했으며, 기존 01~05 자료는 변경하지 않았다.

## 확인한 한계

완성된 임시 파일의 hard link 게시를 사용하는 불변 checkpoint 저장이다. 같은 파일명 갱신을 지원하지 않으며 hard link가 없는 파일시스템은 오류다. 전원 차단 시 디렉터리 metadata 내구성·원격 파일시스템·다른 OS 수치 비트는 미검증이다. 전체 과학 기준 실험/F1~F6, 실험 칸/집계/완료 칸 재개, 제품 CLI와 화면 연결은 07~11 범위다.
