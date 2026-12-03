extends AcceptDialog
## Help (F1): quick guide, channel table, shortcut list and the About section.
const Recorder = preload("res://scripts/shield/recorder.gd")
const ChannelDocs = preload("res://scripts/shield/channel_docs.gd")
const AppInfo = preload("res://scripts/shield/app_info.gd")
const GUIDE := """[h]이 프로그램은 무엇인가요[/h]
행성의 쌍극자 자기장과 선택 사항인 '방패 위성'의 자기장이 겹친 공간에서 태양풍 입자(양성자)를 하나씩 추적하는 2차원 시험 입자 실험실입니다. 위성을 켜고 끄면서 행성 쪽으로 오는 입자의 플럭스가 어떻게 달라지는지 측정합니다.

[h]실행하기[/h]
1. 왼쪽 목록에서 항목(행성, 태양풍, 위성, 측정 등)을 고르고 설정 패널에서 값을 바꿉니다. Ctrl+1~8을 누르면 항목으로 바로 이동합니다. 이름 뒤에 ⟲가 붙은 값(행성, 태양풍, 위성 위치 프리셋, 측정, 행성 고유 자기장, 주입 영역)을 바꾸면 계산이 처음부터 다시 시작됩니다. ⟲가 없는 값(위성의 형상, 거리, 모멘트, 축 방향, 반지름과 표시, 기록 설정)은 실행 중에 바꿔도 입자가 그대로 유지됩니다. 설정 패널 위쪽 띠의 '오른쪽에 두기/아래에 두기'로 패널 위치를 바꾸고, '접기'로 지도를 크게 볼 수 있습니다.
2. Space를 눌러 재생하면 입자가 상류 경계에서 들어오기 시작합니다. '배속'으로 재생 속도를 조절합니다.
3. S를 누르면 위성이 켜지거나 꺼집니다. 이때 시간과 입자는 끊기지 않고 그대로 이어집니다.

[h]기록하기[/h]
'기록 설정'에서 기록 시간, 표본 간격, 준비 구간(태양풍이 행성에 도달할 때까지 기록하지 않고 계산만 하는 시간)을 정한 뒤 R을 눌러 시작합니다. 기록 중에는 설정을 바꿀 수 없고, 위성을 켜고 끈 시점이 그래프에 표시됩니다. '고속 모드'는 화면을 갱신하지 않고 작업 스레드에서 계산하므로 훨씬 빠릅니다. '측정 목적'을 고르면 그에 맞는 채널이 자동으로 선택됩니다. 오른쪽 '그래프' 탭에서 볼 채널을 바꾸고, '표' 탭에서 표본과 결과 요약(값, 불확도, 판정)을 확인합니다.

[h]위성 효과 비교하기[/h]
'그래프' 탭 맨 위의 결과 카드에 위성 ON/OFF 효과가 한 줄로 나옵니다(예: '위성 효과 · 근접 영역 B · 밀도 비 12 % 감소 (±3 %)'). 변화가 불확도의 2배보다 작으면 '불확도 안의 차이'로 표시됩니다. 위성을 전환한 직후에는 입자가 새 자기장을 따르는 데 시간이 걸리므로 그 표본은 효과 계산에서 뺍니다.
· 'ON/OFF 비교 기록'을 누르면 권장값을 적용하고 위성 OFF → ON → OFF → ON 스케줄을 만들어 바로 기록합니다. 가장 간단한 방법입니다.
· 따로 기록하려면 한 기록을 '기준으로 고정'(비교 탭의 '현재 기록 고정')한 뒤 위성을 바꿔 다시 기록하세요. 파일로 내보내지 않아도 겹쳐 보고 효과를 계산합니다. 고정한 기록은 앱을 닫으면 사라지므로 남기려면 내보내세요.

[h]불러오고 내보내기[/h]
'비교' 탭에서 이전에 내보낸 기록(JSON)을 불러오면 현재 기록과 겹쳐 볼 수 있습니다. Ctrl+E를 누르면 CSV, JSON, PNG 파일로 저장합니다. CSV와 JSON에는 선택한 채널과 그 상대 오차만 저장되며, '모든 채널 포함'을 켜면 모든 채널을 저장합니다. 저장이 끝나면 '폴더 열기'로 저장된 위치를 열 수 있습니다. 저장 폴더는 '파일' 항목에서 바꿉니다. PNG는 테마와 상관없이 항상 밝은 배경으로 저장됩니다.

[h]의미 있는 측정을 하려면[/h]
1. '기록 설정'의 '측정 목적'에서 알고 싶은 내용을 고릅니다. 그에 맞는 채널이 선택되고 진행 방법도 함께 안내됩니다.
2. '권장값 적용'을 누릅니다. 준비 구간이 0이면 태양풍이 행성에 닿기 전의 값까지 기록에 섞여 들어갑니다.
3. 측정값은 추적 입자를 세어 얻으므로 입자가 적으면 값이 크게 흔들립니다(오차는 대략 1/√입자 수). '표' 탭의 결과 요약이 '신뢰 가능'(불확도 10 % 이하)이 될 때까지 기록 시간을 늘리세요. 상류에서 들어온 기준 입자는 충분한데 행성에 닿은 입자가 0개이면 '도달 없음'으로 표시되며, 이것도 하나의 측정 결과입니다(95 % 상한도 함께 표시됩니다). 구간 값은 잡음이 크므로 누적 값이나 이동평균을 보세요.
4. 행성 자기장이 켜져 있으면 표면에 닿는 입자가 없어서 표면 채널이 0이 됩니다. 이럴 때는 '행성 주변 입자 분포'(근접 영역 밀도 비)를 사용하세요.
5. 조건을 비교할 때는 한 번에 한 가지만 바꾸고, '반복 실행'은 5회 이상으로 설정하세요. 실행마다 seed가 달라지므로 평균 ± 표준편차를 얻을 수 있습니다.
6. 위성 효과는 그래프 탭의 'ON/OFF 비교 기록'으로 재거나, 한 기록을 '기준으로 고정'한 뒤 위성을 바꿔 다시 기록해 비교합니다.
7. 내보내기는 선택한 채널만 저장합니다. CSV 파일 앞부분의 '#'으로 시작하는 줄에 열 설명과 결과 요약이 들어 있습니다.

[h]화면 조작[/h]
휠: 커서 위치를 기준으로 확대·축소 / 드래그: 화면 이동 / 더블클릭: 전체 보기 / 클릭: 그 지점의 자기장 세기 표시(지도 위 띠, 성분은 툴팁) / Shift+휠, Q, E, 띠의 ⟲ ⟳: 회전 / 화살표 키: 이동. 화면 아래의 눈금자와 축척 막대는 거리를 Rp(행성 반지름) 단위로 보여 줍니다.

[h]모델의 한계[/h]
· 자기장은 행성 쌍극자, 위성 자기장, 행성간 자기장(IMF)을 단순히 더한 값입니다. 자기권계면, 전류, 입자가 자기장에 미치는 되먹임은 계산하지 않습니다.
· 2차원 단면에서 계산하며, 입자는 자기장에 영향을 주지 않는 시험 입자입니다.
· 화성과 금성의 유도 자기권, 전리층, 대기는 반영하지 않습니다.
· 측정값은 유한한 주입 영역 안에서 잰 국소 플럭스입니다. 행성 전체가 얼마나 보호되는지를 나타내지는 않습니다.
· 위성 ON/OFF 비교는 같은 입자 집단에서 이어서 측정한 값입니다. 통계적 잡음 범위 안의 차이는 의미 있는 차이로 해석하지 마세요."""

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
	var text := "그래프, 표, 내보내기에서 사용하는 채널 목록입니다. '누적'은 기록을 시작한 뒤부터의 값, '구간'은 직전 표본 이후의 값, '순간값'은 표본을 뽑은 시각의 값입니다. 구간 채널과 근접 영역 밀도 비에는 '이동평균' 버전이 있으며, 채널 선택 창의 '이동평균' 칸에서 고를 수 있습니다. '상대 오차' 채널은 목록에 따로 나오지 않고, 해당 채널의 그래프에 오차 띠로 표시됩니다.\n"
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
	text += "[/table]\n\n텍스트 입력칸에 커서가 있을 때는 단축키가 작동하지 않습니다. 단축키는 도구 모음과 메뉴의 툴팁에도 표시됩니다."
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
	if text.is_empty(): text = "(제3자 라이선스 파일(native/THIRD_PARTY_NOTICES.txt)을 찾을 수 없습니다.)"
	return "%s\n\n==== Godot Engine ====\n%s" % [text, Engine.get_license_text()]

func show_licences() -> void:
	licence_text.text = licence_string()
	licence_dialog.popup_centered(Vector2i(640, 440))
