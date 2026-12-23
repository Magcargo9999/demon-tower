#!/usr/bin/env python3
"""픽셀 FX 시트를 만든다(평타·스킬·사망·부활·횃불 등). 그림 파일 없이 수식으로 그린다.
규칙(pixelcore에서 가져온 것): 낮은 해상도에서 그리고 정수 배율로만 키운다, 색은 4~5단 램프만 쓴다,
난수는 시드 고정. v.0.25 정돈(A2안): 디더 점무늬를 빼고 램프 단을 또렷하게 끊는다. 빛 번짐은 그림에 굽지 않고
게임이 가산 합성으로 얹는다(fx.json의 glow·gk → src/ui/fx.gd).
결과: assets/processed/fx/<이름>.png (가로로 프레임을 이은 띠) + fx.json(프레임 수·크기·fps)
"""
import json, math, os
import numpy as np
import cv2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/fx")
rng = np.random.default_rng(7)
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16.0


def hexc(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


RAMPS = {
    "gold": ["#5b2a12", "#c8782a", "#ffcf5c", "#fff6d8"],
    "blood": ["#3d0f24", "#a4222a", "#ff6a4c", "#ffe4d6"],
    "fire": ["#5a1410", "#d9481f", "#ff9a2e", "#ffe37a", "#fffbe6"],
    "bone": ["#3b3f5c", "#8f97b8", "#dfe3ee", "#ffffff"],
    "smoke": ["#120e10", "#3a2f36", "#75676b", "#c9bdb4"],
    "soul": ["#2a1a4a", "#6a3fb0", "#b58cff", "#f2e8ff"],
    "holy": ["#7a5a1e", "#e0b04a", "#fff0a8", "#ffffff"],
}


def quant(v, ramp, cut=0.12, dither=0.0):
    """0~1 밝기 → 램프 색. cut 아래는 투명. dither>0이면 단 사이를 바이어 디더로 잇는다(기본 끔)."""
    h, w = v.shape
    cols = np.array([hexc(c) for c in RAMPS[ramp]], np.float32)
    n = len(cols)
    by = np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w]
    v = np.nan_to_num(v.astype(np.float32))
    x = np.clip((v - cut) / (1 - cut), 0, 0.9999) * n
    idx = np.floor(x + (by - 0.5) * 0.9 * dither).astype(int)
    idx = np.clip(idx, 0, n - 1)
    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = cols[idx]
    out[..., 3] = np.where(v > cut + (by - 0.5) * 0.06 * dither, 255, 0)
    return out


def grid(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return xx + 0.5, yy + 0.5


def noise(w, h, cell, seed):
    r = np.random.default_rng(seed)
    g = r.random((h // cell + 2, w // cell + 2)).astype(np.float32)
    return cv2.resize(g, (w, h), interpolation=cv2.INTER_LINEAR)


def slash(ramp):
    """근접 평타: 초승달 베기가 지나간다."""
    W = H = 48; N = 6
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        cx, cy = 20.0, 26.0
        dx, dy = xx - cx, yy - cy
        r = np.hypot(dx, dy)
        ang = np.arctan2(dy, dx)
        head = -1.9 + t * 3.3           # 칼끝 각도
        tail = head - (1.7 - t * 0.9)   # 꼬리
        a = (ang - tail) / (head - tail)
        inarc = (a > 0) & (a < 1)
        thick = 9.0 * np.clip(np.sin(np.clip(a, 0, 1) * math.pi), 0, 1) ** 0.7 * (1.0 - 0.55 * t)
        rad = 15.5 + 2.5 * t
        band = np.clip(1 - np.abs(r - rad) / np.maximum(thick, 0.01), 0, 1)
        v = band * inarc * (0.45 + 0.55 * np.clip(a, 0, 1)) * (1.0 - 0.75 * t ** 2.2)
        frames.append(quant(v ** 0.8, ramp, cut=0.16))
    return frames, 30


def thrust(ramp):
    """중거리 평타: 곧게 찌르는 줄기."""
    W, H, N = 64, 16, 5
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        head = 14 + t * 50
        tail = max(2, head - 44 * (1 - t * 0.5))
        inx = (xx > tail) & (xx < head)
        prog = np.clip((xx - tail) / max(1.0, head - tail), 0, 1)
        thick = (1.0 + 4.2 * prog ** 2) * (1 - 0.5 * t)
        v = np.clip(1 - np.abs(yy - 8) / thick, 0, 1) * inx * (0.35 + 0.65 * prog) * (1 - 0.6 * t ** 2)
        frames.append(quant(v, ramp, cut=0.14))
    return frames, 30


def spark(ramp):
    """맞은 자리: 별 모양 불똥."""
    W = H = 32; N = 5
    xx, yy = grid(W, H)
    dx, dy = xx - 16, yy - 16
    r = np.hypot(dx, dy); ang = np.arctan2(dy, dx)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        spikes = np.abs(np.cos(ang * 2.0 + 0.4)) ** 6 + 0.6 * np.abs(np.cos(ang * 2.0 + 0.4 + math.pi / 4)) ** 10
        reach = 7 + 10 * t ** 0.6
        core = np.clip(1 - r / (8.0 * (1 - t) + 0.5), 0, 1) ** 0.6
        ray = np.clip(1 - r / (reach * (0.3 + spikes)), 0, 1) ** 0.7 * np.clip((r - reach * 0.5 * t) / 2.0, 0, 1)
        v = np.maximum(core * (1 - t), ray * (1 - t ** 1.5))
        frames.append(quant(v, ramp, cut=0.2))
    return frames, 30


def boom(ramp):
    """스킬 적중: 터지는 고리 + 파편."""
    W = H = 64; N = 8
    xx, yy = grid(W, H)
    dx, dy = xx - 32, yy - 32
    r = np.hypot(dx, dy); ang = np.arctan2(dy, dx)
    nz = noise(W, H, 4, 3)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        rad = 5 + 24 * (1 - (1 - t) ** 2.2)
        wid = 6.5 * (1 - t) + 1.2
        ring = np.clip(1 - np.abs(r - rad) / wid, 0, 1)
        flash = np.clip(1 - r / (16 * (1 - t * 1.6) + 0.01), 0, 1) if t < 0.6 else 0
        teeth = 0.75 + 0.25 * np.cos(ang * 9)
        v = np.maximum(ring * teeth * (1 - t ** 1.8), flash) * (0.7 + 0.5 * nz)
        frames.append(quant(v, ramp, cut=0.2))
    return frames, 24


def bolt(ramp):
    """원거리 평타: 꼬리 달린 불덩이(오른쪽으로 날아간다). 반복 재생."""
    W, H, N = 32, 16, 4
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        ph = f / N * math.tau
        head = np.clip(1 - np.hypot(xx - 24, yy - 8) / 5.0, 0, 1)
        wob = np.sin(xx * 0.7 + ph) * 1.4
        tail = np.clip(1 - np.abs(yy - 8 - wob * (1 - xx / 26)) / (0.6 + 3.2 * (xx / 24) ** 1.5), 0, 1) * (xx < 24) * (xx / 24) ** 1.2
        v = np.maximum(head ** 0.6, tail * 0.8)
        frames.append(quant(v, ramp, cut=0.18))
    return frames, 16


def poof():
    """사망: 먹물 연기가 흩어진다."""
    W = H = 48; N = 8
    xx, yy = grid(W, H)
    frames = []
    blobs = [(rng.random() * 6.28, 3 + rng.random() * 8, 5 + rng.random() * 5) for _ in range(9)]
    for f in range(N):
        t = f / (N - 1)
        v = np.zeros((H, W), np.float32)
        for (a, d, s) in blobs:
            cx = 24 + math.cos(a) * d * (0.4 + 1.6 * t)
            cy = 28 + math.sin(a) * d * (0.4 + 1.2 * t) - 12 * t
            rad = s * (0.7 + 0.9 * t) * (1 - 0.35 * t)
            v = np.maximum(v, np.clip(1 - np.hypot(xx - cx, yy - cy) / rad, 0, 1) ** 0.6)
        v *= (1 - t ** 1.6)
        frames.append(quant(v, "smoke", cut=0.22 + 0.3 * t))
    return frames, 16


def soul():
    """사망: 위로 빠져나가는 혼불."""
    W, H, N = 16, 32, 8
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        cy = 26 - 20 * t
        sway = math.sin(t * 7) * 2
        head = np.clip(1 - np.hypot(xx - 8 - sway, yy - cy) / (4.2 * (1 - 0.5 * t)), 0, 1)
        tail = np.clip(1 - np.abs(xx - 8 - sway * (1 - (yy - cy) / 10)) / (2.6 * (1 - (yy - cy) / 11).clip(0, 1) + 0.01), 0, 1) * ((yy > cy) & (yy < cy + 10))
        v = np.maximum(head ** 0.7, tail * 0.7) * (1 - t ** 3)
        frames.append(quant(v, "soul", cut=0.2))
    return frames, 14


def summon(ramp):
    """부활: 바닥 원에서 빛기둥이 솟는다."""
    W, H, N = 32, 64, 9
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        ex = np.hypot((xx - 16) / 13.0, (yy - 56) / 4.5)
        ring = np.clip(1 - np.abs(ex - 0.85) / 0.22, 0, 1) * (1 - t ** 3)
        top = 56 - 54 * min(1.0, t * 1.8)
        wid = 9.0 * (1 - t) ** 0.8 + 0.4
        col = np.clip(1 - np.abs(xx - 16) / wid, 0, 1) * ((yy > top) & (yy < 57)) * (0.5 + 0.5 * (yy - top) / 60) * (1 - t ** 2)
        streak = (np.sin(xx * 2.1 + yy * 0.35 - t * 9) > 0.55) * 0.25
        v = np.maximum(ring, col * (0.85 + streak))
        frames.append(quant(v, ramp, cut=0.2))
    return frames, 18


def flame():
    """횃불: 반복하는 불꽃."""
    W, H, N = 16, 24, 6
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        ph = f / N * math.tau
        up = (22 - yy) / 20.0
        wob = np.sin(yy * 0.55 - ph) * 1.6 * up + np.sin(yy * 0.9 + ph * 2) * 0.6 * up
        wid = 5.0 * np.clip(1 - up, 0, 1) ** 0.75 * (0.9 + 0.12 * math.sin(ph))
        body = np.clip(1 - np.abs(xx - 8 - wob) / np.maximum(wid, 0.01), 0, 1) * (up > 0) * (up < 1)
        v = body ** 0.7 * (1.0 - 0.55 * up)
        frames.append(quant(v, "fire", cut=0.14))
    return frames, 12


def aura(ramp):
    """스킬 시전: 발밑에서 올라오는 고리."""
    W, H, N = 48, 32, 8
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        v = np.zeros((H, W), np.float32)
        for k in range(3):
            tt = (t + k / 3.0) % 1.0
            cy = 26 - 20 * tt
            ex = np.hypot((xx - 24) / (20.0 * (1 - 0.25 * tt)), (yy - cy) / 4.0)
            v = np.maximum(v, np.clip(1 - np.abs(ex - 0.85) / 0.2, 0, 1) * (1 - tt) * (yy > cy - 1))
        frames.append(quant(v * (1 - t ** 3), ramp, cut=0.22))
    return frames, 20


def ember():
    """떠다니는 불티 한 점(4프레임 깜빡임)."""
    frames = []
    for f in range(4):
        v = np.zeros((4, 4), np.float32)
        v[1:3, 1:3] = [1.0, 0.8, 0.55, 0.8][f]
        if f % 2 == 0:
            v[1, 0] = v[2, 3] = 0.45
        frames.append(quant(v, "fire", cut=0.1))
    return frames, 8


def coin():
    """금화: 도는 동전."""
    W = H = 12; N = 6
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        s = abs(math.cos(f / N * math.pi)) * 0.85 + 0.15
        d = np.hypot((xx - 6) / (5.0 * s), (yy - 6) / 5.0)
        v = np.where(d < 1, 0.55 + 0.45 * np.clip(1 - np.hypot((xx - 4.5) / (3 * s), yy - 4) / 3.5, 0, 1), 0)
        v = np.where((d < 1) & (d > 0.72), 0.3, v)
        frames.append(quant(v.astype(np.float32), "holy", cut=0.1))
    return frames, 12


def spear(ramp):
    """데블의 원거리 평타: 던진 창(오른쪽으로 날아간다). 자루·쇠 촉·바람 줄. 반복 재생."""
    W, H, N = 48, 12, 3
    cols = {"shaft": hexc("#7a4a24"), "shaft_hi": hexc("#b07a3e"), "ink": hexc("#1a1214"), "iron": hexc("#c9cdd6"), "iron_dk": hexc("#5d6170")}
    streak = [hexc(c) for c in RAMPS[ramp]]
    frames = []
    for f in range(N):
        img = np.zeros((H, W, 4), np.uint8)
        y = H // 2
        for x in range(2, 40):           # 바람 줄(뒤로 갈수록 흐림, 프레임마다 끊긴 자리가 바뀜)
            if (x + f * 3) % 7 < 4 and x < 22:
                c = streak[1 if x < 10 else 2]
                img[y - 3, x] = (*c, 255) if (x % 2 == 0) else img[y - 3, x]
                img[y + 3, x + 1] = (*c, 255) if (x % 3 == 0) else img[y + 3, x + 1]
        img[y - 1, 12:38] = (*cols["ink"], 255)
        img[y, 12:38] = (*cols["shaft"], 255)
        img[y, 14:36:3] = (*cols["shaft_hi"], 255)
        img[y + 1, 12:38] = (*cols["ink"], 255)
        for i, x in enumerate(range(38, 47)):   # 쇠 촉(마름모)
            hh = 3 - abs(i - 2) if i < 4 else max(0, (8 - i) // 2)
            img[y - hh - 1:y + hh + 2, x] = (*cols["ink"], 255)
            if hh > 0:
                img[y - hh:y + hh + 1, x] = (*cols["iron"], 255)
                img[y + hh, x] = (*cols["iron_dk"], 255)
        img[y - 2:y + 3, 9:12] = (*cols["ink"], 255)  # 꽁지 깃
        img[y - 1:y + 2, 9:11] = (*streak[2], 255)
        frames.append(img)
    return frames, 18


def shards(ramp):
    """결사 영구 사망: 깨진 조각이 사방으로 튀고 붉은 금이 간다."""
    W = H = 64; N = 9
    xx, yy = grid(W, H)
    r2 = np.random.default_rng(666)
    bits = [(r2.random() * 6.28, 6 + r2.random() * 20, 1.5 + r2.random() * 2.2) for _ in range(16)]
    frames = []
    for f in range(N):
        t = f / (N - 1)
        v = np.zeros((H, W), np.float32)
        for (a, d, s) in bits:
            cx = 32 + math.cos(a) * d * (0.2 + 1.3 * t)
            cy = 34 + math.sin(a) * d * (0.2 + 1.0 * t) + 18 * t * t
            v = np.maximum(v, np.clip(1 - (np.abs(xx - cx) + np.abs(yy - cy)) / (s * (1 - 0.5 * t) + 0.6), 0, 1))
        if t < 0.5:
            ring = np.clip(1 - np.abs(np.hypot(xx - 32, yy - 34) - 26 * t / 0.5) / 2.2, 0, 1) * (1 - t / 0.5)
            v = np.maximum(v, ring)
        frames.append(quant(v * (1 - t ** 3), ramp, cut=0.2))
    return frames, 20


def _blob(xx, yy, cx, cy, r, lobes, amp, ph):
    ang = np.arctan2(yy - cy, xx - cx)
    k = 1 + amp * (0.6 * np.sin(ang * lobes + ph) + 0.3 * np.sin(ang * (lobes * 2 - 1) + ph * 1.7))
    return np.clip((r * k - np.hypot(xx - cx, yy - cy)) / 1.0, 0, 1)


def ult_burst(ramp):
    """궁극기 터짐: 꽃잎 모양 덩어리가 확 커졌다가 안쪽부터 비고 파편으로 흩어진다(평타 boom보다 크고 꽉 참)."""
    W = H = 80; N = 11
    xx, yy = grid(W, H)
    r2 = np.random.default_rng(91)
    bits = [(r2.random() * 6.28, 20 + r2.random() * 14, 1.2 + r2.random() * 1.4) for _ in range(14)]
    frames = []
    for f in range(N):
        t = f / (N - 1)
        R = 6 + 30 * (1 - (1 - min(1.0, t / 0.35)) ** 3)
        hollow = np.clip((t - 0.2) / 0.55, 0, 1)
        outer = _blob(xx, yy, 40, 40, R, 8, 0.22, 0.5)
        mid = _blob(xx, yy, 40, 40, R * 0.7, 7, 0.28, 1.3)
        core = _blob(xx, yy, 40, 40, R * 0.4, 6, 0.32, 2.1)
        inner = _blob(xx, yy, 40, 40, R * 1.02 * hollow, 8, 0.2, 0.9)
        v = (outer * 0.38 + mid * 0.3 + core * 0.32) * (1 - inner) * (1 - 0.45 * max(0.0, t - 0.6) / 0.4)
        if t > 0.45:   # 파편
            q = (t - 0.45) / 0.55
            for (a, d, s) in bits:
                cx = 40 + math.cos(a) * d * (1 + 0.5 * q); cy = 40 + math.sin(a) * d * (1 + 0.4 * q) + 10 * q * q
                v = np.maximum(v, np.clip(1 - (np.abs(xx - cx) + np.abs(yy - cy)) / (s * (1 - 0.6 * q) + 0.4), 0, 1) * 0.8)
        frames.append(quant(v, ramp, cut=0.08))
    return frames, 22


def ult_gather(ramp):
    """궁극기 모으기: 불티가 소용돌이치며 가운데로 빨려 들고 심이 자란다(터지기 전 0.3초)."""
    W = H = 48; N = 8
    xx, yy = grid(W, H)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        v = np.zeros((H, W), np.float32)
        for i in range(10):
            a = i * 0.628 + t * 1.6
            d = 21 * (1 - t ** 0.8) + 2
            cx = 24 + math.cos(a) * d; cy = 24 + math.sin(a) * d * 0.75
            v = np.maximum(v, np.clip(1 - (np.abs(xx - cx) + np.abs(yy - cy)) / 1.6, 0, 1) * 0.85)
            tx = 24 + math.cos(a - 0.25) * (d + 5); ty = 24 + math.sin(a - 0.25) * (d + 5) * 0.75
            v = np.maximum(v, np.clip(1 - (np.abs(xx - tx) + np.abs(yy - ty)) / 1.1, 0, 1) * 0.45)
        core = np.clip(1 - np.hypot(xx - 24, yy - 24) / (2 + 6 * t), 0, 1)
        v = np.maximum(v, core ** 0.6)
        frames.append(quant(v, ramp, cut=0.12))
    return frames, 28


def shock(ramp):
    """궁극기 바닥 충격파: 납작한 타원 고리가 밖으로 퍼진다."""
    W, H, N = 112, 48, 8
    xx, yy = grid(W, H)
    ang = np.arctan2((yy - 24) * 2.2, xx - 56)
    frames = []
    for f in range(N):
        t = f / (N - 1)
        r = 8 + 46 * (1 - (1 - t) ** 2.4)
        e = np.hypot(xx - 56, (yy - 24) * 2.2)
        wid = 4.5 * (1 - t) + 0.8
        v = np.clip(1 - np.abs(e - r) / wid, 0, 1) * (0.8 + 0.2 * np.cos(ang * 12)) * (1 - t ** 2)
        frames.append(quant(v, ramp, cut=0.2))
    return frames, 24



def save(name, frames, fps, info, loop=False):
    strip = np.concatenate(frames, axis=1)
    cv2.imwrite(os.path.join(OUT, name + ".png"), cv2.cvtColor(strip, cv2.COLOR_RGBA2BGRA))
    h, w = frames[0].shape[:2]
    info[name] = {"frames": len(frames), "w": w, "h": h, "fps": fps, "loop": loop}
    g = GLOW.get(name.replace("_ally", "").replace("_enemy", ""))
    if g:   # 게임이 가산 합성으로 얹는 빛 번짐: 색(팀 색이면 팀별)과 세기
        col, gk = g
        if col is None:
            col = TEAM_GLOW["enemy" if name.endswith("_enemy") else "ally"]
        info[name]["glow"] = col
        info[name]["gk"] = gk


TEAM_GLOW = {"ally": [1.0, 0.68, 0.28], "enemy": [1.0, 0.28, 0.2]}
# 이름 → (빛 색, 세기). 색 None = 팀 색. 평타는 약하게, 궁극기는 세게. 횃불·연기는 빛 없음(횃불은 따로 빛이 있다).
GLOW = {"slash": (None, 0.55), "thrust": (None, 0.45), "spark": (None, 0.8), "boom": (None, 0.9), "bolt": (None, 0.6),
        "summon": (None, 0.7), "aura": (None, 0.5), "ult_burst": (None, 1.6), "ult_gather": (None, 1.1), "shock": (None, 0.9),
        "soul": ([0.62, 0.42, 1.0], 0.9), "shards": ([1.0, 0.3, 0.25], 0.8), "coin": ([1.0, 0.85, 0.4], 0.5)}


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {}
    for team, ramp in (("ally", "gold"), ("enemy", "blood")):
        f, fps = slash(ramp); save(f"slash_{team}", f, fps, info)
        f, fps = thrust("bone" if team == "ally" else "blood"); save(f"thrust_{team}", f, fps, info)
        f, fps = spark(ramp); save(f"spark_{team}", f, fps, info)
        f, fps = boom(ramp); save(f"boom_{team}", f, fps, info)
        f, fps = bolt("fire" if team == "ally" else "soul"); save(f"bolt_{team}", f, fps, info, loop=True)
        f, fps = summon(ramp); save(f"summon_{team}", f, fps, info)
        f, fps = aura(ramp); save(f"aura_{team}", f, fps, info)
        hot = "fire" if team == "ally" else "blood"
        f, fps = ult_burst(hot); save(f"ult_burst_{team}", f, fps, info)
        f, fps = ult_gather(hot); save(f"ult_gather_{team}", f, fps, info)
        f, fps = shock(ramp); save(f"shock_{team}", f, fps, info)
    f, fps = poof(); save("poof", f, fps, info)
    f, fps = soul(); save("soul", f, fps, info)
    f, fps = flame(); save("flame", f, fps, info, loop=True)
    f, fps = ember(); save("ember", f, fps, info, loop=True)
    f, fps = coin(); save("coin", f, fps, info, loop=True)
    f, fps = spear("gold"); save("spear_ally", f, fps, info, loop=True)
    f, fps = spear("blood"); save("spear_enemy", f, fps, info, loop=True)
    f, fps = shards("blood"); save("shards", f, fps, info)
    json.dump(info, open(os.path.join(ROOT, "data/fx.json"), "w"), indent=1)
    # 확인용 시트
    rows = []
    for k in info:
        im = cv2.imread(os.path.join(OUT, k + ".png"), cv2.IMREAD_UNCHANGED)
        im = cv2.resize(im, None, fx=3, fy=3, interpolation=cv2.INTER_NEAREST)
        bg = np.full((im.shape[0] + 8, 1500, 3), 28, np.uint8)
        w = min(im.shape[1], 1500)
        a = im[:, :w, 3:4] / 255.0
        bg[4:4 + im.shape[0], :w] = bg[4:4 + im.shape[0], :w] * (1 - a) + im[:, :w, :3] * a
        rows.append(bg)
    cv2.imwrite("/tmp/fx_sheet.png", np.concatenate(rows, axis=0))
    print(len(info), "sheets")


if __name__ == "__main__":
    main()
