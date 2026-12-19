extends Control
## 화면 흐름: 타이틀 → 배치 → 전투 → 결과 → (다음 층 / 다시 등반)
## 화면은 1280×720 기준으로 코드에서 조립한다. 색·글꼴은 tokens.gd, 문구는 strings.json에서만 온다.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Run := preload("res://src/logic/run.gd")
const Arena := preload("res://src/ui/arena.gd")
const Sfx := preload("res://src/sound/sfx.gd")

const SPEEDS := [1, 2, 3]


## 유닛 카드 왼쪽의 표식. 전장의 유닛과 같은 형태 규칙을 쓴다.
class Mark:
	extends Control
	var role := "melee"
	var text := ""

	func _draw() -> void:
		var c := size / 2.0
		if role == "melee":
			var sb := T.box(T.BONE, T.GOLD, 2)
			sb.set_corner_radius_all(8)
			sb.anti_aliasing = true
			draw_style_box(sb, Rect2(Vector2.ZERO, size))
		elif role == "mid":
			var pts: PackedVector2Array = [Vector2(c.x, 0), Vector2(size.x, c.y), Vector2(c.x, size.y), Vector2(0, c.y)]
			draw_colored_polygon(pts, T.BONE)
			pts.append(pts[0])
			draw_polyline(pts, T.GOLD, 2.0, true)
		else:
			draw_circle(c, c.x, T.BONE)
			draw_arc(c, c.x - 1.0, 0.0, TAU, 32, T.GOLD, 2.0, true)
		var font := T.FONT_TITLE
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(font, Vector2(c.x - w / 2.0, c.y + (font.get_ascent(18) - font.get_descent(18)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, T.INK)


var run: Run = null
var selected := -1
var speed_idx := 0
var debug_on := false
var debug_speed := 1.0
var fixed_seed := -1

var _acc := 0.0
var _arena: Arena
var _sfx: Sfx
var _title: Control
var _game: Control
var _result: Control
var _debug: PanelContainer
var _debug_state: Label
var _cards: Array[Button] = []
var _card_hp: Array[ColorRect] = []
var _floor: Label
var _floor_max: Label
var _gold: Label
var _timer_fill: ColorRect
var _hint: Label
var _ver: Label
var _result_title: Label
var _result_body: Label
var btn_start: Button
var btn_fight: Button
var btn_speed: Button
var btn_sound: Button
var btn_result: Button


func _ready() -> void:
	_read_params()
	_build()
	_show_title()


func _read_params() -> void:
	# 웹: 주소 뒤에 ?seed=7&debug / 실행 파일: -- --seed=7 --debug
	var args := OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		if query is String:
			args = (query as String).trim_prefix("?").split("&", false)
	for raw in args:
		var a := raw.trim_prefix("--")
		if a == "debug":
			debug_on = true
		elif a.begins_with("seed=") and a.get_slice("=", 1).is_valid_int():
			fixed_seed = int(a.get_slice("=", 1)) & 0xFFFFFFFF


# ---------------------------------------------------------------- 화면 조립

func _label(parent: Node, text: String, font: Font, font_size: int, color: Color, pos: Vector2 = Vector2.ZERO) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _rect(parent: Node, color: Color, pos: Vector2, rect_size: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = pos
	r.size = rect_size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _button(parent: Node, kind: String, pos: Vector2 = Vector2.ZERO) -> Button:
	var b := Button.new()
	b.position = pos
	T.style_button(b, kind)
	parent.add_child(b)
	return b


func _layer(visible_now: bool) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = visible_now
	add_child(c)
	return c


func _gradient(colors: PackedColorArray, radial: bool) -> TextureRect:
	var g := Gradient.new()
	g.colors = colors
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0]) if colors.size() == 3 else PackedFloat32Array([0.0, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 144
	if radial:
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.42)
		tex.fill_to = Vector2(1.0, 0.9)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _build() -> void:
	add_child(_gradient([T.INK_2, T.INK], true))

	_arena = Arena.new()
	_arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena.gui_input.connect(_on_arena_input)
	add_child(_arena)

	_sfx = Sfx.new()
	add_child(_sfx)

	_build_title()
	_build_game()

	_ver = _label(self, "", T.FONT_BODY, 11, Color(T.BONE_DIM, 0.7))
	_ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ver.size = Vector2(400, 16)

	_build_debug()


func _build_title() -> void:
	_title = _layer(true)
	var veil := _gradient([Color(T.INK, 0.94), Color(T.INK, 0.7), Color(T.INK, 0.0)], false)
	_title.add_child(veil)
	_label(_title, Data.t("title.eyebrow"), T.spaced(T.FONT_BODY, 7), 14, T.GOLD, Vector2(96, 232))
	_rect(_title, T.GOLD, Vector2(96, 268), Vector2(1, 92))
	_rect(_title, T.GOLD, Vector2(99, 268), Vector2(1, 92))
	_label(_title, Data.meta()["name"], T.spaced(T.FONT_TITLE, 5), 84, T.BONE, Vector2(127, 262))
	_label(_title, Data.t("title.sub"), T.FONT_TITLE_LIGHT, 22, T.BONE_DIM, Vector2(127, 380))
	btn_start = _button(_title, "primary", Vector2(100, 464))
	btn_start.text = Data.t("title.start")
	btn_start.pressed.connect(func() -> void:
		_sfx.play("click")
		start_run())
	_label(_title, Data.t("title.note", {"v": Data.meta()["version"]}), T.FONT_BODY, 13, T.BONE_DIM, Vector2(96, 658))


func _build_game() -> void:
	_game = _layer(false)

	# 위쪽 정보 줄
	var left := HBoxContainer.new()
	left.position = Vector2(32, 14)
	left.add_theme_constant_override("separation", 10)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(left)
	_floor = _label(left, "", T.spaced(T.FONT_TITLE, 3), 34, T.BONE)
	_floor_max = _label(left, "", T.FONT_TITLE_LIGHT, 18, T.BONE_DIM)
	_floor_max.size_flags_vertical = Control.SIZE_SHRINK_END

	var right := HBoxContainer.new()
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_right = -32
	right.offset_top = 20
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(right)
	_gold = _label(right, "", T.FONT_TITLE, 18, T.GOLD_BRIGHT)
	btn_speed = _button(right, "small")
	btn_speed.custom_minimum_size.x = 72
	btn_speed.pressed.connect(func() -> void:
		speed_idx = (speed_idx + 1) % SPEEDS.size()
		_refresh())
	btn_sound = _button(right, "small")
	btn_sound.custom_minimum_size.x = 72
	btn_sound.pressed.connect(func() -> void:
		_sfx.on = not _sfx.on
		_refresh())

	_rect(_game, T.STONE, Vector2(32, 70), Vector2(1216, 2))
	_timer_fill = _rect(_game, T.GOLD, Vector2(32, 70), Vector2(1216, 2))

	# 아래쪽 줄: 유닛 카드, 안내, 전투 버튼
	_rect(_game, Color(T.INK, 0.86), Vector2(0, 608), Vector2(1280, 112))
	_rect(_game, T.STONE_2, Vector2(0, 608), Vector2(1280, 1))
	_hint = _label(_game, "", T.FONT_BODY, 15, T.BONE_DIM, Vector2(632, 628))
	_hint.size = Vector2(410, 72)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn_fight = _button(_game, "primary", Vector2(1072, 638))
	btn_fight.custom_minimum_size = Vector2(176, 52)
	btn_fight.pressed.connect(func() -> void:
		if run.start_battle():
			selected = -1
			_acc = 0.0
			_arena.reset()
			_sfx.play("click")
			_refresh())

	# 결과
	_result = ColorRect.new()
	(_result as ColorRect).color = Color(T.INK, 0.72)
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.visible = false
	_game.add_child(_result)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", T.box(Color(0, 0, 0, 0), T.STONE_2))
	frame.position = Vector2(424, 224)
	frame.size = Vector2(432, 272)
	_result.add_child(frame)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD))
	panel.position = Vector2(430, 230)
	panel.size = Vector2(420, 260)
	_result.add_child(panel)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	panel.add_child(col)
	_result_title = _label(col, "", T.spaced(T.FONT_TITLE, 16), 52, T.GOLD_BRIGHT)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body = _label(col, "", T.FONT_BODY, 17, T.BONE_DIM)
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	col.add_child(gap)
	btn_result = _button(col, "primary")
	btn_result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_result.pressed.connect(func() -> void:
		_sfx.play("click")
		if run.phase == "won":
			run.next_floor()
			_arena.reset()
			_refresh()
		else:
			start_run())


func _build_cards() -> void:
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_card_hp.clear()
	for i in run.roster.size():
		var type: String = run.roster[i]["type"]
		var role: String = Data.balance()["units"][type]["role"]
		var card := Button.new()
		card.position = Vector2(32 + i * 196, 628)
		card.size = Vector2(184, 72)
		card.add_theme_stylebox_override("normal", T.box(T.INK_2, T.STONE_2))
		card.add_theme_stylebox_override("hover", T.box(T.INK_2, T.GOLD))
		card.add_theme_stylebox_override("pressed", T.box(T.STONE, T.GOLD_BRIGHT))
		card.add_theme_stylebox_override("disabled", T.box(T.INK_2, T.STONE_2))
		card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		card.toggle_mode = true
		card.pressed.connect(_on_card_pressed.bind(i))
		_game.add_child(card)
		_game.move_child(card, _result.get_index())
		var mark := Mark.new()
		mark.role = role
		mark.text = Data.t("unit.%s.mark" % type)
		mark.position = Vector2(12, 16)
		mark.size = Vector2(40, 40)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(mark)
		_label(card, Data.t("unit.%s.name" % type), T.FONT_TITLE, 16, T.BONE, Vector2(64, 11))
		_label(card, "%s · %s" % [Data.t("role." + role), Data.t("unit.%s.skill" % type)], T.FONT_BODY, 12, T.BONE_DIM, Vector2(64, 34))
		_rect(card, T.STONE_2, Vector2(64, 56), Vector2(108, 3))
		_card_hp.append(_rect(card, T.GOLD, Vector2(64, 56), Vector2(108, 3)))
		_cards.append(card)


func _build_debug() -> void:
	# 전장 왼쪽 아래 빈 곳에 둔다. 버튼이나 배치 칸을 가리면 안 된다.
	_debug = PanelContainer.new()
	var sb := T.box(Color(T.INK, 0.92), T.GOLD)
	sb.set_content_margin_all(12)
	_debug.add_theme_stylebox_override("panel", sb)
	_debug.anchor_top = 1.0
	_debug.anchor_bottom = 1.0
	_debug.offset_left = 16
	_debug.offset_bottom = -124
	_debug.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_debug.custom_minimum_size.x = 232
	_debug.visible = false
	add_child(_debug)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_debug.add_child(col)
	_label(col, Data.t("debug.title"), T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT)
	var bal := Data.balance()
	_debug_slider(col, "debug.speed", 0.25, 4.0, 0.25, 1.0, func(v: float) -> void: debug_speed = v)
	_debug_slider(col, "debug.timeLimit", 10, 90, 5, bal["battle"]["timeLimitSec"], func(v: float) -> void: bal["battle"]["timeLimitSec"] = v)
	_debug_slider(col, "debug.enemyScale", 0.0, 0.5, 0.01, bal["run"]["enemyScalePerFloor"], func(v: float) -> void: bal["run"]["enemyScalePerFloor"] = v)
	_debug_slider(col, "debug.variance", 0.0, 0.5, 0.05, bal["battle"]["dmgVariance"], func(v: float) -> void: bal["battle"]["dmgVariance"] = v)
	_debug_state = _label(col, "", T.FONT_BODY, 12, T.BONE_DIM)
	var note := _label(col, Data.t("debug.note"), T.FONT_BODY, 12, T.BONE_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 208


func _debug_slider(col: VBoxContainer, key: String, lo: float, hi: float, step: float, value: float, apply: Callable) -> void:
	var row := HBoxContainer.new()
	col.add_child(row)
	var name_label := _label(row, Data.t(key), T.FONT_BODY, 12, T.BONE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := _label(row, str(snappedf(value, 0.01)), T.FONT_BODY, 12, T.BONE)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	slider.value_changed.connect(func(v: float) -> void:
		apply.call(v)
		value_label.text = str(snappedf(v, 0.01)))
	col.add_child(slider)


# ---------------------------------------------------------------- 흐름

func _show_title() -> void:
	_title.visible = true
	_game.visible = false
	_arena.run = null
	_arena.dim = true
	_arena.queue_redraw()
	_ver.text = "v." + Data.meta()["version"]
	_ver.position = Vector2(868, 698)


func _new_seed() -> int:
	if fixed_seed >= 0:
		return fixed_seed
	return (int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_usec()) & 0xFFFFFFFF


func start_run() -> void:
	run = Run.new(_new_seed())
	selected = -1
	_acc = 0.0
	_title.visible = false
	_game.visible = true
	_arena.run = run
	_arena.dim = false
	_arena.reset()
	_build_cards()
	_refresh()


## 단계가 바뀔 때마다 화면 글자와 버튼 상태를 맞춘다.
func _refresh() -> void:
	var deploy := run.phase == "deploy"
	_floor.text = Data.t("hud.floor", {"n": Data.roman(run.floor_no)})
	_floor_max.text = Data.t("hud.floorMax", {"n": Data.roman(int(Data.balance()["run"]["floors"]))})
	_gold.text = Data.t("hud.gold", {"n": run.gold})
	btn_speed.text = Data.t("hud.speed", {"n": SPEEDS[speed_idx]})
	btn_sound.text = Data.t("hud.soundOn" if _sfx.on else "hud.soundOff")
	_hint.text = Data.t("deploy.hint" if deploy else "battle.hint")
	btn_fight.text = Data.t("deploy.start" if deploy else "battle.running")
	btn_fight.disabled = not deploy
	_ver.text = Data.t("hud.seed", {"v": Data.meta()["version"], "seed": run.seed_value})
	_ver.position = Vector2(868, 588)
	for i in _cards.size():
		_cards[i].disabled = not deploy
		_cards[i].set_pressed_no_signal(deploy and i == selected)
		if deploy:
			_cards[i].modulate.a = 1.0
			_card_hp[i].size.x = 108
	if deploy:
		_timer_fill.size.x = 1216
	_debug.visible = debug_on

	var ended := run.phase in ["won", "over", "clear"]
	_result.visible = ended
	if ended:
		var kind := "win" if run.phase == "won" else ("clear" if run.phase == "clear" else "lose")
		_result_title.text = Data.t("result.%s.title" % kind)
		_result_title.add_theme_color_override("font_color", T.BLOOD_BRIGHT if kind == "lose" else T.GOLD_BRIGHT)
		if kind == "win":
			_result_body.text = Data.t("result.win.body", {"gold": run.last_gold})
		elif kind == "clear":
			_result_body.text = Data.t("result.clear.body", {"n": int(Data.balance()["run"]["floors"])})
		else:
			_result_body.text = Data.t("result.timeout.body" if run.battle.timeout else "result.lose.body", {"n": Data.roman(run.floor_no)})
		btn_result.text = Data.t("result.%s.btn" % kind)
	_arena.selected = selected
	_arena.queue_redraw()


func _on_card_pressed(i: int) -> void:
	if run.phase != "deploy":
		return
	selected = -1 if selected == i else i
	_sfx.play("click")
	_refresh()


func _on_arena_input(event: InputEvent) -> void:
	if run == null or run.phase != "deploy":
		return
	if event is InputEventMouseMotion:
		var cell := Arena.cell_at(event.position)
		var next := cell if Run.can_place(cell.x, cell.y) else Vector2i(-1, -1)
		if next != _arena.hover:
			_arena.hover = next
			_arena.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := Arena.cell_at(event.position)
		var at := -1
		for i in run.roster.size():
			if run.roster[i]["c"] == cell.x and run.roster[i]["r"] == cell.y:
				at = i
		if selected < 0:
			if at >= 0:
				selected = at
				_sfx.play("click")
		elif at == selected:
			selected = -1
		elif run.move_unit(selected, cell.x, cell.y):
			selected = -1
			_sfx.play("click")
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_on = not debug_on
		_debug.visible = debug_on and _game.visible


func _process(delta: float) -> void:
	if run == null:
		return
	if run.phase == "battle":
		var b: Dictionary = Data.balance()["battle"]
		var tick_len := 1.0 / float(b["tickRate"])
		_acc += minf(delta, 0.1) * SPEEDS[speed_idx] * debug_speed
		while _acc >= tick_len and run.phase == "battle":
			_acc -= tick_len
			run.tick()
			for e in run.battle.events:
				if e["type"] == "hit":
					_arena.add_hit(e, run.battle)
					_sfx.play("skill" if e["skill"] else "hit")
				else:
					_sfx.play("death")
		var limit := float(b["timeLimitSec"]) * float(b["tickRate"])
		_timer_fill.size.x = 1216.0 * maxf(0.0, 1.0 - run.battle.tick / limit)
		for i in _cards.size():
			var u := run.battle.units[i]  # 아군은 편성 순서대로 먼저 들어간다
			_card_hp[i].size.x = 108.0 * u.hp / u.max_hp
			_cards[i].modulate.a = 1.0 if u.alive else 0.4
		if run.phase != "battle":
			_sfx.play("lose" if run.phase == "over" else "win")
			_refresh()
	if debug_on:
		_debug_state.text = Data.t("debug.state", {"seed": run.seed_value, "floor": run.floor_no, "tick": run.battle.tick if run.battle else 0, "phase": run.phase})


# ---------------------------------------------------------------- 검증용 창구

func state() -> Dictionary:
	if run == null:
		return {"phase": "title"}
	var cells: Array = []
	for u in run.roster:
		cells.append(Vector2i(u["c"], u["r"]))
	return {"phase": run.phase, "floor": run.floor_no, "gold": run.gold, "seed": run.seed_value, "roster": cells}


func cell_center(c: int, r: int) -> Vector2:
	return Arena.to_screen(c + 0.5, r + 0.5)
