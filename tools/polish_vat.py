import io, sys

# 1) 去掉 vat_draw 里没用到的中间变量
p1 = "scripts/vat_draw.gd"
s = io.open(p1, encoding="utf-8").read()
bad = (
    "\t# 左侧受光面（偏上一片稍亮）：只有这里有暖光，因为光从罐口出来\n"
    "\tvar lit := _taper(-74.0, -34.0, 66.0, 50.0, 19.0, 15.0)\n"
    "\tvar lit_l := PackedVector2Array()\n"
    "\tfor p in lit:\n"
    "\t\tif p.x <= 4.0:\n"
    "\t\t\tlit_l.append(p)\n"
    "\t# 简单的左侧亮带：避免用多边形布尔\n"
    "\tdraw_colored_polygon"
)
good = (
    "\t# 左侧受光面（偏上一片稍亮）：光从罐口溢出来，所以越靠上越亮\n"
    "\tdraw_colored_polygon"
)
if bad in s:
    s = s.replace(bad, good)
    io.open(p1, "w", encoding="utf-8").write(s)
    print("vat_draw cleaned")
else:
    print("vat_draw: pattern not found (skip)")

# 2) 收小糖罐的灯光：之前 660px 的芥末黄把主角整个吃掉
p2 = "scripts/game.gd"
s = io.open(p2, encoding="utf-8").read()
old = (
    "\tvar glow := Sprite2D.new()\n"
    "\tglow.texture = _radial_texture(Color(1.0, 0.64, 0.26, 1.0), Color(1.0, 0.64, 0.26, 0.0), 256)\n"
    "\tglow.scale = Vector2(1.9, 1.9)\n"
    "\tglow.modulate = Color(1, 1, 1, 0.55)\n"
    "\tglow.z_index = -80\n"
    "\troot.add_child(glow)\n"
    "\n"
    "\tvar lamp := PointLight2D.new()\n"
    "\tlamp.texture = glow.texture\n"
    "\tlamp.color = Color(1.0, 0.60, 0.24)\n"
    "\tlamp.energy = 1.6\n"
    "\tlamp.texture_scale = 2.6\n"
    "\tlamp.z_index = 1\n"
    "\troot.add_child(lamp)"
)
new = (
    "\t# 教训：之前 sprite scale 1.9 + PointLight texture_scale 2.6（≈665px）+ energy 1.6，\n"
    "\t# 等于在场地中间糊了一坨芥末黄，主角走进去直接被吃掉。\n"
    "\t# 光要\u201c从罐口出来\u201d，所以体积光收小、灯降到 1.0，亮度主要靠罐体自身。\n"
    "\tvar glow := Sprite2D.new()\n"
    "\tglow.texture = _radial_texture(Color(1.0, 0.62, 0.24, 1.0), Color(1.0, 0.62, 0.24, 0.0), 256)\n"
    "\tglow.scale = Vector2(1.05, 1.05)\n"
    "\tglow.position = Vector2(0, -58)\n"
    "\tglow.modulate = Color(1, 1, 1, 0.34)\n"
    "\tglow.z_index = -80\n"
    "\troot.add_child(glow)\n"
    "\n"
    "\tvar lamp := PointLight2D.new()\n"
    "\tlamp.texture = glow.texture\n"
    "\tlamp.color = Color(1.0, 0.60, 0.24)\n"
    "\tlamp.energy = 1.0\n"
    "\tlamp.texture_scale = 1.35\n"
    "\tlamp.position = Vector2(0, -70)\n"
    "\tlamp.z_index = 1\n"
    "\troot.add_child(lamp)"
)
if old in s:
    s = s.replace(old, new)
    io.open(p2, "w", encoding="utf-8").write(s)
    print("lamp toned down")
else:
    print("game.gd: lamp pattern not found")
    sys.exit(1)
