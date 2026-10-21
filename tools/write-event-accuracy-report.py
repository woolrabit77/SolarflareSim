"""Summarize the completed paired event evidence; never launch/repeat a solver."""
import datetime as dt
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load(path):
    return json.loads((ROOT / path).read_text(encoding='utf-8'))


def score(rows, field, model):
    def value(row, source):
        vector = row[source]
        if field == 'b':
            return math.sqrt(sum(vector[c]**2 for c in ['bx', 'by', 'bz']))
        return vector[field]
    errors = [(value(row, model) - value(row, 'observed')) * 1e9 for row in rows if row['valid']]
    return {'n': len(errors), 'bias': sum(errors)/len(errors),
            'mae': sum(map(abs, errors))/len(errors),
            'rmse': math.sqrt(sum(e*e for e in errors)/len(errors))}


def main():
    science = load('docs/validation/event-mhd-science.json')
    paired = load('assets/research/event-comparison-20230424.json')
    driver = load('assets/research/event-driver-20230424.json')
    if not science.get('completed') or len(paired['rows']) != 8:
        raise ValueError('A completed eight-window scientific result is required')
    rows = paired['rows']
    scores = {k: {model: score(rows, k, model) for model in ['modeled', 'baseline']} for k in ['b', 'bx', 'by', 'bz']}
    for k, models in scores.items():
        for model, values in models.items():
            recorded = science['statistics'][k]['observed_driver' if model == 'modeled' else 'constant_driver']
            if values['n'] != recorded['n'] or any(abs(values[p] - recorded[p]) > 1e-8 for p in ['bias', 'mae', 'rmse']):
                raise ValueError('Independent score arithmetic disagrees with recorded native comparison')
    bnew, bold = scores['b']['modeled']['rmse'], scores['b']['baseline']['rmse']
    change = (bold - bnew) / bold * 100
    verdict = '실제 입력 연결로 이 짧은 구간의 총장 오차가 줄었다' if bnew < bold else '실제 입력을 연결했지만 이 구간의 총장 오차는 줄지 않았다'
    table = []
    for label, key, sign in [(r'\|B\|', 'b', 1), ('GSM Bx', 'bx', -1), ('GSM By', 'bz', 1), ('GSM Bz', 'by', 1)]:
        new, old = scores[key]['modeled'], scores[key]['baseline']
        difference = (old['rmse'] - new['rmse']) / old['rmse'] * 100 if old['rmse'] else 0
        table.append(f"| {label} | {new['bias']*sign:.3f} | {new['mae']:.3f} | **{new['rmse']:.3f}** | {old['rmse']:.3f} | {difference:+.1f}% |")
    vector_new = math.sqrt(sum(scores[k]['modeled']['rmse']**2 for k in ['bx', 'by', 'bz']))
    vector_old = math.sqrt(sum(scores[k]['baseline']['rmse']**2 for k in ['bx', 'by', 'bz']))
    mach = []
    for row in driver['rows']:
        b = math.sqrt(sum(x*x for x in row['b_gsm_t']))
        u = math.sqrt(sum(x*x for x in row['u_gsm_m_s']))
        mach.append(u*math.sqrt(1.2566370614359173e-6*1.67262192369e-27*row['n_m3'])/b)
    fmt = lambda t: dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime('%H:%M:%S')
    changed_components = [name for name, key in [('GSM Bx', 'bx'), ('GSM By', 'bz'), ('GSM Bz', 'by')]
                          if scores[key]['modeled']['rmse'] > scores[key]['baseline']['rmse']]
    component_note = ('악화된 성분은 '+', '.join(changed_components)+'다. 그 값도 표에 그대로 남겼다.') if changed_components else '이 8개 평균 창에서는 세 성분의 RMSE도 일정 입력 대조보다 작았다. 다른 사건의 개선을 보장하지는 않는다.'
    provenance = []
    for name, path in [('실측 입력', science['observed_job']), ('일정 입력 대조', science['control_job'])]:
        p = Path(path)
        info = json.loads((p/'event-job.json').read_text(encoding='utf-8'))
        provenance.append(f"- {name}: `{p.relative_to(ROOT).as_posix()}`. PARAM SHA256 `{info['input_sha256']['PARAM.in']}`.")
    text = f'''# {verdict}

2026-10-19 · 소프트웨어의 실제 자료 비교 기록. 인공 위성장 차폐 가능성이나 공학적 실현 가능성의 연구 결론은 내리지 않는다.

같은 사건의 실제 상류 태양풍을 공식 3D MHD 해석기에 연결했다. **2023-04-24 09:40–09:47 UTC의 MMS1 자기장 평균 8쌍에서 |B| RMSE는 일정 입력 대조 {bold:.3f} nT, 실제 입력 {bnew:.3f} nT**였다. 이 표본의 RMSE 감소율은 {change:+.1f}%다. 이 수치를 ‘시뮬레이터 전체 정확도’나 원인별 오차 기여율로 읽으면 안 된다.

{component_note}

## 실제로 달라진 계산

이전 직접 계산은 일정한 속도·IMF에 밀도 펄스를 넣는 통제 실험이었다. 새 경로는 실제 밀도·온도·속도 세 성분·IMF 세 성분을 시간에 따라 경계에 넣고, 지구 자기축도 해당 UTC에 맞게 갱신한다. 태양풍과 자기장이 함께 반응하는 공식 BATS-R-US 계산이며, 화면에 압축 모양을 그려서 수치 결과를 대신한 것이 아니다.

기존 공개 GAMERA, 지정장 시험 입자, 동압 통제 실험은 별도 결과로 유지했다. 오른쪽 설정 → **실측 비교 · 3D 계산 → 실측 입력 결과 보기**, 또는 공통 결과 선택 → **직접 MHD · 실측 태양풍**에서 재계산 없이 완료 결과를 연다. 새 계산을 시작할 수도 있다. 궤적·유선·자기력선·지도·가상 관측 그래프는 같은 저장 결과와 UTC를 공유한다. 계산 요청 최대 15 Hz·표시 최대 15 FPS의 기존 입자 설정은 유지했다.

## 같은 시각·위치에서 나온 오차

단위는 nT다. 편향은 ‘실측 입력 모델−관측’이며 양수는 과대 예측이다. 마지막 열의 양수는 대조 대비 RMSE 감소, 음수는 증가다. |B|는 각 60초 창의 **평균 벡터 크기**다. 원 순간 크기를 평균한 값과 구분한다.

| 물리량 | 실측 입력 편향 | 실측 입력 MAE | 실측 입력 RMSE | 일정 입력 RMSE | RMSE 감소 |
|---|---:|---:|---:|---:|---:|
{chr(10).join(table)}

세 성분 차이의 벡터 RMS 크기는 실측 입력 **{vector_new:.3f} nT**, 일정 입력 **{vector_old:.3f} nT**다. 총장 크기만 잘 맞아도 방향이 틀릴 수 있으므로 성분을 함께 제시했다. 창 8개가 모두 통계적으로 독립이라는 가정이나 신뢰구간은 만들지 않았다. FPI 밀도·속도의 관측 정확도는 이번에 평가하지 않았다.

![같은 관측 위치에서 비교한 실제 자기장과 두 계산](validation/event-comparison-panels.png)

앱 그래프의 성분은 오른손 화면 좌표 `(−GSM X, GSM Z, GSM Y)`이고, 위 표는 GSM으로 다시 표시했다. 각 성분 그래프의 세로축 범위는 서로 다르다. 곡선에 시간 이동·진폭 보정·관측값 동화는 적용하지 않았다.

## 입력과 비교 구간을 정한 근거

- 원래 목표 08:00–10:20의 141행 중 플라스마 44행이 결측이었다. 0이나 임의 보간값을 넣지 않고 실제 제공값이 연속된 **09:27–09:52의 26행**을 사용했다. 09:27 시작, 정상 반복 1,200회 뒤 동적 13분 준비, 09:40 이후 평가, 09:48 종료다. 정상 반복이나 13분 준비만으로 수렴이 입증된 것은 아니다.
- NASA OMNI를 제공하는 CNES/CDPP-AMDA HAPI의 공식 아카이브 사본이다. NASA 월 CDF 원본을 직접 확보하지 못했고, 원 CDF의 관측기·보간·불확실성 품질 변수는 이 사본에 없다. ‘품질 0 상류 자료’라고 부르지 않는다. HAPI와 원 OMNI 결측값, 유한성·양의 플라스마 값·시간 공백을 검사했다.
- B와 U 모두 원 GSE에서 각 BSN UTC의 GSM으로 회전했다. 원 벡터·시각·회전 행렬·라이브러리 버전을 보존한다. OMNI는 이미 BSN 기준이므로 L1 지연을 더하지 않는다. 고정 참조면 30 RE에서 +32 RE 계산 경계로 공식 해석기가 전파하며 TIMEDELAY=0이다.
- 참조 위치 변동만으로 계산한 시각 차이 상한은 약 **{driver['metadata']['reference_position_timing_uncertainty_bound_s']:.1f}초**다. 전체 OMNI 시각 불확실성이나 신뢰구간은 아니다. BSN RE를 모델의 6,378,000m로 해석하며 원 RE 정의는 독립 확인하지 못했다. 6,371,200m를 가정했을 때의 추가 시각 차이는 약 {driver['metadata']['source_re_6371200_alternative_timing_difference_bound_s']:.2f}초 상한이다. 고정 평면·동결 GSM 성분·1분 평균 시각의 선형 보간 근사가 남는다.
- MMS1 원 FGM CDF의 품질 0·유효 범위 표본을 중심 ±30초에서 평균했다. 첫 09:40 중심 창은 09:39:30–09:40:30이므로 명목 사전 조건화의 마지막 30초도 포함한다. 마지막 창은 09:47:30까지다. 7개 창은 960개, 1개 창은 원 시각 경계에 따른 959개다. 원 유효 표본을 모두 사용했다. 표준편차는 관측 변동이며 계기 정확도나 신뢰구간으로 쓰지 않았다.
- 모델은 **공식 원 AMR 관측기 출력**의 실제 MMS1 궤도에서 추출했다. 약 5초 출력에 선형 보간·1초 중점 적분으로 같은 60초 평균을 만들었다. 표시용 PostIDL 격자를 다시 표본화한 값이 아니다. 출력 파일의 반올림 상한을 계산해 위치를 확인하며 모델의 실제 추출 위치를 관측에 맞춰 옮기지 않았다. 두 모델의 실제 PARAM에서 forcing 외 설정, 실제 궤도 해시, 해석기 버전의 공통 지문이 같아야 비교를 허용한다.

기존 GAMERA의 10:01–10:20 총장 RMSE 8.63 nT는 이번과 시간·입력·해석기가 다르다. 두 숫자로 새 모델의 개선율을 계산하지 않았다.

## 안정성 문제와 계산 비용

기존 2차 CFL 0.6은 실제 입력의 초기 정상 반복 212회에서 NaN으로 실패했다. 실패 결과를 게시하지 않고 2차 CFL만 **0.2**로 줄인 300회 진단을 통과시킨 뒤, 실측·일정 입력 두 전체 계산에 같은 설정을 적용했다. 방정식·격자·밀도/압력 보호·유한값 검사를 완화하지 않았다. 일정 입력 0.6의 앞선 완료 결과도 새 0.2 대조에 섞지 않았다.

전체 두 계산의 정상 완료와 원 출력은 `validation/event-mhd-science.json`에 남겼다. 실측 결과의 표시 프레임은 **{science['frames']}개**, 첫 저장 UTC {fmt(science['model_utc_s'][0])}, 마지막 {fmt(science['model_utc_s'][-1])}다. 관측 비교는 별도의 5초 원 출력이므로 화면의 1분 프레임과 비교 표본 시각이 같아야 할 필요는 없다. 화면은 실제 저장 시각만 게시한다.

MHD는 CPU 최대 4스레드의 별도 계산이다. 이 변경을 GPU 가속 MHD라고 부르지 않는다. 기존 GPU 렌더·정밀 입자 CUDA와 별개다. 더 작은 시간 간격이 안정성 비용을 늘렸으며, GPU를 위해 물리 적분 정밀도를 낮추지는 않았다. 완료한 결과 보기는 다시 큰 계산을 하지 않는다.

## 아직 큰 오차를 만들 수 있는 조건과 다음 작업

1. **준비 시간·상류 경계 범위**: 13분과 1,200회는 수렴 검증이 아니다. 제공된 26행의 양성자 질량 가정 알프벤 마하수는 약 {min(mach):.2f}–{max(mach):.2f}로 경계 영향에 민감한 구간이다. 원 CDF의 품질·더 긴 연속 입력을 확보하고, 준비 시간과 더 먼 상류 경계를 바꿨을 때 같은 관측 오차가 유지되는지 먼저 비교해야 한다. 현재 +32 RE가 충분하다고 확정하지 않았다.
2. **공간·시간·발산 수렴**: 최소 0.8 RE, 바깥 3.2 RE, Rusanov/minmod의 수치 확산이 남는다. 한 점의 시간변동 IMF를 쓰며 발산 없는 3차원 상류 구조를 재구성하지 않았다. 기존 divB 소스 처리를 CT와 같은 보장으로 부르지 않는다. 더 세밀한 격자·작은 시간 간격에서 경계 위치·관측 오차·자기장 발산·질량/에너지 수지가 수렴하는지 검사해야 한다. 이번 실행 성공은 이 검사의 대체물이 아니다.
3. **내부 자기권·전리권·종 구성**: 내부 2.5 RE 제외, 완전한 전리권/RCM 결합 없음, Te/Ti=0·양성자 환산 질량 가정, 이상 MHD·제한 광속 0.02c가 남는다. 이 계산으로 100km 규모 위성 인공장 차폐나 지표 침적률을 판단하지 않는다.
4. **검증 범위 확대**: 한 MMS1의 짧은 8분은 전체 자기권 압축·꼬리 구조의 관측 검증이 아니다. 여러 위치·관측기·다른 사건, 실제 경계 통과와 비교해야 한다. 새 입력 경로가 생겼으므로 이제 같은 조건의 비교를 반복 가능한 방식으로 확장할 수 있다.

## 재현 자료와 검증 경계

새 자동 검증은 입력/UTC 10개, 원 fill 6개, 관측기 평균 8개, 검토 회귀 6개, 엄격한 원 형식 3개, 원 계산 실패/중단 UI 통지 2개, 실제 위치 출력 정밀도 3개가 각 범위 첫 성공에서 중단됐다. 이전 성공한 물리·CUDA·통합 화면·MHD 전체 검증은 반복하지 않았다. 실제 두 과학 실행은 새 입력의 계산이며 과거 성공 검증의 반복 실행이 아니다. Standards/Spec 검토에서 남은 중요 소스 결함은 없었고, 출력의 정량 평가는 위 실제 값으로 한정한다.

{chr(10).join(provenance)}

- 원 자료 조사·URL·해시: [실제 입력 출처](EVENT_DRIVER_SOURCES_20261019.md).
- 실제 계산·통계·메타데이터: [기계 판독 기록](validation/event-mhd-science.json).
- 앱 배포본 자료: `assets/research/event-driver-20230424.json`, `earth-event-20230424.json`, `event-comparison-20230424.json`, `event-constant-observer-20230424.json`.
- 원 출처: [NASA OMNI 정의](https://omniweb.gsfc.nasa.gov/html/omni_min_data.html), [CNES/CDPP-AMDA 제공 필드](https://amda.irap.omp.eu/service/hapi/info?id=omni-1min-all), [MMS Science Data Center](https://lasp.colorado.edu/mms/sdc/public/), [사용한 공식 BATS-R-US 소스](https://github.com/SWMFsoftware/BATSRUS/tree/18794b493c1a39654fe7c7c7a068b5340b17be0a).
'''
    (ROOT/'docs/EVENT_MHD_ACCURACY_20261019.md').write_text(text, encoding='utf-8')
    print(json.dumps({'b_rmse_observed_nt': bnew, 'b_rmse_control_nt': bold,
                      'b_rmse_reduction_percent_in_this_interval': change,
                      'vector_rmse_observed_nt': vector_new,
                      'vector_rmse_control_nt': vector_old}, ensure_ascii=False))


if __name__ == '__main__':
    main()
