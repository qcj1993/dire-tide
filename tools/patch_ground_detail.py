import io

p = 'tools/build_ground.py'
s = io.open(p, encoding='utf-8').read()

if 'def scatter_slabs' not in s:
    extra = '''

def scatter_slabs(canvas, n=420, seed=6):
    """程序化石板/碎砖：锐利边缘，负责提供"近距离高频细节"。
    AI 材质放大后是糊的，只有这种硬边多边形才能让地面在 1:1 视距下立起来。"""
    w, h = canvas.size
    rnd = random.Random(seed)
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    for _ in range(n):
        cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)
        rx = rnd.randint(7, 34)
        ry = int(rx * rnd.uniform(0.45, 0.8))
        nv = rnd.randint(5, 7)
        pts = []
        for i in range(nv):
            a = TAU * i / nv + rnd.uniform(-0.25, 0.25)
            k = rnd.uniform(0.72, 1.12)
            pts.append((cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))

        g = rnd.randint(0, 26)
        base_col = (52 + g, 58 + g, 48 + g)
        # 投影：向右下偏 2px，石板才有厚度
        d.polygon([(x + 1.5, y + 2.5) for x, y in pts], fill=(10, 13, 10, 105))
        # 石体
        d.polygon(pts, fill=base_col + (225,))
        # 左上受光边
        d.line(pts[:len(pts) // 2 + 1], fill=(112 + g, 120 + g, 100 + g, 120), width=2)
        # 右下暗边
        d.line(pts[len(pts) // 2:], fill=(24, 28, 22, 130), width=2)

    layer = Image.alpha_composite(Image.new("RGBA", canvas.size, (0, 0, 0, 0)), layer)
    return Image.alpha_composite(canvas.convert("RGBA"), layer).convert("RGB")


def scatter_cracks(canvas, n=90, seed=7):
    """地表裂缝：细折线，从随机点往外爬，制造"干裂泥地"的观感。"""
    w, h = canvas.size
    rnd = random.Random(seed)
    layer = canvas.convert("RGBA")
    d = ImageDraw.Draw(layer)

    for _ in range(n):
        x, y = rnd.randrange(0, w), rnd.randrange(0, h)
        step = rnd.uniform(6.0, 14.0)
        ang = rnd.uniform(0, TAU)
        pts = [(x, y)]
        for _ in range(rnd.randint(3, 9)):
            ang += rnd.uniform(-0.7, 0.7)
            x += math.cos(ang) * step
            y += math.sin(ang) * step * 0.62
            pts.append((x, y))
        d.line(pts, fill=(16, 19, 15, 120), width=rnd.choice([1, 1, 2]))
        # 一侧高光，裂缝才有深度而不是脏线
        d.line([(px, py + 1.2) for px, py in pts], fill=(118, 124, 104, 45), width=1)

    return layer.convert("RGB")
'''

    s = s.replace('def build(base_path', extra.strip('\n') + '\n\ndef build(base_path', 1)
    s = s.replace('''    canvas = scatter_puddles(canvas)
    canvas = scatter_moss(canvas)''',
                  '''    canvas = scatter_puddles(canvas)
    canvas = scatter_moss(canvas)
    canvas = scatter_slabs(canvas)
    canvas = scatter_cracks(canvas)''')
    # 低频明暗压弱：它正是"霉斑感"的来源
    s = s.replace('canvas = Image.composite(dim, canvas, v.point(lambda x: int(x * 0.40)))',
                  'canvas = Image.composite(dim, canvas, v.point(lambda x: int(x * 0.22)))')

    if 'import math' not in s:
        s = s.replace('import random', 'import math\nimport random', 1)
    if 'TAU' not in s.split('def scatter_slabs')[0]:
        s = s.replace('import math', 'import math\n\nTAU = math.pi * 2.0', 1)

    io.open(p, 'w', encoding='utf-8').write(s)
    print('build_ground.py: 已加入石板/裂缝，低频明暗压弱')
else:
    print('已存在，跳过')
