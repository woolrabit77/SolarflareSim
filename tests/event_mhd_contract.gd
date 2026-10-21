extends SceneTree
const Case=preload("res://scripts/model/event_mhd_case.gd")
const Output=preload("res://scripts/model/mhd_output.gd")
const IO=preload("res://scripts/controller/data_io.gd")
var checks: Array=[]
var failures: int=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks.append({"name":label,"passed":ok})
	if not ok:failures+=1;printerr("FAIL: "+label)
func run() -> void:
	var event:=Case.new()
	check(event.load_bundle().is_empty(),"Audited real driver and actual MMS orbit load as a complete case")
	if not event.issue.is_empty():printerr(event.issue);quit(1);return
	check(event.data.rows.size()==26 and event.data.metadata.blocked_original_interval.missing_plasma_records==44,"Selected complete 26-minute input does not disguise the rejected original interval")
	var original: Dictionary=event.data.duplicate(true)
	var gap: Dictionary=original.duplicate(true);gap.rows.remove_at(4)
	check(not Case.validate(gap,event.track).is_empty(),"A missing source minute cannot silently become an interpolated observation")
	var bad: Dictionary=original.duplicate(true);bad.rows[4].temperature_k=-1e31
	check(not Case.validate(bad,event.track).is_empty(),"Provider fill is rejected before a scientific process can start")
	var late: Dictionary=original.duplicate(true);late.rows=late.rows.slice(0,22)
	check(not Case.validate(late,event.track).is_empty(),"Missing future BSN coverage for upstream propagation is rejected")
	var folder: String=ProjectSettings.globalize_path("res://.runtime/event-mhd-prepared")
	DirAccess.make_dir_recursive_absolute(folder)
	var prepared: Dictionary=event.prepare(folder)
	check(prepared.error.is_empty(),"A scientific job contains actual IMF, orbit, parameter and provenance files")
	var params: String=FileAccess.get_file_as_string(folder.path_join("PARAM.in"))
	check(params.contains("#SOLARWINDFILE\nT\nIMF.dat") and params.contains("vary\t\tTypeBcWest") and params.contains("#UPDATEB0\n60.0"),"Official variable boundary and time-dependent Earth axis are enabled")
	var imf: String=FileAccess.get_file_as_string(folder.path_join("IMF.dat"))
	check(imf.contains("#SATELLITEXYZ\n30.000000000000") and imf.contains("#TIMEDELAY\n0.0") and imf.contains("2023 04 24 09 27 00 000"),"Original BSN clock is retained and the native reference plane applies no second L1 delay")
	# Independent eight-cell dimensional PostIDL fixture, with exact known UTC.
	var io_folder: String=folder.path_join("GM/IO2");DirAccess.make_dir_recursive_absolute(io_folder)
	for pair in [[0,"0000"],[780,"0780"],[840,"0840"]]:
		var out: String="cut_t"+pair[1]+".out"
		var file:=FileAccess.open(io_folder.path_join(out),FileAccess.WRITE)
		file.store_string("Mp/cc km/s km/s km/s nT nT nT nPa uA/m2 uA/m2 uA/m2\n1 %d 3 2 11\n2 2 2\n6378000 0\nx y z Rho Ux Uy Uz Bx By Bz P jx jy jz\n" % pair[0])
		for i in range(8):file.store_string("0 0 0 5 -400 0 0 0 0 -5 1 0 0 0\n")
		file.close();file=FileAccess.open(io_folder.path_join(out.get_basename()+".h"),FileAccess.WRITE)
		file.store_string("#PLOTRANGE\n0\n2\n0\n2\n0\n2\n#PLOTRESOLUTION\n1\n1\n1\n");file.close()
	var converted: Dictionary=Output.load_folder(folder)
	check(converted.error.is_empty() and converted.data.frames.size()==2 and converted.data.frames[0].time_s==1682329200.0 and converted.data.metadata.time_basis=="UTC","Only evaluation frames publish with true 2023-04-24 09:40 UTC rather than elapsed seconds")
	var tampered:=FileAccess.open(folder.path_join("IMF.dat"),FileAccess.WRITE);tampered.store_string("tampered");tampered.close()
	check(not Output.load_folder(folder).error.is_empty(),"A changed calculation input is rejected before a result can claim event provenance")
	# Restore the actual prepared inputs for the subsequent separate native run.
	event.prepare(folder)
	IO.write_json("res://docs/validation/event-mhd-contract.json",{"passed":checks.size()-failures,"failed":failures,"checks":checks,"scope":"New real driver preparation and UTC output contract only; existing passing physics/visualization suites not rerun"})
	print("EVENT MHD: %d passed, %d failed" % [checks.size()-failures,failures]);quit(0 if failures==0 else 1)
