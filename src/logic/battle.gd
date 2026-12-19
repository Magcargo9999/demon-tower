extends RefCounted
## 자동 전투 틀(임시 규칙). 화면과 소리를 전혀 모르는 순수 로직이라 봇이 그대로 돌린다.
## 임시 규칙: 가장 가까운 적에게 다가가 사거리 안이면 평타, 평타를 정해진 횟수만큼 치면 스킬 1회.

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")


class Unit:
	extends RefCounted
	var id: int
	var type: String
	var team: int  # 0 아군, 1 적
	var x: float
	var y: float
	var hp: int
	var max_hp: int
	var atk: float
	var attack_range: float
	var atk_cd: float
	var move: float
	var cd := 0.0
	var gauge := 0
	var gauge_max: int
	var skill_mult: float
	var alive := true


var seed_value: int
var rng: Rng
var tick := 0
var units: Array[Unit] = []
var events: Array[Dictionary] = []  # 이번 틱에 일어난 일(화면·소리용)
var result := ""  # "" 진행 중, "win", "lose"
var timeout := false


## 이 층의 적 구성을 시드로 정한다. 배치 화면에서 미리 보여 주는 데도 쓴다.
static func roll_enemies(floor_seed: int, floor_no: int) -> Array[Dictionary]:
	var b: Dictionary = Data.balance()["battle"]
	var r: Dictionary = Data.balance()["run"]
	var roll := Rng.new(Rng.mix(floor_seed, 0xe7e))
	var types: Array = Data.balance()["units"].keys()
	var count := mini(int(r["enemyBase"]) + (floor_no - 1) / int(r["enemyEveryFloors"]), int(r["enemyMax"]))
	var scale: float = float(r["enemyStartScale"]) + float(r["enemyScalePerFloor"]) * (floor_no - 1)
	var cells: Array[Vector2i] = []
	for c in range(int(b["fieldW"]) - int(b["deployCols"]), int(b["fieldW"])):
		for row in int(b["fieldH"]):
			cells.append(Vector2i(c, row))
	var out: Array[Dictionary] = []
	for i in count:
		var cell: Vector2i = cells.pop_at(roll.int_below(cells.size()))
		var type: String = types[roll.int_below(types.size())]
		out.append({"type": type, "x": cell.x + 0.5, "y": cell.y + 0.5, "scale": scale})
	return out


func _init(battle_seed: int, allies: Array, enemies: Array) -> void:
	seed_value = battle_seed & Rng.MASK
	rng = Rng.new(seed_value)
	for u: Dictionary in allies:
		_spawn(0, u)
	for u: Dictionary in enemies:
		_spawn(1, u)


func _spawn(team: int, src: Dictionary) -> void:
	var d: Dictionary = Data.balance()["units"][src["type"]]
	var scale: float = src.get("scale", 1.0)
	var u := Unit.new()
	u.id = units.size()
	u.type = src["type"]
	u.team = team
	u.x = src["x"]
	u.y = src["y"]
	u.hp = roundi(float(d["hp"]) * scale)
	u.max_hp = u.hp
	u.atk = float(d["atk"]) * scale
	u.attack_range = d["range"]
	u.atk_cd = d["atkCd"]
	u.move = d["move"]
	u.gauge_max = int(d["skill"]["gauge"])
	u.skill_mult = d["skill"]["mult"]
	units.append(u)


func _nearest_enemy(u: Unit) -> Unit:
	var best: Unit = null
	var best_d := INF
	for t in units:
		if not t.alive or t.team == u.team:
			continue
		var d := sqrt((t.x - u.x) * (t.x - u.x) + (t.y - u.y) * (t.y - u.y))
		if d < best_d:
			best_d = d
			best = t
	return best


func _clamp_to_field(u: Unit) -> void:
	var b: Dictionary = Data.balance()["battle"]
	u.x = minf(float(b["fieldW"]) - 0.2, maxf(0.2, u.x))
	u.y = minf(float(b["fieldH"]) - 0.2, maxf(0.2, u.y))


## 한 틱 진행한다.
func step() -> void:
	if result != "":
		return
	var b: Dictionary = Data.balance()["battle"]
	var dt := 1.0 / float(b["tickRate"])
	var variance_max: float = b["dmgVariance"]
	var separation: float = b["separation"]
	events.clear()
	tick += 1

	for u in units:
		if not u.alive:
			continue
		if u.cd > 0.0:
			u.cd -= dt
		var t := _nearest_enemy(u)
		if t == null:
			continue
		var dx := t.x - u.x
		var dy := t.y - u.y
		var dist := sqrt(dx * dx + dy * dy)
		if dist > u.attack_range:
			var step_len := minf(u.move * dt, dist - u.attack_range * 0.95)
			u.x += dx / dist * step_len
			u.y += dy / dist * step_len
			_clamp_to_field(u)
		elif u.cd <= 0.0:
			var skill := u.gauge >= u.gauge_max
			var variance := 1.0 + rng.in_range(-variance_max, variance_max)
			var dmg := maxi(1, roundi(u.atk * variance * (u.skill_mult if skill else 1.0)))
			u.gauge = 0 if skill else u.gauge + 1
			u.cd = u.atk_cd
			t.hp -= dmg
			events.append({"type": "hit", "from": u.id, "to": t.id, "dmg": dmg, "skill": skill})
			if t.hp <= 0:
				t.hp = 0
				t.alive = false
				events.append({"type": "death", "id": t.id})

	# 겹친 유닛을 서로 밀어낸다.
	var live: Array[Unit] = []
	for u in units:
		if u.alive:
			live.append(u)
	for i in live.size():
		for j in range(i + 1, live.size()):
			var a := live[i]
			var c := live[j]
			var dx := c.x - a.x
			var dy := c.y - a.y
			var d := sqrt(dx * dx + dy * dy)
			if d >= separation:
				continue
			if d < 1e-6:
				dx = 1.0
				dy = 0.5 if a.id % 2 == 1 else -0.5
				d = sqrt(dx * dx + dy * dy)
			var push := (separation - d) / 2.0
			a.x -= dx / d * push
			a.y -= dy / d * push
			c.x += dx / d * push
			c.y += dy / d * push
			_clamp_to_field(a)
			_clamp_to_field(c)

	var allies_left := false
	var enemies_left := false
	for u in units:
		if u.alive:
			if u.team == 0:
				allies_left = true
			else:
				enemies_left = true
	if not enemies_left:
		result = "win"
	elif not allies_left:
		result = "lose"
	elif tick >= int(b["timeLimitSec"]) * int(b["tickRate"]):
		result = "lose"
		timeout = true


## 같은 시드가 같은 결과를 내는지 비교할 때 쓰는 요약 문자열.
func digest() -> String:
	var parts: PackedStringArray = []
	for u in units:
		parts.append("%d,%.4f,%.4f" % [u.hp, u.x, u.y])
	return "%d|%s|%s" % [tick, result, ";".join(parts)]
