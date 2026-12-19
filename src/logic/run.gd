extends RefCounted
## 탑 등반 한 판의 상태. 단계: deploy(배치) → battle(전투) → won(승리) / over(패배) / clear(완주)

const Rng := preload("res://src/logic/rng.gd")
const Battle := preload("res://src/logic/battle.gd")
const Data := preload("res://src/data.gd")

var seed_value: int
var floor_no := 1
var gold := 0
var last_gold := 0
var phase := "deploy"
var battle: Battle = null
var enemies: Array[Dictionary] = []
var roster: Array[Dictionary] = []  # {type, c, r}


func _init(run_seed: int) -> void:
	seed_value = run_seed & Rng.MASK
	var r: Dictionary = Data.balance()["run"]
	for i in r["startUnits"].size():
		var cell: Array = r["startCells"][i]
		roster.append({"type": r["startUnits"][i], "c": int(cell[0]), "r": int(cell[1])})
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)


func _floor_seed() -> int:
	return Rng.mix(seed_value, floor_no)


static func can_place(c: int, r: int) -> bool:
	var b: Dictionary = Data.balance()["battle"]
	return c >= 0 and c < int(b["deployCols"]) and r >= 0 and r < int(b["fieldH"])


## 배치 단계에서 유닛을 옮긴다. 그 칸에 다른 유닛이 있으면 자리를 맞바꾼다.
func move_unit(idx: int, c: int, r: int) -> bool:
	if phase != "deploy" or idx < 0 or idx >= roster.size() or not can_place(c, r):
		return false
	var me := roster[idx]
	for other in roster:
		if not is_same(other, me) and other["c"] == c and other["r"] == r:
			other["c"] = me["c"]
			other["r"] = me["r"]
	me["c"] = c
	me["r"] = r
	return true


func start_battle() -> bool:
	if phase != "deploy":
		return false
	var allies: Array[Dictionary] = []
	for u in roster:
		allies.append({"type": u["type"], "x": u["c"] + 0.5, "y": u["r"] + 0.5})
	battle = Battle.new(_floor_seed(), allies, enemies)
	phase = "battle"
	return true


func tick() -> void:
	if phase != "battle":
		return
	battle.step()
	if battle.result == "":
		return
	if battle.result == "win":
		var r: Dictionary = Data.balance()["run"]
		last_gold = int(r["goldPerFloor"]) * floor_no
		gold += last_gold
		phase = "clear" if floor_no >= int(r["floors"]) else "won"
	else:
		phase = "over"


func next_floor() -> bool:
	if phase != "won":
		return false
	floor_no += 1
	battle = null
	enemies = Battle.roll_enemies(_floor_seed(), floor_no)
	phase = "deploy"
	return true
