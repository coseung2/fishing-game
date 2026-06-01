class_name FishingSpotData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var habitat: String = ""
@export var position: Vector2 = Vector2.ZERO
@export var dock_rect: Rect2 = Rect2()
@export var depth_near: float = 0.0
@export var depth_mid: float = 0.0
@export var depth_far: float = 0.0
@export var max_cast: float = 0.0
@export var turbidity: float = 1.0
