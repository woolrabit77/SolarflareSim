# 적용한 최적화와 다음 선택지

현재 기본은 정밀 시험 입자다. 동일한 Float64 적분을 네이티브 CPU/CUDA로 옮겼으며, 짧은 단일 엔진 비교에서 CPU 약59배/CUDA 약6.3배 향상을 측정했다. 전체 앱·장시간의 보장 배속은 아니다. [측정과 구조](PRECISION_ACCELERATION.md).

| 방법 | 현재 상태 | 판단 |
|---|---|---|
| 공유 C Float64 Boris 커널 | CPU/CUDA 모두 적용 | 현재 짧은 RTX4060 작업은 CPU가 더 빨라 Auto=CPU |
| 연속 Float64 배치 | 적용 | 원 난수·방출·가중 표본·쌍 분기 되돌림 유지 |
| 물리 작업 스레드 | 적용 | 화면과 분리, 개정/세대가 바뀐 결과 게시 방지 |
| 자기장 색/지도 GPU 렌더 | 적용 | 표시만Float32, 입자 상태Float64 유지 |
| 캐시/실제 궤적 밀도 | 적용 | 카메라 확대에서 더 보여도 통계·dt 유지 |
| 외부3D MHD 단면 배경 계산 | 적용 | 출처/표시시각을 보존하고 원 해를 재계산하지 않음 |
| 고정 GPU 근사 유선 | 선택적 보기 | 정밀 계산을 끌 때만. 측정 통계·MHD로 해석하지 않음 |
| GPU 상주 입자/통계 | 후속 후보 | 매 단계pack/복사를 줄일 수 있으나 기록·가변 분할·Float64 지원/검증 필요 |
| 전역 MHD/hybrid/PIC | 조사보고서3단계 이후 | 기존 전문 코드 도입과 기준문제·격자/영역/시간 수렴 필요 |

엔진 교체는 필요하지 않았다. 네이티브 CUDA는 Godot의Compatibility와 독립적으로 실행한다. Godot RenderingDevice Compute Shader를 사용하려면Forward+/Mobile이 필요하다는 조건은 그대로이며 이번 경로는 그API를 사용하지 않는다. 실제 자체일관성은 GPU나입자수의 문제가 아니라 선택한 물리 해석기의 방정식·경계·검증 문제다.

근거: [Godot GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/gdextension_cpp_example.html), [Godot compute 조건](https://docs.godotengine.org/en/stable/tutorials/shaders/compute_shaders.html), [심층조사](SOLAR_WIND_DEEP_RESEARCH.md).
