import io

# ---------- 1) Telegraph 内填充：扇形 → 涨圆 ----------
p = 'scripts/telegraph.gd'
s = io.open(p, encoding='utf-8').read()
old = '''	# 内填充：随进度涨起来的一片红，读作"危险面积在积累"
	if not fire and k > 0.02:
		var pts := PackedVector2Array()
		pts.append(Vector2.ZERO)
		var seg := 40
		for i in range(seg + 1):
			var a := -PI * 0.5 + TAU * k * float(i) / float(seg)
			pts.append(Vector2(cos(a) * r, sin(a) * r * SQ))
		if pts.size() > 2:
			draw_colored_polygon(pts, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.26))'''
new = '''	# 内填充：一圈从中心涨到边界的实心椭圆。
	# 以前是"从中心扫一个扇形"（pts 从 ZERO 起、角度只扫到 TAU*k），
	# 那个扇形在屏幕上带着两条直边，看起来像一块被切坏的饼，还不如不画。
	if not fire and k > 0.02:
		var seg := 40
		var rr := r * k
		var pts := PackedVector2Array()
		for i in range(seg + 1):
			var a := TAU * float(i) / float(seg)
			pts.append(Vector2(cos(a) * rr, sin(a) * rr * SQ))
		draw_colored_polygon(pts, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.26))
		# 前沿亮边：涨到哪儿得有一条线，否则玩家读不出"还有多快"
		var fr := PackedVector2Array()
		for i in range(seg + 1):
			var a2 := TAU * float(i) / float(seg)
			fr.append(Vector2(cos(a2) * rr, sin(a2) * rr * SQ))
		draw_polyline(fr, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.55), 2.0, true)'''
assert old in s, 'telegraph fill pattern not found'
s = s.replace(old, new)

old2 = '''	draw_arc(Vector2.ZERO, r * 0.965, 0.0, TAU, 64,
		Color(col.r, col.g, col.b, 0.28), 1.0, true)'''
new2 = '''	# draw_arc 只能画正圆：地面是压扁透视的，必须自己按 SQ 铺点
	var ring := PackedVector2Array()
	for i in range(65):
		var a3 := TAU * float(i) / 64.0
		ring.append(Vector2(cos(a3) * r * 0.965, sin(a3) * r * 0.965 * SQ))
	draw_polyline(ring, Color(col.r, col.g, col.b, 0.30), 1.0, true)'''
assert old2 in s, 'telegraph inner ring pattern not found'
s = s.replace(old2, new2)
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] telegraph fill -> growing ellipse')

# ---------- 2) Arena：--gey 定点验收 ----------
p2 = 'scripts/arena.gd'
a = io.open(p2, encoding='utf-8').read()
old3 = '''func _process(delta: float) -> void:'''
new3 = '''func _ready() -> void:
	# --gey：只为截图验收（把一口泉直接按在主角旁边，并停掉随机刷）
	if "--gey" in OS.get_cmdline_user_args():
		active = false
		await get_tree().process_frame
		var at: Vector2 = Vector2(800, 500)
		if _hero != null:
			at = _hero.global_position + Vector2(190, 70)
		gush(at)


func _process(delta: float) -> void:'''
assert old3 in a, 'arena _process not found'
a = a.replace(old3, new3, 1)
io.open(p2, 'w', encoding='utf-8').write(a)
print('[OK] arena --gey')
