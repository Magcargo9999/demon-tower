#!/usr/bin/env python3
"""메인화면 무대용 작은 그림을 굽는다. 난수는 시드 고정.
결과: assets/processed/meta/
  smoke_noise.png  이어 붙여도 티가 안 나는 연기 노이즈(R·G 두 겹, B 가는 줄기)
  arch.png         탑의 불 켜진 아치 창(창살 있음)
  door.png         탑의 아치 문(창살 없음)"""
import os
import numpy as np
import cv2
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/meta")
N = 256


def tile_fbm(base, octaves, seed, sx=1, sy=1):
    """가장자리가 이어지는 fbm. sx·sy로 한 방향만 촘촘하게(줄기) 만들 수 있다."""
    r = np.random.default_rng(seed)
    out = np.zeros((N, N), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        nx, ny = base * sx * 2 ** o, base * sy * 2 ** o
        g = r.random((ny, nx)).astype(np.float32)
        g = np.tile(g, (3, 3))
        big = cv2.resize(g, (N * 3, N * 3), interpolation=cv2.INTER_CUBIC)
        out += big[N:2 * N, N:2 * N] * amp
        tot += amp
        amp *= 0.5
    out /= tot
    return np.clip((out - 0.5) * 1.9 + 0.5, 0, 1)


def arch(name, bars):
    """불 켜진 아치: 가운데 아래가 가장 밝고, 어두운 틀을 두른다."""
    w, h = 96, 144
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = w / 2 - 2
    top = np.sqrt((xx - w / 2) ** 2 + (yy - r - 2) ** 2)
    inside = np.where(yy < r + 2, r - top, np.minimum(xx - 2, w - 3 - xx))
    inside = np.minimum(inside, h - 2 - yy)
    a = np.clip(inside, 0, 1)
    frame = np.clip(1 - (inside - 1) / 6.0, 0, 1)
    d = np.sqrt(((xx - w / 2) / (w * 0.6)) ** 2 + ((yy - h * 0.72) / (h * 0.7)) ** 2)
    hot = np.clip(1 - d, 0, 1)
    rgb = np.dstack([0.95 + 0.05 * hot, 0.42 + 0.5 * hot, 0.10 + 0.42 * hot ** 2])
    if bars:
        bar = np.maximum(np.clip(1 - np.abs(xx - w / 2) / 2.5, 0, 1), np.clip(1 - np.abs(yy - h * 0.52) / 2.5, 0, 1))
        frame = np.maximum(frame, bar)
    rgb = rgb * (1 - frame[..., None]) + np.array([0.10, 0.06, 0.04], np.float32) * frame[..., None]
    Image.fromarray((np.dstack([rgb, a]) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    rgb = np.dstack([tile_fbm(4, 4, 1), tile_fbm(4, 4, 2), tile_fbm(3, 3, 3, sx=6, sy=1)])
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, "smoke_noise.png"))
    arch("arch", True)
    arch("door", False)
    print("무대 그림: 연기 노이즈, 아치 창, 문")
