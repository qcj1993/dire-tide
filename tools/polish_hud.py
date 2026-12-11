# -*- coding: utf-8 -*-
"""HUD 布局/对比度修正（幂等）。"""
import io

P = "scripts/hud.gd"
s = io.open(P, encoding="utf-8").read()
orig = s

# 1) 英雄血条缩短：原来 300 宽，右端 396，跟从 330 开始的 Boss 血条连成一条
s = s.replace("	var bar_w := minf(_w * 0.24, 300.0)",
              "	# 别贪宽：这卡片的右端必须留在 Boss 血条左端（(1280-520)/2=380）之内，\n"
              "	# 不然两条血条会连成一条，看着像一根断掉的进度条。\n"
              "	var bar_w := minf(_w * 0.185, 236.0)")
s = s.replace("	var port_r := 26.0", "	var port_r := 22.0")

# 2) Boss 血条收窄
s = s.replace("	var bar_w := minf(_w * 0.46, 620.0)", "	var bar_w := minf(_w * 0.40, 520.0)")

# 3) 技能键：符号缩小、底盘提亮（原来 0.62 黑的底盘在暗场上几乎看不见）
s = s.replace("	var u := r * 0.52", "	var u := r * 0.44")
s = s.replace("			_btn_layer.draw_circle(c, r * kk, Color(0.08, 0.07, 0.06, 0.62))",
              "			_btn_layer.draw_circle(c, r * kk, Color(0.13, 0.11, 0.085, 0.80))")
# 底盘内侧一圈暗金bezel，让按钮有厚度
s = s.replace("		_btn_layer.draw_arc(c, r, 0.0, TAU, 56,\n			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, edge_a), 2.4, true)",
              "		_btn_layer.draw_arc(c, r, 0.0, TAU, 56,\n"
              "			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, edge_a), 2.6, true)\n"
              "		_btn_layer.draw_arc(c, r * 0.90, 0.0, TAU, 56,\n"
              "			Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.34), 1.2, true)")

# 4) 摇杆推杆：原来是接近纯白的球，比主角还抢眼
s = s.replace("		var col := Color(1.0, 0.82 + 0.16 * t, 0.52 + 0.34 * t, 0.20 + 0.14 * float(i))",
              "		var col := Color(1.0, 0.80 + 0.14 * t, 0.50 + 0.30 * t, 0.13 + 0.09 * float(i))")

if s == orig:
    print("no change")
else:
    io.open(P, "w", encoding="utf-8").write(s)
    print("patched")
