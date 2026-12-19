import os, math, subprocess, sys
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import imageio_ffmpeg

FPS = 30
DUR = 36.0
BEAT = 0.450                   # 133.33 BPM synced to organic 3D score
TOTAL_FRAMES = int(DUR * FPS)  # 1080 frames

# Exact Sefer Light Editorial Palette (consistent throughout every second!)
PAPER = (247, 246, 242)      # 0xFFF7F6F2
WHITE = (255, 255, 255)
INK = (26, 26, 26)           # 0xFF1A1A1A
INK_MUTED = (122, 120, 114)
LINE = (224, 221, 213)       # 0xFFE0DDD5
RED = (192, 56, 46)
GREEN = (28, 75, 50)
MAP_BASE = (234, 231, 223)   # 0xFFEAE7DF
MAP_PARK = (218, 215, 206)   # 0xFFDAD7CE
MAP_MINOR = (245, 243, 238)  # 0xFFF5F3EE

STAMP_STYLES = [
    {'paper': (241, 234, 216), 'ink': (26, 26, 26), 'swap': (231, 229, 238)},
    {'paper': (223, 230, 210), 'ink': (36, 59, 44), 'swap': (127, 201, 195)},
    {'paper': (226, 207, 164), 'ink': (59, 42, 23), 'swap': (217, 160, 92)},
    {'paper': (243, 217, 220), 'ink': (90, 31, 46), 'swap': (217, 138, 160)},
]

# 100% public travel mock images from d:\sefer\assets\images\mock\
MOCK_STAMPS = [
    ('KYOTO', 'JAPAN', '2026', '50¢', 'assets/images/mock/kyoto.jpg', 'VERY RARE', 84, [(95, 125, 138), (218, 212, 202), (48, 56, 62)]),
    ('PARIS', 'FRANCE', '2025', '25¢', 'assets/images/mock/paris.jpg', 'RARE', 68, [(68, 106, 86), (186, 198, 184), (210, 72, 62)]),
    ('CAIRO', 'EGYPT', '2025', '10¢', 'assets/images/mock/cairo.jpg', 'UNCOMMON', 42, [(94, 124, 72), (176, 186, 138), (44, 62, 38)]),
    ('LISBON', 'PORTUGAL', '2026', '75¢', 'assets/images/mock/lisbon.jpg', 'VERY RARE', 91, [(196, 162, 138), (112, 122, 132), (235, 226, 210)]),
    ('ROME', 'ITALY', '2025', '50¢', 'assets/images/mock/rome.jpg', 'RARE', 64, [(48, 42, 64), (234, 228, 216), (185, 92, 64)]),
    ('SEOUL', 'KOREA', '2026', '25¢', 'assets/images/mock/seoul.jpg', 'UNCOMMON', 49, [(34, 34, 38), (186, 178, 168), (112, 104, 96)]),
    ('ISTANBUL', 'TURKEY', '2025', '10¢', 'assets/images/mock/istanbul.jpg', 'RARE', 72, [(134, 114, 92), (72, 54, 42), (214, 206, 192)]),
    ('LONDON', 'UK', '2024', '50¢', 'assets/images/mock/london.jpg', 'COMMON', 28, [(126, 146, 164), (214, 222, 230), (62, 74, 84)]),
    ('TOKYO', 'JAPAN', '2026', '75¢', 'assets/images/mock/tokyo.jpg', 'VERY RARE', 88, [(188, 176, 162), (112, 116, 120), (228, 220, 210)]),
    ('PRAGUE', 'CZECHIA', '2025', '10¢', 'assets/images/mock/prague.jpg', 'RARE', 61, [(64, 82, 72), (168, 154, 138), (206, 196, 184)]),
    ('MARRAKECH', 'MOROCCO', '2025', '25¢', 'assets/images/mock/marrakech.jpg', 'RARE', 66, [(74, 98, 62), (162, 182, 204), (112, 104, 94)]),
    ('VIENNA', 'AUSTRIA', '2024', '50¢', 'assets/images/mock/vienna.jpg', 'UNCOMMON', 44, [(168, 126, 84), (72, 54, 42), (216, 204, 182)]),
    ('BALI', 'INDONESIA', '2026', '5¢', 'assets/images/mock/bali.jpg', 'RARE', 70, [(42, 42, 46), (164, 164, 168), (224, 224, 228)]),
    ('ATHENS', 'GREECE', '2025', '50¢', 'assets/images/mock/athens.jpg', 'UNCOMMON', 46, [(212, 222, 226), (92, 112, 118), (64, 52, 42)]),
    ('OSLO', 'NORWAY', '2024', '25¢', 'assets/images/mock/oslo.jpg', 'RARE', 62, [(154, 128, 92), (82, 66, 48), (216, 208, 194)]),
    ('HAVANA', 'CUBA', '2025', '10¢', 'assets/images/mock/havana.jpg', 'UNCOMMON', 38, [(112, 146, 98), (174, 198, 148), (68, 86, 62)]),
    ('ZURICH', 'SWITZERLAND', '2026', '75¢', 'assets/images/mock/zurich.jpg', 'VERY RARE', 82, [(18, 102, 148), (36, 134, 176), (12, 64, 96)]),
    ('DUBAI', 'UAE', '2025', '50¢', 'assets/images/mock/dubai.jpg', 'RARE', 58, [(72, 108, 84), (118, 146, 124), (42, 68, 52)]),
    ('REYKJAVIK', 'ICELAND', '2026', '25¢', 'assets/images/mock/reykjavik.jpg', 'VERY RARE', 86, [(92, 78, 66), (176, 138, 102), (42, 48, 58)]),
    ('SYDNEY', 'AUSTRALIA', '2025', '50¢', 'assets/images/mock/sydney.jpg', 'RARE', 65, [(82, 82, 86), (172, 172, 176), (224, 224, 228)]),
]


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def lerp(a, b, t):
    return a + (b - a) * t


def ease_out(t):
    t = clamp(t)
    return 1.0 - (1.0 - t) ** 3


def ease_in_out(t):
    t = clamp(t)
    return 4 * t * t * t if t < 0.5 else 1 - ((-2 * t + 2) ** 3) / 2


def ease_out_back(t):
    t = clamp(t)
    c1 = 1.70158
    c3 = c1 + 1.0
    return 1.0 + c3 * ((t - 1.0) ** 3) + c1 * ((t - 1.0) ** 2)


def spring(t):
    t = clamp(t)
    if t == 0 or t == 1:
        return t
    return 1.0 - math.exp(-9.0 * t) * math.cos(t * 12.0)


def seg_t(t, t0, t1):
    return clamp((t - t0) / max(1e-6, t1 - t0))


def seg_vel(fn, t, t0, t1, shutter=0.70):
    dt = 0.5 / FPS
    return (fn(seg_t(t + dt, t0, t1)) - fn(seg_t(t - dt, t0, t1))) * shutter


_FONT_CACHE = {}


def get_font(size, bold=False, italic=False, sans=False):
    key = (int(size), bold, italic, sans)
    if key in _FONT_CACHE:
        return _FONT_CACHE[key]
    if sans:
        paths = (
            ['C:/Windows/Fonts/segoeuib.ttf', 'C:/Windows/Fonts/arialbd.ttf']
            if bold else
            ['C:/Windows/Fonts/segoeui.ttf', 'C:/Windows/Fonts/arial.ttf']
        )
    elif italic and bold:
        paths = ['C:/Windows/Fonts/georgiaz.ttf', 'C:/Windows/Fonts/georgiab.ttf']
    elif italic:
        paths = ['C:/Windows/Fonts/georgiai.ttf', 'C:/Windows/Fonts/georgia.ttf']
    elif bold:
        paths = ['C:/Windows/Fonts/georgiab.ttf', 'C:/Windows/Fonts/segoeuib.ttf']
    else:
        paths = ['C:/Windows/Fonts/georgia.ttf', 'C:/Windows/Fonts/segoeui.ttf']
    f = ImageFont.load_default()
    for p in paths:
        if os.path.exists(p):
            f = ImageFont.truetype(p, int(size))
            break
    _FONT_CACHE[key] = f
    return f


# ---------- EXACT SPLASH.DART ANIMATED COMPASS STAMP PAINTER ----------

def draw_splash_logo(canvas, cx, cy, width_px, anim_val, alpha=1.0):
    """Port of lib/screens/splash/splash.dart _StampPainter (756x971 design space)."""
    if alpha <= 0.01:
        return
    w = max(40, int(width_px))
    h = int(w * 971 / 756)
    k = w / 756.0
    ms = anim_val * 1800.0

    def _p(f_ms, t_ms, back=False):
        u = clamp((ms - f_ms) / max(1.0, t_ms - f_ms))
        return ease_out_back(u) if back else ease_out(u)

    surf = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    t_body = _p(0, 350)
    sc_body = 1.18 - 0.18 * _p(0, 350, back=True)
    body_l = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body_l)
    bd.rectangle((int(14 * k), int(9 * k), int(742 * k), int(960 * k)), fill=(*INK, int(255 * t_body)))

    r_hole = max(2.0, 29 * k)
    mask_l = Image.new('L', (w, h), 255)
    md = ImageDraw.Draw(mask_l)
    for i in range(-3, 4):
        hx = (378 + i * 91) * k
        md.ellipse((hx - r_hole, 9 * k - r_hole, hx + r_hole, 9 * k + r_hole), fill=0)
        md.ellipse((hx - r_hole, 960 * k - r_hole, hx + r_hole, 960 * k + r_hole), fill=0)
    for j in range(-4, 5):
        hy = (485 + j * 92) * k
        md.ellipse((14 * k - r_hole, hy - r_hole, 14 * k + r_hole, hy + r_hole), fill=0)
        md.ellipse((742 * k - r_hole, hy - r_hole, 742 * k + r_hole, hy + r_hole), fill=0)

    ba = body_l.split()[3]
    body_l.putalpha(Image.composite(ba, Image.new('L', (w, h), 0), mask_l))
    bd = ImageDraw.Draw(body_l)
    bd.rectangle((int(79 * k), int(75 * k), int(678 * k), int(894 * k)), fill=(255, 255, 255, int(255 * t_body)))

    if abs(sc_body - 1.0) > 0.005:
        sw, sh = max(4, int(w * sc_body)), max(4, int(h * sc_body))
        body_scaled = body_l.resize((sw, sh), Image.Resampling.BICUBIC)
        surf.paste(body_scaled, ((w - sw) // 2, (h - sh) // 2), body_scaled)
    else:
        surf = body_l
    d = ImageDraw.Draw(surf)
    sw_px = max(2, int(round(9 * k)))

    t_b = _p(250, 700)
    if t_b > 0:
        bx0, by0, bx1, by1 = 104 * k, 101 * k, 652 * k, 867 * k
        bw, bh = bx1 - bx0, by1 - by0
        rem = 2 * (bw + bh) * t_b
        for p0, p1, slen in [((bx0, by0), (bx1, by0), bw), ((bx1, by0), (bx1, by1), bh), ((bx1, by1), (bx0, by1), bw), ((bx0, by1), (bx0, by0), bh)]:
            if rem <= 0:
                break
            frac = min(1.0, rem / slen)
            d.line((p0[0], p0[1], lerp(p0[0], p1[0], frac), lerp(p0[1], p1[1], frac)), fill=(*INK, 255), width=sw_px)
            rem -= slen

    t_h = _p(350, 700)
    if t_h > 0:
        d.line(((378 - 225 * t_h) * k, 485 * k, (378 + 225 * t_h) * k, 485 * k), fill=(*INK, 255), width=sw_px)

    t_n = clamp((ms - 350.0) / 1000.0)
    a_n = _p(350, 500)
    if a_n > 0:
        angle = -2.6 * math.exp(-4.5 * t_n) * math.cos(10.0 * t_n) * (1.0 - t_n)
        ca, sa = math.cos(angle), math.sin(angle)
        def rot_pt(px, py):
            dx, dy = (px - 378.0) * k, (py - 485.0) * k
            return (378.0 * k + dx * ca - dy * sa, 485.0 * k + dx * sa + dy * ca)
        pts = [rot_pt(px, py) for px, py in [(499, 263), (422, 510), (256, 707), (333, 459)]]
        d.polygon(pts, fill=(255, 255, 255, int(255 * a_n)))
        for idx_p in range(4):
            d.line((pts[idx_p], pts[(idx_p + 1) % 4]), fill=(*INK, int(255 * a_n)), width=sw_px)
            d.line(((378 * k, 485 * k), pts[idx_p]), fill=(*INK, int(255 * a_n)), width=max(1, sw_px - 1))
        rc = 26 * k
        d.ellipse((378 * k - rc, 485 * k - rc, 378 * k + rc, 485 * k + rc), fill=(255, 255, 255, int(255 * a_n)), outline=(*INK, int(255 * a_n)), width=sw_px)

    s_c = _p(1100, 1400, back=True)
    if s_c > 0.02:
        rx0, ry0 = 137 * k, 135 * k
        rx1, ry1 = 137 * k + (41 * k) * s_c, 135 * k + (53 * k) * s_c
        d.rectangle((rx0, ry0, rx1, ry1), fill=(*INK, 255))
        if s_c > 0.5:
            rw = max(1, int(4 * k))
            for hx in (144.0, 157.5, 171.0):
                d.ellipse((hx * k - rw, 135 * k - rw, hx * k + rw, 135 * k + rw), fill=(255, 255, 255, 255))
                d.ellipse((hx * k - rw, 188 * k - rw, hx * k + rw, 188 * k + rw), fill=(255, 255, 255, 255))
        d.text((197 * k, 161 * k), '1', fill=(*INK, int(255 * min(1.0, s_c))), font=get_font(max(8, int(48 * k)), bold=True, sans=True), anchor='mm')

    letters = ['S', 'E', 'F', 'E', 'R']
    xs = [258.0, 321.0, 381.0, 441.0, 505.0]
    for i_l, ch in enumerate(letters):
        tl = _p(950 + i_l * 50, 1180 + i_l * 50)
        if tl > 0:
            by = (812 + 16 * (1.0 - tl)) * k
            d.text((xs[i_l] * k, by), ch, fill=(*INK, int(255 * tl)), font=get_font(max(8, int(68 * k)), bold=True, sans=True), anchor='mm')

    if alpha < 0.99:
        r, g, b, a = surf.split()
        surf = Image.merge('RGBA', (r, g, b, a.point(lambda v: int(v * alpha))))
    canvas.paste(surf, (int(cx - w / 2), int(cy - h / 2)), surf)


# ---------- TEXTURED STAMP BUILDER ----------

def build_textured_stamp(title, country, year, denom, img_path, style_idx=0, w=220, h=268, empty_photo=False):
    st = STAMP_STYLES[style_idx % len(STAMP_STYLES)]
    paper, ink = st['paper'], st['ink']

    im = Image.new('RGBA', (w, h), (*paper, 255))
    rng = np.random.default_rng(abs(hash(title)) % 10000)
    noise = rng.integers(-5, 6, (h, w, 1), dtype=np.int16)
    arr = np.clip(np.array(im, dtype=np.int16)[:, :, :3] + noise, 0, 255).astype(np.uint8)
    im = Image.fromarray(np.dstack([arr, np.full((h, w), 255, dtype=np.uint8)]), 'RGBA')
    d = ImageDraw.Draw(im)

    outer = max(6, int(w * 0.068))
    inner = max(3, int(w * 0.032))
    bw = max(1, int(w * 0.008))
    d.rectangle((outer, outer, w - outer, h - outer), outline=(*ink, 200), width=bw)

    px0, py0 = outer + inner + bw, outer + inner + bw
    px1, py1 = w - px0, h - py0

    hdr_h = max(13, int(w * 0.10))
    c_txt = country.upper()
    c_font_sz = max(7, int(w * (0.044 if len(c_txt) >= 7 else 0.054)))
    d_font_sz = max(8, int(w * 0.066))
    d.text((px0 + 2, py0 + hdr_h // 2), c_txt, fill=(*ink, 225), font=get_font(c_font_sz, bold=True), anchor='lm')
    d.text((px1 - 2, py0 + hdr_h // 2), denom, fill=(*ink, 255), font=get_font(d_font_sz, bold=True), anchor='rm')

    ftr_h = max(13, int(w * 0.10))
    short_title = title if len(title) <= 12 else title[:11] + '…'
    d.text((px0 + 2, py1 - ftr_h // 2), short_title.upper(), fill=(*ink, 235), font=get_font(max(7, int(w * 0.052)), bold=True), anchor='lm')
    d.text((px1 - 2, py1 - ftr_h // 2), year, fill=(*ink, 175), font=get_font(max(6, int(w * 0.044))), anchor='rm')

    wx0, wy0 = px0, py0 + hdr_h + max(2, int(w * 0.015))
    wx1, wy1 = px1, py1 - ftr_h - max(2, int(w * 0.015))
    ww, wh = max(4, wx1 - wx0), max(4, wy1 - wy0)
    if not empty_photo and os.path.exists('d:/sefer/' + img_path):
        ph = Image.open('d:/sefer/' + img_path).convert('RGB')
        aspect = ww / wh
        pa = ph.width / ph.height
        if pa > aspect:
            nw = int(ph.height * aspect)
            ph = ph.crop(((ph.width - nw) // 2, 0, (ph.width + nw) // 2, ph.height))
        else:
            nh = int(ph.width / aspect)
            ph = ph.crop((0, (ph.height - nh) // 2, ph.width, (ph.height + nh) // 2))
        ph = ph.resize((ww, wh), Image.Resampling.LANCZOS)
        ph_arr = np.array(ph, dtype=np.float32)
        paper_tint = np.array(paper, dtype=np.float32) / 255.0
        ph_arr = ph_arr * (1.0 - 0.12 + 0.12 * paper_tint[None, None, :])
        im.paste(Image.fromarray(np.clip(ph_arr, 0, 255).astype(np.uint8)).convert('RGBA'), (wx0, wy0))
        d = ImageDraw.Draw(im)
        pm_cx, pm_cy = wx1 - int(ww * 0.14), wy0 + int(wh * 0.24)
        pm_r = int(ww * 0.16)
        d.ellipse((pm_cx - pm_r, pm_cy - pm_r, pm_cx + pm_r, pm_cy + pm_r), outline=(*ink, 65), width=max(1, w // 140))
        d.ellipse((pm_cx - pm_r + 3, pm_cy - pm_r + 3, pm_cx + pm_r - 3, pm_cy + pm_r - 3), outline=(*ink, 45), width=1)
        for wy_off in (-4, 0, 4):
            d.line([(pm_cx - pm_r * 2, pm_cy + wy_off), (pm_cx - pm_r - 3, pm_cy + wy_off - 2)], fill=(*ink, 55), width=1)
    else:
        d.rectangle((wx0, wy0, wx1, wy1), fill=(*LINE, 180))

    d.rectangle((wx0, wy0, wx1, wy1), outline=(*ink, 145), width=1)

    mask = Image.new('L', (w, h), 255)
    md = ImageDraw.Draw(mask)
    r = max(2.2, w * 0.023)
    nx = max(6, int(w / (r * 3.1)))
    ny = max(8, int(h / (r * 3.1)))
    for i in range(nx + 1):
        cx = w * (i / nx)
        md.ellipse((cx - r, -r, cx + r, r), fill=0)
        md.ellipse((cx - r, h - r, cx + r, h + r), fill=0)
    for j in range(ny + 1):
        cy = h * (j / ny)
        md.ellipse((-r, cy - r, r, cy + r), fill=0)
        md.ellipse((w - r, cy - r, w + r, cy + r), fill=0)
    im.putalpha(mask)
    return im


def add_shadow(rgba_im, radius=10, offset=(0, 6), opacity=45):
    pad = radius * 2 + 6
    w, h = rgba_im.size
    canvas = Image.new('RGBA', (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    alpha = rgba_im.split()[3]
    sh = Image.new('RGBA', rgba_im.size, (20, 20, 18, 0))
    sh.putalpha(alpha.point(lambda a: int(a * opacity / 255)))
    canvas.paste(sh, (pad + offset[0], pad + offset[1]))
    canvas = canvas.filter(ImageFilter.GaussianBlur(radius))
    canvas.paste(rgba_im, (pad, pad), rgba_im)
    return canvas


def apply_dir_blur(im, vx, vy, max_blur=34):
    """Apply premultiplied-alpha directional motion blur with padded zero borders."""
    mag = math.hypot(vx, vy)
    if mag < 1.2:
        return im
    k_len = int(min(max_blur, max(3, round(mag))))
    k_size = k_len if (k_len % 2 == 1) else (k_len + 1)
    pad = k_size // 2 + 1

    arr = np.asarray(im, dtype=np.float32)
    a = arr[..., 3:4] * (1.0 / 255.0)
    pre = np.empty_like(arr)
    pre[..., :3] = arr[..., :3] * a
    pre[..., 3:4] = arr[..., 3:4]
    padded = cv2.copyMakeBorder(pre, pad, pad, pad, pad, cv2.BORDER_CONSTANT, value=(0.0, 0.0, 0.0, 0.0))

    cx = (k_size - 1) * 0.5
    ux, uy = vx / mag, vy / mag
    kernel = np.zeros((k_size, k_size), dtype=np.float32)
    steps = k_size * 2 + 1
    half_span = (k_len - 1) * 0.5
    for s in np.linspace(-half_span, half_span, steps):
        px = cx + ux * s
        py = cx + uy * s
        x0, y0 = int(math.floor(px)), int(math.floor(py))
        fx, fy = px - x0, py - y0
        if 0 <= x0 < k_size and 0 <= y0 < k_size:
            kernel[y0, x0] += (1.0 - fx) * (1.0 - fy)
        if 0 <= x0 + 1 < k_size and 0 <= y0 < k_size:
            kernel[y0, x0 + 1] += fx * (1.0 - fy)
        if 0 <= x0 < k_size and 0 <= y0 + 1 < k_size:
            kernel[y0 + 1, x0] += (1.0 - fx) * fy
        if 0 <= x0 + 1 < k_size and 0 <= y0 + 1 < k_size:
            kernel[y0 + 1, x0 + 1] += fx * fy
    ksum = kernel.sum()
    if ksum > 0.0:
        kernel /= ksum

    blurred = cv2.filter2D(padded, -1, kernel, borderType=cv2.BORDER_CONSTANT)
    ba = blurred[..., 3:4]
    safe_a = np.maximum(ba, 1e-4)
    out_rgb = np.clip(blurred[..., :3] * (255.0 / safe_a), 0.0, 255.0)
    out_rgb[ba[..., 0] < 1.0] = 0.0
    out_a = np.clip(ba, 0.0, 255.0)
    return Image.fromarray(np.concatenate([out_rgb, out_a], axis=-1).astype(np.uint8), 'RGBA')


def paste_center(canvas, im, cx, cy, scale=1.0, rot=0.0, alpha=1.0, sx=1.0, sy=1.0, vx=0.0, vy=0.0):
    if alpha <= 0.01 or scale <= 0.01 or sx <= 0.01 or sy <= 0.01:
        return
    work = im
    nw = max(1, int(work.width * scale * sx))
    nh = max(1, int(work.height * scale * sy))
    if nw != work.width or nh != work.height:
        work = work.resize((nw, nh), Image.Resampling.BICUBIC)
    if abs(rot) > 0.2:
        work = work.rotate(rot, resample=Image.Resampling.BICUBIC, expand=True)
    if alpha < 0.99:
        r, g, b, a = work.split()
        a = a.point(lambda v: int(v * alpha))
        work = Image.merge('RGBA', (r, g, b, a))
    if abs(vx) >= 1.2 or abs(vy) >= 1.2:
        work = apply_dir_blur(work, vx, vy)
    canvas.paste(work, (int(cx - work.width / 2), int(cy - work.height / 2)), work)


def draw_cursor(canvas, x, y, scale=1.0, click_p=0.0, vx=0.0, vy=0.0):
    d = ImageDraw.Draw(canvas)
    if 0.0 < click_p < 1.0:
        r = int(8 + 38 * ease_out(click_p))
        a = int(215 * (1.0 - click_p))
        d.ellipse((x - r, y - r, x + r, y + r), outline=(*INK, a), width=2)
    s = scale
    if math.hypot(vx, vy) >= 1.2:
        ox, oy = 18.0, 14.0
        tile = Image.new('RGBA', (int(44 * s + 24), int(48 * s + 24)), (0, 0, 0, 0))
        td = ImageDraw.Draw(tile)
        pts = [(ox, oy), (ox, oy + 25 * s), (ox + 7 * s, oy + 19 * s), (ox + 12 * s, oy + 30 * s), (ox + 16 * s, oy + 28 * s), (ox + 11 * s, oy + 17 * s), (ox + 19 * s, oy + 17 * s)]
        td.polygon(pts, fill=(255, 255, 255, 255), outline=(*INK, 255), width=2)
        blurred = apply_dir_blur(tile, vx, vy)
        pad_x = (blurred.width - tile.width) // 2
        pad_y = (blurred.height - tile.height) // 2
        canvas.paste(blurred, (int(x - ox - pad_x), int(y - oy - pad_y)), blurred)
    else:
        pts = [(x, y), (x, y + 25 * s), (x + 7 * s, y + 19 * s), (x + 12 * s, y + 30 * s), (x + 16 * s, y + 28 * s), (x + 11 * s, y + 17 * s), (x + 19 * s, y + 17 * s)]
        d.polygon(pts, fill=(255, 255, 255, 255), outline=(*INK, 255), width=2)


def draw_heart(d, cx, cy, size, color, filled=True):
    r = size * 0.27
    l_c, r_c = (cx - r * 0.95, cy - r * 0.25), (cx + r * 0.95, cy - r * 0.25)
    if filled:
        d.ellipse((l_c[0] - r, l_c[1] - r, l_c[0] + r, l_c[1] + r), fill=color)
        d.ellipse((r_c[0] - r, r_c[1] - r, r_c[0] + r, r_c[1] + r), fill=color)
        d.polygon([(cx - r * 1.92, cy - r * 0.10), (cx + r * 1.92, cy - r * 0.10), (cx, cy + size * 0.44)], fill=color)
    else:
        d.arc((l_c[0] - r, l_c[1] - r, l_c[0] + r, l_c[1] + r), 165, 360, fill=color, width=2)
        d.arc((r_c[0] - r, r_c[1] - r, r_c[0] + r, r_c[1] + r), 180, 15, fill=color, width=2)
        d.line([(cx - r * 1.90, cy - r * 0.05), (cx, cy + size * 0.44), (cx + r * 1.90, cy - r * 0.05)], fill=color, width=2)


def make_paper_canvas(W, H):
    return Image.new('RGBA', (W, H), (*PAPER, 255))


def draw_bg_grid(canvas, W, H, alpha=0.45, t=None):
    if alpha <= 0.01:
        return
    d = ImageDraw.Draw(canvas)
    col = (*LINE, int(255 * alpha))
    step = 240 if W > H else 180
    for x in range(step, W, step):
        d.line((x, 0, x, H), fill=col, width=1)
    for y in range(step, H, step):
        d.line((0, y, W, y), fill=col, width=1)
    # Subtle music-reactive crosshair ticks at grid intersections
    if t is not None and t >= 4.50:
        bp = (t % BEAT) / BEAT
        pulse = math.exp(-8.0 * bp)
        tick_len = 4 + int(4 * pulse)
        a_tick = int(255 * alpha * (0.55 + 0.45 * pulse))
        tcol = (*GREEN, a_tick) if pulse > 0.35 else (*INK_MUTED, a_tick)
        for x in range(step, W, step):
            for y in range(step, H, step):
                d.line((x - tick_len, y, x + tick_len, y), fill=tcol, width=1)
                d.line((x, y - tick_len, x, y + tick_len), fill=tcol, width=1)


def build_map_base(mw, mh):
    pts = [
        (0.14, 0.22), (0.30, 0.08), (0.60, 0.07), (0.82, 0.18),
        (0.94, 0.36), (0.93, 0.62), (0.82, 0.78), (0.64, 0.92),
        (0.36, 0.93), (0.16, 0.84), (0.04, 0.68), (0.04, 0.38),
    ]
    poly = [(int(px * mw), int(py * mh)) for px, py in pts]
    mask = Image.new('L', (mw, mh), 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(8))

    content = Image.new('RGBA', (mw, mh), (*MAP_BASE, 255))
    cd = ImageDraw.Draw(content)
    cd.polygon([(int(0.58 * mw), int(0.45 * mh)), (int(0.84 * mw), int(0.40 * mh)), (int(0.86 * mw), int(0.64 * mh)), (int(0.62 * mw), int(0.68 * mh))], fill=(*MAP_PARK, 255))
    for f in (0.18, 0.34, 0.52, 0.70, 0.84):
        cd.line([(0, int(mh * f)), (mw, int(mh * (f + 0.05)))], fill=(*MAP_MINOR, 255), width=3)
        cd.line([(int(mw * f), 0), (int(mw * (f - 0.06)), mh)], fill=(*MAP_MINOR, 255), width=3)
    cd.line([(0, int(mh * 0.42)), (int(mw * 0.45), int(mh * 0.33)), (mw, int(mh * 0.48))], fill=(255, 255, 255, 255), width=6)
    cd.line([(int(mw * 0.36), 0), (int(mw * 0.46), int(mh * 0.50)), (int(mw * 0.32), mh)], fill=(255, 255, 255, 255), width=6)
    content.putalpha(mask)
    return content


def eval_sloop(u):
    pts = [
        (0.22, 0.28), (0.50, 0.20), (0.74, 0.24),
        (0.52, 0.42), (0.26, 0.54), (0.50, 0.62),
        (0.76, 0.68), (0.60, 0.82), (0.42, 0.80),
        (0.18, 0.62), (0.22, 0.28),
    ]
    seg_f = u * (len(pts) - 1)
    idx = min(len(pts) - 2, int(seg_f))
    f = seg_f - idx
    p0, p1 = pts[idx], pts[idx + 1]
    return lerp(p0[0], p1[0], f), lerp(p0[1], p1[1], f)


def build_optical_prism(kyoto_img_path, w=230, h=280, scan_u=0.0):
    card = Image.new('RGBA', (w, h), (24, 25, 27, 255))
    ph = Image.open('d:/sefer/' + kyoto_img_path).convert('RGB')
    iw, ih = w - 26, h - 68
    aspect = iw / ih
    pa = ph.width / ph.height
    if pa > aspect:
        nw = int(ph.height * aspect)
        ph = ph.crop(((ph.width - nw) // 2, 0, (ph.width + nw) // 2, ph.height))
    else:
        nh = int(ph.width / aspect)
        ph = ph.crop((0, (ph.height - nh) // 2, ph.width, (ph.height + nh) // 2))
    ph = ph.resize((iw, ih), Image.Resampling.LANCZOS).convert('RGBA')

    if 0.0 < scan_u < 1.0:
        arr = np.array(ph, dtype=np.float32)
        yy, xx = np.mgrid[0:ih, 0:iw]
        diag = (xx / iw * 0.7 + yy / ih * 0.3) - (scan_u * 1.6 - 0.3)
        band = np.exp(-((diag / 0.12) ** 2)) * 110.0
        arr[:, :, :3] = np.clip(arr[:, :, :3] + band[:, :, None], 0, 255)
        ph = Image.fromarray(arr.astype(np.uint8), 'RGBA')

    card.paste(ph, (13, 13))
    d = ImageDraw.Draw(card)
    d.rectangle((0, 0, w - 1, h - 1), outline=(72, 75, 80, 255), width=2)
    for cx_r, cy_r, dx, dy in [(20, 20, 12, 12), (w - 20, 20, -12, 12), (20, 13 + ih - 7, 12, -12), (w - 20, 13 + ih - 7, -12, -12)]:
        d.line([(cx_r, cy_r), (cx_r + dx, cy_r)], fill=(255, 255, 255, 220), width=2)
        d.line([(cx_r, cy_r), (cx_r, cy_r + dy)], fill=(255, 255, 255, 220), width=2)
    d.text((15, h - 32), 'ON-DEVICE AI', fill=(247, 246, 242, 240), font=get_font(12, bold=True, sans=True), anchor='lm')
    d.text((w - 15, h - 32), 'PRIVATE', fill=(138, 198, 156, 240), font=get_font(11, bold=True, sans=True), anchor='rm')
    d.text((15, h - 15), 'KYOTO · RARITY 84', fill=(160, 162, 166, 210), font=get_font(10, bold=True, sans=True), anchor='lm')
    return add_shadow(card, radius=14, offset=(0, 10), opacity=75)


def render_film(aspect='16x9', out_mp4=None):
    out_tag = '9x16' if aspect == '9x16' else '16x9'
    if aspect == '9x16':
        W, H = 720, 1280
        portrait = True
        out_mp4 = out_mp4 or 'd:/sefer/sefer_film_9x16.mp4'
    else:
        W, H = 1280, 720
        portrait = False
        out_mp4 = out_mp4 or 'd:/sefer/sefer_film_16x9.mp4'
    out_video_only = f'd:/sefer/sefer_video_only_{out_tag}.mp4'
    audio_path = 'd:/sefer/sefer_audio_mix.wav'

    print(f'Preparing bright light-editorial Hero film for {aspect} ({W}x{H}) -> {out_mp4}...')

    stamps_col, stamps_sm, stamps_grid, stamps_pin = [], [], [], []
    sc_p = 1.24 if portrait else 1.0
    col_sz = (128, 156) if not portrait else (138, 168)
    sm_sz = (112, 136) if not portrait else (108, 132)
    grid_sz = (130, 158) if not portrait else (134, 164)

    for i, (title, country, year, denom, img_path, _, _, _) in enumerate(MOCK_STAMPS):
        stamps_col.append(add_shadow(build_textured_stamp(title, country, year, denom, img_path, i, *col_sz), radius=6, offset=(0, 4), opacity=38))
        stamps_sm.append(add_shadow(build_textured_stamp(title, country, year, denom, img_path, i, *sm_sz), radius=8, offset=(0, 5), opacity=48))
        stamps_grid.append(add_shadow(build_textured_stamp(title, country, year, denom, img_path, i, *grid_sz), radius=8, offset=(0, 5), opacity=42))
        stamps_pin.append(add_shadow(build_textured_stamp(title, country, year, denom, img_path, i, 84, 102), radius=6, offset=(0, 4), opacity=50))

    kyoto_title, kyoto_country, kyoto_year, kyoto_denom, kyoto_img, _, _, kyoto_pal = MOCK_STAMPS[0]
    kyoto_hero = add_shadow(build_textured_stamp(kyoto_title, kyoto_country, kyoto_year, kyoto_denom, kyoto_img, 0, 260, 318), radius=14, offset=(0, 10), opacity=60)
    empty_stamps = [
        add_shadow(build_textured_stamp(kyoto_title, kyoto_country, kyoto_year, kyoto_denom, kyoto_img, s_i, 260, 318, empty_photo=True), radius=14, offset=(0, 10), opacity=60)
        for s_i in range(4)
    ]
    # Prepare fitted inner photo cards for each stamp style (196x196 exact inner aperture when scaled at 0.95)
    kyoto_raw = Image.open('d:/sefer/' + kyoto_img).convert('RGB')
    side_k = min(kyoto_raw.width, kyoto_raw.height)
    kx0, ky0 = (kyoto_raw.width - side_k) // 2, (kyoto_raw.height - side_k) // 2
    kyoto_sq = kyoto_raw.crop((kx0, ky0, kx0 + side_k, ky0 + side_k)).resize((206, 206), Image.Resampling.LANCZOS)
    kyoto_inner_styles = []
    for st_d in STAMP_STYLES:
        p_arr = np.array(kyoto_sq, dtype=np.float32)
        ptint = np.array(st_d['paper'], dtype=np.float32) / 255.0
        p_arr = p_arr * (1.0 - 0.14 + 0.14 * ptint[None, None, :])
        im_in = Image.fromarray(np.clip(p_arr, 0, 255).astype(np.uint8)).convert('RGBA')
        d_in = ImageDraw.Draw(im_in)
        d_in.rectangle((0, 0, 205, 205), outline=(*st_d['ink'], 175), width=1)
        kyoto_inner_styles.append(im_in)

    mw, mh = (620, 460) if not portrait else (650, 540)
    map_base = build_map_base(mw, mh)

    # Compact, bold single-row Hero Hook geometry (fills 9:16 width cleanly without shrinking)
    hook_fsz = 42 if not portrait else 35
    hook_font = get_font(hook_fsz, bold=True, italic=True)
    tmp_d = ImageDraw.Draw(Image.new('RGBA', (10, 10)))
    b_left = tmp_d.textbbox((0, 0), 'What if every', font=hook_font)
    b_right = tmp_d.textbbox((0, 0), 'became a stamp?', font=hook_font)
    w_left, w_right = b_left[2] - b_left[0], b_right[2] - b_right[0]
    tok_w = sm_sz[0]
    gap_px = 16 if not portrait else 9
    total_row_w = w_left + gap_px + tok_w + gap_px + w_right
    row_x0 = (W - total_row_w) // 2
    hero_stamp_cx = row_x0 + w_left + gap_px + tok_w // 2
    left_txt_x = row_x0 + w_left
    right_txt_x = hero_stamp_cx + tok_w // 2 + gap_px

    title_fsz = 36 if not portrait else 42
    sub_fsz = 13 if not portrait else 15
    logo_mid_w = 200 if not portrait else 264
    logo_end_w = 200 if not portrait else 276

    hdr_y, stat_h = 62, 64
    top_y = hdr_y + stat_h
    cols_g = 4 if not portrait else 2
    rows_g = 2 if not portrait else 4
    cw_g, ch_g = W // cols_g, (H - top_y) // rows_g
    cell_centers = [(c * cw_g + cw_g // 2, top_y + r * ch_g + ch_g // 2) for r in range(rows_g) for c in range(cols_g)]
    scale_grid_to_hero = kyoto_hero.width / stamps_grid[0].width

    # Compact feather band for Act 7 wall typography (smaller, tighter footprint)
    band_h = 190 if not portrait else 210
    feather_band = Image.new('RGBA', (W, band_h), (0, 0, 0, 0))
    fd = ImageDraw.Draw(feather_band)
    for y in range(band_h):
        u = abs((y / (band_h - 1)) * 2.0 - 1.0)
        a = int(244 * max(0.0, 1.0 - (u ** 2.0)))
        fd.line((0, y, W, y), fill=(*PAPER, a))

    rng = np.random.default_rng(2026)
    chads = []
    for i_c in range(32):
        side = i_c % 4
        u_pos = rng.uniform(-1.0, 1.0)
        ox, oy = [(u_pos * 130, -158), (130, u_pos * 158), (u_pos * 130, 158), (-130, u_pos * 158)][side]
        ang = math.atan2(oy, ox) + rng.uniform(-0.35, 0.35)
        col_c = INK if i_c % 3 == 0 else (216, 210, 198)
        chads.append((ox, oy, ang, rng.uniform(140, 340), rng.uniform(4.5, 7.5), col_c))

    # Step 1: Render pure video stream separately (H.264, no audio)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [
        ff, '-y',
        '-f', 'rawvideo', '-vcodec', 'rawvideo', '-s', f'{W}x{H}', '-pix_fmt', 'rgb24', '-r', str(FPS), '-i', '-',
        '-an',
        '-c:v', 'libx264', '-profile:v', 'high', '-level:v', '4.1', '-preset', 'medium', '-crf', '18',
        '-maxrate', '4500k', '-bufsize', '9000k', '-g', str(FPS), '-keyint_min', str(FPS), '-sc_threshold', '0',
        '-bf', '2', '-pix_fmt', 'yuv420p',
        '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709',
        '-movflags', '+faststart',
        out_video_only,
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    for fi in range(TOTAL_FRAMES):
        t = fi / FPS

        # ---------- ACT 1 (0.00 -> 4.50s): VO "Hero Hook" -> Instant Tap 3D Open ----------
        if t < 4.50:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.45, t=t)
            p_l = spring(seg_t(t, 0.04, 0.42))
            p_t = spring(seg_t(t, 0.14, 0.52))
            p_r = spring(seg_t(t, 0.24, 0.62))

            # Cursor glides onto middle stamp and taps cleanly right at 3.45s -> instant response
            tap_t0 = 3.45
            txt_out = ease_in_out(seg_t(t, tap_t0, tap_t0 + 0.42))
            txt_out_v = seg_vel(ease_in_out, t, tap_t0, tap_t0 + 0.42, 0.80)
            slide_dist = 320.0 if not portrait else 240.0
            a_l = clamp(p_l * ((1.0 - txt_out) ** 1.15))
            a_r = clamp(p_r * ((1.0 - txt_out) ** 1.15))
            txt_sc = lerp(1.0, 0.88, txt_out)
            vx_txt = slide_dist * txt_out_v
            if a_l > 0.02:
                lx_txt = left_txt_x - slide_dist * txt_out
                if abs(vx_txt) >= 1.2 or txt_sc < 0.99:
                    tw_l = int(w_left * 1.15 + 40)
                    th_l = int(hook_fsz * 2.2)
                    tl_im = Image.new('RGBA', (tw_l, th_l), (0, 0, 0, 0))
                    ImageDraw.Draw(tl_im).text((tw_l - 12, th_l // 2), 'What if every', fill=(*INK, int(255 * a_l)), font=hook_font, anchor='rm')
                    tl_im = apply_dir_blur(tl_im, -vx_txt, 0.0)
                    if txt_sc < 0.99:
                        tl_im = tl_im.resize((max(4, int(tl_im.width * txt_sc)), max(4, int(tl_im.height * txt_sc))), Image.Resampling.BICUBIC)
                    canvas.paste(tl_im, (int(lx_txt - (tw_l - 12) * txt_sc - (tl_im.width - tw_l * txt_sc) / 2), int(H // 2 - tl_im.height / 2)), tl_im)
                else:
                    ImageDraw.Draw(canvas).text((lx_txt, H // 2), 'What if every', fill=(*INK, int(255 * a_l)), font=hook_font, anchor='rm')

            if a_r > 0.02:
                rx_txt = right_txt_x + slide_dist * txt_out
                if abs(vx_txt) >= 1.2 or txt_sc < 0.99:
                    tw_r = int(w_right * 1.15 + 40)
                    th_r = int(hook_fsz * 2.2)
                    tr_im = Image.new('RGBA', (tw_r, th_r), (0, 0, 0, 0))
                    ImageDraw.Draw(tr_im).text((12, th_r // 2), 'became a stamp?', fill=(*INK, int(255 * a_r)), font=hook_font, anchor='lm')
                    tr_im = apply_dir_blur(tr_im, vx_txt, 0.0)
                    if txt_sc < 0.99:
                        tr_im = tr_im.resize((max(4, int(tr_im.width * txt_sc)), max(4, int(tr_im.height * txt_sc))), Image.Resampling.BICUBIC)
                    canvas.paste(tr_im, (int(rx_txt - 12 * txt_sc - (tr_im.width - tw_r * txt_sc) / 2), int(H // 2 - tr_im.height / 2)), tr_im)
                else:
                    ImageDraw.Draw(canvas).text((rx_txt, H // 2), 'became a stamp?', fill=(*INK, int(255 * a_r)), font=hook_font, anchor='lm')

            # Instant tap -> 3D flip -> opaque Hero Sefer compass (3.45 -> 4.05s)
            idx = min(5, int(max(0.0, t - 0.45) / 0.42)) if t < 2.97 else 0
            flip_p = ease_in_out(seg_t(t, tap_t0, tap_t0 + 0.60))
            flip_v = seg_vel(ease_in_out, t, tap_t0, tap_t0 + 0.60, 0.78)
            logo_cy_act2 = H // 2 - (44 if portrait else 38)
            cur_x = lerp(hero_stamp_cx, W // 2, flip_p)
            cur_y = lerp(H // 2, logo_cy_act2, flip_p)
            vx_m = (W // 2 - hero_stamp_cx) * flip_v + math.sin(flip_p * math.pi) * flip_v * 180.0
            vy_m = (logo_cy_act2 - H // 2) * flip_v
            sx_flip = max(0.04, abs(math.cos(flip_p * math.pi)))

            if flip_p < 0.50:
                cur_sc = lerp(p_t, 1.48 * sc_p, flip_p * 2.0)
                rot = ([-4, 4, -3, 5, -2, 3][idx % 6] if t < 2.97 else 0.0) * (1.0 - flip_p * 2.0)
                paste_center(canvas, stamps_sm[idx], cur_x, cur_y, scale=cur_sc, rot=rot, sx=sx_flip, vx=vx_m, vy=vy_m)
            else:
                anim_u = clamp(0.24 + (t - (tap_t0 + 0.30)) / 1.70)
                lt_w, lt_h = int(logo_mid_w * 1.35), int(logo_mid_w * 1.65)
                logo_tile = Image.new('RGBA', (lt_w, lt_h), (0, 0, 0, 0))
                draw_splash_logo(logo_tile, lt_w / 2.0, lt_h / 2.0, logo_mid_w, anim_val=anim_u, alpha=1.0)
                paste_center(canvas, logo_tile, cur_x, cur_y, sx=sx_flip, vx=vx_m, vy=vy_m)

            if t >= 4.10:
                tu = ease_out(seg_t(t, 4.10, 4.55))
                ty_m2 = int(logo_cy_act2 + (225 if portrait else 182) + 12 * (1.0 - tu))
                d_t2 = ImageDraw.Draw(canvas)
                d_t2.text((W // 2, ty_m2), 'Meet Sefer.', fill=(*INK, int(255 * tu)), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                d_t2.text((W // 2, ty_m2 + (36 if portrait else 30)), 'YOUR ON-DEVICE PASSPORT', fill=(*GREEN, int(255 * tu)), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

            if 2.95 < t < 3.82:
                cu_p = ease_in_out(seg_t(t, 2.95, tap_t0))
                cv_p = seg_vel(ease_in_out, t, 2.95, tap_t0, 0.72)
                cx = lerp(hero_stamp_cx + 100, hero_stamp_cx + 6, cu_p)
                cy = lerp(H // 2 + 130, H // 2 + 10, cu_p)
                click_p = seg_t(t, tap_t0, tap_t0 + 0.34)
                if click_p < 0.55:
                    draw_cursor(canvas, cx, cy, scale=sc_p, click_p=click_p, vx=(hero_stamp_cx + 6 - (hero_stamp_cx + 100)) * cv_p, vy=(H // 2 + 10 - (H // 2 + 130)) * cv_p)
                elif click_p < 1.0:
                    d_rip = ImageDraw.Draw(canvas)
                    rr_tap = int(8 + 52 * ease_out(click_p))
                    aa_tap = int(215 * (1.0 - click_p))
                    d_rip.ellipse((cx - rr_tap, cy - rr_tap, cx + rr_tap, cy + rr_tap), outline=(*INK, aa_tap), width=2)

        # ---------- ACT 2 (4.50 -> 5.85s): VO "Meet Sefer — your private, on-device passport" ----------
        elif t < 5.85:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.45, t=t)

            morph_out = ease_in_out(seg_t(t, 5.45, 5.85))
            mv_out = seg_vel(ease_in_out, t, 5.45, 5.85, 0.78)
            anim_u = clamp(0.24 + (t - 3.75) / 1.70)
            target_lx = W * 0.36 if not portrait else W // 2
            target_ly = H // 2 if not portrait else H * 0.42
            logo_cy_act2 = H // 2 - (44 if portrait else 38)
            logo_cx = lerp(W // 2, target_lx, morph_out)
            logo_cy = lerp(logo_cy_act2, target_ly, morph_out)
            vx_l = (target_lx - W // 2) * mv_out - math.sin(morph_out * math.pi * 0.5) * mv_out * 95.0
            vy_l = (target_ly - logo_cy_act2) * mv_out
            cos_flip = math.cos(morph_out * math.pi * 0.5)

            if cos_flip > 0.05:
                logo_layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
                draw_splash_logo(logo_layer, logo_cx, logo_cy, logo_mid_w, anim_val=anim_u, alpha=1.0)
                if morph_out > 0.02:
                    pad_c = int(logo_mid_w * 0.90)
                    bbox = (int(logo_cx - pad_c), int(logo_cy - int(pad_c * 1.15)), int(logo_cx + pad_c), int(logo_cy + int(pad_c * 1.15)))
                    crop = logo_layer.crop(bbox)
                    nw = max(4, int(crop.width * cos_flip))
                    crop_s = apply_dir_blur(crop.resize((nw, crop.height), Image.Resampling.BICUBIC), vx_l, vy_l)
                    canvas.paste(crop_s, (int(logo_cx - crop_s.width // 2), int(logo_cy - crop_s.height // 2)), crop_s)
                else:
                    canvas.paste(logo_layer, (0, 0), logo_layer)

            d = ImageDraw.Draw(canvas)
            tu = ease_out(seg_t(t, 4.10, 4.55)) * (1.0 - morph_out)
            ty_m2 = int(logo_cy_act2 + (225 if portrait else 182) + 12 * (1.0 - ease_out(seg_t(t, 4.10, 4.55))) - 18 * morph_out)
            d.text((W // 2, ty_m2), 'Meet Sefer.', fill=(*INK, int(255 * tu)), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
            d.text((W // 2, ty_m2 + (36 if portrait else 30)), 'YOUR ON-DEVICE PASSPORT', fill=(*GREEN, int(255 * tu)), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

        # ---------- ACT 3 (5.85 -> 9.00s): VO "...on-device passport" + Optical AI Prism (NO LIST!) ----------
        elif t < 9.00:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.45, t=t)
            d = ImageDraw.Draw(canvas)

            card_x = W * 0.36 if not portrait else W // 2
            card_y = H // 2 if not portrait else H * 0.42
            tx = W * 0.65 if not portrait else W // 2
            ty = H // 2 if not portrait else H * 0.66

            in_flip = ease_in_out(seg_t(t, 5.85, 6.20))
            scan_u = seg_t(t, 6.20, 7.75)
            out_flip = ease_in_out(seg_t(t, 7.80, 8.40))
            hero_move = ease_in_out(seg_t(t, 8.60, 9.00))

            if 6.10 <= t <= 7.95:
                for rp in range(2):
                    pu = ((t - 6.10) * 1.1 + rp * 0.5) % 1.0
                    rad = int((120 + pu * 80) * sc_p)
                    d.ellipse((card_x - rad, card_y - rad, card_x + rad, card_y + rad), outline=(*GREEN, int(115 * (1.0 - pu))), width=1)

            in_v = seg_vel(ease_in_out, t, 5.85, 6.20, 0.78)
            out_v = seg_vel(ease_in_out, t, 7.80, 8.40, 0.80)
            flip_blur = abs(math.cos(in_flip * math.pi * 0.5)) * in_v * 165.0 + math.sin(out_flip * math.pi) * out_v * 200.0
            hm_v = seg_vel(ease_in_out, t, 8.60, 9.00, 0.75)
            hero_tx = W // 2 if portrait else W * 0.36

            if t < 8.10:
                sx = math.sin(in_flip * math.pi * 0.5) * abs(math.cos(out_flip * math.pi))
                prism = build_optical_prism(kyoto_img, 230, 280, scan_u=scan_u)
                paste_center(canvas, prism, card_x, card_y, scale=0.96 * sc_p, sx=max(0.04, sx), vx=flip_blur)
            else:
                sx_st = abs(math.cos(out_flip * math.pi))
                cur_x = lerp(card_x, hero_tx, hero_move)
                vx_st = (hero_tx - card_x) * hm_v + flip_blur
                paste_center(canvas, kyoto_hero, cur_x, card_y, scale=lerp(0.92, 0.95, hero_move) * sc_p, sx=max(0.04, sx_st), vx=vx_st)

            d = ImageDraw.Draw(canvas)
            txt_in3 = ease_out(seg_t(t, 5.95, 6.38))
            txt_a = int(255 * txt_in3 * (1.0 - hero_move))
            sub_a = int(255 * ease_out(seg_t(t, 6.25, 6.68)) * (1.0 - hero_move))
            y_slide3 = int(12 * (1.0 - txt_in3) - 18 * hero_move)
            d.text((tx, ty - 14 + y_slide3), 'On-Device AI.', fill=(*INK, txt_a), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
            d.text((tx, ty + (26 if portrait else 22) + y_slide3), 'PRIVATE PASSPORT · NO CLOUD', fill=(*GREEN, sub_a), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

        # ---------- ACT 4 (9.00 -> 14.85s): VO "Step outside, point Sefer Cam... mint unique finds" ----------
        elif t < 14.85:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.45, t=t)

            cx_sc = W * 0.36 if not portrait else W // 2
            cy_sc = H // 2 - (10 if not portrait else 0) if not portrait else H * 0.38
            tx_sc = W * 0.65 if not portrait else W // 2
            ty_sc = H // 2 if not portrait else H * 0.72

            if t < 11.20:
                ent_u = spring(seg_t(t, 9.00, 9.48))
                exit4a = ease_in_out(seg_t(t, 10.88, 11.20))
                lock_u = ease_in_out(seg_t(t, 10.72, 11.12))
                if t < 9.52:
                    active_sw, sw_prev, sw_blend = 0, 0, 1.0
                    tap_t = 0.0
                elif t < 10.02:
                    active_sw, sw_prev = 1, 0
                    sw_blend = ease_in_out(seg_t(t, 9.52, 9.74))
                    tap_t = seg_t(t, 9.52, 9.95)
                elif t < 10.52:
                    active_sw, sw_prev = 2, 1
                    sw_blend = ease_in_out(seg_t(t, 10.02, 10.24))
                    tap_t = seg_t(t, 10.02, 10.45)
                else:
                    active_sw, sw_prev = 0, 2
                    sw_blend = ease_in_out(seg_t(t, 10.52, 10.74))
                    tap_t = seg_t(t, 10.52, 10.95)

                st_sc = (lerp(0.84, 0.95, ent_u) + 0.02 * math.sin(tap_t * math.pi)) * sc_p
                if sw_blend < 0.98 and sw_prev != active_sw:
                    paste_center(canvas, empty_stamps[sw_prev], cx_sc, cy_sc, scale=st_sc, alpha=1.0 - sw_blend)
                paste_center(canvas, empty_stamps[active_sw], cx_sc, cy_sc, scale=st_sc, alpha=sw_blend if sw_prev != active_sw else 1.0)

                ap_sc = st_sc * (1.0 - 0.05 * (1.0 - ease_out(seg_t(t, 9.10, 9.65))))
                if sw_blend < 0.98 and sw_prev != active_sw:
                    paste_center(canvas, kyoto_inner_styles[sw_prev], cx_sc, cy_sc, scale=ap_sc, alpha=1.0 - sw_blend)
                paste_center(canvas, kyoto_inner_styles[active_sw], cx_sc, cy_sc, scale=ap_sc, alpha=(sw_blend if sw_prev != active_sw else 1.0))

                d = ImageDraw.Draw(canvas)
                half_ap = int(92 * st_sc)
                if 9.15 < t < 10.85:
                    scan_frac = ((t - 9.15) / 1.45) % 1.0
                    sy_line = int(cy_sc - half_ap + 2 * half_ap * scan_frac)
                    d.line((cx_sc - half_ap + 6, sy_line, cx_sc + half_ap - 6, sy_line), fill=(255, 255, 255, 195), width=2)
                    fb_r = int(28 * sc_p * (1.0 - 0.15 * math.sin(tap_t * math.pi)))
                    for fx, fy, fdx, fdy in [(-fb_r, -fb_r, 9, 9), (fb_r, -fb_r, -9, 9), (-fb_r, fb_r, 9, -9), (fb_r, fb_r, -9, -9)]:
                        d.line([(cx_sc + fx, cy_sc + fy), (cx_sc + fx + fdx, cy_sc + fy)], fill=(255, 255, 255, 210), width=2)
                        d.line([(cx_sc + fx, cy_sc + fy), (cx_sc + fx, cy_sc + fy + fdy)], fill=(255, 255, 255, 210), width=2)

                bw_v = int((lerp(156, 134, lock_u) + (1.0 - ent_u) * 28) * sc_p)
                bh_v = int((lerp(186, 164, lock_u) + (1.0 - ent_u) * 28) * sc_p)
                br_col = GREEN if lock_u > 0.35 else INK
                a_br = int(225 * ent_u * (1.0 - exit4a))
                for bx, by, dx, dy in [(cx_sc - bw_v, cy_sc - bh_v, 20, 20), (cx_sc + bw_v, cy_sc - bh_v, -20, 20), (cx_sc - bw_v, cy_sc + bh_v, 20, -20), (cx_sc + bw_v, cy_sc + bh_v, -20, -20)]:
                    d.line([(bx, by), (bx + dx, by)], fill=(*br_col, a_br), width=2)
                    d.line([(bx, by), (bx, by + dy)], fill=(*br_col, a_br), width=2)

                for j_sw, st_d in enumerate(STAMP_STYLES):
                    js_u = spring(seg_t(t, 9.10 + j_sw * 0.06, 9.52 + j_sw * 0.06)) * (1.0 - exit4a)
                    if js_u <= 0.02:
                        continue
                    is_act = (j_sw == active_sw)
                    pop_act = 1.18 if is_act else 1.0
                    sw_y_j = cy_sc + int(202 * sc_p * js_u + (1 - js_u) * 38) - (4 if is_act else 0)
                    sx_sw = cx_sc + (j_sw - 1.5) * (44 * sc_p)
                    rr = int(15 * sc_p * js_u * pop_act)
                    if is_act and 0.0 < tap_t < 0.9:
                        ring_r = int(rr + 12 * sc_p * ease_out(tap_t))
                        d.rounded_rectangle((sx_sw - ring_r, sw_y_j - ring_r, sx_sw + ring_r, sw_y_j + ring_r), radius=9, outline=(*st_d['ink'], int(190 * (1.0 - tap_t))), width=2)
                    d.rounded_rectangle((sx_sw - rr, sw_y_j - rr, sx_sw + rr, sw_y_j + rr), radius=7, fill=(*st_d['paper'], int(255 * js_u)), outline=(*(st_d['ink'] if is_act else LINE), int(245 * js_u)), width=2 if is_act else 1)
                    pip_r = max(3, int(4 * sc_p * js_u * pop_act))
                    d.ellipse((sx_sw - pip_r, sw_y_j - pip_r, sx_sw + pip_r, sw_y_j + pip_r), fill=(*st_d['ink'], int(245 * js_u)))

                pal_u = ease_out(seg_t(t, 9.35, 9.75)) * (1.0 - exit4a)
                if pal_u > 0.02:
                    pal_y = cy_sc + int(238 * sc_p)
                    for dp_i, p_col in enumerate(kyoto_pal):
                        dx_dot = cx_sc + (dp_i - 1) * int(15 * sc_p)
                        dr_dot = int(5 * sc_p)
                        d.ellipse((dx_dot - dr_dot, pal_y - dr_dot, dx_dot + dr_dot, pal_y + dr_dot), fill=(*p_col, int(245 * pal_u)), outline=(*INK, int(120 * pal_u)))

                a_4a = int(255 * ent_u * (1.0 - exit4a))
                y_sl4a = int(10 * (1.0 - ent_u) - 16 * exit4a)
                d.text((tx_sc, ty_sc - 16 + y_sl4a), 'Point Sefer Cam.', fill=(*INK, a_4a), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                d.text((tx_sc, ty_sc + (24 if portrait else 20) + y_sl4a), 'INK · PAPER · MATCHED PALETTE', fill=(*GREEN, a_4a), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')
            elif t < 12.85:
                bu = seg_t(t, 11.20, 12.85)
                bm = ease_in_out(seg_t(t, 11.20, 11.65))
                bm_v = seg_vel(ease_in_out, t, 11.20, 11.65, 0.78)
                cy_target_b = H // 2 - (38 if not portrait else 65)
                cx_b = lerp(cx_sc, W // 2, bm)
                cy_b = lerp(cy_sc, cy_target_b, bm)
                flash = max(0.0, 1.0 - bu * 5.2)
                if flash > 0:
                    canvas = Image.alpha_composite(canvas, Image.new('RGBA', (W, H), (*WHITE, int(220 * flash))))
                paste_center(canvas, kyoto_hero, cx_b, cy_b, scale=(0.95 + 0.12 * spring(bu)) * sc_p, rot=lerp(-5, -2, bu), vx=(W // 2 - cx_sc) * bm_v, vy=(cy_target_b - cy_sc) * bm_v)
                d = ImageDraw.Draw(canvas)
                al_c = int(255 * (1.0 - bu))
                for ox, oy, ang, spd, sz, c_col in chads:
                    cx = cx_b + ox * sc_p + math.cos(ang) * spd * sc_p * bu
                    cy = cy_b + oy * sc_p + math.sin(ang) * spd * sc_p * bu + 160 * sc_p * (bu ** 2)
                    dx_c = math.cos(ang) * spd * sc_p * 0.026
                    dy_c = (math.sin(ang) * spd + 320.0 * bu) * sc_p * 0.026
                    d.line([(cx - dx_c, cy - dy_c), (cx, cy)], fill=(*c_col, al_c), width=max(2, int(sz * 1.4)))
                    d.ellipse((cx - sz * 0.65, cy - sz * 0.65, cx + sz * 0.65, cy + sz * 0.65), fill=(*c_col, al_c))
                t4b = ease_out(seg_t(t, 11.25, 11.65))
                ty_4b = H * 0.72 if portrait else H - 102
                d.text((W // 2, ty_4b), 'Perforate.', fill=(*INK, int(255 * t4b)), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                d.text((W // 2, ty_4b + (36 if portrait else 30)), 'MINTED WITH REAL TEXTURE', fill=(*GREEN, int(255 * t4b)), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')
            else:
                fly_u = ease_in_out(seg_t(t, 14.30, 14.85))
                fly_v = seg_vel(ease_in_out, t, 14.30, 14.85, 0.80)
                tx_0, ty_0 = cell_centers[0]
                cy_target_b = H // 2 - (38 if not portrait else 65)
                cur_x = lerp(W // 2, tx_0, fly_u)
                cur_y = lerp(cy_target_b, ty_0, fly_u)
                cur_sc = lerp(1.02 * sc_p, 1.0 / scale_grid_to_hero, fly_u)
                cur_rot = lerp(-2.0, 0.0, fly_u)
                paste_center(canvas, kyoto_hero, cur_x, cur_y, scale=cur_sc, rot=cur_rot, vx=(tx_0 - W // 2) * fly_v, vy=(ty_0 - cy_target_b) * fly_v)
                pm_u = spring(seg_t(t, 12.85, 13.40))
                if fly_u < 0.85:
                    d = ImageDraw.Draw(canvas)
                    rx, ry = cur_x + 110 * sc_p * (1 - fly_u * 0.5), cur_y + 60 * sc_p * (1 - fly_u * 0.5)
                    r = int(44 * sc_p * (1.28 - 0.28 * pm_u) * (1 - fly_u * 0.45))
                    a_pm = int(235 * pm_u * (1 - fly_u))
                    d.ellipse((rx - r, ry - r, rx + r, ry + r), outline=(*RED, a_pm), width=3)
                    d.text((rx, ry - 10), 'JAPAN', fill=(*RED, a_pm), font=get_font(int(13 * sc_p), bold=True, sans=True), anchor='mm')
                    d.text((rx, ry + 10), '2026', fill=(*RED, a_pm), font=get_font(int(13 * sc_p), bold=True, sans=True), anchor='mm')
                    ty_4c = H * 0.72 if portrait else H - 102
                    d.text((W // 2, ty_4c), 'Unique find.', fill=(*INK, a_pm), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                    d.text((W // 2, ty_4c + (36 if portrait else 30)), 'REAL TEXTURE & RARITY', fill=(*GREEN, a_pm), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

        # ---------- ACT 5 (14.85 -> 21.15s): VO "Unique Collection Grid" (scored, rare, palettes, look-alikes) ----------
        elif t < 21.15:
            canvas = make_paper_canvas(W, H)
            d = ImageDraw.Draw(canvas)
            lift_u = ease_in_out(seg_t(t, 20.60, 21.15))
            grid_alpha = 1.0 - lift_u
            a_all = int(255 * grid_alpha)

            d.rectangle((0, 0, W, hdr_y), fill=(*PAPER, a_all))
            d.line((0, hdr_y, W, hdr_y), fill=(*LINE, a_all), width=1)
            d.text((34, hdr_y // 2), 'Unique Collection', fill=(*INK, a_all), font=get_font(24, bold=True, italic=True), anchor='lm')
            d.text((W - 34, hdr_y // 2), 'AI SCORED', fill=(*GREEN, a_all), font=get_font(12, bold=True, sans=True), anchor='rm')

            d.rectangle((0, hdr_y, W, top_y), fill=(*WHITE, a_all))
            d.line((0, top_y, W, top_y), fill=(*LINE, a_all), width=1)
            likes_cnt = 45 + (1 if t >= 17.65 else 0) + (1 if t >= 18.25 else 0) + (1 if t >= 18.85 else 0)
            stat_vals = [
                ('TOTAL', int(lerp(1, 24, ease_out(seg_t(t, 14.95, 18.20))))),
                ('UNIQUE', int(lerp(1, 20, ease_out(seg_t(t, 14.95, 18.20))))),
                ('RARE+', int(lerp(0, 7, ease_out(seg_t(t, 14.95, 18.20))))),
                ('LIKES', likes_cnt),
            ]
            col_w_s = W // 4
            for i_s, (lbl, val) in enumerate(stat_vals):
                sx = i_s * col_w_s
                if i_s > 0:
                    d.line((sx, hdr_y, sx, top_y), fill=(*LINE, a_all), width=1)
                d.text((sx + col_w_s // 2, hdr_y + 22), str(val), fill=(*INK, a_all), font=get_font(20, bold=True, sans=True), anchor='mm')
                d.text((sx + col_w_s // 2, hdr_y + 48), lbl, fill=(*INK_MUTED, a_all), font=get_font(10, bold=True, sans=True), anchor='mm')

            line_prog = ease_out(seg_t(t, 14.85, 15.40))
            for c in range(1, cols_g):
                d.line((c * cw_g, top_y, c * cw_g, top_y + int((H - top_y) * line_prog)), fill=(*LINE, a_all), width=1)
            for r in range(1, rows_g):
                d.line((0, top_y + r * ch_g, int(W * line_prog), top_y + r * ch_g), fill=(*LINE, a_all), width=1)

            like_times = {0: 17.65, 1: 18.25, 3: 18.85}
            ax_t = W * 0.36 if not portrait else W // 2
            ay_t = (H // 2 if not portrait else H * 0.38) - 20

            for idx in range(8):
                title, country, year, denom, _, rarity, r_score, pal = MOCK_STAMPS[idx]
                r_c, c_c = divmod(idx, cols_g)
                x0, y0 = c_c * cw_g, top_y + r_c * ch_g
                cx_cell, cy_cell = cell_centers[idx]
                cu = 1.0 if idx == 0 else spring(seg_t(t, 14.80 + idx * 0.30, 15.20 + idx * 0.30))
                if cu <= 0.02:
                    continue

                if idx < 3 and lift_u > 0.0:
                    slot = idx - 1
                    tx_l = ax_t + slot * 26 * sc_p
                    ty_l = ay_t + (0 if idx == 1 else 6 * sc_p)
                    lx = lerp(cx_cell, tx_l, lift_u)
                    ly = lerp(cy_cell, ty_l, lift_u)
                    lift_v = seg_vel(ease_in_out, t, 20.60, 21.15, 0.80)
                    paste_center(canvas, stamps_grid[idx], lx, ly, scale=lerp(1.0, (0.95 if idx == 1 else 0.88) * sc_p, lift_u), rot=lerp(0.0, slot * -6.0, lift_u), vx=(tx_l - cx_cell) * lift_v, vy=(ty_l - cy_cell) * lift_v)
                else:
                    d = ImageDraw.Draw(canvas)
                    d.text((x0 + 14, y0 + 14), f'{title} ({year})', fill=(*INK, int(215 * cu * grid_alpha)), font=get_font(12, bold=True, sans=True), anchor='lt')
                    r_col = RED if 'VERY' in rarity else (GREEN if rarity == 'RARE' else INK_MUTED)
                    d.text((x0 + cw_g - 14, y0 + 14), f'{rarity} · {r_score}', fill=(*r_col, int(220 * cu * grid_alpha)), font=get_font(10, bold=True, sans=True), anchor='rt')
                    paste_center(canvas, stamps_grid[idx], cx_cell, cy_cell, scale=cu, alpha=grid_alpha)
                    d = ImageDraw.Draw(canvas)
                    pal_wave = 1.0 + 0.35 * max(0.0, math.sin((t - 18.10) * 6.5 - idx * 0.4)) if 18.00 <= t <= 19.60 else 1.0
                    for dc, col_p in enumerate(pal):
                        dx_p, dy_p = x0 + 18 + dc * 13, y0 + ch_g - 28
                        dr_p = 4 * pal_wave
                        d.ellipse((dx_p - dr_p, dy_p - dr_p, dx_p + dr_p, dy_p + dr_p), fill=(*col_p, int(240 * cu * grid_alpha)), outline=(*LINE, a_all))
                    d.text((x0 + 14, y0 + ch_g - 13), country.title(), fill=(*INK, int(205 * cu * grid_alpha)), font=get_font(11, bold=True, sans=True), anchor='lt')
                    is_liked = idx in like_times and t >= like_times[idx]
                    hcol = (*RED, a_all) if is_liked else (*INK_MUTED, a_all)
                    pop_s = 1.28 if (is_liked and t < like_times[idx] + 0.25) else 1.0
                    draw_heart(d, x0 + cw_g - 22, y0 + ch_g - 24, 15 * pop_s, hcol, filled=is_liked)
                    d.text((x0 + cw_g - 22, y0 + ch_g - 10), '1' if is_liked else '0', fill=hcol, font=get_font(11, sans=True), anchor='mm')

            # Visual "even look-alikes" match arc (19.50 -> 20.60s) cleanly arcing between Kyoto & Paris stamps
            if 19.45 <= t < 20.75:
                d = ImageDraw.Draw(canvas)
                lk_u = ease_in_out(seg_t(t, 19.45, 20.15)) * (1.0 - ease_in_out(seg_t(t, 20.40, 20.75)))
                c_a = (cell_centers[0][0], cell_centers[0][1] - 48)
                c_b = (cell_centers[1][0], cell_centers[1][1] - 48)
                a_lk = int(220 * lk_u * grid_alpha)
                steps_arc = int(24 * lk_u)
                pts_arc = []
                for sa in range(steps_arc + 1):
                    u_a = sa / 24.0
                    arc_y = lerp(c_a[1], c_b[1], u_a) - 38.0 * math.sin(u_a * math.pi)
                    pts_arc.append((lerp(c_a[0], c_b[0], u_a), arc_y))
                if len(pts_arc) >= 2:
                    d.line(pts_arc, fill=(*GREEN, a_lk), width=2)
                    mx_l, my_l = pts_arc[len(pts_arc) // 2]
                    d.rounded_rectangle((mx_l - 48, my_l - 11, mx_l + 48, my_l + 11), radius=11, fill=(*WHITE, a_lk), outline=(*GREEN, a_lk), width=1)
                    d.text((mx_l, my_l), 'LOOK-ALIKE', fill=(*GREEN, a_lk), font=get_font(9, bold=True, sans=True), anchor='mm')

        # ---------- ACT 6 (21.15 -> 26.55s): VO "Archive & Explore Outdoors Map" ----------
        elif t < 26.55:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.45, t=t)

            if t < 22.95:
                lt = seg_t(t, 21.15, 22.80)
                exp_u = ease_in_out(seg_t(t, 22.45, 22.95))
                fan = ease_in_out(seg_t(lt, 0.04, 0.26))
                if lt > 0.34:
                    fan = 1.0 - ease_in_out(seg_t(lt, 0.34, 0.48))

                buckets = ['ARCHIVE', 'EXPLORE', 'WORLD MAP']
                ax = W * 0.36 if not portrait else W // 2
                ay = H // 2 if not portrait else H * 0.39
                active_idx = 0 if lt < 0.48 else (1 if lt < 0.70 else 2)
                drop_prog = seg_t(lt, 0.28 + active_idx * 0.20, 0.46 + active_idx * 0.20)
                pulse = math.sin(drop_prog * math.pi) if 0 < drop_prog < 1 else 0.0

                bw, bh = int(lerp(240 * sc_p, mw, exp_u)), int(lerp(56 * sc_p, mh, exp_u))
                target_by = H // 2 if not portrait else H * 0.41
                by_c = int(lerp(ay + 150 * sc_p, target_by, exp_u))
                exp_v = seg_vel(ease_in_out, t, 22.45, 22.95, 0.75)
                bx0, by0 = ax - bw // 2, by_c - bh // 2
                if exp_u > 0.05:
                    paste_center(canvas, map_base, ax, by_c, scale=0.35 + 0.65 * exp_u, alpha=exp_u, vy=(target_by - (ay + 150 * sc_p)) * exp_v)
                d = ImageDraw.Draw(canvas)
                if exp_u < 0.85:
                    b_col = INK if pulse > 0.3 else LINE
                    d.rectangle((bx0 - pulse * 4, by0 - pulse * 2, bx0 + bw + pulse * 4, by0 + bh + pulse * 2), fill=(*WHITE, int(255 * (1 - exp_u))), outline=(*b_col, int(255 * (1 - exp_u))), width=2)
                    d.text((ax, by_c), buckets[active_idx], fill=(*INK, int(255 * (1 - exp_u))), font=get_font(int(13 * sc_p), bold=True, sans=True), anchor='mm')

                def _drop_xy(i_f_arg, lt_arg):
                    f_arg = ease_in_out(seg_t(lt_arg, 0.04, 0.26))
                    if lt_arg > 0.34:
                        f_arg = 1.0 - ease_in_out(seg_t(lt_arg, 0.34, 0.48))
                    dp_arg = ease_in_out(seg_t(lt_arg, 0.28 + i_f_arg * 0.20, 0.45 + i_f_arg * 0.20))
                    sl_arg = i_f_arg - 1
                    fdx_a = 0.0 if i_f_arg == 1 else sl_arg * (26.0 + 78.0 * f_arg) * sc_p
                    fdy_a = (-18.0 * f_arg * sc_p) if i_f_arg == 1 else (6.0 + 14.0 * f_arg) * sc_p
                    fang_a = 0.0 if i_f_arg == 1 else sl_arg * (-6.0 - 12.0 * f_arg)
                    return ax + lerp(fdx_a, 0.0, dp_arg), ay - 20.0 + lerp(fdy_a, 150.0 * sc_p, dp_arg), fang_a, dp_arg

                dt_lt = 0.5 / FPS
                for i_f in range(3):
                    px_f, py_f, fang, dp = _drop_xy(i_f, lt)
                    px_m, py_m, _, _ = _drop_xy(i_f, seg_t(t - dt_lt, 21.15, 22.80))
                    px_p, py_p, _, _ = _drop_xy(i_f, seg_t(t + dt_lt, 21.15, 22.80))
                    al = max(0.0, (1.0 - dp * 1.15) * (1 - exp_u))
                    paste_center(canvas, stamps_grid[i_f], px_f, py_f, scale=lerp(0.95 if i_f == 1 else 0.88, 0.36, dp) * sc_p, rot=fang, alpha=al, vx=(px_p - px_m) * 0.78, vy=(py_p - py_m) * 0.78)

                d = ImageDraw.Draw(canvas)
                tx = W * 0.68 if not portrait else W // 2
                ty = H // 2 if not portrait else H * 0.68
                a_tx = int(255 * (1.0 - exp_u))
                d.text((tx, ty - 14 - int(14 * exp_u)), 'Pin memories.', fill=(*INK, a_tx), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                d.text((tx, ty + (24 if portrait else 20) - int(14 * exp_u)), 'ARCHIVE · WORLD MAP', fill=(*GREEN, a_tx), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')
            else:
                mt = seg_t(t, 22.95, 25.95)
                scat_u = ease_in_out(seg_t(t, 25.85, 26.55))
                bg_wall_a = ease_in_out(seg_t(t, 25.95, 26.55))
                mx = W * 0.36 if not portrait else W // 2
                my = H // 2 if not portrait else H * 0.41

                n_cols_w = 4 if not portrait else 3
                col_w_w = W // n_cols_w
                cell_h_w = 204 if not portrait else 220

                def _scroll_val(time_s):
                    if time_s <= 26.15:
                        return 0.0
                    u_w = seg_t(time_s, 26.15, 31.50)
                    return (u_w ** 1.65) * 1.45

                if bg_wall_a > 0.01:
                    d_w = ImageDraw.Draw(canvas)
                    sv_now = _scroll_val(t)
                    sv_dt = _scroll_val(t + 0.5 / FPS) - _scroll_val(t - 0.5 / FPS)
                    for c in range(n_cols_w):
                        x0 = c * col_w_w
                        if c < n_cols_w - 1:
                            d_w.line((x0 + col_w_w, 0, x0 + col_w_w, H), fill=(*LINE, int(255 * bg_wall_a)), width=1)
                        col_items = [idx for idx in range(c, 20, n_cols_w)]
                        loop_h = len(col_items) * cell_h_w
                        offset = (sv_now * loop_h) % loop_h
                        vy_col = (-1 if (c % 2 == 0) else 1) * sv_dt * loop_h * 0.80
                        dy_base = -offset if (c % 2 == 0) else -(loop_h - offset)
                        for r, item_idx in enumerate(col_items * 3):
                            cy_w = dy_base + r * cell_h_w + cell_h_w // 2
                            if -cell_h_w < cy_w < H + cell_h_w:
                                d_w.line((x0, cy_w + cell_h_w // 2, x0 + col_w_w, cy_w + cell_h_w // 2), fill=(*LINE, int(255 * bg_wall_a)), width=1)
                                if item_idx >= 5:
                                    paste_center(canvas, stamps_col[item_idx], x0 + col_w_w // 2, cy_w, scale=lerp(0.84, 1.0, bg_wall_a), alpha=bg_wall_a, vy=vy_col)
                                    d_w = ImageDraw.Draw(canvas)

                if scat_u < 0.99:
                    paste_center(canvas, map_base, mx, my, scale=1.0 + 0.16 * scat_u, alpha=1.0 - scat_u)
                d = ImageDraw.Draw(canvas)

                route_u = ease_in_out(seg_t(mt, 0.04, 0.84))
                steps = int(route_u * 85)
                mx0, my0 = mx - mw // 2, my - mh // 2
                a_map = int(255 * (1.0 - scat_u))
                if a_map > 2:
                    for s in range(0, steps, 2):
                        p0, p1 = eval_sloop(s / 85.0), eval_sloop(min(1.0, (s + 1) / 85.0))
                        d.line((mx0 + p0[0] * mw, my0 + p0[1] * mh, mx0 + p1[0] * mw, my0 + p1[1] * mh), fill=(*INK, a_map), width=3)
                    if steps > 0:
                        hd = eval_sloop(route_u)
                        d.ellipse((mx0 + hd[0] * mw - 5, my0 + hd[1] * mh - 5, mx0 + hd[0] * mw + 5, my0 + hd[1] * mh + 5), fill=(*INK, a_map))

                pin_to_col_sc = stamps_pin[0].width / stamps_col[0].width
                dt_half = 0.5 / FPS
                for fx, fy, th, s_idx in [(0.22, 0.28, 0.08, 0), (0.74, 0.24, 0.25, 1), (0.26, 0.54, 0.42, 4), (0.76, 0.68, 0.59, 2), (0.42, 0.80, 0.76, 3)]:
                    px, py = mx0 + fx * mw, my0 + fy * mh
                    if a_map > 2:
                        d.ellipse((px - 5, py - 5, px + 5, py + 5), fill=(*PAPER, a_map), outline=(*INK, a_map), width=2)
                    pop = spring(seg_t(mt, th, th + 0.14))
                    if pop > 0.02:
                        c_pin = s_idx % n_cols_w
                        row_pin = s_idx // n_cols_w
                        lh_pin = len(range(c_pin, 20, n_cols_w)) * cell_h_w
                        def _pin_xy(t_q):
                            u_q = ease_in_out(seg_t(t_q, 25.85, 26.55))
                            off_q = (_scroll_val(t_q) * lh_pin) % lh_pin
                            dy_q = -off_q if (c_pin % 2 == 0) else off_q
                            dx_d = c_pin * col_w_w + col_w_w // 2
                            dy_d = row_pin * cell_h_w + cell_h_w // 2 + dy_q
                            return lerp(px, dx_d, u_q), lerp(py - 48, dy_d, u_q)
                        tx_p, ty_p = _pin_xy(t)
                        xm_p, ym_p = _pin_xy(t - dt_half)
                        xp_p, yp_p = _pin_xy(t + dt_half)
                        paste_center(canvas, stamps_col[s_idx], tx_p, ty_p, scale=pop * lerp(pin_to_col_sc, 1.0, scat_u), vx=(xp_p - xm_p) * 0.80, vy=(yp_p - ym_p) * 0.80)
                        d = ImageDraw.Draw(canvas)

                if a_map > 2:
                    tx = W * 0.74 if not portrait else W // 2
                    ty = H // 2 if not portrait else H * 0.72
                    y_sl6 = int(-16 * scat_u)
                    d.text((tx, ty - 16 + y_sl6), 'Explore outdoors.', fill=(*INK, a_map), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                    d.text((tx, ty + (24 if portrait else 20) + y_sl6), 'TREASURES BY COLLECTORS', fill=(*GREEN, a_map), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

                if t >= 26.35:
                    fb_u = ease_out(seg_t(t, 26.35, 26.85))
                    fb = feather_band.copy()
                    r, g, b, fa = fb.split()
                    fb = Image.merge('RGBA', (r, g, b, fa.point(lambda v: int(v * fb_u))))
                    canvas.paste(fb, (0, (H - band_h) // 2), fb)
                    d = ImageDraw.Draw(canvas)
                    a_fb = int(255 * fb_u)
                    d.text((W // 2, H // 2 - 16), 'Collect the world.', fill=(*INK, a_fb), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                    d.text((W // 2, H // 2 + 24), 'STOP SCROLLING HIGHLIGHT REELS', fill=(*GREEN, a_fb), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

        # ---------- ACT 7 (26.55 -> 31.50s): VO "Counter-Scrolling 20-Stamp Passport Wall" ----------
        elif t < 31.50:
            canvas = make_paper_canvas(W, H)
            d = ImageDraw.Draw(canvas)
            n_cols = 4 if not portrait else 3
            col_w = W // n_cols
            cell_h = 204 if not portrait else 220
            part_u = ease_in_out(seg_t(t, 30.95, 31.50))
            part_v = seg_vel(ease_in_out, t, 30.95, 31.50, 0.80)
            scroll_raw = lambda t_q: 0.0 if t_q <= 26.15 else (seg_t(t_q, 26.15, 31.50) ** 1.65) * 1.45
            scroll_u = scroll_raw(t)
            d_scroll = scroll_raw(t + 0.5 / FPS) - scroll_raw(t - 0.5 / FPS)
            for c in range(n_cols):
                dir_x = -1 if c < n_cols / 2 else 1
                drift_x = dir_x * int(W * 0.25 * part_u)
                vx_col = dir_x * W * 0.25 * part_v
                x0 = c * col_w + drift_x
                a_c = 1.0 - part_u
                if c < n_cols - 1:
                    d.line((x0 + col_w, 0, x0 + col_w, H), fill=(*LINE, int(255 * a_c)), width=1)
                col_items = [stamps_col[idx] for idx in range(c, 20, n_cols)]
                loop_h = len(col_items) * cell_h
                offset = (scroll_u * loop_h) % loop_h
                vy_col = (-1 if (c % 2 == 0) else 1) * d_scroll * loop_h * 0.80
                dy_base = -offset if (c % 2 == 0) else -(loop_h - offset)
                for r, st_im in enumerate(col_items * 3):
                    cy = dy_base + r * cell_h + cell_h // 2
                    if -cell_h < cy < H + cell_h:
                        d.line((x0, cy + cell_h // 2, x0 + col_w, cy + cell_h // 2), fill=(*LINE, int(255 * a_c)), width=1)
                        paste_center(canvas, st_im, x0 + col_w // 2, cy, alpha=a_c, vx=vx_col, vy=vy_col)
                        d = ImageDraw.Draw(canvas)

            if part_u < 0.95:
                fb = feather_band.copy()
                fb_in = ease_out(seg_t(t, 26.35, 26.85))
                if part_u > 0.05 or fb_in < 0.99:
                    r, g, b, fa = fb.split()
                    fb = Image.merge('RGBA', (r, g, b, fa.point(lambda v: int(v * fb_in * (1 - part_u)))))
                canvas.paste(fb, (0, (H - band_h) // 2), fb)
                d = ImageDraw.Draw(canvas)
                a_fb = int(255 * fb_in * (1 - part_u))
                d.text((W // 2, H // 2 - 16), 'Collect the world.', fill=(*INK, a_fb), font=get_font(title_fsz, bold=True, italic=True), anchor='mm')
                d.text((W // 2, H // 2 + 24), 'STOP SCROLLING HIGHLIGHT REELS', fill=(*GREEN, a_fb), font=get_font(sub_fsz, bold=True, sans=True), anchor='mm')

        # ---------- ACT 8 (31.50 -> 36.00s): VO "Finale CTA" -> Clean Black Screen Fade ----------
        else:
            canvas = make_paper_canvas(W, H)
            draw_bg_grid(canvas, W, H, alpha=0.42, t=t)

            anim_u = clamp((t - 31.50) / 1.40)
            logo_cy_8 = H // 2 - (125 if portrait else 110)
            draw_splash_logo(canvas, W // 2, logo_cy_8, logo_end_w, anim_val=anim_u, alpha=1.0)

            d = ImageDraw.Draw(canvas)
            a_end = int(255 * ease_out(seg_t(t, 31.65, 32.15)))
            y_brand = H // 2 + (118 if portrait else 84)
            y_sub8 = H // 2 + (168 if portrait else 126)
            y_btn8 = H // 2 + (228 if portrait else 184)
            bw8, bh8 = (116, 26) if portrait else (96, 22)
            d.text((W // 2, y_brand), 'Sefer', fill=(*INK, a_end), font=get_font(50 if portrait else 40, bold=True, italic=True), anchor='mm')
            a_sub = int(255 * ease_out(seg_t(t, 32.80, 33.40)))
            d.text((W // 2, y_sub8), 'COLLECT THE ORDINARY', fill=(*INK_MUTED, a_sub), font=get_font(15 if portrait else 13, bold=True, sans=True), anchor='mm')
            btn_u = ease_out(seg_t(t, 33.40, 33.90))
            if btn_u > 0.05:
                d.rounded_rectangle((W // 2 - bw8, y_btn8 - bh8, W // 2 + bw8, y_btn8 + bh8), radius=bh8, fill=(*INK, int(255 * btn_u)))
                d.text((W // 2, y_btn8), 'Get Sefer', fill=(255, 255, 255, int(255 * btn_u)), font=get_font(18 if portrait else 16, bold=True, sans=True), anchor='mm')
                if t > 33.85:
                    cu_c = ease_in_out(seg_t(t, 33.85, 34.42))
                    cv_c = seg_vel(ease_in_out, t, 33.85, 34.42, 0.72)
                    draw_cursor(canvas, lerp(W * 0.60, W // 2 + 46, cu_c), lerp(H * 0.85, y_btn8 + 10, cu_c), scale=sc_p, click_p=seg_t(t, 34.45, 34.98), vx=(W // 2 + 46 - W * 0.60) * cv_c, vy=(y_btn8 + 10 - H * 0.85) * cv_c)

            black_u = ease_in_out(seg_t(t, 35.05, 35.78))
            if black_u > 0.005:
                canvas = Image.alpha_composite(canvas, Image.new('RGBA', (W, H), (0, 0, 0, int(255 * black_u))))

        proc.stdin.write(canvas.convert('RGB').tobytes())
        if fi % 200 == 0:
            print(f'  [{aspect}] frame {fi}/{TOTAL_FRAMES} ({t:.1f}s)', flush=True)

    proc.stdin.close()
    ret = proc.wait()
    if ret != 0:
        print('FFmpeg video-only encode error code:', ret)
        sys.exit(ret)
    print(f'Rendered separate video-only: {out_video_only} ({W}x{H}, {TOTAL_FRAMES} frames @ {FPS}fps)')

    # Step 2: Lossless video copy + separate master audio mux -> combined MP4
    mux_cmd = [
        ff, '-y',
        '-i', out_video_only,
        '-i', audio_path,
        '-c:v', 'copy',
        '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-ac', '2',
        '-movflags', '+faststart', '-shortest',
        out_mp4,
    ]
    subprocess.run(mux_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(f'Muxed combined film: {out_mp4} (video={out_video_only} + audio={audio_path})')


if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else 'both'
    if mode in ('16x9', 'both'):
        render_film('16x9', 'd:/sefer/sefer_film_16x9.mp4')
    if mode in ('9x16', 'both'):
        render_film('9x16', 'd:/sefer/sefer_film_9x16.mp4')
