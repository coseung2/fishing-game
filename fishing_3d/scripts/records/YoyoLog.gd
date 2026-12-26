extends RefCounted
## 낙우송 호수의 요요 릴 장부. 세이브 옆에 따로 두는 작은 파일 하나로, 걸어 둔
## 릴과 나무마다의 이름표 기록을 담는다. 기존 세이브 형식은 건드리지 않는다.
##
## 파일은 쓰기 전 .tmp에 통째로 적고 확인한 뒤 .bak을 남기고 바꿔 넣는다.
## 원본이 깨졌으면 .bak에서 되살리고, 둘 다 읽지 못하면 잠근다: 파일은 그대로
## 두고 아무것도 새로 적지 않는다.

const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Yoyo := preload("res://scripts/fishing/Yoyo.gd")

## 릴이 걸려 있는 동안 이만큼(게임 분, 실제 30초)마다 시계를 파일에 적는다.
const KEEP_EVERY := 6.0

var path := ""
## 파일을 읽지 못해 잠겼다.
var locked := false
## 이 플레이어의 이름표에 함께 쓰는 6자리 가짜 번호(이름·개인정보 아님).
var tag_number := ""
## 이 장부가 센 게임 분. 낚시하는 동안에만 가고, 파일에 남아 껐다 켜도 이어진다.
## 걸은 때와 물릴 때는 모두 이 시계로 적는다.
var clock := 0.0
## 마지막으로 적지 못한 까닭이 밖에서 파일이 바뀐 것이었다(지금은 다시 읽은 뒤).
var reread := false
## 자리 키 -> {row, species, cm, seed, hung_at, bite_at, period, snap, spot}
var hung := {}
## 자리 키 -> {species_id: 가장 큰 cm}
var tags := {}
var _digest := ""
var _kept := 0.0
var _backup_hurt := false


func _init(at := "") -> void:
	path = at
	_load()


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".yoyo-v1.json"


func count() -> int:
	return hung.size()


func has(spot_key: String) -> bool:
	return hung.has(spot_key)


func entry(spot_key: String) -> Dictionary:
	var one: Variant = hung.get(spot_key, {})
	return (one as Dictionary).duplicate(true) if one is Dictionary else {}


func tag(spot_key: String) -> Dictionary:
	var one: Variant = tags.get(spot_key, {})
	return (one as Dictionary).duplicate(true) if one is Dictionary else {}


## 한 나무의 이름표에 적을 가장 큰 물고기.
func best(spot_key: String, catalog: Array) -> Dictionary:
	var one: Variant = tags.get(spot_key, {})
	return Yoyo.best(one if one is Dictionary else {}, catalog)


## 낚시한 게임 분만큼 시계를 돌린다.
func run(minutes: float) -> void:
	if not is_finite(minutes) or minutes <= 0.0:
		return
	clock += minutes
	if clock - _kept >= KEEP_EVERY:
		keep()


## 걸린 릴이 있으면 지금까지의 시계를 적어 둔다.
func keep() -> void:
	if not hung.is_empty() and clock > _kept:
		# Said to be kept even when it is not: a full disk is asked again in half
		# a minute, not in every frame.
		_kept = clock
		_write(hung, tags)


## 빈 자리에 릴을 건다. minute는 하루 중 시각이다. 규칙에 맞지 않거나 적지 못하면 {}.
func hang(spot_key: String, spot_label: String, minute: float, catalog: Array, weights: Array) -> Dictionary:
	reread = false
	if locked or spot_key.is_empty() or hung.has(spot_key) or not Yoyo.may_hang(hung):
		return {}
	if not is_finite(minute):
		return {}
	var made := Yoyo.roll(spot_key, spot_label, clock, minute, catalog, weights)
	if made.is_empty():
		return {}
	var next := hung.duplicate(true)
	next[spot_key] = made
	if not _write(next, tags):
		return {}
	hung = next
	return made.duplicate(true)


## 걸어 둔 릴을 확인한다. 결과 {"outcome", "entry", "tag_changed"} 또는 {}.
## 물린 릴이면 이름표의 기록도 이때 함께 적는다.
func check(spot_key: String) -> Dictionary:
	reread = false
	if locked or not hung.has(spot_key):
		return {}
	var one: Dictionary = hung[spot_key]
	var outcome := Yoyo.outcome(one, clock)
	var next_hung := hung.duplicate(true)
	next_hung.erase(spot_key)
	var next_tags := tags.duplicate(true)
	var tag_changed := false
	if outcome == "on":
		tag_changed = Yoyo.note_tag(next_tags, spot_key, str(one.get("species", "")), float(one.get("cm", 0.0)))
	if not _write(next_hung, next_tags):
		return {}
	hung = next_hung
	tags = next_tags
	return {"outcome": outcome, "entry": one.duplicate(true), "tag_changed": tag_changed}


func _load() -> void:
	hung = {}
	tags = {}
	_digest = ""
	clock = 0.0
	_kept = 0.0
	locked = false
	_backup_hurt = false
	tag_number = Yoyo.tag_number(path)
	if path.is_empty():
		return
	var main := _read(path)
	var from_bak := false
	if main.is_empty():
		var bak := _read(path + ".bak")
		if not bak.is_empty():
			main = bak
			from_bak = true
		else:
			locked = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
			return
	if from_bak:
		_backup_hurt = not _restore()
	hung = main.hung.duplicate(true)
	tags = main.tags.duplicate(true)
	clock = float(main.clock)
	_kept = clock
	if main.has("number") and Yoyo.is_tag_number(str(main.number)):
		tag_number = str(main.number)
	_digest = _digest_of(path)


func _restore() -> bool:
	var backup := path + ".bak"
	if not FileAccess.file_exists(backup):
		return false
	var text := FileAccess.get_file_as_string(backup)
	if text.is_empty():
		return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text:
		return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _digest_of(at: String) -> String:
	return FileAccess.get_sha256(at) if not at.is_empty() and FileAccess.file_exists(at) else ""


## .tmp에 적고 되읽어 확인한 뒤 .bak을 남기고 바꿔 넣는다. 그 사이 밖에서
## 파일이 바뀌었으면 다시 읽고 물러난다.
func _write(next_hung: Dictionary, next_tags: Dictionary) -> bool:
	reread = false
	if path.is_empty():
		return true
	if locked:
		return false
	if _digest_of(path) != _digest:
		_load()
		reread = true
		return false
	var text := JSON.stringify({"version": 1, "number": tag_number, "clock": clock, "hung": next_hung, "tags": next_tags}, "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text:
		return false
	if not _backup_hurt and FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK:
		return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		return false
	_digest = text.sha256_text()
	_kept = clock
	_backup_hurt = false
	return true


static func _whole(x: Variant, top: int) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= 0.0 \
		and float(x) <= float(top) and floorf(float(x)) == float(x)


static func _positive(x: Variant) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) > 0.0 and float(x) <= 1000.0


static func _moment(x: Variant) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= 0.0


## 장부의 내용, 아니면 {}.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not d.get("hung") is Dictionary or not d.get("tags") is Dictionary or not _moment(d.get("clock")):
		return {}
	if d.has("number") and not (d.number is String and Yoyo.is_tag_number(str(d.number))):
		return {}
	for key: Variant in d.hung:
		if not (key is String and not str(key).is_empty()):
			return {}
		var one: Variant = d.hung[key]
		if not one is Dictionary:
			return {}
		if not (one.get("species") is String and not str(one.species).is_empty()):
			return {}
		if not _whole(one.get("row"), 65535) or not _positive(one.get("cm")):
			return {}
		if not _whole(one.get("seed"), 2147483647) or not _moment(one.get("hung_at")) or not _moment(one.get("bite_at")):
			return {}
		if not one.get("period") in GameClock.PERIODS:
			return {}
		if typeof(one.get("snap")) != TYPE_BOOL or not one.get("spot") is String:
			return {}
	for key: Variant in d.tags:
		if not (key is String and not str(key).is_empty()):
			return {}
		var one: Variant = d.tags[key]
		if not one is Dictionary:
			return {}
		for species: Variant in one:
			if not (species is String and not str(species).is_empty()) or not _positive(one[species]):
				return {}
	return d
