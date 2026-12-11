extends Node2D
## 糖罐单体验收：把罐子单独摆出来，确认那些奇怪的形状到底是不是它自己画的
func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.12)
	bg.size = Vector2(1280, 720)
	add_child(bg)
	for i in range(4):
		var n := Node2D.new()
		n.set_script(load("res://scripts/vat_draw.gd"))
		n.position = Vector2(240 + i * 260, 400)
		n.set("fill", float(i) / 3.0)
		add_child(n)
	print("[VATTEST] ready")
