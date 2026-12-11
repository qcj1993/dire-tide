extends Node2D
## 走路循环板：把同一个角色的 8 个"迈步相位"并排摆出来，
## 一眼就能看出腿的摆幅、上身的反向跟随、脚底有没有离地。
## 静态板看不出速度，但看得出"这一组姿态连起来像不像在走"。

const N := 8
const H := 190.0


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.11, 0.10)
	bg.size = Vector2(1280, 720)
	add_child(bg)

	var tex: Texture2D = load("res://assets/units/hero.png")
	var sc: float = H / float(tex.get_height())
	# 和 unit.gd 保持一致：amp 是"屏幕像素"，进着色器要换成贴图像素
	var to_tex: float = 1.0 / sc
	var amp: float = H * 0.078 * 1.0 * to_tex

	for i in range(N):
		var ph: float = TAU * float(i) / float(N)
		var s := Sprite2D.new()
		s.texture = tex
		s.scale = Vector2(sc, sc)
		s.position = Vector2(80.0 + float(i) * 152.0, 330.0)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/unit.gdshader")
		m.set_shader_parameter("half_h", tex.get_height() * 0.5)
		m.set_shader_parameter("hip", 0.64)
		m.set_shader_parameter("lean", 0.24)
		m.set_shader_parameter("bend", sin(ph) * amp)
		m.set_shader_parameter("knee", sin(ph * 2.0 + 1.1) * amp * 0.42)
		m.set_shader_parameter("arm", -sin(ph) * amp * 0.55)
		m.set_shader_parameter("squash", 1.0 - absf(sin(ph)) * 0.02)
		m.set_shader_parameter("width", 1.8)
		m.set_shader_parameter("strength", 0.9)
		m.set_shader_parameter("rim_color", Color(1.0, 0.87, 0.60))
		m.set_shader_parameter("rim_strength", 0.55)
		s.material = m
		add_child(s)

		var foot := Line2D.new()
		foot.points = PackedVector2Array([
			s.position + Vector2(-72, 0), s.position + Vector2(72, 0)])
		foot.width = 1.0
		foot.default_color = Color(0.9, 0.75, 0.35, 0.40)
		add_child(foot)

		var lab := Label.new()
		lab.text = "相位 %.2f" % (float(i) / float(N))
		lab.position = s.position + Vector2(-30, 14)
		lab.add_theme_font_size_override("font_size", 13)
		lab.add_theme_color_override("font_color", Color(0.9, 0.86, 0.70))
		add_child(lab)
	print("[WALKBOARD] ready")
