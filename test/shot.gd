extends SceneTree
## 화면 검증. 실제 메인 씬을 띄워 마우스 클릭으로 한 판을 끝까지 진행하고 스크린샷을 남긴다.
## 사용법(화면이 필요하다): xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://test/shot.gd -- --seed=7 --tag=1280
## 기준: 스크립트 오류 0개, 글자 넘침 0개, 버튼이 실제로 눌림. 스크린샷은 test/shots/에 남는다.

var _main: Control
var _tag := "shot"
var _problems: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test/shots"))
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_play()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 무대 좌표(1280×720 기준)를 실제 창 좌표로 바꿔 진짜 마우스 클릭을 보낸다.
func _click(stage_pos: Vector2) -> void:
	var pos := root.get_final_transform() * stage_pos
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	root.push_input(move)
	await _frames(2)
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev)
		await _frames(2)


func _click_button(btn: Button) -> void:
	await _click(btn.get_global_rect().get_center())


func _check_layout(label: String) -> void:
	var stage := Rect2(Vector2.ZERO, Vector2(1280, 720)).grow(1.0)
	var stack: Array[Node] = [_main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for child in n.get_children():
			stack.append(child)
		var c := n as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var text := ""
		if c is Label:
			text = (c as Label).text
			var l := c as Label
			if l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() * l.get_line_height() > l.size.y + 1.0:
				_problems.append("[%s %s] 글자 넘침: %s" % [_tag, label, text])
		elif c is Button:
			text = (c as Button).text
		if text == "":
			continue
		if c.get_minimum_size().x > c.size.x + 1.0 or c.get_minimum_size().y > c.size.y + 1.0:
			_problems.append("[%s %s] 글자 넘침: %s" % [_tag, label, text])
		if not stage.encloses(c.get_global_rect()):
			_problems.append("[%s %s] 무대 밖: %s" % [_tag, label, text])


func _shot(label: String) -> void:
	_check_layout(label)
	await RenderingServer.frame_post_draw
	var path := "res://test/shots/%s-%s.png" % [_tag, label]
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))


func _expect(cond: bool, msg: String) -> void:
	if not cond:
		_problems.append("[%s] %s" % [_tag, msg])


func _play() -> void:
	await _frames(5)
	await _shot("1-타이틀")

	await _click_button(_main.btn_start)
	var s: Dictionary = _main.state()
	_expect(s["phase"] == "deploy", "시작 버튼을 눌러도 배치 단계가 아님: %s" % s["phase"])
	if s["phase"] != "deploy":
		return _finish(0)

	# 첫 유닛을 눌러 고른 뒤 (0,5) 칸으로 옮긴다.
	var first: Vector2i = s["roster"][0]
	await _click(_main.cell_center(first.x, first.y))
	await _shot("2-배치")
	await _click(_main.cell_center(0, 5))
	s = _main.state()
	_expect(s["roster"][0] == Vector2i(0, 5), "눌러서 옮긴 자리가 틀림: %s" % s["roster"][0])

	await _click_button(_main.btn_fight)
	_expect(_main.state()["phase"] == "battle", "전투 시작 버튼이 눌리지 않음")
	await create_timer(2.2).timeout
	await _shot("3-전투")
	await _click_button(_main.btn_speed)
	await _click_button(_main.btn_speed)
	_expect(_main.speed_idx == 2, "배속 버튼이 눌리지 않음")

	# 한 판이 끝날 때까지(패배 또는 완주) 계속 진행한다.
	var first_win := true
	for i in 12:
		var waited := 0.0
		while _main.state()["phase"] == "battle" and waited < 60.0:
			await process_frame
			waited += 1.0 / 60.0
		s = _main.state()
		if s["phase"] != "won":
			break
		await _frames(3)
		if first_win:
			await _shot("4-승리")
			first_win = false
		await _click_button(_main.btn_result)
		await _click_button(_main.btn_fight)
	await _frames(20)
	await _shot("5-완주" if s["phase"] == "clear" else "5-패배")
	_expect(s["phase"] in ["over", "clear"], "판이 끝나지 않음: %s" % s["phase"])
	var last_floor: int = s["floor"]

	await _click_button(_main.btn_result)
	s = _main.state()
	_expect(s["phase"] == "deploy" and s["floor"] == 1, "다시 시작이 1층 배치로 돌아가지 않음")
	_finish(last_floor)


func _finish(last_floor: int) -> void:
	print("[%s] 끝난 층: %d" % [_tag, last_floor])
	if _problems.is_empty():
		print("[%s] 글자 넘침 0개, 버튼 동작 정상" % _tag)
	else:
		print("[%s] 문제 %d건\n%s" % [_tag, _problems.size(), "\n".join(_problems)])
	quit(0 if _problems.is_empty() else 1)
