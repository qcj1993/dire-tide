class_name DmgText
extends Node2D
## 飘伤害字。命中反馈链的最后一环：闪白 → 击退 → 飘字。
##
## 为什么不用 Label：Label 要建 theme、要尺寸、每帧改 position 还会触发重排。
## 一个 Node2D + draw_string 最轻，也不会有布局抖动。

const LIFE := 0.72
const RISE := 42.0

var _amount := 0
var _crit := false
var _t := 0.0
var _drift := 0.0
var _color := Color(1.0, 0.88, 0.62)


static func pop(parent: Node, pos: Vector2, amount: int, crit: bool = false,
		tint: Color = Color(0, 0, 0, 0)) -> Node2D:
	var n := DmgText.new()
	n._amount = amount
	n._crit = crit
	n._drift = randf_range(-14.0, 14.0)
	if tint.a > 0.0:
		n._color = tint
	n.z_index = 120
	parent.add_child(n)
	n.global_position = pos
	return n


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	position.y -= RISE * delta
	position.x += _drift * delta * 0.35
	queue_redraw()


func _draw() -> void:
	var k := _t / LIFE
	# 前 18% 上浮冲一下（有弹性的字才不会像浮标）
	var pop := 1.0 + 0.32 * maxf(0.0, 0.18 - k) / 0.18
	var a := 1.0
	if k > 0.55:
		a = 1.0 - (k - 0.55) / 0.45
	# 原来 22/17 再乘 1.55 的弹跳，数字能长到 34px——主角才 118px 高，
	# 一整片 96、96、26 直接把角色埋了。缩到 18/14，弹跳也收一半。
	var size := int((18.0 if _crit else 14.0) * pop)
	var col := _color
	if _crit:
		col = Color(1.0, 0.72, 0.30)
	col.a = clampf(a, 0.0, 1.0)
	var f := ThemeDB.fallback_font
	var txt := str(_amount)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# 描边：暗场里必须有，否则数字糊在背景上
	var shadow := Color(0.02, 0.01, 0.01, col.a * 0.9)
	draw_string(f, Vector2(-w * 0.5 + 1.6, 1.6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(f, Vector2(-w * 0.5 - 1.6, 1.6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(f, Vector2(-w * 0.5, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
