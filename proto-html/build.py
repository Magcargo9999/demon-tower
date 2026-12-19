#!/usr/bin/env python3
"""src/를 합쳐 단일 HTML 하나로 빌드한다.

  python build.py                  현재 버전으로 빌드
  python build.py --bump "바뀐 것"   끝자리를 하나 올리고 CHANGELOG에 한 줄 남긴 뒤 빌드

만드는 것
  dist/[게임 이름] v.0.NN.html   배포용 단일 파일
  docs/index.html               GitHub Pages용(최신 빌드와 같은 내용)
  design/수치표.md               balance.json에서 뽑은 수치 표(손으로 고치지 않는다)
"""
import json
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src"

# 합치는 순서. LOGIC은 화면을 모르는 규칙 코드로, 테스트와 봇이 이 구간만 떼어 실행한다.
LOGIC = ["logic/rng.js", "logic/battle.js", "logic/run.js"]
UI = ["sound/sound.js", "ui/text.js", "ui/render.js", "ui/debug.js", "main.js"]
CSS = ["ui/tokens.css", "ui/style.css"]


def read(rel):
    return (SRC / rel).read_text(encoding="utf-8")


def load_json(rel):
    return json.loads(read(rel))


def bump(message):
    path = SRC / "data/meta.json"
    meta = json.loads(path.read_text(encoding="utf-8"))
    major, minor = meta["version"].split(".")
    if int(minor) >= 99:
        sys.exit("끝자리가 99입니다. 가운데 자리를 올릴지 먼저 정하세요.")
    meta["version"] = f"{major}.{int(minor) + 1:02d}"
    path.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    log = ROOT / "CHANGELOG.md"
    lines = log.read_text(encoding="utf-8").splitlines()
    lines.insert(2, f"- v.{meta['version']} ({date.today().isoformat()}): {message}")
    log.write_text("\n".join(lines) + "\n", encoding="utf-8")


def balance_table(balance, strings):
    out = ["# 수치표", "", "> build.py가 src/data/balance.json에서 자동으로 만든다. 이 파일을 직접 고치지 말 것.", ""]
    if "_note" in balance:
        out += [f"> {balance['_note']}", ""]
    out += ["## 유닛", "", "| 유닛 | 역할 | 체력 | 공격 | 사거리 | 공격 간격(초) | 이동 속도 | 스킬까지 평타 수 | 스킬 배율 |", "|---|---|---|---|---|---|---|---|---|"]
    for key, u in balance["units"].items():
        out.append(
            f"| {strings[f'unit.{key}.name']} | {strings['role.' + u['role']]} | {u['hp']} | {u['atk']} | {u['range']} "
            f"| {u['atkCd']} | {u['move']} | {u['skill']['gauge']} | {u['skill']['mult']} |"
        )
    for section, title in (("battle", "전투"), ("run", "등반")):
        out += ["", f"## {title}", "", "| 항목 | 값 |", "|---|---|"]
        for k, v in balance[section].items():
            out.append(f"| {k} | {json.dumps(v, ensure_ascii=False)} |")
    return "\n".join(out) + "\n"


def build():
    meta = load_json("data/meta.json")
    balance = load_json("data/balance.json")
    strings = load_json("data/strings.json")

    def as_const(name, value):
        return f"const {name} = {json.dumps(value, ensure_ascii=False)};"

    js = "\n".join(
        ["/*<LOGIC>*/", as_const("META", meta), as_const("BALANCE", balance)]
        + [f"// ---- {f}\n{read(f)}" for f in LOGIC]
        + ["/*</LOGIC>*/", as_const("STRINGS", strings)]
        + [f"// ---- {f}\n{read(f)}" for f in UI]
    )
    css = "\n".join(read(f) for f in CSS)
    html = (
        read("index.html")
        .replace("{{NAME}}", meta["name"])
        .replace("{{VERSION}}", meta["version"])
        .replace("{{CSS}}", css)
        .replace("{{JS}}", js)
    )

    out = ROOT / "dist" / f"{meta['name']} v.{meta['version']}.html"
    out.parent.mkdir(exist_ok=True)
    out.write_text(html, encoding="utf-8")
    (ROOT / "docs").mkdir(exist_ok=True)
    (ROOT / "docs" / "index.html").write_text(html, encoding="utf-8")
    (ROOT / "design").mkdir(exist_ok=True)
    (ROOT / "design" / "수치표.md").write_text(balance_table(balance, strings), encoding="utf-8")

    size = out.stat().st_size
    if size > meta["maxBuildBytes"]:
        sys.exit(f"빌드 용량 초과: {size:,} > {meta['maxBuildBytes']:,} 바이트")
    print(f"빌드 완료: {out.relative_to(ROOT)} ({size:,} 바이트)")


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "--bump":
        if len(sys.argv) < 3:
            sys.exit('사용법: python build.py --bump "바뀐 것 한 줄"')
        bump(sys.argv[2])
    build()
