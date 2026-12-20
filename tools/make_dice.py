#!/usr/bin/env python3
"""뼈 주사위의 여섯 면을 한 장에 그린다(3x2칸, 칸 번호 = 눈 - 1). 상아색 수채 면 + 먹 눈, 1은 붉은 눈.
결과: assets/processed/ui/dice.png"""
import os
import numpy as np
import cv2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
C = 256
rng = np.random.default_rng(6)
SPOTS = {1: [(0, 0)], 2: [(-1, -1), (1, 1)], 3: [(-1, -1), (0, 0), (1, 1)], 4: [(-1, -1), (1, -1), (-1, 1), (1, 1)],
         5: [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)], 6: [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)]}


def fbm(n, base):
    out = np.zeros((n, n), np.float32)
    amp = 1.0
    for o in range(4):
        g = rng.random((base * 2 ** o + 2, base * 2 ** o + 2)).astype(np.float32)
        out += amp * cv2.resize(g, (n, n), interpolation=cv2.INTER_CUBIC)
        amp *= 0.5
    return out / 1.875


def face(v):
    img = np.zeros((C, C, 3), np.float32)
    img[:] = (236, 226, 204)
    img *= (0.9 + 0.2 * fbm(C, 3))[..., None]
    yy, xx = np.mgrid[0:C, 0:C].astype(np.float32)
    edge = np.minimum(np.minimum(xx, C - xx), np.minimum(yy, C - yy)) / C
    img *= (0.72 + 0.28 * np.clip(edge / 0.16, 0, 1) ** 0.6)[..., None]
    img[..., 2] *= 0.97   # 살짝 누른 상아빛
    for sx, sy in SPOTS[v]:
        cx, cy = C / 2 + sx * C * 0.24, C / 2 + sy * C * 0.24
        r = C * (0.14 if v == 1 else 0.085)
        col = np.array((150, 34, 30) if v == 1 else (30, 22, 26), np.float32)
        d = np.hypot(xx - cx, yy - cy)
        a = np.clip((r - d) / 1.5, 0, 1)[..., None]
        shade = (0.8 + 0.35 * np.clip((yy - cy) / r, -1, 1))[..., None]   # 파인 눈: 위가 어둡고 아래가 밝다
        img = img * (1 - a) + col * shade * a
        ring = np.clip(1 - np.abs(d - r) / 2.2, 0, 1)[..., None] * 0.55
        img = img * (1 - ring) + np.array((24, 18, 22), np.float32) * ring
        hl = np.clip(1 - np.hypot(xx - cx + r * 0.3, yy - cy - r * 0.45) / (r * 0.3), 0, 1)[..., None] * 0.35
        img = img + 255 * hl * a
    return img


sheet = np.zeros((C * 2, C * 3, 3), np.float32)
for v in range(1, 7):
    k = v - 1
    sheet[(k // 3) * C:(k // 3 + 1) * C, (k % 3) * C:(k % 3 + 1) * C] = face(v)
os.makedirs(os.path.join(ROOT, "assets/processed/ui"), exist_ok=True)
cv2.imwrite(os.path.join(ROOT, "assets/processed/ui/dice.png"), np.clip(sheet, 0, 255).astype(np.uint8)[..., ::-1])
print("ok")
