extends Node2D
## 弹道模块的运行时验收：三种弹道各打一发，逐帧截图看形态与位移。
##
## 验收点（对应我给本地模型的接口契约）：
##   1) 是否真的"飞"过去（不是一帧到位）
##   2) 是否按 speed 走完应有的时间
##   3) 拖尾是否连贯
##   4) 到点是否发 impacted 并自毁（不留垃圾节点）

const PROJ_PATH := "res://scripts/projectile.gd"

var proj: GDScript
var t := 0.0
var fired := {}
var hits: Array = []
var spawned := 0
var trace: Array = []

var slots := {
	"bolt": Vector2(220, 250),
	"glob": Vector2(640, 250),
	"cleaver": Vector2(1060, 250),
}


func _ready() -> void:
	proj = load(PROJ_PATH)
	var layer := CanvasLayer.new()
	layer.layer = -10
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.14, 0.11)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	add_child(layer)
	print("[PROJTEST] loaded ", proj != null)


func _process(dt: float) -> void:
	t += dt

	for kind: String in ["bolt", "glob", "cleaver"]:
		var key: String = "fire_" + kind
		if not fired.has(key) and t > 0.20:
			fired[key] = true
			_shoot(kind, slots[kind])

	if t > 0.30 and t < 0.70:
		for c in get_children():
			if c is Node2D and c.has_method("_draw") and c.get("_kind") != null:
				trace.append([c.get("_kind"), snappedf(c.global_position.x, 0.1), snappedf(c.global_position.y, 0.1)])

	if t > 1.4 and not fired.has("report"):
		fired["report"] = true
		print("[PROJTEST] spawned=", spawned, " hits=", hits.size(), " 残留节点=", _live())
		for h in hits:
			print("   hit: pos=", h)
		if trace.size() > 0:
			print("[PROJTEST] 位移采样(前5): ", trace.slice(0, 5))


func _shoot(kind: String, from: Vector2) -> void:
	var p = proj.spawn(self, {
		"from": from,
		"to": from + Vector2(240, 120),
		"speed": 420.0,
		"color": Color(1.0, 0.76, 0.34),
		"kind": kind,
		"trail": 40.0,
		"radius": 7.0,
	})
	spawned += 1
	if p != null and p.has_signal("impacted"):
		p.impacted.connect(func(pos, tgt): hits.append([snappedf(pos.x, 0.1), snappedf(pos.y, 0.1)]))


func _live() -> int:
	var n := 0
	for c in get_children():
		if c is Node2D and c.get("_kind") != null:
			n += 1
	return n


func debug_state() -> Dictionary:
	return {"spawned": spawned, "hits": hits.size(), "live": _live(), "trace": trace.size()}
