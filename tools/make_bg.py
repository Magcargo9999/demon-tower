#!/usr/bin/env python3
"""전장 배경을 그린다: 밤의 원형경기장. 잉크 선 + 수채 면(유닛 원화와 같은 결).
결과: assets/processed/bg/arena.png (2560x1440, 화면에는 절반 크기로 놓는다)
좌표는 src/ui/arena.gd의 쿼터뷰 식과 같다: 화면 = ORIGIN + ((x-y)*40, (x+y)*20).
난수는 시드 고정이라 다시 돌려도 같은 그림이 나온다.
"""
import os, math
import numpy as np
import cv2
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/processed/bg")
S = 2                      # 배율
W, H = 1280 * S, 720 * S
ORIGIN = np.array([472.0, 174.0])
PIVOT = np.array([592.0, 354.0])   # 전장 가운데(arena.gd PIVOT)
FW, FH = 12, 6
ZS = 1.0                   # 맵이 크면 전장을 조금 줄여 담는다(arena.gd view_scale: (18/(W+H))^0.4)
rng = np.random.default_rng(72)

INK = np.array([18, 14, 16], np.float32)

# 맵마다 방 분위기(사용자 지적 2026-12-21 "맵이 커지거나 바뀌는 느낌이 안 든다"). 맵 크기 = 맵 번호(balance battle.fields).
# 1 뒷골목 투기장(원래 그림) · 2 룰렛 홀(초록 펠트·바퀴 문장) · 3 대금고(놋쇠 판·동전 문장) · 4 감시 눈 관측소(푸른 돌·눈 문장) · 5 VIP 홀(검은 대리석·금 별)
THEMES = {
    (12, 6): dict(stage=("#8a7a68", "#665a55"), tess=True, red="#8E1F1B", gold="#C9A24A", ivory="#b9ad98", blood="#4a1512", bloodk=0.45,
                  outer=("#3a3136", "#30282d"), wall="#5e4c4c", cornice="#75625f", banner="#7a1c19", sky=("#120d16", "#0d0a09"),
                  warm="#ff9a45", moon="#b9b4e6", seal="star", cool="#2a1838"),
    (13, 7): dict(stage=("#2f6b4c", "#275a40"), tess=False, red="#8E1F1B", gold="#D8B252", ivory="#d9cfb8", blood="#123322", bloodk=0.25,
                  outer=("#3a2a2c", "#2e2224"), wall="#5a3a3a", cornice="#7a5048", banner="#1f5a3e", sky=("#160c10", "#0d0908"),
                  warm="#ffb45a", moon="#c9e6c8", seal="wheel", cool="#1a2a22"),
    (14, 8): dict(stage=("#8c6a34", "#6e5228"), tess=False, rivets=True, red="#6a2a14", gold="#F0CC6A", ivory="#c8b080", blood="#3a2a10", bloodk=0.3,
                  outer=("#3a3226", "#2e281e"), wall="#5a5040", cornice="#7a6a48", banner="#1e2c5a", sky=("#12100a", "#0c0a06"),
                  warm="#ffc860", moon="#e6d6a8", seal="coin", cool="#2a2410"),
    (15, 8): dict(stage=("#4c5a74", "#3c4860"), tess=True, red="#5a2a8a", gold="#8fd6e8", ivory="#a8b4c8", blood="#1a2440", bloodk=0.4,
                  outer=("#262a36", "#1e2230"), wall="#3e4658", cornice="#56607a", banner="#4a2a7a", sky=("#0a0e1a", "#06080e"),
                  warm="#8fb8ff", moon="#9fe6ff", seal="eye", cool="#14203a"),
    (16, 9): dict(stage=("#2a2428", "#1e1a1e"), tess=False, veins=True, red="#9a1a22", gold="#E8C060", ivory="#d8c8a0", blood="#3a0a10", bloodk=0.35,
                  outer=("#2a1e1e", "#221818"), wall="#3a2a2c", cornice="#6a5038", banner="#8a1420", sky=("#140a0c", "#0a0606"),
                  warm="#ffb050", moon="#ffd8a0", seal="star", cool="#2a1018"),
}
TH = THEMES[(12, 6)]


def scr(x, y):
    return (PIVOT + ZS * np.array([(x - y - (FW - FH) / 2) * 40.0, (x + y - (FW + FH) / 2) * 20.0])) * S


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32)


def fbm(h, w, base=6, octaves=5, seed=None):
    r = np.random.default_rng(seed) if seed is not None else rng
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        n = base * (2 ** o)
        g = r.random((max(2, int(n * h / w) + 2), n + 2)).astype(np.float32)
        out += amp * cv2.resize(g, (w, h), interpolation=cv2.INTER_CUBIC)
        tot += amp
        amp *= 0.5
    return out / tot


def wash(img, mask, color, vary=0.16, edge=0.22, grain=0.05, seed=None):
    """수채 면: 얼룩진 농담 + 가장자리에 물감이 고인 짙은 테."""
    h, w = mask.shape
    m = mask > 0.5
    if not m.any():
        return
    ys, xs = np.nonzero(m)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    sub = m[y0:y1, x0:x1]
    hh, ww = sub.shape
    blot = fbm(hh, ww, base=max(2, ww // 220 + 2), octaves=4, seed=seed)
    fine = fbm(hh, ww, base=max(8, ww // 12), octaves=2, seed=None if seed is None else seed + 1)
    dist = ndi.distance_transform_edt(sub)
    pool = np.exp(-dist / (3.0 * S))
    k = 1.0 + vary * (blot - 0.5) * 2.0 + grain * (fine - 0.5) * 2.0 - edge * pool
    col = color[None, None, :] * k[..., None]
    a = cv2.GaussianBlur(mask[y0:y1, x0:x1].astype(np.float32), (0, 0), 0.7)[..., None]
    img[y0:y1, x0:x1] = img[y0:y1, x0:x1] * (1 - a) + col * a


def poly_mask(pts, h=H, w=W):
    m = np.zeros((h, w), np.uint8)
    cv2.fillPoly(m, [np.round(np.array(pts)).astype(np.int32)], 255, lineType=cv2.LINE_AA)
    return m.astype(np.float32) / 255.0


def ink_line(img, pts, width=2.0, jitter=1.2, alpha=0.9, color=INK, closed=False):
    """손으로 그은 듯한 잉크 선: 살짝 떨리고 굵기가 변한다."""
    pts = [np.array(p, np.float32) for p in pts]
    if closed:
        pts = pts + [pts[0]]
    layer = np.zeros(img.shape[:2], np.uint8)
    for a, b in zip(pts[:-1], pts[1:]):
        n = max(2, int(np.linalg.norm(b - a) / (14 * S)))
        prev = a + rng.normal(0, jitter * 0.4, 2)
        for i in range(1, n + 1):
            t = i / n
            p = a + (b - a) * t + (rng.normal(0, jitter, 2) if i < n else rng.normal(0, jitter * 0.4, 2))
            wd = max(1, int(round(width * S * (0.75 + 0.5 * rng.random()))))
            cv2.line(layer, tuple(np.round(prev).astype(int)), tuple(np.round(p).astype(int)), 255, wd, cv2.LINE_AA)
            prev = p
    a = (layer.astype(np.float32) / 255.0 * alpha)[..., None]
    img[:] = img * (1 - a) + color[None, None, :] * a


def glow(img, center, radius, color, strength):
    """가산 빛 웅덩이."""
    cx, cy = center
    r = radius
    x0, x1 = int(max(0, cx - r)), int(min(W, cx + r))
    y0, y1 = int(max(0, cy - r)), int(min(H, cy + r))
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + ((yy - cy) * 1.0) ** 2) / r
    f = np.clip(1 - d, 0, 1) ** 2 * strength
    img[y0:y1, x0:x1] += color[None, None, :] * f[..., None]


# ------------------------------------------------------------------ 바닥(전장 평면에서 그린 뒤 쿼터뷰로 눕힌다)
def field_texture(cols, rows, px, kind):
    tw, th = cols * px, rows * px
    img = np.zeros((th, tw, 3), np.float32)
    if kind == "stage":
        a, b = hexc(TH["stage"][0]), hexc(TH["stage"][1])
    else:
        a, b = hexc(TH["outer"][0]), hexc(TH["outer"][1])
    for c in range(cols):
        for r in range(rows):
            base = a if (c + r) % 2 == 0 else b
            base = base * (0.92 + 0.16 * rng.random()) + rng.normal(0, 2.5, 3)
            m = np.zeros((th, tw), np.float32)
            m[r * px + 2:(r + 1) * px - 2, c * px + 2:(c + 1) * px - 2] = 1
            wash(img, m, base.astype(np.float32), vary=0.2, edge=0.25, grain=0.08)
    if kind == "stage":
        # 작은 모자이크 조각(테세라): 판마다 4x4, 조각마다 농담이 다르다
        t = px // 4
        tess = rng.random((rows * 4, cols * 4)).astype(np.float32)
        tess = cv2.resize(tess, (tw, th), interpolation=cv2.INTER_NEAREST)
        if TH.get("tess", True):
            img *= (0.9 + 0.2 * tess)[..., None]
            for i in range(cols * 4 + 1):
                cv2.line(img, (i * t, 0), (i * t, th), (40, 33, 33), 1, cv2.LINE_AA)
            for j in range(rows * 4 + 1):
                cv2.line(img, (0, j * t), (tw, j * t), (40, 33, 33), 1, cv2.LINE_AA)
        else:
            tess = tess * 0.3 + 0.35
        stage_extra(img, cols, rows, px)
        # 가운데 문장: 붉은 고리 + 금빛 일곱 꼭지 별(72악마의 인장)
        cx, cy = tw / 2, th / 2
        seal = np.zeros((th, tw), np.float32)
        yy, xx = np.mgrid[0:th, 0:tw].astype(np.float32)
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / px
        ring = ((d > 1.92) & (d < 2.2)).astype(np.float32)
        ring2 = ((d > 1.55) & (d < 1.66)).astype(np.float32)
        worn = fbm(th, tw, base=40, octaves=3)
        wornm = np.clip((worn - 0.36) * 5.0, 0, 1)
        red, gold = hexc(TH["red"]), hexc(TH["gold"])
        tessk = (0.8 + 0.4 * tess)[..., None]
        k = (ring * wornm * 0.85)[..., None]
        img[:] = img * (1 - k) + red * tessk * k
        k = (ring2 * wornm * 0.8)[..., None]
        img[:] = img * (1 - k) + gold * tessk * 0.85 * k
        star = np.zeros((th, tw), np.uint8)
        seal_kind = TH.get("seal", "star")
        pts = [(cx + math.cos(-math.pi / 2 + i * 2 * math.pi / 7) * 1.5 * px, cy + math.sin(-math.pi / 2 + i * 2 * math.pi / 7) * 1.5 * px) for i in range(7)]
        lw = max(3, px // 14)
        if seal_kind == "star":
            for i in range(7):
                p, q = pts[i], pts[(i + 3) % 7]
                cv2.line(star, (int(p[0]), int(p[1])), (int(q[0]), int(q[1])), 255, lw, cv2.LINE_AA)
        elif seal_kind == "wheel":   # 룰렛 바퀴: 바퀴살 18개 + 안쪽 고리
            for i in range(18):
                a = i * 2 * math.pi / 18
                cv2.line(star, (int(cx + math.cos(a) * 0.5 * px), int(cy + math.sin(a) * 0.5 * px)), (int(cx + math.cos(a) * 1.5 * px), int(cy + math.sin(a) * 1.5 * px)), 255, lw, cv2.LINE_AA)
            cv2.circle(star, (int(cx), int(cy)), int(0.5 * px), 255, lw, cv2.LINE_AA)
            cv2.circle(star, (int(cx), int(cy)), int(1.5 * px), 255, lw, cv2.LINE_AA)
        elif seal_kind == "coin":    # 동전: 겹고리 + 네모 구멍
            cv2.circle(star, (int(cx), int(cy)), int(1.45 * px), 255, lw, cv2.LINE_AA)
            cv2.circle(star, (int(cx), int(cy)), int(1.2 * px), 255, max(2, lw // 2), cv2.LINE_AA)
            q = int(0.42 * px)
            cv2.rectangle(star, (int(cx) - q, int(cy) - q), (int(cx) + q, int(cy) + q), 255, lw, cv2.LINE_AA)
        else:                        # 눈: 아몬드 눈꺼풀 두 줄 + 속눈썹
            for sgn in (-1, 1):
                arc = [(int(cx + x * px), int(cy + sgn * (1 - (x / 1.6) ** 2) * 0.75 * px)) for x in np.linspace(-1.6, 1.6, 24)]
                cv2.polylines(star, [np.array(arc, np.int32)], False, 255, lw, cv2.LINE_AA)
            for x in np.linspace(-1.1, 1.1, 7):
                y = -(1 - (x / 1.6) ** 2) * 0.75
                cv2.line(star, (int(cx + x * px), int(cy + y * px)), (int(cx + x * 1.15 * px), int(cy + (y - 0.32) * px)), 255, max(2, lw // 2), cv2.LINE_AA)
        k = (star.astype(np.float32) / 255.0 * wornm * 0.7)[..., None]
        img[:] = img * (1 - k) + gold * tessk * 0.8 * k
        cv2.circle(star, (int(cx), int(cy)), int(0.42 * px), 0, -1)
        eye = ((d < 0.36) & (d > 0.24)).astype(np.float32)
        k = (eye * wornm * 0.8)[..., None]
        img[:] = img * (1 - k) + red * tessk * k
        # 테두리 띠: 붉은색과 상아색 조각이 번갈아 놓인다
        bw = px // 6
        band = np.zeros((th, tw), np.float32)
        band[:bw] = 1; band[-bw:] = 1; band[:, :bw] = 1; band[:, -bw:] = 1
        chk = ((xx // bw + yy // bw) % 2).astype(np.float32)
        ivory = hexc(TH["ivory"])
        col = red[None, None, :] * chk[..., None] + ivory[None, None, :] * (1 - chk[..., None])
        k = (band * (0.55 + 0.35 * wornm))[..., None]
        img[:] = img * (1 - k) + col * (0.75 + 0.3 * tess[..., None]) * k
        # 판 사이 줄눈은 잉크 선으로
        for c in range(cols + 1):
            ink_line(img, [(c * px, 0), (c * px, th)], width=0.9, jitter=0.8, alpha=0.75)
        for r in range(rows + 1):
            ink_line(img, [(0, r * px), (tw, r * px)], width=0.9, jitter=0.8, alpha=0.75)
        # 얼룩과 금
        stain = fbm(th, tw, base=5, octaves=4)
        img *= (0.82 + 0.36 * stain)[..., None]
        blood = np.clip((fbm(th, tw, base=9, octaves=3) - 0.66) * 6, 0, 1)[..., None]
        img[:] = img * (1 - blood * TH["bloodk"]) + hexc(TH["blood"]) * blood * TH["bloodk"]
        for _ in range(9):
            p = np.array([rng.random() * tw, rng.random() * th])
            ang = rng.random() * 6.28
            pts = [p]
            for _ in range(int(4 + rng.random() * 5)):
                ang += rng.normal(0, 0.6)
                p = p + np.array([math.cos(ang), math.sin(ang)]) * px * (0.12 + 0.2 * rng.random())
                pts.append(p)
            ink_line(img, pts, width=0.5, jitter=0.6, alpha=0.6)
    else:
        for c in range(cols + 1):
            ink_line(img, [(c * px, 0), (c * px, th)], width=0.8, jitter=1.0, alpha=0.55)
        for r in range(rows + 1):
            ink_line(img, [(0, r * px), (tw, r * px)], width=0.8, jitter=1.0, alpha=0.55)
        img *= (0.75 + 0.5 * fbm(th, tw, base=4, octaves=4))[..., None]
    return img


def stage_extra(img, cols, rows, px):
    """테마별 바닥 결: 펠트는 금실 마름모 격자, 금고는 판마다 리벳, VIP는 금빛 대리석 결."""
    th, tw = img.shape[:2]
    gold = hexc(TH["gold"])
    if not TH.get("tess", True) and not TH.get("rivets") and not TH.get("veins"):
        lat = np.zeros((th, tw), np.uint8)
        step = px // 2
        for k in range(-th // step - 2, tw // step + th // step + 2):
            cv2.line(lat, (k * step, 0), (k * step + th, th), 255, 1, cv2.LINE_AA)
            cv2.line(lat, (k * step, 0), (k * step - th, th), 255, 1, cv2.LINE_AA)
        k = (lat.astype(np.float32) / 255.0 * 0.28)[..., None]
        img[:] = img * (1 - k) + gold * k
    if TH.get("rivets"):
        for c in range(cols):
            for r in range(rows):
                for (u, v) in ((0.14, 0.14), (0.86, 0.14), (0.14, 0.86), (0.86, 0.86)):
                    p = (int((c + u) * px), int((r + v) * px))
                    cv2.circle(img, p, max(3, px // 22), tuple(float(x) for x in gold * 0.8), -1, cv2.LINE_AA)
                    cv2.circle(img, p, max(3, px // 22), tuple(float(x) for x in INK), 1, cv2.LINE_AA)
    if TH.get("veins"):
        vein = np.zeros((th, tw), np.float32)
        for _ in range(cols * rows // 3):
            p = np.array([rng.random() * tw, rng.random() * th])
            ang = rng.random() * 6.28
            pts = [p]
            for _ in range(int(6 + rng.random() * 8)):
                ang += rng.normal(0, 0.45)
                p = p + np.array([math.cos(ang), math.sin(ang)]) * px * (0.15 + 0.25 * rng.random())
                pts.append(p)
            cv2.polylines(vein, [np.array(pts, np.int32)], False, 1.0, 2, cv2.LINE_AA)
        vein = cv2.GaussianBlur(vein, (0, 0), 1.2)
        k = (np.clip(vein, 0, 1) * 0.6)[..., None]
        img[:] = img * (1 - k) + gold * k


def lay_field(dst, tex, x0, y0, cols, rows):
    """전장 평면 그림을 쿼터뷰 마름모로 눕혀 dst에 얹는다."""
    th, tw = tex.shape[:2]
    src = np.float32([[0, 0], [tw, 0], [0, th]])
    d = np.float32([scr(x0, y0), scr(x0 + cols, y0), scr(x0, y0 + rows)])
    M = cv2.getAffineTransform(src, d)
    warped = cv2.warpAffine(tex, M, (W, H), flags=cv2.INTER_AREA)
    mask = cv2.warpAffine(np.ones((th, tw), np.float32), M, (W, H), flags=cv2.INTER_LINEAR)[..., None]
    dst[:] = dst * (1 - mask) + warped * mask


# ------------------------------------------------------------------ 벽(평면으로 그린 뒤 비스듬히 세운다)
def wall_texture(length_px, height_px, seed):
    r = np.random.default_rng(seed)
    img = np.zeros((height_px, length_px, 3), np.float32)
    base = hexc(TH["wall"])
    course = height_px // 7
    y = 0
    row = 0
    while y < height_px:
        x = -int(r.random() * course * 2)
        while x < length_px:
            bw = int(course * (1.6 + 1.2 * r.random()))
            m = np.zeros((height_px, length_px), np.float32)
            m[max(0, y + 1):y + course - 1, max(0, x + 1):max(0, x + bw - 1)] = 1
            col = base * (0.8 + 0.4 * r.random()) + r.normal(0, 2, 3)
            wash(img, m, col.astype(np.float32), vary=0.25, edge=0.3, grain=0.1)
            x += bw
        y += course
        row += 1
    # 맨 위 돌림띠
    cor = int(course * 0.7)
    m = np.zeros((height_px, length_px), np.float32); m[:cor] = 1
    wash(img, m, hexc(TH["cornice"]), vary=0.2, edge=0.3)
    ink_line(img, [(0, cor), (length_px, cor)], width=1.2, jitter=1.0)
    arches = []
    span = int(height_px * 1.02)
    n = max(1, length_px // span)
    gap = length_px / n
    for i in range(n):
        cx = gap * (i + 0.5)
        aw, ah = gap * 0.46, height_px * 0.6
        top = height_px * 0.26
        m = np.zeros((height_px, length_px), np.uint8)
        cv2.rectangle(m, (int(cx - aw / 2), int(top + aw / 2)), (int(cx + aw / 2), height_px), 255, -1)
        cv2.ellipse(m, (int(cx), int(top + aw / 2)), (int(aw / 2), int(aw / 2)), 0, 180, 360, 255, -1, cv2.LINE_AA)
        mf = m.astype(np.float32) / 255
        wash(img, mf, hexc("#0e0a0d"), vary=0.3, edge=-0.5)
        # 아치 테두리 돌
        pts = [(cx - aw / 2, height_px)] + [(cx + math.cos(a) * aw / 2, top + aw / 2 + math.sin(a) * aw / 2) for a in np.linspace(math.pi, 2 * math.pi, 14)] + [(cx + aw / 2, height_px)]
        ink_line(img, pts, width=1.6, jitter=1.0)
        pts2 = [(cx - aw * 0.62, height_px)] + [(cx + math.cos(a) * aw * 0.62, top + aw / 2 + math.sin(a) * aw * 0.62) for a in np.linspace(math.pi, 2 * math.pi, 14)] + [(cx + aw * 0.62, height_px)]
        ink_line(img, pts2, width=0.9, jitter=1.0, alpha=0.7)
        arches.append((cx, top + aw * 0.75, aw))
    img *= (0.7 + 0.6 * fbm(height_px, length_px, base=6, octaves=4, seed=seed + 5))[..., None]
    # 아래로 갈수록 어둡게(바닥 그늘), 위는 조금 밝게
    grad = np.linspace(1.08, 0.62, height_px, dtype=np.float32)[:, None, None]
    img *= grad
    return img, arches, gap


def lay_wall(dst, tex, p_bottom_a, p_bottom_b, height):
    th, tw = tex.shape[:2]
    a, b = np.array(p_bottom_a, np.float32), np.array(p_bottom_b, np.float32)
    src = np.float32([[0, th], [tw, th], [0, 0]])
    d = np.float32([a, b, a - np.array([0, height], np.float32)])
    M = cv2.getAffineTransform(src, d)
    warped = cv2.warpAffine(tex, M, (W, H), flags=cv2.INTER_AREA)
    mask = cv2.warpAffine(np.ones((th, tw), np.float32), M, (W, H), flags=cv2.INTER_LINEAR)[..., None]
    dst[:] = dst * (1 - mask) + warped * mask
    return M


def main():
    os.makedirs(OUT, exist_ok=True)
    img = np.zeros((H, W, 3), np.float32)
    # 1. 밤: 위는 보랏빛 검정, 아래는 따뜻한 검정
    yy = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
    img[:] = hexc(TH["sky"][0]) * (1 - yy) + hexc(TH["sky"][1]) * yy
    img *= (0.8 + 0.4 * fbm(H, W, base=4, octaves=4))[..., None]

    # 2. 바깥 바닥(무대보다 낮은 모래 고리)
    M0 = 3.0   # 무대 밖으로 나간 칸 수
    outer = field_texture((FW + int(M0 * 2)) // 2, (FH + int(M0 * 2)) // 2, 128, "outer")
    lay_field(img, outer, -M0, -M0, FW + M0 * 2, FH + M0 * 2)
    # 무대에서 멀어질수록 어둠에 잠긴다
    cy, cx = scr(FW / 2, FH / 2)[1], scr(FW / 2, FH / 2)[0]
    Y, X = np.mgrid[0:H, 0:W].astype(np.float32)
    dd = np.sqrt(((X - cx) / (620 * S)) ** 2 + ((Y - cy) / (330 * S)) ** 2)
    img *= np.clip(1.25 - dd * 0.75, 0.12, 1.0)[..., None]

    # 3. 뒷벽 두 장. 무대 뒤 가장자리에서 M0칸 떨어진 곳에 선다
    WH = int(170 * S * ZS)
    lw_a, lw_b = scr(-M0, FH + M0), scr(-M0, -M0)
    rw_a, rw_b = scr(-M0, -M0), scr(FW + M0, -M0)
    ltex, larch, lgap = wall_texture(int(np.linalg.norm(lw_b - lw_a) * 1.0), WH, 11)
    rtex, rarch, rgap = wall_texture(int(np.linalg.norm(rw_b - rw_a) * 1.0), WH, 23)
    rtex *= 0.8   # 오른쪽 벽은 그늘 쪽
    ML = lay_wall(img, ltex, lw_a, lw_b, WH)
    MR = lay_wall(img, rtex, rw_a, rw_b, WH)
    ink_line(img, [lw_b, lw_b - np.array([0, WH])], width=1.6)
    ink_line(img, [lw_a, lw_b, rw_b], width=1.4, alpha=0.8)

    def on_wall(M, u, v):
        p = M @ np.array([u, v, 1.0])
        return p

    meta = {"torches": [], "eyes": [], "ledges": []}
    # 아치 안의 구경꾼 눈(게임에서 깜빡이게 한다) 위치만 적어 둔다
    for M, arches, tex in ((ML, larch, ltex), (MR, rarch, rtex)):
        for (ax, ay, aw) in arches:
            for k in range(int(1 + rng.random() * 3)):
                ex = ax + (rng.random() - 0.5) * aw * 0.55
                ey = ay + rng.random() * aw * 0.7
                p = on_wall(M, ex, ey)
                meta["eyes"].append([round(float(p[0] / S), 1), round(float(p[1] / S), 1), round(float(2.0 + rng.random() * 1.6), 2)])
    # 횃불: 아치 사이 벽에 건다
    for M, arches, gap, tex in ((ML, larch, lgap, ltex), (MR, rarch, rgap, rtex)):
        th_ = tex.shape[0]
        for i in range(len(arches) + 1):
            u = gap * i
            if u < 20 or u > tex.shape[1] - 20:
                continue
            p = on_wall(M, u, th_ * 0.42)
            meta["torches"].append([round(float(p[0] / S), 1), round(float(p[1] / S), 1)])
            # 횃불 받침(쇠 바구니)
            q = p.copy()
            pts = [q + np.array([-7, 0]) * S, q + np.array([7, 0]) * S, q + np.array([4, 12]) * S, q + np.array([-4, 12]) * S]
            wash(img, poly_mask(pts), hexc("#1a1414"), vary=0.2, edge=0.2)
            ink_line(img, pts, width=1.1, jitter=0.6, closed=True)
            ink_line(img, [q + np.array([0, 12]) * S, q + np.array([0, 30]) * S], width=1.6, jitter=0.5)
    # 붉은 휘장: 벽마다 가운데쯤에 금빛 인장과 함께
    for M, tex, us in ((ML, ltex, (0.55,)), (MR, rtex, (0.23, 0.62))):
        th_, tw_ = tex.shape[:2]
        for uf in us:
            u = tw_ * uf
            bw = th_ * 0.2
            top, bot = th_ * 0.1, th_ * 0.74
            c = [on_wall(M, u - bw / 2, top), on_wall(M, u + bw / 2, top), on_wall(M, u + bw / 2, bot), on_wall(M, u, bot + bw * 0.45), on_wall(M, u - bw / 2, bot)]
            wash(img, poly_mask(c), hexc(TH["banner"]), vary=0.3, edge=0.35, seed=int(u))
            ink_line(img, c, width=1.4, jitter=0.9, closed=True)
            g = on_wall(M, u, (top + bot) / 2)
            rr = bw * 0.26
            circ = [g + np.array([math.cos(a) * rr * 0.72, math.sin(a) * rr]) for a in np.linspace(0, 2 * math.pi, 18)]
            ink_line(img, circ, width=1.3, jitter=0.5, color=hexc(TH["gold"]), alpha=0.85)
            tri = [g + np.array([math.cos(a) * rr * 0.6, math.sin(a) * rr * 0.85]) for a in (-math.pi / 2, math.pi / 6, 5 * math.pi / 6)]
            ink_line(img, tri, width=1.1, jitter=0.4, color=hexc(TH["gold"]), alpha=0.85, closed=True)
    # 벽 위 턱(구경꾼 악마를 앉힐 자리)
    for M, tex, us in ((ML, ltex, (0.3, 0.8)), (MR, rtex, (0.42, 0.8))):
        for uf in us:
            p = on_wall(M, tex.shape[1] * uf, 0)
            meta["ledges"].append([round(float(p[0] / S), 1), round(float(p[1] / S), 1)])

    # 4. 무대: 옆면(두께) 먼저, 그다음 윗면
    DEP = 30 * S * ZS
    left, bottom, right = scr(0, FH), scr(FW, FH), scr(FW, 0)
    d = np.array([0, DEP])
    for a, b, colhex, k in ((left, bottom, "#4a3f3c", 1.0), (bottom, right, "#33292a", 1.0)):
        face = [a, b, b + d, a + d]
        wash(img, poly_mask(face), hexc(colhex), vary=0.25, edge=0.3)
        n = 9 if k else 5
        L = np.linalg.norm(b - a)
        nb = int(L / (44 * S))
        for i in range(1, nb):
            t = (i + (rng.random() - 0.5) * 0.3) / nb
            p = a + (b - a) * t
            ink_line(img, [p + d * 0.05, p + d * 0.48], width=0.9, jitter=0.6, alpha=0.75)
            t2 = (i + 0.5 + (rng.random() - 0.5) * 0.3) / nb
            p2 = a + (b - a) * t2
            ink_line(img, [p2 + d * 0.5, p2 + d * 0.98], width=0.9, jitter=0.6, alpha=0.75)
        ink_line(img, [a + d * 0.5, b + d * 0.5], width=0.9, jitter=0.8, alpha=0.75)
        ink_line(img, [a + d, b + d], width=1.8, jitter=0.9)
    # 무대 아래 그림자
    sh = poly_mask([left + d, bottom + d, right + d, right + d + np.array([0, 60 * S]), bottom + d + np.array([0, 90 * S]), left + d + np.array([0, 60 * S])])
    sh = cv2.GaussianBlur(sh, (0, 0), 22 * S)
    img *= (1 - 0.75 * sh)[..., None]
    for a, b in ((left, bottom), (bottom, right)):
        face = [a, b, b + d, a + d]
        m = poly_mask(face)[..., None]
        # 옆면은 그림자 뒤에 다시 살린다(위에서 이미 칠했으니 밝기만 조금 되돌린다)
        img[:] = img * (1 - m * 0.0)
    stage = field_texture(FW, FH, 96, "stage")
    lay_field(img, stage, 0, 0, FW, FH)
    ink_line(img, [scr(0, 0), scr(FW, 0), scr(FW, FH), scr(0, FH)], width=2.0, jitter=0.9, closed=True)
    ink_line(img, [left, left + d], width=1.8); ink_line(img, [bottom, bottom + d], width=1.8); ink_line(img, [right, right + d], width=1.8)

    # 5. 빛: 횃불의 따뜻한 웅덩이, 무대 위로 떨어지는 달빛, 가장자리 어둠
    lit = img.copy()
    warm = hexc(TH["warm"]) / 255.0
    light = np.zeros((H, W, 3), np.float32)
    for (tx, ty) in meta["torches"]:
        glow(light, (tx * S, ty * S), 190 * S, warm, 1.25)
        glow(light, (tx * S, (ty + 130) * S), 300 * S, warm, 0.5)   # 바닥에 번진 빛
    moon = np.zeros((H, W, 3), np.float32)
    glow(moon, (cx, cy - 10 * S), 520 * S, hexc(TH["moon"]) / 255.0, 0.55)
    img = lit * (0.55 + light * 1.7 + moon * 1.0)
    # 무대 윗면은 조금 더 또렷하게
    stage_m = cv2.GaussianBlur(poly_mask([scr(0, 0), scr(FW, 0), scr(FW, FH), scr(0, FH)]), (0, 0), 2)[..., None]
    img = img * (1 + 0.22 * stage_m)
    # 무대 앞 모서리의 밝은 테(두께가 읽히게)
    ink_line(img, [left + np.array([0, 2.0]), bottom + np.array([0, 2.0]), right + np.array([0, 2.0])], width=0.8, jitter=0.5, color=hexc("#e8dfcf"), alpha=0.35)
    vig = np.clip(1.12 - ((X - W * 0.42) / (W * 0.62)) ** 2 - ((Y - H * 0.47) / (H * 0.62)) ** 2, 0.25, 1.0)
    img *= vig[..., None]
    # 살짝 보랏빛으로 식힌 그림자
    lum = img.mean(2, keepdims=True)
    img = img + (hexc(TH["cool"]) / 255.0) * 22.0 * np.clip(1 - lum / 70.0, 0, 1)

    out = np.clip(img, 0, 255).astype(np.uint8)
    tag = "" if (FW, FH) == (12, 6) else "_%dx%d" % (FW, FH)
    cv2.imwrite(os.path.join(OUT, "arena%s.png" % tag), out[..., ::-1])
    import json
    json.dump(meta, open(os.path.join(ROOT, "data/arena%s.json" % tag), "w"))
    cv2.imwrite("/tmp/arena_preview.jpg", cv2.resize(out[..., ::-1], (1280, 720), interpolation=cv2.INTER_AREA))
    print("ok", meta["torches"], len(meta["eyes"]))


if __name__ == "__main__":
    import sys
    # python3 tools/make_bg.py [W H]  (없으면 12×6). 맵별 전장 크기는 balance battle.fields
    if len(sys.argv) >= 3:
        FW, FH = int(sys.argv[1]), int(sys.argv[2])
        ZS = min(1.0, (18.0 / (FW + FH)) ** 0.4)   # arena.gd view_scale와 같은 식
    TH = THEMES.get((FW, FH), THEMES[(12, 6)])
    main()
