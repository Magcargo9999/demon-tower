extends RefCounted
## 시뮬레이션 봇. 막힘과 오류만 찾는다. 재미와 난이도는 판정하지 않는다.
## 한 판 = 시드 하나로 1층부터 패배하거나 완주할 때까지. 배치는 매 층 무작위(시드 고정).

const Rng := preload("res://src/logic/rng.gd")
const Run := preload("res://src/logic/run.gd")
const Data := preload("res://src/data.gd")
const Yacht := preload("res://src/logic/yacht.gd")
const Gear := preload("res://src/logic/gear.gd")


static func play_run(run_seed: int) -> Dictionary:
	var b: Dictionary = Data.balance()["battle"]
	var cols := int(b["deployCols"])
	var rows := int(b["fieldH"])
	var tick_cap := (maxi(int(b["timeLimitSec"]), int(Data.balance()["bosses"]["timeSec"])) + int(b["overtimeSec"])) * int(b["tickRate"]) + 5
	var rng := Rng.new(Rng.mix(run_seed, 0xb07))
	var run := Run.new(run_seed)
	var out := {"seed": run_seed, "battles": [], "problems": [], "refreshes": 0, "bought": 0, "slots": 0, "demons": 0, "ults": 0, "essenceBought": 0, "melts": 0}

	while run.phase == "deploy":
		# 유닛 상점: 가끔 새로고침, 살 수 있으면 사고, 출전 칸도 가끔 산다.
		if rng.int_below(3) == 0 and run.refresh_units():
			out["refreshes"] += 1
		for i in run.units_shop.size():
			if rng.int_below(2) == 0 and run.can_buy_unit(i):
				var g0 := run.gold
				var n0 := run.roster.size()
				if not run.buy_unit(i) or run.roster.size() != n0 + 1 or run.gold != g0 - int(run.units_shop[i]["cost"]):
					out["problems"].append("%d층: 유닛 상점 구매가 맞지 않음" % run.floor_no)
				out["bought"] += 1
		if rng.int_below(4) == 0 and run.buy_slot():
			out["slots"] += 1
		# 정수: 가끔 사고(층당 한도), 대기석 유닛을 가끔 녹인다.
		while rng.int_below(3) == 0 and run.can_buy_essence() and run.gold >= run.essence_cost() + 6:
			var g0 := run.gold
			var e0 := run.essence
			if not run.buy_essence() or run.gold != g0 - run.essence_cost() or run.essence != e0 + 1:
				out["problems"].append("%d층: 정수 구매 값이 맞지 않음" % run.floor_no)
			out["essenceBought"] += 1
		if run.essence_left() < 0:
			out["problems"].append("%d층: 정수를 층당 한도보다 많이 삼" % run.floor_no)
		for i in range(run.roster.size() - 1, -1, -1):
			# 대기석이 꽉 찼을 때 하급만 가끔 녹인다(봇이 전력을 함부로 버리지 않게)
			if int(run.roster[i]["c"]) < 0 and run._free_bench_slot() < 0 and int(Data.balance()["units"][run.roster[i]["type"]]["tier"]) == 0 and rng.int_below(2) == 0 and run.can_melt(i):
				var v := Run.melt_value(run.roster[i]["type"])
				var g0 := run.gold
				var e0 := run.essence
				var n0 := run.roster.size()
				if not run.melt(i) or run.roster.size() != n0 - 1 or run.gold != g0 + int(v["gold"]) or run.essence != e0 + int(v["essence"]):
					out["problems"].append("%d층: 녹이기 값이 맞지 않음" % run.floor_no)
				out["melts"] += 1
		for i in run.roster.size():
			if Run.is_named(run.roster[i]["type"]) and run.can_melt(i):
				out["problems"].append("%d층: 72악마를 녹일 수 있음" % run.floor_no)
		_exchange(run, out)
		for i in run.roster.size():
			if rng.int_below(5) == 0:
				run.move_unit(i, -1, rng.int_below(Run.bench_slots()))
			else:
				run.move_unit(i, rng.int_below(cols), rng.int_below(rows))
		# 카드팩: 받아 둔 무료 팩을 까고, 돈이 넉넉하면 상점 팩을 산다. ♦ 장비는 아무 유닛에나 붙이고, 전투 소모품은 가끔 골라 둔다.
		while not run.pending_packs.is_empty():
			if run.open_pending().is_empty():
				out["problems"].append("%d층: 무료 팩을 깔 수 없음" % run.floor_no)
				break
			out["packs"] = int(out.get("packs", 0)) + 1
		while rng.int_below(2) == 0 and run.can_buy_pack() and run.gold >= run.pack_cost() + 10:
			var g0 := run.gold
			var c := run.buy_pack()
			if c.is_empty() or run.gold != g0 - run.pack_cost():
				out["problems"].append("%d층: 팩 값이 맞지 않음" % run.floor_no)
			out["packs"] = int(out.get("packs", 0)) + 1
			if int(c.get("rarity", 0)) >= 2:
				out["epics"] = int(out.get("epics", 0)) + 1
		for gi in range(run.gear_bag.size() - 1, -1, -1):
			var tgt := rng.int_below(run.roster.size())
			if run.can_attach(gi, tgt):
				var n0: int = run.roster[tgt].get("gear", []).size()
				var res := run.attach_gear(gi, tgt)
				if res.size() > int(Gear.data()["slots"]) or res.size() < n0:
					out["problems"].append("%d층: 장비 칸이 이상함 %s" % [run.floor_no, str(res)])
				out["gear"] = int(out.get("gear", 0)) + 1
		for ii in run.items.size():
			if Run.is_battle_item(run.items[ii]) and not run.is_armed(ii) and rng.int_below(3) == 0:
				run.toggle_arm(ii)
		# 같은 유닛이 있으면 합친다(남길 눈은 첫째 후보, 변이가 있으면 반쯤 고른다).
		var merged := true
		while merged:
			merged = false
			for ia in run.roster.size():
				for ib in run.roster.size():
					if not merged and run.can_merge(ia, ib):
						var pv := run.merge_preview(ia, ib)
						var keep: int = pv["choose"][0] if not pv["choose"].is_empty() else 0
						var opts: Array = pv["options"]
						var pick: String = opts[-1] if opts.size() > 1 and rng.int_below(2) == 0 else opts[0]
						if pick != opts[0]:
							out["mutations"] = int(out.get("mutations", 0)) + 1
						if not run.merge(ia, ib, keep, pick):
							out["problems"].append("%d층: 승급이 거절됨" % run.floor_no)
						merged = true
		_exchange(run, out)
		# 결사 유닛 중 절반쯤은 혼 계약을 맺는다(돈이 되면).
		for i in run.roster.size():
			if not run.roster[i]["soul"] and rng.int_below(2) == 0:
				var g0 := run.gold
				if run.contract(i) and run.gold != g0 - run.contract_cost(i):
					out["problems"].append("%d층: 혼 계약 값이 맞지 않음" % run.floor_no)
		# 설치물: 가끔 사고, 옮기고, 판다.
		if not run.shop.is_empty() and rng.int_below(2) == 0:
			var lim := run.install_limit()
			if run.buy(rng.int_below(run.shop.size())) and run.installs.size() > lim:
				out["problems"].append("%d층: 설치 한도를 넘음" % run.floor_no)
		for k in run.installs.size():
			if rng.int_below(3) == 0:
				run.move_install(k, rng.int_below(cols), rng.int_below(rows))
		if not run.installs.is_empty() and rng.int_below(8) == 0:
			run.sell(rng.int_below(run.installs.size()))
		var spots := {}
		for it in run.installs:
			spots[Vector2i(it["c"], it["r"])] = true
		if spots.size() != run.installs.size():
			out["problems"].append("%d층: 설치물이 같은 칸에 겹침" % run.floor_no)
		if run.roster.is_empty():
			out["problems"].append("%d층: 유닛이 하나도 남지 않음" % run.floor_no)
			break
		if run.deployed_count() == 0:
			run.move_unit(0, 0, 0)
		if run.deployed_count() > run.deploy_slots():
			out["problems"].append("%d층: 출전 칸 한도를 넘음" % run.floor_no)
		var cells := {}
		for u in run.roster:
			cells[Vector2i(u["c"], u["r"])] = true
		if cells.size() != run.roster.size():
			out["problems"].append("%d층: 같은 칸에 유닛이 겹침" % run.floor_no)

		run.start_battle()
		var ticks := 0
		var broken := false
		while run.phase == "battle" and ticks <= tick_cap and not broken:
			run.tick()
			ticks += 1
			for e: Dictionary in run.battle.events:
				if e["type"] == "ult":
					out["ults"] += 1
			for u in run.battle.units:
				if not (is_finite(u.x) and is_finite(u.y)):
					out["problems"].append("%d층 %d틱: 유닛 %d의 좌표가 숫자가 아님" % [run.floor_no, ticks, u.id])
					broken = true
				elif u.x < 0.0 or u.x > float(b["fieldW"]) or u.y < 0.0 or u.y > float(b["fieldH"]):
					out["problems"].append("%d층 %d틱: 유닛 %d가 전장 밖으로 나감" % [run.floor_no, ticks, u.id])
					broken = true
		if broken:
			break
		if run.phase == "battle":
			out["problems"].append("%d층: %d틱이 지나도 전투가 끝나지 않음" % [run.floor_no, ticks])
			break
		out["battles"].append({"floor": run.floor_no, "ticks": ticks, "timeout": run.battle.wipe, "boss": run.battle.boss_no,
			"bossWin": run.battle.result == "win", "bossKill": run.battle.boss_no > 0 and run.battle.wipe, "cut": run.battle.boss_cut()})
		if run.phase in ["won", "lost"]:
			if run.can_take():
				if not run.pick_reward(rng.int_below(run.choices.size())):
					out["problems"].append("%d층: 3택 1을 고를 수 없음" % run.floor_no)
			run.to_yacht()
			run.yacht.set_bet(rng.int_below(3), run.gold)
			if not run.yacht_roll():
				out["problems"].append("%d층: 요트를 굴릴 수 없음" % run.floor_no)
			for ii in range(run.items.size() - 1, -1, -1):  # 요트 아이템은 보이면 쓴다
				if run.can_use_yacht_item(ii):
					var brand_u := rng.int_below(run.roster.size())
					if run.use_yacht_item(ii, rng.int_below(5), 1 + rng.int_below(6), brand_u):
						out["yachtItems"] = int(out.get("yachtItems", 0)) + 1
			while run.yacht.can_roll() and Yacht.best(run.yacht.dice) in ["none", "triple"]:
				for i in 5:
					if run.yacht.dice.count(run.yacht.dice[i]) >= 2 and not run.yacht.held[i]:
						run.yacht.toggle(i)
				run.yacht_roll()
			var g := run.gold
			if not run.yacht_take():
				out["problems"].append("%d층: 요트 보상을 받을 수 없음" % run.floor_no)
				break
			if run.gold < 0 or run.gold < g:
				out["problems"].append("%d층: 요트 뒤 금화가 이상함 %d" % [run.floor_no, run.gold])
			if run.phase == "ritual":
				# 계승 의식: 유닛 1마리는 꼭, 나머지 칸은 무작위로. 가끔 퍽을 산다.
				var units_before := run.roster.size()
				if units_before > 0:
					run.toggle_keep("u", rng.int_below(units_before))
				for t in 12:
					if rng.int_below(3) == 0 and not run.installs.is_empty():
						run.toggle_keep("i", rng.int_below(run.installs.size()))
					elif not run.roster.is_empty():
						run.toggle_keep("u", rng.int_below(run.roster.size()))
				if not run.can_finish_ritual():
					run.keep.clear()
					for i in run.roster.size():
						if run.toggle_keep("u", i):
							break
				if run.keep.size() > run.ritual_slots:
					out["problems"].append("%d층: 계승 칸을 넘게 골랐음" % run.floor_no)
				while not run.pending_packs.is_empty():
					if run.open_pending().is_empty():
						break
					out["packs"] = int(out.get("packs", 0)) + 1
				for i in run.perk_offer.size():
					if rng.int_below(3) == 0:
						run.buy_perk(i)
				var lo := run.leftover()
				var e0 := run.essence
				var kept_units := 0
				for e in run.keep:
					if e["k"] == "u":
						kept_units += 1
				if not run.finish_ritual():
					out["problems"].append("%d층: 계승 의식을 마칠 수 없음" % run.floor_no)
					break
				if run.roster.size() != kept_units or run.essence != e0 + lo["essence"] or run.phase != "deploy":
					out["problems"].append("%d층: 계승 뒤 상태가 맞지 않음" % run.floor_no)
				var round_trip = Run.from_save(run.to_save())
				if round_trip.floor_no != run.floor_no or round_trip.roster.size() != run.roster.size() or round_trip.gold != run.gold or round_trip.enemies.size() != run.enemies.size():
					out["problems"].append("%d층: 저장본으로 되살린 런이 다름" % run.floor_no)

	out["floor"] = run.floor_no
	out["phase"] = run.phase
	return out


## 부를 수 있는 72악마가 있으면 부르고, 값이 맞는지 본다.
static func _exchange(run: Run, out: Dictionary) -> void:
	for id: String in Run.demon_types():
		if run.demon_state(id)["ready"]:
			var e0 := run.essence
			var n0 := run.roster.size()
			var cost := int(Run.demon_def(id)["essence"])
			if not run.exchange(id) or run.essence != e0 - cost or run.roster.size() != n0 - 1 or run.roster[-1]["type"] != id:
				out["problems"].append("%d층: 72악마 교환 값이 맞지 않음(%s)" % [run.floor_no, id])
			out["demons"] += 1


static func simulate(runs: int, first_seed: int = 1) -> Dictionary:
	var tick_rate := float(Data.balance()["battle"]["tickRate"])
	var rep := {"runs": runs, "problems": [], "battles": 0, "timeouts": 0, "clears": 0, "reached": {}, "lengths": [], "refreshes": 0, "bought": 0, "slots": 0, "demons": 0, "ults": 0, "essenceBought": 0, "melts": 0, "bossFights": 0, "bossWins": 0, "bossKills": 0, "bossCut": 0.0}
	for i in runs:
		var r := play_run(first_seed + i)
		for k: String in ["refreshes", "bought", "slots", "demons", "ults", "essenceBought", "melts"]:
			rep[k] += int(r[k])
		for p: String in r["problems"]:
			rep["problems"].append({"seed": r["seed"], "what": p})
		for bt: Dictionary in r["battles"]:
			rep["battles"] += 1
			if bt["timeout"]:
				rep["timeouts"] += 1
			rep["lengths"].append(bt["ticks"] / tick_rate)
			if int(bt["boss"]) > 0:
				rep["bossFights"] += 1
				rep["bossWins"] += 1 if bt["bossWin"] else 0
				rep["bossKills"] += 1 if bt["bossKill"] else 0
				rep["bossCut"] += float(bt["cut"])
		var key: String = "완주" if r["phase"] == "clear" else "%d층" % r["floor"]
		if r["phase"] == "clear":
			rep["clears"] += 1
		rep["reached"][key] = rep["reached"].get(key, 0) + 1
	rep["lengths"].sort()
	return rep


static func _pct(n: int, total: int) -> String:
	return "%.1f%%" % (n * 100.0 / total) if total > 0 else "-"


static func report_markdown(rep: Dictionary) -> String:
	var lengths: Array = rep["lengths"]
	var q := func(p: float) -> String:
		if lengths.is_empty():
			return "-"
		return "%.1f" % lengths[mini(lengths.size() - 1, int(lengths.size() * p))]
	var lines: PackedStringArray = [
		"# 봇 리포트 (v.%s)" % Data.meta()["version"], "",
		"> 봇은 막힘과 오류만 찾는다. 아래 숫자는 재미나 난이도 판정이 아니다.", "",
		"| 항목 | 값 |", "|---|---|",
		"| 판 수 | %d |" % rep["runs"],
		"| 전투 수 | %d |" % rep["battles"],
		"| 막힘·오류 | %d |" % rep["problems"].size(),
		"| 전투 길이(초) 최소 / 중앙 / 90%% / 최대 | %s / %s / %s / %s |" % [q.call(0.0), q.call(0.5), q.call(0.9), q.call(1.0)],
		"| 전멸 승리로 끝난 전투 | %d (%s) |" % [rep["timeouts"], _pct(rep["timeouts"], rep["battles"])],
		"| 완주한 판 | %d (%s) |" % [rep["clears"], _pct(rep["clears"], rep["runs"])],
		"| 유닛 상점 구매 / 새로고침 / 출전 칸 | %d / %d / %d |" % [rep["bought"], rep["refreshes"], rep["slots"]],
		"| 72악마 교환 / 궁극기 | %d / %d |" % [rep["demons"], rep["ults"]],
		"| 10층 보스전 / 이김 / 처치 / 평균 깎은 체력 | %d / %s / %s / %s |" % [rep["bossFights"], _pct(rep["bossWins"], rep["bossFights"]), _pct(rep["bossKills"], rep["bossFights"]),
			"%.0f%%" % (rep["bossCut"] * 100.0 / rep["bossFights"]) if rep["bossFights"] > 0 else "-"],
		"", "## 판이 끝난 곳", "", "| 끝난 곳 | 판 수 | 비율 |", "|---|---|---|",
	]
	var keys: Array = rep["reached"].keys()
	keys.sort()
	for k: String in keys:
		lines.append("| %s | %d | %s |" % [k, rep["reached"][k], _pct(rep["reached"][k], rep["runs"])])
	if not rep["problems"].is_empty():
		lines.append_array(["", "## 막힘·오류 (같은 시드로 실행하면 같은 판이 나온다)", "", "| 시드 | 내용 |", "|---|---|"])
		for p: Dictionary in rep["problems"].slice(0, 30):
			lines.append("| %d | %s |" % [p["seed"], p["what"]])
	return "\n".join(lines) + "\n"
