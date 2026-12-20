#!/usr/bin/env python3
"""설치물 3종(망루·가시 함정·피의 제단)과 앞쪽 관람석 난간을 그린다. 배경과 같은 결(잉크 선 + 수채 면).
결과: assets/processed/props/<이름>.png (2배 크기, 칸 가운데가 기준점), assets/processed/bg/foreground.png
      data/props.json (기준점)
앞쪽 난간의 구경꾼은 유닛 원화의 실루엣을 그대로 쓴다(같은 세계의 같은 애들).
"""
import os, json
import numpy as np
import cv2
import make_bg as B

S = B.S
ROOT = B.ROOT
OUT = os.path.join(ROOT, "assets/processed/props")
rng = np.random.default_rng(1863)
B.rng = rng


class Canvas:
    def __init__(self, w, h):
        self.rgb = np.zeros((h, w, 3), np.float32)
        self.a = np.zeros((h, w), np.float32)
        self.w, self.h = w, h

    def fill(self, pts, color, seed, vary=0.14, edge=0.3):
        m = B.poly_mask(pts, self.h, self.w)
        B.wash(self.rgb, m, B.hexc(color) if isinstance(color, str) else color, vary=vary, edge=edge, seed=seed)
        self.a = np.maximum(self.a, m)

    def ink(self, pts, width=1.3, alpha=0.92, closed=False, color=None):
        tmp = np.zeros((self.h, self.w, 3), np.float32)
        B.ink_line(tmp, pts, width=width, jitter=0.9, alpha=1.0, color=np.array([255.0, 255.0, 255.0], np.float32), closed=closed)
        m = tmp[..., 0] / 255.0 * alpha
        col = B.INK if color is None else B.hexc(color)
        self.rgb = self.rgb * (1 - m[..., None]) + col[None, None, :] * m[..., None]
        self.a = np.maximum(self.a, m)

    def shade(self, pts, k):
        """면 하나를 어둡게(k<1) 또는 밝게(k>1)."""
        m = B.poly_mask(pts, self.h, self.w)[..., None]
        self.rgb = self.rgb * (1 - m) + self.rgb * k * m

    def save(self, name):
        out = np.dstack([np.clip(self.rgb, 0, 255), np.clip(self.a, 0, 1) * 255]).astype(np.uint8)
        cv2.imwrite(os.path.join(OUT, name + ".png"), cv2.cvtColor(out, cv2.COLOR_RGBA2BGRA))


CW, CH = 120 * S, 130 * S
CX, CY = 60 * S, 96 * S     # 칸 가운데


def iso(x, y, z=0.0):
    """칸 좌표(-0.5~0.5), 높이 z(px) → 캔버스 좌표."""
    return np.array([CX + (x - y) * 40.0 * S, CY + (x + y) * 20.0 * S - z * S])


def box(c, half, z0, z1, top, left, right, seed):
    a, b, d, e = iso(-half, -half, z1), iso(half, -half, z1), iso(half, half, z1), iso(-half, half, z1)
    b0, d0, e0 = iso(half, -half, z0), iso(half, half, z0), iso(-half, half, z0)
    c.fill([e, d, d0, e0], left, seed)
    c.fill([d, b, b0, d0], right, seed + 1)
    c.fill([a, b, d, e], top, seed + 2)
    c.ink([e0, d0, b0], 1.4)
    c.ink([e, e0], 1.2)
    c.ink([d, d0], 1.2)
    c.ink([b, b0], 1.2)
    c.ink([a, b, d, e], 1.3, closed=True)


def tower():
    c = Canvas(CW, CH)
    # 낮은 나무 망대: 두꺼운 널판 단 + 네 귀퉁이 말뚝 + 작은 등불
    box(c, 0.40, 0, 9, "#8a6238", "#5b3d22", "#412a18", 10)
    for t in (-0.2, 0.0, 0.2):   # 널판 이음
        c.ink([iso(t, -0.40, 9), iso(t, 0.40, 9)], 0.8, 0.6)
    for (px, py) in [(-0.40, -0.40), (0.40, -0.40), (0.40, 0.40), (-0.40, 0.40)]:
        p0, p1 = iso(px, py, 0), iso(px, py, 24)
        w = 3.2 * S
        c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#6b4a2a", 20)
        c.ink([p0 + [-w, 0], p1 + [-w, 0], p1 + [w, 0], p0 + [w, 0]], 1.1)
    # 앞쪽 가로대
    for (a, b) in [((-0.40, 0.40), (0.40, 0.40)), ((0.40, 0.40), (0.40, -0.40))]:
        c.ink([iso(*a, 19), iso(*b, 19)], 1.8, color="#3a2616")
    # 등불(금빛)
    lp = iso(0.40, 0.40, 30)
    r = 4.5 * S
    c.fill([lp + [-r, 0], lp + [0, -r * 1.2], lp + [r, 0], lp + [0, r * 1.1]], "#f2c35a", 30, vary=0.05, edge=0.1)
    c.ink([lp + [-r, 0], lp + [0, -r * 1.2], lp + [r, 0], lp + [0, r * 1.1]], 1.0, closed=True)
    c.save("tower")


def spikes():
    c = Canvas(CW, CH)
    # 쇠판 + 솟은 가시
    a, b, d, e = iso(-0.36, -0.36, 1), iso(0.36, -0.36, 1), iso(0.36, 0.36, 1), iso(-0.36, 0.36, 1)
    c.fill([a, b, d, e], "#4a4650", 40)
    c.ink([a, b, d, e], 1.3, closed=True)
    pts = [(-0.22, -0.22), (0.04, -0.24), (0.24, -0.06), (-0.24, 0.02), (0.0, 0.0), (0.24, 0.2), (-0.1, 0.24), (0.12, -0.02), (-0.04, 0.14)]
    pts.sort(key=lambda p: p[0] + p[1])
    for i, (px, py) in enumerate(pts):
        base = iso(px, py, 1)
        hgt = (15 + 7 * rng.random()) * S
        w = 3.4 * S
        tip = base + [rng.normal(0, 1.2), -hgt]
        c.fill([base + [-w, 0], tip, base + [0, w * 0.5]], "#c9c4c0", 50 + i, vary=0.06, edge=0.12)
        c.fill([base + [0, w * 0.5], tip, base + [w, 0]], "#77717c", 70 + i, vary=0.06, edge=0.12)
        c.ink([base + [-w, 0], tip, base + [w, 0]], 1.0)
        c.ink([tip, base + [0, w * 0.5]], 0.7, 0.6)
    # 마른 핏자국
    for (px, py) in [(-0.1, 0.05), (0.15, 0.12)]:
        p = iso(px, py, 1.5)
        cv2.ellipse(c.rgb, (int(round(p[0])), int(round(p[1]))), (int(9 * S), int(4 * S)), 0, 0, 360, (110, 22, 20), -1, cv2.LINE_AA)
    c.save("spikes")


def altar():
    c = Canvas(CW, CH)
    # 돌 단 2층 + 피 그릇 + 초 둘
    box(c, 0.40, 0, 7, "#6d6470", "#4a424f", "#352f3a", 80)
    box(c, 0.28, 7, 22, "#7b727d", "#544b59", "#3c3542", 90)
    # 앞면의 계약 문양(붉은 원)
    m = (iso(-0.28, 0.28, 14) + iso(0.28, 0.28, 14)) / 2
    cv2.ellipse(c.rgb, (int(round(m[0])), int(round(m[1]))), (int(6 * S), int(5 * S)), 0, 0, 360, (150, 30, 26), int(1.4 * S), cv2.LINE_AA)
    # 그릇
    bc = iso(0, 0, 22)
    rx, ry = 13 * S, 6.5 * S
    ell = [bc + [np.cos(t) * rx, np.sin(t) * ry] for t in np.linspace(0, np.pi * 2, 28, endpoint=False)]
    c.fill(ell, "#2a1c1f", 100, vary=0.05, edge=0.1)
    inner = [bc + [np.cos(t) * rx * 0.78, np.sin(t) * ry * 0.74 + 0.6 * S] for t in np.linspace(0, np.pi * 2, 28, endpoint=False)]
    c.fill(inner, "#b3201c", 101, vary=0.18, edge=0.35)
    c.ink(ell, 1.2, closed=True)
    hl = bc + [-4 * S, -1 * S]
    cv2.ellipse(c.rgb, (int(round(hl[0])), int(round(hl[1]))), (int(3 * S), int(1.2 * S)), 0, 0, 360, (255, 235, 225), -1, cv2.LINE_AA)
    # 초
    for (px, py) in [(-0.2, 0.18), (0.2, -0.16)]:
        p0, p1 = iso(px, py, 22), iso(px, py, 33)
        w = 2.2 * S
        c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#e8dfcf", 110, vary=0.05, edge=0.1)
        c.ink([p0 + [-w, 0], p1 + [-w, 0], p1 + [w, 0], p0 + [w, 0]], 0.9)
        f = p1 + [0, -4 * S]
        c.fill([f + [-2 * S, 2 * S], f + [0, -5 * S], f + [2 * S, 2 * S]], "#ffb347", 111, vary=0.05, edge=0.05)
    c.save("altar")


def foreground():
    """앞쪽 관람석: 낮은 돌난간 뒤에 선 구경꾼들의 어두운 뒷모습. 무대 쪽에서 오는 빛이 윗선에만 걸린다."""
    W, H = 1280 * S, 260 * S
    rgb = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    rim = np.zeros((H, W), np.float32)
    xs = np.arange(W, dtype=np.float32)
    # 난간 윗선: 가운데가 낮고 양끝이 높다(무대 아랫모서리를 가리지 않게)
    t = (xs / W - 0.56) / 0.56
    top = 108 * S + (1 - np.clip(np.abs(t), 0, 1) ** 1.6) * 24 * S + np.sin(xs / 37.0) * 1.2
    yy = np.arange(H, dtype=np.float32)[:, None]
    rail = (yy >= top[None, :]).astype(np.float32)
    alpha = np.maximum(alpha, rail)
    rim = np.maximum(rim, ((yy >= top[None, :]) & (yy < top[None, :] + 2.6 * S)).astype(np.float32) * 0.6)
    # 난간 돌 이음(세로 금)
    for x in range(0, W, 46 * S):
        x2 = int(x + rng.integers(-6, 6) * S)
        if 0 <= x2 < W:
            y0 = int(top[x2])
            cv2.line(rgb, (x2, y0), (x2 - 4 * S, min(H - 1, y0 + 70 * S)), (26, 20, 24), S, cv2.LINE_AA)
    # 구경꾼: 유닛 원화의 실루엣
    crowd = [("goblin", 62, 1.25, False), ("furball", 178, 1.5, True), ("bagpiper", 292, 1.2, False), ("devil", 1012, 1.15, True),
             ("skeleton", 1112, 1.3, True), ("ember_lamb", 1212, 1.35, True), ("bat", 902, 0.85, True)]
    for name, cx, scale, flip in crowd:
        p = os.path.join(ROOT, "assets/processed/units", name + ".png")
        if not os.path.exists(p):
            continue
        a = cv2.imread(p, cv2.IMREAD_UNCHANGED)[..., 3].astype(np.float32) / 255.0
        if flip:
            a = a[:, ::-1]
        hh = int(a.shape[0] * scale * 0.5 * S)
        ww = int(a.shape[1] * scale * 0.5 * S)
        a = cv2.resize(a, (ww, hh), interpolation=cv2.INTER_AREA)
        x0 = int(cx * S - ww / 2)
        base = int(top[int(np.clip(cx * S, 0, W - 1))]) + int(hh * 0.36)   # 허리 아래는 난간에 가린다
        y0 = base - hh
        xa, xb = max(0, x0), min(W, x0 + ww)
        ya, yb = max(0, y0), min(H, y0 + hh)
        if xb <= xa or yb <= ya:
            continue
        sub = a[ya - y0:yb - y0, xa - x0:xb - x0]
        sil = (sub > 0.5).astype(np.float32)
        # 윗선 빛: 실루엣에서 아래로 민 것을 뺀다
        sh = np.zeros_like(sil)
        d = int(3.0 * S)
        sh[d:, :] = sil[:-d, :]
        edge = np.clip(sil - sh, 0, 1)
        alpha[ya:yb, xa:xb] = np.maximum(alpha[ya:yb, xa:xb], sil)
        rim[ya:yb, xa:xb] = np.maximum(rim[ya:yb, xa:xb] * (1 - sil), edge * 0.9)
    # 색: 거의 검정, 살짝 보랏빛. 얼룩으로 수채 결
    blot = B.fbm(H, W, base=10, octaves=4, seed=5)
    base_col = B.hexc("#0c090c")[None, None, :] * (0.75 + 0.6 * blot[..., None])
    rgb = np.where(rgb.sum(2, keepdims=True) > 0, rgb, base_col)
    # 무대 쪽(가운데 위)에 가까울수록 빛이 세다
    X = xs[None, :] / W
    fall = np.clip(1.15 - np.abs(X - 0.52) * 1.5, 0.25, 1.0)
    warm = B.hexc("#e08a45")[None, None, :]
    r3 = (rim * fall)[..., None]
    rgb = rgb * (1 - r3 * 0.85) + warm * r3 * 0.85
    # 앞쪽이라 살짝 흐리다(거리감)
    rgb = cv2.GaussianBlur(rgb, (0, 0), 1.3 * S / 2)
    alpha = cv2.GaussianBlur(alpha, (0, 0), 1.6 * S / 2)
    out = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha, 0, 1) * 255]).astype(np.uint8)
    cv2.imwrite(os.path.join(ROOT, "assets/processed/bg/foreground.png"), cv2.cvtColor(out, cv2.COLOR_RGBA2BGRA))


def main():
    os.makedirs(OUT, exist_ok=True)
    tower()
    spikes()
    altar()
    foreground()
    json.dump({"anchor": [CX / S, CY / S], "scale": 1.0 / S, "fgHeight": 260}, open(os.path.join(ROOT, "data/props.json"), "w"))
    # 미리 보기
    prev = np.full((CH, CW * 3, 3), (52, 40, 46), np.uint8)
    for i, n in enumerate(["tower", "spikes", "altar"]):
        im = cv2.imread(os.path.join(OUT, n + ".png"), cv2.IMREAD_UNCHANGED).astype(np.float32)
        a = im[..., 3:] / 255.0
        prev[:, i * CW:(i + 1) * CW] = (prev[:, i * CW:(i + 1) * CW] * (1 - a) + im[..., :3] * a).astype(np.uint8)
    cv2.imwrite("/tmp/props_preview.png", cv2.resize(prev, None, fx=1.5, fy=1.5, interpolation=cv2.INTER_CUBIC))
    fg = cv2.imread(os.path.join(ROOT, "assets/processed/bg/foreground.png"), cv2.IMREAD_UNCHANGED).astype(np.float32)
    a = fg[..., 3:] / 255.0
    back = np.full(fg.shape[:2] + (3,), (70, 60, 90), np.float32)
    cv2.imwrite("/tmp/fg_preview.png", cv2.resize((back * (1 - a) + fg[..., :3] * a).astype(np.uint8), (1280, 260), interpolation=cv2.INTER_AREA))
    print("ok")


if __name__ == "__main__":
    main()
