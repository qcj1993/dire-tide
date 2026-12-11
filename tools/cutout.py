"""抠图管线（纯 PIL，不依赖 numpy）

用途：把 AI 出的"品红底角色图"变成游戏可直接用的透明 PNG。

为什么不用 numpy：这台机子 Python 3.13 缺 numpy wheel，装不上。
PIL 的 ImageChops 全是 C 实现，够快。

处理步骤：
  1) 四角采样背景色（AI 给的底色通常不是纯 #FF00FF，是偏暗的绛红）
  2) 修掉右下角的 AI 水印（用背景色覆盖指定矩形）
  3) 逐通道取最大色差 → alpha 遮罩（带软过渡，保住边缘抗锯齿）
  4) 边缘内缩 1px
  5) 去色污：所有半透明像素按 alpha 反解出前景色 + 洋红抑制
     —— 不做这步，角色边缘会有一圈粉色毛刺，暗场景里极其显眼
  6) 按 alpha 裁到 bbox，按目标高度等比缩放，输出 PNG

用法：
  python tools/cutout.py --in a.png --out b.png --height 256
  python tools/cutout.py --in a.png --out b.png --height 64 --clean 860,900,1024,1024
"""
import argparse
import os
from PIL import Image, ImageChops, ImageFilter


def sample_bg(im):
    """四角各取 24x24 取样，取中位数当背景色。"""
    w, h = im.size
    s = 24
    patches = []
    for box in [(0, 0, s, s), (w - s, 0, w, s), (0, h - s, s, h), (w - s, h - s, w, h)]:
        patches.append(im.crop(box))
    merged = Image.new("RGB", (s * 4, s))
    for i, p in enumerate(patches):
        merged.paste(p, (i * s, 0))
    chans = list(zip(*merged.getdata()))
    return tuple(sorted(c)[len(c) // 2] for c in chans)


def clean_rects(im, rects, bg):
    for r in rects:
        box = tuple(int(v) for v in r.split(","))
        if len(box) == 4:
            im.paste(Image.new("RGB", (box[2] - box[0], box[3] - box[1]), bg), box[:2])
    return im


def build_alpha(im, bg, lo=14, hi=58):
    """色差越大越不透明。lo 以下算纯背景，hi 以上算纯前景。"""
    diff = ImageChops.difference(im, Image.new("RGB", im.size, bg))
    r, g, b = diff.split()
    d = ImageChops.lighter(ImageChops.lighter(r, g), b)
    span = float(hi - lo)

    def ramp(v):
        if v <= lo:
            return 0
        if v >= hi:
            return 255
        return int((v - lo) / span * 255.0)

    return d.point([ramp(v) for v in range(256)])


def despill(r, g, b, bg):
    """洋红/品红抑制：背景是（高R, 低G, 高B）时，
    前景里"同时高于 G 的 R 和 B"基本都是背景渗过来的，往 G 压。"""
    if bg[0] > bg[1] + 25 and bg[2] > bg[1] + 25:
        m = min(r, b)
        if m > g:
            cut = int((m - g) * 0.75)
            r = max(0, r - cut)
            b = max(0, b - cut)
    return r, g, b


def decontaminate(im, alpha, bg):
    """所有半透明像素：反解前景色 + 去洋红。"""
    box = alpha.getbbox()
    if not box:
        return im
    sub = im.crop(box)
    sub_a = alpha.crop(box)
    px = list(sub.getdata())
    a_px = list(sub_a.getdata())
    bw, bh = sub.size
    br, bgc, bb = bg

    out = []
    for idx, (r, g, b) in enumerate(px):
        a = a_px[idx]
        if a == 0:
            out.append((0, 0, 0))
            continue
        if a < 255:
            f = a / 255.0
            r = max(0, min(255, int((r - br * (1 - f)) / f)))
            g = max(0, min(255, int((g - bgc * (1 - f)) / f)))
            b = max(0, min(255, int((b - bb * (1 - f)) / f)))
        r, g, b = despill(r, g, b, bg)
        out.append((r, g, b))

    fixed = Image.new("RGB", (bw, bh))
    fixed.putdata(out)
    im.paste(fixed, box[:2])
    return im


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="dst", required=True)
    ap.add_argument("--height", type=int, default=256, help="输出高度（等比）")
    ap.add_argument("--clean", default="", help="水印矩形 x0,y0,x1,y1（多个用分号隔开）")
    ap.add_argument("--lo", type=int, default=14)
    ap.add_argument("--hi", type=int, default=58)
    ap.add_argument("--no-desat", action="store_true")
    ap.add_argument("--gain", type=float, default=1.0, help="整体增益（提亮角色）")
    ap.add_argument("--lift", type=float, default=0.0, help="抬暗部（0~40）")
    args = ap.parse_args()

    im = Image.open(args.src).convert("RGB")
    orig = im.size
    bg = sample_bg(im)

    if args.clean:
        im = clean_rects(im, [r for r in args.clean.split(";") if r.strip()], bg)

    alpha = build_alpha(im, bg, args.lo, args.hi)
    alpha = alpha.filter(ImageFilter.MinFilter(3))  # 内缩 1px

    if not args.no_desat:
        im = decontaminate(im, alpha, bg)

    rgba = im.convert("RGBA")
    rgba.putalpha(alpha)

    box = alpha.getbbox()
    if not box:
        raise SystemExit("抠图失败：整张图都被判为背景，检查 --lo/--hi")
    rgba = rgba.crop(box)

    if args.gain != 1.0 or args.lift != 0.0:
        r, g, b, a = rgba.split()
        lut = []
        for v in range(256):
            x = v * args.gain + args.lift
            lut.append(0 if x < 0 else (255 if x > 255 else int(x)))
        rgba = Image.merge("RGBA", (r.point(lut), g.point(lut), b.point(lut), a))

    if args.height > 0:
        ratio = args.height / float(rgba.size[1])
        rgba = rgba.resize((max(1, int(rgba.size[0] * ratio)), args.height), Image.LANCZOS)

    os.makedirs(os.path.dirname(args.dst) or ".", exist_ok=True)
    rgba.save(args.dst)

    # 统计：还剩多少"洋红味"的像素（用来判断去色污是否到位）
    px = list(rgba.getdata())
    bad = sum(1 for r, g, b, a in px if a > 40 and r > g + 30 and b > g + 30)
    print("背景色   :", bg)
    print("原图     :", orig)
    print("裁切bbox :", box, "->", (box[2] - box[0], box[3] - box[1]))
    print("输出     :", rgba.size, "->", args.dst)
    print("洋红残留 : %d px (%.3f%%)" % (bad, bad * 100.0 / max(1, len(px))))
    print("脚部锚点 :", (rgba.size[0] // 2, rgba.size[1]))


if __name__ == "__main__":
    main()
