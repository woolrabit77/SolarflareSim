"""Render the readable Korean report from existing evidence; never rerun physics."""
from __future__ import annotations

import datetime as dt
import json
import re
import statistics
from pathlib import Path
from string import Template

ROOT = Path(__file__).resolve().parents[2]
VALIDATION = ROOT / 'docs/validation'
KST = dt.timezone(dt.timedelta(hours=9))
SUPERSCRIPT = str.maketrans('-0123456789', '⁻⁰¹²³⁴⁵⁶⁷⁸⁹')


def read(name: str):
    return json.loads((VALIDATION / name).read_text(encoding='utf-8-sig'))


def scientific(number: float, digits: int = 6) -> str:
    if number == 0:
        return '0'
    mantissa, exponent = f'{number:.{digits-1}e}'.split('e')
    return mantissa.rstrip('0').rstrip('.') + '×10' + str(int(exponent)).translate(SUPERSCRIPT)


def test_counts(row: dict):
    match = re.search(r'(\d+) passed, (\d+) failed', row['summary'])
    return tuple(map(int, match.groups())) if match else None


def main() -> None:
    analysis = read('shield-reference/analysis.json')
    saved = analysis['source_checkpoint']
    rows = saved['results']
    fields = read('shield-fidelity-fields.json')
    exposure = read('shield-exposure-probe.json')
    inner = read('shield-inner-gate-refinement.json')['result']
    omni = read('shield-omni-20150317.json')['summary']
    lunar = read('shield-lunar.json')
    beams = {row['field_model']: row for row in read('shield-lunar-beams.json')['reports']}
    tests = read('shield-fidelity-regression-20261026/results.json')
    release = read('shield-fidelity-release.json')
    plan = read('shield-reference/plan.json')
    run_status = analysis.get('run_status', {})
    comparison = [row for row in rows if row.get('comparison')]
    grid = [row for row in rows if not row.get('comparison')]
    radius = saved['spec']['base']['radius_m']
    geometry_names = {'Dipole': '쌍극자 모양', 'Multipole': '다중극자 모양'}
    level_names = {'Quiet': '조용한 태양풍', 'Severe': '강한 태양풍', 'Extreme': '극심한 태양풍'}
    groups = sorted({(r['geometry'], r['distance_m'], r['level']) for r in grid})
    scope = '; '.join(f'{geometry_names.get(g, g)}·지구 중심에서 {d/radius:g} Rp·{level_names.get(l, l)}' for g, d, l in groups)
    reliable = sum(bool(r.get('numerically_reliable')) and not r.get('error') for r in rows)
    excluded = sum(not r.get('numerically_reliable', True) or bool(r.get('error')) for r in rows)

    comparison_rows = []
    for moment, label in [(1e20, '이번 비교의 가장 작은 세기'), (3e21, '그 30배'), (3e22, '그 300배')]:
        cells = []
        for model in ['vacuum', 'confined']:
            group = [r for r in comparison if r['moment'] == moment and r['field_model'] == model]
            mean = statistics.mean(r['eta_particle_pct'] for r in group) if group else None
            valid = sum(bool(r.get('numerically_reliable')) for r in group)
            number = f'{mean:.2f}%' if mean is not None else '미확인'
            cells.append(number + (f' · {valid}/5회 수치 기준 통과' if valid else ' · 제외'))
        comparison_rows.append(f'| {label}({scientific(moment, 1)} A·m²) | {cells[0]} | {cells[1]} |')
    weak = next(r for r in analysis['summary'] if r.get('comparison') and r['moment'] == 1e20 and r['field_model'] == 'confined')
    lunar_means = {m: statistics.mean(r['eta_particle_pct'] for r in lunar['rows'] if r['field_model'] == m) for m in ['vacuum', 'confined']}
    labels = ['원래 전체 계획', '① L1에서 극심한 태양풍 조건 제외', '② L1에서 강한 태양풍 조건도 제외', '③ 다중극자 모양의 L1 조건도 제외', '④ 자기장 세기 표본을 8점에서 6점으로 축소']
    estimates = '\n'.join(f"| {labels[int(s['stage'])]} | {int(s['estimate']['cells']):,}회 | {s['estimate']['wall_s']/3600:.3f}시간 |" for s in plan['estimates'])

    elapsed = int(round(saved['elapsed_s']))
    duration = f'{elapsed//3600}시간 {(elapsed%3600)//60}분 {elapsed%60}초'
    if run_status.get('status') == 'interrupted':
        last_write = dt.datetime.fromisoformat(run_status['checkpoint_last_write_utc']).astimezone(KST)
        deadline = dt.datetime.fromisoformat(run_status['deadline_utc']).astimezone(KST)
        status_text = (f"마지막 저장본에 기록된 누적 시간은 **{duration}**다. 저장 시각은 한국 시각 **{last_write:%Y년 %m월 %d일 %H:%M:%S}**이다. 이후 확인했을 때 계산 프로그램은 실행 중이지 않았다. **정확히 언제, 왜 중단됐는지는 확인하지 못했다.** 저장 시각을 실제 종료 시각으로 단정하지 않았다.\n\n"
                       f"원래 실행 한도는 6시간이며 마감은 한국 시각 **{deadline:%Y년 %m월 %d일 %H:%M:%S}**였다. 상태를 다시 확인한 때에는 그 기한이 지나 있었으므로 추가 계산을 시작하지 않고 저장된 부분 결과를 보존했다. 6시간을 채워 정상 종료했다고 보고하지 않는다.")
    else:
        status_text = f"저장된 누적 시간은 **{duration}**다. 상태는 " + ('전체 계산 종료' if saved['complete'] else '중단된 부분 결과' if saved['cancelled'] else '계산 진행 중') + '로 기록됐다.'

    important = [
        ('run_tests.gd', '기존 기본 기능', '기존 기능의 계산·저장·복원'),
        ('shield_lab_tests.gd', '자기 방패 실험실', '기존 작은 실험의 계산 결과 유지'),
        ('shield_lab_ui_tests.gd', '실험실 설정과 표시', '설정·결과 표시 동작'),
        ('native_acceleration_tests.gd', '계산 가속 경로', '일반 계산과 가속 계산의 일치'),
        ('shield_fidelity_tests.gd', '새 물리 모델', '내부 침투 기준 1개 미달을 포함'),
        ('shield_sampling_tests.gd', '입자 표본과 경로 비교', '목표 표본 유지·추가 형상/상태 비교'),
    ]
    by_name = {r['test']: r for r in tests}
    key_rows = []
    for name, title, meaning in important:
        passed, failed = test_counts(by_name[name])
        key_rows.append(f'| {title} | {passed} | {failed} | {meaning} |')
    all_rows = []
    for row in tests:
        counts = test_counts(row)
        if row.get('expected_skip'):
            result, state = '화면을 띄워야 하는 검사로 이번 실행에서 생략', '생략'
        elif counts:
            result = f'통과 {counts[0]}개 · 실패 {counts[1]}개'
            extra = row['summary'].split(';', 1)
            if len(extra) == 2:
                result += ' (' + extra[1].strip().replace('max printed offset', '출력 좌표의 최대 차이') + ')'
            state = '통과' if row['passed'] else '**실패 유지**'
        else:
            result, state = '정상 실행 확인 · 별도 항목 수 출력 없음', '통과'
        all_rows.append(f"| `{row['test']}` | {result} | {state} |")

    peak = omni['pressure_peak']
    peak_time = dt.datetime.fromtimestamp(peak['utc_s'], dt.timezone.utc)
    theory = analysis['comparison_theory']
    diagnostics = [
        ('기존 작은 칸의 가중 입자 수', '3.1786321193158561×10²². 실제 많은 입자를 대표하도록 가중한 값이다.'),
        ('휘어진 경계의 방향 진단', f"64점의 절댓값(Bn)/절댓값(B) 중앙값 {fields['boundary']['median_abs_bn_over_b']:.6f}, 95백분위 {fields['boundary']['p95_abs_bn_over_b']:.6f}. Bn은 경계에 수직인 자기장 성분이다. 지표의 대상은 자기장의 방향이다."),
        ('외부 자기장 0인 단순 입자 진단', '최대 상대 운동에너지 변화 3.44×10⁻¹⁵. 계산에 의한 에너지 변화가 매우 작았다.'),
        ('외부 자기장 5 nT인 단순 입자 진단', '첫 반사 이후 상류 전기장의 영향까지 포함한 최대 상대 변화는 1.37295다. 전기장이 입자에 한 일을 포함하므로 전기장 0인 에너지 보존 오차와 구분한다.'),
        ('노출면의 입자 흐름량', f"계산값 {scientific(exposure['observed_flux_m2_s'])}, 기대값 {scientific(exposure['expected_flux_m2_s'])}, 계수 표준오차 {scientific(exposure['counting_sigma'])} m⁻²s⁻¹. OFF/ON 통과는 각 {exposure['result']['off_crossings']}/{exposure['result']['on_crossings']}개, 추적 중단 합계 6개."),
        ('OMNI 비교의 자세한 차이', f"중앙값 {omni['median_absolute_difference_pct']:.5f}%, 최대 {omni['maximum_absolute_difference_pct']:.5f}%. 전자 온도 {omni['assumed_te_k']:,.0f} K는 가정한 값이다."),
        ('태양풍 압력이 가장 클 때', f"동압 {peak['dynamic_pressure_npa']:.5f} nPa, 프로그램 경계 {peak['balance_r0_rp']:.5f} Rp, Shue 경계 {peak['shue1998_r0_rp']:.5f} Rp."),
        ('같은 사건의 반사 위치', '반사 반경/그 위치의 경계 반경 중앙값 0.999101, 축 근처의 태양 방향 거리/코 거리 중앙값 0.998380. 경계 가까이에서 되돌아간 단순 입자 진단이다.'),
        ('달의 양성자 감소율', f"진공 {lunar_means['vacuum']:.8f}%, 가둔 {lunar_means['confined']:.8f}%. 진공 평균의 95% 구간 반폭은 약 0.329%포인트로, 두 모델의 명목상 차이 약 0.007%포인트보다 크다."),
        ('보호 폭에 따른 이론값', f"반폭 1 Rp: {scientific(theory['legacy']['required_moment'])}, 반폭 2 Rp: {scientific(theory['requested']['required_moment'])} A·m²."),
        ('마지막 저장본의 누적 시간', f"{saved['elapsed_s']:.3f}초. 실제 종료 시각은 미확인이다."),
    ]
    values = {
        'written_kst': dt.datetime.now(KST).strftime('%Y년 %m월 %d일 %H:%M 한국 시각'),
        'inner_off': int(inner['off_crossings']), 'inner_on': int(inner['on_crossings']),
        'inner_dt': f"{inner['final_dt_s']:g}", 'inner_retired': int(inner['overflow_retired']),
        'inner_verdict': '기준 미달' if inner['off_crossings'] > 1 else '기준 통과',
        'earth_radius_km': f'{radius/1000:,.0f}', 'satellite_distance_km': f'{12*radius/1000:,.0f}',
        'exposure_expected_short': scientific(exposure['expected_flux_m2_s'], 3),
        'exposure_observed_short': scientific(exposure['observed_flux_m2_s'], 3),
        'exposure_difference_pct': f"{100*(exposure['observed_flux_m2_s']/exposure['expected_flux_m2_s']-1):.1f}",
        'omni_median_short': f"{omni['median_absolute_difference_pct']:.2f}", 'omni_max_short': f"{omni['maximum_absolute_difference_pct']:.2f}",
        'omni_valid': int(omni['valid_rows']), 'omni_excluded': int(omni['excluded_rows']),
        'omni_verdict': '기준 통과' if omni['median_10pct_pass'] else '기준 미달',
        'peak_kst': peak_time.astimezone(KST).strftime('%H:%M'), 'peak_utc': peak_time.strftime('%H:%M'),
        'peak_balance_short': f"{peak['balance_r0_rp']:.2f}", 'peak_shue_short': f"{peak['shue1998_r0_rp']:.2f}",
        'lunar_vacuum_short': f"{lunar_means['vacuum']:.3f}", 'lunar_confined_short': f"{lunar_means['confined']:.3f}",
        'lunar_vacuum_reflected': beams['vacuum']['reflected_before_surface'], 'lunar_confined_reflected': beams['confined']['reflected_before_surface'],
        'comparison_rows': '\n'.join(comparison_rows), 'comparison_mean_short': f"{weak['mean_pct']:.2f}",
        'comparison_ci_low': f"{weak['ci_low_pct']:.2f}", 'comparison_ci_high': f"{weak['ci_high_pct']:.2f}",
        'estimate_rows': estimates, 'selected_cells': f"{int(plan['estimates'][-1]['estimate']['cells']):,}",
        'total_cells': f"{int(saved['total']):,}", 'completed_cells': len(rows),
        'unfinished_cells': f"{int(analysis['unfinished_cells']):,}", 'reliable_cells': reliable, 'excluded_cells': excluded,
        'comparison_cells': len(comparison), 'grid_cells': len(grid), 'grid_scope': scope,
        'run_status_text': status_text, 'selected_theory_points': len(analysis['theory_grid']), 'original_theory_points': len(analysis['theory_full_grid']),
        'test_files': len(tests), 'passed_files': sum(r['passed'] and not r.get('expected_skip') for r in tests),
        'skipped_files': sum(bool(r.get('expected_skip')) for r in tests), 'failed_files': sum(not r['passed'] for r in tests),
        'key_test_rows': '\n'.join(key_rows), 'all_test_rows': '\n'.join(all_rows),
        'diagnostic_rows': '\n'.join(f'| {title} | {description} |' for title, description in diagnostics),
        'exe_sha256': release['exe_sha256'],
    }
    template = Template(Path(__file__).with_name('completion_report_ko.template.md').read_text(encoding='utf-8'))
    report = template.substitute(values)
    target = ROOT / 'docs/SHIELD_FIDELITY_RESULT.md'
    target.write_text(report, encoding='utf-8')
    print(f'Readable report written: {target}; {len(rows)} saved cells; {len(tests)} test files. No particle calculations run.')


if __name__ == '__main__':
    main()
