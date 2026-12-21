extends SceneTree
## 화면 검증. 실제 메인 씬을 띄워 마우스 클릭으로 한 판을 끝까지 진행하고 스크린샷을 남긴다.
## 사용법(화면이 필요하다): xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://test/shot.gd -- --seed=7 --tag=1280
## 기준: 스크립트 오류 0개, 글자 넘침 0개, 버튼이 실제로 눌림. 스크린샷은 test/shots/에 남는다.

const Arena := preload("res://src/ui/arena.gd")
const Run := preload("res://src/logic/run.gd")
const Data := preload("res://src/data.gd")

var _main: Control
var _tag := "shot"
var _problems: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test/shots"))
	_main = load("res://src/ui/main.tscn").instantiate()
	_main.save_path = "user://shot_save.json"  # 실제 저장본을 건드리지 않는다
	if FileAccess.file_exists(_main.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_main.save_path))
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


## 팩 까기 창이 떠 있으면 모두 까고 닫는다.
func _drain_packs() -> void:
	for k in 16:
		if not _main._inv.btn_reveal_close.is_visible_in_tree() and not _main._inv.btn_reveal_next.is_visible_in_tree() and not _main._inv.btn_reveal_all.is_visible_in_tree():
			return
		if _main._inv.btn_reveal_close.visible and _main.run.pending_packs.is_empty():
			await _click_button(_main._inv.btn_reveal_close)
		elif _main._inv.btn_reveal_all.visible:
			await _click_button(_main._inv.btn_reveal_all)
		elif _main._inv.btn_reveal_next.visible:
			await _click_button(_main._inv.btn_reveal_next)
		await _frames(40)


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
	await _frames(40)
	await _shot("1-타이틀")  # 메인 화면 = VIP 테이블(3D). 탑 오르기 명판 대신 climb을 바로 부른다
	_expect(_main._vip != null and _main._vip.visible, "메인 화면에 VIP 테이블이 없음")
	_main._on_climb({"perks": [], "bans": [], "pins": []})
	await _frames(5)
	var s: Dictionary = _main.state()
	_expect(s["phase"] == "deploy", "시작 버튼을 눌러도 배치 단계가 아님: %s" % s["phase"])
	if s["phase"] != "deploy":
		return _finish(0)
	# 시작 팩 3개: 하나 까고, 나머지 모두 까고, 닫는다(팩 까기 창이 정비 화면을 덮는다)
	await _frames(10)
	_expect(_main._inv.btn_reveal_next.visible, "시작 팩 까기 창이 안 뜸")
	if _main._inv.btn_reveal_next.visible:
		await _click_button(_main._inv.btn_reveal_next)
		await _frames(50)
		await _shot("1c-시작팩")
		for k in 12:  # 뒤집는 연출 중엔 버튼이 안 먹으니 끝날 때까지 기다리며 누른다
			if _main._inv.btn_reveal_close.visible and _main.run.pending_packs.is_empty():
				break
			if _main._inv.btn_reveal_all.visible:
				await _click_button(_main._inv.btn_reveal_all)
			await _frames(40)
		await _shot("1d-시작팩-모두")
		await _click_button(_main._inv.btn_reveal_close)
		await _frames(10)
	_expect(not _main._inv.btn_reveal_close.is_visible_in_tree() and _main.run.pending_packs.is_empty(), "시작 팩을 다 까고 닫아도 창이 남음")
	# 시작 팩에서 나온 설치물·유닛은 아래 대본(빈 전장·대기석 가정)을 흐트리니 치운다
	_main.run.installs.clear()
	while _main.run.roster.size() > 3:
		_main.run.roster.pop_back()
	_main.run._save_layout()
	_main._refresh()
	await _frames(3)
	s = _main.state()

	# 첫 유닛을 눌러 고른 뒤 (0,5) 칸으로 옮긴다.
	var first: Vector2i = s["roster"][0]
	await _click(_main.cell_center(first.x, first.y))
	_expect(_main._pop.visible, "유닛을 눌러도 정보 카드가 안 뜸")
	await _shot("2-배치")
	# 적을 누르면 같은 카드에 적 정보(버튼 없음), 다시 내 유닛을 누르면 돌아온다
	var e0: Dictionary = _main.run.enemies[0]
	await _click(Arena.to_screen(e0["x"], e0["y"]))
	_expect(_main.sel_enemy == 0 and _main._pop.visible and not _main.btn_detail.visible, "적을 눌러도 적 정보 카드가 안 뜸")
	await _shot("2-적정보")
	await _click(_main.cell_center(first.x, first.y))
	_expect(_main.selected == 0 and _main.sel_enemy < 0, "적 정보에서 내 유닛을 다시 고르지 못함")
	# 말풍선의 "상세" → 유닛 상세 화면 → "← 배치로"
	await _click_button(_main.btn_detail)
	_expect(_main._tabs.covering() and _main._tabs.detail, "상세를 눌러도 유닛 상세 화면이 안 뜸")
	await _shot("2a-유닛상세")
	await _click_button(_main._tabs.btn_back)
	_expect(not _main._tabs.covering() and _main.btn_fight.visible, "유닛 상세에서 배치로 돌아오지 않음")
	_expect(_main.selected >= 0, "상세에서 돌아오면 고른 유닛이 풀림")
	# 위쪽 탭: 정찰, 족보(세 쪽), 계약서. 탭 화면에는 전투 시작이 없다.
	await _click_button(_main._tabs.btn_tabs[1])
	_expect(_main._tabs.tab == 1 and not _main.btn_fight.visible, "정찰 탭이 안 열리거나 전투 시작이 남아 있음")
	await _shot("2f-정찰")
	await _click_button(_main._tabs.btn_tabs[5])
	await _shot("2g-족보-편성")
	await _click_button(_main._tabs.btn_books[1])
	_expect(_main._tabs.book_sub == 1, "족보 탭 안의 요트 쪽이 안 열림")
	await _shot("2g2-족보-요트")
	await _click_button(_main._tabs.btn_books[2])
	await _shot("2g3-족보-눈")
	await _click_button(_main._tabs.btn_tabs[3])
	await _shot("2g4-계약서")
	await _click_button(_main._tabs.btn_tabs[0])
	_expect(_main._tabs.tab == 0 and _main.btn_fight.visible, "배치 탭으로 돌아오지 않음")
	if _main.selected < 0:
		await _click(_main.cell_center(first.x, first.y))
	await _click(_main.cell_center(0, 5))
	s = _main.state()
	_expect(s["roster"][0] == Vector2i(0, 5), "눌러서 옮긴 자리가 틀림: %s" % s["roster"][0])

	# 둘째 유닛을 대기석 첫 칸으로 내렸다가 다시 전장 (1,3)에 올린다.
	var second: Vector2i = s["roster"][1]
	await _click(_main.cell_center(second.x, second.y))
	await _click(_main.bench_center(0))
	s = _main.state()
	_expect(s["roster"][1] == Vector2i(-1, 0), "대기석으로 내려가지 않음: %s" % s["roster"][1])
	await _shot("2b-대기석")
	await _drag_peek(_main.bench_center(0), _main.cell_center(1, 3))
	await _click(_main.bench_center(0))
	await _click(_main.cell_center(1, 3))
	s = _main.state()
	_expect(s["roster"][1] == Vector2i(1, 3), "대기석에서 전장으로 올라가지 않음: %s" % s["roster"][1])
	await _synergy_shots()

	_expect(not _main.btn_reset.disabled, "유닛을 옮겼는데 배치 초기화가 꺼져 있음")
	# 설치물: 상점에서 하나 사서(자동으로 놓이고 골라진 상태) 다른 칸으로 옮긴다.
	_main.run.gold += 20  # 검증용(설치물 + 유닛 한 장 + 정수 한 개)
	_main._refresh()
	await _click_button(_main._tabs.btn_tabs[2])
	await _shot("2h-상점")
	# v.0.23: 유닛 상점은 없어지고 하우스 팩 카운터가 됐다(유닛 카드가 있을 때만 사 본다)
	if not _main._tabs.btn_units.is_empty():
		var bench0: int = _main.run.roster.size()
		await _click_button(_main._tabs.btn_units[0])
		_expect(_main.run.roster.size() == bench0 + 1, "상점 유닛을 사도 대기석에 안 들어옴")
		await _shot("2h1-상점-산뒤")
	_expect(_main._tabs.btn_essence != null, "하우스 팩 탭에 정수 사기 창구가 없음")
	if _main._tabs.btn_essence != null:
		var ess0: int = _main.run.essence
		await _click_button(_main._tabs.btn_essence)
		_expect(_main.run.essence == ess0 + 1, "상점에서 정수를 사도 늘지 않음")
	# 72악마 교환: 부에르 재료 둘(본나이트·아크데빌)과 정수를 넣고 계약서 탭에서 부른다
	for t: String in ["boneknight", "archdevil"]:
		var fs: int = _main.run._free_bench_slot()
		if fs >= 0:
			_main.run.roster.append(_main.run._unit(t, 3, -1, fs))
	_main.run.essence += 4
	_main._refresh()
	await _click_button(_main._tabs.btn_tabs[3])
	await _click_button(_main._tabs.btn_demons[0])
	_expect(_main._tabs.sel_demon == "buer" and _main._tabs.btn_exchange != null and not _main._tabs.btn_exchange.disabled, "재료와 정수가 있는데 부에르 교환 버튼이 꺼져 있음")
	await _shot("2i-계약서-부에르")
	if _main._tabs.btn_exchange != null and not _main._tabs.btn_exchange.disabled:
		await _click_button(_main._tabs.btn_exchange)
		_expect(_main._tabs.confirm, "교환 버튼을 눌러도 확인 창이 안 뜸")
		await _shot("2j-교환-확인")
		await _click_button(_main._tabs.btn_ex_ok)
		await _frames(12)
		var got := false
		for u: Dictionary in _main.run.roster:
			got = got or u["type"] == "buer"
		_expect(got and not _main._tabs.covering(), "교환 뒤 부에르가 없거나 배치 탭으로 안 돌아옴")
		await _shot("2k-교환-뒤")
		await _click_button(_main.btn_detail)
		await _shot("2k1-부에르-상세")
		_expect(_main._tabs.btn_melt == null, "72악마 상세에 녹이기 버튼이 있음")
		await _click_button(_main._tabs.btn_back)
	# 녹이기: 대기석의 중급(홉고블린)을 골라 정보 카드의 녹이기 → 확인 창(잃는 것 먼저) → 정수 +1
	var mslot: int = _main.run._free_bench_slot()
	if mslot >= 0:
		_main.run.roster.append(_main.run._unit("hobgoblin", 5, -1, mslot))
		_main.selected = -1  # 고른 유닛이 있으면 대기석을 눌렀을 때 그 유닛이 옮겨 간다
		_main.sel_inst = -1
		_main._refresh()
		await _click(_main.bench_center(mslot))
		_expect(_main.btn_melt.visible and not _main.btn_melt.disabled, "중급 유닛 정보 카드에 녹이기가 없음")
		await _shot("2m-녹이기-카드")
		await _click_button(_main.btn_melt)
		_expect(_main._tabs.melt and _main._tabs.btn_melt_ok != null, "녹이기를 눌러도 확인 창이 안 뜸")
		await _shot("2m1-녹이기-확인")
		var n0: int = _main.run.roster.size()
		var me0: int = _main.run.essence
		await _click_button(_main._tabs.btn_melt_ok)
		await _frames(12)
		_expect(_main.run.roster.size() == n0 - 1 and _main.run.essence == me0 + 1 and not _main._tabs.covering(), "녹인 뒤 정수가 안 늘거나 배치로 안 돌아옴")
		await _shot("2m2-녹이기-뒤")
	await _click_button(_main._tabs.btn_tabs[2])
	# 설치물은 상점이 아니라 전리품·카드팩으로 얻는다(상점 첫 버튼은 카드팩): 하나 쥐여 준다
	var cell: Vector2i = _main.run._free_install_cell()
	_main.run.installs.append({"type": "tower", "c": cell.x, "r": cell.y, "paid": 0})
	_main.sel_inst = 0
	_main._refresh()
	_expect(_main.run.installs.size() == 1 and _main.sel_inst == 0, "설치물을 사도 놓이지 않음")
	await _click_button(_main._tabs.btn_tabs[0])
	_expect(_main._pop.visible and _main.btn_contract.visible, "설치물을 골랐는데 말풍선에 팔기 버튼이 없음")
	await _shot("2c-설치물")
	await _click(_main.cell_center(3, 5))
	_expect(_main.run.installs[0]["c"] == 3 and _main.run.installs[0]["r"] == 5, "설치물을 눌러 옮기지 못함")
	await _click_button(_main.btn_fight)
	_expect(_main.state()["phase"] == "battle", "전투 시작 버튼이 눌리지 않음")
	# 전투 시간으로 기다린다(실제 시간으로 기다리면 느린 기계에서 1층이 먼저 끝나 결과 창이 버튼을 가린다).
	var waited0 := 0
	while _main.state()["phase"] == "battle" and _main.run.battle.time_left() > 58.4 and waited0 < 600:
		await process_frame
		waited0 += 1
	await _click_button(_main.btn_pause)
	_expect(_main.paused, "멈춤 버튼이 눌리지 않음")
	await _shot("3-전투")
	await _click_button(_main.btn_speeds[2])
	_expect(_main.speed_idx == 2, "배속 버튼이 눌리지 않음")
	await _click_button(_main.btn_pause)
	_expect(not _main.paused, "멈춤을 풀지 못함")
	_main.debug_speed = 4.0  # 검증 시간을 줄이려고 더 빨리 돌린다

	# 한 판이 끝날 때까지(패배 또는 완주) 계속 진행한다.
	var first_win := true
	var mid_shot := false
	for i in 40:
		var waited := 0
		while _main.state()["phase"] == "battle" and waited < 3600:
			await process_frame
			waited += 1
		s = _main.state()
		if not s["phase"] in ["won", "lost"]:
			break
		await _frames(3)
		if first_win and not _main.btn_choices.is_empty():
			_expect(_main.btn_result.disabled, "전리품을 고르기 전인데 다음 층 버튼이 켜져 있음")
			await _click_button(_main.btn_choices[1])
			await _shot("4-결과")
			await _click_button(_main.btn_record)  # 판 기록: 순위표 + 누적 그래프
			await _frames(3)
			_expect(_main._record.visible, "판 기록 버튼을 눌러도 판 기록이 안 열림")
			await _shot("4r-판기록")
			await _click(_main._record.close_rect().get_center())
			await _frames(3)
			_expect(not _main._record.visible, "판 기록 닫기가 안 됨")
			first_win = false
		if not _main.btn_choices.is_empty():  # 전리품 카드(♣♦♥, 유닛 없음): 고르면 가방·설치물·퍽으로 들어간다
			var before: int = _main.state()["roster"].size()
			await _click_button(_main.btn_choices[i % _main.btn_choices.size()])
			await _click_button(_main.btn_result)
			_expect(_main.run.choices.is_empty() and _main.state()["roster"].size() == before, "전리품 카드를 골라도 받지 않거나 유닛이 늘어남")
		else:
			await _click_button(_main.btn_result)
		await _yacht(i == 0)
		if i == 0:
			await _merge()
		if not _ritual_done:
			_main.run.lives = int(Data.balance()["run"]["lives"])  # 검증용: 판정패가 쌓여도 10층 계승 의식 화면까지 간다
		await _drain_packs()  # v.0.23: 보스 뒤 간부 금고 팩 창이 새 맵 정비를 덮는다
		await _click_button(_main.btn_fight)
		if not mid_shot and _main.state()["floor"] >= 5:
			mid_shot = true
			await _frames(45)
			await _shot("3b-전투중반")
	await _frames(20)
	await _shot("5-완주" if s["phase"] == "clear" else "5-등반종료")
	_expect(s["phase"] in ["over", "clear"], "판이 끝나지 않음: %s" % s["phase"])
	var last_floor: int = s["floor"]

	await _click_button(_main.btn_result)  # 런 끝 → 메인 화면(VIP 테이블) 정산서
	await _frames(90)
	_expect(_main._vip != null and _main._vip.is_visible_in_tree(), "런이 끝나도 메인 화면(정산서)으로 안 돌아감")
	await _shot("5b-정산서")
	_main._on_climb({})
	await _frames(5)
	s = _main.state()
	_expect(s["phase"] == "deploy" and s["floor"] == 1, "다시 오르기가 1층 배치로 돌아가지 않음")
	_finish(last_floor)


## 요트: 첫 층에서는 잭팟을 1 걸고, 굴리고, 주사위 하나를 고정해 다시 굴린 뒤 받는다.
func _yacht(first: bool) -> void:
	_expect(_main.state()["phase"] == "yacht", "결과 다음이 요트가 아님: %s" % _main.state()["phase"])
	if _main.state()["phase"] != "yacht":
		return
	if first:
		await _shot("4b-요트-굴리기전")
		await _click_button(_main.btn_table)
		_expect(_main._ytable.visible, "족보표 보기를 눌러도 족보표 화면이 안 뜸")
		await _shot("4e-요트-족보표")
		await _click_button(_main.btn_table_back)
		_expect(not _main._ytable.visible, "족보표에서 주사위로 돌아오지 않음")
		await _click_button(_main.btn_bet_up)
		_expect(_main.run.yacht.bet == 1, "잭팟 + 버튼이 눌리지 않음")
	await _click_button(_main.btn_roll)
	_expect(_main.run.yacht.rolled == 1, "굴리기 버튼이 눌리지 않음")
	if _main.run.yacht.can_roll():
		await _click(_main._dice[0].get_global_rect().get_center())
		_expect(_main.run.yacht.held[0], "주사위를 눌러도 고정되지 않음")
		if first:
			await _shot("4c-요트-고정")
		await _click_button(_main.btn_roll)
	if first:
		await _shot("4d-요트-굴린뒤")
	await _click_button(_main.btn_take)
	if _main.state()["phase"] == "ritual":
		await _ritual()
		return
	_expect(_main.state()["phase"] == "deploy", "받기 뒤 정비 화면으로 가지 않음")


var _ritual_done := false

## 계승 의식: 가진 것 둘을 칸에 올리고, 살 수 있는 퍽이 있으면 사고, 마친다. 그 뒤 새 맵 띠와 이어하기를 본다.
func _ritual() -> void:
	var rt = _main._ritual
	_expect(rt.visible, "보스 요트 뒤에 계승 의식 화면이 안 뜸")
	# 디버그 패널(960 검증에서 켬)이 계승 의식의 가진 것 칸을 가려서, 의식 동안은 접는다
	var dbg: bool = _main.debug_on
	_main.debug_on = false
	_main._debug.visible = false
	await _frames(3)
	await _shot("6-계승의식")
	var kept0: int = _main.run.keep.size()
	await _click_button(rt.btn_items[0])
	_expect(_main.run.keep.size() == kept0 + 1, "가진 것을 눌러도 계승 칸에 안 올라감")
	if rt.btn_items.size() > 1:
		await _click_button(rt.btn_items[1])
	await _shot("6a-계승-데려갈것")
	await _click_button(rt.btn_next)
	_expect(rt.step == 2, "다음을 눌러도 둘째 단계로 안 감")  # 퍽은 이제 카드팩에서(간부 금고 팩)
	for b: Button in rt.btn_perks:
		if not b.disabled:
			var g: int = _main.run.gold
			await _click_button(b)
			_expect(_main.run.gold < g, "퍽 사기 버튼이 눌리지 않음")
			break
	await _shot("6b-계승-고름")
	await _click_button(rt.btn_finish)
	if _main.state()["phase"] == "ritual":  # 빈 칸이 있으면 한 번 묻는다
		await _shot("6c-계승-빈칸확인")
		await _click_button(rt.btn_finish)
	_expect(_main.state()["phase"] == "deploy" and rt.banner.visible, "의식을 마쳐도 새 맵 정비와 소개 띠가 안 뜸")
	_expect(FileAccess.file_exists(_main.save_path), "새 맵에서 저장되지 않음")
	await _frames(3)
	await _shot("7-새맵")
	# 그만하기 → 타이틀의 이어하기 → 같은 층으로 돌아온다
	var fl: int = _main.state()["floor"]
	await _click_button(rt.btn_quit)
	await _frames(40)
	_expect(_main._vip_continue.visible, "저장본이 있는데 메인 화면에 이어하기가 없음")
	await _shot("1b-타이틀-이어하기")
	await _click_button(_main._vip_continue)
	_expect(_main.state()["phase"] == "deploy" and _main.state()["floor"] == fl, "이어하기가 저장한 층으로 돌아오지 않음")
	await _click(Vector2(620, 300))
	_expect(not rt.banner.visible, "소개 띠를 눌러도 접히지 않음")
	_main.debug_on = dbg
	_ritual_done = true


## 승급: 전장 첫 유닛과 같은 종류를 다른 눈으로 대기석에 넣고, 겹쳐서 눈을 골라 승급한다.
func _merge() -> void:
	var run = _main.run
	var slot: int = run._free_bench_slot()
	if slot < 0:  # 상점·교환 검사로 대기석이 찼으면 하나 비운다(검증용)
		var last: int = run.unit_at(-1, Run.bench_slots() - 1)
		if last >= 0:
			run.roster.remove_at(last)
			run._save_layout()
		slot = run._free_bench_slot()
	_expect(slot >= 0, "승급 검사용 대기석 빈칸이 없음")
	if slot < 0:
		return
	var target: Dictionary = run.roster[0]
	var type: String = target["type"]
	var pip: int = target["pip"] % 6 + 1
	run.roster.append(run._unit(type, pip, -1, slot))
	_main._refresh()
	var before: int = run.roster.size()
	await _click(_main.bench_center(slot))
	_expect(_main.btn_contract.visible and not _main.btn_contract.disabled, "결사 유닛을 골랐는데 혼 계약 버튼이 안 보이거나 꺼져 있음")
	await _shot("2b2-결사-계약버튼")
	await _click(_main.cell_center(target["c"], target["r"]))
	_expect(_main._merge.visible, "같은 유닛에 겹쳐도 승급 창이 안 뜸")
	if not _main._merge.visible:
		return
	_expect(_main.btn_merge_ok.disabled, "눈을 고르기 전인데 승급 버튼이 켜져 있음")
	await _shot("2c-승급-고르기")
	await _click_button(_main.btn_merge_pips[1])
	_expect(not _main.btn_merge_ok.disabled, "눈을 골라도 승급 버튼이 안 켜짐")
	await _shot("2d-승급-고름")
	await _click_button(_main.btn_merge_ok)
	_expect(run.roster.size() == before - 1, "승급 뒤 유닛 수가 줄지 않음")
	_expect(not _main._merge.visible, "승급 뒤 창이 닫히지 않음")
	await _shot("2e-승급-뒤")


## 대기석 기물을 반쯤 끌어 둔 채 기물이 손을 따라오는지 보고, 놓는다.
func _drag_peek(from: Vector2, to: Vector2, label: String = "2b1-대기석-끌기") -> void:
	var fp := root.get_final_transform() * from
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = fp
	press.global_position = fp
	root.push_input(press)
	await _frames(2)
	var mid := to  # 전장 칸 위에서 멈춰 바닥 표시(사거리·스킬)까지 본다
	for k in 6:
		var m := InputEventMouseMotion.new()
		var p := root.get_final_transform() * from.lerp(mid, (k + 1) / 6.0)
		m.position = p
		m.global_position = p
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m)
		await _frames(2)
	_expect(_main._ghost.visible and _main._dragging, "대기석 기물을 끌어도 기물이 따라오지 않음")
	_expect(_main._drag_tip.visible, "끄는 동안 사거리 한 줄이 안 뜸")
	_expect(_main._drop_ghost.visible, "끄는 동안 놓일 칸에 빨간 실루엣이 안 뜸")
	await _shot(label)
	var tp := root.get_final_transform() * to
	var m2 := InputEventMouseMotion.new()
	m2.position = tp
	m2.global_position = tp
	m2.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(m2)
	await _frames(2)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = tp
	rel.global_position = tp
	root.push_input(rel)
	await _frames(3)
	_expect(not _main._ghost.visible, "놓은 뒤에도 끌던 기물이 남아 있음")


func _finish(last_floor: int) -> void:
	print("[%s] 끝난 층: %d, 계승 의식 %s" % [_tag, last_floor, "거침" if _ritual_done else "못 감"])
	if _problems.is_empty():
		print("[%s] 글자 넘침 0개, 버튼 동작 정상" % _tag)
	else:
		print("[%s] 문제 %d건\n%s" % [_tag, _problems.size(), "\n".join(_problems)])
	quit(0 if _problems.is_empty() else 1)


## 시너지 목록(와이어프레임 v0.7): 목록 · 상세 · 끌 때 +1 · 버퍼 3 왕관 · 왕관 옮기기. 검증용 편성을 잠깐 꾸몄다가 되돌린다.
func _synergy_shots() -> void:
	var run = _main.run
	var saved: Array = run.roster.duplicate(true)
	var sb: int = run.slots_bought
	run.roster.clear()
	for it: Array in [["goblin", 3, 0], ["hobgoblin", 2, 3], ["boneknight", 3, 4], ["furling", 3, 2], ["piper", 0, 2], ["drummer", 1, 4], ["bandmaster", -1, 0]]:
		run.roster.append(run._unit(it[0], 3, it[1], it[2]))
	run.slots_bought = 4
	_main.selected = -1
	_main._refresh()
	await _frames(3)
	_expect(_main._syn.visible and _main._syn.get_child_count() > 4, "배치 탭 왼쪽에 시너지 목록이 안 뜸")
	await _shot("2s-시너지-목록")
	_main._syn_hover = "buffer"
	_main._build_pop()
	_main._drag_layer.queue_redraw()
	await _frames(3)
	_expect(_main._pop.visible, "시너지 줄을 올려도 상세가 안 뜸")
	await _shot("2s1-시너지-상세")
	_main._syn_hover = ""
	_main._refresh()
	await _drag_peek(_main.bench_center(0), _main.cell_center(0, 0), "2s2-끌기-더하기1")
	await _frames(3)
	_expect(run.crown_active() and run.crown_index() >= 0, "버퍼 3인데 왕관이 없음")
	_main._refresh()
	await _frames(3)
	await _shot("2s3-왕관")
	_expect(run.crown_index() == 1, "왕관이 버퍼 아닌 가장 센 아군(홉고블린)에게 가지 않음 (%d)" % run.crown_index())
	# 왕관을 끌어 본나이트(3,4)에게
	var cp: Vector2 = root.get_final_transform() * _main._crown_pos(run.crown_index())
	var tp: Vector2 = root.get_final_transform() * _main.cell_center(3, 4)
	var pr := InputEventMouseButton.new()
	pr.button_index = MOUSE_BUTTON_LEFT
	pr.pressed = true
	pr.position = cp
	pr.global_position = cp
	root.push_input(pr)
	await _frames(2)
	for k in 5:
		var mm := InputEventMouseMotion.new()
		mm.position = cp.lerp(tp, (k + 1) / 5.0)
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mm)
		await _frames(2)
	var rl := InputEventMouseButton.new()
	rl.button_index = MOUSE_BUTTON_LEFT
	rl.pressed = false
	rl.position = tp
	rl.global_position = tp
	root.push_input(rl)
	await _frames(3)
	_expect(run.crown_index() == 2, "왕관을 끌어 옮기지 못함 (%d)" % run.crown_index())
	await _shot("2s4-왕관-옮김")
	run.roster.clear()
	for u: Dictionary in saved:
		run.roster.append(u)
	run.slots_bought = sb
	_main._refresh()
	await _frames(2)
