#!/usr/bin/env python3
"""설치물·하우스 함정 그림(make_props.py 결과)을 전장 유닛 그림으로 옮긴다.
돌벽·철창 방벽(아군 구조물)과 하우스 함정 5종은 전투에서 유닛으로 서기 때문에 UnitView가 그릴 수 있어야 한다.
결과: assets/processed/units/prop_<이름>.png(+_n 평평한 노멀맵), data/art_sizes.json, data/art.json units 항목.
기준점(칸 가운데)이 유닛 발끝이 되도록 pad를 맞추고, 크기는 설치물과 같은 0.5배.
"""
import os, json
import numpy as np
import cv2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROPS = os.path.join(ROOT, "assets/processed/props")
UNITS = os.path.join(ROOT, "assets/processed/units")
S = 2
# 유닛 키 → (설치물 그림, 기준점 x, y(2배 좌표))
KINDS = {
    "wall": ("wall", 60 * S, 96 * S), "bars": ("bars", 60 * S, 96 * S),
    "chipmine": ("chipmine", 60 * S, 96 * S), "cage": ("cage", 60 * S, 96 * S), "lamp": ("lamp", 60 * S, 96 * S),
    "dunbell": ("dunbell", 60 * S, 96 * S), "roulette": ("roulette", 150 * S, 85 * S),
}


def main():
    sizes = json.load(open(os.path.join(ROOT, "data/art_sizes.json")))
    art = json.load(open(os.path.join(ROOT, "data/art.json")))
    for kind, (name, ax, ay) in KINDS.items():
        im = cv2.imread(os.path.join(PROPS, name + ".png"), cv2.IMREAD_UNCHANGED)
        a = im[..., 3]
        ys, xs = np.nonzero(a > 8)
        x0, x1 = max(0, xs.min() - 4), min(im.shape[1], xs.max() + 5)
        y0, y1 = max(0, ys.min() - 4), min(im.shape[0], ys.max() + 5)
        y1 = max(y1, ay + 1)
        crop = im[y0:y1, x0:x1]
        th = crop.shape[0]
        pad = th - (ay - y0)
        tex = "prop_" + kind
        cv2.imwrite(os.path.join(UNITS, tex + ".png"), crop)
        n = np.zeros_like(crop)
        n[..., 0] = 255   # BGR: 파랑(z) 위
        n[..., 1] = 128
        n[..., 2] = 128
        n[..., 3] = crop[..., 3]
        cv2.imwrite(os.path.join(UNITS, tex + "_n.png"), n)
        sizes[tex] = {"w": int(crop.shape[1]), "h": int(th), "footX": float(ax - x0), "pad": int(pad), "eyes": []}
        art["units"][kind] = {"tex": tex, "face": "right", "h": round(0.5 * (th - 2 * pad), 1), "pins": [], "static": True}
        print(kind, crop.shape, "pad", pad)
    json.dump(sizes, open(os.path.join(ROOT, "data/art_sizes.json"), "w"), indent=1)
    json.dump(art, open(os.path.join(ROOT, "data/art.json"), "w"), ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
