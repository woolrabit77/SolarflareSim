# 정밀 입자 계산 가속

기본은 정밀 궤적이다. 이전의 표시 전용 GPU 유선과 별개로, 같은 Float64 Boris 적분을 실행하는 네이티브 CPU와 CUDA GPU 커널을 구현했다. `native/kernel_model.h`를 CPU 컴파일과 NVRTC CUDA 컴파일에 같이 사용한다. fast-math를 사용하지 않고 적분 세분화·유한 원천장·충돌·통과량·실패 시 되돌림을 유지한다.

## 현재 측정

| 방식 | 160표본, 30단계, 단일 엔진 |
|---|---:|
| GDScript | 2068.667 ms |
| Native CPU | 35.092 ms |
| CUDA GPU | 327.590 ms |

짧은 fixture에서 CPU는 약59배, CUDA는 약6.3배 빨랐다. RTX4060 Laptop GPU의 이 작업에서는 네이티브 CPU가 더 빨랐으므로 Auto는 CPU를 선택한다. CUDA는 명시적으로 선택한다. GDScript↔CPU/CUDA 25개 검증에서 최대 위치 차이는0 m, 속도 차이는1.86e-9 m/s였다. 장시간·모든 설정의 수렴·앱 전체 배속을 보장하지 않는다.

CPU/GPU는 순수 배치 계산을 실행하고, 방출·난수·가중 표본·쌍 분기의 상태 게시와 기록은 기존 컨트롤러가 처리한다. 커널 인스턴스별 실제 백엔드를 보존하며 실패 시 양 분기와 측정/백엔드 정보를 복원한다. GPU 할당 실패 후 작은 재할당도 처리한다.

CUDA 드라이버/NVRTC를 별도로 사용하므로 Godot Compatibility 렌더러를 유지한다. Godot RenderingDevice Compute Shader로 전환한 구현은 아니다. 배포 시 EXE 옆의3개DLL과 licenses를 유지한다.

## 화면과 계산

카메라·색·경로 밀도는 수치 계산을 바꾸지 않는다. 보이는 경로는 계산된 입자의 이력이다. 확대할 때 더 많은 실제 경로를 표시하지만 없는 궤적을 생성하지 않는다. 입자 계산을 끄면 독립적인 압력/포텐셜 안내 보기로 전환하며 정밀 상태·통계는 보류한다.

[검증 기록](VALIDATION.md), [물리 모델 제한](PHYSICS.md). 외부 3D MHD 결과 재생은 [RESEARCH_REPLAY.md](RESEARCH_REPLAY.md)의 별도 경로다.
