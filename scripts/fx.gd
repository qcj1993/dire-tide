class_name Fx
extends Node2D

static var _cached_texture: Texture2D = null

# ---------------------------------------------------------------- 同屏特效预算
# 高波次（30 波以后已经是满档）时一帧里可能同时发生：
#   刷出一圈小兵（每只一圈尘）、AoE 一次清掉 10+ 只（每只爆一簇+冲击环）、
#   英雄连续命中（每次爆点+火花+刀光）、Boss 技能……
# 每个都在 new GPUParticles2D / Line2D / Sprite2D。不封顶的话同屏一次性节点
# 能堆到两三百个，手机上（尤其 GL 兼容 / 低端机）就是掉帧和发热。
#
# 所以 Fx 工厂统一记两本账：
#   SOFT：超过后只“削”不“砍”——粒子数按 55% 出，高频小件（脚步尘）开始让位；
#   HARD：超过后普通特效直接不出（记 skipped）；
#         带 prio 的（玩家技能 / Boss 招式 / 首领击杀 / 糖罐结算）缩到最小规模继续出，
#         保证“重要的反馈不消失”，只有到 PRO 硬线才压到 4 粒。
# 计数靠 tree_exiting 归还：节点被 queue_free 离开场景树就扣回去，
# 不需要谁记得手动减，也不依赖 GPUParticles2D.finished（它在本项目里不发）。
const SOFT_PARTICLES := 20          # 粒子发射器“软线”：超过开始削
const HARD_PARTICLES := 36          # 普通特效“硬线”：超过不再出
const HARD_PARTICLES_PRIO := 60     # 带 priority 的硬线（只压到最少粒子，不消失）
const SOFT_NODES := 72              # 全部 Fx 一次性节点软线
const HARD_NODES := 128             # 普通特效节点硬线
const PRIO_NODE_SLACK := 28         # priority 特效在硬线之上额外允许的节点数

static var _live_nodes := 0
static var _live_emit := 0
static var _peak_nodes := 0
static var _peak_emit := 0
static var _spawned := 0
static var _thinned := 0
static var _skipped := 0


static func _on_node_exit(is_emitter: int) -> void:
	_live_nodes = maxi(0, _live_nodes - 1)
	if is_emitter != 0:
		_live_emit = maxi(0, _live_emit - 1)


static func _track(n: Node, emitter: bool) -> void:
	_live_nodes += 1
	if emitter:
		_live_emit += 1
	_peak_nodes = maxi(_peak_nodes, _live_nodes)
	_peak_emit = maxi(_peak_emit, _live_emit)
	_spawned += 1
	n.tree_exiting.connect(_on_node_exit.bind(1 if emitter else 0))


## 场景重开时清掉统计（峰值/削/跳过）。live 计数不在这里清零：
## 旧场景尚未释放的节点会通过 tree_exiting 自己归还，硬清反而会变负。
static func reset_stats() -> void:
	_peak_nodes = 0
	_peak_emit = 0
	_spawned = 0
	_thinned = 0
	_skipped = 0


## 同屏特效压力 0~1（1 = 已到普通特效硬线）。
static func pressure() -> float:
	var p := maxf(float(_live_emit) / float(HARD_PARTICLES),
		float(_live_nodes) / float(HARD_NODES))
	return clampf(p, 0.0, 1.0)


static func stats() -> Dictionary:
	return {
		"live_nodes": _live_nodes,
		"live_emit": _live_emit,
		"peak_nodes": _peak_nodes,
		"peak_emit": _peak_emit,
		"spawned": _spawned,
		"thinned": _thinned,
		"skipped": _skipped,
		"soft_emit": SOFT_PARTICLES,
		"hard_emit": HARD_PARTICLES,
		"hard_emit_prio": HARD_PARTICLES_PRIO,
		"soft_nodes": SOFT_NODES,
		"hard_nodes": HARD_NODES,
	}


## 给高频装饰类（AttackFx 的闪光/刀光/星芒）用：过载直接放弃，返回 true。
## 弹道本身、伤害结算、顿帧这些逻辑层不受影响，只少一层装饰光。
static func drop() -> bool:
	if _live_nodes >= HARD_NODES or _live_emit >= HARD_PARTICLES:
		_skipped += 1
		return true
	return false


## 计算这一发实际出多少粒；返回 0 表示整发跳过。
static func _thin(count: int, prio: bool) -> int:
	if prio:
		if _live_emit >= HARD_PARTICLES_PRIO or _live_nodes >= HARD_NODES + PRIO_NODE_SLACK:
			_thinned += 1
			return mini(count, 4)
		if _live_emit >= HARD_PARTICLES:
			_thinned += 1
			return maxi(4, int(round(float(count) * 0.5)))
		if _live_emit >= SOFT_PARTICLES:
			_thinned += 1
			return maxi(4, int(round(float(count) * 0.7)))
		return count
	if _live_emit >= HARD_PARTICLES or _live_nodes >= HARD_NODES:
		_skipped += 1
		return 0
	if _live_emit >= SOFT_PARTICLES or _live_nodes >= SOFT_NODES:
		_thinned += 1
		return maxi(4, int(round(float(count) * 0.55)))
	return count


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


static func burst(parent: Node, pos: Vector2, color: Color, count: int = 18,
		power: float = 260.0, prio: bool = false) -> void:
	var amt := _thin(count, prio)
	if amt <= 0:
		return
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
	p.amount = amt
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	_track(p, true)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func ring(parent: Node, pos: Vector2, color: Color, radius: float = 120.0,
		dur: float = 0.35, prio: bool = false) -> void:
	if not prio and (_live_nodes >= HARD_NODES or _live_emit >= HARD_PARTICLES):
		_skipped += 1
		return
	if prio and _live_nodes >= HARD_NODES + PRIO_NODE_SLACK:
		_skipped += 1
		return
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
	_track(line, false)
	var tween := line.create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "scale", Vector2(radius / 0.1, radius / 0.1), dur)
	tween.tween_property(line, "modulate:a", 0.0, dur)
	tween.chain().tween_callback(line.queue_free)

static func spark(parent: Node, pos: Vector2, dir: Vector2, color: Color,
		prio: bool = false) -> void:
	var amt := _thin(12, prio)
	if amt <= 0:
		return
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
	p.amount = amt
	p.lifetime = 0.22
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	_track(p, true)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func smoke(parent: Node, pos: Vector2, color: Color, radius: float = 40.0,
		z: int = -50, prio: bool = false) -> void:
	# 教训：这张图是 64px 的软光斑，scale 1.5~3.0 单颗就是 96~192px，
	# 16 颗叠起来直接糊成一大片褐云，把角色和特效全遮了。
	# 另外 z 默认放在单位下面（-50，地面 -100 之上）：尘土是"从脚下扬起来的"，
	# 盖在角色脸上一眼假。
	var amt := _thin(9, prio)
	if amt <= 0:
		return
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
	p.amount = amt
	p.lifetime = 0.95
	p.one_shot = true
	p.explosiveness = 0.75
	p.top_level = true
	p.position = pos
	p.z_index = z
	parent.add_child(p)
	_track(p, true)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func step(parent: Node, pos: Vector2, size: float, prio: bool = false) -> void:
	# 落脚扬尘：一个软光斑放大淡出。
	# 这一步每一次落脚都要出，绝不能用 GPUParticles —— 那是每帧几毫秒的代价。
	# 一张 64px 软点 + 一个 tween，成本可以忽略，但"有脚步"立刻就不像平移了。
	# 同屏特效多的时候（高波次一群兵在走）脚步尘最先让位：省的是几十个常驻 Sprite2D。
	# 主角的脚步（prio）多留一档：玩家自己的动作不能被杂兵的尘挤没。
	if prio:
		if _live_nodes >= HARD_NODES:
			_skipped += 1
			return
	elif _live_nodes >= SOFT_NODES or _live_emit >= SOFT_PARTICLES:
		_skipped += 1
		return
	var sp := Sprite2D.new()
	sp.texture = _dot_texture()
	sp.z_index = -40
	sp.scale = Vector2(size, size * 0.42) / 64.0
	sp.modulate = Color(0.62, 0.56, 0.46, 0.30)
	parent.add_child(sp)
	_track(sp, false)
	sp.global_position = pos
	var t := sp.create_tween()
	t.set_parallel(true)
	t.tween_property(sp, "scale", Vector2(size * 2.1, size * 0.9) / 64.0, 0.34)
	t.tween_property(sp, "modulate:a", 0.0, 0.34)
	t.chain().tween_callback(sp.queue_free)


static func pickup(parent: Node, pos: Vector2, color: Color, prio: bool = false) -> void:
	var amt := _thin(14, prio)
	if amt <= 0:
		return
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
	p.amount = amt
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	_track(p, true)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)

static func nova(parent: Node, pos: Vector2, color: Color, radius: float = 160.0,
		prio: bool = false) -> void:
	# 快速扩张亮环
	if not prio and (_live_nodes >= HARD_NODES or _live_emit >= HARD_PARTICLES):
		_skipped += 1
		return
	var amt := _thin(24, prio)
	if amt <= 0:
		return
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
	_track(line, false)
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
	p.amount = amt
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 1.0
	p.top_level = true
	p.position = pos
	p.z_index = 60
	parent.add_child(p)
	_track(p, true)
	p.emitting = true
	auto_free(p, p.lifetime + 0.30)
