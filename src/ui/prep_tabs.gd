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
const Inventory := preload("res://src/ui/inventory.gd")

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


## 큰 초상(정찰 카드, 유닛 상세). 아군은 오른쪽, 적은 왼쪽을 본다. 72악마는 금테.
class Pic:
	extends Control
	var kind := ""
	var enemy := false
	var dim := false

	func _draw() -> void:
		var named := Run.is_named(kind) if Data.balance()["units"].has(kind) else false
		draw_style_box(T.box(Color(T.INK, 0.9), T.BLOOD if enemy else (T.GOLD_BRIGHT if named else T.STONE_2), 2 if named else 1), Rect2(Vector2.ZERO, size))
		Art.draw_portrait(self, kind, Rect2(Vector2(8, 8), size - Vector2(16, 16)), enemy, Color(1, 1, 1, 0.35) if dim else Color.WHITE, enemy)


## 주사위 눈 한 면(카드 귀퉁이).
class PipDie:
	extends Control
	var pip := 0

	func _draw() -> void:
		if pip > 0:
			T.draw_pip(self, size / 2.0, pip, size.x / 2.0)
		else:
			draw_style_box(T.box(Color(T.INK, 0.6), T.STONE_2), Rect2(Vector2.ZERO, size))
			draw_string(T.FONT_BODY_BOLD, Vector2(size.x / 2.0 - 4.0, size.y / 2.0 + 5.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, T.BONE_DIM)


var host: Control  # main.gd
var tab := DEPLOY
var detail := false  # 유닛 상세(배치 탭 위에 덮는 화면)
var book_sub := 0
var btn_tabs: Array[Button] = []
var btn_buys: Array[Button] = []
var btn_back: Button  # 유닛 상세의 "← 배치로"
var btn_pact: Button  # 유닛 상세의 주 버튼(혼 계약) 또는 설치물 팔기
var btn_books: Array[Button] = []
var btn_units: Array[Button] = []  # 상점 유닛 카드
var btn_refresh: Button
var btn_slot: Button
var btn_demons: Array[Button] = []  # 계약서 악마 카드
var btn_exchange: Button
var btn_pin: Button
var btn_ex_ok: Button
var btn_ex_cancel: Button
var sel_demon := ""  # 계약서 탭에서 고른 72악마
var confirm := false  # 교환 확인 창이 떠 있는가
var melt := false  # 녹이기 확인 창이 떠 있는가(유닛 상세 위)
var btn_melt: Button  # 유닛 상세의 녹이기
var btn_melt_ok: Button
var btn_melt_cancel: Button
var btn_essence: Button  # 상점 정수 사기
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
	melt = false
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
	btn_units.clear()
	btn_demons.clear()
	btn_back = null
	btn_pact = null
	btn_refresh = null
	btn_slot = null
	btn_exchange = null
	btn_pin = null
	btn_ex_ok = null
	btn_ex_cancel = null
	btn_melt = null
	btn_melt_ok = null
	btn_melt_cancel = null
	btn_essence = null
	if tab != CONTRACT:
		confirm = false
	if not page.visible:
		return
	if not detail or host.selected < 0 or host.sel_inst >= 0 or not run.can_melt(host.selected):
		melt = false
	if detail:
		_build_detail(run)
		if melt:
			_build_melt(run, host.selected)
		return
	match tab:
		SCOUT:
			_build_scout(run)
		SHOP:
			_build_shop(run)
		CONTRACT:
			_build_contract(run)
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
	for i in run.units_shop.size():
		if run.can_buy_unit(i):
			counts[SHOP] += 1
	if run.can_buy_pack():
		counts[SHOP] += 1
	counts[CONTRACT] = run.demons_ready()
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
	var dm := [0, 0]
	for u: Dictionary in run.roster:
		if int(u["c"]) >= 0:
			dm[1 if str(Data.balance()["units"][u["type"]].get("dmg", "phys")) == "magic" else 0] += 1
	var mine_dmg: Label = host._label(_body, Data.t("scout.myDmg", {"p": dm[0], "m": dm[1]}), T.FONT_BODY, 13, T.GOLD_BRIGHT, Vector2(500, 52))
	mine_dmg.size = Vector2(440, 18)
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
		host._label(card, Data.t("role." + info["role"]) + " · " + Data.t("dmg." + str(info.get("dmg", "phys"))), T.FONT_BODY, 13, T.BONE_DIM, Vector2(136, 40))
		var k := float(e.get("scale", 1.0))
		var dv := roundi(float(info.get("def", 0)) * k)
		var rv := roundi(float(info.get("res", 0)) * k)
		host._label(card, Data.t("syn.armor", {"d": dv, "r": rv}), T.FONT_BODY, 12, T.BONE, Vector2(136, 62))
		var tip := Data.t("scout.tipMagic") if dv >= rv + 6 else (Data.t("scout.tipPhys") if rv >= dv + 6 else "")
		if tip != "":
			host._label(card, tip, T.FONT_BODY_BOLD, 12, T.GOLD_BRIGHT, Vector2(136, 80))
		host._label(card, host._intel_text(int(e["intel"])), T.FONT_BODY_BOLD, 14, T.BLOOD_BRIGHT, Vector2(136, 104))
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

## 금화를 쓰는 곳은 여기 한 곳(혼 계약 빼고). 칸마다 가로 한 줄(와이어프레임 v0.6): 유닛 · 출전 칸 · 설치물 · 카드팩(자리).
func _build_shop(run) -> void:
	_build_unit_row(run)
	_build_slot_row(run)
	_build_pack_row(run)


## 하우스 카드팩 줄: 8골드, 층당 3개, 한 팩에 1장. 사면 바로 깐다(팩 까기 창). 설치물은 이제 팩·전리품으로만.
func _build_pack_row(run) -> void:
	var row := _panel(_body, Rect2(32, 406, 1216, 182), T.STONE_2)
	host._label(row, Data.t("shop.rowPack"), T.FONT_TITLE, 18, T.BONE, Vector2(18, 12))
	_wrap(host._label(row, Data.t("shop.rowPackSub", {"n": run.packs_left(), "m": int(Data.balance()["packs"]["perFloor"])}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(18, 44)), 170, 90)
	var ok: bool = run.can_buy_pack()
	var card := _panel(row, Rect2(200, 12, 330, 156), T.GOLD if ok else T.STONE_2)
	var face := Inventory.CardFace.new()
	face.flip = 0.0
	face.card = {"rarity": 2 if run.golden_chip else 0}
	face.glow = 0.8 if run.golden_chip else 0.0
	face.position = Vector2(14, 14)
	face.size = Vector2(88, 128)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(face)
	host._label(card, Data.t("shop.packName"), T.FONT_TITLE, 17, T.GOLD_BRIGHT if ok else T.BONE, Vector2(118, 16))
	host._label(card, Data.t("shop.price", {"n": run.pack_cost()}), T.FONT_BODY_BOLD, 14, T.BONE if ok or run.packs_left() == 0 else T.BLOOD_BRIGHT, Vector2(260, 18))
	var odds: Array = Data.balance()["packs"]["rarity"]
	_wrap(host._label(card, Data.t("shop.packOdds", {"a": snappedf(float(odds[0]) * 100.0, 0.1), "b": snappedf(float(odds[1]) * 100.0, 0.1), "c": snappedf(float(odds[2]) * 100.0, 0.1)}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(118, 48)), 200, 40)
	var why := ""
	if run.packs_left() == 0:
		why = Data.t("shop.packOut")
	elif not ok:
		why = Data.t("shop.poor")
	host._label(card, why if why != "" else Data.t("shop.packBuy"), T.FONT_BODY_BOLD, 13, T.BLOOD_BRIGHT if why != "" else T.GOLD_BRIGHT, Vector2(118, 124))
	card.modulate.a = 1.0 if ok else 0.6
	var b := _hit(row, card.position, card.size)
	b.disabled = not ok
	b.pressed.connect(func() -> void: host._inv.buy_pack())
	btn_buys.append(b)
	# 오른쪽: 천장(칩 더미), 황금 칩, 설치물 안내
	var info := _panel(row, Rect2(548, 12, 652, 156), T.STONE_2)
	host._label(info, Data.t("shop.pity", {"n": run.pity_left()}), T.FONT_TITLE, 15, T.BONE, Vector2(16, 14))
	var pity_max := int(Data.balance()["packs"]["pity"])
	var stack := PityStack.new()
	stack.fill = 1.0 - float(run.pity_left()) / float(pity_max)
	stack.position = Vector2(16, 44)
	stack.size = Vector2(300, 22)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(stack)
	if run.golden_chip:
		host._label(info, Data.t("shop.goldenChip"), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(16, 76))
	else:
		host._label(info, Data.t("shop.goldenHint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(16, 76))
	_wrap(host._label(info, Data.t("shop.instNote", {"a": run.installs.size(), "b": run.install_limit()}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(16, 104)), 620, 40)
	_wrap(host._label(info, Data.t("shop.kinds"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(340, 16)), 296, 60)


## 천장까지 쌓인 칩 더미(가로 막대 대신 칩 25개).
class PityStack:
	extends Control
	var fill := 0.0

	func _draw() -> void:
		var n := 25
		var on := roundi(fill * n)
		for i in n:
			var x := 6.0 + i * 11.6
			var col := T.GOLD_BRIGHT if i < on else Color(T.STONE_2, 0.9)
			draw_circle(Vector2(x, size.y / 2.0), 5.0, col)
			draw_arc(Vector2(x, size.y / 2.0), 5.0, 0, TAU, 16, Color(T.INK, 0.8), 1.0)


func _build_unit_row(run) -> void:
	var row := _panel(_body, Rect2(32, 8, 1216, 282), T.STONE_2)
	host._label(row, Data.t("shop.rowUnits"), T.FONT_TITLE, 18, T.BONE, Vector2(18, 12))
	host._label(row, Data.t("shop.rowUnitsSub"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(80, 18))
	var free := 0
	for k in Run.bench_slots():
		if run.unit_at(-1, k) < 0:
			free += 1
	host._label(row, Data.t("shop.bench", {"a": Run.bench_slots() - free, "b": Run.bench_slots()}), T.FONT_BODY_BOLD, 13, T.BLOOD_BRIGHT if free == 0 else T.BONE, Vector2(870, 16))
	btn_refresh = host._button(row, "small", Vector2(990, 8))
	btn_refresh.custom_minimum_size = Vector2(210, 34)
	btn_refresh.size = Vector2(210, 34)
	btn_refresh.focus_mode = Control.FOCUS_NONE
	btn_refresh.text = Data.t("shop.refresh", {"n": run.refresh_cost()})
	btn_refresh.disabled = not run.can_refresh()
	btn_refresh.pressed.connect(func() -> void:
		if host.run.refresh_units():
			host._sfx.play("roll")
		host._refresh())
	var lin_on := bool(Data.balance()["lineage"]["enabled"])
	var deployed: Array = []
	for u: Dictionary in run.roster:
		if u["c"] >= 0:
			deployed.append(u)
	var lc := Battle.synergy_count(run.deployed_allies())
	for i in run.units_shop.size():
		var it: Dictionary = run.units_shop[i]
		var rect := Rect2(18 + i * 204, 52, 196, 218)
		if it["sold"]:
			var gone := _panel(row, rect, T.STONE_2)
			gone.modulate.a = 0.45
			var sl: Label = host._label(gone, Data.t("shop.sold"), T.FONT_BODY, 13, T.BONE_DIM)
			sl.size = rect.size
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			btn_units.append(null)
			continue
		var type: String = it["type"]
		var info: Dictionary = Data.balance()["units"][type]
		var own: int = run.owned_count(type)
		var ok: bool = run.can_buy_unit(i)
		var card := _panel(row, rect, T.GOLD_BRIGHT if own > 0 else (T.GOLD if ok else T.STONE_2))
		if own > 0:
			card.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT, 2))
		var pic := Pic.new()
		pic.kind = type
		pic.position = Vector2(10, 8)
		pic.size = Vector2(176, 100)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)
		var die := PipDie.new()
		die.pip = int(it["pip"])
		die.position = Vector2(156, 14)
		die.size = Vector2(24, 24)
		die.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(die)
		host._label(card, Data.t("unit.%s.name" % type), T.FONT_TITLE, 16, T.BONE, Vector2(10, 112))
		var price: Label = host._label(card, Data.t("shop.price", {"n": it["cost"]}), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT if run.gold >= int(it["cost"]) else T.BLOOD_BRIGHT, Vector2(96, 116))
		price.size = Vector2(90, 18)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		host._label(card, Data.t("tier.%d" % int(info["tier"])) + " · " + host._syn_tags(type), T.FONT_BODY, 11, T.BONE_DIM, Vector2(10, 138))
		var own_text := Data.t("shop.first")
		if own > 0:
			var nxt: String = info.get("next", "")
			own_text = Data.t("shop.own", {"n": own, "next": Data.t("unit.%s.name" % nxt)}) if nxt != "" else Data.t("shop.ownTop", {"n": own})
		_wrap(host._label(card, own_text, T.FONT_BODY_BOLD, 11, T.GOLD_BRIGHT if own > 0 else T.BONE_DIM, Vector2(10, 158)), 176, 30)
		var low := Data.t("unit.%s.skillDesc" % type)
		var lights := false
		if lin_on:  # 출전시키면 시너지가 어떻게 바뀌나(켜지는 것만 금색)
			var la := Battle.synergy_count(run.deployed_allies(type))
			var parts: PackedStringArray = []
			for k: String in la:
				var a: int = int(lc[k]["n"])
				var bb: int = int(la[k]["n"])
				if bb == a and a == 0:
					continue
				if str(info.get("line", "")) != k and not (info.get("roles", []) as Array).has(k):
					continue
				var on := int(la[k]["level"]) > int(lc[k]["level"])
				lights = lights or on
				parts.append(Data.t("shop.synPart", {"name": host.syn_name(k), "a": a, "b": bb}) + (" " + Data.t("syn.lights") if on else ""))
			low = Data.t("shop.synergy", {"list": " · ".join(parts)})
		_wrap(host._label(card, low, T.FONT_BODY_BOLD if lights else T.FONT_BODY, 11, T.GOLD_BRIGHT if lights else T.BONE_DIM, Vector2(10, 178)), 176, 32)
		card.modulate.a = 1.0 if ok else 0.55
		var b := _hit(row, rect.position, rect.size)
		b.disabled = not ok
		b.tooltip_text = Data.t("shop.benchFull") if free == 0 else ""
		b.pressed.connect(func() -> void:
			if host.run.buy_unit(i):
				host._sfx.play("coin")
			host._refresh())
		btn_units.append(b)
	_wrap(host._label(row, Data.t("shop.mergeHint") if free > 0 else Data.t("shop.benchFull"), T.FONT_BODY, 12, T.BLOOD_BRIGHT if free == 0 else T.BONE_DIM, Vector2(1040, 60)), 160, 120)


func _build_slot_row(run) -> void:
	var row := _panel(_body, Rect2(32, 298, 1216, 100), T.STONE_2)
	host._label(row, Data.t("shop.rowSlots"), T.FONT_TITLE, 18, T.BONE, Vector2(18, 12))
	host._label(row, Data.t("shop.rowSlotsSub", {"n": run.deploy_slots()}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(18, 44))
	_essence_card(run, row)
	var cost: int = run.slot_cost()
	if cost < 0:
		host._label(row, Data.t("shop.slotMax"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(200, 40))
		return
	var ok: bool = run.can_buy_slot()
	var card := _panel(row, Rect2(200, 10, 330, 80), T.GOLD if ok else T.STONE_2)
	host._label(card, Data.t("shop.slotNext", {"n": run.deploy_slots() + 1}), T.FONT_TITLE, 16, T.GOLD_BRIGHT if ok else T.BONE, Vector2(12, 10))
	host._label(card, Data.t("shop.price", {"n": cost}), T.FONT_BODY_BOLD, 13, T.BONE if ok else T.BLOOD_BRIGHT, Vector2(240, 13))
	host._label(card, Data.t("shop.slotDesc", {"n": run.deploy_slots() + 1}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(12, 44))
	card.modulate.a = 1.0 if ok else 0.6
	btn_slot = _hit(row, card.position, card.size)
	btn_slot.disabled = not ok
	btn_slot.pressed.connect(func() -> void:
		if host.run.buy_slot():
			host._sfx.play("coin")
		host._refresh())
	var later: PackedStringArray = []
	var costs: Array = Data.balance()["shop"]["deployCosts"]
	for k in range(run.slots_bought + 1, costs.size()):
		later.append(Data.t("shop.slotLaterItem", {"n": int(Data.balance()["run"]["deploySlots"]) + k + 1, "g": int(costs[k])}))
	if not later.is_empty():
		host._label(row, Data.t("shop.slotLater", {"list": " · ".join(later)}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(552, 40))


## 출전 칸 줄 오른쪽의 공물 정수(층마다 한도).
func _essence_card(run, row: Panel) -> void:
	var ok: bool = run.can_buy_essence()
	var left: int = run.essence_left()
	var card := _panel(row, Rect2(870, 10, 330, 80), T.GOLD if ok else T.STONE_2)
	host._label(card, Data.t("shop.essTitle"), T.FONT_TITLE, 16, T.GOLD_BRIGHT if ok else T.BONE, Vector2(12, 10))
	host._label(card, Data.t("shop.price", {"n": run.essence_cost()}), T.FONT_BODY_BOLD, 13, T.BONE if ok or left == 0 else T.BLOOD_BRIGHT, Vector2(240, 13))
	var desc := Data.t("shop.essDesc", {"n": left}) if left > 0 else Data.t("shop.essOut", {"n": int(Data.balance()["shop"]["essencePerFloor"])})
	host._label(card, desc, T.FONT_BODY, 12, T.BONE_DIM, Vector2(12, 44))
	card.modulate.a = 1.0 if ok else 0.6
	btn_essence = _hit(row, card.position, card.size)
	btn_essence.disabled = not ok
	btn_essence.pressed.connect(func() -> void:
		if host.run.buy_essence():
			host._sfx.play("coin")
		host._refresh())


# ---------------------------------------------------------------- 계약서(72악마 조합식 도감)와 교환 확인

func _demon_status(run, id: String, st: Dictionary) -> String:
	if st["locked"]:
		return Data.t("contract.locked")
	for m: Dictionary in st["mats"]:
		var mt := str(m["type"])
		if int(m["idx"]) < 0 and Data.balance()["units"].has(mt) and Run.is_named(mt):
			return Data.t("contract.named", {"name": Data.t("unit.%s.name" % m["type"])})
	if st["ready"]:
		return Data.t("contract.ready")
	var parts: PackedStringArray = []
	if not st["essence_ok"]:
		parts.append(Data.t("contract.essLack", {"n": int(st["essence"]) - run.essence}))
	if int(st["have"]) < st["mats"].size():
		parts.append(Data.t("contract.mats", {"a": st["have"], "b": st["mats"].size()}))
	return " · ".join(parts)


func _recipe(id: String) -> String:
	var mats: Array = Run.demon_def(id)["mats"]
	return Data.t("contract.recipe", {"a": _mat_name(str(mats[0])), "b": _mat_name(str(mats[1]))})


## 재료 이름. "*tier2" = 아무 상급(봉인 공작).
static func _mat_name(m: String) -> String:
	return Data.t("contract.anyTier2") if m == "*tier2" else Data.t("unit.%s.name" % m)


func _build_contract(run) -> void:
	var ids: Array = Run.demon_types()
	if sel_demon == "" or not ids.has(sel_demon):
		sel_demon = ids[0]
		for id: String in ids:
			if run.demon_state(id)["ready"]:
				sel_demon = id
				break
	host._label(_body, Data.t("contract.essence", {"n": run.essence, "p": run.pins.size()}), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(32, 10))
	for i in ids.size():
		var id: String = ids[i]
		var st: Dictionary = run.demon_state(id)
		var d: Dictionary = Run.demon_def(id)
		var tight := ids.size() > 6  # 72악마가 7명 이상이면(봉인 공작) 그림을 줄여 세 줄에 담는다
		var dy := -52.0 if tight else 0.0
		var rect := Rect2(32 + (i % 3) * 206, 40 + (i / 3) * (182 if tight else 246), 196, 176 if tight else 236)
		var edge := T.GOLD_BRIGHT if id == sel_demon else (T.GOLD if st["ready"] else T.STONE_2)
		var card := _panel(_body, rect, edge)
		if id == sel_demon:
			card.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT, 3))
		var pic := Pic.new()
		pic.kind = id
		pic.dim = st["locked"]
		pic.position = Vector2(10, 10)
		pic.size = Vector2(176, 108 + dy)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)
		if run.pins.has(id):
			host._chip(card, "◆", Vector2(160, 14), T.GOLD, T.INK)
		host._label(card, Data.t("unit.%s.name" % id), T.FONT_TITLE, 17, T.BONE, Vector2(10, 124 + dy))
		host._label(card, Data.t("contract.cardSub", {"rank": Data.t("rank." + str(d["rank"])), "n": int(d["essence"])}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(10, 150 + dy))
		host._label(card, _recipe(id), T.FONT_BODY, 11, T.BONE_DIM, Vector2(10, 170 + dy))
		var status := _demon_status(run, id, st)
		if st["ready"]:
			host._chip(card, status, Vector2(10, 204 + dy), T.BLOOD, T.BONE)
		else:
			host._label(card, status, T.FONT_BODY_BOLD, 11, T.BONE_DIM if st["locked"] else T.GOLD, Vector2(10, 204 + dy))
		var b := _hit(_body, rect.position, rect.size)
		b.pressed.connect(func() -> void:
			sel_demon = id
			host._refresh())
		btn_demons.append(b)
	_build_demon_panel(run, sel_demon)
	if confirm:
		_build_confirm(run, sel_demon)


func _build_demon_panel(run, id: String) -> void:
	var st: Dictionary = run.demon_state(id)
	var d: Dictionary = Run.demon_def(id)
	var info: Dictionary = Data.balance()["units"][id]
	var p := _panel(_body, Rect2(660, 40, 588, 424), T.STONE_2)
	var pic := Pic.new()
	pic.kind = id
	pic.dim = st["locked"]
	pic.position = Vector2(14, 14)
	pic.size = Vector2(180, 186)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(pic)
	host._label(p, Data.t("unit.%s.name" % id), T.FONT_TITLE, 26, T.BONE, Vector2(210, 10))
	host._label(p, Data.t("contract.no", {"n": int(d["no"]), "rank": Data.t("rank." + str(d["rank"]))}) + " · " + Data.t("role." + info["role"]), T.FONT_BODY, 13, T.BONE_DIM, Vector2(210, 50))
	_wrap(host._label(p, Data.t("contract.always", {"line": Data.t("line." + str(info["line"]))}), T.FONT_BODY, 12, T.BONE, Vector2(210, 74)), 364, 20)
	_wrap(host._label(p, Data.t("contract.pips"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(210, 96)), 364, 34)
	var ub := _panel(p, Rect2(210, 132, 364, 68), T.GOLD)
	var kind := str(d["ult"]["kind"])
	host._label(ub, Data.t("contract.ult", {"name": Data.t("ult.%s.name" % kind)}), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(10, 8))
	_wrap(host._label(ub, Data.t("ult.%s.desc" % kind) + " " + Data.t("contract.ultNote"), T.FONT_BODY, 11, T.BONE_DIM, Vector2(10, 30)), 344, 34)
	host._label(p, Data.t("contract.mat"), T.FONT_TITLE, 15, T.BONE, Vector2(14, 212))
	for k in st["mats"].size():
		var m: Dictionary = st["mats"][k]
		var mt := str(m["type"])
		var has: bool = int(m["idx"]) >= 0
		var box := _panel(p, Rect2(14 + k * 190, 238, 180, 86), T.GOLD_BRIGHT if has else T.STONE_2)
		host._label(box, _mat_name(mt), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(10, 8))
		var sub := ""
		var exists: bool = Data.balance()["units"].has(mt)
		if exists:
			var mi: Dictionary = Data.balance()["units"][mt]
			sub = Data.t("tier.%d" % int(mi["tier"])) + " · " + Data.t("line." + str(mi.get("line", "goblin")))
		host._label(box, sub, T.FONT_BODY, 11, T.BONE_DIM, Vector2(10, 30))
		var how := ""
		if has:
			var u: Dictionary = run.roster[int(m["idx"])]
			how = Data.t("contract.have", {"where": Data.t("contract.where.field" if int(u["c"]) >= 0 else "contract.where.bench")})
		elif not exists:
			how = Data.t("contract.how.variant")
		elif Run.is_named(mt):
			how = Data.t("contract.how.named", {"name": Data.t("unit.%s.name" % mt)})
		else:
			var prev := _prev_of(mt)
			how = Data.t("contract.how.merge", {"a": Data.t("unit.%s.name" % prev)}) if prev != "" else Data.t("contract.how.shop")
		if not has:
			how = Data.t("contract.missing") + " · " + how
		_wrap(host._label(box, how, T.FONT_BODY_BOLD, 11, T.GOLD_BRIGHT if has else T.BONE_DIM, Vector2(10, 52)), 162, 30)
	var eb := _panel(p, Rect2(394, 238, 180, 86), T.GOLD_BRIGHT if st["essence_ok"] else T.STONE_2)
	host._label(eb, Data.t("contract.essSlot", {"n": st["essence"]}), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(10, 8))
	host._label(eb, Data.t("contract.essHave", {"n": run.essence}), T.FONT_BODY, 11, T.BONE_DIM, Vector2(10, 30))
	host._label(eb, Data.t("contract.essOk") if st["essence_ok"] else Data.t("contract.essNo", {"n": int(st["essence"]) - run.essence}), T.FONT_BODY_BOLD, 11, T.GOLD_BRIGHT if st["essence_ok"] else T.BLOOD_BRIGHT, Vector2(10, 52))
	var br := _breaks(run, id)
	var warn := _panel(p, Rect2(14, 334, 560, 30), T.BLOOD if br != "" else T.STONE_2)
	host._label(warn, Data.t("contract.breaks", {"list": br}) if br != "" else Data.t("contract.breaksNone"), T.FONT_BODY_BOLD, 12, T.BLOOD_BRIGHT if br != "" else T.BONE_DIM, Vector2(10, 7))
	btn_pin = host._button(p, "small", Vector2(14, 376))
	btn_pin.custom_minimum_size = Vector2(170, 34)
	btn_pin.size = Vector2(170, 34)
	btn_pin.focus_mode = Control.FOCUS_NONE
	btn_pin.text = Data.t("contract.unpin") if run.pins.has(id) else Data.t("contract.pin", {"n": run.pins.size()})
	btn_pin.disabled = not run.pins.has(id) and run.pins.size() >= 3
	btn_pin.pressed.connect(func() -> void:
		host.run.toggle_pin(id)
		host._refresh())
	_wrap(host._label(_body, Data.t("contract.hint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(660, 484)), 280, 40)
	btn_exchange = host._button(_body, "primary", Vector2(960, 476))
	btn_exchange.custom_minimum_size = Vector2(288, 92)
	btn_exchange.size = Vector2(288, 92)
	btn_exchange.focus_mode = Control.FOCUS_NONE
	btn_exchange.text = Data.t("contract.go", {"name": Data.t("unit.%s.name" % id)})
	btn_exchange.disabled = not st["ready"]
	btn_exchange.pressed.connect(func() -> void:
		confirm = true
		host._refresh())


## 승급하면 이 유닛이 되는 아래 등급(재료를 얻는 길).
func _prev_of(type: String) -> String:
	for k: String in Data.balance()["units"]:
		if str(Data.balance()["units"][k].get("next", "")) == type:
			return k
	return ""


## 부르면 깨지는 편성(편성 족보가 바뀌거나 혈통 단계가 떨어지면).
func _breaks(run, id: String) -> String:
	var pv: Dictionary = run.exchange_preview(id)
	var out: PackedStringArray = []
	var cb: Dictionary = pv["combo"][0]
	var ca: Dictionary = pv["combo"][1]
	if cb["kind"] != ca["kind"] or cb["p"] != ca["p"]:
		out.append(Data.t("contract.breakCombo", {"a": _combo_name(cb), "b": _combo_name(ca)}))
	if bool(Data.balance()["lineage"]["enabled"]):
		for line: String in pv["lineage"]:
			var l: Array = pv["lineage"][line]
			if int(l[1]) < int(l[0]):
				out.append(Data.t("contract.breakLine", {"line": Data.t("line." + line), "a": l[2], "b": l[3]}))
	return " · ".join(out)


func _combo_name(c: Dictionary) -> String:
	return Data.t("combo.none") if c["kind"] == "none" else Data.t("combo." + c["kind"], {"p": c["p"], "q": c["q"]})


## 교환 확인: 잃는 것을 먼저, 얻는 것을 오른쪽에. 승급 확인과 같은 틀.
func _build_confirm(run, id: String) -> void:
	var st: Dictionary = run.demon_state(id)
	if not st["ready"]:
		confirm = false
		return
	var dim := ColorRect.new()
	dim.color = Color(T.INK, 0.86)
	dim.size = Vector2(1280, 596)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(dim)
	var p := _panel(_body, Rect2(190, 8, 900, 580), T.GOLD)
	p.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD, 2))
	var t: Label = host._label(p, Data.t("ex.title", {"name": Data.t("unit.%s.name" % id)}), T.FONT_TITLE, 26, T.BONE, Vector2(0, 16))
	t.size = Vector2(900, 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sl: Label = host._label(p, Data.t("ex.sub", {"n": st["essence"]}), T.FONT_BODY, 13, T.BONE_DIM, Vector2(0, 56))
	sl.size = Vector2(900, 18)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._label(p, Data.t("ex.lose"), T.FONT_BODY_BOLD, 14, T.BLOOD_BRIGHT, Vector2(30, 92))
	for k in 2:
		var u: Dictionary = run.roster[int(st["mats"][k]["idx"])]
		var type: String = u["type"]
		var c := _panel(p, Rect2(30 + k * 206, 118, 196, 214), T.BLOOD)
		var pic := Pic.new()
		pic.kind = type
		pic.dim = true
		pic.position = Vector2(10, 10)
		pic.size = Vector2(176, 100)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(pic)
		var x := Line2D.new()
		x.points = PackedVector2Array([Vector2(30, 20), Vector2(166, 100)])
		x.width = 5
		x.default_color = T.BLOOD_BRIGHT
		c.add_child(x)
		var x2 := Line2D.new()
		x2.points = PackedVector2Array([Vector2(166, 20), Vector2(30, 100)])
		x2.width = 5
		x2.default_color = T.BLOOD_BRIGHT
		c.add_child(x2)
		host._label(c, Data.t("unit.%s.name" % type), T.FONT_TITLE, 16, T.BONE, Vector2(10, 118))
		host._label(c, Data.t("ex.unitSub", {"tier": Data.t("tier.%d" % int(Data.balance()["units"][type]["tier"])), "pip": u["pip"]}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(10, 142))
		host._label(c, Data.t("ex.history", {"f": int(u.get("fights", 0)), "k": int(u.get("kills", 0))}), T.FONT_BODY_BOLD, 12, T.BONE, Vector2(10, 164))
		var soul_t := Data.t("ex.pact") if not u["soul"] else Data.t("ex.soul", {"n": int(Data.balance()["contract"]["cost"][mini(2, int(Data.balance()["units"][type]["tier"]))])})
		if Run.is_named(type):
			soul_t = Data.t("ex.soulFree")  # 72악마를 제물로 바칠 때(값을 치르지 않은 계약)
		host._label(c, soul_t, T.FONT_BODY, 11, T.BLOOD_BRIGHT if not u["soul"] else T.GOLD, Vector2(10, 186))
	var eb := _panel(p, Rect2(442, 118, 96, 214), T.BLOOD)
	var el: Label = host._label(eb, Data.t("ex.ess", {"n": st["essence"]}), T.FONT_TITLE, 18, T.BONE)
	el.size = eb.size
	el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var br := _breaks(run, id)
	var warn := _panel(p, Rect2(30, 344, 508, 56), T.BLOOD if br != "" else T.STONE_2)
	_wrap(host._label(warn, Data.t("contract.breaks", {"list": br}) if br != "" else Data.t("contract.breaksNone"), T.FONT_BODY_BOLD, 13, T.BLOOD_BRIGHT if br != "" else T.BONE_DIM, Vector2(12, 8)), 484, 40)
	var arrow: Label = host._label(p, "→", T.FONT_TITLE, 40, T.GOLD_BRIGHT, Vector2(552, 190))
	arrow.size = Vector2(50, 50)
	host._label(p, Data.t("ex.gain"), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(612, 92))
	var g := _panel(p, Rect2(612, 118, 258, 282), T.GOLD_BRIGHT)
	g.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT, 3))
	var gp := Pic.new()
	gp.kind = id
	gp.position = Vector2(10, 10)
	gp.size = Vector2(238, 130)
	gp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_child(gp)
	var d: Dictionary = Run.demon_def(id)
	host._label(g, Data.t("unit.%s.name" % id) + " · " + Data.t("rank." + str(d["rank"])), T.FONT_TITLE, 18, T.BONE, Vector2(10, 148))
	var a: Dictionary = run.roster[int(st["mats"][0]["idx"])]
	var b: Dictionary = run.roster[int(st["mats"][1]["idx"])]
	_wrap(host._label(g, Data.t("ex.gainBody", {"p1": a["pip"], "p2": b["pip"], "p3": "?", "ult": Data.t("ult.%s.name" % str(d["ult"]["kind"])), "line": Data.t("line." + str(Data.balance()["units"][id]["line"]))}), T.FONT_BODY, 12, T.BONE, Vector2(10, 176)), 238, 100)
	btn_ex_cancel = host._button(p, "small", Vector2(30, 470))
	btn_ex_cancel.custom_minimum_size = Vector2(200, 60)
	btn_ex_cancel.size = Vector2(200, 60)
	btn_ex_cancel.focus_mode = Control.FOCUS_NONE
	btn_ex_cancel.text = Data.t("ex.cancel")
	btn_ex_cancel.pressed.connect(func() -> void:
		confirm = false
		host._refresh())
	btn_ex_ok = host._button(p, "primary", Vector2(600, 454))
	btn_ex_ok.custom_minimum_size = Vector2(270, 90)
	btn_ex_ok.size = Vector2(270, 90)
	btn_ex_ok.focus_mode = Control.FOCUS_NONE
	btn_ex_ok.text = Data.t("ex.ok")
	btn_ex_ok.pressed.connect(func() -> void:
		confirm = false
		if host.run.exchange(id):
			host.on_exchanged(id)
		host._refresh())


## 녹이면 받는 것 한 줄("정수 +1" / "금화 +1").
static func melt_gain(type: String) -> String:
	var v := Run.melt_value(type)
	if int(v["essence"]) > 0:
		return Data.t("melt.gainEss", {"n": v["essence"]})
	return Data.t("melt.gainGold", {"n": v["gold"]})


## 녹이기 확인: 교환 확인과 같은 틀. 잃는 것(그림·낙인 눈·혼 계약·전적)을 먼저, 얻는 것을 오른쪽에.
func _build_melt(run, idx: int) -> void:
	var u: Dictionary = run.roster[idx]
	var type: String = u["type"]
	var tier := mini(2, int(Data.balance()["units"][type]["tier"]))
	var dim := ColorRect.new()
	dim.color = Color(T.INK, 0.86)
	dim.size = Vector2(1280, 596)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(dim)
	var p := _panel(_body, Rect2(290, 40, 700, 500), T.BLOOD)
	p.add_theme_stylebox_override("panel", T.box(T.INK_2, T.BLOOD, 2))
	var t: Label = host._label(p, Data.t("melt.title", {"name": Data.t("unit.%s.name" % type)}), T.FONT_TITLE, 26, T.BONE, Vector2(0, 16))
	t.size = Vector2(700, 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sl: Label = _wrap(host._label(p, Data.t("melt.sub"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(40, 56)), 620, 36)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._label(p, Data.t("ex.lose"), T.FONT_BODY_BOLD, 14, T.BLOOD_BRIGHT, Vector2(40, 104))
	var c := _panel(p, Rect2(40, 130, 300, 236), T.BLOOD)
	var pic := Pic.new()
	pic.kind = type
	pic.dim = true
	pic.position = Vector2(10, 10)
	pic.size = Vector2(280, 104)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(pic)
	for pts in [[Vector2(80, 20), Vector2(220, 104)], [Vector2(220, 20), Vector2(80, 104)]]:
		var x := Line2D.new()
		x.points = PackedVector2Array(pts)
		x.width = 5
		x.default_color = T.BLOOD_BRIGHT
		c.add_child(x)
	host._label(c, Data.t("unit.%s.name" % type) + " · " + Data.t("tier.%d" % tier), T.FONT_TITLE, 17, T.BONE, Vector2(12, 122))
	var pips: PackedStringArray = [str(u["pip"]) + ("+%d" % int(u["boost"]) if int(u.get("boost", 0)) > 0 else "")]
	if int(u.get("pip2", 0)) > 0:
		pips.append(str(u["pip2"]) + ("+%d" % int(u["boost2"]) if int(u.get("boost2", 0)) > 0 else ""))
	host._label(c, Data.t("melt.pips", {"list": " · ".join(pips)}), T.FONT_BODY_BOLD, 13, T.BLOOD_BRIGHT, Vector2(12, 150))
	var soul_t := Data.t("ex.pact") if not u["soul"] else Data.t("ex.soul", {"n": int(Data.balance()["contract"]["cost"][tier])})
	host._label(c, soul_t, T.FONT_BODY_BOLD, 13, T.BLOOD_BRIGHT if u["soul"] else T.BONE_DIM, Vector2(12, 174))
	host._label(c, Data.t("ex.history", {"f": int(u.get("fights", 0)), "k": int(u.get("kills", 0))}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(12, 198))
	var arrow: Label = host._label(p, "→", T.FONT_TITLE, 40, T.GOLD_BRIGHT, Vector2(352, 216))
	arrow.size = Vector2(50, 50)
	host._label(p, Data.t("ex.gain"), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(412, 104))
	var g := _panel(p, Rect2(412, 130, 248, 236), T.GOLD_BRIGHT)
	g.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT, 3))
	var gl: Label = host._label(g, melt_gain(type), T.FONT_TITLE, 30, T.GOLD_BRIGHT, Vector2(0, 50))
	gl.size = Vector2(248, 44)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gn: Label = _wrap(host._label(g, Data.t("melt.gainNote"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(16, 130)), 216, 60)
	gn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_melt_cancel = host._button(p, "small", Vector2(40, 404))
	btn_melt_cancel.custom_minimum_size = Vector2(200, 60)
	btn_melt_cancel.size = Vector2(200, 60)
	btn_melt_cancel.focus_mode = Control.FOCUS_NONE
	btn_melt_cancel.text = Data.t("ex.cancel")
	btn_melt_cancel.pressed.connect(func() -> void:
		melt = false
		host._refresh())
	btn_melt_ok = host._button(p, "primary", Vector2(412, 392))
	btn_melt_ok.custom_minimum_size = Vector2(248, 80)
	btn_melt_ok.size = Vector2(248, 80)
	btn_melt_ok.focus_mode = Control.FOCUS_NONE
	btn_melt_ok.text = Data.t("melt.ok")
	btn_melt_ok.pressed.connect(func() -> void:
		melt = false
		host.on_melted(idx))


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
	host._label(_body, Data.t("tier.%d" % int(info["tier"])) + " · " + Data.t("role." + info["role"]) + " · " + host._syn_tags(type), T.FONT_BODY, 14, T.BONE_DIM, Vector2(400, 100))
	# 수치와 지능
	var st := _panel(_body, Rect2(400, 132, 420, 196), T.STONE_2)
	host._label(st, Data.t("detail.stats"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	host._label(st, Data.t("detail.statLine", {"hp": roundi(float(info["hp"])), "atk": roundi(float(info["atk"])), "range": "%.1f" % float(info["range"])}) + " · " + Data.t("syn.armor", {"d": roundi(float(info.get("def", 0))), "r": roundi(float(info.get("res", 0)))}), T.FONT_BODY, 13, T.BONE, Vector2(14, 42))
	host._label(st, host._intel_text(int(u["intel"])), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(14, 72))
	_wrap(host._label(st, Data.t("intel.desc.%d" % Battle.band_of(int(u["intel"]))), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 96)), 392, 36)
	if bool(Data.balance()["lineage"]["enabled"]):  # 이 유닛의 혈통·역할군 시너지: 지금 수와 다음(또는 지금) 단계 효과
		var sc := Battle.synergy_count(run.deployed_allies())
		var keys: Array = [line]
		keys.append_array(info.get("roles", []))
		var sy := 136.0
		for k: String in keys:
			if not sc.has(k):
				continue
			var lv := int(sc[k]["level"])
			var show := lv if lv > 0 else int(sc[k]["next"])
			var sl: Label = host._label(st, Data.t("detail.syn", {"name": host.syn_name(k), "n": sc[k]["n"], "lv": show, "eff": host.syn_effect(k, show)}), T.FONT_BODY_BOLD if lv > 0 else T.FONT_BODY, 11, T.GOLD_BRIGHT if lv > 0 else T.BONE_DIM, Vector2(14, sy))
			sl.size = Vector2(392, 16)
			sl.clip_text = true
			sy += 18.0
	# 주사위 눈
	var pp := _panel(_body, Rect2(832, 132, 416, 196), T.STONE_2)
	host._label(pp, Data.t("detail.pips"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 12))
	var y := 44.0
	if int(u["pip"]) <= 0:
		host._label(pp, Data.t("detail.noPip"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(14, y))
	var pip_rows: Array = [[u["pip"], u["boost"]], [u["pip2"], u["boost2"]], [int(u.get("pip3", 0)), 0]]
	var step := 34.0 if int(u.get("pip3", 0)) > 0 else 44.0  # 72악마는 눈 칸 3
	for s: Array in pip_rows:
		if int(s[0]) <= 0:
			continue
		host._label(pp, host._pip_text(int(s[0]), int(s[1])), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(14, y))
		_wrap(host._label(pp, Data.t("pip.%d.desc" % int(s[0])), T.FONT_BODY, 12, T.BONE, Vector2(120, y + 1)), 282, 32)
		y += step
	var deployed: bool = int(u["c"]) >= 0
	var combo: Dictionary = run.deploy_combo()
	var ctext := Data.t("detail.comboOff")
	if deployed:
		ctext = Data.t("detail.comboIn", {"combo": Data.t("combo.none") if combo["kind"] == "none" else Data.t("combo." + combo["kind"], {"p": combo["p"], "q": combo["q"]})})
	_wrap(host._label(pp, ctext, T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 152)), 388, 34)
	_skill_tiers(type, Rect2(400, 340, 848, 124))
	# 갈 수 있는 곳: 승급 경로와 72악마 제물(누르면 계약서 탭의 그 악마)
	var pa := _panel(_body, Rect2(400, 474, 436, 116), T.STONE_2)
	host._label(pa, Data.t("detail.path"), T.FONT_TITLE, 16, T.BONE, Vector2(14, 10))
	var nxt: String = info.get("next", "")
	if nxt != "" and Data.balance()["units"].has(nxt):
		host._label(pa, Data.t("detail.merge", {"a": Data.t("unit.%s.name" % type), "b": Data.t("unit.%s.name" % nxt), "tier": Data.t("tier.%d" % int(Data.balance()["units"][nxt]["tier"]))}), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(14, 36))
	else:
		host._label(pa, Data.t("detail.top"), T.FONT_BODY, 13, T.BONE, Vector2(14, 36))
	var x := 14.0
	for id: String in Run.demon_types():
		if not (Run.demon_def(id)["mats"] as Array).has(type):
			continue
		var chip := Button.new()
		chip.text = Data.t("detail.demonUse", {"name": Data.t("unit.%s.name" % id), "rank": Data.t("rank." + str(Run.demon_def(id)["rank"]))})
		T.style_button(chip, "small")
		chip.add_theme_font_size_override("font_size", 12)
		chip.focus_mode = Control.FOCUS_NONE
		chip.position = Vector2(x, 60)
		pa.add_child(chip)
		chip.size = chip.get_minimum_size()
		x += chip.size.x + 8.0
		chip.pressed.connect(func() -> void:
			sel_demon = id
			open(CONTRACT))
	# 주 버튼: 결사일 때만 혼 계약
	if not u["soul"]:
		_wrap(host._label(_body, Data.t("detail.soulNote"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(848, 474)), 400, 18)
		btn_pact = host._button(_body, "primary", Vector2(848, 500))
		btn_pact.custom_minimum_size = Vector2(264, 72)
		btn_pact.size = Vector2(264, 72)
		btn_pact.text = Data.t("soul.buy", {"n": run.contract_cost(host.selected)})
		btn_pact.disabled = not run.can_contract(host.selected)
		btn_pact.pressed.connect(func() -> void:
			if host.run.contract(host.selected):
				host._sfx.play("contract")
			host._refresh())
	else:
		_wrap(host._label(_body, Data.t("pop.kept"), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(848, 500)), 264, 40)
	# 보조 버튼: 녹이기(72악마는 없음). 확인 창에서 잃는 것을 먼저 보여 준다.
	if not Run.is_named(type):
		btn_melt = host._button(_body, "small", Vector2(1124, 500))
		btn_melt.custom_minimum_size = Vector2(124, 72)
		btn_melt.size = Vector2(124, 72)
		btn_melt.focus_mode = Control.FOCUS_NONE
		btn_melt.text = Data.t("melt.btnDetail", {"gain": melt_gain(type)}).replace(" · ", "\n")
		btn_melt.disabled = not run.can_melt(host.selected)
		btn_melt.tooltip_text = Data.t("melt.last") if run.roster.size() <= 1 else ""
		btn_melt.pressed.connect(func() -> void:
			melt = true
			host._sfx.play("click")
			host._refresh())


## 유닛 상세의 고유 스킬 단계: 하급 → 중급 → 상급(지금 단계는 금테). 72악마는 궁극기 한 칸.
func _skill_tiers(type: String, rect: Rect2) -> void:
	var info: Dictionary = Data.balance()["units"][type]
	var p := _panel(_body, rect, T.STONE_2)
	if bool(info.get("named", false)):
		var ult: Dictionary = Run.demon_def(type)["ult"]
		host._label(p, Data.t("detail.ult", {"name": Data.t("ult.%s.name" % str(ult["kind"]))}), T.FONT_TITLE, 16, T.GOLD_BRIGHT, Vector2(14, 10))
		_wrap(host._label(p, Data.t("ult.%s.desc" % str(ult["kind"])) + "\n" + Data.t("contract.ultNote"), T.FONT_BODY, 13, T.BONE, Vector2(14, 40)), rect.size.x - 28, 70)
		return
	host._label(p, Data.t("detail.skillTiers", {"name": Data.t("unit.%s.skill" % type), "cd": info["skill"]["cd"]}), T.FONT_TITLE, 16, T.BONE, Vector2(14, 10))
	var chain: Array[String] = [type]
	var back := _prev_of(type)
	while back != "" and chain.size() < 4:
		chain.push_front(back)
		back = _prev_of(back)
	var fwd: String = info.get("next", "")
	while fwd != "" and Data.balance()["units"].has(fwd) and chain.size() < 4:
		chain.append(fwd)
		fwd = Data.balance()["units"][fwd].get("next", "")
	var w := (rect.size.x - 28.0 - (chain.size() - 1) * 24.0) / chain.size()
	for i in chain.size():
		var k: String = chain[i]
		var now := k == type
		var box := _panel(p, Rect2(14 + i * (w + 24.0), 38, w, 76), T.GOLD_BRIGHT if now else T.STONE_2)
		if now:
			box.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT, 2))
		host._label(box, Data.t("unit.%s.name" % k) + " · " + Data.t("tier.%d" % int(Data.balance()["units"][k]["tier"])), T.FONT_BODY_BOLD, 12, T.GOLD_BRIGHT if now else T.BONE_DIM, Vector2(8, 6))
		_wrap(host._label(box, Data.t("unit.%s.skillDesc" % k), T.FONT_BODY, 11, T.BONE if now else T.BONE_DIM, Vector2(8, 26)), w - 16, 46)
		if i < chain.size() - 1:
			host._label(p, "→", T.FONT_TITLE, 16, T.GOLD, Vector2(14 + i * (w + 24.0) + w + 4, 64))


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
