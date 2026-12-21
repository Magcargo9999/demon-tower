extends RefCounted
## 런 안의 카드: 층 전리품(승리 때 3장 중 1)과 하우스 팩(상점 대신, 맵마다 다른 시리즈). 화면을 모르는 순수 로직.
## 팩 = 카드 여러 장(하우스 팩 3장 중 첫 장은 ♠ 기물, 시작 공통팩 5장은 칸마다 종류가 정해져 있음).
## 카드 = {suit: spade|club|diamond|heart, kind: unit|install|gear|item|perk, id, rarity: 0 일반 / 1 희귀 / 2 에픽, pip(유닛만)}
## 무늬: ♠ 기물, ♣ 함정·설치물, ♦ 장비·소모품, ♥ 퍽.

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")
const Gear := preload("res://src/logic/gear.gd")
const Battle := preload("res://src/logic/battle.gd")

const SUIT := {"unit": "spade", "install": "club", "gear": "diamond", "item": "diamond", "perk": "heart"}


static func pk() -> Dictionary:
	return Data.balance()["packs"]


## 시리즈 하나(balance packs.series[i]). 맵 번호가 넘치면 마지막 시리즈.
static func series(i: int) -> Dictionary:
	var all: Array = pk()["series"]
	return all[clampi(i, 0, all.size() - 1)]


## 이 층이 속한 맵의 시리즈 번호(0부터).
static func series_of_floor(floor_no: int) -> int:
	return clampi((floor_no - 1) / int(Data.balance()["run"]["floorsPerMap"]), 0, (pk()["series"] as Array).size() - 1)


## 시리즈에 들어 있는 기물(tier 0 하급, 1 중급+변이). 시리즈가 비어 있으면 전체.
static func series_units(ser: Dictionary, tier: int) -> Array:
	var lines: Array = ser.get("lines", [])
	var pool: Array = Battle.types_of_tier(tier) + (mutation_types() if tier == 1 else [])
	if lines.is_empty():
		return pool
	var out: Array = pool.filter(func(t: String) -> bool: return lines.has(str(Data.balance()["units"][t].get("line", ""))))
	return out if not out.is_empty() else pool


static func card(kind: String, id: String, rarity: int, pip: int = 0) -> Dictionary:
	return {"suit": SUIT[kind], "kind": kind, "id": id, "rarity": rarity, "pip": pip}


## 카드 키가 무엇인지(유닛·설치물·장비·소모품·퍽) 알아낸다. 모르면 "".
static func kind_of(id: String) -> String:
	if Data.balance()["units"].has(id):
		return "unit"
	if Data.balance()["installs"]["types"].has(id):
		return "install"
	if Gear.is_material(id) or Gear.is_item(id):
		return "gear"
	if Gear.is_consumable(id):
		return "item"
	if Data.balance()["perks"]["types"].has(id):
		return "perk"
	return ""


## 마도서 금박 카드(런 키). 런이 시작할 때 Run._apply_setup이 채운다. 뽑기 무게 GILD배.
static var gilded: Array = []
const GILD := 1.5

## 짝 보정(보이지 않는 착한 속임수, 엑스컴식): 한 마리만 가진 유닛은 팩에서 PAIR배 잘 나온다.
## Run.open_pack이 팩을 까기 직전에 채우고 다 깐 뒤 비운다. 승급("짝이 맞았다") 순간을 늘리려는 것.
static var pairs: Array = []


static func _pick(roll: Rng, pool: Array, banned: Array) -> String:
	var ok: Array = []
	for x in pool:
		if not banned.has(str(x)):
			ok.append(x)
	if ok.is_empty():
		ok = pool
	if ok.is_empty():
		return ""
	if gilded.is_empty() and pairs.is_empty():
		return str(ok[roll.int_below(ok.size())])
	var w := {}
	for x in ok:
		w[str(x)] = (GILD if gilded.has(str(x)) else 1.0) * (pair_weight() if pairs.has(str(x)) else 1.0)
	return _weighted(roll, w)


static func pair_weight() -> float:
	return float(pk().get("pairWeight", 1.0))


static func _weighted(roll: Rng, w: Dictionary) -> String:
	var total := 0.0
	for k in w:
		total += float(w[k])
	var x := roll.next() * total
	for k in w:
		x -= float(w[k])
		if x < 0.0:
			return str(k)
	return str(w.keys()[-1])


static func _rarity(roll: Rng, odds: Array) -> int:
	var x := roll.next()
	for i in odds.size():
		x -= float(odds[i])
		if x < 0.0:
			return i
	return 0


static func mutation_types() -> Array:
	var out: Array = []
	for k: String in Data.balance()["units"]:
		if Data.balance()["units"][k].get("mutation", false):
			out.append(k)
	return out


static func epic_types() -> Array:
	var out: Array = []
	for k: String in Data.balance()["units"]:
		if Data.balance()["units"][k].get("epic", false):
			out.append(k)
	return out


static func perk_pool(rarity: int) -> Array:
	var out: Array = []
	for id: String in Data.balance()["perks"]["pool"]:
		var cost := int(Data.balance()["perks"]["types"][id]["cost"])
		if (rarity >= 2) == (cost > 25):
			out.append(id)
	return out


static func consumable_pool(rarity: int) -> Array:
	var out: Array = []
	var c: Dictionary = Gear.data()["consumables"]
	for id: String in c:
		if int(c[id].get("rarity", 0)) == rarity:
			out.append(id)
	return out


static func _unit_card(roll: Rng, rarity: int, banned: Array, ser: Dictionary = {}) -> Dictionary:
	if rarity >= 2:
		var ep := _open(ser.get("epics", []), banned)
		if ep.is_empty():
			ep = _open(epic_types(), banned)
		if ep.is_empty():  # 마도서에 해금된 에픽이 하나도 없으면 중급 유닛으로 대신한다(잠긴 카드는 새지 않는다)
			return _unit_card(roll, 1, banned, ser)
		var e := _pick(roll, ep, banned)
		return card("unit", e, 2, int(Data.balance()["units"][e].get("pip", 0)))
	var t := mini(rarity, 1)
	var pool := _open(series_units(ser, t), banned)
	if pool.is_empty():  # 이 시리즈 계통이 전부 잠겼으면 해금된 다른 계통에서
		pool = _open(series_units({}, t), banned)
	if pool.is_empty():
		pool = series_units({}, t)
	return card("unit", _pick(roll, pool, banned), rarity, 1 + roll.int_below(6))


## 금지·미해금(banned)을 뺀 후보.
static func _open(pool: Array, banned: Array) -> Array:
	return pool.filter(func(x) -> bool: return not banned.has(str(x)))


static func _install_card(roll: Rng, rarity: int, banned: Array, ser: Dictionary = {}) -> Dictionary:
	var pools: Array = ser.get("installs", pk()["installs"])
	return card("install", _pick(roll, pools[mini(rarity, pools.size() - 1)], banned), mini(rarity, 1))


## ♦: 재료·소모품·완성 장비. w = {material, consumable, item}
static func _diamond_card(roll: Rng, rarity: int, w: Dictionary, banned: Array, ser: Dictionary = {}) -> Dictionary:
	var k := _weighted(roll, w)
	if k == "material":
		var mats: Array = ser.get("mats", [])
		return card("gear", _pick(roll, mats if not mats.is_empty() else Gear.data()["materials"].keys(), banned), 0)
	if k == "item":
		return card("gear", _pick(roll, Gear.data()["items"].keys(), banned), 1)
	var r := mini(rarity, 1)
	var pool := consumable_pool(r)
	return card("item", _pick(roll, pool, banned), r)


static func _perk_card(roll: Rng, rarity: int, owned: Array, banned: Array) -> Dictionary:
	var r := 2 if rarity >= 2 else 1
	var pool: Array = []
	for id in perk_pool(r):
		if not owned.has(id):
			pool.append(id)
	if pool.is_empty():
		pool = perk_pool(r)
	return card("perk", _pick(roll, pool, banned), r)


## 카드팩 한 장. rarity를 미리 정해 넘긴다(천장·황금 칩 보장은 부르는 쪽이 정함).
## kind = "" 이면 종류도 굴린다(unit/install/diamond/material/consumable/perk 고정 가능). 에픽은 언제나 에픽 기물이다.
static func pack_card(roll: Rng, rarity: int, owned_perks: Array, banned: Array, ser: Dictionary = {}, kind: String = "") -> Dictionary:
	if rarity >= 2:
		return _unit_card(roll, 2, banned, ser)
	var k := kind if kind != "" else _weighted(roll, pk()["kinds"])
	match k:
		"unit":
			return _unit_card(roll, rarity, banned, ser)
		"install":
			return _install_card(roll, rarity, banned, ser)
		"perk":
			return _perk_card(roll, rarity, owned_perks, banned)
		"material":
			return _diamond_card(roll, rarity, {"material": 1.0}, banned, ser)
		"consumable":
			return _diamond_card(roll, rarity, {"consumable": 1.0}, banned, ser)
	return _diamond_card(roll, rarity, {"material": 0.5, "consumable": 0.5} if rarity == 0 else {"consumable": 0.5, "item": 0.5}, banned, ser)


## 층 전리품 n장(유닛 없음, 에픽 없음). 같은 키는 한 번만.
static func loot(roll: Rng, n: int, owned_perks: Array, banned: Array, ser: Dictionary = {}) -> Array:
	var lt: Dictionary = Gear.data()["loot"]
	var out: Array = []
	var seen := {}
	var guard := 0
	while out.size() < n and guard < 40:
		guard += 1
		var rarity := _rarity(roll, pk()["lootRarity"])
		var c: Dictionary
		match _weighted(roll, lt["suits"]):
			"club":
				c = _install_card(roll, rarity, banned, ser)
			"heart":
				c = _perk_card(roll, rarity, owned_perks, banned)
			_:
				c = _diamond_card(roll, rarity, lt["diamond"], banned, ser)
		if c["id"] == "" or seen.has(c["id"]):
			continue
		seen[c["id"]] = true
		out.append(c)
	return out
