extends Node2D

signal impacted(pos: Vector2, target: Node)

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _target: Node = null
var _speed: float = 900.0
var _color: Color = Color(1, 0.75, 0.35)
var _glow: Color = Color(1, 0.85, 0.5)
var _radius: float = 5.0
var _trail_len: float = 26.0
var _homing: float = 0.0
var _arc: float = 0.0
var _life: float = 3.0
var _kind: String = "bolt"

var _start_time: float = 0.0
var _elapsed: float = 0.0
var _total_dist: float = 0.0
var _total_time: float = 0.0
var _current_pos: Vector2 = Vector2.ZERO
var _velocity_dir: Vector2 = Vector2.RIGHT
var _rot_angle: float = 0.0
var _pulse_time: float = 0.0
var _is_dead: bool = false

static func spawn(parent: Node, cfg: Dictionary) -> Node2D:
	var proj = Node2D.new()
	proj.set_script(load("res://scripts/projectile.gd"))
	
	proj._from = cfg.get("from", Vector2.ZERO)
	proj._to = cfg.get("to", Vector2.ZERO)
	proj._target = cfg.get("target", null)
	proj._speed = cfg.get("speed", 900.0)
	proj._color = cfg.get("color", Color(1, 0.75, 0.35))
	proj._glow = cfg.get("glow", proj._color.lightened(0.3))
	proj._radius = cfg.get("radius", 5.0)
	proj._trail_len = cfg.get("trail", 26.0)
	proj._homing = cfg.get("homing", 0.0)
	proj._arc = cfg.get("arc", 0.0)
	proj._life = cfg.get("life", 3.0)
	proj._kind = cfg.get("kind", "bolt")
	
	proj._total_dist = proj._from.distance_to(proj._to)
	if proj._speed > 0:
		proj._total_time = proj._total_dist / proj._speed
	else:
		proj._total_time = 0.01
	
	proj._current_pos = proj._from
	proj._velocity_dir = (proj._to - proj._from).normalized()
	if proj._velocity_dir == Vector2.ZERO:
		proj._velocity_dir = Vector2.RIGHT
		
	proj.global_position = proj._from
	
	parent.add_child(proj)
	return proj

func _ready() -> void:
	_start_time = Time.get_ticks_msec() / 1000.0
	_elapsed = 0.0
	_pulse_time = 0.0
	_rot_angle = 0.0
	_is_dead = false

func _process(delta: float) -> void:
	if _is_dead:
		return
	
	_elapsed += delta
	_pulse_time += delta
	
	if _elapsed >= _life:
		_die()
		return
	
	var progress = 0.0
	if _total_time > 0:
		progress = clampf(_elapsed / _total_time, 0.0, 1.0)
	else:
		progress = 1.0
	
	var base_pos = _from.lerp(_to, progress)
	
	if _homing > 0.0 and is_instance_valid(_target) and _target.is_inside_tree():
		var target_pos = _target.global_position
		var dir_to_target = (target_pos - _current_pos).normalized()
		if dir_to_target != Vector2.ZERO:
			var lerp_factor = clampf(_homing * delta * 6.0, 0.0, 1.0)
			_velocity_dir = _velocity_dir.lerp(dir_to_target, lerp_factor).normalized()
			
		var dist_to_target = _current_pos.distance_to(target_pos)
		if dist_to_target < _radius + 2.0:
			_current_pos = target_pos
			# 先同步 global_position：_die() 用 global_position 发命中点，
			# 不更新的话命中反馈会落在上一帧位置（离目标还差几像素）
			global_position = _current_pos
			_die()
			return
			
		var move_dist = _speed * delta
		_current_pos += _velocity_dir * move_dist
		
		if _current_pos.distance_to(_from) > _total_dist * 1.5:
			_die()
			return
	else:
		_current_pos = base_pos
	
	if _arc > 0.0:
		var arc_offset = sin(progress * PI) * _arc
		_current_pos.y -= arc_offset
	
	global_position = _current_pos
	
	if _kind == "cleaver":
		_rot_angle += delta * 12.0
	elif _kind == "star":
		_rot_angle += delta * 7.5
	
	queue_redraw()
	
	if progress >= 1.0 and _homing <= 0.0:
		_die()

func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	emit_signal("impacted", global_position, _target)
	queue_free()

func _draw() -> void:
	var local_pos = Vector2.ZERO
	
	if _kind == "bolt":
		_draw_bolt(local_pos)
	elif _kind == "glob":
		_draw_glob(local_pos)
	elif _kind == "cleaver":
		_draw_cleaver(local_pos)
	elif _kind == "star":
		_draw_star(local_pos)
	elif _kind == "dart":
		_draw_dart(local_pos)
	else:
		_draw_bolt(local_pos)

func _draw_bolt(pos: Vector2) -> void:
	# _draw_bolt_v2
	# 上一版是"从 pos 往后 65px 的等宽亮条"，高速飞行时看起来就是一根黄色激光笔。
	# 改成彗星：尾巴收成一个尖、头部圆而亮，越往尾巴越透明。
	# 关键是"宽度沿轴向渐变"——等宽的东西永远不会像飞行物。
	var dir: Vector2 = _velocity_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var head_r: float = _radius
	var tail: float = maxf(_trail_len * 0.8, head_r * 3.0)

	# 尾巴：一串从大到小、从亮到透的圆，从尾尖排到弹头。
	# 不用多边形是因为 draw_colored_polygon 是硬边填充，
	# 之前那个等腰三角形在暗场上能清楚看到两条直边，像贴了个纸片三角。
	# 叠圆反而没有边——因为圆之间是连续过渡的。
	var steps := 9
	for i in range(steps):
		var t: float = float(i) / float(steps - 1)      # 0 = 尾尖, 1 = 弹头
		var cpos: Vector2 = pos - dir * tail * (1.0 - t)
		var r: float = head_r * (0.18 + 0.92 * t * t)
		var c: Color = _glow
		c.a = 0.055 + 0.28 * pow(t, 1.7)
		draw_circle(cpos, r, c)
	# 一条贯通的细芯，让整条尾巴读作"一道光束"而不是"一串珠子"
	draw_line(pos - dir * tail * 0.92, pos, _color.lightened(0.1), head_r * 0.34, true)

	# 弹头：两层圆 + 一个高光点，飞行物必须有"头"
	var hp: Vector2 = pos + dir * head_r * 0.30
	draw_circle(hp, head_r * 0.95, _glow)
	draw_circle(hp, head_r * 0.66, _color.lightened(0.25))
	draw_circle(hp + Vector2(-head_r * 0.18, -head_r * 0.20), head_r * 0.34,
		Color(1.0, 0.98, 0.92, 0.85))


func _draw_glob(pos: Vector2) -> void:
	var pulse: float = 1.0 + sin(_pulse_time * 15.0) * 0.08
	var r: float = _radius * 1.9 * pulse

	# 外发光三层
	for i in 3:
		var rr: float = r * (1.0 + float(i) * 0.55)
		var c: Color = _glow
		c.a = 0.13 - float(i) * 0.04
		draw_circle(pos, rr, c)

	draw_circle(pos, r, _color)
	draw_circle(pos, r * 0.78, _color.lightened(0.12))
	# 高光偏左上，光源方向统一
	draw_circle(pos + Vector2(-r * 0.32, -r * 0.34), r * 0.26, _glow)
	# 边缘暗环，糖浆才有厚度
	draw_arc(pos, r, 0.0, TAU, 20, Color(_color.darkened(0.25).r, _color.darkened(0.25).g,
		_color.darkened(0.25).b, 0.45), 1.2, true)


func _draw_cleaver(pos: Vector2) -> void:
	# 焦糖重刃：一颗旋转的厚月牙 + 金色拖尾。
	# 速度比另外两位慢（820），所以"慢而厚"必须从体积上看出来：
	# 刀身外沿 2.75 倍弹半径，刃口亮、刃背暗，两头收尖像真的弯刀。
	var dir: Vector2 = _velocity_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var r: float = maxf(_radius, 4.0)
	var tail: float = maxf(_trail_len, 30.0)

	# 拖尾：宽而短的烟带，越往尾越淡
	for i in 8:
		var t: float = float(i) / 7.0
		var p: Vector2 = pos - dir * tail * (1.0 - t)
		var cg: Color = _glow
		cg.a = 0.055 + 0.20 * t * t
		draw_circle(p, r * (0.55 + 0.95 * t), cg)

	# 月牙：绕自身中心旋转；两头用 sin 收尖
	var angle: float = _rot_angle * 0.85 + dir.angle() * 0.35
	var outer: float = r * 2.75
	var inner: float = r * 1.55
	var span: float = PI * 0.95
	var seg: int = 16
	var pts_o := PackedVector2Array()
	var pts_i := PackedVector2Array()
	for i in range(seg + 1):
		var t: float = float(i) / float(seg)
		var a: float = angle - span * 0.5 + span * t
		var taper: float = sin(t * PI)
		pts_o.append(pos + Vector2(cos(a), sin(a)) * outer * (0.62 + 0.38 * taper))
		pts_i.append(pos + Vector2(cos(a), sin(a)) * inner * (0.30 + 0.70 * taper))

	# 刃身：外沿三层叠出"金边 + 白热芯"
	draw_polyline(pts_o, Color(_glow.r, _glow.g, _glow.b, 0.40), r * 2.05, true)
	draw_polyline(pts_o, _color, r * 1.05, true)
	draw_polyline(pts_o, _color.lightened(0.45), r * 0.34, true)
	# 刃背：内沿一道暗金，给出厚度（不是一片纸）
	draw_polyline(pts_i, Color(_color.r * 0.56, _color.g * 0.40, _color.b * 0.22, 0.88),
		r * 0.52, true)
	# 刀尖高光
	draw_circle(pos + (pts_o[0] - pos) * 0.94, r * 0.36, Color(1.0, 0.96, 0.86, 0.95))
	draw_circle(pos + (pts_o[seg] - pos) * 0.94, r * 0.30, Color(1.0, 0.92, 0.78, 0.85))
	# 中心轴：一颗小小的糖晶，让旋转有参照物
	draw_circle(pos, r * 0.50, _glow)
	draw_circle(pos, r * 0.24, Color(1.0, 0.98, 0.92, 0.9))


func _draw_star(pos: Vector2) -> void:
	# 芙蕾的糖霜星屑：粉白四芒星 + 星屑拖尾。
	# 头是一颗会转的四芒星（两枚细长菱形交叉），尾是逐渐变小的星屑与柔光带。
	var dir: Vector2 = _velocity_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var r: float = maxf(_radius, 3.0)
	var tail: float = maxf(_trail_len, r * 3.0)
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	# 拖尾柔光带
	for i in 9:
		var t: float = float(i) / 8.0
		var p: Vector2 = pos - dir * tail * (1.0 - t)
		var cg: Color = _glow
		cg.a = 0.045 + 0.26 * t * t
		draw_circle(p, r * (0.25 + 0.72 * t), cg)
	# 星屑：沿尾摆 5 颗菱形小晶片，越近弹头越亮
	for i in 5:
		var t: float = float(i) / 4.5
		var p: Vector2 = pos - dir * tail * t + perp * sin(t * 7.0 + _rot_angle) * r * 0.55
		var s: float = r * (0.24 + 0.34 * (1.0 - t))
		var c: Color = _glow
		c.a = 0.30 + 0.45 * (1.0 - t)
		draw_colored_polygon(PackedVector2Array([
			p + dir * s * 1.6, p + perp * s * 0.8,
			p - dir * s * 1.6, p - perp * s * 0.8,
		]), c)

	# 头部柔光
	var halo: Color = _glow
	halo.a = 0.34
	draw_circle(pos, r * 2.05, halo)

	# 四芒星：两枚菱形交叉，长轴随 _rot_angle 旋转
	var a0: float = _rot_angle
	for k in 2:
		var ang: float = a0 + float(k) * PI * 0.5
		var u := Vector2(cos(ang), sin(ang))
		var v := Vector2(-u.y, u.x)
		var long_arm: float = r * (2.65 if k == 0 else 1.72)
		var half_w: float = r * (0.60 if k == 0 else 0.42)
		draw_colored_polygon(PackedVector2Array([
			pos + u * long_arm, pos + v * half_w,
			pos - u * long_arm, pos - v * half_w,
		]), _glow if k == 1 else _color)
	# 白热核
	draw_circle(pos, r * 0.62, _color.lightened(0.35))
	draw_circle(pos, r * 0.32, Color(1.0, 1.0, 1.0, 0.96))


func _draw_dart(pos: Vector2) -> void:
	# 慕斯的太妃糖针：细长飞针 + 双线速度尾。
	# 快（1400）所以尾巴要足够长才看得见"它从哪来"；针身窄而锐，不抢画面。
	var dir: Vector2 = _velocity_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var r: float = maxf(_radius, 2.4)
	var tail: float = maxf(_trail_len, 30.0)
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	# 尾迹：内亮外淡两条叠线 + 一道很淡的宽光
	draw_line(pos - dir * tail, pos, Color(_glow.r, _glow.g, _glow.b, 0.16), r * 1.7, true)
	draw_line(pos - dir * tail * 0.92, pos, Color(_glow.r, _glow.g, _glow.b, 0.32), r * 0.86, true)
	draw_line(pos - dir * tail * 0.78, pos, Color(_color.r, _color.g, _color.b, 0.58), r * 0.42, true)

	# 侧翼细线：两条向后掠的翼线，跑起来像一支箭
	for s in [-1.0, 1.0]:
		var p1: Vector2 = pos - dir * tail * 0.50 + perp * s * r * 1.05
		var p2: Vector2 = pos - dir * r * 0.2 + perp * s * r * 0.42
		draw_line(p1, p2, Color(_color.r, _color.g, _color.b, 0.62), maxf(1.2, r * 0.28), true)

	# 箭头：细长菱形 + 更亮的内芯
	draw_colored_polygon(PackedVector2Array([
		pos + dir * r * 3.1, pos + perp * r * 0.88,
		pos - dir * r * 1.25, pos - perp * r * 0.88,
	]), _color)
	draw_colored_polygon(PackedVector2Array([
		pos + dir * r * 2.25, pos + perp * r * 0.40,
		pos - dir * r * 0.85, pos - perp * r * 0.40,
	]), _glow)
	draw_circle(pos + dir * r * 0.55, r * 0.46, Color(1.0, 1.0, 1.0, 0.95))
