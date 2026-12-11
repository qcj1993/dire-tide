class_name Telegraph
extends Node2D
## Boss 前摇预警圈 —— 手游可读性的命门。
##
## 玩家看不到"Boss 要放技能"，这个技能就等于白设计。
## 所以前摇必须给：范围（多大）+ 进度（还有多久）+ 类型（往哪躲）。
##
## 画法：贴地压扁的椭圆（SQ=0.55，跟 SkillFx 一致），
## 外圈虚线红环 + 内部按进度填充的扇形 + 结束瞬间的白色闪。
## 走 z_index 5：在单位下面（人站在圈上），但要在地面之上。

const SQ := 0.55
const Z := 5

var _radius := 100.0
var _dur := 0.8
var _t := 0.0
var _kind := "slam"
var _done := false
var _dir := Vector2.RIGHT      # 冲锋预警的箭头朝向：必须指着英雄，不能永远朝右
var _tint := Color(1.0, 0.32, 0.18)   # 预警主色：Boss 是血红，糖泉是糖橙

const C_WARN := Color(1.0, 0.32, 0.18)


static func warn(parent: Node, pos: Vector2, radius: float, dur: float,
		kind: String = "slam", dir: Vector2 = Vector2.RIGHT,
		tint: Color = Color(1.0, 0.32, 0.18)) -> Node2D:
	var n := Telegraph.new()
	n._radius = radius
	n._dur = maxf(dur, 0.05)
	n._kind = kind
	n._tint = tint
	if dir.length() > 0.01:
		n._dir = dir.normalized()
	n.z_index = Z
	parent.add_child(n)
	n.global_position = pos
	return n


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t >= _dur and not _done:
		_done = true
		# 落地闪一下再收，让"这一下砸到了"有落点
		var t := create_tween()
		t.tween_interval(0.10)
		t.tween_property(self, "modulate:a", 0.0, 0.18)
		t.tween_callback(queue_free)
		return
	if _t >= _dur + 0.30:
		queue_free()


func _draw() -> void:
	var k := clampf(_t / _dur, 0.0, 1.0)
	var r := _radius
	var fire := _t >= _dur
	var col := Color(1, 0.92, 0.82) if fire else _tint

	# 内填充：一圈从中心涨到边界的实心椭圆。
	# 以前是"从中心扫一个扇形"（pts 从 ZERO 起、角度只扫到 TAU*k），
	# 那个扇形在屏幕上带着两条直边，看起来像一块被切坏的饼，还不如不画。
	if not fire and k > 0.02:
		var seg := 40
		var rr := r * k
		var pts := PackedVector2Array()
		for i in range(seg + 1):
			var a := TAU * float(i) / float(seg)
			pts.append(Vector2(cos(a) * rr, sin(a) * rr * SQ))
		draw_colored_polygon(pts, Color(_tint.r, _tint.g, _tint.b, 0.26))
		# 前沿亮边：涨到哪儿得有一条线，否则玩家读不出"还有多快"
		var fr := PackedVector2Array()
		for i in range(seg + 1):
			var a2 := TAU * float(i) / float(seg)
			fr.append(Vector2(cos(a2) * rr, sin(a2) * rr * SQ))
		draw_polyline(fr, Color(_tint.r, _tint.g, _tint.b, 0.55), 2.0, true)

	# 外圈虚线：虚线比实线"更像个提示"，不会跟技能特效抢
	var dashes := 48
	for i in dashes:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(dashes)
		var a1 := TAU * float(i + 1) / float(dashes)
		draw_line(Vector2(cos(a0) * r, sin(a0) * r * SQ),
			Vector2(cos(a1) * r, sin(a1) * r * SQ), col, 2.2, true)

	# 内圈细线：给范围一个"实体"边界
	# draw_arc 只能画正圆：地面是压扁透视的，必须自己按 SQ 铺点
	var ring := PackedVector2Array()
	for i in range(65):
		var a3 := TAU * float(i) / 64.0
		ring.append(Vector2(cos(a3) * r * 0.965, sin(a3) * r * 0.965 * SQ))
	draw_polyline(ring, Color(col.r, col.g, col.b, 0.30), 1.0, true)

	# 中心十字：告诉玩家"落点在这里"
	if fire:
		draw_line(Vector2(-16, 0), Vector2(16, 0), col, 2.0, true)
		draw_line(Vector2(0, -16 * SQ), Vector2(0, 16 * SQ), col, 2.0, true)
	else:
		# 冲撞型：给一条朝英雄方向的长箭头
		if _kind == "charge":
			var d := _dir
			var perp := Vector2(-d.y, d.x)
			var tip := d * r * 1.16
			var tone := Color(col.r, col.g, col.b, 0.55)
			draw_line(Vector2.ZERO, tip, tone, 3.0, true)
			draw_colored_polygon(PackedVector2Array([
				tip + d * 14.0, tip - d * 8.0 + perp * 10.0, tip - d * 8.0 - perp * 10.0,
			]), tone)
