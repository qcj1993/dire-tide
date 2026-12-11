extends Node2D
## 技能特效运行时验收：四招依次放，逐帧截图。
##
## 验收点：
##   1) 前摇是否看得出来（不是一帧就炸）
##   2) 爆发是否"亮"（加法混合在暗场上要真发光，不能是灰块）
##   3) 余韵是否留得住（0.5s 内不该剩一堆硬边残影）
##   4) 尺寸是否与角色匹配（拿 hero.png 当尺子）

const HERO_H := 118.0

var t := 0.0
var done := {}
var log_hits: Array = []

var plan := [
	{"at": 0.25, "kind": "nova", "pos": Vector2(260, 420), "color": Color(0.48, 0.78, 1.0)},
	{"at": 1.15, "kind": "shield", "pos": Vector2(560, 420), "color": Color(0.42, 0.82, 1.0)},
	{"at": 2.05, "kind": "howl", "pos": Vector2(860, 420), "color": Color(1.0, 0.62, 0.26)},
	{"at": 2.95, "kind": "stone", "pos": Vector2(1100, 420), "color": Color(0.72, 0.60, 0.38)},
]


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	var bg := ColorRect.new()
	bg.color = Color(0.105, 0.125, 0.100)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	add_child(layer)

	# 尺子：真角色贴图，判断特效尺寸有没有大过头
	for i in 4:
		var h := Sprite2D.new()
		h.texture = load("res://assets/units/hero.png")
		var sc := HERO_H / float(h.texture.get_height())
		h.scale = Vector2(sc, sc)
		h.position = plan[i]["pos"] + Vector2(0, -14)
		h.z_index = 5
		add_child(h)

	# 地面参考线：确认环的竖向压扁是否贴合透视
	var grid := Node2D.new()
	grid.z_index = -5
	add_child(grid)
	grid.draw.connect(func() -> void:
		for x in range(0, 1280, 40):
			grid.draw_line(Vector2(x, 0), Vector2(x, 720), Color(1, 1, 1, 0.022), 1.0)
		for y in range(0, 720, 40):
			grid.draw_line(Vector2(0, y), Vector2(1280, y), Color(1, 1, 1, 0.022), 1.0)
	)

	print("[SKILLTEST] ready plan=", plan.size())


func _process(delta: float) -> void:
	t += delta
	for i in plan.size():
		var key: String = "c%d" % i
		if done.has(key):
			continue
		if t >= float(plan[i]["at"]):
			done[key] = true
			var e: Dictionary = plan[i]
			SkillFx.cast(self, e["kind"], e["pos"], Vector2.LEFT, e["color"])
			log_hits.append([e["kind"], snappedf(t, 0.01)])
			print("[CAST] ", e["kind"], " t=", snappedf(t, 0.01))


func debug_state() -> Dictionary:
	var fx_nodes := 0
	for c in get_children():
		if c is Node2D and c.z_index >= 60:
			fx_nodes += 1
	return {"t": snappedf(t, 0.01), "casts": log_hits.size(), "fx_nodes": fx_nodes}
