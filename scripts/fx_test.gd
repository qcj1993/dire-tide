extends Node2D
## FX 库的运行时验收：把 6 个特效依次打出来，截图看是否真的可见、是否残留节点。

const FX_PATH := "res://scripts/fx.gd"

var fx
var t := 0.0
var fired := {}


func _ready() -> void:
	fx = load(FX_PATH)
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.12, 0.10)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = -10
	layer.add_child(bg)
	add_child(layer)
	print("[FXTEST] loaded ", fx)


func _process(dt: float) -> void:
	t += dt
	if not fired.has("burst") and t > 0.20:
		fired["burst"] = true
		fx.burst(self, Vector2(220, 260), Color(1.0, 0.45, 0.30), 24, 320.0)
	if not fired.has("ring") and t > 0.40:
		fired["ring"] = true
		fx.ring(self, Vector2(560, 260), Color(0.55, 0.85, 1.0), 130.0, 0.35)
	if not fired.has("spark") and t > 0.60:
		fired["spark"] = true
		fx.spark(self, Vector2(220, 470), Vector2(1, -0.3), Color(1.0, 0.9, 0.5))
	if not fired.has("smoke") and t > 0.80:
		fired["smoke"] = true
		fx.smoke(self, Vector2(560, 470), Color(0.25, 0.28, 0.26), 46.0)
	if not fired.has("pickup") and t > 1.00:
		fired["pickup"] = true
		fx.pickup(self, Vector2(900, 260), Color(1.0, 0.75, 0.25))
	if not fired.has("nova") and t > 1.20:
		fired["nova"] = true
		fx.nova(self, Vector2(900, 470), Color(0.75, 0.55, 1.0), 170.0)
	if t > 1.6:
		for k in ["burst", "ring", "spark", "smoke", "pickup", "nova"]:
			if not fired.has(k):
				print("[FXTEST] 未触发: ", k)
		print("[FXTEST] done, particles=", _count_particles())


func _count_particles() -> int:
	var n := 0
	for c in get_children():
		if c is GPUParticles2D:
			n += 1
	return n


func debug_state() -> Dictionary:
	return {"fx_children": get_child_count(), "particles": _count_particles(), "t": t}
