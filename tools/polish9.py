# -*- coding: utf-8 -*-
"""game.gd 接入夜宴循环（幂等）。"""
import io

P = "scripts/game.gd"
s = io.open(P, encoding="utf-8").read()
orig = s

def rep(old, new):
    global s
    if old not in s:
        print("  MISS:", old[:55].replace("\n", "\\n"))
        return
    s = s.replace(old, new, 1)

rep("var _auto_i := 0",
    "var _auto_i := 0\n"
    "# ---- 夜宴循环：杀怪掉糖 → 走到糖罐存糖 → 罐满开席 ----\n"
    "var _candy := 0\n"
    "var _vat_fill := 0.0\n"
    "var _vats: Array[Node2D] = []\n"
    "var _dep_t := 0.0\n"
    "var _won := false\n"
    "const VAT_CAP := 15          # 存满需要的糖数\n"
    "const VAT_RANGE := 132.0     # 存糖的作用半径")

rep("""	body.z_index = 0
	root.add_child(body)""",
    """	body.z_index = 0
	root.add_child(body)
	_vats.append(body)""")

# 掉糖
rep("""	creeps.erase(u)""",
    """	creeps.erase(u)
	if u != boss:
		_candy += 1""")

# 存糖 + 开席
rep("""	# 刷怪
	_wave_t -= delta""",
    """	_vat_step(delta)

	# 刷怪
	_wave_t -= delta""")

rep("""func _sync_hud() -> void:""",
    """func _vat_step(delta: float) -> void:
	# 走到糖罐边上就自动存糖：不要求精确点击，手机上"点一下"永远是错的交互
	if hero.dead or _candy <= 0:
		return
	for v in _vats:
		if not is_instance_valid(v):
			continue
		if hero.position.distance_to(v.global_position) > VAT_RANGE:
			continue
		_dep_t -= delta
		if _dep_t <= 0.0:
			_dep_t = 0.20
			_candy -= 1
			_vat_fill = minf(1.0, _vat_fill + 1.0 / float(VAT_CAP))
			Fx.pickup(self, hero.position + Vector2(0, -24), Color(1.0, 0.74, 0.30))
			for vv in _vats:
				if is_instance_valid(vv):
					vv.set("fill", _vat_fill)
					vv.queue_redraw()
			if _vat_fill >= 1.0 and not _won:
				_won = true
				if hud != null:
					hud.show_banner("夜宴已满 · 开席！")
				_shake = 1.0
				Fx.ring(self, hero.position, Color(1.0, 0.78, 0.32), 260.0, 0.8)
		break


func _sync_hud() -> void:""")

rep("""	hud.set_cooldown(0, _atk_cd / Balance.HERO_ATK_CD)""",
    """	hud.set_cooldown(0, _atk_cd / Balance.HERO_ATK_CD)
	hud.set_candy(_candy, _vat_fill)""")

# 验收接口补上
rep('''		"shield": snappedf(_shield_t, 0.01),''',
    '''		"shield": snappedf(_shield_t, 0.01),
		"candy": _candy,
		"vat": snappedf(_vat_fill, 0.01),
		"won": _won,''')

if s != orig:
    io.open(P, "w", encoding="utf-8").write(s)
    print("patched game.gd")
