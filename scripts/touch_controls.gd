extends CanvasLayer
## Multi-touch landscape controls: the stick and buttons work at the same time.
signal joystick_changed(direction: Vector2)
signal pass_pressed
signal shoot_pressed
signal pass_released
signal shoot_released
signal switch_pressed
signal press_changed(held: bool)
signal tackle_pressed
signal reset_pressed
signal sprint_changed(held: bool)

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


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_base = _circle(230.0, Color(0.12, 0.15, 0.18, 0.55))
	_knob = _circle(100.0, Color(0.82, 0.86, 0.9, 0.88))
	for entry in [["PASS", 170.0], ["SHOOT", 185.0], ["SWITCH", 125.0], ["PRESS", 140.0], ["TACKLE", 150.0], ["SPRINT", 150.0], ["RESET", 90.0]]:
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
	_base.position = Vector2(60, s.y - 280)
	_stick_origin = _base.position + _base.size * 0.5
	var centres := {
		"SHOOT": Vector2(s.x - 130, s.y - 200), "PASS": Vector2(s.x - 325, s.y - 115),
		"SWITCH": Vector2(s.x - 150, s.y - 400), "PRESS": Vector2(s.x - 325, s.y - 305),
		"SPRINT": Vector2(s.x - 505, s.y - 110), "TACKLE": Vector2(s.x - 510, s.y - 305), "RESET": Vector2(s.x - 70, 70)}
	for key in centres:
		_buttons[key].position = centres[key] - _buttons[key].size * 0.5
	_move_knob()


func set_defending_state(defending: bool) -> void:
	if _defending != defending:
		_defending = defending
		_show_defending()


func _show_defending() -> void:
	_buttons["PRESS"].visible = _defending
	_buttons["TACKLE"].visible = _defending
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
			_held.erase(finger)
		return
	for key in _buttons:
		var button: Panel = _buttons[key]
		if button.visible and at.distance_to(button.position + button.size * 0.5) <= button.size.x * 0.55:
			_held[finger] = button
			button.modulate = Color(1.6, 1.6, 2.0)
			match key:
				"PASS": pass_pressed.emit()
				"SHOOT": shoot_pressed.emit()
				"SWITCH": switch_pressed.emit()
				"PRESS": press_changed.emit(true)
				"TACKLE": tackle_pressed.emit()
				"SPRINT": sprint_changed.emit(true)
				"RESET": reset_pressed.emit()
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
