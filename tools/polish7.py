# -*- coding: utf-8 -*-
"""弹道辉光去硬边 + 糖球暗环减淡（幂等）。"""
import io

P = "scripts/projectile.gd"
s = io.open(P, encoding="utf-8").read()
orig = s

old_glow = '''	# 外辉光：三层越来越小的风筝形，alpha 都很低，叠出柔和光锥
	for i in 3:
		var k: float = 1.0 - float(i) * 0.30
		var w: float = head_r * (1.55 + float(i) * 0.85)
		var c: Color = _glow
		c.a = 0.085 * k
		draw_colored_polygon(PackedVector2Array([
			pos - dir * tail * (1.0 + 0.22 * float(i)),
			pos + perp * w,
			pos + dir * head_r * 1.25,
			pos - perp * w,
		]), c)

	# 实心主体：短一些、窄一些的锥，颜色用本色
	draw_colored_polygon(PackedVector2Array([
		pos - dir * tail * 0.62,
		pos + perp * head_r * 0.62,
		pos + dir * head_r * 0.95,
		pos - perp * head_r * 0.62,
	]), _color)'''

new_glow = '''	# 尾巴：一串从大到小、从亮到透的圆，从尾尖排到弹头。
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
	draw_line(pos - dir * tail * 0.92, pos, _color.lightened(0.1), head_r * 0.34, true)'''

if old_glow in s:
    s = s.replace(old_glow, new_glow)
else:
    print("  MISS bolt glow block")

# perp 现在没用了，去掉未使用变量告警
s = s.replace("	var perp := Vector2(-dir.y, dir.x)\n	var head_r: float = _radius",
              "	var head_r: float = _radius")

# 糖球的边缘暗环：0.45 太黑，在暗场上是个黑圈
s = s.replace("	draw_arc(pos, r, 0.0, TAU, 20, _color.darkened(0.45), 1.4, true)",
              "	draw_arc(pos, r, 0.0, TAU, 20, Color(_color.darkened(0.25).r, _color.darkened(0.25).g,\n"
              "		_color.darkened(0.25).b, 0.45), 1.2, true)")

if s != orig:
    io.open(P, "w", encoding="utf-8").write(s)
    print("patched projectile")
