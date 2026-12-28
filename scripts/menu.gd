extends CanvasLayer
## Main menu, kickoff overlay, pause menu and device graphics options.
signal started(level: int, half_minutes: int)
signal kickoff_requested
signal second_half_requested
signal return_title_requested
signal resumed
signal settings_changed(graphics: String, stadium_enabled: bool, fps_optimization: bool, adaptive_controls: bool)
signal quit_to_title
signal match_details_requested
signal tactic_changed(tactic: String)
signal customize_requested
signal lite_changed(enabled: bool)
signal animation_gallery_requested
var lite_players := false

var _page := "title"
var _level := 1
var _half_minutes := 5
var _graphics := "LOW"
var _stadium_enabled := true
var _fps_optimization := true
var _adaptive_controls := true
var _tactic := "BALANCED"
var _column: VBoxContainer
var _title: Label
var _hint: Label
var _anton: FontFile


func _ready() -> void:
	layer = 10
	_anton = load("res://assets/fonts/Anton-Regular.ttf") as FontFile
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.045, 0.065, 0.90)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var accent := ColorRect.new()
	accent.color = Color(0.46, 0.32, 0.92, 0.22)
	accent.anchor_left = 0.0
	accent.anchor_right = 1.0
	accent.anchor_top = 0.0
	accent.anchor_bottom = 0.0
	accent.offset_bottom = 5.0
	add_child(accent)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.035, 0.045, 0.075, 0.96)
	card_style.set_corner_radius_all(22)
	card_style.set_border_width_all(2)
	card_style.border_color = Color(0.48, 0.39, 0.92, 0.72)
	card_style.content_margin_left = 26
	card_style.content_margin_right = 26
	card_style.content_margin_top = 26
	card_style.content_margin_bottom = 26
	card.add_theme_stylebox_override("panel", card_style)
	centre.add_child(card)
	_column = VBoxContainer.new()
	_column.custom_minimum_size = Vector2(540, 0)
	_column.add_theme_constant_override("separation", 14)
	card.add_child(_column)
	_title = Label.new()
	_title.text = "FLOODLIGHT"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 66)
	if _anton != null:
		_title.add_theme_font_override("font", _anton)
	_title.add_theme_color_override("font_color", Color(0.95, 0.93, 1.0))
	_column.add_child(_title)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(_hint)
	_show_title()


func _clear_page() -> void:
	for child in _column.get_children():
		if child != _title and child != _hint:
			child.queue_free()


func _button(caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(520, 58)
	button.add_theme_font_size_override("font_size", 20)
	if _anton != null:
		button.add_theme_font_override("font", _anton)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.13, 0.20, 1.0)
	normal.set_corner_radius_all(12)
	normal.set_border_width_all(1)
	normal.border_color = Color(0.42, 0.38, 0.62, 0.8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.25, 0.20, 0.40, 1.0)
	hover.border_color = Color(0.72, 0.62, 1.0, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.32, 0.24, 0.52, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	button.pressed.connect(callback)
	_column.add_child(button)


func _toggle_lite() -> void:
	lite_players = not lite_players
	lite_changed.emit(lite_players)
	_show_options()


func configure_settings(graphics: String, stadium: bool, fps: bool, adaptive: bool) -> void:
	_graphics = graphics
	_stadium_enabled = stadium
	_fps_optimization = fps
	_adaptive_controls = adaptive


func show_title() -> void:
	_show_title()


func get_page() -> String:
	return _page


func start(level: int) -> void:
	_choose_level(level)


func _show_title() -> void:
	_page = "title"
	visible = true
	_clear_page()
	_title.text = "FLOODLIGHT"
	_hint.text = "MATCHDAY  /  FLOODLIGHT STADIUM\nCHOOSE YOUR MATCH AND SET THE LENGTH OF EACH HALF"
	_button("KICK OFF  •  NORMAL", _choose_level.bind(1))
	_button("EASY MATCH", _choose_level.bind(0))
	_button("HARD MATCH", _choose_level.bind(2))
	var duration_label := Label.new()
	duration_label.text = "MINUTES PER HALF:  %d" % _half_minutes
	duration_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	duration_label.add_theme_color_override("font_color", Color(0.35, 0.95, 0.70))
	_column.add_child(duration_label)
	var duration_buttons := GridContainer.new()
	duration_buttons.columns = 5
	duration_buttons.add_theme_constant_override("h_separation", 8)
	duration_buttons.add_theme_constant_override("v_separation", 6)
	_column.add_child(duration_buttons)
	for minutes in range(1, 11):
		var duration_button := Button.new()
		duration_button.text = str(minutes)
		duration_button.custom_minimum_size = Vector2(92, 38)
		duration_button.toggle_mode = true
		duration_button.button_pressed = minutes == _half_minutes
		duration_button.pressed.connect(_set_half_minutes.bind(minutes))
		duration_buttons.add_child(duration_button)
	_button("OPTIONS", _show_options)
	_button("ANIMATION GALLERY", animation_gallery_requested.emit)


func _set_half_minutes(minutes: int) -> void:
	_half_minutes = clampi(minutes, 1, 10)
	_show_title()


func _choose_level(level: int) -> void:
	_level = level
	visible = false
	started.emit(level, _half_minutes)


func show_kickoff() -> void:
	_page = "kickoff"
	visible = true
	_clear_page()
	_title.text = "MATCHDAY"
	_hint.text = "RED UNITED                 BLUE CITY\n\n11 vs 11   •   FLOODLIGHT STADIUM\nPlayers are ready. The referee is waiting."
	_button("KICK OFF", _kickoff)


func _kickoff() -> void:
	visible = false
	kickoff_requested.emit()


func show_half_time() -> void:
	_page = "halftime"
	visible = true
	_clear_page()
	_title.text = "HALF-TIME"
	_hint.text = "THE FIRST HALF IS OVER\nTHE SECOND HALF IS READY."
	_button("START SECOND HALF", second_half_requested.emit)
	_button("QUIT TO TITLE", _quit)


func show_full_time(home_score: int, away_score: int) -> void:
	_page = "fulltime"
	visible = true
	_clear_page()
	_title.text = "FULL-TIME"
	_hint.text = "RED UNITED     %d  -  %d     BLUE CITY\nTHANK YOU FOR PLAYING FLOODLIGHT." % [home_score, away_score]
	_button("BACK TO TITLE", return_title_requested.emit)


func show_pause() -> void:
	_page = "pause"
	visible = true
	_clear_page()
	_title.text = "MATCH PAUSED"
	_hint.text = "Take a breather. The match is frozen."
	_button("RESUME MATCH", _resume)
	_button("MATCH DETAILS", match_details_requested.emit)
	_button("ANIMATION GALLERY", animation_gallery_requested.emit)
	_button("TEAM TACTIC: " + _tactic, _cycle_tactic)
	_button("OPTIONS", _show_options)
	_button("QUIT TO TITLE", _quit)


func _cycle_tactic() -> void:
	var tactics := ["BALANCED", "ATTACKING", "DEFENSIVE"]
	_tactic = tactics[(tactics.find(_tactic) + 1) % tactics.size()]
	tactic_changed.emit(_tactic)
	show_pause()


func show_match_details(stats: Dictionary) -> void:
	_page = "details"
	visible = true
	_clear_page()
	_title.text = "MATCH DETAILS"
	var elapsed := int(stats.get("elapsed", 0))
	var minutes := int(elapsed / 60)
	var seconds := elapsed % 60
	var home_passes := int(stats.get("home_passes", 0))
	var away_passes := int(stats.get("away_passes", 0))
	var home_completed := int(stats.get("home_passes_completed", 0))
	var away_completed := int(stats.get("away_passes_completed", 0))
	var home_accuracy := int(round(float(home_completed) / float(home_passes) * 100.0)) if home_passes > 0 else 0
	var away_accuracy := int(round(float(away_completed) / float(away_passes) * 100.0)) if away_passes > 0 else 0
	_hint.text = "RED  %d  -  %d  BLUE     %02d:%02d\n\nPOSSESSION       %d%%  -  %d%%\nSHOTS                 %d  -  %d\nPASSES               %d  -  %d\nPASS ACCURACY   %d%%  -  %d%%\nTACKLES              %d  -  %d\nGOALKEEPER SAVES  %d  -  %d" % [
		int(stats.get("home_score", 0)), int(stats.get("away_score", 0)), minutes, seconds,
		int(stats.get("home_possession", 50)), int(stats.get("away_possession", 50)),
		int(stats.get("home_shots", 0)), int(stats.get("away_shots", 0)),
		home_passes, away_passes, home_accuracy, away_accuracy,
		int(stats.get("home_tackles", 0)), int(stats.get("away_tackles", 0)),
		int(stats.get("home_saves", 0)), int(stats.get("away_saves", 0))]
	_button("BACK TO PAUSE", show_pause)


func _resume() -> void:
	visible = false
	resumed.emit()


func _quit() -> void:
	visible = false
	quit_to_title.emit()


func _show_options() -> void:
	var return_page := _page
	_page = "options"
	_clear_page()
	_title.text = "GAME OPTIONS"
	_hint.text = "Changes apply immediately and are saved on this device."
	_button("GRAPHICS: " + _graphics, _cycle_graphics)
	_button("STADIUM: " + ("ON" if _stadium_enabled else "OFF"), _toggle_stadium)
	_button("SMOOTH MODE (30 FPS): " + ("ON" if _fps_optimization else "OFF"), _toggle_fps)
	_button("ADAPTIVE BUTTON LAYOUT: " + ("ON" if _adaptive_controls else "OFF"), _toggle_adaptive)
	_button("PLAYER MODELS: " + ("LITE" if lite_players else "FULL"), _toggle_lite)
	_button("CUSTOMIZE CONTROLS", customize_requested.emit)
	_button("BACK", _back_options.bind(return_page))


func _cycle_graphics() -> void:
	_graphics = "MEDIUM" if _graphics == "LOW" else ("HIGH" if _graphics == "MEDIUM" else "LOW")
	_emit_settings()
	_show_options()


func _toggle_stadium() -> void:
	_stadium_enabled = not _stadium_enabled
	_emit_settings()
	_show_options()


func _toggle_fps() -> void:
	_fps_optimization = not _fps_optimization
	_emit_settings()
	_show_options()


func _toggle_adaptive() -> void:
	_adaptive_controls = not _adaptive_controls
	_emit_settings()
	_show_options()


func _emit_settings() -> void:
	settings_changed.emit(_graphics, _stadium_enabled, _fps_optimization, _adaptive_controls)


func _back_options(return_page: String) -> void:
	if return_page == "pause":
		show_pause()
	else:
		_show_title()
