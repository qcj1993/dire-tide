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
var _urgent := false                  # Boss 狂暴：背景全赤红，预警提亮加粗才读得出来

const C_WARN := Color(1.0, 0.32, 0.18)


static func warn(parent: Node, pos: Vector2, radius: float, dur: float,
		kind: String = "slam", dir: Vector2 = Vector2.RIGHT,
		tint: Color = Color(1.0, 0.32, 0.18), urgent: bool = false) -> Node2D:
	var n := Telegraph.new()
	n._radius = radius
	n._dur = maxf(dur, 0.05)
	n._kind = kind
	n._tint = tint
	n._urgent = urgent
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
	# 狂暴档：主色再往高亮琥珀白提一档并加粗描边，
	# 红色火焰/血条底色上靠明度差把"要挨打的范围"顶出来。
	var bold := _urgent and not fire
	if bold:
		col = col.lerp(Color(1.0, 0.95, 0.74), 0.68)
	var pulse := 1.0
	if bold:
		pulse = 0.82 + 0.18 * sin(_t * 21.0)

	# 冲锋预警：除了脚下圆圈，再画一条"冲锋走廊"——长度到冲锋终止线，
	# 宽度就是实际命中宽度。以前只有圈里一根箭头，玩家不知道它会冲多远；
	# 现在走廊边线和流动的箭头把"往哪躲、躲多远"一次说清。
	if _kind == "charge":
		_draw_charge_lane(col, fire, k, bold, pulse)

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
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.34 if bold else 0.26))
		# 前沿亮边：涨到哪儿得有一条线，否则玩家读不出"还有多快"
		var fr := PackedVector2Array()
		for i in range(seg + 1):
			var a2 := TAU * float(i) / float(seg)
			fr.append(Vector2(cos(a2) * rr, sin(a2) * rr * SQ))
		draw_polyline(fr, Color(col.r, col.g, col.b, (0.86 if bold else 0.55) * pulse),
			3.0 if bold else 2.0, true)

	# 外圈虚线：虚线比实线"更像个提示"，不会跟技能特效抢
	var dashes := 48
	for i in dashes:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(dashes)
		var a1 := TAU * float(i + 1) / float(dashes)
		draw_line(Vector2(cos(a0) * r, sin(a0) * r * SQ),
			Vector2(cos(a1) * r, sin(a1) * r * SQ), col,
			(3.6 if bold else 2.2) * pulse, true)

	# 内圈细线：给范围一个"实体"边界
	# draw_arc 只能画正圆：地面是压扁透视的，必须自己按 SQ 铺点
	var ring := PackedVector2Array()
	for i in range(65):
		var a3 := TAU * float(i) / 64.0
		ring.append(Vector2(cos(a3) * r * 0.965, sin(a3) * r * 0.965 * SQ))
	draw_polyline(ring, Color(col.r, col.g, col.b, 0.68 if bold else 0.30),
		1.8 if bold else 1.0, true)

	# 狂暴档：最外层加一圈宽软光边，把高亮虚线从红底里托出来
	if bold:
		var halo := PackedVector2Array()
		for i in range(65):
			var a4 := TAU * float(i) / 64.0
			halo.append(Vector2(cos(a4) * r * 1.03, sin(a4) * r * 1.03 * SQ))
		draw_polyline(halo, Color(col.r, col.g, col.b, 0.22 * pulse), 9.0, true)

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
			var tone := Color(col.r, col.g, col.b, (0.86 if bold else 0.55) * pulse)
			draw_line(Vector2.ZERO, tip, tone, 4.4 if bold else 3.0, true)
			draw_colored_polygon(PackedVector2Array([
				tip + d * 14.0, tip - d * 8.0 + perp * 10.0, tip - d * 8.0 - perp * 10.0,
			]), tone)


## 冲锋走廊：一条从 Boss 身前延伸到冲锋终止线的带状区域。
## 轮廓是虚线 + 两侧亮边，内部填充随前摇进度加深，箭头沿冲锋方向流动。
func _draw_charge_lane(col: Color, fire: bool, k: float, bold: bool = false,
		pulse: float = 1.0) -> void:
	var d := _dir
	if d.length() < 0.01:
		return
	d = d.normalized()
	var perp := Vector2(-d.y, d.x)
	var hw := BossAI.CHARGE_HIT_R + 4.0        # 命中半径 72，外扩 4px 让边线不压住判定
	var l0 := 34.0
	var l1 := BossAI.CHARGE_DIST + 10.0
	var a0 := d * l0 - perp * hw
	var a1 := d * l1 - perp * hw
	var b1 := d * l1 + perp * hw
	var b0 := d * l0 + perp * hw

	# 内部填充：前摇进度越接近满，走廊内越亮（狂暴档再提一档）
	var fill_a := 0.20 if fire else (0.055 + 0.10 * k)
	if bold:
		fill_a = (0.11 + 0.14 * k) * (0.85 + 0.15 * pulse)
	draw_colored_polygon(PackedVector2Array([a0, a1, b1, b0]),
		Color(col.r, col.g, col.b, fill_a))

	# 两侧边线：虚线，提示"这也是会被撞到的范围"
	var dash := 26.0
	var gap := 15.0
	var side_w := 3.6 if bold else 2.4
	var side_a := 0.90 if bold else 0.62
	for side in [-1.0, 1.0]:
		var off: Vector2 = perp * hw * side
		var s := l0
		while s < l1:
			var e := minf(s + dash, l1)
			draw_line(d * s + off, d * e + off,
				Color(col.r, col.g, col.b, side_a if not fire else 0.9), side_w * pulse, true)
			s += dash + gap

	# 终端线：冲锋最远到达的位置，超出这条线就安全
	draw_line(d * l1 - perp * hw, d * l1 + perp * hw,
		Color(col.r, col.g, col.b, 0.90 if bold else 0.85), 4.2 if bold else 3.0, true)

	# 流动箭头：沿冲锋方向往前推，读出"从哪来、往哪去"
	var chev_n := 5
	var phase := clampf(_t / _dur, 0.0, 1.0) if not fire else 1.0
	for i in range(chev_n):
		var u := fposmod(phase * 0.9 + float(i) / float(chev_n), 1.0)
		var c := d * lerpf(l0 + 24.0, l1 - 26.0, u)
		var a := 0.62 * (1.0 - u * 0.55) * (0.45 + 0.55 * k)
		if fire:
			a = 0.85
		elif bold:
			a = minf(1.0, a * 1.45 * pulse)
		var back := c - d * 16.0
		var pts := PackedVector2Array([back + perp * 20.0, c, back - perp * 20.0])
		draw_polyline(pts, Color(col.r, col.g, col.b, a), 4.6 if bold else 3.2, true)
