class_name Arena
extends Node2D
## 场地危害：糖泉（DireTide 的糖浆从地里顶出来）。
##
## 状态机骨架来自本地模型（预警 → 喷发 → 糖珠落回），逻辑是对的，我保留。
## 视觉层我整个重写了两次，踩到两个真 bug 记在这里：
##
## 1. 它原来用 draw_polyline 画正圆环、还在 _draw() 里跑物理积分，
##    结果是一张"拿粉笔在地上画的圈"，而且帧率一抖糖珠就开始漂。
## 2. 我第一版套了个 top_level 的 holder，又给 SkillFx 的静态件传了 Vector2.ZERO——
##    那些件内部用的是 global_position，于是整组特效被扔到世界原点，
##    画面上只剩一个看不清的小点。现在统一：parent 一律 self，坐标一律世界坐标。
##
## 三段：
##   预警 1.15s —— 地面积一块暗糖渍 + 一圈热红边线 + 一道向内收的环（收进来=要爆）
##                 + 中心鼓一个糖泡（越鼓越大=压力在涨）
##   喷发 0.32s —— 糖浆柱顶起来 + 地面冲击环 + 四散糖珠
##   余韵       —— 地上留一滩湿糖渍慢慢渗进土里

signal hazard(pos: Vector2, radius: float, dmg: float)

const SQ := 0.55
const SUGAR := Color(1.0, 0.62, 0.20)
const HOT := Color(1.0, 0.88, 0.58)
const SYRUP := Color(0.30, 0.09, 0.04)
const WET := Color(0.14, 0.05, 0.03)
const RIM := Color(1.0, 0.34, 0.14)

var world := Rect2(Vector2.ZERO, Vector2(2600, 1700))
var active := true
var interval := Vector2(3.4, 6.0)
var warn_dur := 1.15
var radius := 96.0
var dmg := 15.0
var max_alive := 3

static var _tex_jet: Texture2D = null

var _hero: Node2D = null
var _timer := 2.4
var _live := 0


func setup(w: Rect2, target: Node2D) -> void:
	world = w
	_hero = target


func _ready() -> void:
	# --gey：只为截图验收（把一口泉直接按在主角旁边，并停掉随机刷）
	if "--gey" in OS.get_cmdline_user_args():
		active = false
		await get_tree().process_frame
		var at := Vector2(800, 500)
		if _hero != null:
			at = _hero.global_position + Vector2(-30, -150)
		gush(at)


func _process(delta: float) -> void:
	if not active:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(interval.x, interval.y)
		if _live < max_alive:
			gush(_pick())


## 只在主角"够得着但不在脚下"的环里下泉：太远了玩家看不见，太近了躲不开。
func _pick() -> Vector2:
	var origin := _hero.global_position if _hero != null else world.get_center()
	for _i in range(8):
		var a := randf_range(0.0, TAU)
		var d := randf_range(150.0, 420.0)
		var p := origin + Vector2(cos(a), sin(a) * 0.7) * d
		if world.grow(-160.0).has_point(p):
			return p
	return origin + Vector2(220, 0)


# ---------------------------------------------------------------- 一次糖泉
func gush(p: Vector2) -> void:
	_live += 1
	var k := radius / (SkillFx.RING_PX * 0.5 * SkillFx.RING_AT)

	# 1) 预警区：直接用 Telegraph（Boss 砸地在用的那套），只把主色调成糖橙。
	#    我自己那一版"软光斑当填充"是错的：软纹理的边界是渐隐的，
	#    看起来像一团雾，读不出"这条线里会挨打"。预警必须有硬边界。
	#    已经踩过的坑在这复述一遍，省得下次再画一遍：正圆要按 SQ 压扁，
	#    内填充要"从中心涨到边界"，不能是扇形扫角。
	Telegraph.warn(self, p, radius, warn_dur, "slam", Vector2.RIGHT, SUGAR)

	# 2) 中心糖泡：从小鼓到大，压力在涨。
	#    这个是"糖泉"和"Boss 砸地"的区别所在——地面在鼓，不只是变红。
	var bubble := _dot(p + Vector2(0, -8), Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0),
		radius * 0.62, 0.92, true)
	var bfull := bubble.scale
	bubble.scale = bfull * 0.22
	var bt := bubble.create_tween()
	bt.set_parallel(true)
	bt.tween_property(bubble, "modulate:a", 0.95, 0.24)
	bt.tween_property(bubble, "scale", bfull, warn_dur)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# 5) 到点引爆
	var wt2 := create_tween()
	wt2.tween_interval(warn_dur)
	wt2.tween_callback(func() -> void:
		_burst(p)
		hazard.emit(p, radius, dmg)
		_live -= 1
		bubble.queue_free()
	)


func _burst(p: Vector2) -> void:
	# 糖浆柱：一条带 width_curve 的 Line2D —— 下粗上细，靠曲线收窄，不靠贴图。
	# 这一块改了三版，每一版的问题都记着：
	#   ① 软光斑整体上移          → 一颗悬在圈上的灯泡
	#   ② 软光斑纵向拉伸          → 中心最亮、两头虚，读作一道细光束
	#   ③ 一串递减软圆叠起来      → 每颗的亮芯只有直径的 1/4，叠出来是一串珠子
	# 线才是柱。width_curve 让宽度从根到梢连续衰减，两端圆头，边上没有硬角。
	# 柱高必须明显大于地面圈的直径，否则读作"地上鼓起一个包"而不是"喷起来"。
	# 半径 96 的圈在地上是 192px 宽，柱高 181px 时两者接近 1:1，完全没有高度感。
	var col_h := radius * 2.45
	var base_w := radius * 0.92

	# 三层柱：外层深糖浆定形、中层糖色发亮、内芯白热透光。
	# 只做两层时，柱体在暗战场上读作"一团半透明的橙雾"——
	# 因为最亮的那层也就 0.34 的 alpha，而背景本来就黑。
	# 内芯用 ADD 混合并且很窄，才有"里面有光透出来"的实感；外层保持普通混合，柱体才挡得住地面。
	_jet(p, col_h * 1.10, base_w * 1.42, 1.0, Color(0.58, 0.22, 0.07, 0), 0.42)
	_jet(p, col_h * 1.02, base_w * 0.86, 1.0, Color(0.98, 0.58, 0.18, 0), 0.36)
	_jet(p, col_h * 0.94, base_w * 0.38, 1.0, Color(1.00, 0.94, 0.74, 0), 0.30, true)

	# 罐口：柱根那一块被顶开的地面
	var mouth := _dot(p, Color(HOT.r, HOT.g, HOT.b, 0.0), radius * 1.05, 0.34, true)
	var mt := mouth.create_tween()
	mt.set_parallel(true)
	mt.tween_property(mouth, "modulate:a", 0.85, 0.04)
	mt.tween_property(mouth, "scale", mouth.scale * 1.35, 0.22)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mt.chain().tween_property(mouth, "modulate:a", 0.0, 0.18)
	mt.chain().tween_callback(mouth.queue_free)

	# 地面冲击环 + 撞击霾
	var k := radius / (SkillFx.RING_PX * 0.5 * SkillFx.RING_AT)
	var wave := SkillFx._ring(self, p, Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0), radius * 0.45, SQ)
	var wv := wave.create_tween()
	wv.set_parallel(true)
	wv.tween_property(wave, "modulate:a", 0.95, 0.04)
	wv.tween_property(wave, "scale", Vector2(k * 1.4, k * 1.4 * SQ), 0.34)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wv.chain().tween_property(wave, "modulate:a", 0.0, 0.16)
	wv.chain().tween_callback(wave.queue_free)
	SkillFx._haze(self, p, SUGAR, radius * 2.3, 0.30, 0.42)

	# 四散糖珠
	Fx.burst(self, p, SUGAR, 24, 330.0)
	Fx.burst(self, p + Vector2(0, -26), HOT, 10, 200.0)
	Fx.smoke(self, p, SYRUP, radius * 0.5)

	# 甩上去的糖珠一颗颗落回地面（重力靠 tween 的加速曲线顶上）
	for i in range(7):
		var a := randf_range(-PI, 0.0)
		var dst := Vector2(cos(a), -sin(a) * 0.9) * randf_range(60.0, radius * 1.5)
		var drop := _dot(p + Vector2(0, -radius * 1.05),
			Color(HOT.r, HOT.g, HOT.b, 0.95), 14.0, 1.0, true)
		var dt := drop.create_tween()
		dt.set_parallel(true)
		dt.tween_property(drop, "position", p + dst, randf_range(0.30, 0.46))\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		dt.tween_property(drop, "scale", Vector2(drop.scale.x * 0.7, drop.scale.y * 1.6), 0.20)
		dt.chain().set_parallel(true)
		dt.tween_property(drop, "modulate:a", 0.0, 0.18)
		dt.tween_property(drop, "scale", Vector2(drop.scale.x * 1.5, drop.scale.y * 0.3), 0.18)
		dt.chain().tween_callback(drop.queue_free)

	# 余韵：一滩湿糖渍慢慢渗进土里
	var residue := _dot(p, Color(WET.r, WET.g, WET.b, 0.0), radius * 1.6, SQ, false)
	var rt := residue.create_tween()
	rt.tween_property(residue, "modulate:a", 0.80, 0.10)
	rt.tween_interval(1.3)
	rt.tween_property(residue, "modulate:a", 0.0, 1.7)
	rt.tween_callback(residue.queue_free)


## 糖浆柱用的软柱贴图：横向高斯衰减 + 纵向"下实上虚"，并且越靠下越宽。
## 为什么不用 Line2D：它是填充多边形，边是硬的。上一版喷出来就是一个白三角。
## 为什么不用软圆叠：每颗的亮芯只有直径的 1/4，叠出来是一串珠子。
## 柱体必须"有宽度曲线、且边缘渐隐"，这只有程序化贴图能做到。
static func _jet_tex() -> Texture2D:
	if _tex_jet != null:
		return _tex_jet
	var w := 64
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)      # 0 = 柱梢，1 = 柱根
		var sigma := 0.085 + 0.34 * v         # 越靠下越粗
		for x in range(w):
			var u := float(x) / float(w - 1) - 0.5
			var d := u / sigma
			var a := exp(-d * d) * pow(v, 0.42)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_tex_jet = ImageTexture.create_from_image(img)
	img.save_png("res://shots/jettex.png")
	var mid: float = img.get_pixel(w / 2, int(h * 0.75)).a
	print("[JETTEX] size=", img.get_width(), "x", img.get_height(), " mid_a=", mid,
		" top_a=", img.get_pixel(w / 2, 2).a, " bot_a=", img.get_pixel(w / 2, h - 2).a)
	return _tex_jet


## 一道从地面往上喷的柱。
## 锚点在底部：centered=false + offset 把贴图的"下边中点"对到节点原点，
## 于是 scale.y 就是"从土里长多高"，不会像居中缩放那样上下同时冒。
func _jet(p: Vector2, h: float, w: float, peak: float, color: Color, fade: float,
		additive: bool = false) -> void:
	var tx := _jet_tex()
	var s := Sprite2D.new()
	s.texture = tx
	s.centered = false
	s.offset = Vector2(-float(tx.get_width()) * 0.5, -float(tx.get_height()))
	s.top_level = true
	s.z_index = 43
	s.scale = Vector2(w / float(tx.get_width()), 0.06)
	s.modulate = color
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
	add_child(s)
	s.global_position = p
	print("[JET] h=", h, " w=", w, " scale=", s.scale, " gp=", s.global_position,
		" off=", s.offset, " z=", s.z_index, " a=", s.modulate.a, " top=", s.top_level,
		" tex=", tx.get_width(), "x", tx.get_height())

	var t := s.create_tween()
	t.set_parallel(true)
	t.tween_property(s, "modulate:a", peak, 0.03)
	t.tween_property(s, "scale:y", h / float(tx.get_height()), 0.11)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().set_parallel(true)
	t.tween_property(s, "scale", Vector2(w * 1.7 / float(tx.get_width()),
		h * 0.66 / float(tx.get_height())), fade)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(s, "modulate:a", 0.0, fade)
	t.chain().tween_callback(s.queue_free)


## 压扁的软圆斑。additive=true 走 ADD（发光），false 走普通混合（能压暗地面）。
func _dot(pos: Vector2, color: Color, size: float, squash: float,
		additive: bool) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = SkillFx._dot_tex()
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
	s.top_level = true
	s.z_index = 42
	s.scale = Vector2(size / SkillFx.DOT_PX, size / SkillFx.DOT_PX * squash)
	s.modulate = color
	add_child(s)
	s.global_position = pos
	return s
