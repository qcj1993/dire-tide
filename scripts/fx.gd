class_name Fx
extends Node2D

static var _cached_texture: Texture2D = null

static func _dot_texture() -> Texture2D:
	if _cached_texture != null:
		return _cached_texture
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_cached_texture = gt
	return _cached_texture

## 统一回收一次性粒子。
##
## 踩过的坑：原本靠 `p.finished.connect(p.queue_free)`，看起来很对，实测根本不发——
## 8 秒时场上 80 个 GPUParticles2D，30 秒涨到 278 个，每秒漏 11 个，
## 一局五分钟就是三千个节点，iOS 上必然掉帧直到被杀。
## 用定长 tween 回收：行为完全确定，成本只有一条 tween。
static func auto_free(n: Node, life: float) -> void:
	var t := n.create_tween()
	t.tween_interval(maxf(life, 0.05))
	t.tween_callback(n.queue_free)


static func _fade(pm: ParticleProcessMaterial) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture1D.new()
	t.gradient = g
	pm.color_ramp = t


static func burst(parent: Node, pos: Vector2, color: Color, count: int = 18, power: float = 260.0) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = power * 0.2
	pm.initial_velocity_max = power
	pm.gravity = Vector3(0, 0, 0)
	pm.scale_min = 0.10
	pm.scale_max = 0.24
	_fade(pm)
	pm.color = color
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	var p := GPUParticles2D.new()
	p.process_material = pm
	p.texture = _dot_texture()
	p.amount = count
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func ring(parent: Node, pos: Vector2, color: Color, radius: float = 120.0, dur: float = 0.35) -> void:
	var line := Line2D.new()
	line.width = 4.0
	line.default_color = color
	line.top_level = true
	line.position = pos
	line.z_index = 60
	var segments := 32
	for i in range(segments + 1):
		var angle := TAU * float(i) / float(segments)
		line.points.append(Vector2(cos(angle) * 0.1, sin(angle) * 0.1 * 0.45))
	parent.add_child(line)
	var tween := line.create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "scale", Vector2(radius / 0.1, radius / 0.1), dur)
	tween.tween_property(line, "modulate:a", 0.0, dur)
	tween.chain().tween_callback(line.queue_free)

static func spark(parent: Node, pos: Vector2, dir: Vector2, color: Color) -> void:
	var pm := ParticleProcessMaterial.new()
	var angle := dir.angle()
	pm.direction = Vector3(cos(angle), sin(angle), 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 320.0
	pm.initial_velocity_max = 520.0
	pm.gravity = Vector3(0, 0, 0)
	pm.scale_min = 0.08
	pm.scale_max = 0.16
	_fade(pm)
	pm.color = color
	var p := GPUParticles2D.new()
	p.process_material = pm
	p.texture = _dot_texture()
	p.amount = 12
	p.lifetime = 0.22
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func smoke(parent: Node, pos: Vector2, color: Color, radius: float = 40.0,
		z: int = -50) -> void:
	# 教训：这张图是 64px 的软光斑，scale 1.5~3.0 单颗就是 96~192px，
	# 16 颗叠起来直接糊成一大片褐云，把角色和特效全遮了。
	# 另外 z 默认放在单位下面（-50，地面 -100 之上）：尘土是"从脚下扬起来的"，
	# 盖在角色脸上一眼假。
	var dark_color := color.darkened(0.4)
	dark_color.a = 0.30
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 38.0
	pm.gravity = Vector3(0, -8, 0)
	pm.scale_min = 0.26
	pm.scale_max = 0.52
	_fade(pm)
	pm.color = dark_color
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.28
	var p := GPUParticles2D.new()
	p.process_material = pm
	p.texture = _dot_texture()
	p.amount = 9
	p.lifetime = 0.95
	p.one_shot = true
	p.explosiveness = 0.75
	p.top_level = true
	p.position = pos
	p.z_index = z
	parent.add_child(p)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func step(parent: Node, pos: Vector2, size: float) -> void:
	# 落脚扬尘：一个软光斑放大淡出。
	# 这一步每一次落脚都要出，绝不能用 GPUParticles —— 那是每帧几毫秒的代价。
	# 一张 64px 软点 + 一个 tween，成本可以忽略，但"有脚步"立刻就不像平移了。
	var sp := Sprite2D.new()
	sp.texture = _dot_texture()
	sp.z_index = -40
	sp.scale = Vector2(size, size * 0.42) / 64.0
	sp.modulate = Color(0.62, 0.56, 0.46, 0.30)
	parent.add_child(sp)
	sp.global_position = pos
	var t := sp.create_tween()
	t.set_parallel(true)
	t.tween_property(sp, "scale", Vector2(size * 2.1, size * 0.9) / 64.0, 0.34)
	t.tween_property(sp, "modulate:a", 0.0, 0.34)
	t.chain().tween_callback(sp.queue_free)


static func pickup(parent: Node, pos: Vector2, color: Color) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 60.0
	pm.initial_velocity_max = 120.0
	pm.gravity = Vector3(0, -40, 0)
	pm.scale_min = 0.12
	pm.scale_max = 0.26
	_fade(pm)
	pm.color = color
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 30.0
	pm.radial_accel_min = -200.0
	pm.radial_accel_max = -100.0
	var p := GPUParticles2D.new()
	p.process_material = pm
	p.texture = _dot_texture()
	p.amount = 14
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func nova(parent: Node, pos: Vector2, color: Color, radius: float = 160.0) -> void:
	# 快速扩张亮环
	var line := Line2D.new()
	line.width = 3.0
	line.default_color = color.lightened(0.3)
	line.top_level = true
	line.position = pos
	line.z_index = 60
	var segments := 32
	for i in range(segments + 1):
		var angle := TAU * float(i) / float(segments)
		line.points.append(Vector2(cos(angle) * 0.1, sin(angle) * 0.1 * 0.45))
	parent.add_child(line)
	var tween := line.create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "scale", Vector2(radius / 0.1, radius / 0.1), 0.25)
	tween.tween_property(line, "modulate:a", 0.0, 0.25)
	tween.chain().tween_callback(line.queue_free)
	# 慢速花瓣状迸射
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 80.0
	pm.initial_velocity_max = 200.0
	pm.gravity = Vector3(0, 0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	_fade(pm)
	pm.color = color
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 5.0
	var p := GPUParticles2D.new()
	p.process_material = pm
	p.texture = _dot_texture()
	p.amount = 24
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)
