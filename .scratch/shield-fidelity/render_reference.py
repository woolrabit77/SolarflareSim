"""Generate the Korean reference record from local run evidence; never fill missing results."""
import datetime as dt
import csv
import json
from pathlib import Path
root = Path(__file__).resolve().parents[2]
folder = root / 'docs/validation/shield-reference'
def read(name, fallback=None):
    try: return json.loads((folder / name).read_text(encoding='utf-8-sig'))
    except (OSError, ValueError): return fallback if fallback is not None else {}
plan = read('plan.json')
saved = read('checkpoint.json') or read('checkpoint.json.bak')
analysis = read('analysis.json')
saved = analysis.get('source_checkpoint', saved)
spec = plan['spec']; radius = spec['base']['radius_m']
interrupted = analysis.get('run_status', {}).get('status') == 'interrupted'
def fmt(value):
    return '미확인' if value is None else f'{value:.4g}'
def duration(value): return f'{value/3600:.3f}시간 ({value:.1f}초)'
def group_key(row):
    return tuple(row.get(k) for k in ['geometry', 'distance_m', 'level', 'measurement_kind', 'field_model', 'target_pct'])
lines = ['# 자기 방패 기준 실행', '',
         '이 표는 지정 장 시험 입자의 조건별 결과다. 자연 현상의 차폐 성능이나 실현성 판정으로 쓰지 않는다.', '',
         f"상태: {'중단 확인 · 부분 결과로 종료 정리' if interrupted else '전체 칸 종료' if saved.get('complete') else '6시간 상한 또는 중단에 따른 부분 결과' if saved.get('cancelled') else '계산 진행 중'}.",
         f"{'마지막 저장본의 검증된 누적 벽시계' if interrupted else '실제 누적 벽시계'} {duration(saved.get('elapsed_s', 0))}, 완료 {len(saved.get('results', []))}/{int(saved.get('total', 1740))}칸, 미완료 {int(saved.get('total', 1740))-len(saved.get('results', []))}칸. 기록 갱신 {dt.datetime.now(dt.timezone.utc).isoformat(timespec='seconds')}.", '',
         *(['실행 세션이 없어지고 Godot 프로세스 0개임을 확인했다. 마지막 저장 시각 이후의 실제 종료 시각과 원인은 미확인이다. 원래 6시간 기한은 이미 지났으므로 입자 계산을 재시작하지 않았다. 원본 체크포인트의 complete=false·cancelled=false는 그대로 보존하며, 별도 run-status.json을 체크포인트 SHA256에 묶어 중단 관측을 기록했다. 6시간 정상 종료를 확인했다고 보고하지 않는다.', ''] if interrupted else []),
         '## 범위와 실행 예산', '',
         '거리 12·30·100 Rp·L1(1.5×10⁹ m), 조용함·강함·극심함, 쌍극자·다중극자, 진공/가둔 위성 단독 측정면과 지구 장 ON·가둔 노출면을 계획했다. 토로이드는 외부장 없음으로 계산하지 않는다.', '',
         '| 축소 단계 | 칸 수 | 예상 벽시계 |', '|---|---:|---:|']
labels = ['전체 8모멘트', 'L1 극심함 제외', 'L1 강함 추가 제외', '다중극자 L1 추가 제외', '모멘트 8→6점']
for stage in plan['estimates']:
    lines.append(f"| {labels[int(stage['stage'])]} | {stage['estimate']['cells']:.0f} | {duration(stage['estimate']['wall_s'])} |")
lines += ['', '초기 30 µs/입자·단계, 병렬 8개 슬롯의 estimate() 결과다. 재실행은 제외한 예상이며 최대 두 번 재실행하면 기본 단계 수의 최대 7배다. 가둔 모델의 유입면을 위성 거품 코보다 4 Rp 바깥에 두어 초기부터 경계 안에서 주입하지 않는다. 이 조정 전의 첫 예상 94.38시간·최종 35.55시간보다 계산 영역이 늘었다.', '',
          f"허용된 네 차례 축소 뒤에도 {duration(plan['estimates'][-1]['estimate']['wall_s'])}로 6시간을 넘는다. 추가 임의 축소나 통계 약화는 하지 않았다. 6시간의 실제 실행 상한에서 미완료 칸은 미확인으로 보존한다. 별도 필수 비교 30칸(12 Rp·조용함·세 모멘트·두 모델·seed 5)을 먼저 실행한다. 그 예상은 {duration(plan['comparison_estimate']['wall_s']) if 'comparison_estimate' in plan else '실행 시작 때 산정'}다.", '',
          '정량 설정은 seed 5·OFF 목표 400·tracers 300, 위성 반지름 200 km, 측정면 반폭 2 Rp, Native CPU Float64다. OFF 목표는 고정 물리 창의 기대 계수이며 실제 계수는 표본 변동을 갖는다. 큰 영역에서 이 목표를 줄이던 예전 40X/U 상한은 제거했다. 초기 상한이 있던 실행의 완료 7칸은 initial-capped-window에 따로 보존하며 새 집계에 섞지 않는다. 최초 실행부터 계획 수정·재시작 간격까지 실제 6시간에 포함한다. 다중극자의 모멘트는 각 반대 구성 쌍극자의 크기이며 순 모멘트는 0이다. 폭풍은 일정한 Config.WIND 프리셋이며 CME 시간열이 아니다. 전자 온도는 150,000 K다. dt는 0.5 s에서 시작하고 수치 퇴역 비율이 5%를 넘으면 0.25·0.125 s로 다시 실행한다.', '',
          '## 12 Rp 조용한 태양풍의 두 모델 비교', '',
         '| 모멘트 A·m² | 모델 | 수치 유효 seed | 수치 유효 평균 η % | 전체 칸 참고 평균 η % | 95% 구간 원값 | 계수 근사 원값 | 적용 범위 / 시험 입자 신뢰도 |', '|---:|---|---:|---:|---:|---|---|---|']
for moment in [1e20, 3e21, 3e22]:
    for model in ['vacuum', 'confined']:
        row = next((r for r in analysis.get('summary', []) if r.get('comparison') and r['moment'] == moment and r['field_model'] == model), {})
        raw = [r['eta_particle_pct'] for r in saved.get('results', []) if r.get('comparison') and r['moment']==moment and r['field_model']==model and r.get('eta_particle_pct') is not None]
        raw_mean = sum(raw)/len(raw) if raw else None
        lines.append(f"| {moment:.3g} | {'진공' if model=='vacuum' else '가둔'} | {row.get('seeds', 0)}/5 | {fmt(row.get('mean_pct'))} | {fmt(raw_mean)} ({len(raw)}/5) | [{fmt(row.get('ci_low_pct'))}, {fmt(row.get('ci_high_pct'))}] | [{fmt(row.get('counting_ci_low_pct'))}, {fmt(row.get('counting_ci_high_pct'))}] | {row.get('regime', {}).get('title', '미확인')} / {row.get('regime', {}).get('particle', '미확인')} |")
comparison_theory = analysis.get('comparison_theory', {})
lines += ['', f"지시서가 비교 대상으로 든 약 1.45×10²¹ A·m²는 보호 반폭 1 Rp에서 재현된다(현재 코드 {fmt(comparison_theory.get('legacy', {}).get('required_moment'))}). 이번에 지정한 반폭 2 Rp의 평면 그림자 이론값은 {fmt(comparison_theory.get('requested', {}).get('required_moment'))} A·m²다. 같은 바람·거리에서 필요한 거품 반경은 보호 반폭 + 거리×음속/유속이며, 쌍극자 필요 모멘트는 그 반경의 세제곱에 비례한다. 반폭 차이를 모델 개선 효과로 해석하지 않는다.", '',
          '수치 신뢰 부족 seed는 평균·구간에서 제외하며, 요청한 seed가 다 모이지 않은 점은 최소 모멘트에서 제외한다. 수치 퇴역 기준을 통과해도 물리 모형의 타당성이 확인된 것은 아니다. 10²⁰ A·m² 가둔 결과가 여전히 약 83%이므로 장을 가두는 처방만으로 기존 과대평가가 해소되었다는 증거는 없다. Student t 구간은 seed 간 변동만 포함한다. 모든 ON 계수가 0이면 t 구간이 0폭이 될 수 있으므로 별도 계수 근사도 함께 읽어야 한다. 두 구간 모두 물리 모형 오차를 포함하지 않는다.', '',
          '## 최소 모멘트 표', '',
          'CI 기준은 95% 하한이 목표를 넘는 가장 작은 유효 시험점이다. 평균 보간은 인접한 유효 모멘트 사이의 로그 보간이며 결측·제외 점을 가로질러 보간하지 않는다. 미확인은 미실행·미완료 또는 유효 표본 없음이다. 이론 열은 평면 측정면의 그림자 근사이며 곡선 노출면에는 대응하는 해석식을 검증하지 않아 미적용으로 적는다.', '',
          '입자 계산을 기다리지 않아도 산출되는 이론·적용 영역은 선택된 모든 조건에 계산했다. 이론 열은 선택 폭 전체를 덮는 그림자 필요 모멘트로, η 50%·90%에 따로 맞춘 값이 아니다. 아래 상태의 유효 모멘트 개수를 함께 확인한다.', '',
          '| 형상 | 거리 Rp | 강도 | 측정 | 목표 % | 진공 CI / 평균 | 가둔 CI / 평균 | 평면 이론 | 이론 적용 영역 범위 | 상태 |', '|---|---:|---|---|---:|---|---|---|---|---|']
mins = {group_key(r): r for r in analysis.get('minimum', []) if not r.get('comparison')}
for geometry in spec['geometries']:
    for distance in spec['distances_m']:
        for level in spec['levels']:
            if any(all(o.get(k, v) == v for k, v in [('geometry', geometry), ('distance_m', distance), ('level', level)]) for o in spec.get('exclude', [])): continue
            for measurement in ['gate', 'planet_exposure']:
                for target in [50., 90.]:
                    theoretical = [r for r in analysis.get('theory_grid', []) if r['geometry']==geometry and r['distance_m']==distance and r['level']==level]
                    values, statuses = [], []
                    theory = theoretical[0]['theory_gate_required_moment'] if theoretical else None
                    regimes = sorted({r['regime']['title'] for r in theoretical})
                    for model in ['vacuum', 'confined']:
                        r = mins.get((geometry, distance, level, measurement, model, target), {})
                        values.append('미적용' if measurement=='planet_exposure' and model=='vacuum' else f"{fmt(r.get('min_moment_ci'))} / {fmt(r.get('min_moment_mean'))}")
                        if r:
                            status = r.get('status', '미확인')
                            if r.get('eligible_moments', 0) < r.get('expected_moments', 6) and r.get('min_moment_ci') is None and r.get('min_moment_mean') is None:
                                status = '최소 모멘트 미확인(미완료/제외 점 있음)'
                            statuses.append(('진공 ' if model=='vacuum' else '가둔 ') + status + f"; 유효 {r.get('eligible_moments',0)}/{r.get('expected_moments',6)}점, 수집 {r.get('received_moments',0)}점")
                    lines.append(f"| {'쌍극자' if geometry=='Dipole' else '다중극자'} | {distance/radius:.2f} | {level} | {'측정면' if measurement=='gate' else '노출'} | {target:.0f} | {values[0]} | {values[1]} | {fmt(theory) if measurement=='gate' else '미적용'} | {' / '.join(regimes) or '미확인'} | {'; '.join(statuses) or '입자 계산 미확인'} |")
lines += ['', '토로이드: 모든 거리·폭풍 조건에서 이상적 외부장 없음. 별도 입자 칸을 만들지 않았다.', '',
          '## 원래 축 전체의 이론 요약', '',
          '입자 실행의 네 범위 축소와 별개로 원래 거리 4·강도 3·형상 2·모멘트 8점의 이론 192점도 계산했다. 아래 24조건의 이론 열은 입자 계산 완료를 뜻하지 않는다. 선택된 모멘트 범위의 적용 영역이며 η 목표별 실측 최소값이 아니다.', '',
          '| 형상 | 거리 Rp | 강도 | 평면 그림자 필요 모멘트 A·m² | 8개 모멘트의 적용 영역 범위 |', '|---|---:|---|---:|---|']
theory_groups = {}
for row in analysis.get('theory_full_grid', []):
    theory_groups.setdefault((row['geometry'], row['distance_m'], row['level']), []).append(row)
for (geometry, distance, level), points in theory_groups.items():
    regimes = sorted({r['regime']['title'] for r in points})
    lines.append(f"| {'쌍극자' if geometry=='Dipole' else '다중극자'} | {distance/radius:.2f} | {level} | {fmt(points[0]['theory_gate_required_moment'])} | {' / '.join(regimes)} |")
lines += ['', '## 수치 신뢰 부족 칸', '', '| 형상 | 거리 Rp | 강도 | 모멘트 | 모델 / 측정 | seed | 최종 dt s | 퇴역 비율 |', '|---|---:|---|---:|---|---:|---:|---:|']
bad = [r for r in saved.get('results', []) if not r.get('numerically_reliable', True) or r.get('error')]
for r in bad:
    lines.append(f"| {r['geometry']} | {r['distance_m']/radius:.2f} | {r['level']} | {r['moment']:.4g} | {r['field_model']} / {r['measurement_kind']} | {r['seed']} | {fmt(r.get('final_dt_s'))} | {fmt(r.get('retirement_ratio'))} |")
if not bad: lines.append('| 현재 완료 칸에 해당 없음 | | | | | | | |')
lines += ['', '## 한계와 재시작', '',
          '위치는 2D, 속도는 3성분이다. 평면 영상 전류를 곡면에 적용하여 법선 장이 크게 남는다. 운동론 전기장·자가 일관 전류·재결합·충격파·자기초 감속이 없다. 유체 영역은 가둔 우선, 비자화 산란은 진공을 한쪽 경계로, 전이는 두 값의 범위로만 해석한다. [OMNI·달·에너지·내부 게이트 검증](SHIELD_FIDELITY_VALIDATION.md)의 미달 결과를 함께 읽는다.', '',
          '원자료는 `validation/shield-reference/`의 칸별 CSV·집계 CSV·최소 모멘트 CSV·JSON과 `checkpoint.json`이다. 체크포인트는 임시 파일 저장 뒤 이전 정상본 `.bak`을 보존하고 교체한다. 같은 코드 SHA256과 유효 설정·측정 창 fingerprint가 맞는 완료 칸만 복구한다. 코드가 바뀌면 이전 부분 결과를 별도 폴더에 보존한 뒤 새 실행을 시작해야 한다. 재시작에도 이전 누적 실행 시간을 6시간 상한에서 차감한다.', '',
          '실행: `.scratch/shield-fidelity/run_reference.ps1`. 중단된 경우 원래 절대 기한이 남아 있을 때만 마지막 정상 체크포인트에서 복구한다. 기한이 지난 실행은 결과를 보존하고 종료 상태만 정리한다. 원자료의 raw CI는 자르지 않으며 화면에만 0–100%를 적용한다. [전체 테스트 기록](SHIELD_FIDELITY_TESTS.md).']
(root / 'docs/SHIELD_REFERENCE_RUN.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
for key, name in [('theory_grid', 'theory-selected.csv'), ('theory_full_grid', 'theory-original.csv')]:
    flat = [{'geometry': r['geometry'], 'distance_m': r['distance_m'], 'level': r['level'], 'moment_am2': r['moment'], 'theory_gate_required_moment_am2': r['theory_gate_required_moment'], 'bubble_m': r['bubble_m'], 'regime': r['regime']['id'], 'particle_reliability': r['regime']['particle'], 'theory_reliability': r['regime']['theory'], 'ion_inertial_m': r['regime']['ion_inertial_m'], 'boundary_gyroradius_m': r['regime']['boundary_gyroradius_m'], 'total_pressure_pa': r['wind']['total_pressure_pa']} for r in analysis.get(key, [])]
    if flat:
        with (folder/name).open('w', encoding='utf-8-sig', newline='') as f:
            writer = csv.DictWriter(f, list(flat[0])); writer.writeheader(); writer.writerows(flat)
print(f"Reference document: {len(saved.get('results', []))} completed cells")
