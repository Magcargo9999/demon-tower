extends RefCounted
## 손으로 짠 층(층 편집기, 영상 기술 14: "말로 시키지 말고 전용 편집기로 직접 찍는다").
## data/floors.json(저장소에 넣는 것) 위에 user://floors.json(편집기가 이 컴퓨터에 저장한 것)을 덮어 쓴다.
## 층 하나 = {"enemies": [{"type", "c", "r"}], "terrain": [{"k", "c", "r"}]}. 둘 중 있는 것만 바꾼다.
## 적 능력치(배율·지능·체력 보정)는 그 층에서 원래 뽑힌 적을 본으로 쓰고 종류와 자리만 바꾼다.
## 그래서 전투 규칙이 바뀌어도(적 필드가 늘어도) 손으로 짠 층이 깨지지 않는다.

const Data := preload("res://src/data.gd")

const RES_PATH := "res://data/floors.json"
const USER_PATH := "user://floors.json"
## 편집기에서 찍을 수 있는 지형(칸 하나에 k·c·r만 있는 것).
const PAINTABLE := ["cover", "high", "spikes", "pool", "dark", "crumble"]

static var _cache: Dictionary = {}
static var _loaded := false
static var use_user := true  # 검증·봇은 false(이 컴퓨터의 편집본에 흔들리지 않게)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var v: Variant = JSON.parse_string(txt)
	return v if v is Dictionary else {}


## 층 번호(문자열 키) → 손으로 짠 층.
static func all() -> Dictionary:
	if not _loaded:
		_cache = _read(RES_PATH)
		_cache.erase("_note")
		if use_user:
			var mine := _read(USER_PATH)
			for k: String in mine:
				_cache[k] = mine[k]
		_loaded = true
	return _cache


static func reload() -> void:
	_loaded = false


static func of(floor_no: int) -> Dictionary:
	return all().get(str(floor_no), {})


## 지형을 손으로 짠 것으로 바꾼다(없으면 그대로).
static func terrain(floor_no: int, rolled: Array) -> Array:
	var f := of(floor_no)
	if not f.has("terrain"):
		return rolled
	var out: Array = []
	for t: Dictionary in f["terrain"]:  # 바람·엘리베이터처럼 칸 말고 다른 값이 있는 지형도 그대로
		var d: Dictionary = t.duplicate(true)
		for key: String in ["c", "r"]:
			if d.has(key):
				d[key] = int(d[key])
		out.append(d)
	return out


## 적을 손으로 짠 것으로 바꾼다. 본 = 원래 뽑힌 적(보스·벨·중간 보스처럼 특별한 적은 그대로 둔다).
static func enemies(floor_no: int, rolled: Array[Dictionary]) -> Array[Dictionary]:
	var f := of(floor_no)
	if not f.has("enemies") or rolled.is_empty():
		return rolled
	var base := base_of(rolled)
	var out: Array[Dictionary] = []
	for e: Dictionary in rolled:
		if _special(e):
			out.append(e)
	for p: Dictionary in f["enemies"]:
		if Data.balance()["units"].has(str(p["type"])):
			out.append(make(str(p["type"]), int(p["c"]), int(p["r"]), base))
	return out


## 본: 그 층에서 뽑힌 첫 일반 적(배율·체력 보정). 없으면 첫 적의 배율만.
static func base_of(rolled: Array) -> Dictionary:
	var units: Dictionary = Data.balance()["units"]
	for e: Dictionary in rolled:
		if not _special(e) and not units[str(e["type"])].get("hazard", false):
			return e
	return {"scale": float(rolled[0].get("scale", 1.0)) if not rolled.is_empty() else 1.0}


## 적 하나 만들기: 본의 능력치 + 이 종류의 기본 지능. 하우스 함정은 배율 없이. 정예 표시는 뺀다.
static func make(t: String, c: int, r: int, base: Dictionary) -> Dictionary:
	var d: Dictionary = Data.balance()["units"][t]
	var e: Dictionary
	if d.get("hazard", false):
		e = {"scale": 1.0, "intel": 1}
	else:
		e = base.duplicate(true)
		e.erase("elite")
		e.erase("boss")
		e.erase("mid")
		# 지능 = 이 종류 기본 + 본이 받은 흔들림·맵 깊이 보정
		var shift := int(base.get("intel", 0)) - int(Data.balance()["units"][str(base["type"])].get("int", 0)) if base.has("type") else 0
		e["intel"] = clampi(int(d.get("int", 3)) + shift, 1, 10)
	e["type"] = t
	e["x"] = c + 0.5
	e["y"] = r + 0.5
	return e


## 보스·벨·중간 보스처럼 편집기가 건드리지 않는 적.
static func _special(e: Dictionary) -> bool:
	return int(e.get("boss", 0)) > 0 or str(e.get("type", "")) == "bell" or bool(e.get("mid", false))


## 편집기 팔레트: 일반 적(하급) + 하우스 함정.
static func palette() -> Array:
	var out: Array = []
	var units: Dictionary = Data.balance()["units"]
	for k: String in units:
		var d: Dictionary = units[k]
		if d.get("hazard", false):
			out.append(k)
		elif int(d["tier"]) == 0 and not (d.get("minion", false) or d.get("named", false) or d.get("boss", false) or d.get("epic", false) or d.get("mutation", false)):
			out.append(k)
	return out


## 편집기 저장: 이 층을 user://floors.json에 쓴다. 비면 지운다.
static func save_floor(floor_no: int, data: Dictionary) -> String:
	var mine := _read(USER_PATH)
	if data.is_empty():
		mine.erase(str(floor_no))
	else:
		mine[str(floor_no)] = data
	var f := FileAccess.open(USER_PATH, FileAccess.WRITE)
	if f == null:
		return ""
	var txt := JSON.stringify(mine, "  ", true)
	f.store_string(txt)
	f.close()
	reload()
	return txt


## 이 컴퓨터에 저장한 편집본 전체(복사해서 data/floors.json에 붙이면 모두의 게임이 된다).
static func user_text() -> String:
	return JSON.stringify(_read(USER_PATH), "  ", true)
