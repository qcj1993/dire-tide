# -*- coding: utf-8 -*-
"""相机震屏 + 出手反馈 + HUD 安全区（幂等）。"""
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


# ---------------- game.gd ----------------
patch("scripts/game.gd", [
    ("var _dead_t := 0.0", "var _dead_t := 0.0\nvar _shake := 0.0"),
    # 相机：软跟随之后再叠震屏
    ("""	# 相机软跟随
	camera.position = camera.position.lerp(hero.position + Vector2(0, -30), 1.0 - pow(0.001, delta))""",
     """	# 相机软跟随
	camera.position = camera.position.lerp(hero.position + Vector2(0, -30), 1.0 - pow(0.001, delta))
	# 震屏叠在跟随之后：否则下一帧的 lerp 会把它吃掉
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.2)
		var s := _shake * _shake
		camera.position += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * s * 16.0"""),
    # 普攻出手：主角挤压 + 轻微震感
    ("""	_atk_cd = Balance.HERO_ATK_CD
	hero.face_to(tgt.position.x - hero.position.x)
	_fire(hero, tgt)""",
     """	_atk_cd = Balance.HERO_ATK_CD
	hero.face_to(tgt.position.x - hero.position.x)
	hero.pulse(0.8)
	_fire(hero, tgt)"""),
    # 施法：挤压 + 震屏
    ("""	SkillFx.cast(self, kind, hero.position, dir, s["color"])""",
     """	hero.pulse(1.2)
	SkillFx.cast(self, kind, hero.position, dir, s["color"])
	_shake = maxf(_shake, 0.55 if kind != "shield" else 0.25)"""),
    # Boss 砸地：整屏晃
    ("""	var reach := radius + float(hero.def["hurt_r"]) * 0.5""",
     """	_shake = maxf(_shake, 1.0 if kind == "slam" else 0.7)
	var reach := radius + float(hero.def["hurt_r"]) * 0.5"""),
])

# ---------------- hud.gd ----------------
patch("scripts/hud.gd", [
    ("var _btn_centers: Array[Vector2] = []",
     "var _btn_centers: Array[Vector2] = []\n"
     "# 安全区（刘海/圆角/底部横条）。只有真机才用，桌面上全是 0，不影响布局\n"
     "var _pad_l := 0.0\nvar _pad_t := 0.0\nvar _pad_r := 0.0\nvar _pad_b := 0.0"),
    ("""	var m := minf(_w, _h)

	_joy_base_r = m * 0.128
	_joy_knob_r = _joy_base_r * 0.38
	_joy_home = Vector2(_w * 0.155, _h * 0.775)
	_zone_w = _w * 0.46""",
     """	var m := minf(_w, _h)

	_read_safe_area()
	_joy_base_r = m * 0.128
	_joy_knob_r = _joy_base_r * 0.38
	_joy_home = Vector2(_pad_l + _w * 0.155, _h - _pad_b - _h * 0.225)
	_zone_w = _w * 0.46"""),
    ("	var main_c := Vector2(_w * 0.845, _h * 0.745)",
     "	var main_c := Vector2(_w - _pad_r - _w * 0.155, _h - _pad_b - _h * 0.255)"),
])

# 把安全区读出来 + 血条/ Boss 条避开刘海
patch("scripts/hud.gd", [
    ("""func _add_layer() -> Control:""",
     """func _read_safe_area() -> void:
	# 桌面端 get_display_safe_area() 会返回"去掉任务栏的屏幕"，套进布局会错位，
	# 所以只在 iOS 上采信它。
	if OS.get_name() != "iOS":
		_pad_l = 0.0
		_pad_t = 0.0
		_pad_r = 0.0
		_pad_b = 0.0
		return
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return
	var area := DisplayServer.get_display_safe_area()
	var kx := _w / float(win.x)
	var ky := _h / float(win.y)
	_pad_l = maxf(0.0, float(area.position.x) * kx)
	_pad_t = maxf(0.0, float(area.position.y) * ky)
	_pad_r = maxf(0.0, _w - float(area.position.x + area.size.x) * kx)
	_pad_b = maxf(0.0, _h - float(area.position.y + area.size.y) * ky)
	# 横屏时刘海那一侧的 inset 会很大，留一点呼吸位
	_pad_l += 4.0 if _pad_l > 1.0 else 0.0
	_pad_r += 4.0 if _pad_r > 1.0 else 0.0
	_pad_b += 6.0 if _pad_b > 1.0 else 0.0
	_pad_t += 2.0 if _pad_t > 1.0 else 0.0


func _add_layer() -> Control:"""),
    ("	var x := 30.0\n	var y := 30.0", "	var x := 30.0 + _pad_l\n	var y := 30.0 + _pad_t"),
    ("	var y := 30.0\n	var ratio := clampf(_boss_hp / _boss_max, 0.0, 1.0)",
     "	var y := 26.0 + _pad_t\n	var ratio := clampf(_boss_hp / _boss_max, 0.0, 1.0)"),
])

print("done")
