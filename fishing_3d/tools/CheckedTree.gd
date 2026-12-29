extends SceneTree
## 하위 함수에서 스크립트 오류가 나도 호출자는 계속 실행해 quit(0)을 부를 수 있다.
## 시험이 멈춘 경우에는 종료를 예약하고, 마지막 종료 코드도 다시 확인한다.

class ScriptErrors extends Logger:
	var failed := false

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_message: String, _editor: bool, kind: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if kind == ERROR_TYPE_SCRIPT and not failed:
			failed = true
			Engine.get_main_loop().quit.call_deferred(1)


var _script_errors := ScriptErrors.new()


func _init() -> void:
	OS.add_logger(_script_errors)


func _finalize() -> void:
	OS.remove_logger(_script_errors)
	if _script_errors.failed: quit(1)
