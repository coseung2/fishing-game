extends "res://Lake.gd"
## Native optional shore uses the stock 3D world and fishing inputs, not
## the stock user profile. The only trip ticket is a real, released catch.
const TravelCard := preload("res://habitats/travel/SanbitTravelCard.gd")
var trip_earned := false

func _init() -> void:
	card.free()
	card=TravelCard.new()

func _ready():
	_points_requested=false
	_protected_tackle_requested=false
	_shop_owner=Callable()
	save_path=""
	aquarium_save_path=""
	_shop_profile_dir=""
	super._ready()

func _game_records_allowed() -> bool:
	return false

func configure_shop_profile(_owner_check: Callable, _profile_dir: String = "user://") -> bool:
	return false

func _can_open_shop() -> bool:
	return false

func menu(next,capture_click=false):
	if next in ["shop","tank","bag","book"]:
		return
	super.menu(next,capture_click)
	if next in ["intro","pause"]:
		hint.text="클릭 또는 Enter로 시작 · WASD로 걷기 · 마우스로 둘러보기\n산빛에서 먼저 한 마리를 낚아 방생하세요. 관리소 밖 출조 표지에서 E를 눌렀다 떼면 물굽이로 갑니다.\n이 출조에서는 두 낚시터 모두 기록·포인트·사진을 남기지 않습니다."

func present():
	menu("result")
	card.open(false)

func decide(place):
	if (place!="release" or screen!="result" or pending.is_empty()
		or f.state.get("result","")!="caught" or not is_instance_valid(landing.specimen)):
		return
	var water_at: Vector3=f.target.lerp(p.position,0.65)
	if not water_at.is_finite() or w.height(water_at.x,water_at.z)>=-0.30:
		card.note="물 쪽 방생 위치를 확인할 수 없어요."
		card.queue_redraw()
		return
	_finish_catch("release","기록 없이 산빛 저수지로 돌려보냈어요.")
	trip_earned=screen=="release"
