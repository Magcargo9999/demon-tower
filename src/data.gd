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
	return _load("balance")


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
