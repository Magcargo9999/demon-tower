extends RefCounted
## 자동 전투. 화면과 소리를 전혀 모르는 순수 로직이라 봇이 그대로 돌린다.
## 규칙(2026-12-20 결정): 60초 동안 싸우고, 죽은 유닛은 자기 진영 끝에서 부활한다.
##   적을 한꺼번에 다 쓰러뜨리면 전멸 승리, 아니면 시간이 끝났을 때 킬 점수가 높은 쪽이 이긴다.
##   동점이면 다음 킬을 올린 쪽이 이긴다. 마지막 10초는 전원 공격이 빨라진다.
## 스킬은 유닛마다 쿨타임(4~8초)이 돌면 다음 공격 대신 나간다. 언제 쓰고 누구를 노리고 언제 물러나는지는 지능 3구간이 정한다.
##   본능형: 가장 가까운 적, 쿨마다 즉시, 돌격. 전술형: 체력 낮은 적부터, 적이 2명 이상 모였을 때, 체력 30% 이하면 물러남.
##   책략형: 원거리 우선, 아군 스킬에 맞춰 연계, 수가 밀리면 진입하지 않음. (설계 문서 '지능별 AI가 60초 규칙에서 하는 일')
## 결사(혼 계약 없는 아군)는 공격력이 높지만 쓰러지면 그 판에 다시 나오지 않는다(설계 '영구 사망·설치물·맵 계승').
##   아군이 모두 쓰러지고 부활을 기다리는 유닛도 없으면 그 자리에서 판정패다. 적은 늘 부활한다.
## 임시인 것: 네임드 궁극기 없음.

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
	var skill_cd: float  # 스킬 쿨타임(초)
	var skill_t := 0.0  # 스킬까지 남은 초
	var hold := 0.0  # 스킬이 준비된 채 아낀 시간
	var skill_mult: float
	var intel := 1  # 지능 1~10
	var band := 0  # 0 본능형, 1 전술형, 2 책략형
	var soul := true  # 혼 계약(부활함). 결사는 false
	var gone := false  # 결사가 쓰러져 이 판에서 빠짐
	var rooted := 0.0  # 가시 함정에 묶여 못 움직이는 남은 초
	var skill_hit_tick := -100000  # 이 유닛이 마지막으로 스킬에 맞은 틱(책략형 연계용)
	var alive := true
	var respawn := 0.0  # 부활까지 남은 초
	var deaths := 0
	var kills := 0
	var pip := 0  # 주사위 눈(적은 0)
	var fx := {}  # 눈 → 효과 배율(편성 족보까지 반영)

	## 스킬 충전 비율(0~1). 화면의 스킬 막대에 쓴다.
	func skill_ratio() -> float:
		return clampf(1.0 - skill_t / skill_cd, 0.0, 1.0)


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
var ally_wiped := false  # 결사가 모두 쓰러져 진 판
var installs: Array[Dictionary] = []  # 아군 설치물 {type, c, r, used(함정), count(제단)}
var altar_essence := 0  # 피의 제단에서 나온 정수
var _trap_seen := {}  # 함정마다 적이 밟을지 한 번만 정한다


## 이 층의 적 구성을 시드로 정한다. 배치 화면에서 미리 보여 주는 데도 쓴다.
static func roll_enemies(floor_seed: int, floor_no: int) -> Array[Dictionary]:
	var b: Dictionary = Data.balance()["battle"]
	var r: Dictionary = Data.balance()["run"]
	var roll := Rng.new(Rng.mix(floor_seed, 0xe7e))
	var types: Array = lesser_types()
	var eff := strength_floor(floor_no)
	var count := mini(int(r["enemyBase"]) + (eff - 1) / int(r["enemyEveryFloors"]), int(r["enemyMax"]))
	var scale: float = float(r["enemyStartScale"]) + float(r["enemyScalePerFloor"]) * (eff - 1)
	var cells: Array[Vector2i] = []
	for c in range(int(b["fieldW"]) - int(b["deployCols"]), int(b["fieldW"])):
		for row in int(b["fieldH"]):
			cells.append(Vector2i(c, row))
	var out: Array[Dictionary] = []
	for i in count:
		var cell: Vector2i = cells.pop_at(roll.int_below(cells.size()))
		var type: String = types[roll.int_below(types.size())]
		# 적 지능은 층마다 흔들리고 맵이 깊어질수록 오른다. 함정을 살지 이걸 보고 정한다.
		var spread := int(Data.balance()["ai"]["enemyIntelSpread"])
		var map_no := (floor_no - 1) / int(r["floorsPerMap"])
		var intel := clampi(int(Data.balance()["units"][type]["int"]) + roll.int_below(spread * 2 + 1) - spread + map_no, 1, 10)
		out.append({"type": type, "x": cell.x + 0.5, "y": cell.y + 0.5, "scale": scale, "intel": intel})
	return out


## 적 강도를 정하는 층. 새 맵의 처음 몇 층(완충 구간)은 앞 맵 중간 층 강도로 낮춘다.
static func strength_floor(floor_no: int) -> int:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var rt: Dictionary = Data.balance()["ritual"]
	var map_no := (floor_no - 1) / per
	var in_map := (floor_no - 1) % per + 1
	if map_no > 0 and in_map <= int(rt["bufferFloors"]):
		return (map_no - 1) * per + int(rt["bufferFromFloor"])
	return floor_no


## 하급 유닛 목록(적 구성과 층 보상에 쓴다).
static func lesser_types() -> Array:
	return types_of_tier(0)


static func types_of_tier(tier: int) -> Array:
	var out: Array = []
	for k: String in Data.balance()["units"]:
		if int(Data.balance()["units"][k]["tier"]) == tier:
			out.append(k)
	return out


func _init(battle_seed: int, allies: Array, enemies: Array, inst: Array = [], straight_len: int = 0) -> void:
	seed_value = battle_seed & Rng.MASK
	rng = Rng.new(seed_value)
	for i: Dictionary in inst:
		installs.append({"type": i["type"], "c": int(i["c"]), "r": int(i["r"]), "used": false, "count": 0})
	var pips: Array = []
	for u: Dictionary in allies:
		pips.append(int(u.get("pip", 0)))
	combo = Pips.combo(pips, straight_len)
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
	u.skill_cd = float(d["skill"]["cd"])
	u.skill_mult = d["skill"]["mult"]
	u.intel = int(src.get("intel", d["int"]))
	u.band = band_of(u.intel)
	if team == 0:
		u.soul = bool(src.get("soul", true))
		if not u.soul:
			u.atk *= 1.0 + float(Data.balance()["contract"]["pactAtk"])
		u.pip = int(src.get("pip", 0))
		u.fx = Pips.effects([[u.pip, int(src.get("boost", 0))], [int(src.get("pip2", 0)), int(src.get("boost2", 0))]], combo)
		u.hp = roundi(u.hp * (1.0 + _pip(u, 4, "hp")))
		u.max_hp = u.hp
		u.move *= 1.0 + _pip(u, 5, "move")
		if combo["kind"] == "straight":
			u.skill_cd *= 1.0 - float(Data.balance()["combos"]["straightCdCut"])
	u.skill_t = u.skill_cd * float(Data.balance()["ai"]["skillStartRatio"])
	units.append(u)


## 지능 → 구간(0 본능형, 1 전술형, 2 책략형).
static func band_of(intel: int) -> int:
	var top: Array = Data.balance()["ai"]["bandTop"]
	if intel <= int(top[0]):
		return 0
	return 1 if intel <= int(top[1]) else 2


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


## 사거리. 아군이 망루 칸에 서 있으면 늘어난다.
func _range(u: Unit) -> float:
	if u.team == 0:
		for i in installs:
			if i["type"] == "tower" and int(floorf(u.x)) == i["c"] and int(floorf(u.y)) == i["r"]:
				return u.attack_range + float(Data.balance()["installs"]["types"]["tower"]["rangeAdd"])
	return u.attack_range


## 적이 가시 함정 칸에 들어서면 지능에 따라 밟는다(판마다 한 번). 피해로는 죽지 않는다.
func _traps(u: Unit) -> void:
	if u.team != 1:
		return
	var d: Dictionary = Data.balance()["installs"]["types"]["spikes"]
	for k in installs.size():
		var i := installs[k]
		if i["type"] != "spikes" or i["used"] or int(floorf(u.x)) != i["c"] or int(floorf(u.y)) != i["r"]:
			continue
		var key := k * 1000 + u.id
		if _trap_seen.has(key):
			continue
		_trap_seen[key] = true
		if rng.next() >= float(d["stepChanceByBand"][u.band]):
			continue
		i["used"] = true
		u.rooted = float(d["rootSec"])
		var dmg := mini(int(d["dmg"]), u.hp - 1)
		u.hp -= dmg
		events.append({"type": "trap", "id": u.id, "dmg": dmg})


func _dist(a: Unit, b: Unit) -> float:
	return sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))


## 지능 구간에 따라 노릴 적을 고른다. 가장 가까운 적에서 조금 더 먼 곳까지만 본다(전장을 가로지르지 않게).
func _pick_target(u: Unit) -> Unit:
	var near := _nearest_enemy(u)
	if near == null or u.band == 0:
		return near
	var ai: Dictionary = Data.balance()["ai"]
	var reach := _dist(u, near) + float(ai["midFocusReach"] if u.band == 1 else ai["highFocusReach"])
	var best := near
	var best_key := INF
	for t in units:
		if not t.alive or t.team == u.team or _dist(u, t) > reach:
			continue
		var key := float(t.hp) / float(t.max_hp)
		# 책략형은 원거리부터 노리되, 사거리 안에 들어온 적만(뒷줄로 뛰어들지 않는다).
		if u.band == 2 and Data.balance()["units"][t.type]["role"] == "ranged" and _dist(u, t) <= _range(u) + float(ai["highDiveReach"]):
			key -= 1.0
		if key < best_key:
			best_key = key
			best = t
	return best


func _count_alive(team: int) -> int:
	var n := 0
	for t in units:
		if t.alive and t.team == team:
			n += 1
	return n


## 준비된 스킬을 지금 쓸까. 본능형은 바로, 전술형은 적이 모였을 때, 책략형은 아군 스킬에 맞춰. 너무 오래 아끼면 쓴다.
func _use_skill(u: Unit, t: Unit) -> bool:
	if u.skill_t > 0.0:
		return false
	var ai: Dictionary = Data.balance()["ai"]
	if u.band == 0 or u.hold >= float(ai["holdMaxSec"]):
		return true
	var n := 0
	for e in units:
		if e.alive and e.team != u.team and _dist(u, e) <= _range(u) + float(ai["midSkillReach"]):
			n += 1
	if n >= int(ai["midSkillEnemies"]):
		return true
	if u.band == 1:
		return false
	# 책략형: 아군 스킬에 맞은 적에게 이어 쓰거나, 스킬 한 방으로 끝낼 수 있을 때 쓴다.
	if tick - t.skill_hit_tick <= int(float(ai["comboWindowSec"]) * float(Data.balance()["battle"]["tickRate"])):
		return true
	return float(t.hp) <= u.atk * u.skill_mult


## 다가가지 않고 버틸지(죽음에 대한 태도). 전술형은 체력이 낮으면, 책략형은 수가 밀리면 물러난다.
func _hold_back(u: Unit) -> bool:
	if u.band == 1:
		return float(u.hp) <= float(u.max_hp) * float(Data.balance()["ai"]["retreatHp"])
	if u.band == 2:
		return _count_alive(1 - u.team) > _count_alive(u.team)
	return false


func _clamp_to_field(u: Unit) -> void:
	var b: Dictionary = Data.balance()["battle"]
	u.x = minf(float(b["fieldW"]) - 0.2, maxf(0.2, u.x))
	u.y = minf(float(b["fieldH"]) - 0.2, maxf(0.2, u.y))


func _kill(t: Unit, by: Unit) -> void:
	var b: Dictionary = Data.balance()["battle"]
	t.hp = 0
	t.alive = false
	t.deaths += 1
	t.gone = not t.soul
	if t.gone:  # 피의 제단 옆에서 쓰러진 결사는 정수가 된다
		var ad: Dictionary = Data.balance()["installs"]["types"]["altar"]
		for i in installs:
			if i["type"] == "altar" and i["count"] < int(ad["maxPerBattle"]) and Vector2(t.x, t.y).distance_to(Vector2(i["c"] + 0.5, i["r"] + 0.5)) <= float(ad["radius"]):
				i["count"] += 1
				altar_essence += int(ad["essencePer"])
				events.append({"type": "altar", "id": t.id})
				break
	t.respawn = float(b["respawnSec"]) + (float(b["enemyRespawnAddSec"]) * (t.deaths - 1) if t.team == 1 else 0.0) - _pip(t, 5, "respawnCut")
	by.kills += 1
	score[by.team] += 1
	events.append({"type": "death", "id": t.id, "by": by.id, "gone": t.gone})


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
		if u.alive or u.gone:
			continue
		u.respawn -= dt
		if u.respawn <= 0.0:
			u.alive = true
			u.hp = u.max_hp
			u.cd = 0.0
			u.skill_t = u.skill_cd * float(Data.balance()["ai"]["skillStartRatio"])
			u.hold = 0.0
			u.x = respawn_x(u.team)
			u.y = u.home_y
			events.append({"type": "respawn", "id": u.id})

	for u in units:
		if not u.alive:
			continue
		if u.cd > 0.0:
			u.cd -= dt
		if u.skill_t > 0.0:
			u.skill_t -= dt
		else:
			u.hold += dt
		if u.rooted > 0.0:
			u.rooted -= dt
		var t := _pick_target(u)
		if t == null:
			continue
		var dx := t.x - u.x
		var dy := t.y - u.y
		var dist := sqrt(dx * dx + dy * dy)
		var reach := _range(u)
		if dist > reach and u.rooted > 0.0:
			continue
		if dist > reach:
			if _hold_back(u):
				# 자기 진영 쪽으로 물러난다(배치 구역 끝까지).
				var home := respawn_x(u.team)
				var edge := float(Data.balance()["battle"]["deployCols"])
				var limit := edge if u.team == 0 else float(Data.balance()["battle"]["fieldW"]) - edge
				if (u.team == 0 and u.x > limit) or (u.team == 1 and u.x < limit):
					u.x += signf(home - u.x) * u.move * dt
					_clamp_to_field(u)
				continue
			var step_len := minf(u.move * dt, dist - reach * 0.95)
			u.x += dx / dist * step_len
			u.y += dy / dist * step_len
			_clamp_to_field(u)
			_traps(u)
		elif u.cd <= 0.0:
			var skill := _use_skill(u, t)
			var hits := 1
			if not skill and u.fx.has(2) and rng.next() < _pip(u, 2, "chance"):
				hits = 2
			if skill:
				u.skill_t = u.skill_cd
				u.hold = 0.0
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
				if skill:
					t.skill_hit_tick = tick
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
	var allies_left := false
	for u in units:
		if u.alive and u.team == 1:
			enemies_left = true
		if u.team == 0 and not u.gone:
			allies_left = true
	var limit := time_limit_ticks()
	if not enemies_left:
		result = "win"
		wipe = true
	elif not allies_left:
		result = "lose"
		ally_wiped = true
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
