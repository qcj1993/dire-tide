import io

# ---------------- fx.gd ----------------
p = 'scripts/fx.gd'
s = io.open(p, encoding='utf-8').read()

# 1) 粒子尺寸：64px 贴图 x 0.3~0.8 = 19~51px，比小兵还大，把角色全糊住了
s = s.replace("\tpm.scale_min = 0.3\n\tpm.scale_max = 0.8",
              "\tpm.scale_min = 0.10\n\tpm.scale_max = 0.24")
s = s.replace("\tpm.scale_min = 0.2\n\tpm.scale_max = 0.5",
              "\tpm.scale_min = 0.08\n\tpm.scale_max = 0.16")
s = s.replace("\tpm.scale_min = 0.3\n\tpm.scale_max = 0.7",
              "\tpm.scale_min = 0.12\n\tpm.scale_max = 0.26")

helper = (
    'static func _fade(pm: ParticleProcessMaterial) -> void:\n'
    '\tvar g := Gradient.new()\n'
    '\tg.set_color(0, Color(1, 1, 1, 1))\n'
    '\tg.set_color(1, Color(1, 1, 1, 0))\n'
    '\tvar t := GradientTexture1D.new()\n'
    '\tt.gradient = g\n'
    '\tpm.color_ramp = t\n'
    '\n\n'
)

if '_fade(' not in s:
    s = s.replace('static func burst(', helper + 'static func burst(', 1)
    out = []
    for ln in s.split('\n'):
        out.append(ln)
        if ln.strip().startswith('pm.scale_max ='):
            out.append('\t_fade(pm)')
    s = '\n'.join(out)

io.open(p, 'w', encoding='utf-8').write(s)
print('fx.gd: 粒子尺寸已缩小, _fade 调用', s.count('\t_fade(pm)'), '处')

# ---------------- build_ground.py ----------------
p2 = 'tools/build_ground.py'
g = io.open(p2, encoding='utf-8').read()
g = g.replace('def scatter_puddles(canvas, n=26, seed=3):',
              'def scatter_puddles(canvas, n=70, seed=3):')
g = g.replace('rx, ry = rnd.randint(40, 150), rnd.randint(26, 90)',
              'rx, ry = rnd.randint(14, 54), rnd.randint(9, 32)')
g = g.replace('fill=(16, 24, 21, 190)', 'fill=(14, 22, 20, 120)')
g = g.replace('layer = layer.filter(ImageFilter.GaussianBlur(9))\n    return Image.blend(canvas, layer, 0.75)',
              'layer = layer.filter(ImageFilter.GaussianBlur(13))\n    return Image.blend(canvas, layer, 0.58)')
io.open(p2, 'w', encoding='utf-8').write(g)
print('build_ground.py: 水洼变小变淡')
