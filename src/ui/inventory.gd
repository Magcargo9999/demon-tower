extends Control
## 런 안의 카드·장비·소모품 화면(설계 명세 4~5절, 카드팩 설계 문서).
## - 정비 배치 탭 아래쪽: ♦ 장비 가방 칩 + 소모품 칩. 장비 칩을 누르고 유닛을 누르면 붙는다(붙이면 고정).
## - 팩 까기 창: 시작 팩·간부 금고 팩·상점 팩을 한 장씩 뒤집는다.
## - 카드 그림(CardFace): 결과 창 전리품, 팩 까기에서 같이 쓴다.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Art := preload("res://src/ui/art.gd")
const Gear := preload("res://src/logic/gear.gd")
const Run := preload("res://src/logic/run.gd")
const Cards := preload("res://src/logic/cards.gd")
const CardDraw := preload("res://src/ui/card_draw.gd")

const SUIT_GLYPH := {"spade": "♠", "club": "♣", "diamond": "♦", "heart": "♥"}
const RARITY_COL := [Color("a89e8a"), Color("b9773f"), Color("ecd08f")]  # 일반 뼈색, 희귀 청동, 에픽 금빛

var host: Control  # main.gd
var gear_sel := -1  # 고른 가방 장비(다음에 누른 유닛에 붙는다)
var _strip: Control  # 배치 탭 아래 가방 줄
var _tip: Label
var _hover := ""  # 칩에 커서를 올렸을 때 설명
var _reveal: Control  # 팩 까기 창
var _reveal_face: CardFace
var _reveal_title: Label
var _reveal_note: Label
var btn_reveal_next: Button
var btn_reveal_all: Button
var btn_reveal_close: Button
var btn_gear: Array[Button] = []
var btn_items: Array[Button] = []
var _shown := 0  # 팩 까기 창에서 보여 준 카드 수(run.opened 기준)


## 카드 한 장 그림. flip(0~1)이 1이면 앞면, 0.5 아래면 뒷면.
class CardFace:
	extends Control
	var card := {}
	var flip := 1.0
	var lit := false
	var glow := 0.0

	func _draw() -> void:
		var w := size.x * absf(cos((1.0 - flip) * PI))
		var r := Rect2(Vector2((size.x - w) / 2.0, 0), Vector2(w, size.y))
		var rar := int(card.get("rarity", 0))
		var edge: Color = RARITY_COL[clampi(rar, 0, 2)]
		if glow > 0.0:
			for k in 3:
				var g := 6.0 + k * 6.0
				draw_style_box(T.box(Color(0, 0, 0, 0), Color(edge, glow * (0.35 - k * 0.1)), int(g / 2.0)), r.grow(g))
		if flip < 0.5:  # 뒷면: 하우스 문장
			draw_style_box(T.box(Color("2a1416"), Color(edge, 0.9), 2), r)
			var c := r.get_center()
			for k in 4:
				draw_arc(c, 10.0 + k * 9.0, 0, TAU, 32, Color(T.GOLD, 0.5 - k * 0.1), 1.5)
			draw_string(T.FONT_TITLE, c + Vector2(-9, 8), "Ⅹ", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(T.GOLD_BRIGHT, 0.8))
			return
		draw_style_box(T.box(Color("1c1613") if not lit else Color("2c2418"), edge, 3 if rar >= 2 or lit else 2), r)
		if w < size.x * 0.6:
			return
		var suit := str(card.get("suit", "spade"))
		var red := suit in ["diamond", "heart"]
		var sc: Color = T.BLOOD_BRIGHT if red else T.BONE
		draw_string(T.FONT_TITLE, r.position + Vector2(8, 22), SUIT_GLYPH.get(suit, "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, sc)
		draw_string(T.FONT_BODY_BOLD, r.position + Vector2(30, 19), Data.t("card.rarity.%d" % rar), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, edge)
		var icon := Rect2(r.position + Vector2(r.size.x * 0.18, 30), Vector2(r.size.x * 0.64, r.size.y * 0.42))
		CardDraw.draw_icon(self, card, icon)
		var name: String = CardDraw.card_name(card)
		draw_string(T.FONT_TITLE, Vector2(r.position.x + 8, icon.end.y + 22), name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, 15 if name.length() < 8 else 13, T.GOLD_BRIGHT if rar >= 1 else T.BONE)
		var desc: String = CardDraw.card_desc(card)
		draw_multiline_string(T.FONT_BODY, Vector2(r.position.x + 8, icon.end.y + 42), desc, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, 11, 4, T.BONE_DIM)


## 작은 칩(가방·정보 카드 장비 칸).
class Chip:
	extends Control
	var id := ""
	var on := false
	var armed := false
	var empty := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if empty:
			draw_style_box(T.box(Color(T.INK, 0.5), Color(T.STONE_2, 0.8)), r)
			return
		draw_style_box(T.box(Color(T.INK_2, 0.95), T.GOLD_BRIGHT if on else (T.BLOOD_BRIGHT if armed else T.STONE_2), 2 if on or armed else 1), r)
		if Gear.is_material(id) or Gear.is_item(id):
			CardDraw.draw_gear(self, id, size / 2.0, size.x * 0.32)
		else:
			CardDraw.draw_icon(self, {"kind": "item", "id": id}, r.grow(-2))
		if armed:
			draw_string(T.FONT_BODY_BOLD, Vector2(2, size.y - 3), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, T.BLOOD_BRIGHT)


func setup(main: Control) -> void:
	host = main
	position = Vector2.ZERO
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_strip)
	_tip = Label.new()
	_tip.add_theme_font_override("font", T.FONT_BODY)
	_tip.add_theme_font_size_override("font_size", 12)
	_tip.add_theme_color_override("font_color", T.BONE)
	_tip.add_theme_color_override("font_outline_color", T.INK)
	_tip.add_theme_constant_override("outline_size", 4)
	_tip.position = Vector2(32, 536)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tip)
	_build_reveal()


# ---------------------------------------------------------------- 가방 줄(배치 탭)

func refresh() -> void:
	var run = host.run
	var on: bool = run != null and run.phase == "deploy" and not host._tabs.covering()
	_strip.visible = on
	_tip.visible = on
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	btn_gear.clear()
	btn_items.clear()
	if not on:
		gear_sel = -1
		_refresh_reveal()
		return
	if gear_sel >= run.gear_bag.size():
		gear_sel = -1
	var x := 32.0
	var y := 560.0
	if not run.gear_bag.is_empty():
		_strip_label(Data.t("inv.bag"), Vector2(x, y + 8))
		x += 34.0
		for i in run.gear_bag.size():
			var id: String = run.gear_bag[i]
			var ch := Chip.new()
			ch.id = id
			ch.on = i == gear_sel
			ch.position = Vector2(x, y)
			ch.size = Vector2(30, 30)
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_strip.add_child(ch)
			var b := _hit(Vector2(x, y), Vector2(30, 30))
			b.mouse_entered.connect(func() -> void:
				_hover = "%s · %s" % [Data.t("gear.%s.name" % id), Data.t("gear.%s.desc" % id)]
				_update_tip())
			b.mouse_exited.connect(func() -> void:
				_hover = ""
				_update_tip())
			b.pressed.connect(func() -> void:
				gear_sel = -1 if gear_sel == i else i
				host._sfx.play("click")
				host._refresh())
			btn_gear.append(b)
			x += 34.0
		x += 12.0
	if not run.items.is_empty():
		_strip_label(Data.t("inv.items"), Vector2(x, y + 8))
		x += 46.0
		for i in run.items.size():
			var id: String = run.items[i]
			var ch := Chip.new()
			ch.id = id
			ch.armed = run.is_armed(i)
			ch.position = Vector2(x, y)
			ch.size = Vector2(30, 30)
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_strip.add_child(ch)
			var b := _hit(Vector2(x, y), Vector2(30, 30))
			b.mouse_entered.connect(func() -> void:
				_hover = "%s · %s · %s" % [Data.t("item.%s.name" % id), Data.t("item.%s.when" % id), Data.t("item.%s.desc" % id)]
				_update_tip())
			b.mouse_exited.connect(func() -> void:
				_hover = ""
				_update_tip())
			b.pressed.connect(func() -> void:
				if host.run.toggle_arm(i):
					host._sfx.play("buff" if host.run.is_armed(i) else "click")
				else:
					host._sfx.play("deny")
					_hover = Data.t("inv.yachtOnly")
				host._refresh())
			btn_items.append(b)
			x += 34.0
	_update_tip()
	_refresh_reveal()


func _strip_label(text: String, at: Vector2) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", T.FONT_BODY_BOLD)
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", T.GOLD)
	l.add_theme_color_override("font_outline_color", T.INK)
	l.add_theme_constant_override("outline_size", 4)
	l.position = at
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(l)


func _update_tip() -> void:
	var run = host.run
	if run == null:
		return
	if _hover != "":
		_tip.text = _hover
	elif gear_sel >= 0:
		_tip.text = Data.t("inv.pickUnit", {"name": Data.t("gear.%s.name" % run.gear_bag[gear_sel])})
	elif not run.armed.is_empty():
		var names: PackedStringArray = []
		for id: String in run.armed:
			names.append(Data.t("item.%s.name" % id))
		_tip.text = Data.t("inv.armed", {"list": ", ".join(names)})
	else:
		_tip.text = ""


func _hit(pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = pos
	b.size = sz
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_strip.add_child(b)
	return b


## 고른 장비를 이 유닛에 붙인다(main의 전장·대기석 누름에서 부름). 처리했으면 true.
func attach_to(idx: int) -> bool:
	var run = host.run
	if gear_sel < 0 or idx < 0:
		return false
	var name := Data.t("gear.%s.name" % run.gear_bag[gear_sel])
	var out: Array = run.attach_gear(gear_sel, idx)
	gear_sel = -1
	if out.is_empty():
		host._sfx.play("deny")
		_hover = Data.t("inv.full")
		return true
	var last := str(out[-1])
	host._sfx.play("merge" if Gear.is_item(last) else "buff")
	var at: Vector2 = host.cell_center(int(run.roster[idx]["c"]), int(run.roster[idx]["r"])) if int(run.roster[idx]["c"]) >= 0 else host.bench_center(int(run.roster[idx]["r"]))
	var msg := Data.t("inv.made", {"name": Data.t("gear.%s.name" % last)}) if Gear.is_item(last) else Data.t("inv.attached", {"name": name})
	host._arena._text(at - Vector2(0, 70), msg, T.GOLD_BRIGHT, 16, 1.0, true)
	host._ring(at - Vector2(0, 30), T.GOLD_BRIGHT, 46.0)
	_hover = ""
	return true


# ---------------------------------------------------------------- 팩 까기 창

func _build_reveal() -> void:
	_reveal = Control.new()
	_reveal.size = Vector2(1280, 720)
	_reveal.mouse_filter = Control.MOUSE_FILTER_STOP
	_reveal.visible = false
	add_child(_reveal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.size = _reveal.size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(dim)
	_reveal_title = Label.new()
	_reveal_title.add_theme_font_override("font", T.FONT_TITLE)
	_reveal_title.add_theme_font_size_override("font_size", 28)
	_reveal_title.add_theme_color_override("font_color", T.GOLD_BRIGHT)
	_reveal_title.position = Vector2(0, 92)
	_reveal_title.size = Vector2(1280, 40)
	_reveal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal.add_child(_reveal_title)
	_reveal_face = CardFace.new()
	_reveal_face.position = Vector2(540, 150)
	_reveal_face.size = Vector2(200, 290)
	_reveal_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(_reveal_face)
	_reveal_note = Label.new()
	_reveal_note.add_theme_font_override("font", T.FONT_BODY)
	_reveal_note.add_theme_font_size_override("font_size", 14)
	_reveal_note.add_theme_color_override("font_color", T.BONE)
	_reveal_note.position = Vector2(0, 456)
	_reveal_note.size = Vector2(1280, 40)
	_reveal_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal.add_child(_reveal_note)
	btn_reveal_next = host._button(_reveal, "primary", Vector2(440, 510))
	btn_reveal_next.size = Vector2(196, 52)
	btn_reveal_next.pressed.connect(func() -> void: open_next())
	btn_reveal_all = host._button(_reveal, "secondary", Vector2(648, 516))
	btn_reveal_all.size = Vector2(150, 42)
	btn_reveal_all.pressed.connect(func() -> void:
		while not host.run.pending_packs.is_empty():
			if host.run.open_pending().is_empty():
				break
		_shown = host.run.opened.size()
		_show_last(true)
		host._refresh())  # 버튼(닫기)과 가방 줄을 맞춘다
	btn_reveal_close = host._button(_reveal, "primary", Vector2(542, 510))
	btn_reveal_close.size = Vector2(196, 52)
	btn_reveal_close.pressed.connect(func() -> void:
		host.run.opened.clear()
		_shown = 0
		host._sfx.play("click")
		host._refresh())


## 팩 까기 창을 띄울지: 정비 중 안 깐 무료 팩이 있거나, 방금 깐 카드가 있으면.
func _refresh_reveal() -> void:
	var run = host.run
	var want: bool = run != null and run.phase == "deploy" and (not run.pending_packs.is_empty() or not run.opened.is_empty())
	_reveal.visible = want
	if not want:
		return
	var left: int = run.pending_packs.size()
	btn_reveal_next.visible = left > 0
	btn_reveal_all.visible = left > 1
	btn_reveal_close.visible = left == 0
	btn_reveal_next.text = Data.t("pack.open", {"n": left})
	btn_reveal_all.text = Data.t("pack.openAll")
	btn_reveal_close.text = Data.t("pack.done")
	if run.opened.is_empty():
		_reveal_title.text = Data.t("card.src." + str(run.pending_packs[0]))
		_reveal_face.card = {}
		_reveal_face.flip = 0.0
		_reveal_face.queue_redraw()
		_reveal_note.text = Data.t("pack.hint", {"n": left})
	elif _shown != run.opened.size():
		_shown = run.opened.size()
		_show_last(false)


## 다음 무료 팩을 깐다.
func open_next() -> void:
	var c: Dictionary = host.run.open_pending()
	if c.is_empty():
		return
	host._refresh()


## 상점 팩을 사서 바로 깐다(상점 탭 버튼).
func buy_pack() -> bool:
	var c: Dictionary = host.run.buy_pack()
	if c.is_empty():
		host._sfx.play("deny")
		return false
	host._sfx.play("coin")
	host._refresh()
	return true


func _show_last(all: bool) -> void:
	var run = host.run
	var c: Dictionary = run.opened[-1]
	_reveal_title.text = Data.t("card.src." + str(c.get("src", "shop"))) + ("" if run.opened.size() < 2 else "  ·  %d" % run.opened.size())
	_reveal_face.card = c
	var rar := int(c.get("rarity", 0))
	var notes: PackedStringArray = [Data.t("card.suit." + str(c["suit"]))]
	if int(c.get("essence", 0)) > 0:
		notes.append(Data.t("card.essence", {"n": int(c["essence"])}))
	elif str(c["kind"]) == "unit" and rar >= 2:
		var key := str(Data.balance()["epics"]["keys"].get(str(c["id"]), ""))
		if key != "":
			notes.append(Data.t("pack.key", {"name": Data.t("unit.%s.name" % key) if Data.balance()["units"].has(key) else Data.t("pack.keyLater")}))
	if all and run.opened.size() > 1:
		var names: PackedStringArray = []
		for k in run.opened.size() - 1:
			names.append(CardDraw.card_name(run.opened[k]))
		notes.append(Data.t("pack.alsoGot", {"list": ", ".join(names)}))
	_reveal_note.text = "  ·  ".join(notes)
	# 뒤집기: 뒷면 → 앞면, 에픽은 금빛 번쩍
	_reveal_face.flip = 0.0
	_reveal_face.glow = 0.0
	_reveal_face.pivot_offset = _reveal_face.size / 2.0
	_reveal_face.scale = Vector2(0.9, 0.9)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void:
		_reveal_face.flip = v
		_reveal_face.queue_redraw(), 0.0, 1.0, 0.42 if rar < 2 else 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_reveal_face, "scale", Vector2.ONE, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if rar >= 1:
		tw.tween_method(func(v: float) -> void:
			_reveal_face.glow = v
			_reveal_face.queue_redraw(), 0.0, 1.0 if rar >= 2 else 0.6, 0.5).set_delay(0.3)
	host._sfx.play("pack_open")
	if rar >= 2:
		host._sfx.play("jackpot")
		host._arena.shake(0.35)
