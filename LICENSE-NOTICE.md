# 라이선스 고지

## 이 프로그램 자체의 라이선스: 아직 정해지지 않았습니다

이 저장소의 **자체 소스 코드, 문서, 아이콘에는 라이선스가 지정되어 있지 않습니다.** 저작권자가 라이선스를 정하지 않았기 때문에, 법적으로는 “모든 권리 보유(All rights reserved)”가 기본입니다. 즉,

- 저장소를 공개해 두었더라도 다른 사람이 복사, 수정, 재배포, 상업적 이용을 할 수 있는 권한이 **자동으로 주어지지 않습니다**(GitHub의 서비스 약관이 허용하는 열람·포크 제외).
- 저작권자는 언제든 MIT, Apache-2.0, GPL, 상용 EULA 등 원하는 라이선스를 골라 `LICENSE` 파일로 추가할 수 있습니다. 그 전까지 이 상태가 유지됩니다.
- 상용 배포를 하려면 *저작권자(소유자) 이름*과 *최종 사용자 사용 조건*을 정해야 합니다. 빌드 설정의 회사명·저작권 문구(`export_presets.cfg`의 `company_name`, `copyright`)에는 **`TODO: owner name`** 자리표시자가 들어 있으니 배포 전에 바꾸세요.

> 이 파일은 법률 자문이 아니며 라이선스를 대신 골라 주지 않습니다.

## 배포본에 포함된 제3자 구성 요소

배포 폴더의 `licenses/` 폴더에 아래 구성 요소의 라이선스 문서가 들어 있습니다.

| 구성 요소 | 어디에 쓰이나 | 라이선스 | 배포본의 문서 |
| --- | --- | --- | --- |
| Godot Engine 4.7.2 | 실행 파일(`SolarWindLab.exe`)에 들어 있는 엔진 | MIT, 그리고 엔진에 포함된 제3자 부품(FreeType, ICU, zlib 등)의 각 라이선스 | `licenses/Godot-LICENSE-and-third-party.txt` (빌드할 때 엔진에서 직접 생성) |
| Noto Sans KR(`assets/fonts/NotoSansKR.ttf`) | 화면 글꼴 | SIL Open Font License 1.1 | `licenses/OFL-NotoSansKR.txt` |
| Godot GDExtension 인터페이스 헤더(`native/gdextension_interface.h`) | 네이티브 커널 빌드 | MIT | `licenses/THIRD_PARTY_NOTICES.txt` |
| MinGW-w64 런타임(`solar_wind.dll`에 정적 포함) | zig로 빌드한 커널 DLL의 C 런타임 | ZPL 2.1 및 일부 퍼블릭 도메인/BSD/LGPL(파일별 표시) | `licenses/MinGW-w64-COPYING.txt` |
| zig 0.13.0 컴파일러 런타임(`solar_wind.dll`에 정적 포함 가능) | 커널 DLL의 컴파일러 보조 루틴 | MIT | `licenses/Zig-LICENSE.txt` |
| OMNI 5분 태양풍 자료 일부(`assets/research/omni-event.json`) | “2015-03-17” 프리셋 | 원자료: NASA GSFC/SPDF OMNIWeb. 저장소: SWMFsoftware/SWMF_data(Apache-2.0) | `licenses/SWMF-data-LICENSE.txt`, `licenses/Apache-2.0.txt` |
| NVIDIA NVRTC(`nvrtc64_120_0.dll`, `nvrtc-builtins64_129.dll`) | **선택적 CUDA 경로 전용. 기본 배포본에는 넣지 않습니다.** | NVIDIA CUDA Toolkit 최종 사용자 사용권 계약(EULA), 부속서 A의 재배포 가능 목록 | CUDA 포함 빌드(`-WithCuda`)에만 `licenses/NVIDIA-NVRTC-License.txt` |

### 확인이 필요한 항목(소유자 결정 사항)

다음은 이 저장소만으로는 확정할 수 없어서 **소유자 확인이 필요합니다.**

1. **글꼴**: 글꼴 파일 안의 이름 정보는 “Noto Sans KR”, 저작권 줄은 Adobe(예약 글꼴 이름 “Source”), 라이선스는 SIL OFL 1.1로 확인되었고 `assets/fonts/OFL.txt`와 일치합니다. 내려받은 출처(예: Google Fonts)만 기록으로 남기세요. OFL은 글꼴 단독 판매를 금지하고 저작권·라이선스 문구 동봉을 요구합니다(동봉됨).
2. **NVIDIA NVRTC**: `native/bin/License.txt`는 CUDA EULA 전문이고 부속서 A에 `nvrtc`, `nvrtc-builtins`가 재배포 가능 목록으로 있습니다. 이 앱의 실험실 화면은 CUDA를 쓰지 않으므로 기본 배포본에서 뺐습니다. CUDA 포함 배포(`-WithCuda`)를 하려면 EULA 조건(재배포 대상에 포함된 애플리케이션 내 재배포, 최종 사용자 조건 등)을 직접 검토하세요. 법적 검토는 이 저장소가 대신하지 않습니다.
3. **OMNI 자료**: OMNI는 NASA 공개 자료이지만 사용 시 출처 표기(“OMNI data from NASA GSFC/SPDF OMNIWeb”)가 관례이고, 이 저장소의 부분 집합은 SWMF_data 저장소에서 가져온 것입니다. 상업 이용 조건을 확인한 문서를 이 저장소에서 찾지 못했습니다. 자료 조건을 원 출처에서 확인하세요.
4. **zig 런타임**: `solar_wind.dll`에 zig의 compiler-rt가 정적으로 들어가는지, 그 일부가 LLVM(Apache-2.0 WITH LLVM-exception)에서 왔는지는 이 저장소의 정보만으로 확인하지 못했습니다. MIT 문서는 동봉했고, LLVM 예외가 필요한지는 확인되지 않았습니다.
5. **코드 서명 없음**: 실행 파일은 서명되지 않았습니다. 배포 시 SmartScreen 경고가 나옵니다(서명 인증서는 소유자가 마련해야 합니다).
