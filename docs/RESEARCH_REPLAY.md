# 심층조사 0–2단계: 관측과 외부 MHD 재생

사용자 확정 범위는 [구현 규격](RESEARCH_IMPLEMENTATION_SPEC.md), 근거는 [심층조사](SOLAR_WIND_DEEP_RESEARCH.md)다. 입력·변환·표시를 기존 시험 입자 실험과 분리했다. 새 MHD 해석기를 실행하거나 위성 피드백을 계산하는3–4단계는 포함하지 않는다.

## 실제 자료

| 자료 | 원본과 시각 | 처리 |
|---|---|---|
| OMNI 5분 T05 subset | SWMFsoftware/SWMF_data revision `7a1c437369a600bd248bcf8846b66b286e7109c1`,2015-03-17 00:00–12:00 UTC | 145시각 중 114개 유효표본, 원자료 보간 플래그 31개 제외, SI 변환, B 성분 proper rotation, bow-shock nose 시각에 추가 지연0 |
| 3D MHD | Gong 등, Zenodo4628624 v1, `765.0/3d__mhd_2_n00100000.dat` | 2,014,345개 원 노드/1,939,456셀,65×41×21 표시 격자, 실제 U/B 선,2 Rp 내부 제외 |

MHD는 **765 ka 지자기 역전 조건의 정상상태**다. 파일의2001-03-21 명목UTC를 실제 현대 관측 사건으로 취급하지 않는다. 서로 다른 고지자기 사례를 분 단위 폭풍 시계열로 만들지 않았다. OMNI 사건과 이 MHD 결과는 서로 맞춘 검증 쌍이 아니다.

NASA 직접 CDF/CCMC 예제 접속은 로컬 TLS 연결 시간 초과였다. 관측 예제는 공식 저장소5분 보관본으로 대체했다고 표시한다. IMF/SW 플래그가 모두 1인 표본만 유효하게 사용하고, 보간 플래그 2 또는 미확인 값은 해당 시각 전체를 공백으로 둔다. 원 플래그도 변환 JSON에 보존한다. 해당 subset에는 원 CDF의 모든 품질/우주선/수신시각 정보가 없고 원 GSE 속도에서 **속력만** 공급하며 횡방향 성분을 GSM이라고 추측하지 않는다. 원 CDF importer는 제품 Logical_source, 변수단위·FILLVAL·VALIDMIN/VALIDMAX를 확인한다.

원본은 `.runtime/research-raw`에 유지한다. OMNI SHA256 `dbbc3d628595e73e2eafaf113c200af092b50baa26a6875572504df8db289119`, MHD 멤버SHA256 `dc608f9fe27ea3ad72f86f71077ee79a1209d14376bd52efcb7dd6a80e25a746`. MHD ZIP은2GB 전체 대신 실제 멤버의 범위만 내려받았으며 원 멤버 CRC32 `2d84b897`와 크기를 확인했다. 원본·변환 해시와 출처JSON을 보관한다.

GSM→로컬은 **(-X,Z,Y)**인 오른손 회전이다. 위치·U·B·J에 똑같이 적용한다. 길이m,속도m/s,자기장T,압력Pa,전류A/m²로 저장한다. 원 rho(amu/cm³)는 질량밀도에 기반한 **수소 환산 입자밀도**로 표시하며 이온/전자 온도로 해석하지 않는다. Tecplot Greek-m 전류 단위는µA/m²로 변환한다.

## 재생과 화면

오른쪽 팝업의 관측 자료·MHD에서 선택한다. 시험 입자 상태는 보존하고 작업 게시를 무효화하며 원 수치 계산은 진행하지 않는다. 복귀 시 기존 상태를 다시 보여 준다. 연구 모드의 위성 편집은 차단한다. 시점 선택·확대·이동은 연구 카메라만 조작한다.

MHD는 선택한 물리량의3D 단면과 실제 속도장/B장 유선을 표시한다. 선 적분은3D이며 화면에는 선택 평면 투영을 보여 준다. 유선은 같은 저장 시각의 방향 곡선이다. 유적선·미시 입자·방패 효과로 해석하지 않는다. 단면 밖은 결측이며 조용히 가장자리로 바꾸지 않는다. 행성/내부경계 원도 구와 단면이 교차할 때만 표시한다.

큰 단면과 경로는 배경에서 계산한다. 출처/물리량/단면이 바뀌면 이전 그림을 비우고, 시간 프레임만 바뀌면 준비된 결과를 그 저장 시각과 함께 게시한다. 재생 커서와 실제 표시 장의 시각을 구별한다. 카메라 조작은 이 작업을 다시 계산하지 않는다.

표시 격자는 원 직교BRICK의 실제 포함 셀을 찾아8꼭짓점 삼선형 보간으로 만든다. 최근접 중심 후보에서 못 찾으면 전체 셀 bounds 탐색으로 보완하고 영역 밖은 외삽하지 않는다. 이 과정은 원 AMR의 CT/divB를 보존하는 새 해석기가 아니다. 현재 표시 격자의 중앙값 `|div B|·1Rp/|B|=0.0066882`는 **표시 격자 진단값**이며 원 해석기의 과학적 합격 지표가 아니다.

가상 관측기는3D 고정점 또는 제공 궤도를 사용한다. 동적 결과는 저장 프레임별 값을, 정상장 속 이동은257개 관측기 시각의 공간 프로파일을 추출한다. 정상장의 관측기 이동 시각과 고정된 장 시각을 CSV에 별도 열로 쓴다. 궤도는 입력 시각 사이의 선형 위치 보간이며 범위 밖으로 늘리지 않는다. OFF/ON 실험이나 실제 MMS 관측을 생성한 기능이 아니다.

## 파일 규약과 가져오기

실행 중 인터넷이나 Python은 필요 없다. 개발용 변환기는 `tools/import_research_data.py`이며 `.runtime/python-libs`의numpy/scipy/cdflib를 사용한다.

- `defaults`: 공식5분 보관본과 저자 공개3D 사례를 준비한다.
- `omni-cdf --input 원본.cdf --start UTC --stop UTC --output 결과.json`: OMNI_HRO_1MIN만 지원하며 제품/단위를 확인한다. 기본 사건 날짜는2015-03-17이다.
- `mhd-tecplot --input 원본.dat --metadata 출처.json --output 결과.json`: GSM/FEPOINT/직교BRICK과 명시된14개 변수·단위만 지원한다. 다른 파일을 공용 사례 출처로 위장하지 않도록 사용자 자료는 자체 title/solver/source_url/source_revision/time_basis/limitations/credit/license를 요구한다. time_basis가UTC 또는simulation_seconds라면 time_s도 필요하다. 다른 격자/단위는 추가 어댑터가 필요하다.

재생JSON의 schema는 `solar-wind-research/1`. kind는observations/mhd, metadata는출처/해시/좌표/단위/시각/제한을 담는다. 관측rows는utc_s/valid/n_m3/speed_m_s/temperature_k/b_t. MHD는axes_m(x,y,z)와frames(time_s/valid/fields). fields는n_m3,p_pa,ux,uy,uz,bx,by,bz,jx,jy,jz이고, 평탄화 순서는x가 가장 빨리 변하는 `(z*ny+y)*nx+x`이다. 동적MHD JSON은 실제 저장 시각 순서의 여러 프레임을 받을 수 있으며 미래 장을 만들거나 시간 보간하지 않는다.

궤도JSON: coordinate=`LOCAL_SUN_MINUS_X_NORTH_PLUS_Y`,units=`SI`,time_basis=MHD와 동일,rows=[{time_s,position_m:[x,y,z]}]. 정상상태의time_s는관측기 이동 시간이다. 예제는 `assets/research/example-observer-track.json`에 있다.

가상 관측 내보내기는 앱 사용자 데이터의exports에CSV+JSON을 저장하며 상태줄에 전체 경로를 표시한다. 원 자료 JSON의 metadata에도 해시와 단위가 포함된다.

## 검증과 남는 범위

새 재생/데이터/관측/UI26개, 변환기6개, 발견 문제 회귀7개, AMR 포함 셀2개가 각각 첫 성공 후 중단됐다. 마지막 원자료 대조에서 발견한 이미 보간된 표본 플래그 문제는 별도 4개 검증과 관측 화면만 다시 확인했다. 과거 물리 검증을 재실행하지 않았다. 이 검증은 단위·좌표·품질·3D 보간·화면/수치 격리의 검증이다. 현대 지구 사건과의 일치, 새로운 MHD 해석기 수렴, 인공 방패의 kinetic 차폐 성능 합격을 뜻하지 않는다.

형식 근거: [SWMF/AMPS T05 공식 구조](https://raw.githubusercontent.com/SWMFsoftware/AMPS/65d14329b62bc07b7c92659690dc1c380bb5c198/src/interface/T05Interface.h), [Tsyganenko 입력 플래그 설명](https://geo.phys.spbu.ru/~tsyganenko/models/ta15/TA15_Model_description.pdf).

출처: [NASA OMNI 시간 기준](https://omniweb.gsfc.nasa.gov/html/omni_min_data.html), [SWMF 공식 보관본](https://github.com/SWMFsoftware/SWMF_data), [Gong 등 저자 데이터·CC BY4.0](https://doi.org/10.5281/zenodo.4628624), [원 논문](https://doi.org/10.1029/2021GL097340).
