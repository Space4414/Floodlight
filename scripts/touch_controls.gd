extends CanvasLayer
## Multi-touch landscape controls: the stick and buttons work at the same time.
signal joystick_changed(direction: Vector2)
signal pass_pressed
signal kick_pressed(kind: String)
signal kick_released(kind: String)
signal shoot_pressed
signal pass_released
signal shoot_released
signal switch_pressed
signal press_changed(held: bool)
signal tackle_pressed
signal reset_pressed
signal sprint_changed(held: bool)
signal camera_height_changed(height: float)
signal pause_pressed
var adaptive_layout := true

const STICK_RADIUS := 105.0

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_value := Vector2.ZERO
var _base: Panel
var _knob: Panel
var _root: Control
var _buttons := {}
var _held := {}
var _defending := false
var _power: ColorRect
var _camera_toggle: Button
var _camera_panel: PanelContainer
var _camera_slider: HSlider
var _camera_label: Label


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_base = _circle(230.0, Color(0.12, 0.15, 0.18, 0.55))
	_knob = _circle(100.0, Color(0.82, 0.86, 0.9, 0.88))
	for entry in [["PAUSE", 105.0], ["PASS", 170.0], ["SHOOT", 185.0], ["SWITCH", 125.0], ["PRESS", 140.0], ["TACKLE", 150.0], ["SPRINT", 150.0], ["RESET", 90.0], ["THROUGH", 135.0], ["LOB", 135.0], ["LOB THRU", 135.0]]:
		var button := _circle(entry[1], Color(0.10, 0.13, 0.19, 0.85))
		button.name = entry[0]
		var label := Label.new()
		label.text = entry[0]
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 18 if entry[0] == "RESET" else 28)
		button.add_child(label)
		_buttons[entry[0]] = button
	_power = ColorRect.new()
	_power.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power.visible = false
	_root.add_child(_power)
	_camera_toggle = Button.new()
	_camera_toggle.text = "CAM"
	_camera_toggle.custom_minimum_size = Vector2(110, 58)
	_camera_toggle.size = Vector2(110, 58)
	_camera_toggle.add_theme_font_size_override("font_size", 22)
	_root.add_child(_camera_toggle)
	_camera_toggle.pressed.connect(_toggle_camera_panel)
	_camera_panel = PanelContainer.new()
	_camera_panel.custom_minimum_size = Vector2(380, 112)
	_camera_panel.size = Vector2(380, 112)
	_camera_panel.visible = false
	_camera_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_camera_panel)
	var camera_column := VBoxContainer.new()
	camera_column.mouse_filter = Control.MOUSE_FILTER_STOP
	_camera_panel.add_child(camera_column)
	_camera_label = Label.new()
	_camera_label.text = "CAMERA HEIGHT 31 m"
	_camera_label.add_theme_font_size_override("font_size", 20)
	camera_column.add_child(_camera_label)
	_camera_slider = HSlider.new()
	_camera_slider.min_value = 22.0
	_camera_slider.max_value = 44.0
	_camera_slider.step = 1.0
	_camera_slider.value = 31.0
	_camera_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camera_slider.custom_minimum_size = Vector2(340, 36)
	camera_column.add_child(_camera_slider)
	_camera_slider.value_changed.connect(_on_camera_height_changed)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_defending()


func _circle(diameter: float, color: Color) -> Panel:
	var panel := Panel.new()
	panel.size = Vector2(diameter, diameter)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(diameter * 0.5))
	style.set_border_width_all(3)
	style.border_color = Color(0.72, 0.78, 0.92, 0.85)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	return panel


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var scale_factor := clampf(minf(s.x / 1280.0, s.y / 720.0), 0.55, 1.0) if adaptive_layout else 1.0
	_base.scale = Vector2.ONE * scale_factor
	_knob.scale = Vector2.ONE * scale_factor
	for key in _buttons:
		_buttons[key].scale = Vector2.ONE * scale_factor
	_camera_toggle.scale = Vector2.ONE * scale_factor
	_camera_panel.scale = Vector2.ONE * scale_factor
	_base.position = Vector2(s.x * 0.055, s.y * 0.56)
	_stick_origin = _base.position + _base.size * 0.5
	var centres := {
		"SHOOT": Vector2(s.x * 0.91, s.y * 0.72), "PASS": Vector2(s.x * 0.77, s.y * 0.86),
		"SWITCH": Vector2(s.x * 0.91, s.y * 0.43), "PRESS": Vector2(s.x * 0.77, s.y * 0.57),
		"SPRINT": Vector2(s.x * 0.61, s.y * 0.86), "TACKLE": Vector2(s.x * 0.61, s.y * 0.57), "RESET": Vector2(s.x - 70, 70), "PAUSE": Vector2(s.x - 330, 70),
		"THROUGH": Vector2(s.x * 0.77, s.y * 0.57), "LOB": Vector2(s.x * 0.61, s.y * 0.57), "LOB THRU": Vector2(s.x * 0.69, s.y * 0.32)}
	for key in centres:
		_buttons[key].position = centres[key] - _buttons[key].size * 0.5
	_camera_toggle.position = Vector2(s.x - 250.0, 22.0)
	_camera_panel.position = Vector2(s.x - 465.0, 92.0)
	_move_knob()


func set_defending_state(defending: bool) -> void:
	if _defending != defending:
		_defending = defending
		_show_defending()


func _show_defending() -> void:
	_buttons["PRESS"].visible = _defending
	_buttons["TACKLE"].visible = _defending
	for key in ["THROUGH", "LOB", "LOB THRU"]:
		_buttons[key].visible = not _defending
	if not _defending:
		press_changed.emit(false)


func _input(event: InputEvent) -> void:
	# Ignore the fake mouse events Android sends for the first finger.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag and event.index == _stick_finger:
		_set_stick(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(99, event.position, event.pressed)
	elif event is InputEventMouseMotion and _stick_finger == 99:
		_set_stick(event.position)


func _touch(finger: int, at: Vector2, down: bool) -> void:
	if not down:
		if finger == _stick_finger:
			_stick_finger = -1
			_set_stick(_stick_origin)
		if _held.has(finger):
			var released: Panel = _held[finger]
			released.modulate = Color.WHITE
			if released.name == "PRESS":
				press_changed.emit(false)
			elif released.name == "SPRINT":
				sprint_changed.emit(false)
			elif released.name == "PASS":
				pass_released.emit()
			elif released.name == "SHOOT":
				shoot_released.emit()
			if released.name in ["THROUGH", "LOB", "LOB THRU"]:
				kick_released.emit(String(released.name))
			_held.erase(finger)
		return
	for key in _buttons:
		var button: Panel = _buttons[key]
		if button.visible and at.distance_to(button.position + button.size * 0.5) <= button.size.x * 0.55:
			_held[finger] = button
			button.modulate = Color(1.6, 1.6, 2.0)
			if key in ["THROUGH", "LOB", "LOB THRU"]:
				kick_pressed.emit(key)
			match key:
				"PASS": pass_pressed.emit()
				"SHOOT": shoot_pressed.emit()
				"SWITCH": switch_pressed.emit()
				"PRESS": press_changed.emit(true)
				"TACKLE": tackle_pressed.emit()
				"SPRINT": sprint_changed.emit(true)
				"RESET": reset_pressed.emit()
				"PAUSE": pause_pressed.emit()
			return
	var s := get_viewport().get_visible_rect().size
	if _stick_finger == -1 and at.x < s.x * 0.45 and at.y > s.y * 0.35:
		_stick_finger = finger
		_set_stick(at)


func _set_stick(at: Vector2) -> void:
	_stick_value = (at - _stick_origin).limit_length(STICK_RADIUS) / STICK_RADIUS
	joystick_changed.emit(_stick_value)
	_move_knob()


func _move_knob() -> void:
	_knob.position = _stick_origin + _stick_value * STICK_RADIUS - _knob.size * 0.5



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
