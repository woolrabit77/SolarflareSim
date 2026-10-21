import React from "react";
import { DataComponent, DataTable, EvidenceChart, ReportSection, RichNarrative, useDataApp } from "../../data-app-public.jsx";
import { ReportDisclosure } from "../shared/ReportDisclosure.jsx";

const previews = {
  "https://www.spaceweather.gov/products/goes-magnetometer": {
    title: "NOAA GOES Magnetometer", source: "NOAA SWPC", approvedForReport: true,
    summary: "정지궤도 자기장 관측의 좌표·단위와 공식 JSON 자료를 설명합니다. 낮·밤 자기장 차이와 자기권 전류의 관계를 소개합니다.",
  },
  "https://agupubs.onlinelibrary.wiley.com/doi/abs/10.1029/98ja01103": {
    title: "Shue et al. (1998)", source: "Journal of Geophysical Research", approvedForReport: true,
    summary: "태양풍 동압과 IMF Bz에 따른 자기권 경계의 경험 모델입니다. 보고서에서는 독립 모델 기준으로 사용하며 실측 경계로 취급하지 않습니다.",
  },
  "https://zenodo.org/records/4628624": {
    title: "Gong et al. 공개 MHD 자료", source: "Zenodo", approvedForReport: true,
    summary: "마투야마–브룬 지자기 역전 시기의 태양풍·자기권 상호작용 해석 자료입니다. 현대 GOES 관측 및 2015년 사건과 다른 사례입니다.",
  },
};
function Prose({ id, children }) {
  return <RichNarrative id={`${id}:body`} value={children} sourcePreviews={previews} />;
}
function EvidenceValues({ lines }) {
  return <div className="evidence-readout" data-reviewed-rows>{lines.map((line, index) => <p key={index}>{line}</p>)}</div>;
}
export function ReportContent() {
  const { snapshot, reviewedRows, appTitle, canEdit, mode, setAppTitle, visible } = useDataApp();
  const { goes: g, boundary: b } = snapshot.audit;
  const minutes = reviewedRows("goes_minutes"), hours = reviewedRows("goes_hourly");
  const boundary = reviewedRows("boundary"), sensitivity = reviewedRows("goes_sensitivity");
  const f = (n, digits = 2) => Number(n).toFixed(digits);
  const bindings = { goes_minutes: minutes, boundary };
  return <article className="report-content" aria-label="태양풍 시뮬레이터 실측 비교 보고서">
    <header className="report-hero">
      <h1 data-data-app-title contentEditable={canEdit && mode === "edit"} suppressContentEditableWarning
        onBlur={canEdit && mode === "edit" ? event => setAppTitle(event.currentTarget.textContent.trim() || appTitle) : undefined}>{appTitle}</h1>
      <RichNarrative id="report:scope" className="report-deck"
        value="Solar Wind Lab · 실측 비교와 과학적 신뢰 범위 · 2026년 10월 17일\n\n기본 시험 입자 모형, 실제 관측 재생, 외부 MHD 결과를 구분해서 평가했습니다. 전체 정확도를 하나의 백분율로 환산할 근거는 아직 없습니다." />
    </header>

    {visible("report-summary") && <ReportSection id="report-summary" title="핵심 결과" queryId="goes_minutes"
      queryIds={["goes_minutes", "boundary"]} sourceRowsByQuery={bindings} showHeading={false}>
      <RichNarrative id="report-summary:heading" value="## 핵심 결과" />
      <DataTable label="계산 결과 요약" searchable={false} rows={[
        { comparison: "GOES 실측 · 기본 모형 범위 밖", result: `${f(g.outside_percent)}%`, meaning: "같은 위치·입력의 예측 오차율 아님" },
        { comparison: "낮쪽 경계 · 경험 모델과 상대 차이 중앙값", result: `${f(b.median_abs_difference_percent)}%`, meaning: "실측 경계가 아닌 Shue 모델 기준" },
        { comparison: "위성 차폐율 · 위도별 영향", result: "실측 정확도 미측정", meaning: "현재 지정장 2D 시험 입자 통계" },
      ]} columns={[{ key: "comparison", label: "비교" }, { key: "result", label: "결과" }, { key: "meaning", label: "해석 범위" }]} />
      <Prose id="report-summary">{`- **실측 자기장의 절반가량이 기본 모형의 범위 밖입니다.** 기본 쌍극자와 IMF로 표현할 수 있는 범위를 넓게 허용한 검사입니다.
- **낮쪽 경계는 경험 모델보다 작습니다.** 비교 대상도 모델이며, 전체 실측 오차율로 해석하면 안 됩니다.
- **위성 차폐율과 위도별 영향의 실측 정확도는 미측정입니다.** 관측 재생이나 GPU·CPU 수치 일치만으로 실제 성능을 입증할 수 없습니다.`}</Prose>
    </ReportSection>}

    {visible("goes-findings") && <ReportSection id="goes-findings" title="실제 위성 자기장과의 비교" queryId="goes_minutes" sourceRows={minutes} showHeading={false}>
      <EvidenceValues lines={[
        `실측 총 자기장: ${f(g.min_nt)}–${f(g.max_nt)} nT · 중앙값 ${f(g.median_nt)} nT`,
        `모형 총 자기장 범위: ${f(g.model_min_nt)}–${f(g.model_max_nt)} nT · 범위 밖 ${g.outside_count.toLocaleString("en-US")} / ${g.valid_records.toLocaleString("en-US")}점 (${f(g.outside_percent)}%)`,
        `실측에서 모형 범위까지의 최소 거리: 전체 평균 ${f(g.mean_envelope_gap_nt)} nT · 최대 ${f(g.max_envelope_gap_nt)} nT`,
      ]} />
      <Prose id="goes-findings">{`## 실측 자기장 범위를 기본 모형이 모두 담지는 못합니다

GOES-19의 2026-10-10 08:14부터 10-17 08:12 UTC까지 1분 관측을 사용했습니다. 원본 10,068점 중 분사기 작동 또는 불명 표지가 있는 74점을 제외해 9,994점을 비교했습니다. 잠정 실시간 자료이므로 이 필터만으로 연구용 최종 보정 품질을 보증하지 않습니다. [NOAA 관측 설명](https://www.spaceweather.gov/products/goes-magnetometer)

지구 표면 적도장 30 µT, 지구 반경 6,371 km, 관측 반경 42,164 km, 인공 위성장 OFF로 고정했습니다. 쌍극자와 IMF의 모든 방향을 허용한 보수적 범위입니다.

범위 안의 값은 최소 거리를 0으로 두므로, 이 값은 불일치의 보수적 하한 진단입니다. **평균 절대 예측 오차(MAE)가 아닙니다.** 실제 궤적과 해당 시각의 태양풍을 맞춰 계산하지 않았고, 기본 조건이 관측 당시 조건과 동일하다고 가정하지 않았습니다.`}</Prose>
    </ReportSection>}

    {visible("goes-trend") && <EvidenceChart id="goes-trend" queryId="goes_hourly" title="GOES 시간별 실측 중앙값과 기본 모형의 범위 (nT)"
      rows={hours} sourceRows={hours} height={340}
      spec={{ type: "line", x: "time", y: "goes_median_nt", fields: ["goes_median_nt", "model_min_nt", "model_max_nt"],
        stackable: false, valueDecimals: 2, yLabel: "nT", xLabel: "UTC",
        legend: { labels: { goes_median_nt: "GOES-19 · 시간별 중앙값", model_min_nt: "모형 하한", model_max_nt: "모형 상한" } } }}>
      <RichNarrative id="goes-trend:caption" value="유효 1분 관측을 UTC 한 시간씩 묶은 중앙값입니다. 처음과 마지막 시간은 부분 구간입니다. 이탈 비율은 평균화 전 1분 자료 전체에서 계산했습니다. 보조 선은 실측 위치의 예측 곡선이 아닙니다." />
    </EvidenceChart>}

    {visible("goes-sensitivity") && <DataComponent id="goes-sensitivity" kind="table" title="반경 가정을 넓혀도 차이는 남습니다"
      queryId="goes_sensitivity" sourceRows={sensitivity} displayRows={sensitivity}>
      <DataTable rows={sensitivity} searchable={false} label="관측 반경 가정의 민감도" columns={[
        { key: "radius_tolerance_percent", label: "반경 허용 폭 (%)", renderCell: value => `±${f(value, 0)}` },
        { key: "low_nt", label: "하한 (nT)", renderCell: value => f(value) },
        { key: "high_nt", label: "상한 (nT)", renderCell: value => f(value) },
        { key: "outside_percent", label: "범위 밖 관측 (%)", renderCell: value => f(value) },
      ]} />
      <RichNarrative id="goes-sensitivity:caption" value="±1%는 반경 가정의 민감도 분석이며, 실측 궤도 오차를 뜻하지 않습니다. 두 행 모두 같은 유효 관측 9,994점을 사용합니다. 범위 안에 있다는 사실도 시각별 일치를 뜻하지 않습니다." />
    </DataComponent>}

    {visible("boundary-findings") && <ReportSection id="boundary-findings" title="경험 경계와의 차이" queryId="boundary" sourceRows={boundary} showHeading={false}>
      <EvidenceValues lines={[
        `반경 중앙값: 현재 ${f(b.app_median_rp)} Rp · Shue ${f(b.shue_median_rp)} Rp`,
        `평균 부호 차이 ${f(b.signed_mean_difference_rp)} Rp · MAE ${f(b.mae_rp)} Rp · RMSE ${f(b.rmse_rp)} Rp`,
        `절대 상대 차이: ${f(b.min_abs_difference_percent)}–${f(b.max_abs_difference_percent)}% · 중앙값 ${f(b.median_abs_difference_percent)}%`,
      ]} />
      <Prose id="boundary-findings">{`## 낮쪽 경계는 경험 모델보다 작게 계산됩니다

2026-10-16 05:43–06:37 UTC의 저장된 NOAA 태양풍 55점에 대해 현재 압력 균형 반경과 [Shue et al. (1998)](https://agupubs.onlinelibrary.wiley.com/doi/abs/10.1029/98ja01103)의 낮쪽 경계 반경을 비교했습니다. 이전에 성공한 계산 결과를 재사용했습니다.

모든 점에서 현재 값이 작습니다. 1 Rp는 지구 반경 6,371 km입니다.

**두 모델 사이의 차이입니다.** 해당 시각의 실제 경계 통과 관측으로 계산한 오차가 아닙니다. 짧은 연속 구간의 55점을 독립 사건 55개로 해석할 수도 없습니다. 경험 모델 숫자에 맞춰 반경을 임의로 키우는 보정은 하지 않았습니다.`}</Prose>
    </ReportSection>}

    {visible("boundary-trend") && <EvidenceChart id="boundary-trend" queryId="boundary" title="같은 태양풍 입력에서 계산한 낮쪽 경계 (Rp)"
      rows={boundary} sourceRows={boundary} height={300}
      spec={{ type: "line", x: "observation_time", y: "app_pressure_balance_rp", fields: ["app_pressure_balance_rp", "shue98_empirical_r0_rp"],
        stackable: false, valueDecimals: 3, yLabel: "Rp", xLabel: "태양풍 관측 시각 · UTC",
        legend: { labels: { app_pressure_balance_rp: "현재 압력 균형", shue98_empirical_r0_rp: "Shue 1998 · 경험 모델" } } }} />}

    <section className="report-section"><Prose id="model-limits">{`## 그래픽과 수치 일치가 실제 자기권의 재현을 보증하지는 않습니다

시험 입자 모드는 외부에서 지정한 자기장·전기장 안에서 입자를 적분합니다. 입자의 전류가 지구장을 밀어내거나, 낮쪽 압축과 밤쪽 꼬리를 스스로 형성하도록 장을 다시 풀지 않습니다. 충격파 뒤 감속·가열, 재연결, 이온층·대기 상호작용도 계산하지 않습니다. 이런 차이는 렌더링을 빠르게 해도 남습니다.

위도 그래프는 2D 자오선 단면의 표면 충돌 통계입니다. 3D 위도 고리 전체의 관측 플럭스로 환산할 자료가 없으므로 실제 위도별 도달량·오로라·인공 위성 차폐 성능의 오차율은 **미측정**입니다. 실측 0 또는 오차 0으로 처리하지 않았습니다.

관측 재생의 기본 OMNI 사건은 2015-03-17 자료입니다. 145시각 중 원본 관측 표지가 모두 유효한 114시각만 사용하고, 보간 표지의 31시각은 결측으로 유지합니다. 실제 입력을 보여 주는 기능이며, 그 입력에 대한 자기권 반응 예측은 아닙니다.

외부 3D MHD 보기는 [Gong et al.의 공개 해석 결과](https://zenodo.org/records/4628624)를 표시합니다. 약 765 ka 전 지자기 역전의 정상상태 사례이므로 현대 GOES 관측이나 2015년 OMNI 사건과 직접 짝지을 수 없습니다. 65 × 41 × 21 표시 격자에서 보간해 그리며, 원래 해석기의 오차를 새로 검증한 결과는 아닙니다.`}</Prose></section>

    <section className="report-section"><Prose id="what-next">{`## 다음 정확도 개선은 현대 사건을 맞춰 비교하는 단계입니다

같은 현대 사건의 3D MHD 시간열, 실측 위성 궤적, 동시각 태양풍 입력을 묶으면 같은 위치·시각·좌표에서 자기장 B, 유속, 밀도의 편향·MAE·RMSE를 계산할 수 있습니다. 경계 통과 시점과의 비교도 필요합니다. 현재 도구에는 MHD 재생과 3D 가상 관측기 내보내기가 마련돼 있습니다.

인공 위성 차폐율을 실제 성능으로 판단하려면 인공장에 반응하는 플라스마·장 계산과 해당 크기에 유효한 물리 모델이 추가로 필요합니다. 현대 사건의 기본 지구 검증을 확보한 뒤 위성 효과를 분리하는 순서가 타당합니다.

이번에는 설정 패널을 연 채 재생·정지할 고정 버튼과 단축키를 추가하고 오른쪽 분류·스크롤·높이를 정리했습니다. 물리식을 관측 숫자에 맞춰 변경하지 않았습니다.`}</Prose></section>

    {visible("report-methods") && <ReportSection id="report-methods" title="자료와 계산 방법" queryId="goes_minutes"
      queryIds={["goes_minutes", "boundary"]} sourceRowsByQuery={bindings}>
      <ReportDisclosure id="report-methods:details" label="계산식·자료 품질·재현 방법 펼치기">
        <Prose id="report-methods">{`### 자기장 범위

중심 쌍극자의 자기장 크기는 B₀(Rp/r)³√(1+3cos²θ)입니다. 모든 θ를 허용하면 B₀(Rp/r)³부터 2B₀(Rp/r)³까지입니다. 여기에 5 nT IMF의 방향도 자유롭게 허용해 하한에서 5 nT를 빼고 상한에 5 nT를 더했습니다. 실제 방향에서 가능한 값보다 넓은 보수적 범위이며, 인공 위성장·폭풍은 껐습니다. 기본 조건이 관측 당시 조건과 같다는 가정은 하지 않습니다.

범위까지의 거리 d=max(하한−실측, 실측−상한, 0), 범위 이탈 비율은 d>0인 유효 관측 수/전체 유효 관측 수입니다. 반경 ±1%에서는 큰 반경의 하한과 작은 반경의 상한을 사용했습니다. 결측을 보간하거나 0으로 채우지 않았습니다.

### 경계 비교

현재 모형은 열압·자기압을 포함한 압력 균형, Shue 기준은 양성자 동압과 GSM Bz를 사용합니다. 전자 온도 관측이 없어 Te=Ti로 둔 기존 감사 조건입니다. 서로 다른 식의 비교로 읽어야 합니다. 동압 계산의 일치는 같은 입력의 단위·식 일치이며 자연현상 정확도는 아닙니다.

### 재현과 검증

원본 JSON·SHA256·시각 범위·필터·계산 방법은 각 그래프의 자료 메뉴에서 확인할 수 있습니다. 로컬 tools/build-fidelity-report.py는 저장한 원본으로 분석 결과를 재생성하며 인터넷 자료를 갱신하지 않습니다. 결과는 docs/validation/fidelity-audit-20261017.json에 저장했습니다.

이전 CPU/CUDA 일치 검증은 재실행하지 않았습니다. 동일 방정식의 수치 일치를 독립 관측의 물리 검증과 구별했습니다.`}</Prose>
      </ReportDisclosure>
    </ReportSection>}
  </article>;
}
