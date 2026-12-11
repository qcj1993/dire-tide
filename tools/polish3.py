# -*- coding: utf-8 -*-
"""HUD/预警/Boss 手感修正（幂等）。"""
import io

def patch(path, pairs):
    s = io.open(path, encoding="utf-8").read()
    orig = s
    for old, new in pairs:
        if old not in s:
            print("  MISS:", path, "|", old[:60].replace("\n", "\\n"))
            continue
        s = s.replace(old, new)
    if s != orig:
        io.open(path, "w", encoding="utf-8").write(s)
        print("  patched", path)

# ---- HUD ----
patch("scripts/hud.gd", [
    # 普攻键的 0.42s 冷却不该把图标压暗（会看起来像"一直不可用"）
    ("		_draw_symbol(c, r, i, ready)",
     "		# 普攻是 0.42s 的高频键，用冷却压暗会一直闪，所以图标永远满亮度\n"
     "		_draw_symbol(c, r, i, true if i == 0 else ready)"),
    # 摇杆推杆：再小一圈、再暗一点，别抢主角
    ("	_joy_knob_r = _joy_base_r * 0.44", "	_joy_knob_r = _joy_base_r * 0.38"),
    ("		var col := Color(1.0, 0.80 + 0.14 * t, 0.50 + 0.30 * t, 0.13 + 0.09 * float(i))",
     "		var col := Color(1.0, 0.78 + 0.14 * t, 0.48 + 0.30 * t, 0.09 + 0.07 * float(i))"),
])

# ---- 预警圈 ----
patch("scripts/telegraph.gd", [
    # 0.13 的红在暗地上等于"一块黑饼"，改成能看出是红的
    ("			draw_colored_polygon(pts, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.13))",
     "			draw_colored_polygon(pts, Color(C_WARN.r, C_WARN.g, C_WARN.b, 0.26))"),
    ("const C_WARN := Color(0.95, 0.26, 0.14)",
     "const C_WARN := Color(1.0, 0.32, 0.18)"),
])

# ---- game.gd ----
patch("scripts/game.gd", [
    # Boss 也要参与推挤：不然英雄和 Boss 会站进对方身体里
    ("""func _separate() -> void:
	var all: Array[Unit] = []
	if not hero.dead:
		all.append(hero)
	for c in creeps:
		if not c.dead and is_instance_valid(c):
			all.append(c)""",
     """func _separate() -> void:
	var all: Array[Unit] = []
	if not hero.dead:
		all.append(hero)
	for c in creeps:
		if not c.dead and is_instance_valid(c):
			all.append(c)
	# Boss 也进推挤表：它 push_r=84，英雄会自然被顶到身前，不会"站进肚子里"
	if boss != null and is_instance_valid(boss) and not boss.dead:
		all.append(boss)"""),
    # 包围位从 58 拉到 72：五个小怪才真正散开
    ("		var hold := hero.position + away.normalized() * 58.0",
     "		var hold := hero.position + away.normalized() * 72.0"),
    # 刷怪上限收一点，同时别让它们一直满编压制
    ("	if alive >= 7:", "	if alive >= 6:"),
])

# ---- 平衡 ----
patch("scripts/config.gd", [
    ("const CREEP_ATK_DMG := 9.0", "const CREEP_ATK_DMG := 8.0"),
    ("const HERO_REGEN := 5.0", "const HERO_REGEN := 10.0"),
])
print("done")
