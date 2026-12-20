extends RefCounted
## 그림 창구: 유닛 원화, 노멀맵, 픽셀 FX 시트, 배경을 여기서만 꺼낸다.
## 연결표는 data/art.json(손으로 고침), 크기·눈 위치는 data/art_sizes.json(tools/process_art.py가 씀),
## FX 프레임 정보는 data/fx.json(tools/make_fx.py가 씀).

const DIR := "res://assets/processed/"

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
	if not entry.is_empty():
		var size: Dictionary = _read("art_sizes").get(entry["tex"], {})
		entry["w"] = float(size.get("w", 100))
		entry["th"] = float(size.get("h", 100))
		entry["footX"] = float(size.get("footX", 50))
		entry["pad"] = float(size.get("pad", 0))
		entry["eyes"] = size.get("eyes", [])
	_info[kind] = entry
	return entry


static func has(kind: String) -> bool:
	return not info(kind).is_empty()


static func unit_tex(kind: String) -> Texture2D:
	return tex("units/" + str(info(kind)["tex"]))


static func unit_normal(kind: String) -> Texture2D:
	return tex("units/" + str(info(kind)["tex"]) + "_n")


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
static func draw_portrait(ci: CanvasItem, kind: String, rect: Rect2, flip_h: bool = false, modulate: Color = Color.WHITE) -> void:
	if not has(kind):
		return
	var t := unit_tex(kind)
	var s := t.get_size()
	var k := minf(rect.size.x / s.x, rect.size.y / s.y)
	var size := s * k
	var at := rect.position + (rect.size - size) / 2.0
	var face_left: bool = info(kind).get("face", "right") == "left"
	if flip_h != face_left:
		ci.draw_texture_rect(t, Rect2(at, Vector2(-size.x, size.y)), false, modulate)
	else:
		ci.draw_texture_rect(t, Rect2(at, size), false, modulate)
