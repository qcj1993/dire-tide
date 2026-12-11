import io, sys

p = "scripts/vat_draw.gd"
s = io.open(p, encoding="utf-8").read()
orig = s

# 1) 加一个通用椭圆弧工具
helper_old = "## 椭圆的**下半弧**（正对镜头那半圈，y 较大），用来画罐腹前面的横向弧线"
helper_new = (
    "## 任意角度的椭圆弧\n"
    "func _arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int = 18) -> PackedVector2Array:\n"
    "\tvar pts := PackedVector2Array()\n"
    "\tfor i in range(n + 1):\n"
    "\t\tvar a: float = a0 + (a1 - a0) * float(i) / float(n)\n"
    "\t\tpts.append(c + Vector2(cos(a) * rx, sin(a) * ry))\n"
    "\treturn pts\n"
    "\n"
    "\n"
    "## 椭圆的**下半弧**（正对镜头那半圈，y 较大），用来画罐腹前面的横向弧线"
)
assert helper_old in s
s = s.replace(helper_old, helper_new)

# 2) 口沿高光改成沿外沿弧度走
hi_old = (
    "\t# 口沿左上高光\n"
    "\tdraw_polyline(PackedVector2Array([\n"
    "\t\tVector2(-RIM_RX * 0.92, RIM_Y - 2.0),\n"
    "\t\tVector2(-RIM_RX * 0.74, RIM_Y - RIM_RY * 0.84),\n"
    "\t\tVector2(-RIM_RX * 0.30, RIM_Y - RIM_RY * 1.02),\n"
    "\t\tVector2(RIM_RX * 0.18, RIM_Y - RIM_RY * 0.96),\n"
    "\t]), Color(1.0, 0.90, 0.74, 0.34), 2.4)"
)
hi_new = (
    "\t# 口沿左上高光：沿外沿弧度走一段。上一版是四个手写点，最外那个跑到轮廓外，\n"
    "\t# 看着像罐子长出一个提手。\n"
    "\tdraw_polyline(_arc(Vector2(0, RIM_Y), RIM_RX - 2.0, RIM_RY - 1.0,\n"
    "\t\tPI * 0.98, PI * 1.62, 12), Color(1.0, 0.90, 0.74, 0.40), 2.6)"
)
assert hi_old in s
s = s.replace(hi_old, hi_new)

# 3) 挂丝：上粗下细，别用等宽宽线
drip_old = (
    "\t\t\tvar drip: Color = SUGAR.darkened(0.22)\n"
    "\t\t\tdraw_line(Vector2(dx, top), Vector2(dx, top + run),\n"
    "\t\t\t\tColor(drip.r, drip.g, drip.b, 0.92), 3.2)\n"
    "\t\t\tdraw_circle(Vector2(dx, top + run + 2.0), 2.9,\n"
    "\t\t\t\tColor(SUGAR_HOT.r, SUGAR_HOT.g, SUGAR_HOT.b, 0.78))"
)
drip_new = (
    "\t\t\tvar drip: Color = SUGAR.darkened(0.30)\n"
    "\t\t\t# 挂丝要上粗下细。等宽宽线画出来是一根面条，末端还会支出一个楔形的角\n"
    "\t\t\tvar seg: int = 5\n"
    "\t\t\tfor k in range(seg):\n"
    "\t\t\t\tvar t0: float = float(k) / float(seg)\n"
    "\t\t\t\tvar t1: float = float(k + 1) / float(seg)\n"
    "\t\t\t\tdraw_line(Vector2(dx, top + run * t0), Vector2(dx, top + run * t1),\n"
    "\t\t\t\t\tColor(drip.r, drip.g, drip.b, 0.95), 3.6 - 2.0 * t0)\n"
    "\t\t\tdraw_circle(Vector2(dx, top + run), 2.2,\n"
    "\t\t\t\tColor(SUGAR_HOT.r, SUGAR_HOT.g, SUGAR_HOT.b, 0.85))"
)
assert drip_old in s
s = s.replace(drip_old, drip_new)

assert s != orig
io.open(p, "w", encoding="utf-8").write(s)
print("vat refined")

p2 = "scripts/game.gd"
g = io.open(p2, encoding="utf-8").read()
scale_old = (
    "\tvar body := Node2D.new()\n"
    "\tbody.set_script(preload(\"res://scripts/vat_draw.gd\"))\n"
    "\tbody.z_index = 0\n"
    "\troot.add_child(body)"
)
scale_new = (
    "\tvar body := Node2D.new()\n"
    "\tbody.set_script(preload(\"res://scripts/vat_draw.gd\"))\n"
    "\t# 罐体按 1:1 画是 180px 高，比英雄还高一截，压到 0.82 才和人是同一个量级\n"
    "\tbody.scale = Vector2(0.82, 0.82)\n"
    "\tbody.z_index = 0\n"
    "\troot.add_child(body)"
)
if scale_old in g:
    g = g.replace(scale_old, scale_new)
    io.open(p2, "w", encoding="utf-8").write(g)
    print("scaled")
else:
    print("game.gd scale pattern missing")
    sys.exit(1)
