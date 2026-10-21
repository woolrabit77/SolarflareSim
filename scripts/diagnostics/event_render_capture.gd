extends RefCounted
const IO=preload("res://scripts/controller/data_io.gd")
func settle(shell: Control,time: float) -> bool:
	for i in range(600):
		await shell.get_tree().process_frame
		if shell.research_view.texture!=null and shell.research_view.geometry_field_time==time:
			await RenderingServer.frame_post_draw;return true
	return false
func save(shell: Control,path: String) -> void:
	await shell.get_tree().process_frame;await RenderingServer.frame_post_draw
	shell.get_viewport().get_texture().get_image().save_png(path)

func comparison_chart(shell: Control,folder: String) -> void:
	shell.settings_window.hide()
	var layer:=CanvasLayer.new();layer.layer=200;shell.add_child(layer)
	var panel:=PanelContainer.new();layer.add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.theme=shell.theme
	var background:=StyleBoxFlat.new();background.bg_color=Color("07121e");panel.add_theme_stylebox_override("panel",background)
	var padding:=MarginContainer.new();panel.add_child(padding)
	for side in ["margin_left","margin_right","margin_top","margin_bottom"]:padding.add_theme_constant_override(side,24)
	var body:=VBoxContainer.new();padding.add_child(body)
	shell.label(body,"실측 태양풍을 넣은 계산의 자기장 오차",24)
	shell.note(body,"2023-04-24 09:40–09:47 UTC · MMS1 실제 궤도 · 같은 60초 구간의 평균 8쌍")
	var grid:=GridContainer.new();grid.columns=2;grid.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(grid)
	var event: RefCounted=shell.coupled_panel.driver_event
	for item in [["b","총 자기장 |B|"],["bx","태양 반대 성분 −GSM X"],["by","북쪽 성분 GSM Z"],["bz","옆쪽 성분 GSM Y"]]:
		var cell:=VBoxContainer.new();cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;cell.size_flags_vertical=Control.SIZE_EXPAND_FILL;grid.add_child(cell)
		shell.label(cell,item[1]+" · nT",16)
		var plot=preload("res://scripts/view/matched_event_plot.gd").new();plot.event=event;plot.metric=item[0]
		plot.size_flags_vertical=Control.SIZE_EXPAND_FILL;cell.add_child(plot)
		var actual: Dictionary=event.statistics(item[0]);var control: Dictionary=event.statistics(item[0],"baseline")
		shell.note(cell,"RMSE  실측 입력 %.2f / 일정 입력 %.2f nT" % [actual.rmse,control.rmse])
	shell.note(body,"짧은 한 구간의 비교입니다. 전체 정확도·격자 수렴·지표 침적·인공 위성장 차폐 검증이 아닙니다. 각 성분의 세로축 범위는 다릅니다.")
	for i in range(5):await shell.get_tree().process_frame
	await save(shell,folder.path_join("event-comparison-panels.png"))
	layer.queue_free();await shell.get_tree().process_frame

func run(shell: Control,folder: String) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	shell.get_window().size=Vector2i(1500,950)
	shell.coupled_panel.open_event_case()
	for i in range(600):
		await shell.get_tree().process_frame
		if shell.coupled_panel.load_task<0:break
	if shell.research_player.dataset==null or shell.research_player.dataset.metadata.get("case_kind","")!="observed_event":push_error("Observed-input dataset was not loaded");return false
	var times: PackedFloat64Array=shell.research_player.dataset.times
	shell.research_player.seek(times[0]);shell.workspace.fit_result()
	shell.result_context.palette.set_range("b",0,80e-9,false);shell.workspace.sync_palette()
	if not await settle(shell,times[0]):push_error("First event field never published");return false
	await save(shell,folder.path_join("event-mhd-first.png"))
	shell.research_player.seek(times[-1])
	if not await settle(shell,times[-1]):push_error("Last event field never published");return false
	await save(shell,folder.path_join("event-mhd-last.png"))
	shell.parameter_tabs.current_tab=9;shell.category_options.select(9)
	shell.toggle_popup(shell.settings_window)
	await shell.get_tree().process_frame
	var parent: Node=shell.coupled_panel.get_parent()
	while parent!=null and not parent is ScrollContainer:parent=parent.get_parent()
	if parent is ScrollContainer:parent.ensure_control_visible(shell.coupled_panel.driver_stats)
	for i in range(4):await shell.get_tree().process_frame
	if shell.coupled_panel.driver_event.rows.size()!=8 or not shell.coupled_panel.driver_plot.visible:push_error("Paired actual-observation comparison not visible");return false
	await save(shell,folder.path_join("event-mhd-comparison.png"))
	await comparison_chart(shell,folder)
	IO.write_json(folder.path_join("event-render-results.json"),{"passed":true,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"display_time_utc_s":shell.result_context.display_time(),"field_time_utc_s":shell.research_view.geometry_field_time,"saved_utc_s":Array(times),"actual_orbit":not shell.research_player.track.is_empty(),"comparison_pairs":shell.coupled_panel.driver_event.rows.size(),"captures":["event-mhd-first.png","event-mhd-last.png","event-mhd-comparison.png","event-comparison-panels.png"],"scope":"Native exported new observed-event result, real orbit and paired comparison only; old unified/particle/physics/CUDA suites not rerun"})
	return true
