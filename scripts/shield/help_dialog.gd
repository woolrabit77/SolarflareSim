extends AcceptDialog
## Help (F1): quick guide, channel table, shortcut list and the About section.
const Recorder = preload("res://scripts/shield/recorder.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")
const AppInfo = preload("res://scripts/shield/app_info.gd")
const GUIDE := """[h]이 프로그램은 무엇인가요[/h]
태양풍 입자(양성자)를 행성의 쌍극자 자기장과 선택 사항인 '방패 위성'의 자기장이 겹친 공간에서 한 입자씩 추적하는 2차원 시험 입자 실험실입니다. 위성을 켜고 끄면서 행성 쪽으로 도달하는 입자 플럭스가 어떻게 달라지는지 측정합니다.

[h]실행하기[/h]
1. 왼쪽 목록에서 항목(행성 · 태양풍 · 위성 · 측정 …)을 고르고 아래 편집기에서 값을 바꿉니다. Ctrl+1~8로 항목을 바로 고를 수 있습니다. 값을 바꾸면 계산이 처음부터 다시 시작됩니다. 위성 거리 · 모멘트 · 반지름 · 방향은 실행 중에도 입자를 유지한 채 반영됩니다.
2. Space로 재생하면 입자가 상류 경계에서 유입됩니다. '배속'으로 속도를 조절합니다.
3. S로 위성을 켜고 끕니다. 시간과 입자는 그대로 이어집니다.

[h]기록하기[/h]
'기록 설정'에서 기록 시간, 표본 간격, 준비 구간(태양풍이 도달할 때까지 기록 없이 계산하는 시간)을 정하고 R로 시작합니다. 기록 중에는 설정이 잠기고, 위성을 켜고 끈 시점이 그래프에 표시됩니다. '고속 모드'는 화면 갱신 없이 작업 스레드에서 계산해 훨씬 빠릅니다. '측정 목적'을 고르면 알맞은 채널이 선택됩니다. 오른쪽 '그래프' 탭에서 채널을 바꾸고, '표' 탭에서 표본과 결과 요약(값 · 불확도 · 판정)을 확인합니다.

[h]비교하고 내보내기[/h]
'비교' 탭에서 이전에 내보낸 기록(JSON)을 불러와 현재 기록과 겹쳐 봅니다. Ctrl+E는 CSV · JSON · PNG를 저장합니다. CSV · JSON에는 선택한 채널(과 그 상대 오차)만 들어가고, '모든 채널 포함'을 켜면 전부 저장합니다. 끝나면 '폴더 열기'로 위치를 보여 줍니다. 저장 폴더는 '파일' 항목에서 바꿉니다. PNG는 테마와 관계없이 밝은 배경입니다.

[h]의미 있는 측정을 하려면[/h]
1. '기록 설정'의 '측정 목적'에서 알고 싶은 것을 고릅니다. 채널과 진행 방법이 함께 나옵니다.
2. '권장값 적용'을 누릅니다. 준비 구간이 0이면 태양풍이 닿기 전 구간이 기록에 섞입니다.
3. 값은 추적 입자를 센 결과라 입자가 적으면 흔들립니다(오차는 대략 1/√입자 수). '표' 탭의 결과 요약이 '신뢰 가능'(불확도 10 % 이하)이 될 때까지 기록 시간을 늘리세요. 상류 기준 입자가 충분한데 0개 닿았다면 '도달 없음'이며, 이것도 측정 결과입니다(95 % 상한 표시). 구간 값은 잡음이 크니 누적 값이나 이동평균을 보세요.
4. 행성 자기장이 켜져 있으면 표면에 닿는 입자가 없어 표면 채널이 0입니다. 그때는 '행성 주변 입자 분포'(근접 영역 밀도 비)를 쓰세요.
5. 비교할 때는 한 번에 한 가지만 바꾸고, 반복 실행은 5회 이상으로 하세요(seed가 달라 평균 ± 표준편차가 나옵니다).
6. 위성 ON/OFF는 각각 기록해 내보낸 뒤 '비교' 탭에서 겹쳐 봅니다.
7. 내보내기는 선택한 채널만 저장합니다. CSV 앞의 # 줄에 열 설명과 결과 요약이 들어 있습니다.

[h]화면 조작[/h]
휠: 커서 기준 확대 · 축소 / 드래그: 이동 / 더블클릭: 전체 보기 / 클릭: 관측점(자기장 세기 표시) / Shift+휠, Q, E: 회전 / 화살표: 이동. 화면 아래 눈금자와 축척 막대가 거리(Rp, 행성 반지름)를 보여 줍니다.

[h]모델의 한계[/h]
· 행성 쌍극자 + 위성 자기장 + 행성간 자기장(IMF)을 단순히 더한 장입니다. 자기권계면 · 전류 · 장의 되먹임은 계산하지 않습니다.
· 2차원 단면 계산이며 입자는 장에 영향을 주지 않는 시험 입자입니다.
· 화성 · 금성의 유도 자기권과 전리층, 대기는 포함하지 않습니다.
· 측정값은 유한한 주입 영역에서의 국소 누적 플럭스이며 행성 전체의 보호 효과를 뜻하지 않습니다.
· 위성의 ON/OFF 비교는 같은 입자 집단에서 이어서 측정하므로 통계적 잡음 범위 안의 차이는 해석하지 마세요."""

var tabs: TabContainer
var about_text: RichTextLabel
var guide_text: RichTextLabel
var channel_text: RichTextLabel
var shortcut_text: RichTextLabel
var licence_dialog: AcceptDialog
var licence_text: TextEdit
var _commands: RefCounted
var _info: Callable

static func app_info() -> Dictionary:
	return {"name": AppInfo.NAME_KO, "version": AppInfo.VERSION, "build": AppInfo.BUILD, "english": AppInfo.NAME}

## commands: the Commands registry (shortcut list); info: Callable returning {backend, ...} for the About tab.
func setup(commands: RefCounted, info: Callable) -> void:
	_commands = commands; _info = info
	title = "도움말"
	ok_button_text = "닫기"
	min_size = Vector2i(560, 420)
	tabs = TabContainer.new(); tabs.custom_minimum_size = Vector2(560, 400); add_child(tabs)
	guide_text = _rich("빠른 안내")
	channel_text = _rich("채널")
	shortcut_text = _rich("단축키")
	about_text = _rich("정보")
	var about_box := about_text.get_parent()
	var licences := Button.new(); licences.text = "라이선스 보기"; licences.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	licences.pressed.connect(show_licences); about_box.add_child(licences)
	licence_dialog = AcceptDialog.new(); licence_dialog.title = "라이선스"; licence_dialog.ok_button_text = "닫기"; licence_dialog.min_size = Vector2i(560, 380)
	licence_text = TextEdit.new(); licence_text.editable = false; licence_text.custom_minimum_size = Vector2(560, 360); licence_dialog.add_child(licence_text)
	add_child(licence_dialog)

func _rich(title_text: String) -> RichTextLabel:
	var box := VBoxContainer.new(); box.name = title_text
	tabs.add_child(box)
	var label := RichTextLabel.new(); label.bbcode_enabled = true; label.selection_enabled = true; label.fit_content = false
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL; label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.context_menu_enabled = false; label.focus_mode = Control.FOCUS_ALL
	box.add_child(label)
	return label

## "[h]..[/h]" is a heading in the accent colour of the current theme.
func _decorate(text: String) -> String:
	var accent := get_theme_color("accent", "NavList").to_html(false)
	return text.replace("[h]", "[font_size=15][color=#%s][b]" % accent).replace("[/h]", "[/b][/color][/font_size]")

func _channel_text() -> String:
	var text := "그래프 · 표 · 내보내기의 채널입니다. 누적은 기록 시작부터, 구간은 직전 표본 이후, 현재값은 표본 시각의 값입니다. 구간 채널과 근접 영역 밀도 비에는 '이동평균' 변형이 있어 채널 선택 창의 ‘이동평균’ 칸으로 고릅니다. ‘상대 오차’ 채널은 목록에 따로 나오지 않고 해당 채널 그래프에 오차 띠로 그려집니다.\n"
	var last_group := "?"
	for item in Recorder.CHANNELS:
		if str(item.get("role", "")) == "smoothed": continue
		var group: String = str(item.get("group", ""))
		if group != last_group:
			last_group = group
			text += "\n[h]%s[/h]\n" % ChannelDocs.GROUP_TEXT.get(group, group)
		text += "\n[b]%s[/b]  [color=gray][%s][/color]\n%s\n" % [item.label, ChannelDocs.unit_text(item.key), ChannelDocs.description(item.key)]
	return text

func _shortcut_list() -> String:
	var text := "[table=2]"
	for id in _commands.order:
		var key: String = _commands.shortcut_text(id)
		if key.is_empty(): continue
		text += "[cell][b]%s[/b]   [/cell][cell]%s[/cell]" % [key, _commands.label(id)]
	text += "[/table]\n\n텍스트 입력칸에 커서가 있을 때는 단축키가 동작하지 않습니다. 단축키 목록은 도구 모음 · 메뉴의 툴팁에도 표시됩니다."
	return text

func about_string() -> String:
	var app := app_info()
	var info: Dictionary = _info.call() if not _info.is_null() else {}
	var text := "[b]%s[/b]\n버전 %s%s\n\nGodot %s\n계산 방식: %s\nCPU 스레드: %d개 · 운영체제: %s\n그래픽: %s" % [app.name, app.version, " (빌드 %s)" % app.build if not String(app.build).is_empty() else "", Engine.get_version_info().string, info.get("backend", "준비 중"), OS.get_processor_count(), OS.get_name(), RenderingServer.get_video_adapter_name()]
	return text

func open_help(tab: int = 0) -> void:
	guide_text.text = _decorate(GUIDE)
	channel_text.text = _decorate(_channel_text())
	shortcut_text.text = _decorate(_shortcut_list())
	about_text.text = _decorate(about_string())
	tabs.current_tab = clampi(tab, 0, tabs.get_tab_count() - 1)
	var limit := get_tree().root.size if get_tree() != null else Vector2i(900, 600)
	var scale: float = get_tree().root.content_scale_factor if get_tree() != null else 1.0
	var logical := Vector2i(Vector2(limit) / scale)
	popup_centered(Vector2i(mini(760, logical.x - 60), mini(620, logical.y - 60)))

func licence_string() -> String:
	var text := ""
	for path in ["res://native/THIRD_PARTY_NOTICES.txt", OS.get_executable_path().get_base_dir().path_join("native/THIRD_PARTY_NOTICES.txt"), OS.get_executable_path().get_base_dir().path_join("THIRD_PARTY_NOTICES.txt")]:
		if FileAccess.file_exists(path):
			text = FileAccess.get_file_as_string(path)
			break
	if text.is_empty(): text = "(제3자 라이선스 파일 native/THIRD_PARTY_NOTICES.txt 를 찾을 수 없습니다.)"
	return "%s\n\n==== Godot Engine ====\n%s" % [text, Engine.get_license_text()]

func show_licences() -> void:
	licence_text.text = licence_string()
	licence_dialog.popup_centered(Vector2i(640, 440))
