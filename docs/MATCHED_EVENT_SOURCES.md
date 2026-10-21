# 2023-04-24 실제 관측·3D MHD 자료의 사건 일치

2023년 4월 24일 **10:01–10:20 UTC의 MMS1 자기장 관측과 GAMERA 원 3D 셀 자기장 20쌍**을 확보했다. 관측기 위치·실제 저장 시각·좌표를 맞췄으며 관측값으로 모델을 보정하거나 시간 지연을 맞추지 않았다. 3D 표시용으로는 같은 해석의 실제 저장 프레임 10:01·10:10·10:20 UTC를 변환했다. 이 문서는 출처와 추출 방법을 기록한다. 오차 지표는 앱의 `MatchedEvent.statistics`가 산출한다.

기존 2015-03-17 OMNI와 765 ka 정상상태 MHD의 조합을 사건 일치 검증에 사용하지 않는다. 이 자료가 새 태양풍 조건으로 전역 MHD를 재계산한 결과라는 뜻도 아니다. 외부 원 3D MHD 저장 결과의 실제 사건 비교와 재생이다.

## 확보한 원자료

| 항목 | 원본 | 시각·품질·단위 |
|---|---|---|
| 실제 자기장·궤도 | `mms1_fgm_srvy_l2_20230424_v5.399.0.cdf`, 87,063,134 bytes | MMS1 FGM L2 v5.399.0. B는 GSM/nT, definitive r은 GSM/km. Epoch는 TT2000, 위치는 별도 Epoch_state/30초. B의 flag=0 및 유효 범위만 사용 |
| 외부 실제 3D MHD | Burkholder, Zenodo10479736, 16개 MPI 분할 `*.gam.h5` | GAMERA-REMIX, 소스 HDF5에 git `4193cb7d`, SM 좌표. 원 B는 nT, U는 km/s, D는 #/cc, P는 nPa. 길이 정규화 Re=6,378,100m |
| 비교용 원 셀 | `msphere_0004_0004_0001_0001_0000_0000.gam.h5`의 Steps 1–20 | 실제 MMS1 위치를 포함하는 원 hexahedron의 셀 상수 B. 표시 격자를 거치지 않음 |
| 3D 화면 | 같은 16개 파일의 Steps 1·10·20 | actual MJD를 유지하는 3프레임. 49×33×17 표시 격자, 각 프레임 27,470점 유효·19점 내부 경계 제외 |

MMS SDC의 [파일 조회 API](https://lasp.colorado.edu/mms/sdc/public/files/api/v1/file_info/science?file=mms1_fgm_srvy_l2_20230424_v5.399.0.cdf), [실제 CDF 다운로드](https://lasp.colorado.edu/mms/sdc/public/files/api/v1/download/science?file=mms1_fgm_srvy_l2_20230424_v5.399.0.cdf), 저자의 [GAMERA 데이터 레코드·CC BY 4.0](https://doi.org/10.5281/zenodo.10479736)를 사용했다. NASA GSFC 직접 다운로드의 기존 TLS 문제와 별개로 LASP 원 서비스는 정상 응답했다.

## 이 MHD 해석의 한계

원 논문은 3D ideal MHD에 OMNI 기반 입력을 주고 REMIX와 결합한 사례임을 설명한다. 동시에 짧은 사전 조건화, IMF Bx의 회귀 근사, inner-magnetosphere ring-current 모듈 미결합 때문에 **전체 폭풍 동역학을 대표하지 않는 사건 기반 실험**이라고 명시한다. 따라서 같은 사건의 관측과 수치 비교는 가능하지만, 결과가 현대 지구 폭풍 전체를 검증하거나 앱의 인공 위성 차폐 성능을 입증하지 않는다. [Burkholder 등, 2024, 원 논문 3.1절](https://doi.org/10.1029/2024GL108311)

레코드 소개에는 10:00–15:30 UTC라고 쓰여 있지만 실제 HDF5의 Step#0은 MJD60058.333333333496, 즉 **08:00 초기조건**이다. Step#1은 10:01:00.043434 UTC이고 Step#360은 16:00까지 있다. 파일 이름이나 소개로 저장 시각을 대체하지 않았다. 선택한 actual MJD는 다음과 같다.

| Step | Actual MJD | UTC |
|---|---|---|
| 1 | 60058.41736161382 | 2023-04-24 10:01:00.043434 |
| 10 | 60058.423611583996 | 2023-04-24 10:10:00.040858 |
| 20 | 60058.43055588222 | 2023-04-24 10:20:00.028224 |

10:00 프레임을 생성하거나 초기조건을 그 시각으로 바꾸지 않았다. 소수초 단위 차이는 원 MJD에서 온다.

## 시간·좌표·공간 맞춤

각 원 저장 시각 중심 ±30초 안의 MMS FGM **벡터 성분 평균**을 비교한다. 20개 창의 19,199개 원 표본은 모두 flag=0이고 CDF 유효 범위 안이다. 19개 창은 960개, 마지막 창은 959개 표본이다. `|mean(B)|`와 `mean(|B|)`를 혼용하지 않는다. 앱의 크기 지표는 성분 평균 벡터의 크기다. 평균 창은 원 표본의 빠른 변화와 원 MHD의 저장 주기를 맞추기 위한 선택이며, 표준편차도 원 쌍에 남겼다. 관측의 TT2000을 UTC로 바꾸며 위치는 30초 definitive 궤도를 선형 보간한다. 궤도 범위 밖이나 31초를 넘는 궤도 간격은 거부한다. 품질 정의는 원 CDF의 `mms1_fgm_flag_srvy_l2`, FILLVAL, VALIDMIN/MAX 속성을 그대로 따른다. [MMS Science Data Center](https://lasp.colorado.edu/mms/sdc/public/)

MHD는 **SM**, MMS는 **GSM**이므로 동일 좌표라고 가정하지 않는다. SpacePy0.7.0의 CTrans를 각 actual UTC에 계산하고 SM→GSM 회전을 위치·B·U에 똑같이 적용한다. 이어 GSM→앱 좌표는 `(-X,Z,Y)`의 오른손 회전이다. 자기장 크기는 회전에 의해 변하지 않는다. SM의 X는 태양 방향과 같지 않으므로 태양 방향 설명도 이 차이를 고려해야 한다. [SpacePy 좌표 정의](https://spacepy.github.io/autosummary/spacepy.ctrans.html), [공식 변환 행렬 구현](https://spacepy.github.io/_modules/spacepy/ctrans.html)

원 hexahedron은 h5py 기준 vertex `(129,25,25)`와 cell `(128,24,24)` 배열이다. 원 HDF5 배열 순서는 Fortran 격자의 `(k,j,i)`이며 실제 물리 X/Y/Z 성분과 다르다. 원 8꼭짓점의 AABB로 후보를 찾은 뒤 삼선형 좌표 역변환을 풀어 local uvw가 [0,1]인지 확인한다. 20점 모두 정확히 하나의 원 셀에 포함됐다. 첫 표본의 역변환 잔차는 8.9×10⁻¹⁶Re였다. B 자체는 셀 중심 자료이므로 **해당 셀의 상수값**을 사용하며 꼭짓점 B인 것처럼 보간하지 않는다. [Kaipy 공식 원 HDF5 읽기 및 축 전치](https://github.com/JHUAPL/kaipy/blob/0028c69c52a91ff378a5798708daaba4cdfb5790/kaipy/kaiH5.py)

GAMERA의 EARTH 정규화는 Re=6,378,100m다. IGRF에 흔히 쓰는 6371.2km로 바꾸지 않았다. 저장 B는 background를 포함한 total B이므로 지구 쌍극자를 또 더하지 않는다. HDF5에는 실제 해석 git `4193cb7d`가 기록돼 있다. 공개 Kaiju writer의 total-B 출력 및 정규화 정의도 함께 확인했다. 공개 현행 writer를 원 해석의 동일한 전체 소스 체크아웃으로 주장하지 않는다. [Kaiju 정규화 상수](https://github.com/JHUAPL/kaiju/blob/220b76f6772c1ed6937b951da2e0d782cb596f10/src/base/kdefs.F90), [total-B writer](https://github.com/JHUAPL/kaiju/blob/220b76f6772c1ed6937b951da2e0d782cb596f10/src/gamera/gioH5.F90)

## 밀도·속도 및 전류밀도의 처리

같은 시각의 FPI `mms1_fpi_fast_l2_dis-moms_20230424100000_v3.4.1.cdf`도 1,994,372 bytes로 확보했다. 하지만 1,600개 표본 모두 `errorflags=64`다. 원 설명의 bit6은 high sonic Mach number(v/vth>2.5)이며 compressionloss=1이다. 엄격한 flag0 정책에서 **유효 n/U 표본은 0개**다. 이 경고를 없애거나 결측을 0으로 넣지 않았다. 관측 비교 asset은 B만 제공한다. 원 MHD의 n/U 화면은 실제 모델 값이지만 n/U 관측 일치가 검증됐다는 뜻이 아니다. [원 FPI CDF](https://lasp.colorado.edu/mms/sdc/public/files/api/v1/download/science?file=mms1_fpi_fast_l2_dis-moms_20230424100000_v3.4.1.cdf), [FPI 공식 데이터 설명·릴리스 노트](https://lasp.colorado.edu/mms/sdc/public/datasets/fpi/)

3D source의 J는 `CODE` 단위다. 불확실한 단위 변환을 피하기 위해 변환 asset의 J는 **표시 격자 B의 curl/μ0로 유도한 진단값**이다. 원 solver J·직접 관측 J와 구별해야 한다. `metadata.derived_fields`, `derived_field_method`, 프레임의 `derived_current_valid`를 보관한다. 유도 J의 invalid/edge 점에 저장한 0은 결측 자리표시다. UI에서 J를 원 MHD 출력으로 표시하면 안 되며 진단값으로 이름을 바꾸거나 이 자료에서 비활성화해야 한다.

## 해시와 다운로드 범위

| 대상 | SHA256 및 범위 |
|---|---|
| FGM CDF 전체 | `5df63869ee056b69aa1c94e837b4859ddf0e5c852cf4bd5f2441944552ef84e3` |
| FPI CDF 전체 | `7dc2ea24fdece637de5b0f0a2212fb6f9ccae79427319bb0aff7cb55a4e1cdd6` |
| 비교용 원 셀 HTTP body | `030b20c52a533980ee92ae6adf8b3469e2caf8a12b21cc3ce45ef7dce46c7a02` — 내려받은 5,456,080-byte 부분 응답 |

3D 화면용 151,104,944 bytes, 추가 비교용 5,456,080 bytes만 받았다. 원 16개 HDF5 총 22,228,596,160 bytes 전체를 받지 않았다. HTTP 206 응답의 전체 원 파일 길이·실제 범위·원 레코드 식별자·광고된 MD5·각 부분 SHA256을 보존했다. **원 전체 HDF5의 광고된 MD5 또는 전체 SHA256은 독립 검증하지 않았다.** 부분 응답 SHA256을 원 전체 해시로 표시하지 않는다. 추출은 원 파일에서 필요한 float32 B당 4 bytes와 그것을 읽는 HDF5 메타데이터만 추가로 받았다.

원본과 범위 manifest는 `.runtime/matched-event-raw`에 있다. `gamera-2023-selected/*.multipart`와 `*.ranges.json`은 실제 받은 원 바이트이며 NPZ는 그 원 HDF5로부터 만든 캐시다. `selected-index.json`은 시각·단위·파일 식별자를 보관한다. `mms1-gamera-observer-ranges.*`는 비교용 부분 바이트, `mms1-gamera-original-cell-pairs.json`은 추출 감사 기록이다.

## 산출물과 재현

- `assets/research/matched-20230424.json`: 앱의 `solar-wind-match/1` 규약, 실제 B 20쌍. 출처·범위 해시·시각·품질·원 셀·좌표 변환 포함.
- `assets/research/mhd-20230424.json`: 같은 현대 사건의 실제 3D 프레임 세 개, `solar-wind-research/1`. 표시 격자의 삼선형 보간은 시각화 기능이며 정량 관측 비교에는 사용하지 않는다.
- `tools/extract-matched-event.py`: 원 CDF와 원 hexahedron에서 비교 자료를 재생성. 오차를 맞추기 위한 lag·크기 보정 없음.
- `tools/import-gamera-selection.py`: 실제 원 셀을 포함 여부로 선택해 표시 자료 생성. 가까운 셀 중심은 후보 제안만 하며 완전 AABB 탐색 보완이 있음. 이번 표시 격자는 내부 19점을 제외한 전 점을 24개 후보 안에서 포함 셀로 찾음.

스테이징된 원 CDF·HDF5 부분 바이트·레이아웃 manifest를 유지한 상태에서 다음과 같이 재현한다. Python은 workspace `.runtime/python-libs`의 numpy/scipy/cdflib/h5py/SpacePy를 사용하며 앱 실행 시에는 이 라이브러리가 필요 없다.

```powershell
python tools/extract-matched-event.py --rebuild-selection
python tools/import-gamera-selection.py
```

두 추출기는 실행할 때마다 원 부분 HDF5의 SHA256을 검증하고 **NPZ를 원 바이트에서 반드시 다시 만든 후** 사용한다. 기존 NPZ를 그대로 신뢰하지 않으므로 오래되거나 변경된 캐시가 동일 출처 해시 아래 다른 결과를 만들 수 없다. `--rebuild-selection`은 이전 명령 호환을 위해 남겨 둔 선택지이며 생략해도 같은 원자료 재생성이 수행된다. 비교용 부분 바이트만 없으면 `--fetch-point-ranges`로 bounded Range 요청을 허용할 수 있다. 나머지 큰 원본은 자동 다운로드하지 않는다. 실제 다운로드 구간은 각 `.ranges.json`에 있어 동일 구간을 재획득할 수 있다. 과거 자동 검증을 재실행하지 않았고 이 작업에서 Godot 테스트·UI 자동 검증은 수행하지 않았다. 실제 변환은 각각 1회 성공했다. 이후 발견한 캐시 감사 연결 문제는 추출기 진입 경로를 수정했으며 기존 성공 JSON 자산은 재변환하지 않았다.

캐시 문제의 집중 확인은 작은 독립 fixture에서 1회 성공했다. 변경된 NPZ 16개가 검증한 원 바이트로 복구되고, 두 추출기 모두 캐시 사용 전에 공통 감사 경로를 거치며, 원 partial 바이트 자체의 변조는 SHA256 불일치로 거부됐다. 기록은 `.runtime/cache-audit-regression-results.json`이다. 기존 과학 자료 JSON의 재변환이나 Godot 자동 검증은 포함하지 않는다.
