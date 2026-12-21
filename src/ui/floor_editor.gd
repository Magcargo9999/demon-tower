extends PanelContainer
## 층 편집기(영상 기술 14: "말로 시키지 말고 전용 편집기로 직접 찍는다").
## 디버그 판(F3)의 "층 편집기"로 연다. 정비 중인 층의 적과 지형을 칸에 직접 찍고 저장한다.
## 저장 = user://floors.json(이 컴퓨터). "JSON 복사"로 꺼내 data/floors.json에 붙이면 모두의 게임에 들어간다.
## 적 능력치는 그 층에서 원래 뽑힌 적을 본으로 쓰므로 편집기는 종류와 자리만 정한다(src/logic/levels.gd).

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Arena := preload("res://src/ui/arena.gd")
const Battle := preload("res://src/logic/battle.gd")
const Levels := preload("res://src/logic/levels.gd")

signal changed  # 층·적·지형이 바뀌었다(화면 새로 그리기)

var host: Node  # main.gd(run을 읽는다)
var mode := "enemy"  # enemy / terrain / erase
var _floor_lbl: Label
var _status: Label
var _pick: OptionButton
var _mode_btns: Dictionary = {}
var _enemy_types: Array = []
var _terrain_kinds: Array = []


func _ready() -> void:
	var sb := T.box(Color(T.INK, 0.94), T.GOLD)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size.x = 236
	_enemy_types = Levels.palette()
	var tc: Dictionary = Data.balance()["terrain"]
	for k: String in Levels.PAINTABLE:
		if tc.has(k):
			_terrain_kinds.append(k)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	_text(col, Data.t("editor.title"), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT)
	var row := HBoxContainer.new()
	col.add_child(row)
	_btn(row, "◀", func() -> void: _go(-1))
	_floor_lbl = _text(row, "", T.FONT_BODY_BOLD, 13, T.BONE)
	_floor_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn(row, "▶", func() -> void: _go(1))
	var modes := HBoxContainer.new()
	col.add_child(modes)
	var names := {"enemy": Data.t("editor.mode.enemy"), "terrain": Data.t("editor.mode.terrain"), "erase": Data.t("editor.mode.erase")}
	for m: String in names:
		_mode_btns[m] = _btn(modes, names[m], func() -> void: set_mode(m))
	_pick = OptionButton.new()
	_pick.add_theme_font_override("font", T.FONT_BODY)
	_pick.add_theme_font_size_override("font_size", 12)
	col.add_child(_pick)
	var acts := HBoxContainer.new()
	col.add_child(acts)
	_btn(acts, Data.t("editor.save"), save)
	_btn(acts, Data.t("editor.revert"), revert)
	_btn(acts, Data.t("editor.copy"), copy)
	_status = _text(col, "", T.FONT_BODY, 12, T.BONE_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 212
	set_mode("enemy")


func _text(parent: Node, s: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _btn(parent: Node, s: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = s
	T.style_button(b, "small")
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func set_mode(m: String) -> void:
	mode = m
	for k: String in _mode_btns:
		(_mode_btns[k] as Button).modulate = Color.WHITE if k == m else Color(1, 1, 1, 0.55)
	_pick.clear()
	var list: Array = _enemy_types if m == "enemy" else (_terrain_kinds if m == "terrain" else [])
	for k: String in list:
		_pick.add_item(Data.t(("unit.%s.name" if m == "enemy" else "terrain.%s.name") % k))
	_pick.visible = not list.is_empty()
	refresh()


func refresh(note := "") -> void:
	var run: Object = host.run
	if run == null:
		return
	var mine := Levels.of(run.floor_no)
	_floor_lbl.text = Data.t("editor.floor", {"n": run.floor_no, "state": Data.t("editor.hand" if not mine.is_empty() else "editor.rolled")})
	var fw: int = run.field_w()
	_status.text = (note + "\n" if note != "" else "") + Data.t("editor.help", {"from": fw - run.deploy_cols() + 1, "to": fw})


## 층 오르내리기(정비 중에만). 층이 바뀌면 그 층의 적·지형을 다시 뽑는다(손으로 짠 층이면 그것).
func _go(d: int) -> void:
	var run: Object = host.run
	if run == null or run.phase != "deploy":
		return
	run.floor_no = clampi(run.floor_no + d, 1, int(Data.balance()["run"]["floorsPerMap"]) * 5)
	run._roll_floor()
	changed.emit()
	refresh()


## 전장 클릭. 처리했으면 true(main이 배치 입력으로 넘기지 않는다).
func handle(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton and event.pressed):
		return event is InputEventMouseButton  # 떼기도 먹는다
	var run: Object = host.run
	if run == null or run.phase != "deploy":
		return false
	var cell := Arena.cell_at(event.position)
	var fw: int = run.field_w()
	var fh: int = run.field_h()
	if cell.x < 0 or cell.y < 0 or cell.x >= fw or cell.y >= fh:
		return false
	var erase: bool = event.button_index == MOUSE_BUTTON_RIGHT or mode == "erase"
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	var note := ""
	if erase:
		note = _erase(run, cell)
	elif mode == "enemy":
		note = _put_enemy(run, cell, fw)
	elif mode == "terrain":
		note = _put_terrain(run, cell)
	changed.emit()
	refresh(note)
	return true


func _enemy_index(run: Object, cell: Vector2i) -> int:
	for i in run.enemies.size():
		var e: Dictionary = run.enemies[i]
		if int(floor(float(e["x"]))) == cell.x and int(floor(float(e["y"]))) == cell.y:
			return i
	return -1


func _put_enemy(run: Object, cell: Vector2i, fw: int) -> String:
	if cell.x < fw - run.deploy_cols():
		return Data.t("editor.noEnemySide")
	if Battle.Terrain.blocked_cells(run.terrain).has(cell):
		return Data.t("editor.blocked")
	if _pick.selected < 0:
		return ""
	var t: String = _enemy_types[_pick.selected]
	var i := _enemy_index(run, cell)
	if i >= 0 and Levels._special(run.enemies[i]):
		return Data.t("editor.special")
	# 본 = 이 층에서 원래 뽑힌 적(편집으로 다 지워도 배율·체력 보정은 그 층 그대로)
	var e := Levels.make(t, cell.x, cell.y, Levels.base_of(Battle.roll_enemies(run._floor_seed(), run.floor_no)))
	if i >= 0:
		run.enemies[i] = e
	else:
		run.enemies.append(e)
	return ""


func _put_terrain(run: Object, cell: Vector2i) -> String:
	if _pick.selected < 0:
		return ""
	var k: String = _terrain_kinds[_pick.selected]
	if k == "cover" and (_enemy_index(run, cell) >= 0 or run.unit_at(cell.x, cell.y) >= 0):
		return Data.t("editor.occupied")
	_drop_terrain(run, cell)
	run.terrain.append({"k": k, "c": cell.x, "r": cell.y})
	return ""


func _drop_terrain(run: Object, cell: Vector2i) -> bool:
	for i in range(run.terrain.size() - 1, -1, -1):
		var t: Dictionary = run.terrain[i]
		if t.has("c") and int(t["c"]) == cell.x and int(t.get("r", -1)) == cell.y and str(t["k"]) in Levels.PAINTABLE:
			run.terrain.remove_at(i)
			return true
	return false


func _erase(run: Object, cell: Vector2i) -> String:
	var i := _enemy_index(run, cell)
	if i >= 0:
		if Levels._special(run.enemies[i]):
			return Data.t("editor.special")
		run.enemies.remove_at(i)
		return ""
	_drop_terrain(run, cell)
	return ""


## 지금 보이는 층을 이 컴퓨터에 저장한다(다음에 이 층에 오면 이대로 나온다).
func save() -> void:
	var run: Object = host.run
	if run == null:
		return
	var foes: Array = []
	for e: Dictionary in run.enemies:
		if not Levels._special(e):
			foes.append({"type": e["type"], "c": int(floor(float(e["x"]))), "r": int(floor(float(e["y"])))})
	var ter: Array = []
	for t: Dictionary in run.terrain:
		ter.append(t.duplicate(true))
	Levels.save_floor(run.floor_no, {"enemies": foes, "terrain": ter})
	refresh(Data.t("editor.saved", {"n": run.floor_no}))


## 이 층의 편집본을 지우고 원래 뽑힌 층으로.
func revert() -> void:
	var run: Object = host.run
	if run == null or run.phase != "deploy":
		return
	Levels.save_floor(run.floor_no, {})
	run._roll_floor()
	changed.emit()
	refresh(Data.t("editor.reverted"))


func copy() -> void:
	DisplayServer.clipboard_set(Levels.user_text())
	refresh(Data.t("editor.copied"))
