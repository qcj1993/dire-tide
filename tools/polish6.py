# -*- coding: utf-8 -*-
"""普攻弹道重画：从"激光笔"改成"彗星"（幂等）。"""
import io

P = "scripts/projectile.gd"
s = io.open(P, encoding="utf-8").read()
start = s.index("func _draw_bolt(")
end = s.index("func _draw_glob(")
if "_draw_bolt_v2" in s:
    print("already patched")
    raise SystemExit(0)

new = '''func _draw_bolt(pos: Vector2) -> void:
	# _draw_bolt_v2
	# 上一版是"从 pos 往后 65px 的等宽亮条"，高速飞行时看起来就是一根黄色激光笔。
	# 改成彗星：尾巴收成一个尖、头部圆而亮，越往尾巴越透明。
	# 关键是"宽度沿轴向渐变"——等宽的东西永远不会像飞行物。
	var dir: Vector2 = _velocity_dir
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	var head_r: float = _radius
	var tail: float = maxf(_trail_len * 0.8, head_r * 3.0)

	# 外辉光：三层越来越小的风筝形，alpha 都很低，叠出柔和光锥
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
	]), _color)

	# 弹头：两层圆 + 一个高光点，飞行物必须有"头"
	var hp: Vector2 = pos + dir * head_r * 0.30
	draw_circle(hp, head_r * 0.95, _glow)
	draw_circle(hp, head_r * 0.66, _color.lightened(0.25))
	draw_circle(hp + Vector2(-head_r * 0.18, -head_r * 0.20), head_r * 0.34,
		Color(1.0, 0.98, 0.92, 0.85))


'''
s = s[:start] + new + s[end:]
io.open(P, "w", encoding="utf-8").write(s)
print("patched bolt")

# 弹体给大一点、尾巴给短一点（28 而不是 34）
G = "scripts/game.gd"
g = io.open(G, encoding="utf-8").read()
g = g.replace('''			"kind": "bolt",
			"trail": 34.0,''', '''			"kind": "bolt",
			"radius": 6.4,
			"trail": 26.0,''')
io.open(G, "w", encoding="utf-8").write(g)
print("patched fire params")
