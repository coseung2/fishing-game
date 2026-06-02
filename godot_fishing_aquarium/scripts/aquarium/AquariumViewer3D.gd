extends Node3D
##
# AquariumViewer3D — 수족관 3D 뷰어 (Phase 0: 골격)
#
# Phase 0: 빈 Node3D. profile를 받아서 저장만 함.
# Phase 1+: tank collision, 장식물 MeshInstance, 조명 등이 여기에 추가됨.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")

var profile: AquariumDataScript.AquariumProfile = null


func set_profile(p: AquariumDataScript.AquariumProfile) -> void:
	profile = p
	# Phase 1+: 여기서 3D world 구성


func _ready() -> void:
	# Phase 0: 아무것도 안 함
	pass
