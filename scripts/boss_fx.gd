class_name BossFx
extends Node2D
## Boss 技能特效 —— 熔糖石像专属的一套程序化演出。
##
## 主角三招走 SkillFx（粉白/薄荷/焦糖金，轻快、短促）；
## Boss 的招必须一眼看出是"另一个量级"：更大、更重、带地裂、碎石和余火。
## 所以这里单独成类，但底层光斑/环纹理直接复用 SkillFx 的静态件，不重复造贴图。
##
## 四个入口对应 BossAI 的四类事件：
##   slam()        砸地       —— 震波 + 放射地裂 + 飞石 + 尘环 + 余火
##   charge_trail() 冲锋途中  —— 脚下扬尘/拖痕（由 BossAI 每 0.04s 发一次）
##   charge_hit()  冲锋命中   —— 前方弧形冲击 + 定向火花 + 短地裂
##   charge_stop() 冲锋收步   —— 急停尘爆 + 短震波
##   phase_shift() 二阶段     —— 金色三重环 + 火柱 + 上升余烬
##   enrage()      狂暴      —— 红橙三段脉冲（与 1.15s 咆哮等长）
##
## 约定：所有节点都是"一次性"的，每个节点都有一条定时 tween 负责 queue_free；
## 不挂 _process，不依赖 finished 信号（GPUParticles2D 的 finished 在本项目里不发）。

const SQ := 0.55
const GRAV := 1250.0


# ---------------------------------------------------------------- 配色
static func _pal(enraged: bool) -> Dictionary:
	if enraged:
		return {
			"ember": Color(1.0, 0.30, 0.14),
			"hot": Color(1.0, 0.72, 0.42),
			"deep": Color(0.56, 0.11, 0.06),
			"core": Color(1.0, 0.93, 0.80),
			"smoke": Color(0.25, 0.14, 0.11),
		}
	return {
		"ember": Color(1.0, 0.50, 0.18),
		"hot": Color(1.0, 0.80, 0.46),
		"deep": Color(0.66, 0.24, 0.08),
		"core": Color(1.0, 0.94, 0.80),
		"smoke": Color(0.29, 0.21, 0.15),
	}


# ---------------------------------------------------------------- 地面件
static func _blot(parent: Node, pos: Vector2, size: float, squash: float,
		color: Color, z: int = -8) -> Sprite2D:
	# 普通混合的软圆斑：用来压暗地面（焦痕/拖痕），和 ADD 的 _glow 分工明确。
	var s := Sprite2D.new()
	s.texture = SkillFx._dot_tex()
	s.top_level = true
	s.z_index = z
	s.scale = Vector2(size / SkillFx.DOT_PX, size / SkillFx.DOT_PX * squash)
	s.modulate = color
	parent.add_child(s)
	s.global_position = pos
	return s


static func _flash(parent: Node, pos: Vector2, color: Color, size: float,
		peak: float, dur: float, grow: float = 1.8) -> void:
	var g := SkillFx._glow(parent, pos, Color(color.r, color.g, color.b, 0.0), size, 0.95)
	var base := g.scale
	var t := g.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(g, "modulate:a", peak, 0.035)
	t.tween_property(g, "scale", base * grow, dur)
	t.chain().tween_property(g, "modulate:a", 0.0, dur * 0.55)
	t.chain().tween_callback(g.queue_free)


static func _scorch(parent: Node, pos: Vector2, radius: float, color: Color) -> void:
	# 焦痕：先在 0.08s 内摊开，再停留一会儿慢慢褪。半径要比外环再大一圈，
	# 这样冲击环掠过去之后，地上还留着"这里被砸过"的证据。
	var s := _blot(parent, pos, radius * 2.5, SQ, Color(color.r, color.g, color.b, 0.0))
	var full := s.scale
	s.scale = full * 0.45
	var t := s.create_tween()
	t.set_parallel(true)
	t.tween_property(s, "modulate:a", 0.62, 0.08)
	t.tween_property(s, "scale", full, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.chain().tween_interval(0.55)
	t.chain().tween_property(s, "modulate:a", 0.0, 0.95)
	t.chain().tween_callback(s.queue_free)


static func _fissure(parent: Node, origin: Vector2, angle: float, length: float,
		width: float, pal: Dictionary, delay: float = 0.0, hold: float = 0.38) -> void:
	# 一条地裂 = 三根线叠在同一容器里：
	#   底槽（普通混合、深褐、最宽）：把地面"劈开"一条暗缝
	#   熔光（ADD、主色、中宽）：缝边被烧红
	#   芯线（ADD、近白、最细）：缝里透出来的最亮点
	# 容器整体从 0.08 倍缩放到 1.0：裂缝像是从落点"长"出去的，而不是瞬间贴图。
	var c := Node2D.new()
	c.top_level = true
	c.z_index = SkillFx.Z_G + 1
	c.position = origin
	# 随机锯齿路径：越往外抖动越小，源头集中在落点
	var pts := PackedVector2Array()
	var seg := 7
	var perp := Vector2(-sin(angle), cos(angle))
	var jit := 0.0
	for i in range(seg + 1):
		var u := float(i) / float(seg)
		var r := length * u
		jit = lerpf(jit, randf_range(-1.0, 1.0) * length * 0.055, 0.65)
		pts.append(Vector2(cos(angle), sin(angle) * SQ) * r + perp * jit * u)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.70, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.86),
		Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.0),
	])

	var gap := Line2D.new()
	gap.width = width * 2.1
	gap.joint_mode = Line2D.LINE_JOINT_ROUND
	gap.begin_cap_mode = Line2D.LINE_CAP_ROUND
	gap.end_cap_mode = Line2D.LINE_CAP_ROUND
	gap.points = pts
	gap.gradient = grad
	gap.modulate = Color(0.06, 0.035, 0.03, 0.78)
	gap.z_index = -1
	c.add_child(gap)

	var glow := Line2D.new()
	glow.material = SkillFx._add_mat()
	glow.width = width
	glow.joint_mode = Line2D.LINE_JOINT_ROUND
	glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	glow.end_cap_mode = Line2D.LINE_CAP_ROUND
	glow.points = pts
	glow.gradient = grad
	var ec: Color = pal["ember"]
	glow.modulate = Color(ec.r, ec.g, ec.b, 0.92)
	c.add_child(glow)

	var core := Line2D.new()
	core.material = SkillFx._add_mat()
	core.width = width * 0.36
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	core.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core.end_cap_mode = Line2D.LINE_CAP_ROUND
	core.points = pts
	core.gradient = grad
	var hc: Color = pal["core"]
	core.modulate = Color(hc.r, hc.g, hc.b, 0.95)
	core.z_index = 1
	c.add_child(core)

	parent.add_child(c)
	c.modulate.a = 0.0
	c.scale = Vector2(0.08, 0.08)
	var t := c.create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.set_parallel(true)
	t.tween_property(c, "modulate:a", 1.0, 0.03)
	t.tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.chain().tween_interval(hold)
	t.chain().tween_property(c, "modulate:a", 0.0, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(c.queue_free)


static func _cracks(parent: Node, center: Vector2, radius: float, count: int,
		width: float, pal: Dictionary, with_branch: bool = true) -> void:
	for i in range(count):
		var a := TAU * float(i) / float(count) + randf_range(-0.16, 0.16)
		var length := radius * randf_range(0.62, 1.18)
		_fissure(parent, center, a, length, width * randf_range(0.85, 1.15), pal,
			randf_range(0.0, 0.03))
		if with_branch and randf() < 0.55:
			var mid := center + Vector2(cos(a), sin(a) * SQ) * length * randf_range(0.42, 0.64)
			_fissure(parent, mid, a + randf_range(0.35, 0.80) * (1.0 if randf() < 0.5 else -1.0),
				length * randf_range(0.28, 0.46), width * 0.52, pal, randf_range(0.04, 0.08), 0.26)


# ---------------------------------------------------------------- 空中件
static func _streaks(parent: Node, pos: Vector2, color: Color, count: int,
		r0: float, r1: float, width: float, dur: float = 0.22) -> void:
	# 放射速度线：一圈从落点往外抽的短亮线。它们不是"光柱"，只是把冲击方向说清楚。
	var c := Node2D.new()
	c.top_level = true
	c.z_index = 50
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.0),
	])
	for i in range(count):
		var a := TAU * float(i) / float(count) + randf_range(-0.10, 0.10)
		var l0 := r0 * randf_range(0.85, 1.05)
		var l1 := r1 * randf_range(0.90, 1.12)
		var l := Line2D.new()
		l.material = SkillFx._add_mat()
		l.width = width * randf_range(0.7, 1.15)
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.points = PackedVector2Array([
			Vector2(cos(a), sin(a) * SQ) * l0,
			Vector2(cos(a), sin(a) * SQ) * l1,
		])
		l.gradient = g
		l.modulate = color
		c.add_child(l)
	parent.add_child(c)
	c.global_position = pos
	c.scale = Vector2(0.72, 0.72)
	var t := c.create_tween()
	t.set_parallel(true)
	t.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2(1.18, 1.18), dur)
	t.tween_property(c, "modulate:a", 0.0, dur)
	t.chain().tween_callback(c.queue_free)


static func _embers(parent: Node, pos: Vector2, color: Color, count: int,
		spread: float, rise: float) -> void:
	for i in range(count):
		var start := pos + Vector2(randf_range(-spread, spread), randf_range(-spread * 0.28, 10.0))
		var e := SkillFx._glow(parent, start, color, randf_range(7.0, 13.0), 1.0)
		e.modulate.a = 0.9
		var drift := Vector2(randf_range(-26.0, 26.0), -rise * randf_range(0.65, 1.25))
		var life := randf_range(0.55, 1.05)
		var t := e.create_tween()
		t.set_parallel(true)
		t.tween_property(e, "global_position", start + drift, life) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(e, "modulate:a", 0.0, life) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(e, "scale", e.scale * 0.45, life)
		t.chain().tween_callback(e.queue_free)


static func _dust_ring(parent: Node, pos: Vector2, radius: float, count: int,
		color: Color, dir_bias: Vector2 = Vector2.ZERO) -> void:
	# 一圈贴地扬起的尘团：从落点外沿往四周推开，越远越淡。
	for i in range(count):
		var a := TAU * float(i) / float(count) + randf_range(-0.22, 0.22)
		var d := Vector2(cos(a), sin(a) * SQ * 1.15)
		if dir_bias != Vector2.ZERO:
			d = (d + dir_bias * 0.85).normalized()
		var start := pos + d * radius * randf_range(0.30, 0.48) + Vector2(0, -4)
		var end := start + d * radius * randf_range(0.55, 0.95) + Vector2(0, -randf_range(10.0, 26.0))
		var puff := _blot(parent, start, randf_range(54.0, 86.0), 0.72,
			Color(color.r, color.g, color.b, 0.46), -4)
		puff.modulate.a = 0.0
		var life := randf_range(0.45, 0.72)
		var t := puff.create_tween()
		t.set_parallel(true)
		t.tween_property(puff, "modulate:a", 0.46, 0.07)
		t.tween_property(puff, "global_position", end, life) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(puff, "scale", puff.scale * 1.55, life) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.chain().tween_property(puff, "modulate:a", 0.0, life * 0.72)
		t.chain().tween_callback(puff.queue_free)


static func _make_debris_cb(chunk: Polygon2D, start: Vector2, v: Vector2,
		rot0: float, spin: float, base_a: float, life: float) -> Callable:
	return func(u: float) -> void:
		if not is_instance_valid(chunk):
			return
		var t := u * life
		chunk.position = start + v * t + Vector2(0.0, 0.5 * GRAV * t * t)
		chunk.rotation = rot0 + spin * u
		chunk.modulate.a = base_a * (1.0 - smoothstep(0.72, 1.0, u))


static func _debris(parent: Node, pos: Vector2, count: int, pal: Dictionary,
		power: float, bias: Vector2 = Vector2.ZERO) -> void:
	# 被掀起来的石屑：不规则多边形 + 抛物线 + 自转。
	# 一半是暗石块、一半是还带着熔光的碎块（乘 ADD 材质），飞出去时才会闪。
	for i in range(count):
		var chunk := Polygon2D.new()
		var pts := PackedVector2Array()
		var n := randi_range(4, 6)
		var s := randf_range(7.0, 16.0)
		for k in range(n):
			var a := TAU * float(k) / float(n) + randf_range(-0.25, 0.25)
			var rr := s * randf_range(0.55, 1.15)
			pts.append(Vector2(cos(a) * rr, sin(a) * rr * 0.72))
		chunk.polygon = pts
		var molten := randf() < 0.38
		if molten:
			chunk.material = SkillFx._add_mat()
			# 熔块别用最亮的 hot：ADD 叠上 bloom 会烧成近白的小钻石，
			# 往主色里混一半，飞出去才像"还带着火的石屑"。
			var hc: Color = (pal["hot"] as Color).lerp(pal["ember"], 0.5)
			chunk.color = Color(hc.r, hc.g, hc.b, 1.0)
		else:
			var rock := Color(0.16, 0.115, 0.095).lerp(Color(0.31, 0.22, 0.15), randf())
			chunk.color = rock
		chunk.top_level = true
		chunk.z_index = 52
		parent.add_child(chunk)

		# 从落点外沿起飞，朝外上方抛；bias 让某些招（冲锋）的碎石往前喷
		var a := TAU * float(i) / float(count) + randf_range(-0.3, 0.3)
		var out := Vector2(cos(a), sin(a) * 0.65).normalized()
		out = (out + bias * 0.9).normalized()
		var start := pos + Vector2(cos(a), sin(a) * SQ) * randf_range(10.0, 36.0) + Vector2(0, -8)
		var vh := randf_range(0.28, 0.62) * power
		var v := out * vh + Vector2(0, -randf_range(170.0, 360.0))
		var life := randf_range(0.58, 0.92)
		var rot0 := randf_range(0.0, TAU)
		var spin := randf_range(-9.0, 9.0)
		var base_a := 1.0
		chunk.position = start
		chunk.rotation = rot0
		chunk.scale = Vector2.ONE * randf_range(0.68, 1.10)
		var t := chunk.create_tween()
		t.tween_method(_make_debris_cb(chunk, start, v, rot0, spin, base_a, life), 0.0, 1.0, life)
		t.tween_callback(chunk.queue_free)


# ---------------------------------------------------------------- 砸地
## 砸地：Boss 的重招。pos 是预警圈锁定的落点（不是 Boss 脚下），radius 与预警一致。
static func slam(parent: Node, pos: Vector2, radius: float = 150.0, enraged: bool = false) -> void:
	var pal := _pal(enraged)
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var core: Color = pal["core"]
	var smoke: Color = pal["smoke"]
	var deep: Color = pal["deep"]

	# 1) 命中瞬间的白热核 + 暖雾：只亮一瞬，不烧成白盘
	_flash(parent, pos + Vector2(0, -8), core, 42.0, 0.50, 0.30, 2.0)
	SkillFx._haze(parent, pos, ember, radius * 2.15, 0.24, 0.44)

	# 2) 地面焦痕（压在所有特效之下）
	_scorch(parent, pos, radius, deep)

	# 3) 三重震波错时外扩：外环主色、内环高亮、贴地细环收尾
	SkillFx._ring_wave(parent, pos, ember, radius * 1.16, 0.44, 0.0, 1.0)
	SkillFx._ring_wave(parent, pos, hot, radius * 0.74, 0.30, 0.035, 0.92)
	SkillFx._ring_wave(parent, pos, deep.lightened(0.15), radius * 0.46, 0.24, 0.07, 0.72)
	if enraged:
		SkillFx._ring_wave(parent, pos, Color(1.0, 0.22, 0.12), radius * 1.48, 0.56, 0.11, 0.88)

	# 4) 放射地裂：每块砸地都有，狂暴时更密更宽
	_cracks(parent, pos, radius, 18 if enraged else 11, 8.6 if enraged else 7.0, pal)

	# 5) 速度线 + 飞石 + 扬尘 + 余火
	_streaks(parent, pos + Vector2(0, -6), hot, 16 if enraged else 12,
		radius * 0.42, radius * 1.32, 3.4, 0.22)
	_debris(parent, pos, 15 if enraged else 9, pal, radius * 2.3)
	_dust_ring(parent, pos, radius, 9 if enraged else 7, smoke)
	_embers(parent, pos + Vector2(0, -10), hot, 12 if enraged else 7, radius * 0.55, 170.0)
	Fx.burst(parent, pos + Vector2(0, -10), ember.lightened(0.15), 22, 360.0, true)
	Fx.burst(parent, pos + Vector2(0, -26), hot, 10, 220.0, true)
	Fx.smoke(parent, pos + Vector2(0, -8), smoke, radius * 0.46, -50, true)


# ---------------------------------------------------------------- 冲锋
## 二阶段冲锋残影：沿冲锋路径每一拍留一尊 ADD 发光剪影（一阶段**不画**，
## 一阶段只留地面尘土）。这是二/三阶段与一阶段在"冲锋途中"最直接的辨识差：
## 不是靠数值快一点，而是它拖着一整条火影追过来。
## 取 Boss 当前贴图的纹理/翻转/缩放复刻；各自 0.27s 淡出回收，不常驻。
static func charge_ghost(parent: Node, pos: Vector2, boss: Unit,
		enraged: bool = false) -> Sprite2D:
	if boss == null or not is_instance_valid(boss):
		return null
	var sp = boss.get("_sprite")
	if sp == null or not is_instance_valid(sp) or sp.texture == null:
		return null
	var pal := _pal(enraged)
	var ember: Color = pal["ember"]
	var g := Sprite2D.new()
	g.texture = sp.texture
	g.top_level = true
	g.z_index = -3              # 单位之下、贴地环之上：残影是"身后的热度"，不盖脸
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = gm
	g.flip_h = sp.flip_h
	g.scale = sp.scale * 1.015
	# 乘到 2 倍以上的亮度才让暗岩体也透出剪影（纯 1 倍只有裂缝在亮）
	if enraged:
		g.modulate = Color(ember.r * 2.6, ember.g * 1.25, ember.b * 0.9, 0.82)
	else:
		g.modulate = Color(ember.r * 2.1, ember.g * 1.45, ember.b * 0.95, 0.72)
	parent.add_child(g)
	g.position = pos + Vector2(0.0, float(sp.position.y))
	var base_s: Vector2 = g.scale
	var t := g.create_tween()
	t.set_parallel(true)
	t.tween_property(g, "modulate:a", 0.0, 0.27).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(g, "scale", base_s * 1.05, 0.27).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.chain().tween_callback(g.queue_free)
	return g


## 冲锋途中：每 0.04s 调一次，只做便宜的拖尾（拖痕 + 尘 + 偶发余火）。
## phase2=true 时额外沿路留一尊 ADD 残影（二阶段折返连撞的读法来源），
## 狂暴时残影更红更亮、拖痕掺赤色余烬。返回本拍生成的残影数（0/1）。
static func charge_trail(parent: Node, pos: Vector2, dir: Vector2, enraged: bool = false,
		boss: Unit = null, phase2: bool = false) -> int:
	var pal := _pal(enraged)
	var smoke: Color = pal["smoke"]
	var ember: Color = pal["ember"]
	# 地上拖痕：踩过去留下一条暗痕
	_blot(parent, pos + Vector2(randf_range(-14, 14), -6), randf_range(62.0, 88.0), 0.56,
		Color(0.09, 0.06, 0.05, 0.34), -5)
	if phase2:
		# 二阶段：拖痕里掺一层被碾过的余烬色（不是纯黑），和地面尘拉开
		_blot(parent, pos + Vector2(randf_range(-10, 10), -4), randf_range(80.0, 108.0), 0.5,
			Color(ember.r, ember.g * 0.7, ember.b * 0.6, 0.20 if not enraged else 0.27), -4)
	# 脚下扬尘：往冲锋反方向甩
	var back := -dir
	var puff := _blot(parent, pos + back * 18.0 + Vector2(0, -8),
		randf_range(52.0, 72.0), 0.7, Color(smoke.r, smoke.g, smoke.b, 0.42), -3)
	var side := Vector2(-dir.y, dir.x) * randf_range(-22.0, 22.0)
	var end := puff.global_position + back * randf_range(46.0, 86.0) + side + Vector2(0, -18)
	var t := puff.create_tween()
	t.set_parallel(true)
	t.tween_property(puff, "global_position", end, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(puff, "scale", puff.scale * 1.6, 0.42)
	t.chain().tween_property(puff, "modulate:a", 0.0, 0.24)
	t.chain().tween_callback(puff.queue_free)
	# 偶尔甩出几粒余火（二阶段更密更高）
	if randf() < (0.85 if phase2 else 0.55):
		_embers(parent, pos + Vector2(0, -16), ember.lightened(0.15), 2 if phase2 else 1,
			22.0, 96.0 if enraged else 84.0)
	var ghosts := 0
	if phase2 and boss != null:
		if charge_ghost(parent, pos, boss, enraged) != null:
			ghosts = 1
	return ghosts


## 冲锋撞到主角：方向性冲击。dir 是冲锋方向。
static func charge_hit(parent: Node, pos: Vector2, dir: Vector2, enraged: bool = false) -> void:
	var pal := _pal(enraged)
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var core: Color = pal["core"]
	var smoke: Color = pal["smoke"]
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	var c := pos + Vector2(0, -40)

	_flash(parent, c, core, 32.0, 0.42, 0.24, 1.9)
	SkillFx._haze(parent, pos, ember, 190.0, 0.22, 0.36)

	# 前方三道弧形冲击：大弧在外、亮芯弧在内，全部绕命中点向冲锋方向张开
	var arcs := [
		[hot, 86.0, 1.55, 8.5, 0.0, 1.24],
		[ember, 114.0, 1.18, 5.5, 0.03, 1.20],
		[core, 64.0, 1.85, 3.4, 0.015, 1.30],
	]
	for i in range(arcs.size()):
		var ad: Array = arcs[i]
		var arc := SkillFx._arc(parent, c, d, ad[0], ad[1], ad[2], ad[3], 0.92)
		arc.modulate.a = 0.0
		var base := arc.scale
		arc.scale = base * 0.62
		var rot0 := arc.rotation
		arc.rotation = rot0 - 0.22 * (1.0 if i % 2 == 0 else -1.0)
		var t := arc.create_tween()
		if float(ad[4]) > 0.0:
			t.tween_interval(float(ad[4]))
		t.set_parallel(true)
		t.tween_property(arc, "modulate:a", 0.95, 0.04)
		t.tween_property(arc, "scale", base * float(ad[5]), 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		t.tween_property(arc, "rotation", rot0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.chain().tween_property(arc, "modulate:a", 0.0, 0.16)
		t.chain().tween_callback(arc.queue_free)

	# 定向火花：沿冲锋方向扇形喷出
	var base_a := d.angle()
	for i in range(5):
		var a := base_a + randf_range(-0.55, 0.55)
		Fx.spark(parent, c, Vector2(cos(a), sin(a)),
			core if i % 2 == 0 else hot, true)
	# 短地裂 + 少量飞石（往冲锋方向甩）
	SkillFx._ring_wave(parent, pos, ember, 84.0, 0.30, 0.0, 0.9)
	SkillFx._ring_wave(parent, pos, hot, 48.0, 0.22, 0.045, 0.75)
	for i in range(4):
		_fissure(parent, pos, d.angle() + randf_range(-0.9, 0.9),
			randf_range(46.0, 88.0), 4.6, pal, randf_range(0.0, 0.03), 0.24)
	_debris(parent, pos, 6, pal, 260.0, d)
	_dust_ring(parent, pos, 68.0, 5, smoke, d)
	_embers(parent, c, hot, 6, 26.0, 110.0)


## 冲锋收步/折返：急停的尘爆 + 小震波。
static func charge_stop(parent: Node, pos: Vector2, dir: Vector2, enraged: bool = false) -> void:
	var pal := _pal(enraged)
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var smoke: Color = pal["smoke"]
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	var foot := pos + Vector2(0, -4)

	_scorch(parent, foot, 92.0, pal["deep"])
	SkillFx._ring_wave(parent, foot, ember, 112.0, 0.36, 0.0, 1.0)
	SkillFx._ring_wave(parent, foot, hot, 66.0, 0.26, 0.04, 0.80)
	_streaks(parent, foot + Vector2(0, -6), hot, 8, 30.0, 112.0, 2.6, 0.20)
	_dust_ring(parent, foot, 78.0, 9, smoke, d)
	_debris(parent, foot, 6, pal, 220.0, d)
	for i in range(4):
		_fissure(parent, foot, randf_range(0.0, TAU), randf_range(52.0, 94.0), 5.2, pal,
			randf_range(0.0, 0.03), 0.26)
	_embers(parent, foot, hot, 7, 30.0, 100.0)


# ---------------------------------------------------------------- 阶段变化
## 二阶段：金色三重环 + 火柱 + 上升余烬（持续约 0.9s，给足"它要变招了"的读条）
static func phase_shift(parent: Node, pos: Vector2) -> void:
	var pal := {
		"ember": Color(1.0, 0.66, 0.26),
		"hot": Color(1.0, 0.86, 0.54),
		"deep": Color(0.62, 0.32, 0.10),
		"core": Color(1.0, 0.96, 0.84),
		"smoke": Color(0.32, 0.24, 0.16),
	}
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var core: Color = pal["core"]
	var foot := pos + Vector2(0, -4)
	var chest := pos + Vector2(0, -112)

	_scorch(parent, foot, 110.0, pal["deep"])
	_flash(parent, chest, core, 52.0, 0.42, 0.34, 2.1)
	SkillFx._ring_wave(parent, foot, ember, 190.0, 0.52, 0.0, 0.95)
	SkillFx._ring_wave(parent, foot, hot, 118.0, 0.34, 0.05, 0.85)
	_embers(parent, foot + Vector2(0, -30), hot, 12, 62.0, 230.0)
	Fx.burst(parent, chest, hot, 24, 340.0, true)
	Fx.burst(parent, chest, ember, 14, 180.0, true)
	_dust_ring(parent, foot, 118.0, 8, pal["smoke"])
	_streaks(parent, chest, hot, 10, 38.0, 130.0, 2.6, 0.28)
	SkillFx._haze(parent, foot, ember, 300.0, 0.16, 0.45)
	# 两侧火柱：立在 Boss 身体外侧（±124，藏在身体后面会被整只挡住看不见）。
	# 每侧两层：外层主色宽焰 + 内层亮芯窄焰；从地面"长"起来，再整体收掉。
	for side in [-1.0, 1.0]:
		var p := foot + Vector2(side * 124.0, 0)
		for layer in range(2):
			var wdt := 44.0 if layer == 0 else 19.0
			var hsq := 4.8 if layer == 0 else 9.4
			var lc: Color = ember if layer == 0 else hot
			var peak := 0.26 if layer == 0 else 0.52
			var top := p + Vector2(0, -94.0 if layer == 0 else -82.0)
			var pil := SkillFx._glow(parent, p + Vector2(0, -12), Color(lc.r, lc.g, lc.b, 0.0), wdt, hsq)
			var base := pil.scale
			pil.scale = Vector2(base.x * 0.55, base.y * 0.14)
			var t := pil.create_tween()
			t.set_parallel(true)
			t.tween_property(pil, "modulate:a", peak, 0.07)
			t.tween_property(pil, "global_position", top, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_property(pil, "scale", base, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.chain().tween_property(pil, "modulate:a", 0.0, 0.48)
			t.chain().tween_callback(pil.queue_free)

	SkillFx._after(parent, 0.18, func() -> void:
		SkillFx._ring_wave(parent, foot, ember, 250.0, 0.60, 0.0, 0.90)
		_embers(parent, foot + Vector2(0, -18), hot, 8, 88.0, 190.0)
	)
	SkillFx._after(parent, 0.36, func() -> void:
		SkillFx._ring_wave(parent, foot, hot, 150.0, 0.36, 0.0, 0.75)
		Fx.burst(parent, chest, hot, 12, 260.0, true)
	)


## 狂暴：红橙三段脉冲，节拍和 BossAI 的 1.15s 咆哮对齐（0 / 0.32 / 0.64）。
static func enrage(parent: Node, pos: Vector2) -> void:
	var pal := _pal(true)
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var core: Color = pal["core"]
	var deep: Color = pal["deep"]
	var smoke: Color = pal["smoke"]
	var foot := pos + Vector2(0, -4)
	var chest := pos + Vector2(0, -124)

	_scorch(parent, foot, 150.0, deep)

	# 第 1 拍：起势
	_flash(parent, chest, core, 56.0, 0.48, 0.32, 2.0)
	SkillFx._ring_wave(parent, foot, ember, 150.0, 0.46, 0.0, 1.0)
	SkillFx._ring_wave(parent, foot, hot, 88.0, 0.30, 0.04, 0.85)
	_cracks(parent, foot, 120.0, 9, 8.0, pal)
	_streaks(parent, chest, hot, 14, 36.0, 145.0, 3.2, 0.26)
	Fx.burst(parent, chest, ember, 24, 360.0, true)
	_dust_ring(parent, foot, 120.0, 8, smoke)
	_embers(parent, foot + Vector2(0, -20), hot, 10, 70.0, 200.0)
	SkillFx._haze(parent, foot, ember, 330.0, 0.20, 0.50)

	# 第 2 拍
	SkillFx._after(parent, 0.32, func() -> void:
		SkillFx._ring_wave(parent, foot, ember, 224.0, 0.56, 0.0, 0.92)
		SkillFx._ring_wave(parent, foot, hot, 132.0, 0.34, 0.04, 0.75)
		Fx.burst(parent, chest, hot, 16, 300.0, true)
		_embers(parent, foot + Vector2(0, -24), ember.lightened(0.1), 9, 96.0, 220.0)
		_dust_ring(parent, foot, 150.0, 6, smoke)
		_cracks(parent, foot, 90.0, 4, 5.0, pal, false)
	)
	# 第 3 拍：收束成最大的外环
	SkillFx._after(parent, 0.64, func() -> void:
		SkillFx._ring_wave(parent, foot, Color(1.0, 0.24, 0.12), 286.0, 0.68, 0.0, 1.0)
		SkillFx._ring_wave(parent, foot, hot, 176.0, 0.42, 0.05, 0.80)
		Fx.burst(parent, chest, hot, 20, 340.0, true)
		_embers(parent, foot + Vector2(0, -30), hot, 12, 120.0, 240.0)
		_streaks(parent, foot + Vector2(0, -10), hot, 16, 70.0, 250.0, 3.0, 0.30)
	)
