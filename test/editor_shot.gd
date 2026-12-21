extends SceneTree
## 층 편집기 화면 검사: F3 디버그 판 → 층 편집기 → 적 셋·지형 둘 찍고 저장 → 다시 뽑아도 그대로.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/editor_shot.gd
## 이 컴퓨터의 user://floors.json을 건드리지 않게 끝나면 원래대로 돌려놓는다.

const Levels := preload("res://src/logic/levels.gd")

var _main: Control
var _out := "res://test/peek"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_play()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [_out, label]))
	print("찍음: ", label)


func _click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	e.position = pos
	_main._on_arena_input(e)


func _play() -> void:
	var had := FileAccess.file_exists(Levels.USER_PATH)
	var backup := FileAccess.get_file_as_string(Levels.USER_PATH) if had else ""
	await _frames(40)
	_main.start_run()
	await _frames(20)
	if _main._inv.btn_reveal_next.visible:
		_main._inv.btn_reveal_next.pressed.emit()
		await _frames(150)
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(10)
	var run = _main.run
	_main.debug_on = true
	_main._debug.visible = true
	_main.toggle_editor(true)
	await _frames(10)
	await _shot("7-editor-open")
	var ed = _main._editor
	var fw: int = run.field_w()
	# 적 진영을 비우고 새로 찍는다
	for e in run.enemies.duplicate():
		_click(_main.cell_center(int(floor(float(e["x"]))), int(floor(float(e["y"])))), MOUSE_BUTTON_RIGHT)
	ed.set_mode("enemy")
	ed._pick.select(ed._enemy_types.find("piper"))
	_click(_main.cell_center(fw - 1, 1))
	_click(_main.cell_center(fw - 1, 4))
	ed._pick.select(ed._enemy_types.find("chipmine"))
	_click(_main.cell_center(fw - 2, 2))
	_click(_main.cell_center(2, 2))  # 우리 진영: 안 놓여야
	ed.set_mode("terrain")
	ed._pick.select(ed._terrain_kinds.find("high"))
	_click(_main.cell_center(fw - 3, 3))
	ed._pick.select(ed._terrain_kinds.find("pool"))
	_click(_main.cell_center(4, 1))
	await _frames(20)
	await _shot("7-editor-placed")
	ed.save()
	run._roll_floor()  # 다시 뽑아도 손으로 짠 그대로여야
	await _frames(10)
	var types: Array = []
	for e in run.enemies:
		types.append(e["type"])
	types.sort()
	var ok: bool = types == ["chipmine", "piper", "piper"]
	var kinds: Array = []
	for t in run.terrain:
		kinds.append(t["k"])
	kinds.sort()
	ok = ok and kinds.has("high") and kinds.has("pool")
	print("편집기 저장 뒤 다시 뽑기: 적 %s · 지형 %s  %s" % [types, kinds, "통과" if ok else "실패"])
	await _shot("7-editor-saved")
	# 이 컴퓨터 편집본 원래대로
	if had:
		var f := FileAccess.open(Levels.USER_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Levels.USER_PATH))
	quit(0 if ok else 1)
