import io

# ---------------------------------------------------------------- 1) Fx.step
p = "scripts/fx.gd"
s = io.open(p, encoding="utf-8").read()
anchor = "static func pickup(parent: Node, pos: Vector2, color: Color) -> void:"
assert anchor in s
new_fn = (
    "static func step(parent: Node, pos: Vector2, size: float) -> void:\n"
    "\t# 落脚扬尘：一个软光斑放大淡出。\n"
    "\t# 这一步每一次落脚都要出，绝不能用 GPUParticles —— 那是每帧几毫秒的代价。\n"
    "\t# 一张 64px 软点 + 一个 tween，成本可以忽略，但\"有脚步\"立刻就不像平移了。\n"
    "\tvar sp := Sprite2D.new()\n"
    "\tsp.texture = _dot_texture()\n"
    "\tsp.z_index = -40\n"
    "\tsp.scale = Vector2(size, size * 0.42) / 64.0\n"
    "\tsp.modulate = Color(0.62, 0.56, 0.46, 0.30)\n"
    "\tparent.add_child(sp)\n"
    "\tsp.global_position = pos\n"
    "\tvar t := sp.create_tween()\n"
    "\tt.set_parallel(true)\n"
    "\tt.tween_property(sp, \"scale\", Vector2(size * 2.1, size * 0.9) / 64.0, 0.34)\n"
    "\tt.tween_property(sp, \"modulate:a\", 0.0, 0.34)\n"
    "\tt.chain().tween_callback(sp.queue_free)\n"
    "\n"
    "\n"
) + anchor
s = s.replace(anchor, new_fn, 1)
io.open(p, "w", encoding="utf-8").write(s)
print("fx.step added")

# ---------------------------------------------------------------- 2) unit.gd 动作方法
p = "scripts/unit.gd"
s = io.open(p, encoding="utf-8").read()

anchor = "func face_to(dir_x: float) -> void:"
assert anchor in s
methods = (
    "# ---------------------------------------------------------------- 动作\n"
    "func _apply_motion(delta: float, gait: float) -> void:\n"
    "\tif _mat == null:\n"
    "\t\treturn\n"
    "\t# 倾角：往哪跑就往哪倾。注意 flip_h 把顶点镜像了，\n"
    "\t# 所以局部角度要再乘一次 facing，世界里看过去才是\"朝前进方向倒\"。\n"
    "\tvar want: float = clampf(_vel.x / 430.0, -1.0, 1.0) * 0.20\n"
    "\t_lean = lerpf(_lean, want, clampf(delta * 10.0, 0.0, 1.0))\n"
    "\n"
    "\t# 压缩：受击和落脚给一个瞬时凹，然后自己弹回来\n"
    "\t_sq_impulse = maxf(0.0, _sq_impulse - delta * 1.15)\n"
    "\tvar sq: float = 1.0 - _sq_impulse + sin(_phase * 2.0) * 0.012 * gait\n"
    "\t_sq = lerpf(_sq, sq, clampf(delta * 18.0, 0.0, 1.0))\n"
    "\n"
    "\t_mat.set_shader_parameter(\"lean\", (_lean + _swing) * facing)\n"
    "\t_mat.set_shader_parameter(\"stride\", sin(_phase) * 0.14 * gait * facing)\n"
    "\t_mat.set_shader_parameter(\"squash\", _sq)\n"
    "\tif _flash > 0.0:\n"
    "\t\t_flash = maxf(0.0, _flash - delta * 5.5)\n"
    "\t_mat.set_shader_parameter(\"flash\", _flash)\n"
    "\n"
    "\n"
    "func swing(power: float = 1.0) -> void:\n"
    "\t# 挥砍：先用一个反向小角度\"拉弓\"，再快速甩出去，最后回正。\n"
    "\t# 有没有这一段，就是\"站着放技能\"和\"在打人\"的区别。\n"
    "\tif dead or _mat == null:\n"
    "\t\treturn\n"
    "\tvar t := create_tween()\n"
    "\tt.tween_property(self, \"_swing\", -0.26 * power, 0.07)\n"
    "\tt.tween_property(self, \"_swing\", 0.52 * power, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)\n"
    "\tt.tween_property(self, \"_swing\", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)\n"
    "\n"
    "\n"
    "func _step_dust(gait: float) -> void:\n"
    "\tvar host := get_parent()\n"
    "\tif host == null:\n"
    "\t\treturn\n"
    "\tFx.step(host, position + Vector2(randf_range(-5.0, 5.0), -2.0),\n"
    "\t\tfloat(def[\"push_r\"]) * (0.42 + 0.36 * gait))\n"
    "\n"
    "\n"
) + anchor
s = s.replace(anchor, methods, 1)

# 受击：走着色器闪白 + 压缩，不再用 modulate
a = ("\thp -= amount\n"
     "\t_flash = 1.0\n"
     "\t_bar.queue_redraw()")
b = ("\thp -= amount\n"
     "\t_flash = 1.0\n"
     "\t_sq_impulse = minf(_sq_impulse + 0.20, 0.32)\n"
     "\t_bar.queue_redraw()")
assert a in s
s = s.replace(a, b)

io.open(p, "w", encoding="utf-8").write(s)
print("unit.gd motion methods added")
