import io

p = 'scripts/projectile.gd'
s = io.open(p, encoding='utf-8').read()

head = s.split('func _draw_bolt')[0]

tail = '''func _draw_bolt(pos: Vector2) -> void:
	# 原实现用一个硬边 draw_rect 当光晕，画面上会出现一个方块框。
	# 改成多层递减的胶囊 + 锥形弹头。
	var dir: Vector2 = _velocity_dir
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	var length: float = _trail_len * 1.9
	var p1: Vector2 = pos - dir * length
	var p2: Vector2 = pos + dir * _radius * 0.35

	for i in 4:
		var w: float = _radius * (0.55 + float(i) * 0.62)
		var c: Color = _glow
		c.a = 0.11 - float(i) * 0.023
		draw_colored_polygon(PackedVector2Array([
			p1 + perp * w * 0.25, p2 + perp * w,
			p2 - perp * w, p1 - perp * w * 0.25]), c)

	draw_colored_polygon(PackedVector2Array([
		p1 + perp * _radius * 0.14, p2 + perp * _radius * 0.85,
		p2 - perp * _radius * 0.85, p1 - perp * _radius * 0.14]), _color)
	draw_line(p1, p2, _glow, _radius * 0.32, true)
	draw_circle(p2, _radius * 0.52, _glow)


func _draw_glob(pos: Vector2) -> void:
	var pulse: float = 1.0 + sin(_pulse_time * 15.0) * 0.08
	var r: float = _radius * 1.25 * pulse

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
	draw_arc(pos, r, 0.0, TAU, 20, _color.darkened(0.45), 1.4, true)


func _draw_cleaver(pos: Vector2) -> void:
	var dir: Vector2 = _velocity_dir
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var angle: float = dir.angle() + _rot_angle
	var arc_radius: float = _radius * 2.6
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
	draw_polyline(pts, _color, _radius * 0.62, true)
	# 刃口高光
	draw_polyline(pts, _glow, _radius * 0.20, true)
	draw_circle(pos, _radius * 0.45, _glow)
'''

io.open(p, 'w', encoding='utf-8').write(head + tail)
print('projectile.gd: 绘制层已重写（去掉硬边矩框、加大形态）')
