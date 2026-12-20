extends Control
## 계승 의식(S6)과 새 맵 소개 띠(S7). 와이어프레임 v0.4(/mnt/project-files/ui/wireframes-v0.4.html)를 따르고,
## v0.5(화면 나누기)에 따라 의식을 두 단계로 나눈다: ① 데려갈 것 고르기 → ② 퍽 사기. 남겨질 것 합계는 두 단계 모두 위에 한 줄.
## 그리기 도구(_label, _button, _roster_card, _chip)는 main.gd 것을 빌려 쓴다. 규칙은 전부 run.gd에 있다.
## 72악마 승천(S6b)은 72악마 교환이 들어올 때 같이 붙인다(지금은 오를 악마가 없다).

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Battle := preload("res://src/logic/battle.gd")
const Run := preload("res://src/logic/run.gd")

var host: Control  # main.gd
var btn_finish: Button  # ② 퍽 단계의 주 버튼
var btn_next: Button  # ① 데려갈 것 단계의 주 버튼(다음: 퍽 보기)
var btn_prev: Button  # ② → ①
var step := 1
var btn_perks: Array[Button] = []
var btn_items: Array[Button] = []  # 가진 것 카드(유닛 먼저, 설치물 뒤)
var btn_slots: Array[Button] = []
var banner: Panel  # 새 맵 소개 띠(정비 화면 위)
var btn_quit: Button
var _confirm := false  # 빈 칸을 두고 마칠지 한 번 묻는 중
var _body: Control
var _warn: Label


func setup(main: Control) -> void:
	host = main
	position = Vector2(0, 72)
	size = Vector2(1280, 648)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = T.INK  # 불투명: 아래 대기석이 비치지 않게
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	btn_finish = host._button(self, "primary", Vector2(840, 548))
	btn_finish.custom_minimum_size = Vector2(416, 84)
	btn_finish.size = Vector2(416, 84)
	btn_finish.pressed.connect(_on_finish)
	btn_next = host._button(self, "primary", Vector2(840, 548))
	btn_next.custom_minimum_size = Vector2(416, 84)
	btn_next.size = Vector2(416, 84)
	btn_next.text = Data.t("ritual.toPerks")
	btn_next.pressed.connect(func() -> void:
		step = 2
		host._sfx.play("click")
		host._refresh())
	btn_prev = host._button(self, "small", Vector2(24, 566))
	btn_prev.custom_minimum_size = Vector2(180, 52)
	btn_prev.size = Vector2(180, 52)
	btn_prev.text = Data.t("ritual.prev")
	btn_prev.pressed.connect(func() -> void:
		step = 1
		_confirm = false
		host._sfx.play("click")
		host._refresh())
	visible = false


func refresh() -> void:
	var run = host.run
	visible = run != null and run.phase == "ritual"
	if not visible:
		_confirm = false
		step = 1
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	btn_perks.clear()
	btn_items.clear()
	btn_slots.clear()
	host._label(_body, Data.t("ritual.title"), T.FONT_TITLE, 26, T.BONE, Vector2(24, 8))
	_build_steps()
	_build_left(run)
	btn_next.visible = step == 1
	btn_finish.visible = step == 2
	btn_prev.visible = step == 2
	if step == 1:
		host._label(_body, Data.t("ritual.sub"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(24, 44))
		_build_slots(run)
		_build_owned(run)
		btn_next.disabled = not run.can_finish_ritual()
	else:
		_build_perks(run)
	var empty: int = run.ritual_slots - run.keep.size()
	btn_finish.disabled = not run.can_finish_ritual()
	btn_finish.text = Data.t("ritual.finishEmpty", {"n": empty}) if _confirm and empty > 0 else Data.t("ritual.finish", {"n": run.map_no() + 2})
	var warn := Data.t("ritual.needUnit") if not run.can_finish_ritual() else (Data.t("ritual.emptyWarn", {"n": empty}) if _confirm and empty > 0 else "")
	_warn = host._label(_body, warn, T.FONT_BODY_BOLD, 12, T.BLOOD_BRIGHT, Vector2(840, 522))


## 제목 옆 단계 표시: ① 데려갈 것 → ② 퍽. 지금 단계만 밝게.
func _build_steps() -> void:
	var x := 170.0
	for n in 2:
		var on := step == n + 1
		var dot := Panel.new()
		var sb := T.box(T.BONE if on else Color(0, 0, 0, 0), T.BONE if on else T.STONE_2)
		sb.set_corner_radius_all(12)
		dot.add_theme_stylebox_override("panel", sb)
		dot.position = Vector2(x, 14)
		dot.size = Vector2(24, 24)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(dot)
		var num: Label = host._label(dot, str(n + 1), T.FONT_BODY_BOLD, 13, T.INK if on else T.BONE_DIM)
		num.size = dot.size
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var l: Label = host._label(_body, Data.t("ritual.step%d" % (n + 1)), T.FONT_BODY_BOLD, 14, T.BONE if on else T.BONE_DIM, Vector2(x + 32, 16))
		x += 32.0 + l.get_minimum_size().x + 16.0
		if n == 0:
			host._label(_body, "→", T.FONT_BODY, 14, T.BONE_DIM, Vector2(x, 16))
			x += 30.0


func _build_slots(run) -> void:
	var rt: Dictionary = Data.balance()["ritual"]
	var mx := int(rt["slotsWipe"])
	host._label(_body, Data.t("ritual.slots", {"n": run.keep.size(), "max": run.ritual_slots}), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(24, 70))
	host._label(_body, Data.t("ritual.slotsHintWipe" if run.ritual_slots >= mx else "ritual.slotsHint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(150, 72))
	for s in mx:
		var p := Panel.new()
		var on: bool = s < run.keep.size()
		var open: bool = s < run.ritual_slots
		p.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.95) if on else Color(T.INK_2, 0.4), T.GOLD_BRIGHT if on else (T.STONE_2 if open else Color(T.STONE_2, 0.5)), 2 if on else 1))
		p.position = Vector2(24 + s * 196, 96)
		p.size = Vector2(184, 118)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(p)
		if on:
			var e: Dictionary = run.keep[s]
			if e["k"] == "u":
				var u: Dictionary = run.roster[e["i"]]
				host._roster_card(p, Rect2(16, 12, 152, 70), u, false)
				host._label(p, _unit_line(u), T.FONT_BODY, 11, T.BONE_DIM, Vector2(16, 90))
			else:
				var it: Dictionary = run.installs[e["i"]]
				_inst_card(p, Rect2(16, 12, 152, 70), it["type"])
				host._label(p, Data.t("ritual.instLine", {"short": Data.t("inst.%s.short" % it["type"])}), T.FONT_BODY, 11, T.BONE_DIM, Vector2(16, 90))
			var x: Label = host._label(p, "×", T.FONT_BODY_BOLD, 14, T.BONE, Vector2(162, 0))
			x.size = Vector2(20, 20)
			var b := _hit(p.position, p.size)
			b.pressed.connect(func() -> void:
				if host.run.toggle_keep(e["k"], e["i"]):
					host._sfx.play("click")
				_confirm = false
				host._refresh())
			btn_slots.append(b)
		else:
			var l: Label = host._label(p, Data.t("ritual.slotEmpty") if open else Data.t("ritual.slotLocked"), T.FONT_BODY, 12, T.BONE_DIM if open else Color(T.BONE_DIM, 0.6))
			l.size = p.size
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_owned(run) -> void:
	var box := Panel.new()
	box.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.6), T.STONE_2))
	box.position = Vector2(24, 224)
	box.size = Vector2(1232, 316)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(box)
	host._label(box, Data.t("ritual.owned"), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(12, 8))
	host._label(box, Data.t("ritual.ownedHint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(70, 10))
	var items: Array = []
	for i in run.roster.size():
		items.append(["u", i])
	for i in run.installs.size():
		items.append(["i", i])
	for n in items.size():
		var k: String = items[n][0]
		var i: int = items[n][1]
		var at := Vector2(12 + (n % 7) * 172, 40 + (n / 7) * 92)
		var cell := Control.new()
		cell.position = at
		cell.size = Vector2(148, 88)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cell)
		var inslot: bool = run.kept(k, i)
		var gain := ""
		if k == "u":
			host._roster_card(cell, Rect2(0, 0, 148, 70), run.roster[i], false)
			gain = Data.t("ritual.gainEssence", {"n": run.leftover_essence(run.roster[i]["type"])})
			if Run.is_named(run.roster[i]["type"]):
				gain = Data.t("ritual.ascend")  # 72악마는 계승하지 않고 성좌로 오른다
		else:
			_inst_card(cell, Rect2(0, 0, 148, 70), run.installs[i]["type"])
			gain = Data.t("ritual.gainGold", {"n": run.install_refund(i)})
		host._label(cell, Data.t("ritual.inSlot") if inslot else gain, T.FONT_BODY_BOLD, 11, T.GOLD_BRIGHT if inslot else T.BONE, Vector2(4, 72))
		cell.modulate.a = 0.4 if inslot else 1.0
		var b := _hit(box.position + at, Vector2(148, 70))
		b.disabled = not inslot and (run.keep.size() >= run.ritual_slots or (k == "u" and Run.is_named(run.roster[i]["type"])))
		b.pressed.connect(func() -> void:
			if host.run.toggle_keep(k, i):
				host._sfx.play("click")
			_confirm = false
			host._refresh())
		btn_items.append(b)


## 남겨질 것 한 줄: 두 단계 모두 위쪽에 따라다닌다.
func _build_left(run) -> void:
	var lo: Dictionary = run.leftover()
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", T.box(T.INK_2, T.STONE_2, 1))
	p.position = Vector2(440, 8)
	p.size = Vector2(816, 40)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(p)
	var l: Label = host._label(p, Data.t("ritual.leftLine", {"n": lo["units"], "e": lo["essence"], "i": lo["installs"], "g": lo["gold"], "e1": run.essence + lo["essence"], "g1": run.gold + lo["gold"]}), T.FONT_BODY, 13, T.GOLD_BRIGHT, Vector2(14, 0))
	l.size = Vector2(788, 40)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true


## ② 퍽: 세 장을 크게. 하나도 안 사도 된다.
func _build_perks(run) -> void:
	host._label(_body, Data.t("ritual.perks"), T.FONT_BODY_BOLD, 14, T.BONE, Vector2(24, 64))
	host._label(_body, Data.t("ritual.perksHint"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(250, 66))
	for i in run.perk_offer.size():
		var id: String = run.perk_offer[i]
		var owned: bool = run.has_perk(id)
		var ok: bool = run.can_buy_perk(i)
		var p := Panel.new()
		p.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD if owned else T.STONE_2, 2 if owned else 1))
		p.position = Vector2(24 + i * 416, 98)
		p.size = Vector2(400, 400)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.modulate.a = 1.0 if (owned or ok) else 0.6
		_body.add_child(p)
		host._label(p, Data.t("perk.%s.name" % id), T.spaced(T.FONT_TITLE, 2), 26, T.GOLD_BRIGHT if owned else T.BONE, Vector2(24, 28))
		var d: Label = host._label(p, Data.t("perk.%s.desc" % id), T.FONT_BODY, 15, T.BONE, Vector2(24, 84))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(352, 0)
		d.size = Vector2(352, 120)
		host._label(p, Data.t("ritual.perkKeep"), T.FONT_BODY, 12, Color(T.BONE_DIM, 0.8), Vector2(24, 250))
		if not owned and not ok:
			host._label(p, Data.t("ritual.poor"), T.FONT_BODY_BOLD, 12, T.BLOOD_BRIGHT, Vector2(24, 290))
		var b: Button = host._button(p, "small", Vector2(24, 320))
		b.custom_minimum_size = Vector2(352, 52)
		b.size = Vector2(352, 52)
		b.text = Data.t("ritual.bought") if owned else Data.t("ritual.buy", {"n": run.perk_cost(id)})
		b.disabled = owned or not ok
		b.pressed.connect(func() -> void:
			if host.run.buy_perk(i):
				host._sfx.play("coin")
			host._refresh())
		btn_perks.append(b)


func _on_finish() -> void:
	var run = host.run
	if run == null or run.phase != "ritual":
		return
	if run.keep.size() < run.ritual_slots and not _confirm:
		_confirm = true
		host._refresh()
		return
	_confirm = false
	if run.finish_ritual():
		host._sfx.play("win")
		host.selected = -1
		host.sel_inst = -1
		host._arena.reset()
		host._save_run()
	host._refresh()


## 계승 칸·가진 것의 설치물 카드: 상점 카드와 같은 그림·이름.
func _inst_card(parent: Node, rect: Rect2, type: String) -> void:
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", T.box(T.INK_2, T.STONE_2))
	card.position = rect.position
	card.size = rect.size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(card)
	var mark = host.new_inst_mark(type)
	mark.position = Vector2(8, 14)
	mark.size = Vector2(42, 42)
	card.add_child(mark)
	host._label(card, Data.t("inst.%s.name" % type), T.FONT_TITLE, 15, T.BONE, Vector2(58, 10))
	host._label(card, Data.t("inst.%s.short" % type), T.FONT_BODY, 11, T.BONE_DIM, Vector2(58, 34))


func _unit_line(u: Dictionary) -> String:
	var info: Dictionary = Data.balance()["units"][u["type"]]
	return Data.t("ritual.unitLine", {"tier": Data.t("tier.%d" % int(info["tier"])), "intel": u["intel"], "soul": Data.t("ritual.soulKept") if u["soul"] else Data.t("soul.pact")})


func _hit(pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_body.add_child(b)
	return b


# ---------------------------------------------------------------- 새 맵 소개 띠(S7)

## 정비 화면 전장 위에 뜨는 띠. 누르면 접힌다. 저장은 의식을 마칠 때 이미 했다.
func build_banner(parent: Control) -> void:
	banner = Panel.new()
	banner.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.96), T.GOLD, 2))
	banner.position = Vector2(300, 150)
	banner.size = Vector2(640, 250)
	banner.visible = false
	parent.add_child(banner)
	banner.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and host.run != null:
			host.run.map_intro = {}
			host._refresh())
	btn_quit = host._button(banner, "small", Vector2(500, 156))
	btn_quit.custom_minimum_size = Vector2(120, 34)
	btn_quit.size = Vector2(120, 34)
	btn_quit.text = Data.t("map.quit")
	btn_quit.pressed.connect(func() -> void:
		host._sfx.play("click")
		host._show_title())


func refresh_banner() -> void:
	var run = host.run
	var on: bool = run != null and run.phase == "deploy" and not run.map_intro.is_empty()
	banner.visible = on
	if not on:
		return
	for c in banner.get_children():
		if c != btn_quit:
			banner.remove_child(c)
			c.queue_free()
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var m := int(run.map_intro["map"])
	host._label(banner, Data.t("map.title", {"n": m + 1}), T.spaced(T.FONT_TITLE, 3), 34, T.GOLD_BRIGHT, Vector2(22, 10))
	host._label(banner, Data.t("map.range", {"a": m * per + 1, "b": (m + 1) * per}), T.FONT_BODY, 15, T.BONE, Vector2(110, 26))
	var chips: Array = [Data.t("map.limit", {"n": run.install_limit()}), Data.t("map.buffer", {"n": int(Data.balance()["ritual"]["bufferFloors"])})]
	if not run.perks.is_empty():
		chips.append(Data.t("map.perks", {"n": run.perks.size()}))
	var x := 22.0
	for t: String in chips:
		var w := T.FONT_BODY_BOLD.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 22.0
		var chip := Panel.new()
		var sb := T.box(T.INK, T.STONE_2)
		sb.set_corner_radius_all(13)
		chip.add_theme_stylebox_override("panel", sb)
		chip.position = Vector2(x, 66)
		chip.size = Vector2(w, 26)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(chip)
		var l: Label = host._label(chip, t, T.FONT_BODY_BOLD, 12, T.BONE)
		l.size = chip.size
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		x += w + 8.0
	var names: PackedStringArray = []
	for k: Array in run.map_intro["kept"]:
		names.append(Data.t(("unit.%s.name" if k[0] == "u" else "inst.%s.name") % k[1]))
	var kept_text := Data.t("map.kept", {"names": ", ".join(names) if not names.is_empty() else Data.t("map.none")})
	host._label(banner, kept_text + "   |   " + Data.t("map.left", {"e": int(run.map_intro["essence"]), "g": int(run.map_intro["gold"])}), T.FONT_BODY, 13, T.BONE, Vector2(22, 108))
	var line := ColorRect.new()
	line.color = T.STONE_2
	line.position = Vector2(22, 146)
	line.size = Vector2(596, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(line)
	host._label(banner, Data.t("map.saved"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(22, 164))
	host._label(banner, Data.t("map.close"), T.FONT_BODY, 11, Color(T.BONE_DIM, 0.7), Vector2(22, 214))
