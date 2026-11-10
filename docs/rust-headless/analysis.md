# 태양풍 시뮬레이션의 연산 경계

**분리 단위는 입자 한 개를 갱신하는 함수에서 시작해, 같은 유입을 받은 위성 OFF/ON 쌍의 결과까지 이어진다.** 이 경계 안에는 장 평가·주입·적분·측정·실험 통계가 있다. 장을 표시하는 곡선, 워커의 시간 예산, 파일 경로는 밖에 둔다. 특히 가둔 자기장의 영상 계수와 OMNI 조건은 현재 정적 초기화가 파일을 읽으므로, 연산 함수만 옮겨서는 독립 실행할 수 없다.

## 조사 기준과 직접 확인한 결과

- 기준은 `main@ab3223f16b9e192312a3edbe82d798bf772a7771`이다. 추적 파일의 작업 트리 차이는 없었다. 별도 실험의 미추적 스크립트·부분 결과는 조사 시작 상태에 기록했다. 165개 파일의 원본 바이트 해시, 스크립트 72개의 함수·상태와 리소스 참조를 수집했다. 수치 경계는 아래에서 소스 본문과 대조했다. [원본 지문](evidence/source-manifest.json) · [함수·상태 색인](evidence/source-index.md)
- `project.godot:6` → `scenes/shield_lab.tscn:3` → `scripts/shield/shield_lab.gd:96`이 기본 진입이다. Autoload 항목은 없다. 실험실은 Quiet, 행성장 꺼짐, 12 Rp, 추적 입자 120개로 시작한다. `--classic`은 `main.tscn`으로 전환한다.
- `config.gd:20`의 일반 기본 backend는 Auto다. 네이티브 클래스가 있고 GDScript 강제 설정이 아니면 가속기를 쓴다. 단일 step의 Auto와 Native CPU는 C 모드 0, 명시적 CUDA는 1이다. 클래스가 없으면 입자 엔진이 GDScript로 계산한다. `experiment.gd:47`의 칸은 Native CPU를 지정한다. 설정값, 실제 backend 라벨, 실패 직전으로 되돌린 라벨을 별도 기록해야 한다.
- 실행한 Godot은 **4.7.2.stable.official.ed1daf0bf**다. seed 20261015에서 혼합 난수 호출 8쌍의 원시 바이트와 전후 상태를 채취했다. GDScript와 실제 CUDA 한 step에서 출력된 최대 위치 차이는 0 m, 최대 속도 차이는 5.821×10⁻¹¹ m/s였다. Native CPU 단일/다중 step 기존 검사 5개가 모두 통과했다. [난수 표본](evidence/rng-probe.json) · [GPU 로그](evidence/native-smoke.log) · [CPU 로그](evidence/shield-multistep.log) · [실행 명령과 시간](evidence/runtime-checks.json)

## 실행 흐름

```mermaid
flowchart LR
    Lab[ShieldLab] --> Live[LabRunner]
    Lab --> Exp[Experiment]
    Live --> Sim[Simulation OFF / ON]
    Classic[Classic UI] --> Worker[PhysicsRunner / PhysicsJob]
    Worker --> Sim
    Worker --> Geometry[FieldGeometry]
    Exp --> Cell[CellJob]
    Cell --> Sim
    Sim --> PE[ParticleEngine]
    PE --> Fields[Fields / Confined / Solar]
    Fields --> EM[EM / projector]
    PE --> Native[NativeAccelerator]
    Native --> Binding[SolarWindKernel]
    Binding --> Kernel[CPU / CUDA advance_one]
    Exp --> Store[CheckpointStore]
    Exp --> Agg[aggregate / minimum_moments]
```

실시간 경로는 고정 물리 dt를 몇 번 진행할지 호스트가 정한다. 실험 경로는 warm-up·측정 종료 시각을 먼저 정한다. 클래식 worker는 상태를 복사·복원하고, 실험실 worker는 실행 중 시뮬레이션을 독점한다. 두 화면 경로가 요구하는 게시 조건이 다르다.

## 기능별 의존성과 분리 목적지

A는 입력과 기존 상태가 정해지면 값이 정해지는 **계산 규칙**이다. GDScript의 값 타입만 사용해도 A가 될 수 있다. B는 계산과 호스트 기능이 만나는 곳, C는 호스트가 소유하는 기능이다. 아래 경로에서 `physics/`, `shield/`, `controller/`, `model/`, `view/`는 `scripts/` 아래다. 표의 검사 이름은 `tests/`의 스크립트 줄임말이다. 각 행은 같은 계약으로 이동하는 함수군이다.

| 증거 위치 · 분류 | 호출자와 입력 → 출력 | 단위·상태·부작용 / 현재 의존성 | 이전 목적지 · 난도 · 근거 검사 |
|---|---|---|---|
| model/config.gd:20,48,87,90 · A | UI·Simulation·Experiment / 설정 → 이행한 설정, 영역, 오류 | Dictionary 복사. m, Rp, AU, deg를 구별. 오래된 설정의 source_mode는 Local boundary, backend는 GDScript | core 설정·검증 + io 구버전 읽기 / 중 / solar_source_tests, run_tests |
| physics/em.gd:12,35,43,57 · A | Fields·Particle / r,moment,v,E,B,q/m,dt → 장·속도 | 고정 3성분 PackedFloat64Array, SI, 상태 없음. 내부 구체와 외부 쌍극자 분기 | core math / 하 / run_tests, native_acceleration_tests |
| physics/solar_source.gd:9,19,27 · A | Fields·Simulation / 설정·국소 x·현재 s → 도달·다음 유입 s | 태양 표면과 국소 유입면 거리, 폭풍과 정상 유입의 시간 순서 | core source / 하 / solar_source_tests |
| physics/fields.gd:13,31,38,93 · B | Particle·뷰 / 위치 m, 물리 s, shield, layer → u,B,E,n,p | config setter가 Confined 재생성. fixed_domain과 inlet_x가 phase에 영향. 전체 조회를 무상태로 가정할 수 없음 | core FieldContext에 고정 영역·계수 주입 / 중 / shield_sampling_tests |
| shield/curved_shield_fit.gd:15,25,60,82 · B | Confined·native packer / 원천·r₀·IMF → 영상 모멘트·장 | static JSON 파일 읽기. 17개 영상, 128개 표본, centered 단축 경로와 행렬 투영. z 보정은 코 영상에 저장 | sim-io 표 읽기·차원 검증, core 계산 / 상 / shield_experiments_tests |
| shield/confined_field.gd:20,71,95,127,166,191 · B | Fields·실험·native / 설정·원천·시각 → r₀, B, 경계, 노출 길이·교차 분율 | quiet/storm/absent 배열, 영상·노출 캐시. 0과 INF의 뜻 구별. Shue α=0.58. 행성/위성 경계 중첩·토로이드 분기 | core 초기화·장 쿼리 / 상 / shield_fidelity_tests, shield_sampling_tests |
| physics/particle_engine.gd:53,131,154,413 · B | Simulation / 설정·seed·직전 상태 → 초기·추가 입자 | RandomNumberGenerator, 최초 속도·ID·출생 시각·잔여 주입량. 최대 후보 10,000. 최초 위치의 기각도 난수 소비 | core SourceState와 입자군 / 상 / shield_multistep_tests |
| physics/particle_engine.gd:186,330 · A/B | step·포획 추적 / 입자·장·dt → 새 입자, 생존·사건 또는 오류 | 입력 복제. 위치 z=0, vz 유지. field 조회의 캐시 이외에는 사건을 반환. 경과시간과 흡수 지점은 개별 출력 | core 단일 입자 적분 / 상 / shield_satellite_tests, particle_retirement_tests |
| physics/particle_engine.gd:344,379,413,486 · B | 단일/배치 step / 순서 있는 사건 → 합계·시간·telemetry | 최대 gyro, 18 위도 bin, 가중치·에너지 제곱합, 면적시간, probe, 퇴역 표본. 누적 순서 영향 | core MeasurementState / 상 / shield_multistep_tests, shield_experiments_tests |
| physics/native_accelerator.gd:37,40,68,94,140 · B | Particle / Dictionary·배열 → packed buffer → 사건 | ClassDB·동적 call·backend 라벨·프로파일 시계. 이전 배열 표현은 [필드표](field-map.md) 참조 | 기존 ABI 비교 어댑터 / 상 / native_acceleration_tests |
| native/kernel_model.h:33,43,78,112,113 · A | accelerator·batch / double 배열 → 위치·속도·플래그 | C 인라인 수학, advance_one은 호출자 제공 버퍼를 변형. CPU와 CUDA가 공유 | Rust 식 비교 기준 / 상 / native_smoke, shield_sampling_tests |
| native/batch_kernel.h:8 · A / native/accelerator.c:33,94,111 · C | GDExtension / constants,sources,particles → ordered survivors/events | 배치는 CPU 전용, 순서 보존 압축. 바인딩은 Windows DLL·CUDA 드라이버·공유 잠금·Variant 메모리 취급 | 배치 의미는 core, DLL은 레거시 어댑터 / 상 / shield_multistep_tests |
| controller/simulation.gd:65,99,123,151,166,188 · B | Live·Job·Sweep / 두 branch·dt·patch → 한 쌍의 결과 | paired commit, empty-domain 전파, 측정 창·도메인·live_events. tick의 6 ms/64회·녹화·재생 frame은 호스트 | core PairedRun과 호스트 재생기 / 상 / precision_regression_tests, solar_source_tests |
| shield/scaling.gd:14,59,83,142,160 · B | Lab·Experiment / 설정·압력·거리 → 이론 거리·필요 모멘트·곡선 | Pa,m,A·m². 원천장·적용 범위 계산은 A, 곡선 출력은 PackedVector2Array | core 이론값·곡선 점, UI 변환 / 중 / shield_lab_tests |
| shield/omni_storm.gd:10,32,50,59 · B | 칸 구성 / 관측 UTC·유효행 → 정상조건 설정·경계 추정 | 정적 파일 로드. 이미 국소 좌표인 행·UTC와 품질 유지. 개별 시각이 별도 조건 | io 자료 읽기 + core 선택·물리 변환 / 중 / shield_omni_tests |
| shield/experiment.gd:47,110,127,165 · B | UI·기준 실행 / 조건 격자·seed → 칸, warm_s, measure_s | OMNI·기하·중복 모멘트·제외 조건·미리보기, seed=(base+7919k) mod 2³¹, cell_index | core 실험 계획 / 중 / shield_sampling_tests, shield_experiments_tests |
| shield/cell_job.gd:13,20,28,52 · B | Experiment worker / 칸·측정 창 → OFF/ON 행·재시도 이력 | Callable·취소·Time. 물리량은 실험 결과, wall_s는 호스트 계측. private 칸의 실패는 전체 칸 폐기 | core 칸 실행 + 호스트 타이머 / 상 / shield_multistep_tests, shield_fidelity_tests |
| shield/shadow_pressure.gd:11,44,92 · B | CellJob / 탐침 플럭스·상류 압력 → 유효 압력·r₀·수렴 | 같은 칸을 Callable로 재실행. OFF는 상류, ON만 유효압. 반복 이력·미수렴 보존 | core 피드백 + 취소 경계 / 상 / shield_experiments_tests |
| shield/trapped_validation.gd:8,21 · B | CellJob / 후보 100개·시간 한도 → 도달·완료·미해결 및 판정 | dt/8, 65,536 substeps, 취소/60 s 기본 제한. 전부 물리적 종료 + 도달 ≤1%일 때만 재분류 | core 추적·판정, 호스트가 중단 사유 제공 / 상 / shield_satellite_tests |
| shield/entry_assessment.gd:5 / experiment.gd:321,335,384 · A | 행 집합 → 유입 판정, CI, 최소 모멘트 | 표본·퇴역·분모·그룹·합산 순서·보간. 원시 CI는 [0,100] 밖도 유효 | core 통계 / 중 / shield_experiments_tests, shield_fidelity_tests |
| shield/experiment.gd:195,224,274,419 · B/C | Lab·실험 runner / spec → worker 큐, 완료 행, 파일 | Node, signals, OS 코어 수, worker pool, 완료 순서, ETA, 저장. export 내부의 이론·통계는 core 호출 | 호스트 실행기 + io 저장 / 상 / shield_checkpoint_tests |
| shield/checkpoint_store.gd:15,27,45 / controller/data_io.gd:21,146,165 · C/B | 실험·녹화 / 완전 상태·완료 행 → 파일·복원 | Variant bytes/Base64, SHA-256, 파일명·크기·버전 검증. clean_json은 비유한 float를 null로 변환 | io 버전·변환기, core 복원 검증 / 상 / shield_checkpoint_tests, precision_regression_tests |
| shield/lab_runner.gd:33,42,77,107 / controller/physics_runner.gd:28 / physics_job.gd:7 · B/C | UI tick → 물리 목표·worker 결과·표시 frame | 실험실 40 ms, 클래식 15 Hz 게시 제한. lab은 작업 중 독점, classic은 복사 후 token 검증. 좌표 Vector2/Rp는 게시 시 변환 | Godot 실행/표시 adapter + core 명령 / 상 / worker_lifecycle_tests |
| view/field_geometry.gd:23 / shield/shield_view.gd:68 · B/C | display layer·시각·영역 → 장 표본→vertices/UV | 입자와 동일한 FieldContext 시각 사용. 화면용 적분·선 밀도·색·렌더 버퍼만 뷰 소유 | 장 일괄 조회 core, 도형은 뷰 / 중 / flow_detail_tests, unified_visualization_tests |

## 적용 범위와 남는 의존성

프로젝트의 애플리케이션 스크립트 72개는 [파일별 이전 범위](evidence/module-ownership.md)에서 모두 찾을 수 있다.

| 범위 | 책임이 있는 코드 | 이 작업에서의 목적지와 이유 |
|---|---|---|
| 이번 이전 | 위 표의 설정, 물리 장·입자·측정, OFF/ON, 실험 계획·칸·통계, 이론, OMNI 정상 조건 | 동일 CLI 입력이 셀 결과까지 도달하도록 Rust 코어와 입출력 계층으로 이전 |
| 어댑터 유지 | shield_lab, lab_runner, chart, shield_view, graph_export, report_bundle, format, ui/*, view/*, result_context·result_palette·number_format | 노드·입력·표시 좌표·텍스처·화면 결과 선택·그래프/PNG. 화면에 있는 물리값 계산은 core 질의로 대체. 기존 UI를 소비자로 보존 |
| 어댑터 유지 / 호출 변경 | controller/sweep.gd:15,67,86, research_load_job, diagnostics/*, shield/reference_run.gd:43, reference_report.gd:61, validate_fidelity | 시나리오와 파일·SceneTree 구동은 호스트. sweep 및 기준 실행이 쓰는 칸·이론 결과를 같은 core에서 공급. 구형 reference_run의 JSON/bak 보존 경로도 따로 식별 |
| 후속 이전 | model/research_dataset.gd:109,123,151,165, controller/research_player.gd:50, model/matched_event.gd:20, mhd_observer_match.gd:68 | 위치/시각 보간·궤도 비교·관측 통계에는 독립 이전 가치가 있다. 현재는 Dictionary, Vector3i, PackedArray, 파일 기반 데이터셋에 의존. 첫 범위는 차폐 입자계라서 별도 데이터 계약으로 추적 |
| 어댑터 유지 / 후속 수치 분리 | model/event_mhd_case.gd:62,107, model/mhd_output.gd:20,81, controller/mhd_completion_job.gd:8, view/research_geometry_job.gd:27 | PARAM·시각/좌표·파일 해시·PostIDL 변환은 외부 입력 경계. 표시 격자 보간과 원 셀 관측기 비교는 분리. 표시 프레임 선택·색·유선/유적선은 연구 화면 경로 |
| 외부 해석기 유지 | controller/mhd_job.gd:20,35,46, mhd_package_check, native/mhd_launcher.c, tools/build-mhd.py | 호스트가 BATSRUS·PostIDL 프로세스, 취소 파일, 완료 상태를 관리. 외부 3D MHD 해석기 자체는 이 입자 모델과 다른 계산 시스템 |
| 도구 유지 | tools/의 import/extract/build/verify·보고서, tests/의 SceneTree 및 Python 검사 | 입력 자료 생산·기존 경로의 오라클·통합 검증을 담당. Rust 테스트와 배포되는 CLI의 실행 의존성에서 제외 |

연구 데이터의 `sample_fields`는 선택한 시간 프레임에서 8개 공간 이웃을 합산하고, 가중치 10⁻¹⁴ 미만을 건너뛰며 유효하지 않은 기여 셀이 있으면 빈 결과를 낸다. `observation_at`은 관측 cadence를 넘은 값을 결측 처리한다. 이 규칙을 입자 적분의 시간 보간과 합치면 기존 관측 결과가 달라진다.

## 기존 경로가 실제로 보존하는 동작

1. **주입과 퇴역.** Local boundary 초기화는 위치 x를 뽑고 종 순서(Protons, Electrons)로 속도 정규분포 3회, y 균일분포 1회를 소비한다. 행성 내부 후보도 그 다음에 걸러낸다. Solar launch는 빈 영역에서 시작한다. 매 step 생존 입자를 원래 순서대로 두고, 수명 ≥ 3×영역 길이/유입 속도면 퇴역시킨다. 주입 시도량과 실제 양의 가중치 입자 수가 다를 수 있고 ID는 기각 때도 소비된다. Both는 전자를 움직이지만 주요 통과 계수는 이온 기준이다.
2. **단일 입자.** 남은 dt, gyro 제한, 공간 길이/속도와 경계 길이로 h를 정한다. 중점에서 최대 12번 재평가하고 Boris를 적용한다. 중점과 최종 위치 z만 0으로 고정한다. h<10⁻¹⁶, 비유한 속도, 0.1c 초과, substep 한도에 대해 기존 오류/퇴역 분기를 유지한다. 행성·움직이는 위성의 최초 교차 분율을 구하고 그 지점 이전까지 probe → 노출/경계/내부 껍질 → 측정 통과를 기록한다. 동률 충돌은 행성이다. probe는 재차 정방향 통과를 셀 수 있고, 노출과 껍질은 입자별 최초 통과다.
3. **네이티브 비교.** `em.gd`와 `kernel_model.h`는 반 전기 가속→자기 회전→반 전기 가속이 대응한다. 두 코드의 쌍극자 내부장 계수는 수학적으로 같아도 곱셈·나눗셈 순서가 다르다. C는 명백한 원 밖 구간을 빠르게 제외한다. C는 입력된 사전계산 계수를 쓰므로, C 결과만으로 계수 생성·상류 조건·RNG까지 검증할 수 없다. `tools/build-native.py:4`가 원본 헤더를 문자열로 생성하고 CPU 빌드에는 FP contraction/fast-math 해제, CUDA에는 `--fmad=false` 등을 사용한다.
4. **상태와 시간.** 일반 paired step에서 OFF 실패 시 종료, ON 실패 시 OFF의 직전 checkpoint를 복원한다. 성공한 경우만 step_index 증가. 빈 영역 전파는 다음 유입 시각을 넘지 않으며 analytical_segments만 증가한다. 실험 batch는 1~64 step, 별도 주입열·시도량을 전달한다. ON fallback이면 OFF를 복원 후 단일 step으로 돌아간다. 실패 셀은 버린다. 화면 재생 debt와 측정 시간은 별개다.
5. **가중 결과와 신뢰도.** 노출량은 1 m 면외 깊이에 대한 곡선 길이×시간 적분으로 정규화한다. 표면 플럭스는 두 자오면 반원의 면적시간 2πRp×1 m×초를 쓴다. 그림자 압력 피드백은 OFF/ON 각각의 면적시간을 사용한다. 퇴역비 = 보정된 퇴역 수/(OFF+ON 통과 수). 통과 0이면 퇴역 있음→∞, 둘 다 0→0이다. 5% 초과 시 동일 seed/창을 dt/2로 최대 두 번 재실행한다. 그림자 반복은 최대 3회, 2번째부터 상대 r₀ 변화 <2%가 수렴이다.
6. **집계.** 그룹에는 행성·반경·AU·장·측정 종류·OMNI 시각·재결합·그림자·comparison 등 조건이 들어간다. 성공·신뢰·수렴한 유한값으로 계산하고, 복수 seed는 Student t, 단일 seed는 counting 근사를 쓴다. ON=0에서도 카운팅 오차를 남긴다. `eligible_minimum`은 미리보기, 오류, 신뢰 부족, seed 수를 검사한다. CI 하한이 목표 이상인 첫 **시험 모멘트**와 인접한 유효점의 **평균 로그 보간치**를 따로 반환한다. 원시 값과 표시용 값의 clipping 여부는 실제 소비자별로 검사한다.
7. **게시와 복원.** lab_runner는 물리 상태를 m→Rp로 줄여 Vector2로 게시한다. classic의 token은 세대·객체·field revision·step·녹화 세대까지 검사한다. 장 도형은 계산을 끝낸 epoch와 같은 상태 키로 묶는다. `particle_engine.snapshot()`은 batch를 풀어 놓는 부작용이 있다. Rust의 읽기 전용 표시 쿼리가 생존 순서·난수열을 변경하면 안 된다.

## 판단이 남는 지점

화면 경로에도 이전할 계산이 세 곳 있다. `shield_lab.gd:560,602`의 초기화는 `Experiment.cell_config(..., false)`를 호출한다. 여기서 Solar launch, 도달 시각 시작, 양성자, Native CPU를 지정한다. CLI의 실험실 프리셋도 이 준비 경로를 거쳐야 현재 화면과 같은 초기 조건을 얻는다.

`shield_view.gd:39,49,295`에서는 같은 epoch의 물리장을 직접 계산한다. 자기장 지도 한 장은 160×100개 위치를 조회한다. 화면에서 픽셀 중심을 행성 중심 좌표(m)로 변환해 일괄 조회하고, 코어가 돌려준 장(T)에 화면이 로그 색상을 적용하는 경계가 적합하다. 관측점의 행성·위성·IMF·전체장도 같은 장 컨텍스트를 사용한다.

`shield_lab.gd:907,955`에는 신뢰·수렴 행 선택, seed별 경계 거리의 평균과 18개 위도 bin 집계가 있다. 이 선택·집계는 구조화된 결과로 제공하고 번역·색·시리즈 이름은 화면이 정한다. 기존 화면의 번역 라벨을 그룹 키로 쓰는 경로는 같은 조건의 행이 누락되거나 합쳐지는지 전환 전에 대조해야 한다.

1차 사양은 직렬 CPU에서 입자·차폐 실험을 재현하는 것으로 정했다. 후속 결정은 연구 보간까지 같은 릴리스에 포함할지, 이전 녹화·완료 칸 파일의 장기 지원 범위, UI에 필요한 목표 지연과 연결 방식이다. 이 세 가지는 제품 선택이다. 난수 구현의 정확한 빌드 소스, 전체 fidelity 기준, 모든 backend의 장시간 차이는 별도 검증 과제다. 현재 확인된 결과와 후속 합격 조건은 [검증 계획](validation-plan.md)에 대응시켰다.
