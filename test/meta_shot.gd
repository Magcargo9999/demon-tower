extends SceneTree
## 메인화면 VIP 테이블(3D) 시안 확인용 캡처. 화면 흐름을 자동으로 돌리며 몇 장 찍고, --video면 프레임을 잇는다.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/meta_shot.gd -- [--video] [--only=main,open,book]

var _t: Control
var _out := "res://test/meta"
var _video := false
var _only: PackedStringArray = []
var _frame := 0
var _rec := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--video":
			_video = true
		elif a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out + "/frames"))
	var ig := FileAccess.open(_out + "/.gdignore", FileAccess.WRITE)   # 캡처 그림을 Godot가 가져오기(import)하지 않게
	if ig:
		ig.close()
	var ms: GDScript = load("res://src/meta/meta_save.gd")
	ms.demo()
	ms.script_next = [["devil", "vamp", "roulette"], ["credit", "ace", "reserved"], ["skeleton", "sheep", "paimon"]]
	if "seal" in _only:   # IV 연출만 볼 때: 첫 봉투에서 72악마가 나온다
		ms.script_next = [["skeleton", "sheep", "paimon"], ["devil", "vamp", "roulette"], ["credit", "ace", "reserved"]]
	_t = load("res://src/meta/vip_table.tscn").instantiate()
	root.add_child(_t)
	_run()


func _want(k: String) -> bool:
	return _only.is_empty() or k in _only


func _wait(sec: float) -> void:
	var n := int(sec * 30.0)
	for i in n:
		await process_frame
		if _rec and i % 1 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/frames/f%05d.png" % [_out, _frame]))
			_frame += 1


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [_out, label]))
	print("찍음: ", label)


## 물건에 마우스를 올리고, 봉투를 집어 밀랍 봉인을 끝까지 끌어 올리고, 세 장을 뒤집어 마도서에 넣는다.
func _tear(seal: bool) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = _t.screen_of(_t.STACK_AT + Vector3(-0.9, 1.5, -0.2))
	_t._gui_input(mm)
	await _wait(0.7)
	await _shot("30-hover")
	_t.start_open()
	await _wait(1.4)
	await _shot("31-in-hand")
	for k in 26:
		var t := (k + 1) / 26.0
		_t.set_cut(t * t * (3.0 - 2.0 * t) * 0.98)
		if k == 13:
			await _shot("32-tearing")
		elif "steps" in _only and k % 3 == 1:   # 봉인이 갈라지고 뚜껑이 젖혀지는 사이를 촘촘히
			await _shot("32-step%02d" % k)
		await _wait(0.034)
	_t.set_cut(1.0)
	if "steps" in _only:
		await _wait(0.12)
		await _shot("33a-spring")
		await _wait(0.33)
		await _shot("33-leak")
		for j in 5:                              # 카드가 봉투에서 올라오는 사이
			await _wait(0.24)
			await _shot("33b-rise%d" % j)
		await _wait(0.5)
	else:
		await _wait(0.45)
		await _shot("33-leak")
		await _wait(1.7)
	await _shot("34-fan")
	if "steps" in _only:
		return
	_t.flip(0)
	await _wait(0.8)
	_t.flip(1)
	await _wait(0.9)
	_t.press_card(2)
	await _wait(0.7 if seal else 0.4)
	await _shot("35-hold")
	await _wait(2.6 if seal else 2.2)
	await _shot("36-show")
	await _wait(0.8)
	_t.end_showcase()
	await _wait(1.3)
	await _shot("37-done")
	_t.to_binder()
	await _wait(1.9)
	await _shot("38-back")


func _run() -> void:
	_rec = _video
	await _wait(1.0)
	await _shot("01-main")
	if "tear" in _only or "seal" in _only:   # 영상용: 손으로 뜯는 흐름을 처음부터 끝까지(--only=tear 또는 seal일 때만)
		await _tear("seal" in _only)
	if _want("open"):
		_t.start_open()
		await _wait(1.2)
		for k in 12:
			_t.set_cut(0.07 * (k + 1))
			await _wait(0.06)
		await _shot("02-slit")
		_t.set_cut(1.0)
		await _wait(1.6)
		await _shot("03-fan")
		_t.flip(0)
		await _wait(0.35)
		await _shot("04-flipping")
		await _wait(0.4)
		_t.flip(1)
		await _wait(1.0)
		await _shot("05-two")
		_t.press_card(2)
		await _wait(1.3)
		await _wait(1.6)
		await _shot("06-show-III")
		_t.end_showcase()
		await _wait(1.0)
		await _shot("07-done")
		_t.to_binder()
		await _wait(1.6)
		await _shot("08-back-main")
		# VIP IV: 모두 까기(하트 봉투 + IV 든 계약 봉투)
		_t.open_all()
		await _wait(4.2)
		await _shot("09-quick")
		await _wait(3.0)
		await _shot("10-show-IV")
		while _t.mode != "main":
			await _wait(0.1)
		await _wait(0.5)
	if _want("vault"):
		_t.open_vault()
		await _wait(1.2)
		await _shot("11-vault")
		_t.buy(0)
		await _wait(0.3)
		await _shot("12-vault-buy")
		await _wait(0.5)
		_t.buy(3)
		await _wait(0.9)
		_t.close_vault()
		await _wait(1.2)
	if _want("book"):
		_t.open_book()
		await _wait(2.6)
		await _shot("13-book")
		_t.mark_card("goblin")
		await _wait(0.4)
		_t.mark_card("devil")
		await _wait(0.4)
		_t.mark_card("devil")
		await _wait(0.6)
		await _shot("14-book-marks")
		_t.turn_page()
		await _wait(0.6)
		await _shot("15-turning")
		await _wait(1.3)
		_t.mark_card("regular")
		await _wait(0.5)
		await _shot("16-book-spread2")
		_t._book.jump(3)
		await _wait(2.2)
		await _shot("17-book-72")
		_t.turn_back()
		await _wait(0.7)
		await _shot("18-turn-back")
		await _wait(1.2)
		_t.close_book()
		await _wait(2.2)
	if _want("climb"):
		_t.start_climb()
		await _wait(1.6)
		await _shot("19-climb")
		await _wait(2.0)
	if _want("settle"):
		_t.settle({"floors": 35, "bosses": 2, "yacht_hands": 2, "bound_only_floors": 4, "clean_streak": 3, "run_end": "dead", "demons": 1, "made": ["ogre", "goblin_blood"]})
		await _wait(2.6)
		await _shot("20-settle")
		await _wait(1.4)
		await _shot("21-settle-vip")
		await _wait(1.6)
		await _shot("21b-unlock-reveal")
		while _t.mode != "settle":
			await _wait(0.1)
		await _shot("21c-settle-done")
		_t.end_settle()
		await _wait(1.5)
		await _shot("22-main-after")
	_rec = false
	quit()
