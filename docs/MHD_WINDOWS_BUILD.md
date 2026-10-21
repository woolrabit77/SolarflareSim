# Windows 3D MHD 계산기

앱은 공식 BATS-R-US를 별도 프로세스로 실행한다. Godot이 압축 모양을 그려 물리 계산으로 대체하지 않는다. 해석기는 3차원 유한체적 MHD와 배경장 B0·진화하는 B1을 사용한다. 현재 기본 실행은 CPU OpenMP, 최대 4스레드다. 기존 CUDA 시험 입자 커널이 이 Fortran 해석기를 GPU로 계산하는 것은 아니다.

## 고정한 원본

| 저장소 | 커밋 |
|---|---|
| [BATSRUS](https://github.com/SWMFsoftware/BATSRUS) | `18794b493c1a39654fe7c7c7a068b5340b17be0a` |
| [share](https://github.com/SWMFsoftware/share) | `31b0f9beea135274b4efd76a349db3159bf8dd3f` |
| [util](https://github.com/SWMFsoftware/util) | `b7a24a6cc31a4f860f48da0d85c9485967c1aa6a` |
| [srcBATL](https://github.com/SWMFsoftware/srcBATL) | `389779b1f1afd9414fea0dbbe6b5e47751e0db34` |

각 저장소의 고정 커밋 ZIP을 `https://codeload.github.com/SWMFsoftware/{저장소}/zip/{커밋}`에서 받고, BATSRUS 루트 안에 `share`, `util`, `srcBATL`를 둔다. 현재 소스는 `.runtime/solvers/BATSRUS`에 보존한다. 별도의 Git 체크아웃을 주장하지 않는다.

휴대용 컴파일러는 [w64devkit 2.10.1 x64](https://github.com/skeeto/w64devkit/releases/tag/v2.10.1), `w64devkit-x64-2.10.1.7z.exe`다. 원 배포물은 67,263,552 bytes, SHA256 `add1edf984ce4d473cfeb7c52e0ab38db73a855bba6c7f564d5e16648eb2896a`. 압축을 `.runtime/toolchain/w64devkit`에 풀었다. 시스템 컴파일러·WSL을 설치하지 않는다. 빌드 스크립트 실행에는 Git for Windows의 Bash·Perl을 사용한다.

## 좁은 Windows 적응

물리 방정식·플럭스·시간 적분 구현은 변경하지 않았다.

- `share/Scripts/Config.pl`: MinGW/MSYS에서 기존 Linux/gfortran 빌드 구성을 선택한다.
- `share/Library/src/ModUtility_c.c`: Windows의 `_mkdir(path)`를 사용한다. 반환값·EEXIST 처리를 보존한다.
- GNU make용 ASCII 경로를 사용하고, 네이티브 make가 읽는 `/c/Users/` 경로를 `C:/Users/`로 바꾼다.
- MPI 없는 컴파일·링크 설정과 `ModMpiOrig` 컴파일을 직렬 gfortran으로 통일한다.
- MinGW C++ 빌드에 `_USE_MATH_DEFINES`를 지정한다.
- 공식 NOMPI에 빠진 `MPI_SCATTER`는 기존 `MPI_SIMPLE_COPY`로 한 프로세스 복사를 수행한다. 미지원 MPI-IO의 `MPI_FILE_CLOSE`가 호출되면 명시적으로 중단한다. 성공한 척하는 MPI-IO 구현을 추가하지 않았다.
- `ModOptimizeParam`은 원 `ModOptimizeParam_orig`를 유지해 정상 반복과 시간 의존 모드를 실행 중 전환한다. 입력 하나에 특화한 상수 모듈을 사용하지 않는다.
- 공식 `-openmp`를 켜고 `Mhd / Default / 10×10×10 cells per block / 2 ghost layers / double precision / NOMPI`로 빌드한다.

원 Makefile의 출력 후처리기 `PostIDL.exe`도 같은 소스로 빌드한다. 각 실행 파일 SHA256은 `native/mhd/provenance.json`과 배포본 `mhd/provenance.json`에 있다. 컴파일러는 앱과 함께 배포하지 않는다.

## 재빌드

GNU make가 공백·한글 경로를 올바르게 다루지 못하므로 소스와 컴파일러를 가리키는 **기존 ASCII junction** 두 개가 필요하다. 이 프로젝트에서는 Codex의 허용된 ASCII 작업 경로 아래 `mhd-src`, `mhd-tools`를 사용했다. junction 대상은 위의 workspace `.runtime` 경로다.

```powershell
python tools/build-mhd.py --ascii-source <ASCII경로>/mhd-src --ascii-toolchain <ASCII경로>/mhd-tools
```

도우미는 두 junction의 실제 대상을 확인한 다음 공식 설정·빌드를 수행한다. 최종 실행 파일만 `native/mhd/`로 복사한다. 이미 만들어진 실행 파일의 manifest만 기록하려면 `--record-only`를 사용한다. 재빌드는 수치 검증과 다르며 성공한 기존 검증을 자동 재실행하지 않는다.

## 실행과 파일 계약

`mhd_launcher.exe`는 Windows 숨김 프로세스로 해석기를 실행하고 작업 폴더의 `solver.log`에 기록한다. 프로세스 그룹을 묶어 취소 시 자신이 시작한 해석기를 종료한다. Fortran의 오류 중단이 OS 종료 코드 0을 반환할 수 있으므로 **정상 `BATSRUS.DONE` 파일까지 있어야** 계산 완료로 취급한다. 사용자가 중단한 실행은 완료 결과로 게시하지 않는다.

실제 계산 완료 후, 시간 이름이 붙은 헤더에만 공식 PostIDL을 실행한다. `status.json`은 원자적 이름 교체로 게시한다. Godot은 별도 작업 스레드에서 완료된 `.out`을 읽고 검증·변환·저장을 마친 뒤 화면에 전달한다. 프레임 시각은 실제 출력 헤더의 시간이며 파일명에서 추정하지 않는다.

PostIDL의 행 좌표는 원 셀 중심의 평균 또는 복제 좌표일 수 있다. 표시 격자 축은 원 헤더의 `PLOTRANGE`·`PLOTRESOLUTION`과 배열 차원으로 복원한다. 세밀한 셀은 체적으로 평균하고 거친 셀은 상수로 복제하는 **공식 후처리 결과**다. 원 AMR 격자의 수치 해상도·발산 보존 성질과 동일하다고 하지 않는다.

차원 출력 `MHD`의 Rho는 `Mp/cc`로 표시되는 양성자 환산 밀도, U는 km/s, P는 nPa, 전체 B는 nT, J는 µA/m²다. 길이 기준은 해당 실행 헤더의 `xSI`를 사용한다. GAMERA의 별도 Re=6,378,100m와 혼용하지 않는다. GSM→화면은 오른손 회전 `(-X,Z,Y)`다.

## 기본 통제 실험의 한계

`assets/research/earth-pressure-pulse.in`은 공식 지구 문제의 경계·방정식을 사용하는 탐색용 입력이다. 공식 기준 결과와 동일한 회귀 시험은 아니다.

- 124개 AMR 블록·124,000셀, 셀 폭 0.8–3.2 RE. 내부 2.5 RE 제외.
- 200회 1차 Rusanov, 이후 1,200회까지 2차 Rusanov/minmod 정상 반복. 정상 반복은 실제 물리 시간이 아니며 이것만으로 수렴이 입증되지 않는다.
- 이후 실제 0–1,200초. t=180초에 상류 양성자 환산 밀도 5→20 cm⁻³, U=400 km/s, T=100,000K, IMF Bz=−5nT 고정.
- 2단계 적분, CFL 0.6, Boris 제한 광속 0.02c. 고정 방향의 지구 쌍극자, 기본 divB 소스 처리. CT라고 부르지 않는다.
- 지표·전리권 전체 결합·위성 100km 규모 차폐·운동론적 침적·방사선량을 검증하지 않는다.

같은 날의 날짜를 입력했어도 이 통제 실험의 태양풍은 실제 GAMERA 사건 입력과 다르다. 실제 MMS 비교는 별도 공개 GAMERA 출력과 아래 실제 입력 직접 계산에서 각각 수행한다. 실행 시간은 CPU와 실행 조건에 따라 바뀌며 관측 재생 배속은 해석기 계산 속도를 높이지 않는다.

## 완료 실행과 시행 기록

2026-10-18의 `.runtime/mhd-jobs/earth-pulse-openmp-20261018`은 `BATSRUS.DONE`, 종료 코드 0, 후처리 완료 11프레임으로 정상 종료했다. 실제 시간은 0–1,200초이고 약 120초 간격의 실제 헤더 시각을 유지한다. t=180초의 별도 저장 프레임을 만들지 않았다. 이 PC에서 최대 4 OpenMP 스레드로 계산·후처리한 시간은 1,131.484초였다. `assets/research/earth-pressure-pulse.json`은 그 완료 출력의 표시 격자 변환본이다. 발산 진단 메타데이터만 이후 덧붙였으며 계산장을 다시 만들지 않았다.

원 AMR 셀 진단에서 앞쪽 Bz 반전 위치의 근사값이 10.9→9.4 RE로 이동하고 꼬리 북·남 Bx가 각각 +15.83→+24.41, −18.30→−26.92 nT로 변했다. 이는 거친 격자의 통제 실험이며 경계의 관측 정확도·수렴을 입증하지 않는다. 진단 정의와 수치는 `MATCHED_EVENT_REPORT_20261018.md` 및 `validation/mhd-pulse-diagnostics.json`에 있다.

속도를 위해 시도한 최소 1.6 RE·68,000셀 실행은 2차 기법 전환 후 NaN으로 실패해 폐기했다. 최종 기본값은 정상 완료한 최소 0.8 RE·124,000셀이다. 더 초기의 12,000셀 시험도 완료 과학 결과로 쓰지 않았다. 실패 판단이나 유한값 검사를 완화하지 않았다.

1스레드와 4스레드의 동일한 300회 정상 반복 원 셀 값은 비트 단위로 같았다. 1스레드 표본은 시간 제한이 걸린 앞선 실행의 완료 스냅샷을 재사용했다. 비교 가능한 1스레드 전체 경과 시간이 없으므로 가속 비율을 제시하지 않는다. 검증 범위는 `validation/mhd-parallel-results.json`에 있다.

원본 Apache 2.0 저작권·라이선스와 w64devkit의 `COPYING.MinGW-w64-runtime.txt`를 배포본 `licenses`에 보존한다. GAMERA 관측 사례의 CC BY 4.0 출처는 `MATCHED_EVENT_SOURCES.md`에 있다.

## 실제 사건 입력 계산

설정의 **실측 비교 · 3D 계산 → 실측 태양풍 · 2023-04-24**를 선택한다. `event-driver-20230424.json`의 상류 자료와 실제 MMS1 궤도에서 공식 `IMF.dat`, `MMS1.dat`, `PARAM.in`을 만들고 해시·원 출처·가정과 함께 작업 폴더에 보존한다. 원 BSN UTC를 유지하고 `SATELLITEXYZ=30 RE`, `TIMEDELAY=0`으로 +32 RE 경계에 평면 전파한다. GSE의 B·U는 원 시각에서 모두 GSM으로 회전한다. source RE를 6,378,000m로 해석하는 가정, 미제공 원 CDF 품질 변수, 고정 평면·프레임 근사와 1분 시간 해상도는 별도 한계다.

원 08:00–10:20 구간에는 44행의 플라스마 결측이 있어 실행하지 않는다. 실제 제공값이 연속된 09:27–09:52 UTC를 사용하며 09:27부터 계산하고, 09:40 이후를 평가한다. 정상 반복 1,200회와 동적 13분 준비는 수렴의 증거가 아니다. 지구 자기축은 60초마다 시각에 맞게 갱신한다. 기존 사건과 달리 절대 UTC의 결과를 공통 화면과 실제 궤도에 연결한다.

이 실제 입력은 기존 2차 CFL 0.6에서 정상 반복 212회에 NaN으로 실패했다. 원 로그를 보존하고 2차 CFL만 0.2로 낮춘다. 방정식·격자·수치 보호를 바꾸거나 실패 값을 보정하지 않는다. 짧은 진단의 300회 통과 뒤 전체 사건 계산을 별도로 수행한다. 이 안정화는 비용이 증가하며 수렴 연구가 아니다. 기존 동압 실험 설정은 유지한다.

관측 비교는 공식 `SATELLITE MHD date time GSM`의 약 5초 간격 원 AMR 추출이다. 실제 관측의 같은 60초 평균과 비교하며 화면 PostIDL 격자에서 재추출하지 않는다. 동일 설정의 별도 일정 입력 대조와 함께 비교한다. 실제 PARAM의 forcing 외 설정·실제 궤도·해석기 버전 지문이 같아야 이 대조에 들어간다. 계산 완료·변환 이후에도 관측 비교가 실패하면 새 정확도 지표를 만들지 않는다.
