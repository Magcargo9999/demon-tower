extends SceneTree
## 영상에서 뽑은 기술 네 가지 검사(2026-12-21). 화면 없이 돈다.
## 사용법: godot --headless --path . --script res://test/tech.gd
## 합격 기준(만들기 전에 적어 둔 것):
##  14-1. 손으로 짠 층이 없으면 적·지형이 원래 뽑힌 것과 똑같다(시드 재현 안 깨짐)
##  14-2. 손으로 짠 층이 있으면 그 종류·자리 그대로 나오고, 능력치는 그 층 원래 적을 본으로 쓴다(정예 표시만 뺌)
##  14-3. 보스 층에서 손으로 짜도 보스·벨은 그대로 남는다
##  14-4. 손으로 짠 층으로 전투가 끝까지 돈다(승리든 패배든)
##  14-5. 저장 → 다시 읽기 → 같은 층(편집기 저장 형식이 읽기 형식과 맞음)

const Run := preload("res://src/logic/run.gd")
const Battle := preload("res://src/logic/battle.gd")
const Levels := preload("res://src/logic/levels.gd")
const Data := preload("res://src/data.gd")

var _failed := 0


func _initialize() -> void:
	Levels.use_user = false
	_check("14-1 편집본 없으면 원래 층 그대로", _same_without)
	_check("14-2 손으로 짠 적·지형이 그대로 나온다", _hand_floor)
	_check("14-3 보스 층: 보스·벨은 남는다", _boss_floor)
	_check("14-4 손으로 짠 층으로 전투가 끝난다", _battle_runs)
	_check("14-5 저장 형식 = 읽기 형식", _round_trip)
	Levels._cache = {}
	Levels.reload()
	print("전부 통과" if _failed == 0 else "실패 %d개" % _failed)
	quit(0 if _failed == 0 else 1)


func _check(title: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err == "" or err.begins_with("("):
		print("통과  %s %s" % [title, err])
	else:
		_failed += 1
		print("실패  %s\n      %s" % [title, err])


## 손으로 짠 층을 메모리에 바로 넣는다(파일 안 씀).
func _set_floors(d: Dictionary) -> void:
	Levels.reload()
	Levels.all()
	Levels._cache = d


func _same_without() -> String:
	_set_floors({})
	for s in 30:
		var run := Run.new(500 + s)
		var want := Battle.roll_enemies(run._floor_seed(), run.floor_no)
		if JSON.stringify(run.enemies) != JSON.stringify(want):
			return "시드 %d: 적이 달라짐" % (500 + s)
		if JSON.stringify(run.terrain) != JSON.stringify(Battle.terrain_of(run._floor_seed(), run.floor_no)):
			return "시드 %d: 지형이 달라짐" % (500 + s)
	return "(30시드)"


func _hand_floor() -> String:
	var run := Run.new(77)
	run.floor_no = 3
	_set_floors({})
	run._roll_floor()
	var base: Dictionary = run.enemies[0]
	var fw := run.field_w()
	var hand := {"enemies": [{"type": "piper", "c": fw - 1, "r": 0}, {"type": "furling", "c": fw - 2, "r": 1}, {"type": "chipmine", "c": fw - 1, "r": 2}],
		"terrain": [{"k": "cover", "c": 3, "r": 3}, {"k": "spikes", "c": fw - 3, "r": 0}]}
	_set_floors({"3": hand})
	run._roll_floor()
	if run.enemies.size() != 3:
		return "적 수 %d (3이어야)" % run.enemies.size()
	var e: Dictionary = run.enemies[0]
	if e["type"] != "piper" or e["x"] != fw - 0.5 or e["y"] != 0.5:
		return "첫 적 자리·종류 틀림: %s" % e
	if absf(float(e["scale"]) - float(base["scale"])) > 0.0001 or absf(float(e.get("hpMul", 1.0)) - float(base.get("hpMul", 1.0))) > 0.0001 or e.has("elite"):
		return "본 능력치를 안 씀: %s / 본 %s" % [e, base]
	if run.enemies[2].get("hpMul", null) != null:
		return "하우스 함정에 배율이 붙음"
	if run.terrain.size() != 2 or run.terrain[0]["k"] != "cover":
		return "지형 틀림: %s" % [run.terrain]
	return ""


func _boss_floor() -> String:
	var run := Run.new(9)
	run.floor_no = 10
	_set_floors({})
	run._roll_floor()
	var bosses := 0
	var bells := 0
	for e: Dictionary in run.enemies:
		bosses += 1 if int(e.get("boss", 0)) > 0 else 0
		bells += 1 if e["type"] == "bell" else 0
	_set_floors({"10": {"enemies": [{"type": "goblin", "c": run.field_w() - 1, "r": 0}]}})
	run._roll_floor()
	var b2 := 0
	var bl2 := 0
	for e: Dictionary in run.enemies:
		b2 += 1 if int(e.get("boss", 0)) > 0 else 0
		bl2 += 1 if e["type"] == "bell" else 0
	if bosses != 1 or b2 != 1 or bl2 != bells:
		return "보스 %d→%d, 벨 %d→%d" % [bosses, b2, bells, bl2]
	if run.enemies.size() != 1 + bells + 1:
		return "적 수 %d" % run.enemies.size()
	# 맵 5층 중간 보스도 남는다
	run.floor_no = 5
	_set_floors({})
	run._roll_floor()
	var mids := run.enemies.filter(func(e: Dictionary) -> bool: return e.has("mid")).size()
	_set_floors({"5": {"enemies": [{"type": "goblin", "c": run.field_w() - 1, "r": 0}]}})
	run._roll_floor()
	var mids2 := run.enemies.filter(func(e: Dictionary) -> bool: return e.has("mid")).size()
	if mids != mids2 or run.enemies.size() != mids + 1:
		return "중간 보스 %d→%d, 적 %d" % [mids, mids2, run.enemies.size()]
	return "(벨 %d, 중간 보스 %d)" % [bells, mids]


func _battle_runs() -> String:
	var run := Run.new(31)
	while not run.pending_packs.is_empty():  # 시작 공통팩: 유닛이 여기서 들어온다
		run.open_pending()
	var fw := run.field_w()
	_set_floors({"1": {"enemies": [{"type": "skeleton", "c": fw - 1, "r": 1}, {"type": "skeleton", "c": fw - 1, "r": 4}], "terrain": [{"k": "high", "c": fw - 2, "r": 2}]}})
	run._roll_floor()
	if not run.start_battle():
		return "전투 시작 못 함"
	var n := 0
	while run.phase == "battle" and n < 20000:
		run.tick()
		n += 1
	if run.phase == "battle":
		return "전투가 안 끝남"
	return "(%s, %d틱)" % [run.phase, n]


func _round_trip() -> String:
	var keep_user := Levels.use_user
	var path := ProjectSettings.globalize_path(Levels.USER_PATH)
	var had := FileAccess.file_exists(Levels.USER_PATH)
	var backup := FileAccess.get_file_as_string(Levels.USER_PATH) if had else ""
	var data := {"enemies": [{"type": "devil", "c": 11, "r": 2}], "terrain": [{"k": "pool", "c": 2, "r": 1}]}
	Levels.save_floor(4, data)
	Levels.use_user = true
	Levels.reload()
	var got := Levels.of(4)
	Levels.save_floor(4, {})
	if had:
		var f := FileAccess.open(Levels.USER_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	elif FileAccess.file_exists(Levels.USER_PATH) and Levels._read(Levels.USER_PATH).is_empty():
		DirAccess.remove_absolute(path)
	Levels.use_user = keep_user
	Levels.reload()
	if JSON.stringify(got, "", true) != JSON.stringify(JSON.parse_string(JSON.stringify(data)), "", true):
		return "저장 %s / 읽음 %s" % [data, got]
	return ""
