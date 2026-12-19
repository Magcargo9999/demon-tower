#!/usr/bin/env python3
"""밸런스 담당의 수치 파일(/mnt/project-files/balance/balance.json)에서 경제 값을 data/balance.json으로 옮겨 적는다.

  python tools/sync_balance.py [원본 경로]

옮기는 것: 잭팟 배율·한도, 이자, 층 기본 수입, 목숨, 층수, 출전 칸, 대기석, 전투 결과별 요트 굴림 수.
게임은 data/balance.json만 읽는다(내보낸 게임은 공유 폴더를 볼 수 없다). 원본이 바뀌면 이 스크립트를 다시 돌린다.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1] if len(sys.argv) > 1 else "/mnt/project-files/balance/balance.json")


def main():
    src = json.loads(SRC.read_text(encoding="utf-8"))
    path = ROOT / "data/balance.json"
    d = json.loads(path.read_text(encoding="utf-8"))
    jp = src["잭팟"]
    d["yacht"]["jackpot"] = {k: v for k, v in jp["배수"].items()}
    d["yacht"]["betMaxIncomeMult"] = jp["베팅한도_기본수입배수"]
    it = src["수입"]["이자"]
    d["yacht"]["interestPer"] = it["보유골드당"]
    d["yacht"]["interestMax"] = it["최대"]
    inc = src["수입"]
    d["run"]["incomeBase"] = inc["기본_시작"]
    d["run"]["incomeEveryFloors"] = inc["기본_증가간격"]
    d["run"]["floors"] = src["런"]["층수"]
    d["run"]["lives"] = src["런"]["목숨"]
    d["run"]["deploySlots"] = src["상점"]["출전칸"]["시작"]
    d["run"]["benchSlots"] = src["상점"]["대기석"]
    res = src["전투결과"]
    base_rolls = src["요트"]["기본리롤"]
    # 원본은 '첫 굴림 뒤 다시 굴리는 횟수'로 적혀 있다. 게임은 첫 굴림까지 센 횟수를 쓴다.
    d["yachtRolls"] = {"wipe": 1 + res["전멸승"]["리롤"], "win": 1 + res["판정승"]["리롤"], "lose": 1 + res["패배"]["리롤"]}
    d["_source"] = f"경제 값은 {SRC} v{src.get('버전', '?')}에서 tools/sync_balance.py로 옮김"
    path.write_text(json.dumps(d, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"옮김: 원본 v{src.get('버전', '?')} → data/balance.json (요트 기본 리롤 {base_rolls}, 굴림 {d['yachtRolls']})")


if __name__ == "__main__":
    main()
