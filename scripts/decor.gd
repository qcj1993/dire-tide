extends Node2D
## 地面装饰层 —— 只在开场烘焙一次，之后恒为一个 Sprite2D。
##
## 为什么单独拉出来：这些草每丛 3~5 条 **抗锯齿折线**，320 丛就是 1200+ 条 polyline，
## 每条 AA polyline 在 GL 兼容渲染器里会拆成多个 draw call，
## 实测整场 4638 个 draw call、帧率 30。烘成一张贴图后是 1 个。
##
## 既然只花一帧，就干脆把"贴图感"一次性解决：
##   1) 颗粒噪点  —— 盖掉 AI 底图那种"水彩糊"的平滑感（最重要）
##   2) 暗斑      —— 打散均匀的底色，让地面有"脏"的层次
##   3) 裂纹/树根  —— 给地面方向性，不至于一片虚无
##   4) 碎石簇    —— 有受光面 + 投影的小物件，提供尺度参照
##   5) 草簇      —— 原有资产，压在最上层
## 全部低 alpha、低饱和：地面再好看也只是背景，
## 一旦它抢过角色，整张图就废了。

var world := Vector2(2600.0, 1700.0)
var rng := RandomNumberGenerator.new()
var _noise: Texture2D


func _ready() -> void:
	rng.seed = 20261211
	_noise = _make_noise()
	queue_redraw()


func _draw() -> void:
	if _noise != null:
		# 颗粒噪点：整张图铺一层 7% 的细噪，AI 底图的"糊"立马有了颗粒感
		draw_texture_rect(_noise, Rect2(Vector2.ZERO, world), true, Color(1, 1, 1, 0.075))

	_draw_stains()
	_draw_roots()
	_draw_trampled()
	_draw_syrup_pools()
	_draw_stones()
	_draw_debris()
	_draw_candy_scatter()
	_draw_grass()


# ---------------------------------------------------------------- 噪点
func _make_noise() -> Texture2D:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := rng.randf_range(0.25, 1.0)
			# 偶尔来一颗亮点，颗粒才不会死板
			if rng.randf() < 0.004:
				v = 1.5

			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- 暗斑
## 一块软暗斑。
## 为什么不用 draw_colored_polygon 画大椭圆：点数一少，半径 200 的"斑"
## 会露出十几段直边，在暗地上直接读成"贴了块菱形铁板"（截图里能看到
## 主角脚边那块硬边多边形）。软圆贴图中心实、边缘渐隐，没有边。
## 这张图 SkillFx 已经有（技能贴地用同一张），直接复用，不额外占显存。
func _soft(p: Vector2, rx: float, ry: float, col: Color) -> void:
	var tex := SkillFx._dot_tex()
	draw_texture_rect(tex, Rect2(p - Vector2(rx, ry), Vector2(rx, ry) * 2.0), false, col)


func _draw_stains() -> void:
	# 大块的深色淤积：泥地不可能是一整片均匀色
	for i in 240:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var rx := rng.randf_range(40.0, 210.0)
		var ry := rx * rng.randf_range(0.32, 0.60)
		var col := Color(0.10, 0.13, 0.09, rng.randf_range(0.05, 0.14))
		# 软圆在边缘已经衰减，视觉半径比几何半径小，所以放大 1.45 补回来
		_soft(p, rx * 1.45, ry * 1.45, col)
	# 少量偏亮的苔痕，给暗斑做对比（只有亮暗都有关才有层次）
	for i in 90:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var rx := rng.randf_range(30.0, 120.0)
		_soft(p, rx * 1.4, rx * 0.45 * 1.4,
			Color(0.34, 0.42, 0.20, rng.randf_range(0.035, 0.085)))


func _ellipse(c: Vector2, rx: float, ry: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		# 每点随机抖动一点，椭圆才不像"画上去的圈"
		var k := rng.randf_range(0.86, 1.12)
		pts.append(c + Vector2(cos(a) * rx * k, sin(a) * ry * k))
	return pts


# ---------------------------------------------------------------- 裂纹/树根
func _draw_roots() -> void:
	for i in 70:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var a := rng.randf() * TAU
		var seg := rng.randi_range(3, 6)
		var pts := PackedVector2Array([p])
		var cur := p
		var width := rng.randf_range(1.4, 3.2)
		for s in seg:
			a += rng.randf_range(-0.55, 0.55)
			cur += Vector2(cos(a), sin(a) * 0.6) * rng.randf_range(18.0, 52.0)
			pts.append(cur)
		draw_polyline(pts, Color(0.09, 0.10, 0.08, rng.randf_range(0.16, 0.34)),
			width, true)
		# 裂纹内侧的一点亮边，读起来是"裂开的缝"而不是"画的黑线"
		if rng.randf() < 0.4:
			draw_polyline(pts, Color(0.40, 0.38, 0.28, 0.10), 1.0, true)


# ---------------------------------------------------------------- 踩踏痕迹
## 地面不能"到处都是草"——宴席在这里开过、仗在这里打过，
## 中间那块地应该是被踩实、被糖浆泡过的。这一层只做"压实"，不除草。
func _draw_trampled() -> void:
	for i in 80:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var r := rng.randf_range(26.0, 92.0)
		_soft(p, r * 1.4, r * rng.randf_range(0.34, 0.56) * 1.4,
			Color(0.075, 0.070, 0.048, rng.randf_range(0.09, 0.22)))


# ---------------------------------------------------------------- 糖浆池
## 全场唯一"有镜面反光"的地面元素。
## 暗绿褐的地面上，一片湿漉漉的琥珀色糖浆立刻能把层次拉开——
## 它比再加一百块石头都有效，因为石头和地面的明度是同一个区间。
func _draw_syrup_pools() -> void:
	for i in 44:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var rx := rng.randf_range(24.0, 68.0)
		var ry := rx * rng.randf_range(0.28, 0.46)
		# 三层渐进过渡：单层淡外圈那版在暗地上还是硬边"地贴"，
		# 因为 alpha 0.14 太淡看不见。三层从 0.08→0.16→0.30 逐级收紧，
		# 边缘才真的像"渗进泥土"而不是"贴了张橙色纸"。
		# 分段数从 22~24 提到 40+：半径 96 的外圈在 24 段时每段弦长 25px，
		# 放大看就是"多边形水洼"。烘焙只做一次，多几十个顶点不值钱。
		draw_colored_polygon(_ellipse(p, rx * 1.42, ry * 1.42, 48),
			Color(0.26, 0.13, 0.035, 0.08))
		draw_colored_polygon(_ellipse(p, rx * 1.18, ry * 1.18, 44),
			Color(0.30, 0.145, 0.038, 0.16))
		# 池底：外圈深、内圈亮，读作"糖浆积在凹处"。主池降到 0.44，
		# 配合过渡层后不再是一整块实心橙色。
		draw_colored_polygon(_ellipse(p, rx, ry, 44), Color(0.34, 0.155, 0.036, 0.44))
		draw_colored_polygon(_ellipse(p + Vector2(0, -1.0), rx * 0.84, ry * 0.84, 40),
			Color(0.44, 0.225, 0.055, 0.56))
		# 上缘一条亮弧：糖浆黏、反光强，这条弧是"湿"与"干"的分界线
		var hi := PackedVector2Array()
		for k in 13:
			var a := PI * (0.16 + 0.56 * float(k) / 12.0)
			hi.append(p + Vector2(cos(a) * rx * 0.76, sin(a) * ry * 0.76))
		draw_polyline(hi, Color(1.0, 0.80, 0.40, 0.34), 2.0, true)
		# 镜面高光：一两个小亮点足够，多了就成"油亮"
		draw_circle(p + Vector2(-rx * 0.28, -ry * 0.32), rng.randf_range(1.6, 3.4),
			Color(1.0, 0.94, 0.74, 0.50))


# ---------------------------------------------------------------- 散落的糖
## 成簇而不是均匀撒：糖是"掉下来的"，不是"长在地上的"。
func _draw_candy_scatter() -> void:
	for cl in 30:
		var c0 := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		for i in rng.randi_range(4, 11):
			var p := c0 + Vector2(rng.randf_range(-56.0, 56.0), rng.randf_range(-22.0, 22.0))
			var r := rng.randf_range(2.2, 4.8)
			draw_circle(p + Vector2(0, 1.4), r * 0.92, Color(0.0, 0.0, 0.0, 0.34))
			draw_circle(p, r, Color(0.93, 0.67, 0.23, 0.92))
			draw_circle(p + Vector2(-r * 0.30, -r * 0.32), r * 0.40,
				Color(1.0, 0.93, 0.72, 0.80))


# ---------------------------------------------------------------- 碎石簇
func _draw_stones() -> void:
	for i in 130:
		var c := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var r := rng.randf_range(5.0, 16.0)
		# 投影：没有投影的石头是"贴纸"
		draw_colored_polygon(_ellipse(c + Vector2(r * 0.18, r * 0.42), r * 1.05, r * 0.42, 12),
			Color(0.02, 0.03, 0.02, 0.42))
		var pts := PackedVector2Array([
			c + Vector2(-r, r * 0.30),
			c + Vector2(-r * 0.42, -r * 0.86),
			c + Vector2(r * 0.55, -r * 0.62),
			c + Vector2(r, r * 0.36),
		])
		draw_colored_polygon(pts, Color(0.24, 0.24, 0.21, 0.92))
		# 受光面（左上）：统一光源方向，地上的东西才跟角色同一个世界
		draw_colored_polygon(PackedVector2Array([
			pts[0], pts[1], c + Vector2(r * 0.05, 0.0),
		]), Color(0.36, 0.35, 0.29, 0.75))


# ---------------------------------------------------------------- 骨屑/杂物
func _draw_debris() -> void:
	for i in 90:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var a := rng.randf() * TAU
		var l := rng.randf_range(7.0, 20.0)
		var d := Vector2(cos(a), sin(a) * 0.55) * l
		var col := Color(0.62, 0.58, 0.46, rng.randf_range(0.18, 0.42))
		draw_line(p, p + d, col, rng.randf_range(1.2, 2.4), true)
		draw_circle(p + d, rng.randf_range(1.0, 2.2), col)


# ---------------------------------------------------------------- 草
func _draw_grass() -> void:
	for i in 320:
		var p := Vector2(rng.randf() * world.x, rng.randf() * world.y)
		var h := rng.randf_range(9.0, 20.0)
		var base := Color(0.16, 0.26, 0.13, rng.randf_range(0.55, 0.95))
		for b in rng.randi_range(3, 5):
			var lean := rng.randf_range(-0.55, 0.55)
			var tip := p + Vector2(lean * h * 0.9, -h * rng.randf_range(0.6, 1.0))
			var mid := p + Vector2(lean * h * 0.35, -h * 0.5)
			draw_polyline(PackedVector2Array([p, mid, tip]), base, 1.6, true)
