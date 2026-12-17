extends "res://Lake.gd"
## Separate, explicitly launched offline outing. The stock default scene is
## untouched and this scene does not open legacy records, Points, or a wallet.
const Reach := preload("res://habitats/solgae/SolgaeReach.gd")
const LocalAngler := preload("res://habitats/solgae/SolgaeAngling.gd")
const LocalReleaseCard := preload("res://habitats/solgae/SolgaeReleaseCard.gd")

func _init() -> void:
	# The base constructor creates these detached nodes before adding a world.
	w.sun.free()
	w.mirror.free()
	w.reflection.free()
	w.free()
	f.free()
	card.free()
	w=Reach.new()
	f=LocalAngler.new()
	card=LocalReleaseCard.new()

func _ready():
	if OS.has_feature("web"):
		# Never invoke a protected or ordinary Web save-profile bridge here.
		for node: Node in [w.sun,w.mirror,w.reflection,p.eye,p.lamp,gear.rod,gear.bob,gear.tip,gear.line,landing.net]:
			node.free()
		_stop_unconfirmed_web_boot()
		# Keep the base blocked UI if its child layout changes.
		if ui.get_child_count()==1:
			var warning := ui.get_child(0) as Label
			if warning!=null:
				warning.text="솔개 물굽이는 현재 PC에서 따로 실행하는 출조입니다."
		return
	_points_requested=false
	_protected_tackle_requested=false
	_shop_owner=Callable()
	save_path=""
	aquarium_save_path=""
	_shop_profile_dir=""
	super._ready()
	_reset_to_trail()

func _game_records_allowed() -> bool:
	return false

func configure_shop_profile(_owner_check: Callable, _profile_dir: String = "user://") -> bool:
	return false

func _can_open_shop() -> bool:
	return false

func _reset_to_trail() -> void:
	p.position=Reach.SPAWN
	p.rotation=Vector3.ZERO
	p.velocity=Vector3.ZERO
	p.eye.rotation=Vector3(-0.11,0.0,0.0)

func menu(next,capture_click=false):
	if next in ["tank","bag","book","shop"]:
		return
	super.menu(next,capture_click)
	if next in ["intro","pause"]:
		title.text="솔개 물굽이" if next=="intro" else "물굽이에서 잠시 쉬기"
		status.text="별도 출조  /  솔개 물굽이"
		hint.text="클릭 또는 Enter로 시작 · WASD로 표지판을 지나 밝은 띠까지 걸어가세요.\n물굽이 정면에서 좌클릭으로 투척 · 입질 뒤 당기거나 감기\nR 산책로 입구 · 지금은 기록·포인트 없이 방생하는 별도 출조"

func present():
	# Use the original visible Landing specimen and a release-only card.
	menu("result")
	card.open(false)

func decide(place):
	if place!="release" or screen!="result" or pending.is_empty():
		return
	var target: Vector3=f.target.lerp(p.position,0.65)
	if not target.is_finite() or Reach.land_height(Vector2(target.x,target.z))>=-0.30:
		card.note="물 쪽 방생 위치를 확인할 수 없어요."
		card.queue_redraw()
		return
	_finish_catch("release","기록 없이 물굽이로 돌려보냈어요.")

func _input(e):
	if screen=="play" and e is InputEventKey and e.physical_keycode in [KEY_R,KEY_B,KEY_N]:
		if e.pressed and not e.echo and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
			if not _poll_pointer():
				return
			if e.physical_keycode==KEY_R:
				_reset_hand()
				f.cancel()
				_reset_to_trail()
			elif f.phase=="idle" and not pointer.down and not _right_down:
				if e.physical_keycode==KEY_N: f.minnow_equipped=not f.minnow_equipped
				elif f.minnow_equipped: f.minnow_equipped=false
				else: f.bait=1-f.bait
				if f.minnow_equipped: notify("작은 물고기 미끼 · 여기서는 메기 비중이 높아요")
				elif f.bait==1: notify("새우 미끼 · 이 물굽이의 잉어·메기·붕어")
				else: notify("지렁이 미끼 · 여기서는 잉어·붕어 비중이 높아요")
		get_viewport().set_input_as_handled()
		return
	super._input(e)
