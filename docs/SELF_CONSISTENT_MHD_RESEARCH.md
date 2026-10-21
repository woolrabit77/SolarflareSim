# 자체일관 3D MHD 연결 조사 — 2026-10-17

## 결론과 현재 확인 수준

지구 자기권을 처음부터 새로 작성하는 것보다 **공식 BATS-R-US의 지구 예제를 별도 계산기로 실행하고 Godot이 결과를 읽는 경로**가 물리 설정을 가장 적게 새로 만든다. 공식 저장소에 지구 쌍극자, 구형 내부 경계, 상류 태양풍 시계열, 자기꼬리를 포함하는 AMR 영역과 시간 의존 예제가 함께 있다. 기존 앱의 시험 입자 커널과 별도 모드로 연결해야 한다. [BATS-R-US 소스](https://github.com/SWMFsoftware/BATSRUS/tree/18794b493c1a39654fe7c7c7a068b5340b17be0a), [지구 예제](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Param/EARTH/PARAM.in.gpu)

이 문서는 공식 소스와 문서를 읽은 조사 결과다. **여기서 계산기 설치·컴파일·실행·수치검증을 수행하지 않았다.** Windows 네이티브 경로는 아래의 좁은 이식 지점까지 확인했으며, 성공한 실행으로 확정한 경로가 아니다. 실행 후 만들어질 압축·꼬리 그림 역시 같은 사건의 위성 자료와 비교하기 전에는 관측 검증을 통과한 결과로 표시할 수 없다.

## 계산기 비교

| 후보 | 공식 기능과 실제 예제 | 이 프로젝트에서 추가할 일 | 판단 |
|---|---|---|---|
| BATS-R-US | `Param/EARTH/`에 Cartesian·spherical·GPU·상류 전파 예제. 지구 GM 설정과 배경 자기장 분할이 내장됨 | Windows 빌드 어댑터, 시계열·출력 변환, 관측 비교 | 가장 먼저 시도할 경로 |
| Athena++ | C++·AMR·HLLD/HLLE·face-centered CT. 공식 `src/pgen/` 목록에는 지구 자기권 전용 문제가 확인되지 않음 | 지구 내부 경계, 저베타 처리, 배경장 처리, 태양풍 주입, 각 설정의 새 검증 | C++ 이식은 단순해도 지구 물리 설정 검증 부담이 큼 |
| MPI-AMRVAC | Fortran90·MPI, 배경장 분할과 CT/GLM/투영법. 공식 dipole 및 stellar CAK magnetosphere 예제 | 지구 외부 태양풍과 내부 경계의 별도 설정, Fortran/MPI 환경 | 내장 stellar 예제를 지구 검증 사례로 취급할 수 없음 |
| PLUTO | C, 비상대론적 MHD, CT/GLM과 배경장 분할. dipole torus 예제 확인 | 지구 태양풍·구형 내부 경계, 모든 문제 설정 검증 | 개발 후보지만 확인한 예제는 지구 자기권이 아님 |

근거: [Athena++ 고정 소스 목록](https://github.com/PrincetonUniversity/athena/tree/e47fabb7dd5efb22e1e2c7ff193148d723e3e952/src/pgen), [Athena++ 설정](https://github.com/PrincetonUniversity/athena/wiki/Configuring), [MPI-AMRVAC 소개](https://amrvac.org/), [AMRVAC 배경장·divB 설정](https://dev.amrvac.org/md_doc_2par.html), [CAK magnetosphere 예제](https://github.com/amrvac/amrvac/tree/574fc6e3f76be669bcb066fd2ea10accfa06ab90/tests/mhd/CAKwind_Magnetosphere_spherical_2D), [PLUTO 공식 매뉴얼 6.2.3](https://plutocode.ph.unito.it/userguide.pdf), [PLUTO dipole torus 예제](https://plutocode.ph.unito.it/Doxygen/Test_Problems/_m_h_d_2_torus_2init_8c.html).

## BATS-R-US에서 재사용할 설정

고정 조사 버전은 `18794b493c1a39654fe7c7c7a068b5340b17be0a`다.

- `Param/EARTH/PARAM.in`은 초기 정상상태 예제다. GSM의 꼬리 방향을 포함해 X=−224…+32 RE로 잡고 내부2.5 RE와 꼬리 영역을 나누어 세분화한다. `#TIMEACCURATE F`인 반복을 실제 경과 시간으로 재생하면 안 된다.
- `Param/EARTH/PARAM.in.gpu`는 시간 의존 예제이며 `#SOLARWINDFILE`, 외부 `vary`, 내부 `ionosphere` 경계,2단계 시간 적분, 실제 시간별 출력을 사용한다. 이름의 GPU는 입력 파일이 가진 실행 조건이며 네이티브 CPU 시험에서 방정식을 바꿀 이유가 아니다.
- `Param/EARTH/PARAM.in.spherical`과 `imf19980504.dat`도 포함된다. 제공 IMF 파일의1998-05-04 사건과 앱에 들어 있는2015-03-17 관측을 같은 사건이라고 연결하면 안 된다.
- `Makefile.test`의 `test_earth_compile/rundir/run/check`가 공식 작은 지구 실행 절차다. 파일에는 `Config.pl -e=Mhd -u=Default -ng=2 -g=10,10,10`과 지구 예제 선택, 실행, 기준 결과 비교가 명시돼 있다. CPU로 시험할 때 OpenACC를 끄고 `-nompi` 설정에 맞춰 실행해야 한다.

근거: [정상 지구 입력](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Param/EARTH/PARAM.in), [시간 의존 입력](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Param/EARTH/PARAM.in.gpu), [원 상류 시계열](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Param/EARTH/imf19980504.dat), [공식 지구 시험 절차](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Makefile.test#L2308).

### 자기장·경계·시간 계약

`#B0`는 전체장을 해석적 배경장B0와 수치적으로 진화하는B1로 나눈다. 단순히 쌍극자 모양을 늘이는 변형식을 추가하는 기능이 아니다. `#DIVB`는 소스항, 확산, 투영, CT를 선택하며 **기본 지구 예제를 자동으로 CT라고 부르면 안 된다.** 입력에서 활성화한 방법과 원 격자의 잔차를 기록해야 한다. 내부2.5 RE를 쓰면 그 안의 입자 도달·위도별 지표는 계산 영역 밖이다. `ionosphere` 경계 이름만으로 전리층 전위·전도도와의 완전한 GM–IE 결합이 입증되는 것도 아니다. 실제 구성요소와 결합 설정을 함께 남긴다. [BATS-R-US 입력 계약: TIMEACCURATE, BODY, B0, DIVB, INNERBOUNDARY](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/PARAM.XML)

`#SOLARWINDFILE`은 시각·IMF3성분·속도3성분·밀도·온도를 읽는다. 공식 파일은 GSM/GSE 표기를 제공한다. 좌표가 다른 성분을 추정해서 섞지 말고 원자료의 시각 기준과 전파 기준을 기록한다. 이미 bow-shock nose로 전파된 OMNI를 유입 경계 위치까지 옮길 때 같은 지연을 두 번 더하지 않는다. 원자료 결측을0으로 바꾸는 것도 금지한다. [태양풍 파일 형식·전파 설정](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/PARAM.XML#L1306), [L1→경계 전파 예제](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Param/EARTH/PARAM.in.L1toBC)

## Windows 네이티브 우회 경로

공식 설치는 Perl·make·Fortran·C를 사용하며 MPI 없는 직렬 실행을 지원한다. GPU 빌드는 NVHPC의 `nvfortran,nvc`와 OpenACC를 별도로 사용한다. 현재 앱의 NVRTC 기반 시험 입자 CUDA 모듈로 Fortran MHD 전체를 가속할 수는 없다. [BATS-R-US 공식 설치와 GPU 지침](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/README.md)

WSL 설치 없이 시도할 수 있는 도구는 **portable w64devkit**다. 공식 소스가 C/C++/Fortran을 빌드하고 GCC·gfortran·make·sh를 배포한다. Docker는 패키지를 만드는 환경이며 내려받은 도구를 쓰는 데 필요하지 않다. Git for Windows의 Perl·Bash가 있으면 기존 POSIX 스크립트 실행 환경으로 활용할 수 있다. [w64devkit 공식 README](https://github.com/skeeto/w64devkit), [공식 Dockerfile의 언어·배포 구성](https://github.com/skeeto/w64devkit/blob/master/Dockerfile)

조사 시점의 고정 후보:

- [w64devkit x64 v2.10.1](https://github.com/skeeto/w64devkit/releases/tag/v2.10.1), 자산 `w64devkit-x64-2.10.1.7z.exe`,67,263,552 bytes.
- GitHub 릴리스 API가 제공한 SHA256: `add1edf984ce4d473cfeb7c52e0ab38db73a855bba6c7f564d5e16648eb2896a`.
- 대안인 [WinLibs](https://winlibs.com/)도 Windows 네이티브 GCC/Fortran 계열 도구를 제공하지만 확인한 최신 x64 ZIP은 약261 MiB로 더 크다.

과학 코드의 방정식을 손대지 않고 해결할 후보 이식 지점은 다음과 같다.

1. `share/Scripts/Config.pl`은 `uname`, `/bin/pwd`, `hostname -f`를 호출하고 Linux/Darwin의 기본 컴파일러를 고른다. MinGW/MSYS를 인식하지 못해 인자 처리 전에 중단될 수 있다. 로컬 빌드 어댑터가 기존 Linux/gfortran 설정을 재사용하도록 명시적으로 연결해야 한다.
2. `share/build/Makefile.Linux.gfortran`의 `SHELL=/bin/sh`와 경로 표현을 실제 Bash 환경에 맞춰야 한다. 공백·한글 경로가 보간되는 빌드 경로에는 별도의 ASCII 작업 경로가 필요할 수 있다. 이는 시도 전의 예상 위험이며 현재 실패를 관측한 것은 아니다.
3. `share/Library/src/ModUtility_c.c`의 `mkdir(path,perm)`는 MinGW의 `_mkdir(path)`와 서명이 다르다. `_WIN32`에서 `direct.h`/`_mkdir`를 선택하는 좁은 OS 적응이 필요하다. 기존 디렉터리의EEXIST 처리 등 반환 계약을 보존한다.
4. `Config.pl`은 필요한 `share`, `util`, `srcBATL`를 추가로 가져온다. 각 저장소 버전도 함께 고정해야 한다. 선택 기능인 `srcUserExtra`는 공개 접근이 없을 수 있으며 기본 지구 예제에서 필수라고 단정하지 않는다.

근거: [share 설정 스크립트](https://github.com/SWMFsoftware/share/blob/31b0f9beea135274b4efd76a349db3159bf8dd3f/Scripts/Config.pl), [gfortran 빌드 설정](https://github.com/SWMFsoftware/share/blob/31b0f9beea135274b4efd76a349db3159bf8dd3f/build/Makefile.Linux.gfortran), [디렉터리 생성 OS 함수](https://github.com/SWMFsoftware/share/blob/31b0f9beea135274b4efd76a349db3159bf8dd3f/Library/src/ModUtility_c.c), [의존 저장소 연결](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Config.pl).

조사에서 확인한 최소 배치다. 각 이름은SWMFsoftware의 공개 저장소다.

```text
BATSRUS/             18794b493c1a39654fe7c7c7a068b5340b17be0a
  share/             31b0f9beea135274b4efd76a349db3159bf8dd3f
  util/              b7a24a6cc31a4f860f48da0d85c9485967c1aa6a
  srcBATL/           389779b1f1afd9414fea0dbbe6b5e47751e0db34
```

OS 어댑터·도구 PATH를 준비한 뒤 BATSRUS 디렉터리에서 수행할 후보 명령이다. 아직 실행을 확인한 명령이 아니다. `-default`가 MPI를 켜는 설정을 포함하므로 뒤의 `-nompi`를 유지한다.

```sh
perl Config.pl -install -compiler=gfortran -nompi
perl Config.pl -default -nompi -e=Mhd -u=Default -ng=2 -g=10,10,10
perl Config.pl -opt=Param/EARTH/PARAM.in.gpu
make BATSRUS GITINFO=NO
```

공식 small Earth 구성은 블록당10³셀, 최대600블록이다. 더 적은 블록·더 거친 해상도를 쓰는 별도 실험을 공식 기준 결과와 동일한 시험이라고 쓰지 않는다. 공식GPU 예제의 종료 시각1초는 빠른 회귀 시험용 설정이다. 자기꼬리 형성의 충분한 시간 구간인지 별도로 평가해야 한다. [Makefile.test의 지구 구성](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Makefile.test#L2321)

이 경로가 실패할 경우 Athena++도 공식 기여자가 Windows에서 WSL2를 권장한다. Zig로 C++를 컴파일할 수 있다는 사실만으로 Athena++ 지구 계산의 이식·검증이 끝난 것은 아니다. [Athena++ Windows 공식 저장소 논의](https://github.com/PrincetonUniversity/athena/discussions/520)

## Godot에 연결할 출력과 평가 항목

**제안 규약**이다. 계산기 자체의 출력과 앱의 표시용 격자를 구별한다.

- 별도 프로세스가 원 3D 결과와 체크포인트를 작업 폴더에 저장하고, 완료된 프레임만 원자적으로 목록에 추가한다. 앱은 파일명 순번을 시각으로 추정하지 않고 헤더의 실제 물리 시각을 사용한다.
- BATS-R-US `#SAVEPLOT`로 전체장ρ,U,P,B와J를 보존한다. `MHD` 그룹은 차원 단위의 primitive 변수와J3성분이며 소문자 `mhd`는 무차원이다. `tec`는 노드 보간, `tcp`는 셀 중심이므로 기존 변환기가 기대하는 노드 기반FEPOINT/BRICK 형식과 동일하다고 가정하면 안 된다. 원 AMR격자·단위·총장/섭동장 정의를 메타데이터에 남긴다. Tecplot 출력은 프로세스별 파일과 헤더를 합치는 후처리가 필요할 수 있다. 저장된 정상상태 반복과 시간 의존 프레임을 혼동하지 않는다.
- Godot은 현재 `solar-wind-research/1` 변환기와 완성된 프레임을 이용한다. 표시용 보간 결과의divB는 원 solver CT/cleaning 잔차를 대신하지 않는다.
- 실제 위성 궤도 비교에는 solver의 `#SATELLITES` 출력 또는 같은 시각·GSM 위치에서 원 AMR격자 보간을 사용한다. 관측기 궤도와 독립적인 평면 그림 비교를 점별 오차라고 부르지 않는다.

출력의 근거: [BATS-R-US 출력 문서](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/Doc/Tex/output.tex), [SAVEPLOT·SATELLITES 입력 계약](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/PARAM.XML).

입력 계약이 제시한60초 간격 노드 기반 전체3D 출력의 후보는 다음과 같다. `tec`에서는 추가Dx줄을 읽지 않는다. `idl_ascii`라면 마지막에Dx를 추가하며,−1은 원AMR 셀·양수는 후처리 균일격자를 지정한다. 출력 헤더는 실제 생성물로 확인해야 한다.

```text
#SAVEPLOT
1                       nPlotFile
3d MHD tec              StringPlot
-1                      DnSavePlot
60.0                    DtSavePlot
```

정상 초기화는 `#TIMEACCURATE F` 세션으로 수행하고, 이후 `#TIMEACCURATE T`와 관측 입력·실제 시간 간격 출력을 시작한다. 정상 초기화는 시간 의존 결과 목록에 넣지 않는다. 이 제안은 물리적 수렴 판정이나 실측 오차 감소를 대신하지 않는다.

**제안하는 진단**은 동압 상승 전후의 낮쪽 경계 위치, bow-shock 위치, 꼬리 로브의B방향·자기압, 전류층J, 총질량/에너지·유출입 예산, 원 격자divB다. 낮쪽 경계는 한 pressure threshold로 확정하지 말고, field-line topology·플라스마/전류 변화를 함께 보고 사용한 판별법과 격자 오차를 공개한다. 꼬리는 유한 계산 영역에서 길이가 잘리므로 화면 밖으로 이어진다는 이유만으로 실제 길이를 측정한 것으로 쓰지 않는다.

검증은 먼저 공식 작은 지구 기준 결과와의 일치를 한 번 확인하고, 별도 범위로 압력 변화 실험과 같은 사건·같은 위성의 자료 비교를 한다. 사용자가 요청한 대로 **각 자동검증이 한 번 성공하면 반복하지 않고 새 문제나 새 변경이 생길 때만 다시 실행**한다. 수치 기법 재현, 정상/과도 응답, 관측 오차 감소는 서로 다른 결과로 보고한다.

## 공개 소스와 재배포

BATS-R-US 고정 버전은 Apache-2.0이며 저작권과 라이선스를 패키지에 보존해야 한다. 배포할 w64devkit 자체 도구와 빌드된 실행 파일의 런타임 라이선스 범위도 구별한다. 공식 w64devkit는 빌드된 실행 파일과 함께 `COPYING.MinGW-w64-runtime.txt`를 배포하도록 안내한다. [BATS-R-US 라이선스](https://github.com/SWMFsoftware/BATSRUS/blob/18794b493c1a39654fe7c7c7a068b5340b17be0a/LICENSE.txt), [w64devkit 런타임 배포 안내](https://github.com/skeeto/w64devkit#licenses)
