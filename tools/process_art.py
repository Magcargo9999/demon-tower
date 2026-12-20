#!/usr/bin/env python3
"""받은 원화(흰 배경)를 게임용 그림으로 바꾼다.

assets/raw/units/*.webp|png → assets/processed/units/<이름>.png (투명 배경, 잘라냄)
                             → assets/processed/units/<이름>_n.png (조명용 노멀맵)
색과 형태는 건드리지 않는다. 하는 일은 배경 지우기, 가장자리 흰 테 제거, 크기 통일뿐이다.

배경 판정: 가장자리에서 이어진 흰색은 배경. 그림 안쪽의 흰색은 잉크 선으로 완전히 둘러싸였으면
뚫린 배경(팔과 몸 사이 등), 아니면 흰 하이라이트로 보고 남긴다.
"""
import glob, json, math, os, sys
import numpy as np
import cv2
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/raw/units")
DST = os.path.join(ROOT, "assets/processed/units")
SCALE = 0.42      # 원본 1254px → 게임용. 원본끼리의 크기 차이(하급이 작고 상급이 큼)는 그대로 둔다
WHITE = 246
PAD = 14


def cutout(bgr: np.ndarray) -> np.ndarray:
    mn = bgr.min(2)
    white = mn >= WHITE
    lab, n = ndi.label(white)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border))
    for i in range(1, n + 1):
        if i in border:
            continue
        m = lab == i
        if m.sum() < 120:
            continue
        ring = ndi.binary_dilation(m, iterations=4) & ~ndi.binary_dilation(m, iterations=1)
        if (mn[ring] < 110).mean() > 0.8:   # 잉크 선으로 둘러싸인 흰 구멍 = 배경
            bg |= m
    # 배경과 맞닿은 옅은 번짐(잉크 선 바깥의 회색 테)까지 배경에서 번져 나가며 고른다. 잉크 선에서 멈춘다.
    light = mn > 150
    band = ndi.binary_dilation(bg, iterations=9, mask=light | bg) & ~bg
    alpha = np.ones(mn.shape, np.float32)
    alpha[bg] = 0.0
    a = np.clip((255.0 - mn.astype(np.float32)) / 105.0, 0.0, 1.0) ** 1.6
    alpha[band] = a[band]
    # 띠의 색은 흰색이 섞인 것이라 잉크 쪽으로 되돌린다
    rgb = bgr.astype(np.float32)
    aa = np.clip(alpha, 0.08, 1.0)[..., None]
    fixed = (rgb - (1.0 - aa) * 255.0) / aa
    rgb = np.where(band[..., None], np.clip(fixed, 0, 255), rgb)
    return np.dstack([rgb, alpha * 255.0])


def shrink(rgba: np.ndarray, scale: float) -> np.ndarray:
    a = rgba[..., 3:4] / 255.0
    pre = np.dstack([rgba[..., :3] * a, rgba[..., 3:4]])
    h, w = rgba.shape[:2]
    small = cv2.resize(pre, (round(w * scale), round(h * scale)), interpolation=cv2.INTER_AREA)
    sa = np.clip(small[..., 3:4] / 255.0, 1e-4, 1.0)
    out = np.dstack([small[..., :3] / sa, small[..., 3:4]])
    return np.clip(out, 0, 255)


def normal_map(rgba: np.ndarray) -> np.ndarray:
    """실루엣을 볼록하게 부풀린 높이 + 붓 자국의 밝기 → 노멀. 평면 그림에 조명이 걸리게 한다."""
    alpha = rgba[..., 3] / 255.0
    solid = alpha > 0.5
    dist = ndi.distance_transform_edt(solid)
    r = max(6.0, min(rgba.shape[:2]) * 0.09)
    dome = np.sqrt(np.clip(1.0 - (1.0 - np.clip(dist / r, 0, 1)) ** 2, 0, 1))
    lum = rgba[..., :3].mean(2) / 255.0
    detail = cv2.GaussianBlur(lum.astype(np.float32), (0, 0), 1.6)
    height = cv2.GaussianBlur(dome.astype(np.float32), (0, 0), 2.2) * r * 0.9 + detail * 2.2
    gx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3) / 8.0
    gy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3) / 8.0
    nx, ny, nz = -gx, -gy, np.ones_like(gx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.dstack([nx / ln, -ny / ln, nz / ln])   # Godot: +Y가 위
    out = (n * 0.5 + 0.5) * 255.0
    out[~solid] = (127.5, 127.5, 255.0)
    return out[..., ::-1]   # RGB → BGR(저장용)


def find_eyes(rgba: np.ndarray, guess: list) -> list:
    """art.json에 대강 적은 눈 위치 근처에서 검은 점을 찾아 중심과 반지름을 돌려준다(0~1 좌표)."""
    h, w = rgba.shape[:2]
    dark = (rgba[..., :3].max(2) < 60) & (rgba[..., 3] > 200)
    lab, n = ndi.label(dark)
    out = []
    for gx, gy in guess:
        px, py = gx * w, gy * h
        best = None
        for i in range(1, n + 1):
            ys, xs = np.nonzero(lab == i)
            if len(xs) < 6 or len(xs) > 0.004 * w * h:
                continue
            cx, cy = xs.mean(), ys.mean()
            d = math.hypot(cx - px, cy - py)
            if d < 0.09 * max(w, h) and (best is None or d < best[0]):
                best = (d, cx, cy, math.sqrt(len(xs) / math.pi))
        if best:
            out.append([round(best[1] / w, 4), round(best[2] / h, 4), round(best[3] / w, 4)])
    return out


def main() -> None:
    os.makedirs(DST, exist_ok=True)
    art = json.load(open(os.path.join(ROOT, "data/art.json")))
    guesses = {}
    for group in ("units", "decor"):
        for v in art[group].values():
            guesses.setdefault(v["tex"], v.get("eyes", []))
    # 다른 도구가 쓴 항목(make_boss.py의 boss_*)은 남긴다
    old_path = os.path.join(ROOT, "data/art_sizes.json")
    info = {k: v for k, v in json.load(open(old_path)).items() if k.startswith("boss_")} if os.path.exists(old_path) else {}
    for f in sorted(glob.glob(os.path.join(SRC, "*"))):
        name, ext = os.path.splitext(os.path.basename(f))
        if ext.lower() not in (".webp", ".png", ".jpg"):
            continue
        bgr = cv2.imread(f, cv2.IMREAD_COLOR)
        rgba = shrink(cutout(bgr), SCALE)
        ys, xs = np.nonzero(rgba[..., 3] > 8)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        crop = rgba[y0:y1, x0:x1]
        crop = cv2.copyMakeBorder(crop, PAD, PAD, PAD, PAD, cv2.BORDER_CONSTANT, value=(0, 0, 0, 0))
        # 투명한 곳의 색을 가까운 그림 색으로 채워 둔다(확대·축소 때 흰 테가 생기지 않게)
        solid = crop[..., 3] > 8
        idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        filled = crop[..., :3][idx[0], idx[1]]
        crop = np.dstack([filled, crop[..., 3]])
        cv2.imwrite(os.path.join(DST, name + ".png"), crop.astype(np.uint8))
        cv2.imwrite(os.path.join(DST, name + "_n.png"), normal_map(crop).astype(np.uint8))
        # 발 위치: 맨 아래 8% 높이에 있는 픽셀들의 가로 중심
        h, w = crop.shape[:2]
        low = crop[int(h * 0.90):, :, 3] > 40
        fx = float(np.nonzero(low)[1].mean()) if low.any() else w / 2.0
        info[name] = {"w": w, "h": h, "footX": round(fx, 1), "pad": PAD, "eyes": find_eyes(crop, guesses.get(name, []))}
        print(f"{name}: {w}x{h} foot {fx:.0f}")
    json.dump(info, open(os.path.join(ROOT, "data/art_sizes.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
