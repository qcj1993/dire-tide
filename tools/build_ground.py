#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
build_ground.py —— 烘焙战场地面大图（纯 PIL）。

两张输入合成，各取所长：
  base  ：均匀泥沼材质，负责"不重复的底色"
  detail：带石板/树根的材质，压成低透明度叠加，负责"细节层次"（不承担构图，所以不会看出重复）
再程序化撒水洼、苔藓、明暗，最后统一分级。

用法：
  python tools/build_ground.py --base <底.png> --detail <细节.png> [--out 路径] [--size 2600x1700]
"""
import argparse
import os
import math

TAU = math.pi * 2.0
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter


def remove_watermark(img):
    w, h = img.size
    bw, bh = int(w * 0.24), int(h * 0.09)
    x0, y0 = w - bw, h - bh
    patch = img.crop((x0, y0 - bh, x0 + bw, y0)).transpose(Image.FLIP_TOP_BOTTOM)
    patch = patch.resize((bw, bh), Image.LANCZOS)
    mask = Image.new("L", (bw, bh), 255)
    ImageDraw.Draw(mask).rectangle([0, 0, bw - 1, bh - 1], outline=0, width=max(8, bh // 5))
    mask = mask.filter(ImageFilter.GaussianBlur(max(6, bh // 7)))
    out = img.copy()
    out.paste(patch, (x0, y0), mask)
    return out


def _roll_half(img):
    w, h = img.size
    q = Image.new(img.mode, (w, h))
    for sx, sy, dx, dy in ((0, 0, w // 2, h // 2), (w // 2, 0, 0, h // 2),
                           (0, h // 2, w // 2, 0), (w // 2, h // 2, 0, 0)):
        q.paste(img.crop((sx, sy, sx + w // 2, sy + h // 2)), (dx, dy))
    return q


def make_seamless(img, feather_ratio=0.42):
    """offset 交叉淡入。alpha 用平滑三角函数带，避免硬边接缝。"""
    a = img.convert("RGB")
    w, h = a.size
    b = _roll_half(a)

    f = max(16, int(min(w, h) * feather_ratio))
    alpha = Image.new("L", (w, h), 0)
    px = alpha.load()
    for y in range(h):
        dy = min(y, h - 1 - y)
        for x in range(w):
            d = min(dy, x, w - 1 - x)
            if d < f:
                t = 1.0 - d / f
                px[x, y] = int(255 * (t * t * (3 - 2 * t)))
    alpha = alpha.filter(ImageFilter.GaussianBlur(max(4, f // 6)))
    return Image.composite(b, a, alpha)


def grade(img, brightness=0.80, desat=0.70, contrast=1.16, tint=(214, 246, 206)):
    out = ImageEnhance.Color(img).enhance(desat)
    out = ImageEnhance.Contrast(out).enhance(contrast)
    out = ImageEnhance.Brightness(out).enhance(brightness)
    out = ImageChops.multiply(out, Image.new("RGB", out.size, tint))
    return Image.blend(out, Image.new("RGB", out.size, (14, 18, 15)), 0.04)


def tile_to(size, variants, seed=11):
    w, h = size
    rnd = random.Random(seed)
    canvas = Image.new("RGB", (w, h))
    tw, th = variants[0].size
    y = 0
    while y < h:
        x = 0
        while x < w:
            canvas.paste(rnd.choice(variants), (x, y))
            x += tw
        y += th
    return canvas


def variation_light(size, seed=5):
    """平滑低频明暗图（0..1 的 L 通道），用于区域压暗，不留硬边。"""
    w, h = size
    noise = Image.effect_noise((max(2, w // 240), max(2, h // 240)), 96).convert("L")
    noise = noise.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(70))
    lo, hi = noise.getextrema()
    if hi - lo < 8:
        return Image.new("L", (w, h), 128)
    return noise.point(lambda v: int((v - lo) * 255 / (hi - lo)))


def scatter_puddles(canvas, n=70, seed=3):
    """撒水洼：暗色椭圆 + 轻微高光边，柔边融合。"""
    w, h = canvas.size
    rnd = random.Random(seed)
    layer = canvas.copy()
    d = ImageDraw.Draw(layer, "RGBA")
    for _ in range(n):
        cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)
        rx, ry = rnd.randint(14, 54), rnd.randint(9, 32)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(14, 22, 20, 120))
    layer = layer.filter(ImageFilter.GaussianBlur(13))
    return Image.blend(canvas, layer, 0.58)


def scatter_moss(canvas, n=34, seed=4):
    """撒苔藓：偏黄绿的柔斑，给地面一点生气。"""
    w, h = canvas.size
    rnd = random.Random(seed)
    layer = canvas.copy()
    d = ImageDraw.Draw(layer, "RGBA")
    for _ in range(n):
        cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)
        rx, ry = rnd.randint(30, 96), rnd.randint(22, 70)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(74, 96, 40, 72))
    layer = layer.filter(ImageFilter.GaussianBlur(8))
    return Image.blend(canvas, layer, 0.40)


def scatter_slabs(canvas, n=420, seed=6):
    """程序化石板/碎砖：锐利边缘，负责提供"近距离高频细节"。
    AI 材质放大后是糊的，只有这种硬边多边形才能让地面在 1:1 视距下立起来。"""
    w, h = canvas.size
    rnd = random.Random(seed)
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    clusters = [(rnd.randrange(0, w), rnd.randrange(0, h)) for _ in range(max(4, n // 26))]
    for i in range(n):
        if rnd.random() < 0.72:
            bx, by = rnd.choice(clusters)
            cx = min(w - 1, max(0, int(bx + rnd.gauss(0, 90))))
            cy = min(h - 1, max(0, int(by + rnd.gauss(0, 62))))
        else:
            cx, cy = rnd.randrange(0, w), rnd.randrange(0, h)
        rx = int(rnd.choice([rnd.randint(4, 10), rnd.randint(8, 20), rnd.randint(20, 44)]))
        ry = int(rx * rnd.uniform(0.45, 0.8))
        nv = rnd.randint(5, 7)
        pts = []
        for i in range(nv):
            a = TAU * i / nv + rnd.uniform(-0.25, 0.25)
            k = rnd.uniform(0.72, 1.12)
            pts.append((cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))

        g = rnd.randint(0, 16)
        base_col = (34 + g, 38 + g, 30 + g)
        # 投影：向右下偏 2px，石板才有厚度
        d.polygon([(x + 1.5, y + 2.5) for x, y in pts], fill=(10, 13, 10, 105))
        # 石体
        d.polygon(pts, fill=base_col + (238,))
        # 左上受光边
        d.line(pts[:len(pts) // 2 + 1], fill=(86 + g, 92 + g, 76 + g, 95), width=2)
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

def build(base_path, detail_path, out_path, size=(2600, 1700)):
    base = make_seamless(remove_watermark(Image.open(base_path).convert("RGB")))
    base = grade(base, brightness=0.82, desat=0.78, contrast=1.78, tint=(246, 255, 238))

    if detail_path:
        det = make_seamless(remove_watermark(Image.open(detail_path).convert("RGB")))
        det = grade(det, brightness=1.55, desat=0.60, contrast=1.25, tint=(252, 255, 250))
        det = ImageEnhance.Contrast(det.filter(ImageFilter.DETAIL)).enhance(1.1)
        variants = [base, base.transpose(Image.FLIP_LEFT_RIGHT),
                    base.transpose(Image.FLIP_TOP_BOTTOM)]
        canvas = tile_to(size, variants)
        dw, dh = det.size
        det_big = tile_to(size, [det, det.transpose(Image.ROTATE_90), det.transpose(Image.FLIP_LEFT_RIGHT)], 17)
        canvas = Image.blend(canvas, ImageChops.multiply(canvas, det_big.point(lambda v: 150 + v // 4)), 0.56)
    else:
        canvas = tile_to(size, [base, base.transpose(Image.FLIP_LEFT_RIGHT)])

    canvas = scatter_puddles(canvas)
    canvas = scatter_moss(canvas)
    canvas = scatter_slabs(canvas)
    canvas = scatter_cracks(canvas)

    v = variation_light(size)
    dim = ImageEnhance.Brightness(canvas).enhance(0.90)
    canvas = Image.composite(dim, canvas, v.point(lambda x: int(x * 0.22)))

    grain = Image.effect_noise(size, 22).convert("RGB")
    canvas = Image.blend(canvas, ImageChops.add(canvas, grain), 0.16)

    canvas.save(out_path, optimize=True)
    print("写出 %s  %dx%d  %.1fMB" % (out_path, size[0], size[1], os.path.getsize(out_path) / 1048576))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--detail", default="")
    ap.add_argument("--out", default="assets/map/ground.png")
    ap.add_argument("--size", default="2600x1700")
    a = ap.parse_args()
    w, h = [int(x) for x in a.size.lower().split("x")]
    build(a.base, a.detail, a.out, (w, h))


if __name__ == "__main__":
    main()
