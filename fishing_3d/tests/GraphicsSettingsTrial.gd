extends "res://tools/CheckedTree.gd"
## CI: Graphics settings: [1-9]\d* checks, 0 failures
## The graphics settings file and what they put on the screen and a place:
## save/load, bad values, other sections kept, presets, FSR 2.2 against MSAA
## and TAA, and a place's own look only ever turned down, never added to.
const Graphics := preload("res://scripts/save/Graphics.gd")
const Preferences := preload("res://scripts/save/Preferences.gd")
const LAKE := preload("res://Lake.tscn")
var checks := 0
var failures := 0
var _stubs := []


## A place stand-in: its own wanted MSAA and shadow atlas, and one Environment.
class StubMap extends Node3D:
	var _view_msaa := -1
	var _shadow_atlas := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GRAPHICS_SETTINGS_FAIL: ", what)


func _stub(ssao := false, ssil := false, sdfgi := false, vfog := false, adjust := false,
		msaa := -1, atlas := 0) -> Node3D:
	var world := StubMap.new()
	world._view_msaa = msaa
	world._shadow_atlas = atlas
	var holder := WorldEnvironment.new()
	var env := Environment.new()
	env.ssao_enabled = ssao
	env.ssil_enabled = ssil
	env.sdfgi_enabled = sdfgi
	env.volumetric_fog_enabled = vfog
	env.adjustment_enabled = adjust
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.05
	holder.environment = env
	world.add_child(holder)
	_stubs.append(world)
	return world


func _env(world: Node3D) -> Environment:
	return (world.get_child(0) as WorldEnvironment).environment


func _fresh_dir() -> String:
	var base := "user://graphics-settings-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(base)
	return base


func run() -> void:
	var dir := _fresh_dir()
	var path := dir.path_join("settings.cfg")
	var g := Graphics.new(path)
	check(g.preset == "high" and g.window_mode == "fullscreen" and g.window_size == Vector2i(1280, 720), "defaults: high, fullscreen, 1280x720")
	check(g.vsync == "enabled" and g.fps == 0 and g.scale == 100 and g.upscale == "off", "defaults: vsync on, no cap, 100%, bilinear")
	check(g.aa == "msaa4x" and g.shadows == "high" and g.ao and g.gi and g.fog, "defaults: MSAA 4x, map shadows, effects on")
	check(is_equal_approx(g.sharp, 0.2) and g.textures == 4 and is_equal_approx(g.mips, 0.0) and is_equal_approx(g.brightness, 1.0), "defaults: sharpness, anisotropy, mips, brightness")

	# A place that wants MSAA 4x and its own shadow atlas sees today's look.
	var a := _stub(true, true, false, true, true)
	g.bind_map(a, Viewport.MSAA_4X, 4096)
	var plan: Dictionary = g.apply(null, a)
	check(plan.msaa == Viewport.MSAA_4X and plan.screen_aa == Viewport.SCREEN_SPACE_AA_DISABLED and not plan.taa, "default puts the map's MSAA 4x on the view")
	check(plan.shadow_atlas == 4096 and plan.shadow_quality == RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "default keeps the map's shadow atlas and filter")
	check(plan.ssao and plan.ssil and plan.sdfgi == false and plan.volumetric_fog, "default keeps the map's own effects")
	check(plan.adjustment and is_equal_approx(plan.brightness, 1.0), "default keeps the map's adjustment")
	check(plan.anisotropic == Viewport.ANISOTROPY_4X and is_equal_approx(plan.mipmap_bias, 0.0), "default anisotropy 4x and no mip bias")
	check(is_equal_approx(plan.leaf_mip_back, 0.0), "nothing to give the far leaves back")
	check(is_equal_approx(plan.scaling_scale, 1.0) and plan.scaling_mode == Viewport.SCALING_3D_MODE_BILINEAR, "default scale 100% bilinear")

	# Save and load round trip.
	check(g.set_option("preset", "low"), "low preset chosen")
	check(g.preset == "low" and g.scale == 67 and g.upscale == "fsr" and g.aa == "off" and not g.ao and not g.fog and g.textures == 2, "low preset sets the graphics items")
	check(g.window_mode == "fullscreen" and g.fps == 0 and is_equal_approx(g.brightness, 1.0), "preset leaves screen mode, frame cap and brightness alone")
	check(g.set_option("window", "windowed") and g.set_option("size", Vector2i(1920, 1080)), "windowed 1920x1080 kept")
	check(g.set_option("vsync", "adaptive") and g.set_option("fps", 120), "vsync adaptive and 120 cap")
	check(g.set_option("upscale", "fsr2") and g.set_option("aa", "taa") and g.set_option("shadows", "ultra"), "FSR 2.2, TAA, ultra shadows")
	check(g.set_option("reflections", "medium") and g.set_option("textures", 16) and g.set_option("mips", -0.5), "reflections, anisotropy and mips")
	check(g.set_option("brightness", 0.9) and g.set_option("sharp", 1.5), "brightness 0.9 and sharpness 1.5")
	check(g.set_option("scale", 67) and g.scale == 67, "FSR 2.2 quality scale 67")
	var g2 := Graphics.new(path)
	check(g2.preset == "custom" and g2.window_mode == "windowed" and g2.window_size == Vector2i(1920, 1080), "reload keeps custom, window mode and size")
	check(g2.vsync == "adaptive" and g2.fps == 120 and g2.scale == 67 and g2.upscale == "fsr2", "reload keeps vsync, cap, scale and upscale")
	check(g2.aa == "taa" and g2.shadows == "ultra" and g2.reflections == "medium" and g2.textures == 16, "reload keeps AA, shadows, reflections, textures")
	check(is_equal_approx(g2.mips, -0.5) and is_equal_approx(g2.brightness, 0.9) and is_equal_approx(g2.sharp, 1.5), "reload keeps mips, brightness and sharpness")
	check(not g2.ao and not g2.fog, "reload keeps AO and fog off")

	# A preset never touches the screen items or brightness.
	var px := Graphics.new("")
	px.set_option("window", "windowed")
	px.set_option("size", Vector2i(1600, 900))
	px.set_option("vsync", "adaptive")
	px.set_option("fps", 90)
	px.set_option("brightness", 0.85)
	px.apply_preset("low")
	check(px.preset == "low" and px.window_mode == "windowed" and px.window_size == Vector2i(1600, 900), "a preset leaves window mode and size alone")
	check(px.vsync == "adaptive" and px.fps == 90 and is_equal_approx(px.brightness, 0.85), "a preset leaves vsync, frame cap and brightness alone")
	px.apply_display()
	check(Engine.max_fps == 90, "the frame cap reaches Engine.max_fps")
	px.fps = 0
	px.apply_display()
	check(Engine.max_fps == 0, "no frame cap clears Engine.max_fps")

	# Preset -> custom, and custom keeps the values chosen by hand.
	check(g.set_option("preset", "high") and g.preset == "high" and g.scale == 100, "high preset sets the items back")
	check(g.set_option("aa", "msaa2x") and g.preset == "custom" and g.aa == "msaa2x", "changing one item marks the preset custom")
	check(g.set_option("preset", "custom") and g.aa == "msaa2x", "custom preset keeps the items as they are")
	check(g.set_option("preset", "nope") == false and g.preset == "custom", "unknown preset is refused")
	check(g.set_option("scale", 10) == false and g.scale == 100, "out-of-range scale is refused")
	check(g.set_option("textures", 32) == false and g.textures == 4, "unknown anisotropy is refused")
	check(g.set_option("mips", 1.0) == false and g.set_option("brightness", 2.0) == false, "out-of-range mips and brightness are refused")

	# Other sections survive both graphics and play writes.
	var keep := ConfigFile.new()
	keep.set_value("play", "sound", true)
	keep.set_value("play", "key_guide", false)
	keep.set_value("other", "note", "stay")
	keep.save(path)
	g.set_option("preset", "medium")
	var kept := ConfigFile.new()
	check(kept.load(path) == OK, "settings file still loads")
	check(kept.get_value("other", "note", "") == "stay", "another section is kept by graphics store")
	check(bool(kept.get_value("play", "sound", false)) == true and bool(kept.get_value("play", "key_guide", true)) == false, "play choices are kept by graphics store")
	var pref := Preferences.new(path)
	check(pref.sound and not pref.key_guide, "the play preferences still read their section")
	pref.sound = false
	pref.store()
	var after := Graphics.new(path)
	check(after.preset == "medium" and after.textures == 4 and after.mips >= 0.24, "the graphics section survives a play preference write")
	check(after.set_option("window", "fullscreen"), "window written for the bad-value test")

	# Bad or missing values read as defaults.
	var junk := ConfigFile.new()
	junk.set_value("graphics", "preset", "ultra-super")
	junk.set_value("graphics", "window", 4)
	junk.set_value("graphics", "size", Vector2i(123, 45))
	junk.set_value("graphics", "vsync", "sometimes")
	junk.set_value("graphics", "fps", 999)
	junk.set_value("graphics", "scale", "big")
	junk.set_value("graphics", "upscale", "dlss")
	junk.set_value("graphics", "sharp", -3.0)
	junk.set_value("graphics", "aa", "msaa16x")
	junk.set_value("graphics", "shadows", "mega")
	junk.set_value("graphics", "ao", "yes")
	junk.set_value("graphics", "fog", 1)
	junk.set_value("graphics", "reflections", "insane")
	junk.set_value("graphics", "textures", 3)
	junk.set_value("graphics", "mips", 9.0)
	junk.set_value("graphics", "brightness", 0.1)
	junk.save(path)
	var bad := Graphics.new(path)
	check(bad.preset == "high" and bad.window_mode == "fullscreen" and bad.window_size == Vector2i(1280, 720), "bad text values fall back to defaults")
	check(bad.vsync == "enabled" and bad.fps == 0 and bad.scale == 100 and bad.upscale == "off", "bad number values fall back to defaults")
	check(is_equal_approx(bad.sharp, 0.2) and bad.aa == "msaa4x" and bad.shadows == "high", "bad sharpness, AA and shadows fall back")
	check(bad.ao and bad.gi and bad.fog and bad.reflections == "high" and bad.textures == 4, "bad flags and choices fall back")
	check(is_equal_approx(bad.mips, 0.0) and is_equal_approx(bad.brightness, 1.0), "bad mips and brightness fall back")
	check(bad.gi == true, "gi fallback true")
	check(bad.set_option("scale", 80) and bad.set_option("upscale", "fsr2") and bad.scale == 67, "FSR 2.2 snaps the scale to a quality step")

	# FSR 2.2 turns TAA and MSAA off; the map's MSAA is never added where it asked none.
	var gx := Graphics.new("")
	gx.bind_map(a, Viewport.MSAA_4X, 8192)
	gx.set_option("aa", "taa")
	var taa_plan: Dictionary = gx.effective()
	check(taa_plan.taa and taa_plan.msaa == Viewport.MSAA_DISABLED, "TAA choice turns MSAA off")
	gx.set_option("upscale", "fsr2")
	gx.set_option("scale", 67)
	gx.set_option("aa", "msaa8x")
	var fsr_plan: Dictionary = gx.effective()
	check(fsr_plan.scaling_mode == Viewport.SCALING_3D_MODE_FSR2 and fsr_plan.scaling_scale > 0.66 and fsr_plan.scaling_scale < 0.68, "FSR 2.2 uses the 67% quality step")
	check(fsr_plan.msaa == Viewport.MSAA_DISABLED and not fsr_plan.taa, "FSR 2.2 turns MSAA and TAA off")
	gx.set_option("aa", "msaa4x_smaa")
	fsr_plan = gx.effective()
	check(fsr_plan.msaa == Viewport.MSAA_DISABLED and not fsr_plan.taa and fsr_plan.screen_aa == Viewport.SCREEN_SPACE_AA_SMAA, "FSR 2.2 with MSAA+SMA keeps only SMAA")
	gx.set_option("upscale", "fsr")
	gx.set_option("aa", "msaa4x_smaa")
	var fsr1: Dictionary = gx.effective()
	check(fsr1.scaling_mode == Viewport.SCALING_3D_MODE_FSR and fsr1.msaa == Viewport.MSAA_4X and fsr1.screen_aa == Viewport.SCREEN_SPACE_AA_SMAA, "FSR 1.0 keeps the chosen MSAA and SMAA")
	gx.set_option("upscale", "off")
	gx.set_option("scale", 150)
	var super_plan: Dictionary = gx.effective()
	check(is_equal_approx(super_plan.scaling_scale, 1.5) and super_plan.scaling_mode == Viewport.SCALING_3D_MODE_BILINEAR, "over 100% is supersampling with bilinear")
	var no_aa := _stub()
	gx.bind_map(no_aa, -1, 0)
	gx.set_option("aa", "msaa4x_smaa")
	var none_plan: Dictionary = gx.effective()
	check(none_plan.msaa == Viewport.MSAA_DISABLED and none_plan.screen_aa == Viewport.SCREEN_SPACE_AA_DISABLED, "a map that asked no AA gets none from the settings")
	check(none_plan.shadow_atlas == 0, "a map with no shadow atlas is left alone")

	# A map's own effects are only turned down, never turned on.
	var only_ssao := _stub(true, false, false, true, false)
	var gy := Graphics.new("")
	gy.bind_map(only_ssao, Viewport.MSAA_4X, 4096)
	gy.set_option("ao", true)
	gy.set_option("fog", true)
	gy.set_option("gi", true)
	gy.apply(null, only_ssao)
	var env := _env(only_ssao)
	check(env.ssao_enabled and not env.ssil_enabled, "AO on keeps only the SSAO the map enabled")
	check(env.volumetric_fog_enabled, "fog on keeps the volumetric fog the map enabled")
	check(not env.sdfgi_enabled, "GI on does not turn on SDFGI the map never enabled")
	check(not env.adjustment_enabled, "brightness 1.0 leaves adjustment off as the map had it")
	gy.set_option("ao", false)
	gy.set_option("fog", false)
	gy.apply(null, only_ssao)
	check(not env.ssao_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled, "AO and fog off turn off what the map had on")
	var bare := _stub()
	gy.bind_map(bare, Viewport.MSAA_4X, 0)
	gy.set_option("ao", true)
	gy.set_option("fog", true)
	gy.set_option("gi", true)
	gy.set_option("brightness", 1.1)
	gy.apply(null, bare)
	var bare_env := _env(bare)
	check(not bare_env.ssao_enabled and not bare_env.ssil_enabled and not bare_env.volumetric_fog_enabled and not bare_env.sdfgi_enabled, "a bare map gets no AO, fog or GI from the settings")
	check(bare_env.adjustment_enabled and is_equal_approx(bare_env.adjustment_brightness, 1.1), "brightness turns adjustment on when it differs from 1.0")
	check(is_equal_approx(bare_env.adjustment_contrast, 1.1) and is_equal_approx(bare_env.adjustment_saturation, 1.05), "brightness keeps the map's contrast and saturation")
	gy.set_option("brightness", 1.0)
	gy.apply(null, bare)
	check(not bare_env.adjustment_enabled, "brightness back at 1.0 turns adjustment off again")

	# Map change: the new place's own look is bound and the choice is applied to it.
	var chosen := Graphics.new(path)
	chosen.set_option("preset", "custom")
	chosen.set_option("upscale", "off")
	chosen.set_option("aa", "fxaa")
	chosen.set_option("shadows", "low")
	chosen.set_option("reflections", "medium")
	chosen.set_option("textures", 8)
	chosen.set_option("mips", -0.25)
	chosen.set_option("scale", 75)
	chosen.set_option("brightness", 0.9)
	check(chosen.preferred_shadow_filter() == RenderingServer.SHADOW_QUALITY_SOFT_LOW, "entry filter follows the saved player setting, not a temporary HIGH")
	# Calling the dummy RenderingServer directly tests the shared-write guard,
	# not GPU behaviour. A different setting must still reach the renderer.
	Graphics.apply_shadow_filter(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	check(not Graphics.apply_shadow_filter(RenderingServer.SHADOW_QUALITY_SOFT_HIGH), "repeat HIGH does not invalidate pipelines")
	check(Graphics.apply_shadow_filter(chosen.preferred_shadow_filter()), "HIGH to saved LOW applies")
	check(not Graphics.apply_shadow_filter(chosen.preferred_shadow_filter()), "map and graphics agree on LOW; no duplicate write")
	check(Graphics.apply_shadow_filter(RenderingServer.SHADOW_QUALITY_SOFT_HIGH), "a standalone map or restored HIGH can change the filter")
	# Headless maps normally request no atlas. Exercise the real MapBase._ready
	# with an atlas request, once standalone and once with a player override.
	for custom: bool in [false, true]:
		var probe := preload("res://maps/MapBase.gd").new()
		probe.scanned = false
		probe._shadow_atlas = 4096
		probe.add_child(probe.sun)
		probe.add_child(probe.reflection)
		probe.reflection.add_child(probe.mirror)
		var want_filter := RenderingServer.SHADOW_QUALITY_SOFT_LOW if custom else RenderingServer.SHADOW_QUALITY_SOFT_HIGH
		if custom: probe.entry_shadow_filter = want_filter
		Graphics.apply_shadow_filter(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		root.add_child(probe)
		check(not Graphics.apply_shadow_filter(want_filter), "MapBase._ready chooses the effective filter (custom=%s)" % custom)
		probe.free()
	var first_map := _stub(false, true, false, true, false, Viewport.MSAA_2X, 4096)
	chosen.apply(null, first_map)
	check(chosen.map == first_map, "the first map is bound by its own wanted values")
	check(_env(first_map).ssil_enabled and not _env(first_map).ssao_enabled, "first map keeps its SSIL only")
	var second_map := _stub(true, true, true, false, true, Viewport.MSAA_4X, 8192)
	chosen.apply(null, second_map)
	var moved: Dictionary = chosen.last_plan
	var second_env := _env(second_map)
	check(chosen.map == second_map, "the new map replaces the old binding")
	check(moved.msaa == Viewport.MSAA_DISABLED and moved.screen_aa == Viewport.SCREEN_SPACE_AA_FXAA, "map move puts the chosen FXAA on the new map")
	check(moved.shadow_atlas == 2048 and moved.shadow_quality == RenderingServer.SHADOW_QUALITY_SOFT_LOW, "map move puts the low shadow atlas on the new map")
	check(is_equal_approx(moved.scaling_scale, 0.75) and moved.anisotropic == Viewport.ANISOTROPY_8X and is_equal_approx(moved.mipmap_bias, -0.25), "map move puts scale, anisotropy and mips")
	check(is_equal_approx(moved.leaf_mip_back, 0.25), "a sharpened view is given back on far leaves")
	check(is_equal_approx(moved.reflection_scale, 0.75), "map move puts the medium mirror scale")
	check(second_env.ssao_enabled and second_env.ssil_enabled and second_env.sdfgi_enabled, "the new map keeps the effects it enabled")
	check(not second_env.volumetric_fog_enabled, "the new map's missing fog is not turned on")
	check(second_env.adjustment_enabled and second_env.adjustment_brightness > 0.89 and second_env.adjustment_brightness < 0.91, "brightness 0.9 reaches the new map")
	check(_env(first_map).ssil_enabled, "the old map is not changed by the new binding")

	# Headless: values are planned and kept, no viewport or window call is made.
	var hidden := SubViewport.new()
	chosen.set_option("scale", 150)
	var hidden_plan: Dictionary = chosen.apply(hidden, second_map)
	check(is_equal_approx(hidden_plan.scaling_scale, 1.5), "headless plan carries the chosen scale")
	check(is_equal_approx(hidden.scaling_3d_scale, 1.0) and hidden.msaa_3d == Viewport.MSAA_DISABLED, "headless apply leaves the viewport untouched")
	hidden.free()
	var missing := Graphics.new(dir.path_join("no-such-folder").path_join("settings.cfg"))
	# The driver goes into the file the engine reads at its start.
	var spoken := DirAccess.create_temp("driver")
	var pick = Graphics.new(spoken.get_current_dir().path_join("settings.cfg"))
	var note: String = spoken.get_current_dir().path_join(Graphics.DRIVER_FILE)
	check(pick.store() and not FileAccess.file_exists(note), "the driver never chosen writes nothing")
	check(pick.set_option("driver", "d3d12") and not pick.set_option("driver", "d3d11"), "DirectX 12 can be chosen, one the engine has not cannot")
	var told := ConfigFile.new()
	check(told.load(note) == OK and told.get_value("rendering", Graphics.DRIVER_KEY, "") == "d3d12", "and the engine will read it")
	check(Graphics.new(pick.path).driver == "d3d12" and pick.preset == "high", "it is kept, and is no part of the preset")
	check(pick.set_option("driver", "vulkan") and told.load(note) == OK and told.get_value("rendering", Graphics.DRIVER_KEY, "") == "vulkan", "and back")
	check(pick.set_option("driver", "d3d12") and pick.settle_driver("vulkan", []) and pick.driver == "vulkan" and told.load(note) == OK and told.get_value("rendering", Graphics.DRIVER_KEY, "") == "vulkan", "a card that did not take it puts the choice back")
	check(not pick.settle_driver("vulkan", []) and not pick.settle_driver("d3d12", ["--rendering-driver", "d3d12"]) and not pick.settle_driver("opengl3", []), "nothing else does")
	var spoilt := FileAccess.open(note, FileAccess.WRITE)
	spoilt.store_string("[rendering\nnot a setting")
	spoilt.close()
	check(pick.store() and told.load(note) == OK and told.get_value("rendering", Graphics.DRIVER_KEY, "") == "vulkan", "a spoilt file is written anew")
	check(ProjectSettings.get_setting("application/config/project_settings_override", "") == "user://" + Graphics.DRIVER_FILE, "the project names that file")
	check(missing.store() == false, "a store that cannot be written reports failure")
	check(missing.set_option("scale", 75) and missing.scale == 75, "a failed store still keeps the choice for this run")

	# The page opens from settings and F1, and a screen change waits to be kept.
	Graphics.active = null
	var lake = LAKE.instantiate()
	lake.save_path = dir.path_join("journal.json")
	root.add_child(lake)
	await process_frame
	await process_frame
	check(lake.graphics.map == lake.w, "the game binds its first map at start")
	check(lake.w.entry_shadow_filter == lake.graphics.preferred_shadow_filter(), "the initial map receives the saved filter before entry")
	check(lake.graphics.aa == "fxaa" and lake.graphics.scale == 150, "the game reads the saved graphics at start")
	check(is_equal_approx(float(lake.graphics.last_plan.get("scaling_scale", -1.0)), 1.5), "the saved resolution scale reaches the first map at start")
	check(int(lake.graphics.last_plan.get("msaa", -1)) == Viewport.MSAA_DISABLED, "a headless map that asks no MSAA gets none")
	var page = lake.chrome.settings
	check(page != null and not lake.chrome.settings_open, "the settings page starts closed")
	lake.chrome.toggle_settings()
	await process_frame
	check(lake.chrome.settings_open and page.visible and page.tab == "display", "the bar's settings button opens the page")
	check(page._rows.size() >= 3 and page._rows[0].id == "window", "the screen tab lists the window first")
	var key := InputEventKey.new()
	key.keycode = KEY_LEFT
	key.physical_keycode = KEY_LEFT
	key.pressed = true
	root.push_input(key, true)
	await process_frame
	check(lake.graphics.window_mode == "fullscreen" and page.g.window_mode == "windowed" and not page._confirm_active and not page._apply.disabled, "a choice waits on the page")
	page.apply_choices()
	await process_frame
	check(lake.graphics.window_mode == "windowed" and page._confirm_active, "changing the window mode asks to be kept")
	check(Graphics.new(lake.graphics.path).window_mode == "fullscreen", "until it is kept a restart opens as before")
	Graphics.active = lake.graphics
	check(page._rows.any(func(r: Dictionary) -> bool: return r.id == "size"), "the window size row appears for windowed mode")
	page._confirm_left = 0.02
	for i in 6: await process_frame
	check(lake.graphics.window_mode == "fullscreen" and not page._confirm_active, "not kept in ten seconds: the window mode rolls back")
	check(lake.graphics.window_mode == "fullscreen", "the rolled-back mode is stored too")
	root.push_input(key, true)
	page.apply_choices()
	await process_frame
	check(lake.graphics.window_mode == "windowed" and page._confirm_active, "the screen change can be tried again")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	await process_frame
	check(lake.graphics.window_mode == "windowed" and not page._confirm_active, "Enter keeps the new window mode")
	check(Graphics.new(lake.graphics.path).window_mode == "windowed", "kept, it is written down")
	Graphics.active = lake.graphics
	check(Graphics.new(lake.graphics.path).window_mode == "windowed", "the kept window mode is stored")
	lake.chrome.close_settings()
	await process_frame
	lake.chrome.open_settings("display")
	await process_frame
	page._switch_to("graphics")
	await process_frame
	check(page._rows.any(func(r: Dictionary) -> bool: return r.id == "preset") and page._rows.any(func(r: Dictionary) -> bool: return r.id == "aa"), "the graphics tab lists presets and anti-aliasing")
	var preset_at := -1
	var aa_at := -1
	for i in page._rows.size():
		if page._rows[i].id == "preset": preset_at = i
		if page._rows[i].id == "aa": aa_at = i
	check(preset_at >= 0 and aa_at >= 0, "the graphics tab has the preset and anti-aliasing rows")
	page._pick(preset_at)
	var view_before: Dictionary = lake.graphics.last_plan
	page._step_row(preset_at, 1)
	await process_frame
	check(lake.graphics.preset != "low" and lake.graphics.last_plan == view_before, "choosing a preset leaves the picture alone")
	page.apply_choices()
	await process_frame
	check(lake.graphics.preset == "low" and lake.graphics.aa == "off", "the preset row applies a preset")
	aa_at = -1
	preset_at = -1
	for i in page._rows.size():
		if page._rows[i].id == "preset": preset_at = i
		if page._rows[i].id == "aa": aa_at = i
	check(preset_at >= 0 and aa_at >= 0, "the rows are still there after applying a preset")
	page._pick(aa_at)
	page._step_row(aa_at, 1)
	page.apply_choices()
	await process_frame
	check(lake.graphics.aa == "fxaa" and lake.graphics.preset == "custom", "changing an item marks the preset custom")
	check(str(page._rows[preset_at].value.text) == "사용자 지정", "the preset row shows 사용자 지정")
	# While a choice's shaders are made the page neither closes nor starts again.
	page._preparing = true
	lake.chrome.close_settings()
	page.close_page()
	check(lake.chrome.settings_open and page.visible, "the page stays while a choice is put on")
	page._set_graphics("smaa", "aa")
	page.apply_choices()
	check(lake.graphics.aa == "fxaa", "and takes no second one")
	page._preparing = false
	page._set_graphics("fxaa", "aa")
	# The defaults button: everything back, the screen asked about once more.
	page._set_graphics("taa", "aa")
	page._reset_all()
	page.apply_choices()
	check(lake.graphics.aa == Graphics.DEFAULTS.aa and lake.graphics.window_mode == "fullscreen" and page._confirm_active, "defaults put every item back and ask about the screen")
	check(Graphics.new(lake.graphics.path).window_mode == "windowed" and Graphics.new(lake.graphics.path).aa == Graphics.DEFAULTS.aa, "the screen is not written down before it is kept")
	Graphics.active = lake.graphics
	page._keep_confirm()
	check(Graphics.new(lake.graphics.path).window_mode == "fullscreen", "and is once kept")
	check(lake.audible and lake.prefs.sound, "defaults turn the sound on, as on a first visit")
	lake.set_audio(false) # Nothing may still be playing when the trial ends.
	Graphics.active = lake.graphics
	check(not page._rows.any(func(r: Dictionary) -> bool: return r.id == "gi"), "no GI switch is shown when the map enables no SDFGI")
	page._switch_to("upscale_test")
	await process_frame
	check(page.tab == "display", "an unknown tab falls back to the screen tab")
	page._switch_to("sound")
	await process_frame
	check(page._rows.size() == 1 and page._rows[0].id == "sound", "the sound tab has the sound switch")
	page._switch_to("controls")
	await process_frame
	check(page._rows.size() == 1 and page._rows[0].id == "key_guide" and page._sheet != null, "the controls tab has the key guide switch and the key sheet")
	page._switch_to("licenses")
	var give_up := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < give_up:
		await process_frame
		if page._pages != null and page._pages.is_ready() and page._pages.get_v_scroll_bar().max_value > page._pages.size.y * 4.0: break
	var licences: String = page._pages.get_parsed_text() if page._pages != null else ""
	check(page._rows.is_empty() and not page._reset.visible, "the licence tab only reads: no rows, no defaults button")
	for words: String in ["Godot Engine contributors", "Mozilla Public License", "SIL OPEN FONT LICENSE", "https://freesound.org/", "Rust standard library"]:
		check(licences.contains(words), "the licence tab carries: " + words)
	var next_page := InputEventKey.new()
	next_page.keycode = KEY_PAGEDOWN
	next_page.physical_keycode = KEY_PAGEDOWN
	next_page.pressed = true
	root.push_input(next_page, true)
	await process_frame
	check(page._pages != null and page._pages.get_v_scroll_bar().value > 0.0, "Page Down reads on")
	page._switch_to("controls")
	await process_frame
	check(page._pages == null and page._reset.visible and page._rows.size() == 1, "leaving the licence tab puts the rows back")
	lake.chrome.close_settings()
	await process_frame
	check(not lake.chrome.settings_open and not page.visible, "closing the page hides it")
	# F1 opens the controls tab, and Esc closes the page.
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.physical_keycode = KEY_F1
	f1.pressed = true
	root.push_input(f1, true)
	await process_frame
	check(lake.chrome.settings_open and page.visible and page.tab == "controls", "F1 opens the page on the controls tab")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	await process_frame
	check(not lake.chrome.settings_open and not page.visible, "Esc closes the page")
	check(lake.screen == "intro", "closing the page returns to the title")
	lake.graphics.set_option("shadows", "low")
	check(lake.travel("solgae_bend"), "travel to Solgae with non-default shadows")
	check(lake.w.entry_shadow_filter == RenderingServer.SHADOW_QUALITY_SOFT_LOW, "Solgae uses LOW on entry without a temporary HIGH")
	check(lake.travel("sanbit_reservoir"), "return to Sanbit with the same setting")
	check(lake.w.entry_shadow_filter == RenderingServer.SHADOW_QUALITY_SOFT_LOW, "returning to Sanbit preserves the LOW choice")
	lake.queue_free()
	await process_frame
	await process_frame

	Graphics.active = null
	for old in _stubs: old.free()
	_stubs.clear()
	var directory := DirAccess.open(dir)
	if directory != null:
		for f in directory.get_files(): directory.remove(f)
		directory = null
	DirAccess.remove_absolute(dir)
	print("Graphics settings: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
