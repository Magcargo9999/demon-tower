#!/usr/bin/env python3
"""적 유닛용 '폴리곤 덩어리' 그림을 만든다(사용자 지시 2026-12-20: 적 유닛은 일단 폴리곤 덩어리로).

다듬은 원화(assets/processed/units/<이름>.png)의 실루엣과 색을 삼각형 면으로 깎는다.
  - 실루엣은 각지게 줄이고, 안쪽은 점을 흩뿌린 뒤 들로네 삼각형으로 나눈다
  - 면마다 원화의 평균색 하나 + 면 방향에 따른 명암(왼쪽 위 빛) → 깎은 돌덩이처럼 보인다
  - 눈은 검은 마름모로 남겨서 어떤 유닛인지 읽히게 한다
  - 노멀맵도 면마다 평평하게 만들어 횃불빛이 면 단위로 걸린다
결과: assets/processed/units/<이름>_poly.png, <이름>_poly_n.png (원화와 같은 캔버스 크기라 발 위치·눈 위치를 그대로 쓴다)
난수는 이름마다 고정 시드.
"""
import json, os, sys, zlib
import numpy as np
import cv2
from scipy import ndimage as ndi
from scipy.spatial import Delaunay

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets/processed/units")
LIGHT = np.array([-0.45, -0.55, 0.70])
LIGHT /= np.linalg.norm(LIGHT)


def silhouette(alpha: np.ndarray, eps: float) -> np.ndarray:
    m = (alpha > 110).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    cs, hier = cv2.findContours(m, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    out = np.zeros(m.shape, np.uint8)
    pts = []
    if hier is None:
        return out, np.zeros((0, 2))
    for i, c in enumerate(cs):
        if cv2.contourArea(c) < 40:
            continue
        a = cv2.approxPolyDP(c, eps, True)
        hole = hier[0][i][3] >= 0
        cv2.fillPoly(out, [a], 0 if hole else 255, lineType=cv2.LINE_AA)
        pts.append(a.reshape(-1, 2))
    # 구멍은 바깥을 다 칠한 뒤에 다시 판다
    for i, c in enumerate(cs):
        if hier[0][i][3] >= 0 and cv2.contourArea(c) >= 40:
            cv2.fillPoly(out, [cv2.approxPolyDP(c, eps, True)], 0, lineType=cv2.LINE_AA)
    return out, np.concatenate(pts).astype(np.float64) if pts else np.zeros((0, 2))


def make(name: str, eyes: list) -> None:
    src = cv2.imread(os.path.join(DIR, name + ".png"), cv2.IMREAD_UNCHANGED).astype(np.float32)
    h, w = src.shape[:2]
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    bgr, alpha = src[..., :3], src[..., 3]
    size = max(h, w)
    eps = max(2.5, size * 0.016)
    sil, edge_pts = silhouette(alpha, eps)
    solid = sil > 127
    if not solid.any():
        return

    # 점 뿌리기: 윤곽 꼭짓점 + 고른 격자에 흔들림 + 색이 크게 바뀌는 곳(무기·뿔·얼굴)
    step = max(14.0, size / 10.5)
    gy, gx = np.mgrid[step / 2:h:step, step / 2:w:step * 0.866]
    gx = gx + (np.arange(gx.shape[0])[:, None] % 2) * step * 0.43
    grid = np.stack([gx.ravel(), gy.ravel()], 1) + rng.normal(0, step * 0.18, (gx.size, 2))
    inside = solid[np.clip(grid[:, 1].astype(int), 0, h - 1), np.clip(grid[:, 0].astype(int), 0, w - 1)]
    grid = grid[inside]
    gray = cv2.cvtColor(np.clip(bgr, 0, 255).astype(np.uint8), cv2.COLOR_BGR2GRAY)
    feats = cv2.goodFeaturesToTrack(gray, 36, 0.1, step * 0.6, mask=solid.astype(np.uint8) * 255)
    feats = feats.reshape(-1, 2) if feats is not None else np.zeros((0, 2))
    pts = np.concatenate([edge_pts, grid, feats])
    pts = np.unique(np.round(pts, 1), axis=0)
    tri = Delaunay(pts)

    # 삼각형마다 번호를 칠한 뒤 원화 색을 평균 낸다
    lab = np.zeros((h, w), np.int32)
    keep = []
    for t in tri.simplices:
        p = pts[t]
        c = p.mean(0)
        if not solid[int(np.clip(c[1], 0, h - 1)), int(np.clip(c[0], 0, w - 1))]:
            continue
        keep.append(t)
        cv2.fillConvexPoly(lab, np.round(p).astype(np.int32), len(keep))
    n = len(keep)
    lab[~solid] = 0
    # 실루엣 안인데 어느 면에도 안 든 픽셀은 가까운 면을 따른다
    hole = solid & (lab == 0)
    if hole.any():
        idx = ndi.distance_transform_edt(lab == 0, return_distances=False, return_indices=True)
        lab[hole] = lab[idx[0], idx[1]][hole]
    weight = (alpha / 255.0) ** 2
    cols = np.zeros((n + 1, 3))
    for ch in range(3):
        s = np.bincount(lab.ravel(), (bgr[..., ch] * weight).ravel(), n + 1)
        cnt = np.bincount(lab.ravel(), weight.ravel(), n + 1)
        cols[:, ch] = s / np.maximum(cnt, 1e-3)

    # 높이: 실루엣을 둥글게 부풀린 돔. 꼭짓점 높이로 면의 기울기를 구한다
    dist = ndi.distance_transform_edt(solid)
    r = max(6.0, size * 0.1)
    dome = np.sqrt(np.clip(1.0 - (1.0 - np.clip(dist / r, 0, 1)) ** 2, 0, 1)) * r * 0.9
    dome = cv2.GaussianBlur(dome.astype(np.float32), (0, 0), 2.0)
    normals = np.zeros((n + 1, 3))
    normals[0] = (0, 0, 1)
    for i, t in enumerate(keep, 1):
        p = pts[t]
        z = np.array([dome[int(np.clip(q[1], 0, h - 1)), int(np.clip(q[0], 0, w - 1))] for q in p])
        z += rng.normal(0, r * 0.08, 3)          # 면마다 조금씩 다른 방향(깎은 느낌)
        a = np.array([p[1][0] - p[0][0], p[1][1] - p[0][1], z[1] - z[0]])
        b = np.array([p[2][0] - p[0][0], p[2][1] - p[0][1], z[2] - z[0]])
        nn = np.cross(a, b)
        if nn[2] < 0:
            nn = -nn
        nn /= max(np.linalg.norm(nn), 1e-6)
        normals[i] = nn
    # 면 명암: 화면 좌표(아래가 +y)의 빛과 노멀. 원화 색을 많이 바꾸지 않게 0.78~1.12 사이로
    shade = np.clip(normals @ np.array([LIGHT[0], LIGHT[1], LIGHT[2]]), 0, 1)
    k = 0.78 + 0.34 * shade
    k[0] = 1.0
    face = cols * k[:, None]
    out = face[lab]

    # 면 사이의 아주 옅은 선(면이 읽히게) + 바깥 잉크 테
    border = (cv2.morphologyEx(lab.astype(np.float32), cv2.MORPH_GRADIENT, np.ones((2, 2), np.uint8)) > 0) & solid
    out[border] *= 0.86
    ink = solid & ~ndi.binary_erosion(solid, iterations=2)
    out[ink] = out[ink] * 0.35 + np.array([16, 12, 18]) * 0.65

    # 눈: 검은 마름모(점 눈을 폴리곤으로)
    for e in eyes:
        cx, cy, er = e[0] * w, e[1] * h, max(2.2, e[2] * w * 1.5)
        dia = np.array([[cx, cy - er * 1.25], [cx + er, cy], [cx, cy + er * 1.25], [cx - er, cy]])
        cv2.fillConvexPoly(out, np.round(dia).astype(np.int32), (14, 10, 16), lineType=cv2.LINE_AA)

    a_out = sil.astype(np.float32)
    # 투명한 곳 색을 가까운 면 색으로 채움(확대·축소 때 테가 안 생기게)
    idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    out = out[idx[0], idx[1]]
    cv2.imwrite(os.path.join(DIR, name + "_poly.png"), np.dstack([np.clip(out, 0, 255), a_out]).astype(np.uint8))

    nm = normals[lab]
    nimg = np.dstack([nm[..., 0], -nm[..., 1], nm[..., 2]])   # Godot: +Y가 위
    nimg = (nimg * 0.5 + 0.5) * 255.0
    nimg[~solid] = (127.5, 127.5, 255.0)
    cv2.imwrite(os.path.join(DIR, name + "_poly_n.png"), nimg[..., ::-1].astype(np.uint8))
    print(f"{name}: 면 {n}개")


def main() -> None:
    art = json.load(open(os.path.join(ROOT, "data/art.json")))
    sizes = json.load(open(os.path.join(ROOT, "data/art_sizes.json")))
    done = set()
    for v in art["units"].values():
        t = v["tex"]
        if t in done or t.startswith("boss_") or t == "guest":  # 보스·손님은 make_boss.py 몫
            continue
        done.add(t)
        out = os.path.join(ROOT, "assets/processed/units", t + "_poly.png")
        if os.path.exists(out) and "--all" not in sys.argv:  # 이미 깎은 그림은 그대로(새 그림만)
            continue
        make(t, sizes.get(t, {}).get("eyes", []))


if __name__ == "__main__":
    main()
