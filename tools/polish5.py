# -*- coding: utf-8 -*-
"""队伍色调区分 + 主角选中圈/头顶标记（幂等）。"""
import io


def patch(path, pairs):
    s = io.open(path, encoding="utf-8").read()
    orig = s
    for old, new in pairs:
        if old not in s:
            print("  MISS:", path, "|", old[:50].replace("\n", "\\n"))
            continue
        s = s.replace(old, new, 1)
    if s != orig:
        io.open(path, "w", encoding="utf-8").write(s)
        print("  patched", path)


patch("scripts/unit.gd", [
    ("var _knock := Vector2.ZERO       # 受击位移：只挪贴图，不动 position",
     "var _knock := Vector2.ZERO       # 受击位移：只挪贴图，不动 position\n"
     "var _tint := Color(1, 1, 1)      # 队伍色调：主角原色，敌人往脏黄偏\n"
     "var _mark: Node2D"),

    # 描边参数：主角轮廓光加强
    ('		mat.set_shader_parameter("rim_strength", 0.62)\n		mat.set_shader_parameter("rim_width", 3.4)',
     '		mat.set_shader_parameter("rim_strength", 0.88)\n		mat.set_shader_parameter("rim_width", 4.2)'),

    # 在描边之后设定队伍色调 + 主角头顶标记
    ("""	_sprite.material = mat
	add_child(_sprite)""",
     """	_sprite.material = mat
	add_child(_sprite)

	# 队伍色调：主角保持原色，敌人整体推成"脏黄/褐"，跟主角的冷绿拉开。
	# 改不了贴图，就改 modulate —— 这是最便宜也最有效的一招：
	# 玩家扫一眼就能分清"我"和"怪"，比任何 UI 都直接。
	if kind == "creep":
		_tint = Color(1.45, 0.78, 0.62)
	elif kind == "boss":
		_tint = Color(1.20, 0.92, 0.84)
	else:
		_tint = Color(1.0, 1.0, 1.0)
	_sprite.modulate = _tint

	# 主角头顶的玩家标记：一个缓慢上下浮动的金色尖角
	if kind == "hero":
		_mark = Node2D.new()
		_mark.z_index = 18
		_mark.draw.connect(_draw_mark)
		add_child(_mark)
		_mark.queue_redraw()"""),

    # 受击闪白要走 _tint 基底，否则一闪就把队伍色洗掉了
    ("""	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		var f: float = _flash
		_sprite.modulate = Color(1.0 + f * 2.2, 1.0 + f * 1.5, 1.0 + f * 1.5, 1.0)
	elif _sprite.modulate != Color(1, 1, 1, 1):
		_sprite.modulate = Color(1, 1, 1, 1)""",
     """	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		var f: float = _flash
		_sprite.modulate = Color(_tint.r + f * 2.2, _tint.g + f * 1.5, _tint.b + f * 1.5, 1.0)
	elif _sprite.modulate != _tint:
		_sprite.modulate = _tint

	if _mark != null:
		_mark.position = Vector2(0, -def["height"] - 26.0 + sin(_t * 2.6) * 3.0)"""),

    # 选中圈：原来是 2.2px 低透明，暗地上基本看不见
    ("""	var col := Color(0.78, 0.94, 0.52, 0.50) if team == 0 else Color(0.95, 0.35, 0.30, 0.45)
	_ring.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, col, 2.2, true)
	_ring.draw_arc(Vector2.ZERO, r - 2.4, 0.0, TAU, 56, Color(col.r, col.g, col.b, col.a * 0.35), 1.2, true)""",
     """	var col := Color(0.86, 1.00, 0.58, 0.92) if team == 0 else Color(0.95, 0.35, 0.30, 0.45)
	_ring.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, col, 3.0, true)
	_ring.draw_arc(Vector2.ZERO, r - 3.4, 0.0, TAU, 56, Color(col.r, col.g, col.b, col.a * 0.30), 1.4, true)
	# 外侧一圈淡光：贴在暗地上像"地灯"，主角位置一眼可见
	if team == 0:
		_ring.draw_arc(Vector2.ZERO, r + 3.0, 0.0, TAU, 56, Color(col.r, col.g, col.b, 0.20), 5.0, true)"""),
])

# 主角头顶的金色尖角
patch("scripts/unit.gd", [
    ("static func soft_dot() -> Texture2D:",
     """func _draw_mark() -> void:
	# 金色尖角 + 底下一小段光柱：手机上一眼找到自己
	var col := Color(1.0, 0.86, 0.42, 0.95)
	_mark.draw_colored_polygon(PackedVector2Array([
		Vector2(0, 10), Vector2(-9, -6), Vector2(9, -6),
	]), col)
	_mark.draw_line(Vector2(-6, -6), Vector2(6, -6), Color(1, 0.96, 0.78, 0.55), 1.6, true)


static func soft_dot() -> Texture2D:"""),
])

print("done")
