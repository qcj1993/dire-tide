extends Node2D
## 糖罐（Diretide 的核心道具）的矢量绘制。
##
## 造型语言：黑铁大釜 + 石砌底座 + 发光糖浆。
##
## 三版教训：
## 1. 第一版 88x42，只有角色三分之一高，读成"地上一个扁盘子"；
## 2. 第二版用"椭圆收腰"搭釜腹，把椭圆中心当端点用，罐腹顶弧顶到罐口上方，
##    整个罐子变成一个提篮。所以只用两种形状：**显式轮廓多边形 + 同心椭圆**。
## 3. 第三版罐口是"实心椭圆 + 挖掉的暗内沿"，而那块暗内沿是**在液面之后画的**，
##    结果满罐时糖浆被整个盖住——越满越黑。罐口必须是真正的环带（有洞），
##    而且要拆成后半圈（画在液面之前）和前半圈（画在液面之后）。
##
## 关键一条：**液面以上必须看得见暗的内壁**。没有那段内壁，糖浆就永远像摆在盖子上的一张饼。

const RIM_Y := -78.0          # 罐口外沿椭圆中心
const RIM_RX := 70.0
const RIM_RY := 19.0
const IN_Y := -76.0           # 罐口内沿中心（比外沿低一点，做出前唇厚度）
const IN_RX := 56.0
const IN_RY := 12.0
const IN_TOP := IN_Y - IN_RY  # 内沿最高点 = 内壁的起点
const LEVEL_LOW := -40.0      # 空罐液面
const LEVEL_HIGH := -85.0     # 满罐液面（几乎齐口，满的时候才真有"要溢出来"的感觉）

const IRON := Color(0.175, 0.166, 0.170)
const IRON_LIP := Color(0.395, 0.360, 0.335)
const IRON_LIT := Color(0.325, 0.300, 0.285)
const IRON_DARK := Color(0.135, 0.128, 0.135)
const STONE_MID := Color(0.300, 0.296, 0.268)
const STONE_DARK := Color(0.175, 0.175, 0.158)
const SUGAR := Color(1.0, 0.56, 0.14)
const SUGAR_HOT := Color(1.0, 0.88, 0.54)
const WALL_IN := Color(0.075, 0.055, 0.042)

var fill := 0.0
var _t := 0.0
var _redraw_acc := 0.0
## 糖罐是全场最重的矢量绘制（一个罐子一次 _draw 有 200+ 条绘制命令，场上有 5 个）。
## 液面气泡本身很慢，20fps 已经看不出区别；每帧重画 5 遍纯属浪费。
const REDRAW_DT := 0.05


func _process(delta: float) -> void:
	_t += delta
	_redraw_acc += delta
	if _redraw_acc >= REDRAW_DT:
		_redraw_acc = 0.0
		queue_redraw()


func _ellipse(c: Vector2, rx: float, ry: float, n: int = 34) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## 任意角度的椭圆弧
func _arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a: float = a0 + (a1 - a0) * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## 椭圆的**下半弧**（正对镜头那半圈，y 较大），用来画罐腹前面的横向弧线
func _arc_front(c: Vector2, rx: float, ry: float, n: int = 20) -> PackedVector2Array:
	return _arc(c, rx, ry, 0.0, PI, n)


## 罐口环带：外沿一段弧 去 + 内沿同一段弧 回，正好拼成一个有洞的"圆环切片"。
## 这是罐口能压在液面上又不遮住液面的唯一办法。
func _rim_band(a0: float, a1: float, n: int, col: Color, shade: bool = true) -> void:
	# 整条环带一次性交给 draw_colored_polygon 会 triangulation failed
	# （细月牙形的自交判定太脆），所以拆成 n 个四边形，每个都凸、必然成功。
	# 顺带按角度分档打光：光在左上，所以左半边亮、右半边暗。
	# 整圈一个色的话，口沿看起来就是一条塑料线。
	var outer := _arc(Vector2(0, RIM_Y), RIM_RX, RIM_RY, a0, a1, n)
	var inner := _arc(Vector2(0, IN_Y), IN_RX, IN_RY, a0, a1, n)
	for i in range(n):
		var c := col
		if shade:
			var a: float = a0 + (a1 - a0) * (float(i) + 0.5) / float(n)
			# cos(a)：+1 在最右（背光），-1 在最左（受光）
			var dark: float = clampf((cos(a) + 1.0) * 0.5, 0.0, 1.0)
			c = col.lerp(IRON_DARK, dark * 0.85)
		draw_colored_polygon(PackedVector2Array([
			outer[i], outer[i + 1], inner[i + 1], inner[i],
		]), c)


func _draw() -> void:
	var f: float = clampf(fill, 0.0, 1.0)
	var level: float = LEVEL_LOW + (LEVEL_HIGH - LEVEL_LOW) * f

	# ---------------------------------------------------------------- 投影
	draw_colored_polygon(_ellipse(Vector2(0, 6), 84, 24), Color(0, 0, 0, 0.50))
	draw_colored_polygon(_ellipse(Vector2(0, 2), 62, 18), Color(0, 0, 0, 0.40))

	# ---------------------------------------------------------------- 石砌底座（两级）
	draw_colored_polygon(_ellipse(Vector2(0, -6), 64, 18), STONE_MID)
	draw_rect(Rect2(-64, -20, 128, 14), STONE_MID)
	draw_colored_polygon(_ellipse(Vector2(0, -20), 64, 18), STONE_DARK)
	for i in [-44.0, -22.0, 0.0, 22.0, 44.0]:
		draw_line(Vector2(i, -20), Vector2(i, -6), Color(0, 0, 0, 0.28), 1.6)
	draw_colored_polygon(_ellipse(Vector2(0, -20), 50, 15), STONE_MID)
	draw_rect(Rect2(-50, -32, 100, 12), STONE_MID)
	draw_colored_polygon(_ellipse(Vector2(0, -32), 50, 15), STONE_DARK)

	# ---------------------------------------------------------------- 釜体轮廓
	# 显式写点：口沿两侧最窄 → 中段鼓出 → 底部收进。每一对 y 都是绝对坐标。
	var body := PackedVector2Array([
		Vector2(-58, -78), Vector2(-70, -68), Vector2(-66, -46),
		Vector2(-54, -28), Vector2(-40, -20),
	])
	# 罐底前弧必须**从左往右**接：_arc_front 是从右往左走的，
	# 直接接过来轮廓就成了自交的蝴蝶形（draw_colored_polygon 会报 triangulation failed）
	for p in _arc(Vector2(0, -20), 40, 13, PI, 0.0, 14):
		body.append(p)
	body.append(Vector2(54, -28))
	body.append(Vector2(66, -46))
	body.append(Vector2(70, -68))
	body.append(Vector2(58, -78))
	draw_colored_polygon(body, IRON)

	# 左侧受光带：光从罐口和糖浆里透出来，所以越靠上越亮
	draw_colored_polygon(PackedVector2Array([
		Vector2(-58, -78), Vector2(-70, -68), Vector2(-66, -46),
		Vector2(-54, -28), Vector2(-40, -20), Vector2(-34, -24),
		Vector2(-44, -34), Vector2(-54, -52), Vector2(-58, -66), Vector2(-46, -75),
	]), IRON_LIT)
	# 右下压暗：圆柱要有暗面才有厚度
	draw_colored_polygon(PackedVector2Array([
		Vector2(40, -20), Vector2(54, -28), Vector2(66, -46),
		Vector2(70, -68), Vector2(58, -78), Vector2(52, -70),
		Vector2(62, -48), Vector2(50, -30), Vector2(38, -24),
	]), IRON_DARK)

	# 两道铁箍 + 铆钉
	draw_polyline(_arc_front(Vector2(0, -52), 68, 15, 18), IRON_LIT, 3.4)
	draw_polyline(_arc_front(Vector2(0, -34), 57, 13, 18), IRON_DARK, 4.4)
	for i in range(-3, 4):
		var a: float = PI * (0.5 + 0.11 * float(i))
		draw_circle(Vector2(-cos(a) * 68.0, -52.0 + sin(a) * 15.0), 2.2, IRON_LIT)

	# ---------------------------------------------------------------- 罐口后半圈
	# 液面在罐里，所以后沿天然被液面挡住；先画它，才不会被液面盖掉上半圈
	_rim_band(PI, TAU, 22, IRON)

	# ---------------------------------------------------------------- 罐内
	# 1) 内壁柱体：从内沿顶端一直铺到液面以下。
	#    上头被口沿环带盖住、下头被液面盖住，露出来多少就代表罐子有多深
	draw_rect(Rect2(-IN_RX, IN_TOP, IN_RX * 2.0, level - IN_TOP), WALL_IN)
	# 内壁两侧压深，做出"桶壁是圆的"
	draw_polyline(PackedVector2Array([Vector2(-IN_RX, IN_TOP + 6.0), Vector2(-IN_RX, level)]),
		Color(0, 0, 0, 0.55), 5.0)
	draw_polyline(PackedVector2Array([Vector2(IN_RX, IN_TOP + 6.0), Vector2(IN_RX, level)]),
		Color(0, 0, 0, 0.55), 5.0)

	# 2) 液面
	var syrup: Color = SUGAR.lerp(Color(1.0, 0.70, 0.28), f)
	draw_colored_polygon(_ellipse(Vector2(0, level), IN_RX * 1.02, IN_RY * 1.04), SUGAR.darkened(0.5))
	draw_colored_polygon(_ellipse(Vector2(0, level), IN_RX, IN_RY), syrup)
	# 反射高光（左上，和场景主光同向）
	draw_colored_polygon(_ellipse(Vector2(-IN_RX * 0.30, level - IN_RY * 0.24),
		IN_RX * 0.42, IN_RY * 0.34), Color(SUGAR_HOT.r, SUGAR_HOT.g, SUGAR_HOT.b, 0.80))
	# 前缘亮弧：贴着内壁的那条边最亮
	draw_polyline(_arc_front(Vector2(0, level), IN_RX - 2.0, IN_RY - 0.5, 18),
		Color(SUGAR_HOT.r, SUGAR_HOT.g, SUGAR_HOT.b, 0.60), 2.2)

	# 3) 气泡：越满越活跃
	var bubbles: int = 2 + int(f * 5.0)
	for i in range(bubbles):
		var ph: float = _t * (0.85 + float(i) * 0.29) + float(i) * 1.9
		var bx: float = sin(ph * 1.7) * IN_RX * 0.62
		var by: float = level - IN_RY * 0.15 + cos(ph * 2.3) * IN_RY * 0.32
		draw_circle(Vector2(bx, by), 1.4 + 1.3 * (0.5 + 0.5 * sin(ph * 3.1)),
			Color(1.0, 0.95, 0.78, 0.55))

	# 4) 满罐时中间烧起来的一团
	if f > 0.72:
		var ga: float = (f - 0.72) / 0.28
		draw_colored_polygon(_ellipse(Vector2(0, level), IN_RX * 0.55, IN_RY * 0.55),
			Color(1.0, 0.94, 0.72, 0.32 * ga))

	# ---------------------------------------------------------------- 罐口前半圈（压在液面之上）
	_rim_band(0.0, PI, 22, IRON_LIP)
	# 内沿下缘的阴影：正对镜头那一侧，液面和唇口之间总有一条暗缝
	draw_polyline(_arc_front(Vector2(0, IN_Y), IN_RX, IN_RY, 20), Color(0, 0, 0, 0.55), 2.6)
	# 内沿再挂一道被糖浆照亮的暖边：这条边一出来，罐子就"亮在里面"了
	draw_polyline(_arc_front(Vector2(0, IN_Y - 2.0), IN_RX - 1.0, IN_RY - 1.0, 20),
		Color(1.0, 0.72, 0.34, 0.30 + 0.35 * f), 1.6)
	# 口沿左上高光：沿外沿弧度走一段（手写点会跑到轮廓外，看着像长出个提手）
	draw_polyline(_arc(Vector2(0, RIM_Y), RIM_RX - 2.0, RIM_RY - 1.0,
		PI * 0.98, PI * 1.62, 12), Color(1.0, 0.90, 0.74, 0.42), 2.6)

	# ---------------------------------------------------------------- 糖浆挂丝
	# 只有存过半罐才开始淌；淌的时候带一颗会下滑的珠子
	if f > 0.45:
		var da: float = (f - 0.45) / 0.55
		for i in range(3):
			var dx: float = [-40.0, -6.0, 32.0][i]
			var top: float = RIM_Y + RIM_RY * 0.72
			var run: float = (9.0 + absf(dx) * 0.22) * da
			var drip: Color = SUGAR.darkened(0.30)
			# 上粗下细。等宽宽线画出来是一根面条，末端还会支棱出一个楔形的角
			var seg: int = 5
			for k in range(seg):
				var t0: float = float(k) / float(seg)
				var t1: float = float(k + 1) / float(seg)
				draw_line(Vector2(dx, top + run * t0), Vector2(dx, top + run * t1),
					Color(drip.r, drip.g, drip.b, 0.95), 3.6 - 2.0 * t0)
			draw_circle(Vector2(dx, top + run), 2.2,
				Color(SUGAR_HOT.r, SUGAR_HOT.g, SUGAR_HOT.b, 0.85))
