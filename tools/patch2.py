import io

# ---------- 1) 地面石板：压暗 + 聚簇 + 尺寸悬殊 ----------
p = 'tools/build_ground.py'
s = io.open(p, encoding='utf-8').read()

s = s.replace("        g = rnd.randint(0, 26)\n        base_col = (52 + g, 58 + g, 48 + g)",
              "        g = rnd.randint(0, 16)\n        base_col = (34 + g, 38 + g, 30 + g)")
s = s.replace("d.line(pts[:len(pts) // 2 + 1], fill=(112 + g, 120 + g, 100 + g, 120), width=2)",
              "d.line(pts[:len(pts) // 2 + 1], fill=(86 + g, 92 + g, 76 + g, 95), width=2)")
s = s.replace("d.polygon(pts, fill=base_col + (225,))", "d.polygon(pts, fill=base_col + (238,))")
s = s.replace("        rx = rnd.randint(7, 34)",
              "        rx = int(rnd.choice([rnd.randint(4, 10), rnd.randint(8, 20), rnd.randint(20, 44)]))")

old_head = "    for _ in range(n):\n        cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)\n        rx = int("
new_head = (
    "    clusters = [(rnd.randrange(0, w), rnd.randrange(0, h)) for _ in range(max(4, n // 26))]\n"
    "    for i in range(n):\n"
    "        if rnd.random() < 0.72:\n"
    "            bx, by = rnd.choice(clusters)\n"
    "            cx = min(w - 1, max(0, int(bx + rnd.gauss(0, 90))))\n"
    "            cy = min(h - 1, max(0, int(by + rnd.gauss(0, 62))))\n"
    "        else:\n"
    "            cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)\n"
    "        rx = int("
)
s = s.replace(old_head, new_head, 1)
io.open(p, 'w', encoding='utf-8').write(s)
print('地面：石板压暗/聚簇/尺寸悬殊')

# ---------- 2) Boss 影子系数 ----------
p2 = 'scripts/config.gd'
c = io.open(p2, encoding='utf-8').read()
c = c.replace('"shadow": 1.55,', '"shadow": 0.85,')
io.open(p2, 'w', encoding='utf-8').write(c)
print('Boss 影子系数 1.55 -> 0.85')

# ---------- 3) 影子统一系数 + 小兵描边加粗 ----------
p3 = 'scripts/unit.gd'
u = io.open(p3, encoding='utf-8').read()
u = u.replace('def["push_r"] * def["shadow"] * 2.0', 'def["push_r"] * def["shadow"] * 1.85')
u = u.replace('mat.set_shader_parameter("width", 1.9 if kind == "hero" else 1.4)',
              'mat.set_shader_parameter("width", 2.0 if kind == "hero" else 1.8)')
io.open(p3, 'w', encoding='utf-8').write(u)
print('单位：影子系数 1.85，小兵描边 1.8')
