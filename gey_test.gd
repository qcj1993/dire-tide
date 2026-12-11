extends Node2D
## 糖泉单体验收：干净背景 + 四个不同阶段的泉，直接看视觉层到底画了什么

var _arena: Arena


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.14, 0.12)
	bg.size = Vector2(1280, 720)
	add_child(bg)
	_arena = Arena.new()
	_arena.active = false
	add_child(_arena)
	_arena.gush(Vector2(640, 380))
	print("[GEYTEST] ready")


func _process(_d: float) -> void:
	pass
