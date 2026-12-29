extends "res://tools/CheckedTree.gd"
## Godot (4.6.2) gives a function's local or argument the value of a uniform
## of the same name, without a word. ground_lift()'s `far` became a fade
## distance of 20 that way and lifted fallen bark off the ground, and
## wind_sway()'s `lean` held the leaves still on trunks that swayed. So no
## shader may name a uniform like anything inside its own functions or those
## of the files it includes.
## godot --headless --path . --script tests/ShaderNamesTrial.gd
## CI: SHADER_NAMES_TRIAL: [1-9]\d* checks, 0 failures

const TYPES := "(?:float|int|bool|uint|vec[234]|ivec[234]|uvec[234]|bvec[234]|mat[234])"
const SKIP := [".godot", ".git", "addons", "export", "build"]
var _checks := 0
var _failures := 0
var _include := RegEx.create_from_string('#include\\s+"([^"]+)"')
var _uniform := RegEx.create_from_string("\\buniform\\s+(?:(?:lowp|mediump|highp)\\s+)?\\w+\\s+(\\w+)[^;]*;")
var _outside := RegEx.create_from_string("\\b(?:varying|const)\\b[^;]*;")
var _named := RegEx.create_from_string("\\b" + TYPES + "\\s+(\\w+)\\b(?!\\s*\\()")
var _brackets := RegEx.create_from_string("\\([^()]*\\)|\\[[^\\[\\]]*\\]")
var _several := RegEx.create_from_string("\\b" + TYPES + "\\s+\\w+[^;{}()]*;")
var _further := RegEx.create_from_string(",\\s*(\\w+)\\s*(?==|,|;)")


func _initialize() -> void:
	# The search itself first: it has to see what it is here for.
	var head := "shader_type spatial;\nuniform float far = 20.0;\nuniform sampler2D skin;\n"
	_is(_clashes(head + "float f(float a) { float far = a; return far; }"), ["far"], "a local")
	_is(_clashes(head + "float f(vec2 far) { return far.x; }"), ["far"], "an argument")
	_is(_clashes(head + "float f() { float a = 1.0, far = 2.0; return a + far; }"), ["far"], "the second of two")
	_is(_clashes(head + "float f() { return far; } // float far"), [], "a use and a comment")
	_is(_clashes(head + "float f() { float a = mix(1.0, far, min(2.0, far)); return a; }"), [], "handed to a call")
	_is(_clashes("shader_type spatial;\n#include \"res://maps/photoreal/GroundRelief.gdshaderinc\"\nuniform float far;"), ["far"], "through an include")
	var files: Array[String] = []
	_collect("res://", files)
	_is(files.size() > 100, true, "found the shaders")
	for path in files: _is(_clashes(FileAccess.get_file_as_string(path), path.get_base_dir()), [], path)
	print("SHADER_NAMES_TRIAL: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _is(got: Variant, wanted: Variant, what: String) -> void:
	_checks += 1
	if got == wanted: return
	_failures += 1
	printerr("SHADER_NAMES_FAIL: %s: %s, not %s" % [what, got, wanted])


func _clashes(source: String, dir := "res://") -> Array:
	var code := _whole(source, dir, {})
	var uniforms := {}
	for m in _uniform.search_all(code): uniforms[m.get_string(1)] = true
	code = _outside.sub(_uniform.sub(code, "", true), "", true)
	var found := {}
	for m in _named.search_all(code):
		if uniforms.has(m.get_string(1)): found[m.get_string(1)] = true
	# What is handed to a call inside a declaration is not declared by it.
	var bare := _brackets.sub(code, "", true)
	while bare != code:
		code = bare
		bare = _brackets.sub(code, "", true)
	for m in _several.search_all(code):
		for n in _further.search_all(m.get_string()):
			if uniforms.has(n.get_string(1)): found[n.get_string(1)] = true
	var names := found.keys()
	names.sort()
	return names


## A shader with its includes in it and its comments gone.
func _whole(source: String, dir: String, seen: Dictionary) -> String:
	var code := ""
	for m in _include.search_all(source):
		var path := m.get_string(1)
		if not path.begins_with("res://"): path = dir.path_join(path)
		if seen.has(path): continue
		seen[path] = true
		_is(FileAccess.file_exists(path), true, "include " + path)
		code += _whole(FileAccess.get_file_as_string(path), path.get_base_dir(), seen) + "\n"
	source = RegEx.create_from_string("(?s)/\\*.*?\\*/").sub(source, "", true)
	return code + RegEx.create_from_string("//[^\\n]*").sub(source, "", true)


func _collect(dir: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gdshader"): into.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d in SKIP: _collect(dir.path_join(d), into)
