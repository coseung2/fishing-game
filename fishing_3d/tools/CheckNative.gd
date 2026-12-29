extends SceneTree
## tools/build_windows.ps1 runs this after the import: does Godot really read
## the native fight? It starts no game and touches no save.
##
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/CheckNative.gd

const RustTug := preload("res://scripts/fishing/RustTug.gd")


func _init() -> void:
	if RustTug.rated_available():
		print("CHECK_NATIVE ok abi=%d" % RustTug.ABI_VERSION)
		quit(0)
	else:
		printerr("CHECK_NATIVE failed: RustFishingFight is missing or has another ABI")
		quit(1)
