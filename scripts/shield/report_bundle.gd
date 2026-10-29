extends RefCounted
const Experiment = preload("res://scripts/shield/experiment.gd")
const GraphExport = preload("res://scripts/shield/graph_export.gd")
const IO = preload("res://scripts/controller/data_io.gd")
const Format = preload("res://scripts/shield/format.gd")

static func escape(value: Variant) -> String:
	return str(value).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;").replace("'", "&#39;")

static func number(value: Variant) -> String:
	if value == null or not (value is float or value is int) or not is_finite(float(value)): return "N/A"
	return Format.number(float(value), 5)

static func save(runner: Node, charts: Dictionary, target_pct: float) -> Dictionary:
	var result: Dictionary = runner.export_results(target_pct)
	if result.has("error"): return result
	var base: String = result.base
	var graph_files: Array = []
	for key in charts:
		var info: Dictionary = charts[key]
		var png := base + "-" + str(key) + ".png"
		var csv := base + "-" + str(key) + ".csv"
		var error := GraphExport.save_png(info.chart, png)
		if not error.is_empty(): return {"error": error, "partial_base": base}
		error = GraphExport.save_csv(info.chart, csv)
		if not error.is_empty(): return {"error": error, "partial_base": base}
		graph_files.append({"title": info.title, "png": png.get_file(), "csv": csv.get_file()})
	var metric: String = runner.spec.get("metric_key", "eta_particle_pct")
	var aggregate := Experiment.aggregate(runner.results, metric)
	var minima := Experiment.minimum_moments(aggregate, target_pct)
	var html := "<!doctype html><html lang=\"ko\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>자기 방패 실험 결과</title><style>body{font:15px system-ui,sans-serif;max-width:1200px;margin:2rem auto;padding:0 1rem;color:#14263b;background:#f6f9fc}h1,h2{color:#173750}.note{padding:1rem;background:#fff2d9;border-left:4px solid #c58221}table{border-collapse:collapse;width:100%;background:white;font-size:13px}th,td{padding:.5rem;border:1px solid #cbd6e2;text-align:left}th{background:#eaf1f8}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:white;padding:1rem}img{width:100%;height:auto;border:1px solid #cbd6e2}a{color:#075a8a}.graph{margin:2rem 0}</style></head><body>"
	html += "<h1>자기 방패 실험 결과</h1><p>생성: " + escape(Time.get_datetime_string_from_system()) + " · 완료 " + str(runner.results.size()) + "/" + str(runner.total) + "칸 · 실행 시간 " + number(runner.elapsed_s()) + "초 · 기준 지표: " + escape(metric) + "</p>"
	html += "<p class=\"note\">" + escape(Experiment.sample_label(runner.spec)) + ". 수치 신뢰 부족, 미수렴 및 표본 부족 칸은 최소 모멘트에서 제외한다. 지정장 2D3V 시험 입자이며 자체일관 MHD, 충격파 뒤 감속, 전리층 유도 자기권, 동적 재결합은 계산하지 않는다. 지구 경계 반응과 재결합 유입은 각각 준정적·정적 근사다.</p>"
	html += "<h2>조건</h2><pre>" + escape(JSON.stringify(IO.clean_json(runner.spec), "  ", true, true)) + "</pre>"
	html += "<h2>조건별 seed 집계</h2><table><thead><tr><th>행성 / 형상 / 거리</th><th>태양풍 / 모델</th><th>모멘트 A·m²</th><th>평균 %</th><th>95% 구간 %</th><th>유효 / 제외</th><th>정량 최소값 사용</th></tr></thead><tbody>"
	for row in aggregate:
		html += "<tr><td>%s / %s / %s Rp</td><td>%s / %s</td><td>%s</td><td>%s</td><td>%s ~ %s</td><td>%d / %d</td><td>%s</td></tr>" % [escape(row.planet), escape(row.geometry), number(row.distance_m / row.planet_radius_m), escape(row.level), escape(row.field_model), number(row.moment), number(row.mean_pct), number(row.ci_low_pct), number(row.ci_high_pct), row.seeds, row.excluded_numerical_cells + row.error_cells, "예" if row.eligible_minimum else "제외"]
	html += "</tbody></table><p>95% 구간은 seed가 2개 이상이면 Student t, 1개면 계수 근사다. 모델 오차는 포함하지 않는다.</p>"
	html += "<h2>최소 모멘트 · 목표 " + number(target_pct) + "%</h2><table><thead><tr><th>조건</th><th>95% 하한 기준 A·m²</th><th>평균 보간 A·m²</th><th>상태</th></tr></thead><tbody>"
	for row in minima:
		html += "<tr><td>%s / %s / %s Rp / %s / %s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % [escape(row.planet), escape(row.geometry), number(row.distance_m / row.planet_radius_m), escape(row.level), escape(row.field_model), number(row.min_moment_ci), number(row.min_moment_mean), escape(row.status)]
	html += "</tbody></table><h2>그래프와 데이터</h2>"
	for graph in graph_files:
		html += "<section class=\"graph\"><h3>" + escape(graph.title) + "</h3><img src=\"" + escape(graph.png) + "\" alt=\"" + escape(graph.title) + "\"><p><a href=\"" + escape(graph.csv) + "\">그래프 데이터 CSV</a></p></section>"
	html += "<p><a href=\"" + escape(base.get_file() + ".json") + "\">전체 JSON</a> · <a href=\"" + escape(base.get_file() + "-cells.csv") + "\">칸별 CSV</a> · <a href=\"" + escape(base.get_file() + "-summary.csv") + "\">집계 CSV</a> · <a href=\"" + escape(base.get_file() + "-minimum.csv") + "\">최소 모멘트 CSV</a> · <a href=\"" + escape(base.get_file() + "-disk-summary.csv") + "\">원반 요약 CSV</a> · <a href=\"" + escape(base.get_file() + "-surface-summary.csv") + "\">표면 요약 CSV</a></p></body></html>"
	var path := base + ".html"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return {"error": "결과 HTML을 쓸 수 없습니다: " + path, "partial_base": base}
	file.store_string(html); file.flush()
	if file.get_error() != OK: return {"error": "결과 HTML 쓰기 실패: " + path, "partial_base": base}
	return {"base": base, "html": path, "graphs": graph_files}
