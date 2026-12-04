# Solar Wind Lab — 자기 방패 위성 실험실

Godot 4.7 기반의 **단일 케이스 시험 입자 실험실**입니다. 태양풍 속 추적 입자가 행성 쌍극자장과 위성(자기 방패) 장을 단순 중첩한 자기장 안에서 움직이는 것을 계산하고, 위성 스위치를 켜고 끌 때의 입자 도달량을 **기록·비교·내보내기**할 수 있습니다.

주요 기능

- 위성 ON/OFF를 계산 중에 전환하고, 기록 중에는 **스케줄**(예: 끄기 300 s → 켜기 300 s 반복)로 자동 전환
- 그래프 탭의 결과 카드에 위성 효과(% 감소/증가 ± 불확도)를 바로 표시. **ON/OFF 비교 기록** 한 번으로 OFF→ON→OFF→ON 기록, **기준으로 고정**으로 파일 없이 두 기록 비교
- 82개 측정 채널(측정면 플럭스, 행성 표면 도달, 유입 비율, 근접 영역 밀도 비, 이동평균, 상대 오차), 그룹별 검색 채널 선택, 실험 목적(측정 목적)별 채널 묶음, 값·불확도·판정을 보여 주는 결과 요약
- **반복 실행**(seed를 바꿔 여러 번 실행해 평균 ± 표준편차), 기록·반복 실행 파일 비교
- CSV · JSON · PNG 내보내기(선택한 채널만 또는 모든 채널, 열 설명과 결과 요약 포함, 원자적 쓰기), 설정 저장/불러오기, 환경설정 자동 저장
- 작업대형 화면, 어두운/밝은 테마, 화면 배율, 단축키와 명령, 실행 취소/다시 실행, 도움말(F1)

![화면 전체](docs/images/screen-overview.png)

> 교육·탐색용 단순 모델입니다. 실제 우주 환경이나 실제 위성의 방호 성능을 예측하지 않습니다. 또한 행성 자기장이 켜져 있으면(기본값) 시험 입자가 행성 표면에 닿지 않으므로 **표면 도달·유입 비율 채널은 설계상 0**입니다. [모델의 한계](#모델의-한계)를 먼저 읽어 주세요.

## 내려받아 실행하기(사용자)

1. 릴리스에서 둘 중 하나를 받습니다.
   - **설치 프로그램** `SolarWindLab-<버전>-win64-setup.exe`: 현재 사용자 폴더(`%LOCALAPPDATA%\Programs\Solar Wind Lab`)에 설치하고 시작 메뉴 바로 가기를 만듭니다. 관리자 권한이 필요 없고, *설정 → 앱*에서 제거합니다(내보낸 기록과 환경설정은 남김).
   - **zip** `SolarWindLab-<버전>-win64.zip`: **쓰기 가능한 폴더**에 풀고 `SolarWindLab.exe`를 실행합니다.
2. Windows 10/11 x64, OpenGL 3.3 그래픽이 필요합니다. NVIDIA GPU는 필요 없습니다.
3. 코드 서명이 없어서 SmartScreen 경고가 나옵니다. *추가 정보 → 실행*을 누르세요. 받은 파일은 릴리스의 `.sha256`(`Get-FileHash <파일> -Algorithm SHA256`)으로, 설치·압축 해제한 파일은 `SHA256SUMS.txt`로 확인할 수 있습니다.

사용법은 [사용 설명서](docs/manual.md), CSV/JSON 구조는 [파일 형식](docs/file-formats.md), 변경 내용은 [CHANGELOG](CHANGELOG.md)에 있습니다.

## 소스에서 실행하기(개발자)

필요한 것: [Godot 4.7.x](https://godotengine.org/)(표준판, .NET 아님). `solar_wind.dll`은 저장소에 포함되어 있어 컴파일러 없이 실행됩니다.

```powershell
.\Start-SolarWindLab.cmd          # 또는 .\tools\Run.ps1
```

Godot를 찾는 순서: `-GodotPath` 인자 → 환경 변수 `GODOT_BIN` → `PATH`의 `godot4`/`godot` → `%USERPROFILE%\Downloads\Godot_v*-stable_win64.exe\*_console.exe`.

## 테스트

```powershell
.\tools\Test-Fast.ps1   # 파싱 확인, fast_tests, lab_smoke, 커널 재생, 버전 일치, 문서 HTML 생성 (약 35초)
python tools/test-kernel.py     # 커널 재생만. native/fixtures 의 저장 입출력과 비트 단위로 비교
```

기준 입출력을 다시 저장하려면 `godot --headless --path . --script res://tools/capture_kernel_fixtures.gd` 를 쓰고, 바뀐 이유를 커밋 메시지에 남기세요.

## 릴리스 빌드

필요한 것: Godot 4.7.2 **내보내기 템플릿**(편집기 → 편집기 → 내보내기 템플릿 관리), Python 3. 설치 프로그램까지 만들려면 [Inno Setup 6](https://jrsoftware.org/isinfo.php)(`winget install JRSoftware.InnoSetup`)도 필요합니다. 없으면 setup.exe 만 건너뜁니다.

```powershell
# 실행 정책(ExecutionPolicy) 때문에 막히면 아래처럼 powershell -ExecutionPolicy Bypass -File 로 실행합니다.
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build.ps1              # 테스트 → 내보내기 → build\SolarWindLab-<버전>-win64\ + .zip + SHA256SUMS.txt
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build.ps1 -SkipTests   # 테스트 생략
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build.ps1 -WithCuda    # 선택적 CUDA(NVRTC) DLL 포함(기본 배포본에는 넣지 않음)
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Build.ps1 -NoSetup     # setup.exe 를 만들지 않음
```

- 설치 프로그램(`installer/SolarWindLab.iss`)은 패키지 폴더를 그대로 담습니다. 사용자별 설치만 하고(관리자 권한·UAC 없음), 모든 버전이 같은 AppId를 써서 새 버전이 같은 위치를 갱신합니다. 빌드는 setup.exe 를 임시 폴더에 조용히 설치해 파일 해시를 `SHA256SUMS.txt`와 비교한 뒤 제거까지 확인합니다(이미 설치되어 있으면 이 검사는 건너뜀). 결과는 `build\SolarWindLab-<버전>-win64-setup.exe`와 `.sha256`입니다.

- 버전의 단일 출처는 `scripts/shield/app_info.gd`의 `VERSION`입니다. `project.godot`, `export_presets.cfg`, `CHANGELOG.md`의 버전이 어긋나면 빌드가 멈춥니다(`tools/Check-Version.ps1`).
- 빌드 식별자(`BUILD` = git 짧은 해시 + 날짜)는 작업 트리가 아니라 빌드용 임시 복사본에만 기록되므로 저장소가 더러워지지 않습니다.
- 빌드는 `tools/check-docs.py`로 문서의 채널 표·단축키 표·파일 형식이 코드와 같은지 확인합니다(아래 “문서 갱신”). 건너뛰려면 `-SkipDocCheck`.
- 사용 설명서의 HTML 판은 `tools/build-docs.py`(표준 라이브러리만 사용)가 만들어 패키지에 넣습니다.
- 패키지는 `SolarWindLab.exe`(PCK 내장)와 `solar_wind.dll`, `README.txt`, `manual.html`, `file-formats.html`, `licenses/`, `SHA256SUMS.txt`로 이루어지며 같은 내용의 zip도 만듭니다. 계산은 항상 네이티브 CPU 커널이라 NVRTC DLL(약 97 MB)은 `-WithCuda`일 때만 넣습니다.
- 앱 아이콘을 다시 만들려면 `python tools/make-icon.py`.
- 코드 서명은 설정되어 있지 않습니다.

## 문서 갱신

`docs/manual.md`와 `docs/file-formats.md`의 채널 표, 단축키 표, 상수, CSV 머리글은 코드에서 **자동 생성한 블록**(`<!-- BEGIN:이름 -->` … `<!-- END:이름 -->`)입니다. 직접 고치지 말고 코드를 바꾼 뒤 다음을 실행하세요.

```powershell
python tools/check-docs.py --update --godot <godot 콘솔 실행 파일>   # docs/generated/channels.json 과 블록을 다시 만듦
python tools/check-docs.py                                          # 검사만 (--godot 를 주면 channels.json 이 최신인지도 확인)
```

나머지 본문은 손으로 쓴 글입니다. 화면이 바뀌면 `docs/images/`의 스크린샷도 새로 찍어 바꾸세요.

## 네이티브 커널 다시 빌드

`native/bin/solar_wind.dll`은 저장소에 포함되어 있습니다. 소스(`native/*.c`, `native/*.h`)를 고쳤을 때만 다시 빌드하면 됩니다.

```powershell
python tools/prepare-native-deps.py   # .runtime/toolchain 에 zig 0.13.0 (SHA-256 검증)을 받음. NVRTC DLL은 --nvrtc (선택)
python tools/build-native.py          # native/bin/solar_wind.dll 생성
python tools/test-kernel.py           # 기존 기준값과 비트 단위로 같은지 확인 (필수)
```

CPU와 CUDA 경로가 `native/kernel_model.h`를 공유합니다. `.runtime/`은 저장소에 포함되지 않습니다.

## 저장소 구조

| 경로 | 내용 |
| --- | --- |
| `scenes/shield_lab.tscn` | 메인 씬 |
| `scripts/shield/` | 화면(`shield_lab.gd`, `shield_view.gd`), 기록기(`recorder.gd`), 스케줄(`schedule.gd`), 반복 실행(`ensemble.gd`), 환경설정(`prefs.gd`), 명령·단축키(`commands.gd`), 도움말, 테마, 그래프, `app_info.gd` |
| `scripts/physics/` | 장, 입자 엔진, 네이티브 연결 |
| `scripts/controller/`, `scripts/model/` | 시뮬레이션 진행, 파일 입출력, 설정 모델 |
| `native/` | C 커널 소스, `bin/solar_wind.dll`, GDExtension 정의, `fixtures/`(재생 검증 자료), 라이선스 |
| `assets/` | 글꼴, 아이콘, OMNI 태양풍 자료(`research/omni-event.json`) |
| `tests/` | 빠른 테스트, 화면 스모크 테스트 |
| `tools/` | 실행·빌드·테스트·문서·아이콘 스크립트 |
| `docs/` | 사용 설명서, 파일 형식 명세, 스크린샷(`images/`), 생성 자료(`generated/`), 릴리스 README 원본(`release/`) |
| `.github/workflows/` | CI |

## 모델의 한계

- 행성·위성·IMF 장을 **단순 중첩**합니다. 자기권계면(자기권 경계), 보우쇼크, 전류층, 영상 쌍극자는 없습니다.
- **2D**(z=0 단면)입니다. vz는 진행하지만 z 위치는 고정입니다.
- **시험 입자**입니다. 입자가 장에 되먹임을 주지 않고 MHD, 재결합, 대기·전리권은 계산하지 않습니다.
- 계산 영역은 유한한 열린 상자이며, 측정값은 이 상자 안의 누적 플럭스입니다. 행성 전체의 차폐율이 아닙니다.
- 입력 태양풍 자료는 `assets/research/omni-event.json`(OMNI 5분 자료 일부, 2015-03-17 사건)뿐이며 시간 순서로 재생하지 않고 한 표본을 정상 상태 조건으로 씁니다.

자세한 가정은 [사용 설명서](docs/manual.md#모델의-가정과-한계)에 있습니다.

## 라이선스

저장소 자체의 라이선스는 **아직 정해지지 않았습니다**. 의미와 제3자 구성 요소(Godot, Noto Sans KR, OMNI 자료, MinGW-w64, NVIDIA NVRTC 등)의 라이선스는 [LICENSE-NOTICE.md](LICENSE-NOTICE.md)를 보세요.
