class_name SkillFx
extends Node2D
## 技能特效 —— 全程序化，无贴图依赖。
##
## 【三段节奏】这是这一版最重要的改动：以前"前摇"和"爆发"是同一帧起来的，
## 看起来只是闪了一下。现在 cast() 只负责起势，真正的爆发延迟 0.16~0.20s，
## 由 _after() 的定序器触发。手感差别是"啪一下"和"憋一下再炸"。
##
## 【地面透视】所有贴地特效统一竖向压扁 SQ=0.55。正圆在 y_sort 的斜视角里
## 读起来像"屏幕上的圆"，压扁之后才像"躺在地上的环"。
##
## 底层件三件：
##   _glow : 径向软光斑（ADD 混合）—— 所有"亮"
##   _ring : 软环纹理缩放扩散     —— 所有"冲击波"
##   _arc  : 带渐变弧线           —— 所有"方向性"
## 每个节点都有明确的释放时机，不留常驻节点。

static var _tex_dot: Texture2D = null
static var _tex_ring: Texture2D = null
static var _mat_add: CanvasItemMaterial = null

const DOT_PX := 96.0
const RING_PX := 128.0
const RING_AT := 0.78
const SQ := 0.55          # 贴地压扁系数
const Z := 62


# ---------------------------------------------------------------- 纹理/材质
static func _dot_tex() -> Texture2D:
	if _tex_dot != null:
		return _tex_dot
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.26, 0.58, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.55),
		Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.0),
	])
	var t := GradientTexture2D.new()
	t.width = 96
	t.height = 96
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.995, 0.5)
	t.gradient = g
	_tex_dot = t
	return _tex_dot


static func _ring_tex() -> Texture2D:
	if _tex_ring != null:
		return _tex_ring
	# 环带要"窄而利"。上一版带宽从 0.50 铺到 1.0，放大 3 倍后变成一圈 60px 的霓虹光晕，
	# 像 LED 灯管不像冲击波。现在亮芯只占 0.735~0.825，外圈迅速掉到 0：
	# 远看是一条锋利的环线，近看带一点辉光。
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.735, RING_AT, 0.825, 0.90, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 0.26), Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0),
	])
	var t := GradientTexture2D.new()
	t.width = 128
	t.height = 128
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.995, 0.5)
	t.gradient = g
	_tex_ring = t
	return _tex_ring


static func _add_mat() -> CanvasItemMaterial:
	if _mat_add == null:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_mat_add = m
	return _mat_add


# ---------------------------------------------------------------- 底层件
static func _glow(parent: Node, pos: Vector2, color: Color, size: float,
		squash: float = 1.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _dot_tex()
	s.material = _add_mat()
	s.top_level = true
	s.z_index = Z
	s.scale = Vector2(size / DOT_PX, size / DOT_PX * squash)
	s.modulate = color
	parent.add_child(s)
	s.global_position = pos
	return s


static func _ring(parent: Node, pos: Vector2, color: Color, radius: float,
		squash: float = SQ) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _ring_tex()
	s.material = _add_mat()
	s.top_level = true
	s.z_index = Z
	var k := radius / (RING_PX * 0.5 * RING_AT)
	s.scale = Vector2(k, k * squash)
	s.modulate = color
	parent.add_child(s)
	s.global_position = pos
	return s


static func _arc(parent: Node, pos: Vector2, dir: Vector2, color: Color,
		radius: float, span: float, width: float, squash: float = SQ) -> Line2D:
	var l := Line2D.new()
	l.material = _add_mat()
	l.top_level = true
	l.z_index = Z
	l.width = width
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.16, 0.5, 0.84, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.90), Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.90), Color(1, 1, 1, 0.0),
	])
	l.gradient = g
	var base := dir.angle()
	var pts := PackedVector2Array()
	var steps := 22
	for i in range(steps + 1):
		var a := base - span * 0.5 + span * float(i) / float(steps)
		pts.append(Vector2(cos(a) * radius, sin(a) * radius * squash))
	l.points = pts
	l.modulate = color
	parent.add_child(l)
	l.global_position = pos
	return l


static func _after(parent: Node, delay: float, fn: Callable) -> void:
	# 定序器：延迟到点再真正爆发。delay 就是"前摇"的长度。
	var n := Node2D.new()
	parent.add_child(n)
	var t := n.create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_callback(fn)
	t.tween_interval(0.05)
	t.tween_callback(n.queue_free)


static func _haze(parent: Node, p: Vector2, color: Color, size: float,
		peak: float, dur: float) -> void:
	# 撞击霾：环里那一片"空气被搅动"的暖光。没有它，冲击波就只是一圈灯管。
	var h := _glow(parent, p, Color(color.r, color.g, color.b, 0.0), size, SQ)
	var base := h.scale
	h.scale = base * 0.55
	var t := h.create_tween()
	t.set_parallel(true)
	t.tween_property(h, "modulate:a", peak, dur * 0.25)
	t.tween_property(h, "scale", base, dur * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.chain().tween_property(h, "modulate:a", 0.0, dur)
	t.chain().tween_callback(h.queue_free)


static func _fade_out(n: CanvasItem, dur: float, free_after: bool = true) -> void:
	var t := n.create_tween()
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(n, "modulate:a", 0.0, dur)
	if free_after:
		t.tween_callback(n.queue_free)


# ---------------------------------------------------------------- 入口
static func cast(parent: Node, kind: String, origin: Vector2, dir: Vector2, color: Color) -> void:
	match kind:
		"nova":
			_cast_nova(parent, origin, color)
		"shield":
			_cast_shield(parent, origin, color)
		"stone":
			_cast_stone(parent, origin, color)


# ---------------------------------------------------------------- 通用前摇
static func _pre_charge(parent: Node, p: Vector2, color: Color, dur: float,
		hint_r: float) -> void:
	var hot := color.lightened(0.35)
	# 收势光核：起点大而虚 → 收缩变硬，蓄力感全靠这一下
	var core := _glow(parent, p + Vector2(0, -10), Color(hot.r, hot.g, hot.b, 0.0),
		hint_r * 0.30, 0.9)
	var base := core.scale
	core.scale = base * 1.30
	var t := core.create_tween()
	t.set_parallel(true)
	t.tween_property(core, "modulate:a", 0.50, dur * 0.6)
	t.tween_property(core, "scale", base * 0.58, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_property(core, "modulate:a", 0.0, 0.07)
	t.chain().tween_callback(core.queue_free)

	# 预示环：从外往里收，同时告诉玩家"范围有多大"（手游可读性的关键）
	var hint := _ring(parent, p, color, hint_r, SQ)
	var full := hint.scale
	hint.scale = full * 1.22
	hint.modulate.a = 0.0
	var ht := hint.create_tween()
	ht.set_parallel(true)
	ht.tween_property(hint, "modulate:a", 0.26, dur * 0.45)
	ht.tween_property(hint, "scale", full * 0.72, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ht.chain().tween_property(hint, "modulate:a", 0.0, 0.09)
	ht.chain().tween_callback(hint.queue_free)


static func _ring_wave(parent: Node, p: Vector2, color: Color, radius: float,
		dur: float, delay: float, peak_a: float = 0.9) -> void:
	var r := _ring(parent, p, color, radius, SQ)
	var full := r.scale
	r.scale = full * 0.10
	r.modulate.a = 0.0
	var t := r.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(r, "scale", full, dur)
	t.tween_property(r, "modulate:a", peak_a, 0.045)
	t.chain().tween_property(r, "modulate:a", 0.0, dur * 0.75)
	t.chain().tween_callback(r.queue_free)


# ---------------------------------------------------------------- 糖霜新星
static func _cast_nova(parent: Node, p: Vector2, color: Color) -> void:
	_pre_charge(parent, p, color, 0.20, 168.0)
	_after(parent, 0.20, func() -> void: _burst_nova(parent, p, color))


static func _burst_nova(parent: Node, p: Vector2, color: Color) -> void:
	var hot := color.lightened(0.30)
	var cold := color.darkened(0.20)

	# 白核：小、快、不过曝（以前纯白 204px 直接烧成一块白盘）
	# 第二版再收一次：核在角色胸口位置，叠上 haze 之后整个中心是纯白，
	# 主角当场消失。核的作用只是"点亮一瞬"，不是当灯泡用。
	var pop := _glow(parent, p + Vector2(0, -8), Color(1, 1, 1, 0.0), 20.0, 0.9)
	var ps := pop.scale
	var pt := pop.create_tween()
	pt.set_parallel(true)
	pt.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pt.tween_property(pop, "modulate:a", 0.26, 0.03)
	pt.tween_property(pop, "scale", ps * 1.70, 0.26)
	pt.chain().tween_property(pop, "modulate:a", 0.0, 0.12)
	pt.chain().tween_callback(pop.queue_free)

	# 双环错时外扩：贴地压扁，读作"从脚下炸开"
	_ring_wave(parent, p, hot, 168.0, 0.40, 0.0, 0.95)
	_haze(parent, p, color, 230.0, 0.10, 0.30)
	_ring_wave(parent, p, color, 116.0, 0.30, 0.05, 0.80)

	# 糖粒四散：糖霜炸开后溅出的糖砂，比碎冰更碎、更亮
	for i in range(18):
		var a := TAU * float(i) / 18.0 + randf_range(-0.12, 0.12)
		Fx.spark(parent, p, Vector2(cos(a), sin(a) * SQ) * randf_range(0.8, 1.3),
			cold.lightened(0.45))

	# 余韵：地面留一圈糖渍慢慢褪
	var scar := _ring(parent, p, Color(color.r, color.g, color.b, 0.0), 150.0, SQ)
	scar.scale *= 0.80
	var st := scar.create_tween()
	st.set_parallel(true)
	st.tween_property(scar, "modulate:a", 0.26, 0.07)
	st.tween_property(scar, "scale", scar.scale * 1.14, 0.55)
	st.chain().tween_property(scar, "modulate:a", 0.0, 0.45)
	st.chain().tween_callback(scar.queue_free)
	Fx.smoke(parent, p, cold, 30.0)


# ---------------------------------------------------------------- 糖玻璃护盾（球壳）
static func _cast_shield(parent: Node, p: Vector2, color: Color) -> void:
	_pre_charge(parent, p, color, 0.18, 96.0)
	_after(parent, 0.18, func() -> void: _burst_shield(parent, p, color))


static func _burst_shield(parent: Node, p: Vector2, color: Color) -> void:
	# 角色高 118px，罩子要"包住人"而不是"套在腰上"：
	# 球心抬到胸口（-56），裸球半径 74，这样上下都能盖住。
	# 球是正圆（球体从略高处看仍是圆），只有贴地那一圈才压扁。
	var c := p + Vector2(0, -56)
	var R := 74.0
	var glass := color.lightened(0.22)
	var deep := color.darkened(0.30)

	# 地面接触环：先把"罩子站在地上"这件事交代清楚
	var foot := _ring(parent, p, glass, 62.0, SQ)
	foot.modulate.a = 0.0
	var ft := foot.create_tween()
	ft.set_parallel(true)
	ft.tween_property(foot, "modulate:a", 0.85, 0.07)
	ft.chain().tween_property(foot, "modulate:a", 0.0, 0.40)
	ft.chain().tween_callback(foot.queue_free)

	# 球体体积感：一层低 alpha 的填充，让"里面"比"外面"亮，才有玻璃球的感觉
	var dome := _glow(parent, c, Color(deep.r, deep.g, deep.b, 0.0), R * 2.35, 1.0)
	var ds := dome.scale
	dome.scale = ds * 0.6
	var dt := dome.create_tween()
	dt.set_parallel(true)
	dt.tween_property(dome, "modulate:a", 0.42, 0.12)
	dt.tween_property(dome, "scale", ds, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	dt.chain().tween_interval(0.44)
	dt.chain().tween_property(dome, "modulate:a", 0.0, 0.24)
	dt.chain().tween_callback(dome.queue_free)

	# 壳：三层同心亮边（0.82 / 0.92 / 1.0），做出菲涅尔那味儿
	var radii := [0.82, 0.92, 1.0]
	var alphas := [0.26, 0.44, 0.92]
	for i in range(3):
		var sh := _ring(parent, c, glass, R * float(radii[i]), 1.0)
		var full := sh.scale
		sh.scale = full * 0.55
		sh.modulate.a = 0.0
		var st := sh.create_tween()
		st.set_parallel(true)
		st.tween_property(sh, "modulate:a", float(alphas[i]), 0.09)
		st.tween_property(sh, "scale", full, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		st.chain().set_parallel(true)
		st.tween_property(sh, "scale", full * 1.035, 0.46)
		st.tween_property(sh, "modulate:a", float(alphas[i]) * 0.84, 0.46)
		st.chain().set_parallel(true)
		st.tween_property(sh, "scale", full * 1.22, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		st.tween_property(sh, "modulate:a", 0.0, 0.20)
		st.chain().tween_callback(sh.queue_free)

	# 两道反向旋转的经纬弧：让壳"在运转"，而不是一块静止玻璃
	for k in range(2):
		var garc := _arc(parent, c, Vector2.RIGHT, glass, R * 0.97, 1.45, 2.6, 1.0)
		garc.modulate.a = 0.0
		garc.rotation = float(k) * PI
		var gt := garc.create_tween()
		gt.set_parallel(true)
		gt.tween_property(garc, "modulate:a", 0.50, 0.12)
		gt.tween_property(garc, "rotation",
			garc.rotation + (PI * 1.35 if k == 0 else -PI * 1.35), 0.62)
		gt.chain().set_parallel(true)
		gt.tween_property(garc, "modulate:a", 0.0, 0.22)
		gt.chain().tween_callback(garc.queue_free)

	# 左上高光：球没有高光就是个平面圆
	var spec := _glow(parent, c + Vector2(-24, -28), Color(1, 1, 1, 0.0), 46.0, 1.0)
	var spt := spec.create_tween()
	spt.set_parallel(true)
	spt.tween_property(spec, "modulate:a", 0.40, 0.10)
	spt.chain().tween_interval(0.42)
	spt.chain().tween_property(spec, "modulate:a", 0.0, 0.22)
	spt.chain().tween_callback(spec.queue_free)

	# 壳上巡游的高光点：绕圈的活物感（贴在球面上，所以横向半径大于纵向）
	var orbit := Node2D.new()
	parent.add_child(orbit)
	orbit.global_position = c
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var mote := _glow(orbit, Vector2(cos(a) * 66.0, sin(a) * 62.0), glass, 12.0)
		mote.modulate.a = 0.0
		var mt := mote.create_tween()
		mt.set_parallel(true)
		mt.tween_interval(0.08 + float(i) * 0.012)
		mt.tween_property(mote, "modulate:a", 0.80, 0.12)
		mt.chain().tween_interval(0.40)
		mt.chain().tween_property(mote, "modulate:a", 0.0, 0.22)
	# 注意：tween_interval() 返回的是 IntervalTweener，不能接着链 .tween_callback()
	var ot := orbit.create_tween()
	ot.tween_interval(1.4)
	ot.tween_callback(orbit.queue_free)

	# 余韵：储能衰减 → 崩成晶片
	_after(parent, 0.62, func() -> void:
		Fx.burst(parent, c, glass, 16, 300.0)
		for i in range(9):
			var a := TAU * float(i) / 9.0 + randf_range(-0.2, 0.2)
			var d := Vector2(cos(a), sin(a) * 0.74)
			var sliver := _glow(parent, c + d * 44.0, glass, 11.0)
			var sst := sliver.create_tween()
			sst.set_parallel(true)
			sst.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			sst.tween_property(sliver, "global_position", c + d * 122.0, 0.42)
			sst.tween_property(sliver, "modulate:a", 0.0, 0.42)
			sst.tween_property(sliver, "scale", sliver.scale * 0.35, 0.42)
			sst.chain().tween_callback(sliver.queue_free)
	)


# ---------------------------------------------------------------- 焦糖陨石（砸落）
static func _cast_stone(parent: Node, p: Vector2, color: Color) -> void:
	_pre_charge(parent, p, color, 0.20, 124.0)
	_after(parent, 0.20, func() -> void: _burst_stone(parent, p, color))


static func _burst_stone(parent: Node, p: Vector2, color: Color) -> void:
	var rock := color.darkened(0.30)
	var hot := color.lightened(0.35)

	# 白闪：暖白、小、快，不能烧成白盘
	var flash := _glow(parent, p + Vector2(0, -6), Color(1, 1, 1, 0.0), 34.0, 0.9)
	var fs := flash.scale
	var ft := flash.create_tween()
	ft.set_parallel(true)
	ft.tween_property(flash, "modulate:a", 0.34, 0.03)
	ft.tween_property(flash, "scale", fs * 2.10, 0.26)
	ft.chain().tween_property(flash, "modulate:a", 0.0, 0.14)
	ft.chain().tween_callback(flash.queue_free)

	_ring_wave(parent, p, color, 132.0, 0.34, 0.0, 0.85)
	_haze(parent, p, color, 230.0, 0.16, 0.30)

	# 焦糖裂纹：8~10 条，长短不一，一半带分叉——砸下来的糖块裂开的样子
	var n := randi_range(8, 10)
	for i in range(n):
		var a := TAU * float(i) / float(n) + randf_range(-0.14, 0.14)
		var length := randf_range(72.0, 128.0)
		# 裂纹是焦糖断面的反光，不是白色蜘蛛腿：暖糖色，只比本体亮一点
		_crack(parent, p, a, length, color.lightened(0.10))
		if randf() < 0.55:
			var fork_a := a + randf_range(-0.40, 0.40)
			_crack(parent, p + Vector2(cos(a), sin(a) * SQ) * length * 0.55,
				fork_a, length * randf_range(0.30, 0.52), color.lightened(0.02))

	# 糖块碎粒
	Fx.burst(parent, p, rock.lightened(0.20), 14, 290.0)

	# 余韵：糖霜薄雾
	for i in range(3):
		var off := Vector2(randf_range(-30, 30), randf_range(-6, 8))
		Fx.smoke(parent, p + off, rock, 22.0)


static func _crack(parent: Node, from: Vector2, angle: float, length: float,
		color: Color) -> void:
	# _crack2_done
	# 两层：外层宽而暗（裂隙边上的土石反光），内层窄而亮（缝里透出来的光）。
	# 单层线怎么调都是"一根白线"，两层才有裂开的厚度。
	var pts := PackedVector2Array()
	var seg := 6
	var perp := Vector2(-sin(angle), cos(angle))
	for i in range(seg + 1):
		var t := float(i) / float(seg)
		var r := length * t
		pts.append(Vector2(cos(angle), sin(angle) * SQ) * r + perp * randf_range(-6.0, 6.0) * t)

	# 从裂口往外渐隐：源头最亮
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.30, 0.70, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.78),
		Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0),
	])

	var wide := Line2D.new()
	wide.material = _add_mat()
	wide.top_level = true
	wide.z_index = Z - 2
	wide.width = 6.5
	wide.joint_mode = Line2D.LINE_JOINT_ROUND
	wide.gradient = g
	wide.points = pts
	wide.modulate = Color(color.r, color.g, color.b, 0.0)
	parent.add_child(wide)
	wide.global_position = from

	var core := Line2D.new()
	core.material = _add_mat()
	core.top_level = true
	core.z_index = Z - 1
	core.width = 1.7
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	core.gradient = g
	core.points = pts
	core.modulate = Color(1, 0.95, 0.82, 0.0)
	parent.add_child(core)
	core.global_position = from

	for n: Line2D in [wide, core]:
		var peak: float = 0.55 if n == wide else 1.0
		var t2 := n.create_tween()
		t2.set_parallel(true)
		t2.tween_property(n, "modulate:a", peak, 0.04)
		t2.chain().tween_interval(0.12)
		t2.chain().tween_property(n, "modulate:a", 0.0, 0.55)
		t2.chain().tween_callback(n.queue_free)



# ---------------------------------------------------------------- 连携：焦糖脆裂
## stone 命中糖霜目标时触发。要比单招"炸"一档，但更短促——
## 连携是即时奖励，不是新的大招，拖久了会盖住后续战斗。
static func shatter(parent: Node, p: Vector2, color: Color) -> void:
	var hot := Color(1.0, 0.94, 0.74)
	# 糖壳崩开的亮核：一闪即逝，不给它时间烧白
	var core := _glow(parent, p + Vector2(0, -6), hot, 26.0)
	core.modulate.a = 0.0
	var ct := core.create_tween()
	ct.set_parallel(true)
	ct.tween_property(core, "modulate:a", 0.72, 0.025)
	ct.tween_property(core, "scale", core.scale * 1.9, 0.18)
	ct.chain().tween_property(core, "modulate:a", 0.0, 0.10)
	ct.chain().tween_callback(core.queue_free)

	# 碎裂双环：外圈焦糖金、内圈糖霜白，错时外扩读作"壳一层层炸开"
	_ring_wave(parent, p, hot, 96.0, 0.26, 0.0, 1.0)
	_ring_wave(parent, p, Color(1.0, 0.80, 0.92), 66.0, 0.20, 0.03, 0.85)

	# 糖块崩碎：比 nova 的糖砂更大、更集中
	for i in range(12):
		var a := TAU * float(i) / 12.0 + randf_range(-0.16, 0.16)
		Fx.spark(parent, p, Vector2(cos(a), sin(a) * SQ) * randf_range(1.0, 1.5),
			hot if i % 2 == 0 else color.lightened(0.35))
