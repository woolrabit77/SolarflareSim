"""Render the requested seven-part result from saved evidence, including failures."""
from __future__ import annotations

import datetime as dt
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VALIDATION = ROOT / "docs/validation"


def read(name: str):
    return json.loads((VALIDATION / name).read_text(encoding="utf-8-sig"))


def value(number) -> str:
    return "미확인" if number is None else f"{number:.6g}"


def main() -> None:
    analysis = read("shield-reference/analysis.json")
    saved = analysis["source_checkpoint"]
    rows = saved["results"]
    fields = read("shield-fidelity-fields.json")
    exposure = read("shield-exposure-probe.json")
    inner = read("shield-inner-gate-refinement.json")["result"]
    omni = read("shield-omni-20150317.json")["summary"]
    lunar = read("shield-lunar.json")
    beams = read("shield-lunar-beams.json")["reports"]
    tests = read("shield-fidelity-regression-20261026/results.json")
    release = read("shield-fidelity-release.json")
    plan = read("shield-reference/plan.json")
    interrupted = analysis.get("run_status", {}).get("status") == "interrupted"
    stopped = saved["complete"] or saved["cancelled"] or interrupted
    state = "중단 확인 · 부분 결과로 종료 정리" if interrupted else "전체 격자 종료" if saved["complete"] else "실행 종료 · 부분 결과" if stopped else "계산 진행 중 · 중간 결과"
    reliable = sum(bool(row.get("numerically_reliable")) and not row.get("error") for row in rows)
    bad = sum(not row.get("numerically_reliable", True) or bool(row.get("error")) for row in rows)
    comparison = [row for row in rows if row.get("comparison")]
    grid_rows = [row for row in rows if not row.get("comparison")]
    grid_groups = sorted({(row["geometry"], row["distance_m"], row["level"]) for row in grid_rows})
    grid_scope = "; ".join(f"{geometry}·{distance/saved['spec']['base']['radius_m']:.2f} Rp·{level}" for geometry, distance, level in grid_groups) or "없음"
    passed_files = sum(bool(test["passed"]) and not test.get("expected_skip", False) for test in tests)
    skipped_files = sum(bool(test.get("expected_skip", False)) for test in tests)
    failed_files = sum(not test["passed"] for test in tests)
    lines = [
        "# 자기 방패 물리 신뢰도 작업 결과", "",
        f"상태: {state}. 기록 {dt.datetime.now(dt.timezone.utc).isoformat(timespec='seconds')}.", "",
        "구현과 지정 검증을 수행했다. 내부 게이트의 거의 0 조건은 미달로 남겼다. 장을 가둔 처방으로 기존 과대평가가 해소됐다는 근거는 얻지 못했다. 미실행·미완료 입자 조건은 미확인으로 표시한다.", "",
        "## 1. 가둔 모델과 A-4", "",
        "- 진공 기본 경로와 기존 수치: `run_tests` 72/0, `native_acceleration_tests` 25/0, `shield_lab_tests` 22/0. 기존 작은 칸 OFF 54·ON 0·가중 입자 수 3.1786321193158561×10²²를 유지했다.",
        "- 가둔 경계 외부는 IMF와 상류 대류 E, 내부는 원천·영상 장과 E=0이다. 평면 접선 코 장 2배·평면 법선 장 소거, GDScript/Native CPU/실제 CUDA 경로 일치 검사를 통과했다.",
        f"- 지구 장 ON 내부 x=−1.1 Rp: 최종 dt={value(inner['final_dt_s'])} s, 퇴역 {int(inner['overflow_retired'])}개인데도 OFF/ON 각 {int(inner['off_crossings'])}/{int(inner['on_crossings'])}개 통과. 작은 칸 기준 ≤1개에 미달이며 새 검사 실패를 유지했다.",
        f"- 곡면 64점 |Bn|/|B|: 중앙값 {value(fields['boundary']['median_abs_bn_over_b'])}, 95백분위 {value(fields['boundary']['p95_abs_bn_over_b'])}. 평면 영상 처방은 곡면 전체에서 Bn=0을 만족하지 않는다.",
        "- IMF=0 냉각 빔의 최대 상대 에너지 변화 3.44×10⁻¹⁵. IMF=5 nT에서 첫 반사 이후 상류 대류 E에 의한 변화까지 포함한 최대값 1.37295는 E=0 보존 오차와 구분했다.", "",
        "[장·에너지·내부 게이트 상세 검증](SHIELD_FIDELITY_VALIDATION.md)", "",
        "## 2. 지구 자기권 노출", "",
        f"노출면 OFF 플럭스 {value(exposure['observed_flux_m2_s'])} m⁻²s⁻¹, 상류 플럭스×투영 폭/곡선 길이의 기대값 {value(exposure['expected_flux_m2_s'])} m⁻²s⁻¹이다. 계수 표준오차 {value(exposure['counting_sigma'])}이며 95% 범위의 일치 기준을 통과했다. OFF/ON 각 83개 통과, 수치 퇴역 합계 6개다. 이는 경계 직전의 유입 확인이며, 내부 침투 기준의 미달을 없애지 않는다.", "",
        "원자료: `validation/shield-exposure-probe.json`, `validation/shield-inner-gate-refinement.json`.", "",
        "## 3. 실측 기준 사례", "",
        f"OMNI 2015-03-17 원 측정 플래그가 확인된 {int(omni['valid_rows'])}행을 쓰고 {int(omni['excluded_rows'])}행은 제외했다. Shue 경험식과의 절대 상대 차이는 중앙값 {value(omni['median_absolute_difference_pct'])}%, 최대 {value(omni['maximum_absolute_difference_pct'])}%로 중앙값 ≤10% 기준을 통과했다. 동압 최대 19.35941 nPa의 11:30 UTC에서 압력 균형 6.55761 Rp, Shue 7.33156 Rp였다. Shue는 관측 횡단에 맞춘 경험식이며 이 사건의 직접 관측 경계를 대조한 값은 아니다. 전자 온도 150,000 K를 가정했다.", "",
        "![OMNI 코 거리 시계열](validation/shield-omni-20150317.png)", "",
        "같은 사건의 짧은 냉각 빔 진단에서 64개 중 63개가 2 s 안에 처음 반사됐고 퇴역은 0개였다. 반사 반경/국소 Shue 경계 반경 중앙값 0.999101, 축 근처 −x/r₀ 중앙값 0.998380이다. 관측된 열적 입자 분포의 검증은 아니다.", "",
        "달 사례는 Wieser et al. (2010), DOI [10.1029/2009GL041721](https://doi.org/10.1029/2009GL041721), Gerasimovic 부근의 Crisium 대척점이다. 공개 논문의 표면 약100 nT·30 km 고도 약20 nT·영역 지름 약360 km·입사580 eV·동압1.0–1.5 nPa를 근사했다.", "",
        "| 관측량 / 계산량 | 문헌 | 진공 | 가둔 |",
        "|---|---:|---:|---:|",
        "| 150–600 eV ENA 감소 | >50% | ENA 미계산 | ENA 미계산 |",
    ]
    lunar_means = {model: statistics.mean(row["eta_particle_pct"] for row in lunar["rows"] if row["field_model"] == model) for model in ["vacuum", "confined"]}
    beam_by_model = {row["field_model"]: row for row in beams}
    lines += [
        f"| 양성자 플럭스 감소, seed 5 | 같은 관측량 아님 | {value(lunar_means['vacuum'])}% | {value(lunar_means['confined'])}% |",
        f"| 표면 전 냉각 빔 반사 | 같은 분모 관측 없음 | {int(beam_by_model['vacuum']['reflected_before_surface'])}/1000 | {int(beam_by_model['confined']['reflected_before_surface'])}/1000 |", "",
        "ENA와 양성자는 다른 관측량이다. 일정 중성화 수율을 추가 가정한 대용량 해석에서도 두 모델 모두 약50%p 어긋난다. 진공의 명목상 약0.007%p 우위는 seed 평균의 95% 반폭 약0.329%p보다 작아 순위를 뒷받침하지 않는다. 전자–이온 분리 전기장·표면 중성화·계측 응답의 누락을 남긴 실패 사례다. [입력·가정·논문 출처](SHIELD_FIDELITY_VALIDATION.md)", "",
        "## 4. 12 Rp·조용함의 세 모멘트 비교", "",
        f"행성 장 OFF, 측정면 반폭 2 Rp, 각 모델·모멘트 seed 5개. 필수 비교 {len(comparison)}/30칸이다.", "",
        "| 모멘트 A·m² | 진공 전체 칸 참고 평균 η | 가둔 전체 칸 참고 평균 η | 수치 유효 seed 진공 / 가둔 |",
        "|---:|---:|---:|---:|",
    ]
    for moment in [1e20, 3e21, 3e22]:
        groups = [[row for row in comparison if row["moment"] == moment and row["field_model"] == model] for model in ["vacuum", "confined"]]
        means = [statistics.mean(row["eta_particle_pct"] for row in group) if group else None for group in groups]
        eligible = [sum(bool(row.get("numerically_reliable")) for row in group) for group in groups]
        lines.append(f"| {value(moment)} | {value(means[0])}% | {value(means[1])}% | {eligible[0]}/5 / {eligible[1]}/5 |")
    theory = analysis["comparison_theory"]
    lines += [
        "", "10²⁰ A·m² 가둔 모델의 수치 유효 평균은82.52325%, Student t 95% 구간80.46–84.59%다. 다른 다섯 조건의25개 seed는 퇴역 비율이5%를 넘어 정량 평균·최소 모멘트에서 제외됐다. 이 표의 참고100%를 차폐 성능의 확정값으로 쓰지 않는다. 여섯 조건 모두 유체 영역이며 시험 입자 해석 신뢰도는 낮음이다.", "",
        f"지시서의 이론 필요 모멘트1.45×10²¹은 반폭1 Rp에서 {value(theory['legacy']['required_moment'])} A·m²로 재현된다. 요청된 반폭2 Rp에서는 {value(theory['requested']['required_moment'])} A·m²다. 보호 폭의 차이이며 모델 개선 효과가 아니다. 작은 모멘트의 가둔η가 여전히 약83%여서 과대평가 해소는 확인되지 않았다.", "",
        "## 5. 기준 실행 범위와 시간", "",
        f"{'마지막 저장본의 검증된 누적 벽시계' if interrupted else '실제 누적 벽시계'} {saved['elapsed_s']/3600:.6f}시간 ({saved['elapsed_s']:.3f}초). 완료 {len(rows)}/{int(saved['total'])}칸, 미완료 {int(analysis['unfinished_cells'])}칸이다. 완료 칸 중 수치 퇴역 기준 통과 {reliable}칸, 제외 {bad}칸. 원래 전체 격자의 종료 여부와 한도 내 부분 실행을 구분한다.", "",
        *(["실행 세션 소실과 Godot 프로세스0개를 확인했다. 마지막 저장 후 실제 종료 시각·원인은 미확인이며, 6시간 정상 종료를 확인한 것으로 쓰지 않는다. 원래 절대 기한이 지난 뒤여서 추가 입자 계산은 하지 않았다. 원본 체크포인트를 고치지 않고 별도 run-status.json에 SHA256과 중단 관측을 보존했다.", ""] if interrupted else []),
        f"완료 입자 칸은 필수 비교{len(comparison)}칸과 격자{len(grid_rows)}칸이다. 수집된 격자 조건은 {grid_scope}이다. 그 밖의 미실행·미완료 입자η와 최소 모멘트는 미확인이다. 해석 이론점만으로 이를 채우지 않는다.", "",
        "| 허용 축소 단계 | 예상 칸 수 | 예상 시간 |", "|---|---:|---:|",
    ]
    labels = ["전체 8모멘트", "L1 극심함 제외", "L1 강함 추가 제외", "다중극자 L1 추가 제외", "모멘트 8→6점"]
    for stage in plan["estimates"]:
        lines.append(f"| {labels[int(stage['stage'])]} | {int(stage['estimate']['cells'])} | {stage['estimate']['wall_s']/3600:.3f}시간 |")
    lines += [
        "", "모든 허용 축소 뒤에도 예상45.337시간이라 정량 표본을 약화하거나 추가 조건을 버리지 않고 6시간 실행 한도를 설정해 부분 결과를 보존했다. 별도 세 모멘트 비교30칸을 더해 선택1710+비교30=1740칸이다. 초기 상한이 있던7개 칸은 별도 보존하고 현재 집계에 섞지 않았다. 최초 실행·계획 수정·재시작 간격까지 한도에 포함하도록 구현했다.", "",
        "seed5·OFF 기대 통과400·tracers300, dt0.5→0.25→0.125 s의 최대2회 재실행이다. 수치 신뢰 부족 및 불완전 seed 점을 최소값에서 제외했다. 최소 모멘트는 CI하한 기준·평균 로그 보간·평면 그림자 이론을 별도로 기록했다. 선택된114개 및 원래 축 전체192개 해석점은 입자 계산을 대신하지 않는다. 토로이드는 모든 조건에서 외부장 없음이다.", "",
        "[최소 모멘트·조건별 적용 영역·제외 칸 표](SHIELD_REFERENCE_RUN.md), 원자료 `validation/shield-reference/`.", "",
        "## 6. 파일별 검사와 전달", "",
        f"검사 스크립트 {len(tests)}개: 실행 통과 {passed_files}개, 기존 headless 렌더 생략 {skipped_files}개, 신규 물리 기준 실패 {failed_files}개다. 첫 회귀에서 기록 메타데이터 enum을 거부한3개를 수정한 뒤 관련 검사만 재실행했다. 최초 로그와 수정 후 로그를 모두 보존했다. 성공한 전체 검사를 반복하지 않았다.", "",
        "| 파일 | 최종 결과 |", "|---|---|",
    ]
    for test in tests:
        label = "생략" if test.get("expected_skip") else "통과" if test["passed"] else "실패 유지"
        lines.append(f"| `{test['test']}` | {label} · {test['summary']} |")
    lines += [
        "", f"배포 파일은 `build/SolarWindLab.exe`다. 실험실·`--classic` 두 시작 검사 exit0, 배포 DLL과 원본 DLL의 SHA256이 같다. EXE SHA256: `{release['exe_sha256']}`. headless 시작은 스크립트 적재 확인이며 실제 화면·조작의 시각 검증을 뜻하지 않는다. [검사 범위와 전체 로그](SHIELD_FIDELITY_TESTS.md), [독립 Standards/Spec 검토](SHIELD_FIDELITY_REVIEW.md).", "",
        "## 7. 남은 한계와 미확인", "",
        "- 위치2D·속도3성분으로 경도 방향 이동과 3D 우회를 재현하지 않는다.",
        "- 고정α=0.58 Shue 함수형과 평면 영상 쌍극자를 결합했다. 큰 곡면 법선 장이 남고 자가 일관 전류·재결합·경계층을 계산하지 않는다. 위성 코가 행성 경계 안이면 위성 진공 규칙을 쓰는 중첩 근사다.",
        "- 운동론의 전자–이온 분리 전기장, 표면 중성화, 충격파·자기초 감속이 없다. 냉각 빔과 prescribed E 에너지 진단을 관측 입자 분포 검증으로 확대하지 않는다.",
        "- 내부 게이트 침투의 성분·궤적별 원인 분해, 불완전 격자의 입자η·최소 모멘트, 두 렌더 캡처 및 실제 화면·사용자 조작은 미확인이다.",
        "- 수치 유효성과 물리 타당성은 다르다. 유체 영역은 가둔 모델 우선, 비자화 산란은 진공을 한쪽 경계로, 전이는 두 값의 범위로만 읽는다. 통계 구간은 물리 모형 오차를 포함하지 않는다.", "",
        "압축 계수나α를 관측에 맞춰 조절하지 않았고 실패 기준도 낮추지 않았다. 기존 진공 기본값과 고전 화면을 유지했다.",
    ]
    target = ROOT / "docs/SHIELD_FIDELITY_RESULT.md"
    target.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Seven-part result: {state}; {len(rows)} cells, {passed_files}/{skipped_files}/{failed_files} test files")


if __name__ == "__main__":
    main()
