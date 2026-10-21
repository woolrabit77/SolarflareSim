extends SceneTree
const Config=preload("res://scripts/model/config.gd")
const Fields=preload("res://scripts/physics/fields.gd")
const EM=preload("res://scripts/physics/em.gd")
const IO=preload("res://scripts/controller/data_io.gd")

func _initialize() -> void:
	var path: String="res://docs/validation/observations/propagated-solar-wind-1-hour.json"
	var raw: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Array or raw.size()<2:push_error("Missing NOAA observation snapshot");quit(1);return
	var rows: Array=[]
	var scalar_error: float=0
	var relative_gaps: Array=[]
	for values in raw.slice(1):
		var record: Dictionary={}
		for i in range(raw[0].size()):record[raw[0][i]]=values[i]
		if record.speed==null or record.density==null or record.temperature==null or record.bz==null or record.bx==null or record.by==null:continue
		if float(record.speed)<=0 or float(record.density)<=0 or float(record.temperature)<=0:continue
		var c: Dictionary=Config.defaults()
		c.source_mode="Local boundary"
		c.speed_m_s=float(record.speed)*1000
		c.density_1au_m3=float(record.density)*1e6
		c.temperature_1au_k=float(record.temperature)
		c.electron_temperature_1au_k=c.temperature_1au_k # unmeasured Te assumption
		# Right-handed mapping: app X=-GSM X, app Y=GSM Z, app Z=GSM Y.
		var bx: float=-float(record.bx)
		var by: float=record.bz
		var bz: float=record.by
		c.imf_1au_t=sqrt(bx*bx+by*by+bz*bz)*1e-9
		c.imf_angle_deg=rad_to_deg(atan2(by,bx))
		c.imf_elevation_deg=rad_to_deg(atan2(bz,sqrt(bx*bx+by*by)))
		var f:=Fields.new(c)
		var wind: Dictionary=f.wind(0)
		var independent_pressure: float=float(record.density)*1e6*EM.MP*pow(float(record.speed)*1000,2)
		scalar_error=maxf(scalar_error,absf(wind.dynamic_pressure-independent_pressure)/independent_pressure)
		var pd: float=independent_pressure*1e9
		var north_b: float=record.bz
		var shue_r0: float=(10.22+1.29*tanh(0.184*(north_b+8.14)))*pow(pd,-1.0/6.6)
		var shue_alpha: float=(0.58-0.007*north_b)*(1+0.024*log(pd))
		var app_r0: float=f.estimates(0).magnetopause_m/c.radius_m
		var relative: float=(app_r0/shue_r0-1)*100.0
		relative_gaps.append(absf(relative))
		rows.append({"observation_time":record.time_tag,"propagated_time":record.propagated_time_tag,"speed_km_s":record.speed,"density_cm3":record.density,"temperature_k":record.temperature,"bz_gsm_nt":north_b,"proton_dynamic_pressure_npa":pd,"app_pressure_balance_rp":app_r0,"shue98_empirical_r0_rp":shue_r0,"app_minus_reference_pct":relative,"shue_alpha":shue_alpha})
	if rows.is_empty():push_error("No usable upstream measurements");quit(1);return
	relative_gaps.sort()
	var report: Dictionary={"source":"https://services.swpc.noaa.gov/products/geospace/propagated-solar-wind-1-hour.json","source_definition":"upstream observations propagated by NOAA; not measured surface precipitation or a measured 2D flow field","samples":rows.size(),"first_time":rows[0].observation_time,"last_time":rows.back().observation_time,"dynamic_pressure_max_relative_error":scalar_error,"median_abs_r0_difference_percent":relative_gaps[int(relative_gaps.size()/2)],"observational_shape_validation_passed":false,"upstream_scalar_conversion_passed":scalar_error<1e-12,"comparison":"Shue et al.1998 empirical boundary as a separate reference, not observational ground truth or calibration target","assumptions":["proton-only dynamic pressure; no alpha correction","Te=Ti for app thermal pressure because Te is not supplied","right-handed GSM-to-app magnetic component rotation; full measured 3D velocity not represented","static prescribed dipole/IMF fields and illustrative GPU paths do not model reconnection, magnetosheath slowing or precipitation"],"findings":["matching scalar inputs does not establish movement/shape fidelity","app analytical pressure boundary differs systematically from an empirical current-supported magnetopause","closed/illustrative flow guides and static dipole lines are not a validated magnetotail","latitude plots are computed 2D test-particle impacts, not real-world latitude predictions"],"rows":rows}
	IO.write_json("res://docs/validation/observational-comparison.json",report)
	print("OBSERVATION COMPARISON: %d samples, scalar error %.15f, median boundary difference %.2f%%; full shape validation NOT PASSED" % [rows.size(),scalar_error,report.median_abs_r0_difference_percent])
	quit(0 if scalar_error<1e-12 else 1)
