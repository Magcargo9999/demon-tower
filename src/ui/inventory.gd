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
	var tags: Array = []  # 결정 지점 정보: [[글자, 색], ...] 앞면이 다 뒤집힌 뒤 카드 아래에 띠로(승급 짝·제물·단련)

	func _draw() -> void:
		_draw_face()
		if flip < 0.98:
			return
		var y := size.y - 8.0
		for t: Array in tags:
			var txt := str(t[0])
			var col: Color = t[1]
			var tw := T.FONT_BODY_BOLD.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0
			var box := Rect2(Vector2((size.x - tw) / 2.0, y), Vector2(tw, 20))
			draw_style_box(T.box(col, Color(T.INK, 0.9), 1), box)
			draw_string(T.FONT_BODY_BOLD, box.position + Vector2(8, 15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, T.INK)
			y += 23.0

	func _draw_face() -> void:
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


# ---------------------------------------------------------------- 팩 까기 창(밀랍 개봉)

## 하우스 팩 그림: 검은 봉투 + 금박 테 + 시리즈 로마 숫자 + 붉은 밀랍 봉인.
## crack(0~1) = 밀랍이 갈라져 조각이 튐, open(0~1) = 덮개가 위로 젖혀짐. 상점 탭 카운터와 개봉 창이 같이 쓴다.
class SealPack:
	extends Control
	var series := 0
	var src := "house"
	var crack := 0.0
	var open := 0.0
	var press := 0.0  # 누르고 있는 동안 밀랍이 눌림(0~1)
	var glow := 0.0
	var dim := false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var body := Rect2(Vector2(0, h * 0.18), Vector2(w, h * 0.82))
		var gold := Color(T.GOLD, 0.45 if dim else 1.0)
		var paper := Color("1a1214") if src != "vault" else Color("141a16")
		if glow > 0.0:
			for k in 3:
				draw_style_box(T.box(Color(0, 0, 0, 0), Color(T.GOLD_BRIGHT, glow * (0.3 - k * 0.08)), 6 + k * 4), body.grow(6 + k * 6))
		# 덮개 안쪽(열리면 보임)
		if open > 0.0:
			var tip := Vector2(w / 2.0, body.position.y - h * 0.18 * open)
			draw_colored_polygon(PackedVector2Array([body.position, Vector2(body.end.x, body.position.y), tip]), Color("0e0a0b"))
		draw_style_box(T.box(paper, gold, 2), body)
		# 금박 안쪽 테와 모서리 장식
		var inner := body.grow(-8)
		draw_rect(inner, Color(gold, 0.55), false, 1.0)
		for cx in [inner.position.x, inner.end.x]:
			for cy in [inner.position.y, inner.end.y]:
				draw_circle(Vector2(cx, cy), 3.0, gold)
		# 시리즈 로마 숫자(시작 공통팩 = "◆", 간부 금고 = "Ⅹ")
		var label := "◆" if src == "start" else ("Ⅹ" if src == "vault" else Data.roman(series + 1))
		var fs := int(h * 0.16)
		draw_string(T.FONT_TITLE, Vector2(0, body.end.y - h * 0.12), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(T.GOLD_BRIGHT, 0.5 if dim else 0.9))
		# 덮개(닫힘: 아래로 접힌 삼각형, 열림: 위로 뒤집힘)
		var flap_y := body.position.y + h * 0.36 * (1.0 - open * 2.0)
		var flap := PackedVector2Array([body.position, Vector2(body.end.x, body.position.y), Vector2(w / 2.0, flap_y)])
		draw_colored_polygon(flap, paper.lightened(0.05))
		draw_polyline(PackedVector2Array([body.position, Vector2(w / 2.0, flap_y), Vector2(body.end.x, body.position.y)]), gold, 1.5)
		# 밀랍 봉인(덮개 끝). 갈라지면 네 조각이 바깥으로 튀고 사라진다.
		if crack >= 1.0:
			return
		var c := Vector2(w / 2.0, body.position.y + h * 0.36)
		var r := w * 0.13 * (1.0 - press * 0.08)
		var wax := Color("8e1b1b") if src != "vault" else Color("5b1a3a")
		var a := 1.0 - crack
		if crack <= 0.0:
			_blob(c, r, wax, a)
		else:
			for q in 4:
				var ang := PI / 4.0 + q * PI / 2.0
				var off := Vector2(cos(ang), sin(ang)) * (r * 0.2 + crack * r * 2.2)
				var pts := PackedVector2Array([c + off])
				for k in 7:
					var t := ang - PI / 4.0 + k * (PI / 2.0) / 6.0
					pts.append(c + off + Vector2(cos(t), sin(t)) * r)
				draw_colored_polygon(pts, Color(wax, a))
			for k in 3:  # 금 간 줄
				draw_line(c, c + Vector2(cos(k * 2.1), sin(k * 2.1)) * r * 1.2, Color(T.INK, a), 1.5)

	func _blob(c: Vector2, r: float, wax: Color, a: float) -> void:
		var pts := PackedVector2Array()
		for k in 18:  # 가장자리가 울퉁불퉁한 밀랍
			var t := k * TAU / 18.0
			pts.append(c + Vector2(cos(t), sin(t)) * r * (1.0 + 0.08 * sin(t * 5.0 + 1.3)))
		draw_colored_polygon(pts, Color(wax, a))
		draw_arc(c, r * 0.72, 0, TAU, 28, Color(wax.lightened(0.25), a), 2.0)
		draw_string(T.FONT_TITLE, c + Vector2(-r, r * 0.35), "♠", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.0), Color(wax.darkened(0.45), a))
		draw_arc(c + Vector2(-r * 0.3, -r * 0.3), r * 0.25, PI, PI * 1.5, 8, Color(1, 1, 1, 0.25 * a), 2.0)  # 광택


var _pack: SealPack
var _seal_btn: Button
var _faces: Array[CardFace] = []
var _stage := ""  # "" 닫힘, "sealed" 밀랍 그대로, "cards" 카드 펼침
var _queued := {}  # 사서 이미 깐(규칙상) 하우스 팩. 화면은 밀랍부터 보여 준다.
var _cards: Array = []  # 지금 펼친 카드들


func _build_reveal() -> void:
	_reveal = Control.new()
	_reveal.size = Vector2(1280, 720)
	_reveal.mouse_filter = Control.MOUSE_FILTER_STOP
	_reveal.visible = false
	add_child(_reveal)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.size = _reveal.size
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(dim)
	_reveal_title = Label.new()
	_reveal_title.add_theme_font_override("font", T.FONT_TITLE)
	_reveal_title.add_theme_font_size_override("font_size", 28)
	_reveal_title.add_theme_color_override("font_color", T.GOLD_BRIGHT)
	_reveal_title.position = Vector2(0, 48)
	_reveal_title.size = Vector2(1280, 40)
	_reveal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal.add_child(_reveal_title)
	_pack = SealPack.new()
	_pack.position = Vector2(520, 130)
	_pack.size = Vector2(240, 300)
	_pack.pivot_offset = _pack.size / 2.0
	_pack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(_pack)
	_seal_btn = Button.new()  # 밀랍 자리 누름(누르고 있으면 눌림, 떼면 갈라짐)
	_seal_btn.flat = true
	_seal_btn.focus_mode = Control.FOCUS_NONE
	_seal_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_seal_btn.position = _pack.position + Vector2(70, 120)
	_seal_btn.size = Vector2(100, 100)
	_seal_btn.button_down.connect(func() -> void:
		_pack.press = 1.0
		_pack.queue_redraw()
		host._sfx.play("press"))
	_seal_btn.pressed.connect(func() -> void: open_next())
	_reveal.add_child(_seal_btn)
	_reveal_note = Label.new()
	_reveal_note.add_theme_font_override("font", T.FONT_BODY)
	_reveal_note.add_theme_font_size_override("font_size", 14)
	_reveal_note.add_theme_color_override("font_color", T.BONE)
	_reveal_note.position = Vector2(140, 456)
	_reveal_note.size = Vector2(1000, 40)
	_reveal_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reveal_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal.add_child(_reveal_note)
	btn_reveal_next = host._button(_reveal, "primary", Vector2(440, 520))
	btn_reveal_next.size = Vector2(196, 52)
	btn_reveal_next.pressed.connect(func() -> void: open_next())
	btn_reveal_all = host._button(_reveal, "secondary", Vector2(648, 526))
	btn_reveal_all.size = Vector2(150, 42)
	btn_reveal_all.pressed.connect(func() -> void: open_next(true))
	btn_reveal_close = host._button(_reveal, "primary", Vector2(542, 610))
	btn_reveal_close.size = Vector2(196, 52)
	btn_reveal_close.pressed.connect(func() -> void:
		host.run.opened.clear()
		_cards.clear()
		_queued = {}
		_stage = ""
		host._sfx.play("click")
		host._refresh())


## 팩 까기 창을 띄울지: 정비 중 안 깐 무료 팩, 사서 아직 밀랍을 안 뗀 팩, 펼친 카드가 있으면.
func _refresh_reveal() -> void:
	var run = host.run
	var has_cards := _stage == "cards" and not _cards.is_empty()
	var want: bool = run != null and run.phase == "deploy" and (not run.pending_packs.is_empty() or not _queued.is_empty() or has_cards)
	_reveal.visible = want
	if not want:
		_stage = ""
		return
	if not has_cards:
		_stage = "sealed"
	var sealed := _stage == "sealed"
	var left: int = run.pending_packs.size()
	_pack.visible = sealed
	_seal_btn.visible = sealed
	btn_reveal_next.visible = sealed
	btn_reveal_all.visible = sealed and _queued.is_empty() and left > 1
	btn_reveal_close.visible = not sealed
	btn_reveal_next.text = Data.t("pack.unseal")
	btn_reveal_all.text = Data.t("pack.openAll")
	btn_reveal_close.text = Data.t("pack.done")
	if sealed:
		var src: String = str(_queued.get("src", "")) if not _queued.is_empty() else str(run.pending_packs[0])
		var ser: int = int(_queued.get("series", 0)) if not _queued.is_empty() else (int(Cards.pk()["start"]["series"]) if src == "start" else Cards.series_of_floor(run.floor_no))
		_pack.src = src
		_pack.series = ser
		_pack.crack = 0.0
		_pack.open = 0.0
		_pack.press = 0.0
		_pack.scale = Vector2.ONE
		_pack.rotation = 0.0
		_pack.modulate.a = 1.0
		_pack.queue_redraw()
		_reveal_title.text = _pack_title(src, ser)
		_reveal_note.text = Data.t("pack.sealHint", {"n": _pack_size(src)}) + ("" if left <= 1 or not _queued.is_empty() else "  ·  " + Data.t("pack.more", {"n": left}))
		for f in _faces:
			f.visible = false


func _pack_title(src: String, ser: int) -> String:
	if src == "house":
		return Data.t("pack.series.title", {"no": Data.roman(ser + 1), "name": Data.t("series.%s.name" % str(Cards.series(ser)["id"]))})
	return Data.t("card.src." + src)


func _pack_size(src: String) -> int:
	var pd: Dictionary = Cards.pk()
	match src:
		"start":
			return (pd["start"]["cards"] as Array).size()
		"vault":
			return int(pd["vault"].get("cards", 1))
	return int(pd["house"]["cards"])


## 밀랍을 뗀다: 사 둔 팩이면 그 팩, 아니면 무료 팩 하나(all이면 전부)를 까고 카드를 펼친다.
func open_next(all := false) -> void:
	var run = host.run
	if _stage != "sealed":
		return
	var cards: Array = []
	var src := ""
	if not _queued.is_empty():
		cards = _queued["cards"]
		src = str(_queued["src"])
		_queued = {}
	else:
		while not run.pending_packs.is_empty():
			var p: Dictionary = run.open_pending()
			if p.is_empty():
				break
			src = str(p["src"])
			cards += p["cards"]
			if not all:
				break
	if cards.is_empty():
		return
	_cards = cards
	_stage = "cards"
	_crack_then_fan()
	host._refresh()


## 상점 탭 카운터에서 하우스 팩을 산다. 카드는 규칙상 바로 들어오고, 화면은 밀랍 봉인부터.
func buy_pack(series := -1) -> bool:
	var p: Dictionary = host.run.buy_pack(series)
	if p.is_empty():
		host._sfx.play("deny")
		return false
	host._sfx.play("coin")
	_queued = p
	_stage = "sealed"
	host._refresh()
	return true


## 밀랍이 갈라지고 덮개가 열리며 카드가 부채꼴로 나와 한 장씩 뒤집힌다(에픽은 늦게, 금빛).
func _crack_then_fan() -> void:
	var run = host.run
	_pack.visible = true
	_pack.press = 0.0
	host._sfx.play("pack_open")
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		_pack.crack = v
		_pack.rotation = sin(v * 30.0) * 0.03 * (1.0 - v)
		_pack.queue_redraw(), 0.0, 1.0, 0.28)
	tw.tween_method(func(v: float) -> void:
		_pack.open = v
		_pack.queue_redraw(), 0.0, 1.0, 0.22)
	tw.tween_property(_pack, "modulate:a", 0.0, 0.25).set_delay(0.35)
	while _faces.size() < _cards.size():
		var f := CardFace.new()
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reveal.add_child(f)
		_faces.append(f)
	var n := _cards.size()
	var cw := 150.0 if n <= 5 else 118.0
	var ch := cw * 1.45
	var gap := 18.0
	var total := n * cw + (n - 1) * gap
	var x0 := (1280.0 - total) / 2.0
	var best := 0
	for i in _faces.size():
		var f := _faces[i]
		f.visible = i < n
		if i >= n:
			continue
		var c: Dictionary = _cards[i]
		var rar := int(c.get("rarity", 0))
		best = maxi(best, rar)
		f.card = c
		f.tags = card_tags(run, c)
		f.flip = 0.0
		f.glow = 0.0
		f.size = Vector2(cw, ch)
		f.pivot_offset = f.size / 2.0
		var mid := float(i) - (n - 1) / 2.0
		var dest := Vector2(x0 + i * (cw + gap), 150.0 + absf(mid) * 10.0)
		f.position = _pack.position + _pack.size / 2.0 - f.size / 2.0
		f.rotation = 0.0
		f.scale = Vector2(0.4, 0.4)
		f.modulate.a = 0.0
		var d := 0.45 + i * 0.09
		var ft := create_tween().set_parallel(true)
		ft.tween_property(f, "position", dest, 0.32).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ft.tween_property(f, "rotation", mid * 0.05, 0.32).set_delay(d)
		ft.tween_property(f, "scale", Vector2.ONE, 0.32).set_delay(d)
		ft.tween_property(f, "modulate:a", 1.0, 0.15).set_delay(d)
		var fd := d + 0.45 + i * 0.16 + (0.5 if rar >= 2 else 0.0)
		ft.tween_method(func(v: float) -> void:
			f.flip = v
			f.queue_redraw(), 0.0, 1.0, 0.42 if rar < 2 else 0.8).set_delay(fd).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if rar >= 1:
			ft.tween_method(func(v: float) -> void:
				f.glow = v
				f.queue_redraw(), 0.0, 1.0 if rar >= 2 else 0.6, 0.5).set_delay(fd + 0.3)
	if best >= 2:
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			host._sfx.play("jackpot")
			host._arena.shake(0.35))
	_reveal_title.text = _pack_title(src_of(_cards), int(_cards[0].get("series", Cards.series_of_floor(run.floor_no))))
	var notes: PackedStringArray = []
	for c: Dictionary in _cards:
		if str(c.get("temper", "")) != "":
			notes.append(Data.t("pack.temper", {"name": Data.t("unit.%s.name" % str(c["temper"]))}))
		elif int(c.get("essence", 0)) > 0:
			notes.append(Data.t("card.essence", {"n": int(c["essence"])}) + " (" + CardDraw.card_name(c) + ")")
		elif str(c["kind"]) == "unit" and int(c.get("rarity", 0)) >= 2:
			var key := str(Data.balance()["epics"]["keys"].get(str(c["id"]), ""))
			if key != "":
				notes.append(Data.t("pack.key", {"name": Data.t("unit.%s.name" % key) if Data.balance()["units"].has(key) else Data.t("pack.keyLater")}))
	_reveal_note.position.y = 150.0 + ch + 60.0  # 카드 아래 띠(승급 짝·제물) 자리를 비운다
	_reveal_note.text = "  ·  ".join(notes) if not notes.is_empty() else Data.t("pack.gotN", {"n": n})


## 팩에서 막 나온 카드가 지금 내 판에 무슨 뜻인지(오토체스 상점처럼 고르는 그 자리에서 보여 준다).
## 승급 짝이 맞음 / 핑 찍은(또는 정확히 그 재료인) 72악마 제물 / 중복이라 단련됨.
static func card_tags(run, c: Dictionary) -> Array:
	var out: Array = []
	if str(c.get("temper", "")) != "":
		out.append([Data.t("pack.tag.temper"), T.BONE])
		return out
	if str(c.get("kind", "")) != "unit" or int(c.get("essence", 0)) > 0:
		return out
	var id := str(c["id"])
	var mine: Array = []
	for i in run.roster.size():
		if str(run.roster[i]["type"]) == id:
			mine.append(i)
	var pair := false
	for a: int in mine:
		for j in run.roster.size():
			pair = pair or run.can_merge(a, j)
	if pair:
		out.append([Data.t("pack.tag.merge"), T.GOLD_BRIGHT])
	var offer := demon_for(run, id)
	if offer != "":
		out.append([Data.t("pack.tag.offer", {"name": Data.t("unit.%s.name" % offer)}), T.BLOOD_BRIGHT])
	return out


## 이 유닛이 제물이 되는 72악마(핑 찍은 악마 먼저, 그다음 재료 이름이 정확히 이 유닛인 악마). 없으면 "".
static func demon_for(run, type: String) -> String:
	for id: String in run.pins:
		for m: String in Run.demon_def(id)["mats"]:
			if Run._mat_ok(type, m):
				return id
	for id: String in Run.demon_types():
		if (Run.demon_def(id)["mats"] as Array).has(type):
			return id
	return ""


static func src_of(cards: Array) -> String:
	return str(cards[0].get("src", "house")) if not cards.is_empty() else "house"
