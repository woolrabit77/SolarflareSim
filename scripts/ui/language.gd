extends RefCounted
const TEXT := {
	"Coordinate grid":"좌표 격자", "Coordinate readout":"좌표 정보",
	"SCENARIO":"실험 설정", "LIVE MEASUREMENTS":"실시간 관측", "SOLAR WIND LAB":"SOLAR WIND LAB",
	"Save settings":"저장", "Load settings":"불러오기", "Export CSV + JSON":"데이터 내보내기",
	"Apply & reset":"설정 적용 · 다시 시작", "Reset view":"전체 보기", "Planet":"행성 보기", "Satellite":"위성 보기",
	"Planetary environment":"행성", "Solar wind":"태양풍", "Artificial magnetic satellite":"위성", "Solar storm / CME":"폭풍", "Numerics & measurement gate":"수치·측정",
	"Mean radius":"행성 반지름", "Sun–planet distance":"태양까지 거리", "Equatorial dipole field":"적도 자기장", "Dipole angle in plane":"자기축 방향", "Advanced planet parameters":"고급 행성 설정", "Mass":"질량", "Dipole out-of-plane tilt":"자기축 평면 밖 기울기",
	"Mercury":"수성", "Venus":"금성", "Earth":"지구", "Mars":"화성", "Jupiter":"목성", "Saturn":"토성", "Uranus":"천왕성", "Neptune":"해왕성",
	"Quiet":"조용함", "Moderate":"보통", "Severe":"강함", "Extreme":"극심함", "Custom":"사용자 설정",
	"Bulk speed":"태양풍 속도", "Ion density at 1 AU":"1 AU 기준 이온 밀도", "Ion temperature at 1 AU":"1 AU 기준 이온 온도", "IMF magnitude at 1 AU":"1 AU 기준 행성간 자기장", "IMF angle in plane":"행성간 자기장 방향", "Advanced plasma properties":"고급 입자 설정",
	"Protons":"이온", "Electrons":"전자", "Both":"이온 + 전자", "Propagation angle":"태양풍 진행 방향", "IMF out-of-plane tilt":"행성간 자기장 평면 밖 기울기", "Electron temperature at 1 AU":"1 AU 기준 전자 온도", "Ion mass":"이온 질량", "Ion charge":"이온 전하",
	"Dipole":"쌍극자", "Toroidal":"토로이드", "Multipole":"다중극자", "Fixed axis":"태양–행성 축 고정", "L1 region":"태양–지구 L1 부근", "GEO orbit":"지구 정지궤도 거리 · 원운동",
	"Sunward distance from center":"행성 중심에서 태양 방향 거리", "Source radius / toroid major R":"자기장원 반지름", "Dipole moment":"자기 쌍극자 모멘트", "Equivalent equatorial B at source radius":"자기장원 표면의 등가 자기장", "Magnetic axis angle":"자기장 방향", "Advanced field geometry":"고급 자기장 구조", "Axis out-of-plane tilt":"자기장 평면 밖 기울기", "Transverse position":"위성 가로 위치", "Toroid NI":"토로이드 전류 × 감은 수", "Initial GEO orbital phase":"정지궤도 초기 위치",
	"Enable propagating CME slab":"CME 폭풍 사용", "Release at local upstream plane":"계산 영역 입구에서 시작", "Slab duration":"폭풍 지속 시간", "Front / disturbed bulk speed":"폭풍 진행 속도", "Density enhancement":"밀도 배율", "IMF enhancement":"자기장 배율", "Temperature enhancement":"온도 배율", "Disturbed IMF angle":"폭풍 자기장 방향",
	"Physics time step":"수치 시간 간격", "Maximum gyro angle/substep":"부분 단계당 최대 회전각", "Substeps per particle/tick":"입자당 최대 부분 단계", "Initial tracers per species":"종류별 초기 추적 입자 수", "Random seed":"난수 시드", "Measurement plane x":"측정 경계 x 위치", "Gate half-height":"측정 경계 반높이", "Upstream extent (minimum)":"태양 방향 영역 크기", "Downstream extent":"행성 뒤쪽 영역 크기", "Domain half-height":"계산 영역 반높이",
	"Visualization layers & field selection":"표시 레이어", "Field:":"자기장:", "Combined":"합성장", "Field lines":"자기력선", "Field map":"자기장 세기", "Particles":"입자 궤적", "Impacts":"표면 충돌", "Boundaries":"추정 경계", "Indicators":"천체·위성", "OFF overlay":"OFF 궤적 중첩", "Solar flare (illustrative)":"태양 플레어 · 시각 효과", "Infrared":"적외선", "Visible":"가시광선", "Ultraviolet":"자외선", "X-rays":"X선", "Gamma rays":"감마선",
	"Play / Resume":"▶ 재생", "Pause":"Ⅱ 일시정지", "Step":"한 단계", "Reset":"초기화", "Speed":"진행 속도", "Record":"● 기록", "Stop recording":"■ 기록 종료", "Replay 15 FPS":"기록 재생 · 15 FPS", "Save recording":"기록 저장", "Load recording":"기록 불러오기", "◀ Frame":"◀ 이전", "Frame ▶":"다음 ▶", "Continue from frame":"선택한 상태에서 계속",
	"Wind speed":"태양풍 속도", "Ion density":"이온 밀도", "Ion temperature":"이온 온도", "Dynamic pressure":"동압", "Thermal pressure":"열압력", "Cumulative particle flux":"누적 평균 입자 플럭스", "Cumulative energy flux":"누적 평균 에너지 플럭스", "Gate crossings OFF / ON":"측정 입자 수 · OFF / ON", "Mean crossing deflection":"평균 편향각", "Magnetopause estimate":"자기권계면 · 추정", "Bow shock estimate":"활모양 충격파 · 추정", "Satellite distance / moment":"위성 거리 / 자기 모멘트", "Time step / max gyro angle":"시간 간격 / 최대 회전각", "Detailed telemetry":"관측값 더 보기",
	"Paired OFF / ON comparison":"차폐 OFF / ON 비교", "Waiting for baseline crossings":"기준 입자가 측정 경계에 도달하면 표시됩니다", "Flux":"입자 플럭스", "Pressure":"태양풍 동압", "Automatic parameter sweep":"자동 매개변수 실험", "Distances (comma separated)":"거리 목록 · 쉼표로 구분", "Moments (comma separated)":"자기 모멘트 목록 · 쉼표로 구분", "Duration per cell":"조건별 계산 시간", "Start":"실험 시작", "Cancel":"중단", "Export":"결과 저장", "No sweep running":"실험 대기 중", "Model & data notes":"모델·데이터 안내", "Open exports folder":"저장 폴더 열기", "Open physics reference":"물리 모델 설명", "Recording & timeline":"기록 · 타임라인",
	"Parameter edits take effect together with Apply & reset. Both comparison branches restart from the same seed.":"행성·태양풍·위성 값을 고른 뒤 적용하세요. OFF와 ON은 같은 초기 조건에서 비교합니다.",
	"Field lines show the in-plane projection. Boundaries are analytical nose estimates with guide curves. Spectrum waves are educational graphics and never affect particle measurements.":"자기력선은 평면 투영, 경계는 해석적 추정입니다. 전자기파 표시는 교육용이며 입자 계산에 영향을 주지 않습니다.",
	"Relative reduction = (1 − ON/OFF) × 100%. N/A means zero baseline flux. This is local gate exposure, not planetary protection. Gray OFF overlay is available under visualization layers.":"감소율 = (1 − ON/OFF) × 100%. 기준 플럭스가 0이면 N/A입니다. 이 값은 지정된 측정 경계의 국소 노출량입니다.",
	"Ready. Adjust settings, Apply & reset, then Play. Data exports are available from the top bar.":"행성과 태양풍을 선택 → 설정 적용 → 재생. 휠로 확대하고 오른쪽 버튼으로 화면을 이동하세요.",
	"PAUSED":"일시정지", "RUNNING":"계산 중", "REPLAY":"기록 재생"
}

static func text(value: String) -> String:
	if value == "Solar launch":
		return "태양 표면에서 방출"
	if value == "Local boundary":
		return "국소 정상 상태 · 이전 모드"
	return TEXT.get(value, value)

static func font() -> FontVariation:
	var result := FontVariation.new()
	result.base_font = load("res://assets/fonts/NotoSansKR.ttf")
	result.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500.0}
	result.variation_embolden = 0.45
	return result
