#!/usr/bin/env python3
"""하우스 트럼프 카드·봉투·밀랍 도장·테이블·마도서 재질을 굽는다(메인화면 카드깡·바인더용).
그림 파일 = 원화(assets/processed/units) + 모양(tools/card_shapes.json, SVG) + 글꼴. 난수는 시드 고정.

결과: assets/processed/cards/
  <이름>.png      바탕색(RGBA)
  <이름>_m.png    재질: R 금속(금박), G 거칠기, B 홀로(무지개 포일), A 빛남
  <이름>_n.png    노멀맵(OpenGL, Godot 기본)
카드 표는 data/cards.json. 3D 셰이더(src/meta/shaders/foil.gdshader)가 이 세 장을 읽어
금박에 빛이 흐르고, 오목·볼록이 조명에 드러나게 그린다.
"""
import io, json, math, os, sys
import numpy as np
import cv2
import cairosvg
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/cards")
UNITS = os.path.join(ROOT, "assets/processed/units")
PROPS = os.path.join(ROOT, "assets/processed/props")
FONT = os.path.join(ROOT, "assets/fonts")
SHAPES = json.load(open(os.path.join(ROOT, "tools/card_shapes.json"), encoding="utf-8"))
CARDS = json.load(open(os.path.join(ROOT, "data/cards.json"), encoding="utf-8"))
BAL = json.load(open(os.path.join(ROOT, "data/balance.json"), encoding="utf-8"))
STR = json.load(open(os.path.join(ROOT, "data/strings.json"), encoding="utf-8"))
UNLOCKS = json.load(open(os.path.join(ROOT, "data/unlocks.json"), encoding="utf-8"))


def tr(key, **kw):
    """strings.json 문구({이름} 채우기). 게임 안(Data.t)과 같은 문구를 카드에 굽는다."""
    out = STR.get(key, key)
    for k, v in kw.items():
        out = out.replace("{" + k + "}", str(v))
    return out


def demon_recipe(key):
    """72악마 카드 설명 = balance.json 조합식(재료 2 + 정수). 카드 글과 게임 규칙이 다시 어긋나지 않게 자동으로 만든다."""
    d = BAL["demons"]["types"].get(key)
    if not d:
        return ""
    names = ["상급 아무나" if m.startswith("*") else STR.get(f"unit.{m}.name", m) for m in d["mats"]]
    return f"{names[0]} + {names[1]} + 정수 {d['essence']}"


def unlock_of(key):
    for u in UNLOCKS["unlocks"]:
        if key in u["cards"]:
            return u
    return None


def unlock_text(u):
    """MetaSave.unlock_text와 같은 규칙."""
    w = u.get("when", {})
    if "card" in w:
        return tr("unlock.when.card", name=CARDS[w["card"]]["n"])
    if "made" in w:
        return tr("unlock.when.made", name=STR.get(f"unit.{w['made']}.name", w["made"]))
    if "madeTier" in w:
        return tr("unlock.when.madeTier", tier=STR.get(f"tier.{w['madeTier']}", ""))
    need = int(w.get("need", 0))
    if w.get("stat") == "floors":
        return tr("unlock.when.boss", act=need // 10, n=need) if need % 10 == 0 else tr("unlock.when.floors", n=need)
    if w.get("stat") == "demons":
        return tr("unlock.when.demon1") if need <= 1 else tr("unlock.when.demons", n=need)
    return ""


for _k, _d in CARDS.items():
    if _d["r"] == 4 and _d["s"] == "spade":
        _d["x"] = demon_recipe(_k) or _d["x"]
ART_FILE = {  # 카드 표의 a(그림 이름) → 원화 파일
    "ember_lamb": "ember_lamb", "bat_vampire": "bat_vampire", "bat_lord": "bat_lord",
    "sheep_flame": "sheep_flame", "sheep_inferno": "sheep_inferno",
}
W, H = 512, 716
rng = np.random.default_rng(72)

GOLD = np.array([1.0, 0.77, 0.36], np.float32)
GOLD_PALE = np.array([1.0, 0.9, 0.62], np.float32)
INK = np.array([0.05, 0.035, 0.03], np.float32)
IVORY = np.array([0.91, 0.87, 0.80], np.float32)
MUTE = np.array([0.66, 0.58, 0.44], np.float32)


# ---------------------------------------------------------------- 그리기 도구
def font(name, size, weight=None):
    f = ImageFont.truetype(os.path.join(FONT, name), size)
    if weight:
        f.set_variation_by_axes([weight])
    return f


F_ROMAN = lambda s: font("Cinzel.ttf", s, 700)
F_ROMAN_R = lambda s: font("Cinzel.ttf", s, 500)
F_DECO = lambda s: ImageFont.truetype(os.path.join(ROOT, "tools/fonts/CinzelDecorative-Bold.ttf"), s)  # 굽기 전용(게임에는 안 들어감)
F_SERIF = lambda s: font("Hahmlet-ExtraBold.ttf", s)       # 한글 제목(함렛)
F_SANS = lambda s: font("Pretendard-Regular.ttf", s)       # 본문(프리텐다드)
F_SANS_B = lambda s: font("Pretendard-SemiBold.ttf", s)
F_GOTH = lambda s: font("PirataOne-Regular.ttf", s)        # 카드 영문 낱말(블랙레터). 로마 숫자는 Cinzel 그대로


def text_mask(txt, f, w=W, h=H, xy=(0, 0), anchor="la", spacing=0):
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    if spacing:
        x, y = xy
        tot = sum(d.textlength(c, font=f) for c in txt) + spacing * (len(txt) - 1)
        if anchor[0] == "m":
            x -= tot / 2
        for c in txt:
            d.text((x, y), c, font=f, fill=255, anchor="l" + anchor[1])
            x += d.textlength(c, font=f) + spacing
    else:
        d.text(xy, txt, font=f, fill=255, anchor=anchor)
    return np.asarray(im, np.float32) / 255.0


def wrap(txt, f, maxw):
    d = ImageDraw.Draw(Image.new("L", (4, 4)))
    lines, cur = [], ""
    for word in txt.split(" "):
        t = (cur + " " + word).strip()
        if d.textlength(t, font=f) <= maxw or not cur:
            cur = t
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    out = []
    for ln in lines:  # 한 낱말이 너무 길면 글자 단위로 자름
        while d.textlength(ln, font=f) > maxw:
            k = len(ln)
            while k > 1 and d.textlength(ln[:k], font=f) > maxw:
                k -= 1
            out.append(ln[:k])
            ln = ln[k:]
        out.append(ln)
    return out


def svg_mask(inner, viewbox, size, stroke=None):
    """SVG 조각 → 흰 마스크(size=(w,h))."""
    sw = f' stroke-width="{stroke}"' if stroke else ""
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
           f'viewBox="{viewbox}" width="{size[0]}" height="{size[1]}" color="#fff">'
           f'<g fill="#fff" stroke="#fff"{sw}>{inner}</g></svg>')
    png = cairosvg.svg2png(bytestring=svg.encode())
    a = np.asarray(Image.open(io.BytesIO(png)).convert("RGBA"), np.float32)[..., 3] / 255.0
    return a


def symbol(name, size, stroke=None):
    s = SHAPES["symbols"][name]
    body = s["body"]
    if stroke:
        body = body.replace('stroke-width="2"', f'stroke-width="{stroke}"').replace('stroke-width="1.4"', f'stroke-width="{stroke}"')
    return svg_mask(body, s["viewBox"], size)


def icon(name, size, stroke=5.0):
    body = SHAPES["icons"][name]
    return svg_mask(f'<g fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="{stroke}">{body}</g>', "0 0 100 100", size)


def place(mask, w, h, x, y):
    """작은 마스크를 (x,y) 왼쪽 위에 놓은 큰 마스크."""
    out = np.zeros((h, w), np.float32)
    mh, mw = mask.shape
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(w, x + mw), min(h, y + mh)
    if x1 > x0 and y1 > y0:
        out[y0:y1, x0:x1] = mask[y0 - y:y1 - y, x0 - x:x1 - x]
    return out


def rrect(w, h, x0, y0, x1, y1, r, width=None):
    im = Image.new("L", (w * 2, h * 2), 0)
    d = ImageDraw.Draw(im)
    if width:
        d.rounded_rectangle([x0 * 2, y0 * 2, x1 * 2, y1 * 2], r * 2, outline=255, width=int(round(width * 2)))
    else:
        d.rounded_rectangle([x0 * 2, y0 * 2, x1 * 2, y1 * 2], r * 2, fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255.0


def arch(w, h, x0, y0, x1, y1, width=None):
    """위가 둥근 창(아치)."""
    im = Image.new("L", (w * 2, h * 2), 0)
    d = ImageDraw.Draw(im)
    r = (x1 - x0) / 2
    box = [x0 * 2, y0 * 2, x1 * 2, (y0 + 2 * r) * 2]
    if width:
        lw = int(round(width * 2))
        d.arc(box, 180, 360, fill=255, width=lw)
        d.line([x0 * 2 + lw / 2, (y0 + r) * 2, x0 * 2 + lw / 2, y1 * 2], fill=255, width=lw)
        d.line([x1 * 2 - lw / 2, (y0 + r) * 2, x1 * 2 - lw / 2, y1 * 2], fill=255, width=lw)
        d.line([x0 * 2, y1 * 2 - lw / 2, x1 * 2, y1 * 2 - lw / 2], fill=255, width=lw)
    else:
        d.pieslice(box, 180, 360, fill=255)
        d.rectangle([x0 * 2, (y0 + r) * 2, x1 * 2, y1 * 2], fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255.0


def blur(a, s):
    return cv2.GaussianBlur(a, (0, 0), s) if s > 0 else a


def noise(w, h, cell, seed, octaves=3):
    r = np.random.default_rng(seed)
    acc = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = max(1, cell // (2 ** o))
        g = r.random((h // c + 2, w // c + 2)).astype(np.float32)
        acc += cv2.resize(g, (w, h), interpolation=cv2.INTER_CUBIC)[:h, :w] * amp
        tot += amp
        amp *= 0.5
    return acc / tot


class Mat:
    """한 장의 재질: 바탕색·금속·거칠기·높이·홀로·빛남."""

    def __init__(self, w, h, base=(0.05, 0.04, 0.035), rough=0.6):
        self.w, self.h = w, h
        self.alb = np.zeros((h, w, 3), np.float32) + np.array(base, np.float32)
        self.metal = np.zeros((h, w), np.float32)
        self.rough = np.full((h, w), rough, np.float32)
        self.height = np.zeros((h, w), np.float32)
        self.holo = np.zeros((h, w), np.float32)
        self.emit = np.zeros((h, w), np.float32)
        self.alpha = np.ones((h, w), np.float32)

    def paint(self, m, color=None, metal=None, rough=None, height=None, holo=None, emit=None):
        m = np.clip(m, 0, 1)
        if color is not None:
            c = np.asarray(color, np.float32)
            if c.ndim == 1:
                c = c[None, None, :]
            self.alb = self.alb * (1 - m[..., None]) + c * m[..., None]
        if metal is not None:
            self.metal = self.metal * (1 - m) + metal * m
        if rough is not None:
            self.rough = self.rough * (1 - m) + rough * m
        if height is not None:
            self.height += m * height
        if holo is not None:
            self.holo = np.maximum(self.holo, m * holo)
        if emit is not None:
            self.emit = np.maximum(self.emit, m * emit)

    def gold(self, m, emboss=0.55, pale=False, holo=0.0, soft=1.2):
        """금박 한 겹: 결 있는 금색 + 살짝 볼록."""
        g = GOLD_PALE if pale else GOLD
        grain = noise(self.w, self.h, 6, int(m.sum()) % 997, 2)
        col = g[None, None, :] * (0.86 + 0.22 * grain[..., None])
        self.paint(m, color=col, metal=1.0, rough=0.22 + 0.12 * grain, holo=holo)
        self.height += blur(m, soft) * emboss

    def engrave(self, m, depth=0.4, color=INK, rough=0.7):
        self.paint(m, color=color, metal=0.0, rough=rough)
        self.height -= blur(m, 0.8) * depth

    def save(self, name, strength=6.0):
        os.makedirs(OUT, exist_ok=True)
        rgba = np.dstack([np.clip(self.alb, 0, 1), self.alpha])
        Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
        m = np.dstack([self.metal, self.rough, self.holo, self.emit])
        Image.fromarray((np.clip(m, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + "_m.png"))
        h = blur(self.height, 0.7)
        dx = cv2.Sobel(h, cv2.CV_32F, 1, 0, ksize=3) / 8.0
        dy = cv2.Sobel(h, cv2.CV_32F, 0, 1, ksize=3) / 8.0
        nx, ny, nz = -dx * strength, dy * strength, np.ones_like(h)
        ln = np.sqrt(nx * nx + ny * ny + nz * nz)
        n = np.dstack([nx / ln, ny / ln, nz / ln]) * 0.5 + 0.5
        Image.fromarray((n * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_n.png"))


def guilloche(w, h, pitch=11.0, amp=7.0, wav=46.0, seed=0):
    """지폐 같은 물결 선 무늬(가는 선 마스크)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v1 = (yy + amp * np.sin(xx / wav * 2 * np.pi + seed)) / pitch
    v2 = (yy - amp * np.sin(xx / wav * 2 * np.pi + 1.7 + seed)) / pitch
    l1 = 1 - np.clip(np.abs(v1 - np.round(v1)) * pitch / 0.75, 0, 1)
    l2 = 1 - np.clip(np.abs(v2 - np.round(v2)) * pitch / 0.75, 0, 1)
    return np.maximum(l1, l2)


def lacquer(mat, seed):
    """검은 옻칠 바탕: 아주 옅은 결 + 물결 선 무늬(빛을 받으면만 보이게)."""
    n = noise(mat.w, mat.h, 64, seed, 3)
    mat.alb[:] = np.array([0.045, 0.034, 0.03])[None, None, :] * (0.85 + 0.3 * n[..., None])
    mat.rough[:] = 0.42 + 0.12 * n
    g = guilloche(mat.w, mat.h, seed=seed)
    mat.paint(g * 0.55, color=GOLD * 0.32, metal=0.85, rough=0.35)
    mat.height += g * 0.12


# ---------------------------------------------------------------- 카드
ROMAN = {1: "I", 2: "II", 3: "III", 4: "IV"}
GEM = {2: np.array([0.62, 0.12, 0.10]), 3: np.array([0.5, 0.16, 0.48])}
WIN_BG = {1: ((0.17, 0.09, 0.075), (0.05, 0.03, 0.028)), 2: ((0.24, 0.08, 0.07), (0.06, 0.025, 0.025)),
          3: ((0.26, 0.10, 0.30), (0.06, 0.025, 0.07)), 4: ((0.03, 0.025, 0.02), (0.01, 0.01, 0.01))}


def load_art(a):
    f = os.path.join(UNITS, ART_FILE.get(a, a) + ".png")
    if not os.path.exists(f):
        f = os.path.join(PROPS, a + ".png")
    if not os.path.exists(f):
        return None
    im = Image.open(f).convert("RGBA")
    bb = im.getbbox()
    return im.crop(bb) if bb else im


def radial(w, h, cx, cy, r, c0, c1):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = np.clip(np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / r, 0, 1)[..., None]
    return np.asarray(c0, np.float32) * (1 - t) + np.asarray(c1, np.float32) * t


def gem(mat, cx, cy, s, col):
    d = svg_mask('<path d="M50 4L96 50 50 96 4 50z"/>', "0 0 100 100", (s, s))
    m = place(d, W, H, cx - s // 2, cy - s // 2)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dist = np.clip((np.abs(xx - cx) + np.abs(yy - cy)) / (s / 2), 0, 1)
    shade = (1.0 - 0.55 * dist)[..., None]
    mat.paint(m, color=col[None, None, :] * shade * 1.3, metal=0.0, rough=0.08, emit=0.35)
    mat.height += m * (1 - dist) * 1.2
    ring = place(svg_mask('<path d="M50 4L96 50 50 96 4 50z" fill="none" stroke-width="7"/>', "0 0 100 100", (s, s)), W, H, cx - s // 2, cy - s // 2)
    mat.gold(ring, 0.5)


def index(mat, r, suit, ink=False):
    """왼쪽 위·오른쪽 아래 등급 숫자와 문양."""
    num = ROMAN[r]
    f = F_ROMAN(46 if r == 3 else 52)
    tm = text_mask(num, f, xy=(70, 36), anchor="ma")
    sm = place(symbol("s-" + suit, (34, 34)), W, H, 70 - 17, 98)
    m = np.maximum(tm, sm)
    m2 = np.rot90(np.rot90(tm)) * 1.0
    sm2 = place(symbol("s-" + suit, (34, 34)), W, H, W - 70 - 17, H - 98 - 34)
    both = np.maximum(m, np.maximum(m2, sm2))
    if ink:
        mat.engrave(both, 0.5)
    else:
        mat.gold(both, 0.7, pale=(r == 3), holo=0.6 if r == 3 else 0.0)


def corners(mat, r, ink=False):
    s = 92 if r == 3 else 74
    o = symbol("orn", (s, s), stroke=2.2 if r == 3 else 1.8)
    tr = np.fliplr(o)
    bl = np.flipud(o)
    m = place(tr, W, H, W - 16 - s, 16) + place(bl, W, H, 16, H - 16 - s)
    if ink:
        mat.engrave(m, 0.3)
    else:
        mat.gold(m, 0.6, holo=0.8 if r == 3 else 0.0)


def card(key, d):
    r, suit = int(d["r"]), d["s"]
    mat = Mat(W, H)
    lacquer(mat, hash(key) % 1000)
    R = 28
    outer = rrect(W, H, 0, 0, W - 1, H - 1, R)
    mat.alpha = outer
    if r == 4:  # 금 바탕 반전: 판 전체가 금, 무늬는 새겨 넣음
        n = noise(W, H, 40, 7, 3)
        mat.paint(outer, color=GOLD[None, None, :] * (0.9 + 0.18 * n[..., None]), metal=1.0, rough=0.2 + 0.1 * n)
        g = guilloche(W, H, pitch=9, amp=5, wav=38, seed=2)
        mat.engrave(g * 0.55 * rrect(W, H, 26, 26, W - 27, H - 27, 20), 0.18, color=GOLD * 0.55, rough=0.45)
    # 테두리
    if r == 1:
        mat.gold(rrect(W, H, 20, 20, W - 21, H - 21, 20, width=2.6), 0.6)
    elif r == 2:
        mat.gold(rrect(W, H, 18, 18, W - 19, H - 19, 22, width=3.6), 0.7)
        mat.gold(rrect(W, H, 29, 29, W - 30, H - 30, 16, width=1.6), 0.5)
    elif r == 3:
        mat.gold(rrect(W, H, 14, 14, W - 15, H - 15, 24, width=9), 0.9, holo=0.9)
        mat.gold(rrect(W, H, 31, 31, W - 32, H - 32, 14, width=2.2), 0.5, pale=True, holo=0.6)
    else:
        mat.engrave(rrect(W, H, 16, 16, W - 17, H - 17, 22, width=3.2), 0.6)
        mat.engrave(rrect(W, H, 27, 27, W - 28, H - 28, 16, width=1.4), 0.4)
    if r >= 2:
        corners(mat, r, ink=(r == 4))
    # 그림 창
    x0, y0, x1, y1 = 76, 90, W - 76, 448
    win = arch(W, H, x0, y0, x1, y1)
    c0, c1 = WIN_BG[r]
    bg = radial(W, H, W / 2, 250, 260, c0, c1)
    mat.paint(win, color=bg, metal=0.0, rough=0.75)
    mat.height -= blur(win, 2.0) * 0.5
    if r == 3:
        rays = np.clip(np.sin(np.arctan2(np.mgrid[0:H, 0:W][0] - 260.0, np.mgrid[0:H, 0:W][1] - W / 2.0) * 18) * 0.5 + 0.5, 0, 1)
        mat.paint(win * rays * 0.35, holo=1.0)
    if r == 4 or d.get("no"):
        sg = place(symbol("sigil", (300, 300), stroke=1.6), W, H, W // 2 - 150, 120)
        mat.gold(sg * win * 0.75, 0.35)
    art = load_art(d.get("a", "")) if d.get("a") else None
    if art is not None:
        bw, bh = (x1 - x0) - 22, (y1 - y0) - 26
        s = min(bw / art.width, bh / art.height)
        aw, ah = max(1, int(art.width * s)), max(1, int(art.height * s))
        a = np.asarray(art.resize((aw, ah), Image.LANCZOS), np.float32) / 255.0
        ax, ay = int(W / 2 - aw / 2), int(y1 - 12 - ah)
        am = place(a[..., 3], W, H, ax, ay) * win
        sh = blur(place(a[..., 3], W, H, ax + 6, ay + 10), 6) * win * 0.6
        mat.paint(sh, color=(0, 0, 0))
        col = np.zeros((H, W, 3), np.float32)
        col[max(0, ay):ay + ah, max(0, ax):ax + aw] = a[max(0, -ay):, max(0, -ax):, :3][:min(ah, H - ay), :min(aw, W - ax)]
        mat.paint(am, color=col, metal=0.0, rough=0.82)
        mat.height += blur(am, 2.5) * 0.25
    elif d.get("i"):
        im = icon(d["i"], (190, 190), stroke=4.2)
        mat.gold(place(im, W, H, W // 2 - 95, 190) * win, 0.8, holo=0.7 if r == 3 else 0)
    wline = arch(W, H, x0, y0, x1, y1, width=2.6 if r < 3 else 3.6)
    if r == 4:
        mat.engrave(wline, 0.4)
    else:
        mat.gold(wline, 0.7, holo=0.8 if r == 3 else 0)
    if r >= 2 and r < 4:
        gem(mat, W // 2, 80, 34, GEM[r])
    index(mat, r, suit, ink=(r == 4))
    # 글
    ink = r == 4
    nm = text_mask(d["n"], F_SERIF(42 if len(d["n"]) <= 5 else 36), xy=(W / 2, 498), anchor="mm", spacing=1)
    if ink:
        mat.engrave(nm, 0.5)
    elif r == 3:
        mat.gold(nm, 0.6, pale=True, holo=0.5)
    else:
        mat.paint(nm, color=IVORY, metal=0.0, rough=0.5)
        mat.height += blur(nm, 0.6) * 0.25
    t = d.get("t", "")
    tf = F_SANS(19)
    tl = text_mask(t, tf, xy=(W / 2, 545), anchor="mm")
    dw = ImageDraw.Draw(Image.new("L", (4, 4))).textlength(t, font=tf)
    dash = np.zeros((H, W), np.float32)
    dash[544:546, int(W / 2 - dw / 2 - 52):int(W / 2 - dw / 2 - 12)] = 1
    dash[544:546, int(W / 2 + dw / 2 + 12):int(W / 2 + dw / 2 + 52)] = 1
    if ink:
        mat.engrave(np.maximum(tl, dash), 0.35, color=INK * 1.5)
    else:
        mat.paint(tl, color=MUTE)
        mat.gold(dash, 0.3)
    xf = F_SANS(20)
    lines = wrap(d.get("x", ""), xf, W - 2 * 118)
    for i, ln in enumerate(lines[:3]):
        m = text_mask(ln, xf, xy=(W / 2, 590 + i * 28), anchor="mm")
        if ink:
            mat.engrave(m, 0.3, color=INK * 1.5)
        else:
            mat.paint(m, color=IVORY * 0.82)
    mat.alb *= mat.alpha[..., None] > 0
    mat.save("card_" + key)
    print("카드", key)


def back():
    mat = Mat(W, H)
    lacquer(mat, 3)
    mat.alpha = rrect(W, H, 0, 0, W - 1, H - 1, 28)
    # 마름모 격자
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    a = (xx + yy) / 22.0
    b = (xx - yy) / 22.0
    lat = np.maximum(1 - np.clip(np.abs(a - np.round(a)) * 22 / 0.8, 0, 1), 1 - np.clip(np.abs(b - np.round(b)) * 22 / 0.8, 0, 1))
    inner = rrect(W, H, 40, 40, W - 41, H - 41, 14)
    mat.gold(lat * inner * 0.35, 0.15)
    mat.gold(rrect(W, H, 18, 18, W - 19, H - 19, 22, width=4), 0.8)
    mat.gold(rrect(W, H, 32, 32, W - 33, H - 33, 16, width=1.6), 0.5)
    disc = rrect(W, H, W / 2 - 150, 170, W / 2 + 150, 470, 150)
    mat.paint(disc, color=(0.035, 0.027, 0.024), metal=0.0, rough=0.5)
    em = place(symbol("emblem", (260, 338), stroke=2.4), W, H, W // 2 - 130, 120)
    mat.gold(em, 0.9)
    mat.gold(text_mask("Domus · Sigillum", F_GOTH(30), xy=(W / 2, 560), anchor="mm", spacing=5), 0.5)
    mat.save("card_back")
    print("뒷면")


# ---------------------------------------------------------------- 봉투·밀랍
SEAL_COL = {"spade": (0.55, 0.09, 0.07), "club": (0.55, 0.09, 0.07), "diamond": (0.55, 0.09, 0.07), "heart": (0.55, 0.09, 0.07), "gold": (0.85, 0.62, 0.25)}


def wax(mat, cx, cy, rad, col, emb_mask=None, seed=1):
    """밀랍 덩어리: 고르지 않은 원 + 가운데 눌린 자국."""
    w, h = mat.w, mat.h
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ang = np.arctan2(yy - cy, xx - cx)
    r = np.random.default_rng(seed)
    wob = sum(r.uniform(0.02, 0.06) * np.sin(ang * k + r.uniform(0, 6)) for k in (3, 5, 7, 11))
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (rad * (1 + wob))
    m = np.clip((1 - dist) * rad / 2.0, 0, 1)
    dome = np.clip(1 - dist ** 2, 0, 1)
    rim = np.exp(-((dist - 0.78) / 0.12) ** 2)
    c = np.asarray(col, np.float32)
    shade = (0.75 + 0.5 * dome)[..., None]
    mat.paint(m, color=c[None, None, :] * shade, metal=0.0, rough=0.18)
    mat.height += m * (dome * 0.8 + rim * 0.9) * 2.2
    inner = np.clip((0.66 - dist) * rad / 2.0, 0, 1)
    mat.height -= inner * 0.9
    if emb_mask is not None:
        mat.height += blur(emb_mask, 1.0) * 1.3 * inner
        mat.paint(emb_mask * inner, color=c * 0.62)
    return m


# ---------------------------------------------------------------- 밀랍 계약 봉투(메인화면에서 여는 봉투의 겉모습)
ENW, ENH = 1024, 698
EN_APEX = 0.52       # 뚜껑 꼭짓점 높이(위에서, 비율). envelope3d.gd APEX_V와 같아야 한다
ENV_TONE = {         # 종이 바탕(위, 아래), 밀랍
    "spade": ((0.165, 0.130, 0.225), (0.080, 0.062, 0.110), (0.58, 0.08, 0.09)),
    "club": ((0.090, 0.200, 0.150), (0.042, 0.095, 0.072), (0.58, 0.08, 0.09)),
    "diamond": ((0.115, 0.140, 0.275), (0.052, 0.062, 0.128), (0.58, 0.08, 0.09)),
    "heart": ((0.330, 0.080, 0.135), (0.140, 0.032, 0.058), (0.86, 0.64, 0.26)),
}


def poly_mask(w, h, pts):
    im = Image.new("L", (w * 2, h * 2), 0)
    ImageDraw.Draw(im).polygon([(x * 2, y * 2) for x, y in pts], fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def line_mask(w, h, pts, width):
    im = Image.new("L", (w * 2, h * 2), 0)
    ImageDraw.Draw(im).line([(x * 2, y * 2) for x, y in pts], fill=255, width=int(round(width * 2)), joint="curve")
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def envelope(suit, label, rn):
    """가로로 긴 계약 봉투: 두꺼운 종이 결, 눌러 찍은 하우스 문양, 금박 테두리, 삼각 뚜껑.
    밀랍은 따로 굽는다(seal). 게임에서는 뚜껑 세모(위 두 모서리 ~ 꼭짓점)를 따로 떼어 젖힌다."""
    w, h = ENW, ENH
    top, bot, _waxc = ENV_TONE[suit]
    seed = 31 + sum(map(ord, suit))
    mat = Mat(w, h, rough=0.86)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v = yy / (h - 1)
    base = np.asarray(top, np.float32)[None, None, :] * (1 - v[..., None]) + np.asarray(bot, np.float32)[None, None, :] * v[..., None]
    blot = noise(w, h, 170, seed, 4)                                   # 큰 얼룩
    grain = noise(w, h, 9, seed + 3, 2)                                # 고운 알갱이
    fib = cv2.resize(np.random.default_rng(seed).random((h // 2, w // 24)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC)   # 가로 섬유
    laid = 0.5 + 0.5 * np.sin(yy * 2 * np.pi / 6.0)                    # 레이드지 가로 결
    mat.alb[:] = base * (0.78 + 0.34 * blot + 0.12 * (fib - 0.5) + 0.10 * (grain - 0.5))[..., None] * (0.965 + 0.07 * laid)[..., None]
    mat.height += fib * 0.4 + grain * 0.4 + laid * 0.09 + blot * 0.8
    mat.rough[:] = 0.78 + 0.14 * grain
    apex = (w / 2, h * EN_APEX)
    fold = (w / 2, h * 0.46)
    # 아래·옆 날개가 만나는 접힌 자리
    cre = line_mask(w, h, [(0, h), fold], 3) + line_mask(w, h, [(w, h), fold], 3)
    mat.height -= blur(cre, 1.6) * 1.5
    mat.alb *= (1 - 0.30 * blur(cre, 1.2))[..., None]
    side = poly_mask(w, h, [(0, 0), fold, (0, h)]) + poly_mask(w, h, [(w, 0), fold, (w, h)])
    mat.alb *= (1 - 0.10 * side)[..., None]
    # 눌러 찍은 하우스 문양(색 없이 형압)
    sz = 400
    sg = place(symbol("sigil", (sz, sz), stroke=3.2), w, h, w // 2 - sz // 2, int(h * 0.50) - sz // 2)
    mat.height -= blur(sg, 1.3) * 1.1
    mat.alb *= (1 - 0.16 * blur(sg, 0.8))[..., None]
    # 뚜껑: 빛을 더 받고, 한 겹 두껍다
    flap = poly_mask(w, h, [(0, 0), (w, 0), apex])
    mat.alb *= (1 + flap * (0.30 - 0.22 * np.clip(v / EN_APEX, 0, 1)))[..., None]
    mat.height += blur(flap, 2.2) * 2.6
    # 금박: 테두리 두 줄, 모서리 마름모, 뚜껑 가장자리
    fr = rrect(w, h, 24, 24, w - 25, h - 25, 6, width=4.6)
    mat.gold(fr, 0.6)
    mat.gold(rrect(w, h, 37, 37, w - 38, h - 38, 3, width=1.5), 0.3, pale=True)
    dm = np.zeros((h, w), np.float32)
    for cx, cy in ((24, 24), (w - 25, 24), (w - 25, h - 25), (24, h - 25)):
        dm = np.maximum(dm, poly_mask(w, h, [(cx, cy - 13), (cx + 13, cy), (cx, cy + 13), (cx - 13, cy)]))
    mat.gold(dm, 0.7)
    edge = line_mask(w, h, [(10, 2), (apex[0], apex[1] - 8), (w - 10, 2)], 5.0) * flap
    mat.gold(edge, 0.6)
    # 글
    mat.gold(text_mask(label, F_SERIF(76), w=w, h=h, xy=(w / 2, h * 0.765), anchor="mm", spacing=9), 0.7)
    mat.gold(text_mask("Domus · Sigillum", F_GOTH(42), w=w, h=h, xy=(w / 2, h * 0.868), anchor="mm", spacing=6), 0.4, pale=True)
    mat.gold(text_mask(rn, F_ROMAN(40), w=w, h=h, xy=(w - 76, h - 70), anchor="mm"), 0.6)
    mat.gold(place(symbol("s-" + suit, (42, 42)), w, h, 76 - 21, h - 70 - 21), 0.6)
    # 닳은 모서리
    d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))
    wear = np.clip(noise(w, h, 60, seed + 9, 2) * 1.7 - 0.75, 0, 1) * np.clip(1 - d / 11.0, 0, 1)
    mat.alb += wear[..., None] * 0.13
    mat.alpha = rrect(w, h, 0, 0, w - 1, h - 1, 16)
    mat.save("env_" + suit, 5.0)
    print("봉투", suit)


def seal(suit):
    """봉투를 잠그는 밀랍 한 덩이. 열 때 둘로 갈라져 위쪽 반은 뚜껑에, 아래쪽 반은 봉투에 남는다."""
    n = 256
    waxc = ENV_TONE[suit][2]
    mat = Mat(n, n, base=tuple(np.asarray(waxc) * 0.8), rough=0.2)
    emb = place(symbol("s-" + suit, (96, 96)), n, n, n // 2 - 48, n // 2 - 48)
    m = wax(mat, n / 2, n / 2, 106, waxc, emb, seed=(31 + sum(map(ord, suit))) % 50)
    if suit == "heart":                                   # 금빛 밀랍: 무늬는 어둡게 눌린다
        mat.metal = np.maximum(mat.metal, m * 0.85)
    else:                                                 # 붉은 밀랍: 무늬에 금분을 문질렀다
        inner = blur(emb, 0.8)
        mat.paint(inner * 0.85, color=GOLD * 0.9, metal=0.85, rough=0.3)
    mat.alpha = m
    mat.save("seal_" + suit, 6.0)


def stamps():
    for name, col, txt, f in [("wax_new", (0.62, 0.1, 0.08), "NEW", F_ROMAN(30)), ("wax_copy", (0.16, 0.12, 0.11), "II/III", F_ROMAN(22)),
                              ("wax_gild", (0.86, 0.64, 0.26), "AVR", F_ROMAN(30)), ("wax_chip", (0.16, 0.12, 0.11), "+I", F_ROMAN(34))]:
        s = 160
        mat = Mat(s, s)
        mat.alpha = np.zeros((s, s), np.float32)
        emb = text_mask(txt, f, w=s, h=s, xy=(s / 2, s / 2 + 2), anchor="mm")
        m = wax(mat, s / 2, s / 2, 70, col, emb, seed=len(txt))
        mat.alpha = m
        if name == "wax_gild":
            mat.metal = m * 0.9
        mat.save(name, 5.0)
    print("밀랍 도장")


# ---------------------------------------------------------------- 테이블·책
def felt():
    s = 1024
    mat = Mat(s, s, rough=0.95)
    n = noise(s, s, 128, 21, 5)
    fib = blur(np.random.default_rng(5).random((s, s)).astype(np.float32), 0.8)
    base = np.array([0.30, 0.055, 0.05])
    mat.alb[:] = base[None, None, :] * (0.75 + 0.35 * n[..., None]) * (0.9 + 0.2 * fib[..., None])
    mat.height += fib * 0.6 + n * 0.3
    mat.save("felt", 3.0)


def leather():
    s = 1024
    mat = Mat(s, s, rough=0.7)
    n = noise(s, s, 160, 31, 5)
    cell = noise(s, s, 6, 32, 2)
    crack = np.abs(cv2.Laplacian(blur(cell, 1.2), cv2.CV_32F)) * 40
    base = np.array([0.12, 0.068, 0.05])
    mat.alb[:] = base[None, None, :] * (0.7 + 0.5 * n[..., None]) * (1 - 0.25 * np.clip(crack, 0, 1)[..., None])
    mat.rough[:] = 0.55 + 0.3 * n
    mat.height += cell * 0.8 - np.clip(crack, 0, 1) * 0.4 + n * 0.5
    scr = np.zeros((s, s), np.float32)
    r = np.random.default_rng(8)
    im = Image.new("L", (s, s), 0)
    dd = ImageDraw.Draw(im)
    for _ in range(60):
        x, y = r.uniform(0, s, 2)
        a = r.uniform(0, math.pi)
        L = r.uniform(20, 120)
        dd.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], fill=int(r.uniform(60, 160)), width=1)
    scr = np.asarray(im, np.float32) / 255
    mat.height -= scr * 0.6
    mat.alb *= (1 + scr[..., None] * 0.6)
    mat.save("leather", 4.0)


def cover():
    """덮인 마도서 앞표지: 가죽 + 금박 테두리 + 육망 시길 + LXXII."""
    w, h = 720, 1000
    mat = Mat(w, h, rough=0.7)
    lt = np.asarray(Image.open(os.path.join(OUT, "leather.png")).convert("RGB").resize((w, h)), np.float32) / 255
    mat.alb = lt.copy()
    ln = np.asarray(Image.open(os.path.join(OUT, "leather_n.png")).convert("RGB").resize((w, h)), np.float32) / 255
    mat.height += noise(w, h, 8, 3, 2) * 0.6
    tool = rrect(w, h, 40, 40, w - 41, h - 41, 10, width=5) + rrect(w, h, 62, 62, w - 63, h - 63, 6, width=2)
    mat.gold(np.clip(tool, 0, 1), 0.6)
    mat.engrave(rrect(w, h, 52, 52, w - 53, h - 53, 8, width=2), 0.5, color=(0.03, 0.02, 0.02))
    sg = place(symbol("sigil", (460, 460), stroke=2.6), w, h, w // 2 - 230, 190)
    mat.gold(sg, 0.8)
    mat.gold(text_mask("LXXII", F_DECO(108), w=w, h=h, xy=(w / 2, 760), anchor="mm", spacing=8), 1.0)
    mat.gold(text_mask("마도서 · 하우스 장부", F_SERIF(30), w=w, h=h, xy=(w / 2, 850), anchor="mm", spacing=8), 0.5)
    for (x, y) in [(40, 40), (w - 40, 40), (40, h - 40), (w - 40, h - 40)]:
        s = 120
        o = symbol("orn", (s, s), stroke=2.4)
        if x > w / 2:
            o = np.fliplr(o)
        if y > h / 2:
            o = np.flipud(o)
        mat.gold(place(o, w, h, int(x - (s - 14) if x > w / 2 else x - 14), int(y - (s - 14) if y > h / 2 else y - 14)), 0.7)
    mat.save("cover", 5.0)


PW, PH = 760, 1040   # 마도서 한 면 텍스처
SLOT_W, SLOT_H = 176, 246


def slot_pos(i):
    """3×3 칸 가운데(텍스처 좌표)."""
    cx = [PW * 0.24, PW * 0.5, PW * 0.76][i % 3]
    cy = [PH * 0.305, PH * 0.565, PH * 0.825][i // 3]
    return cx, cy


def page_base(seed):
    mat = Mat(PW, PH, rough=0.85)
    n = noise(PW, PH, 140, seed, 5)
    fib = blur(np.random.default_rng(seed).random((PH, PW)).astype(np.float32), 0.7)
    base = np.array([0.105, 0.078, 0.066])
    mat.alb[:] = base[None, None, :] * (0.8 + 0.4 * n[..., None]) * (0.93 + 0.14 * fib[..., None])
    yy, xx = np.mgrid[0:PH, 0:PW].astype(np.float32)
    edge = np.clip(np.minimum(np.minimum(xx, PW - xx), np.minimum(yy, PH - yy)) / 60, 0, 1)
    mat.alb *= (0.55 + 0.45 * edge[..., None])
    mat.height += fib * 0.3 + n * 0.4
    # 금박 장식 테
    mat.gold(rrect(PW, PH, 30, 30, PW - 31, PH - 31, 4, width=2.2), 0.5)
    mat.gold(rrect(PW, PH, 40, 40, PW - 41, PH - 41, 2, width=1.0), 0.3)
    for (x, y, fx, fy) in [(24, 24, 0, 0), (PW - 24, 24, 1, 0), (24, PH - 24, 0, 1), (PW - 24, PH - 24, 1, 1)]:
        s = 84
        o = symbol("orn", (s, s), stroke=2.0)
        if fx:
            o = np.fliplr(o)
        if fy:
            o = np.flipud(o)
        mat.gold(place(o, PW, PH, x - s if fx else x, y - s if fy else y), 0.6)
    return mat


def page_header(mat, drop, title, sub, count):
    if drop.startswith("s-"):
        mat.gold(place(symbol(drop, (64, 64)), PW, PH, 78, 62), 0.9)
        tx = 162
    else:
        mat.gold(text_mask(drop, F_DECO(76), w=PW, h=PH, xy=(80, 96), anchor="lm"), 0.9)
        dw = ImageDraw.Draw(Image.new("L", (4, 4))).textlength(drop, font=F_DECO(76))
        tx = 80 + dw + 22
    mat.paint(text_mask(title, F_SERIF(36), w=PW, h=PH, xy=(tx, 82), anchor="lm"), color=IVORY)
    mat.paint(text_mask(sub, F_SANS(18), w=PW, h=PH, xy=(tx + 2, 120), anchor="lm"), color=MUTE * 0.9)
    if count:
        mat.gold(text_mask(count, F_ROMAN(22), w=PW, h=PH, xy=(PW - 86, 92), anchor="rm"), 0.5)


def silhouette(mat, art, cx, top, bw, bh, rim=0.35):
    """아직 못 써 본 유닛: 원화 모양만 먹빛으로 박고 가장자리에 흐린 금 테."""
    a = load_art(art)
    if a is None:
        return
    s = min(bw / a.width, bh / a.height)
    aw, ah = max(1, int(a.width * s)), max(1, int(a.height * s))
    al = np.asarray(a.resize((aw, ah), Image.LANCZOS), np.float32)[..., 3] / 255.0
    m = place(al, PW, PH, int(cx - aw / 2), int(top + bh - ah))
    edge = np.clip(np.clip(blur(m, 1.6) * 2.5, 0, 1) - m * 1.2, 0, 1)   # 바깥 테만
    mat.paint(blur(place(al, PW, PH, int(cx - aw / 2) + 3, int(top + bh - ah) + 5), 4) * 0.5, color=(0, 0, 0))
    mat.paint(m, color=(0.018, 0.013, 0.02), rough=0.9)
    mat.gold(edge * rim, 0.15)
    mat.height += blur(m, 2.0) * 0.35


def slot_frame(mat, i, locked_txt=None, sil=None):
    cx, cy = slot_pos(i)
    x0, y0 = cx - SLOT_W / 2, cy - SLOT_H / 2
    sunk = rrect(PW, PH, x0 - 6, y0 - 6, x0 + SLOT_W + 6, y0 + SLOT_H + 6, 10)
    mat.alb *= (1 - 0.35 * sunk[..., None])
    mat.height -= blur(sunk, 2) * 0.8
    # 사진 모서리(금박 삼각)
    for (ax, ay, sx, sy) in [(x0 - 8, y0 - 8, 1, 1), (x0 + SLOT_W + 8, y0 - 8, -1, 1), (x0 - 8, y0 + SLOT_H + 8, 1, -1), (x0 + SLOT_W + 8, y0 + SLOT_H + 8, -1, -1)]:
        im = Image.new("L", (PW, PH), 0)
        ImageDraw.Draw(im).polygon([(ax, ay), (ax + 22 * sx, ay), (ax, ay + 22 * sy)], fill=255)
        mat.gold(np.asarray(im, np.float32) / 255, 0.7)
    if locked_txt is not None:
        dash = rrect(PW, PH, x0 + 6, y0 + 6, x0 + SLOT_W - 6, y0 + SLOT_H - 6, 8, width=1.4)
        yy, xx = np.mgrid[0:PH, 0:PW]
        dash *= (((xx + yy) // 7) % 2).astype(np.float32)
        mat.gold(dash * 0.5, 0.15)
        if sil:
            silhouette(mat, sil, cx, y0 + 16, SLOT_W - 34, 128 if locked_txt else 168)
        lines = [ln for part in locked_txt.split("\n") for ln in wrap(part, F_SANS(17), SLOT_W - 24)] if locked_txt else []
        for k, ln in enumerate(lines):
            mat.paint(text_mask(ln, F_SANS(17), w=PW, h=PH, xy=(cx, cy + 48 + k * 22), anchor="mm"), color=MUTE * 0.75)


def page_seal(mat, i, done, total, roman):
    cx, cy = slot_pos(i)
    emb = text_mask(roman, F_ROMAN(30), w=PW, h=PH, xy=(cx, cy - 34), anchor="mm")
    wax(mat, cx, cy - 34, 52, (0.55, 0.09, 0.07), emb, seed=i + 3)
    mat.paint(text_mask("완성 시 칩 +10", F_SANS(17), w=PW, h=PH, xy=(cx, cy + 80), anchor="mm"), color=MUTE)
    mat.paint(text_mask("뒷면 문양 해금", F_SANS(17), w=PW, h=PH, xy=(cx, cy + 102), anchor="mm"), color=MUTE)


def paste_card(mat, key, i, tilt=0.0):
    """구운 카드를 면에 그대로 찍음(페이지가 넘어가는 동안 보일 그림)."""
    cx, cy = slot_pos(i)
    a = np.asarray(Image.open(os.path.join(OUT, f"card_{key}.png")).convert("RGBA").resize((SLOT_W, SLOT_H), Image.LANCZOS), np.float32) / 255
    mm = np.asarray(Image.open(os.path.join(OUT, f"card_{key}_m.png")).convert("RGBA").resize((SLOT_W, SLOT_H), Image.LANCZOS), np.float32) / 255
    x, y = int(cx - SLOT_W / 2), int(cy - SLOT_H / 2)
    m = place(a[..., 3], PW, PH, x, y)
    col = np.zeros((PH, PW, 3), np.float32)
    col[y:y + SLOT_H, x:x + SLOT_W] = a[..., :3]
    met = np.zeros((PH, PW), np.float32)
    met[y:y + SLOT_H, x:x + SLOT_W] = mm[..., 0]
    mat.paint(blur(place(a[..., 3], PW, PH, x + 4, y + 7), 5) * 0.7, color=(0, 0, 0))
    mat.paint(m, color=col, rough=0.4)
    mat.metal = np.maximum(mat.metal * (1 - m), met * m)
    mat.height += blur(m, 1.5) * 0.6


def sigil_ring(mat, i, roman, name, state, key=None, sil=None):
    cx, cy = slot_pos(i)
    rr = 92
    ring = rrect(PW, PH, cx - rr, cy - rr - 18, cx + rr, cy + rr - 18, rr, width=2)
    own = state == "own"
    mat.gold(ring * (1.0 if own else 0.45), 0.5)
    sg = place(symbol("sigil", (150, 150), stroke=1.4), PW, PH, int(cx - 75), int(cy - 18 - 75))
    mat.gold(sg * (0.55 if own else 0.22), 0.25)
    if sil and not own:
        silhouette(mat, sil, cx, cy - 18 - 80, 150, 150, rim=0.45)
    mat.gold(text_mask(roman, F_ROMAN(22), w=PW, h=PH, xy=(cx, cy - rr - 22), anchor="mm"), 0.6)
    mat.paint(text_mask(name, F_SERIF(24), w=PW, h=PH, xy=(cx, cy + rr + 2), anchor="mm"), color=GOLD_PALE if own else MUTE)
    sub = {"own": "조합식 열림 · 기본", "none": "미공개"}.get(state, state)
    for k2, ln in enumerate(wrap(sub, F_SANS(16), 230)[:2]):
        mat.paint(text_mask(ln, F_SANS(16), w=PW, h=PH, xy=(cx, cy + rr + 28 + k2 * 20), anchor="mm"), color=MUTE * 0.8)
    if key:
        w = place(text_mask("열쇠 · " + key, F_SANS_B(15), w=300, h=40, xy=(150, 20), anchor="mm"), PW, PH, int(cx - 150), int(cy + 30))
        pill = rrect(PW, PH, cx - 64, cy + 38, cx + 64, cy + 62, 12)
        mat.paint(pill, color=(0.36, 0.10, 0.29), rough=0.4)
        mat.paint(w, color=(0.95, 0.84, 0.92))


G72 = ['바알', '아가레스', '바사고', '사미기나', '마르바스', '발레포르', '아몬', '바르바토스', '파이몬',
       '부에르', '구시온', '시트리', '벨레스', '레라예', '엘리고스', '제파르', '보티스', '바틴']


def roman(n):
    out = ""
    for v, s in [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]:
        while n >= v:
            out += s
            n -= v
    return out


def roman_n(n):
    out = ""
    for v, sy in [(50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]:
        while n >= v:
            out += sy
            n -= v
    return out


G72_ALL = G72 + ['푸르손', '마락스', '이포스', '아임', '나베리우스', '글라시아라볼라스', '부네', '로노베', '베리스', '아스타로트',
                 '포르네우스', '포라스', '아스모데우스', '가프', '푸르푸르', '마르코시아스', '스톨라스', '페넥스', '할파스', '말파스',
                 '라움', '포칼로르', '베파르']
SUIT_TITLE = {"spade": "유닛", "club": "함정 · 설치물", "diamond": "장비 · 도구", "heart": "특전 · 하우스 룰"}


def page_list():
    """카드 표(data/cards.json)로 마도서 면을 정한다. 한 면 8장 + 페이지 인장, 72악마는 한 면 9명."""
    pages = []
    for suit in ["spade", "club", "diamond", "heart"]:
        ks = [k for k, d in CARDS.items() if d["s"] == suit and d["r"] < 4]
        ks.sort(key=lambda k: CARDS[k]["r"])
        chunks = [ks[i:i + 8] for i in range(0, len(ks), 8)]
        for n, ch in enumerate(chunks):
            pages.append({"id": f"{suit}{n + 1}", "kind": "cards", "suit": suit, "folio": roman_n(n + 1),
                          "title": SUIT_TITLE[suit] + (f" · {roman_n(n + 1)}" if len(chunks) > 1 else ""), "slots": ch})
    nos = {}
    for k, d in CARDS.items():
        if d["r"] == 4 and d.get("no"):
            v = 0
            rest = d["no"]
            for sy, val in [("L", 50), ("XL", 40), ("X", 10), ("IX", 9), ("V", 5), ("IV", 4), ("I", 1)]:
                while rest.startswith(sy):
                    v += val
                    rest = rest[len(sy):]
            nos[v] = k
    starts = sorted({(n - 1) // 9 * 9 + 1 for n in nos})
    for a in starts:
        own = {str(n): nos[n] for n in range(a, a + 9) if n in nos}
        pages.append({"id": f"lx{a}", "kind": "seals", "from": a, "title": ("왕과 공작" if a == 1 else "72악마") + f" · {roman_n(a)}–{roman_n(a + 8)}", "cards": own})
    spreads = [[pages[i]["id"], pages[i + 1]["id"] if i + 1 < len(pages) else None] for i in range(0, len(pages), 2)]
    return pages, spreads


KEY_OF = {}   # 72악마 번호 → 열쇠 에픽 이름(에픽 카드의 key)
for _k, _d in CARDS.items():
    if _d.get("key"):
        KEY_OF[_d["key"]] = _d["n"]


def pages():
    """마도서 면: 바탕·머리글·빈 칸·인장·시길 원만 굽는다. 카드·장 수·자물쇠는 게임에서 3D로 올린다."""
    pl, spreads = page_list()
    json.dump({"pages": pl, "spreads": spreads}, open(os.path.join(ROOT, "data/binder_pages.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for p in pl:
        mat = page_base(hash(p["id"]) % 1000)
        if p["kind"] == "cards":
            page_header(mat, "s-" + p["suit"], p["title"], f"FOLIVM {p['folio']} · 한 면 8장 + 페이지 인장", "")
            for i in range(8):
                txt = "확장팩"
                if i < len(p["slots"]):
                    u = unlock_of(p["slots"][i])
                    txt = ("봉인\n" + unlock_text(u)) if u else ""
                    d = CARDS[p["slots"][i]]
                    slot_frame(mat, i, txt, d.get("a") if d["s"] == "spade" else None)   # 유닛 칸: 갖기 전엔 실루엣
                else:
                    slot_frame(mat, i, txt)
            page_seal(mat, 8, 0, 8, p["folio"])
        else:
            a = p["from"]
            page_header(mat, roman_n(a), p["title"], "시길 원에 카드가 꽂히면 조합식이 열린다", "")
            for i in range(9):
                n = a + i
                nm = G72_ALL[n - 1] if n - 1 < len(G72_ALL) else "?"
                ck = p["cards"].get(str(n))
                if ck is None:
                    st = "none"
                elif unlock_of(ck) is None:
                    st = "own"
                else:
                    st = unlock_text(unlock_of(ck))
                sigil_ring(mat, i, roman_n(n), nm, st, KEY_OF.get(nm), CARDS[ck].get("a") if ck else None)
        mat.save(f'page_{p["id"]}', 4.0)
        print("면", p["id"])
    mat = page_base(5)
    mat.gold(place(symbol("emblem", (360, 468), stroke=2.0), PW, PH, PW // 2 - 180, 240) * 0.6, 0.4)
    mat.paint(text_mask("다음 확장팩에서 이어진다", F_SERIF(28), w=PW, h=PH, xy=(PW / 2, 780), anchor="mm"), color=MUTE)
    mat.save("page_end", 4.0)


def page_edge():
    w, h = 64, 512
    mat = Mat(w, h, rough=0.9)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.random.default_rng(3).random(w).astype(np.float32)
    lines = 0.6 + 0.4 * np.sin(xx * 2.1 + r[None, :] * 3)
    mat.alb[:] = np.array([0.36, 0.30, 0.22])[None, None, :] * lines[..., None]
    mat.gold((np.abs(np.sin(xx * 0.9)) > 0.97).astype(np.float32) * 0.0, 0)  # 자리 잡기
    mat.alb[:] = mat.alb * 0.6 + GOLD[None, None, :] * 0.35 * lines[..., None]   # 금칠한 책배
    mat.metal[:] = 0.7
    mat.rough[:] = 0.35
    mat.height += lines * 0.5
    mat.save("page_edge", 3.0)


def ribbon():
    w, h = 64, 512
    mat = Mat(w, h, rough=0.3)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    weave = 0.85 + 0.15 * np.sin(xx * 1.7) * np.sin(yy * 0.9)
    mat.alb[:] = np.array([0.5, 0.07, 0.06])[None, None, :] * weave[..., None]
    mat.height += weave * 0.4
    mat.save("ribbon", 2.0)


# ---------------------------------------------------------------- 테이블 위 물건(메뉴 명판·청구서·칩)
def brass(w, h, seed):
    mat = Mat(w, h)
    n = noise(w, h, 50, seed, 3)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    brush = noise(w, h, 2, seed + 1, 1)
    brush = cv2.blur(brush, (41, 1))
    mat.paint(np.ones((h, w), np.float32), color=GOLD[None, None, :] * (0.72 + 0.2 * n[..., None] + 0.12 * brush[..., None]), metal=1.0, rough=0.28 + 0.15 * brush)
    edge = np.clip(np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) / 10, 0, 1)
    mat.height += edge * 1.2
    mat.alpha = rrect(w, h, 0, 0, w - 1, h - 1, 8)
    return mat


def plaque(name, title, sub, w=560, h=150, size=54):
    mat = brass(w, h, len(name))
    mat.engrave(rrect(w, h, 12, 12, w - 13, h - 13, 6, width=2), 0.5, color=(0.12, 0.08, 0.04))
    mat.engrave(text_mask(title, F_SERIF(size), w=w, h=h, xy=(w / 2, h / 2 - (12 if sub else 0)), anchor="mm", spacing=6), 0.8, color=(0.06, 0.04, 0.02))
    if sub:
        mat.engrave(text_mask(sub, F_ROMAN(22), w=w, h=h, xy=(w / 2, h - 30), anchor="mm", spacing=6), 0.5, color=(0.12, 0.08, 0.04))
    mat.save(name, 6.0)


def claim(name, head, title, prog, reward):
    w, h = 420, 250
    mat = page_base(len(name))
    mat = Mat(w, h, rough=0.85)
    n = noise(w, h, 60, len(title), 4)
    mat.alb[:] = np.array([0.15, 0.115, 0.095])[None, None, :] * (0.8 + 0.4 * n[..., None])
    mat.alpha = rrect(w, h, 0, 0, w - 1, h - 1, 6)
    mat.gold(rrect(w, h, 12, 12, w - 13, h - 13, 4, width=1.6), 0.4)
    mat.gold(text_mask(head, F_ROMAN(18), w=w, h=h, xy=(28, 40), anchor="lm", spacing=4), 0.4)
    mat.paint(text_mask(title, F_SERIF(30), w=w, h=h, xy=(28, 96), anchor="lm"), color=IVORY)
    mat.paint(text_mask(prog, F_SANS(22), w=w, h=h, xy=(28, 196), anchor="lm"), color=MUTE)
    mat.gold(text_mask(reward, F_SERIF(26), w=w, h=h, xy=(w - 28, 196), anchor="rm"), 0.6)
    emb = text_mask(head.split("·")[-1].strip(), F_ROMAN(20), w=w, h=h, xy=(w - 54, 48), anchor="mm")
    wax(mat, w - 54, 48, 30, (0.55, 0.09, 0.07), emb, seed=len(title))
    mat.save(name, 4.0)


def coin(name, txt, black=False):
    s = 256
    mat = Mat(s, s, rough=0.3)
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
    d = np.sqrt((xx - s / 2) ** 2 + (yy - s / 2) ** 2) / (s / 2)
    disc = np.clip((1 - d) * 60, 0, 1)
    mat.alpha = disc
    if black:
        mat.paint(disc, color=(0.04, 0.03, 0.03), metal=0.0, rough=0.25)
        ring = np.exp(-((d - 0.82) / 0.05) ** 2)
        mat.gold(ring, 0.8)
        notch = (np.cos(np.arctan2(yy - s / 2, xx - s / 2) * 12) > 0.6) * (d > 0.9) * disc
        mat.gold(notch.astype(np.float32), 0.6)
        mat.gold(text_mask(txt, F_ROMAN(64), w=s, h=s, xy=(s / 2, s / 2), anchor="mm"), 0.7)
    else:
        n = noise(s, s, 30, 3, 3)
        mat.paint(disc, color=GOLD[None, None, :] * (0.8 + 0.25 * n[..., None]), metal=1.0, rough=0.22)
        mat.height += np.exp(-((d - 0.86) / 0.06) ** 2) * 1.2
        mat.engrave(text_mask(txt, F_ROMAN(110), w=s, h=s, xy=(s / 2, s / 2 + 4), anchor="mm"), 0.9, color=(0.35, 0.22, 0.06))
    mat.save(name, 6.0)


def tally(n_on, total=10):
    w, h = 620, 120
    mat = brass(w, h, 77)
    mat.engrave(text_mask("장부 눈금", F_SERIF(26), w=w, h=h, xy=(24, 36), anchor="lm"), 0.6, color=(0.08, 0.05, 0.03))
    mat.engrave(text_mask(f"{n_on} / {total} · 만충 시 에픽 확정", F_SANS_B(20), w=w, h=h, xy=(w - 24, 36), anchor="rm"), 0.5, color=(0.12, 0.08, 0.04))
    for i in range(total):
        x0 = 24 + i * 58
        m = rrect(w, h, x0, 66, x0 + 48, 96, 3)
        if i < n_on:
            mat.paint(m, color=(0.62, 0.1, 0.08), metal=0.0, rough=0.2, emit=0.4)
            mat.height += blur(m, 1.2) * 0.8
        else:
            mat.engrave(m, 0.7, color=(0.1, 0.07, 0.04))
    mat.save("tally", 5.0)


def receipt():
    w, h = 720, 980
    mat = Mat(w, h, rough=0.85)
    n = noise(w, h, 90, 12, 4)
    mat.alb[:] = np.array([0.13, 0.1, 0.085])[None, None, :] * (0.8 + 0.4 * n[..., None])
    mat.alpha = rrect(w, h, 0, 0, w - 1, h - 1, 6)
    mat.gold(rrect(w, h, 22, 22, w - 23, h - 23, 4, width=2), 0.5)
    mat.gold(rrect(w, h, 32, 32, w - 33, h - 33, 2, width=1), 0.3)
    mat.gold(text_mask("Marker", F_GOTH(84), w=w, h=h, xy=(w / 2, 100), anchor="mm", spacing=4), 0.9)
    mat.paint(text_mask("하우스 차용 정산서", F_SANS(20), w=w, h=h, xy=(w / 2, 152), anchor="mm"), color=MUTE)
    yy = np.zeros((h, w), np.float32)
    for k in range(6):
        y = 250 + k * 92
        yy[y + 40:y + 41, 60:w - 60] = 1
    mat.gold(yy * 0.4, 0.1)
    mat.gold(rrect(w, h, 60, 820, w - 60, 822, 1), 0.3)
    mat.save("receipt", 4.0)


def props():
    plaque("plaque_climb", "탑 등반", "I — L", 620, 170, 60)
    plaque("plaque_vault", "하우스 금고", "", 400, 110, 40)
    plaque("plaque_binder", "LXXII 마도서", "", 400, 110, 40)
    plaque("plaque_all", "모두 개봉", "", 400, 110, 40)
    rules = json.load(open(os.path.join(ROOT, "data/meta_rules.json"), encoding="utf-8"))
    for i, c in enumerate(rules["claims"]):
        claim("claim_" + c["id"], "CLAIM · " + roman_n(i + 1), c["title"], "", c["reward_text"])
    for v in range(1, 11):
        coin(f"coin_vip{v}", roman_n(v))
    coin("chip_black", "LXXII", black=True)
    for n in range(11):
        tally(n)
        os.replace(os.path.join(OUT, "tally.png"), os.path.join(OUT, f"tally{n}.png"))
        os.replace(os.path.join(OUT, "tally_m.png"), os.path.join(OUT, f"tally{n}_m.png"))
        os.replace(os.path.join(OUT, "tally_n.png"), os.path.join(OUT, f"tally{n}_n.png"))
    for name, col, txt in [("wax_ban", (0.55, 0.09, 0.07), "금지"), ("wax_pin", (0.86, 0.64, 0.26), "고정"), ("wax_perk", (0.36, 0.10, 0.29), "시작")]:
        sz = 160
        m2 = Mat(sz, sz)
        emb = text_mask(txt, F_SERIF(34), w=sz, h=sz, xy=(sz / 2, sz / 2 + 2), anchor="mm")
        m2.alpha = wax(m2, sz / 2, sz / 2, 70, col, emb, seed=len(name))
        if name == "wax_pin":
            m2.metal = m2.alpha * 0.9
        m2.save(name, 5.0)
    receipt()
    sg = symbol("sigil", (1024, 1024), stroke=2.2)
    Image.fromarray((np.dstack([sg, sg, sg]) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "sigil_glow.png"))
    print("테이블 물건")


if __name__ == "__main__":
    only = sys.argv[1:]
    os.makedirs(OUT, exist_ok=True)
    picked = [a.split("=", 1)[1] for a in only if a.startswith("card=")]  # card=piper,furling: 그 카드만 굽기
    if picked:
        for k in ",".join(picked).split(","):
            card(k, CARDS[k])
            print("카드", k)
    if not only or "cards" in only:
        back()
        for k, d in CARDS.items():
            card(k, d)
    if not only or "env" in only:
        for s, lab, rn in [("spade", "계약 봉투", "II"), ("club", "함정 봉투", "II"), ("diamond", "요트 봉투", "II"), ("heart", "하우스 봉투", "III")]:
            envelope(s, lab, rn)
            seal(s)
        stamps()
    if not only or "table" in only:
        felt()
        leather()
        cover()
        page_edge()
        ribbon()
    if not only or "pages" in only:
        pages()
    if not only or "props" in only:
        props()
