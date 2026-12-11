import io

# ---------- cutout.py：加 --gain / --lift，用于把角色从"过暗"里提出来 ----------
p = 'tools/cutout.py'
s = io.open(p, encoding='utf-8').read()

s = s.replace('    ap.add_argument("--no-desat", action="store_true")',
              '    ap.add_argument("--no-desat", action="store_true")\n'
              '    ap.add_argument("--gain", type=float, default=1.0, help="整体增益（提亮角色）")\n'
              '    ap.add_argument("--lift", type=float, default=0.0, help="抬暗部（0~40）")')

s = s.replace('''    rgba = rgba.crop(box)''',
              '''    rgba = rgba.crop(box)

    if args.gain != 1.0 or args.lift != 0.0:
        r, g, b, a = rgba.split()
        lut = []
        for v in range(256):
            x = v * args.gain + args.lift
            lut.append(0 if x < 0 else (255 if x > 255 else int(x)))
        rgba = Image.merge("RGBA", (r.point(lut), g.point(lut), b.point(lut), a))''')

io.open(p, 'w', encoding='utf-8').write(s)
print('cutout.py: 已加 --gain / --lift')

# ---------- build_ground.py：地面压暗 + 提对比 ----------
p2 = 'tools/build_ground.py'
g = io.open(p2, encoding='utf-8').read()
g = g.replace('base = grade(base, brightness=1.34, desat=0.74, contrast=1.52, tint=(246, 255, 238))',
              'base = grade(base, brightness=0.82, desat=0.78, contrast=1.78, tint=(246, 255, 238))')
io.open(p2, 'w', encoding='utf-8').write(g)
print('build_ground.py: 亮度 1.34 -> 0.82, 对比 1.52 -> 1.78')
