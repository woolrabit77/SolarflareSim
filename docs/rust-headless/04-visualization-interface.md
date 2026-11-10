# 4단계 프롬프트 — 시각화 레이어 API·IPC 계약

아래 본문을 작업 지시로 사용한다.

---

`docs/rust-headless/README.md`와 1~3단계 사양·데이터 계약·검증 결과를 읽어라. 검증된 Rust 코어를 Godot 시각화에 연결하기 위한 **전송 방식과 독립적인 데이터 계약**을 정의하라. GDExtension과 IPC를 비교하고 실제 요구에 맞는 한 방식의 최소 연결을 구현·검증하라. 아래 요구는 기본 제안이며 기존 확정 사양이 우선한다.

1. UI에 필요한 기능을 조사한다: 생성/reset, 재생/정지, 한 step, 설정 변경, 장 샘플링, snapshot, 오류, 진행률, 기록·내보내기, 종료. 기존 `lab_runner.gd`, `physics_runner.gd`, `physics_job.gd`, `shield_view.gd`와 관련 화면에서 읽는 필드를 전부 계약에 매핑한다.
2. 계층을 고정한다. 코어는 도메인 상태와 계산만 소유한다. 어댑터는 DTO 변환·큐·worker·전송을 담당하고, UI는 SI 값을 화면 좌표·색·도형으로 바꾼다. worker는 활성 Scene Tree나 Godot Node를 직접 변경하지 않는다.
3. 두 연결 방식을 비교하고 기본 하나를 선택한다.

   - GDExtension: `sim-godot`만 Godot 바인딩에 의존한다. 주 스레드에서 Godot 인수를 Rust 값으로 변환하고 worker는 Rust 상태만 소유한다. 큰 입자 배열은 batch 단위로 전달한다. Rust의 Vec/struct 메모리를 외부 ABI로 직접 노출하지 않고 바인딩 변환을 사용한다. 수작업 C ABI가 필요하면 별도 layout, pointer/length, 해제 함수, panic 경계를 명시한다.
   - IPC: 독립 `sim-cli serve` 프로세스가 코어를 소유한다. 초기 기준 전송은 UTF-8 NDJSON stdin/stdout을 후보로 하고 실제 Godot 런타임의 비동기 파이프 지원 여부를 확인한다. 적합하지 않으면 loopback TCP나 named pipe 중 하나를 근거와 함께 선택한다. 로그는 stderr, stdout은 프로토콜 전용이다. 프로세스 격리와 전송 비용을 계측한다.

   사용하는 Godot 런타임, GDExtension API, godot-rust 버전 호환성을 공식 문서와 실제 로드 검사로 확인한다. 두 방식 동시 구현은 필수가 아니다. 미선택 방식의 논리 계약과 adapter 경계만 남긴다.
4. 명령/이벤트 계약을 정의한다. 예시 이름:

   `Hello`, `Create`, `AdvanceSteps`, `Pause`, `UpdateConfig`, `GetSnapshot`, `SaveCheckpoint`, `Cancel`, `Close`.

   응답은 `Accepted`, `Completed`, `Snapshot`, `Progress`, `Error`, `Closed` 등으로 구분한다. request_id, run_id, protocol_version, config_revision, frame_seq, step_index, simulation_time_s를 정의한다. 각 명령의 허용 상태, 응답, 멱등성, 실패 시 변경 여부를 표로 작성한다. 중복 `AdvanceSteps` 요청이 계산을 두 번 진행하지 않게 중복 거부 또는 결과 캐시 정책을 정한다.
5. `Idle → Ready → Running → Paused → Completed/Cancelled/Failed → Closed`를 출발점으로 실제 상태 전이표를 만든다. 사용하지 않는 상태는 줄여도 되지만 의미를 문서화한다. 벽시계 정지 요청과 물리 step 완료 사이를 구분한다. 취소는 명시한 안전 경계에서 적용하고 마지막 완료 step과 취소 확인 응답을 남긴다. 연결 끊김은 자동 완료로 간주하지 않는다.
6. Snapshot 필드를 다음처럼 구체화한다.

   - 식별: schema/protocol, run_id, config_revision, frame_seq, step_index.
   - 물리: simulation_time_s, 좌표계·축 정의, SI 단위, field_revision.
   - 입자: stable ID, OFF/ON 식별, f64 위치·속도 또는 확정된 표시 필드, 표본 선택 기준.
   - 지표: 가중 통과량·에너지·충돌/퇴역 카운트·신뢰 상태·집계 창.
   - 출처: 실제 backend, 계산/입력 fingerprint, 물리 모델 버전.

   OFF/ON과 장 샘플이 같은 물리 시각·revision임을 보장한다. 늦게 도착한 이전 run/revision/frame을 UI가 버리는 규칙을 정한다. 장 도형을 나중에 만들면 일치하는 상태 키와 함께 게시한다. 화면 snapshot에서 입자 수를 줄여도 코어 입자 수와 통계는 바뀌지 않는다.
7. Snapshot·Checkpoint·최종 Result의 스키마를 분리한다. JSON seed/ID는 정밀도 손실 없는 문자열, 일반 물리량은 단위가 명시된 f64 수치, 비유한 값은 상태를 포함한 표현을 쓴다. replay/checkpoint의 비트 보존 요구는 별도 codec으로 충족한다. JSON null을 여러 오류 상태의 동의어로 쓰지 않는다.
8. IPC를 선택했다면 framing을 완결한다. NDJSON은 한 줄 한 메시지이며 문자열 내 줄바꿈은 escape한다. 최대 메시지 크기·배열 길이·pending 요청 수·처리 시간을 명시한다. 예비 기본은 메시지 16 MiB이며 실제 snapshot 크기로 조정 근거를 기록한다. 부분 read, 한 read에 복수 메시지, UTF-8 분할, 초과 크기, 잘못된 JSON, EOF를 테스트한다. 큰 snapshot은 청크 재조립 또는 명시적 binary frame으로 설계하고 완전한 프레임만 표시한다.
9. backpressure와 소유권을 정한다. 화면 snapshot 큐는 예를 들어 최대 2개로 두고 오래된 미표시 snapshot을 대체할 수 있다. 명령 응답·오류·완료·과학적 결과는 별도 경로로 보존한다. 화면 드롭이 계산 step·주입·측정 누적을 생략하지 않게 한다. 코어 소유권은 한 worker에 두고, 전체 상태를 공유하는 거대한 mutex를 기본 설계로 삼지 않는다.
10. 설정 변경 정책을 표로 정의한다. 표시만 변경/다음 step 경계에서 적용/측정 창 reset/전체 reset이 필요한 항목을 구분한다. 기존 위성 live patch에서 입자 보존·도메인 확장·측정 창 규칙을 확인해 보존한다. patch에는 기대 revision을 넣고 검증 실패 시 부분 적용하지 않는다.
11. 오류에는 code, message, recoverable, request_id, run_id, last_completed_step을 포함한다. handshake는 지원 protocol·기능·build/model 버전을 교환하고 비호환 schema를 명시적으로 거부한다. unknown 필드/enum 처리, 버전 변경, 프로세스 재시작, timeout과 중복 응답, 정상 종료·worker join 정책을 문서화한다. reset/close 시 남은 응답의 무효화와 버퍼 해제 시점을 명확히 한다.
12. 최소 연결을 검증한다. 같은 입력·seed·step 수로 CLI와 Godot의 최종 수치가 같아야 한다. UI FPS와 snapshot 빈도를 바꾸어도 최종 코어 상태가 같은지 시험한다. pause/resume/한 step/reset/취소/종료, 이전 revision의 늦은 결과, 계산 중 설정 변경, 화면이 느릴 때의 메모리 상한, 프로세스 또는 worker 실패를 검증한다. 실제 UI 게시 검사와 순수 계약 검사를 구분한다.

명령 예시를 참고해 실제 스키마에 맞는 정상·오류 예제를 작성하라. 아래는 설계 예시이며 이미 지원되는 API가 아니다.

```json
{
  "protocol_version": 1,
  "type": "advance_steps",
  "request_id": "req-42",
  "run_id": "run-a",
  "expected_config_revision": "3",
  "steps": 100
}
```

```json
{
  "protocol_version": 1,
  "type": "completed",
  "request_id": "req-42",
  "run_id": "run-a",
  "config_revision": "3",
  "completed_steps": 100,
  "step_index": "500",
  "simulation_time_s": 250.0
}
```

출력 snapshot은 별도 메시지로 정의하고, 위 응답의 마지막 상태와 연결할 키를 제공한다. 재전송 후 완료 응답을 되돌려 주는 경우에도 물리 계산을 다시 수행하지 않는다.

산출물:

- `docs/rust-headless/interface.md`: 방식 선택 근거, API 목록, 상태 전이, 소유권·순서·취소·version 규칙.
- `docs/rust-headless/protocol.schema.json`: IPC를 선택하면 기계 검증 가능한 메시지 스키마.
- 정상 명령·응답·snapshot·오류 예제, 계약 테스트, 선택한 어댑터 최소 구현.
- CLI와 Godot 비교 결과, 변환/전송 비용·지연·메모리, 미지원 기능.

완료 조건: core와 Godot의 의존 방향이 역전되지 않고, 같은 물리 입력은 같은 결과를 내며, 전송/화면의 느림이 물리 의미를 바꾸지 않아야 한다. 예전 경로로 되돌릴 방법을 남긴 채 검증된 경로만 전환한다. 최종 보고에는 전체 범위표를 갱신해 완전히 분리된 연산과 남은 Godot 의존 연산을 정확히 구분하라.
