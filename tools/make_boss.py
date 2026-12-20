"""10층 보스 5명(하우스 간부)의 임시 그림: 폴리곤 덩어리 여러 개를 뭉친 모습.

사용자 지시(2026-12-20): "보스는 폴리곤 덩어리들 뭉쳐서 일단 구현, 이미지·패턴·기믹은 같이 정하자".
그래서 이 그림은 자리 채움이다. 덩어리(몸통·머리·소품)마다 따로 삼각형 면으로 깎고
면마다 평평한 명암을 넣은 뒤 뒤에서 앞으로 겹친다. 색은 아트 방향 팔레트(밤 검정·폼페이 빨강·
대리석 상아·금박·황제 보라)만 쓴다. 시드 고정이라 다시 돌려도 같은 그림이 나온다.

결과: assets/processed/units/boss_<이름>.png(+_n, _poly, _poly_n), data/art_sizes.json에 크기·눈 추가.
"""
import json
import os
import zlib

import cv2
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import Delaunay

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets/processed/units")
LIGHT = np.array([-0.45, -0.55, 0.70])
LIGHT /= np.linalg.norm(LIGHT)
PAD = 14
INK = np.array([18, 12, 16], np.float64)   # BGR

# 팔레트(BGR)
BLACK = (22, 16, 20)
COAL = (40, 30, 34)
IRON = (74, 70, 66)
STEEL = (112, 104, 96)
RED = (30, 34, 150)
RED_D = (26, 24, 104)
BLOOD = (36, 40, 186)
IVORY = (200, 214, 226)
BONE = (160, 176, 190)
GOLD = (70, 160, 208)
GOLD_D = (44, 112, 156)
PURPLE = (80, 30, 96)
PURPLE_D = (56, 22, 66)
SKIN = (78, 86, 168)      # 붉은 악마 피부
SKIN_D = (52, 56, 120)
EMBER = (50, 128, 228)


def ell(cx, cy, rx, ry, n=9, rot=0.0):
    a = np.linspace(0, np.pi * 2, n, endpoint=False) + rot
    return np.stack([cx + np.cos(a) * rx, cy + np.sin(a) * ry], 1)


def P(*pts):
    return np.array(pts, np.float64)


def chunk(img, alpha, lab_n, pts, col, rng, step=None, flat=0.0):
    """덩어리 하나: 다각형 안을 삼각형으로 깎아 면마다 명암을 넣고 img 위에 덮는다."""
    h, w = alpha.shape
    mask = np.zeros((h, w), np.uint8)
    cv2.fillPoly(mask, [np.round(pts).astype(np.int32)], 255, lineType=cv2.LINE_8)
    solid = mask > 0
    if not solid.any():
        return
    area = solid.sum()
    step = step or max(9.0, np.sqrt(area) / 3.6)
    ys, xs = np.nonzero(solid)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    gy, gx = np.mgrid[y0 + step / 2:y1:step, x0 + step / 2:x1:step * 0.866]
    gx = gx + (np.arange(gx.shape[0])[:, None] % 2) * step * 0.43
    grid = np.stack([gx.ravel(), gy.ravel()], 1) + rng.normal(0, step * 0.2, (gx.size, 2))
    gi = np.clip(grid.astype(int), 0, [w - 1, h - 1])
    grid = grid[solid[gi[:, 1], gi[:, 0]]]
    # 윤곽 꼭짓점과 변 중간점
    edge = [pts]
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        L = np.linalg.norm(b - a)
        k = int(L // (step * 1.1))
        for j in range(1, k + 1):
            edge.append(((a + (b - a) * j / (k + 1)) + rng.normal(0, 0.6, 2))[None])
    allp = np.unique(np.round(np.concatenate(edge + [grid]), 1), axis=0)
    if len(allp) < 3:
        return
    tri = Delaunay(allp)
    dist = ndi.distance_transform_edt(solid)
    r = max(4.0, dist.max())
    dome = np.sqrt(np.clip(1.0 - (1.0 - np.clip(dist / r, 0, 1)) ** 2, 0, 1)) * r * (0.9 - flat * 0.7)
    lab = np.zeros((h, w), np.int32)
    shades = [0.0]
    normals = [np.array([0, 0, 1.0])]
    for t in tri.simplices:
        p = allp[t]
        c = p.mean(0)
        if not solid[int(np.clip(c[1], 0, h - 1)), int(np.clip(c[0], 0, w - 1))]:
            continue
        z = np.array([dome[int(np.clip(q[1], 0, h - 1)), int(np.clip(q[0], 0, w - 1))] for q in p])
        z += rng.normal(0, r * 0.1, 3)
        a = np.array([p[1][0] - p[0][0], p[1][1] - p[0][1], z[1] - z[0]])
        b = np.array([p[2][0] - p[0][0], p[2][1] - p[0][1], z[2] - z[0]])
        nn = np.cross(a, b)
        if nn[2] < 0:
            nn = -nn
        nn /= max(np.linalg.norm(nn), 1e-6)
        normals.append(nn)
        shades.append(float(np.clip(nn @ LIGHT, 0, 1)))
        cv2.fillConvexPoly(lab, np.round(p).astype(np.int32), len(shades) - 1)
    lab[~solid] = 0
    hole = solid & (lab == 0)
    if hole.any():
        idx = ndi.distance_transform_edt(lab == 0, return_distances=False, return_indices=True)
        lab[hole] = lab[idx[0], idx[1]][hole]
    sh = np.array(shades)
    k = 0.66 + 0.5 * sh + rng.normal(0, 0.03, len(sh))
    face = np.array(col, np.float64)[None] * k[:, None]
    out = face[lab]
    border = (cv2.morphologyEx(lab.astype(np.float32), cv2.MORPH_GRADIENT, np.ones((2, 2), np.uint8)) > 0) & solid
    out[border] *= 0.84
    ink = solid & ~ndi.binary_erosion(solid, iterations=2)
    out[ink] = out[ink] * 0.3 + INK * 0.7
    img[solid] = out[solid]
    alpha[solid] = 255
    nm = np.array(normals)[lab]
    lab_n[solid] = nm[solid]


def eye_dot(img, cx, cy, r, col=(14, 10, 16)):
    dia = np.array([[cx, cy - r * 1.25], [cx + r, cy], [cx, cy + r * 1.25], [cx - r, cy]])
    cv2.fillConvexPoly(img, np.round(dia).astype(np.int32), col, lineType=cv2.LINE_AA)


# ── 보스 다섯: 덩어리 목록(뒤 → 앞). 좌표는 캔버스 픽셀, 오른쪽을 본다 ──

def bellboy():
    """1맵 벨보이장: 붉은 제복, 둥근 모자, 높이 든 금빛 호출 종."""
    W, H = 300, 470
    C = []
    C += [(P((112, 330), (140, 330), (136, 452), (104, 452)), BLACK), (P((158, 330), (186, 330), (192, 452), (160, 452)), BLACK)]
    C += [(P((96, 446), (140, 446), (142, 466), (88, 466)), COAL), (P((156, 446), (200, 446), (206, 466), (154, 466)), COAL)]
    C += [(P((92, 190), (82, 250), (60, 310), (70, 318), (104, 262)), RED_D)]           # 뒤 팔
    C += [(P((100, 180), (200, 180), (214, 300), (196, 344), (104, 344), (86, 300)), RED)]   # 몸통
    C += [(P((146, 184), (154, 184), (156, 340), (144, 340)), GOLD_D)]                    # 앞섶
    C += [(ell(150, 210 + i * 30, 6, 6, 6), GOLD) for i in range(4)]                       # 단추
    C += [(P((86, 182), (122, 176), (118, 198), (82, 202)), GOLD), (P((178, 176), (214, 182), (218, 202), (182, 198)), GOLD)]   # 견장
    C += [(P((196, 196), (226, 150), (244, 92), (258, 98), (244, 162), (214, 214)), RED)]  # 든 팔
    C += [(ell(252, 84, 13, 11, 7), SKIN)]                                                   # 손
    C += [(P((222, 74), (282, 74), (276, 52), (262, 34), (242, 34), (228, 52)), GOLD)]      # 종
    C += [(P((214, 72), (290, 72), (292, 84), (212, 84)), GOLD_D), (ell(252, 26, 6, 6, 6), GOLD)]
    C += [(P((126, 150), (176, 150), (172, 186), (130, 186)), SKIN_D)]                     # 목
    C += [(ell(150, 124, 40, 42, 10), SKIN)]                                                  # 머리
    C += [(P((118, 98), (104, 60), (128, 88)), BONE), (P((182, 98), (198, 58), (174, 88)), BONE)]   # 뿔
    C += [(P((118, 96), (184, 96), (180, 62), (122, 62)), RED), (P((116, 96), (186, 96), (186, 106), (116, 106)), GOLD)]  # 모자
    eyes = [(160, 126, 4.5), (182, 122, 4.0)]
    return "boss_bellboy", W, H, C, eyes


def changer():
    """2맵 영혼 환전상: 구부정한 보라 외투, 위로 든 저울, 둥둥 뜬 동전."""
    W, H = 380, 430
    C = []
    C += [(P((60, 420), (110, 250), (180, 200), (270, 240), (320, 420)), PURPLE_D)]       # 외투 뒤
    C += [(P((90, 420), (130, 260), (190, 226), (256, 262), (292, 420)), PURPLE)]          # 외투
    C += [(P((170, 250), (210, 250), (214, 420), (166, 420)), PURPLE_D)]
    C += [(P((130, 270), (96, 330), (110, 344), (152, 296)), PURPLE)]                       # 뒤 팔
    C += [(ell(104, 344, 12, 10, 7), BONE)]
    C += [(P((240, 266), (300, 200), (310, 150), (326, 156), (318, 214), (256, 292)), PURPLE)]   # 든 팔
    C += [(ell(318, 146, 12, 10, 7), BONE)]
    C += [(P((314, 40), (322, 40), (322, 150), (314, 150)), GOLD_D)]                        # 저울 기둥
    C += [(P((250, 56), (386 - 6, 56), (380, 66), (250, 66)), GOLD)]                        # 저울 대
    C += [(P((236, 110), (284, 110), (276, 124), (244, 124)), GOLD), (P((352, 98), (376, 98), (372, 110), (356, 110)), GOLD)]   # 접시
    C += [(P((258, 66), (262, 66), (262, 110), (258, 110)), GOLD_D), (P((362, 66), (366, 66), (366, 98), (362, 98)), GOLD_D)]
    C += [(ell(260, 100, 8, 8, 6), IVORY)]                                                    # 혼 한 점
    C += [(ell(c[0], c[1], 9, 7, 6, 0.4), GOLD) for c in [(48, 200), (70, 150), (36, 270), (350, 250)]]   # 뜬 동전
    C += [(ell(196, 196, 44, 40, 10), BONE)]                                                  # 머리(해골빛)
    C += [(P((150, 200), (190, 150), (246, 196), (236, 236), (156, 236)), PURPLE_D)]        # 두건
    eyes = [(206, 204, 4.5), (228, 200, 4.0)]
    extra = [("ring", (227, 200, 11))]                                                         # 외눈 안경
    return "boss_changer", W, H, C, eyes, extra


def vault():
    """3맵 대금고지기: 금고 같은 네모 몸통, 금빛 다이얼, 굵은 팔과 사슬."""
    W, H = 420, 420
    C = []
    C += [(P((120, 340), (170, 340), (166, 412), (112, 412)), COAL), (P((250, 340), (300, 340), (308, 412), (254, 412)), COAL)]
    C += [(P((70, 170), (30, 250), (40, 340), (84, 340), (96, 250)), IRON)]                 # 뒤 팔
    C += [(ell(60, 350, 30, 24, 8), STEEL)]
    C += [(P((100, 120), (320, 120), (336, 352), (84, 352)), STEEL)]                        # 금고 몸통
    C += [(P((116, 140), (304, 140), (314, 334), (106, 334)), IRON)]                        # 문
    C += [(ell(210, 236, 52, 50, 12), GOLD)]                                                  # 다이얼
    C += [(ell(210, 236, 30, 29, 10), GOLD_D)]
    C += [(P((206, 196), (214, 196), (214, 236), (206, 236)), GOLD)]
    C += [(P((300, 170), (304, 170), (304, 210), (300, 210)), GOLD), (P((300, 270), (304, 270), (304, 310), (300, 310)), GOLD)]   # 경첩
    C += [(P((326, 150), (390, 220), (380, 330), (340, 340), (344, 240)), IRON)]            # 앞 팔
    C += [(ell(366, 346, 34, 26, 8), STEEL)]
    C += [(ell(x, 380 + (i % 2) * 6, 10, 7, 6, 0.3 * i), GOLD_D) for i, x in enumerate(range(20, 400, 24)) if not 100 < x < 330]   # 사슬
    C += [(ell(210, 92, 46, 36, 9), SKIN)]                                                    # 작은 머리
    C += [(P((172, 78), (146, 34), (184, 66)), BONE), (P((248, 78), (274, 34), (236, 66)), BONE)]
    eyes = [(220, 94, 4.5), (242, 90, 4.0)]
    return "boss_vault", W, H, C, eyes


def eye():
    """4맵 천장의 감시 눈: 사슬에 매달린 큰 눈알, 보라 눈꺼풀, 아래로 늘어진 촉수."""
    W, H = 360, 460
    C = []
    C += [(P((170, 0), (178, 0), (178, 120), (170, 120)), GOLD_D), (P((120, 0), (126, 0), (150, 120), (144, 120)), GOLD_D), (P((228, 0), (234, 0), (206, 120), (200, 120)), GOLD_D)]
    C += [(P((90, 140), (270, 140), (250, 118), (110, 118)), GOLD)]                         # 샹들리에 테
    for i, x in enumerate([110, 150, 196, 240]):                                              # 촉수
        C += [(P((x, 280), (x + 22, 280), (x + 14 + (i % 2) * 10, 380 + i * 8), (x + 4, 440 - (i % 2) * 20), (x - 4, 380)), PURPLE_D)]
    C += [(ell(180, 238, 112, 100, 12), PURPLE)]                                              # 눈꺼풀
    C += [(ell(180, 242, 92, 74, 12), IVORY)]                                                 # 흰자
    C += [(ell(192, 246, 46, 46, 10), BLOOD)]                                                 # 홍채
    C += [(ell(196, 248, 18, 30, 8), BLACK)]                                                  # 동공(세로)
    C += [(P((80, 210), (280, 210), (262, 176), (98, 176)), PURPLE_D)]                      # 윗눈꺼풀 덮개
    eyes = []
    return "boss_eye", W, H, C, eyes


def owner():
    """5맵 하우스 주인: 검은 연미복, 보라 망토, 금관, 큰 뿔, 손에 든 상아 주사위."""
    W, H = 400, 500
    C = []
    C += [(P((60, 480), (100, 220), (200, 190), (300, 220), (340, 480)), PURPLE_D)]       # 망토
    C += [(P((150, 360), (190, 360), (188, 486), (146, 486)), BLACK), (P((210, 360), (250, 360), (258, 486), (214, 486)), BLACK)]
    C += [(P((130, 220), (270, 220), (286, 380), (114, 380)), COAL)]                        # 몸통
    C += [(P((184, 222), (216, 222), (210, 330), (190, 330)), IVORY)]                       # 셔츠
    C += [(P((186, 226), (214, 226), (200, 250)), RED)]                                       # 나비넥타이
    C += [(P((128, 226), (88, 300), (100, 360), (126, 300)), COAL)]                         # 뒤 팔
    C += [(P((266, 226), (320, 268), (336, 320), (316, 330), (290, 290)), COAL)]            # 앞 팔
    C += [(ell(324, 334, 14, 12, 7), SKIN)]
    C += [(P((300, 300), (364, 286), (380, 346), (318, 362)), IVORY)]                       # 주사위
    C += [(ell(c[0], c[1], 5, 5, 6), RED) for c in [(326, 310), (340, 322), (354, 334), (356, 302), (326, 344)]]
    C += [(P((176, 186), (224, 186), (222, 224), (178, 224)), SKIN_D)]
    C += [(ell(200, 150, 50, 52, 10), SKIN)]                                                  # 머리
    C += [(P((156, 130), (110, 70), (96, 20), (130, 60), (170, 114)), BONE), (P((244, 130), (290, 70), (304, 20), (270, 60), (230, 114)), BONE)]   # 큰 뿔
    C += [(P((160, 108), (240, 108), (248, 70), (226, 88), (212, 58), (200, 86), (188, 58), (174, 88), (152, 70)), GOLD)]   # 금관
    C += [(ell(200, 96, 6, 6, 6), BLOOD)]
    eyes = [(212, 152, 5.0), (238, 148, 4.4)]
    return "boss_owner", W, H, C, eyes


def bell():
    """벨보이장 기믹의 프런트 벨: 보라 벨벳 받침 위 금빛 호출 종(구조물)."""
    W, H = 220, 200
    C = []
    C += [(P((30, 150), (190, 150), (204, 186), (16, 186)), PURPLE_D)]                     # 받침
    C += [(P((40, 130), (180, 130), (190, 152), (30, 152)), PURPLE)]                        # 벨벳 방석
    C += [(P((40, 128), (180, 128), (182, 140), (38, 140)), GOLD_D)]                        # 종 받침판
    C += [(P((52, 128), (168, 128), (160, 92), (140, 64), (110, 54), (80, 64), (60, 92)), GOLD)]   # 종
    C += [(P((98, 54), (122, 54), (118, 36), (102, 36)), GOLD_D), (ell(110, 30, 10, 9, 7), GOLD)]  # 누름쇠
    eyes = []
    return "boss_bell", W, H, C, eyes


def guest():
    """벨보이장이 부르는 손님: 목욕 가운 차림의 창백한 영혼, 손에 든 가방(잡몹)."""
    W, H = 200, 300
    C = []
    C += [(P((70, 230), (92, 230), (90, 292), (66, 292)), COAL), (P((108, 230), (130, 230), (134, 292), (110, 292)), COAL)]
    C += [(P((54, 120), (146, 120), (156, 240), (44, 240)), BONE)]                         # 가운
    C += [(P((96, 124), (104, 124), (110, 236), (92, 236)), IVORY)]                         # 가운 섶
    C += [(P((50, 180), (150, 180), (150, 192), (50, 192)), PURPLE)]                        # 허리끈
    C += [(P((146, 130), (172, 190), (164, 200), (140, 160)), BONE)]                        # 팔
    C += [(P((150, 196), (196, 196), (196, 242), (150, 242)), RED_D)]                       # 가방
    C += [(P((164, 188), (182, 188), (182, 198), (164, 198)), GOLD_D)]
    C += [(ell(100, 86, 38, 40, 9), IVORY)]                                                   # 머리
    C += [(P((66, 66), (134, 66), (128, 44), (72, 44)), RED)]                               # 수건 터번
    eyes = [(110, 90, 4.0), (128, 86, 3.6)]
    return "guest", W, H, C, eyes


BOSSES = [bellboy, changer, vault, eye, owner, bell, guest]


def build(spec):
    name, W, H, C, eyes = spec[:5]
    extra = spec[5] if len(spec) > 5 else []
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    img = np.zeros((H, W, 3), np.float64)
    alpha = np.zeros((H, W), np.uint8)
    nrm = np.zeros((H, W, 3), np.float64)
    nrm[..., 2] = 1.0
    for pts, col in C:
        chunk(img, alpha, nrm, np.asarray(pts, np.float64), col, rng)
    for e in eyes:
        eye_dot(img, *e)
    for kind, a in extra:
        if kind == "ring":
            cv2.circle(img, (a[0], a[1]), a[2], GOLD, 3, cv2.LINE_AA)
    # 여백 붙이고 자르기(process_art와 같은 규칙)
    ys, xs = np.nonzero(alpha > 8)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    def crop(a, v):
        a = a[y0:y1, x0:x1]
        pad = [(PAD, PAD), (PAD, PAD)] + ([(0, 0)] if a.ndim == 3 else [])
        return np.pad(a, pad, constant_values=v)
    img, alpha, nrm = crop(img, 0), crop(alpha, 0), crop(nrm, 0)
    nrm[alpha == 0] = (0, 0, 1)
    solid = alpha > 8
    idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    img = img[idx[0], idx[1]]
    rgba = np.dstack([np.clip(img, 0, 255), alpha]).astype(np.uint8)
    nimg = np.dstack([nrm[..., 0], -nrm[..., 1], nrm[..., 2]])
    nimg = ((nimg * 0.5 + 0.5) * 255.0)[..., ::-1].astype(np.uint8)
    for suf in ("", "_poly"):
        cv2.imwrite(os.path.join(DIR, name + suf + ".png"), rgba)
        cv2.imwrite(os.path.join(DIR, name + suf + "_n.png"), nimg)
    h, w = rgba.shape[:2]
    low = rgba[int(h * 0.90):, :, 3] > 40
    fx = float(np.nonzero(low)[1].mean()) if low.any() else w / 2.0
    ey = [[round((e[0] - x0 + PAD) / w, 4), round((e[1] - y0 + PAD) / h, 4), round(e[2] / w, 4)] for e in eyes]
    print(f"{name}: {w}x{h}")
    return name, {"w": w, "h": h, "footX": round(fx, 1), "pad": PAD, "eyes": ey}


def main():
    path = os.path.join(ROOT, "data/art_sizes.json")
    sizes = json.load(open(path))
    for b in BOSSES:
        n, info = build(b())
        sizes[n] = info
    json.dump(sizes, open(path, "w"), indent=1)


if __name__ == "__main__":
    main()
