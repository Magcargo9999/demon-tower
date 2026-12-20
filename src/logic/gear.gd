extends RefCounted
## ♦ 장비(설계 명세 5절). 화면을 모르는 순수 로직.
## 재료 "m1"~"m6"(주사위 눈 1~6), 같은 유닛에 재료 둘이 붙으면 완성 "cAB"(A ≤ B). 유닛당 3칸.
## 유닛 사전의 "gear" 배열에 이 키들을 담는다.

const Data := preload("res://src/data.gd")


static func data() -> Dictionary:
	return Data._load("gear")


static func is_material(id: String) -> bool:
	return data()["materials"].has(id)


static func is_item(id: String) -> bool:
	return data()["items"].has(id)


static func is_consumable(id: String) -> bool:
	return data()["consumables"].has(id)


static func pip_of(id: String) -> int:
	return int(data()["materials"][id]["pip"]) if is_material(id) else 0


## 재료 둘의 완성 장비 키.
static func combine(a: String, b: String) -> String:
	var p := pip_of(a)
	var q := pip_of(b)
	return "c%d%d" % [mini(p, q), maxi(p, q)]


## 장비 하나를 유닛 장비 칸에 붙였을 때의 결과 배열. 재료가 이미 있으면 첫 재료와 합쳐 완성한다.
## 칸이 꽉 찼고 합칠 재료도 없으면 빈 배열(못 붙임).
static func attach(gear: Array, id: String) -> Array:
	var out := gear.duplicate()
	if is_material(id):
		for i in out.size():
			if is_material(str(out[i])):
				out[i] = combine(str(out[i]), id)
				return out
	if out.size() >= int(data()["slots"]):
		return []
	out.append(id)
	return out


## 유닛을 녹이거나 바칠 때 돌려받는 것: 장비 그대로.
static func refund(gear: Array) -> Array:
	return gear.duplicate()


## 계승 의식에서 남겨지는 유닛의 장비는 재료로 풀린다(완성 장비는 재료 둘).
static func unpack(gear: Array) -> Array:
	var out: Array = []
	for g in gear:
		var id := str(g)
		if is_item(id):
			out.append("m" + id.substr(1, 1))
			out.append("m" + id.substr(2, 1))
		elif is_material(id):
			out.append(id)
	return out


## 장비 효과 합계. 재료는 유닛 낙인 눈과 같으면 eyeMatch배. 완성 장비 효과는 키별로 더한다.
static func stats(gear: Array, pip: int) -> Dictionary:
	var d := data()
	var s := {}
	for g in gear:
		var id := str(g)
		var e: Dictionary = {}
		var k := 1.0
		if is_material(id):
			e = d["materials"][id]
			if int(e["pip"]) == pip and pip > 0:
				k = float(d["eyeMatch"])
		elif is_item(id):
			e = d["items"][id]
		for key: String in e:
			if key == "pip":
				continue
			var v: Variant = e[key]
			if v is bool:
				s[key] = bool(v) or bool(s.get(key, false))
			else:
				s[key] = float(s.get(key, 0.0)) + float(v) * k
	return s
