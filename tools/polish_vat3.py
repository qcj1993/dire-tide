import io, sys

p = "scripts/vat_draw.gd"
s = io.open(p, encoding="utf-8").read()
orig = s

# 1) 满罐液面抬到几乎齐口，否则永远差一截、看着像"没满"
s = s.replace(
    "const LEVEL_HIGH := -72.0     # 满罐液面",
    "const LEVEL_HIGH := -85.0     # 满罐液面（几乎齐口，满的时候才真有\"要溢出来\"的感觉）",
)

# 2) 环带按角度分档打光：左上亮、右下暗，否则整圈一个色，看着是一条塑料线
old_band = (
    "func _rim_band(a0: float, a1: float, n: int, col: Color) -> void:\n"
    "\t# 整条环带一次性交给 draw_colored_polygon 会 triangulation failed\n"
    "\t# （细月牙形的自交判定太脆），所以拆成 n 个四边形，每个都凸、必然成功。\n"
    "\tvar outer := _arc(Vector2(0, RIM_Y), RIM_RX, RIM_RY, a0, a1, n)\n"
    "\tvar inner := _arc(Vector2(0, IN_Y), IN_RX, IN_RY, a0, a1, n)\n"
    "\tfor i in range(n):\n"
    "\t\tdraw_colored_polygon(PackedVector2Array([\n"
    "\t\t\touter[i], outer[i + 1], inner[i + 1], inner[i],\n"
    "\t\t]), col)"
)
new_band = (
    "func _rim_band(a0: float, a1: float, n: int, col: Color, shade: bool = true) -> void:\n"
    "\t# 整条环带一次性交给 draw_colored_polygon 会 triangulation failed\n"
    "\t# （细月牙形的自交判定太脆），所以拆成 n 个四边形，每个都凸、必然成功。\n"
    "\t# 顺带按角度分档打光：光在左上，所以左半边亮、右半边暗。\n"
    "\t# 整圈一个色的话，口沿看起来就是一条塑料线。\n"
    "\tvar outer := _arc(Vector2(0, RIM_Y), RIM_RX, RIM_RY, a0, a1, n)\n"
    "\tvar inner := _arc(Vector2(0, IN_Y), IN_RX, IN_RY, a0, a1, n)\n"
    "\tfor i in range(n):\n"
    "\t\tvar c := col\n"
    "\t\tif shade:\n"
    "\t\t\tvar a: float = a0 + (a1 - a0) * (float(i) + 0.5) / float(n)\n"
    "\t\t\t# cos(a)：+1 在最右（背光），-1 在最左（受光）\n"
    "\t\t\tvar dark: float = clampf((cos(a) + 1.0) * 0.5, 0.0, 1.0)\n"
    "\t\t\tc = col.lerp(IRON_DARK, dark * 0.85)\n"
    "\t\tdraw_colored_polygon(PackedVector2Array([\n"
    "\t\t\touter[i], outer[i + 1], inner[i + 1], inner[i],\n"
    "\t\t]), c)"
)
assert old_band in s
s = s.replace(old_band, new_band)

# 3) 口沿内圈加一道被糖浆照亮的暖色细边
old_in = (
    "\t# 内沿下缘的阴影：正对镜头那一侧，液面和唇口总有条暗缝\n"
    "\tdraw_polyline(_arc_front(Vector2(0, IN_Y), IN_RX, IN_RY, 20), Color(0, 0, 0, 0.55), 2.6)"
)
new_in = (
    "\t# 内沿下缘的阴影：正对镜头那一侧，液面和唇口之间总有一条暗缝\n"
    "\tdraw_polyline(_arc_front(Vector2(0, IN_Y), IN_RX, IN_RY, 20), Color(0, 0, 0, 0.55), 2.6)\n"
    "\t# 内沿再挂一道被糖浆照亮的暖边：这条边一出来，罐子就\"亮在里面\"了\n"
    "\tdraw_polyline(_arc_front(Vector2(0, IN_Y - 2.0), IN_RX - 1.0, IN_RY - 1.0, 20),\n"
    "\t\tColor(1.0, 0.72, 0.34, 0.30 + 0.35 * f), 1.6)"
)
assert old_in in s
s = s.replace(old_in, new_in)

assert s != orig
io.open(p, "w", encoding="utf-8").write(s)
print("vat: rim shading + higher full level")
