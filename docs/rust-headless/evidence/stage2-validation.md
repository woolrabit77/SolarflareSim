# 01·02번 티켓 검증 기록

최종 확인은 2026-11-10 작업 폴더 기준이다. 기존 애플리케이션 코드 main@ab3223f16의 165개 파일 해시가 1단계 조사와 모두 일치한다. Rust 타입·어댑터·새 검사 도구와 문서를 추가했다.

| 요구 | 현재 증거 | 판정 |
|---|---|---|
| 초기 입자·스텝별 주입·기대 결과 고정 | rust/fixtures/godot-v1.json, manifest.json에 바이트 해시·Godot 실행 파일 해시·소스 기준·단위·재생 명령 | 충족 |
| 두 종·Local/Solar·기각·충돌·오류 | 4개 사례, 기각 후보 4개, 채택 주입 6개. 후보별 RNG 전후 상태와 매 스텝 입력·출력·완전 상태 | 충족 |
| 같은 입력 재생과 무난수 적분 | Godot exporter가 seed 실행을 두 번 비교하고 저장한 입력을 실제 advance_particle로 다시 적분. RNG 상태 불변 검사 | 충족 |
| 설정·동적 입자·지속 상태 타입 | Physics/Numerical/Execution, Particle, MeasurementState, BranchState, SimulationState, DisplaySnapshot, ExperimentCheckpoint | 충족 |
| 필드·단위·누락 정책 | data-contract.md, data-fields.md의 394개 명명 필드와 native 슬롯 대응, field-map.md | 충족 |
| 길이·코드·정수 범위 검사 | native 302/39/41/42/16, 사용자 source 6칸. 잘못된 enum·bool·ID·예약 필드·길이 거부 | 충족 |
| 수치와 상태의 무손실 왕복 | 고정 Godot 결과 전체의 중립 JSON 동일성, ±0/유한 극값/NaN payload/+∞/null·큰 ID·음수 RNG 시험 | 충족 |
| 구형 파일 경계 | 실제 recording Variant/Base64·실험 checksum 검증 후 exporter, 최신 기록 프레임의 전체 상태 비교, Rust provenance 왕복 | 충족 |
| 오류와 migration | schema·bin 길이·알 수 없는 enum·정수 overflow·미래 출생·비유한 누적값, 구형 설정 기본값 | 충족 |
| engine 독립 | sim-core Cargo 의존성은 serde. sim-io는 serde-value/serde_json 및 core. Godot·C·CUDA 링크와 build.rs 없음 | 충족 |
| 기존 검증 계약 | shield_multistep_tests 5 passed, 0 failed. 기존 CPU 단일/배치의 주입·사건·퇴역·paired cell 계약 | 충족 |
| 3단계 준비 | 01·02 티켓 완료, 03 장 평가와 05 주입 생성기의 기대 입력·출력이 고정됨 | 충족 |

최종 Rust 명령은 tools/Test-RustData.ps1이며 내부적으로 cargo test --locked --workspace를 실행했다. 통합 검사 **9 passed, 0 failed**, 라이브러리·문서 검사도 오류 없이 완료했다. rustc 1.99.1 (58cf8f9c3 2026-10-13)을 사용했다. rustfmt도 적용했다. [최종 Rust 로그](stage2-rust-tests.log)

Godot 4.7.2에서 rust_oracle.gd와 rust_legacy_export_tests.gd는 종료 코드 0이었다. 기본 user:// 로그 파일을 열 수 없다는 경고가 있었으며 검사의 stdout은 별도로 보관했다. [Godot 로그](stage2-godot.log)

사양·코드 대조에서 발견한 실제 호환 결함인 EntryEvent null 키 누락, 실험실 메타데이터 3키 누락, native 오류 코드 4 거부를 수정했다. 계측 누적값과 미래 출생 검증도 보강하고 각 회귀 사례를 테스트에 포함했다. 1단계 GPU smoke의 결과는 이전 실행 증거이며 이번 최종 검사는 GDScript와 Native CPU에 해당한다.

이 기록이 증명하는 범위는 데이터 표현·변환·레거시 기준 자료의 재현이다. Rust 적분·난수 생성·실험 실행·UI 연결은 다음 티켓의 작업이다. 400+600 step 재시작과 1000 step 연속 실행의 수치 동등성, 전체 F1~F6 물리 실험은 해당 구현 뒤에 검증한다.
