import io

p = "scripts/unit.gd"
s = io.open(p, encoding="utf-8").read()
orig = s

# ---------------------------------------------------------------- 1) 状态变量
a = "var _hp_fx: float = 1.0          # 血条\"残影\"用的滞后值"
b = ("var _hp_fx: float = 1.0          # 血条\"残影\"用的滞后值\n"
     "\n"
     "# ---- 程序化动作 ----\n"
     "# 贴图只有一帧，动作全靠顶点变形。所以这里维护的是\"动作参数\"，不是帧序号。\n"
     "var _mat: ShaderMaterial\n"
     "var _prev_pos := Vector2.ZERO\n"
     "var _has_prev := false\n"
     "var _vel := Vector2.ZERO         # 由位置差分算出来，不依赖外部喂\n"
     "var _phase := 0.0                # 走路相位\n"
     "var _step_side := 0              # 上一次落脚在哪一侧，用来触发扬尘\n"
     "var _lean := 0.0                 # 当前倾角（速度带来的）\n"
     "var _swing := 0.0                # 挥砍甩动（一次性的）\n"
     "var _sq := 1.0                   # 纵向压缩\n"
     "var _sq_impulse := 0.0           # 受击/落地的瞬时压缩")
assert a in s
s = s.replace(a, b)

# ---------------------------------------------------------------- 2) 换着色器
a = ("\tvar mat := ShaderMaterial.new()\n"
     "\tmat.shader = load(\"res://shaders/outline.gdshader\")")
b = ("\tvar mat := ShaderMaterial.new()\n"
     "\t# 一个着色器同时管：顶点变形（动作）+ 描边 + 轮廓光 + 闪白。\n"
     "\t# Sprite2D 只能挂一个 material，所以不能再像以前那样描边一个、变形一个。\n"
     "\tmat.shader = load(\"res://shaders/unit.gdshader\")\n"
     "\tmat.set_shader_parameter(\"half_h\", tex.get_height() * 0.5)")
assert a in s
s = s.replace(a, b)

a = "\t_sprite.material = mat\n\tadd_child(_sprite)"
b = "\t_mat = mat\n\t_sprite.material = mat\n\tadd_child(_sprite)"
assert a in s
s = s.replace(a, b)

# ---------------------------------------------------------------- 3) _process 里的动作驱动
a = ("func _process(delta: float) -> void:\n"
     "\t_t += delta\n"
     "\n"
     "\t# 呼吸：极小的纵向浮动，让静止的单位不死板（幅度按体型缩放）\n"
     "\tvar bob: float = def[\"bob\"]\n"
     "\t# 击退衰减：只挪贴图，不改 position，避免和推挤/寻路互相拉扯\n"
     "\t_knock = _knock.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))\n"
     "\t_sprite.position.x = _knock.x\n"
     "\t_sprite.position.y = -def[\"height\"] * 0.5 + sin(_t * 2.1) * bob + _knock.y\n")
b = ("func _process(delta: float) -> void:\n"
     "\t_t += delta\n"
     "\tif delta <= 0.0:\n"
     "\t\treturn\n"
     "\n"
     "\t# 速度用位置差分算：不管是谁在挪这个单位（摇杆、寻路、推挤、击退），\n"
     "\t# 身体都会跟着动起来。这样加动作是一处改、全体受益。\n"
     "\tif _has_prev:\n"
     "\t\t_vel = _vel.lerp((position - _prev_pos) / delta, clampf(delta * 16.0, 0.0, 1.0))\n"
     "\t_prev_pos = position\n"
     "\t_has_prev = true\n"
     "\tvar spd: float = _vel.length()\n"
     "\n"
     "\t# 走路相位：速度越快迈得越快（不是时间驱动，站着不动就不会原地踏步）\n"
     "\t_phase += spd * delta * 0.055\n"
     "\tvar gait: float = clampf(spd / 210.0, 0.0, 1.0)\n"
     "\n"
     "\t# 落脚检测：sin 过零就是一步踩下去，脚下扬一小撮尘\n"
     "\tvar side: int = 1 if sin(_phase) >= 0.0 else -1\n"
     "\tif side != _step_side:\n"
     "\t\t_step_side = side\n"
     "\t\tif gait > 0.25:\n"
     "\t\t\t_step_dust(gait)\n"
     "\t\t\t_sq_impulse = minf(_sq_impulse + 0.10, 0.22)\n"
     "\n"
     "\t# 呼吸：极小的纵向浮动，让静止的单位不死板（幅度按体型缩放）\n"
     "\tvar bob: float = def[\"bob\"]\n"
     "\tvar step_bob: float = absf(sin(_phase)) * 2.4 * gait\n"
     "\t# 击退衰减：只挪贴图，不改 position，避免和推挤/寻路互相拉扯\n"
     "\t_knock = _knock.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))\n"
     "\t_sprite.position.x = _knock.x\n"
     "\t_sprite.position.y = -def[\"height\"] * 0.5 + sin(_t * 2.1) * bob + step_bob + _knock.y\n"
     "\n"
     "\t_apply_motion(delta, gait)\n"
     "\n"
     "\t# 血条滞后值：被打掉的那一截先白一下再缩，比瞬间跳变有信息量\n"
     "\t_hp_fx = lerpf(_hp_fx, hp_ratio(), clampf(delta * 3.2, 0.0, 1.0))\n"
     "\tif absf(_hp_fx - hp_ratio()) > 0.002:\n"
     "\t\t_bar.queue_redraw()\n"
     "\n"
     "\t# 朝向\n"
     "\t_sprite.flip_h = facing < 0.0\n"
     "\n"
     "\tif _mark != null:\n"
     "\t\t_mark.position = Vector2(0, -def[\"height\"] - 26.0 + sin(_t * 2.6) * 3.0)\n")
assert a in s
s = s.replace(a, b)

# 删掉 _process 末尾原来的血条/朝向/闪白/标记段（已合并到上面）
a = ("\n"
     "\t# 血条滞后值：被打掉的那一截先白一下再缩，比瞬间跳变有信息量\n"
     "\t_hp_fx = lerpf(_hp_fx, hp_ratio(), clampf(delta * 3.2, 0.0, 1.0))\n"
     "\tif absf(_hp_fx - hp_ratio()) > 0.002:\n"
     "\t\t_bar.queue_redraw()\n"
     "\n"
     "\t# 朝向\n"
     "\t_sprite.flip_h = facing < 0.0\n"
     "\n"
     "\t# 受击闪白\n"
     "\tif _flash > 0.0:\n"
     "\t\t_flash = maxf(0.0, _flash - delta * 6.0)\n"
     "\t\tvar f: float = _flash\n"
     "\t\t_sprite.modulate = Color(_tint.r + f * 2.2, _tint.g + f * 1.5, _tint.b + f * 1.5, 1.0)\n"
     "\telif _sprite.modulate != _tint:\n"
     "\t\t_sprite.modulate = _tint\n"
     "\n"
     "\tif _mark != null:\n"
     "\t\t_mark.position = Vector2(0, -def[\"height\"] - 26.0 + sin(_t * 2.6) * 3.0)\n")
assert a in s
s = s.replace(a, "\n")

assert s != orig
io.open(p, "w", encoding="utf-8").write(s)
print("unit.gd: motion state + process rewritten")
