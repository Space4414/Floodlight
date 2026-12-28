extends CanvasLayer
## PES-style multi-touch controls with flick gestures and a layout editor.
signal joystick_changed(direction: Vector2)
signal pass_pressed
signal shoot_pressed
signal pass_released
signal shoot_released
signal kick_pressed(kind: String)
signal kick_flicked(kind: String)
signal kick_released(kind: String)
signal switch_pressed
signal switch_flicked(direction: Vector2)
signal press_changed(held: bool)
signal tackle_pressed
signal reset_pressed
signal sprint_changed(held: bool)
signal camera_height_changed(height: float)
signal pause_pressed
signal editor_closed

const STICK_RADIUS := 105.0
const SAVE_PATH := "user://controls.cfg"
const FLICK := 45.0
# Centres measured on a 1280x720 screen, from the PES 2021 layout.
const DEFAULTS := {
	"attack": {"THROUGH": Vector2(1023, 464), "SHOOT": Vector2(1183, 425), "PASS": Vector2(983, 625), "SPRINT": Vector2(1171, 612), "STICK": Vector2(185, 520)},
	"defend": {"SPRINT": Vector2(1023, 464), "TACKLE": Vector2(1183, 425), "SWITCH": Vector2(983, 625), "PRESS": Vector2(1171, 612), "STICK": Vector2(185, 520)}}


class Pad:
	extends Control
	var caption := ""
	var arrows: Array = []
	var lit := Vector2.ZERO
	var fill := Color(0.24, 0.47, 0.27)
	var label: Label

	func _ready() -> void:
		label = Label.new()
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", (23 if caption.length() > 6 else 26) if size.x > 120.0 else 18)
		label.text = caption
		add_child(label)

	func _draw() -> void:
		var centre := size * 0.5
		var radius := size.x * 0.5
		draw_circle(centre, radius, Color(0.45, 0.47, 0.5, 0.75))
		draw_circle(centre, radius * 0.89, fill.darkened(0.35))
		draw_circle(centre, radius * 0.84, fill)
		draw_arc(centre, radius * 0.66, 0.0, TAU, 48, fill.lightened(0.18), 2.0, true)
		for direction: Vector2 in arrows:
			var tip := centre + direction * radius * 0.79
			var side := direction.orthogonal() * radius * 0.07
			var back := tip - direction * radius * 0.09
			var color := Color(1.0, 0.9, 0.2) if direction == lit else Color(1, 1, 1, 0.9)
			draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), color)


var adaptive_layout := true
var opacity := 0.85
var editing := false

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_value := Vector2.ZERO
var _base: Panel
var _knob: Panel
var _root: Control
var _buttons := {}
var _held := {}
var _custom := {}
var _config := ConfigFile.new()
var _defending := false
var _power: ColorRect
var _camera_toggle: Button
var _camera_panel: PanelContainer
var _camera_slider: HSlider
var _camera_label: Label
var _editor: PanelContainer
var _size_slider: HSlider
var _tabs := {}
var _picked := ""
var _drag_finger := -1


func _ready() -> void:
	if _config.load(SAVE_PATH) == OK:
		opacity = float(_config.get_value("look", "opacity", opacity))
		_custom = _config.get_value("layout", "buttons", {})
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_base = _circle(230.0, Color(0.12, 0.15, 0.18, 0.55))
	_knob = _circle(100.0, Color(0.92, 0.94, 0.98, 0.9))
	var all := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
	var vertical := [Vector2.UP, Vector2.DOWN]
	_pad("PASS", "Pass", 160.0, all)
	_pad("THROUGH", "Through", 160.0, all)
	_pad("SHOOT", "Shoot", 160.0, vertical)
	_pad("SPRINT", "Dash", 186.0, [])
	_pad("SWITCH", "Switch", 160.0, all)
	_pad("PRESS", "Press", 186.0, vertical)
	_pad("TACKLE", "Tackle", 160.0, [])
	_pad("PAUSE", "Pause", 100.0, [])
	_pad("RESET", "Reset", 90.0, [])
	_power = ColorRect.new()
	_power.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power.visible = false
	_root.add_child(_power)
	_camera_toggle = _text_button("CAM", _toggle_camera_panel)
	_camera_toggle.size = Vector2(110, 58)
	_root.add_child(_camera_toggle)
	_camera_panel = PanelContainer.new()
	_camera_panel.size = Vector2(380, 112)
	_camera_panel.visible = false
	_root.add_child(_camera_panel)
	var column := VBoxContainer.new()
	_camera_panel.add_child(column)
	_camera_label = Label.new()
	_camera_label.add_theme_font_size_override("font_size", 20)
	column.add_child(_camera_label)
	_camera_slider = _slider(column, 22.0, 44.0, 1.0, 31.0, _on_camera_height_changed)
	set_camera_height(31.0)
	_build_editor()
	get_viewport().size_changed.connect(_layout)
	_show_mode()


func _pad(key: String, caption: String, diameter: float, arrows: Array) -> void:
	var pad := Pad.new()
	pad.name = key
	pad.caption = caption
	pad.arrows = arrows
	pad.size = Vector2.ONE * diameter
	pad.pivot_offset = pad.size * 0.5
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if key in ["PAUSE", "RESET"]:
		pad.fill = Color(0.12, 0.16, 0.22)
	_root.add_child(pad)
	_buttons[key] = pad


func _circle(diameter: float, color: Color) -> Panel:
	var panel := Panel.new()
	panel.size = Vector2.ONE * diameter
	panel.pivot_offset = panel.size * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(diameter * 0.5))
	style.set_border_width_all(3)
	style.border_color = Color(0.72, 0.78, 0.92, 0.85)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	return panel


func _text_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(110, 58)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	return button


func _slider(parent: Control, low: float, high: float, step: float, value: float, action: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(340, 40)
	slider.value_changed.connect(action)
	parent.add_child(slider)
	return slider


# --- Layout ---------------------------------------------------------------

func _mode() -> String:
	return "defend" if _defending else "attack"


func _factor() -> float:
	var s := get_viewport().get_visible_rect().size
	return clampf(minf(s.x / 1280.0, s.y / 720.0), 0.55, 1.0) if adaptive_layout else 1.0


# x, y as fractions of the screen; z is the size multiplier.
func _placement(key: String) -> Vector3:
	var id := _mode() + "/" + key
	if _custom.has(id):
		return _custom[id]
	var s := get_viewport().get_visible_rect().size
	var reference: Vector2 = DEFAULTS[_mode()][key]
	# The stick hugs the bottom-left corner, the buttons the bottom-right.
	var x := reference.x * _factor() if key == "STICK" else s.x - (1280.0 - reference.x) * _factor()
	return Vector3(x / s.x, (s.y - (720.0 - reference.y) * _factor()) / s.y, 1.0)


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var factor := _factor()
	for key in DEFAULTS[_mode()]:
		var place := _placement(key)
		var centre := Vector2(place.x, place.y) * s
		if key == "STICK":
			_base.scale = Vector2.ONE * factor * place.z
			_knob.scale = _base.scale
			_base.position = centre - _base.size * 0.5
			_stick_origin = centre
		else:
			_buttons[key].scale = Vector2.ONE * factor * place.z
			_buttons[key].position = centre - _buttons[key].size * 0.5
	for entry in [["RESET", Vector2(s.x - 70, 70)], ["PAUSE", Vector2(s.x - 330, 70)]]:
		_buttons[entry[0]].position = entry[1] - _buttons[entry[0]].size * 0.5
	_camera_toggle.position = Vector2(s.x - 250.0, 40.0)
	_camera_panel.position = Vector2(s.x - 465.0, 110.0)
	_editor.position = Vector2(s.x * 0.5 - 300.0, 12.0)
	for control: Control in _buttons.values() + [_base, _knob]:
		control.self_modulate.a = 1.0
		control.modulate.a = opacity
	_move_knob()


func set_defending_state(defending: bool) -> void:
	if _defending != defending and not editing:
		_defending = defending
		_show_mode()


func _show_mode() -> void:
	for key in ["PASS", "THROUGH", "SHOOT", "SWITCH", "PRESS", "TACKLE", "SPRINT"]:
		_buttons[key].visible = DEFAULTS[_mode()].has(key)
	# Forget fingers on buttons that just disappeared.
	for finger in _held.keys():
		var pad: Pad = _held[finger].pad
		if not pad.visible:
			if pad.name == "PRESS":
				press_changed.emit(false)
			else:
				kick_flicked.emit("")
			_reset_pad(pad)
			_held.erase(finger)
	_layout()


# --- Touch ----------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Ignore the fake mouse events Android sends for the first finger.
	if event.device == InputEvent.DEVICE_ID_EMULATION or not visible:
		return
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(99, event.position, event.pressed)
	elif event is InputEventMouseMotion:
		_drag(99, event.position)


func _hit(at: Vector2) -> String:
	for key in _buttons:
		var pad: Pad = _buttons[key]
		if pad.visible and at.distance_to(pad.position + pad.size * 0.5) <= pad.size.x * 0.52 * pad.scale.x:
			return key
	return ""


func _touch(finger: int, at: Vector2, down: bool) -> void:
	if editing:
		_edit_touch(finger, at, down)
		return
	if not down:
		if finger == _stick_finger:
			_stick_finger = -1
			_set_stick(_stick_origin)
		if _held.has(finger):
			_let_go(_held[finger], at)
			_held.erase(finger)
		return
	var key := _hit(at)
	if key != "":
		var pad: Pad = _buttons[key]
		_held[finger] = {"pad": pad, "from": at, "kind": ""}
		pad.modulate = Color(1.35, 1.35, 1.35, minf(1.0, opacity + 0.15))
		match key:
			"PASS": pass_pressed.emit()
			"SHOOT": shoot_pressed.emit()
			"THROUGH": kick_pressed.emit("THROUGH")
			"PRESS": press_changed.emit(true)
			"TACKLE": tackle_pressed.emit()
			"SPRINT": sprint_changed.emit(true)
			"RESET": reset_pressed.emit()
			"PAUSE": pause_pressed.emit()
		return
	var near := at.distance_to(_stick_origin) < STICK_RADIUS * 2.0 * _base.scale.x
	var s := get_viewport().get_visible_rect().size
	if _stick_finger == -1 and (near or (at.x < s.x * 0.45 and at.y > s.y * 0.35)):
		_stick_finger = finger
		_set_stick(at)


# Which kick a flick turns this button into, if any.
func _flick_kind(key: String, offset: Vector2) -> String:
	if offset.length() < FLICK or absf(offset.y) < absf(offset.x):
		return ""
	var up := offset.y < 0.0
	match key:
		"PASS": return "LOB" if up else ""
		"THROUGH": return "LOB THRU" if up else ""
		"SHOOT": return "chip" if up else "low"
	return ""


func _drag(finger: int, at: Vector2) -> void:
	if editing:
		if finger == _drag_finger:
			_move_picked(at)
		return
	if finger == _stick_finger:
		_set_stick(at)
	if not _held.has(finger):
		return
	var held: Dictionary = _held[finger]
	var pad: Pad = held.pad
	if not pad.name in [&"PASS", &"THROUGH", &"SHOOT"]:
		return
	var kind := _flick_kind(String(pad.name), at - held.from)
	if kind == held.kind:
		return
	held.kind = kind
	# Light the arrow and rename the button so the flick is visible.
	pad.lit = Vector2.ZERO if kind == "" else (Vector2.DOWN if kind == "low" else Vector2.UP)
	pad.label.text = pad.caption if kind == "" else {"LOB": "Lob", "LOB THRU": "Lob Thru", "chip": "Chip", "low": "Low"}[kind]
	pad.queue_redraw()
	var plain: String = {"PASS": "pass", "THROUGH": "THROUGH", "SHOOT": "shoot"}[String(pad.name)]
	kick_flicked.emit(plain if kind == "" else kind)


func _reset_pad(pad: Pad) -> void:
	pad.modulate = Color(1, 1, 1, opacity)
	pad.lit = Vector2.ZERO
	pad.label.text = pad.caption
	pad.queue_redraw()


func _let_go(held: Dictionary, at: Vector2) -> void:
	_drag_kind_update(held, at)
	var pad: Pad = held.pad
	var kind: String = held.kind
	_reset_pad(pad)
	match String(pad.name):
		"PRESS": press_changed.emit(false)
		"SPRINT": sprint_changed.emit(false)
		"SWITCH":
			if (at - held.from).length() > FLICK:
				switch_flicked.emit((at - held.from).normalized())
			else:
				switch_pressed.emit()
		"PASS":
			if kind == "":
				pass_released.emit()
			else:
				kick_released.emit(kind)
		"SHOOT":
			if kind == "":
				shoot_released.emit()
			else:
				kick_released.emit(kind)
		"THROUGH":
			kick_released.emit("THROUGH" if kind == "" else kind)


# A very quick flick may arrive with no drag event before the finger lifts.
func _drag_kind_update(held: Dictionary, at: Vector2) -> void:
	var key := String(held.pad.name)
	var kind := _flick_kind(key, at - held.from)
	if kind != held.kind and key in ["PASS", "THROUGH", "SHOOT"]:
		held.kind = kind
		kick_flicked.emit(kind if kind != "" else {"PASS": "pass", "THROUGH": "THROUGH", "SHOOT": "shoot"}[key])


func _set_stick(at: Vector2) -> void:
	var radius := STICK_RADIUS * _base.scale.x
	_stick_value = (at - _stick_origin).limit_length(radius) / radius
	joystick_changed.emit(_stick_value)
	_move_knob()


func _move_knob() -> void:
	_knob.position = _stick_origin + _stick_value * STICK_RADIUS * _base.scale.x - _knob.size * 0.5


func show_power(amount: float) -> void:
	_power.visible = amount >= 0.0
	var s := get_viewport().get_visible_rect().size
	_power.position = Vector2(s.x * 0.5 - 150.0, 90.0)
	_power.size = Vector2(300.0 * maxf(amount, 0.03), 24.0)
	_power.color = Color(0.3, 0.9, 0.3).lerp(Color(1.0, 0.25, 0.15), maxf(amount, 0.0))


func _toggle_camera_panel() -> void:
	_camera_panel.visible = not _camera_panel.visible


func _on_camera_height_changed(value: float) -> void:
	_camera_label.text = "CAMERA HEIGHT %d m" % int(round(value))
	camera_height_changed.emit(value)


func set_camera_height(value: float) -> void:
	var height := clampf(value, 22.0, 44.0)
	_camera_slider.set_value_no_signal(height)
	_camera_label.text = "CAMERA HEIGHT %d m" % int(round(height))


func set_adaptive_layout(enabled: bool) -> void:
	adaptive_layout = enabled
	_layout()


# --- Editor ---------------------------------------------------------------

func _build_editor() -> void:
	_editor = PanelContainer.new()
	_editor.custom_minimum_size = Vector2(600, 0)
	_editor.visible = false
	_root.add_child(_editor)
	var column := VBoxContainer.new()
	_editor.add_child(column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	for entry in [["attack", "Attacking"], ["defend", "Defending"]]:
		_tabs[entry[0]] = _text_button(entry[1], _show_tab.bind(entry[0] == "defend"))
		row.add_child(_tabs[entry[0]])
	row.add_child(_text_button("Reset", reset_layout))
	row.add_child(_text_button("Done", close_editor))
	for text in ["Opacity", "Size of the last button you touched"]:
		var label := Label.new()
		label.text = text
		column.add_child(label)
		if text == "Opacity":
			_slider(column, 0.2, 1.0, 0.05, opacity, _set_opacity)
		else:
			_size_slider = _slider(column, 0.6, 1.5, 0.05, 1.0, _set_size)


func open_editor() -> void:
	editing = true
	visible = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_editor.visible = true
	_camera_toggle.visible = false
	_camera_panel.visible = false
	_show_tab(false)


func close_editor() -> void:
	editing = false
	_drag_finger = -1
	_editor.visible = false
	_camera_toggle.visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_save()
	_defending = false
	_show_mode()
	editor_closed.emit()


func _show_tab(defending: bool) -> void:
	_defending = defending
	_picked = ""
	_tabs.attack.modulate = Color(0.5, 0.5, 0.5) if defending else Color(0.4, 0.75, 1.0)
	_tabs.defend.modulate = Color(0.4, 0.75, 1.0) if defending else Color(0.5, 0.5, 0.5)
	_show_mode()


func _edit_touch(finger: int, at: Vector2, down: bool) -> void:
	if not down:
		if finger == _drag_finger:
			_drag_finger = -1
			_save()
		return
	if _editor.get_global_rect().has_point(at):
		return
	var key := _hit(at)
	if key in ["PAUSE", "RESET"]:
		return
	if key == "" and at.distance_to(_stick_origin) <= _base.size.x * 0.5 * _base.scale.x:
		key = "STICK"
	if key != "":
		_picked = key
		_drag_finger = finger
		_size_slider.set_value_no_signal(_placement(key).z)


func _move_picked(at: Vector2) -> void:
	var s := get_viewport().get_visible_rect().size
	var place := _placement(_picked)
	place.x = clampf(at.x / s.x, 0.04, 0.96)
	place.y = clampf(at.y / s.y, 0.08, 0.93)
	_custom[_mode() + "/" + _picked] = place
	_layout()


func _set_size(value: float) -> void:
	if _picked != "":
		var place := _placement(_picked)
		place.z = value
		_custom[_mode() + "/" + _picked] = place
		_layout()
		_save()


func _set_opacity(value: float) -> void:
	opacity = value
	_layout()
	_save()


func reset_layout() -> void:
	_custom.clear()
	_picked = ""
	_size_slider.set_value_no_signal(1.0)
	_layout()
	_save()


func _save() -> void:
	_config.set_value("look", "opacity", opacity)
	_config.set_value("layout", "buttons", _custom)
	_config.save(SAVE_PATH)
