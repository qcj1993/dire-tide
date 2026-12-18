class_name AttackFx
extends Node2D
## 普攻演出 —— 每种英雄一套"出手动作 + 弹道 + 命中"的程序化反馈。
##
## 与 SkillFx 的分工：
##   - 技能是大范围、有前摇圈、低频（6~10s）；
##   - 普攻是高频（每秒 2~3 次）的小演法，必须短促：整段 ≤ 0.3s，不刷屏。
## 但短不等于省：没有"收势 → 甩出"和命中回响，高频普攻就只剩血条在掉。
##
## 三个英雄三种形状（和弹道 kind 一一对应）：
##   star    芙蕾 / 糖霜女巫  —— 十字星芒 + 粉白弧光，轻快
##   cleaver 布蕾 / 焦糖骑士  —— 宽厚月牙挥砍 + 大型闪光，势大力沉
##   dart    慕斯 / 太妃游侠  —— 双线快斩 + 细长寒光，迅捷
##
## 底层复用 SkillFx 的软光、环纹、渐变弧，保证和技能特效是同一套质感。
## 所有节点都靠 tween 定时 queue_free；不挂 process，不留常驻状态。

const SQ_GROUND := 0.55
const Z_SPARK := 62


## 四芒星闪光：普攻"星"系的识别符号（一个十字星转着放大消失）。
class StarFlash extends Node2D:
	var col: Color = Color.WHITE
	var arm: float = 22.0
	var thick: float = 2.4

	func _draw() -> void:
		for k in 2:
			var a := float(k) * PI * 0.5
			var u := Vector2(cos(a), sin(a))
			draw_line(-u * arm, u * arm, col, thick, true)
		draw_circle(Vector2.ZERO, thick * 1.5, col.lightened(0.45))


# ---------------------------------------------------------------- 小工具
static func _hot(c: Color) -> Color:
	return c.lightened(0.42)


static func _flash(parent: Node, pos: Vector2, color: Color, size: float,
		dur: float, grow: float = 1.8, peak: float = 0.62) -> void:
	# 起手的瞬间亮核：从 0.6 倍撑到 grow 倍，快速淡出
	var g := SkillFx._glow(parent, pos, Color(color.r, color.g, color.b, 0.0), size, 0.9)
	var base := g.scale
	g.scale = base * 0.6
	var t := g.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(g, "modulate:a", peak, 0.03)
	t.tween_property(g, "scale", base * grow, dur)
	t.chain().tween_property(g, "modulate:a", 0.0, dur * 0.7)
	t.chain().tween_callback(g.queue_free)


static func _pulse_ring(parent: Node, pos: Vector2, color: Color, radius: float,
		dur: float = 0.22, peak: float = 0.8, squash: float = 0.9, z: int = 60) -> void:
	var r := SkillFx._ring(parent, pos, color, radius, squash, z)
	var full := r.scale
	r.scale = full * 0.28
	r.modulate.a = 0.0
	var t := r.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(r, "scale", full, dur)
	t.tween_property(r, "modulate:a", peak, 0.035)
	t.chain().tween_property(r, "modulate:a", 0.0, dur * 0.75)
	t.chain().tween_callback(r.queue_free)


static func _slash(parent: Node, pos: Vector2, dir: Vector2, color: Color,
		radius: float, span: float, width: float, dur: float = 0.18,
		from_rot: float = -0.40, to_rot: float = 0.24, tilt: float = 0.28) -> Line2D:
	# 弧形刀光：起手偏后、出手扫到前方，同时从小扩到满
	var l := SkillFx._arc(parent, pos, dir.rotated(-tilt), color, radius, span, width, 0.95)
	var full := l.scale
	l.scale = full * 0.55
	l.rotation = from_rot
	l.modulate.a = 0.0
	var t := l.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.95, 0.03)
	t.tween_property(l, "rotation", to_rot, dur)
	t.tween_property(l, "scale", full * 1.12, dur)
	t.chain().tween_property(l, "modulate:a", 0.0, 0.11)
	t.chain().tween_callback(l.queue_free)
	return l


static func _cross(parent: Node, pos: Vector2, color: Color, arm: float,
		thick: float, dur: float = 0.22, rot: float = 0.0) -> void:
	var c := StarFlash.new()
	c.col = color
	c.arm = arm
	c.thick = thick
	c.top_level = true
	c.z_index = Z_SPARK
	parent.add_child(c)
	c.global_position = pos
	c.rotation = rot
	c.scale = Vector2(0.45, 0.45)
	var t := c.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2(1.35, 1.35), dur)
	t.tween_property(c, "rotation", rot + 0.55, dur)
	t.tween_property(c, "modulate:a", 0.0, dur)
	t.chain().tween_callback(c.queue_free)


static func _charge(parent: Node, pos: Vector2, color: Color, dur: float,
		radius: float) -> void:
	# 收势光：由大往小收紧，最后一下爆开 —— 对应单位 swing() 的后拉阶段
	var g := SkillFx._glow(parent, pos, Color(color.r, color.g, color.b, 0.0), radius * 1.6, 1.0)
	var base := g.scale
	g.scale = base * 1.25
	var t := g.create_tween()
	t.set_parallel(true)
	t.tween_property(g, "modulate:a", 0.62, dur * 0.55)
	t.tween_property(g, "scale", base * 0.5, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_property(g, "modulate:a", 0.0, 0.05)
	t.chain().tween_callback(g.queue_free)


# ---------------------------------------------------------------- 出手
## 由 game.gd::_fire 调用：弹道已经生成，这里补"人身上的动作痕迹"。
## info = {"kind": "star|cleaver|dart", "color": Color, "glow": Color}
static func shot(parent: Node, pos: Vector2, dir: Vector2, hero_id: String,
		info: Dictionary) -> void:
	# 同屏特效过载时，高频普攻只保留弹道本体（逻辑层已在飞），装饰层让位给技能/Boss
	if Fx.drop():
		return
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	dir = dir.normalized()
	var col: Color = info.get("color", Color(1.0, 0.76, 0.36))
	var kind: String = String(info.get("kind", "star"))
	match kind:
		"cleaver":
			_charge(parent, pos, col, 0.07, 13.0)
			SkillFx._after(parent, 0.07, func() -> void:
				_release_cleaver(parent, pos + dir * 16.0, dir, col))
		"dart":
			_charge(parent, pos, col, 0.045, 7.0)
			SkillFx._after(parent, 0.045, func() -> void:
				_release_dart(parent, pos + dir * 12.0, dir, col))
		_:
			_charge(parent, pos, col, 0.06, 9.0)
			SkillFx._after(parent, 0.06, func() -> void:
				_release_star(parent, pos + dir * 13.0, dir, col))


static func _release_star(parent: Node, pos: Vector2, dir: Vector2, col: Color) -> void:
	if Fx.drop():
		return
	var hot := _hot(col)
	_flash(parent, pos, hot, 62.0, 0.16, 1.6, 0.55)
	_slash(parent, pos, dir, hot, 42.0, 1.35, 3.4, 0.15, -0.32, 0.24, 0.26)
	_cross(parent, pos + dir * 10.0, hot, 20.0, 2.3, 0.20, 0.0)
	_cross(parent, pos + dir * 4.0, col, 11.0, 1.5, 0.25, PI * 0.25)
	Fx.spark(parent, pos + dir * 8.0, dir, col)


static func _release_cleaver(parent: Node, pos: Vector2, dir: Vector2, col: Color) -> void:
	if Fx.drop():
		return
	var hot := _hot(col)
	_flash(parent, pos + dir * 8.0, hot, 116.0, 0.22, 1.9, 0.68)
	# 主刀光：宽、长、扫过大半圈
	_slash(parent, pos, dir, hot, 64.0, 2.05, 11.0, 0.24, -0.55, 0.30, 0.34)
	# 残像：晚 0.035s 跟出，细一圈、暗一点，读作重刃拖出的尾迹
	SkillFx._after(parent, 0.035, func() -> void:
		_slash(parent, pos + dir * 6.0, dir, col.darkened(0.10),
			56.0, 1.85, 6.0, 0.24, -0.42, 0.36, 0.34))
	_pulse_ring(parent, pos + dir * 12.0, hot, 44.0, 0.22, 0.55, 0.85, 56)
	_cross(parent, pos + dir * 14.0, hot, 26.0, 3.0, 0.22, 0.15)
	Fx.spark(parent, pos + dir * 12.0, dir, col)
	Fx.burst(parent, pos + dir * 10.0, col, 6, 170.0)


static func _release_dart(parent: Node, pos: Vector2, dir: Vector2, col: Color) -> void:
	if Fx.drop():
		return
	var hot := _hot(col)
	_flash(parent, pos + dir * 8.0, hot, 46.0, 0.13, 1.5, 0.48)
	# 双线快斩：两条细弧一前一后交叉掠过
	_slash(parent, pos, dir, hot, 40.0, 1.15, 3.0, 0.13, -0.26, 0.14, 0.10)
	SkillFx._after(parent, 0.022, func() -> void:
		_slash(parent, pos + dir * 4.0, dir, col,
			32.0, 0.95, 2.2, 0.15, 0.50, 0.04, -0.16))
	_cross(parent, pos + dir * 12.0, hot, 13.0, 1.5, 0.14, 0.6)
	Fx.spark(parent, pos + dir * 8.0, dir, col)


# ---------------------------------------------------------------- 命中
## 由 game.gd::_on_hit 调用：弹道落到目标身上时的回响。
static func impact(parent: Node, pos: Vector2, dir: Vector2, info: Dictionary) -> void:
	if Fx.drop():
		return
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	dir = dir.normalized()
	var col: Color = info.get("color", Color(1.0, 0.76, 0.36))
	var kind: String = String(info.get("kind", "star"))
	var hot := _hot(col)
	match kind:
		"cleaver":
			_flash(parent, pos, hot, 82.0, 0.18, 1.65, 0.60)
			_pulse_ring(parent, pos, hot, 46.0, 0.24, 0.85, 0.9, 60)
			_pulse_ring(parent, pos, col, 26.0, 0.17, 0.62, 0.9, 60)
			_cross(parent, pos, hot, 24.0, 2.8, 0.20, 0.2)
			Fx.spark(parent, pos, dir, col)
			Fx.burst(parent, pos, col, 14, 250.0)
		"dart":
			_flash(parent, pos, hot, 50.0, 0.12, 1.5, 0.52)
			_pulse_ring(parent, pos, hot, 26.0, 0.16, 0.72, 0.9, 60)
			_cross(parent, pos, hot, 14.0, 1.6, 0.14, 0.5)
			Fx.burst(parent, pos, col, 8, 215.0)
		_:
			_flash(parent, pos, hot, 58.0, 0.14, 1.6, 0.56)
			_pulse_ring(parent, pos, hot, 32.0, 0.20, 0.76, 0.9, 60)
			_cross(parent, pos, hot, 18.0, 2.0, 0.18, 0.25)
			Fx.spark(parent, pos, dir, col)
			Fx.burst(parent, pos, col, 8, 195.0)
