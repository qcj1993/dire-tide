import io

p = 'scripts/arena.gd'
s = io.open(p, encoding='utf-8').read()

# 1) 换掉 _jet 实现：Line2D → 程序化软柱贴图
start = s.index('## 一道从地面往上喷的柱。')
end = s.index('## 压扁的软圆斑。')
new_jet = '''## 糖浆柱用的软柱贴图：横向高斯衰减 + 纵向"下实上虚"，并且越靠下越宽。
## 为什么不用 Line2D：它是填充多边形，边是硬的。上一版喷出来就是一个白三角。
## 为什么不用软圆叠：每颗的亮芯只有直径的 1/4，叠出来是一串珠子。
## 柱体必须"有宽度曲线、且边缘渐隐"，这只有程序化贴图能做到。
static func _jet_tex() -> Texture2D:
	if _tex_jet != null:
		return _tex_jet
	var w := 64
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)      # 0 = 柱梢，1 = 柱根
		var sigma := 0.085 + 0.34 * v         # 越靠下越粗
		for x in range(w):
			var u := float(x) / float(w - 1) - 0.5
			var d := u / sigma
			var a := exp(-d * d) * pow(v, 0.42)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_tex_jet = ImageTexture.create_from_image(img)
	return _tex_jet


## 一道从地面往上喷的柱。
## 锚点在底部：centered=false + offset 把贴图的"下边中点"对到节点原点，
## 于是 scale.y 就是"从土里长多高"，不会像居中缩放那样上下同时冒。
func _jet(p: Vector2, h: float, w: float, peak: float, color: Color, fade: float) -> void:
	var tx := _jet_tex()
	var s := Sprite2D.new()
	s.texture = tx
	s.centered = false
	s.offset = Vector2(-float(tx.get_width()) * 0.5, -float(tx.get_height()))
	s.top_level = true
	s.z_index = 43
	s.scale = Vector2(w / float(tx.get_width()), 0.06)
	s.modulate = color
	add_child(s)
	s.global_position = p

	var t := s.create_tween()
	t.set_parallel(true)
	t.tween_property(s, "modulate:a", peak, 0.03)
	t.tween_property(s, "scale:y", h / float(tx.get_height()), 0.11)\\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().set_parallel(true)
	t.tween_property(s, "scale", Vector2(w * 1.7 / float(tx.get_width()),
		h * 0.66 / float(tx.get_height())), fade)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(s, "modulate:a", 0.0, fade)
	t.chain().tween_callback(s.queue_free)


'''
s = s[:start] + new_jet + s[end:]

# 2) 静态缓存变量
s = s.replace('''var _hero: Node2D = null''', '''static var _tex_jet: Texture2D = null

var _hero: Node2D = null''')

# 3) 调用参数换成"峰值 alpha"
s = s.replace('\t_jet(p, col_h, base_w, 1.9, Color(0.30, 0.09, 0.04, 0.92), 0.42)',
              '\t_jet(p, col_h, base_w, 0.92, Color(0.42, 0.13, 0.05, 0), 0.40)')
s = s.replace('\t_jet(p, col_h * 0.94, base_w * 0.40, 1.6, Color(1.0, 0.72, 0.30, 0.95), 0.36)',
              '\t_jet(p, col_h * 0.95, base_w * 0.42, 0.95, Color(1.0, 0.74, 0.32, 0), 0.34)')

io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] jet texture')
