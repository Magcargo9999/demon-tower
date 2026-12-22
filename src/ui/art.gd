extends RefCounted
## 그림 창구: 유닛 원화, 노멀맵, 픽셀 FX 시트, 배경을 여기서만 꺼낸다.
## 연결표는 data/art.json(손으로 고침), 크기·눈 위치는 data/art_sizes.json(tools/process_art.py가 씀),
## FX 프레임 정보는 data/fx.json(tools/make_fx.py가 씀).

const Data := preload("res://src/data.gd")
const DIR := "res://assets/processed/"
const SHARPEN := 0.35   # 전장 크기로 줄인 원화 기본 또렷함(art.json 유닛별 "sharpen"이 먼저)

static var _json: Dictionary = {}
static var _tex: Dictionary = {}
static var _info: Dictionary = {}


static func _read(file: String) -> Dictionary:
	if not _json.has(file):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		if not parsed is Dictionary:
			push_error("JSON을 읽지 못함: " + file)
			parsed = {}
		_json[file] = parsed
	return _json[file]


static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(DIR + path + ".png") as Texture2D
	return _tex[path]


## 유닛(또는 구경꾼) 한 종류의 그림 정보. 없는 종류면 빈 사전.
static func info(kind: String) -> Dictionary:
	if _info.has(kind):
		return _info[kind]
	var art := _read("art")
	var entry: Dictionary = {}
	for group: String in ["units", "decor"]:
		if (art.get(group, {}) as Dictionary).has(kind):
			entry = (art[group][kind] as Dictionary).duplicate()
	if entry.is_empty():  # 그림이 아직 없는 유닛(72악마·뼈 잡몹)은 balance의 art로 다른 유닛 그림을 빌린다
		var units: Dictionary = Data.balance()["units"]
		if units.has(kind) and units[kind].has("art") and str(units[kind]["art"]) != kind:
			entry = info(str(units[kind]["art"])).duplicate()
			if entry.has("body"):  # 키는 빌린 그림이 아니라 이 유닛의 단계로
				entry["h"] = height_of(kind, str(units[kind].get("body", entry["body"])))
			_info[kind] = entry
			return entry
	if not entry.is_empty():
		var size: Dictionary = _read("art_sizes").get(entry["tex"], {})
		entry["w"] = float(size.get("w", 100))
		entry["th"] = float(size.get("h", 100))
		entry["footX"] = float(size.get("footX", 50))
		entry["pad"] = float(size.get("pad", 0))
		entry["eyes"] = size.get("eyes", [])
		var bu: Dictionary = Data.balance()["units"].get(kind, {})
		if entry.has("body") or bu.has("body"):  # 체형은 balance 값이 먼저
			entry["body"] = str(bu.get("body", entry.get("body", "normal")))
			entry["h"] = height_of(kind, str(entry["body"]))
	_info[kind] = entry
	return entry


## 전장 키(px): 진화 단계 기본 키 × 체형 배율을 그 단계의 최소~최대 안으로(data/art.json _size).
static func height_of(kind: String, body: String) -> float:
	var rule: Dictionary = _read("art")["_size"]
	var units: Dictionary = Data.balance()["units"]
	var tier := int(units[kind]["tier"]) if units.has(kind) else int(info_tier(kind))
	tier = clampi(tier, 0, (rule["tierH"] as Array).size() - 1)
	var h := float(rule["tierH"][tier]) * float((rule["body"] as Dictionary).get(body, 1.0))
	return roundf(clampf(h, float(rule["tierMin"][tier]), float(rule["tierMax"][tier])))


## balance에 아직 없는 유닛(변이·에픽 그림만 먼저 들어온 것)은 art.json의 tier로 크기를 정한다.
static func info_tier(kind: String) -> int:
	var u: Dictionary = (_read("art").get("units", {}) as Dictionary).get(kind, {})
	return int(u.get("tier", 0))


static func has(kind: String) -> bool:
	return not info(kind).is_empty()


## 적 유닛은 폴리곤 덩어리 그림(tools/make_poly.py)을 쓴다. 그림이 없으면 원화로 대신한다.
static func _name(kind: String, poly: bool) -> String:
	var base := "units/" + str(info(kind)["tex"])
	if poly and ResourceLoader.exists(DIR + base + "_poly.png"):
		return base + "_poly"
	return base


static func unit_tex(kind: String, poly: bool = false) -> Texture2D:
	return tex(_name(kind, poly))


static func unit_normal(kind: String, poly: bool = false) -> Texture2D:
	return tex(_name(kind, poly) + "_n")


static func fx(name: String) -> Dictionary:
	var all := _read("fx")
	if not all.has(name):
		push_error("FX 없음: " + name)
		return {}
	var f: Dictionary = (all[name] as Dictionary).duplicate()
	f["tex"] = tex("fx/" + name)
	return f


static func arena_meta() -> Dictionary:
	return _read("arena")


## 카드·표식에 쓰는 작은 초상: rect 안에 비율을 지켜 그린다.
## 아직 못 써 본 유닛: 원화 모양만 먹빛으로, 가장자리에 흐린 금빛 테.
## rim = 테 밝기(0이면 테 없이 새까맣게만).
static func draw_silhouette(ci: CanvasItem, kind: String, rect: Rect2, flip_h: bool = false, poly: bool = false, rim: float = 0.32) -> void:
	if rim > 0.0:
		for o: Vector2 in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5)]:
			draw_portrait(ci, kind, Rect2(rect.position + o, rect.size), flip_h, Color(0.86, 0.66, 0.32, rim), poly)
	draw_portrait(ci, kind, rect, flip_h, Color.BLACK, poly)


static func draw_portrait(ci: CanvasItem, kind: String, rect: Rect2, flip_h: bool = false, modulate: Color = Color.WHITE, poly: bool = false) -> void:
	if not has(kind):
		return
	var t := unit_tex(kind, poly)
	var s := t.get_size()
	var k := minf(rect.size.x / s.x, rect.size.y / s.y)
	var size := s * k
	var at := rect.position + (rect.size - size) / 2.0
	var face_left: bool = info(kind).get("face", "right") == "left"
	if flip_h != face_left:
		ci.draw_texture_rect(t, Rect2(at, Vector2(-size.x, size.y)), false, modulate)
	else:
		ci.draw_texture_rect(t, Rect2(at, size), false, modulate)
