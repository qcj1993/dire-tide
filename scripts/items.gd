class_name Items
extends RefCounted
## 装备总表 + 结算 + 程序化图标。
##
## 设计底线（针对"纯贴图、没动作"那条批评）：
##   每件装备都必须**在画面上留下东西** —— 光环、拖尾、弹道变色、命中特效变大。
##   只加数值、屏幕上看不出区别的装备，一律不做。
##
## mods 的键：
##   ms    移动速度倍率（+0.22 = 快 22%）
##   as    攻击速度倍率（+0.40 = 冷却缩短，实际攻速 = 1/(cd/(1+as))）
##   atk   攻击力加值（点）
##   hp    生命上限加值（点）
##   regen 每秒回血加值
##   range 攻击距离加值（像素）

const MAX_SLOTS := 6

const LIST := {
	"boots": {
		"name": "糖霜之靴",
		"cost": 2,
		"desc": "移速 +22%",
		"color": Color(0.56, 0.84, 1.00),
		"mods": {"ms": 0.22},
	},
	"pop": {
		"name": "跳跳糖",
		"cost": 3,
		"desc": "攻速 +55%",
		"color": Color(1.00, 0.56, 0.74),
		"mods": {"as": 0.55},
	},
	"blade": {
		"name": "焦糖重刃",
		"cost": 3,
		"desc": "攻击 +24",
		"color": Color(1.00, 0.74, 0.32),
		"mods": {"atk": 24.0},
	},
	"shield": {
		"name": "棒棒糖盾",
		"cost": 4,
		"desc": "生命 +220",
		"color": Color(0.70, 0.92, 1.00),
		"mods": {"hp": 220.0},
	},
	"amulet": {
		"name": "蜜糖护符",
		"cost": 2,
		"desc": "回血 +14/s",
		"color": Color(1.00, 0.86, 0.46),
		"mods": {"regen": 14.0},
	},
	"scope": {
		"name": "望远镜糖",
		"cost": 2,
		"desc": "射程 +90",
		"color": Color(0.80, 0.74, 1.00),
		"mods": {"range": 90.0},
	},
}

# 商店里的排列顺序：先便宜后贵，前期就能摸到第一件
const ORDER := ["boots", "pop", "amulet", "scope", "blade", "shield"]


static func info(id: String) -> Dictionary:
	return LIST.get(id, {})


## 把已购装备汇总成一份加成表。缺省全部为 0，调用方不用判空。
static func stats(owned: Array) -> Dictionary:
	var s := {"ms": 0.0, "as": 0.0, "atk": 0.0, "hp": 0.0, "regen": 0.0, "range": 0.0}
	for id in owned:
		var it: Dictionary = LIST.get(String(id), {})
		if it.is_empty():
			continue
		var m: Dictionary = it["mods"]
		for k in s.keys():
			if m.has(k):
				s[k] = float(s[k]) + float(m[k])
	return s


static func has(owned: Array, id: String) -> bool:
	return owned.has(id)


# ---------------------------------------------------------------- 图标
## 全程序化，不依赖任何外部图片。alpha 用于"买不起/灰掉"状态。
static func draw_icon(ci: CanvasItem, c: Vector2, r: float, id: String, alpha: float = 1.0) -> void:
	var it: Dictionary = LIST.get(id, {})
	if it.is_empty():
		return
	var col: Color = it["color"]
	var a := alpha
	var u := r * 0.42
	match id:
		"boots":
			# 靴：一根小腿 + 一个向前伸的脚掌，右上角一点霜白
			ci.draw_line(c + Vector2(-u * 0.22, -u * 1.05), c + Vector2(-u * 0.22, u * 0.30),
				Color(col.r, col.g, col.b, a), 3.0, true)
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-u * 0.30, u * 0.22), c + Vector2(-u * 0.30, u * 0.62),
				c + Vector2(u * 0.95, u * 0.62), c + Vector2(u * 0.72, u * 0.16),
			]), Color(col.r, col.g, col.b, a * 0.9))
			ci.draw_line(c + Vector2(-u * 0.36, u * 0.66), c + Vector2(u * 1.00, u * 0.66),
				Color(1, 1, 1, a * 0.85), 2.0, true)
			for k in 3:
				var p := c + Vector2(-u * 0.95 + u * 0.30 * float(k), -u * 0.95 + u * 0.42 * float(k))
				ci.draw_circle(p, 1.8, Color(1, 1, 1, a * 0.75))
		"pop":
			# 跳跳糖：中心一颗，四周三粒迸开的糖珠 + 短射线
			ci.draw_circle(c, u * 0.52, Color(col.r, col.g, col.b, a))
			ci.draw_circle(c + Vector2(-u * 0.18, -u * 0.20), u * 0.20, Color(1, 1, 1, a * 0.8))
			var angs := [-PI * 0.82, -PI * 0.18, PI * 0.62]
			for k in angs.size():
				var ang: float = angs[k]
				var d := Vector2(cos(ang), sin(ang))
				ci.draw_circle(c + d * u * 1.02, u * 0.20, Color(col.r, col.g, col.b, a * 0.9))
				ci.draw_line(c + d * u * 0.62, c + d * u * 0.86, Color(1, 1, 1, a * 0.6), 1.6, true)
		"blade":
			# 重刃：刀身 + 护手 + 柄
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(u * 0.12, -u * 1.15), c + Vector2(u * 0.52, u * 0.10),
				c + Vector2(u * 0.12, u * 0.30), c + Vector2(-u * 0.28, u * 0.10),
			]), Color(col.r, col.g, col.b, a))
			ci.draw_line(c + Vector2(-u * 0.62, u * 0.16), c + Vector2(u * 0.62, u * 0.16),
				Color(1.0, 0.94, 0.80, a), 2.6, true)
			ci.draw_line(c + Vector2(u * 0.12, u * 0.20), c + Vector2(u * 0.12, u * 1.05),
				Color(col.r, col.g, col.b, a * 0.9), 3.0, true)
		"shield":
			# 糖盾：盾形外轮廓 + 中间一颗糖
			var pts := PackedVector2Array([
				c + Vector2(0, -u * 1.10), c + Vector2(u * 0.85, -u * 0.55),
				c + Vector2(u * 0.68, u * 0.45), c + Vector2(0, u * 1.12),
				c + Vector2(-u * 0.68, u * 0.45), c + Vector2(-u * 0.85, -u * 0.55),
			])
			ci.draw_colored_polygon(pts, Color(col.r, col.g, col.b, a * 0.30))
			var line := pts.duplicate()
			line.append(pts[0])
			ci.draw_polyline(line, Color(col.r, col.g, col.b, a), 2.4, true)
			ci.draw_circle(c, u * 0.34, Color(1, 1, 1, a * 0.85))
		"amulet":
			# 护符：菱形宝石 + 顶部挂环
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -u * 0.62), c + Vector2(u * 0.60, 0),
				c + Vector2(0, u * 1.02), c + Vector2(-u * 0.60, 0),
			]), Color(col.r, col.g, col.b, a))
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -u * 0.42), c + Vector2(u * 0.26, 0),
				c + Vector2(0, u * 0.42), c + Vector2(-u * 0.26, 0),
			]), Color(1, 1, 1, a * 0.55))
			ci.draw_arc(c + Vector2(0, -u * 0.90), u * 0.22, 0.0, TAU, 20,
				Color(1.0, 0.94, 0.78, a * 0.9), 2.0, true)
		"scope":
			# 镜：双筒 + 十字准星
			ci.draw_arc(c, u * 0.72, 0.0, TAU, 36, Color(col.r, col.g, col.b, a), 2.6, true)
			ci.draw_arc(c, u * 0.30, 0.0, TAU, 24, Color(col.r, col.g, col.b, a * 0.5), 1.4, true)
			for k in 4:
				var ang := TAU * float(k) / 4.0
				var d := Vector2(cos(ang), sin(ang))
				ci.draw_line(c + d * u * 0.42, c + d * u * 1.02, Color(1, 1, 1, a * 0.8), 1.8, true)
