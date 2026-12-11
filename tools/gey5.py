import io

p = 'scripts/arena.gd'
s = io.open(p, encoding='utf-8').read()

start = s.index('\t# 糖浆柱：从地里"长"出来的一根柱')
end = s.index('\t# 地面冲击环 + 撞击霾')
new = '''	# 糖浆柱：一串"上小下大"的软圆叠出来，而不是一个被拉长的光斑。
	# 试过两版都不行：
	#   ① 整体往上平移 → 变成一颗悬在圈上的灯泡
	#   ② 单个软光斑纵向拉伸 → 中心最亮、两头虚，读作一道细光束，柱不成柱
	# 叠圆是唯一稳的：每一节都是圆的，越往上越小、越晚出现、越早消失，
	# 边缘自然不硬，中间也不会有一个假亮点（和弹道尾巴用的是同一招）。
	var col_h := radius * 1.5
	var segs := 4
	for i in range(segs):
		var f := float(i) / float(segs - 1)          # 0 = 贴着地，1 = 柱顶
		var w := lerpf(radius * 1.00, radius * 0.30, f)
		var y := -col_h * (0.10 + 0.80 * f)
		var jet := _dot(p + Vector2(0, y), Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0),
			w, 0.95, true)
		var jfull := jet.scale
		jet.scale = jfull * Vector2(0.4, 0.4)
		var jt := jet.create_tween()
		jt.set_parallel(true)
		jt.tween_property(jet, "modulate:a", lerpf(0.95, 0.55, f), 0.03 + 0.02 * f)
		jt.tween_property(jet, "scale", jfull, 0.09 + 0.02 * f)\\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		jt.chain().set_parallel(true)
		jt.tween_property(jet, "position", p + Vector2(0, y - col_h * 0.12),
			0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		jt.tween_property(jet, "modulate:a", 0.0, 0.26)
		jt.tween_property(jet, "scale", jfull * Vector2(1.7, 1.2), 0.30)\\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		jt.chain().tween_callback(jet.queue_free)

	# 柱根的深糖浆：给柱子一个"从土里来"的体积，ADD 只会发光不会压暗，
	# 所以这一块必须走普通混合。
	var root := _dot(p + Vector2(0, -radius * 0.16), Color(0.34, 0.10, 0.04, 0.0),
		radius * 1.15, 0.55, false)
	var rfull := root.scale
	root.scale = rfull * 0.5
	var rt2 := root.create_tween()
	rt2.set_parallel(true)
	rt2.tween_property(root, "modulate:a", 0.85, 0.05)
	rt2.tween_property(root, "scale", rfull, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rt2.chain().set_parallel(true)
	rt2.tween_property(root, "modulate:a", 0.0, 0.28)
	rt2.tween_property(root, "scale", rfull * 1.2, 0.28)
	rt2.chain().tween_callback(root.queue_free)

	# 罐口：柱根那一块被顶开的地面
	var mouth := _dot(p, Color(HOT.r, HOT.g, HOT.b, 0.0), radius * 1.05, 0.34, true)
	var mt := mouth.create_tween()
	mt.set_parallel(true)
	mt.tween_property(mouth, "modulate:a", 0.85, 0.04)
	mt.tween_property(mouth, "scale", mouth.scale * 1.35, 0.22)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mt.chain().tween_property(mouth, "modulate:a", 0.0, 0.18)
	mt.chain().tween_callback(mouth.queue_free)

'''
s = s[:start] + new + s[end:]
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] jet as stacked blobs')
