extends Control
## 정비 단계의 위쪽 탭과 그 화면들(와이어프레임 v0.5: /mnt/project-files/ui/wireframes-v0.5.html).
## 배치 · 정찰 · 상점 · 계약서 · 성좌 · 족보, 그리고 배치 말풍선의 "상세"로 여는 유닛 상세.
## 원칙: 한 화면 = 한 가지 일. 배치 탭은 전장 그 자체라 여기서는 탭 줄만 그리고,
## 나머지 탭과 유닛 상세는 전장을 덮는 한 장짜리 화면이다. 전투 시작은 배치 탭에만 있다.
## 그리기 도구(_label, _button, _chip, _roster_card …)는 main.gd 것을 빌려 쓴다. 규칙은 전부 run.gd에 있다.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Run := preload("res://src/logic/run.gd")
const Battle := preload("res://src/logic/battle.gd")
const Yacht := preload("res://src/logic/yacht.gd")
const Art := preload("res://src/ui/art.gd")

const DEPLOY := 0
const SCOUT := 1
const SHOP := 2
const CONTRACT := 3
const PATRON := 4
const BOOK := 5
const TAB_KEYS := ["tab.deploy", "tab.scout", "tab.shop", "tab.contract", "tab.patron", "tab.book"]
const BOOK_KEYS := ["book.tabCombo", "book.tabYacht", "book.tabPips"]
const COMBOS := ["pair", "triple", "fullhouse", "straight", "yacht"]
const TOP := 124.0  # 탭 화면이 시작하는 높이(HUD + 탭 줄 아래)


## 큰 초상(정찰 카드, 유닛 상세). 아군은 오른쪽, 적은 왼쪽을 본다.
class Pic:
	extends Control
	var kind := ""
	var enemy := false

	func _draw() -> void:
		draw_style_box(T.box(Color(T.INK, 0.9), T.BLOOD if enemy else T.STONE_2), Rect2(Vector2.ZERO, size))
		Art.draw_portrait(self, kind, Rect2(Vector2(8, 8), size - Vector2(16, 16)), enemy, Color.WHITE, enemy)


var host: Control  # main.gd
var tab := DEPLOY
var detail := false  # 유닛 상세(배치 탭 위에 덮는 화면)
var book_sub := 0
var btn_tabs: Array[Button] = []
var btn_buys: Array[Button] = []
var btn_back: Button  # 유닛 상세의 "← 배치로"
var btn_pact: Button  # 유닛 상세의 주 버튼(혼 계약) 또는 설치물 팔기
var btn_books: Array[Button] = []
var page: Control
var _bar: Control
var _body: Control


func setup(main: Control) -> void:
	host = main
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	for i in TAB_KEYS.size():
		var b: Button = host._button(_bar, "small", Vector2(32 + i * 104, 80))
		b.custom_minimum_size = Vector2(96, 38)
		b.size = Vector2(96, 38)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: open(i))
		btn_tabs.append(b)
	var hint: Label = host._label(_bar, Data.t("tab.keys"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(848, 92))
	hint.size = Vector2(400, 16)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	page = Control.new()
	page.position = Vector2(0, TOP)
	page.size = Vector2(1280, 720 - TOP)
	page.mouse_filter = Control.MOUSE_FILTER_STOP  # 전장을 덮는다: 뒤의 전장·대기석은 눌리지 않는다
	add_child(page)
	var bg := ColorRect.new()
	bg.color = T.INK  # 불투명: 뒤의 전장·대기석이 비치면 "한 화면 한 가지"가 깨진다
	bg.size = page.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(bg)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_body)
	visible = false


## 탭을 연다. 배치 탭으로 가면 유닛 상세도 닫는다.
func open(i: int) -> void:
	if host.run == null or host.run.phase != "deploy":
		return
	if i != tab or detail:
		host._sfx.play("click")
	tab = i
	detail = false
	host._refresh()


## 배치 말풍선의 "상세": 고른 유닛(또는 설치물)을 한 화면으로.
func open_detail() -> void:
	tab = DEPLOY
	detail = true
	host._sfx.play("click")
	host._refresh()


## 전장을 덮는 화면이 떠 있는가(배치 탭의 전장·버튼을 숨길 때 쓴다).
func covering() -> bool:
	return visible and (tab != DEPLOY or detail)


func refresh() -> void:
	var run = host.run
	visible = run != null and run.phase == "deploy"
	if not visible:
		tab = DEPLOY
		detail = false
		return
	if detail and host.selected < 0 and host.sel_inst < 0:
		detail = false
	_style_tabs(run)
	page.visible = covering()
	_clear(_body)
	btn_buys.clear()
	btn_books.clear()
	btn_back = null
	btn_pact = null
	if not page.visible:
		return
	if detail:
		_build_detail(run)
		return
	match tab:
		SCOUT:
			_build_scout(run)
		SHOP:
			_build_shop(run)
		CONTRACT:
			_build_soon("contract.title", "contract.soon")
		PATRON:
			_build_soon("patron.title", "patron.soon")
		BOOK:
			_build_book(run)


## 지금 탭은 채워서, 빨간 숫자는 "지금 할 수 있는 것" 수(상점: 살 수 있는 상품).
func _style_tabs(run) -> void:
	var counts := [0, 0, 0, 0, 0, 0]
	for i in run.shop.size():
		if run.can_buy(i):
			counts[SHOP] += 1
	for i in btn_tabs.size():
		var b := btn_tabs[i]
		for c in b.get_children():
			b.remove_child(c)
			c.queue_free()
		T.style_button(b, "small")
		b.text = Data.t(TAB_KEYS[i])
		b.add_theme_font_override("font", T.FONT_BODY_BOLD)
		if i == tab:
			for st: String in ["normal", "hover", "pressed"]:
				var on := T.box(T.GOLD, T.GOLD_BRIGHT)
				on.content_margin_left = T.U * 1.5
				on.content_margin_right = T.U * 1.5
				b.add_theme_stylebox_override(st, on)
			for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(fc, T.INK)
		if counts[i] > 0:
			host._chip(b, str(counts[i]), Vector2(80, -7), T.BLOOD, T.BONE)


# ---------------------------------------------------------------- 정찰

func _build_scout(run) -> void:
	var r: Dictionary = Data.balance()["run"]
	var per := int(r["floorsPerMap"])
	var in_map: int = (run.floor_no - 1) % per + 1
	host._label(_body, Data.t("scout.title"), T.FONT_TITLE, 24, T.BONE, Vector2(32, 10))
	var boss := Data.t("hud.bossFloor") if in_map == per else Data.t("hud.toBoss", {"n": per - in_map})
	var rule: Label = host._label(_body, Data.t("info.rule", {"sec": int(Data.balance()["battle"]["timeLimitSec"])}) + " · " + boss, T.FONT_BODY, 13, T.BONE_DIM, Vector2(220, 18))
	rule.size = Vector2(1028, 18)
	rule.clip_text = true
	var bands := [0, 0, 0]
	for e: Dictionary in run.enemies:
		bands[Battle.band_of(int(e["intel"]))] += 1
	host._label(_body, Data.t("scout.enemies", {"n": run.enemies.size(), "bands": Data.t("info.bands", {"a": bands[0], "b": bands[1], "c": bands[2]})}), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(32, 52))
	var shown: int = mini(run.enemies.size(), 6)
	for i in shown:
		var e: Dictionary = run.enemies[i]
		var type: String = e["type"]
		var card := _panel(_body, Rect2(32 + (i % 3) * 312, 80 + (i / 3) * 236, 300, 226), T.STONE_2)
		var pic := Pic.new()
		pic.kind = type
		pic.enemy = true
		pic.position = Vector2(12, 12)
		pic.size = Vector2(110, 120)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)
		var info: Dictionary = Data.balance()["units"][type]
		host._label(card, Data.t("unit.%s.name" % type), T.FONT_TITLE, 18, T.BONE, Vector2(136, 14))
		host._label(card, Data.t("role." + info["role"]), T.FONT_BODY, 13, T.BONE_DIM, Vector2(136, 44))
		host._label(card, host._intel_text(int(e["intel"])), T.FONT_BODY_BOLD, 14, T.BLOOD_BRIGHT, Vector2(136, 70))
		var d: Label = host._label(card, Data.t("intel.desc.%d" % Battle.band_of(int(e["intel"]))), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 144))
		_wrap(d, 272, 70)
	if run.enemies.size() > shown:
		host._label(_body, Data.t("scout.more", {"n": run.enemies.size() - shown}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(32, 554))
	# 오른쪽: 내 설치물이 이 층 적과 어떻게 걸리는가
	var mine := _panel(_body, Rect2(968, 80, 280, 462), T.STONE_2)
	host._label(mine, Data.t("scout.mine"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	if run.installs.is_empty():
		_wrap(host._label(mine, Data.t("scout.mineNone"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 44)), 252, 40)
	for i in mini(run.installs.size(), 6):
		var it: Dictionary = run.installs[i]
		host._label(mine, Data.t("inst.%s.name" % it["type"]), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(14, 44 + i * 64))
		_wrap(host._label(mine, _inst_now(run, it["type"]), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 66 + i * 64)), 252, 34)
	host._label(_body, Data.t("scout.note"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(32, 568))


## 설치물이 이번 층에서 하는 일 한 줄. 가시 함정은 적 지능 구간별로 밟는 수를 센다.
func _inst_now(run, type: String) -> String:
	if type == "spikes":
		var bands := [0, 0, 0]
		for e: Dictionary in run.enemies:
			bands[Battle.band_of(int(e["intel"]))] += 1
		return Data.t("sel.spikes", {"a": bands[0], "b": bands[1], "c": bands[2]})
	return Data.t("inst.%s.short" % type)


# ---------------------------------------------------------------- 상점

## 금화를 쓰는 곳은 여기 한 곳(혼 계약 빼고). 칸마다 가로 한 줄.
func _build_shop(run) -> void:
	var row := _panel(_body, Rect2(32, 12, 1216, 160), T.STONE_2)
	host._label(row, Data.t("shop.rowInst"), T.FONT_TITLE, 18, T.BONE, Vector2(18, 14))
	host._label(row, Data.t("shop.rowInstSub", {"n": int(Data.balance()["installs"]["shopSlots"]), "a": run.installs.size(), "b": run.install_limit()}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(18, 44))
	if run.shop.is_empty():
		host._label(row, Data.t("shop.empty"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(220, 64))
	for i in run.shop.size():
		var type: String = run.shop[i]
		var ok: bool = run.can_buy(i)
		var card := _panel(row, Rect2(200 + i * 272, 14, 260, 132), T.GOLD if ok else T.STONE_2)
		var mark: Control = host.new_inst_mark(type)
		mark.position = Vector2(12, 12)
		mark.size = Vector2(56, 56)
		card.add_child(mark)
		host._label(card, Data.t("inst.%s.name" % type), T.FONT_TITLE, 16, T.GOLD_BRIGHT if ok else T.BONE, Vector2(80, 12))
		host._label(card, Data.t("shop.price", {"n": Run.install_cost(type)}), T.FONT_BODY_BOLD, 13, T.BONE, Vector2(80, 40))
		var why := ""
		if not ok:
			if run.installs.size() >= run.install_limit():
				why = Data.t("shop.full")
			elif run.gold < Run.install_cost(type):
				why = Data.t("shop.poor")
			else:
				why = Data.t("shop.noCell")
		host._label(card, why, T.FONT_BODY_BOLD, 12, T.BLOOD_BRIGHT, Vector2(160, 41))
		_wrap(host._label(card, Data.t("inst.%s.desc" % type), T.FONT_BODY, 12, T.BONE_DIM, Vector2(12, 78)), 236, 48)
		card.modulate.a = 1.0 if ok else 0.6
		var b := _hit(row, card.position, card.size)
		b.disabled = not ok
		b.pressed.connect(func() -> void:
			if host.run.buy(i):
				host._sfx.play("coin")
				host.sel_inst = host.run.installs.size() - 1
				host.selected = -1
			host._refresh())
		btn_buys.append(b)
	_wrap(host._label(row, Data.t("shop.placed"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(760, 60)), 440, 40)
	# 아직 없는 칸: 자리만 보여 준다(와이어프레임 v0.5에서 정한 줄 순서)
	var soon := [["shop.rowItems", Data.t("shop.rowItemsSub")], ["shop.rowSlots", Data.t("shop.rowSlotsSub", {"n": host.run.deploy_slots()})]]
	for n in soon.size():
		var p := _panel(_body, Rect2(32, 184 + n * 92, 1216, 82), T.STONE_2)
		p.modulate.a = 0.55
		host._label(p, Data.t(soon[n][0]), T.FONT_TITLE, 18, T.BONE, Vector2(18, 12))
		host._label(p, soon[n][1], T.FONT_BODY, 12, T.BONE_DIM, Vector2(18, 44))
		host._label(p, Data.t("shop.soon"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(220, 30))


# ---------------------------------------------------------------- 계약서 · 성좌(자리만)

func _build_soon(title: String, body: String) -> void:
	var p := _panel(_body, Rect2(240, 100, 800, 190), T.STONE_2)
	host._label(p, Data.t(title), T.FONT_TITLE, 24, T.BONE, Vector2(28, 22))
	_wrap(host._label(p, Data.t(body), T.FONT_BODY, 14, T.BONE_DIM, Vector2(28, 72)), 744, 80)


# ---------------------------------------------------------------- 족보(도감)

func _build_book(run) -> void:
	for i in BOOK_KEYS.size():
		var b: Button = host._button(_body, "small", Vector2(32 + i * 212, 10))
		b.custom_minimum_size = Vector2(204, 36)
		b.size = Vector2(204, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.text = Data.t(BOOK_KEYS[i])
		if i == book_sub:
			for st: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, T.box(T.BONE, T.BONE))
			for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(fc, T.INK)
		b.pressed.connect(func() -> void:
			book_sub = i
			host._sfx.play("click")
			host._refresh())
		btn_books.append(b)
	match book_sub:
		0:
			_book_combos(run)
		1:
			_book_yacht(run)
		2:
			_book_pips(run)


## 한 줄짜리 도감 칸. lit이면 금색으로 칠한다.
func _book_row(y: float, h: float, lit: bool, cols: Array, tag: String) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", T.box(T.GOLD if lit else T.INK_2, T.GOLD_BRIGHT if lit else T.STONE_2))
	p.position = Vector2(32, y)
	p.size = Vector2(1216, h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(p)
	var xs := [20.0, 260.0, 560.0]
	for c in cols.size():
		var l: Label = host._label(p, cols[c], T.FONT_TITLE if c == 0 else T.FONT_BODY, 18 if c == 0 else 14, T.INK if lit else (T.BONE if c < 2 else T.BONE_DIM), Vector2(xs[c], 0))
		l.size = Vector2(xs[c + 1] - xs[c] - 12 if c + 1 < xs.size() else 420, h)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
	if tag != "":
		var t: Label = host._label(p, tag, T.FONT_BODY_BOLD, 13, T.INK if lit else T.GOLD_BRIGHT, Vector2(996, 0))
		t.size = Vector2(200, h)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _book_combos(run) -> void:
	host._label(_body, Data.t("book.comboNote"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(32, 60))
	var cb: Dictionary = Data.balance()["combos"]
	var slen: int = int(Data.balance()["perks"]["straight3Len"]) if run.has_perk("straight3") else int(cb["straightLen"])
	var need := {"pair": 2, "triple": 3, "fullhouse": 5, "straight": slen, "yacht": 5}
	var now: String = run.deploy_combo()["kind"]
	var texts := {
		"pair": [Data.t("book.pair"), Data.t("book.pair.need"), Data.t("book.pair.desc", {"pct": roundi((float(cb["pair"]) - 1.0) * 100.0)})],
		"triple": [Data.t("book.triple"), Data.t("book.triple.need"), Data.t("book.triple.desc", {"m": cb["triple"]})],
		"fullhouse": [Data.t("book.fullhouse"), Data.t("book.fullhouse.need"), Data.t("book.fullhouse.desc")],
		"straight": [Data.t("book.straight"), Data.t("book.straight.need", {"n": slen}), Data.t("book.straight.desc", {"pct": roundi(float(cb["straightCdCut"]) * 100.0)})],
		"yacht": [Data.t("book.yacht"), Data.t("book.yacht.need"), Data.t("book.yacht.desc", {"m": cb["yacht"]})],
	}
	for i in COMBOS.size():
		var k: String = COMBOS[i]
		var tag := ""
		if k == now:
			tag = Data.t("book.on")
		elif int(need[k]) > host.run.deploy_slots():
			tag = Data.t("book.needSlots", {"n": need[k]})
		_book_row(88 + i * 78, 68, k == now, texts[k], tag)


func _book_yacht(run) -> void:
	for i in range(1, Yacht.ORDER.size()):
		var k: String = Yacht.ORDER[i]
		var m: float = run.jackpot_mult(k)
		var mult := Data.t("yacht.multNone") if m <= 0.0 else Data.t("yacht.mult", {"n": str(int(m)) if m == floorf(m) else str(m)})
		_book_row(60 + (i - 1) * 74, 64, false, [Data.t("yacht.kind." + k), Data.t("yacht.reward." + k), mult], "")
	host._label(_body, Data.t("book.yachtNote"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(32, 508))


func _book_pips(run) -> void:
	host._label(_body, Data.t("book.pipsNote"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(32, 60))
	for p in range(1, 7):
		var have := 0
		for u: Dictionary in run.roster:
			if int(u["pip"]) == p or int(u["pip2"]) == p:
				have += 1
		_book_row(88 + (p - 1) * 72, 62, false, ["%d  %s" % [p, Data.t("pip.%d" % p)], Data.t("pip.%d.desc" % p)], Data.t("book.pipHave", {"n": have}) if have > 0 else "")


# ---------------------------------------------------------------- 유닛 상세

func _build_detail(run) -> void:
	btn_back = host._button(_body, "small", Vector2(32, 10))
	btn_back.custom_minimum_size = Vector2(150, 38)
	btn_back.size = Vector2(150, 38)
	btn_back.focus_mode = Control.FOCUS_NONE
	btn_back.text = Data.t("detail.back")
	btn_back.pressed.connect(func() -> void: open(DEPLOY))
	if host.sel_inst >= 0:
		_detail_inst(run, host.sel_inst)
		return
	var u: Dictionary = run.roster[host.selected]
	var type: String = u["type"]
	var info: Dictionary = Data.balance()["units"][type]
	var pic := Pic.new()
	pic.kind = type
	pic.position = Vector2(32, 60)
	pic.size = Vector2(340, 420)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(pic)
	var name_l: Label = host._label(_body, Data.t("unit.%s.name" % type), T.FONT_TITLE, 30, T.BONE, Vector2(400, 56))
	if not u["soul"]:
		host._chip(_body, Data.t("soul.pact"), Vector2(408 + name_l.get_minimum_size().x, 68), T.BLOOD, T.BONE)
	var line: String = info.get("line", type)
	host._label(_body, Data.t("detail.line", {"tier": Data.t("tier.%d" % int(info["tier"])), "role": Data.t("role." + info["role"]), "line": Data.t("unit.%s.name" % line)}), T.FONT_BODY, 14, T.BONE_DIM, Vector2(400, 100))
	# 수치와 스킬
	var st := _panel(_body, Rect2(400, 132, 420, 196), T.STONE_2)
	host._label(st, Data.t("detail.stats"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	host._label(st, Data.t("detail.statLine", {"hp": roundi(float(info["hp"])), "atk": roundi(float(info["atk"])), "range": "%.1f" % float(info["range"])}), T.FONT_BODY, 13, T.BONE, Vector2(14, 42))
	host._label(st, Data.t("detail.skill", {"name": Data.t("unit.%s.skill" % type), "cd": info["skill"]["cd"], "mult": info["skill"]["mult"]}), T.FONT_BODY, 13, T.BONE, Vector2(14, 66))
	host._label(st, host._intel_text(int(u["intel"])), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(14, 98))
	_wrap(host._label(st, Data.t("intel.desc.%d" % Battle.band_of(int(u["intel"]))), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 122)), 392, 60)
	# 주사위 눈
	var pp := _panel(_body, Rect2(832, 132, 416, 196), T.STONE_2)
	host._label(pp, Data.t("detail.pips"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	var y := 44.0
	if int(u["pip"]) <= 0:
		host._label(pp, Data.t("detail.noPip"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(14, y))
	for s: Array in [[u["pip"], u["boost"]], [u["pip2"], u["boost2"]]]:
		if int(s[0]) <= 0:
			continue
		host._label(pp, host._pip_text(int(s[0]), int(s[1])), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(14, y))
		_wrap(host._label(pp, Data.t("pip.%d.desc" % int(s[0])), T.FONT_BODY, 12, T.BONE, Vector2(120, y + 1)), 282, 36)
		y += 44.0
	var deployed: bool = int(u["c"]) >= 0
	var combo: Dictionary = run.deploy_combo()
	var ctext := Data.t("detail.comboOff")
	if deployed:
		ctext = Data.t("detail.comboIn", {"combo": Data.t("combo.none") if combo["kind"] == "none" else Data.t("combo." + combo["kind"], {"p": combo["p"], "q": combo["q"]})})
	_wrap(host._label(pp, ctext, T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 152)), 388, 34)
	# 갈 수 있는 곳: 승급 경로와 (나중에) 72악마 제물
	var pa := _panel(_body, Rect2(400, 340, 848, 140), T.STONE_2)
	host._label(pa, Data.t("detail.path"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	var nxt: String = info.get("next", "")
	if nxt != "" and Data.balance()["units"].has(nxt):
		host._label(pa, Data.t("detail.merge", {"a": Data.t("unit.%s.name" % type), "b": Data.t("unit.%s.name" % nxt), "tier": Data.t("tier.%d" % int(Data.balance()["units"][nxt]["tier"]))}), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(14, 46))
	else:
		host._label(pa, Data.t("detail.top"), T.FONT_BODY, 14, T.BONE, Vector2(14, 46))
	host._label(pa, Data.t("detail.demons"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 86))
	# 주 버튼: 결사일 때만 혼 계약
	if not u["soul"]:
		host._label(_body, Data.t("detail.soulNote"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(400, 524))
		btn_pact = host._button(_body, "primary", Vector2(848, 500))
		btn_pact.custom_minimum_size = Vector2(400, 72)
		btn_pact.size = Vector2(400, 72)
		btn_pact.text = Data.t("soul.buy", {"n": run.contract_cost(host.selected)})
		btn_pact.disabled = not run.can_contract(host.selected)
		btn_pact.pressed.connect(func() -> void:
			if host.run.contract(host.selected):
				host._sfx.play("contract")
			host._refresh())
	else:
		host._label(_body, Data.t("pop.kept"), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(400, 524))


func _detail_inst(run, i: int) -> void:
	var it: Dictionary = run.installs[i]
	var type: String = it["type"]
	var frame := _panel(_body, Rect2(32, 60, 340, 340), T.STONE_2)
	var mark: Control = host.new_inst_mark(type)
	mark.position = Vector2(40, 40)
	mark.size = Vector2(260, 260)
	frame.add_child(mark)
	host._label(_body, Data.t("inst.%s.name" % type), T.FONT_TITLE, 30, T.BONE, Vector2(400, 56))
	host._label(_body, Data.t("detail.inst") + " · " + Data.t("inst.%s.short" % type), T.FONT_BODY, 14, T.BONE_DIM, Vector2(400, 100))
	var p := _panel(_body, Rect2(400, 132, 848, 150), T.STONE_2)
	_wrap(host._label(p, Data.t("inst.%s.desc" % type), T.FONT_BODY, 14, T.BONE, Vector2(14, 14)), 820, 44)
	host._label(p, Data.t("detail.instNow"), T.FONT_BODY_BOLD, 13, T.BONE, Vector2(14, 72))
	host._label(p, _inst_now(run, type), T.FONT_BODY, 13, T.GOLD_BRIGHT, Vector2(14, 98))
	host._label(_body, Data.t("inst.hint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(400, 300))
	btn_pact = host._button(_body, "small", Vector2(400, 330))
	btn_pact.custom_minimum_size = Vector2(220, 44)
	btn_pact.size = Vector2(220, 44)
	btn_pact.text = Data.t("inst.sell", {"n": run.sell_value(i)})
	btn_pact.pressed.connect(func() -> void:
		if host.run.sell(i):
			host._sfx.play("click")
		host.sel_inst = -1
		detail = false
		host._refresh())


# ---------------------------------------------------------------- 도구

func _panel(parent: Node, rect: Rect2, edge: Color) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", T.box(T.INK_2, edge))
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _wrap(l: Label, w: float, h: float) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 0)
	l.size = Vector2(w, h)
	return l


func _hit(parent: Node, pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(b)
	return b


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
