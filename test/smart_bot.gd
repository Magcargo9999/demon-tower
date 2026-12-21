extends RefCounted
## 사람 수준 봇(난이도 판정용). 무작위 봇(bot.gd)은 막힘·오류를 찾고, 이 봇은 "잘하는 사람이면 몇 층까지 가나"를 잰다.
## level 1 "보통": 역할대로 세운다(탱커·브루저 앞, 원거리 뒤, 적이 몰린 줄 쪽으로). 돈은 팩 → 계약 → 출전 칸 순서로 쓴다.
## level 2 "고수": 보통 배치에서 후보 여러 개를 만들고, 다른 난수 시드로 미리 싸워 보고 가장 나은 배치를 고른다
##   (실제 전투 시드는 쓰지 않는다. 사람이 정찰을 보고 머릿속으로 그려 보는 정도의 예측).

const Rng := preload("res://src/logic/rng.gd")
const Run := preload("res://src/logic/run.gd")
const Battle := preload("res://src/logic/battle.gd")
const Data := preload("res://src/data.gd")
const Yacht := preload("res://src/logic/yacht.gd")

const FRONT_ROLES := ["tank", "bruiser"]
const BACK_ROLES := ["marksman", "mage", "healer", "buffer", "summoner", "engineer"]


## probe: 적 강도 배율 목록. 주면 매 층 실제 전투 전에 같은 배치·같은 시드로 적 강도만 바꿔 싸워 보고
## 배율별 승패를 out["probe"][층]에 남긴다(레벨 시트 맞추기용). 실제 진행은 배율 1 그대로.
static func play_run(run_seed: int, level: int = 1, trials: int = 6, probe: Array = [], lives := 0) -> Dictionary:
	var run := Run.new(run_seed)
	if lives > 0:  # 맞추기용: 목숨을 늘려 끝 층까지 가 보게
		run.lives = lives
	var out := {"seed": run_seed, "battles": [], "floor": 0, "phase": "", "probe": {}}
	var guard := 0
	while run.phase == "deploy" and guard < 400:
		guard += 1
		_shop(run)
		_arrange(run, level, trials)
		if not probe.is_empty():
			var wins: Array = []
			for k in probe:
				wins.append(1 if _probe(run, float(k)) else 0)
			out["probe"][run.floor_no] = wins
		run.start_battle()
		var tick_cap := 20 * 200
		var t := 0
		while run.phase == "battle" and t < tick_cap:
			run.tick()
			t += 1
		if run.phase == "battle":
			break
		var bt := {"floor": run.floor_no, "win": run.battle.result == "win", "boss": run.battle.boss_no, "mid": run.battle.mid_no,
			"sec": t / 20.0, "cut": run.battle.boss_cut(), "lost": run.last_lost.size(), "allies": run.deployed_count()}
		out["battles"].append(bt)
		if run.phase in ["won", "lost"]:
			if run.can_take():
				run.pick_reward(_pick_reward(run))
			run.to_yacht()
			run.yacht.set_bet(0, run.gold)
			run.yacht_roll()
			while run.yacht.can_roll() and Yacht.best(run.yacht.dice) in ["none", "triple", "small"]:
				var held := false
				for i in 5:
					if run.yacht.dice.count(run.yacht.dice[i]) >= 2 and not run.yacht.held[i]:
						run.yacht.toggle(i)
						held = true
				if not held and not run.yacht.held.has(true):
					pass
				run.yacht_roll()
			run.yacht_take()
			if run.phase == "ritual":
				while not run.pending_packs.is_empty():
					if run.open_pending().is_empty():
						break
				run.finish_ritual()
	out["floor"] = run.floor_no
	out["phase"] = run.phase
	return out


## 전리품: 장비(♦)·특전(♥)을 먼저, 아니면 첫 장.
static func _pick_reward(run: Run) -> int:
	for i in run.choices.size():
		var k := str(run.choices[i].get("suit", run.choices[i].get("kind", "")))
		if k in ["heart", "perk", "♥"]:
			return i
	return 0


static func _power(run: Run, u: Dictionary) -> float:
	var d: Dictionary = Data.balance()["units"][u["type"]]
	var tier := int(d.get("tier", 0))
	var p := pow(2.2, tier) * (1.0 + 0.05 * int(u.get("lv", 0)))
	if d.get("named", false):
		p *= 1.6
	if d.get("epic", false):
		p *= 1.4
	if u.get("soul", false):
		p *= 1.05
	return p


## 정비: 무료 팩 → 하우스 팩(돈 되는 만큼) → 합치기·72악마 → 계약 → 출전 칸 → 장비·소모품.
static func _shop(run: Run) -> void:
	while not run.pending_packs.is_empty():
		if run.open_pending().is_empty():
			break
	var guard := 0
	while run.can_buy_pack() and run.gold >= run.pack_cost() and guard < 10:
		guard += 1
		var sers := run.counter_series()
		if sers.is_empty() or run.buy_pack(int(sers[-1])).is_empty():
			break
	_merge_all(run)
	for id: String in Run.demon_types():
		if run.demon_state(id)["ready"]:
			run.exchange(id)
	_merge_all(run)
	# 대기석이 차면 가장 약한 하급을 녹인다.
	var order := _by_power(run)
	while run._free_bench_slot() < 0 and run.roster.size() > run.deploy_slots() + 1:
		var weakest := -1
		for i in range(order.size() - 1, -1, -1):
			if run.can_melt(order[i]):
				weakest = order[i]
				break
		if weakest < 0 or not run.melt(weakest):
			break
		order = _by_power(run)
	# 출전할 유닛부터 계약(쓰러져도 안 사라지게), 그다음 출전 칸.
	order = _by_power(run)
	for k in mini(order.size(), run.deploy_slots()):
		var i: int = order[k]
		if not run.roster[i]["soul"] and run.gold >= run.contract_cost(i):
			run.contract(i)
	while run.roster.size() > run.deploy_slots() and run.can_buy_slot() and run.gold >= run.slot_cost():
		if not run.buy_slot():
			break
	while run.can_buy_essence() and run.gold >= run.essence_cost() + 10:
		if not run.buy_essence():
			break
	for id: String in Run.demon_types():
		if run.demon_state(id)["ready"]:
			run.exchange(id)
	order = _by_power(run)
	for gi in range(run.gear_bag.size() - 1, -1, -1):
		for k in order:
			if run.can_attach(gi, k):
				run.attach_gear(gi, k)
				break
	for ii in run.items.size():
		if Run.is_battle_item(run.items[ii]) and not run.is_armed(ii):
			run.toggle_arm(ii)
	if not run.shop.is_empty() and run.installs.size() < run.install_limit():
		run.buy(0)


static func _merge_all(run: Run) -> void:
	var merged := true
	var guard := 0
	while merged and guard < 20:
		guard += 1
		merged = false
		for ia in run.roster.size():
			for ib in run.roster.size():
				if not merged and ia != ib and run.can_merge(ia, ib):
					var pv := run.merge_preview(ia, ib)
					var keep: int = pv["choose"][0] if not pv["choose"].is_empty() else 0
					merged = run.merge(ia, ib, keep, pv["options"][0])


static func _by_power(run: Run) -> Array:
	var idx: Array = range(run.roster.size())
	idx.sort_custom(func(a: int, b: int) -> bool: return _power(run, run.roster[a]) > _power(run, run.roster[b]))
	return idx


static func _depth(type: String) -> int:
	## 0 = 맨 앞, 1 = 가운데, 2 = 맨 뒤
	var d: Dictionary = Data.balance()["units"][type]
	var roles: Array = d.get("roles", [])
	for r: String in roles:
		if FRONT_ROLES.has(r):
			return 0
	if str(d.get("role", "")) == "melee":
		return 0
	for r: String in roles:
		if BACK_ROLES.has(r):
			return 2 if float(d.get("range", 1.0)) >= 3.0 else 1
	return 1 if str(d.get("role", "")) == "mid" else 2


## 배치 후보 하나: 고른 유닛을 깊이(앞·가운데·뒤)별로 열에, 적이 몰린 줄(center)을 중심으로 펼친다.
static func _layout(run: Run, picks: Array, center: float, spread: float, flip: bool, front_bias: int) -> Dictionary:
	var dc := run.deploy_cols()
	var fh := run.field_h()
	var cols := [dc - 1, maxi(0, dc - 2 - front_bias), 0]
	var by_depth := [[], [], []]
	for i: int in picks:
		by_depth[_depth(run.roster[i]["type"])].append(i)
	var plan := {}
	var used := {}
	for depth in 3:
		var grp: Array = by_depth[depth]
		for k in grp.size():
			var off := (float(k) - float(grp.size() - 1) * 0.5) * spread
			if flip:
				off = -off
			var want := clampi(roundi(center + off), 0, fh - 1)
			var placed := false
			for dcol in [0, -1, 1, -2, 2]:
				for drow in [0, 1, -1, 2, -2, 3, -3]:
					var c: int = clampi(cols[depth] + dcol, 0, dc - 1)
					var r: int = want + drow
					if not placed and r >= 0 and r < fh and run.can_place(c, r) and not used.has(Vector2i(c, r)):
						plan[grp[k]] = Vector2i(c, r)
						used[Vector2i(c, r)] = true
						placed = true
	return plan


static func _apply(run: Run, plan: Dictionary) -> void:
	# 전부 대기석으로 내렸다가(자리 맞바꿈 꼬임 방지) 계획대로 세운다.
	var bench := 0
	for i in run.roster.size():
		if run.roster[i]["c"] >= 0:
			run.roster[i]["c"] = -1
			run.roster[i]["r"] = -1
	for i in run.roster.size():
		if plan.has(i):
			var at: Vector2i = plan[i]
			run.roster[i]["c"] = at.x
			run.roster[i]["r"] = at.y
	for i in run.roster.size():
		if run.roster[i]["c"] < 0:
			run.roster[i]["r"] = bench
			bench += 1


static func _enemy_center(run: Run) -> float:
	var s := 0.0
	var n := 0.0
	for e: Dictionary in run.enemies:
		if str(e["type"]) in ["bell"] or Data.balance()["hazards"].has(str(e["type"])):
			continue
		var w := 4.0 if e.has("boss") or e.has("mid") else 1.0
		s += float(e["y"]) * w
		n += w
	return (s / n - 0.5) if n > 0.0 else float(run.field_h()) * 0.5 - 0.5


static func _arrange(run: Run, level: int, trials: int) -> void:
	var order := _by_power(run)
	var picks: Array = order.slice(0, mini(order.size(), run.deploy_slots()))
	var center := _enemy_center(run)
	var base := _layout(run, picks, center, 1.0, false, 0)
	if level < 2:
		_apply(run, base)
		return
	var cands: Array = [base]
	var fh := float(run.field_h())
	for v: Array in [[center, 2.0, false, 0], [center, 1.0, true, 1], [fh * 0.5 - 0.5, 1.5, false, 0], [center - 1.5, 1.0, false, 0], [center + 1.5, 1.0, false, 0], [center, 0.0, false, 1], [fh * 0.5 - 0.5, 3.0, false, 1]]:
		cands.append(_layout(run, picks, clampf(float(v[0]), 0.0, fh - 1.0), float(v[1]), bool(v[2]), int(v[3])))
	cands = cands.slice(0, maxi(1, trials + 2))
	var best := 0
	var best_score := -1e18
	for ci in cands.size():
		_apply(run, cands[ci])
		var sc := 0.0
		for k in 2:
			sc += _trial(run, Rng.mix(run._floor_seed(), 0x7e57 + k * 131 + ci * 7))
		if sc > best_score:
			best_score = sc
			best = ci
	_apply(run, cands[best])


## 다른 시드로 미리 싸워 본다(아이템·특전은 반영하지 않음). 이기면 크게, 지면 적에게 남은 체력 비율로.
static func _trial(run: Run, seed: int) -> float:
	var allies: Array[Dictionary] = []
	var crown := run.crown_index()
	for i in run.roster.size():
		var u: Dictionary = run.roster[i]
		if u["c"] >= 0:
			allies.append({"type": u["type"], "pip": u["pip"], "boost": u["boost"], "pip2": u["pip2"], "boost2": u["boost2"], "pip3": int(u.get("pip3", 0)), "intel": u["intel"], "soul": u["soul"], "x": u["c"] + 0.5, "y": u["r"] + 0.5, "crown": i == crown,
				"gear": u.get("gear", []), "chips": int(u.get("chips", 0)), "lv": int(u.get("lv", 0))})
	if allies.is_empty():
		return -1e9
	var b := Battle.new(seed, allies, run.enemies, run.installs, 0, run.floor_no, run.terrain, {"relics": run.relics.duplicate(), "encounter": ",".join(run.encounter())})
	var t := 0
	while b.result == "" and t < 20 * 200:
		b.step()
		t += 1
	var ally_hp := 0.0
	var ally_max := 0.0
	var foe_hp := 0.0
	var foe_max := 0.0
	for u in b.units:
		if u.team == 0:
			ally_hp += maxf(0.0, u.hp)
			ally_max += u.max_hp
		elif not u.hazard:
			foe_hp += maxf(0.0, u.hp)
			foe_max += u.max_hp
	var s := (1000.0 if b.result == "win" else 0.0)
	s += 300.0 * (1.0 - foe_hp / maxf(1.0, foe_max)) + 200.0 * ally_hp / maxf(1.0, ally_max)
	return s


## 같은 배치·실제 시드로, 적(함정 빼고) 강도만 k배로 바꿔 싸운다. 이기면 true.
static func _probe(run: Run, k: float) -> bool:
	var allies: Array[Dictionary] = []
	var crown := run.crown_index()
	for i in run.roster.size():
		var u: Dictionary = run.roster[i]
		if u["c"] >= 0:
			allies.append({"type": u["type"], "pip": u["pip"], "boost": u["boost"], "pip2": u["pip2"], "boost2": u["boost2"], "pip3": int(u.get("pip3", 0)), "intel": u["intel"], "soul": u["soul"], "x": u["c"] + 0.5, "y": u["r"] + 0.5, "crown": i == crown,
				"gear": u.get("gear", []), "chips": int(u.get("chips", 0)), "lv": int(u.get("lv", 0))})
	if allies.is_empty():
		return false
	var foes: Array = []
	for e: Dictionary in run.enemies:
		var c := e.duplicate()
		if not Data.balance()["hazards"].has(str(e["type"])):
			c["scale"] = float(e.get("scale", 1.0)) * k
		foes.append(c)
	var b := Battle.new(run._floor_seed(), allies, foes, run.installs, 0, run.floor_no, run.terrain, {"relics": run.relics.duplicate(), "encounter": ",".join(run.encounter())})
	var t := 0
	while b.result == "" and t < 20 * 200:
		b.step()
		t += 1
	return b.result == "win"
