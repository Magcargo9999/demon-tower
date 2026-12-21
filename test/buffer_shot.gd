extends SceneTree
## 행동 버퍼 검사(영상 기술 1). 화면을 띄워 실제 입력으로 본다.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/buffer_shot.gd
## 합격 기준:
##  1-1. 정비 중 스페이스 = 전투 시작
##  1-2. 결과 창이 떠오르는 중(안 보일 때) 누른 것은 바로 실행되지 않고, 다 뜨면 한 번 실행된다
##  1-3. 주사위가 구르는 중 굴리기를 누르면 멈춘 뒤 한 번 더 굴린다(씹히지 않고, 구르는 걸 끊지도 않는다)
##  1-4. 1초 넘게 받을 수 없으면 버린다(엉뚱한 때 실행되지 않게)

var _main: Control
var _fail := 0


func _initialize() -> void:
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_play()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(title: String, cond: bool, note := "") -> void:
	print(("통과  " if cond else "실패  ") + title + (" " + note if note != "" else ""))
	if not cond:
		_fail += 1


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	_main._input(e)


func _play() -> void:
	await _frames(40)
	_main.start_run()
	await _frames(20)
	if _main._inv.btn_reveal_next.visible:
		_key(KEY_SPACE)  # 팩 다음 장도 스페이스
		await _frames(150)
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(10)
	var run = _main.run
	_main.debug_speed = 4.0
	_key(KEY_SPACE)
	await _frames(2)
	_ok("1-1 정비 중 스페이스 = 전투 시작", run.phase == "battle", run.phase)
	var n := 0
	while run.phase == "battle" and n < 3000:
		await process_frame
		n += 1
	await _frames(1)
	var phase_before: String = run.phase
	if run.can_take() and not _main.btn_choices.is_empty():
		_main.btn_choices[0].pressed.emit()  # 전리품부터 고른다(안 고르면 다음 버튼이 잠김)
	_main.btn_result.pressed.emit()  # 창이 아직 안 보일 때 누름
	await _frames(1)
	var held: bool = run.phase == phase_before and _main._buf_t >= 0.0
	var waited := 0
	while run.phase == phase_before and waited < 120:
		await process_frame
		waited += 1
	_ok("1-2 떠오르는 결과 창: 기다렸다가 한 번 실행", held and run.phase == "yacht", "%s → %s, %d프레임 뒤" % [phase_before, run.phase, waited])
	await _frames(10)
	if run.phase != "yacht":
		print("실패 %d개" % (_fail + 1))
		quit(1)
		return
	_main.btn_roll.pressed.emit()
	await _frames(3)
	var left_after_first: int = run.yacht.rolls_left
	_main.btn_roll.pressed.emit()  # 구르는 중
	await _frames(1)
	var not_yet: bool = run.yacht.rolls_left == left_after_first
	var w := 0
	while run.yacht.rolls_left == left_after_first and w < 120:
		await process_frame
		w += 1
	_ok("1-3 구르는 중 굴리기: 멈춘 뒤 한 번 더", not_yet and run.yacht.rolls_left == left_after_first - 1, "%d프레임 뒤" % w)
	# 1-4: 받을 수 없는 것을 기억시킨 뒤 1초 넘게 지나면 버린다
	var fired := [false]
	while _main._busy():
		await process_frame
	_main._buffer(func() -> bool: return false)
	await create_timer(1.2).timeout
	_ok("1-4 1초 넘으면 버림", _main._buf_t < 0.0 and not fired[0])
	print("전부 통과" if _fail == 0 else "실패 %d개" % _fail)
	quit(0 if _fail == 0 else 1)
