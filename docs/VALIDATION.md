# Current verification — 2026-10-26

## 자기 방패 위성 실험실

`docs/agents/CODEX_SHIELD_LAB_PROMPT.md`의 단일 화면, 기준 진단, 이론·통계, 자동 실험을 구현했다. 기존 미커밋 코드는 `5839d89`로 먼저 보존했다. `.runtime/`과 원 관측 자료를 수정하지 않도록 전체 회귀는 `.scratch/shield-lab/regression/` 사본에서 실행했다. 설치된 엔진·라이브러리만 사용했고 다운로드·새 외부 의존성은 없다.

**최종 상태:** 전체 43개 스크립트 실행 후 수정한 범위만 추가 확인했다. 41개는 정상 완료, 기존 렌더 전용 2개(`coupled_render_capture`, `mhd_completed_capture`)는 headless 환경에서 명시적으로 제외됐다. 새 실패 0, 최종 실행 로그의 SCRIPT ERROR 0이다. 파일별 결과는 [전체 결과표](validation/shield-regression-20261026/RESULTS.md), 구조화 결과는 [final-results.json](validation/shield-regression-20261026/final-results.json)에 있다. 최초 실행 결과와 로그는 같은 폴더에 보존했다.

| 새 범위·수정 범위 | 최종 결과 |
|---|---|
| shield_lab_tests.gd | 23 통과 / 0 실패. 실제 12 Rp 강한 칸 22.532 s, OFF 54·ON 0·η 100%. 독립 기준 진단의 가중 통과량도 유지 |
| shield_lab_ui_tests.gd | 18 통과 / 0 실패. 3개 프리셋, 이론 갱신, 30프레임 시각 증가, 입자 유지, 2칸 실험, 내보내기, 저장·복원, 최소 창 크기 |
| run_tests.gd | 72 통과 / 0 실패. 퇴역 상태 저장 변경 후에만 추가 확인 |
| native_acceleration_tests.gd | 25 통과 / 0 실패. CPU/CUDA Float64 일치·실패 되돌림 유지 |
| particle_retirement_tests.gd | 10 통과 / 0 실패 |
| 통계·seed 경계 검사 | 3 통과 / 0 실패. 부분 N/A 상태, 중복 모멘트 제거, seed 정수 범위 순환 |
| 새 화면 실제 OpenGL 렌더 | NVIDIA RTX 4060, 1500×920·1100×700 확인. 아래 4개 PNG 저장 |

이전 실행을 성공으로 덮어쓰지 않는다. 초기 UI 실행은 숫자 `%g` 표시 오류가 있어 실패했고 수정했다. 실제 칸은 처음 31.853 s, 사본의 전체 검사에서 41.188 s로 30초 기준에 실패했다. 최종 실험 전용 사전 공유·화면 이력 생략 후 22.532 s로 통과했다. 적분 간격·부분 단계·흡수·차폐 기대값은 바꾸지 않았다. 전체 검사 수집기가 `native_smoke.gd`의 정상 안내 `GPU: ... ERROR:`를 오류로 잘못 분류한 것도 로그를 대조해 바로잡았다. 실제 CUDA 비교는 정상 종료했고 위치 오차 0, 속도 오차 약 5.82×10⁻¹¹ m/s였다. 통과한 기존 범위를 전체 재실행하지 않았다.

기준 차단 진단: 행성 장 포함 OFF/ON=0/0, 제외=54/0. 제외하면 통과가 회복돼 진공 지구 쌍극자의 Störmer 차단과 일치한다. 원수치·조건은 [shield-baseline.json](validation/shield-baseline.json), 해석은 [SHIELD_LAB.md](SHIELD_LAB.md)에 기록했다. 기준 0은 N/A로 표시한다.

축소 자동 실험 예시: 쌍극자·12 Rp·조용한 태양풍, 모멘트 10²⁰ / 3×10²¹ / 3×10²² A·m², seed 2개(20261015, 20268934), tracers 40, 목표 OFF 12개, 반폭 1 Rp, 목표 η 50%의 6칸이 **10.14 s**에 완료됐다. η 평균은 각각 82.94 / 100 / 100%, seed t 95% 구간은 [42.79,123.08] / [100,100] / [100,100]%다. CI 기준 최소 시험 모멘트는 **3×10²¹ A·m²**, 평균 기준 첫 시험점은 **10²⁰ A·m²**, 같은 조건 이론값은 **1.448×10²¹ A·m²**다. 첫 점부터 평균 목표를 넘어 평균 기준값은 보간된 내부 최소가 아니다. **모든 조건에 수치 퇴역 >5% 경고가 있고 표본이 작다.** 두 seed의 ON이 모두 0일 때 t 구간 폭 0도 실제 차폐 불확실도가 없다는 뜻이 아니다. [원자료](validation/shield-experiment-example.json)와 CSV 3개·JSON을 `exports/`에 보존했다.

Windows 실행 파일도 다시 내보냈다. 기본 화면과 `-- --classic` 모두 headless 시작·종료 코드 0, 오류 0이다. 별도 경로 검사에서 기존 `res://scenes/main.tscn`으로 전환됨을 확인했다(1 통과). 실행 파일 SHA-256은 `DD9E23148D1207DE4AB7CD5C137892B13FDEBD69AE278053C56E757C5D641307`, 크기는 303,669,376 bytes다. 출처는 `validation/shield-release-startup.json`이다. 정상 설치된 Godot export template을 사용했으며 `.runtime`에 쓰지 않았다.

실제 렌더 캡처: [실시간](validation/shield-lab-main.png), [이론](validation/shield-lab-theory.png), [자동 실험](validation/shield-lab-experiment.png), [최소 창 크기](validation/shield-lab-minimum.png). 사용자 화면 조작 없이 별도 엔진 렌더로 생성해 직접 확인했다. 코드 검토의 두 축과 수정 내역은 [shield-review.md](validation/shield-review.md)에 있다.

미확인·한계: 기존 MHD 렌더 전용 2개는 이번에 다시 렌더하지 않았다. 30분 이상 대형 스윕, 영역·해상도 수렴, 실제 우주환경 차폐율은 검증하지 않았다. 시험 입자는 2D3V 지정장, 거품·그림자·충격파는 이름과 식을 명시한 이론 추정이다. 예시 최소 모멘트를 실제 위성의 요구 사양으로 해석하지 않는다.

## Earlier verification — 2026-10-21

## Retired wind-line reference fix and full headless triage — 2026-10-21

**App regression fixed.** `scripts/ui/immersive_main.gd` still assigned `view.wind_paths.initialized` after `wind_paths.gd` was retired. The SCRIPT ERROR aborted `apply_settings()` before trails/overlay were cleared, the view was reset and telemetry/status were updated. The line was removed. `capture_flow()` read the retired pressure-guide radius and line mesh, so it was deleted; `--capture-flow` now prints a retirement message and exits 2. `tools/Verify.ps1 -FlowOnly` refuses the retired rendered capture unless `-SkipRenderedCapture` is passed.

**Result.** All 41 `tests/*.gd` ran headless on Godot 4.7.2: no SCRIPT ERROR, 0 failed. `run_tests.gd` 72 passed, 0 failed. Edited originals are in `.runtime/baselines/20261021-fix/`. Logs are in `.runtime/testlogs-20261021/`.

| Test | Earlier failure | Class | Action |
|---|---|---|---|
| solar_source_tests | 5 transit/clock checks, `compact` | stale | **Not a physics-clock regression.** `Config.defaults()` now has `start_at_arrival=true`, so the fixture started at first inlet arrival. With `start_at_arrival=false` the unchanged transit, clamp, flux-clock and replay checks pass. The compact Sun strip is retired, so `ui()` now checks the single canvas. 32 passed, 0 failed. |
| native_acceleration_tests | "CUDA kernel initialized: GDScript Float64" | stale (not environment) | CUDA passed every parity fixture. The label came from the deliberate strong-field failure fixture: provenance rollback keeps the pre-step label. Initialization is now judged only on successful steps. 25 passed, 0 failed, including the benchmark. |
| continuous_view_tests | 3 checks, `map_high` | stale | Launch opens at arrival with the planet camera. Since 2026-10-17, playback keeps popups and the camera usable. The color-range spinboxes moved to the unified palette. 33 passed, 0 failed. |
| continuous_regressions | `map_low` Nil | stale | The two retired spinbox checks were replaced by a safe no-op check. 13 passed, 0 failed. |
| particle_gate_tests | `layer_checks["Particles"]`, `t==0` | stale | The popup layer switch is retired, and launch time equals arrival. The test now waits for the async worker publication. 5 passed, 0 failed. |
| precision_ui_tests | 8 categories | stale | There are now 10 categories (research and coupled added). 12 passed, 0 failed. |
| precision_regression_tests | density/zoom | stale | Density reaches the view through `unified_workspace._process` one frame later, so the test awaits a frame. 6 passed, 0 failed. |
| worker_lifecycle_tests | earliest trail point | stale | Trails intentionally keep only consecutive recent samples (≤192, ≤70 s). 5 passed, 0 failed. |
| flow_view / flow_regression / flow_detail | timeout, null wind mesh | stale | The GPU wind-line view and its separate visual clock are retired. Checks for them were removed, and the remaining controls are still tested. 11, 6 and 11 passed, 0 failed. |
| popup_keyboard_regression | `save_png` on null | environment | The headless dummy renderer has no viewport texture, so PNGs are captured only when rendering. 4 passed, 0 failed. |
| coupled_render_capture, mhd_completed_capture | hang (timeout) | environment | `frame_post_draw` never fires headless, so these explicitly skip there. They still need a rendered run. |

Earlier hangs also printed Godot engine-exit `BUG: Unreferenced static string` and RID-leak lines; none remain now that every script reaches `quit()`. Rendered/GPU captures and `Verify.ps1` rendered runs were not repeated in this pass.

## Verification — 2026-10-18

## Matched observations, particle retirement and direct 3D MHD

Each new scope stopped after its first successful run. Earlier successful full physics, CUDA, UI and research suites below were retained without rerun. Fixes discovered during this work received only their own focused regression check.

| Scope | Result | Evidence under `validation/` |
|---|---:|---|
| Absorption/age retirement, snapshot continuation and immediate trail removal |10 passed, 0 failed|particle-retirement-results.json|
| Same-event model schema, metrics and missingness |9 passed, 0 failed|matched-event-results.json|
| Actual MMS1/GAMERA assets, proper coordinates/UTC, PostIDL contract and popup |10 passed, 0 failed|coupled-integration-results.json|
| Actual solver DONE, conversion, cancellation and zero-exit abort rejection |3 passed, 0 failed|mhd-launcher-results.json|
| Newly found malformed expiry and result-write failure handling |3 passed, 0 failed|coupled-review-regression.json|
| Tampered derived-cache recovery and original-byte hash rejection |passed independent fixture|cache-audit-regression-results.json|
| MMS1 orbit, derived-current export exclusion and hash scope |4 passed, 0 failed|matched-orbit-results.json|
| Initialization versus physical progress clock |3 passed, 0 failed|mhd-progress-results.json|
| Cancellation before child creation / fast conversion guard |passed|mhd-early-cancel-results.json|
| Completed calculation preserves a changed view; explicit result opening |3 passed, 0 failed|mhd-publish-regression.json|
| Completed actual 20-minute output, units, clocks and pressure boundary |4 passed, 0 failed|mhd-completed-output-results.json|

Native captures `coupled-comparison.png` and `coupled-comparison-narrow.png` cover the new paired-event controls at 1500×920 and 1100×700. The start/cancel buttons exercised a real separate solver process (`coupled-render-results.json`). New completed-field captures `mhd-pressure-before.png` and `mhd-pressure-after.png` use the same 0–100 nT range at actual t=0 and 1200 s (`mhd-completed-render-results.json`). NVIDIA RTX 4060 Laptop OpenGL rendered these captures. These are not repeat captures of prior popup/precision scopes or whole-app performance measurements.

The default **124,000-cell, minimum 0.8 RE** BATS-R-US run completed with scientific DONE, exit 0 and 11 actual physical-time frames, after 1,200 steady iterations. Four-thread calculation plus official postprocessing took **1,131.484 s** on this PC. `mhd-pulse-diagnostics.json` records six true checks on original AMR cell data: finite values, nonnegative density/pressure outside the body, increasing actual time, upstream density pulse, an earthward dayside Bz-reversal proxy and opposite tail-lobe signs. The proxy changed 10.9→9.4 RE; it is not an observed/traced magnetopause. A trial with coarser minimum 1.6 RE cells produced NaN after second-order transition and was discarded. An earlier 12,000-cell trial was also excluded from completed science.

The same 300 steady iterations at 1 and 4 OpenMP threads produced bit-identical original-cell fields (`mhd-parallel-results.json`). The one-thread completed snapshot was reused from the time-limited attempt. No comparable one-thread wall time exists, so no speedup factor is claimed. These tests do not certify grid convergence or observational accuracy.

`mhd-display-divb.json`: central-difference display-grid `|div B| dx / |B|`, 4–20 RE, |B|>0.1 nT, valid six-neighbor stencil, N=88,968 across 11 frames, median 0.014614, p95 0.115988. This is not original AMR face divergence, Faraday/conservation residuals or grid convergence. Diagnostic metadata was appended to the saved asset afterward without changing the computed fields.

Same-event magnetic comparison uses 20 original GAMERA-cell/MMS1 FGM vector pairs, actual times and orbit. Total-field RMSE is 8.63 nT versus 42.22 nT for the app's unmatched default field; GSM Bx is better for the default field. FPI quality filtering leaves no density/velocity pairs. No all-component or full-storm improvement is claimed. See `MATCHED_EVENT_REPORT_20261018.md` for conditions and source/hash limits.

Release export and the newly identified `template` executable-path regression **passed**; records are `build/package-manifest.json` and `validation/mhd-packaged-results.json`. The real bundled calculator started and cancelled, embedded parameters and release paths were present, process exit was 0 and its log was clean. This check does not repeat the previous exported CUDA/full-app scope. The release template rejects `--path` overrides, and the external-script attempt did not produce evidence; the packaged opt-in `-- --check-mhd-package` route was used instead. No further run followed its first success. Earlier report browser inspection remains unperformed because of the URL security-policy block.

## Historical verification — 2026-10-17

## Settings-open playback and real-data report

- Changed popup behavior: `validation/popup-playback-results.json`, **14 passed, 0 failed**, first success only. The initial red check reproduced Space being ignored while settings were visible. Covers pinned controls, staged locking/live satellite controls, input focus, category placement, bounded popup geometry and observation replay.
- Review found a new native Window/GUI dispatch issue. Only that scope was checked in `validation/popup-keyboard-regression-results.json`: **4 passed, 0 failed**, first success only. Actual `Input.parse_input_event` Space down/up verifies focused playback exactly once and focused satellite checkbox without playback. Also checks advancing precise time with settings open. Previous 14 and older suites were not repeated.
- Native captures: `validation/popup-playback.png` and `popup-playback-small.png` (1100×700), running 16-tracer Local boundary fixture. These verify changed layout/interaction, not general performance or scientific fidelity. Log `.runtime/popup-keyboard.log` is clean.
- GOES real-data analysis: cached official GOES-19 7-day JSON, 10,068 original records, 9,994 after excluding 74 arcjet/unknown flags. Basic dipole+5 nT IMF envelope at 42,164 km excludes 50.4703% of measured total-field values; radius ±1% sensitivity excludes 44.9270%. It is an unmatched-forcing nominal-radius envelope diagnosis, not colocated forecast error. `validation/fidelity-audit-20261017.json` and `SIMULATOR_REAL_DATA_REPORT_20261017.md` preserve methods and provenance. Prior 55-row boundary results reused without engine rerun.
- Report app builds with the installed protected runtime. Browser visual/runtime inspection was blocked by the Codex browser URL security policy. This check is **unperformed**, distinct from the successful native Godot checks. No alternate browser or policy workaround was used.

## Previous successful scopes — 2026-10-16

## Precise acceleration and research replay

Each scope stopped after its first successful run. Previous full physics suites were not repeated.

| Scope | Result | Evidence |
|---|---:|---|
| Shared Float64 native CPU/CUDA and actual latitude accumulation |25 passed,0 failed|validation/native-acceleration-results.json|
| Grouped right settings, arrival definition, live distance, camera and latitude UI |12 passed,0 failed|validation/precision-ui-results.json|
| Backend rollback/provenance, real trajectory density and visible inlet regressions |6 passed,0 failed|validation/precision-regression-results.json|
| New research replay/data/observer/UI |26 passed,0 failed|validation/research-replay-results.json|
| Scientific input adapters, SI/rotation/fill/provenance/golden affine brick |6 passed,0 failed|validation/research-import-results.json|
| Review-discovered metadata, temporal display, camera, slice and observer regressions |7 passed,0 failed|validation/research-regression-results.json|
| AMR coarse-cell coverage and outside mask |2 passed,0 failed|validation/amr-lookup-results.json|

The new research work has41 checks across the initial distinct scopes. A later raw-source cross-check found the subset's IMF/SW interpolation flags. Four new source-quality checks passed once (validation/observation-quality-results.json): 114 source-measured rows are usable and31 source-interpolated rows are masked. Only the observation display was recaptured; successful precision/MHD suites were not repeated. Python adapter's first attempt exposed a one-cell connectivity shape issue; it passed after correction. The regression driver initially sent zoom events before layout, was corrected to await layout, and the view now also bounds zero-size fit. No successful suite was repeated routinely.

CPU/CUDA short single-engine fixture(160tracers,30steps): GDScript2068.667ms, nativeCPU35.092ms, CUDA327.590ms. Maximum position difference0m and velocity difference1.86e-9m/s. These are bounded kernel comparisons, not whole-app guarantees or long-duration convergence.

The real exported EXE passed native rendered capture on RTX4060 Laptop/OpenGL Compatibility, including an actual packaged CUDA step with only the root exported DLLs present. Evidence: precision-main/settings/satellite-controls/latitude/wide.png, research-observations/mhd/settings.png and both render-results JSON files. The runtime log has no script/engine/leak errors.

Precise paced fixture:96tracers,dt=.05s,360local seconds then120paced frames,52.90FPS,last physics job6.913ms,state publication0.368ms. The first earlier capture useddt=.2s and hit the unchanged substep safeguard near strong fields; the capture was corrected to the default .05s without relaxing gyro limits. Measurement capture:512tracers,200s,planet field disabled,dt=.05s,max_substeps8192;10OFF/6ON actual surface samples. This capture's forced synchronous warm-up is not an interactive FPS benchmark or shielding conclusion. MHD display geometry generation was187.237ms on the bundled steady case and runs off the UI thread.

Actual-data audit:55NOAA upstream propagated records gave dynamic-pressure maximum relative error2.21e-16, but prescribed-dipole pressure-boundary distance differed from Shue1998 empirical reference by median24.87%. Observational shape fidelity was explicitly not established. See OBSERVATIONAL_VALIDATION.md.

The added MHD example is real author-deposited3D SWMF output for a765ka steady paleomagnetic condition. It is not the2015OMNI event, a new live MHD solve or an artificial-satellite effect. Its conversion originally masked only27inner-boundary nodes and no covered exterior nodes; the now-general AMR fallback therefore leaves that bundled sample unchanged. Files/source metadata and the display-grid divB diagnostic do not establish modern-event fidelity or numerical convergence.

The sections below are historical records of earlier configurations and features; use README.md and RESEARCH_REPLAY.md for the current default UI and modes.

---

# Verification record — 2026-10-15

## Continuous observation and optimization — 2026-10-16

The current executable uses one continuous Sun-to-planet canvas, native popup settings/measurements, line trajectories, fixed-range GPU magnetic colors and independent live satellite fields. Review/implementation specification: `CONTINUOUS_VIEW.md`.

Each focused scope stopped at its first successful run:

- `validation/continuous-results.json`: **33 passed, 0 failed** for independent planetary/satellite fields, pressure balance, live changes preserving particles/RNG/domain/time, exact evolved-state recording/continuation, export epochs/events, optimized rollback, popup locking, nPa input and color units.
- Source review and rendered inspection then found concrete issues. Only those fixes plus the isolated particle worker were checked in `validation/continuous-regressions.json`: **14 passed, 0 failed**. This covers field-direction phase, legacy CME timing, same-time replay/export segments, worker equivalence/isolation/recording cap/stale-state rejection, range bounds, coordinates and reachable sweep cancellation.
- A second narrow review of the new worker found recording restart and display selection races, and a rolling-trace connector error. Their fixes and asynchronous sweep windows were checked in `validation/worker-lifecycle-results.json`: **5 passed, 0 failed**. The initial test driver incorrectly consumed task IDs before the runner could join them; the driver was corrected before success. This was not a production task lifecycle failure.
- The user's later particle-computation-gate request was checked separately in `validation/particle-gate-results.json`: **5 passed, 0 failed**, including frozen time/state, blocked single-step/sweep, live satellite changes while held, and synchronized resume controls.

Previously successful 72-check, solar-source 31-check and earlier UI 3-check suites were not repeated. The 33-check scope was not rerun after its success; subsequent checks were limited to discovered issues or the later user instruction.

Final native capture evidence is `continuous-view.png`, `continuous-arrival.png`, `settings-popup.png`, `continuous-wide.png`, `continuous-render-results.json` and `executable-engine.log`. The capture uses a bounded **48-tracer, dt=0.2 s** QA fixture, first advances 360 local seconds, then measures 120 normally paced observation frames with the isolated worker. The renderer is the RTX 4060 Laptop GPU using OpenGL Compatibility. The recorded paced frame rate is specific to that fixture; it is not a default-160-tracer, all-settings or scientific-convergence benchmark. Heavy physics can advance more slowly while the UI remains responsive. Field colors use GPU Float32 for display; numerical integration remains Float64 with unchanged safeguards.

No full MHD magnetic-field deformation is claimed. The faint tail and pressure-balance boundaries are explicitly labelled guides; computed external-field lines and Lorentz trajectories remain separate. Global supply is bulk timing/resampling, not whole-AU tracked particles.

Rendered inspection found and corrected UI-thread stalls, a reversed transverse sign in the illustrative Sun-to-inlet lane, overlapping boundary captions and SpinBox grid-origin rounding of satellite distance/radius. Only the affected native rendering route was repeated after those findings. The final capture passed without engine/script/leak errors and was inspected at 1500×920 and 1920×1080. Its 120-frame paced sample measured **54.4 FPS**, with last numerical worker job **65.5 ms** and main-thread state publication **0.279 ms** on the bounded fixture. These numbers distinguish screen refresh from numerical throughput; they do not claim a universal frame rate. The legacy full-suite UI assertions were adapted to the new view API and configuration-bearing snapshots for future use, but that suite was not executed again.

## Sun-origin follow-up — 2026-10-16

The reported missing Sun/source phase was addressed with visible solar-surface release, constant-speed global transport and an empty local domain until first inlet arrival. This changes boundary initialization and the measurement time origin; it is a separate update from the UI-only redesign below.

**31 focused checks passed, 0 failed.** Evidence: `validation/solar-source-results.json` and `validation/solar-source-test-output.log`. Initial script type-inference errors were corrected before the successful run. Checks include independent Earth golden transit times, exact SI distance/speed scaling, no premature local population/plasma, pause and independent transit playback, preserved RNG/dt, exact arrival clamping, handoff to real local injection/integration, zero-artificial-field paired equality, local measurement elapsed time, faster CME arrival/trailing edge/gap, old-file migration, source-domain validation, exact recording/continuation, malformed segment-counter rejection, CSV/JSON timing metadata, sweep measurement window and real native scene actions for initial/legacy/arrival views. The focused numerical/UI suite stopped immediately after its first success. The previously passed 72-check suite and three UI checks were not repeated.

The rebuilt Windows executable then rendered once with the real OpenGL renderer. `validation/interface.png` shows the initial Sun–planet screen, `validation/solar-wind-flight.png` shows the front at 52% of the quiet-wind transit, and `validation/planet-closeup.png` shows the persistent Sun strip above local view. The screenshots were inspected directly. `validation/executable-engine.log` contains no script/engine/leak errors. No additional automatic runs followed the successful capture.

The global path is an analytical bulk/front transport approximation with local Maxwellian resampling; no whole-AU particle pusher, coronal acceleration or self-consistent MHD is claimed. See `SOLAR_SOURCE.md`.

## UI/graphics update — 2026-10-16

The physics/controllers/configuration code was retained. The original 72-check suite was not repeated. The redesigned native executable was rendered and visually inspected; three newly discovered UI defects were checked in the real UI event path and passed: Space takes precedence over a focused action button, Space respects sweep ownership, and manual wind edits select the Custom preset while retaining original configuration metadata. Evidence: `validation/redesign-ui-results.json` (3 passed, 0 failed). That focused check was stopped after success. A subsequent font readability correction received only a rendering capture, without repeating either numerical or UI assertions.

Final screenshots: `validation/interface.png` (overall scientific view) and `validation/planet-closeup.png` (actual 3D planet close-up). The final renderer log is `validation/executable-engine.log`. Complete mouse-driven testing of every redesigned control is not claimed. Shader effects, surface appearance and the procedural Mercury fallback are documented in `GRAPHICS_AND_UI.md`.

The remainder of this file describes the original 72-check verification scope.

**Result: 72 automated checks passed, 0 failed.** The Windows executable also launched with the real OpenGL renderer, produced a 1500×920 viewport image and exited without errors, leaked-resource messages or engine warnings in its runtime log.

The user requested that automatic verification stop after the first successful combined run and resume only for a discovered problem. The 72-check suite was stopped after success. Visual inspection then found an incorrect wind-preset label, low-contrast section headings and cramped viewport captions. Those presentation issues were fixed, and **only the rendered executable capture was repeated**. The full 72-check suite was not repeated after those UI-only corrections.

## Evidence

- `validation/automated-results.json` — individual results, engine version and counts.
- `validation/test-output.log` — `VERIFICATION: 72 passed, 0 failed`.
- `validation/interface.png` — final rendered Windows interface, inspected directly.
- `validation/executable-engine.log` — final executable renderer startup; no errors or resource-leak warnings.
- `CODE_REVIEW.md` — separate Standards/Spec source review and resolved findings.

Build/runtime: Godot 4.7.2 stable, Windows x86-64. The captured executable used OpenGL compatibility rendering on the available NVIDIA GPU. `build/SolarWindLab.exe` embeds its project pack and runs without a separate Godot installation.

## What the automated suite exercises

Known SI dynamic/magnetic pressure values; dipole orientation, polar/equatorial ratio and inverse-cube scaling; finite source core; ideal toroidal confinement; the independently published Boris worked example; electric-only acceleration; 10000-step uniform-B energy conservation; second-order gyro-phase convergence; all eight planetary presets; distance-dependent pressure; pressure-balance scaling; CME slab arrival and trailing edge; moving GEO geometry; actual GEO/L1 measurement-domain validation; rejected invalid/non-finite inputs.

Particle transport checks include field-free displacement, suppression of spatial z displacement, weighted gate crossings, an independently known flux and energy-flux value, segment-based planetary absorption, no repeated gate counting, zero-source OFF/ON equivalence, real artificial-field deflection, gyro-angle limits, explicit extreme-field failure, full paired rollback and rejection of an excessive source batch before allocation. The default Earth configuration completes its initial ten ticks. This short stability scenario is not a long-duration convergence study.

Reproducibility checks compare same-seed full paired states, save/load lossless recording states, resume integration after restoring RNG/emission state and confirm 15 FPS replay timing at a 20 FPS render cadence. Settings, CSV/JSON field definitions, known exported values, complete metadata and two numerically executed sweep cells are checked.

UI checks instantiate the real Godot scene and use its action handlers and numeric-control signals: staged settings apply, numeric parameter changes, source-radius/field consistency, preservation of custom-source edits, single stepping, shield display selection, paused-view cache invalidation, numerical independence from visualization, recording/replay and release of compute ownership after a rejected sweep. The final image additionally confirms the corrected default preset label, readable section headings and separated captions.

## Verification boundaries

The historical suite above applies to the prescribed-field particle mode. No engineering-feasibility evaluation or planetary-protection conclusion follows from it. That mode has no self-consistent MHD, induced magnetosphere or electromagnetic-radiation attenuation. Separate official MHD execution and observed-event comparisons were added later; their evidence and narrower limits are recorded below and in `MHD_WINDOWS_BUILD.md`. The particle approximations and sampling definitions are in `PHYSICS.md`.

Not claimed: long-duration stability for every parameter combination, scientific convergence across particle count/domain/dt, cross-platform bit identity, real hardware/coil behavior, a human click-through of every control, or interactive native file-picker testing. Numerical safeguards explicitly stop configurations that exceed the supported integration budget.

## Reproducible manual scenarios

1. Open the executable, change a planet or solar-wind preset, Apply & reset, then Play. Confirm units and telemetry follow the selection. For Venus/Mars, intrinsic dipole MP/shock estimates should be N/A.
2. Pause; pan, rotate, zoom and toggle map/field layers. Grid, object positions and cached field graphics should move together. Numeric time should stay fixed.
3. Enable CME, set the source start/duration and Apply. In Solar launch the timestamp is solar-surface release; Local boundary uses inlet release. Step across its calculated local arrival; the environment and analytical pressure-balance estimate should change. The guide curves must remain labeled as estimates.
4. Record a short run, stop and save it. Use Replay and frame controls, load the saved JSON, then Continue from frame. Compare numerical outputs using the recorded configuration/seed and exact step count.
5. Set a zero artificial dipole moment. OFF and ON should agree. For a nonzero source, export both branches' local gate measurements; zero baseline must stay N/A, and negative reductions must remain negative.
6. Run a small distance×moment sweep, cancel after a completed cell and Export. The heatmap and CSV should contain only completed numerical cells and JSON should mark partial status.

Run the suite again only when a newly found issue or a relevant change justifies it: `./tools/Verify.ps1`. The narrow rendering-only path is `./tools/Verify.ps1 -RenderedOnly`.

The completed Sun-origin focused route is `./tools/Verify.ps1 -SolarOnly -CaptureSun`; it must not be repeated routinely after the success recorded above.
# 공통 결과 화면 · 2026-10-19

기존 성공한 전체 물리·CUDA·관측·MHD 검증은 반복하지 않았다. 새 범위는 첫 성공에서 중단하고, 뒤에 발견된 문제만 별도 범위로 확인했다.

- 근사 장애물선 제거 회귀: **2/2**. 계산 OFF의 수치 시각 보존과 가짜 유선 대체 제거. 최초 실패를 재현했고 UI의 다섯 번째 분류 누락을 고친 뒤 깨끗한 성공에서 중단했다. `validation/approximate-flow-regression.json`.
- 공통 결과 계약: **19/19**. 상태 보존, 레이어 지원, 같은 화면, SI 팔레트, 실제 시간별 U 경로, 게시 시각 수치/그래프와 요청 제한. 1,000 Hz 호출 1초 fixture에서 실제 새 계산 배치는 **14회**였다. 적분 dt는 바꾸지 않았다. `validation/unified-visualization-results.json`.
- 검토에서 찾은 새 회귀: **10/10**. MHD 단위 불변 색/선, 다른 행성 외형 격리, 알 수 없는 천체의 중립 표시, 그래프 상한 비클리핑, 숨긴 공간장 0샘플, 동적 자기력선 exact-epoch, 숨긴 궤적 이력. `validation/unified-review-regressions.json`.
- 추가 SI 캐시·궤적 색 회귀: **3/3**. 작은 Tesla 범위의 캐시 키 충돌과 GPU 궤적/지도 공통 식·위성 위치. `validation/unified-color-cache-regressions.json`. 앞의 성공한 10/19항목을 다시 돌리지 않았다.

후속 SI 수정에 맞게 19항목 테스트 소스의 worker 범위 기대값도 SI로 고쳤으나 해당 성공 범위를 재실행하지 않았다. 새 10/3항목이 발견된 문제를 직접 확인한다. 증거의 19항목 결과는 최초 성공 당시의 기록이다.

이 변경은 표시/계산 요청 관리의 검증이며 실제 태양풍 예측 오차 감소나 위성 차폐율 검증이 아니다. 정확도 근거와 다음 계산 계획은 `ACCURACY_IMPROVEMENT_PLAN_20261019.md`에 분리했다. 예전 HTML 보고서 브라우저 검사는 URL 보안 정책 때문에 막혀 있었고 재시도하지 않았다.

최종 Windows 배포본의 네이티브 화면은 NVIDIA RTX 4060 Laptop / GL Compatibility에서 확인했다. 1430×900 입자·MHD 화면과 1100×720 오른쪽 팝업 화면을 직접 검토했다. MHD 게시 시각과 공통 수치 시각은 모두 **600.07975104 s**였다. `body_name=null` 및 배열은 중립 표시로 처리하고 Earth로 복원했다. `validation/unified-render-results.json`, `unified-particles.png`, `unified-mhd-wide.png`, `unified-mhd-settings.png`에 보존했다. 깨끗한 종료 코드 0, 엔진/스크립트 오류 없는 첫 성공 후 캡처를 중단했다.

앞선 캡처 실패에서 제외된 진단 파일 경로, 실제 저장 시각을 정각으로 가정한 조건, 비동기 자료 로딩 대기 누락을 수정했다. Local boundary 48표본 캡처의 dt=0.2는 기존 substep 보호에 걸려 폐기했고 **더 정밀한 dt=0.05**로 80초의 실제 이력을 만들었다. 물리 보호·충돌 판정은 완화하지 않았다. 입자 화면의 FPS 표시는 캡처용 동기 사전 계산을 포함하므로 일반 재생 성능 측정으로 사용하지 않는다. 입자 화면 성공 후 MHD 재확인에서는 그 범위를 재실행하지 않았다. 전체 MHD solver·CUDA 성능 검증도 반복하지 않았다.

# 실제 사건 입력 · 2026-10-19

새 범위만 검사했고 각 범위의 깨끗한 첫 성공에서 중단했다. 이미 성공한 물리·CUDA·공통 화면·이전 MHD 전체 검증은 반복하지 않았다.

- 사건 입력/UTC 계약 **10/10**: 실제 출처 해시·26개 입력·긴 공백/품질/전파 범위 거부, 공식 파일 생성, UTC 변환·초기화 프레임 제외·입력 변조 거부. `validation/event-mhd-contract.json`.
- 원 OMNI fill/벡터 형태 **6/6**: HAPI 외 원 제품 9 계열 결측과 잘못된 벡터를 거부. `validation/event-driver-quality.json`.
- 원 AMR 관측기 비교 **8/8**: 공식 열/좌표/UTC, 독립 선형장의 60초 평균, 실제 MHD 대조 보존, 공백/위치/미완료/수치 설정 거부. `validation/event-observer-match.json`.
- 검토 후 새 회귀 **6/6**: 실패 시 과거 비교 삭제, 실제 설정·궤도 지문, 앱 실제 입력 로딩, 빠른 자료 전환과 오래된 비동기 요청 거부. `validation/event-review-regressions.json`.
- 실제 공식 관측기 형식 **3/3**: 새 완료 일정 입력 실행의 실제 출력 파싱, 잘못된 숫자의 0 오인 거부, 없는 파일/없는 해시를 같은 값으로 취급하지 않음. `validation/event-native-format.json`.
- 새 원 계산 실패·중단 통지 **2/2**: 새 관측 비교가 생성되기 전의 해석기 실패/중단에서도 이전 비교·내보내기 상태를 비움. `validation/event-failure-state.json`. 새 해석기를 실행하거나 앞의 성공한 검사를 반복하지 않았다.
- 좌표 출력 정밀도 **3/3**: 실제 공식 위치의 5자리 지수 표기 반올림 상한을 계산하고 같은 MMS 궤도는 허용, 실제 2 km 위치 차이는 거부했다. `validation/event-position-precision.json`. 실제 위치의 최대 인쇄 차이는 381.259 m여서 초기 고정 250 m 검사는 맞지 않았다. Float64 차이를 직접 계산하며 반올림 상한 외 보간/밀리초 시각 여유는 10 m, 허용 출력 정밀도 상한은 1 km다. 해석기의 실제 표본 추출 위치를 이동시킨 것이 아니다.

처음 관측기 테스트의 정확한 부동소수점 배열 비교는 의미 있는 허용 오차 비교로 고쳤다. 실제 FGM은 약 16 Hz이므로 초기 추출기의 잘못 가정한 32 Hz 최소 표본 수를 고쳤으며, 새 창 8개 모두 원 품질 0·유효 범위·공백 조건을 통과했다. 7개 창은 960개, 1개 창은 시각 경계에 따른 959개로 모든 원 표본이 유효했다. 없는 표본을 추가하지 않았다.

후속으로 추가한 실제 설정 지문·좌표 검증에 맞춰 기존 8항목의 독립 fixture 메타데이터도 보강했으나, 성공한 8항목 범위를 재실행하지 않았다. 후속 6/3항목과 실제 과학 출력의 비교 경로에서 새 조건을 확인한다.

실제 입력은 기존 CFL 0.6의 2차 정상 반복 212회에서 NaN으로 중단돼 게시하지 않았다. 더 작은 CFL 0.2만 적용한 300회 진단은 정상 종료했다. 진단은 플롯을 의도적으로 만들지 않아 launcher의 no-frame 상태는 실패였지만, 해석기 원 로그는 오류 없는 300회 완료였다. 이를 전체 사건 완료로 부르지 않는다. 같은 CFL 0.2의 전체 실측 입력·일정 입력 대조 실행은 별도의 새 과학 계산이며, 완료 여부·정확도는 `event-mhd-science.json`에 기록한다.

실측 입력 r3와 일정 입력 r3는 모두 원 해석기 종료 코드 0·SUCCESS/DONE·표시 프레임 8개로 완료했다. 같은 수치 설정·실제 MMS 궤도·60초 평균 8쌍의 총장 RMSE는 **실측 입력 7.478524 nT / 일정 입력 49.189963 nT**였다. 세 성분 벡터 RMS 오차는 8.901702 / 52.517175 nT다. 이는 이 짧은 사례의 비교이며 전체 정확도·수렴·위성 차폐율이 아니다. 보고서와 재현 경계는 `EVENT_MHD_ACCURACY_20261019.md`에 있다. 이전 GAMERA의 다른 시간 구간과 개선율로 섞지 않았다.

실제 배포본의 새 사건 화면은 GL Compatibility / RTX 4060 Laptop에서 한 번 성공했다. 실제 궤도, 첫/마지막 저장 프레임과 네 성분 비교 그림을 직접 확인했다. 공통 시각과 장 시각은 마지막 **1682329680 UTC s**로 일치한다. `event-render-results.json`과 `event-comparison-panels.png`가 증거다. 해석기 계산이나 앞선 성공 검사를 반복하지 않았다.

# 자기력선 누락·오래된 직선 경로 수정 · 2026-10-19

최초 설명만으로 MHD 화면을 먼저 확인해 낮은 선 대비를 개선했다. 실제 사용자는 이후 **시험 입자 실행 중 선 수를 바꿨을 때의 누락**이라고 명확히 설명했으며, 아래 별도 범위에서 그 버그를 재현·수정했다. 두 모드의 결과를 같은 검증으로 취급하지 않는다.

- MHD 표시 대비: 같은 물리량 색의 불투명 중심선과 밝고 어두운 테두리를 사용하고 유체 경로 위에 B를 그린다. 실제 저장 장의 선/지도 켬·끔 캡처에서 강한 차이 픽셀 21,429개, 총 구분 픽셀 42,329개였고 64개 반쪽 경로·장 시각·형상 바이트는 변하지 않았다. `mhd-line-visibility.json`, `mhd-magnetic-lines*.png`. 엔진 오류 없는 첫 성공 후 종료했다.
- 실행 중 선 수 변경: **5/5**. 실제 선 수 SpinBox 신호와 수치 worker를 사용해 GEO의 8개 진행 배치 전부에서 자기력선이 보이고 정확한 입자/지도 시각과 일치했다. 수정 전 같은 경로는 진행 중 표시·정확 시각 두 항목에 실패했다. `particle-line-playback.json`. 첫 성공 후 재실행하지 않았다.
- 새 결합/최근 경로: **8/8**. 정확히 한 dt의 동일 수치 상태·RNG·측정 보존, 숨긴 선의 추가 작업 없음, 정적 장 캐시 재사용, 실제 추적 범위를 포함한 전면·후면 갱신, 최근 연속 표본 보존, 합성 태양 연결 제거, 70초 넘은 공백의 직선 연결 제거다. `particle-display-changes.json`. 초기 비교는 시간 예산에 따라 배치 단계 수가 달라지는 fixture여서 실패했고, 비교를 정확히 한 dt로 고정했다. 수치 알고리즘이나 보호를 바꾼 것이 아니다.
- 검토에서 발견한 정지·동일 시각 캐시 전환: **3/3**. 실제 main/view 루프에서 선 수 변경 중 정지하면 독립 선 작업이 다시 시작되고, 폐기된 수치 상태는 늦게 게시하지 않으며, 같은 시각의 새 기하도 표시한다. `particle-line-pause.json`. 앞선 성공한 5/8항목을 반복하지 않았다.

입자 적분이 완료된 worker에서 필요한 정확 시각의 자기력선을 이어 계산한 후 상태와 함께 게시한다. 정적 장은 재사용하고 선을 끄면 추가 기하 작업을 하지 않는다. 동적인 고밀도 선은 계산 비용을 추가할 수 있으며, 15 FPS 화면 제한이나 15 Hz 새 수치 요청 제한을 보장 처리량/실시간 배속 달성 주장으로 읽지 않는다. 물리 dt·자이로/충돌/유한값 보호는 유지했다.

사용자 추가 요청에 따라 예전 경로는 절반씩 점을 줄여 직선으로 보존하지 않는다. 실제 최근 70초·최대 192개 연속 게시 표본만 남기고, 태양–국소 입구의 합성 연결선은 제거했다. 게시 표본 사이의 선분이 내부 적분의 모든 중간 궤도를 해상한다는 주장은 하지 않는다. MHD의 U 유체 경로는 별도 모드다.

새 배포본의 첫 네이티브 재생 확인에서는 48 tracers, dt 0.05 s, Local boundary, GEO, 200초 사전 계산 뒤 선 수 16→64→24를 바꿨다. 4개 새 배치 전부에서 선이 보이고 정확 시각이 일치했으며 두 요청 선 수도 적용됐다. 로그 오류 없이 종료 코드 0이었다. 당시 샘플의 마지막 선 생성 시간은 약 788 ms로, 일반 성능/배속 보장 수치가 아니다. 수동 화면 검토에서 캡처 순간은 아직 요청 선 수 적용 전이었고 안내도 이를 ‘현재 시각 자기력선 준비 중’으로 표현한 문제를 발견했다. 안내는 같은 시각의 이전 선 수 유지로 바꾸고, 후속 캡처는 요청 선 수가 적용된 순간만 저장하도록 좁혔다. 성공한 5/8/3 수치 검사나 MHD 캡처를 반복하지 않았다.

이후 안내/캡처 시점만의 네이티브 후속 범위도 오류 없는 종료 코드 0으로 성공했다. 4개 게시 배치 모두 표시·정확 시각이 일치하고, 64/24 선 수가 적용된 각각 **t=200.300 / 200.550 s**에서 화면을 저장했다. 직접 검토한 최종 화면에는 잘못된 준비 문구가 없으며 새 선 수가 표시된다. `particle-lines-render.json`, `particle-lines-64-running.png`, `particle-lines-24-running.png`가 최종 증거다. 이 범위의 첫 성공 후에도 추가 실행하지 않았다. 최초 수치/화면 결과는 `.runtime/particle-lines-render-initial.json`에 남겼다.

