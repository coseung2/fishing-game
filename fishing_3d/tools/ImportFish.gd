@tool
extends EditorScenePostImport

# Mark source cycles once, in the importer. Instances can share these read-only
# resources without setting Animation.loop_mode on another fish at runtime.
func _post_import(scene: Node) -> Object:
	for player: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for clip in [&"Swim", &"Hover"]:
			if player.has_animation(clip):
				player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return scene
