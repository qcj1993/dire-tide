class_name GearFx
extends Node2D
## 装备的"看得见"层 —— 挂在英雄节点下面，按已购装备画常驻表现。
##
## 为什么单独一层：装备如果只改数值，玩家买完屏幕上一动不动，
## 那就是"花了糖什么都没发生"。所以每件装备都必须在这里留下东西：
##   boots  身后残影拖尾（跑得越快越明显）
##   shield 身周旋转的糖霜环
##   amulet 脚下暖光脉冲
##   scope  脚下射程准星弧
##   pop    身上零星迸出的小糖粒
##   blade  武器侧的一道金色刃光
##
## 分两层画：_ground(z=-3，踩在脚下) / _body(z=5，罩在身上)，避免一个 z_index 不够用。

var _owned: Array = []
var _stats: Dictionary = {}
var _t := 0.0

var _trail: Array[Vector2] = []      # 世界坐标快照
var _trail_t := 0.0
var _sparks: Array = []              # {w:Vector2, v:Vector2, life:float, max:float}
var _spark_t := 0.0
var _prev_w := Vector2.ZERO
var _spd := 0.0                      # 自己算速度，不依赖外部喂

var _ground: Node2D
var _body: Node2D
var _host: Node2D


func _ready() -> void:
	# 地面层用加色混合，并且压在主角软投影之上（-2 → -1）。
	# 投影是一张 alpha 0.85 的黑椭圆，普通混合下会把脚下的拖尾、光晕整片吃掉 ——
	# 表现为"代码在画，但屏幕上什么都没有"。加色混合能穿透它，还自带发光感。
	_ground = Node2D.new()
	_ground.z_index = -1
	var gm := CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ground.material = gm
	_ground.draw.connect(_draw_ground)
	add_child(_ground)

	_body = Node2D.new()
	_body.z_index = 5
	_body.draw.connect(_draw_body)
	add_child(_body)

	_host = get_parent()


func set_gear(owned: Array, s: Dictionary) -> void:
	_owned = owned.duplicate()
	_stats = s.duplicate()
	# 新买的装备立刻出现，不等下一帧
	if _ground != null:
		_ground.queue_redraw()
		_body.queue_redraw()


func _h() -> float:
	if _host != null and _host.get("def") != null:
		return float(_host.def["height"])
	return 110.0


func _process(delta: float) -> void:
	_t += delta
	if delta <= 0.0:
		return
	# 一件装备都没有时两层都不画任何东西：跳过每帧两次 queue_redraw。
	# 开局到首购之间、以及重开后的前几秒，这里是白省的。
	if _owned.is_empty():
		_prev_w = global_position
		return

	# 自己算速度：拖尾必须"只有真的在跑才出现"，
	# 否则站着不动也堆一串脚印，看起来像脚下糊了个光斑。
	_spd = lerpf(_spd, (global_position - _prev_w).length() / delta, clampf(delta * 10.0, 0.0, 1.0))
	_prev_w = global_position

	# ---- 靴的拖尾：按世界坐标采样，位置固定在地上，不跟着人漂 ----
	if _owned.has("boots") and _spd > 45.0:
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 0.050
			_trail.push_front(global_position)
			while _trail.size() > 7:
				_trail.pop_back()
	else:
		if not _trail.is_empty():
			_trail.pop_back()
			if _trail.size() < 2:
				_trail.clear()

	# ---- 跳跳糖：不定时从小糖粒里蹦出来 ----
	if _owned.has("pop"):
		_spark_t -= delta
		if _spark_t <= 0.0:
			_spark_t = randf_range(0.22, 0.46)
			var a := randf() * TAU
			_sparks.append({
				"w": global_position + Vector2(randf_range(-14.0, 14.0), -_h() * randf_range(0.25, 0.85)),
				"v": Vector2(cos(a) * 26.0, -randf_range(30.0, 58.0)),
				"life": 0.0,
				"max": randf_range(0.34, 0.62),
			})
	for sp in _sparks:
		sp["life"] = float(sp["life"]) + delta
		sp["w"] = sp["w"] + sp["v"] * delta
		sp["v"] = sp["v"] + Vector2(0, 190.0 * delta)
	_sparks = _sparks.filter(func(sp): return float(sp["life"]) < float(sp["max"]))

	_ground.queue_redraw()
	_body.queue_redraw()


# ---------------------------------------------------------------- 地面层
func _draw_ground() -> void:
	var h := _h()

	# 靴：一串逐渐变淡的椭圆残影。半径必须小，
	# 7 个采样点叠在一起，每个都画大圆就会糊成一团"泡泡"，那是反效果。
	if _owned.has("boots") and _trail.size() > 1:
		for i in range(1, _trail.size()):
			var k := 1.0 - float(i) / float(_trail.size())
			var p: Vector2 = _trail[i] - global_position
			var r: float = 9.0 * k + 5.0
			_ground.draw_set_transform(p + Vector2(0, -1.0), 0.0, Vector2(1.0, 0.42))
			_ground.draw_circle(Vector2.ZERO, r, Color(0.55, 0.86, 1.0, 0.40 * k))
			_ground.draw_circle(Vector2.ZERO, r * 0.55, Color(0.88, 0.98, 1.0, 0.42 * k))
		_ground.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 护符：脚下暖光脉冲，双层（外撒一层、内亮一层）
	if _owned.has("amulet"):
		var pulse: float = 0.5 + 0.5 * sin(_t * 2.4)
		_ground.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.40))
		_ground.draw_circle(Vector2.ZERO, 34.0 + 9.0 * pulse, Color(1.0, 0.82, 0.40, 0.16 + 0.08 * pulse))
		_ground.draw_circle(Vector2.ZERO, 21.0 + 5.0 * pulse, Color(1.0, 0.90, 0.58, 0.24))
		_ground.draw_circle(Vector2.ZERO, 11.0, Color(1.0, 0.96, 0.78, 0.22))
		_ground.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 镜：脚下三段准星弧，半径比靴的拖尾大一圈，保证两者不糊在一起
	if _owned.has("scope"):
		for k in 3:
			var a0 := -PI * 0.80 + TAU * float(k) / 3.0
			var pts := PackedVector2Array()
			for s in range(15):
				var a := a0 + (PI * 0.40) * float(s) / 14.0
				pts.append(Vector2(cos(a) * 40.0, sin(a) * 40.0 * 0.40))
			_ground.draw_polyline(pts, Color(0.80, 0.76, 1.0, 0.68), 2.4, true)
		# 弧端的小刻点：让它读作"瞄准镜"，不是又一个光圈
		for k in 3:
			var a0 := -PI * 0.80 + TAU * float(k) / 3.0
			for s: float in [0.0, 1.0]:
				var a := a0 + (PI * 0.40) * s
				_ground.draw_circle(Vector2(cos(a) * 40.0, sin(a) * 40.0 * 0.40), 2.0,
					Color(0.92, 0.90, 1.0, 0.80))


# ---------------------------------------------------------------- 身体层
func _draw_body() -> void:
	var h := _h()
	var cy := -h * 0.52

	# 盾：身周旋转的糖霜环。
	# 颜色用冰白而不是绿色 —— 主角本身就是一身绿，绿环会直接融进贴图里。
	if _owned.has("shield"):
		var rot := _t * 0.55
		var rx := 31.0
		var ry := 31.0 * 0.95
		# 底下垫一层极淡的整环，让六段弧读作"一个环"，而不是六根散线
		var ring := PackedVector2Array()
		for s in range(41):
			var a := TAU * float(s) / 40.0
			ring.append(Vector2(cos(a) * rx, cy + sin(a) * ry))
		_body.draw_polyline(ring, Color(0.74, 0.93, 1.0, 0.16), 1.4, true)
		for k in 6:
			var a0 := rot + TAU * float(k) / 6.0
			var pts := PackedVector2Array()
			for s in range(11):
				var a := a0 + (TAU / 6.0) * 0.66 * float(s) / 10.0
				pts.append(Vector2(cos(a) * rx, cy + sin(a) * ry))
			_body.draw_polyline(pts, Color(0.80, 0.95, 1.0, 0.74), 2.4, true)
			var a2 := a0 + (TAU / 6.0) * 0.66
			var tip := Vector2(cos(a2) * rx, cy + sin(a2) * ry)
			_body.draw_circle(tip, 2.6, Color(1.0, 1.0, 1.0, 0.92))

	# 重刃：朝向侧的一道金边 + 刃尖亮点
	if _owned.has("blade"):
		var f: float = _host.facing if _host != null else 1.0
		var glow: float = 0.62 + 0.24 * sin(_t * 5.2)
		var base := Vector2(f * 24.0, cy + 10.0)
		var tip := base + Vector2(f * 2.0, -h * 0.34)
		_body.draw_line(base, tip, Color(1.0, 0.66, 0.24, glow * 0.55), 5.0, true)
		_body.draw_line(base, tip, Color(1.0, 0.86, 0.52, glow), 2.2, true)
		_body.draw_circle(tip, 3.4, Color(1.0, 0.94, 0.66, glow))

	# 跳跳糖：飞散的糖粒
	if not _sparks.is_empty():
		for sp in _sparks:
			var k: float = 1.0 - float(sp["life"]) / float(sp["max"])
			var p: Vector2 = sp["w"] - global_position
			_body.draw_circle(p, 2.2 + 1.8 * k, Color(1.0, 0.50, 0.72, 0.85 * k))
			_body.draw_circle(p + Vector2(-0.7, -0.7), 0.9, Color(1, 1, 1, 0.70 * k))
