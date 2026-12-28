extends SceneTree
## Builds a reusable X Bot scene with the Mixamo clips retargeted to its own skeleton.
## Run after Godot's editor import pass:
## godot --headless --path . --script res://tests/build_fbx_animation_library.gd

const ASSET_DIR := "res://assets/_fbx_probe"
const OUTPUT_DIR := "res://build/floodlight_xbot"
const LIBRARY_NAME := "floodlight"

func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var files := DirAccess.get_files_at(ASSET_DIR)
	files.sort()
	var xbot_path := ""
	var animation_paths: Array[String] = []
	for file_name in files:
		if not file_name.to_lower().ends_with(".fbx"):
			continue
		if file_name == "X Bot.fbx":
			xbot_path = ASSET_DIR.path_join(file_name)
		else:
			animation_paths.append(ASSET_DIR.path_join(file_name))

	if xbot_path.is_empty() or animation_paths.size() != 54:
		_fail("Expected X Bot.fbx and 54 animation FBXs; found %d clips." % animation_paths.size())
		return

	var model_pack := ResourceLoader.load(xbot_path) as PackedScene
	if model_pack == null:
		_fail("Could not load imported X Bot scene.")
		return
	var model := model_pack.instantiate()
	var target_skeleton := _find_skeleton(model)
	if target_skeleton == null or target_skeleton.get_bone_count() < 60:
		_fail("X Bot skeleton is missing or incomplete.")
		return

	# Use a dedicated player at the scene root. This keeps the exported scene's
	# animation paths stable and independent of the FBX importer's node layout.
	var target_player := AnimationPlayer.new()
	target_player.name = "FloodlightAnimationPlayer"
	model.add_child(target_player)
	target_player.root_node = NodePath("..")
	var target_root := model
	var target_skeleton_path: NodePath = target_root.get_path_to(target_skeleton)
	var library := AnimationLibrary.new()
	var imported_clips := 0
	var retargeted_tracks := 0
	var unmatched_tracks := 0
	var used_names: Dictionary = {}

	for animation_path in animation_paths:
		var source_pack := ResourceLoader.load(animation_path) as PackedScene
		if source_pack == null:
			_fail("Could not load animation scene: " + animation_path)
			return
		var source_scene := source_pack.instantiate()
		var source_skeleton := _find_skeleton(source_scene)
		var source_player := _find_animation_player(source_scene)
		if source_skeleton == null or source_player == null:
			_fail("Animation scene is missing its skeleton or AnimationPlayer: " + animation_path)
			return
		if not _same_bones(target_skeleton, source_skeleton):
			_fail("Bone names differ between X Bot and " + animation_path.get_file())
			return
		var source_root := source_player.get_node_or_null(source_player.root_node)
		if source_root == null:
			source_root = source_scene
		var source_skeleton_path: NodePath = source_root.get_path_to(source_skeleton)

		var source_names := _path_names(source_skeleton_path)
		var target_names := _path_names(target_skeleton_path)
		for animation_name in source_player.get_animation_list():
			var source_animation := source_player.get_animation(animation_name)
			if source_animation == null or source_animation.get_track_count() == 0:
				continue
			var clip := source_animation.duplicate(true) as Animation
			for track_index in clip.get_track_count():
				var old_path: NodePath = clip.track_get_path(track_index)
				var new_path := _retarget_path(old_path, source_names, target_names, source_skeleton.name)
				if new_path != old_path:
					clip.track_set_path(track_index, new_path)
					retargeted_tracks += 1
				elif _looks_like_bone_track(old_path) and not _path_matches_target_skeleton(old_path, target_names):
					unmatched_tracks += 1

			var base_name := animation_path.get_file().get_basename().to_snake_case()
			var source_clip_name := String(animation_name).to_snake_case()
			var clip_name := base_name if source_player.get_animation_list().size() == 1 else base_name + "_" + source_clip_name
			if used_names.has(clip_name):
				clip_name += "_" + str(imported_clips + 1)
			used_names[clip_name] = true
			var add_error := library.add_animation(clip_name, clip)
			if add_error != OK:
				_fail("Could not add clip '%s' to the shared library (error %d)." % [clip_name, add_error])
				return
			imported_clips += 1
		source_scene.free()

	if imported_clips < 54:
		_fail("Only %d non-empty clips were collected; expected at least 54." % imported_clips)
		return
	if unmatched_tracks > 0:
		_fail("%d apparent bone tracks could not be retargeted. Refusing to export a possibly broken library." % unmatched_tracks)
		return

	var library_error := target_player.add_animation_library(LIBRARY_NAME, library)
	if library_error != OK:
		_fail("Could not attach shared animation library (error %d)." % library_error)
		return

	# Export a self-contained GLB so the game does not depend on the temporary
	# FBX source files or editor-generated .godot/imported cache.
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var gltf_append_error := gltf_document.append_from_scene(model, gltf_state)
	if gltf_append_error != OK:
		_fail("Could not prepare X Bot GLB export (error %d)." % gltf_append_error)
		return
	var glb_path := OUTPUT_DIR.path_join("floodlight_xbot.glb")
	var gltf_write_error := gltf_document.write_to_filesystem(gltf_state, glb_path)
	if gltf_write_error != OK:
		_fail("Could not write self-contained X Bot GLB (error %d)." % gltf_write_error)
		return

	# Re-open the exported GLB before publishing it. This catches missing
	# skeleton data or animation clips that were silently dropped by export.
	var verify_document := GLTFDocument.new()
	var verify_state := GLTFState.new()
	var verify_import_error := verify_document.append_from_file(glb_path, verify_state)
	if verify_import_error != OK:
		_fail("Could not re-import generated X Bot GLB (error %d)." % verify_import_error)
		return
	var verified_scene := verify_document.generate_scene(verify_state)
	if verified_scene == null:
		_fail("Generated X Bot GLB did not produce a scene.")
		return
	var verified_skeleton := _find_skeleton(verified_scene)
	var verified_player := _find_animation_player(verified_scene)
	if verified_skeleton == null or verified_skeleton.get_bone_count() < 60:
		_fail("Generated GLB lost the X Bot skeleton.")
		return
	if verified_player == null:
		_fail("Generated GLB lost its AnimationPlayer.")
		return
	var verified_clips := 0
	for verified_name in verified_player.get_animation_list():
		var verified_animation := verified_player.get_animation(verified_name)
		if verified_animation != null and verified_animation.get_track_count() > 0:
			verified_clips += 1
	if verified_clips < 54:
		_fail("Generated GLB contains only %d animation clips; expected at least 54." % verified_clips)
		return
	verified_scene.free()

	var library_path := OUTPUT_DIR.path_join("floodlight_animations.tres")
	var scene_path := OUTPUT_DIR.path_join("floodlight_xbot.tscn")
	var save_library := ResourceSaver.save(library, library_path)
	if save_library != OK:
		_fail("Could not save animation library (error %d)." % save_library)
		return
	var packed_scene := PackedScene.new()
	var pack_error := packed_scene.pack(model)
	if pack_error != OK:
		_fail("Could not pack the X Bot scene (error %d)." % pack_error)
		return
	var save_scene := ResourceSaver.save(packed_scene, scene_path)
	if save_scene != OK:
		_fail("Could not save the reusable X Bot scene (error %d)." % save_scene)
		return

	print("PASS: Built self-contained X Bot GLB with %d clips, %d retargeted tracks, and %d unmatched bone tracks." % [imported_clips, retargeted_tracks, unmatched_tracks])
	print("Verified GLB clips: %d" % verified_clips)
	print("GLB: " + glb_path)
	print("Scene: " + scene_path)
	print("Animation library: " + library_path)
	model.free()
	quit(0)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var result := _find_skeleton(child)
		if result != null:
			return result
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var result := _find_animation_player(child)
		if result != null:
			return result
	return null


func _same_bones(a: Skeleton3D, b: Skeleton3D) -> bool:
	if a.get_bone_count() != b.get_bone_count():
		return false
	for index in a.get_bone_count():
		if b.find_bone(a.get_bone_name(index)) < 0:
			return false
	return true


func _path_names(path: NodePath) -> PackedStringArray:
	var result := PackedStringArray()
	for index in path.get_name_count():
		result.append(String(path.get_name(index)))
	return result


func _retarget_path(path: NodePath, source_names: PackedStringArray, target_names: PackedStringArray, skeleton_name: String) -> NodePath:
	var names := _path_names(path)
	var replace_at := -1
	var matched_source_length := 0
	# Prefer the complete source-skeleton path to avoid duplicating parent
	# nodes when an imported track already contains the full hierarchy.
	if source_names.size() > 0 and names.size() >= source_names.size():
		for start in range(names.size() - source_names.size() + 1):
			var matches := true
			for offset in source_names.size():
				if names[start + offset] != source_names[offset]:
					matches = false
					break
			if matches:
				replace_at = start
				matched_source_length = source_names.size()
				break
	# Some FBX importers shorten the path to just Skeleton3D.
	if replace_at < 0:
		for index in names.size():
			if names[index] == skeleton_name:
				replace_at = index
				matched_source_length = 1
				break
	if replace_at < 0:
		return path
	var rebuilt := PackedStringArray()
	for index in replace_at:
		rebuilt.append(names[index])
	for name in target_names:
		rebuilt.append(name)
	for index in range(replace_at + matched_source_length, names.size()):
		rebuilt.append(names[index])
	var result := "/".join(rebuilt)
	for index in path.get_subname_count():
		result += ":" + String(path.get_subname(index))
	return NodePath(result)


func _path_matches_target_skeleton(path: NodePath, target_names: PackedStringArray) -> bool:
	var names := _path_names(path)
	if names.size() < target_names.size():
		return false
	var start := names.size() - target_names.size()
	for index in target_names.size():
		if names[start + index] != target_names[index]:
			return false
	return true


func _looks_like_bone_track(path: NodePath) -> bool:
	return path.get_subname_count() > 0 and String(path).contains("Skeleton")


func _fail(message: String) -> void:
	push_error("X Bot animation build failed: " + message)
	quit(1)
