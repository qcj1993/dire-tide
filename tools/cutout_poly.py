"""背景建模抠图（PIL，不依赖 numpy）。

为什么需要它：cutout.py 假定背景是"一整块均匀色"（取四角中位数）。
实测这批生成图的洋红底带了明显的暗角/渐变（四角 (147,54,79)，中心偏亮），
均匀阈值会把渐变本身算成半透明前景 —— 主角图 52% 的像素带 alpha，
整张图糊了一层粉雾，放进暗场里一眼假。

这里改成：
  1) 用四边像素做鲁棒二次多项式拟合，得到每个像素 (x,y) 处的背景色 pred_bg
  2) alpha = 颜色与 pred_bg 的最大通道差，按 lo/hi 拉成 0..1
  3) 半透明像素按 pred_bg 反解前景色（去洋红渗色）
  4) 裁 bbox、按目标高度缩放

用法：
  python tools/cutout_poly.py --in a.png --out b.png --height 256 [--lo 16 --hi 48]
"""

import argparse
import os

from PIL import Image, ImageFilter


def _basis(x, y, w, h):
    u = x / float(max(1, w - 1))
    v = y / float(max(1, h - 1))
    return [1.0, u, v, u * u, u * v, v * v]


def _solve(A, b):
    n = len(b)
    M = [A[i][:] + [b[i]] for i in range(n)]
    for i in range(n):
        p = max(range(i, n), key=lambda r: abs(M[r][i]))
        M[i], M[p] = M[p], M[i]
        piv = M[i][i]
        if abs(piv) < 1e-9:
            piv = 1e-9
        for j in range(i, n + 1):
            M[i][j] /= piv
        for r in range(n):
            if r != i and M[r][i] != 0.0:
                f = M[r][i]
                for j in range(i, n + 1):
                    M[r][j] -= f * M[i][j]
    return [M[i][n] for i in range(n)]


def _fit(im):
    w, h = im.size
    px = im.load()
    S = max(1, min(w, h) // 380)
    samples = []
    for x in range(0, w, S):
        for y in (0, 1, h - 2, h - 1):
            samples.append((x, y, px[x, y]))
    for y in range(0, h, S):
        for x in (0, 1, w - 2, w - 1):
            samples.append((x, y, px[x, y]))

    keep = [True] * len(samples)
    coef = None
    for it in range(4):
        A = [[0.0] * 6 for _ in range(6)]
        bs = [[0.0] * 6 for _ in range(3)]
        used = 0
        for (x, y, c), k in zip(samples, keep):
            if not k:
                continue
            used += 1
            f = _basis(x, y, w, h)
            for i in range(6):
                for j in range(6):
                    A[i][j] += f[i] * f[j]
                for ch in range(3):
                    bs[ch][i] += f[i] * c[ch]
        if used < 24:
            break
        coef = [_solve(A, bs[ch]) for ch in range(3)]
        # 残差裁剪：把角色/光效碰到边缘的样本剔掉
        thr = max(22.0, 70.0 - it * 14.0)
        new_keep = []
        for x, y, c in samples:
            f = _basis(x, y, w, h)
            d = 0.0
            for ch in range(3):
                p = sum(coef[ch][i] * f[i] for i in range(6))
                d = max(d, abs(p - c[ch]))
            new_keep.append(d < thr)
        if sum(new_keep) < 24:
            break
        keep = new_keep
    if coef is None:
        raise SystemExit("背景拟合失败")
    return coef


def _pred(coef, x, y, w, h):
    u = x / float(max(1, w - 1))
    v = y / float(max(1, h - 1))
    f = (1.0, u, v, u * u, u * v, v * v)
    return tuple(max(0.0, min(255.0, coef[ch][0] * f[0] + coef[ch][1] * f[1] + coef[ch][2] * f[2]
                             + coef[ch][3] * f[3] + coef[ch][4] * f[4] + coef[ch][5] * f[5]))
                 for ch in range(3))


def _clean(im, rects, coef):
    w, h = im.size
    for r in rects:
        box = tuple(int(v) for v in r.split(","))
        if len(box) != 4:
            continue
        x0, y0, x1, y1 = box
        px = im.load()
        for y in range(max(0, y0), min(h, y1)):
            for x in range(max(0, x0), min(w, x1)):
                px[x, y] = tuple(int(v) for v in _pred(coef, x, y, w, h))
    return im


def cut(src, dst, height=256, clean="", lo=16.0, hi=48.0, gain=1.0, lift=0.0):
    im = Image.open(src).convert("RGB")
    w, h = im.size
    coef = _fit(im)
    rects = [r for r in clean.split(";") if r.strip()]
    if rects:
        im = _clean(im, rects, coef)
    px = im.load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    span = hi - lo
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            br, bg_, bb = _pred(coef, x, y, w, h)
            d = max(abs(r - br), abs(g - bg_), abs(b - bb))
            if d <= lo:
                continue
            a = (d - lo) / span
            if a > 1.0:
                a = 1.0
            inv = 1.0 - a
            fr = (r - br * inv) / a
            fg = (g - bg_ * inv) / a
            fb = (b - bb * inv) / a
            # 去洋红渗色
            if br > bg_ + 18.0 and bb > bg_ + 18.0:
                m = min(fr, fb)
                if m > fg:
                    cut_ = (m - fg) * 0.78
                    fr -= cut_
                    fb -= cut_
            if gain != 1.0 or lift != 0.0:
                fr = fr * gain + lift
                fg = fg * gain + lift
                fb = fb * gain + lift
            cl = lambda v: 0 if v < 0 else (255 if v > 255 else int(v + 0.5))
            op[x, y] = (cl(fr), cl(fg), cl(fb), cl(a * 255.0))

    # 内缩 1px 吃掉抗锯齿脏边
    r_, g_, b_, a_ = out.split()
    a_ = a_.filter(ImageFilter.MinFilter(3))
    out = Image.merge("RGBA", (r_, g_, b_, a_))
    box = a_.getbbox()
    if not box:
        raise SystemExit("抠图失败：alpha 全空")
    out = out.crop(box)
    if height > 0:
        ratio = height / float(out.size[1])
        out = out.resize((max(1, int(round(out.size[0] * ratio))), height), Image.LANCZOS)
    os.makedirs(os.path.dirname(dst) or ".", exist_ok=True)
    out.save(dst)
    px2 = list(out.getdata())
    part = sum(1 for r, g, b, a in px2 if 0 < a < 200) / float(len(px2))
    bad = sum(1 for r, g, b, a in px2 if a > 40 and r > g + 30 and b > g + 30) / float(len(px2))
    print("抠出 %s  bbox=%s  out=%s  半透=%.1f%%  洋红=%.2f%%" % (
        os.path.basename(src), box, out.size, part * 100.0, bad * 100.0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="dst", required=True)
    ap.add_argument("--height", type=int, default=256)
    ap.add_argument("--clean", default="")
    ap.add_argument("--lo", type=float, default=16.0)
    ap.add_argument("--hi", type=float, default=48.0)
    ap.add_argument("--gain", type=float, default=1.0)
    ap.add_argument("--lift", type=float, default=0.0)
    a = ap.parse_args()
    cut(a.src, a.dst, a.height, a.clean, a.lo, a.hi, a.gain, a.lift)


if __name__ == "__main__":
    main()
