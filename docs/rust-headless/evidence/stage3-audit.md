# 03·05 완료 감사

2026-11-10의 최종 소스·고정 자료·실제 실행 결과를 다음 요구와 대조했다.

| 요구 | 직접 확인한 증거 | 판정 |
|---|---|---|
| 순수 Rust 장 평가 | em/solar/fields/confined/projector/scaling, production dependency는 serde. Godot·C·CUDA 호출 없음 | 충족 |
| 명시적 입력과 표 검증 | FieldContext::new/with_domain/for_branch, sim-io::decode_projector, 차원·비유한·누락 실패 검사 | 충족 |
| 장 모델·형상·층·ON/OFF | 기본512 + 확장1,092 + 실제 Particle 분기16 조회 | 충족 |
| 0/일정 E/B와 SI | zero 설정, 일정 IMF·대류 Ez 해석 검사. B/E의 단위별 절대·상대 허용치 | 충족 |
| 정확한 경계와 폭풍 시각 | 반경 전후·정확한 면·인접 f64, quiet/storm/absent, Solar/Local, next_inflow/remaining | 충족 |
| 궤도·재결합·압력 | GEO/L1/기울어진 축, north/south IMF, 문헌 재결합, branch 압력과 실제 domain 복원 | 충족 |
| 이론·도형 | 압력·모멘트·반경·충격파·그림자·영역·곡선, 노출 길이/폭/값/법선, phase 캐시 | 충족 |
| 난수 기초 | 8쌍 f64 비트·호출 뒤 상태, seed 초기 상태, signed 극단과 zero-exponent/epsilon 경로 | 충족 |
| 실제 주입 경로 | 원본 initialize_population/step/sample_particle. 실제 population의 ID로 채택 여부 대조 | 충족 |
| 초기·1·64 step 동등성 | 기존 실행 + 12설정×64구간. 초기160·step728개 후보의 ID·종·채택·모든 생성 스칼라/벡터 비트·RNG·잔량 | 충족 |
| 복원·오류 | 32구간 뒤 SourceCheckpoint restore, time/domain/잔량·ID 고갈·예산 오류의 원자성 | 충족 |
| 기존 저장 계약 | legacy_roundtrip 9개 유지, 2단계 frozen 파일 바이트 보존 | 충족 |
| Debug/Release | 각각 field7 + injection7 + legacy9 = 23개 통과, 실패0. 라이브러리·문서 검사도 통과 | 충족 |
| 원본·출처 | 원전165파일 불변, Godot 재생8개 종료0, engine/source/fixture/현재 Rust·lock SHA-256 | 충족 |
| 정적 검토 | 경계·상수·불변성·캐시·branch·실제 source 루프·채택 대조 지적 반영과 회귀 검사 | 충족 |

최대 B 차이는 기본/branch에서 0 T, 확장 자료에서 3.308722450212111×10⁻²⁴ T다. E는 모든 비교에서 0 V/m다. NaN·무한 경계는 유한값 허용치와 별도로 검사한다.

초기 정규분포 구현에서는 두 번째 표본이 1 ULP 달랐다. C++의 double 승격을 반영한 뒤 전체 비트 검사를 통과했다. 정확한 경계 등호와 전하 상한도 회귀 검사로 보완했다.

직접 실행한 환경은 공식 Windows x86_64 표준 정밀도 Godot 4.7.2와 Windows GNU rustc 1.99.1이다. 다른 플랫폼과 Godot double 빌드의 비트 동등성은 해당 환경에서 비교해야 한다. 궤적 적분·사건 처리는 04번, paired commit은 06번, 최종 CLI는 10번 티켓이 담당한다.

[Debug 로그](stage3-rust-tests.log) · [Release 로그](stage3-rust-release-tests.log) · [장 비교 로그](stage3-field-comparison.log) · [명령·지문](../../../rust/fixtures/manifest-stage3.json) · [구현과 재생](../field-source-result.md)
