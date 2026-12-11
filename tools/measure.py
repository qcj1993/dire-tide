from PIL import Image, ImageStat

for p in ['assets/map/ground.png', 'assets/units/creep_melee.png',
          'assets/units/hero.png', 'assets/units/boss.png']:
    im = Image.open(p).convert('RGB')
    if p.endswith('ground.png'):
        im = im.resize((260, 170))
    st = ImageStat.Stat(im)
    mean = [round(v) for v in st.mean]
    lum = round(0.2126 * mean[0] + 0.7152 * mean[1] + 0.0722 * mean[2])
    print('%-28s mean=%s  luma=%d  std=%s' % (p, mean, lum, [round(v) for v in st.stddev]))
