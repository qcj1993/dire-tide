# -*- coding: utf-8 -*-
"""对 skill_fx.gd 做一轮定点打磨（幂等，重复跑不叠加）。"""
import io
import sys

P = "scripts/skill_fx.gd"
s = io.open(P, encoding="utf-8").read()
orig = s

# 1) _arc 支持自定义压扁（护盾的球壳弧要正圆）
s = s.replace(
    "		radius: float, span: float, width: float) -> Line2D:",
    "		radius: float, span: float, width: float, squash: float = SQ) -> Line2D:")
s = s.replace(
    "		pts.append(Vector2(cos(a) * radius, sin(a) * radius * SQ))",
    "		pts.append(Vector2(cos(a) * radius, sin(a) * radius * squash))")

# 2) 裂地：裂纹改暖沙色、白闪再压、加撞击霾
s = s.replace("		_crack(parent, p, a, length, hot)",
              "		# 裂纹是土石被撬开的反光，不是白色蜘蛛腿：暖沙色，只比本体亮一点\n"
              "		_crack(parent, p, a, length, color.lightened(0.10))")
s = s.replace("				fork_a, length * randf_range(0.30, 0.52), rock.lightened(0.25))",
              "				fork_a, length * randf_range(0.30, 0.52), color.lightened(0.02))")
s = s.replace('	ft.tween_property(flash, "modulate:a", 0.42, 0.03)',
              '	ft.tween_property(flash, "modulate:a", 0.34, 0.03)')

# 撞击霾：环里一大片低 alpha 暖光，解决"只有一圈灯管、中间空空"
s = s.replace("	_ring_wave(parent, p, color, 132.0, 0.34, 0.0, 0.85)",
              "	_ring_wave(parent, p, color, 132.0, 0.34, 0.0, 0.85)\n"
              "	_haze(parent, p, color, 230.0, 0.16, 0.30)")
s = s.replace("	_ring_wave(parent, p, hot, 168.0, 0.40, 0.0, 0.95)",
              "	_ring_wave(parent, p, hot, 168.0, 0.40, 0.0, 0.95)\n"
              "	_haze(parent, p, color, 290.0, 0.18, 0.34)")

# 3) 战吼：去烟、三道弧、头一道加厚
s = s.replace(
    "	# 脚步扬尘：只留两小撮，别把角色糊掉（上一版就是被褐云盖住的）\n"
    "	Fx.smoke(parent, p + d * 18.0, color.darkened(0.35), 18.0)\n"
    "	Fx.smoke(parent, p + d * 40.0, color.darkened(0.42), 14.0)",
    "	# 脚下只留一层薄霾。上一版两团 33px 的褐云把角色糊成泥人，\n"
    "	# 而弧线是 z=62、尘是 z=-50，叠起来就是\"人站在雾里\"。\n"
    "	_haze(parent, p, color, 150.0, 0.10, 0.26)")
s = s.replace(
    "	for i in range(4):\n"
    "		var rad := 58.0 + float(i) * 30.0\n"
    "		var arc := _arc(parent, p, d, hot, rad, 1.36, 8.0 - float(i) * 1.5)",
    "	for i in range(3):\n"
    "		var rad := 56.0 + float(i) * 32.0\n"
    "		# 头一道要厚：声浪有\"前锋\"，后两道只是余波\n"
    "		var w: float = [13.0, 6.0, 3.5][i]\n"
    "		var arc := _arc(parent, p, d, hot, rad, 1.36, w)")

# 4) 护盾：加反向旋转经纬弧 + 高光点，摆脱肥皂泡感
s = s.replace(
    "	# 壳上巡游的高光点：绕圈的活物感（贴在球面上，所以横向半径大于纵向）",
    "	# 两道反向旋转的经纬弧：让壳\"在运转\"，而不是一块静止玻璃\n"
    "	for k in range(2):\n"
    "		var garc := _arc(parent, c, Vector2.RIGHT, ice, R * 0.97, 1.45, 2.6, 1.0)\n"
    "		garc.modulate.a = 0.0\n"
    "		garc.rotation = float(k) * PI\n"
    "		var gt := garc.create_tween()\n"
    "		gt.set_parallel(true)\n"
    "		gt.tween_property(garc, \"modulate:a\", 0.50, 0.12)\n"
    "		gt.tween_property(garc, \"rotation\",\n"
    "			garc.rotation + (PI * 1.35 if k == 0 else -PI * 1.35), 0.62)\n"
    "		gt.chain().set_parallel(true)\n"
    "		gt.tween_property(garc, \"modulate:a\", 0.0, 0.22)\n"
    "		gt.chain().tween_callback(garc.queue_free)\n"
    "\n"
    "	# 左上高光：球没有高光就是个平面圆\n"
    "	var spec := _glow(parent, c + Vector2(-27, -30), Color(1, 1, 1, 0.0), 30.0, 1.0)\n"
    "	var spt := spec.create_tween()\n"
    "	spt.set_parallel(true)\n"
    "	spt.tween_property(spec, \"modulate:a\", 0.62, 0.10)\n"
    "	spt.chain().tween_interval(0.42)\n"
    "	spt.chain().tween_property(spec, \"modulate:a\", 0.0, 0.22)\n"
    "	spt.chain().tween_callback(spec.queue_free)\n"
    "\n"
    "	# 壳上巡游的高光点：绕圈的活物感（贴在球面上，所以横向半径大于纵向）")

# 5) 新增 _haze 底层件
s = s.replace(
    "static func _fade_out(",
    "static func _haze(parent: Node, p: Vector2, color: Color, size: float,\n"
    "		peak: float, dur: float) -> void:\n"
    "	# 撞击霾：环里那一片\"空气被搅动\"的暖光。没有它，冲击波就只是一圈灯管。\n"
    "	var h := _glow(parent, p, Color(color.r, color.g, color.b, 0.0), size, SQ)\n"
    "	var base := h.scale\n"
    "	h.scale = base * 0.55\n"
    "	var t := h.create_tween()\n"
    "	t.set_parallel(true)\n"
    "	t.tween_property(h, \"modulate:a\", peak, dur * 0.25)\n"
    "	t.tween_property(h, \"scale\", base, dur * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)\n"
    "	t.chain().tween_property(h, \"modulate:a\", 0.0, dur)\n"
    "	t.chain().tween_callback(h.queue_free)\n"
    "\n"
    "\n"
    "static func _fade_out(")

if s == orig:
    print("no change")
    sys.exit(0)
io.open(P, "w", encoding="utf-8").write(s)
print("patched", len(s))
