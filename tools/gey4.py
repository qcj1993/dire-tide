import io

p = 'scripts/arena.gd'
s = io.open(p, encoding='utf-8').read()

start = s.index('\t# 糖浆柱：一根被拉长的软光斑')
end = s.index('\t# 地面冲击环 + 撞击霾')
new = '''	# 糖浆柱：从地里"长"出来的一根柱，不是一颗飘上去的球。
	# 上一版是把一个软光斑整体往上平移，它就变成了一颗悬在预警圈上方的灯泡。
	# 柱体必须贴着地，靠纵向拉伸长出来——
	# 外层深糖浆（普通混合，能压暗，撑住体积）+ 内层亮芯（ADD，给"刚出锅"的高温）。
	var col_h := radius * 1.45
	var centre := p + Vector2(0, -col_h * 0.36)

	var pole := _dot(centre, Color(SYRUP.r, SYRUP.g, SYRUP.b, 0.0),
		radius * 0.98, SQ + 1.05, false)
	var pfull := pole.scale
	pole.scale = Vector2(pfull.x * 0.62, pfull.y * 0.14)
	var pt := pole.create_tween()
	pt.set_parallel(true)
	pt.tween_property(pole, "modulate:a", 0.95, 0.04)
	pt.tween_property(pole, "scale", pfull, 0.12)\\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pt.chain().set_parallel(true)
	pt.tween_property(pole, "modulate:a", 0.0, 0.26)
	pt.tween_property(pole, "scale", Vector2(pfull.x * 1.25, pfull.y * 0.55), 0.26)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	pt.chain().tween_callback(pole.queue_free)

	var core := _dot(centre + Vector2(0, -radius * 0.06), Color(HOT.r, HOT.g, HOT.b, 0.0),
		radius * 0.42, SQ + 1.7, true)
	var cfull := core.scale
	core.scale = Vector2(cfull.x * 0.55, cfull.y * 0.10)
	var ct := core.create_tween()
	ct.set_parallel(true)
	ct.tween_property(core, "modulate:a", 0.85, 0.04)
	ct.tween_property(core, "scale", cfull, 0.10)\\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ct.chain().tween_property(core, "modulate:a", 0.0, 0.24)
	ct.chain().tween_callback(core.queue_free)

	# 罐口：柱根那一块被顶开的地面。没有它，柱子是"插"在地上而不是"炸"出来的。
	var mouth := _dot(p, Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0), radius * 1.1, 0.34, true)
	var mt := mouth.create_tween()
	mt.set_parallel(true)
	mt.tween_property(mouth, "modulate:a", 0.9, 0.04)
	mt.tween_property(mouth, "scale", mouth.scale * 1.35, 0.22)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mt.chain().tween_property(mouth, "modulate:a", 0.0, 0.18)
	mt.chain().tween_callback(mouth.queue_free)

'''
s = s[:start] + new + s[end:]

# 糖珠起点改到柱顶
s = s.replace('var drop := _dot(p + Vector2(0, -radius * 0.9),',
              'var drop := _dot(p + Vector2(0, -radius * 1.05),')
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] geyser column')
