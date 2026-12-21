extends SceneTree
## 봇 플레이 녹화(영상 기술 15: "봇이 실제 화면으로 플레이하고 녹화해서 사람이 빨리 훑어본다").
## bot.gd·verify.gd는 화면 없이 규칙만 돌린다. 이건 진짜 화면을 버튼으로 눌러 가며 몇 층을 플레이하고
## 일정 간격으로 찍어 GIF·MP4로 묶는다. 멈춘 화면(같은 단계에서 오래 안 넘어감)은 막힘으로 적는다.
## 사용법:
##   xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 \
##     --script res://test/record.gd -- --seed=7 --floors=2 [--fps=8] [--width=640]
## 결과: test/rec/<seed>/f00000.jpg … , test/rec/<seed>.gif, test/rec/<seed>.mp4, 표준 출력에 층별 결과·막힘
## 봇의 수: 대기석 유닛을 빈 칸에 올리고, 같은 유닛이 둘이면 승급, 금화가 되면 하우스 팩 하나, 전리품은 첫 장,
## 요트는 추천 고정으로 굴릴 수 있는 만큼, 계승 의식은 앞에서부터 칸만큼. 잘 두는 봇이 아니다(화면 확인용).

var _main: Control
var _seed := 7
var _floors := 2
var _fps := 8.0
var _width := 640
var _dir := ""
var _n := 0
var _next_shot := 0.0
var _clock := 0.0
var _stuck_t := 0.0
var _last_key := ""
var _log: PackedStringArray = []
const STUCK_SEC := 40.0  # 전투 밖에서 같은 화면이 이만큼 이어지면 막힘


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--floors="):
			_floors = int(a.get_slice("=", 1))
		elif a.begins_with("--fps="):
			_fps = float(a.get_slice("=", 1))
		elif a.begins_with("--width="):
			_width = int(a.get_slice("=", 1))
	_dir = ProjectSettings.globalize_path("res://test/rec/%d" % _seed)
	DirAccess.make_dir_recursive_absolute(_dir)
	for f in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_play()


## 한 프레임 넘기고, 때가 되면 한 장 찍는다.
func _step() -> void:
	await process_frame
	var dt := minf(root.get_process_delta_time(), 0.1)
	_clock += dt
	if _clock >= _next_shot:
		_next_shot = _clock + 1.0 / _fps
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(_width, _width * img.get_height() / img.get_width(), Image.INTERPOLATE_BILINEAR)
		img.save_jpg(_dir.path_join("f%05d.jpg" % _n), 0.82)
		_n += 1


func _wait(sec: float) -> void:
	var until := _clock + sec
	while _clock < until:
		await _step()


func _note(s: String) -> void:
	print(s)
	_log.append(s)


func _play() -> void:
	for i in 30:
		await process_frame
	_main.start_run()  # 시드는 main이 같은 --seed= 인자를 읽는다
	var run = _main.run
	_note("시드 %d · %d층까지 녹화" % [run.seed_value, _floors])
	var guard := 0
	while guard < 200000:
		guard += 1
		run = _main.run
		if run.phase in ["over", "clear"] or run.floor_no > _floors:
			break
		var key := "%s:%d:%s" % [run.phase, run.floor_no, str(_main._inv.btn_reveal_next.visible)]
		if key != _last_key:
			_last_key = key
			_stuck_t = _clock
		elif run.phase != "battle" and _clock - _stuck_t > STUCK_SEC:
			_note("막힘: %s 에서 %d초" % [key, int(_clock - _stuck_t)])
			break
		await _act(run)
	await _wait(1.0)
	_note("끝: %d층 · %s · 목숨 %d · 금화 %d · 사진 %d장" % [run.floor_no, run.phase, run.lives, run.gold, _n])
	_encode()
	quit()


## 지금 화면에서 한 수.
func _act(run) -> void:
	var inv = _main._inv
	if inv.btn_reveal_next.is_visible_in_tree():
		await _wait(0.6)
		inv.btn_reveal_next.pressed.emit()
		await _wait(2.4)
		return
	if inv.btn_reveal_close.is_visible_in_tree():
		await _wait(0.8)
		inv.btn_reveal_close.pressed.emit()
		await _wait(0.4)
		return
	match run.phase:
		"deploy":
			await _deploy(run)
		"battle":
			_main.speed_idx = 2
			await _step()
		"won", "lost":
			await _wait(1.2)
			_note("%d층 %s" % [run.floor_no, "승리" if run.phase == "won" else "패배"])
			if run.can_take() and _main.btn_choices.size() > 0:
				_main.btn_choices[0].pressed.emit()
				await _wait(0.5)
			_main.btn_result.pressed.emit()
			await _wait(0.6)
		"yacht":
			await _yacht(run)
		"ritual":
			await _ritual(run)
		_:
			await _step()


func _deploy(run) -> void:
	if not run.map_intro.is_empty():
		await _wait(1.5)
		run.map_intro = {}
		_main._refresh()
	_main._tabs.open(0)
	await _wait(0.8)
	# 승급: 같은 유닛 둘이면 합친다
	var merged := true
	while merged:
		merged = false
		for a in run.roster.size():
			for b in range(a + 1, run.roster.size()):
				if run.can_merge(a, b) and run.merge(a, b, int(run.roster[b]["pip"])):
					_main._refresh()
					merged = true
					await _wait(0.5)
					break
			if merged:
				break
	# 대기석 유닛을 빈 칸으로
	for i in run.roster.size():
		if int(run.roster[i]["c"]) < 0 and run.deployed_count() < run.deploy_slots():
			var at: Vector2i = run._free_unit_cell()
			if at.x >= 0:
				run.move_unit(i, at.x, at.y)
				_main._refresh()
				await _wait(0.3)
	# 하우스 팩 하나(금화가 되면)
	_main._tabs.open(2)
	await _wait(0.6)
	if _main._tabs.btn_buys.size() > 0 and not _main._tabs.btn_buys[0].disabled:
		_main._tabs.btn_buys[0].pressed.emit()
		await _wait(0.4)
		return  # 개봉 화면은 다음 수에서
	_main._tabs.open(0)
	await _wait(0.6)
	_main.btn_fight.pressed.emit()
	await _step()


func _yacht(run) -> void:
	await _wait(0.5)
	if run.yacht.can_roll():
		if run.yacht.rolled > 0 and _main.btn_suggest.visible and not _main.btn_suggest.disabled:
			_main.btn_suggest.pressed.emit()
			await _wait(0.5)
		_main.btn_roll.pressed.emit()
		await _wait(1.6)
		return
	_main.btn_take.pressed.emit()
	await _wait(1.0)


func _ritual(run) -> void:
	var rt = _main._ritual
	await _wait(0.8)
	for b in rt.btn_items:
		if run.keep.size() >= run.ritual_slots:
			break
		if b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			await _wait(0.3)
	if rt.btn_next.is_visible_in_tree():
		rt.btn_next.pressed.emit()
		await _wait(0.8)
	for k in 2:  # 칸이 남으면 확인을 한 번 더 묻는다
		if run.phase == "ritual" and rt.btn_finish.is_visible_in_tree():
			rt.btn_finish.pressed.emit()
			await _wait(0.6)


## 찍은 사진을 GIF(대화에 바로 붙임)와 MP4(작고 선명)로 묶는다. ffmpeg가 없으면 사진만 남긴다.
func _encode() -> void:
	var base := _dir.get_base_dir().path_join(str(_seed))
	var pattern := _dir.path_join("f%05d.jpg")
	var out: Array = []
	var code := OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(_fps), "-i", pattern,
		"-vf", "scale=%d:-2" % _width, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "26", base + ".mp4"], out, true)
	if code != 0:
		_note("ffmpeg 없음 또는 실패(사진만 남김): %s" % "".join(out))
		return
	var gw := mini(_width, 480)
	code = OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-framerate", str(_fps), "-i", pattern,
		"-vf", "scale=%d:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" % gw,
		base + ".gif"], out, true)
	_note("녹화: %s.mp4 · %s.gif" % [base, base] if code == 0 else "GIF 실패: %s" % "".join(out))
