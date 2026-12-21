#!/usr/bin/env python3
"""설치물(망루·가시 함정·피의 제단·돌벽·철창 방벽·타르·전투 북·전쟁 깃발·성배 샘·마력 수정)과 앞쪽 관람석 난간을 그린다. 배경과 같은 결(잉크 선 + 수채 면).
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


def wall():
    c = Canvas(CW, CH)
    # 낮은 돌벽: 칸을 대각으로 가로지르는 돌 두 단(쌓은 돌 이음 + 위쪽 이끼 없는 마른 돌)
    box(c, 0.42, 0, 16, "#8b8478", "#5e574f", "#47413b", 120)
    box(c, 0.34, 16, 30, "#9a9284", "#666056", "#4d4740", 125)
    for z in (8, 23):
        c.ink([iso(-0.42 if z < 16 else -0.34, 0.42 if z < 16 else 0.34, z), iso(0.42 if z < 16 else 0.34, 0.42 if z < 16 else 0.34, z)], 0.9, 0.55)
    for t in (-0.15, 0.18):
        c.ink([iso(t, 0.42, 0), iso(t, 0.42, 16)], 0.8, 0.5)
        c.ink([iso(0.42, t, 0), iso(0.42, t, 16)], 0.8, 0.5)
    for t in (0.02,):
        c.ink([iso(t, 0.34, 16), iso(t, 0.34, 30)], 0.8, 0.5)
        c.ink([iso(0.34, t, 16), iso(0.34, t, 30)], 0.8, 0.5)
    c.save("wall")


def bars():
    c = Canvas(CW, CH)
    # 철창 방벽: 낮은 돌 받침 + 쇠창살 + 위 가로대
    box(c, 0.40, 0, 6, "#5f5a62", "#433f46", "#332f36", 130)
    for i, t in enumerate(np.linspace(-0.34, 0.34, 6)):
        p0, p1 = iso(t, 0.34, 6), iso(t, 0.34, 40)
        w = 1.6 * S
        c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#3c3a44", 140 + i, vary=0.05, edge=0.1)
        c.ink([p0 + [-w, 0], p1 + [-w, 0]], 0.8)
        c.ink([p0 + [w, 0], p1 + [w, 0]], 0.6, 0.5)
        tip = p1 + [0, -4 * S]
        c.fill([p1 + [-w * 1.6, 0], tip, p1 + [w * 1.6, 0]], "#8e8a96", 150 + i, vary=0.05, edge=0.1)
    for z in (14, 34):
        c.ink([iso(-0.38, 0.34, z), iso(0.38, 0.34, z)], 2.2, color="#25232b")
    c.save("bars")


def tar():
    c = Canvas(CW, CH)
    # 타르 웅덩이: 낮고 번들거리는 검은 물, 가장자리에 마른 갈색 테
    cc = iso(0, 0, 0.5)
    rx, ry = 34 * S, 15 * S
    ang = np.linspace(0, np.pi * 2, 40, endpoint=False)
    wob = 1 + 0.10 * np.sin(ang * 3 + 0.7) + 0.06 * np.sin(ang * 5 + 2.1)
    rim = [cc + [np.cos(t) * rx * w * 1.08, np.sin(t) * ry * w * 1.1] for t, w in zip(ang, wob)]
    c.fill(rim, "#3a2618", 160, vary=0.2, edge=0.4)
    pool = [cc + [np.cos(t) * rx * w, np.sin(t) * ry * w] for t, w in zip(ang, wob)]
    c.fill(pool, "#120d0c", 161, vary=0.08, edge=0.2)
    c.ink(pool, 1.0, 0.7, closed=True)
    for (dx, dy, r) in [(-10, -3, 5), (8, 2, 3), (-2, 4, 2)]:
        p = cc + [dx * S, dy * S]
        cv2.ellipse(c.rgb, (int(round(p[0])), int(round(p[1]))), (int(r * S), int(r * 0.45 * S)), -8, 0, 360, (92, 84, 96), int(0.8 * S), cv2.LINE_AA)
    hl = cc + [-12 * S, -5 * S]
    cv2.ellipse(c.rgb, (int(round(hl[0])), int(round(hl[1]))), (int(7 * S), int(1.6 * S)), -6, 0, 360, (190, 180, 200), -1, cv2.LINE_AA)
    c.save("tar")


def chipmine():
    c = Canvas(CW, CH)
    # 칩 지뢰: 바닥에 반쯤 묻힌 카지노 칩 더미, 가운데 붉은 뇌관
    for k, (dx, dy, z) in enumerate([(0.0, 0.0, 0), (0.0, 0.0, 4), (0.0, 0.0, 8), (-0.12, 0.16, 0)]):
        cc = iso(dx, dy, z)
        rx, ry = 16 * S, 7.5 * S
        ang = np.linspace(0, np.pi * 2, 32, endpoint=False)
        top = [cc + [np.cos(t) * rx, np.sin(t) * ry - 3.5 * S] for t in ang]
        side = [cc + [np.cos(t) * rx, np.sin(t) * ry] for t in ang if np.sin(t) >= 0]
        side = side + [cc + [np.cos(t) * rx, np.sin(t) * ry - 3.5 * S] for t in ang[::-1] if np.sin(t) >= 0]
        col = ["#7a1c1a", "#1c1a22", "#7a1c1a", "#c8a25a"][k]
        c.fill(side, col, 200 + k, vary=0.06, edge=0.1)
        c.shade(side, 0.7)
        c.fill(top, col, 210 + k, vary=0.06, edge=0.1)
        c.ink(top, 1.0, closed=True)
        for t in np.linspace(0, np.pi * 2, 8, endpoint=False):  # 칩 테두리 무늬
            p0 = cc + [np.cos(t) * rx * 0.8, np.sin(t) * ry * 0.8 - 3.5 * S]
            p1 = cc + [np.cos(t) * rx * 0.98, np.sin(t) * ry * 0.98 - 3.5 * S]
            c.ink([p0, p1], 1.2, 0.8, color="#e9dfc8")
    fz = iso(0, 0, 14)
    c.fill([fz + [-3 * S, 0], fz + [0, -7 * S], fz + [3 * S, 0]], "#f2c35a", 220, vary=0.05, edge=0.05)
    c.ink([fz + [-3 * S, 0], fz + [0, -7 * S], fz + [3 * S, 0]], 0.8)
    c.save("chipmine")


def cage():
    c = Canvas(CW, CH)
    # 압류 철창: 하우스 편 붉은 철창 + 압류 딱지
    box(c, 0.42, 0, 7, "#4b2a2a", "#341c1c", "#261414", 230)
    for i, t in enumerate(np.linspace(-0.36, 0.36, 7)):
        p0, p1 = iso(0.36, t, 7), iso(0.36, t, 46)
        w = 1.7 * S
        c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#2c1a1c", 240 + i, vary=0.05, edge=0.1)
        c.ink([p0 + [-w, 0], p1 + [-w, 0]], 0.8)
    for z in (16, 40):
        c.ink([iso(0.36, -0.4, z), iso(0.36, 0.4, z)], 2.4, color="#1a0e10")
    tag = iso(0.36, 0.05, 30)
    pts = [tag + [-6 * S, -5 * S], tag + [6 * S, -8 * S], tag + [6 * S, 4 * S], tag + [-6 * S, 7 * S]]
    c.fill(pts, "#e9dfc8", 250, vary=0.08, edge=0.15)
    c.ink(pts, 1.0, closed=True)
    cv2.circle(c.rgb, (int(round(tag[0])), int(round(tag[1]))), int(3 * S), (164, 40, 34), -1, cv2.LINE_AA)
    c.save("cage")


def lamp():
    c = Canvas(CW, CH)
    # 감시 등: 쇠기둥 위 눈 모양 등, 앞으로 빛이 샌다
    box(c, 0.18, 0, 5, "#4a4650", "#34303a", "#26232b", 260)
    p0, p1 = iso(0, 0, 5), iso(0, 0, 50)
    w = 2.2 * S
    c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#3a3640", 261)
    c.ink([p0 + [-w, 0], p1 + [-w, 0], p1 + [w, 0], p0 + [w, 0]], 1.0)
    hc = iso(0, 0, 58)
    rx, ry = 11 * S, 7 * S
    ang = np.linspace(0, np.pi * 2, 30, endpoint=False)
    head = [hc + [np.cos(t) * rx, np.sin(t) * ry] for t in ang]
    c.fill(head, "#2a2630", 262, vary=0.05, edge=0.1)
    c.ink(head, 1.2, closed=True)
    eye = [hc + [np.cos(t) * rx * 0.7, np.sin(t) * ry * 0.45] for t in ang]
    c.fill(eye, "#f6e3a1", 263, vary=0.04, edge=0.05)
    cv2.circle(c.rgb, (int(round(hc[0])), int(round(hc[1]))), int(2.6 * S), (40, 20, 16), -1, cv2.LINE_AA)
    c.save("lamp")


def dunbell():
    c = Canvas(CW, CH)
    # 독촉 종: 나무 틀에 매단 쇠 종
    box(c, 0.30, 0, 5, "#5b3d22", "#412a18", "#2f1e11", 270)
    for px in (-0.24, 0.24):
        p0, p1 = iso(px, px, 5), iso(px, px, 52)
        w = 2.4 * S
        c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#6b4a2a", 271)
        c.ink([p0 + [-w, 0], p1 + [-w, 0], p1 + [w, 0], p0 + [w, 0]], 1.0)
    c.ink([iso(-0.24, -0.24, 52), iso(0.24, 0.24, 52)], 2.6, color="#3a2616")
    bc = iso(0, 0, 46)
    bell_pts = [bc + [-3 * S, -4 * S], bc + [3 * S, -4 * S], bc + [6 * S, 6 * S], bc + [12 * S, 20 * S], bc + [-12 * S, 20 * S], bc + [-6 * S, 6 * S]]
    c.fill(bell_pts, "#9a7a3a", 272, vary=0.1, edge=0.2)
    c.shade([bc + [0, -4 * S], bc + [3 * S, -4 * S], bc + [6 * S, 6 * S], bc + [12 * S, 20 * S], bc + [0, 20 * S]], 0.72)
    c.ink(bell_pts, 1.2, closed=True)
    cv2.circle(c.rgb, (int(round(bc[0])), int(round(bc[1] + 22 * S))), int(2.4 * S), (40, 30, 20), -1, cv2.LINE_AA)
    c.save("dunbell")


def roulette():
    # 룰렛 바닥: 3×3 칸을 덮는 납작한 숫자판(가운데 칸 기준). 캔버스를 3칸 크기로.
    W, H = 300 * S, 170 * S
    c = Canvas(W, H)
    cx, cy = 150 * S, 85 * S

    def iso3(x, y, z=0.0):
        return np.array([cx + (x - y) * 40.0 * S, cy + (x + y) * 20.0 * S - z * S])
    n = 0
    for gx in (-1, 0, 1):
        for gy in (-1, 0, 1):
            a, b, d, e = iso3(gx - 0.46, gy - 0.46, 1), iso3(gx + 0.46, gy - 0.46, 1), iso3(gx + 0.46, gy + 0.46, 1), iso3(gx - 0.46, gy + 0.46, 1)
            col = "#7a1c1a" if (gx + gy) % 2 == 0 else "#1c1a22"
            if gx == 0 and gy == 0:
                col = "#2e5a3a"
            c.fill([a, b, d, e], col, 300 + n, vary=0.08, edge=0.15)
            c.ink([a, b, d, e], 1.2, closed=True, color="#c8a25a")
            m = iso3(gx, gy, 1)
            for k in range(min(n + 1, 6)):  # 칸마다 금빛 점(1~6, 가운데는 0)
                if gx == 0 and gy == 0:
                    break
                ang = k / max(1, min(n + 1, 6)) * np.pi * 2
                q = m + [np.cos(ang) * 7 * S, np.sin(ang) * 3.5 * S]
                cv2.ellipse(c.rgb, (int(round(q[0])), int(round(q[1]))), (int(2.2 * S), int(1.2 * S)), 0, 0, 360, (236, 208, 143), -1, cv2.LINE_AA)
            n += 1
    c.ink([iso3(-1.5, -1.5, 1), iso3(1.5, -1.5, 1), iso3(1.5, 1.5, 1), iso3(-1.5, 1.5, 1)], 2.0, closed=True, color="#c8a25a")
    c.save("roulette")


def _cyl(c, cx_, cy_, rx, ry, z0, z1, side, top, seed):
    """세운 원통(쿼터뷰 타원). 중심은 칸 좌표, 반지름은 px."""
    base = iso(cx_, cy_, z0)
    tip = iso(cx_, cy_, z1)
    ang = np.linspace(0, np.pi, 16)
    front = [base + [np.cos(t) * rx, np.sin(t) * ry] for t in ang]
    body = [tip + [rx, 0]] + front + [tip + [-rx, 0]]
    c.fill(body, side, seed)
    c.shade([tip + [0, 0], tip + [rx, 0]] + [base + [np.cos(t) * rx, np.sin(t) * ry] for t in np.linspace(0, np.pi / 2, 8)], 0.75)
    ell = [tip + [np.cos(t) * rx, np.sin(t) * ry] for t in np.linspace(0, np.pi * 2, 28, endpoint=False)]
    c.fill(ell, top, seed + 1, vary=0.06, edge=0.12)
    c.ink(ell, 1.2, closed=True)
    c.ink([tip + [-rx, 0], base + [-rx, 0]], 1.2)
    c.ink([tip + [rx, 0], base + [rx, 0]], 1.2)
    c.ink(front, 1.3)
    return tip


def drum():
    c = Canvas(CW, CH)
    # 전투 북: 나무 받침 위 큰 북, 붉은 가죽, 놋쇠 띠, 북채 둘
    box(c, 0.30, 0, 5, "#5b3d22", "#412a18", "#2f1e11", 400)
    tip = _cyl(c, 0, 0, 17 * S, 8.5 * S, 5, 30, "#7a2a22", "#d9b98a", 401)
    for z in (9, 26):  # 놋쇠 띠
        m = iso(0, 0, z)
        c.ink([m + [np.cos(t) * 17 * S, np.sin(t) * 8.5 * S] for t in np.linspace(0, np.pi, 16)], 1.6, color="#c8a25a")
    for k in range(6):  # 끈
        t = 0.2 + k * 0.48
        a = iso(0, 0, 26) + [np.cos(t) * 17 * S, np.sin(t) * 8.5 * S]
        b = iso(0, 0, 9) + [np.cos(t + 0.24) * 17 * S, np.sin(t + 0.24) * 8.5 * S]
        if np.sin(t) > 0:
            c.ink([a, b], 0.8, 0.7, color="#e8dfcf")
    for dx in (-7, 6):  # 북채
        p0 = tip + [dx * S, -1 * S]
        p1 = p0 + [dx * 1.2 * S, -18 * S]
        c.ink([p0, p1], 2.2, color="#3a2616")
        cv2.circle(c.rgb, (int(round(p1[0])), int(round(p1[1]))), int(2.6 * S), (232, 223, 207), -1, cv2.LINE_AA)
    c.save("drum")


def banner():
    c = Canvas(CW, CH)
    # 전쟁 깃발: 돌 받침, 긴 장대, 붉은 깃발에 금빛 계약 문양
    box(c, 0.22, 0, 7, "#6d6470", "#4a424f", "#352f3a", 410)
    p0, p1 = iso(0, 0, 7), iso(0, 0, 78)
    w = 1.8 * S
    c.fill([p0 + [-w, 0], p0 + [w, 0], p1 + [w, 0], p1 + [-w, 0]], "#4a3420", 411)
    c.ink([p0 + [-w, 0], p1 + [-w, 0], p1 + [w, 0], p0 + [w, 0]], 1.0)
    top = p1
    flag = [top + [w, 2 * S], top + [30 * S, 6 * S], top + [27 * S, 22 * S], top + [31 * S, 40 * S], top + [w, 34 * S]]
    c.fill(flag, "#9c1f1b", 412, vary=0.16, edge=0.3)
    c.shade([top + [16 * S, 4 * S], top + [30 * S, 6 * S], top + [27 * S, 22 * S], top + [31 * S, 40 * S], top + [16 * S, 37 * S]], 0.78)
    c.ink(flag, 1.2, closed=True)
    m = top + [15 * S, 20 * S]
    cv2.circle(c.rgb, (int(round(m[0])), int(round(m[1]))), int(5.5 * S), (236, 196, 110), int(1.3 * S), cv2.LINE_AA)
    cv2.line(c.rgb, (int(round(m[0])), int(round(m[1] - 5 * S))), (int(round(m[0])), int(round(m[1] + 5 * S))), (236, 196, 110), int(1.1 * S), cv2.LINE_AA)
    cv2.circle(c.rgb, (int(round(top[0])), int(round(top[1] - 2 * S))), int(3 * S), (236, 196, 110), -1, cv2.LINE_AA)
    c.save("banner")


def font():
    c = Canvas(CW, CH)
    # 성배 샘: 낮은 돌 단 위 넓은 돌 그릇, 초록빛 물, 떠오르는 빛방울
    box(c, 0.36, 0, 6, "#6d6470", "#4a424f", "#352f3a", 420)
    tip = _cyl(c, 0, 0, 9 * S, 4.5 * S, 6, 16, "#5e5763", "#5e5763", 421)
    bc = iso(0, 0, 22)
    rx, ry = 22 * S, 10 * S
    bowl = [bc + [np.cos(t) * rx, np.sin(t) * ry * 0.5 + max(0, np.sin(t)) * 6 * S] for t in np.linspace(0, np.pi * 2, 32, endpoint=False)]
    c.fill(bowl, "#7b727d", 422)
    ell = [bc + [np.cos(t) * rx, np.sin(t) * ry * 0.5] for t in np.linspace(0, np.pi * 2, 32, endpoint=False)]
    c.ink(bowl, 1.2, closed=True)
    water = [bc + [np.cos(t) * rx * 0.82, np.sin(t) * ry * 0.38] for t in np.linspace(0, np.pi * 2, 32, endpoint=False)]
    c.fill(water, "#5fd08a", 423, vary=0.12, edge=0.25)
    c.ink(ell, 1.1, closed=True)
    for k, (dx, dz) in enumerate([(-8, 12), (5, 20), (11, 9), (-2, 28)]):
        q = bc + [dx * S, -dz * S]
        cv2.circle(c.rgb, (int(round(q[0])), int(round(q[1]))), int((1.6 + 0.4 * k) * S), (190, 255, 205), -1, cv2.LINE_AA)
    c.save("font")


def crystal():
    c = Canvas(CW, CH)
    # 마력 수정: 돌 받침 위 보랏빛 수정 무리
    box(c, 0.30, 0, 6, "#4a4650", "#34303a", "#26232b", 430)
    base = iso(0, 0, 6)
    shards = [(-9, 30, -0.25, 5.5), (8, 26, 0.3, 5.0), (0, 46, 0.0, 7.0), (-15, 18, -0.5, 4.0), (15, 16, 0.55, 4.0)]
    shards.sort(key=lambda s: -s[1])
    for i, (dx, h, lean, w) in enumerate(shards):
        b = base + [dx * S, 2 * S]
        t = b + [lean * h * S, -h * S]
        w *= S
        left = [b + [-w, 0], t, b + [0, w * 0.6]]
        right = [b + [0, w * 0.6], t, b + [w, 0]]
        c.fill(left, "#c9a0ff", 431 + i, vary=0.08, edge=0.15)
        c.fill(right, "#6c3fb0", 441 + i, vary=0.08, edge=0.15)
        c.ink([b + [-w, 0], t, b + [w, 0]], 1.0)
        c.ink([t, b + [0, w * 0.6]], 0.7, 0.6)
    c.save("crystal")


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
    import sys
    os.makedirs(OUT, exist_ok=True)
    if "--aura" in sys.argv:  # 버프 건축물 4종만(2026-12-21 전투 개편)
        for f in (drum, banner, font, crystal):
            f()
        print("ok")
        return
    if "--circus" in sys.argv:  # 서커스 설치물 3종만(나머지 그림은 그대로 두려고)
        wall()
        bars()
        tar()
        for f in (chipmine, cage, lamp, dunbell, roulette):
            f()
        print("ok")
        return
    tower()
    spikes()
    altar()
    foreground()
    wall()
    bars()
    tar()
    for f in (chipmine, cage, lamp, dunbell, roulette, drum, banner, font, crystal):
        f()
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
