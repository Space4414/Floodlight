extends CanvasLayer
## Main menu, kickoff overlay, pause menu and device graphics options.
signal started(level: int)
signal kickoff_requested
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
var _graphics := "LOW"
var _stadium_enabled := true
var _fps_optimization := true
var _adaptive_controls := true
var _tactic := "BALANCED"
var _column: VBoxContainer
var _title: Label
var _hint: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.045, 0.065, 0.90)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	_column = VBoxContainer.new()
	_column.custom_minimum_size = Vector2(440, 0)
	_column.add_theme_constant_override("separation", 14)
	centre.add_child(_column)
	_title = Label.new()
	_title.text = "FLOODLIGHT"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 54)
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
	button.custom_minimum_size = Vector2(420, 62)
	button.add_theme_font_size_override("font_size", 24)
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
	_hint.text = "Choose your match difficulty"
	for i in 3:
		_button(["EASY", "NORMAL", "HARD"][i], _choose_level.bind(i))
	_button("OPTIONS", _show_options)
	_button("ANIMATION GALLERY", animation_gallery_requested.emit)


func _choose_level(level: int) -> void:
	_level = level
	visible = false
	started.emit(level)


func show_kickoff() -> void:
	_page = "kickoff"
	visible = true
	_clear_page()
	_title.text = "READY FOR KICK-OFF?"
	_hint.text = "Players are in position. Start the match when you're ready."
	_button("KICK OFF", _kickoff)


func _kickoff() -> void:
	visible = false
	kickoff_requested.emit()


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
