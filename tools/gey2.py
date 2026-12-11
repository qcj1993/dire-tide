import io

p = 'scripts/arena.gd'
s = io.open(p, encoding='utf-8').read()

old = '''	# 1) 地面糖渍：两块压扁盘叠着用。
	#    单用暗红在暗土地上等于没画（色相靠近、亮度也靠近），
	#    所以先压一块更暗的"湿"底，再用 ADD 的红光把色相推出来。
	var wet := _dot(p, WET, radius * 2.0, SQ, false)
	var wt := wet.create_tween()
	wt.set_parallel(true)
	wt.tween_property(wet, "modulate:a", 0.72, 0.20)
	wt.tween_property(wet, "scale", wet.scale * 1.05, warn_dur * 0.9)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wt.chain().tween_property(wet, "modulate:a", 0.34, 0.12)
	wt.chain().tween_interval(1.5)
	wt.chain().tween_property(wet, "modulate:a", 0.0, 1.5)
	wt.chain().tween_callback(wet.queue_free)

	var glow := _dot(p, Color(RIM.r, RIM.g, RIM.b, 0.0), radius * 1.85, SQ, true)
	var gt := glow.create_tween()
	gt.tween_property(glow, "modulate:a", 0.22, 0.22)
	gt.chain().tween_property(glow, "modulate:a", 0.10, 0.10)
	gt.chain().tween_interval(1.6)
	gt.chain().tween_property(glow, "modulate:a", 0.0, 1.4)
	gt.chain().tween_callback(glow.queue_free)'''

new = '''	# 1) 危险区的"面积"：一层半透明红，从中心涨满整个椭圆。
	#    上一版用的是压暗的深糖色 —— 在同样暗的地面上等于没画，
	#    画面上只剩两圈灯管，又回到了"粉笔圈"那个老毛病。
	#    危险区必须"变色"，不是"变暗"。
	var wash := _dot(p, Color(RIM.r, RIM.g, RIM.b, 0.0), radius * 1.94, SQ, false)
	var wfull := wash.scale
	wash.scale = wfull * 0.45
	var wt := wash.create_tween()
	wt.set_parallel(true)
	wt.tween_property(wash, "modulate:a", 0.26, 0.16)
	wt.tween_property(wash, "scale", wfull, warn_dur)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wt.chain().tween_property(wash, "modulate:a", 0.0, 0.10)
	wt.chain().tween_callback(wash.queue_free)'''

assert old in s, 'stain block not found'
s = s.replace(old, new)

old2 = '''	var bubble := _dot(p + Vector2(0, -8), Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0),
		radius * 0.34, 0.96, true)'''
if old2 not in s:
    old2 = '''	var bubble := _dot(p + Vector2(0, -6), Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0),
		radius * 0.34, 0.96, true)'''
assert old2 in s, 'bubble not found'
s = s.replace(old2, '''	var bubble := _dot(p + Vector2(0, -8), Color(SUGAR.r, SUGAR.g, SUGAR.b, 0.0),
		radius * 0.62, 0.92, true)''')
s = s.replace('\tbubble.scale = bfull * 0.35', '\tbubble.scale = bfull * 0.22')

io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] wash + bubble')
