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
	
	if _homing > 0.0 and _target != null and _target.is_inside_tree():
		var target_pos = _target.global_position
		var dir_to_target = (target_pos - _current_pos).normalized()
		if dir_to_target != Vector2.ZERO:
			var lerp_factor = clampf(_homing * delta * 6.0, 0.0, 1.0)
			_velocity_dir = _velocity_dir.lerp(dir_to_target, lerp_factor).normalized()
			
		var dist_to_target = _current_pos.distance_to(target_pos)
		if dist_to_target < _radius + 2.0:
			_current_pos = target_pos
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
		_rot_angle += delta * 10.0
	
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
	var dir: Vector2 = _velocity_dir
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var angle: float = dir.angle() + _rot_angle
	var arc_radius: float = _radius * 4.2
	var start_angle: float = angle - PI / 3.2
	var end_angle: float = angle + PI / 3.2

	var pts := PackedVector2Array()
	for i in 13:
		var t: float = float(i) / 12.0
		var a: float = start_angle + (end_angle - start_angle) * t
		pts.append(pos + Vector2(cos(a), sin(a)) * arc_radius)

	# 光晕层
	for i in 2:
		var c: Color = _glow
		c.a = 0.14 - float(i) * 0.06
		draw_polyline(pts, c, _radius * (1.5 - float(i) * 0.6), true)
	# 刃身
	draw_polyline(pts, _color, _radius * 1.05, true)
	# 刃口高光
	draw_polyline(pts, _glow, _radius * 0.34, true)
	draw_circle(pos, _radius * 0.45, _glow)
