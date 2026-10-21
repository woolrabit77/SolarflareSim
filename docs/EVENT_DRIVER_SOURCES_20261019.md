# 2023-04-24 사건 직접 계산용 상류 관측 자료 조사

2026-10-19에 **NASA OMNI_HRO_1MIN을 제공하는 CNES/CDPP-AMDA 공식 과학 아카이브**에서 2023-04-24 07:50–10:35 UTC의 실제 JSON 응답을 확보했다. 밀도·온도·세 방향 속도·세 방향 IMF·BSN 위치가 모두 제공되지만, 목표 08:00–10:20 UTC 141행 중 **44행은 밀도·온도·속도 결측**이다. 이 원자료만으로 공백 없는 사건 입력을 만들었다고 할 수 없다. 후속 OMNI_HRO2_1MIN도 조사했으나 같은 구간 86행이 불완전했다. 두 제품을 섞거나 결측을 보간해 측정값처럼 저장하지 않았다.

이 조사에서는 **관측 자료 다운로드·내용 확인만 수행했다. MHD 해석기, 자동 테스트, 기존 성공 검증은 실행하지 않았다.** 신뢰할 수 있는 입력을 확보하는 것은 기존 통제 실험과 실제 사건 사이의 차이를 줄이기 위한 준비이며, 아직 계산 오차 개선율을 산출한 결과가 아니다.

구현팀은 이에 따라 **결측이 없는 09:27–09:52 UTC의 연속 26행을 첫 실측 구동 사례로 선택**했다. 기존 10:01–10:20 MMS/GAMERA 비교 구간은 원 입력 공백을 숨기지 않고 실행 대상으로부터 제외한다. 짧은 동적 사전 조건화와 같은 모델 가정은 별도로 표시하며, 기존 10시 GAMERA 통계 대비 정확도 향상률을 주장하지 않는다.

## 원 출처와 확보 경로

NASA의 [OMNI_HRO_1MIN 제품](https://cdaweb.gsfc.nasa.gov/cgi-bin/eval2.cgi?dataset=OMNI_HRO_1MIN&index=sp_phys)은 여러 관측기 태양풍을 지구 앞 **bow-shock nose(BSN)**로 시간 이동한 1분 평균 자료다. [NASA 데이터 DOI·SPASE](https://hpde.io/NASA/NumericalData/OMNI/HighResolutionObservations/Version1/PT1M)는 10.48322/45bb-8792이며, [공식 2023년 CDF 목록](https://cdaweb.gsfc.nasa.gov/pub/data/omni/omni_cdaweb/hro_1min/2023/)에 `omni_hro_1min_20230401_v01.cdf` 약 8.4MB가 있다. 로컬에서 이 CDF의 Python HTTPS 요청은 TLS handshake timeout, Windows curl IPv4 요청도 접속 timeout으로 실패했다. 원 CDF를 받았거나 해시를 확인했다고 기록하지 않는다.

대신 [CNES/CDPP-AMDA SPASE 제품 설명](https://spase-metadata.org/CNES/NumericalData/CDPP-AMDA/OMNI/omni-1min-all.html)은 `ProviderName=CDAWeb`, `ProviderResourceName=OMNI_HRO_1MIN`, 공식 HAPI 제품키 `omni-1min-all`을 명시한다. 이 자료는 임의의 T05 입력 미러가 아니다. 원 CDF의 완전한 복사본도 아니며 아래에 명시한 제공 필드만 가진 과학 아카이브 응답이다.

- [실제 HAPI 필드·단위·fill 메타데이터](https://amda.irap.omp.eu/service/hapi/info?id=omni-1min-all)
- [실제 원 JSON 요청: 07:50–10:35 UTC](https://amda.irap.omp.eu/service/hapi/data?id=omni-1min-all&time.min=2023-04-24T07%3A50%3A00Z&time.max=2023-04-24T10%3A35%3A00Z&format=json)
- [SPASE 원 JSON](https://spase-metadata.org/CNES/NumericalData/CDPP-AMDA/OMNI/omni-1min-all.json)

저장 위치는 `.runtime/event-driver-20230424/`다. 원 응답은 수정하지 않았다. `source-manifest.json`에는 각 URL, 실제 받은 byte 수, SHA256, 필드별 유효 행 수·범위, 결측 구간을 기록했다. 전체 GAMERA HDF5 22GB는 내려받지 않았다.

## 실제 응답 형식과 단위

JSON 최상위는 **행 배열**이다. 행 안의 벡터는 3원소 배열이며, 아래 순서는 내려받은 `/info`와 일치한다. 변환기에서 평탄한 CSV 열 번호를 중첩 JSON에 그대로 적용하면 안 된다.

| 행 위치 | HAPI 이름 | 의미·단위 |
|---|---|---|
| 0 | `Time` | UTC 문자열, 원 BSN 시각 |
| 1 | `omni1_imf_mag` | 자기장 크기 보조값, nT |
| 2 | `omni1_imf` | **GSE** Bx, By, Bz, nT |
| 3 | `omni1_sw_n` | 양성자 수밀도, cm⁻³ |
| 4 | `omni1_sw_t` | 양성자 온도, K |
| 5 | `omni1_sw_v` | 속력 보조값, km/s |
| 6 | `omni1_sw_vgse` | **GSE** Ux, Uy, Uz, km/s |
| 7 | `omni1_sw_pdyn` | 동압 보조값, nPa; 열압력 입력으로 사용하지 않음 |
| 8 | `omni1_bsn` | **GSE** BSN x, y, z, RE |

실제 `/info`는 수치 필드 fill을 `-1e31`로 선언한다. SPASE 정적 페이지의 9999.9류 원 제품 fill과 다르므로 **받은 HAPI 메타데이터의 fill을 우선 검사**하고, 원 제품의 9 계열 fill도 방어적으로 거부해야 한다. 입력값을 0으로 바꾸지 않는다. n·T 양수, 유한한 벡터, Ux<0, 필요한 BSN 위치 존재 여부도 확인한다. 다만 이 물리적 유효성 확인이 원 관측기 품질 판정을 대신하지는 않는다. [실제 HAPI 메타데이터](https://amda.irap.omp.eu/service/hapi/info?id=omni-1min-all), [공식 매개변수 설명](https://omniweb.gsfc.nasa.gov/html/omni_min_data.html)

현재 확보된 HAPI에는 원 CDF의 `IMF`, `PLS`, `IMF_PTS`, `PLS_PTS`, `percent_interp`, `Timeshift`, `RMS_Timeshift`, `RMS_phase`, `Time_btwn_obs`, FILLVAL/VALIDMIN/MAX 속성 전체가 없다. 따라서 `quality=0`이나 “원 관측 품질검사를 모두 통과”라는 표기를 생성하면 안 된다. NASA 설명의 `percent_interp`는 **위상면 법선 보간 비율**이며 모든 물리량 자체의 보간 비율이라는 뜻도 아니다. 향후 원 CDF가 확보되면 이 부가 정보를 보존하고 HAPI와 같은 구간을 대조해야 한다. [NASA CDF 변수 설명](https://cdaweb.gsfc.nasa.gov/misc/NotesO.html#OMNI_HRO_1MIN)

SI 변환은 n×10⁶ m⁻³, U×10³ m/s, B×10⁻⁹ T다. 온도는 K를 유지한다. 수밀도와 질량밀도, 동압과 열압력은 구별한다. 전자 온도 또는 He 성분이 없는 단일 유체 열압력·질량밀도 구성은 별도 모델 가정으로 남겨야 한다.

## 선택 구간에서 실제로 확인한 값과 공백

07:50–10:35 요청의 실제 응답은 **166행**이며 첫 시각 07:50:00, 마지막 시각 10:35:00이다. 일반 HAPI의 종료시각 관례를 가정하지 말고 이 원 응답의 실제 시각을 검사해 선택한다. 08:00–10:20을 양끝 포함하면 141행이다. 아래 범위는 유효한 원 필드만으로 계산한 **GSE 입력 범위**이며, MHD 결과나 관측 오차가 아니다.

| 필드 | 유효 행 | 최솟값–최댓값 |
|---|---:|---:|
| Bx | 141 | −1.00–9.59 nT |
| By | 141 | −31.31–−26.53 nT |
| Bz | 141 | −14.29–2.86 nT |
| n | 97 | 0.78–3.23 cm⁻³ |
| T | 97 | 12,199–38,207 K |
| Ux | 97 | −568.3–−466.3 km/s |
| Uy | 97 | −9.6–44.8 km/s |
| Uz | 97 | −165.2–−43.3 km/s |
| BSN x | 141 | 18.61–30.00 RE |

밀도·온도·속도에 공통으로 결측인 BSN 원시각 구간은 다음과 같다. 각 구간의 양끝은 결측 행의 시각이고, 다음 유효 행까지 선형으로 이었다는 뜻이 아니다.

| 원 UTC | 결측 행 수 |
|---|---:|
| 08:03–08:06 | 4 |
| 08:11–08:12 | 2 |
| 08:21–08:24 | 4 |
| 08:35–08:36 | 2 |
| 08:42–08:43 | 2 |
| 08:46–08:47 | 2 |
| 08:58–08:59 | 2 |
| 09:04–09:05 | 2 |
| 09:08–09:11 | 4 |
| 09:25–09:26 | 2 |
| 09:53–09:58 | 6 |
| 10:00–10:04 | 5 |
| 10:06–10:09 | 4 |
| 10:18–10:20 | 3 |

08:00 첫 원행은 n=1.17 cm⁻³, T=30,628 K, U_GSE=(−512.1,14.2,−43.3) km/s, B_GSE=(8.46,−28.44,−9.03) nT, BSN_GSE=(30,−2,0) RE다. 10:20에는 B와 BSN만 있고 n/T/U는 결측이다. 한 행을 정상적으로 읽었다고 2시간 20분 전체를 연속 실측 입력으로 취급하면 안 된다.

대안 `omni-1min-v2`는 [CDAWeb OMNI_HRO2_1MIN](https://spase-metadata.org/CNES/NumericalData/CDPP-AMDA/OMNI/omni-1min-v2.html)을 제공한다. NASA는 이 제품이 Wind SWE definitive plasma를 사용하며 일반 HRO와 차이·공백이 있을 수 있음을 설명한다. 실제 같은 구간은 유효 55행/결측 86행이었다. 서로 다른 두 제품을 자동 교차 채움하지 않았다. [NASA HRO2 설명](https://cdaweb.gsfc.nasa.gov/misc/NotesO.html#OMNI_HRO2_1MIN)

## 시각·좌표·경계 전파 규약

NASA의 현재 변수 설명은 HRO 시각을 **평균 구간의 시작**으로 명시한다. 받지 않은 원 CDF의 BIN_LOCATION 속성을 읽었다고 주장하지 않으며, 30초 중간시각을 임의로 더하지 않는다. 원 BSN 시각 문자열과 Unix UTC를 모두 보존한다. OMNI에는 L1→BSN 시간이 이미 반영돼 있으므로 **L1 지연을 한 번 더 적용하지 않는다.** [NASA 현재 CDF 설명](https://cdaweb.gsfc.nasa.gov/misc/NotesO.html#OMNI_HRO_1MIN), [OMNI 시각 이동 원리](https://omniweb.gsfc.nasa.gov/html/omni_min_data.html)

이 HAPI는 B와 U가 모두 GSE다. NASA 원 CDF를 나중에 사용할 때 Bx_GSE, By_GSM, Bz_GSM과 GSE Uxyz를 섞어 한 좌표로 간주하면 안 된다. 사건 시간마다 GSE→GSM 회전을 계산하고, 원 좌표와 변환 시각·행렬·라이브러리 버전을 보존해야 한다. 모델 경계의 새 시각으로 전파할 때는 원 GSE 벡터와 실제 공간 벡터의 프레임 운반 규약을 명시한다. [SpacePy 공식 좌표 변환](https://spacepy.github.io/autosummary/spacepy.ctrans.html)

단순한 +X 법선의 동결 위상면을 가정하면 +32 RE 경계시각의 후보는 다음과 같다. Ux<0이므로 BSN보다 앞당겨진다.

```
t_boundary = t_BSN + (32 RE − BSN_x RE) / Ux
```

이 식은 **새로운 전파 가정**이며 원 관측값 자체가 아니다. 원 BSN 위치, 원 시각, 원 Ux, 사용한 RE, 경계 위치, 계산한 시간 이동을 함께 보존해야 한다. 외부에서 이미 전파한 파일을 solver에 넣는다면 solver의 관측 위치를 +32 RE로 지정하고 추가 시간 이동을 0으로 하여 이중 전파를 방지하는 구성이 필요하다. 정확한 키·적용 방식은 고정 버전 BATS-R-US 원 소스에서 확인한 뒤 사용해야 한다.

실제 자료에서는 더 큰 문제가 드러났다. RE=6371.2 km로 위 식을 적용하면 원 09:16→09:17 두 유효 행의 **경계 도달 순서가 약 −30.75초로 역전**한다. 변하는 BSN 위치와 속도를 독립적인 평면으로 처리한 결과다. 이를 단순 정렬·중복 제거로 감추거나 매끄러운 측정 시계열처럼 만들면 안 된다. 엄격한 경로는 이 입력을 거부해야 하며, 실행하려면 **공백 처리와 전파 재구성 방법을 별도 가정으로 공개하고 원자료와 분리**해야 한다. 이 진단은 원 표본을 이용한 입력 적합성 확인이며 MHD 자동 검증이 아니다.

선택한 09:27–09:52 구간에서는 원 BSN 시각 순서를 유지하고 **고정 참조면을 사용해 solver의 기본 전파 경로를 적용하는 방법**을 구현팀이 선택했다. 이때 참조 X는 BSN_x의 중앙값 30.00 RE이며, 실제 원값 범위는 27.77–30.00 RE다. 원 위치와 고정면의 차이를 각 행 Ux로 나눈 시간 차이의 최댓값은 28.145초이고, 최소 |Ux|를 사용한 보수적 상한은 28.679초다(RE=6371.2km로 산출한 진단). 이는 **고정면 근사로 추가되는 시간 차이만** 뜻하며 OMNI 위상면 모델·원 시각의 전체 불확실성 상한이 아니다. 구현에서는 solver가 사용하는 RE와 규약을 명시해야 한다.

공식 [CNES SPASE 원 메타데이터](https://spase-metadata.org/CNES/NumericalData/CDPP-AMDA/OMNI/omni-1min-all.json)는 `omni1_bsn`을 `bow shock nose location gse`, 성분을 bsn_x/y/z, 단위를 RE로 명시한다. 이에 근거해 이 필드를 BSN으로 식별했다. 다만 NASA 원 CDF와 숫자 교차 대조는 하지 못했다. 선택구간 23/26행이 정확히 X=30 RE라는 것은 원 응답에서 확인되지만, 그 값의 내부 상한 처리·대체값 규칙까지 독립 확인했다고 주장하지 않는다. BSN은 [NASA 설명](https://omniweb.gsfc.nasa.gov/html/HROdocum.html#ap4)의 태양풍 기반 모델 위치이며 직접 측정한 충격파 위치가 아니다.

## GAMERA 저자 입력과의 차이

기존 [저자 Zenodo 10479736](https://doi.org/10.5281/zenodo.10479736)은 16개 3D `.gam.h5` 출력을 제공한다. 공개 레코드 파일 목록에는 저자가 실제 사용한 상류 1D driver 파일이 없다. [원 논문 3.1절](https://agupubs.onlinelibrary.wiley.com/doi/full/10.1029/2024GL108311)은 OMNI 입력을 SM으로 바꾸고 Bx를 By·Bz의 다중 선형회귀로 근사했다고 명시한다. 그러므로 이번 raw OMNI HAPI를 “GAMERA와 완전히 같은 입력”으로 부르지 않는다. 회귀 계수·실제 준비 파일·공백 처리가 없는 상태에서 그림을 읽어 값을 만들지 않는다.

같은 논문은 상류 경계 100 RE, 약 0.2 RE 최고 해상도, 2 RE 내부 경계·REMIX 결합과 짧은 사전 조건화·ring-current 미결합을 설명한다. +32 RE의 현재 직접 계산과는 다른 설정이다. 특히 논문은 sub-Alfvénic 전환 때 경계 상호작용을 줄이려고 먼 상류 경계를 썼으므로, 향후 12:30 이후까지 이 사건을 확장할 때 +32 RE가 충분하다고 가정하면 안 된다.

## 재현과 해시

| 로컬 원 응답 | bytes | SHA256 |
|---|---:|---|
| `amda-omni-20230424-0750-1035.json` | 19,238 | `23e884969ab35c303532da72bb5bfb490dbfd32c1565af46e213b31acc2becdc` |
| `amda-omni-20230424-0927-0952.json` | 2,911 | `92dd7cbffebf2db4f0df97d5fbdf3a9833b27bde65945baf4257847bac7d9e6f` |
| `amda-info.json` | 978 | `ba12bbe16bae2af4e5c79cc63ca811bb51ad1b4ffeebba98370fdab427ee7c4e` |
| `amda-omni2-20230424-0750-1035.json` | 15,795 | `58f5e9cf4a50de9ce5eebc9bb749d4722cc019139d892383a2648dc5aa3ee2fd` |
| `amda-v2-info.json` | 1,633 | `791ded1e9d72ca0b0fa42fe7c49ef9681a74c924f4b8ec5a7d6b4089b64e627d` |
| `amda-spase.json` | 10,098 | `eed88a0bc5a764663eb29af43d0798b3c47ffe33629bfd8c95b0ac2999f9f789` |

해시는 **받은 HTTP body 전체**에 대한 것으로, NASA 월 CDF나 GAMERA 전체 HDF5의 해시가 아니다. 아카이브는 과거 값을 갱신할 수 있어 같은 URL의 미래 해시가 같다는 보장은 없다. 파일·메타데이터·조회 날짜를 묶어 보존한다. 원 응답을 다시 받지 않고 조사 통계를 재구성하는 명령은 다음과 같다.

```powershell
python .runtime/event-driver-20230424/record_audit.py
```

새로 자료를 받을 필요가 있을 때에는 위 HAPI 원 JSON URL을 정확하게 사용하고 166행의 실제 시각·필드 순서·fill을 다시 확인한다. 연구 결과 공개 시 NASA OMNI 제작자·관측 팀과 CNES/CDPP-AMDA를 함께 출처로 표시한다. [AMDA 사용 정책](https://amda.cdpp.eu/help/policy.html)

## 추가 확인: NASA 원 품질 변수 API 접근

2026-10-19에 실행 중인 자료·작업은 변경하지 않고, 09:27–09:52 UTC의 원 품질 부가값만 별도로 조회했다. 공식 [CDAWeb HAPI 메타데이터](https://cdaweb.gsfc.nasa.gov/hapi/info?id=OMNI_HRO_1MIN), [CDAS 변수 목록](https://cdaweb.gsfc.nasa.gov/WS/cdasr/1/dataviews/sp_phys/datasets/OMNI_HRO_1MIN/variables), 두 API의 해당 구간 데이터 요청은 모두 조사용 웹 도구에서 접근 불가로 반환됐다. 이어 HAPI의 한정 구간 요청 1회와 CDAS 변수 목록 요청 1회를 각각 12초·응답 1MiB 상한으로 직접 시도했으나 모두 TLS handshake timeout으로 끝났다. 기록은 `.runtime/event-driver-20230424/nasa-quality/attempts.json`에 있다. 보안 차단 우회나 반복 재시도는 하지 않았다.

따라서 **선택한 26행의 IMF/PLS 관측기 식별자, 세부 표본 수, percent_interp, Timeshift와 RMS, RMS_phase, Time_btwn_obs의 실제 값은 여전히 미확보**다. 공식 [CDF 변수 설명](https://cdaweb.gsfc.nasa.gov/misc/NotesO.html#OMNI_HRO_1MIN)으로 이름·의미는 확인되지만 사건별 값을 대신할 수 없다. 이는 이 환경에서의 접근 실패이며 NASA 아카이브에 값이 없다는 결론이 아니다. 품질 변수의 실제 응답·해시는 만들어 내지 않았고, 원 AMDA 입력·usable 행·전파 규약·실행 중인 해석은 그대로 유지했다.
