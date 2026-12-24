#!/usr/bin/env python3
"""픽셀 FX 시트를 만든다(평타·스킬·사망·부활·횃불 등). 그림 파일 없이 수식으로 그린다.
v.0.26 "정돈 픽셀 + 빛" 다듬기 규칙
 - 도트 한 알 = 전장 좌표 2칸(src/ui/fx_layer.gd GRID). 시트는 그 격자에 맞춘 실제 크기로 그리고 게임에서 키우지 않는다.
 - 색은 5~6단 램프(어두운 쪽은 보라, 밝은 쪽은 노랑으로 색상이 흐른다). 디더·반투명 없음. 단은 또렷하게 끊는다.
 - 큰 덩어리에는 1칸짜리 먹선을 둘러 유닛 원화의 잉크선과 맞춘다. 외톨이 점은 지운다.
 - 연기·흙은 밝기 0.62 아래: 빛 번짐 셰이더(fx_glow)가 밝은 색만 번지게 하므로 연기는 빛나지 않는다.
 - 단계: 평타(hit·slash·claw·thump: 작고 짧게) < 스킬(crescent·burst·rend·star·pillar) < 필살기(ult_*).
결과: assets/processed/fx/<이름>.png (가로로 프레임을 이은 띠) + data/fx.json(프레임 수·크기·fps·바닥선)
"""
import json, math, os
import numpy as np
import cv2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/fx")
TAU = math.tau


def hexc(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


# src/ui/fx_layer.gd RAMPS와 같은 값(코드로 그리는 도형·알갱이도 같은 색을 쓴다)
RAMPS = {
    "gold": ["#3a1a1e", "#8a3b1c", "#d97a22", "#ffb93a", "#ffe58a", "#fffbe6"],
    "blood": ["#2b0a20", "#6e1230", "#c2203a", "#ff5546", "#ffab84", "#fff0e2"],
    "fire": ["#3a0f1c", "#8f1f1a", "#e0481a", "#ff8a24", "#ffd257", "#fffbe0"],
    "bone": ["#26263f", "#565a80", "#9aa0c4", "#d3d8ea", "#ffffff"],
    "smoke": ["#1a1418", "#362c33", "#5a4c52", "#7d6d6c", "#9c8c86"],
    "dust": ["#4d352b", "#745740", "#947558", "#a08868"],
    "mist": ["#1b1326", "#3a2c4d", "#5d4a73", "#83709a"],
    "soul": ["#1f1240", "#4a2a8c", "#8354d8", "#b995ff", "#ece0ff", "#ffffff"],
    "leaf": ["#0f2e2a", "#1f6a45", "#4fb456", "#a2ea70", "#eaffc0"],
    "holy": ["#7a5a1e", "#e0b04a", "#fff0a8", "#ffffff"],
}
INK = {"gold": "#22100f", "fire": "#220a12", "blood": "#1c0614", "bone": "#16162a", "smoke": "#0f0b0e",
       "dust": "#170f10", "mist": "#0e0916", "soul": "#120a28", "leaf": "#081c1a", "holy": "#2a1a10"}


def grid(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return xx + 0.5, yy + 0.5


def noise(w, h, cell, seed, tile_x=False):
    r = np.random.default_rng(seed)
    g = r.random((h // cell + 3, w // cell + 3)).astype(np.float32)
    if tile_x:
        g[:, -2:] = g[:, :2]
    big = cv2.resize(g, ((g.shape[1]) * cell, (g.shape[0]) * cell), interpolation=cv2.INTER_CUBIC)
    return np.clip(big[cell:cell + h, cell:cell + w], 0, 1)


def paint(v, ramp, cut=0.1):
    """0~1 밝기 → 램프 색. cut 아래는 투명."""
    cols = np.array([hexc(c) for c in RAMPS[ramp]], np.uint8)
    n = len(cols)
    v = np.nan_to_num(v.astype(np.float32))
    idx = np.clip(np.floor(np.clip((v - cut) / (1 - cut), 0, 0.9999) * n).astype(int), 0, n - 1)
    out = np.zeros((*v.shape, 4), np.uint8)
    out[..., :3] = cols[idx]
    out[..., 3] = np.where(v > cut, 255, 0)
    out[out[..., 3] == 0] = 0
    return out


def over(dst, src):
    """불투명 도트를 위에 얹는다."""
    m = src[..., 3] > 0
    dst[m] = src[m]
    return dst


def ink(img, ramp, diag=False):
    """덩어리 둘레 1칸 먹선(바깥쪽)."""
    a = (img[..., 3] > 0).astype(np.uint8)
    k = np.ones((3, 3), np.uint8) if diag else np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], np.uint8)
    edge = (cv2.dilate(a, k) > 0) & (a == 0)
    img[edge] = (*hexc(INK[ramp]), 255)
    return img


def tidy(img, least=2):
    """least칸보다 작은 외톨이 점을 지운다."""
    a = (img[..., 3] > 0).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(a, connectivity=8)
    for i in range(1, n):
        if st[i, cv2.CC_STAT_AREA] < least:
            img[lab == i] = 0
    return img


def dot(img, x, y, c):
    h, w = img.shape[:2]
    x, y = int(math.floor(x)), int(math.floor(y))
    if 0 <= x < w and 0 <= y < h:
        img[y, x] = (*hexc(c), 255)


# ------------------------------------------------------------------ 모양 재료

def crescent(xx, yy, cx, cy, R, a0, a1, thick, flat=1.0):
    """초승달: 각도 a0(꼬리)~a1(칼끝). 돌려주는 값 = (안에 있나, 꼬리→끝 0~1, 안쪽→바깥 0~1, 안팎 두께 비)."""
    dx, dy = xx - cx, (yy - cy) / flat
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    p = np.mod(ang - a0, TAU) / max(1e-3, (a1 - a0))
    w = thick * np.clip(np.sin(np.clip(p, 0, 1) ** 1.35 * math.pi), 0, 1) ** 0.75
    d = (r - (R - w)) / np.maximum(w, 1e-3)
    inside = (p >= 0) & (p <= 1) & (d >= 0) & (d <= 1) & (w > 0.35)
    return inside, np.clip(p, 0, 1), np.clip(d, 0, 1), r


def star_mask(xx, yy, cx, cy, R, pts, sharp=0.22, rot=0.0):
    """오목한 별(꼭짓점 pts개). 1 = 중심, 0 = 가장자리."""
    dx, dy = xx - cx, yy - cy
    r = np.hypot(dx, dy)
    a = np.mod(np.arctan2(dy, dx) - rot, TAU / pts) / (TAU / pts)
    t = np.abs(a * 2 - 1)            # 0 = 골, 1 = 꼭짓점
    lim = R * (sharp + (1 - sharp) * t ** 3.2)
    return np.clip(1 - r / np.maximum(lim, 1e-3), 0, 1)


def puffs(xx, yy, blobs, light=(-0.45, -0.6)):
    """뭉게 덩어리 여럿: 각 (x, y, r, 온도[, 갉힘 0~1, 갉는 방향]). 왼쪽 위에서 빛을 받은 공처럼 명암을 준다.
    갉힘이 커지면 그 방향에서 둥근 이가 파고들어 초승달로 남다가 사라진다(반투명 대신)."""
    v = np.zeros_like(xx)
    z = np.full_like(xx, -1.0)
    for b in blobs:
        cx, cy, r, h = b[:4]
        if r <= 0.4:
            continue
        nx, ny = (xx - cx) / r, (yy - cy) / r
        d2 = nx * nx + ny * ny
        nz = np.sqrt(np.clip(1 - d2, 0, 1))
        lit = np.clip(nx * light[0] + ny * light[1] + nz * 0.62, 0, 1)
        body = d2 < 1
        if len(b) > 4 and b[4] > 0:
            q, a = b[4], b[5]
            off = 1.75 * (1 - q) * r
            body &= np.hypot(xx - cx - math.cos(a) * off, yy - cy - math.sin(a) * off) > r * (0.8 + 0.28 * q)
        top = body & (cy + nz * r * 0.6 > z)
        z = np.where(top, cy + nz * r * 0.6, z)
        v = np.where(top, np.clip(h * (0.55 + 0.6 * lit), 0.02, 1), v)
    return v


# ------------------------------------------------------------------ 평타: 작고 짧게

def hit(ramp):
    """평타 적중: 네 갈래 작은 별. 하얀 한 칸 → 갈래 → 끝점만 남고 끝(0.13초)."""
    S, N = 25, 4
    xx, yy = grid(S, S)
    c = S / 2
    fr = []
    v = np.where(star_mask(xx, yy, c, c, 8.5, 4, 0.34) > 0, 1.0, 0)
    fr.append(ink(paint(v, ramp), ramp))
    m = star_mask(xx, yy, c, c, 11.5, 4, 0.2)
    fr.append(paint(np.where(m > 0, 0.55 + 0.6 * m ** 0.5, 0), ramp))
    m = star_mask(xx, yy, c, c, 12, 4, 0.13)
    hole = star_mask(xx, yy, c, c, 9, 4, 0.2) > 0.25
    fr.append(paint(np.where((m > 0) & ~hole, 0.66, 0), ramp))
    r = np.hypot(xx - c, yy - c)
    fr.append(paint(np.where((m > 0) & (r > 8.5), 0.42, 0), ramp))
    return fr, 30


def slash(ramp):
    """근접 평타: 얇은 초승달 한 줄."""
    S, N = 36, 5
    xx, yy = grid(S, S)
    spec = [(-1.5, -0.2, 3.2), (-1.55, 1.0, 5.4), (-0.7, 1.35, 4.0), (0.2, 1.45, 2.4), (0.8, 1.5, 1.4)]
    fr = []
    for f, (a0, a1, th) in enumerate(spec):
        ins, p, d, _ = crescent(xx, yy, 13, 18, 16.0 + f * 0.4, a0, a1, th, 1.0)
        v = np.where(ins, [0.98, 0.5 + 0.55 * d, 0.38 + 0.5 * d, 0.62, 0.45][f] * np.ones_like(p), 0)
        fr.append(tidy(paint(v, ramp), 3))
    return fr, 30


def claw(ramp):
    """짐승 평타: 얇은 발톱 자국 세 줄."""
    S, N = 30, 5
    fr = []
    xx, yy = grid(S, S)
    for f in range(N):
        v = np.zeros((S, S), np.float32)
        for i in range(3):
            g = min(1.0, (f + 1.4 - i * 0.35) / 2.0)
            if g <= 0:
                continue
            fade = max(0.0, (f - 1.6) / 3.0)
            # 오른쪽 위에서 왼쪽 아래로 긋는 살짝 휜 줄
            t = np.clip((yy - 4) / 22.0, 0, 1)
            x0 = 21 + (i - 1) * 6.0 - t * 11 + np.sin(t * math.pi) * 2.0
            w = (1.5 if i == 1 else 1.1) * np.abs(np.sin(t * math.pi)) ** 0.7 * (1 - 0.6 * fade)
            m = (np.abs(xx - x0) < w) & (t < g) & (t > fade * 0.9) & (yy > 4) & (yy < 26)
            v = np.where(m, max(0.4, 1.0 - f * 0.17), v)
        fr.append(paint(v, ramp))
    return fr, 30


def thump(ramp):
    """둔기 평타: 짧은 충격 줄 다섯 개가 부채꼴로."""
    S, N = 28, 4
    xx, yy = grid(S, S)
    c = S / 2
    r = np.hypot(xx - c, yy - c)
    a = np.arctan2(yy - c, xx - c)
    fr = []
    for f in range(N):
        v = np.zeros((S, S), np.float32)
        if f == 0:
            m = star_mask(xx, yy, c, c, 9.0, 7, 0.5, 0.3)
            v = np.where(m > 0, 0.7 + 1.2 * m, 0)
        else:
            r0, r1 = [(0, 0), (4, 11), (7.5, 13), (10.5, 13.5)][f]
            for k in range(6):
                q = k * TAU / 6 + 0.3
                da = np.angle(np.exp(1j * (a - q)))
                wide = (1.7 - 0.4 * f) * np.clip(1 - (r - r0) / (r1 - r0), 0.3, 1)
                v = np.where((np.abs(da) * r < wide) & (np.cos(da) > 0) & (r > r0) & (r < r1), [0, 0.86, 0.62, 0.42][f], v)
        fr.append(paint(v, ramp))
    return fr, 30


def bolt(ramp):
    """원거리 평타: 작은 불씨(오른쪽으로). 꼬리는 게임이 알갱이로 단다."""
    W, H, N = 18, 11, 4
    xx, yy = grid(W, H)
    fr = []
    for f in range(N):
        ph = f / N * TAU
        head = np.clip(1 - np.hypot(xx - 12.5, yy - 5.5) / 4.3, 0, 1)
        t = np.clip(xx / 12.0, 0, 1)
        wob = np.sin(xx * 0.8 + ph) * 1.1 * (1 - t)
        tail = (np.abs(yy - 5.5 - wob) < 3.4 * t ** 1.4) & (xx < 13)
        v = np.maximum(np.where(head > 0, 0.45 + 0.8 * head, 0), np.where(tail, 0.2 + 0.42 * t, 0))
        fr.append(paint(v, ramp))
    return fr, 16


def fireball(ramp):
    """불 스킬: 날아가는 큰 불덩이. 먹선 + 뒤로 휘날리는 불길."""
    W, H, N = 40, 24, 4
    xx, yy = grid(W, H)
    fr = []
    for f in range(N):
        ph = f / N * TAU
        t = np.clip(xx / 28.0, 0, 1)
        v = np.zeros((H, W), np.float32)
        for k, (oy, sp, wd) in enumerate([(-4.5, 1.0, 2.6), (0.0, 1.5, 4.2), (4.5, 1.2, 2.6)]):
            wob = np.sin(xx * 0.42 * sp + ph + k * 2) * 2.0 * (1 - t)
            s = 4 + 3 * ((k + f) % 3)
            m = (np.abs(yy - 12 - oy * (0.5 + 0.5 * t) - wob) < wd * np.clip((xx - s) / (28.0 - s), 0, 1) ** 0.9) & (xx > s) & (xx < 30)
            v = np.maximum(v, np.where(m, 0.18 + 0.45 * t, 0))
        d = np.hypot(xx - 28, yy - 12)
        head = np.clip(1 - d / 9.0, 0, 1)
        v = np.maximum(v, np.where(head > 0, 0.36 + 0.95 * np.clip(1 - np.hypot(xx - 29.5, yy - 11) / 9.0, 0, 1), 0))
        fr.append(ink(paint(v, ramp), ramp))
    return fr, 16


def spear(ramp):
    """던진 창(오른쪽으로 날아간다). 자루·쇠 촉·깃."""
    W, H, N = 44, 9, 2
    c = {k: hexc(v) for k, v in {"shaft": "#7a4a24", "hi": "#c08a48", "ink": "#1a1214", "iron": "#dfe3ee", "dk": "#767c96"}.items()}
    st = RAMPS[ramp]
    fr = []
    for f in range(N):
        img = np.zeros((H, W, 4), np.uint8)
        y = H // 2
        img[y - 1:y + 2, 7:35] = (*c["ink"], 255)
        img[y, 7:35] = (*c["shaft"], 255)
        img[y, 9:34:3] = (*c["hi"], 255)
        for i, x in enumerate(range(33, 43)):
            hh = [2, 3, 3, 2, 2, 1, 1, 0, 0, -1][i]
            img[max(0, y - hh - 1):y + hh + 2, x] = (*c["ink"], 255)
            if hh >= 0:
                img[y - hh:y + 1, x] = (*c["iron"], 255)
                img[y + 1:y + hh + 1, x] = (*c["dk"], 255)
        for x in range(2, 9):   # 깃: 프레임마다 떨린다
            hh = 2 - (x + f) % 2
            img[y - hh:y + hh + 1, x] = (*hexc(st[3 if x % 2 else 2]), 255)
        fr.append(ink(img, ramp))
    return fr, 14


# ------------------------------------------------------------------ 스킬: 크고 또렷하게

def big_slash(ramp):
    """근접 스킬: 붓으로 그은 듯한 큰 초승달. 안쪽에 어두운 결이 남고 꼬리부터 갈라져 사라진다."""
    S = 84
    xx, yy = grid(S, S)
    cx, cy = 30.0, 42.0
    dx, dy = xx - cx, yy - cy
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    r1 = np.random.default_rng(5).random(64).astype(np.float32)
    grain = np.interp(r, np.arange(64) * 0.75, r1)        # 반지름마다 다른 붓결
    spec = [(-1.75, -0.6, 8.0, 0.0), (-1.85, 0.9, 15.0, 0.0), (-1.7, 1.75, 17.0, 0.06), (-1.1, 1.85, 14.0, 0.28),
            (-0.4, 1.9, 11.0, 0.45), (0.3, 1.95, 8.0, 0.6), (0.9, 2.0, 5.0, 0.72)]
    fr = []
    for f, (a0, a1, th, er) in enumerate(spec):
        ins, p, d, _ = crescent(xx, yy, cx, cy, 36.0 + f * 0.7, a0, a1, th)
        keep = grain * 0.75 + p * 0.55 > er * 1.15
        heat = [1.0, 1.0, 0.92, 0.8, 0.68, 0.56, 0.45][f]
        v = np.where(ins & keep, (0.16 + 0.95 * d ** 1.1 * (0.5 + 0.5 * p)) * heat, 0)
        if f in (1, 2):                                      # 날 끝 하얀 테
            v = np.where(ins & (d > 0.62) & (p > 0.25), 1.0, v)
        img = tidy(paint(v, ramp), 5)
        fr.append(tidy(ink(img, ramp), 6) if f < 5 else img)
    return fr, 26


def rend(ramp):
    """짐승 스킬: 굵은 발톱 자국 세 줄이 차례로 찢긴다."""
    S, N = 64, 8
    xx, yy = grid(S, S)
    fr = []
    for f in range(N):
        img = np.zeros((S, S, 4), np.uint8)
        for i in range(3):
            g = np.clip((f + 1.2 - i * 0.8) / 1.6, 0, 1)
            if g <= 0:
                continue
            q = np.clip((f - 2.4 - i * 0.4) / 4.0, 0, 1)
            L = 54.0 if i == 1 else 46.0
            y0 = 5.0 if i == 1 else 10.0
            t = np.clip((yy - y0) / L, 0, 1)
            xm = 45 + (i - 1) * 13.0 - t * 26 + np.sin(t * math.pi) * 5.0
            w = (5.0 if i == 1 else 3.8) * np.abs(np.sin(t ** 0.8 * math.pi)) ** 0.8 * (1 - q) ** 0.8
            d = np.abs(xx - xm)
            m = (d < w) & (t < g) & (yy > y0) & (yy < y0 + L)
            v = np.where(m, (1.0 - 0.62 * (d / np.maximum(w, 0.1)) ** 1.6) * (1 - 0.45 * q) - (0.12 if f < 1 else 0) , 0)
            v = np.where(m, np.maximum(v, 0.2), 0)
            over(img, ink(paint(v, ramp), ramp) if q < 0.8 else paint(v, ramp))
        fr.append(tidy(img, 4))
    return fr, 26


def star(ramp):
    """꿰뚫는 스킬 적중: 여덟 갈래 큰 별 → 고리 → 빗살."""
    S = 60
    xx, yy = grid(S, S)
    c = S / 2
    r = np.hypot(xx - c, yy - c)
    fr = []
    for f in range(7):
        if f == 0:
            v = np.where(star_mask(xx, yy, c, c, 19, 4, 0.42) > 0, 1.0, 0)
        elif f in (1, 2):
            R = [0, 28, 29.5][f]
            m = np.maximum(star_mask(xx, yy, c, c, R, 4, 0.2), star_mask(xx, yy, c, c, R * 0.62, 4, 0.3, math.pi / 4))
            v = np.where(m > 0, (0.42 + 0.95 * m ** 0.55) * (1.0 if f == 1 else 0.88), 0)
        else:
            q = (f - 2) / 4.0
            m = star_mask(xx, yy, c, c, 30, 4, 0.16 * (1 - 0.5 * q))
            m2 = star_mask(xx, yy, c, c, 20 + 5 * q, 4, 0.16, math.pi / 4)
            r0 = 6 + 20 * q
            v = np.where(((m > 0) | (m2 > 0)) & (r > r0), 0.8 - 0.4 * q, 0)
            ring = np.abs(r - (9 + 15 * q)) < 1.7 * (1 - q) + 0.35
            v = np.where(ring & (q < 0.9), np.maximum(v, 0.72 - 0.4 * q), v)
        img = paint(v, ramp)
        fr.append(ink(img, ramp) if f < 3 else tidy(img, 3))
    return fr, 26


def burst(ramp, S=72, N=10, seed=11, count=9, spikes=True, fps=24):
    """터짐: 흰 섬광 → 뭉게뭉게 불덩어리 → 식으며 연기로 → 구멍이 나고 사라진다. 먹선 있음."""
    r2 = np.random.default_rng(seed)
    xx, yy = grid(S, S)
    c = S / 2
    R = S * 0.5 - 3
    seeds = []
    for i in range(count):
        a = i * TAU / count + r2.random() * 0.5
        seeds.append((a, 0.5 + 0.2 * r2.random(), 0.2 + 0.13 * r2.random(), r2.random()))
    for i in range(count):                                  # 틈을 메우는 잔 덩어리(크기가 고르면 팝콘처럼 보인다)
        seeds.append((r2.random() * TAU, 0.62 + 0.3 * r2.random(), 0.1 + 0.1 * r2.random(), r2.random()))
    for i in range(count // 2):
        a = r2.random() * TAU
        seeds.append((a, 0.2 * r2.random(), 0.36 + 0.08 * r2.random(), 0.4 + 0.5 * r2.random()))
    fr = []
    for f in range(N):
        t = f / (N - 1)
        img = np.zeros((S, S, 4), np.uint8)
        if f == 0:
            m = star_mask(xx, yy, c, c, R * 0.86, 8, 0.45, 0.2)
            img = ink(paint(np.where(m > 0, 0.58 + 1.5 * m, 0), ramp), ramp)
            fr.append(img)
            continue
        if spikes and f in (1, 2, 3):                       # 뒤로 뻗는 빛살
            m = star_mask(xx, yy, c, c, R * [0, 1.0, 1.05, 1.06][f], 10, [0, 0.5, 0.42, 0.3][f], 0.1)
            rr = np.hypot(xx - c, yy - c)
            v = np.where((m > 0) & (rr > R * [0, 0.2, 0.55, 0.78][f]), [0, 0.8, 0.62, 0.45][f], 0)
            img = paint(v, ramp)
        grow = 1 - (1 - min(1.0, t / 0.4)) ** 2.6
        blobs = []
        for (a, d, s, j) in seeds:
            dd = d * R * (0.35 + 0.65 * grow) + 11.0 * t
            x = c + math.cos(a) * dd
            y = c + math.sin(a) * dd * 0.94 - 7.0 * max(0, t - 0.35) * (0.6 + j)
            rad = s * R * (0.55 + 0.6 * grow) * (1.0 - 0.55 * max(0, t - 0.55) / 0.45)
            heat = np.clip(1.16 - t * (1.45 + 0.5 * j) + 0.25 * (0.5 - d), 0.1, 1.0)
            blobs.append((x, y, rad, heat, np.clip((t - 0.1 - 0.14 * j - 0.3 * d) / 0.42, 0, 1), a + math.pi if d > 0.3 else 0.9))
        v = puffs(xx, yy, blobs)
        smoke = t > 0.48
        body = paint(np.where(v > 0, np.maximum(v, 0.11), 0), ramp, 0.1)
        if smoke:                                           # 끝물: 식은 덩어리는 연기색
            s_img = paint(np.where(v > 0, np.clip(v * 1.3 + 0.3, 0.11, 0.98), 0), "smoke", 0.1)
            cool = v < 0.42
            body[cool] = s_img[cool]
        body = tidy(body, 6)
        over(img, ink(body, ramp))
        fr.append(img)
    return fr, fps


def boom(ramp):
    """작은 터짐(원거리·메인 화면 공용). 64칸."""
    return burst(ramp, 64, 9, 23, 8, True, 24)


def spark(ramp):
    """불똥 별(메인 화면 공용). 32칸."""
    S = 32
    xx, yy = grid(S, S)
    c = S / 2
    r = np.hypot(xx - c, yy - c)
    fr = [ink(paint(np.where(star_mask(xx, yy, c, c, 9, 4, 0.36) > 0, 1.0, 0), ramp), ramp)]
    m = np.maximum(star_mask(xx, yy, c, c, 14.5, 4, 0.2), star_mask(xx, yy, c, c, 8, 4, 0.3, math.pi / 4))
    fr.append(paint(np.where(m > 0, 0.45 + 0.8 * m ** 0.5, 0), ramp))
    m = star_mask(xx, yy, c, c, 15.5, 4, 0.13)
    fr.append(paint(np.where((m > 0) & (r > 3.0), 0.72, 0), ramp))
    fr.append(paint(np.where((m > 0) & (r > 8), 0.55, 0), ramp))
    fr.append(paint(np.where((m > 0) & (r > 12), 0.36, 0), ramp))
    return fr, 30


def pillar(ramp):
    """불기둥(줄 공격·장판): 바닥에서 솟아 갈래로 찢어진다. 바닥선 = 아래에서 4칸."""
    W, H, N = 30, 58, 9
    xx, yy = grid(W, H)
    base = H - 5
    nz = noise(W, H * 3, 6, 17)
    fr = []
    for f in range(N):
        t = f / (N - 1)
        top = [0.35, 0.8, 1.0, 1.0, 0.95, 0.85, 0.7, 0.5, 0.3][f] * (H - 8)
        u = np.clip((base - yy) / top, 0, 1.2)              # 0 = 바닥, 1 = 꼭대기
        sway = np.sin(yy * 0.16 + f * 1.4) * 2.4 * u
        k = [0.75, 1.0, 1.0, 0.95, 0.85, 0.72, 0.58, 0.42, 0.28][f]
        n = nz[(np.arange(H) + f * 7) % (H * 2)]
        img = np.zeros((H, W, 4), np.uint8)
        for (ox, tall, fat, lag) in ((-6.0, 0.42, 0.5, 0.9), (6.5, 0.52, 0.52, 0.3), (0.0, 1.0, 1.0, 0.0)):   # 곁불 둘 → 가운데 큰 불
            uu = np.clip(u / tall, 0, 1.2)
            belly = np.clip(uu * 4.0, 0, 1) ** 0.6 * 0.55 + 0.45      # 바닥은 오므라들고 1/4 높이가 가장 넓다
            wid = 9.5 * fat * k * belly * np.clip(1 - uu, 0, 1) ** 0.62
            edge = wid * (0.6 + 0.8 * n)
            d = np.abs(xx - W / 2 - ox * (1 - 0.3 * uu) - sway * (1 + lag))
            m = (d < edge) & (uu < 1) & (yy <= base)
            v = np.where(m, (1.08 - 0.8 * (d / np.maximum(edge, 0.1)) ** 1.5) * (1.0 - 0.6 * uu) * (1.0 - 0.38 * t) * (1.0 if tall == 1.0 else 0.8), 0)
            over(img, tidy(paint(np.where(m, np.maximum(v, 0.12), 0), ramp), 5))
        fr.append(ink(img, ramp))
    return fr, 20


def dust():
    """흙먼지: 바닥에서 옆으로 퍼지는 뭉게 덩어리(낮고 납작). 바닥선 = 아래에서 3칸."""
    W, H, N = 56, 24, 8
    r2 = np.random.default_rng(3)
    xx, yy = grid(W, H)
    s = [(sgn, 0.12 + 0.88 * r2.random(), 2.0 + 3.0 * r2.random() ** 2, r2.random()) for sgn in (-1, 1) for _ in range(11)]
    fr = []
    for f in range(N):
        t = f / (N - 1)
        q = 1 - (1 - t) ** 2.2 * 0.72                       # 첫 칸부터 어느 정도 퍼져 있어야 알처럼 보이지 않는다
        bl = []
        for (sgn, d, rad, j) in s:
            x = W / 2 + sgn * (4 + d * 20 * q)
            rr = rad * (0.7 + 0.6 * q) * (1.25 - 0.5 * d)
            bl.append((x, H - 4 - rr * 0.6 - 6 * q * j * j, rr, 0.8 + 0.2 * j, np.clip((t - 0.1 - 0.25 * j) / 0.5, 0, 1), 1.2 * sgn if sgn > 0 else math.pi - 1.2))
        v = puffs(xx, yy, bl)
        v = np.where(yy > H - 3, 0, v)
        fr.append(tidy(paint(np.where(v > 0, np.maximum(v, 0.12), 0), "dust"), 3))   # 먹선을 두르면 돌처럼 보여 뺀다
    return fr, 20


def poof():
    """사망: 먹구름이 뭉게뭉게 부풀었다가 구멍이 나며 흩어진다. 48칸(메인 화면 공용)."""
    S, N = 48, 9
    r2 = np.random.default_rng(12)
    xx, yy = grid(S, S)
    s = [(i * TAU / 8 + r2.random() * 0.5, 0.55 + 0.35 * r2.random(), 3.8 + 3.2 * r2.random(), r2.random()) for i in range(8)]
    s += [(r2.random() * TAU, 0.7 + 0.5 * r2.random(), 2.0 + 1.8 * r2.random(), r2.random()) for _ in range(12)] + [(0, 0.05, 7.0, 0.1)]
    fr = []
    for f in range(N):
        t = f / (N - 1)
        q = 1 - (1 - t) ** 2.4 * 0.7
        bl = []
        for (a, d, rad, j) in s:
            x = 24 + math.cos(a) * d * 14 * (0.3 + 0.8 * q)
            y = 27 + math.sin(a) * d * 10 * (0.3 + 0.8 * q) - 8 * t * (0.5 + j)
            rr = rad * (0.6 + 0.55 * q) * (1 - 0.5 * max(0, t - 0.5) / 0.5)
            bl.append((x, y, rr, 0.7 + 0.3 * j, np.clip((t - 0.12 - 0.3 * j) / 0.45, 0, 1), 0.9 + (j - 0.5) * 1.8))
        v = puffs(xx, yy, bl)
        fr.append(ink(tidy(paint(np.where(v > 0, np.maximum(v, 0.12), 0), "mist"), 5), "mist"))
    return fr, 18


def soul():
    """사망: 점 눈을 단 혼불이 흔들리며 올라간다."""
    W, H, N = 16, 32, 10
    xx, yy = grid(W, H)
    fr = []
    for f in range(N):
        t = f / (N - 1)
        cy = 24 - 17 * t
        sw = math.sin(t * 8) * 1.8
        R = 4.6 * (1 - 0.35 * t)
        head = np.hypot(xx - 8 - sw, yy - cy) / R
        u = (yy - cy) / 9.0
        tx = 8 + sw * (1 - u) - np.sin(t * 8 + u * 3) * 1.4 * u
        tail = (np.abs(xx - tx) < R * 0.9 * np.clip(1 - u, 0, 1) ** 0.9) & (u > 0) & (u < 1)
        v = np.where(tail, 0.62 - 0.45 * u, 0)
        v = np.where(head < 1, 0.95 - 0.4 * np.clip(np.hypot(xx - 7 - sw, yy - cy + 1.5) / R, 0, 1.3), v)
        if t > 0.8:
            v = np.where(head < 0.55, 0, v)
        img = paint(v, "soul")
        img = ink(img, "soul") if t < 0.85 else img
        if t < 0.8:
            for s in (-1.6, 1.4):                            # 눈
                for k in (0, 1):
                    dot(img, 8 + sw + s, cy - 0.6 + k, "#1f1240")
        fr.append(img)
    return fr, 14


def summon(ramp):
    """소환·부활: 바닥 인장이 켜지고 빛기둥이 솟았다가 실로 풀린다. 바닥선 = 아래에서 8칸."""
    W, H, N = 40, 64, 10
    xx, yy = grid(W, H)
    gy = H - 9
    fr = []
    for f in range(N):
        t = f / (N - 1)
        e = np.hypot((xx - W / 2) / 18.0, (yy - gy) / 7.0)
        a = np.arctan2((yy - gy) * 2.4, xx - W / 2)
        k = min(1.0, (f + 1) / 2.0)
        fade = 1 - max(0, t - 0.6) / 0.4
        v = np.where((np.abs(e - 0.9 * k) < 0.1), 0.8 * fade, 0)
        v = np.where((np.abs(e - 0.55 * k) < 0.08) & (np.cos(a * 6 + t * 5) > -0.2), 0.62 * fade, v)
        up = [0.1, 0.5, 0.95, 1, 1, 1, 1, 1, 1, 1][f] * (H - 10)
        wid = [3, 8, 11, 10, 8.5, 7, 5, 3.2, 1.8, 0.8][f]
        d = np.abs(xx - W / 2)
        rag = np.random.default_rng(9).random(W)[None, :]        # 꼭대기는 가닥마다 높이가 다르다
        col = (d < wid) & (yy > gy - up * (0.62 + 0.38 * rag)) & (yy <= gy)
        lines = np.sin(xx * 2.0) * 0.5 + 0.5
        top_fade = np.clip((yy - (gy - up)) / (H * 0.45), 0, 1)
        gone = (np.random.default_rng(4).random(W)[None, :] * 0.8 + (1 - top_fade) * 0.5) < t * 0.95
        cv = (1.0 - 0.6 * (d / max(wid, 0.1)) ** 1.4) * (0.5 + 0.5 * top_fade) * (0.85 + 0.15 * lines)
        v = np.where(col & ~gone, np.maximum(cv, 0.2), v)
        if t >= 0.85:
            v = v * 0.75
        fr.append(tidy(paint(v, ramp), 3))
    return fr, 18


def shards(ramp):
    """영구 사망·보스 처치: 유리처럼 깨진 조각(두 면 명암 + 먹선)이 돌며 떨어진다."""
    S, N = 64, 11
    r2 = np.random.default_rng(666)
    xx, yy = grid(S, S)
    bits = [(r2.random() * TAU, 8 + r2.random() * 20, 2.6 + r2.random() * 3.2, r2.random() * TAU, (r2.random() - 0.5) * 9) for _ in range(15)]
    fr = []
    for f in range(N):
        t = f / (N - 1)
        img = np.zeros((S, S, 4), np.uint8)
        if f < 2:
            m = star_mask(xx, yy, 32, 32, [20, 30][f], 6, [0.5, 0.2][f], 0.3)
            img = ink(paint(np.where(m > 0, [1.0, 0.8][f], 0), ramp), ramp)
        for (a, d, s, ro, w) in bits:
            q = 1 - (1 - t) ** 2
            x = 32 + math.cos(a) * d * (0.25 + 1.15 * q)
            y = 32 + math.sin(a) * d * (0.25 + 0.9 * q) + 20 * t * t
            s2 = s * (1 - 0.75 * max(0, t - 0.45) / 0.55)
            c_, s_ = math.cos(ro + w * t), math.sin(ro + w * t)
            u, v_ = (xx - x) * c_ + (yy - y) * s_, -(xx - x) * s_ + (yy - y) * c_
            m = np.abs(u) / max(0.5, s2 * 0.6) + np.abs(v_) / max(0.6, s2 * 1.25) < 1
            val = np.where(m, np.where(u < 0, 0.92, 0.5) * (1 - 0.3 * t), 0)
            over(img, ink(paint(val, ramp), ramp) if s2 > 1.6 else paint(val, ramp))
        fr.append(img)
    return fr, 20


def flame():
    """횃불·화상: 반복하는 불꽃."""
    W, H, N = 16, 24, 6
    xx, yy = grid(W, H)
    fr = []
    for f in range(N):
        ph = f / N * TAU
        up = (22 - yy) / 20.0
        wob = np.sin(yy * 0.55 - ph) * 1.6 * up + np.sin(yy * 0.9 + ph * 2) * 0.6 * up
        wid = 5.2 * np.clip(1 - up, 0, 1) ** 0.72 * (0.9 + 0.12 * math.sin(ph))
        body = np.clip(1 - np.abs(xx - 8 - wob) / np.maximum(wid, 0.01), 0, 1) * (up > 0) * (up < 1)
        v = np.where(body > 0.05, 0.2 + 0.95 * body ** 0.8 * (1.0 - 0.6 * up), 0)
        fr.append(paint(v, "fire"))
    return fr, 12


def ember():
    """떠다니는 불티 한 점(4프레임 깜빡임)."""
    fr = []
    for f in range(4):
        v = np.zeros((4, 4), np.float32)
        v[1:3, 1:3] = [1.0, 0.8, 0.55, 0.8][f]
        if f % 2 == 0:
            v[1, 0] = v[2, 3] = 0.45
        fr.append(paint(v, "fire"))
    return fr, 8


def coin():
    """금화: 도는 동전."""
    S, N = 12, 6
    xx, yy = grid(S, S)
    fr = []
    for f in range(N):
        s = abs(math.cos(f / N * math.pi)) * 0.85 + 0.15
        d = np.hypot((xx - 6) / (5.0 * s), (yy - 6) / 5.0)
        v = np.where(d < 1, 0.55 + 0.45 * np.clip(1 - np.hypot((xx - 4.5) / (3 * s), yy - 4) / 3.5, 0, 1), 0)
        v = np.where((d < 1) & (d > 0.72), 0.3, v)
        fr.append(paint(v.astype(np.float32), "holy"))
    return fr, 12


def tangle(ramp):
    """속박: 붉은 실이 사방에서 감겨 매듭이 된다."""
    W, H, N = 56, 34, 8
    xx, yy = grid(W, H)
    fr = []
    for f in range(N):
        t = f / (N - 1)
        img = np.zeros((H, W, 4), np.uint8)
        g = min(1.0, (f + 1) / 4.0)
        for i in range(4):
            n = 90
            tilt = [-0.35, 0.3, -0.12, 0.15][i]
            s0 = i * 1.4
            R = 25 - 9 * g - i * 1.5
            v = np.zeros((H, W), np.float32)
            for k in range(int(n * g)):
                a = s0 + k / n * TAU * 0.95
                x = W / 2 + math.cos(a) * R
                y = H / 2 + 3 + math.sin(a) * R * 0.36 + math.cos(a) * R * tilt
                xi, yi = int(x), int(y)
                if 0 <= xi < W - 1 and 0 <= yi < H - 1:
                    v[yi:yi + 2, xi:xi + 2] = np.maximum(v[yi:yi + 2, xi:xi + 2], (0.78 if math.sin(a) > 0 else 0.42) * (1 - 0.3 * t))
            if f < 6:
                over(img, ink(paint(v, ramp), ramp))
            else:
                over(img, paint(v, ramp))
        if f >= 6:                                           # 풀리며 성기게
            img[(np.floor(xx + yy * 0.5) % 3 < (f - 5)).astype(bool)] = 0
        fr.append(tidy(img, 2))
    return fr, 20


# ------------------------------------------------------------------ 필살기: 가장 크게(72악마 전용 연출은 나중에)

def ult_burst(ramp):
    return burst(ramp, 116, 12, 91, 12, True, 22)


def ult_gather(ramp):
    """필살기 모으기: 불티가 소용돌이쳐 빨려 들고 심이 별로 자란다(0.3초)."""
    S, N = 72, 9
    xx, yy = grid(S, S)
    c = S / 2
    fr = []
    for f in range(N):
        t = f / (N - 1)
        v = np.zeros((S, S), np.float32)
        for i in range(12):
            a = i * TAU / 12 + t * 2.0 + (0.3 if i % 2 else 0)
            d = 34 * (1 - t ** 0.75) * (1.0 if i % 2 else 0.78) + 2
            for k in range(7):                               # 휘어진 꼬리
                aa, dd = a - k * 0.075, d + k * 1.7
                x, y = c + math.cos(aa) * dd, c + math.sin(aa) * dd * 0.8
                w = 1.7 - k * 0.2
                v = np.maximum(v, np.where(np.hypot(xx - x, yy - y) < w, 1.0 - k * 0.12, 0))
        if f > 0:
            m = star_mask(xx, yy, c, c, 5 + 17 * t, 4, 0.36, t * 0.8)
            v = np.maximum(v, np.where(m > 0, 0.7 + 0.5 * m, 0))
        fr.append(tidy(paint(v, ramp), 2))
    return fr, 28


def shock(ramp, W=150, H=70, N=9):
    """바닥 충격파: 앞면이 톱니처럼 솟은 납작한 고리 + 안쪽 금."""
    xx, yy = grid(W, H)
    cx, cy = W / 2, H * 0.56
    dx, dy = xx - cx, (yy - cy) * 2.1
    e = np.hypot(dx, dy)
    a = np.arctan2(dy, dx)
    r2 = np.random.default_rng(8)
    teeth = np.interp(np.mod(a, TAU), np.linspace(0, TAU, 49), np.append(r2.random(48), 0.5))
    cr = [(r2.random() * TAU, 0.5 + 0.5 * r2.random()) for _ in range(9)]
    M = W / 2 - 6
    fr = []
    for f in range(N):
        t = f / (N - 1)
        R = M * (0.18 + 0.82 * (1 - (1 - t) ** 2.4))
        wid = (M * 0.17) * (1 - t) ** 0.8 + 1.0
        q = (R - e) / wid                                    # 0 = 바깥 앞면
        lim = 0.45 + 0.75 * teeth
        m = (q > -0.12 * teeth) & (q < lim)
        v = np.where(m, (1.0 - 0.7 * np.clip(q / np.maximum(lim, 0.1), 0, 1)) * (1 - 0.5 * t), 0)
        img = paint(np.where(m, np.maximum(v, 0.12), 0), ramp)
        if f < N - 2:
            img = ink(img, ramp)
        crack = np.zeros((H, W, 4), np.uint8)                # 바닥 금
        for (ca, cl) in cr:
            for k in np.linspace(0.1, cl * min(1, t * 3 + 0.2), 40):
                if k < max(0, t - 0.55) * 1.6:
                    continue
                aa = ca + 0.16 * math.sin(k * 17 + ca * 5)
                x, y = cx + math.cos(aa) * k * M * 0.8, cy + math.sin(aa) * k * M * 0.8 / 2.1
                dot(crack, x, y, RAMPS[ramp][3 if t < 0.35 else (2 if t < 0.65 else 1)])
        base = crack.copy()
        over(base, img)
        fr.append(tidy(base, 2))
    return fr, 24


def save(name, frames, fps, info, loop=False, foot=0):
    strip = np.concatenate(frames, axis=1)
    cv2.imwrite(os.path.join(OUT, name + ".png"), cv2.cvtColor(strip, cv2.COLOR_RGBA2BGRA))
    h, w = frames[0].shape[:2]
    info[name] = {"frames": len(frames), "w": w, "h": h, "fps": fps, "loop": loop}
    if foot:   # 바닥에서 솟는 시트: 아래에서 foot칸이 발 자리
        info[name]["foot"] = foot
    base = name.replace("_ally", "").replace("_enemy", "")
    if base in GLOW:   # 메인 화면(fx.gd를 바로 쓰는 곳)용 원형 빛. 전장은 fx_layer가 모양대로 번지게 한다.
        col, gk = GLOW[base]
        info[name]["glow"] = col if col is not None else TEAM_GLOW["enemy" if name.endswith("_enemy") else "ally"]
        info[name]["gk"] = gk


TEAM_GLOW = {"ally": [1.0, 0.68, 0.28], "enemy": [1.0, 0.28, 0.2]}
GLOW = {"spark": (None, 0.8), "boom": (None, 0.9), "summon": (None, 0.7), "soul": ([0.62, 0.42, 1.0], 0.9),
        "shards": ([1.0, 0.3, 0.25], 0.8), "coin": ([1.0, 0.85, 0.4], 0.5)}


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {}

    def put(name, res, loop=False, foot=0):
        save(name, res[0], res[1], info, loop, foot)

    for team, ramp, hot in (("ally", "gold", "fire"), ("enemy", "blood", "blood")):
        put(f"hit_{team}", hit(ramp))
        put(f"slash_{team}", slash(ramp))
        put(f"claw_{team}", claw(ramp))
        put(f"thump_{team}", thump(ramp))
        put(f"bolt_{team}", bolt("fire" if team == "ally" else "soul"), loop=True)
        put(f"spear_{team}", spear(ramp), loop=True)
        put(f"big_slash_{team}", big_slash(ramp))
        put(f"rend_{team}", rend(ramp))
        put(f"star_{team}", star("bone" if team == "ally" else "blood"))
        put(f"crash_{team}", star(ramp))
        put(f"fireball_{team}", fireball(hot), loop=True)
        put(f"burst_{team}", burst(hot))
        put(f"pillar_{team}", pillar(hot), foot=5)
        put(f"shock_{team}", shock(ramp))
        put(f"shock_s_{team}", shock(ramp, 92, 44, 8))
        put(f"tangle_{team}", tangle("blood" if team == "ally" else "soul"))
        put(f"spark_{team}", spark(ramp))
        put(f"boom_{team}", boom(ramp))
        put(f"summon_{team}", summon(ramp), foot=9)
        put(f"ult_burst_{team}", ult_burst(hot))
        put(f"ult_gather_{team}", ult_gather(hot))
    put("summon_soul", summon("soul"), foot=9)
    put("burst_soul", burst("soul", 64, 9, 31, 8))
    put("dust", dust(), foot=3)
    put("poof", poof())
    put("soul", soul())
    put("flame", flame(), loop=True, foot=2)
    put("ember", ember(), loop=True)
    put("coin", coin(), loop=True)
    put("shards", shards("blood"))
    put("shards_gold", shards("gold"))
    # 안 쓰는 옛 시트는 지운다
    for fn in os.listdir(OUT):
        if fn.split(".")[0] not in info:
            os.remove(os.path.join(OUT, fn))
    json.dump(info, open(os.path.join(ROOT, "data/fx.json"), "w"), indent=1)
    # 확인용 시트
    rows = []
    for k in info:
        im = cv2.imread(os.path.join(OUT, k + ".png"), cv2.IMREAD_UNCHANGED)
        im = cv2.resize(im, None, fx=2, fy=2, interpolation=cv2.INTER_NEAREST)
        bg = np.full((im.shape[0] + 8, 1800, 3), 44, np.uint8)
        w = min(im.shape[1], 1800)
        a = im[:, :w, 3:4] / 255.0
        bg[4:4 + im.shape[0], :w] = bg[4:4 + im.shape[0], :w] * (1 - a) + im[:, :w, :3] * a
        rows.append(bg)
        if im.shape[1] > 1800:
            print("넘침", k)
    cv2.imwrite("/tmp/fx_sheet.png", np.concatenate(rows, axis=0))
    print(len(info), "sheets")


if __name__ == "__main__":
    main()
