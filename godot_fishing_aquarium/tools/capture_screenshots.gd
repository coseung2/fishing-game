extends SceneTree

# Godot screenshot capture tool
# Run: godot --headless --script tools/capture_screenshots.gd --project-path "C:\Users\심보승\Desktop\Projects\fishing game"

func _init():
    print("=== Screenshot Capture Tool Starting ===")
    
    # Get output directory
    var output_dir = "C:\\Users\\심보승\\Desktop\\Projects\\fishing game\\reports\\captures"
    var dir = DirAccess.open(output_dir)
    if not dir:
        DirAccess.make_dir_recursive(output_dir)
    
    # --- 1. OVERWORLD MAP VIEW ---
    print("1. Capturing overworld map view...")
    var scene = load("res://godot_fishing_aquarium/scenes/main_scene.tscn")
    if scene == null:
        scene = load("res://godot_fishing_aquarium/Main.tscn")
    if scene == null:
        # Try to find any scene
        var files = DirAccess.get_files_at("res://godot_fishing_aquarium/scenes/")
        print("Available scenes: ", files)
    
    # For now, just get the root and save it
    var root = get_root()
    
    # Capture current viewport
    await get_tree().process_frame
    await get_tree().process_frame
    
    var image = get_root().get_texture().get_image()
    var path = output_dir + "\\00_scene_capture.png"
    image.save_png(path)
    print("Saved: ", path)
    
    print("=== Done ===")
    quit()
