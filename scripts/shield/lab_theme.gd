extends RefCounted
## The one Theme of the shield lab, built in code (dark and light) plus the palettes the
## custom-drawn controls (nav list, charts, PNG export) read. Neutral greys, one calm blue
## accent, red only for recording/errors, amber only for warnings.
const Lang = preload("res://scripts/shield/lang.gd")

const DARK := {
	"window": Color("111317"), "panel": Color("1a1d22"), "control": Color("242830"), "control_hover": Color("2d323b"), "control_pressed": Color("373d49"),
	"border": Color("2d3239"), "border_strong": Color("434a56"),
	"text": Color("e8ebf0"), "text2": Color("b0b7c2"), "muted": Color("858d99"), "disabled": Color("6f7785"),
	"accent": Color("62a1f7"), "accent_fill": Color("3a78d6"), "accent_soft": Color("243a58"), "on_accent": Color("ffffff"),
	"red": Color("f0646a"), "red_fill": Color("d63a41"), "red_soft": Color("3b2226"),
	"amber": Color("e8b04a"),
	"chart_bg": Color("14171b"), "chart_grid": Color("2a2f37"), "chart_axis": Color("4d5562"), "light": 0,
}
const LIGHT := {
	"window": Color("e9ecf0"), "panel": Color("f7f8fa"), "control": Color("ffffff"), "control_hover": Color("eef1f6"), "control_pressed": Color("e0e6ef"),
	"border": Color("d5dae2"), "border_strong": Color("b4bcc8"),
	"text": Color("1b2027"), "text2": Color("48515e"), "muted": Color("66707e"), "disabled": Color("8d96a3"),
	"accent": Color("2563c9"), "accent_fill": Color("2f6fd6"), "accent_soft": Color("dce8fb"), "on_accent": Color("ffffff"),
	"red": Color("c4262d"), "red_fill": Color("d1343a"), "red_soft": Color("fbe4e5"),
	"amber": Color("a86400"),
	"chart_bg": Color("ffffff"), "chart_grid": Color("e4e7ec"), "chart_axis": Color("9aa3af"), "light": 1,
}

static func palette(dark: bool) -> Dictionary:
	return DARK if dark else LIGHT

## Series colours are pastel for dark surfaces; on light ones they are darkened (and
## near-white/grey ones become ink) so lines stay visible.
static func adapt(color: Color, light: bool) -> Color:
	if not light: return color
	if color.s < 0.28: return Color("2b3440")
	return Color.from_hsv(color.h, clampf(color.s + 0.12, 0.0, 1.0), minf(color.v, 0.72), color.a)

# ---------- procedural icons ----------

static func _icon(w: int, h: int, painter: Callable) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var r := 0.0; var g := 0.0; var b := 0.0; var a := 0.0
			for sy in range(3):
				for sx in range(3):
					var c: Color = painter.call(Vector2(x + (sx + 0.5) / 3.0, y + (sy + 0.5) / 3.0))
					r += c.r * c.a; g += c.g * c.a; b += c.b * c.a; a += c.a
			if a > 0.0: img.set_pixel(x, y, Color(r / a, g / a, b / a, a / 9.0))
	return ImageTexture.create_from_image(img)

static func _sd_round_rect(p: Vector2, rect: Rect2, radius: float) -> float:
	var q := (p - rect.get_center()).abs() - (rect.size * 0.5 - Vector2(radius, radius))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius

static func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _check_icon(p: Dictionary, checked: bool, enabled: bool) -> ImageTexture:
	var fade := 1.0 if enabled else 0.4
	return _icon(16, 16, func(pt: Vector2) -> Color:
		var d := _sd_round_rect(pt, Rect2(0.5, 0.5, 15, 15), 3.5)
		if d > 0.0: return Color(0, 0, 0, 0)
		var c: Color
		if checked:
			c = p.accent_fill
			if minf(_sd_segment(pt, Vector2(4, 8.4), Vector2(6.8, 11.2)), _sd_segment(pt, Vector2(6.8, 11.2), Vector2(12, 5.2))) < 1.15: c = p.on_accent
		else:
			c = p.border_strong if d > -1.2 else p.control
		c.a *= fade
		return c)

static func _switch_icon(p: Dictionary, on: bool, enabled: bool) -> ImageTexture:
	var fade := 1.0 if enabled else 0.4
	return _icon(32, 18, func(pt: Vector2) -> Color:
		var d := _sd_round_rect(pt, Rect2(0.5, 1, 31, 16), 8.0)
		if d > 0.0: return Color(0, 0, 0, 0)
		var knob := pt.distance_to(Vector2(23 if on else 9, 9)) <= 5.6
		var c: Color
		if on: c = p.on_accent if knob else p.accent_fill
		else: c = p.text2 if knob else (p.border_strong if d > -1.0 else p.control_pressed)
		c.a *= fade
		return c)

static func _grabber_icon(p: Dictionary, radius: float, lift: bool, enabled: bool) -> ImageTexture:
	var size := 18
	return _icon(size, size, func(pt: Vector2) -> Color:
		var d := pt.distance_to(Vector2(9, 9))
		if d > radius: return Color(0, 0, 0, 0)
		var c: Color = (p.accent if lift else p.accent_fill) if enabled else p.border_strong
		if d > radius - 1.4: c = p.panel
		return c)

static func _chevron_icon(color: Color) -> ImageTexture:
	return _icon(10, 6, func(pt: Vector2) -> Color:
		return color if minf(_sd_segment(pt, Vector2(1.2, 1.2), Vector2(5, 4.8)), _sd_segment(pt, Vector2(5, 4.8), Vector2(8.8, 1.2))) < 0.85 else Color(0, 0, 0, 0))

static func _updown_icon(color: Color) -> ImageTexture:
	return _icon(8, 12, func(pt: Vector2) -> Color:
		var up := pt.y < 6.0
		var local := pt.y if up else 12.0 - pt.y
		# small triangles: apex towards the outside
		var half := (local - 1.0) * 0.9
		return color if local >= 1.2 and local <= 4.6 and absf(pt.x - 4.0) <= half + 0.4 else Color(0, 0, 0, 0))

static func _close_icon(color: Color) -> ImageTexture:
	return _icon(12, 12, func(pt: Vector2) -> Color:
		return color if minf(_sd_segment(pt, Vector2(2, 2), Vector2(10, 10)), _sd_segment(pt, Vector2(10, 2), Vector2(2, 10))) < 0.9 else Color(0, 0, 0, 0))

static func _dots_icon(color: Color, vertical: bool) -> ImageTexture:
	var w := 5 if vertical else 24
	var h := 24 if vertical else 5
	return _icon(w, h, func(pt: Vector2) -> Color:
		for i in range(3):
			var at := Vector2(2.5, 6.0 + 6.0 * i) if vertical else Vector2(6.0 + 6.0 * i, 2.5)
			if pt.distance_to(at) <= 1.2: return color
		return Color(0, 0, 0, 0))

# ---------- style helpers ----------

static func _box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 5, margins: Vector4 = Vector4(10, 5, 10, 5), width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = border
	s.set_border_width_all(width if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margins.x; s.content_margin_top = margins.y; s.content_margin_right = margins.z; s.content_margin_bottom = margins.w
	s.anti_aliasing = true
	return s

static func _focus(p: Dictionary, radius: int = 5) -> StyleBoxFlat:
	var s := _box(Color(0, 0, 0, 0), p.accent, radius, Vector4(0, 0, 0, 0))
	s.draw_center = false
	return s

static func _line(color: Color, vertical: bool) -> StyleBoxLine:
	var line := StyleBoxLine.new(); line.color = color; line.thickness = 1; line.vertical = vertical
	return line

static func _empty(margins: Vector4 = Vector4(0, 0, 0, 0)) -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = margins.x; s.content_margin_top = margins.y; s.content_margin_right = margins.z; s.content_margin_bottom = margins.w
	return s

static func _button_states(t: Theme, type: String, p: Dictionary, normal: Color, hover: Color, pressed: Color, border: Color, border_hover: Color, font: Color, font_hover: Color, font_pressed: Color, margins: Vector4 = Vector4(12, 5, 12, 5), radius: int = 5) -> void:
	t.set_stylebox("normal", type, _box(normal, border, radius, margins))
	t.set_stylebox("hover", type, _box(hover, border_hover, radius, margins))
	t.set_stylebox("pressed", type, _box(pressed, border_hover, radius, margins))
	t.set_stylebox("hover_pressed", type, _box(pressed.lightened(0.08), border_hover, radius, margins))
	t.set_stylebox("disabled", type, _box(p.panel, p.border, radius, margins))
	t.set_stylebox("focus", type, _focus(p, radius))
	t.set_color("font_color", type, font); t.set_color("font_hover_color", type, font_hover)
	t.set_color("font_pressed_color", type, font_pressed); t.set_color("font_hover_pressed_color", type, font_pressed)
	t.set_color("font_focus_color", type, font); t.set_color("font_disabled_color", type, p.disabled)

static func _variation(t: Theme, name: String, base: String) -> void:
	t.add_type(name)
	t.set_type_variation(name, base)

static func build(dark: bool) -> Theme:
	var p: Dictionary = palette(dark)
	var t := Theme.new()
	t.default_font = Lang.font()
	t.default_font_size = 13
	# containers: 8 px grid
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	t.set_constant("h_separation", "GridContainer", 8)
	t.set_constant("v_separation", "GridContainer", 8)
	for pad in [["Pad4", 4], ["Pad8", 8], ["Pad12", 12]]:
		_variation(t, pad[0], "MarginContainer")
		for side in ["left", "top", "right", "bottom"]: t.set_constant("margin_" + side, pad[0], pad[1])
	# panels
	t.set_stylebox("panel", "PanelContainer", _box(p.panel, p.border, 6, Vector4(8, 8, 8, 8)))
	_variation(t, "AppWindow", "PanelContainer"); t.set_stylebox("panel", "AppWindow", _box(p.window, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0)))
	_variation(t, "Bar", "PanelContainer"); t.set_stylebox("panel", "Bar", _box(p.panel, p.border, 6, Vector4(8, 6, 8, 6)))
	_variation(t, "Plain", "PanelContainer"); t.set_stylebox("panel", "Plain", _empty())
	_variation(t, "Raised", "PanelContainer"); t.set_stylebox("panel", "Raised", _box(p.control, p.border, 6, Vector4(12, 10, 12, 10)))
	# labels
	t.set_color("font_color", "Label", p.text)
	for item in [["Secondary", p.text2, 13], ["Muted", p.muted, 12], ["Hint", p.muted, 12], ["Unit", p.muted, 12], ["BigNumber", p.text, 17], ["Title", p.text, 15], ["SectionTitle", p.text, 15],
			["Warn", p.amber, 12], ["Danger", p.red, 13], ["Accent", p.accent, 13], ["StatusText", p.text2, 12], ["StatusStrong", p.text, 12]]:
		_variation(t, item[0], "Label")
		t.set_color("font_color", item[0], item[1]); t.set_font_size("font_size", item[0], item[2])
	# buttons
	_button_states(t, "Button", p, p.control, p.control_hover, p.control_pressed, p.border_strong, p.border_strong, p.text, p.text, p.text)
	for state in ["icon_normal_color", "icon_hover_color", "icon_hover_pressed_color", "icon_pressed_color", "icon_focus_color"]: t.set_color(state, "Button", p.text)
	t.set_color("icon_disabled_color", "Button", p.disabled)
	_button_states(t, "MenuButton", p, p.control, p.control_hover, p.control_pressed, p.border_strong, p.border_strong, p.text, p.text, p.text)
	_button_states(t, "OptionButton", p, p.control, p.control_hover, p.control_pressed, p.border_strong, p.border_strong, p.text, p.text, p.text, Vector4(10, 5, 8, 5))
	t.set_icon("arrow", "OptionButton", _chevron_icon(p.text2)); t.set_constant("arrow_margin", "OptionButton", 8); t.set_constant("modulate_arrow", "OptionButton", 0)
	_variation(t, "RecordButton", "Button")
	_button_states(t, "RecordButton", p, Color(0, 0, 0, 0), p.red_soft, p.red_fill, p.red, p.red, p.red, p.red, p.on_accent, Vector4(14, 5, 14, 5))
	_variation(t, "RecordActive", "Button")
	_button_states(t, "RecordActive", p, p.red_fill, p.red_fill.lightened(0.08), p.red_fill.darkened(0.1), p.red_fill, p.red_fill, p.on_accent, p.on_accent, p.on_accent, Vector4(14, 5, 14, 5))
	t.set_color("font_disabled_color", "RecordActive", p.on_accent)
	t.set_stylebox("disabled", "RecordActive", _box(p.red_fill, p.red_fill, 5, Vector4(14, 5, 14, 5)))
	_variation(t, "SwitchButton", "Button")
	_button_states(t, "SwitchButton", p, p.control, p.control_hover, p.accent_fill, p.border_strong, p.border_strong, p.text2, p.text, p.on_accent, Vector4(12, 5, 12, 5))
	t.set_stylebox("hover_pressed", "SwitchButton", _box(p.accent_fill.lightened(0.1), p.accent_fill, 5, Vector4(12, 5, 12, 5)))
	t.set_stylebox("pressed", "SwitchButton", _box(p.accent_fill, p.accent_fill, 5, Vector4(12, 5, 12, 5)))
	_variation(t, "ToolButton", "Button")
	_button_states(t, "ToolButton", p, p.control, p.control_hover, p.control_pressed, p.border, p.border_strong, p.text2, p.text, p.text, Vector4(9, 3, 9, 3), 4)
	_variation(t, "Chip", "Button")
	_button_states(t, "Chip", p, p.accent_soft, p.control_hover, p.control_pressed, Color(0, 0, 0, 0), p.border_strong, p.text, p.text, p.text, Vector4(9, 2, 9, 2), 10)
	t.set_font_size("font_size", "Chip", 12)
	# check boxes, switches
	for type in ["CheckBox", "CheckButton"]:
		for state in ["normal", "pressed", "disabled", "hover", "hover_pressed"]: t.set_stylebox(state, type, _empty(Vector4(2, 3, 2, 3)))
		t.set_stylebox("focus", type, _focus(p, 4))
		t.set_color("font_color", type, p.text); t.set_color("font_hover_color", type, p.text); t.set_color("font_pressed_color", type, p.text)
		t.set_color("font_hover_pressed_color", type, p.text); t.set_color("font_focus_color", type, p.text); t.set_color("font_disabled_color", type, p.disabled)
		t.set_constant("h_separation", type, 8)
		var hover_box := _box(p.control_hover, Color(0, 0, 0, 0), 4, Vector4(2, 3, 2, 3))
		t.set_stylebox("hover", type, hover_box); t.set_stylebox("hover_pressed", type, hover_box)
	t.set_icon("checked", "CheckBox", _check_icon(p, true, true)); t.set_icon("unchecked", "CheckBox", _check_icon(p, false, true))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(p, true, false)); t.set_icon("unchecked_disabled", "CheckBox", _check_icon(p, false, false))
	for suffix in ["", "_mirrored"]:
		t.set_icon("checked" + suffix, "CheckButton", _switch_icon(p, true, true)); t.set_icon("unchecked" + suffix, "CheckButton", _switch_icon(p, false, true))
		t.set_icon("checked_disabled" + suffix, "CheckButton", _switch_icon(p, true, false)); t.set_icon("unchecked_disabled" + suffix, "CheckButton", _switch_icon(p, false, false))
	# line edit, spin box
	t.set_stylebox("normal", "LineEdit", _box(p.control, p.border_strong, 5, Vector4(8, 4, 8, 4)))
	t.set_stylebox("focus", "LineEdit", _box(p.control, p.accent, 5, Vector4(8, 4, 8, 4)))
	t.set_stylebox("read_only", "LineEdit", _box(p.panel, p.border, 5, Vector4(8, 4, 8, 4)))
	t.set_color("font_color", "LineEdit", p.text); t.set_color("font_uneditable_color", "LineEdit", p.disabled); t.set_color("font_selected_color", "LineEdit", p.text)
	t.set_color("caret_color", "LineEdit", p.accent); t.set_color("selection_color", "LineEdit", Color(p.accent, 0.35)); t.set_color("font_placeholder_color", "LineEdit", p.muted)
	t.set_icon("updown", "SpinBox", _updown_icon(p.text2))
	for name in ["up_background", "up_background_hovered", "up_background_pressed", "up_background_disabled", "down_background", "down_background_hovered", "down_background_pressed", "down_background_disabled"]:
		t.set_stylebox(name, "SpinBox", _box(p.control_hover if "hovered" in name or "pressed" in name else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, Vector4(0, 0, 0, 0)))
	for name in ["up_icon_modulate", "up_hover_icon_modulate", "up_pressed_icon_modulate", "down_icon_modulate", "down_hover_icon_modulate", "down_pressed_icon_modulate"]: t.set_color(name, "SpinBox", p.text2)
	# slider
	var track := _box(p.control_pressed, Color(0, 0, 0, 0), 2, Vector4(0, 2, 0, 2))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", _box(p.accent_fill, Color(0, 0, 0, 0), 2, Vector4(0, 2, 0, 2)))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(p.accent, Color(0, 0, 0, 0), 2, Vector4(0, 2, 0, 2)))
	t.set_icon("grabber", "HSlider", _grabber_icon(p, 7.0, false, true)); t.set_icon("grabber_highlight", "HSlider", _grabber_icon(p, 8.0, true, true)); t.set_icon("grabber_disabled", "HSlider", _grabber_icon(p, 6.0, false, false))
	# progress
	t.set_stylebox("background", "ProgressBar", _box(p.control_pressed, Color(0, 0, 0, 0), 2, Vector4(0, 0, 0, 0)))
	t.set_stylebox("fill", "ProgressBar", _box(p.accent_fill, Color(0, 0, 0, 0), 2, Vector4(0, 0, 0, 0)))
	t.set_color("font_color", "ProgressBar", p.text)
	_variation(t, "RecProgress", "ProgressBar")
	t.set_stylebox("fill", "RecProgress", _box(p.red_fill, Color(0, 0, 0, 0), 2, Vector4(0, 0, 0, 0)))
	# scroll bars
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, _empty(Vector4(5, 5, 5, 5)))
		t.set_stylebox("scroll_focus", type, _empty(Vector4(5, 5, 5, 5)))
		t.set_stylebox("grabber", type, _box(p.border_strong, Color(0, 0, 0, 0), 3, Vector4(5, 5, 5, 5)))
		t.set_stylebox("grabber_highlight", type, _box(p.muted, Color(0, 0, 0, 0), 3, Vector4(5, 5, 5, 5)))
		t.set_stylebox("grabber_pressed", type, _box(p.accent, Color(0, 0, 0, 0), 3, Vector4(5, 5, 5, 5)))
	# tabs
	var tab_margin := Vector4(12, 7, 12, 7)
	var selected := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, tab_margin)
	selected.border_width_bottom = 2; selected.border_color = p.accent
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, selected)
		t.set_stylebox("tab_unselected", type, _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, tab_margin))
		t.set_stylebox("tab_hovered", type, _box(p.control_hover, Color(0, 0, 0, 0), 0, tab_margin))
		t.set_stylebox("tab_disabled", type, _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, tab_margin))
		t.set_stylebox("tab_focus", type, _empty())
		t.set_color("font_selected_color", type, p.text); t.set_color("font_unselected_color", type, p.text2); t.set_color("font_hovered_color", type, p.text)
		t.set_color("font_disabled_color", type, p.disabled)
	t.set_stylebox("panel", "TabContainer", _empty(Vector4(0, 8, 0, 0)))
	var tabbar := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0))
	tabbar.border_width_bottom = 1; tabbar.border_color = p.border
	t.set_stylebox("tabbar_background", "TabContainer", tabbar)
	t.set_constant("side_margin", "TabContainer", 0)
	# tree (table)
	t.set_stylebox("panel", "Tree", _box(p.chart_bg, p.border, 5, Vector4(0, 0, 0, 0)))
	t.set_stylebox("focus", "Tree", _empty())
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]: t.set_stylebox(state, "Tree", _box(p.accent_soft, Color(0, 0, 0, 0), 0, Vector4(4, 2, 4, 2)))
	t.set_stylebox("hovered", "Tree", _box(p.control_hover, Color(0, 0, 0, 0), 0, Vector4(4, 2, 4, 2)))
	t.set_icon("checked", "Tree", _check_icon(p, true, true)); t.set_icon("unchecked", "Tree", _check_icon(p, false, true))
	t.set_icon("checked_disabled", "Tree", _check_icon(p, true, false)); t.set_icon("unchecked_disabled", "Tree", _check_icon(p, false, false))
	t.set_stylebox("cursor", "Tree", _empty()); t.set_stylebox("cursor_unfocused", "Tree", _empty())
	var head := _box(p.panel, p.border, 0, Vector4(8, 5, 8, 5))
	for state in ["title_button_normal", "title_button_pressed", "title_button_hover"]: t.set_stylebox(state, "Tree", head)
	t.set_color("title_button_color", "Tree", p.text2); t.set_color("font_color", "Tree", p.text); t.set_color("font_selected_color", "Tree", p.text)
	t.set_color("guide_color", "Tree", Color(p.border, 0.5))
	t.set_constant("v_separation", "Tree", 3); t.set_constant("h_separation", "Tree", 8); t.set_constant("draw_guides", "Tree", 0); t.set_constant("draw_relationship_lines", "Tree", 0)
	# popups and tooltips
	t.set_stylebox("panel", "PopupMenu", _box(p.control, p.border_strong, 6, Vector4(6, 6, 6, 6)))
	t.set_stylebox("hover", "PopupMenu", _box(p.accent_soft, Color(0, 0, 0, 0), 4, Vector4(4, 2, 4, 2)))
	t.set_color("font_color", "PopupMenu", p.text); t.set_color("font_hover_color", "PopupMenu", p.text); t.set_color("font_disabled_color", "PopupMenu", p.disabled); t.set_color("font_separator_color", "PopupMenu", p.muted); t.set_color("font_accelerator_color", "PopupMenu", p.muted); t.set_color("font_hover_color", "PopupMenu", p.text)
	t.set_stylebox("separator", "PopupMenu", _line(p.border_strong, false)); t.set_stylebox("labeled_separator_left", "PopupMenu", _line(p.border_strong, false)); t.set_stylebox("labeled_separator_right", "PopupMenu", _line(p.border_strong, false))
	t.set_constant("v_separation", "PopupMenu", 8); t.set_constant("h_separation", "PopupMenu", 8)
	t.set_icon("checked", "PopupMenu", _check_icon(p, true, true)); t.set_icon("unchecked", "PopupMenu", _check_icon(p, false, true))
	t.set_icon("checked_disabled", "PopupMenu", _check_icon(p, true, false)); t.set_icon("unchecked_disabled", "PopupMenu", _check_icon(p, false, false))
	t.set_stylebox("panel", "TooltipPanel", _box(p.control_pressed, p.border_strong, 5, Vector4(10, 6, 10, 6)))
	t.set_color("font_color", "TooltipLabel", p.text); t.set_font_size("font_size", "TooltipLabel", 12)
	# dialogs and their windows (embedded sub-windows draw the border and the title bar themselves)
	# Like the default theme: small content margins, and the frame (title bar included) expands outwards.
	var window_box := _box(p.panel, p.border_strong, 8, Vector4(10, 28, 10, 8))
	window_box.expand_margin_left = 8.0; window_box.expand_margin_top = 36.0; window_box.expand_margin_right = 8.0; window_box.expand_margin_bottom = 6.0
	t.set_stylebox("embedded_border", "Window", window_box)
	var window_idle := _box(p.panel, p.border, 8, Vector4(10, 28, 10, 8))
	window_idle.expand_margin_left = 8.0; window_idle.expand_margin_top = 36.0; window_idle.expand_margin_right = 8.0; window_idle.expand_margin_bottom = 6.0
	t.set_stylebox("embedded_unfocused_border", "Window", window_idle)
	t.set_color("title_color", "Window", p.text); t.set_color("title_outline_modulate", "Window", Color(0, 0, 0, 0)); t.set_constant("title_outline_size", "Window", 0)
	t.set_font_size("title_font_size", "Window", 14)
	t.set_icon("close", "Window", _close_icon(p.text2)); t.set_icon("close_pressed", "Window", _close_icon(p.text))
	t.set_stylebox("panel", "AcceptDialog", _box(p.panel, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0)))
	t.set_constant("buttons_separation", "AcceptDialog", 8)
	t.set_color("folder_icon_color", "FileDialog", p.accent); t.set_color("file_icon_color", "FileDialog", p.text2); t.set_color("file_disabled_color", "FileDialog", p.disabled)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]: t.set_color(state, "FileDialog", p.text)
	# lists, text areas, rich text (file dialog, help, licences)
	t.set_stylebox("panel", "ItemList", _box(p.chart_bg, p.border, 5, Vector4(4, 4, 4, 4)))
	t.set_stylebox("focus", "ItemList", _empty())
	for state in ["selected", "selected_focus"]: t.set_stylebox(state, "ItemList", _box(p.accent_soft, Color(0, 0, 0, 0), 3, Vector4(4, 2, 4, 2)))
	t.set_stylebox("hovered", "ItemList", _box(p.control_hover, Color(0, 0, 0, 0), 3, Vector4(4, 2, 4, 2)))
	t.set_stylebox("hovered_selected", "ItemList", _box(p.accent_soft, Color(0, 0, 0, 0), 3, Vector4(4, 2, 4, 2)))
	t.set_stylebox("cursor", "ItemList", _empty()); t.set_stylebox("cursor_unfocused", "ItemList", _empty())
	t.set_color("font_color", "ItemList", p.text); t.set_color("font_selected_color", "ItemList", p.text); t.set_color("font_hovered_color", "ItemList", p.text); t.set_color("guide_color", "ItemList", p.border)
	t.set_stylebox("normal", "TextEdit", _box(p.chart_bg, p.border_strong, 5, Vector4(8, 6, 8, 6)))
	t.set_stylebox("focus", "TextEdit", _box(p.chart_bg, p.accent, 5, Vector4(8, 6, 8, 6)))
	t.set_stylebox("read_only", "TextEdit", _box(p.chart_bg, p.border, 5, Vector4(8, 6, 8, 6)))
	t.set_color("font_color", "TextEdit", p.text); t.set_color("font_readonly_color", "TextEdit", p.text2); t.set_color("font_selected_color", "TextEdit", p.text)
	t.set_color("selection_color", "TextEdit", Color(p.accent, 0.35)); t.set_color("caret_color", "TextEdit", p.accent); t.set_color("background_color", "TextEdit", Color(0, 0, 0, 0))
	t.set_stylebox("normal", "RichTextLabel", _empty(Vector4(4, 4, 4, 4))); t.set_stylebox("focus", "RichTextLabel", _focus(p, 4))
	t.set_color("default_color", "RichTextLabel", p.text); t.set_color("selection_color", "RichTextLabel", Color(p.accent, 0.35)); t.set_color("font_selected_color", "RichTextLabel", p.text)
	for size_name in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]: t.set_font_size(size_name, "RichTextLabel", 13)
	t.set_constant("line_separation", "RichTextLabel", 3)
	# banners
	_variation(t, "BannerError", "PanelContainer"); t.set_stylebox("panel", "BannerError", _box(p.red_soft, p.red, 6, Vector4(12, 8, 8, 8)))
	_variation(t, "BannerInfo", "PanelContainer"); t.set_stylebox("panel", "BannerInfo", _box(p.accent_soft, p.accent, 6, Vector4(12, 8, 8, 8)))
	# separators and splits
	for type in ["VSeparator", "HSeparator"]:
		var line := StyleBoxLine.new(); line.color = p.border_strong; line.thickness = 1; line.vertical = type == "VSeparator"
		line.grow_begin = -5.0; line.grow_end = -5.0
		t.set_stylebox("separator", type, line); t.set_constant("separation", type, 17 if type == "VSeparator" else 9)
	for type in ["HSplitContainer", "VSplitContainer", "SplitContainer"]:
		t.set_constant("separation", type, 8); t.set_constant("autohide", type, 0); t.set_constant("minimum_grab_thickness", type, 8)
		t.set_stylebox("split_bar_background", type, _box(Color(p.border_strong, 0.35), Color(0, 0, 0, 0), 3, Vector4(0, 0, 0, 0)))
		t.set_icon("h_grabber", type, _dots_icon(p.border_strong, true)); t.set_icon("v_grabber", type, _dots_icon(p.border_strong, false))
	# custom-drawn controls read these
	t.set_color("text", "NavList", p.text); t.set_color("sub", "NavList", p.muted); t.set_color("hover", "NavList", p.control_hover)
	t.set_color("selected", "NavList", p.accent_soft); t.set_color("accent", "NavList", p.accent); t.set_color("focus", "NavList", p.accent); t.set_color("mark", "NavList", p.amber)
	for key in ["chart_bg", "chart_grid", "chart_axis", "border"]: t.set_color(key.trim_prefix("chart_"), "Chart", p[key])
	t.set_color("ink", "Chart", p.text2); t.set_color("muted", "Chart", p.muted); t.set_color("text", "Chart", p.text); t.set_color("amber", "Chart", p.amber); t.set_color("accent", "Chart", p.accent)
	t.set_constant("light", "Chart", int(p.light))
	return t
