#!/usr/bin/env python3
"""검증하고 내보낸다.

  python tools/build.py                  현재 버전으로 검증 + 내보내기
  python tools/build.py --bump "바뀐 것"   끝자리를 하나 올리고 CHANGELOG에 한 줄 남긴 뒤 같은 일
  python tools/build.py --no-shots       스크린샷 검증을 건너뜀(화면을 띄울 수 없는 환경)
  python tools/build.py --no-sync        밸런스 원본을 다시 옮기지 않음(규칙은 그대로 두고 화면만 바꾼 판)

순서: 이름·버전 맞춤 → 임포트 → 규칙 검증과 봇 → 스크린샷 검증 → 수치표 → 웹·윈도우 내보내기
만드는 것
  dist/[게임 이름] v.0.NN 윈도우.zip  윈도우판(ContractTower.exe + .pck + console.exe, 압축 풀고 실행)
  dist/[게임 이름] v.0.NN 웹.zip      웹판 묶음(GitHub Pages 등에 올릴 때)
  dist/web/                         웹판 풀린 상태
  design/수치표.md                   balance.json에서 뽑은 수치 표(손으로 고치지 않는다)
"""
import json
import re
import shutil
import subprocess
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BOT_RUNS = "300"  # 한 판이 60초 전투 여러 번이라 3,000판은 너무 오래 걸린다
SIZES = [("1280x720", "1280"), ("960x540", "960")]


def load(name):
    return json.loads((ROOT / "data" / f"{name}.json").read_text(encoding="utf-8"))


def run(cmd, **kw):
    print("$ " + " ".join(cmd))
    result = subprocess.run(cmd, cwd=ROOT, **kw)
    if result.returncode != 0:
        sys.exit(f"실패: {cmd[0]} (종료 코드 {result.returncode})")


def bump(message):
    path = ROOT / "data/meta.json"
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


def sync_project(meta):
    """게임 이름과 버전의 원본은 data/meta.json이다. project.godot에 옮겨 적는다."""
    path = ROOT / "project.godot"
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'^config/name=.*$', f'config/name="{meta["name"]}"', text, flags=re.M)
    text = re.sub(r'^config/version=.*$', f'config/version="{meta["version"]}"', text, flags=re.M)
    path.write_text(text, encoding="utf-8")


def balance_table(balance, strings):
    out = ["# 수치표", "", "> tools/build.py가 data/balance.json에서 자동으로 만든다. 이 파일을 직접 고치지 말 것.", ""]
    if "_note" in balance:
        out += [f"> {balance['_note']}", ""]
    out += ["## 유닛", "", "| 유닛 | 역할 | 체력 | 공격 | 사거리 | 공격 간격(초) | 이동 속도 | 스킬 쿨타임(초) | 스킬 배율 | 지능 |", "|---|---|---|---|---|---|---|---|---|---|"]
    for key, u in balance["units"].items():
        out.append(
            f"| {strings[f'unit.{key}.name']} | {strings['role.' + u['role']]} | {u['hp']} | {u['atk']} | {u['range']} "
            f"| {u['atkCd']} | {u['move']} | {u['skill']['cd']} | {u['skill']['mult']} | {u['int']} |"
        )
    for section, title in (("battle", "전투"), ("ai", "지능별 AI"), ("run", "등반")):
        out += ["", f"## {title}", "", "| 항목 | 값 |", "|---|---|"]
        for k, v in balance[section].items():
            out.append(f"| {k} | {json.dumps(v, ensure_ascii=False)} |")
    return "\n".join(out) + "\n"


def main():
    args = sys.argv[1:]
    if "--bump" in args:  # 다른 옵션과 순서가 바뀌어도 된다
        i = args.index("--bump")
        if i + 1 >= len(args) or args[i + 1].startswith("--"):
            sys.exit('사용법: python tools/build.py --bump "바뀐 것 한 줄"')
        bump(args[i + 1])
    src = Path("/mnt/project-files/balance/balance.json")
    if src.exists() and "--no-sync" not in args:  # 밸런스 담당의 최신 경제 값을 먼저 옮긴다(없는 환경에서는 건너뜀)
        run([sys.executable, "tools/sync_balance.py", str(src)])
    meta = load("meta")
    sync_project(meta)
    title = f"{meta['name']} v.{meta['version']}"

    run(["godot", "--headless", "--path", ".", "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    run(["godot", "--headless", "--path", ".", "--script", "res://test/verify.gd", "--", BOT_RUNS])

    if "--no-shots" not in args:
        shutil.rmtree(ROOT / "test/shots", ignore_errors=True)
        for size, tag in SIZES:
            run(["xvfb-run", "-a", "-s", f"-screen 0 {size}x24", "godot", "--path", ".", "--rendering-driver", "opengl3", "--audio-driver", "Dummy",
                 "--resolution", size, "--script", "res://test/shot.gd", "--", "--seed=7", f"--tag={tag}"]
                + (["--debug"] if tag == "960" else []), stderr=subprocess.DEVNULL)

    (ROOT / "design").mkdir(exist_ok=True)
    (ROOT / "design/수치표.md").write_text(balance_table(load("balance"), load("strings")), encoding="utf-8")

    dist = ROOT / "dist"
    shutil.rmtree(dist / "web", ignore_errors=True)
    (dist / "web").mkdir(parents=True)
    (dist / ".gdignore").touch()
    run(["godot", "--headless", "--path", ".", "--export-release", "Web", "dist/web/index.html"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # 윈도우판은 실행 파일과 게임 데이터(.pck)를 나눠 폴더째 압축한다. 데이터를 exe에 붙이면 백신이 막는 일이 잦고,
    # 영문 파일 이름이라야 압축 해제 프로그램·경로 문제를 피한다. console.exe는 안 열릴 때 오류를 보여 준다.
    win = dist / "win"
    shutil.rmtree(win, ignore_errors=True)
    win.mkdir(parents=True)
    run(["godot", "--headless", "--path", ".", "--export-release", "Windows", "dist/win/ContractTower.exe"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    (win / "실행 안내.txt").write_text(WIN_README.format(title=title), encoding="utf-8-sig")
    shutil.make_archive(str(dist / f"{title} 윈도우"), "zip", win)
    shutil.make_archive(str(dist / f"{title} 웹"), "zip", dist / "web")

    for f in [win / "ContractTower.exe", win / "ContractTower.pck", dist / f"{title} 윈도우.zip", dist / f"{title} 웹.zip", dist / "web/index.html"]:
        if not f.exists():
            sys.exit(f"내보내기 결과가 없음: {f.relative_to(ROOT)}")
        print(f"만듦: {f.relative_to(ROOT)} ({f.stat().st_size:,} 바이트)")


WIN_README = """{title} 윈도우판

1. 이 zip을 먼저 "압축 풀기" 하세요. zip 안에서 바로 누르면 게임 데이터(ContractTower.pck)를 못 찾아 열리지 않습니다.
2. ContractTower.exe 를 두 번 누르세요. ContractTower.pck 는 같은 폴더에 있어야 합니다.
3. "Windows의 PC 보호" 파란 창이 뜨면 "추가 정보" → "실행"을 누르세요(서명 안 된 시험판이라 뜹니다).
4. 그래도 안 열리면 ContractTower.console.exe 를 실행해 검은 창에 뜬 글을 캡처해 보내 주세요.
"""

if __name__ == "__main__":
    main()
