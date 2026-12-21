extends SceneTree
## 난이도 측정: 봇 종류별로 판을 돌려 층별 패배율·도달 층·완주율을 낸다.
## 사용법: godot --headless --path . --script res://test/difficulty.gd -- [판 수] [봇: random|1|2] [첫 시드] [json 경로] [시험 강도 배율 "0.8,1,1.25" 또는 ""] [목숨, 0 = 그대로] [레벨 시트 전체 배율]
const Bot := preload("res://test/bot.gd")
const Smart := preload("res://test/smart_bot.gd")
const Data := preload("res://src/data.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var runs := int(a[0]) if a.size() > 0 else 50
	var kind := a[1] if a.size() > 1 else "1"
	var first := int(a[2]) if a.size() > 2 else 1
	var path := a[3] if a.size() > 3 else ""
	var probe: Array = []
	if a.size() > 4:
		for x in a[4].split(","):
			probe.append(float(x))
	var lives := int(a[5]) if a.size() > 5 else 0
	if a.size() > 6:  # 레벨 시트 전체 배율 바꿔 보기
		Data.balance()["levelSheet"]["mul"] = float(a[6])
	var probes := {}  # 층 -> 배율별 승리 수
	var fights := {}  # 층 -> [싸움, 패배]
	var ends := {}
	var clears := 0
	var t0 := Time.get_ticks_msec()
	for i in runs:
		var r: Dictionary
		if kind == "random":
			r = Bot.play_run(first + i)
			for bt: Dictionary in r["battles"]:
				var f := int(bt["floor"])
				if not fights.has(f): fights[f] = [0, 0]
				fights[f][0] += 1
				fights[f][1] += 0 if bt["bossWin"] else 1
		else:
			r = Smart.play_run(first + i, int(kind), 6, probe, lives)
			for f: int in r["probe"]:
				if not probes.has(f): probes[f] = []
				var w: Array = r["probe"][f]
				for j in w.size():
					if probes[f].size() <= j: probes[f].append(0)
					probes[f][j] += int(w[j])
			for bt: Dictionary in r["battles"]:
				var f := int(bt["floor"])
				if not fights.has(f): fights[f] = [0, 0]
				fights[f][0] += 1
				fights[f][1] += 0 if bt["win"] else 1
		if r["phase"] == "clear": clears += 1
		var key := 99 if r["phase"] == "clear" else int(r["floor"])
		ends[key] = int(ends.get(key, 0)) + 1
	var res := {"runs": runs, "bot": kind, "clears": clears, "fights": fights, "ends": ends, "ms": Time.get_ticks_msec() - t0, "probe": probes, "probeK": probe}
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(res))
	print(JSON.stringify(res))
	quit(0)
