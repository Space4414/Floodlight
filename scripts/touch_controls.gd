extends CanvasLayer
## Touch-first landscape controls with circular buttons and hold-to-press defending.
signal joystick_changed(direction: Vector2)
signal pass_pressed
signal shoot_pressed
signal switch_pressed
signal press_pressed
signal press_changed(held: bool)
signal tackle_pressed
signal reset_pressed

var _touch_index := -1
var _joystick_radius := 76.0
var _joystick_origin := Vector2.ZERO
var _joystick_value := Vector2.ZERO
var _base: ColorRect
var _knob: ColorRect
var _root: Control
var _defending := false
var _press_button: Button
var _tackle_button: Button

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_base = ColorRect.new()
	_base.color = Color(0.12, 0.15, 0.18, 0.62)
	_base.size = Vector2(152, 152)
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_base)
	_knob = ColorRect.new()
	_knob.color = Color(0.82, 0.86, 0.9, 0.88)
	_knob.size = Vector2(64, 64)
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_knob)
	_add_button("PASS", pass_pressed.emit)
	_add_button("SHOOT", shoot_pressed.emit)
	_add_button("SWITCH", switch_pressed.emit)
	_press_button = _add_button("PRESS", press_pressed.emit)
	_tackle_button = _add_button("TACKLE", tackle_pressed.emit)
	_add_button("RESET", reset_pressed.emit)
	_press_button.button_down.connect(func() -> void: press_changed.emit(true))
	_press_button.button_up.connect(func() -> void: press_changed.emit(false))
	_layout_controls()
	get_viewport().size_changed.connect(_layout_controls)
	_update_joystick_visual()
	_update_defending_buttons()

func set_defending_state(defending: bool) -> void:
	if _defending == defending:
		return
	_defending = defending
	_update_defending_buttons()

func _update_defending_buttons() -> void:
	if is_instance_valid(_press_button):
		_press_button.visible = _defending
	if is_instance_valid(_tackle_button):
		_tackle_button.visible = _defending
	if not _defending:
		press_changed.emit(false)

func _layout_controls() -> void:
	var size := get_viewport().get_visible_rect().size
	_base.position = Vector2(54, size.y - 206.0)
	_joystick_origin = _base.position + _base.size * 0.5
	_place_button("PASS", Vector2(size.x - 218.0, size.y - 178.0))
	_place_button("SHOOT", Vector2(size.x - 112.0, size.y - 178.0))
	_place_button("SWITCH", Vector2(size.x - 165.0, size.y - 78.0))
	_place_button("PRESS", Vector2(size.x - 324.0, size.y - 178.0))
	_place_button("TACKLE", Vector2(size.x - 324.0, size.y - 78.0))
	_place_button("RESET", Vector2(size.x - 112.0, 24.0))
	_update_joystick_visual()

func _place_button(button_name: String, button_position: Vector2) -> void:
	var button := _root.get_node_or_null(button_name) as Button
	if button:
		button.position = button_position

func _add_button(button_name: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = button_name
	button.size = Vector2(88, 88)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 13 if button_name.length() > 5 else 15)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.13, 0.19, 0.9)
	normal.corner_radius_top_left = 44
	normal.corner_radius_top_right = 44
	normal.corner_radius_bottom_left = 44
	normal.corner_radius_bottom_right = 44
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(0.72, 0.78, 0.92, 0.85)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.28, 0.35, 0.52, 0.98)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.pressed.connect(callback)
	_root.add_child(button)
	return button

func _input(event: InputEvent) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y * 0.48 and _touch_index == -1:
			_touch_index = event.index
			_set_joystick(event.position)
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			_set_joystick(_joystick_origin)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_set_joystick(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y * 0.48:
			_touch_index = -2
			_set_joystick(event.position)
		elif not event.pressed and _touch_index == -2:
			_touch_index = -1
			_set_joystick(_joystick_origin)
	elif event is InputEventMouseMotion and _touch_index == -2 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_set_joystick(event.position)

func _set_joystick(position: Vector2) -> void:
	var offset := position - _joystick_origin
	if offset.length() > _joystick_radius:
		offset = offset.normalized() * _joystick_radius
	_joystick_value = offset / _joystick_radius
	joystick_changed.emit(_joystick_value)
	_update_joystick_visual()

func _update_joystick_visual() -> void:
	if not is_instance_valid(_knob):
		return
	_knob.position = _joystick_origin + _joystick_value * _joystick_radius - _knob.size * 0.5
