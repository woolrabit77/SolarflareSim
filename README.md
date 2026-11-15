# Solar Wind Lab — 자기 방패 위성 실험실

Godot 4.7 기반의 단일 케이스 시험 입자 실험실입니다. 지정한 태양풍(조용함 ~ 극단, 2015-03-17 폭풍) 속에서 행성 자기장과 위성(자기 방패) 자기장 안의 입자 궤적을 계산하고, 위성 스위치를 켜고 끄며 결과를 비교하고, 데이터 기록기로 시간별 채널을 저장합니다.

## 실행

- `Start-SolarWindLab.cmd` 또는 `tools/Run.ps1` (Godot 4.7.x 필요, `tools/Find-Godot.ps1`가 경로를 찾습니다).
- 배포본은 `tools/Build.ps1`(내보내기 템플릿 필요)로 `build/SolarWindLab.exe`를 만듭니다. EXE 옆의 `solar_wind.dll`, `nvrtc64_120_0.dll`, `nvrtc-builtins64_129.dll`을 함께 두세요. CUDA는 NVIDIA 드라이버가 필요하며 없으면 네이티브 CPU 커널을 씁니다.
- 기본 씬: `scenes/shield_lab.tscn`. 코드는 `scripts/shield/`(화면·기록기), `scripts/physics/`(장·입자 엔진·네이티브 연결), `scripts/controller/simulation.gd`, `scripts/controller/data_io.gd`, `scripts/model/config.gd`에 있습니다.

## 테스트

- 빠른 루프(약 12초): `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Test-Fast.ps1` — 파싱 확인, `tests/fast_tests.gd`, `tests/lab_smoke.gd`, 네이티브 커널 재생 검사를 순서대로 실행합니다.
- 커널 재생만: `python tools/test-kernel.py` (`native/fixtures`의 저장 입출력과 비트 단위로 비교).
- 기준 입출력 다시 저장: `godot --headless --path . --script res://tools/capture_kernel_fixtures.gd`.

## 네이티브 커널 다시 빌드

`python tools/prepare-native-deps.py`로 작업 폴더용 컴파일러와 NVRTC를 준비한 뒤 `python tools/build-native.py`로 `native/bin/solar_wind.dll`을 만듭니다. CPU와 CUDA가 `native/kernel_model.h`를 공유합니다. 변경 후에는 반드시 `tools/test-kernel.py`로 기존 기준값과 일치하는지 확인하세요. 라이선스 고지는 `native/THIRD_PARTY_NOTICES.txt`와 `native/licenses/`에 있습니다.

## 모델의 한계

- 행성·위성·IMF 장을 **단순 중첩**합니다. 자기권계면(자기권 경계), 보우쇼크, 전류층, 영상 쌍극자는 모델에 없습니다.
- **2D**(z=0 단면)입니다. vz는 진행하지만 z 위치는 고정입니다. 전역 3D 보호 효과를 재현하지 못합니다.
- **시험 입자**입니다. 입자가 장에 되먹임을 주지 않으며 자체일관 MHD, 전하·전류 피드백, 재결합 동역학, 대기·전리권은 계산하지 않습니다.
- 계산 영역은 유한한 열린 상자이며 측정값은 이 상자 안의 누적 플럭스입니다. 지구 전체의 차폐율로 해석하지 마세요.
- 입력 태양풍 자료는 `assets/research/omni-event.json`(OMNI 5분 subset, 2015-03-17 사건)뿐입니다.

