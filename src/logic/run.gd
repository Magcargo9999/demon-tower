extends RefCounted
## 탑 등반 한 판의 상태.
## 단계: deploy(정비·배치) → battle(전투) → won(승리) / lost(판정패, 목숨 1 감소) → yacht(요트) → deploy … / over(목숨 소진) / clear(완주)
## 맵 끝(10층마다) 보스 층은 요트 뒤에 ritual(계승 의식)을 거쳐 다음 맵 첫 층 deploy로 간다.
## 편성(roster)의 유닛은 전장 칸(c, r)에 있거나 대기석에 있다. 대기석이면 c = -1, r = 대기석 번호.

const Rng := preload("res://src/logic/rng.gd")
const Battle := preload("res://src/logic/battle.gd")
const Data := preload("res://src/data.gd")
const Pips := preload("res://src/logic/pips.gd")
const Yacht := preload("res://src/logic/yacht.gd")

var seed_value: int
var floor_no := 1
var gold := 0
var lives := 0
var last_gold := 0
var last_base := 0  # 이번 층 기본 수입(잭팟 한도 계산용)
var essence := 0  # 공물 정수
var yacht: Yacht = null
var last_lost: Array = []  # 이번 판에 잃은 결사 유닛 종류
var last_yacht := {}  # 마지막 요트 결과 {kind, units, lost, essence, gold, payout, interest}
var choices: Array[Dictionary] = []  # 이번 층을 마치고 고를 수 있는 유닛(3택 1) {type, pip}
var phase := "deploy"
var battle: Battle = null
var enemies: Array[Dictionary] = []
var roster: Array[Dictionary] = []  # {type, pip, boost, pip2, boost2, intel, soul(혼 계약), c, r}  pip2는 상급의 둘째 눈(없으면 0)
var installs: Array[Dictionary] = []  # 놓은 설치물 {type, c, r, paid}. 맵 안에서 층이 바뀌어도 남는다
var shop: Array[String] = []  # 이번 층 상점에 진열된 설치물 종류
var last_altar := 0  # 이번 판 피의 제단 정수
var last_boss := 0  # 이번 판 보스 처치 추가 골드(정수는 bossEssence)
var battle_ids: Array[int] = []  # 편성 순서 → 전투 유닛 id(출전하지 않았으면 -1)
var perks: Array[String] = []  # 산 퍽 id(런 끝까지 유지)
var perk_offer: Array[String] = []  # 이번 계승 의식에 나온 퍽 3개
var keep: Array[Dictionary] = []  # 계승 칸에 넣은 것 {k: "u"(유닛) | "i"(설치물), i: 번호}
var ritual_slots := 0
var boss_wipe := false  # 이번 보스를 전멸 승리로 잡았는가(계승 칸 +1)
var map_intro := {}  # 새 맵 첫 정비에 띄울 소개 {map, kept, essence, gold}. 비었으면 띄우지 않는다
var _layout: Array = []  # 이번 층 정비를 시작할 때의 유닛 자리 [c, r] (배치 초기화용)


func _init(run_seed: int) -> void:
	seed_value = run_seed & Rng.MASK
	var r: Dictionary = Data.balance()["run"]
	lives = int(r["lives"])
	var roll := Rng.new(Rng.mix(seed_value, 0x9195))
	for i in r["startUnits"].size():
		var cell: Array = r["startCells"][i]
		roster.append(_unit(r["startUnits"][i], 1 + roll.int_below(6), int(cell[0]), int(cell[1])))
		roster[-1]["soul"] = true  # 시작 3마리는 계약을 맺은 채 온다
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)
	_roll_shop()
	_save_layout()


static func _unit(type: String, pip: int, c: int, r: int) -> Dictionary:
	return {"type": type, "pip": pip, "boost": 0, "pip2": 0, "boost2": 0, "soul": false, "intel": int(Data.balance()["units"][type]["int"]), "c": c, "r": r}


func _floor_seed() -> int:
	return Rng.mix(seed_value, floor_no)


static func can_place(c: int, r: int) -> bool:
	var b: Dictionary = Data.balance()["battle"]
	return c >= 0 and c < int(b["deployCols"]) and r >= 0 and r < int(b["fieldH"])


static func deploy_slots() -> int:
	return int(Data.balance()["run"]["deploySlots"])


static func bench_slots() -> int:
	return int(Data.balance()["run"]["benchSlots"])


func deployed_count() -> int:
	var n := 0
	for u in roster:
		if u["c"] >= 0:
			n += 1
	return n


## 그 자리에 있는 유닛의 편성 번호. 없으면 -1. 대기석은 c = -1.
func unit_at(c: int, r: int) -> int:
	for i in roster.size():
		if roster[i]["c"] == c and roster[i]["r"] == r:
			return i
	return -1


## 정비 단계에서 유닛을 전장 칸(c ≥ 0) 또는 대기석(c = -1, r = 대기석 번호)으로 옮긴다.
## 그 자리에 다른 유닛이 있으면 자리를 맞바꾼다. 출전 칸이 가득 차면 대기석에서 빈 칸으로는 못 나간다.
func move_unit(idx: int, c: int, r: int) -> bool:
	if phase != "deploy" or idx < 0 or idx >= roster.size():
		return false
	var to_bench := c == -1
	if to_bench:
		if r < 0 or r >= bench_slots():
			return false
	elif not can_place(c, r):
		return false
	var me := roster[idx]
	var other := unit_at(c, r)
	if other == idx:
		return false
	if other < 0 and me["c"] < 0 and not to_bench and deployed_count() >= deploy_slots():
		return false
	if other >= 0:
		roster[other]["c"] = me["c"]
		roster[other]["r"] = me["r"]
	me["c"] = c
	me["r"] = r
	return true


func start_battle() -> bool:
	if phase != "deploy" or deployed_count() == 0:
		return false
	var allies: Array[Dictionary] = []
	battle_ids.clear()
	for u in roster:
		if u["c"] >= 0:
			battle_ids.append(allies.size())
			allies.append({"type": u["type"], "pip": u["pip"], "boost": u["boost"], "pip2": u["pip2"], "boost2": u["boost2"], "intel": u["intel"], "soul": u["soul"], "x": u["c"] + 0.5, "y": u["r"] + 0.5})
		else:
			battle_ids.append(-1)
	battle = Battle.new(_floor_seed(), allies, enemies, installs, int(Data.balance()["perks"]["straight3Len"]) if has_perk("straight3") else 0)
	map_intro = {}
	phase = "battle"
	return true


func _free_bench_slot() -> int:
	for s in bench_slots():
		if unit_at(-1, s) < 0:
			return s
	return -1


func tick() -> void:
	if phase != "battle":
		return
	battle.step()
	if battle.result == "":
		return
	var r: Dictionary = Data.balance()["run"]
	var base := int(r["incomeBase"]) + (floor_no - 1) / int(r["incomeEveryFloors"])
	last_base = base
	var win := battle.result == "win"
	if win:
		var diff := maxi(0, battle.score[0] - battle.score[1])
		last_gold = base + mini(int(r["killDiffMaxGold"]), diff / int(r["killDiffPer"]))
		if battle.wipe:
			last_gold += roundi(base * float(r["wipeBonusMult"]))
	else:
		last_gold = base  # 판정패의 수입 절반 감액은 뺐다(2026-12-20)
		lives -= 1
	# 쓰러진 결사 유닛은 런에서 사라진다.
	last_lost.clear()
	for i in range(roster.size() - 1, -1, -1):
		var id := battle_ids[i]
		if id >= 0 and battle.units[id].gone:
			last_lost.push_front(roster[i]["type"])
			roster.remove_at(i)
			battle_ids.remove_at(i)
	if has_perk("ledger"):  # 퍽 "피의 장부": 쓰러진 결사 1마리당 골드
		last_gold += last_lost.size() * int(Data.balance()["perks"]["ledgerGold"])
	last_boss = 0
	if is_boss_floor():
		boss_wipe = win and battle.wipe
		if win:  # 보스 처치 보너스(밸런스 제안값)
			last_boss = int(r["bossGold"])
			last_gold += last_boss
			essence += int(r["bossEssence"])
	gold += last_gold
	last_altar = battle.altar_essence
	essence += last_altar
	# 층을 마치면 하급 유닛 3택 1(유닛이 3종뿐이라 지금은 같은 것이 겹쳐 나올 수 있다).
	choices.clear()
	if lives > 0:
		var types: Array = Battle.lesser_types()
		var roll := Rng.new(Rng.mix(_floor_seed(), 0x91f7))
		for i in int(r["rewardChoices"]):
			choices.append({"type": types[roll.int_below(types.size())], "pip": 1 + roll.int_below(6)})
	if lives <= 0:
		phase = "over"
	elif floor_no >= int(r["floors"]):
		phase = "clear"
	else:
		phase = "won" if win else "lost"


## 지금 출전한 유닛들의 편성 족보.
func deploy_combo() -> Dictionary:
	var pips: Array = []
	for u in roster:
		if u["c"] >= 0:
			pips.append(u["pip"])
	return Pips.combo(pips)


## 이번 전투 결과로 정해지는 다음 요트 굴림 횟수.
func yacht_rolls() -> int:
	if battle == null or battle.result == "":
		return 0
	var key := "wipe" if battle.wipe else battle.result
	return int(Data.balance()["yachtRolls"][key])


# ---------------------------------------------------------------- 승급

## 두 유닛을 합칠 수 있는가: 정비 단계, 서로 다른 유닛, 같은 종류, 다음 등급이 있음.
func can_merge(a: int, b: int) -> bool:
	if phase != "deploy" or a == b or a < 0 or b < 0 or a >= roster.size() or b >= roster.size():
		return false
	var ta: String = roster[a]["type"]
	return ta == roster[b]["type"] and Data.balance()["units"][ta].has("next")


## 승급 결과를 미리 계산한다. keep: 중급에서 서로 다른 눈 중 남길 눈(0이면 아직 안 고름).
## {type, slots, pip, boost, pip2, boost2, intel(두 재료 중 높은 값 +1), choose: 고를 눈 목록(고를 것이 없으면 빈 배열), dropped: 사라지는 눈}
func merge_preview(a: int, b: int, keep: int = 0) -> Dictionary:
	var ua := roster[a]
	var ub := roster[b]
	var next: String = Data.balance()["units"][ua["type"]]["next"]
	var tier := int(Data.balance()["units"][next]["tier"])
	var slots := int(Data.balance()["merge"]["pipSlots"][tier])
	var mx := int(Data.balance()["merge"]["boostMax"])
	var intel := mini(int(Data.balance()["merge"]["intMax"]), maxi(ua["intel"], ub["intel"]) + 1)
	var out := {"type": next, "slots": slots, "pip": 0, "boost": 0, "pip2": 0, "boost2": 0, "intel": intel, "soul": ua["soul"] or ub["soul"], "choose": [], "dropped": 0}
	if ua["pip"] == ub["pip"]:
		out["pip"] = ua["pip"]
		out["boost"] = mini(mx, maxi(ua["boost"], ub["boost"]) + 1)
	elif slots >= 2 or has_perk("twin"):  # 퍽 "쌍둥이 낙인": 중급도 두 눈을 남긴다
		out["pip"] = ub["pip"]
		out["boost"] = ub["boost"]
		out["pip2"] = ua["pip"]
		out["boost2"] = ua["boost"]
	else:
		out["choose"] = [ub["pip"], ua["pip"]]
		if keep == ub["pip"] or keep == ua["pip"]:
			var src := ub if keep == ub["pip"] else ua
			out["pip"] = keep
			out["boost"] = src["boost"]
			out["dropped"] = ua["pip"] if keep == ub["pip"] else ub["pip"]
	return out


## a를 b에 겹쳐 승급한다. 결과는 b의 자리에 선다. 고를 눈이 있는데 keep이 틀리면 거절.
func merge(a: int, b: int, keep: int = 0) -> bool:
	if not can_merge(a, b):
		return false
	var p := merge_preview(a, b, keep)
	if p["pip"] == 0:
		return false
	var ub := roster[b]
	roster[b] = {"type": p["type"], "pip": p["pip"], "boost": p["boost"], "pip2": p["pip2"], "boost2": p["boost2"], "intel": p["intel"], "soul": p["soul"], "c": ub["c"], "r": ub["r"]}
	roster.remove_at(a)
	return true


## 혼 계약 값(골드). 등급마다 다르고 한 번 맺으면 영구다.
func contract_cost(idx: int) -> int:
	var tier := int(Data.balance()["units"][roster[idx]["type"]]["tier"])
	var cost := int(Data.balance()["contract"]["cost"][tier])
	return ceili(cost / 2.0) if has_perk("halfPact") else cost


func can_contract(idx: int) -> bool:
	return phase == "deploy" and idx >= 0 and idx < roster.size() and not roster[idx]["soul"] and gold >= contract_cost(idx)


func contract(idx: int) -> bool:
	if not can_contract(idx):
		return false
	gold -= contract_cost(idx)
	roster[idx]["soul"] = true
	return true


func can_take() -> bool:
	return not choices.is_empty() and _free_bench_slot() >= 0


## 3택 1에서 하나를 골라 대기석에 넣는다. 대기석이 가득 차면 받을 수 없다.
func pick_reward(i: int) -> bool:
	if not phase in ["won", "lost"] or i < 0 or i >= choices.size() or not can_take():
		return false
	roster.append(_unit(choices[i]["type"], choices[i]["pip"], -1, _free_bench_slot()))
	choices.clear()
	return true


## 결과 창에서 요트로 넘어간다.
func to_yacht() -> bool:
	if not phase in ["won", "lost"]:
		return false
	choices.clear()
	yacht = Yacht.new(Rng.mix(_floor_seed(), 0x7ac), yacht_rolls(), last_base * int(Data.balance()["yacht"]["betMaxIncomeMult"]))
	phase = "yacht"
	return true


func yacht_roll() -> bool:
	if phase != "yacht":
		return false
	if yacht.rolled == 0:
		yacht.bet = mini(yacht.bet, gold)
		gold -= yacht.bet
	return yacht.roll()


func interest() -> int:
	var y: Dictionary = Data.balance()["yacht"]
	var mx := int(Data.balance()["perks"]["usuryInterestMax"]) if has_perk("usury") else int(y["interestMax"])
	return mini(mx, gold / int(y["interestPer"]))


## 잭팟 배율. 퍽 "도박사의 손"이 있으면 요트·포카드 배율이 오른다.
func jackpot_mult(kind: String) -> float:
	var g: Dictionary = Data.balance()["perks"]["gamblerJackpot"]
	if has_perk("gambler") and g.has(kind):
		return float(g[kind])
	return float(Data.balance()["yacht"]["jackpot"].get(kind, 0))


## 지금 족보로 받을 것을 미리 계산한다(화면의 "지금 멈추면"과 받기가 같은 계산을 쓴다).
func yacht_preview() -> Dictionary:
	var y: Dictionary = Data.balance()["yacht"]
	var kind := yacht.kind()
	var rw: Dictionary = y["rewards"].get(kind, {})
	var units := int(rw.get("lesser", 0)) + int(rw.get("mid", 0)) + int(rw.get("high", 0))
	var tier := 2 if rw.has("high") else (1 if rw.has("mid") else 0)
	var free := 0
	for s in bench_slots():
		if unit_at(-1, s) < 0:
			free += 1
	var payout := roundi(yacht.bet * jackpot_mult(kind)) if yacht.bet > 0 else 0
	return {"kind": kind, "units": mini(units, free), "lost": maxi(0, units - free), "essence": int(rw.get("essence", 0)), "gold": int(rw.get("gold", 0)),
		"payout": payout, "interest": interest() if yacht.bet == 0 else 0, "pip": Yacht.main_pip(yacht.dice), "tier": tier}


## 지금 족보로 받고 다음 층으로 간다. 한 번도 굴리지 않았으면 받을 수 없다.
func yacht_take() -> bool:
	if phase != "yacht" or yacht.rolled == 0:
		return false
	var p := yacht_preview()
	var types: Array = Battle.types_of_tier(p["tier"])
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x5e1))
	for i in p["units"]:
		roster.append(_unit(types[roll.int_below(types.size())], p["pip"], -1, _free_bench_slot()))
	essence += p["essence"]
	gold += p["gold"] + p["payout"] + p["interest"]
	last_yacht = p
	phase = "won"
	if is_boss_floor() and floor_no < int(Data.balance()["run"]["floors"]):
		_begin_ritual()
		return true
	return next_floor()


func next_floor() -> bool:
	if phase != "won" and phase != "lost":
		return false
	choices.clear()
	yacht = null
	floor_no += 1
	battle = null
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)
	_roll_shop()
	_save_layout()
	phase = "deploy"
	return true


## 정비를 시작할 때의 자리를 적어 둔다.
func _save_layout() -> void:
	_layout.clear()
	for u in roster:
		_layout.append([u["c"], u["r"]])


## 유닛 자리를 이번 층 정비를 시작할 때로 되돌릴 수 있는가. 승급으로 유닛 수가 바뀌면 못 한다.
func can_reset_layout() -> bool:
	if phase != "deploy" or _layout.size() != roster.size():
		return false
	for i in roster.size():
		if roster[i]["c"] != _layout[i][0] or roster[i]["r"] != _layout[i][1]:
			return true
	return false


func reset_layout() -> bool:
	if not can_reset_layout():
		return false
	for i in roster.size():
		roster[i]["c"] = _layout[i][0]
		roster[i]["r"] = _layout[i][1]
	return true


# ---------------------------------------------------------------- 설치물

func _roll_shop() -> void:
	var d: Dictionary = Data.balance()["installs"]
	var pool: Array = d["pool"].duplicate()
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x5409))
	shop.clear()
	for i in mini(int(d["shopSlots"]), pool.size()):
		shop.append(pool.pop_at(roll.int_below(pool.size())))


func map_no() -> int:
	return (floor_no - 1) / int(Data.balance()["run"]["floorsPerMap"])


func install_limit() -> int:
	var lim: Array = Data.balance()["installs"]["limitByMap"]
	return int(lim[mini(map_no(), lim.size() - 1)]) + (int(Data.balance()["perks"]["architectAdd"]) if has_perk("architect") else 0)


func is_boss_floor() -> bool:
	return floor_no % int(Data.balance()["run"]["floorsPerMap"]) == 0


static func install_cost(type: String) -> int:
	return int(Data.balance()["installs"]["types"][type]["cost"])


func install_at(c: int, r: int) -> int:
	for i in installs.size():
		if installs[i]["c"] == c and installs[i]["r"] == r:
			return i
	return -1


## 설치물을 놓을 빈 칸: 유닛도 설치물도 없는 칸을 먼저, 없으면 설치물만 없는 칸.
func _free_install_cell() -> Vector2i:
	var b: Dictionary = Data.balance()["battle"]
	var fallback := Vector2i(-1, -1)
	for c in int(b["deployCols"]):
		for r in int(b["fieldH"]):
			if install_at(c, r) >= 0:
				continue
			if unit_at(c, r) < 0:
				return Vector2i(c, r)
			if fallback.x < 0:
				fallback = Vector2i(c, r)
	return fallback


func can_buy(i: int) -> bool:
	return phase == "deploy" and i >= 0 and i < shop.size() and gold >= install_cost(shop[i]) and installs.size() < install_limit() and _free_install_cell().x >= 0


func buy(i: int) -> bool:
	if not can_buy(i):
		return false
	var cell := _free_install_cell()
	var type := shop[i]
	gold -= install_cost(type)
	installs.append({"type": type, "c": cell.x, "r": cell.y, "paid": install_cost(type)})
	shop.remove_at(i)
	return true


func move_install(i: int, c: int, r: int) -> bool:
	if phase != "deploy" or i < 0 or i >= installs.size() or not can_place(c, r):
		return false
	var other := install_at(c, r)
	if other >= 0 and other != i:
		return false
	installs[i]["c"] = c
	installs[i]["r"] = r
	return true


func sell_value(i: int) -> int:
	return int(installs[i]["paid"] * float(Data.balance()["installs"]["sellRatio"]))


func sell(i: int) -> bool:
	if phase != "deploy" or i < 0 or i >= installs.size():
		return false
	gold += sell_value(i)
	installs.remove_at(i)
	return true


# ---------------------------------------------------------------- 맵 전환과 계승 의식

func has_perk(id: String) -> bool:
	return perks.has(id)


static func perk_cost(id: String) -> int:
	return int(Data.balance()["perks"]["types"][id]["cost"])


func _begin_ritual() -> void:
	var rt: Dictionary = Data.balance()["ritual"]
	ritual_slots = int(rt["slotsWipe"]) if boss_wipe else int(rt["slots"])
	keep.clear()
	perk_offer.clear()
	var pool: Array = []
	for id: String in Data.balance()["perks"]["pool"]:
		if not perks.has(id):
			pool.append(id)
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x9e2c))
	for i in mini(int(Data.balance()["perks"]["offer"]), pool.size()):
		perk_offer.append(pool.pop_at(roll.int_below(pool.size())))
	choices.clear()
	yacht = null
	phase = "ritual"


func kept(k: String, i: int) -> bool:
	for e in keep:
		if e["k"] == k and e["i"] == i:
			return true
	return false


## 계승 칸에 넣거나 뺀다. 칸이 다 찼으면 넣지 못한다.
func toggle_keep(k: String, i: int) -> bool:
	if phase != "ritual":
		return false
	for j in keep.size():
		if keep[j]["k"] == k and keep[j]["i"] == i:
			keep.remove_at(j)
			return true
	var n := roster.size() if k == "u" else installs.size()
	if i < 0 or i >= n or keep.size() >= ritual_slots:
		return false
	keep.append({"k": k, "i": i})
	return true


## 유닛을 남기면 바뀌는 정수(하급 0, 중급 1, 상급 2).
static func leftover_essence(type: String) -> int:
	var t := int(Data.balance()["units"][type]["tier"])
	var le: Array = Data.balance()["ritual"]["leftoverEssence"]
	return int(le[mini(t, le.size() - 1)])


func install_refund(i: int) -> int:
	return int(installs[i]["paid"] * float(Data.balance()["ritual"]["installRefund"]))


## 지금 고른 대로 의식을 마치면 남겨질 것.
func leftover() -> Dictionary:
	var out := {"units": 0, "essence": 0, "installs": 0, "gold": 0, "byTier": [0, 0, 0]}
	for i in roster.size():
		if not kept("u", i):
			out["units"] += 1
			out["essence"] += leftover_essence(roster[i]["type"])
			var t := mini(2, int(Data.balance()["units"][roster[i]["type"]]["tier"]))
			out["byTier"][t] += 1
	for i in installs.size():
		if not kept("i", i):
			out["installs"] += 1
			out["gold"] += install_refund(i)
	return out


func can_buy_perk(i: int) -> bool:
	return phase == "ritual" and i >= 0 and i < perk_offer.size() and not perks.has(perk_offer[i]) and gold >= perk_cost(perk_offer[i])


func buy_perk(i: int) -> bool:
	if not can_buy_perk(i):
		return false
	gold -= perk_cost(perk_offer[i])
	perks.append(perk_offer[i])
	return true


## 유닛을 하나도 안 데려가면 다음 맵을 시작할 수 없다.
func can_finish_ritual() -> bool:
	if phase != "ritual":
		return false
	for e in keep:
		if e["k"] == "u":
			return true
	return roster.is_empty()


## 의식을 마친다: 남긴 것은 정수·금화로 바꾸고, 고른 것만 들고 다음 맵 첫 층으로.
func finish_ritual() -> bool:
	if not can_finish_ritual():
		return false
	var lo := leftover()
	essence += lo["essence"]
	gold += lo["gold"]
	var names: Array = []
	var new_roster: Array[Dictionary] = []
	var new_inst: Array[Dictionary] = []
	for e in keep:
		if e["k"] == "u":
			new_roster.append(roster[e["i"]])
			names.append(["u", roster[e["i"]]["type"]])
		else:
			new_inst.append(installs[e["i"]])
			names.append(["i", installs[e["i"]]["type"]])
	roster = new_roster
	installs = new_inst
	keep.clear()
	perk_offer.clear()
	boss_wipe = false
	phase = "won"
	next_floor()
	map_intro = {"map": map_no(), "kept": names, "essence": lo["essence"], "gold": lo["gold"]}
	return true


# ---------------------------------------------------------------- 저장(맵 첫 층 정비에서만)

func can_save() -> bool:
	return phase == "deploy"


func to_save() -> Dictionary:
	return {"v": 1, "seed": seed_value, "floor": floor_no, "gold": gold, "lives": lives, "essence": essence,
		"roster": roster.duplicate(true), "installs": installs.duplicate(true), "perks": perks.duplicate(), "intro": map_intro.duplicate(true)}


## 저장본으로 런을 되살린다. 적과 상점은 시드로 다시 만든다(같은 층이면 같은 결과).
static func from_save(d: Dictionary) -> RefCounted:
	var run = (load("res://src/logic/run.gd") as GDScript).new(int(d["seed"]))
	run.floor_no = int(d["floor"])
	run.gold = int(d["gold"])
	run.lives = int(d["lives"])
	run.essence = int(d["essence"])
	run.roster.clear()
	for u: Dictionary in d["roster"]:
		var x := {}
		for k: String in u:
			x[k] = u[k] if u[k] is bool else int(u[k]) if (u[k] is float or u[k] is int) else u[k]
		run.roster.append(x)
	run.installs.clear()
	for it: Dictionary in d["installs"]:
		run.installs.append({"type": it["type"], "c": int(it["c"]), "r": int(it["r"]), "paid": int(it["paid"])})
	run.perks.clear()
	for p: String in d["perks"]:
		run.perks.append(p)
	run.map_intro = d.get("intro", {})
	run.enemies = Battle.roll_enemies(run._floor_seed(), run.floor_no)
	run._roll_shop()
	run._save_layout()
	run.phase = "deploy"
	return run
