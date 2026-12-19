extends RefCounted
## 탑 등반 한 판의 상태.
## 단계: deploy(정비·배치) → battle(전투) → won(승리) / lost(판정패, 목숨 1 감소) → yacht(요트) → deploy … / over(목숨 소진) / clear(완주)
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
var last_yacht := {}  # 마지막 요트 결과 {kind, units, lost, essence, gold, payout, interest}
var choices: Array[Dictionary] = []  # 이번 층을 마치고 고를 수 있는 유닛(3택 1) {type, pip}
var phase := "deploy"
var battle: Battle = null
var enemies: Array[Dictionary] = []
var roster: Array[Dictionary] = []  # {type, pip, c, r}
var battle_ids: Array[int] = []  # 편성 순서 → 전투 유닛 id(출전하지 않았으면 -1)


func _init(run_seed: int) -> void:
	seed_value = run_seed & Rng.MASK
	var r: Dictionary = Data.balance()["run"]
	lives = int(r["lives"])
	var roll := Rng.new(Rng.mix(seed_value, 0x9195))
	for i in r["startUnits"].size():
		var cell: Array = r["startCells"][i]
		roster.append({"type": r["startUnits"][i], "pip": 1 + roll.int_below(6), "c": int(cell[0]), "r": int(cell[1])})
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)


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
			allies.append({"type": u["type"], "pip": u["pip"], "x": u["c"] + 0.5, "y": u["r"] + 0.5})
		else:
			battle_ids.append(-1)
	battle = Battle.new(_floor_seed(), allies, enemies)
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
		last_gold = int(base * float(r["loseIncomeMult"]))
		lives -= 1
	gold += last_gold
	# 층을 마치면 하급 유닛 3택 1(유닛이 3종뿐이라 지금은 같은 것이 겹쳐 나올 수 있다).
	choices.clear()
	if lives > 0:
		var types: Array = Data.balance()["units"].keys()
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


func can_take() -> bool:
	return not choices.is_empty() and _free_bench_slot() >= 0


## 3택 1에서 하나를 골라 대기석에 넣는다. 대기석이 가득 차면 받을 수 없다.
func pick_reward(i: int) -> bool:
	if not phase in ["won", "lost"] or i < 0 or i >= choices.size() or not can_take():
		return false
	roster.append({"type": choices[i]["type"], "pip": choices[i]["pip"], "c": -1, "r": _free_bench_slot()})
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
	return mini(int(y["interestMax"]), gold / int(y["interestPer"]))


## 지금 족보로 받을 것을 미리 계산한다(화면의 "지금 멈추면"과 받기가 같은 계산을 쓴다).
func yacht_preview() -> Dictionary:
	var y: Dictionary = Data.balance()["yacht"]
	var kind := yacht.kind()
	var rw: Dictionary = y["rewards"].get(kind, {})
	var units := int(rw.get("lesser", 0))
	var free := 0
	for s in bench_slots():
		if unit_at(-1, s) < 0:
			free += 1
	var payout := roundi(yacht.bet * float(y["jackpot"][kind])) if yacht.bet > 0 else 0
	return {"kind": kind, "units": mini(units, free), "lost": maxi(0, units - free), "essence": int(rw.get("essence", 0)), "gold": int(rw.get("gold", 0)),
		"payout": payout, "interest": interest() if yacht.bet == 0 else 0, "pip": Yacht.main_pip(yacht.dice)}


## 지금 족보로 받고 다음 층으로 간다. 한 번도 굴리지 않았으면 받을 수 없다.
func yacht_take() -> bool:
	if phase != "yacht" or yacht.rolled == 0:
		return false
	var p := yacht_preview()
	var types: Array = Data.balance()["units"].keys()
	var roll := Rng.new(Rng.mix(_floor_seed(), 0x5e1))
	for i in p["units"]:
		roster.append({"type": types[roll.int_below(types.size())], "pip": p["pip"], "c": -1, "r": _free_bench_slot()})
	essence += p["essence"]
	gold += p["gold"] + p["payout"] + p["interest"]
	last_yacht = p
	phase = "won"
	return next_floor()


func next_floor() -> bool:
	if phase != "won" and phase != "lost":
		return false
	choices.clear()
	yacht = null
	floor_no += 1
	battle = null
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)
	phase = "deploy"
	return true
