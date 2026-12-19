extends RefCounted
## 자동 전투. 화면과 소리를 전혀 모르는 순수 로직이라 봇이 그대로 돌린다.
## 규칙(2026-12-20 결정): 60초 동안 싸우고, 죽은 유닛은 자기 진영 끝에서 부활한다.
##   적을 한꺼번에 다 쓰러뜨리면 전멸 승리, 아니면 시간이 끝났을 때 킬 점수가 높은 쪽이 이긴다.
##   동점이면 다음 킬을 올린 쪽이 이긴다. 마지막 10초는 전원 공격이 빨라진다.
## 임시인 것: 유닛 행동(가장 가까운 적에게 다가가 평타, 평타를 정해진 횟수만큼 치면 스킬 1회), 아군은 전멸해도 계속 부활.

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")
const Pips := preload("res://src/logic/pips.gd")


class Unit:
	extends RefCounted
	var id: int
	var type: String
	var team: int  # 0 아군, 1 적
	var x: float
	var y: float
	var home_y: float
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
	var respawn := 0.0  # 부활까지 남은 초
	var deaths := 0
	var kills := 0
	var pip := 0  # 주사위 눈(적은 0)
	var fx := {}  # 눈 → 효과 배율(편성 족보까지 반영)


var seed_value: int
var rng: Rng
var tick := 0
var units: Array[Unit] = []
var events: Array[Dictionary] = []  # 이번 틱에 일어난 일(화면·소리용)
var score: Array[int] = [0, 0]  # [아군 킬, 적 킬]
var result := ""  # "" 진행 중, "win", "lose"
var wipe := false  # 적을 전멸시켜 이겼는가
var overtime := false  # 동점이라 다음 킬을 기다리는 중
var combo := {"kind": "none", "p": 0, "q": 0}  # 아군 편성 족보


## 이 층의 적 구성을 시드로 정한다. 배치 화면에서 미리 보여 주는 데도 쓴다.
static func roll_enemies(floor_seed: int, floor_no: int) -> Array[Dictionary]:
	var b: Dictionary = Data.balance()["battle"]
	var r: Dictionary = Data.balance()["run"]
	var roll := Rng.new(Rng.mix(floor_seed, 0xe7e))
	var types: Array = lesser_types()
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


## 하급 유닛 목록(적 구성과 층 보상에 쓴다).
static func lesser_types() -> Array:
	return types_of_tier(0)


static func types_of_tier(tier: int) -> Array:
	var out: Array = []
	for k: String in Data.balance()["units"]:
		if int(Data.balance()["units"][k]["tier"]) == tier:
			out.append(k)
	return out


func _init(battle_seed: int, allies: Array, enemies: Array) -> void:
	seed_value = battle_seed & Rng.MASK
	rng = Rng.new(seed_value)
	var pips: Array = []
	for u: Dictionary in allies:
		pips.append(int(u.get("pip", 0)))
	combo = Pips.combo(pips)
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
	u.home_y = u.y
	u.hp = roundi(float(d["hp"]) * scale)
	u.max_hp = u.hp
	u.atk = float(d["atk"]) * scale
	u.attack_range = d["range"]
	u.atk_cd = d["atkCd"]
	u.move = d["move"]
	u.gauge_max = int(d["skill"]["gauge"])
	u.skill_mult = d["skill"]["mult"]
	if team == 0:
		u.pip = int(src.get("pip", 0))
		u.fx = Pips.effects([[u.pip, int(src.get("boost", 0))], [int(src.get("pip2", 0)), int(src.get("boost2", 0))]], combo)
		u.hp = roundi(u.hp * (1.0 + _pip(u, 4, "hp")))
		u.max_hp = u.hp
		u.move *= 1.0 + _pip(u, 5, "move")
		if combo["kind"] == "straight":
			u.gauge_max = maxi(1, u.gauge_max - int(Data.balance()["combos"]["straightGaugeCut"]))
	units.append(u)


## 눈 효과 값(배율 반영). 그 눈이 없으면 0.
func _pip(u: Unit, pip: int, field: String) -> float:
	if not u.fx.has(pip):
		return 0.0
	return float(Data.balance()["pips"][str(pip)][field]) * float(u.fx[pip])


func _near_allies(u: Unit, radius: float) -> int:
	var n := 0
	for t in units:
		if t != u and t.alive and t.team == u.team and (t.x - u.x) * (t.x - u.x) + (t.y - u.y) * (t.y - u.y) <= radius * radius:
			n += 1
	return n


## 부활하는 자리: 자기 진영 끝 줄, 처음 섰던 세로 위치.
static func respawn_x(team: int) -> float:
	return 0.5 if team == 0 else float(Data.balance()["battle"]["fieldW"]) - 0.5


func time_limit_ticks() -> int:
	var b: Dictionary = Data.balance()["battle"]
	return int(b["timeLimitSec"]) * int(b["tickRate"])


## 남은 시간(초). 연장 중에는 0.
func time_left() -> float:
	return maxf(0.0, float(time_limit_ticks() - tick) / float(Data.balance()["battle"]["tickRate"]))


func frenzy() -> bool:
	return time_left() <= float(Data.balance()["battle"]["frenzySec"])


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


func _kill(t: Unit, by: Unit) -> void:
	var b: Dictionary = Data.balance()["battle"]
	t.hp = 0
	t.alive = false
	t.deaths += 1
	t.respawn = float(b["respawnSec"]) + (float(b["enemyRespawnAddSec"]) * (t.deaths - 1) if t.team == 1 else 0.0) - _pip(t, 5, "respawnCut")
	by.kills += 1
	score[by.team] += 1
	events.append({"type": "death", "id": t.id, "by": by.id})


## 한 틱 진행한다.
func step() -> void:
	if result != "":
		return
	var b: Dictionary = Data.balance()["battle"]
	var dt := 1.0 / float(b["tickRate"])
	var variance_max: float = b["dmgVariance"]
	var separation: float = b["separation"]
	var cd_scale := 1.0 / (1.0 + float(b["frenzyAtkSpeed"])) if frenzy() else 1.0
	events.clear()
	tick += 1

	for u in units:
		if u.alive:
			continue
		u.respawn -= dt
		if u.respawn <= 0.0:
			u.alive = true
			u.hp = u.max_hp
			u.cd = 0.0
			u.gauge = 0
			u.x = respawn_x(u.team)
			u.y = u.home_y
			events.append({"type": "respawn", "id": u.id})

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
			var hits := 1
			if not skill and u.fx.has(2) and rng.next() < _pip(u, 2, "chance"):
				hits = 2
			u.gauge = 0 if skill else u.gauge + 1
			var speed := 1.0
			var tri: Dictionary = Data.balance()["pips"]["3"]
			if u.fx.has(3) and _near_allies(u, float(tri["radius"])) >= int(tri["allies"]):
				speed += _pip(u, 3, "atkSpeed")
			u.cd = u.atk_cd * cd_scale / speed
			for h in hits:
				if not t.alive:
					break
				var variance := 1.0 + rng.in_range(-variance_max, variance_max)
				var mult := u.skill_mult * (1.0 + _pip(u, 6, "skillDmg")) if skill else 1.0
				var taken := 1.0
				if t.fx.has(1) and tick <= int(Data.balance()["pips"]["1"]["sec"]) * int(b["tickRate"]):
					taken -= _pip(t, 1, "dmgTakenCut")
				var dmg := maxi(1, roundi(u.atk * variance * mult * taken))
				t.hp -= dmg
				events.append({"type": "hit", "from": u.id, "to": t.id, "dmg": dmg, "skill": skill})
				if t.hp <= 0:
					_kill(t, u)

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

	var enemies_left := false
	for u in units:
		if u.alive and u.team == 1:
			enemies_left = true
	var limit := time_limit_ticks()
	if not enemies_left:
		result = "win"
		wipe = true
	elif tick >= limit:
		if score[0] != score[1]:
			result = "win" if score[0] > score[1] else "lose"
		elif tick >= limit + int(b["overtimeSec"]) * int(b["tickRate"]):
			result = "lose"
		else:
			overtime = true


## 같은 시드가 같은 결과를 내는지 비교할 때 쓰는 요약 문자열.
func digest() -> String:
	var parts: PackedStringArray = []
	for u in units:
		parts.append("%d,%.4f,%.4f" % [u.hp, u.x, u.y])
	return "%d|%s|%d:%d|%s" % [tick, result, score[0], score[1], ";".join(parts)]
