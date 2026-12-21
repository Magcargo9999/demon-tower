extends SceneTree
## 끌어 놓기 보정 화면 검사: 유닛을 적 진영 첫 칸으로 끌어 놓으면 우리 앞줄로 붙는가, 끄는 중 화면은 어떤가.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/snap_shot.gd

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


func _mouse(pos: Vector2, pressed: Variant) -> void:
	var e: InputEvent
	if pressed == null:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
	e.position = pos
	_main._on_arena_input(e)


func _play() -> void:
	await _frames(40)
	_main.start_run()
	await _frames(20)
	if _main._inv.btn_reveal_next.visible:
		_main._inv.btn_reveal_next.pressed.emit()
		await _frames(150)
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(10)
	var run = _main.run
	var idx := -1
	for i in run.roster.size():
		if int(run.roster[i]["c"]) >= 0:
			idx = i
			break
	var from: Vector2 = _main.cell_center(int(run.roster[idx]["c"]), int(run.roster[idx]["r"]))
	var row := 2
	var to: Vector2 = _main.cell_center(run.deploy_cols(), row)  # 적 진영 첫 칸(놓을 수 없는 칸)
	_mouse(from, true)
	for k in 6:
		_mouse(from.lerp(to, (k + 1) / 6.0), null)
		await _frames(2)
	await _frames(4)
	await _shot("6-snap-drag")
	_mouse(to, false)
	await _frames(6)
	var u: Dictionary = run.roster[idx]
	var ok: bool = int(u["c"]) == run.deploy_cols() - 1 and int(u["r"]) == row
	print("끌어 놓기 보정: %s → (%d, %d)  %s" % [str(Vector2i(run.deploy_cols(), row)), int(u["c"]), int(u["r"]), "통과" if ok else "실패"])
	await _shot("6-snap-after")
	quit(0 if ok else 1)
