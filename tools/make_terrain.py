#!/usr/bin/env python3
"""지형 칸 그림 11종(명세 9절): 잉크 선 + 수채 면, 전장 배경(make_bg.py)과 같은 결.
결과: assets/processed/terrain/<종류>.png (2배 크기 RGBA, 게임에서는 0.5 × 맵 배율로 놓는다)
캔버스 160×200: 칸 마름모는 아래쪽 (80,120)-(160,160)-(80,200)-(0,160). 위 120px은 솟은 것(엄폐·가시·높은 단) 자리.
추가: crumble_hole(무너진 구멍), rotor_dial(회전 판 가운데 원판, 480×480 원, 게임에서 세로 절반으로 눌러 돌린다).
난수는 시드 고정.
"""
import os, sys, math
import numpy as np
import cv2

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_bg as mb

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/terrain")
CW, CH = 160, 200
TOP, RIGHT, BOT, LEFT = np.array([80., 120.]), np.array([160., 160.]), np.array([80., 200.]), np.array([0., 160.])
hexc = mb.hexc
mb.S = 1  # 선 굵기·물감 고임을 칸 크기에 맞춘다


def canvas(w=CW, h=CH):
    return np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32)


def fill(img, alpha, pts, color, vary=0.2, edge=0.25, seed=None, a=1.0):
    m = mb.poly_mask(pts, img.shape[0], img.shape[1])
    mb.wash(img, m, hexc(color) if isinstance(color, str) else color, vary=vary, edge=edge, seed=seed)
    np.maximum(alpha, m * a, out=alpha)
    return m


def line(img, alpha, pts, width=1.4, jitter=0.6, color=None, a=0.9, closed=False):
    layer = np.zeros_like(img)
    lay_a = np.zeros(img.shape[:2], np.float32)
    mb.ink_line(img, pts, width=width, jitter=jitter, alpha=a, color=mb.INK if color is None else hexc(color), closed=closed)
    # 선이 놓인 자리도 보이게(알파): 선을 한 번 더 그어 마스크로 쓴다
    m = np.zeros(img.shape[:2], np.uint8)
    p = [np.round(np.array(q)).astype(int) for q in pts] + ([np.round(np.array(pts[0])).astype(int)] if closed else [])
    for u, v in zip(p[:-1], p[1:]):
        cv2.line(m, tuple(u), tuple(v), 255, max(1, int(width + 1)), cv2.LINE_AA)
    np.maximum(alpha, m.astype(np.float32) / 255.0 * a, out=alpha)


def at(u, v, lift=0.0):
    """칸 안 좌표(u,v ∈ 0..1, 마름모 위 꼭짓점이 (0,0)) → 캔버스 좌표. lift는 위로 솟는 px."""
    p = TOP + (RIGHT - TOP) * u + (LEFT - TOP) * v
    return p - np.array([0, lift])


def diamond(lift=0.0, inset=0.0):
    i = inset
    return [at(i, i, lift), at(1 - i, i, lift), at(1 - i, 1 - i, lift), at(i, 1 - i, lift)]


def save(name, img, alpha):
    a = cv2.GaussianBlur(alpha, (0, 0), 0.5)
    rgba = np.dstack([np.clip(img[..., ::-1], 0, 255), np.clip(a * 255, 0, 255)]).astype(np.uint8)
    cv2.imwrite(os.path.join(OUT, name + ".png"), rgba)


def block(img, alpha, lift, top_col, left_col, right_col, inset=0.0, seed=1):
    """솟은 덩어리: 두 옆면 + 윗면."""
    t = diamond(lift, inset)
    b = diamond(0, inset)
    fill(img, alpha, [b[3], b[2], t[2], t[3]], left_col, seed=seed)
    fill(img, alpha, [b[2], b[1], t[1], t[2]], right_col, seed=seed + 1)
    fill(img, alpha, t, top_col, seed=seed + 2)
    line(img, alpha, t, closed=True)
    line(img, alpha, [t[3], b[3], b[2], b[1], t[1]])
    line(img, alpha, [t[2], b[2]])
    return t


def high():
    img, al = canvas()
    t = block(img, al, 18, "#b49c7a", "#6e5c4c", "#54463c", seed=3)
    # 윗면 테두리 금빛 띠(사거리 +1 단)
    line(img, al, diamond(18, 0.12), width=1.2, color="#C9A24A", a=0.8, closed=True)
    return img, al


def spikes():
    img, al = canvas()
    fill(img, al, diamond(0, 0.04), "#4a3434", seed=5)
    line(img, al, diamond(0, 0.04), width=1.0, a=0.6, closed=True)
    r = np.random.default_rng(11)
    pts = [(u, v) for u in (0.2, 0.45, 0.7) for v in (0.2, 0.45, 0.7)]
    pts.sort(key=lambda q: q[0] + q[1])
    for (u, v) in pts:
        u += (r.random() - 0.5) * 0.08
        v += (r.random() - 0.5) * 0.08
        base = at(u, v)
        h = 22 + r.random() * 10
        tip = base - np.array([0, h])
        l, rr = base + np.array([-7, 0]), base + np.array([7, 0])
        fill(img, al, [l, tip, base + np.array([0, 3])], "#b8b0a8", vary=0.15, seed=int(u * 100))
        fill(img, al, [tip, rr, base + np.array([0, 3])], "#6e6660", vary=0.15, seed=int(v * 100))
        line(img, al, [l, tip, rr], width=1.0, jitter=0.3)
        # 끝에 핏자국
        cv2.circle(img, tuple(np.round(tip + np.array([0, 4])).astype(int)), 2, tuple(float(c) for c in hexc("#8E1F1B")), -1, cv2.LINE_AA)
    return img, al


def cover():
    """칩 더미 엄폐: 카지노 칩 기둥 셋."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.08), "#2a2224", seed=7, a=0.6)
    stacks = [((0.3, 0.55), 52, "#8E1F1B"), ((0.6, 0.3), 64, "#1c1a20"), ((0.62, 0.68), 40, "#C9A24A")]
    stacks.sort(key=lambda s: s[0][0] + s[0][1])
    for (u, v), h, col in stacks:
        c = at(u, v)
        rx, ry = 20, 9
        n = int(h / 7)
        for k in range(n):
            y = c[1] - k * 7
            body = cv2.ellipse2Poly((int(c[0]), int(y)), (rx, ry), 0, 0, 180, 10)
            top = cv2.ellipse2Poly((int(c[0]), int(y - 6)), (rx, ry), 0, 180, 360, 10)
            pts = list(body) + list(top)
            fill(img, al, pts, col, vary=0.12, edge=0.1, seed=k + h)
            line(img, al, list(body), width=0.8, jitter=0.2, a=0.7)
            # 칩 옆 흰 줄무늬
            for s in (-0.6, 0.0, 0.6):
                x = c[0] + s * rx
                cv2.line(img, (int(x), int(y - 2)), (int(x), int(y - 5)), tuple(float(q) for q in hexc("#e8dfcf")), 2, cv2.LINE_AA)
        topc = (int(c[0]), int(c[1] - (n - 1) * 7 - 6))
        mtop = np.zeros_like(al)
        cv2.ellipse(mtop, topc, (rx, ry), 0, 0, 360, 1.0, -1, cv2.LINE_AA)
        mb.wash(img, mtop, hexc(col) * 1.25, vary=0.1, edge=0.15, seed=h)
        np.maximum(al, mtop, out=al)
        line(img, al, list(cv2.ellipse2Poly(topc, (rx, ry), 0, 0, 360, 12)), width=1.0, jitter=0.2)
        line(img, al, list(cv2.ellipse2Poly(topc, (rx // 2, ry // 2), 0, 0, 360, 20)), width=0.8, jitter=0.2, color="#e8dfcf", a=0.7)
    return img, al


def floatc():
    """부유칸: 룬이 새겨진 옅은 청록 석판(떠오르면 게임에서 들어 올린다)."""
    img, al = canvas()
    t = block(img, al, 8, "#8fb8c0", "#4a6670", "#3a5058", inset=0.06, seed=13)
    c = at(0.5, 0.5, 8)
    ring = cv2.ellipse2Poly((int(c[0]), int(c[1])), (34, 17), 0, 0, 360, 10)
    line(img, al, list(ring), width=1.2, color="#dff6ff", a=0.85, closed=True)
    tri = [c + np.array([math.cos(a) * 20, math.sin(a) * 10]) for a in (-math.pi / 2, math.pi / 6, 5 * math.pi / 6)]
    line(img, al, tri, width=1.0, color="#dff6ff", a=0.8, closed=True)
    return img, al


def pool():
    """술 웅덩이: 호박색 물웅덩이, 가장자리 거품."""
    img, al = canvas()
    c = at(0.5, 0.5)
    r = np.random.default_rng(17)
    pts = []
    for k in range(18):
        a = k / 18 * 2 * math.pi
        rr = 1.0 + (r.random() - 0.5) * 0.25
        pts.append(c + np.array([math.cos(a) * 62 * rr, math.sin(a) * 30 * rr]))
    fill(img, al, pts, "#9c5a22", vary=0.3, edge=0.5, seed=19)
    line(img, al, pts, width=1.0, jitter=0.5, a=0.7, closed=True)
    for k in range(5):
        p = c + np.array([(r.random() - 0.5) * 70, (r.random() - 0.5) * 30])
        cv2.ellipse(img, tuple(np.round(p).astype(int)), (int(8 + r.random() * 10), 3), 0, 0, 360, tuple(float(q) for q in hexc("#f0c070")), 1, cv2.LINE_AA)
    return img, al


def scale():
    """저울 발판: 놋쇠 접시."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.06), "#3a2e26", seed=23, a=0.9)
    c = at(0.5, 0.5, 6)
    fill(img, al, list(cv2.ellipse2Poly((int(c[0]), int(c[1] + 6)), (54, 26), 0, 0, 180, 10)) + list(cv2.ellipse2Poly((int(c[0]), int(c[1])), (54, 26), 0, 180, 360, 10)), "#7a5a2a", seed=29)
    top = list(cv2.ellipse2Poly((int(c[0]), int(c[1])), (54, 26), 0, 0, 360, 8))
    fill(img, al, top, "#c8a25a", vary=0.18, seed=31)
    line(img, al, top, width=1.2, closed=True)
    line(img, al, list(cv2.ellipse2Poly((int(c[0]), int(c[1])), (36, 17), 0, 0, 360, 12)), width=0.9, color="#5a4020", a=0.7, closed=True)
    return img, al


def elevator():
    """엘리베이터: 쇠 격자 원판 + 보랏빛 화살표 테."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.05), "#2a2430", seed=37)
    c = at(0.5, 0.5, 2)
    disc = list(cv2.ellipse2Poly((int(c[0]), int(c[1])), (56, 27), 0, 0, 360, 8))
    fill(img, al, disc, "#5a4a6a", seed=41)
    line(img, al, disc, width=1.2, closed=True)
    for k in range(-3, 4):
        x = c[0] + k * 14
        hh = 27 * math.sqrt(max(0, 1 - (k * 14 / 56) ** 2))
        line(img, al, [np.array([x, c[1] - hh]), np.array([x, c[1] + hh])], width=0.7, jitter=0.2, a=0.6)
    line(img, al, list(cv2.ellipse2Poly((int(c[0]), int(c[1])), (44, 21), 0, 200, 340, 10)), width=1.4, color="#c9a2f0", a=0.9)
    return img, al


def vent():
    """환풍구: 쇠창살 + 바람 자국(방향 화살표는 게임에서 그린다)."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.08), "#30343a", seed=43)
    line(img, al, diamond(0, 0.08), width=1.2, closed=True)
    for k in range(1, 7):
        u = k / 7
        line(img, al, [at(0.12 + u * 0.76 - 0.04, 0.14), at(0.12 + u * 0.76 - 0.04, 0.86)], width=1.6, jitter=0.2, a=0.85)
    return img, al


def dark():
    """어둠: 검보라 안개 얼룩(유닛 위에는 게임이 옅은 안개를 덧그린다)."""
    img, al = canvas()
    m = mb.poly_mask(diamond(0, -0.02), CH, CW)
    m = cv2.GaussianBlur(m, (0, 0), 6)
    n = mb.fbm(CH, CW, base=5, octaves=3, seed=47)
    a = np.clip(m * (0.7 + 0.5 * (n - 0.5)), 0, 0.92)
    img[:] = hexc("#0d0812")[None, None, :] * (0.8 + 0.4 * n[..., None])
    np.maximum(al, a, out=al)
    return img, al


def rotor():
    """회전 판 칸: 빨강·검정 룰렛 칸(가운데 원판은 rotor_dial)."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.03), "#6a1c1a", seed=53)
    line(img, al, diamond(0, 0.03), width=1.1, color="#C9A24A", a=0.8, closed=True)
    line(img, al, diamond(0, 0.16), width=0.8, color="#C9A24A", a=0.5, closed=True)
    return img, al


def rotor_dial():
    """3×3 회전 판 가운데 원판(게임에서 돌린다): 480×240 마름모 안 타원."""
    w, h = 480, 480
    img, al = np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32)
    c = (w // 2, h // 2)
    for k in range(16):
        a0, a1 = k * 22.5, (k + 1) * 22.5
        pts = [np.array(c, float)] + [np.array([c[0] + math.cos(math.radians(a)) * 150, c[1] + math.sin(math.radians(a)) * 150]) for a in np.linspace(a0, a1, 6)]
        fill(img, al, pts, "#8E1F1B" if k % 2 == 0 else "#18141a", vary=0.12, edge=0.1, seed=60 + k)
    line(img, al, list(cv2.ellipse2Poly(c, (150, 150), 0, 0, 360, 4)), width=2.0, color="#C9A24A", a=0.9, closed=True)
    line(img, al, list(cv2.ellipse2Poly(c, (40, 40), 0, 0, 360, 8)), width=1.6, color="#C9A24A", a=0.9, closed=True)
    m = np.zeros_like(al)
    cv2.ellipse(m, c, (40, 40), 0, 0, 360, 1.0, -1, cv2.LINE_AA)
    mb.wash(img, m, hexc("#C9A24A"), vary=0.2, seed=77)
    return img, al


def crumble():
    """무너지는 바닥: 금 간 돌판."""
    img, al = canvas()
    fill(img, al, diamond(0, 0.02), "#6e5e50", seed=83)
    line(img, al, diamond(0, 0.02), width=1.0, a=0.7, closed=True)
    r = np.random.default_rng(89)
    for k in range(4):
        p = at(0.5, 0.5)
        pts = [p]
        ang = k * math.pi / 2 + r.random() * 0.6
        for s in range(4):
            ang += (r.random() - 0.5) * 0.9
            p = p + np.array([math.cos(ang) * 11, math.sin(ang) * 5.5])
            pts.append(p)
        line(img, al, pts, width=1.0, jitter=0.4, a=0.85)
    return img, al


def crumble_hole():
    img, al = canvas()
    fill(img, al, diamond(0, 0.02), "#060405", vary=0.1, edge=-0.3, seed=97)
    t = diamond(0, 0.02)
    fill(img, al, [t[0], t[1], t[1] + np.array([0, 14]), t[0] + np.array([0, 14])], "#2a2220", seed=99)
    fill(img, al, [t[3], t[0], t[0] + np.array([0, 14]), t[3] + np.array([0, 14])], "#3a302a", seed=101)
    line(img, al, t, width=1.4, closed=True)
    return img, al


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("high", high), ("spikes", spikes), ("cover", cover), ("float", floatc), ("pool", pool),
                     ("scale", scale), ("elevator", elevator), ("vent", vent), ("dark", dark), ("rotor", rotor),
                     ("crumble", crumble), ("crumble_hole", crumble_hole), ("rotor_dial", rotor_dial)):
        mb.rng = np.random.default_rng(abs(hash(name)) % 1000 if False else sum(map(ord, name)))
        img, al = fn()
        save(name, img, al)
    # 한눈에 보기
    tiles = [cv2.imread(os.path.join(OUT, n + ".png"), cv2.IMREAD_UNCHANGED) for n in
             ("high", "spikes", "cover", "float", "pool", "scale", "elevator", "vent", "dark", "rotor", "crumble", "crumble_hole")]
    sheet = np.full((CH, CW * len(tiles), 3), 60, np.uint8)
    for i, t in enumerate(tiles):
        a = t[..., 3:4] / 255.0
        sheet[:, i * CW:(i + 1) * CW] = (sheet[:, i * CW:(i + 1) * CW] * (1 - a) + t[..., :3] * a).astype(np.uint8)
    cv2.imwrite("/tmp/terrain_sheet.png", sheet)
    print("ok")


if __name__ == "__main__":
    main()
