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


func _run() -> void:
	_rec = _video
	await _wait(1.0)
	await _shot("01-main")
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
		# IV 봉투(세 번째)
		_t.env_i = 2
		_t.start_open()
		await _wait(1.2)
		_t.set_cut(1.0)
		await _wait(1.7)
		await _shot("09-fan-IV")
		_t.flip(0)
		_t.flip(1)
		await _wait(1.0)
		_t.press_card(2)
		await _wait(1.2)
		await _wait(2.0)
		await _shot("10-show-IV")
		_t.end_showcase()
		await _wait(1.0)
		_t.to_binder()
		await _wait(1.6)
	if _want("book"):
		_t.open_book()
		await _wait(1.2)
		await _shot("11-book-opening")
		await _wait(1.4)
		await _shot("12-book")
		_t.turn_page()
		await _wait(0.6)
		await _shot("13-turning")
		await _wait(1.3)
		await _shot("14-book-72")
	_rec = false
	quit()
