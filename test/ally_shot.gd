extends SceneTree
## 아군 채도·발밑 빛(영상 기술 8) 화면 비교: 같은 장면을 끈 것/켠 것으로 찍는다.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/ally_shot.gd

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


func _set_ally_look(on: bool) -> void:
	for v in _main._arena._views.values():
		if v.team == 0:
			v.mat.set_shader_parameter("sat", _main.T.ALLY_SAT if on else 1.0)
			if v._foot != null:
				v._foot.visible = on


func _play() -> void:
	await _frames(40)
	_main.start_run()
	await _frames(20)
	if _main._inv.btn_reveal_next.visible:
		_main._inv.btn_reveal_next.pressed.emit()
		await _frames(150)
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(10)
	_main.paused = false
	_main.btn_fight.pressed.emit()
	await _frames(70)
	_main.paused = true
	await _frames(3)
	_set_ally_look(false)
	await _frames(2)
	await _shot("8-ally-off")
	_set_ally_look(true)
	await _frames(2)
	await _shot("8-ally-on")
	quit(0)
