extends CanvasLayer
## Kick-off screen: pick a difficulty to start the match.
signal started(level: int)


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.07, 0.10, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	centre.add_child(column)
	var title := Label.new()
	title.text = "FLOODLIGHT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	column.add_child(title)
	for level in 3:
		var button := Button.new()
		button.text = ["EASY", "NORMAL", "HARD"][level]
		button.custom_minimum_size = Vector2(420, 100)
		button.add_theme_font_size_override("font_size", 36)
		button.pressed.connect(start.bind(level))
		column.add_child(button)


func start(level: int) -> void:
	visible = false
	started.emit(level)
