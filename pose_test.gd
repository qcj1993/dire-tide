extends Node2D
## 着色器姿态板：同一张贴图摆出不同的 lean / squash / bend / knee / arm / flash，
## 用来肉眼验证变形——尤其两件事：
##   1) 脚底有没有被钉住（脚一动，人就飘了）
##   2) 沿身高弯曲是"连续的 S 形"还是"被切成两半"（fragment 重映射的意义就在这）

const POSES := [
	{"label": "原图（静止）"},
	{"lean": -0.30, "label": "lean -0.30（后仰）"},
	{"lean": 0.30, "label": "lean +0.30（前倾）"},
	{"bend": 20.0, "label": "bend +20 脚往右"},
	{"bend": -20.0, "label": "bend -20 脚往左"},
	{"bend": 20.0, "knee": 14.0, "label": "bend+knee（小腿甩）"},
	{"bend": 0.0, "arm": 26.0, "label": "arm +26（抬手）"},
	{"bend": 0.0, "arm": -26.0, "label": "arm -26（拉弓）"},
	{"lean": 0.30, "bend": 20.0, "arm": 30.0, "label": "跑动+挥砍"},
	{"squash": 1.22, "label": "squash 1.22（落地）"},
	{"squash": 0.80, "label": "squash 0.80（起跳）"},
	{"flash": 0.85, "label": "flash 0.85（受击）"},
]


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.10, 0.09)
	bg.size = Vector2(1280, 720)
	add_child(bg)

	var tex: Texture2D = load("res://assets/units/hero.png")
	var hh := 168.0
	var sc: float = hh / float(tex.get_height())

	for i in POSES.size():
		var p: Dictionary = POSES[i]
		var col: int = i % 6
		var row: int = i / 6
		var s := Sprite2D.new()
		s.texture = tex
		s.scale = Vector2(sc, sc)
		s.position = Vector2(118.0 + float(col) * 208.0, 250.0 + float(row) * 260.0)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/unit.gdshader")
		m.set_shader_parameter("half_h", tex.get_height() * 0.5)
		m.set_shader_parameter("lean", float(p.get("lean", 0.0)))
		m.set_shader_parameter("squash", float(p.get("squash", 1.0)))
		m.set_shader_parameter("bend", float(p.get("bend", 0.0)))
		m.set_shader_parameter("knee", float(p.get("knee", 0.0)))
		m.set_shader_parameter("arm", float(p.get("arm", 0.0)))
		m.set_shader_parameter("hip", 0.64)
		m.set_shader_parameter("flash", float(p.get("flash", 0.0)))
		m.set_shader_parameter("width", 1.8)
		m.set_shader_parameter("strength", 0.9)
		m.set_shader_parameter("rim_color", Color(1.0, 0.87, 0.60))
		m.set_shader_parameter("rim_strength", 0.55)
		s.material = m
		add_child(s)

		# 脚底线：所有姿态的脚都应该落在这条线上
		var foot := Line2D.new()
		foot.points = PackedVector2Array([
			s.position + Vector2(-100, 0), s.position + Vector2(100, 0)])
		foot.width = 1.0
		foot.default_color = Color(0.9, 0.75, 0.35, 0.45)
		add_child(foot)

		var lab := Label.new()
		lab.text = String(p["label"])
		lab.position = s.position + Vector2(-86, 14)
		lab.add_theme_font_size_override("font_size", 14)
		lab.add_theme_color_override("font_color", Color(0.95, 0.90, 0.72))
		add_child(lab)
	print("[POSETEST] ready")
