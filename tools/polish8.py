# -*- coding: utf-8 -*-
"""夜宴循环：掉糖 / 存糖 / 罐子涨满（幂等）。"""
import io


def patch(path, pairs):
    s = io.open(path, encoding="utf-8").read()
    orig = s
    for old, new in pairs:
        if old not in s:
            print("  MISS:", path, "|", old[:55].replace("\n", "\\n"))
            continue
        s = s.replace(old, new, 1)
    if s != orig:
        io.open(path, "w", encoding="utf-8").write(s)
        print("  patched", path)


# ---------------- 糖罐：液面跟着存量涨 ----------------
patch("scripts/vat_draw.gd", [
    ("const SUGAR_HOT := Color(1.0, 0.86, 0.55)",
     "const SUGAR_HOT := Color(1.0, 0.86, 0.55)\n\n"
     "# 存量 0..1：液面高度 + 亮度都跟着走，玩家不看 UI 也知道还差多少\n"
     "var fill := 0.0"),
    ("""	# 糖浆表面：一圈亮边 + 中心高光点
	draw_colored_polygon(_ellipse(Vector2(0, -24), 33, 9), SUGAR)
	draw_colored_polygon(_ellipse(Vector2(-8, -26), 14, 4), SUGAR_HOT)""",
     """	# 糖浆表面：一圈亮边 + 中心高光点。
	# 液面随 fill 上升（从罐底 -8 涨到罐口 -25），越满越亮越烫
	var level: float = -8.0 - 17.0 * clampf(fill, 0.0, 1.0)
	var rx: float = 24.0 + 9.0 * clampf(fill, 0.0, 1.0)
	var syrup: Color = SUGAR.lerp(Color(1.0, 0.86, 0.4), clampf(fill, 0.0, 1.0))
	draw_colored_polygon(_ellipse(Vector2(0, level), rx, rx * 0.27), syrup)
	draw_colored_polygon(_ellipse(Vector2(-8, level - 2), rx * 0.42, rx * 0.12), SUGAR_HOT)
	if fill > 0.55:
		# 满了会冒泡：一个随时间缩放的亮点，提示"可以收了"
		var b: float = 3.0 + 2.0 * sin(Time.get_ticks_msec() * 0.006)
		draw_circle(Vector2(6, level - 1), b, Color(1.0, 0.95, 0.75, 0.7))"""),
])

# ---------------- HUD：糖数 + 夜宴进度 + 横幅 ----------------
patch("scripts/hud.gd", [
    ("var _flash := 0.0",
     "var _flash := 0.0\nvar _candy := 0\nvar _vat := 0.0\nvar _banner := 0.0\nvar _banner_txt := \"\""),
    ("""func feedback_hit() -> void:""",
     """func set_candy(carried: int, vat_fill: float) -> void:
	if carried == _candy and is_equal_approx(vat_fill, _vat):
		return
	_candy = carried
	_vat = clampf(vat_fill, 0.0, 1.0)
	_hp_layer.queue_redraw()


func show_banner(text: String) -> void:
	_banner_txt = text
	_banner = 1.0
	_boss_layer.queue_redraw()
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_banner = v
		_boss_layer.queue_redraw()
	, 1.0, 0.0, 3.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func feedback_hit() -> void:"""),
    # 糖数 + 夜宴进度条画在英雄卡下面
    ("""	_hp_layer.draw_string(f, Vector2(bx, y - 6.0), "复仇之魂", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_WARM)""",
     """	_hp_layer.draw_string(f, Vector2(bx, y - 6.0), "复仇之魂", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_WARM)

	# ---- 夜宴进度：一条细长条 + 糖数 ----
	var vy := y + bar_h + 26.0
	var vw := bar_w * 0.72
	_hp_layer.draw_rect(Rect2(bx, vy, vw, 7.0), Color(0.05, 0.04, 0.035, 0.9))
	_hp_layer.draw_rect(Rect2(bx, vy, vw * _vat, 7.0), Color(1.0, 0.66, 0.24, 0.95))
	_hp_layer.draw_rect(Rect2(bx, vy, vw * _vat, 2.6), Color(1.0, 0.88, 0.55, 0.55))
	_hp_layer.draw_rect(Rect2(bx, vy, vw, 7.0), C_EDGE_DIM, false, 1.0)
	_hp_layer.draw_string(f, Vector2(bx, vy - 4.0), "夜宴", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.72))

	# 糖数：一个糖浆滴的图标 + 数字
	var cx := bx + vw + 16.0
	var cy := vy + 3.0
	_hp_layer.draw_circle(Vector2(cx, cy), 7.0, Color(1.0, 0.72, 0.26, 0.95))
	_hp_layer.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 4.0, cy - 5.0), Vector2(cx + 4.0, cy - 5.0), Vector2(cx, cy - 12.0),
	]), Color(1.0, 0.80, 0.40, 0.95))
	_hp_layer.draw_circle(Vector2(cx - 2.0, cy - 2.0), 2.0, Color(1, 0.96, 0.82, 0.9))
	_hp_layer.draw_string(f, Vector2(cx + 12.0, cy + 5.0), "x %d" % _candy,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_WARM)"""),
])

# 横幅画在 boss 层（永远是空的区域）
patch("scripts/hud.gd", [
    ("""	_boss_layer.draw_string(f, Vector2(x + bar_w - 96.0, y + bar_h + 14.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.75))""",
     """	_boss_layer.draw_string(f, Vector2(x + bar_w - 96.0, y + bar_h + 14.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.75))

	if _banner > 0.01:
		var a: float = _banner
		var fs := 40
		var w := f.get_string_size(_banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bp := Vector2((_w - w) * 0.5, _h * 0.30)
		_boss_layer.draw_string(f, bp + Vector2(2, 2), _banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0, 0, 0, a * 0.8))
		_boss_layer.draw_string(f, bp, _banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(1.0, 0.86, 0.45, a))"""),
])
print("done")
