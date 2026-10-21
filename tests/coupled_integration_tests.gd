extends SceneTree
const Event=preload("res://scripts/model/matched_event.gd")
const Dataset=preload("res://scripts/model/research_dataset.gd")
const Output=preload("res://scripts/model/mhd_output.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var failed: int=0
var checks: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,title: String) -> void:
	checks.append({"name":title,"passed":ok})
	if not ok:failed+=1;printerr("FAIL: "+title)
func output_fixture(folder: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String=folder.path_join("cut_fixture_t00000001.out")
	var header: String="#PLOTRANGE\n0\n2\n0\n2\n0\n2\n#PLOTRESOLUTION\n1\n1\n1\n"
	var h:=FileAccess.open(path.get_basename()+".h",FileAccess.WRITE);h.store_string(header);h.close()
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string("fixture; R R R Mp/cc km/s km/s km/s nT nT nT nPa uA/m2 uA/m2 uA/m2\n2 1.25 3 4 11\n2 2 2\n6378000 0 1.666667 5995.8\nx y z Rho Ux Uy Uz Bx By Bz P jx jy jz xSI r g clight\n")
	for i in range(8):file.store_string("99 99 99 5 -400 20 30 7 8 9 0.2 1 2 3\n")
	return path
func run() -> void:
	var event:=Event.new()
	check(event.load_path("res://assets/research/matched-20230424.json").is_empty(),"Actual MMS1/GAMERA same-event asset loads with provenance")
	check(event.statistics("b").n==20 and event.statistics("speed").n==0,"Twenty original-cell B pairs accepted; flagged FPI speed remains absent")
	var first: Dictionary=event.rows[0]
	check(absf(first.observed.bx*1e9-8.664882057905197)<1e-8 and absf(first.observed.by*1e9+11.489905736843745)<1e-8 and absf(first.observed.bz*1e9+50.2834636648496)<1e-8,"Independent original first MMS GSM vector maps to local (-X,Z,Y)")
	check(absf(first.time_s-1682330460.0434341)<0.0001 and first.field_time_s==first.time_s,"Actual fractional MJD time preserved, not an invented 10:00 frame")
	var modern:=Dataset.new()
	check(modern.load_path("res://assets/research/mhd-20230424.json").is_empty() and modern.frames.size()==3 and modern.metadata.radius_m==6378100.0,"Three same-event 3D frames preserve source radius and SI contract")
	check(modern.metadata.derived_fields.has("jx") and modern.data.frames[0].has("derived_current_valid"),"Derived display current is explicitly marked instead of native J")
	var folder: String=ProjectSettings.globalize_path("user://coupled-output-fixture")
	var parsed: Dictionary=Output.read_frame(output_fixture(folder))
	check(parsed.error.is_empty() and parsed.frame.time_s==1.25 and parsed.axes[0][0]==-1.5*6378000.0,"PostIDL axes come from declared bins, never repeated/averaged row coordinates")
	if parsed.error.is_empty():
		var f: Dictionary=parsed.frame.fields
		check(f.ux[0]==400000.0 and f.uy[0]==30000.0 and f.uz[0]==20000.0 and is_equal_approx(f.bx[0],-7e-9) and is_equal_approx(f.by[0],9e-9) and is_equal_approx(f.bz[0],8e-9),"3D vectors and dimensional n/U/P/B/J rotate with proper signs")
	var main: Control=load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	check(main.category_options.item_count==10 and main.coupled_panel.event.rows.size()==20,"Right popup exposes real comparison and direct MHD compute controls")
	main.research_panel.open_data("res://assets/research/mhd-20230424.json")
	await process_frame
	check(not main.category_options.is_item_disabled(9) and main.research_panel.quantity_options.is_item_disabled(4),"Comparison stays usable in research playback; unverified native current is disabled")
	var statistics: Dictionary={}
	for key in Event.METRICS:statistics[key]={"mhd":event.statistics(key),"prescribed_baseline":event.statistics(key,"baseline")}
	IO.write_json("res://docs/validation/mms1-gamera-comparison.json",{"metadata":event.metadata,"statistics":statistics,"rows":event.rows,"scope":"Actual colocated MMS1/GAMERA B only. Original-cell extraction, no fitted lag. Baseline forcing differs."})
	IO.write_json("res://docs/validation/coupled-integration-results.json",{"passed":checks.size()-failed,"failed":failed,"checks":checks,"scope":"New modern event assets, actual-UTC comparison/UI and PostIDL conversion contract only; not a rerun of prior suites or a solver accuracy certification"})
	main.queue_free();await process_frame
	print("VERIFICATION: %d passed, %d failed" % [checks.size()-failed,failed]);quit(0 if failed==0 else 1)
