# Rust 이전 검증 계획

**승인할 결과는 같은 설정·유입·물리 시간에서 얻은 두 branch의 상태와 실험 판정이다.** 단일 입자 좌표가 일치해도 주입, 충돌 순서, 측정 창, 신뢰 구간이 달라질 수 있다. 한 step → 여러 step → 칸 → 집계 → 저장·복원 순서로 최초 차이를 추적한다.

## 현재 실행 증거

| 실행 | 실제 결과 | 검증 범위 |
|---|---|---|
| runtime_probe.gd | 종료 0, 0.32초. seed 20261015에서 첫 내부 상태 3282943200161457437. 첫 randfn/range 호출 후 −342229191413697317 | 공식 Godot 4.7.2 바이너리에서 혼합 호출 8쌍의 전후 상태와 float 바이트. 실제 입자 주입열은 후속 fixture로 추출 |
| native_smoke.gd | 종료 0, 11.96초. SolarWindKernel 등록, CUDA GPU Float64, 출력 최대 Δp=0 m, Δv=5.821×10⁻¹¹ m/s | Local boundary, 16 tracers 설정의 한 step. 이 스크립트는 차이를 출력하며 종료 코드는 step 성공과 GPU 사용을 검사 |
| shield_multistep_tests.gd | 종료 0, 10.91초. **5 passed, 0 failed** | Native CPU 64 step 주입, 충돌/탐침, 노출/껍질, 퇴역, 같은 paired cell의 단일/배치 경로 비교. 결과 전체의 backend 라벨은 비교 시 제외하고 배치 경로 사용은 따로 검사 |

[실제 명령·버전·소요 시간](evidence/runtime-checks.json) · [GPU 출력](evidence/native-smoke.log) · [CPU 출력](evidence/shield-multistep.log) · [난수 원시 표본](evidence/rng-probe.json)

이 실행에서 전체 테스트군과 장시간 기준 실험은 미실행이다. 기존 fidelity 보고서에는 내부 침투 기준 미달, 일부 장시간 결과만 확보한 사실이 기록되어 있다. Rust 비교 결과에는 기존 모델의 물리 판정과 이전 구현의 동등성을 각각 기재한다. [기존 물리 검증 기록](../SHIELD_FIDELITY_RESULT.md)

## 비교 자료를 고정하는 방법

1. legacy 입력/예상값의 생산자와 Rust 소비자를 분리한다. manifest에 실행 commit와 원본 파일 SHA-256, 변경 파일 해시, Godot 정확한 build hash·실행 파일·DLL·projector/OMNI 해시, 실제 backend, dt·시각·seed·자료 UTC·좌표·단위·명령을 넣는다. 현재 코드 원전은 [소스 지문](evidence/source-manifest.json)으로 시작한다. 기존 DLL을 어떤 compiler가 실제로 만들었는지는 미확인이다. 새로 빌드할 때 Zig/옵션 및 산출물 해시를 같이 남긴다.
2. 1차 오라클은 GDScript 단일 입자 및 소수 집단, 2차는 현재 기본 실험 경로 Native CPU와 batch다. CUDA는 교차 기준이다. CPU batch의 난수는 GDScript가 먼저 생성하므로 CUDA와 CPU의 일치만으로 Rust RNG 구현을 통과시키지 않는다. 두 레거시 경로가 이미 다르면 입력·차이·허용 근거를 보관하고 기준을 선택하기 전 해당 항목을 미판정으로 둔다.
3. 독립 재생용 파일에는 설정, 초기 입자, **기각 포함 후보·ID/순서**, step별 주입열·초기/최종 RNG state, 사건과 집계, 샘플의 단위·유효성 태그를 넣는다. 유효 f64는 원시 비트와 사람이 읽는 값을 함께 둘 수 있다. 출력 비교는 원시/무손실 표현을 기준으로 한다. `clean_json`을 거쳐 달라진 NaN·∞·null을 기준 자료로 쓰지 않는다.
4. 난수 구현은 `Engine.get_version_info().hash`가 가리키는 엔진 소스의 RNG 래퍼·생성기·정규/범위 변환, real_t 빌드 정밀도까지 대조한다. 확보한 공식 해시는 `ed1daf0bf001b61586d9930840f2f1394092c079`다. 8쌍 micro fixture 이후 실제 `sample_particle` 호출 순서(정규 3회→y 1회, 초기 x는 별도), Both, 기각, 저장·복원 직후의 다음 호출을 검사한다. 호환 알고리즘의 증명은 후속 작업이다.
5. 같은 입력으로 결과를 생성한 뒤 fixtures 디렉터리를 읽기 전용 입력으로 취급한다. Rust가 예상값을 자체 갱신하지 않는다. 실제 결과·차이 보고서·실행 로그는 별도 출력에 저장한다. clock·경로·backend 지문은 증적에 보존하되 의도적으로 다른 값은 비교 manifest에서 명시한다.

## 고정할 허용치

| 물리량 / 상태 | 기준 |
|---|---|
| ID, 종, RNG 상태와 호환 난수 바이트, 생존·사건 종류/순서, 정수 카운트, 선택 branch·신뢰 판정·최소 시험 모멘트, 재개할 칸 | 정확히 일치. 경계 바로 안·밖에서 판정이 뒤집히면 수치 오차 허용 범위 안이어도 실패 |
| x,y,z 위치 / vx,vy,vz 한 step | 기존 native_acceleration_tests의 성분별 기준을 그대로 사용. 절대 차이 ≤ 10⁻⁵ m + 10⁻¹¹·abs(기준 위치), ≤ 10⁻⁶ m/s + 10⁻¹¹·abs(기준 속도) |
| 가중 입자 수 / J 누적값 | 해당 기존 검사의 방식으로 절대 차이 ≤ max(10⁻¹⁵, 기준 가중수·10⁻¹²), 에너지는 ≤ max(10⁻¹⁵ J, 기준 에너지·10⁻¹⁰). 분모가 0일 때는 상태도 대조 |
| 결정적 직렬 replay·같은 backend 단일/배치·저장/복원 | 기존 snapshot 정확 일치 검사를 유지. Rust 동일 빌드·순서의 중단 없는 실행 대 재개는 모든 지속 필드의 비트를 비교. 출처·벽시간은 별도 |
| 경계 법선비 / 압력 탐침 | 기존 shield_experiments_tests에서 경계 법선비 절대 차이 <10⁻⁹, 해당 합성 탐침 운동량 상대 오차 <10⁻¹². 경계 횟수·도달 순서·표본 수 정확 일치 |
| 전기장 없는 Boris 에너지, 수렴, 노출 플럭스 | 기존 run_tests 및 fidelity의 해석·확률 기준 그대로 사용. 통계 fixture에는 seed 묶음·표본 수·신뢰 구간·허용식 버전 명시 |
| 나머지 필드의 초기 제안 | 양의 대표 스케일에서 rtol=10⁻¹¹, 0 부근의 별도 절대 허용치는 B 10⁻¹⁸ T, E 10⁻¹² V/m, 시간 10⁻¹² s, 각도 10⁻⁹ deg, 감소율·CI 10⁻⁸ %p. 기존 검사에 더 엄격한 기준이 있으면 그것을 사용. 단위별 새 기준은 첫 Rust 비교 **이전**에 레거시 교차 실행과 경계 민감도로 확정 |
| NaN·INF·미지원·손상 | 부호·의미 태그와 필드 위치가 같아야 함. finite/NaN 불일치를 유한값 차이 비교로 통과시키지 않는다. 미지원과 유효한 0을 구별 |

위의 한 step 허용치를 긴 궤적에서 무제한 확대하지 않는다. 최초 불일치 step·입자·축·직전 사건을 저장하고 판정 근처의 분기나 합산 순서를 조사한다.

## Fixture / 기존 검사 행렬

아래 ID는 후속 티켓과 비교기에서 같은 사례를 지칭한다. **실행 구분**에서 ‘계획’은 소스의 기존 assertion을 확인했고 이후 재실행하거나 독립 fixture를 만들어야 한다는 뜻이다. 검사명은 `tests/<이름>.gd`를 가리킨다. [기존 assertion과 줄 번호](evidence/test-contract-index.md)

| ID · 기존 검사 | 고정 입력 / 관찰 지점 | 기대 결과 · 비교 기준 | 실행 구분·비용 |
|---|---|---|---|
| V01 run_tests, solar_source_tests | 기본값·구버전 source_mode 누락, Solar/Local, 폭풍 전선 양쪽, E=B=0 및 일정한 E/B, 양·음 전하 | 도달·영역·단위·오류, 직선 운동·gyro 에너지·위상 수렴. vz 유지와 z=0 | 계획 · 작은 수학 사례 |
| V02 native_acceleration_tests, shield_sampling_tests | dipole/toroid/multipole/custom, GEO, tilted, electron, CME front, quiet/storm/absent, 강한 장 실패. 초기 입자 고정 | 매 step ID/RNG·측정/충돌·p/v·rollback. 기존 vacuum 작은 창 3100.0884 s 차이 <10⁻⁴ s. 1차 GDScript, 교차 Native CPU/CUDA | GPU smoke만 실측. 전체 계획 · 소형 |
| V03 runtime_probe, shield_multistep_tests | RNG 8쌍, Local 초기화, 양 종, 0 weight·행성 내 기각, 1 및 64 step | 후보 시도 수와 채택 수, ID·source_y·birth·리마인더·RNG 전후 상태, 다중/단일 snapshot 일치 | probe와 legacy 배치 사례 실측. 독립 주입 fixture 계획 |
| V04 shield_multistep_tests, shield_satellite_tests, particle_retirement_tests | 고정 입자들로 행성/위성 충돌, gate와 pressure probe, curved exposure·shell, 수명·overflow | 동일 step의 사건 순서·가중치·퇴역 원인·생존 배열 정확 일치. probe는 역방향 미계수, 정방향 재통과 계수 | multistep 기존 5개 중 해당 사례 실측. 나머지 계획 |
| V05 precision_regression_tests, worker_lifecycle_tests | OFF 성공/ON 실패, 녹화 세대 변경·취소 후 늦은 worker, 표시 밀도·FPS 변화 | 실패 전후 snapshot, RNG·위도·출처 복원. 이전 세대 게시 거부, 같은 step의 물리 상태·장 epoch 동일 | 계획 · 엔진/화면 통합 |
| V06 shield_experiments_tests, shield_planet_tests | exposure 가중치 5, shell 2인 합성 경로, 북·남 IMF, 49/50 표본, 0 분모 | 비율 0.4, 자위도·낮밤 분류, 결측 이유, 6지역 및 재결합 설정 분리, 같은 입자 최초 교차 | 계획 · 소형 제어 사례 |
| V07 shield_fidelity_tests, shield_experiments_tests | 퇴역비 4%/5%/초과, 0통과; 동일/진동 압력, 포획 99/100개·미완료·시간 만료 | dt 재시도 [0.5,0.25,0.125], 신뢰 부족·최소 제외, OFF/ON별 면적시간. 수렴/미수렴과 미해결 재분류 금지 | 계획 · 합성 행은 작음, 궤적 추적은 시간 제한 별도 |
| V08 shield_experiments_tests, shield_fidelity_tests | 단일/복수 seed·ON=0·음수 CI·preview·오류·seed 누락·서로 다른 OMNI UTC/반경 | raw CI·counting/Student t, eligible_minimum, 첫 시험 모멘트와 평균 로그 보간. preview 제외, 불완전/오류의 의미 보존 | 계획 · 행 fixture만 필요 |
| V09 shield_checkpoint_tests, precision_regression_tests | 2칸 중 1칸 후 취소, payload 변경·지문 불일치·중복 index; 별도 입자 실행 400+600 step | 완료 칸 1개만 재사용, 연속 2칸과 같은 과학 결과, 손상 거부. 1000 step과 복원 결과 비트 일치 | 기존 체크포인트 시험은 계획. 입자 400+600은 신규 기준 |
| V10 shield_omni_tests, shield_lab_tests, shield_graph_export_tests | 자료 플래그·지정 UTC·없는 UTC, 이론값/곡선 SI, 출력 수치·헤더 | 선택 행, 상류 Pa, Shue 추정·차폐 이론·metric_key·CSV 단위 동일. 라벨/픽셀은 adapter 검사 | 계획 · 입력 표·출력 검사 |
| V11 CLI·라이브러리 독립 실행 | Godot·레거시 DLL·GPU가 없는 환경, 동일 설정 및 잘못된 입력·checkpoint | Rust API 호출과 CLI 모두 성공, 오류 종료 코드·출력 schema·실제 backend 일치. 의존성 그래프·build.rs와 실제 로드도 확인 | Rust 구현 후 |
| V12 UI 전환·후속 연구 범위 | CLI와 UI에서 동일 step 수, 느린 화면·reset·close; 외부 연구 자료는 시각 외삽·invalid cell·steady-state | CLI/UI 최종 상태·동일 epoch, bounded queue·종료. 연구 후속 이전 때 research_replay_tests, matched_orbit_tests, mhd_publish_regression의 기존 결과와 대조 | UI/연구 범위별 후속 |

## 재생 명령과 실행 비용

기존 검사 재생은 저장소 루트의 PowerShell에서 실행한다. 테스트마다 `docs/validation` 또는 `exports`에 쓰는 것이 있으므로 기준 자료 추출은 원본 해시가 일치하는 전용 실행 사본에서 한다. 과거 결과를 그대로 두고 새 로그 디렉터리를 쓴다.

```powershell
$enginePath = & ./tools/Find-Godot.ps1
& $enginePath --version
& $enginePath --headless --path . --script res://tests/native_smoke.gd
& $enginePath --headless --path . --script res://tests/shield_multistep_tests.gd
```

각 행의 legacy 재생은 마지막 `--script`에 매핑한 검사 경로를 넣는다. V07의 정확한 5% 등 새 경계 사례는 기존 assertion과 구분해 오라클 exporter가 생성해야 한다. V03 원시 표본 재생 경로는 `res://.scratch/rust-headless/runtime_probe.gd`다. compare 실패 시 run ID, step, branch, 입자/필드, 원시값·기대값·허용치·차이를 함께 기록한다.

다음은 구현 후의 목표 명령이다. Rust workspace에서 `cargo test --locked -p sim-core -p sim-io -p sim-cli`, `cargo tree -p sim-core`, `cargo build --locked --release -p sim-cli`를 실행한다. 각 fixture의 `input.json`에 대해 `sim-cli run --config input.json --steps N --output actual.json` 후 `sim-cli compare --actual actual.json --expected expected.json --tolerances tolerances.json`로 재생한다. N은 fixture manifest의 물리 step 수다. 실험 행·체크포인트 fixture는 해당 CLI 명령과 정확한 입력 artifact를 manifest에 기록한다.

비용은 설계·도구와 묶어 판단한다. 수학/합성 상태는 커밋마다, 짧은 legacy 궤적과 저장·복원은 변경한 모델별로, GPU·실제 화면은 연결 변경 시 실행한다. 위 실측 시간에는 기동 비용이 들어 있다. 전체 기준 실험과 F1~F6는 별도 장시간 실행이다. F1 위치, F2 반사 반경, F3 노출 플럭스, F4 유입, F5 감소율·최소 모멘트, F6 에너지에 기존 판정과 실패 이력을 보존한다. 누락 셀은 미확인으로 남긴다. 성능 비교는 같은 seed·입자 작업량·정밀도·출력 빈도에서 release 계산 시간과 전송 비용을 따로 기록한다. [기존 F1~F6 기준](../agents/CODEX_SHIELD_PERFORMANCE_PROMPT.md)
