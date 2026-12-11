import io, re

# ---------- 1) Telegraph 支持自定义色调 ----------
p = 'scripts/telegraph.gd'
s = io.open(p, encoding='utf-8').read()

s = s.replace('''var _dir := Vector2.RIGHT      # 冲锋预警的箭头朝向：必须指着英雄，不能永远朝右''',
'''var _dir := Vector2.RIGHT      # 冲锋预警的箭头朝向：必须指着英雄，不能永远朝右
var _tint := Color(1.0, 0.32, 0.18)   # 预警主色：Boss 是血红，糖泉是糖橙''')

s = s.replace('''static func warn(parent: Node, pos: Vector2, radius: float, dur: float,
		kind: String = "slam", dir: Vector2 = Vector2.RIGHT) -> Node2D:
	var n := Telegraph.new()
	n._radius = radius
	n._dur = maxf(dur, 0.05)
	n._kind = kind''',
'''static func warn(parent: Node, pos: Vector2, radius: float, dur: float,
		kind: String = "slam", dir: Vector2 = Vector2.RIGHT,
		tint: Color = Color(1.0, 0.32, 0.18)) -> Node2D:
	var n := Telegraph.new()
	n._radius = radius
	n._dur = maxf(dur, 0.05)
	n._kind = kind
	n._tint = tint''')

s = s.replace('''	var col := Color(1, 0.92, 0.82) if fire else C_WARN''',
'''	var col := Color(1, 0.92, 0.82) if fire else _tint''')
s = s.replace('''		draw_colored_polygon(pts, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.26))''',
'''		draw_colored_polygon(pts, Color(_tint.r, _tint.g, _tint.b, 0.26))''')
s = s.replace('''		draw_polyline(fr, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.55), 2.0, true)''',
'''		draw_polyline(fr, Color(_tint.r, _tint.g, _tint.b, 0.55), 2.0, true)''')
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] telegraph tint')

# ---------- 2) Arena：预警交给 Telegraph，自己只管糖泡 + 喷发 ----------
p2 = 'scripts/arena.gd'
a = io.open(p2, encoding='utf-8').read()

start = a.index('\t# 1) 危险区的"面积"')
end = a.index('\t# 5) 到点引爆')
new_warn = '''	# 1) 预警区：直接用 Telegraph（Boss 砸地在用的那套），只把主色调成糖橙。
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
	bt.tween_property(bubble, "scale", bfull, warn_dur)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

'''
a = a[:start] + new_warn + a[end:]

# 去掉引信里对已删节点的引用
a = a.replace('''		_live -= 1
		edge.queue_free()
		shrink.queue_free()
		bubble.queue_free()''', '''		_live -= 1
		bubble.queue_free()''')

# 常量 k 现在只有喷发用得到，留着
io.open(p2, 'w', encoding='utf-8').write(a)
print('[OK] arena warn -> Telegraph')
