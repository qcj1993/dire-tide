extends Node2D
## 程序化动作验收：三个单位分别向右跑、向左跑、原地挥砍。
## 静态截图看不出动作，但能看出"身体有没有被变形"——倾斜、压缩、甩动都留在画面上。

var _walker_r: Unit
var _walker_l: Unit
var _swinger: Unit
var _t := 0.0


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.11, 0.10)
	bg.size = Vector2(1280, 720)
	add_child(bg)

	_walker_r = Unit.new()
	_walker_r.setup("hero", 0)
	add_child(_walker_r)
	_walker_r.position = Vector2(260, 420)

	_walker_l = Unit.new()
	_walker_l.setup("creep", 1)
	add_child(_walker_l)
	_walker_l.position = Vector2(1020, 420)

	_swinger = Unit.new()
	_swinger.setup("boss", 1)
	add_child(_swinger)
	_swinger.position = Vector2(640, 470)
	print("[ANIMTEST] ready")


func _process(delta: float) -> void:
	_t += delta
	# 来回走：到边界就掉头，方向翻转才能看出 flip + 倾斜是不是一致的
	_walker_r.position.x += 230.0 * delta * (1.0 if fmod(_t, 4.0) < 2.0 else -1.0)
	_walker_l.position.x -= 230.0 * delta * (1.0 if fmod(_t, 4.0) < 2.0 else -1.0)
	# 每 1.2 秒挥一次
	if int(_t / 1.2) != int((_t - delta) / 1.2):
		_swinger.swing(1.0)
