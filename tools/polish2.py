# -*- coding: utf-8 -*-
"""裂纹改双层 + 护盾高光软化（幂等）。"""
import io

P = "scripts/skill_fx.gd"
s = io.open(P, encoding="utf-8").read()

start = s.index("static func _crack(")
end = s.find("static func ", start + 10)
if end == -1:
    end = len(s)   # _crack 是文件最后一个函数
if "_crack2_done" in s:
    print("already patched")
    raise SystemExit(0)

new = '''static func _crack(parent: Node, from: Vector2, angle: float, length: float,
		color: Color) -> void:
	# _crack2_done
	# 两层：外层宽而暗（裂隙边上的土石反光），内层窄而亮（缝里透出来的光）。
	# 单层线怎么调都是"一根白线"，两层才有裂开的厚度。
	var pts := PackedVector2Array()
	var seg := 6
	var perp := Vector2(-sin(angle), cos(angle))
	for i in range(seg + 1):
		var t := float(i) / float(seg)
		var r := length * t
		pts.append(Vector2(cos(angle), sin(angle) * SQ) * r + perp * randf_range(-6.0, 6.0) * t)

	# 从裂口往外渐隐：源头最亮
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.30, 0.70, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.78),
		Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0),
	])

	var wide := Line2D.new()
	wide.material = _add_mat()
	wide.top_level = true
	wide.z_index = Z - 2
	wide.width = 6.5
	wide.joint_mode = Line2D.LINE_JOINT_ROUND
	wide.gradient = g
	wide.points = pts
	wide.modulate = Color(color.r, color.g, color.b, 0.0)
	parent.add_child(wide)
	wide.global_position = from

	var core := Line2D.new()
	core.material = _add_mat()
	core.top_level = true
	core.z_index = Z - 1
	core.width = 1.7
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	core.gradient = g
	core.points = pts
	core.modulate = Color(1, 0.95, 0.82, 0.0)
	parent.add_child(core)
	core.global_position = from

	for n in [wide, core]:
		var peak: float = 0.55 if n == wide else 1.0
		var t2 := n.create_tween()
		t2.set_parallel(true)
		t2.tween_property(n, "modulate:a", peak, 0.04)
		t2.chain().tween_interval(0.12)
		t2.chain().tween_property(n, "modulate:a", 0.0, 0.55)
		t2.chain().tween_callback(n.queue_free)


'''
s = s[:start] + new + s[end:]

s = s.replace("var spec := _glow(parent, c + Vector2(-27, -30), Color(1, 1, 1, 0.0), 30.0, 1.0)",
              "var spec := _glow(parent, c + Vector2(-24, -28), Color(1, 1, 1, 0.0), 46.0, 1.0)")
s = s.replace('spt.tween_property(spec, "modulate:a", 0.62, 0.10)',
              'spt.tween_property(spec, "modulate:a", 0.40, 0.10)')

io.open(P, "w", encoding="utf-8").write(s)
print("ok", len(s))
