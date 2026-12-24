extends SceneTree
## 빠른 화면 확인(개발용). 한 판을 버튼으로 진행하며 몇 장만 찍는다.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --script res://test/peek.gd -- --seed=7 [--only=title,deploy,battle,yacht]

const Battle := preload("res://src/logic/battle.gd")
var _main: Control
var _only: PackedStringArray = []
var _out := "res://test/peek"
var _burst := false    # --burst: 전투를 2프레임마다 60장(움짤용)
var _newunits := false   # --new: 새 계통(회복·버프·도발·속박·폭발) 셋으로 싸움
var _demons := false   # --demons: 72악마 셋으로 싸움(궁극기·새 효과 확인)
var _lineup := false   # --lineup: 9종을 단계별로 세워 크기 비교
var _floor := 0     # --floor=N: 그 층부터(보스 층 확인용)
var _ult := false   # --ult: --demons와 함께. 평타 몇 장 + 첫 궁극기 모으기→터짐을 연달아 찍는다(이펙트 확인용)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
		elif a == "--burst":
			_burst = true
		elif a == "--new":
			_newunits = true
		elif a == "--demons":
			_demons = true
		elif a == "--ult":
			_ult = true
		elif a == "--lineup":
			_lineup = true
		elif a.begins_with("--floor="):
			_floor = int(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	_play()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _want(k: String) -> bool:
	return _only.is_empty() or k in _only


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [_out, label]))
	print("찍음: ", label)


func _play() -> void:
	await _frames(40)
	if _want("title"):
		await _shot("1-title")
	_main.start_run()
	if _lineup:
		_main.run.roster.clear()
		var kinds := [["goblin", "skeleton", "devil"], ["hobgoblin", "boneknight", "archdevil"], ["ogre", "deathknight", "balrog"]]
		var k := 0
		for t in 3:
			for j in 3:   # 화면 가로 한 줄(c+r 일정)로 80px 간격, 단계 사이는 한 칸 더 띄움
				_main.run.roster.append(_main.run._unit(kinds[t][j], 1 + j, 2 + k, 9 - k))
				k += 1
		_main.run.enemies.clear()
		_main._refresh()
	if _newunits:
		_main.run.roster.clear()
		var ns := ["flameram", "bandmaster", "bigfur", "furgiant", "hellsheep", "drummer", "batlord", "emberlamb"]
		for j in ns.size():
			_main.run.roster.append(_main.run._unit(ns[j], 1 + j % 6, j % 4, 1 + (j / 4) * 3 + j % 2))
		_main.run.floor_no = 6
		_main.run.enemies = Battle.roll_enemies(_main.run._floor_seed(), 6)
		_main._refresh()
	if _ult:  # 평타 둘 + 폭발 궁극기 아몬 하나(아몬은 전투 시작 때 기세를 채운다)
		_main.run.roster.clear()
		var us := ["goblin", "skeleton", "amon"]
		for j in us.size():
			_main.run.roster.append(_main.run._unit(us[j], 1, j, 3 + j))
		_main._refresh()
	if _demons:
		_main.run.roster.clear()
		var ds := ["eligos", "amon", "paimon", "malphas", "barbatos", "buer", "andromalius"]
		for j in ds.size():
			_main.run.roster.append(_main.run._unit(ds[j], 1 + j, j % 3, 1 + (j / 3) * 3 + j % 2))
		_main._refresh()
	if _floor > 0:
		_main.run.floor_no = _floor
		_main.run._roll_floor()
		_main._refresh()
	await _frames(30)
	if _want("deploy"):
		await _shot("2-deploy")
	if _main._inv.btn_reveal_next.visible:  # 시작 공통팩: 밀랍 그대로 → 누름 → 갈라짐 → 카드 펼침
		if _want("pack"):
			await _shot("2-pack-0-sealed")
		_main._inv.btn_reveal_next.pressed.emit()
		await _frames(8)
		if _want("pack"):
			await _shot("2-pack-1-crack")
		await _frames(150)
		if _want("pack"):
			await _shot("2-pack-2-fan")
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(10)
	_main.run.gold += 30
	_main._refresh()
	_main._tabs.open(2)  # 하우스 팩 탭(상점 대신)
	await _frames(4)
	if _want("pack"):
		await _shot("2-shop")
	for k in 2:
		if _main._tabs.btn_buys.size() > 0 and not _main._tabs.btn_buys[0].disabled:
			_main._tabs.btn_buys[0].pressed.emit()
			await _frames(4)
			if _want("pack") and k == 0:
				await _shot("2-pack-shop-sealed")
			_main._inv.btn_reveal_next.pressed.emit()
			await _frames(150)
			if _want("pack") and k == 0:
				await _shot("2-pack-shop")
			if _main._inv.btn_reveal_close.visible:
				_main._inv.btn_reveal_close.pressed.emit()
			await _frames(2)
	if _want("mapintro"):  # 다음 맵 첫 층으로 건너뛰어 "전장이 넓어졌습니다"와 지형 알림을 찍는다
		_main._tabs.open(0)
		_main.run.floor_no = (int(_main.run.floor_no / 10) + 1) * 10 + 1
		_main.run._roll_floor()
		_main._refresh()
		await _frames(8)
		await _shot("2-mapintro")
	if _want("contract"):  # 계약서 탭: 72악마 조합식 도감
		_main._tabs.open(3)
		await _frames(6)
		await _shot("2-contract")
	_main._tabs.open(0)
	if _want("gear"):  # 장비 가방 줄 → 유닛에 붙이기 → 정보 카드 장비 칸, 변이 승급 고르기
		_main.run.gear_bag.assign(["m1", "m2", "m4"])
		_main.run.attach_gear(0, 0)
		_main.run.attach_gear(0, 0)
		_main.selected = 0
		_main._refresh()
		await _frames(6)
		await _shot("2-gear")
		var n: int = _main.run.roster.size()
		var g1: Dictionary = _main.run._unit("skeleton", 2, -1, -1)
		var g2: Dictionary = _main.run._unit("skeleton", 3, -1, -1)
		g1["saw"] = 3
		_main.run.roster.append(g1)
		_main.run.roster.append(g2)
		_main._open_merge(n, n + 1)
		await _frames(6)
		await _shot("2-merge-mut")
		_main.run.roster.resize(n)
		_main._merge.visible = false
		_main.selected = -1
		_main._refresh()
	if _want("deploy"):
		await _shot("2-deploy-props")
	_main.btn_fight.pressed.emit()
	_main.debug_speed = 0.35   # 연출을 보려고 천천히
	if _ult:  # 반속으로 매 프레임 찍는다. 궁극기 모으는 칸은 이름에 c, 터진 뒤 칸은 이름 그대로
		_main.debug_speed = 0.5
		await _frames(10)
		for u in _main.run.battle.units:
			if u.type == "amon":
				u.mana = 100.0
		var seen := false
		for i in 140:
			if _main.run.phase != "battle":
				break
			var c: bool = _main._arena.charge > 0.0
			seen = seen or c
			await _shot("u%03d%s" % [i, "c" if c else ""])
	if _burst:
		_main.debug_speed = 0.2
		await _frames(40)
		for i in 72:
			await _frames(2)
			await _shot("b%03d" % i)
	for i in 6:
		await _frames(16)
		if _want("battle"):
			await _shot("3-battle-%d" % i)
	if _floor > 0 and _main.run.battle != null and _main.run.battle.boss_no > 0:
		# 보스 층: 첫 예고 칸이 뜰 때, 그다음 2페이즈(손님 입장)를 찍는다
		_main.debug_speed = 1.0
		var g0 := 0
		while _main._warns.is_empty() and _main.run.phase == "battle" and g0 < 2000:
			await process_frame
			g0 += 1
		await _frames(8)
		await _shot("3-boss-warn")
		var bu = _main.run.battle.units[_main.run.battle.boss_id]
		bu.hp = mini(bu.hp, roundi(bu.max_hp * 0.6))
		var g1 := 0
		var guests := 0
		while guests == 0 and _main.run.phase == "battle" and g1 < 2000:
			await process_frame
			g1 += 1
			for u in _main.run.battle.units:
				if u.alive and u.type == "guest":
					guests += 1
		await _frames(30)
		await _shot("3-boss-guests")
	_main.debug_speed = 1.0
	_main.speed_idx = 2
	var guard := 0
	while _main.run.phase == "battle" and guard < 4000:
		await process_frame
		guard += 1
	await _frames(4)
	if _want("battle"):
		await _shot("4-result")
	if _main.run.phase in ["won", "lost"]:
		if _main.btn_choices.size() > 0:
			_main.btn_choices[0].pressed.emit()
			await _frames(2)
		_main.btn_result.pressed.emit()
		await _frames(20)
		if _main.run.phase == "yacht" and _want("yacht"):
			_main.run.items.assign(["lead", "hand", "plus"])
			_main._refresh()
			await _frames(4)
		if _want("yacht"):
			await _shot("5-yacht-0")
		if _main.run.phase == "yacht":
			_main.btn_roll.pressed.emit()
			print("주사위: ", _main.run.yacht.dice)
			for i in 5:
				await _frames(5)
				if _want("yacht"):
					await _shot("5-yacht-roll-%d" % i)
			await _frames(60)
			if _want("yacht"):
				await _shot("5-yacht-1")
				if _main.btn_yitems.size() > 0:
					_main.btn_yitems[0].pressed.emit()
					await _frames(6)
					await _shot("5-yacht-item")
	quit()
