extends CanvasLayer
## Simple thumb controls. The same actions are also mapped to keyboard for desktop testing.
signal joystick_changed(direction: Vector2)
signal pass_pressed
signal shoot_pressed
signal switch_pressed

var _touch_index := -1
var _joystick_center := Vector2(132, 0)
var _joystick_radius := 76.0
var _joystick_origin := Vector2.ZERO
var _joystick_value := Vector2.ZERO
var _base: ColorRect
var _knob: ColorRect
var _root: Control


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_base = ColorRect.new()
	_base.color = Color(0.12, 0.15, 0.18, 0.62)
	_base.size = Vector2(152, 152)
	_base.position = Vector2(56, 0)
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_base)

	_knob = ColorRect.new()
	_knob.color = Color(0.82, 0.86, 0.9, 0.88)
	_knob.size = Vector2(64, 64)
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_knob)

	_add_button("PASS", Vector2(-250, -166), pass_pressed.emit)
	_add_button("SHOOT", Vector2(-142, -166), shoot_pressed.emit)
	_add_button("SWITCH", Vector2(-196, -76), switch_pressed.emit)
	_layout_controls()
	get_viewport().size_changed.connect(_layout_controls)
	_update_joystick_visual()


func _layout_controls() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var bottom := viewport_size.y - 190.0
	_base.position = Vector2(54, bottom - 76.0)
	_joystick_origin = _base.position + _base.size * 0.5
	var pass_button := _root.get_node_or_null("PASS")
	var shoot_button := _root.get_node_or_null("SHOOT")
	var switch_button := _root.get_node_or_null("SWITCH")
	if pass_button:
		pass_button.position = Vector2(viewport_size.x - 250.0, viewport_size.y - 166.0)
	if shoot_button:
		shoot_button.position = Vector2(viewport_size.x - 142.0, viewport_size.y - 166.0)
	if switch_button:
		switch_button.position = Vector2(viewport_size.x - 196.0, viewport_size.y - 76.0)
	_update_joystick_visual()


func _add_button(button_name: String, offset: Vector2, callback: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = button_name
	button.size = Vector2(94, 72)
	button.position = offset
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.modulate = Color(0.92, 0.95, 1.0, 0.9)
	button.pressed.connect(callback)
	_root.add_child(button)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x < get_viewport().get_visible_rect().size.x * 0.48 and event.position.y > get_viewport().get_visible_rect().size.y * 0.48 and _touch_index == -1:
			_touch_index = event.index
			_set_joystick(event.position)
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			_set_joystick(_joystick_origin)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_set_joystick(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.position.x < get_viewport().get_visible_rect().size.x * 0.48 and event.position.y > get_viewport().get_visible_rect().size.y * 0.48:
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
	_joystick_value = Vector2(offset.x, offset.y) / _joystick_radius
	joystick_changed.emit(_joystick_value)
	_update_joystick_visual()


func _update_joystick_visual() -> void:
	if not is_instance_valid(_knob):
		return
	_knob.position = _joystick_origin + _joystick_value * _joystick_radius - _knob.size * 0.5
