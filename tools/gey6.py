import io

p = 'scripts/arena.gd'
s = io.open(p, encoding='utf-8').read()

start = s.index('\t# 糖浆柱：一串"上小下大"的软圆叠出来')
end = s.index('\t# 地面冲击环 + 撞击霾')
new = '''	# 糖浆柱：一条带 width_curve 的 Line2D —— 下粗上细，靠曲线收窄，不靠贴图。
	# 这一块改了三版，每一版的问题都记着：
	#   ① 软光斑整体上移          → 一颗悬在圈上的灯泡
	#   ② 软光斑纵向拉伸          → 中心最亮、两头虚，读作一道细光束
	#   ③ 一串递减软圆叠起来      → 每颗的亮芯只有直径的 1/4，叠出来是一串珠子
	# 线才是柱。width_curve 让宽度从根到梢连续衰减，两端圆头，边上没有硬角。
	var col_h := radius * 1.55
	var base_w := radius * 1.05

	_jet(p, col_h, base_w, 1.9, Color(0.30, 0.09, 0.04, 0.92), 0.42)
	_jet(p, col_h * 0.94, base_w * 0.40, 1.6, Color(1.0, 0.72, 0.30, 0.95), 0.36)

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

# 追加 _jet 实现
anchor = '## 压扁的软圆斑。additive=true 走 ADD（发光），false 走普通混合（能压暗地面）。'
jet = '''## 一道从地面往上喷的柱。width_curve 从根到梢衰减，两端圆头，
## 所以边上没有硬角；纵向拉伸动画让它"从土里长出来"而不是"凭空出现"。
func _jet(p: Vector2, h: float, w: float, dur: float, color: Color,
		fade: float) -> void:
	var l := Line2D.new()
	l.top_level = true
	l.z_index = 43
	l.width = w
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.default_color = color

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.30, 0.82))
	curve.add_point(Vector2(0.72, 0.34))
	curve.add_point(Vector2(1.0, 0.06))
	l.width_curve = curve

	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.0),
	])
	l.gradient = g

	# 稍微歪一点：笔直的柱子像根棍子，带一点弧度才像被压出来的液体
	l.points = PackedVector2Array([
		Vector2(0, 0), Vector2(w * 0.05, -h * 0.55), Vector2(-w * 0.08, -h),
	])
	add_child(l)
	l.global_position = p
	l.scale = Vector2(1.0, 0.08)

	var t := l.create_tween()
	t.set_parallel(true)
	t.tween_property(l, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 1.0, 0.03)
	t.chain().set_parallel(true)
	t.tween_property(l, "scale", Vector2(1.35, 0.72), fade)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(l, "modulate:a", 0.0, fade)
	t.chain().tween_callback(l.queue_free)


'''
s = s.replace(anchor, jet + anchor)
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] jet as Line2D')
