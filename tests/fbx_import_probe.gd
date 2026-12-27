extends SceneTree

const ASSET_DIR := "res://assets/_fbx_probe"


func _initialize() -> void:
	call_deferred("_run_probe")


func _run_probe() -> void:
	var files := DirAccess.get_files_at(ASSET_DIR)
	var xbot_path := ""
	var animation_paths: Array[String] = []
	for file_name in files:
		if not file_name.to_lower().ends_with(".fbx"):
			continue
		var path := ASSET_DIR.path_join(file_name)
		if file_name == "X Bot.fbx":
			xbot_path = path
		else:
			animation_paths.append(path)

	if xbot_path.is_empty() or animation_paths.size() != 54:
		_fail("Expected X Bot.fbx and 54 animation FBX files; found %d animation files." % animation_paths.size())
		return

	var xbot_scene := ResourceLoader.load(xbot_path) as PackedScene
	if xbot_scene == null:
		_fail("Godot could not load X Bot.fbx as a PackedScene.")
		return
	var xbot_instance := xbot_scene.instantiate()
	var xbot_skeleton := _find_skeleton(xbot_instance)
	if xbot_skeleton == null:
		_fail("The imported X Bot scene contains no Skeleton3D.")
		return
	if xbot_skeleton.get_bone_count() < 60:
		_fail("X Bot imported with only %d bones; expected the full Mixamo humanoid rig." % xbot_skeleton.get_bone_count())
		return

	var reference_bones := _bone_names(xbot_skeleton)
	print("X Bot imported: %d bones." % reference_bones.size())
	xbot_instance.free()

	var imported := 0
	var total_clips := 0
	for path in animation_paths:
		var packed := ResourceLoader.load(path) as PackedScene
		if packed == null:
			_fail("Godot could not load animation scene: " + path)
			return
		var instance := packed.instantiate()
		var skeleton := _find_skeleton(instance)
		var player := _find_animation_player(instance)
		if skeleton == null:
			_fail("Animation scene has no Skeleton3D: " + path)
			return
		if player == null:
			_fail("Animation scene has no AnimationPlayer: " + path)
			return

		var imported_bones := _bone_names(skeleton)
		if imported_bones.size() != reference_bones.size():
			_fail("Bone count mismatch in %s: X Bot=%d, animation=%d." % [path.get_file(), reference_bones.size(), imported_bones.size()])
			return
		for bone_name in reference_bones:
			if not imported_bones.has(bone_name):
				_fail("Bone '%s' is missing from %s." % [bone_name, path.get_file()])
				return

		var valid_clips := 0
		for animation_name in player.get_animation_list():
			var animation := player.get_animation(animation_name)
			if animation != null and animation.get_track_count() > 0:
				valid_clips += 1
		if valid_clips == 0:
			_fail("No non-empty animation clip imported from " + path.get_file())
			return

		imported += 1
		total_clips += valid_clips
		print("OK: %s | %d bones | %d animation(s)" % [path.get_file(), imported_bones.size(), valid_clips])
		instance.free()

	print("PASS: X Bot plus %d/%d animation FBXs imported. Total animation clips: %d." % [imported, animation_paths.size(), total_clips])
	quit(0)


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _bone_names(skeleton: Skeleton3D) -> Dictionary:
	var result: Dictionary = {}
	for index in skeleton.get_bone_count():
		result[skeleton.get_bone_name(index)] = true
	return result


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
