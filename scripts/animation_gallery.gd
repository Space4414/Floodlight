extends CanvasLayer
## Full-rig animation viewer and gameplay action mapping audit.
signal closed

const XBOT_PATH := "res://assets/players/floodlight_xbot.glb"

const GAMEPLAY_USAGE := {
	"offensive_idle": "Outfield idle",
	"goalkeeper_idle": "Goalkeeper idle",
	"goalkeeper_sidestep": "Goalkeeper lateral movement",
	"jog_forward": "Forward movement",
	"jog_backward": "Backward movement",
	"jog_strafe_left": "Left strafe",
	"jog_strafe_right": "Right strafe",
	"jog_forward_diagonal": "Diagonal movement",
	"kick_soccerball": "Pass and through pass",
	"soccer_penalty_kick": "Shot and goalkeeper punt",
	"kick_up_soccerball": "Lob pass and lob through",
	"header_soccerball": "Volley",
	"receive_soccerball": "Trap, first touch and receive",
	"soccer_tackle": "Tackle and slide",
	"soccer_trip": "Knockdown / fall transition",
	"goalkeeper_diving_save": "Goalkeeper dive (left side)",
	"goalkeeper_diving_save_(2)": "Goalkeeper dive (right side)",
	"stall_soccerball": "Shield / protect the ball",
	"fallen_idle": "Downed idle pose",
	"standing_up": "Get up after a fall"
}

const ACTION_AUDIT := [
	{"action": "Outfield idle", "clip": "offensive_idle", "note": "Default standing pose for outfield players."},
	{"action": "Goalkeeper idle", "clip": "goalkeeper_idle", "note": "Default goalkeeper stance."},
	{"action": "Forward run", "clip": "jog_forward", "note": "Selected from player movement direction and speed."},
	{"action": "Backward run", "clip": "jog_backward", "note": "Selected when movement is backward relative to facing."},
	{"action": "Strafe left", "clip": "jog_strafe_left", "note": "Selected when lateral movement dominates."},
	{"action": "Strafe right", "clip": "jog_strafe_right", "note": "Selected when lateral movement dominates."},
	{"action": "Diagonal run", "clip": "jog_forward_diagonal", "note": "Selected for forward movement with a strong lateral component."},
	{"action": "Goalkeeper sidestep", "clip": "goalkeeper_sidestep", "note": "Keeper lateral movement."},
	{"action": "Pass", "clip": "kick_soccerball", "note": "Triggered by the pass action."},
	{"action": "Through pass", "clip": "kick_soccerball", "note": "Uses the same kick clip as a normal pass."},
	{"action": "Shot", "clip": "soccer_penalty_kick", "note": "Used for shots and goalkeeper punts."},
	{"action": "Lob pass", "clip": "kick_up_soccerball", "note": "Triggered by a lofted pass."},
	{"action": "Lob through", "clip": "kick_up_soccerball", "note": "Uses the lofted kick clip."},
	{"action": "Volley", "clip": "header_soccerball", "note": "Current volley action mapping."},
	{"action": "Trap / first touch", "clip": "receive_soccerball", "note": "Used when receiving or controlling a pass."},
	{"action": "Tackle", "clip": "soccer_tackle", "note": "Ground tackle action."},
	{"action": "Slide tackle", "clip": "soccer_tackle", "note": "Currently shares the tackle clip."},
	{"action": "Goalkeeper dive left", "clip": "goalkeeper_diving_save", "note": "Selected according to the dive direction."},
	{"action": "Goalkeeper dive right", "clip": "goalkeeper_diving_save_(2)", "note": "Selected according to the dive direction."},
	{"action": "Shield the ball", "clip": "stall_soccerball", "note": "Ball-protection stance."},
	{"action": "Knockdown", "clip": "soccer_trip", "note": "Played when a player is knocked down."},
	{"action": "Downed idle", "clip": "fallen_idle", "note": "Held while the player is on the ground."},
	{"action": "Stand up", "clip": "standing_up", "note": "Recovery after a knockdown."},
	{"action": "Celebrate", "clip": "", "note": "Procedural upper-body pose overlay, not a separate imported clip."},
	{"action": "Frustration", "clip": "", "note": "Procedural upper-body pose overlay, not a separate imported clip."},
	{"action": "Appeal", "clip": "", "note": "Procedural upper-body pose overlay, not a separate imported clip."},
	{"action": "Relief", "clip": "", "note": "Procedural upper-body pose overlay, not a separate imported clip."}
]

var _player: AnimationPlayer
var _preview_viewport: SubViewport
var _animation_names: Array[String] = []
var _visible_clip_names: Array[String] = []
var _visible_actions: Array[Dictionary] = []
var _original_loop_modes: Dictionary = {}
var _selected_name := ""
var _selected_action: Dictionary = {}
var _view_mode := "clips"
var _category_filter := "ALL"
var _is_ready := false

var _list: ItemList
var _search: LineEdit
var _category: OptionButton
var _clip_tab: Button
var _audit_tab: Button
var _clip_title: Label
var _usage_label: Label
var _detail_label: Label
var _time_label: Label
var _play_button: Button
var _loop_check: CheckBox
var _speed_slider: HSlider
var _count_label: Label
var _mark_export_button: Button
var _export_button: Button
var _export_dialog: FileDialog
var _export_selection: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build_interface()
	_build_preview()
	_load_animation_catalog()
	_is_ready = true
	_switch_view("clips")
	var preferred := _find_clip("offensive_idle")
	if preferred.is_empty() and not _animation_names.is_empty():
		preferred = _animation_names[0]
	if not preferred.is_empty():
		_select_clip(preferred, true)


func _build_interface() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var background := ColorRect.new()
	background.color = Color(0.025, 0.035, 0.055, 0.98)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	root.add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	margin.add_child(columns)

	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(330, 0)
	columns.add_child(left_panel)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left_panel.add_child(left)

	var heading := Label.new()
	heading.text = "ANIMATION LAB"
	heading.add_theme_font_size_override("font_size", 25)
	left.add_child(heading)

	var intro := Label.new()
	intro.text = "Preview all 54 moves on the full rig. Match LITE mode currently bakes the 20 clips used by gameplay."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 14)
	left.add_child(intro)

	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	_clip_tab = Button.new()
	_clip_tab.text = "CLIP LIBRARY"
	_clip_tab.toggle_mode = true
	_clip_tab.button_pressed = true
	_clip_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clip_tab.pressed.connect(_switch_view.bind("clips"))
	tabs.add_child(_clip_tab)
	_audit_tab = Button.new()
	_audit_tab.text = "GAMEPLAY AUDIT"
	_audit_tab.toggle_mode = true
	_audit_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audit_tab.pressed.connect(_switch_view.bind("audit"))
	tabs.add_child(_audit_tab)

	_search = LineEdit.new()
	_search.placeholder_text = "Search animations or actions..."
	_search.text_changed.connect(_on_search_changed)
	left.add_child(_search)

	_category = OptionButton.new()
	for category in ["ALL", "LOCOMOTION", "BALL", "DEFENDING", "RECOVERY", "OTHER"]:
		_category.add_item(category)
	_category.item_selected.connect(_on_category_changed)
	left.add_child(_category)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.allow_reselect = true
	_list.select_mode = ItemList.SELECT_MULTI
	_list.item_selected.connect(_on_item_selected)
	left.add_child(_list)

	_count_label = Label.new()
	_count_label.text = "Loading animation clips..."
	left.add_child(_count_label)

	var export_row := HBoxContainer.new()
	left.add_child(export_row)
	_mark_export_button = Button.new()
	_mark_export_button.text = "MARK SELECTED"
	_mark_export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mark_export_button.pressed.connect(_toggle_export_mark)
	export_row.add_child(_mark_export_button)
	_export_button = Button.new()
	_export_button.text = "EXPORT ZIP (0)"
	_export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_button.pressed.connect(_open_export_dialog)
	export_row.add_child(_export_button)

	_export_dialog = FileDialog.new()
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.filters = PackedStringArray(["*.zip ; ZIP archive"])
	_export_dialog.current_file = "floodlight_animations.zip"
	_export_dialog.file_selected.connect(_export_selected_zip)
	add_child(_export_dialog)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 9)
	columns.add_child(right)

	var top := HBoxContainer.new()
	right.add_child(top)
	var top_title := Label.new()
	top_title.text = "PLAYER PREVIEW"
	top_title.add_theme_font_size_override("font_size", 22)
	top_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_title)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(110, 42)
	close.pressed.connect(_request_close)
	top.add_child(close)

	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(preview_panel)

	var preview := SubViewportContainer.new()
	preview.stretch = true
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0, 340)
	preview_panel.add_child(preview)

	var viewport := SubViewport.new()
	viewport.name = "AnimationPreviewViewport"
	viewport.size = Vector2i(900, 520)
	viewport.own_world_3d = true
	viewport.world_3d = World3D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	preview.add_child(viewport)
	_preview_viewport = viewport

	var info_panel := PanelContainer.new()
	info_panel.custom_minimum_size = Vector2(0, 112)
	right.add_child(info_panel)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info_panel.add_child(info)

	_clip_title = Label.new()
	_clip_title.text = "Choose an animation"
	_clip_title.add_theme_font_size_override("font_size", 21)
	info.add_child(_clip_title)
	_usage_label = Label.new()
	_usage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_usage_label)
	_detail_label = Label.new()
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_label.add_theme_font_size_override("font_size", 13)
	info.add_child(_detail_label)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 7)
	right.add_child(controls)
	var previous := Button.new()
	previous.text = "PREV"
	previous.pressed.connect(_play_previous)
	controls.add_child(previous)
	_play_button = Button.new()
	_play_button.text = "PAUSE"
	_play_button.pressed.connect(_toggle_play)
	controls.add_child(_play_button)
	var restart := Button.new()
	restart.text = "RESTART"
	restart.pressed.connect(_restart_clip)
	controls.add_child(restart)
	var next := Button.new()
	next.text = "NEXT"
	next.pressed.connect(_play_next)
	controls.add_child(next)
	_loop_check = CheckBox.new()
	_loop_check.text = "Loop"
	_loop_check.button_pressed = true
	_loop_check.toggled.connect(_on_loop_toggled)
	controls.add_child(_loop_check)
	_speed_slider = HSlider.new()
	_speed_slider.min_value = 0.5
	_speed_slider.max_value = 1.5
	_speed_slider.step = 0.1
	_speed_slider.value = 1.0
	_speed_slider.custom_minimum_size = Vector2(110, 0)
	_speed_slider.value_changed.connect(_on_speed_changed)
	controls.add_child(_speed_slider)
	_time_label = Label.new()
	_time_label.text = "0.00 / 0.00 s"
	controls.add_child(_time_label)


func _build_preview() -> void:
	if _preview_viewport == null:
		return
	var world := Node3D.new()
	world.name = "PreviewWorld"
	_preview_viewport.add_child(world)

	var environment := WorldEnvironment.new()
	var world_environment := Environment.new()
	world_environment.background_mode = Environment.BG_COLOR
	world_environment.background_color = Color(0.035, 0.055, 0.075)
	world_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_environment.ambient_light_color = Color(0.75, 0.78, 0.86)
	world_environment.ambient_light_energy = 0.85
	environment.environment = world_environment
	world.add_child(environment)

	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(12, 12)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.10, 0.16, 0.13)
	floor_material.roughness = 0.95
	floor.material_override = floor_material
	world.add_child(floor)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -25, 0)
	light.light_energy = 1.35
	world.add_child(light)

	var fill := OmniLight3D.new()
	fill.position = Vector3(-2.2, 2.6, -1.5)
	fill.light_energy = 0.65
	fill.omni_range = 8.0
	world.add_child(fill)

	var camera := Camera3D.new()
	camera.position = Vector3(0.25, 1.55, -4.4)
	camera.look_at(Vector3(0, 1.0, 0), Vector3.UP)
	world.add_child(camera)

	var packed := load(XBOT_PATH) as PackedScene
	if packed == null:
		_clip_title.text = "Player model could not be loaded"
		_detail_label.text = XBOT_PATH
		return
	var instance := packed.instantiate()
	instance.name = "PreviewXBot"
	instance.rotation.y = PI
	instance.scale = Vector3.ONE * 1.15
	world.add_child(instance)
	_player = _find_animation_player(instance)
	if _player == null:
		_clip_title.text = "AnimationPlayer is missing"
		_detail_label.text = "The imported player model has no animation player."
		return
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_player.active = true
	_player.animation_finished.connect(_on_animation_finished)
	camera.make_current()
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _load_animation_catalog() -> void:
	if _player == null:
		_count_label.text = "Animation model unavailable"
		return
	for animation_name in _player.get_animation_list():
		var clip_name := String(animation_name)
		var animation := _player.get_animation(animation_name)
		if animation == null or animation.get_track_count() == 0 or clip_name.to_upper() == "RESET":
			continue
		_animation_names.append(clip_name)
		_original_loop_modes[clip_name] = animation.loop_mode
	_animation_names.sort()
	_count_label.text = "%d playable clips loaded" % _animation_names.size()


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _normalize_clip(clip_name: String) -> String:
	return clip_name.trim_prefix("floodlight/").trim_prefix("floodlight_")


func _find_clip(wanted: String) -> String:
	for clip_name in _animation_names:
		if _normalize_clip(clip_name) == wanted:
			return clip_name
	return ""


func get_clip_count() -> int:
	return _animation_names.size()


func get_clip_names() -> Array[String]:
	return _animation_names.duplicate()


func get_action_audit_count() -> int:
	return ACTION_AUDIT.size()


func get_gameplay_usage(clip_name: String) -> String:
	var normalized := _normalize_clip(clip_name)
	return String(GAMEPLAY_USAGE.get(normalized, "Gallery only: not currently mapped to a match action"))


func _switch_view(mode: String) -> void:
	_view_mode = mode
	_clip_tab.button_pressed = mode == "clips"
	_audit_tab.button_pressed = mode == "audit"
	_category.visible = mode == "clips"
	_search.placeholder_text = "Search animations..." if mode == "clips" else "Search gameplay actions..."
	_refresh_list()


func _on_search_changed(_value: String) -> void:
	_refresh_list()


func _on_category_changed(index: int) -> void:
	_category_filter = _category.get_item_text(index)
	_refresh_list()


func _category_for(clip_name: String) -> String:
	var name := _normalize_clip(clip_name).to_lower()
	if name.contains("jog") or name.contains("idle") or name.contains("sidestep") or name.contains("walk") or name.contains("run"):
		return "LOCOMOTION"
	if name.contains("kick") or name.contains("soccerball") or name.contains("header") or name.contains("receive") or name.contains("pass"):
		return "BALL"
	if name.contains("tackle") or name.contains("dive") or name.contains("save") or name.contains("trip") or name.contains("block"):
		return "DEFENDING"
	if name.contains("fallen") or name.contains("stand") or name.contains("recover") or name.contains("get_up"):
		return "RECOVERY"
	return "OTHER"


func _refresh_list() -> void:
	if not _is_ready or _list == null:
		return
	_list.clear()
	_visible_clip_names.clear()
	_visible_actions.clear()
	var query := _search.text.strip_edges().to_lower()
	if _view_mode == "clips":
		for clip_name in _animation_names:
			if _category_filter != "ALL" and _category_for(clip_name) != _category_filter:
				continue
			if not query.is_empty() and not clip_name.to_lower().contains(query) and not _normalize_clip(clip_name).to_lower().contains(query):
				continue
			_visible_clip_names.append(clip_name)
			var usage := get_gameplay_usage(clip_name)
			var marker := "[MATCH]" if not usage.begins_with("Gallery only") else "[LAB]"
			_list.add_item("%s  %s" % [marker, _normalize_clip(clip_name)])
		_count_label.text = "%d of %d clips shown" % [_visible_clip_names.size(), _animation_names.size()]
	else:
		for entry in ACTION_AUDIT:
			var action_name := String(entry.action)
			var clip_name := String(entry.clip)
			var haystack := (action_name + " " + clip_name + " " + String(entry.note)).to_lower()
			if not query.is_empty() and not haystack.contains(query):
				continue
			_visible_actions.append(entry)
			var marker := "[PROCEDURAL]" if clip_name.is_empty() else ("[MAPPED]" if not _find_clip(clip_name).is_empty() else "[MISSING]")
			_list.add_item("%s  %s" % [marker, action_name])
		_count_label.text = "%d gameplay actions listed" % _visible_actions.size()
	if _list.item_count > 0:
		_list.select(0)
		_on_item_selected(0)
	else:
		_selected_name = ""
		_selected_action.clear()
		_update_export_mark_button()
		_clip_title.text = "No matching entries"
		_usage_label.text = ""
		_detail_label.text = "Try a different search or category."


func _on_item_selected(index: int) -> void:
	if _view_mode == "clips":
		if index < 0 or index >= _visible_clip_names.size():
			return
		_select_clip(_visible_clip_names[index], true)
	else:
		if index < 0 or index >= _visible_actions.size():
			return
		_select_action(_visible_actions[index])


func _select_clip(clip_name: String, restart: bool) -> void:
	if _player == null or not _player.has_animation(clip_name):
		return
	_selected_name = clip_name
	if _view_mode == "clips":
		_selected_action.clear()
	var animation := _player.get_animation(clip_name)
	animation.loop_mode = Animation.LOOP_LINEAR if _loop_check.button_pressed else Animation.LOOP_NONE
	_player.speed_scale = _speed_slider.value
	_player.active = true
	_player.play(clip_name, 0.0)
	_player.advance(0.0)
	if restart:
		_player.seek(0.0, true)
		_player.advance(0.0)
	_play_button.text = "PAUSE"
	_clip_title.text = _normalize_clip(clip_name)
	_update_export_mark_button()
	_usage_label.text = "GAMEPLAY: " + get_gameplay_usage(clip_name)
	_detail_label.text = "Duration: %.2f seconds   |   %d tracks" % [animation.length, animation.get_track_count()]
	_update_time_label()


func _select_action(entry: Dictionary) -> void:
	_selected_action = entry
	var action_name := String(entry.action)
	var clip_name := String(entry.clip)
	_clip_title.text = action_name
	if clip_name.is_empty():
		_selected_name = ""
		if _player != null:
			_player.pause()
		_play_button.text = "PAUSE"
		_usage_label.text = "IMPLEMENTATION: Procedural reaction pose"
		_detail_label.text = String(entry.note)
		_time_label.text = "No imported clip"
		return
	var resolved := _find_clip(clip_name)
	if resolved.is_empty():
		_selected_name = ""
		_player.pause()
		_usage_label.text = "IMPLEMENTATION: Mapped clip is missing from the imported library"
		_detail_label.text = String(entry.note)
		_time_label.text = "Clip not found"
		return
	_select_clip(resolved, true)
	_clip_title.text = action_name + "  →  " + clip_name
	_usage_label.text = "IMPLEMENTATION: " + String(entry.note)
	_detail_label.text = "Mapped clip: %s" % resolved


func _play_previous() -> void:
	if _view_mode == "audit":
		_step_action(-1)
		return
	_step_clip(-1)


func _play_next() -> void:
	if _view_mode == "audit":
		_step_action(1)
		return
	_step_clip(1)


func _step_clip(direction: int) -> void:
	if _visible_clip_names.is_empty():
		return
	var index := _visible_clip_names.find(_selected_name)
	index = posmod(index + direction, _visible_clip_names.size())
	_list.select(index)
	_select_clip(_visible_clip_names[index], true)


func _step_action(direction: int) -> void:
	if _visible_actions.is_empty():
		return
	var index := _visible_actions.find(_selected_action)
	index = posmod(index + direction, _visible_actions.size())
	_list.select(index)
	_select_action(_visible_actions[index])


func _toggle_play() -> void:
	if _player == null or _selected_name.is_empty():
		return
	if _player.is_playing():
		_player.pause()
		_play_button.text = "PLAY"
	else:
		_player.active = true
		_player.play(_selected_name, 0.0)
		_player.advance(0.0)
		_play_button.text = "PAUSE"


func _restart_clip() -> void:
	if _player == null or _selected_name.is_empty():
		return
	_player.active = true
	_player.play(_selected_name, 0.0)
	_player.seek(0.0, true)
	_player.advance(0.0)
	_play_button.text = "PAUSE"


func _on_loop_toggled(enabled: bool) -> void:
	if _player == null or _selected_name.is_empty():
		return
	var animation := _player.get_animation(_selected_name)
	animation.loop_mode = Animation.LOOP_LINEAR if enabled else Animation.LOOP_NONE


func _on_speed_changed(value: float) -> void:
	if _player != null:
		_player.speed_scale = value


func _on_animation_finished(animation_name: StringName) -> void:
	if String(animation_name) == _selected_name:
		_play_button.text = "PLAY"


func _update_time_label() -> void:
	if _player == null or _selected_name.is_empty():
		return
	var length := _player.current_animation_length
	var position := _player.current_animation_position
	_time_label.text = "%.2f / %.2f s" % [position, length]


func _process(_delta: float) -> void:
	if _player != null and not _selected_name.is_empty():
		# Some imported clips report their end state without keeping the
		# AnimationPlayer in its playing state. Keep the preview looping when
		# the Loop control is enabled.
		if _loop_check.button_pressed and _player.current_animation == _selected_name and not _player.is_playing():
			_player.play(_selected_name, 0.0)
			_player.seek(0.0, true)
			_player.advance(0.0)
			_play_button.text = "PAUSE"
		_update_time_label()


func open_gallery() -> void:
	visible = true
	if _player != null and not _selected_name.is_empty():
		_player.active = true
		_player.play(_selected_name, 0.0)
		_player.advance(0.0)
		_play_button.text = "PAUSE"


func _toggle_export_mark() -> void:
	if _view_mode != "clips" or _selected_name.is_empty():
		return
	if _export_selection.has(_selected_name):
		_export_selection.erase(_selected_name)
	else:
		_export_selection.append(_selected_name)
	_export_selection.sort()
	_export_button.text = "EXPORT ZIP (%d)" % _export_selection.size()
	_update_export_mark_button()


func _update_export_mark_button() -> void:
	if _selected_name.is_empty():
		_mark_export_button.text = "MARK SELECTED"
	else:
		_mark_export_button.text = "UNMARK SELECTED" if _export_selection.has(_selected_name) else "MARK SELECTED"


func _open_export_dialog() -> void:
	if _export_selection.is_empty():
		if not _selected_name.is_empty() and _view_mode == "clips":
			_export_selection.append(_selected_name)
			_export_button.text = "EXPORT ZIP (1)"
		else:
			_count_label.text = "Mark one or more clips before exporting."
			return
	_export_dialog.popup_centered_ratio(0.82)


func _export_selected_zip(path: String) -> void:
	if _export_selection.is_empty():
		return
	var zip := ZIPPacker.new()
	var open_error := zip.open(path)
	if open_error != OK:
		_count_label.text = "Could not create ZIP (error %d)." % open_error
		return
	var export_error := OK
	var manifest := "Project Floodlight animation export\nSelected clips: %d\n\n" % _export_selection.size()
	for clip_name in _export_selection:
		var animation := _player.get_animation(clip_name)
		if animation == null:
			export_error = ERR_FILE_NOT_FOUND
			break
		var safe_name := clip_name.validate_filename()
		var temp_path := "user://animation_export_staging/%s.tres" % safe_name
		var dir_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://animation_export_staging"))
		if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
			export_error = dir_error
			break
		var save_error := ResourceSaver.save(animation, temp_path)
		if save_error != OK:
			export_error = save_error
			break
		var bytes := FileAccess.get_file_as_bytes(temp_path)
		zip.start_file("animations/%s.tres" % safe_name)
		zip.write_file(bytes)
		manifest += "%s\n" % clip_name
	if export_error == OK:
		zip.start_file("floodlight_xbot.glb")
		zip.write_file(FileAccess.get_file_as_bytes(XBOT_PATH))
		zip.start_file("README.txt")
		zip.write_file(("The selected Animation resources are exported as Godot .tres files.\nThe original Floodlight XBot GLB is included as the source rig and animation reference.\n\n" + manifest).to_utf8_buffer())
	zip.close()
	if export_error != OK:
		_count_label.text = "Export failed (error %d)." % export_error
	else:
		_count_label.text = "Exported %d animations: %s" % [_export_selection.size(), path.get_file()]


func _request_close() -> void:
	if _player != null:
		_player.pause()
	restore_animation_loop_modes()
	visible = false
	closed.emit()


func restore_animation_loop_modes() -> void:
	if _player == null:
		return
	for clip_name in _original_loop_modes:
		if _player.has_animation(clip_name):
			_player.get_animation(clip_name).loop_mode = int(_original_loop_modes[clip_name])
