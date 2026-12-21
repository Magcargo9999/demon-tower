extends RefCounted
## 수치·문구·게임 정보를 data/*.json에서 읽는다. 수치는 balance.json, 문구는 strings.json 한 곳에만 둔다.

static var _cache: Dictionary = {}


static func _load(file: String) -> Dictionary:
	if not _cache.has(file):
		var path := "res://data/%s.json" % file
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			push_error("JSON을 읽지 못함: " + path)
			parsed = {}
		_cache[file] = parsed
	return _cache[file]


static func meta() -> Dictionary:
	return _load("meta")


static func balance() -> Dictionary:
	var first := not _cache.has("balance")
	var b := _load("balance")
	if first:
		_grade_atk(b)
	return b


## 유닛 공격력은 데이터에 등급(1~6, 왕급 7, 구조물 0)으로 적는다. 읽을 때 실제 한 대 세기(battle.atkTable)로 바꾸고
## 등급은 grade에 남긴다. 화면은 grade를 보여 준다.
static func _grade_atk(b: Dictionary) -> void:
	if not b.has("units") or not b.get("battle", {}).has("atkTable"):
		return
	var table: Array = b["battle"]["atkTable"]
	for k: String in b["units"]:
		var u: Dictionary = b["units"][k]
		if u.has("grade"):
			continue
		var g := clampi(int(u.get("atk", 0)), 0, table.size() - 1)
		u["grade"] = g
		u["atk"] = float(table[g])


## 공격력 등급(화면 표시용). 모르는 키는 0.
static func grade(type: String) -> int:
	return int(balance()["units"].get(type, {}).get("grade", 0))


static func strings() -> Dictionary:
	return _load("strings")


## 화면 문구는 전부 키로 꺼낸다. 대사 시트의 "키" 칸과 같은 값이다.
static func t(key: String, vars: Dictionary = {}) -> String:
	var all := strings()
	if not all.has(key):
		push_error("문구 키 없음: " + key)
		return key
	var s: String = all[key]
	for k: String in vars:
		s = s.replace("{" + k + "}", str(vars[k]))
	return s


static func roman(n: int) -> String:
	var out := ""
	for pair: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= pair[0]:
			out += pair[1]
			n -= pair[0]
	return out
