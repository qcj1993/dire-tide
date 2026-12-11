extends Node2D
## 夜宴场景道具 —— 长桌、桌布、烛台、杯盏、椅子、糖罐。
##
## 为什么要有这一层：场地原本只有"草 + 碎石 + 暗斑"，那是一片荒地，不是宴席。
## 题目叫《夜宴暗潮》，如果画面里一张桌子都没有，"夜宴"就只是标题里的两个字。
##
## 画法约定（和糖罐、石像保持同一套透视）：
##   圆形一律压扁成 0.42~0.62 的椭圆，方体画"顶面 + 垂布"两层；
##   桌案必须是**矩形**——圆桌在暗场景里读不出是桌子，只会读成"红色大鼓"。
##
## 性能：整层一次性绘制后由外部烘焙成单张纹理（1 个 draw call）。
## 火焰不在这里画 —— 它要跳动，单独由 candle_flames.gd 维护。

var world := Vector2(2600.0, 1700.0)
var rng := RandomNumberGenerator.new()

# 蜡烛位置在 _draw 时算出来，火焰层要复用同一份坐标，所以存成静态表。
static var candle_spots: Array[Vector2] = []

# 桌布必须"暗到能当地板"，只有金线和烛火负责出彩。
# 第一版用 (0.40,0.09,0.13) 配 540 宽，屏幕顶部整片亮红，
# 既抢主角，又和 Boss 血条 / 技能预警的红色撞色——玩家会误读成危险区。
const C_CLOTH := Color(0.235, 0.052, 0.082)
const C_CLOTH_DARK := Color(0.125, 0.026, 0.042)
const C_CLOTH_LIT := Color(0.325, 0.088, 0.118)
const C_GOLD := Color(0.90, 0.70, 0.31)
const C_GOLD_DIM := Color(0.58, 0.44, 0.17)
const C_WOOD := Color(0.24, 0.155, 0.10)
const C_WOOD_LIT := Color(0.40, 0.27, 0.16)
const C_BRASS := Color(0.70, 0.52, 0.22)
const C_WAX := Color(0.93, 0.89, 0.79)
const C_SILVER := Color(0.50, 0.52, 0.56)


func _ready() -> void:
	rng.seed = 88511
	queue_redraw()


func _draw() -> void:
	candle_spots.clear()

	# 环绕战场摆四张：开局在屏幕左右两侧各有一张完整的桌，
	# 上下两张在跑动时进入视野。
	# 单摆一张"正后方主桌"是不行的：它要么被屏幕顶端切掉烛台（只剩一排钉子），
	# 要么贴到主角脚下（读作"站在桌子上"）。
	_table(Vector2(1300.0, 748.0), 380.0, true)
	_table(Vector2(830.0, 944.0), 282.0, false)
	_table(Vector2(1772.0, 940.0), 282.0, false)
	_table(Vector2(1300.0, 1300.0), 340.0, false)


# ---------------------------------------------------------------- 一张长桌
func _table(c: Vector2, w: float, grand: bool) -> void:
	var half := w * 0.5
	var depth := w * 0.21          # 桌面进深（压扁后）
	var cloth_h := 60.0 if grand else 46.0
	var lip := 10.0                # 桌沿厚度：缺了它，桌面就只是一摊颜色

	# 1) 落影：三层递减，边缘才不生硬
	for i in 3:
		var k := 1.0 + 0.045 * float(i)
		draw_rect(Rect2(c + Vector2(-half * k, -depth * k + 14.0),
			Vector2(w * k, depth * 2.0 * k)), Color(0.0, 0.0, 0.0, 0.16))

	# 2) 桌腿：只在垂布下摆下方露出一截。不画全，露出一点就够读作"底下有腿"
	for sx in [-1.0, 1.0]:
		for sy in [0.30, 0.86]:
			var lp: Vector2 = c + Vector2(sx * half * 0.88, depth * sy)
			draw_rect(Rect2(lp + Vector2(-4.0, 0.0), Vector2(8.0, cloth_h * 0.62 + 14.0)),
				C_WOOD.darkened(0.46))
			draw_rect(Rect2(lp + Vector2(-4.0, 0.0), Vector2(2.4, cloth_h * 0.62 + 14.0)),
				C_WOOD.lightened(0.10))

	# 3) 桌沿：同一矩形下移 lip 再铺一遍暗色，下缘就露出"板有厚度"
	draw_rect(Rect2(c + Vector2(-half, -depth + lip), Vector2(w, depth * 2.0)),
		C_CLOTH_DARK.darkened(0.42))

	# 4) 垂布：前边 + 左右两边。后边被桌面完全挡住，画了也是白画。
	_cloth_band(c + Vector2(-half, depth + lip), c + Vector2(half, depth + lip), cloth_h, 10)
	_cloth_band(c + Vector2(half, depth + lip), c + Vector2(half, -depth + lip + 8.0), cloth_h * 0.78, 4)
	_cloth_band(c + Vector2(-half, -depth + lip + 8.0), c + Vector2(-half, depth + lip), cloth_h * 0.78, 4)

	# 4b) 接地阴影：下摆落到地上，地面必须暗一圈。
	# 没有这一圈，桌布就是"贴"在地板上的纸片，而不是压在地上的布。
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-half - 8.0, depth + lip + cloth_h * 0.55),
		c + Vector2(half + 8.0, depth + lip + cloth_h * 0.55),
		c + Vector2(half + 18.0, depth + lip + cloth_h * 1.30),
		c + Vector2(-half - 18.0, depth + lip + cloth_h * 1.30),
	]), Color(0.0, 0.0, 0.0, 0.26))

	# 5) 桌面：矩形 + 一条上方的受光带
	draw_rect(Rect2(c + Vector2(-half, -depth), Vector2(w, depth * 2.0)), C_CLOTH)
	draw_rect(Rect2(c + Vector2(-half + 5.0, -depth + 3.0), Vector2(w - 10.0, depth * 1.05)), C_CLOTH_LIT)

	# 5b) 织纹：细密的横竖交叉线。
	# 纯色块在暗场景里读作"一块塑料板"，有了织纹才像布。
	# 线必须极低 alpha（0.05 左右）——再清楚一点就变成格子布了。
	var rows := int(depth * 2.0 / 5.0)
	for i in rows:
		var yy := -depth + 3.0 + float(i) * 5.0
		draw_line(c + Vector2(-half + 4.0, yy), c + Vector2(half - 4.0, yy),
			Color(0.0, 0.0, 0.0, 0.055), 1.0)
	for i in int(w / 7.0):
		var xx := -half + 5.0 + float(i) * 7.0
		draw_line(c + Vector2(xx, -depth + 3.0), c + Vector2(xx, depth - 3.0),
			Color(0.0, 0.0, 0.0, 0.045), 1.0)

	# 6) 金线滚边：宴席的"贵气"全在这一圈线上
	draw_rect(Rect2(c + Vector2(-half, -depth), Vector2(w, depth * 2.0)),
		Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.62), false, 2.2)
	draw_rect(Rect2(c + Vector2(-half + 9.0, -depth + 7.0), Vector2(w - 18.0, depth * 2.0 - 14.0)),
		Color(C_GOLD_DIM.r, C_GOLD_DIM.g, C_GOLD_DIM.b, 0.34), false, 1.2)

	# 7) 洒出来的糖浆：宴席吃到一半才会有的痕迹，比摆整齐更可信
	for k in (3 if grand else 1):
		var sp: Vector2 = c + Vector2(rng.randf_range(-half * 0.72, half * 0.72),
			rng.randf_range(-depth * 0.50, depth * 0.50))
		_ellipse(sp, rng.randf_range(10.0, 18.0), rng.randf_range(3.4, 6.4),
			Color(0.50, 0.26, 0.05, 0.34))
		_ellipse(sp + Vector2(-1.6, -0.9), rng.randf_range(4.0, 7.2), rng.randf_range(1.3, 2.4),
			Color(0.80, 0.53, 0.16, 0.26))

	# 8) 桌上的摆设。数量要克制：摆太满会变成一排白点，把桌面读成"棋盘"
	var slots := 3 if grand else 2
	for i in slots:
		var fx := -half * 0.66 + (half * 1.32) * float(i) / float(max(slots - 1, 1))
		_place_setting(c + Vector2(fx, depth * 0.12), grand)

	# 8b) 桌心的糖堆：宴席的"主菜"。
	# 这一盘是整个主题的落点——糖既是宴席吃的、也是这一局在抢的货币。
	# 少了它，桌上就只剩餐具，读不出"在吃什么"。
	if grand:
		var cp: Vector2 = c + Vector2(0.0, -depth * 0.16)
		_ellipse(cp + Vector2(0, 5.0), 62.0, 22.0, Color(0.88, 0.55, 0.16, 0.10))
		_ellipse(cp + Vector2(0, 2.0), 52.0, 18.0, Color(0.86, 0.64, 0.27, 0.92))
		_ellipse(cp, 46.0, 15.0, Color(0.15, 0.09, 0.055))
		_ellipse(cp + Vector2(0, 2.0), 44.0, 13.0, Color(0.26, 0.15, 0.07))
		for i in 46:
			var a := rng.randf() * TAU
			var rr := sqrt(rng.randf())
			var sp := cp + Vector2(cos(a) * 43.0 * rr, sin(a) * 13.0 * rr + 2.0)
			var tall := rng.randf_range(2.2, 4.4) * (2.0 - rr)   # 堆成小山：边缘薄、中间厚
			_ellipse(sp + Vector2(0, -tall * 0.7), rng.randf_range(3.4, 6.8), tall,
				Color(0.98, 0.71, 0.25, rng.randf_range(0.55, 0.96)))
			# 每颗糖的高光点：有了它才像"糖粒"，没有就是一片橙点
			_ellipse(sp + Vector2(-1.4, -tall * 1.25), rng.randf_range(1.2, 2.2), rng.randf_range(0.8, 1.4),
				Color(1.0, 0.93, 0.72, 0.55))

	# 9) 烛台：每桌 2~3 支，位置交给火焰层
	var spots := 3 if grand else 2
	for i in spots:
		var fx := -half * 0.72 + (half * 1.44) * float(i) / float(max(spots - 1, 1))
		var p: Vector2 = c + Vector2(fx, -depth * 0.42)
		# 烛光在桌布上留下的暖色光斑。
		# 没有它，桌面就是一块均匀的红布；有了它，桌子才"是被照亮的"。
		_ellipse(p + Vector2(0, 10.0), 52.0, 19.0, Color(0.86, 0.42, 0.10, 0.11))
		_ellipse(p + Vector2(0, 8.0), 30.0, 11.0, Color(0.96, 0.58, 0.18, 0.12))
		_ellipse(p + Vector2(0, 6.0), 15.0, 5.6, Color(1.0, 0.74, 0.32, 0.13))
		_candlestick(p)
		candle_spots.append(p + Vector2(0, -34.0))

	# 10) 椅子：摆在长桌左右两端。
	# 之前是"桌子后面一排"，结果全被桌面挡住，一张都看不见——
	# 而"有椅子"恰恰是餐桌和红毯的唯一区别。
	for sx in [-1.0, 1.0]:
		_chair(c + Vector2(sx * (half + 30.0), depth * 0.42), sx)
		if grand:
			_chair(c + Vector2(sx * (half + 2.0), depth * 1.16), sx)


# 垂布带：从 a 到 b 铺一条竖直下摆，下缘做波浪
func _cloth_band(a: Vector2, b: Vector2, h: float, seg: int) -> void:
	for i in seg:
		var t0 := float(i) / float(seg)
		var t1 := float(i + 1) / float(seg)
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		var h0 := h * (0.86 + 0.14 * sin(t0 * TAU * 1.7 + 0.6))
		var h1 := h * (0.86 + 0.14 * sin(t1 * TAU * 1.7 + 0.6))
		var quad := PackedVector2Array([p0, p1, p1 + Vector2(0, h1), p0 + Vector2(0, h0)])
		# 越靠近观者（y 越大）的布受光越多
		var lk := clampf(0.30 + 0.70 * t0, 0.0, 1.0)
		draw_colored_polygon(quad, C_CLOTH_DARK.lerp(C_CLOTH, lk * 0.62))

	# 竖褶：一笔暗一笔亮成对出现，布才有"一道一道垂下来"的走向
	for i in seg / 2 + 1:
		var t := float(i) / float(max(seg / 2, 1))
		var p := a.lerp(b, t)
		var hh := h * (0.86 + 0.14 * sin(t * TAU * 1.7 + 0.6))
		draw_line(p, p + Vector2(0, hh), Color(0.09, 0.018, 0.03, 0.55), 3.2, true)
		if i < seg / 2:
			draw_line(p + Vector2(3.2, 0), p + Vector2(3.2, hh * 0.94),
				Color(0.44, 0.11, 0.15, 0.26), 2.0, true)


# ---------------------------------------------------------------- 烛台
func _candlestick(p: Vector2) -> void:
	# 底座：三层圆盘，越上越小 —— 单层圆盘读作"一个铁片"
	_ellipse(p, 13.0, 5.2, Color(0.06, 0.045, 0.02, 0.55))
	_ellipse(p + Vector2(0, -1.0), 11.0, 4.4, C_BRASS.darkened(0.34))
	_ellipse(p + Vector2(0, -2.4), 8.6, 3.4, C_BRASS)
	_ellipse(p + Vector2(0, -3.6), 6.0, 2.3, C_BRASS.lightened(0.22))
	# 柱身
	draw_rect(Rect2(p + Vector2(-2.0, -22.0), Vector2(4.0, 19.0)), C_BRASS.darkened(0.12))
	draw_rect(Rect2(p + Vector2(-2.0, -22.0), Vector2(1.6, 19.0)), C_BRASS.lightened(0.30))
	# 蜡碟
	_ellipse(p + Vector2(0, -22.0), 7.4, 2.9, C_BRASS)
	# 蜡烛
	draw_rect(Rect2(p + Vector2(-3.0, -34.0), Vector2(6.0, 13.0)), C_WAX)
	draw_rect(Rect2(p + Vector2(-3.0, -34.0), Vector2(2.2, 13.0)), Color(1.0, 0.97, 0.90))
	# 蜡泪：往下淌的一小段，蜡烛才像"烧过的"
	draw_rect(Rect2(p + Vector2(2.2, -31.0), Vector2(1.6, 5.0)), C_WAX.darkened(0.06))


# ---------------------------------------------------------------- 餐位
func _place_setting(p: Vector2, grand: bool) -> void:
	# 盘子：金边 + 暗银盘面。宴席用金器，冷灰的盘子在这儿像一块鹅卵石
	_ellipse(p, 18.0, 7.4, Color(0.03, 0.02, 0.02, 0.5))
	_ellipse(p + Vector2(0, -1.0), 18.0, 7.2, Color(0.84, 0.62, 0.26, 0.88))
	_ellipse(p + Vector2(0, -1.4), 15.2, 5.9, C_SILVER.darkened(0.34))
	_ellipse(p + Vector2(0, -2.0), 11.4, 4.4, C_SILVER.darkened(0.14))
	_ellipse(p + Vector2(-1.2, -2.8), 6.6, 2.5, C_SILVER)

	# 酒杯：高脚 + 杯身 + 酒面。小尺寸读不出形状，只能靠"高脚"这个轮廓
	var gp := p + Vector2(22.0 if grand else 20.0, -3.0)
	_ellipse(gp, 5.0, 2.0, Color(0.03, 0.02, 0.02, 0.5))
	draw_rect(Rect2(gp + Vector2(-1.6, -2.0), Vector2(3.2, 2.0)), C_SILVER.darkened(0.32))
	draw_rect(Rect2(gp + Vector2(-0.9, -9.0), Vector2(1.8, 7.2)), C_SILVER.darkened(0.22))
	var bowl := PackedVector2Array([
		gp + Vector2(-5.6, -9.0), gp + Vector2(-4.2, -17.0),
		gp + Vector2(4.2, -17.0), gp + Vector2(5.6, -9.0),
	])
	draw_colored_polygon(bowl, Color(0.60, 0.64, 0.71, 0.92))
	draw_rect(Rect2(gp + Vector2(-4.6, -14.8), Vector2(9.2, 4.6)), Color(0.60, 0.10, 0.15, 0.94))
	draw_line(gp + Vector2(-4.2, -14.8), gp + Vector2(4.2, -14.8),
		Color(0.96, 0.74, 0.42, 0.60), 1.2, true)
	# 杯壁的冷高光：玻璃杯必须有一条亮边，否则就是个红色梯形
	draw_line(gp + Vector2(-4.6, -16.0), gp + Vector2(-3.4, -10.0),
		Color(0.92, 0.96, 1.0, 0.42), 1.2, true)

	# 糖罐：小一号，和场地里的大糖罐呼应
	if grand:
		var jp := p + Vector2(-42.0, -6.0)
		_ellipse(jp, 9.0, 3.4, Color(0.03, 0.02, 0.02, 0.5))
		draw_rect(Rect2(jp + Vector2(-7.0, -12.0), Vector2(14.0, 11.0)), Color(0.30, 0.20, 0.12))
		_ellipse(jp + Vector2(0, -12.0), 7.2, 2.8, Color(0.22, 0.14, 0.08))
		_ellipse(jp + Vector2(0, -12.6), 6.0, 2.3, Color(0.95, 0.62, 0.18))
		draw_rect(Rect2(jp + Vector2(-7.0, -12.0), Vector2(2.0, 11.0)), Color(0.44, 0.31, 0.19))


# ---------------------------------------------------------------- 椅子
# side: +1 表示椅子在右侧（靠背朝右），-1 相反。
# 椅子一定要"背朝外"，否则一把把椅子会读成"桌边站了一排人"。
func _chair(c: Vector2, side: float) -> void:
	_ellipse(c + Vector2(0, 16.0), 20.0, 7.4, Color(0.02, 0.02, 0.02, 0.55))
	# 靠背：竖直的一块板，靠外那一侧更高。尺寸必须够大——
	# 之前 16px 宽的椅子在暗场里只是两个红方块，读不出"椅子"。
	var bx := -side * 11.0
	var back := PackedVector2Array([
		c + Vector2(bx - 7.0, -50.0), c + Vector2(bx + 7.0, -50.0),
		c + Vector2(bx + 9.0, -4.0), c + Vector2(bx - 9.0, -4.0),
	])
	draw_colored_polygon(back, C_WOOD.darkened(0.08))
	draw_line(c + Vector2(bx - 7.0, -50.0), c + Vector2(bx + 7.0, -50.0), C_WOOD_LIT, 2.4, true)
	# 靠背上的暗红软垫
	var pad := PackedVector2Array([
		c + Vector2(bx - 4.8, -45.0), c + Vector2(bx + 4.8, -45.0),
		c + Vector2(bx + 5.4, -18.0), c + Vector2(bx - 5.4, -18.0),
	])
	draw_colored_polygon(pad, Color(0.34, 0.08, 0.11))
	# 坐面
	_ellipse(c + Vector2(0, -5.0), 19.0, 7.2, C_WOOD.lightened(0.12))
	_ellipse(c + Vector2(0, -6.6), 17.0, 6.0, Color(0.36, 0.09, 0.12))
	# 两条前腿
	draw_rect(Rect2(c + Vector2(-14.0, -5.0), Vector2(3.2, 16.0)), C_WOOD.darkened(0.28))
	draw_rect(Rect2(c + Vector2(10.8, -5.0), Vector2(3.2, 16.0)), C_WOOD.darkened(0.28))


# ---------------------------------------------------------------- 工具
func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 28
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector2(c.x + cos(a) * rx, c.y + sin(a) * ry))
	draw_colored_polygon(pts, col)
