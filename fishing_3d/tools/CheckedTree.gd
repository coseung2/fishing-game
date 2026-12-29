extends SceneTree
## 하위 함수에서 스크립트 오류가 나도 호출자는 계속 실행해 quit(0)을 부를 수 있다.
## 시험이 멈춘 경우에는 종료를 예약하고, 마지막 종료 코드도 다시 확인한다.

class ScriptErrors extends Logger:
	signal first_error

	var _mutex := Mutex.new()
	var _failed := false

	func failed() -> bool:
		_mutex.lock()
		var result := _failed
		_mutex.unlock()
		return result

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_message: String, _editor: bool, kind: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_SCRIPT: return
		_mutex.lock()
		var first := not _failed
		_failed = true
		_mutex.unlock()
		if first: first_error.emit()


var _script_errors := ScriptErrors.new()


func _init() -> void:
	# 작업 스레드에서도 오류가 나므로 반드시 CONNECT_DEFERRED로 메인 스레드에서 처리한다.
	_script_errors.first_error.connect(_stop_if_running, CONNECT_DEFERRED)
	OS.add_logger(_script_errors)


func _stop_if_running() -> void:
	# 다음 프레임에 종료하는 시험도 마무리할 기회를 준다.
	await process_frame
	quit(1)


## 소리를 낸 시험은 끝내기 전에 이것을 기다린다. 멈춘 소리는 오디오 스레드가
## 한 번 더 섞은 뒤에야 놓이는데, 창 없는 시험의 프레임은 그보다 빨리 지나가
## 느린 컴퓨터에서 "아직 쓰는 자원"으로 남을 때가 있다.
func let_sounds_go() -> void:
	for i in 10:
		await process_frame
		OS.delay_msec(25)


func _finalize() -> void:
	OS.remove_logger(_script_errors)
	if _script_errors.failed(): quit(1)
