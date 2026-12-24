extends Control
## 화면 흐름: 타이틀 → 정비·배치 → 전투 → 결과 → (다음 층 / 다시 등반)
## 화면 구성은 /mnt/project-files/ui/wireframes-v0.5.html 을 따른다(한 화면 = 한 가지 일).
## 정비는 위쪽 탭(배치·정찰·상점·계약서·성좌·족보, prep_tabs.gd)으로 나누고, 배치 탭에는 전장·대기석·편성 족보 한 줄·전투 시작만 둔다.
## 화면은 1280×720 기준으로 코드에서 조립한다. 색·글꼴은 tokens.gd, 문구는 strings.json에서만 온다.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Run := preload("res://src/logic/run.gd")
const Arena := preload("res://src/ui/arena.gd")
const Sfx := preload("res://src/sound/sfx.gd")
const Yacht := preload("res://src/logic/yacht.gd")
const Battle := preload("res://src/logic/battle.gd")
const Art := preload("res://src/ui/art.gd")
const Dice3D := preload("res://src/ui/dice3d.gd")
const Ritual := preload("res://src/ui/ritual.gd")
const PrepTabs := preload("res://src/ui/prep_tabs.gd")
const UnitView := preload("res://src/ui/unit_view.gd")
const Inventory := preload("res://src/ui/inventory.gd")
const CardDraw := preload("res://src/ui/card_draw.gd")
const Meter := preload("res://src/ui/meter.gd")
const RoleBadge := preload("res://src/ui/role_badge.gd")
const Power := preload("res://src/logic/power.gd")
const FloorEditor := preload("res://src/ui/floor_editor.gd")
const VipTable := preload("res://src/meta/vip_table.tscn")
const MetaSave := preload("res://src/meta/meta_save.gd")
const CardBook := preload("res://src/meta/card3d.gd")

const SPEEDS := [1, 2, 4]


## 유닛 카드 왼쪽의 표식. 전장의 유닛과 같은 형태 규칙을 쓴다.
class Mark:
	extends Control
	var role := "melee"
	var text := ""
	var kind := ""
	var enemy := false
	var pip := 0
	var pip2 := 0
	var sil := false  # 아직 못 써 본 유닛: 실루엣만

	func _draw() -> void:
		# 둥근 먹빛 바탕 + 편 색 테두리 위에 원화 초상. 그림이 없는 종류만 옛 글자 표식을 쓴다.
		var c := size / 2.0
		var edge := T.BLOOD_BRIGHT if enemy else T.GOLD
		var sb := T.box(Color(T.INK, 0.95), edge, 2)
		sb.set_corner_radius_all(int(size.x * 0.5))
		sb.shadow_size = 0
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		if Art.has(kind) and sil:
			Art.draw_silhouette(self, kind, Rect2(Vector2(-3, -5), size + Vector2(6, 8)), enemy, enemy)
		elif Art.has(kind):
			Art.draw_portrait(self, kind, Rect2(Vector2(-3, -5), size + Vector2(6, 8)), enemy, Color.WHITE, enemy)
		else:
			var font := T.FONT_TITLE
			var fs := 17 if size.x >= 38 else 15
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2(c.x - w / 2.0, c.y + (font.get_ascent(fs) - font.get_descent(fs)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.BONE)
		if pip > 0:
			T.draw_pip(self, Vector2(size.x - 4, -4), pip, 9.0)
		if pip2 > 0:
			T.draw_pip(self, Vector2(size.x - 4, size.y + 2), pip2, 9.0)



## 대기석 기물과 끌고 가는 기물: 원화 전신을 발밑 그림자 위에 세운다(롤체 대기석처럼).
class Fig:
	extends Control
	var kind := ""
	var shade := true

	func _draw() -> void:
		if shade:
			draw_set_transform(Vector2(size.x * 0.5, size.y - 4.0), 0.0, Vector2(1.0, 0.3))
			draw_circle(Vector2.ZERO, size.x * 0.34, Color(0, 0, 0, 0.45))
			draw_set_transform(Vector2.ZERO)
		Art.draw_portrait(self, kind, Rect2(Vector2.ZERO, size))


## 결과 창의 유닛 그림(테 없이 크게).
class Portrait:
	extends Control
	var kind := ""
	var pip := 0

	func _draw() -> void:
		draw_set_transform(Vector2(size.x * 0.5, size.y - 3.0), 0.0, Vector2(1.0, 0.32))
		draw_circle(Vector2.ZERO, size.x * 0.36, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO)
		Art.draw_portrait(self, kind, Rect2(Vector2.ZERO, size))
		if pip > 0:
			T.draw_pip(self, Vector2(size.x + 8, 8), pip, 10.0)


## 승리 창 뒤에서 천천히 도는 금빛 살. 전멸 승리일수록 밝다.
class Rays:
	extends Control
	var power := 0.0
	var color := Color(1, 1, 1)
	var _t := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or power <= 0.0:
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		if power <= 0.0:
			return
		var n := 16
		var grow := minf(1.0, _t * 3.0)
		for i in n:
			var a := TAU * i / n + _t * 0.22
			var w := 0.085 + 0.03 * sin(_t * 1.7 + i * 1.9)
			var len := (560.0 + 70.0 * sin(_t * 1.3 + i * 2.7)) * grow
			var pts: PackedVector2Array = [Vector2.ZERO, Vector2.from_angle(a - w) * len, Vector2.from_angle(a + w) * len]
			var cols: PackedColorArray = [Color(color, 0.2 * power), Color(color, 0.0), Color(color, 0.0)]
			draw_polygon(pts, cols)

	func burst(p: float, c: Color) -> void:
		if not is_equal_approx(p, power) or c != color:
			_t = 0.0
		power = p
		color = c
		queue_redraw()


## 상점 카드의 설치물 표식: 전장과 같은 납작한 마름모.
class InstMark:
	extends Control
	var text := ""
	var kind := ""

	func _draw() -> void:
		var c := size / 2.0
		var path := "res://assets/processed/props/%s.png" % kind
		if kind != "" and ResourceLoader.exists(path):
			# 전장에 놓이는 그림 그대로(그림 안의 빈 여백은 잘라 낸다)
			var t := Art.tex("props/" + kind)
			var src := Rect2(Vector2(20, 56), Vector2(200, 190))
			var k := minf((size.x + 12.0) / src.size.x, (size.y + 12.0) / src.size.y)
			var sz := src.size * k
			draw_texture_rect_region(t, Rect2(c - sz / 2.0, sz), src)
			return
		var pts: PackedVector2Array = [Vector2(c.x, c.y - size.y * 0.3), Vector2(size.x, c.y), Vector2(c.x, c.y + size.y * 0.3), Vector2(0, c.y)]
		draw_colored_polygon(pts, Color(T.GOLD, 0.6))
		pts.append(pts[0])
		draw_polyline(pts, T.GOLD_BRIGHT, 1.5, true)
		var fs := 14
		var w := T.FONT_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(T.FONT_TITLE, Vector2(c.x - w / 2.0, c.y + (T.FONT_TITLE.get_ascent(fs) - T.FONT_TITLE.get_descent(fs)) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.BONE)

var run: Run = null
var selected := -1
var speed_idx := 0
var paused := false
var debug_on := false
var debug_speed := 1.0
var fixed_seed := -1

var _acc := 0.0
var _held: Array = []  # 궁극기 모으기 동안 붙잡아 둔 같은 틱의 전투 이벤트
var _arena: Arena
var _sfx: Sfx
var _title: Control
var _game: Control
var _result: Control
var _debug: PanelContainer
var _debug_state: Label
var _editor: PanelContainer  # 층 편집기(디버그 판에서 연다)
var _strip: Control
var _info: Panel
var _meter: Meter.Live  # 전황 칸의 딜 순위(전투·결과 때)
var _record: Meter.Board  # 결과 창의 판 기록(R)
var _meter_metric := 0  # 딜 순위 지표(준 피해·받은 피해·회복). 판이 바뀌어도 고른 것을 유지
var _score: Control
var _score_ally: Label
var _score_enemy: Label
var _score_ally_lbl: Label
var _score_enemy_lbl: Label
var _board: Panel
var _hud_left: Control
var _enemy_back: ColorRect
var _timer_back: ColorRect
var _frenzy_mark: ColorRect
var _frenzy_lbl: Label
var _timer_w := 160.0
const SCORE_Y := 10.0    # 위쪽 정보 줄(0~70) 안
const SCORE_H := 52.0
const SCORE_W := 400.0   # 넓을 때. 왼쪽 정보가 길면 핑 줄 앞까지 줄어든다
const ENEMY_BAR_W := 84.0
var _enemy_fill: ColorRect  # 퍼즐식: 남은 적 체력 합(진행 표시)
var _time: Label
var _lives: Label
var _st: Array[Dictionary] = []  # 전투 중 유닛 상태 카드
var _feed: Array[Dictionary] = []  # 중계 줄(최근 4개)
var _hover_bench := -1
var _pressed := false
var _dragging := false
var _deselect_on_release := false
var _press_pos := Vector2.ZERO
var _floor: Label
var _floor_max: Label
var _relic_lbl: Label  # 가진 유물 수(마우스를 올리면 이름과 효과)
var _gold: Label
var _timer_fill: ColorRect
var _ver: Label
var _result_title: Label
var _result_panel: Control
var _rays: Rays
var _result_was := false
var _result_body: Label
var btn_start: Button
var btn_continue: Button  # 저장본이 있을 때만(맵 첫 층에서 이어 하기)
var save_path := "user://save.json"
var _ritual: Ritual  # 계승 의식과 새 맵 소개 띠
var btn_fight: Button
var btn_speeds: Array[Button] = []
var btn_pause: Button
var btn_choices: Array[Button] = []
var _choice_row: HBoxContainer
var _choice := -1
var _yl: Control
var _dice: Array = []
var _dice3d: Dice3D
var _held_tags: Array[Label] = []
var _rows: Array[Dictionary] = []
var _stop_title: Label
var _stop_body: Label
var _got_body: Label
var _got_unit := ""
var _bet_label: Label
var _bet_note: Label
var btn_roll: Button
var btn_take: Button
var btn_suggest: Button  # 요트 추천 고정
var btn_bet_up: Button
var btn_bet_down: Button
var _essence: Label
var btn_sound: Button
var btn_result: Button
var btn_record: Button  # 결과 창 "판 기록"
var _merge: ColorRect
var _merge_col: VBoxContainer
var merge_a := -1
var merge_b := -1
var merge_keep := 0
var merge_pick := ""
var _yitems: Control  # 요트 화면 아이템 줄
var _yitem := -1  # 쓰려고 고른 요트 아이템(run.items 번호)
var _ydie := -1  # 고른 아이템이 쓸 주사위
var _ylead := 1  # 납 주사위 방향(+1/-1)
var btn_yitems: Array[Button] = []  # 승급 결과로 고른 변이(빈칸이면 일반)
var btn_merge_ok: Button
var btn_merge_cancel: Button
var btn_merge_pips: Array[Button] = []
var btn_contract: Button
var sel_inst := -1
var _tabs: PrepTabs  # 정비 위쪽 탭과 탭 화면들, 유닛 상세
var _pop: Panel  # 누른 유닛·설치물·적의 정보 카드(배치 탭 오른쪽, 롤체처럼 누르면 뜬다)
var _pop_body: Control
var btn_detail: Button
var btn_melt: Button  # 정보 카드의 녹이기(확인 창은 유닛 상세 위에)
var sel_enemy := -1  # 정보 카드에 띄운 적(배치 탭에서 적을 누르면)
var _ghost: Fig  # 대기석에서 끌고 가는 기물
var _tags: Control  # 배치 탭: 적 머리 위 지능 숫자
var btn_combo: Button  # 배치 탭 아래 줄의 편성 족보 한 줄(누르면 족보 탭)
var _map: Label
var _pin: Panel
var btn_reset: Button
var _ytable: Control  # 요트 족보표 화면(굴리기 화면과 따로)
var btn_table: Button
var btn_table_back: Button
var _ynext: Label
var _pin_label: Label  # 핑 줄 글(찍은 72악마와 재료 상태)
var _clue: Control  # 결과 창: 다음 배치의 단서(맞은 자리 지도 + 두 줄)
var _clue_heat := {}
var _clue_hot := [-1, -1]
var _clue_text: Label
var _drag_layer: Control  # 끄는 동안 바닥 표시(사거리·스킬·사거리 안 적)
var _drag_tip: Label
var _warns: Array[Dictionary] = []  # 보스 기믹 예고 칸(붉게 칠해지고 남은 시간이 줄어든다)
var _drop_ghost: Sprite2D  # 끄는 유닛이 놓일 칸에 서는 투명 빨간 실루엣
var _press_layer: Control  # 누른 자리에서 퍼지는 고리(맨 위)
var _rings: Array[Dictionary] = []
var _syn: Control  # 배치 탭 왼쪽 시너지 목록(혈통·역할군 한 목록, 켜진 것이 위로)
var _syn_hover := ""  # 커서를 올린(또는 누른) 시너지. 정보 카드 자리에 상세가 뜬다
var _syn_pin := ""
var _syn_all := false  # 꺼진 것까지 펼쳤나
var _syn_order: Array = []  # 끄는 동안 줄 순서를 그대로 두려고 기억한다
var _crown_drag := false  # 왕관을 끄는 중
var _vip: Control  # 메인 화면 = 하우스 VIP 테이블(카드깡·마도서·정산서). 런 중엔 없앤다
var _vip_layer: CanvasLayer
var _vip_continue: Button  # VIP 테이블 위 "이어하기"(저장본이 있을 때)
var _inv: Inventory  # 장비 가방·소모품 줄, 팩 까기 창, 카드 그림


func _ready() -> void:
	_read_params()
	# 말풍선 도움말(tooltip)처럼 글꼴을 따로 안 준 곳도 본문 글꼴로. 웹판은 시스템 글꼴이 없어 이게 없으면 한글이 □로 나온다.
	ThemeDB.fallback_font = T.FONT_BODY
	ThemeDB.fallback_font_size = 14
	get_tree().node_added.connect(_hook_press)  # 모든 버튼에 누름 반응(눌린 모양·고리·소리)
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
	_arena = Arena.new()
	_arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena.gui_input.connect(_on_arena_input)
	_arena.bench_rect_fn = bench_rect
	_arena.partner_hover.connect(func() -> void: _sfx.play("twinkle"))
	add_child(_arena)

	_sfx = Sfx.new()
	add_child(_sfx)

	_build_title()
	_build_game()

	_ver = _label(self, "", T.FONT_BODY, 11, Color(T.BONE_DIM, 0.7))
	_ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ver.size = Vector2(400, 16)

	_build_debug()

	_press_layer = Control.new()
	_press_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_press_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_press_layer.draw.connect(_draw_rings)
	add_child(_press_layer)


func _build_title() -> void:
	_title = _layer(true)
	var veil := _gradient([Color(T.INK, 0.93), Color(T.INK, 0.0)], false)
	(veil.texture as GradientTexture2D).gradient.offsets = PackedFloat32Array([0.0, 0.46])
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
	btn_continue = _button(_title, "primary", Vector2(100, 464))
	btn_continue.pressed.connect(func() -> void:
		_sfx.play("click")
		continue_run())
	_label(_title, Data.t("title.note", {"v": Data.meta()["version"]}), T.FONT_BODY, 13, T.BONE_DIM, Vector2(96, 658))


func _build_game() -> void:
	_game = _layer(false)
	var shade := _gradient([Color(T.INK, 0.92), Color(T.INK, 0.0)], false)
	(shade.texture as GradientTexture2D).fill_from = Vector2(0.5, 0.0)
	(shade.texture as GradientTexture2D).fill_to = Vector2(0.5, 1.0)
	shade.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shade.size = Vector2(1280, 150)
	_game.add_child(shade)

	# 위쪽 정보 줄: 층, 목숨, 금화 / (전투 중) 킬 점수와 남은 시간 / 소리
	var left := HBoxContainer.new()
	left.position = Vector2(32, 14)
	left.add_theme_constant_override("separation", 10)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(left)
	_floor = _label(left, "", T.spaced(T.FONT_TITLE, 2), 34, T.BONE)
	_floor_max = _label(left, "", T.FONT_TITLE_LIGHT, 18, T.BONE_DIM)
	_floor_max.size_flags_vertical = Control.SIZE_SHRINK_END
	_map = _label(left, "", T.FONT_BODY, 13, T.BONE_DIM)
	_map.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	left.add_child(gap)
	_lives = _label(left, "", T.FONT_BODY_BOLD, 16, T.BONE)
	_lives.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gold = _label(left, "", T.FONT_TITLE, 18, T.GOLD_BRIGHT)
	_gold.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_essence = _label(left, "", T.FONT_TITLE, 18, T.BLOOD_BRIGHT)
	_essence.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_relic_lbl = _label(left, "", T.FONT_TITLE, 16, Color("b48ce0"))
	_relic_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_relic_lbl.mouse_filter = Control.MOUSE_FILTER_STOP

	btn_sound = _button(_game, "small", Vector2(1168, 18))
	btn_sound.custom_minimum_size = Vector2(80, 34)
	btn_sound.pressed.connect(func() -> void:
		_sfx.on = not _sfx.on
		_refresh())

	_rect(_game, T.STONE_2, Vector2(32, 70), Vector2(1216, 1))

	# 핑 줄: 어느 화면에서든 같은 자리(와이어프레임 v0.2). 72악마 교환이 들어오면 찍은 악마가 여기에 뜬다.
	_pin = Panel.new()
	_pin.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.92), T.STONE_2))
	_pin.position = Vector2(916, 18)
	_pin.size = Vector2(240, 34)
	_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_pin)
	_pin_label = _label(_pin, Data.t("pin.none"), T.FONT_BODY, 12, T.BONE_DIM)
	_pin_label.size = _pin.size
	_pin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pin_label.clip_text = true

	# 전투 점수판(전투 중에만 보인다): 아군 수 · 남은 시간 · 잔여 적.
	# 위쪽 정보 줄 안(층·금화와 핑 줄 사이)에 얇게 넣어 전장 뒷줄과 보스를 가리지 않는다(2026-12-22 사용자 요청).
	_hud_left = left
	_score = Control.new()
	_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_score)
	_board = Panel.new()
	_board.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.94), T.STONE_2))
	_board.position = Vector2(470, SCORE_Y)
	_board.size = Vector2(SCORE_W, SCORE_H)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score.add_child(_board)
	var puzzle := bool(Data.balance()["battle"].get("puzzle", false))
	_score_ally = _label(_board, "0", T.FONT_TITLE, 30, T.GOLD_BRIGHT, Vector2(8, 2))
	_score_ally.custom_minimum_size.x = 36
	_score_ally.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_ally_lbl = _label(_board, Data.t("battle.allyLeft" if puzzle else "battle.ally"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(46, 17))
	_score_enemy = _label(_board, "0", T.FONT_TITLE, 30, T.BLOOD_BRIGHT)
	_score_enemy.custom_minimum_size.x = 36
	_score_enemy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_enemy_lbl = _label(_board, Data.t("battle.enemyLeft" if puzzle else "battle.enemy"), T.FONT_BODY, 12, T.BONE_DIM)
	_score_enemy_lbl.custom_minimum_size.x = 56
	_score_enemy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_enemy_back = _rect(_board, T.STONE_2, Vector2.ZERO, Vector2(ENEMY_BAR_W, 3))
	_enemy_fill = _rect(_board, T.BLOOD_BRIGHT, Vector2.ZERO, Vector2(ENEMY_BAR_W, 3))
	_time = _label(_board, "", T.FONT_BODY_BOLD, 18, T.BONE)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_back = _rect(_board, T.STONE_2, Vector2.ZERO, Vector2(10, 6))
	_timer_fill = _rect(_board, T.GOLD, Vector2.ZERO, Vector2(10, 6))
	_frenzy_mark = _rect(_board, T.BLOOD_BRIGHT, Vector2.ZERO, Vector2(2, 12))
	_frenzy_lbl = _label(_board, Data.t("battle.frenzy", {"n": int(Data.balance()["battle"]["frenzySec"])}), T.FONT_BODY, 10, T.BLOOD_BRIGHT)
	_layout_score()

	# 오른쪽 위 카드: 전투 중계(정비 때의 이번 층 정보는 정찰 탭으로 옮겼다)
	_info = Panel.new()
	_info.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.92), T.STONE_2))
	_info.position = Vector2(968, 86)
	_info.size = Vector2(280, 272)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_info)

	# 아래쪽 줄
	_rect(_game, Color(T.INK, 0.88), Vector2(0, 596), Vector2(1280, 124))
	_rect(_game, T.STONE_2, Vector2(0, 596), Vector2(1280, 1))
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_strip)
	# 배치 탭: 적 머리 위 지능 숫자(설명은 정찰 탭에)
	_tags = Control.new()
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_tags)
	_syn = Control.new()
	_syn.position = Vector2(20, 126)
	_syn.size = Vector2(216, 466)
	_syn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_syn)
	# 아래 줄 가운데: 편성 족보 한 줄. 누르면 족보 탭이 열린다
	btn_combo = Button.new()
	btn_combo.flat = true
	btn_combo.focus_mode = Control.FOCUS_NONE
	btn_combo.position = Vector2(672, 606)
	btn_combo.size = Vector2(376, 104)
	btn_combo.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_combo.pressed.connect(func() -> void: _tabs.open(PrepTabs.BOOK))
	_game.add_child(btn_combo)
	# 누른 유닛·설치물·적의 정보 카드: 보조 버튼(혼 계약 / 팔기)과 "상세"는 여기 안에만 있다
	_pop = Panel.new()
	_pop.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.96), T.GOLD, 2))
	_pop.position = Vector2(968, 128)
	_pop.size = Vector2(288, 460)
	_pop.mouse_filter = Control.MOUSE_FILTER_STOP
	_game.add_child(_pop)
	_pop_body = Control.new()
	_pop_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(_pop_body)
	_ghost = Fig.new()
	_ghost.size = Vector2(112, 132)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	_game.add_child(_ghost)
	_drag_layer = Control.new()
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drag_layer.draw.connect(_draw_drag)
	_game.add_child(_drag_layer)
	_game.move_child(_drag_layer, _ghost.get_index())  # 기물 밑, 전장 위
	_drop_ghost = Sprite2D.new()
	_drop_ghost.centered = false
	_drop_ghost.visible = false
	var sil := ShaderMaterial.new()
	sil.shader = Shader.new()
	sil.shader.code = "shader_type canvas_item;\nuniform vec4 tint : source_color = vec4(1.0, 0.16, 0.12, 0.42);\nvoid fragment() { float a = texture(TEXTURE, UV).a; COLOR = vec4(tint.rgb, tint.a * step(0.35, a)); }"
	_drop_ghost.material = sil
	_drag_layer.add_child(_drop_ghost)
	_drag_tip = _label(_game, "", T.FONT_BODY_BOLD, 13, T.BONE)
	_drag_tip.add_theme_stylebox_override("normal", T.box(Color(T.INK_2, 0.94), T.GOLD))
	_drag_tip.visible = false
	btn_contract = _button(_pop, "small", Vector2(14, 414))
	btn_contract.custom_minimum_size = Vector2(130, 34)
	btn_contract.size = Vector2(130, 34)
	btn_contract.focus_mode = Control.FOCUS_NONE
	btn_contract.pressed.connect(func() -> void:
		if sel_inst >= 0:
			if run.sell(sel_inst):
				_sfx.play("click")
			sel_inst = -1
		elif run.contract(selected):
			_sfx.play("contract")
		_refresh())
	btn_melt = _button(_pop, "small", Vector2(150, 414))
	btn_melt.custom_minimum_size = Vector2(62, 34)
	btn_melt.size = Vector2(62, 34)
	btn_melt.focus_mode = Control.FOCUS_NONE
	btn_melt.text = Data.t("melt.btn")
	btn_melt.pressed.connect(func() -> void:
		_tabs.melt = true
		_tabs.open_detail())
	btn_detail = _button(_pop, "small", Vector2(218, 414))
	btn_detail.custom_minimum_size = Vector2(58, 34)
	btn_detail.size = Vector2(58, 34)
	btn_detail.focus_mode = Control.FOCUS_NONE
	btn_detail.text = Data.t("pop.detail")
	btn_detail.pressed.connect(func() -> void: _tabs.open_detail())
	btn_reset = _button(_game, "small", Vector2(1072, 602))
	btn_reset.custom_minimum_size = Vector2(176, 32)
	btn_reset.size = Vector2(176, 32)
	btn_reset.text = Data.t("deploy.reset")
	btn_reset.pressed.connect(func() -> void:
		if run.reset_layout():
			_sfx.play("click")
		selected = -1
		sel_inst = -1
		_refresh())
	btn_fight = _button(_game, "primary", Vector2(1072, 644))
	btn_fight.custom_minimum_size = Vector2(176, 56)
	btn_fight.text = Data.t("deploy.start")
	btn_fight.pressed.connect(func() -> void:
		if run.start_battle():
			selected = -1
			sel_inst = -1
			sel_enemy = -1
			_drop_drag()
			_acc = 0.0
			_held.clear()
			paused = false
			_feed.clear()
			_arena.reset()
			_sfx.play("click")
			_refresh())
	for i in SPEEDS.size():
		var sb := _button(_game, "small", Vector2(1012 + i * 56, 648))
		sb.custom_minimum_size = Vector2(52, 44)
		sb.text = Data.t("hud.speedN", {"n": SPEEDS[i]})
		sb.pressed.connect(func() -> void:
			speed_idx = i
			_refresh())
		btn_speeds.append(sb)
	btn_pause = _button(_game, "small", Vector2(1188, 648))
	btn_pause.custom_minimum_size = Vector2(60, 44)
	btn_pause.pressed.connect(func() -> void:
		paused = not paused
		_refresh())

	_tabs = PrepTabs.new()  # 탭 화면은 전장·아래 줄을 덮고, 요트·의식·승급·결과 창 밑에 깔린다
	_game.add_child(_tabs)
	_tabs.setup(self)
	_inv = Inventory.new()
	_game.add_child(_inv)
	_inv.setup(self)

	_ritual = Ritual.new()
	_ritual.host = self
	_ritual.build_banner(_game)
	_build_yacht()
	_game.add_child(_ritual)
	_ritual.setup(self)
	_build_merge()

	# 결과
	_result = ColorRect.new()
	(_result as ColorRect).color = Color(T.INK, 0.72)
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.visible = false
	_game.add_child(_result)
	_rays = Rays.new()
	_rays.position = Vector2(640, 250)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.add_child(_rays)
	var panel := PanelContainer.new()
	_result_panel = panel
	var psb := T.box(T.INK_2, T.GOLD)
	psb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", psb)
	panel.position = Vector2(400, 96)
	panel.size = Vector2(480, 460)
	panel.pivot_offset = Vector2(240, 230)
	_result.add_child(panel)
	btn_record = _button(_result, "small", Vector2(1012, 648))  # 오른쪽 아래(전투 때 배속 버튼 자리): 결과 창 높이를 건드리지 않는다
	btn_record.custom_minimum_size = Vector2(236, 44)
	btn_record.text = Data.t("record.btn")
	btn_record.focus_mode = Control.FOCUS_NONE
	btn_record.pressed.connect(_toggle_record)
	_record = Meter.Board.new()
	_record.set_anchors_preset(Control.PRESET_FULL_RECT)
	_record.visible = false
	_result.add_child(_record)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	_result_title = _label(col, "", T.spaced(T.FONT_TITLE, 8), 46, T.GOLD_BRIGHT)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body = _label(col, "", T.FONT_BODY, 16, T.BONE)
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_clue(col)
	_choice_row = HBoxContainer.new()
	_choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_row.add_theme_constant_override("separation", 10)
	col.add_child(_choice_row)
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 6
	col.add_child(gap2)
	btn_result = _button(col, "primary")
	btn_result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_result.pressed.connect(func() -> void:
		if _result.modulate.a < 0.99:  # 창이 떠오르는 중: 다 뜨면 누른다(행동 버퍼, 안 보이는 버튼을 실수로 누르지 않게)
			_buffer(_try_result)
			return
		_sfx.play("click")
		if run.phase in ["won", "lost"]:
			_got_unit = ""
			if _choice >= 0 and run.can_take():
				_got_unit = Data.t("yacht.gotCard", {"name": CardDraw.card_name(run.choices[_choice])})
				run.pick_reward(_choice)
			_choice = -1
			run.to_yacht()
			_refresh()
		else:  # 런 끝: 메인 화면(VIP 테이블)으로 돌아가 정산서
			_show_title(run.meta_result()))


static func bench_rect(slot: int) -> Rect2:
	return Rect2(32 + slot * 158, 640, 150, 70)


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## "지능 6 전술형".
func _intel_text(n: int) -> String:
	return Data.t("intel.label", {"n": n, "band": Data.t("intel.%d" % Battle.band_of(n))})


## 눈 이름과 강화 단계: "삼각 +1".
func _pip_text(pip: int, boost: int) -> String:
	var t := Data.t("pip.%d" % pip)
	return t + (" " + Data.t("pip.boost", {"n": boost}) if boost > 0 else "")


## 대기석·승급 창의 유닛 카드: 이름, 등급·역할, 남은 눈.
func _roster_card(parent: Node, rect: Rect2, u: Dictionary, lit: bool, sil: bool = false) -> Panel:
	var type: String = u["type"]
	var card := _unit_card(parent, rect, type, lit, u["pip"], u["pip2"], sil)
	var info: Dictionary = Data.balance()["units"][type]
	var role := Data.t("role." + info["role"])
	if int(info["tier"]) > 0:
		role = Data.t("merge.result", {"tier": Data.t("tier.%d" % int(info["tier"])), "role": role})
	_label(card, role, T.FONT_BODY, 12, T.BONE_DIM, Vector2(58, 32))
	if not u.get("soul", true):
		_chip(card, Data.t("soul.pact"), Vector2(4, -9), T.BLOOD, T.BONE)
	if u["pip"] > 0:
		var pips := _pip_text(u["pip"], u["boost"])
		if u["pip2"] > 0:
			pips += " · " + _pip_text(u["pip2"], u["boost2"])
		_label(card, pips, T.FONT_BODY_BOLD, 12, T.GOLD_BRIGHT, Vector2(58, 48))
	return card


## 카드 모서리의 작은 표: 결사(빨강), 합(금색).
func _chip(parent: Node, text: String, pos: Vector2, bg: Color, fg: Color) -> void:
	var p := Panel.new()
	var sb := T.box(bg, bg)
	sb.set_corner_radius_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = Vector2(maxf(18.0, T.FONT_BODY_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12.0), 17)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var l := _label(p, text, T.FONT_BODY_BOLD, 11, fg)
	l.size = p.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## 유닛 카드 한 장(대기석, 전투 중 상태 줄에서 같이 쓴다).
func _unit_card(parent: Node, rect: Rect2, type: String, lit: bool, pip: int = 0, pip2: int = 0, sil: bool = false) -> Panel:
	var card := Panel.new()
	var tier := int(Data.balance()["units"].get(type, {}).get("tier", 0))
	card.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD_BRIGHT if lit else (T.STONE_2 if sil else Color(T.tier_color(tier), 0.8)), 2))  # 테 = 등급 색(시안 B)
	card.position = rect.position
	card.size = rect.size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(card)
	var role: String = Data.balance()["units"][type]["role"]
	var mark := Mark.new()
	mark.role = role
	mark.text = Data.t("unit.%s.mark" % type)
	mark.kind = type
	mark.position = Vector2(7, 12)
	mark.size = Vector2(44, 44)
	mark.pip = pip
	mark.pip2 = pip2
	mark.sil = sil
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(mark)
	_label(card, Data.t("unit.unseen") if sil else Data.t("unit.%s.name" % type), T.FONT_TITLE, 15, T.BONE, Vector2(58, 10))
	if sil:  # 아직 못 써 본 유닛은 역할도 가린다
		return card
	var roles: Array = Data.balance()["units"][type].get("roles", [])
	var badges := Control.new()  # 역할 문장: 초상 아래(고리 = 등급 색)
	badges.position = Vector2(4, rect.size.y - 18)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badges.draw.connect(func() -> void:
		for i in roles.size():
			T.draw_role_badge(badges, Vector2(8 + i * 17, 8), 7.5, str(roles[i]), tier))
	card.add_child(badges)
	return card


## 오른쪽 위 중계 카드(전투·결과 때만).
func _build_info() -> void:
	if _meter != null and is_instance_valid(_meter):
		_meter_metric = _meter.metric
	_clear(_info)
	_meter = null
	_info.size = Vector2(280, 272)
	if run != null and run.battle != null:  # 전투·결과: 위는 딜 순위, 아래는 최근 처치 두 줄
		_meter = Meter.Live.new()
		_meter.bt = run.battle
		_meter.metric = _meter_metric
		_meter.feed = _feed
		_info.size.y = _meter.want_height()
		_meter.size = _info.size
		_info.add_child(_meter)
		return
	_label(_info, Data.t("feed.title"), T.FONT_TITLE, 17, T.BONE, Vector2(14, 10))
	if _feed.is_empty():
		_label(_info, Data.t("feed.empty"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(14, 44))
	for i in _feed.size():
		var line: Dictionary = _feed[i]
		var l := _label(_info, line["text"], T.FONT_BODY, 13, T.GOLD_BRIGHT if line["ally"] else T.BLOOD_BRIGHT, Vector2(14, 44 + i * 30))
		l.modulate.a = 1.0 if i == _feed.size() - 1 else 0.7


## 배치 탭: 적 머리 위에 지능 숫자만 남긴다(적 하나하나의 설명은 정찰 탭).
func _build_tags() -> void:
	_clear(_tags)
	_tags.visible = run.phase == "deploy" and not _tabs.covering()
	if not _tags.visible:
		return
	for e: Dictionary in run.enemies:
		var head := Arena.to_screen(e["x"], e["y"]) - Vector2(0, float(Art.info(e["type"]).get("h", 80)) * Arena.vs + 22.0)
		var l := _label(_tags, Data.t("info.intel", {"n": e["intel"]}), T.FONT_BODY_BOLD, 12, T.BONE, head - Vector2(30, 0))
		l.size = Vector2(60, 16)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", T.INK)
		l.add_theme_constant_override("outline_size", 4)
		if Data.balance()["units"].get(e["type"], {}).get("hazard", false):
			continue
		var et := RoleBadge.new()  # 역할 문장 + 위력(층 배율 포함)
		et.of_type(e["type"], 0, true, false)
		et.power = Power.of_enemy(e)
		et.fit()
		et.position = head - Vector2(et.size.x * 0.5, 22)
		_tags.add_child(et)
	for u: Dictionary in run.roster:  # 출전한 아군도 같은 줄(단련·계약 반영)
		if int(u["c"]) < 0:
			continue
		var at := RoleBadge.new()
		at.of_type(u["type"], int(u.get("lv", 0)), bool(u.get("soul", true)))
		var top := Arena.to_screen(float(u["c"]) + 0.5, float(u["r"]) + 0.5) - Vector2(0, float(Art.info(u["type"]).get("h", 80)) * Arena.vs + 26.0)
		at.position = top - Vector2(at.size.x * 0.5, 0)
		_tags.add_child(at)


## 누른 것의 정보 카드(롤체처럼 오른쪽에 뜬다): 그림, 이름, 수치·스킬·지능·눈·승급 경로, 보조 버튼과 "상세".
## 적을 누르면 같은 카드에 적 정보가 뜬다(버튼 없음).
func _build_pop() -> void:
	_clear(_pop_body)
	if sel_enemy >= run.enemies.size():
		sel_enemy = -1
	var any := sel_inst >= 0 or (selected >= 0 and selected < run.roster.size()) or sel_enemy >= 0
	if _syn_hover != "" and not _dragging and run.phase == "deploy" and not _tabs.covering():
		_pop.visible = true
		btn_contract.visible = false
		btn_detail.visible = false
		_syn_detail(_syn_hover)
		return
	_pop.visible = run.phase == "deploy" and any and not _tabs.covering()  # 끄는 동안에도 끄는 유닛 카드가 남는다
	if not _pop.visible:
		return
	btn_contract.visible = false
	btn_melt.visible = false
	btn_detail.visible = sel_enemy < 0
	if sel_inst >= 0:
		var it: Dictionary = run.installs[sel_inst]
		var type: String = it["type"]
		var frame := _card_frame(false)
		var mark := new_inst_mark(type)
		mark.position = Vector2(72, 10)
		mark.size = Vector2(120, 120)
		frame.add_child(mark)
		_label(_pop_body, Data.t("inst.%s.name" % type), T.FONT_TITLE, 20, T.BONE, Vector2(14, 160))
		_label(_pop_body, Data.t("detail.inst") + " · " + Data.t("inst.%s.short" % type), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 190))
		_card_text(Data.t("inst.%s.desc" % type), T.BONE, 216, 54)
		_label(_pop_body, Data.t("detail.instNow"), T.FONT_BODY_BOLD, 12, T.BONE, Vector2(14, 282))
		_card_text(_tabs._inst_now(run, type), T.GOLD_BRIGHT, 302, 40)
		_card_text(Data.t("inst.hint"), T.BONE_DIM, 360, 36)
		btn_contract.text = Data.t("inst.sell", {"n": run.sell_value(sel_inst)})
		btn_contract.disabled = false
		btn_contract.visible = true
		return
	var enemy := sel_enemy >= 0
	var u: Dictionary = run.enemies[sel_enemy] if enemy else run.roster[selected]
	var type: String = u["type"]
	var info: Dictionary = Data.balance()["units"][type]
	var k: float = float(u.get("scale", 1.0)) if enemy else 1.0
	var frame := _card_frame(enemy)
	var pic := PrepTabs.Pic.new()
	pic.kind = type
	pic.enemy = enemy
	pic.size = frame.size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	if not enemy:  # ♦ 장비 3칸(그림 칸 오른쪽 아래)
		var gear: Array = u.get("gear", [])
		for gi in int(Data._load("gear")["slots"]):
			var ch := Inventory.Chip.new()
			ch.id = str(gear[gi]) if gi < gear.size() else ""
			ch.empty = gi >= gear.size()
			ch.position = Vector2(frame.size.x - 3 * 32 - 4 + gi * 32, frame.size.y - 34)
			ch.size = Vector2(28, 28)
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(ch)
	var rt := RoleBadge.new()  # 그림 칸 왼쪽 위: 역할 문장 + 첫 역할 이름 + 위력
	rt.of_type(type, 0 if enemy else int(u.get("lv", 0)), true if enemy else bool(u.get("soul", true)))
	if enemy:
		rt.power = Power.of_enemy(u)
	rt.names = true
	rt.fit()
	rt.position = Vector2(6, 6)
	rt.tooltip_text = Data.t("power.tip")
	frame.add_child(rt)
	var nl := _label(_pop_body, Data.t("unit.%s.name" % type), T.FONT_TITLE, 20, T.BLOOD_BRIGHT if enemy else T.BONE, Vector2(14, 158))
	if not enemy and not u["soul"]:
		_chip(_pop_body, Data.t("soul.pact"), Vector2(22 + nl.get_minimum_size().x, 164), T.BLOOD, T.BONE)
	var sub := Data.t("card.enemy", {"role": Data.t("role." + info["role"])}) if enemy else Data.t("pop.unit", {"tier": Data.t("tier.%d" % int(info["tier"])), "role": Data.t("role." + info["role"])})
	_label(_pop_body, sub + " · " + _syn_tags(type), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 188))
	_label(_pop_body, Data.t("detail.statLine", {"hp": roundi(float(info["hp"]) * k * (1.0 + Run.temper_step() * (0 if enemy else int(u.get("lv", 0))))), "atk": PrepTabs._atk_text({"grade": int(info.get("grade", 0)), "lv": 0 if enemy else int(u.get("lv", 0))}), "range": "%.1f" % float(info["range"])}) + " · " + Data.t("syn.armor", {"d": roundi(float(info.get("def", 0)) * k), "r": roundi(float(info.get("res", 0)) * k)}), T.FONT_BODY, 12, T.BONE, Vector2(14, 212))
	# 고유 스킬 한 줄 + 설명(72악마는 궁극기)
	var named := bool(info.get("named", false))
	if named:
		var ult: Dictionary = Run.demon_def(type)["ult"]
		_card_text(Data.t("detail.ult", {"name": Data.t("ult.%s.name" % str(ult["kind"]))}) + "\n" + Data.t("ult.%s.desc" % str(ult["kind"])), T.GOLD_BRIGHT, 232, 34)
	else:
		_card_text(Data.t("detail.skill", {"name": Data.t("unit.%s.skill" % type), "cd": info["skill"]["cd"], "mult": info["skill"]["mult"]}) + "\n" + Data.t("unit.%s.skillDesc" % type), T.BONE, 232, 34)
	_label(_pop_body, _intel_text(int(u["intel"])), T.FONT_BODY_BOLD, 12, T.BLOOD_BRIGHT if enemy else T.GOLD_BRIGHT, Vector2(14, 272))
	_card_text(Data.t("intel.desc.%d" % Battle.band_of(int(u["intel"]))), T.BONE_DIM, 290, 40)
	if enemy:
		return
	if int(u["pip"]) > 0:
		var pips := _pip_text(u["pip"], u["boost"]) + ": " + Data.t("pip.%d.desc" % int(u["pip"]))
		if int(u["pip2"]) > 0:
			pips += "\n" + _pip_text(u["pip2"], u["boost2"]) + ": " + Data.t("pip.%d.desc" % int(u["pip2"]))
		if int(u.get("pip3", 0)) > 0:  # 72악마의 셋째 눈(승급 경로 줄 자리를 쓴다)
			pips += "\n" + _pip_text(u["pip3"], 0) + ": " + Data.t("pip.%d.desc" % int(u["pip3"]))
		_card_text(pips, T.GOLD_BRIGHT, 334, 74 if named else 36)
	if not named:
		var nxt: String = info.get("next", "")
		var path := Data.t("detail.top")
		if nxt != "" and Data.balance()["units"].has(nxt):
			path = Data.t("detail.merge", {"a": Data.t("unit.%s.name" % type), "b": Data.t("unit.%s.name" % nxt), "tier": Data.t("tier.%d" % int(Data.balance()["units"][nxt]["tier"]))})
		var gl: Array = u.get("gear", [])
		if not gl.is_empty():
			var gn: PackedStringArray = []
			for g in gl:
				gn.append(Data.t("gear.%s.name" % str(g)))
			path = Data.t("pop.gear", {"list": ", ".join(gn)}) + "\n" + path
		_card_text(path, T.BONE_DIM, 374, 34)
	if not u["soul"]:
		btn_contract.text = Data.t("soul.buy", {"n": run.contract_cost(selected)})
		btn_contract.disabled = not run.can_contract(selected)
		btn_contract.visible = true
	else:
		var kl := _label(_pop_body, Data.t("pop.keptShort"), T.FONT_BODY_BOLD, 11, T.GOLD_BRIGHT, Vector2(14, 416))
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		kl.custom_minimum_size = Vector2(130, 0)
	if not Run.is_named(type):
		btn_melt.visible = true
		btn_melt.disabled = not run.can_melt(selected)


## 정보 카드 위쪽 그림 칸.
func _card_frame(enemy: bool) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", T.box(T.INK, T.BLOOD if enemy else T.STONE_2))
	p.position = Vector2(12, 12)
	p.size = Vector2(264, 138)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop_body.add_child(p)
	return p


## 정보 카드 안의 줄바꿈 글(너비 260).
func _card_text(text: String, color: Color, y: float, h: float) -> Label:
	var l := _label(_pop_body, text, T.FONT_BODY, 12, color, Vector2(14, y))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(260, 0)
	l.size = Vector2(260, h)
	return l


## 대기석 칸 하나: 받침 위에 기물(원화 전신)을 세우고, 결사·눈·이름은 작은 표로만.
func _bench_fig(rect: Rect2, u: Dictionary, lit: bool) -> Panel:
	var plate := Panel.new()
	var tier := int(Data.balance()["units"].get(u["type"], {}).get("tier", 0))
	plate.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.9), T.GOLD_BRIGHT if lit else Color(T.tier_color(tier), 0.8), 2))  # 테 = 등급 색(시안 B)
	plate.position = rect.position
	plate.size = rect.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(plate)
	var fig := Fig.new()
	fig.kind = u["type"]
	fig.position = Vector2(rect.size.x * 0.5 - 40.0, -18.0)
	fig.size = Vector2(80, 86)
	fig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(fig)
	var tag := Control.new()  # 역할 문장 + 위력(단련·계약 반영)
	tag.position = Vector2(4, 6)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.draw.connect(func() -> void: CardDraw.draw_unit_tag(tag, u["type"], Vector2.ZERO, 7.0, int(u.get("lv", 0)), bool(u.get("soul", true))))
	plate.add_child(tag)
	if not u.get("soul", true):
		_chip(plate, Data.t("soul.pact"), Vector2(4, -9), T.BLOOD, T.BONE)
	var nl := _label(plate, Data.t("unit.%s.name" % u["type"]), T.FONT_BODY_BOLD, 11, T.BONE, Vector2(6, rect.size.y - 18))
	nl.add_theme_color_override("font_outline_color", T.INK)
	nl.add_theme_constant_override("outline_size", 4)
	if int(u["pip"]) > 0:
		var pip := Control.new()
		pip.position = Vector2(rect.size.x - 14, rect.size.y - 14)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.draw.connect(func() -> void: T.draw_pip(pip, Vector2.ZERO, int(u["pip"]), 8.0))
		plate.add_child(pip)
	return plate


## 핑 찍은 72악마가 지금 데려갈 유닛 번호들(demon_state가 고른 재료 자리).
func _offer_marks() -> Dictionary:
	var out := {}
	for id: String in run.pins:
		for m: Dictionary in run.demon_state(id)["mats"]:
			if int(m["idx"]) >= 0:
				out[int(m["idx"])] = id
	return out


## 아래쪽 줄을 지금 단계에 맞게 다시 만든다. 정비: 대기석 / 전투: 출전 유닛 상태.
func _build_strip() -> void:
	_clear(_strip)
	_st.clear()
	if run.phase in ["deploy", "yacht"]:
		if run.phase == "deploy":  # 편성 족보 한 줄(누르면 족보 탭). 버튼 자리는 btn_combo가 맡는다
			var cbox := Panel.new()
			cbox.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD if run.deploy_combo()["kind"] != "none" else T.STONE_2))
			cbox.position = btn_combo.position
			cbox.size = btn_combo.size
			cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_strip.add_child(cbox)
			_combo_lines(cbox, run.deploy_combo(), Vector2(14, 8), 348.0)
			var more := _label(cbox, Data.t("deploy.comboOpen") + " ›", T.FONT_BODY, 11, T.BONE_DIM, Vector2(14, 8))
			more.size = Vector2(348, 14)
			more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label(_strip, Data.t("deploy.bench"), T.FONT_BODY_BOLD, 13, T.BONE, Vector2(32, 605))
		var count := _label(_strip, Data.t("deploy.countHint", {"n": run.deployed_count(), "max": run.deploy_slots()}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(84, 606))
		count.name = "count"
		var offered := _offer_marks()
		for s in Run.bench_slots():
			var idx := run.unit_at(-1, s)
			var rect := bench_rect(s)
			if idx >= 0 and idx != _arena.drag_idx:
				var card := _bench_fig(rect, run.roster[idx], idx == selected)
				var partner := false
				for j in run.roster.size():
					partner = partner or run.can_merge(idx, j)
				if partner:
					_chip(card, Data.t("deploy.merge"), Vector2(rect.size.x - 22, -9), T.GOLD, T.INK)
				if offered.has(idx):  # 핑 찍은 72악마에 바칠 유닛(모든 길이 "제물"로 모이게)
					_chip(card, Data.t("deploy.offer"), Vector2(rect.size.x * 0.5 - 16, -9), T.BLOOD_BRIGHT, T.INK)
			else:
				var empty := Panel.new()
				var sb := T.box(Color(T.INK_2, 0.5), T.GOLD if selected >= 0 and _hover_bench == s else T.STONE_2)
				empty.add_theme_stylebox_override("panel", sb)
				empty.position = rect.position
				empty.size = rect.size
				empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_strip.add_child(empty)
				var l := _label(empty, Data.t("deploy.empty"), T.FONT_BODY, 12, Color(T.BONE_DIM, 0.6))
				l.size = rect.size
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		# 전투: 왼쪽 편성 족보, 그 옆 출전 유닛 상태(와이어프레임 v0.3 S2)
		var box := Panel.new()
		box.add_theme_stylebox_override("panel", T.box(T.INK_2, T.STONE_2))
		box.position = Vector2(32, 612)
		box.size = Vector2(440, 92)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_strip.add_child(box)
		_combo_lines(box, run.battle.combo, Vector2(14, 8), 412.0)
		var ids: Array[int] = []
		for i in run.roster.size():
			var id := run.battle_ids[i] if i < run.battle_ids.size() else -1
			if id >= 0:
				ids.append(i)
		var w := minf(150.0, (500.0 - 8.0 * (ids.size() - 1)) / maxf(1.0, ids.size()))
		for n in ids.size():
			var i := ids[n]
			var card := _unit_card(_strip, Rect2(496 + n * (w + 8), 620, w, 84), run.roster[i]["type"], false, run.roster[i]["pip"], run.roster[i]["pip2"])
			if not run.roster[i]["soul"]:
				_chip(card, Data.t("soul.pact"), Vector2(w - 40, -9), T.BLOOD, T.BONE)
			_rect(card, T.STONE_2, Vector2(58, 40), Vector2(w - 70, 5))
			var hp := _rect(card, T.GOLD, Vector2(58, 40), Vector2(w - 70, 5))
			var txt := _label(card, "", T.FONT_BODY_BOLD, 13, T.BONE, Vector2(58, 52))
			_st.append({"id": run.battle_ids[i], "card": card, "hp": hp, "txt": txt, "w": w - 70})


func _build_debug() -> void:

	# 전장 왼쪽 아래 빈 곳에 둔다. 버튼이나 배치 칸을 가리면 안 된다.
	_debug = PanelContainer.new()
	var sb := T.box(Color(T.INK, 0.92), T.GOLD)
	sb.set_content_margin_all(12)
	_debug.add_theme_stylebox_override("panel", sb)
	_debug.anchor_top = 1.0
	_debug.anchor_bottom = 1.0
	_debug.offset_left = 16
	_debug.offset_bottom = -132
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
	_debug_slider(col, "debug.enemyScale", 0.3, 2.0, 0.05, bal["levelSheet"]["mul"], func(v: float) -> void: bal["levelSheet"]["mul"] = v)
	_debug_slider(col, "debug.variance", 0.0, 0.5, 0.05, bal["battle"]["dmgVariance"], func(v: float) -> void: bal["battle"]["dmgVariance"] = v)
	_debug_state = _label(col, "", T.FONT_BODY, 12, T.BONE_DIM)
	var note := _label(col, Data.t("debug.note"), T.FONT_BODY, 12, T.BONE_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 208
	var open_editor := _button(col, "small")
	open_editor.text = Data.t("editor.open")
	open_editor.pressed.connect(func() -> void: toggle_editor())
	_editor = FloorEditor.new()
	_editor.host = self
	_editor.position = Vector2(1028, 124)  # 오른쪽 벽 앞(전장·디버그 판을 가리지 않게)
	_editor.visible = false
	_editor.changed.connect(func() -> void:
		_refresh()
		_arena.queue_redraw())
	add_child(_editor)


## 층 편집기 여닫기(정비 중에만).
func toggle_editor(on: Variant = null) -> void:
	var want: bool = (not _editor.visible) if on == null else bool(on)
	_editor.visible = want and run != null and run.phase == "deploy"
	if _editor.visible:
		_drop_drag()
		_editor.refresh()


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

func _show_title(settle: Dictionary = {}) -> void:
	_title.visible = false
	_game.visible = false
	_arena.run = null
	_arena.dim = true
	_arena.queue_redraw()
	_ver.text = "v." + Data.meta()["version"]
	_ver.position = Vector2(868, 698)
	_ver.visible = true
	_sfx.music("")  # 테이블은 자기 음악(카지노)을 튼다
	_show_vip(settle)


## 메인 화면: VIP 테이블을 띄운다. 탑 오르기 명판 → climb(setup) → 새 런. 런이 끝나 돌아오면 정산서부터.
func _show_vip(settle: Dictionary) -> void:
	if _vip_layer == null:  # 전장(캔버스 층 5)보다 위에 그린다
		_vip_layer = CanvasLayer.new()
		_vip_layer.layer = 10
		add_child(_vip_layer)
	_vip_layer.visible = true
	if _vip == null:
		_vip = VipTable.instantiate()
		_vip_layer.add_child(_vip)
		_vip.climb.connect(_on_climb)
	var save := _load_save()
	if _vip_continue == null:
		_vip_continue = _button(_vip_layer, "small", Vector2(1040, 24))
		_vip_continue.pressed.connect(func() -> void:
			_sfx.play("click")
			continue_run())
	_vip_layer.move_child(_vip_continue, _vip_layer.get_child_count() - 1)
	_arena.visible = false
	_vip_continue.visible = not save.is_empty()
	if not save.is_empty():
		var per := int(Data.balance()["run"]["floorsPerMap"])
		var f := int(save["floor"])
		_vip_continue.text = Data.t("title.continue", {"map": (f - 1) / per + 1, "floor": (f - 1) % per + 1})
		_vip_continue.size = Vector2(216, 40)
	if not settle.is_empty():
		_vip.settle(settle)


func _hide_vip() -> void:
	_arena.visible = true
	if _vip_layer != null:
		_vip_layer.visible = false
	if _vip != null:
		_vip.queue_free()
		_vip = null
	if _vip_continue != null:
		_vip_continue.visible = false


## 탑 오르기: 마도서 설정(시작 퍽·금지·고정) + 마도서에 없는 카드·금박 카드를 런에 넘긴다.
func _on_climb(setup: Dictionary) -> void:
	start_run(meta_setup(setup))


static func meta_setup(setup: Dictionary) -> Dictionary:
	var out := setup.duplicate(true)
	var locked: Array = []
	var gilded: Array = []
	for k: String in CardBook.cards():
		if MetaSave.copies(k) <= 0:
			locked.append(k)
		elif MetaSave.gilded(k):
			gilded.append(k)
	out["locked"] = locked
	out["gilded"] = gilded
	# 마도서 사본이 2장 이상인 기물은 런에서 단련을 달고 나온다(사본 2장째부터 1단계, 중복 카드 = 근소한 스탯 상승)
	var temper := {}
	for k: String in CardBook.cards():
		var id := Run.meta_key(k)
		if id != "" and Data.balance()["units"].has(id) and MetaSave.copies(k) >= 2:
			temper[id] = mini(Run.temper_max(), MetaSave.copies(k) - 1)
	out["temper"] = temper
	return out


func _new_seed() -> int:
	if fixed_seed >= 0:
		return fixed_seed
	return (int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_usec()) & 0xFFFFFFFF


func start_run(setup: Dictionary = {}) -> void:
	_delete_save()
	_begin(Run.new(_new_seed(), setup))


## 맵 첫 층에서 저장한 런을 이어 한다.
func continue_run() -> void:
	var save := _load_save()
	if save.is_empty():
		start_run()
		return
	_begin(Run.from_save(save))


func _begin(r: Run) -> void:
	run = r
	_choice = -1
	selected = -1
	sel_enemy = -1
	_acc = 0.0
	_held.clear()
	paused = false
	_feed.clear()
	_drop_drag()
	_title.visible = false
	_hide_vip()
	_game.visible = true
	_arena.run = run
	_arena.dim = false
	_arena.reset()
	_refresh()


## 저장은 계승 의식을 마친 직후(새 맵 첫 층 정비) 한 번. 한 번 플레이 = 맵 하나.
func _save_run() -> void:
	if run == null or not run.can_save():
		return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(run.to_save()))


func _load_save() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return d if d is Dictionary and d.has("seed") else {}


func _delete_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


## 상점·계승 의식 카드에 쓰는 설치물 그림.
func new_inst_mark(type: String) -> Control:
	var m := InstMark.new()
	m.kind = type
	m.text = Data.t("inst.%s.mark" % type)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


func _pips(n: int, total: int) -> String:
	var s := ""
	for i in total:
		s += "●" if i < n else "○"
	return s


## 전투 음악: 평소 → 보스 층은 한 단계 센 곡 → 마지막 10초는 가장 빠른 곡.
func _battle_track() -> String:
	if run.battle != null and run.battle.frenzy():
		return "battle_i2"
	return "battle_i1" if run.is_boss_floor() else "battle"


## 단계가 바뀔 때마다 화면 글자와 버튼 상태를 맞춘다.
func _refresh() -> void:
	var deploy := run.phase == "deploy"
	if _editor.visible and not deploy:
		_editor.visible = false
	var r: Dictionary = Data.balance()["run"]
	_floor.text = Data.t("hud.floor", {"n": run.floor_no})
	var per := int(r["floorsPerMap"])
	var in_map := (run.floor_no - 1) % per + 1
	_floor.text = Data.t("hud.floor", {"n": in_map})
	_floor_max.text = Data.t("hud.floorMax", {"n": per})
	_map.text = Data.t("hud.map", {"n": run.map_no() + 1}) + " · " + (Data.t("hud.bossFloor") if in_map == per else Data.t("hud.toBoss", {"n": per - in_map}))
	_lives.text = Data.t("hud.lives", {"pips": _pips(run.lives, int(r["lives"]))})
	_gold.text = Data.t("hud.gold", {"n": run.gold})
	_essence.text = Data.t("hud.essence", {"n": run.essence})
	_relic_lbl.visible = not run.relics.is_empty()
	_relic_lbl.text = Data.t("hud.relics", {"n": run.relics.size()})
	var tips: PackedStringArray = []
	for id: String in run.relics:
		tips.append(Data.t("relic.%s.name" % id) + " — " + Data.t("relic.%s.desc" % id))
	_relic_lbl.tooltip_text = "\n".join(tips)
	btn_sound.text = Data.t("hud.soundOn" if _sfx.on else "hud.soundOff")
	_ver.text = Data.t("hud.seed", {"v": Data.meta()["version"], "seed": run.seed_value})
	_ver.position = Vector2(848, 576)

	var yacht_on := run.phase == "yacht" or run.phase == "ritual"  # 둘 다 전장을 덮는 화면
	_sfx.music("casino" if yacht_on else (_battle_track() if run.phase == "battle" else "calm"))
	_score.visible = not deploy and not yacht_on
	if _score.visible:
		_layout_score()
	_info.visible = not deploy and not yacht_on
	if sel_inst >= run.installs.size():
		sel_inst = -1
	if selected >= run.roster.size():
		selected = -1
	_tabs.refresh()
	_inv.refresh()
	var field_on := deploy and not _tabs.covering()  # 배치 탭(전장)이 보이는가
	for c: Control in [btn_fight, btn_reset, btn_combo]:
		c.visible = field_on
	btn_reset.disabled = not run.can_reset_layout()
	_build_syn()
	_build_pop()
	_build_tags()
	_refresh_pin()
	if _drag_layer != null:
		_drag_layer.queue_redraw()
	_ver.visible = not _tabs.covering() and not _pop.visible and run.phase != "ritual"  # 탭 화면·의식 화면·정보 카드 위에 겹치지 않게
	_arena.sel_inst = sel_inst
	btn_fight.disabled = run.deployed_count() == 0
	for i in btn_speeds.size():
		btn_speeds[i].visible = not deploy and not yacht_on
		T.style_button(btn_speeds[i], "small")
		if i == speed_idx:  # 고른 배속은 채워서 보여 준다
			for st: String in ["normal", "hover", "pressed"]:
				var on := T.box(T.GOLD, T.GOLD_BRIGHT)
				on.content_margin_left = T.U * 1.5
				on.content_margin_right = T.U * 1.5
				on.content_margin_top = T.U
				on.content_margin_bottom = T.U
				btn_speeds[i].add_theme_stylebox_override(st, on)
			for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				btn_speeds[i].add_theme_color_override(fc, T.INK)
		btn_speeds[i].add_theme_font_override("font", T.FONT_BODY_BOLD)
	btn_pause.visible = not deploy and not yacht_on
	_refresh_yacht()
	_ritual.refresh()
	_ritual.refresh_banner()
	btn_pause.text = Data.t("hud.resume" if paused else "hud.pause")
	_debug.visible = debug_on
	_build_info()
	_build_strip()
	_update_battle_hud()

	var ended := run.phase in ["won", "lost", "over", "clear"]
	if run.phase in ["over", "clear"]:
		_delete_save()
	_result.visible = ended
	if not ended:
		_record.visible = false
	if ended:
		var kind := "clear"
		if run.phase == "won":
			kind = "wipe" if run.battle.wipe else "win"
		elif run.phase == "lost":
			kind = "lose"
		elif run.phase == "over":
			kind = "over"
		_result_title.text = Data.t("result.%s.title" % kind)
		_result_title.add_theme_color_override("font_color", T.BLOOD_BRIGHT if kind in ["lose", "over"] else T.GOLD_BRIGHT)
		var lines: PackedStringArray = [Data.t("result.score", {"a": run.battle.score[0], "b": run.battle.score[1]})]
		if run.battle.puzzle:  # 퍼즐식: 킬 점수 대신 쓰러뜨린 적·남은 적
			var left := 0
			var total := 0
			for u in run.battle.units:
				if u.team == 1 and not u.minion and not u.hazard:
					total += 1
					if u.alive:
						left += 1
			lines = [Data.t("result.cleared", {"n": total}) if left == 0 else Data.t("result.left", {"n": left, "t": total})]
		if kind == "over":
			lines.append(Data.t("result.over.body", {"map": run.map_no() + 1, "f": (run.floor_no - 1) % int(r["floorsPerMap"]) + 1, "n": run.floor_no}))  # HUD처럼 맵 안 층수로
		elif kind == "clear":
			lines.append(Data.t("result.clear.body", {"n": int(r["floors"])}))
		else:
			if kind == "lose":
				if run.battle.ally_wiped:
					lines.append(Data.t("result.allyWiped"))
				lines.append(Data.t("result.life", {"n": run.lives}))
			if run.last_altar > 0:
				lines.append(Data.t("result.altar", {"n": run.last_altar}))
			if not run.last_lost.is_empty():
				var names: PackedStringArray = []
				for t: String in run.last_lost:
					names.append(Data.t("unit.%s.name" % t))
				lines.append(Data.t("result.lostUnits", {"names": ", ".join(names)}))
			if run.battle.boss_no > 0 and not run.battle.puzzle:
				lines.append(Data.t("result.bossCut", {"n": roundi(run.battle.boss_cut() * 100.0)}))
			if run.is_boss_floor() and kind != "clear":
				lines.append(Data.t("result.boss" if run.last_boss > 0 else "result.bossLost", {"g": run.last_boss, "e": int(r["bossEssence"]), "n": 1}))
			lines.append(Data.t("result.gold", {"gold": run.last_gold}) + " · " + Data.t("result.rolls", {"n": run.yacht_rolls()}))
			if run.can_take():
				lines.append(Data.t("result.pickLoot"))
		_result_body.text = "\n".join(lines)
		_fill_clue(kind in ["wipe", "win", "lose"])
		btn_result.text = Data.t("result.toYacht") if kind in ["wipe", "win", "lose"] else Data.t("result.%s.btn" % kind)
		_build_choices()
		btn_result.disabled = run.can_take() and _choice < 0
		_fit_result_panel()
		_rays.burst(1.0 if kind in ["wipe", "clear"] else (0.5 if kind == "win" else 0.0), T.GOLD_BRIGHT)
		if not _result_was:
			# 창이 툭 튀어나온다
			# 마지막 일격을 느리게 보여 준 뒤에 뜬다(배속이 빠르면 그만큼 짧게)
			var wait := (0.85 if kind == "wipe" else 0.5) / clampf(float(SPEEDS[speed_idx]) * debug_speed, 1.0, 8.0)
			_result_panel.scale = Vector2(0.86, 0.86)
			_result.modulate.a = 0.0
			var tw := create_tween().set_parallel(true)
			tw.tween_property(_result, "modulate:a", 1.0, 0.18).set_delay(wait)
			tw.tween_property(_result_panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(wait)
	_result_was = ended
	_arena.selected = selected
	_arena.queue_redraw()


func _update_battle_hud() -> void:
	if run.battle == null:
		return
	var bt := run.battle
	var shown := [bt.score[0], bt.score[1]]
	var ehp := 0.0
	var emax := 0.0
	if bt.puzzle:  # 퍼즐식: 킬 점수 대신 남은 수와 남은 적 체력 합
		shown = [0, 0]
		for u in bt.units:
			if u.minion or u.hazard:
				continue
			if u.alive:
				shown[u.team] += 1
			if u.team == 1:
				ehp += maxf(0.0, float(u.hp))
				emax += float(u.max_hp)
	_enemy_fill.visible = bt.puzzle
	if _meter != null and is_instance_valid(_meter):
		var hh := _meter.want_height()
		if absf(hh - _info.size.y) > 0.5:  # 소환물이 새 줄을 만들면 칸을 늘린다
			_info.size.y = hh
			_meter.size = _info.size
		_meter.queue_redraw()
	if bt.puzzle and emax > 0.0:
		_enemy_fill.size.x = ENEMY_BAR_W * ehp / emax
	for pair: Array in [[_score_ally, shown[0]], [_score_enemy, shown[1]]]:
		var lb: Label = pair[0]
		if lb.text != str(pair[1]):
			lb.text = str(pair[1])
			if pair[1] > 0 or bt.puzzle:  # 숫자가 바뀌면 툭 튄다
				lb.pivot_offset = lb.size / 2.0
				lb.scale = Vector2(1.7, 1.7)
				create_tween().tween_property(lb, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_time.text = Data.t("battle.overtime") if bt.overtime else Data.t("battle.time", {"n": ceili(bt.time_left())})
	_timer_fill.size.x = _timer_w * bt.time_left() / (float(bt.time_limit_ticks()) / float(Data.balance()["battle"]["tickRate"]))
	_timer_fill.color = T.BLOOD_BRIGHT if bt.frenzy() else T.GOLD
	for s in _st:
		var u := bt.units[s["id"]]
		(s["hp"] as ColorRect).size.x = float(s["w"]) * u.hp / u.max_hp
		(s["txt"] as Label).text = "" if u.alive else (Data.t("battle.gone") if u.gone else (Data.t("battle.down") if bt.puzzle else Data.t("battle.respawn", {"n": ceili(maxf(0.0, u.respawn))})))
		(s["card"] as Control).modulate.a = 1.0 if u.alive else 0.55


## 점수판 자리: 화면 가운데에 두되, 왼쪽 정보(층·목숨·금화·정수·유물)와 오른쪽 핑 줄 사이에 끼워 넣는다.
## 왼쪽이 길어지면 오른쪽으로 비켜 서고, 그래도 모자라면 시간 막대를 줄인다.
func _layout_score() -> void:
	var left_end := 32.0
	if _hud_left != null:
		left_end = _hud_left.position.x + _hud_left.get_combined_minimum_size().x
	var right_end := _pin.position.x - 12.0
	var x := maxf(640.0 - SCORE_W / 2.0, left_end + 18.0)
	var w := minf(SCORE_W, right_end - x)
	_board.position = Vector2(x, SCORE_Y)
	_board.size = Vector2(w, SCORE_H)
	_score_enemy.position = Vector2(w - 44.0, 2)
	_score_enemy_lbl.position = Vector2(w - 104.0, 17)
	_enemy_back.position = Vector2(w - 12.0 - ENEMY_BAR_W, 43)
	_enemy_fill.position = _enemy_back.position
	var cx := 96.0
	var cw := w - 112.0 - cx
	_time.position = Vector2(cx, 3)
	_time.size = Vector2(cw, 24)
	_timer_w = cw
	_timer_back.position = Vector2(cx, 29)
	_timer_back.size.x = cw
	_timer_fill.position = _timer_back.position
	var b: Dictionary = Data.balance()["battle"]
	var fx := cx + cw * float(b["frenzySec"]) / float(b["timeLimitSec"])
	_frenzy_mark.position = Vector2(fx, 26)
	_frenzy_lbl.position = Vector2(fx + 5, 35)


## 결과 창의 전리품(이겼을 때만 카드 3장 중 1). 하나를 눌러 고른 뒤 아래 버튼으로 확정한다. 안 고르면 넘기기(골드).
## 결과 창 크기는 줄 수·전리품 카드에 따라 바뀐다. 아래 버튼이 화면 밖으로 넘치지 않게 내용에 맞춰 가운데로 옮긴다.
func _fit_result_panel() -> void:
	_result_panel.size = Vector2(480, 0)
	var m := _result_panel.get_combined_minimum_size()
	var w := maxf(m.x, 480.0)
	var h := maxf(m.y, 460.0)
	_result_panel.size = Vector2(w, h)
	_result_panel.position = Vector2(roundf((1280.0 - w) * 0.5), clampf(roundf((720.0 - h) * 0.5), 8.0, 96.0))
	_result_panel.pivot_offset = _result_panel.size * 0.5


func _build_choices() -> void:
	_clear(_choice_row)
	btn_choices.clear()
	if not run.can_take():
		_choice = -1
		return
	for i in run.choices.size():
		var c: Dictionary = run.choices[i]
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 206)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_choice_row.add_child(b)
		var face := Inventory.CardFace.new()
		face.card = c
		face.lit = i == _choice
		face.glow = 0.7 if i == _choice else 0.0
		face.position = Vector2(0, -10 if i == _choice else 0)
		face.size = Vector2(150, 206)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(face)
		b.pressed.connect(func() -> void:
			_choice = i
			_sfx.play("click")
			_refresh())
		btn_choices.append(b)
	var skip := _button(_choice_row, "small")
	skip.text = Data.t("result.skipLoot", {"n": int(Data.balance()["packs"]["skipGold"])})
	skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skip.pressed.connect(func() -> void:
		_sfx.play("coin")
		run.skip_reward()
		_choice = -1
		_refresh())


## 편성 족보 두 줄: 이름과 효과.
func _combo_lines(parent: Control, c: Dictionary, at: Vector2, w: float = 252.0) -> void:
	var kind: String = c["kind"]
	_label(parent, Data.t("combo.title"), T.FONT_BODY, 12, T.BONE_DIM, at)
	var on := kind != "none"
	var name := Data.t("combo.none") if not on else Data.t("combo." + kind, {"p": c["p"], "q": c["q"]})
	_label(parent, name, T.FONT_TITLE, 16, T.GOLD_BRIGHT if on else T.BONE, at + Vector2(0, 18))
	var desc := Data.t("combo.noneHint")
	if on:
		desc = Data.t("combo.%s.desc" % kind, {"p": c["p"], "name": Data.t("pip.%d" % maxi(1, c["p"])), "name2": Data.t("pip.%d" % maxi(1, c["q"]))})
	var l := _label(parent, desc, T.FONT_BODY, 12, T.BONE_DIM, at + Vector2(0, 42))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 0)
	l.size = Vector2(w, 34)


## 받침이 있으면 c, 없으면 v 쪽 조사를 고른다.
func _josa(word: String, kind: String) -> String:
	var code := word.unicode_at(word.length() - 1) - 0xAC00
	var closed := code >= 0 and code < 11172 and code % 28 != 0
	return Data.t("josa.%s.%s" % [kind, "c" if closed else "v"])


func _feed_kill(e: Dictionary) -> void:
	var by := run.battle.units[e["by"]]
	var who := run.battle.units[e["id"]]
	var a := "%s %s" % [Data.t("feed.ally" if by.team == 0 else "feed.enemy"), Data.t("unit.%s.name" % by.type)]
	var b := "%s %s" % [Data.t("feed.ally" if who.team == 0 else "feed.enemy"), Data.t("unit.%s.name" % who.type)]
	_feed.append({"text": Data.t("feed.kill", {"a": a, "sj": _josa(a, "subj"), "b": b, "oj": _josa(b, "obj")}), "ally": by.team == 0})
	while _feed.size() > 4:
		_feed.pop_front()
	_build_info()


# ---------------------------------------------------------------- 요트(정산 뒤)

## 요트 주사위 한 개. 누르면 고정을 바꾼다.
class Die:
	extends Control
	var value := 0
	var held := false
	var flat := false
	signal toggled_die

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			toggled_die.emit()

	func _draw() -> void:
		if not flat:   # 입체 주사위(dice3d.gd)가 대신 그린다. 이 컨트롤은 눌리는 자리만 맡는다
			return
		var sb := T.box(T.BONE if value > 0 else T.INK_2, T.GOLD_BRIGHT if held else T.STONE_2, 4 if held else 2)
		sb.set_corner_radius_all(14)
		sb.anti_aliasing = true
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		if value <= 0:
			return
		var c := size / 2.0
		var d := size.x * 0.24
		var spots := {1: [Vector2.ZERO], 2: [Vector2(-d, -d), Vector2(d, d)], 3: [Vector2(-d, -d), Vector2.ZERO, Vector2(d, d)],
			4: [Vector2(-d, -d), Vector2(d, -d), Vector2(-d, d), Vector2(d, d)],
			5: [Vector2(-d, -d), Vector2(d, -d), Vector2.ZERO, Vector2(-d, d), Vector2(d, d)],
			6: [Vector2(-d, -d), Vector2(d, -d), Vector2(-d, 0), Vector2(d, 0), Vector2(-d, d), Vector2(d, d)]}
		for s: Vector2 in spots[value]:
			draw_circle(c + s, size.x * 0.085, T.BLOOD if value == 1 else T.INK)


func _build_yacht() -> void:
	_yl = ColorRect.new()
	(_yl as ColorRect).color = Color(T.INK, 0.97)
	_yl.position = Vector2(0, 72)
	_yl.size = Vector2(1280, 524)
	_yl.visible = false
	_game.add_child(_yl)
	_label(_yl, Data.t("yacht.title"), T.FONT_TITLE, 24, T.BONE, Vector2(330, 18))
	_label(_yl, Data.t("yacht.sub"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(330, 54))
	# 주사위 받침: 입체 주사위가 구르는 붉은 펠트 판
	var tray := Panel.new()
	tray.add_theme_stylebox_override("panel", T.box(T.INK, T.GOLD, 2))
	tray.position = Vector2(318, 76)
	tray.size = Vector2(548, 152)
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yl.add_child(tray)
	_dice3d = Dice3D.new()
	_dice3d.position = Vector2(2, 2)
	_dice3d.size = Vector2(544, 148)
	for i in 5:
		_dice3d.centers.append(Vector2(330 + 46 + i * 108, 100 + 46) - tray.position - _dice3d.position)
	tray.add_child(_dice3d)
	_dice3d.landed.connect(func(_i: int) -> void: _sfx.play("dice"))
	_dice3d.settled.connect(func() -> void:
		if run != null and run.phase == "yacht":
			_refresh()
			# 족보가 완성되면 판 위에서 이름이 터진다(요트는 잭팟 소리)
			var k: String = run.yacht_preview()["kind"]
			if k != "none":
				_arena.burst(tray.get_global_rect().get_center() + Vector2(0, 10), Data.t("yacht.kind." + k) + "!", 60 if k == "yacht" else 28)
				_sfx.play("jackpot" if k in ["yacht", "large", "four"] else "multiply"))
	for i in 5:
		var die := Die.new()
		die.size = Vector2(92, 92)
		die.position = Vector2(330 + i * 108, 100)
		die.toggled_die.connect(func() -> void:
			if run.phase == "yacht" and _yitem >= 0:  # 아이템을 고른 상태: 이 주사위에 쓴다
				_yacht_item_die(i)
				return
			if run.phase == "yacht" and run.yacht.toggle(i):
				_sfx.play("hold")
				_refresh())
		_yl.add_child(die)
		_dice.append(die)
		var tag := _label(_yl, Data.t("yacht.held"), T.FONT_BODY_BOLD, 12, T.GOLD_BRIGHT, Vector2(330 + i * 108, 182))
		tag.size = Vector2(92, 16)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_held_tags.append(tag)
	btn_roll = _button(_yl, "primary", Vector2(330, 236))
	btn_roll.custom_minimum_size = Vector2(300, 60)
	btn_roll.pressed.connect(func() -> void:
		if _dice3d.is_rolling():  # 아직 구르는 중: 다 멈추면 굴린다(행동 버퍼)
			_buffer(_try_roll)
			return
		var held_before: Array = run.yacht.held.duplicate() if run != null and run.yacht != null else []
		if run.yacht_roll():
			_sfx.play("roll")
			_dice3d.roll(run.yacht.dice, held_before)
			_refresh())
	btn_take = _button(_yl, "small", Vector2(646, 236))
	btn_take.custom_minimum_size = Vector2(208, 60)
	btn_take.text = Data.t("yacht.take")
	btn_take.pressed.connect(func() -> void:
		var kind_taken := run.yacht.kind() if run != null and run.yacht != null else "none"
		var bet_taken := run.yacht.bet if run != null and run.yacht != null else 0
		if run.yacht_take():
			_sfx.play("jackpot" if (bet_taken > 0 and run.jackpot_mult(kind_taken) >= 1.0) else ("coin" if kind_taken == "none" else "chips"))
			_arena.reset()
			_refresh())
	btn_suggest = _button(_yl, "small", Vector2(330, 446))
	btn_suggest.custom_minimum_size = Vector2(220, 40)
	btn_suggest.text = Data.t("yacht.suggest")
	btn_suggest.tooltip_text = Data.t("yacht.suggestTip")
	btn_suggest.pressed.connect(func() -> void:
		if run != null and run.phase == "yacht" and run.yacht.hold_suggested():
			_sfx.play("hold")
			_refresh())
	var stop := Panel.new()
	stop.add_theme_stylebox_override("panel", T.box(T.INK_2, T.STONE_2))
	stop.position = Vector2(330, 316)
	stop.size = Vector2(524, 120)
	stop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yl.add_child(stop)
	_label(stop, Data.t("yacht.stop"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 10))
	_stop_title = _label(stop, "", T.FONT_TITLE, 18, T.GOLD_BRIGHT, Vector2(14, 30))
	_stop_body = _label(stop, "", T.FONT_BODY, 13, T.BONE, Vector2(14, 60))
	_stop_body.size = Vector2(496, 52)
	_stop_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var got := Panel.new()
	got.add_theme_stylebox_override("panel", T.box(T.INK_2, T.STONE_2))
	got.position = Vector2(32, 18)
	got.size = Vector2(268, 190)
	got.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yl.add_child(got)
	_label(got, Data.t("yacht.got"), T.FONT_BODY_BOLD, 13, T.BONE, Vector2(14, 10))
	_got_body = _label(got, "", T.FONT_BODY, 14, T.GOLD_BRIGHT, Vector2(14, 40))
	var note := _label(got, Data.t("yacht.gotNote"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 120))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(240, 0)
	note.size = Vector2(240, 50)

	var jp := Panel.new()
	jp.add_theme_stylebox_override("panel", T.box(T.INK_2, T.GOLD))
	jp.position = Vector2(32, 222)
	jp.size = Vector2(268, 214)
	_yl.add_child(jp)
	_label(jp, Data.t("yacht.jackpot"), T.FONT_TITLE, 17, T.GOLD_BRIGHT, Vector2(14, 10))
	btn_bet_down = _button(jp, "small", Vector2(14, 46))
	btn_bet_down.custom_minimum_size = Vector2(52, 44)
	btn_bet_down.text = "-"
	btn_bet_down.pressed.connect(func() -> void: _bet(-1))
	_bet_label = _label(jp, "0", T.FONT_TITLE, 24, T.BONE, Vector2(74, 50))
	_bet_label.size = Vector2(120, 34)
	_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_bet_up = _button(jp, "small", Vector2(202, 46))
	btn_bet_up.custom_minimum_size = Vector2(52, 44)
	btn_bet_up.text = "+"
	btn_bet_up.pressed.connect(func() -> void: _bet(1))
	_bet_note = _label(jp, "", T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 104))
	_bet_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bet_note.custom_minimum_size = Vector2(240, 0)
	_bet_note.size = Vector2(240, 96)

	# 족보표는 따로 여는 화면(와이어프레임 v0.5). 굴리는 화면에는 주사위와 돈, 다음 목표 한 줄만 둔다.
	btn_table = _button(_yl, "small", Vector2(890, 18))
	btn_table.custom_minimum_size = Vector2(358, 52)
	btn_table.size = Vector2(358, 52)
	btn_table.focus_mode = Control.FOCUS_NONE
	btn_table.text = Data.t("yacht.tableBtn")
	btn_table.pressed.connect(func() -> void:
		_sfx.play("click")
		_ytable.visible = true)
	_yitems = Control.new()
	_yitems.position = Vector2(890, 140)
	_yitems.size = Vector2(358, 296)
	_yl.add_child(_yitems)
	_ynext = _label(_yl, "", T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT, Vector2(890, 84))
	_ynext.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ynext.custom_minimum_size = Vector2(358, 0)
	_ynext.size = Vector2(358, 40)
	_ytable = Panel.new()
	_ytable.add_theme_stylebox_override("panel", T.box(T.INK, T.INK))
	_ytable.size = _yl.size
	_ytable.visible = false
	_yl.add_child(_ytable)
	btn_table_back = _button(_ytable, "small", Vector2(32, 16))
	btn_table_back.custom_minimum_size = Vector2(160, 40)
	btn_table_back.size = Vector2(160, 40)
	btn_table_back.focus_mode = Control.FOCUS_NONE
	btn_table_back.text = Data.t("yacht.back")
	btn_table_back.pressed.connect(func() -> void:
		_sfx.play("click")
		_ytable.visible = false)
	_label(_ytable, Data.t("yacht.table"), T.FONT_TITLE, 22, T.BONE, Vector2(214, 20))
	var pn := _label(_ytable, Data.t("yacht.pactNote"), T.FONT_BODY, 12, T.BLOOD_BRIGHT, Vector2(848, 28))
	pn.size = Vector2(400, 16)
	pn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in range(1, Yacht.ORDER.size()):
		var k: String = Yacht.ORDER[i]
		var row := Panel.new()
		row.position = Vector2(32, 70 + (i - 1) * 72)
		row.size = Vector2(1216, 62)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ytable.add_child(row)
		var nm := _label(row, Data.t("yacht.kind." + k), T.FONT_TITLE, 18, T.BONE, Vector2(20, 0))
		nm.size = Vector2(260, 62)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var rw := _label(row, Data.t("yacht.reward." + k), T.FONT_BODY, 14, T.BONE, Vector2(300, 0))
		rw.size = Vector2(380, 62)
		rw.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rw.clip_text = true
		var mult := _label(row, "", T.FONT_BODY, 14, T.BONE_DIM, Vector2(700, 0))
		mult.size = Vector2(240, 62)
		mult.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var st := _label(row, "", T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(996, 0))
		st.size = Vector2(200, 62)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows.append({"kind": k, "panel": row, "state": st, "mult": mult})


## 요트 아이템 줄: 가진 요트 아이템을 누르면 쓰거나(바로 쓰는 것) 쓸 주사위·눈·유닛을 고른다.
func _build_yacht_items() -> void:
	_clear(_yitems)
	btn_yitems.clear()
	if _yitem >= run.items.size():
		_yitem = -1
	var ids: Array = []
	for i in run.items.size():
		if str(Run.item_def(run.items[i]).get("kind", "")) == "yacht":
			ids.append(i)
	if ids.is_empty():
		_yitem = -1
		return
	_label(_yitems, Data.t("yacht.items"), T.FONT_BODY_BOLD, 13, T.BONE, Vector2(0, 0))
	var y := 22.0
	for i: int in ids:
		var id: String = run.items[i]
		var b := _button(_yitems, "small", Vector2(0, y))
		b.custom_minimum_size = Vector2(358, 40)
		b.size = Vector2(358, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s · %s" % [Data.t("item.%s.name" % id), Data.t("item.%s.desc" % id)]
		b.clip_text = true
		b.disabled = not run.can_use_yacht_item(i)
		if i == _yitem:
			for st: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, T.box(T.GOLD, T.GOLD_BRIGHT))
			for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
				b.add_theme_color_override(fc, T.INK)
		b.pressed.connect(func() -> void: _yacht_item_pick(i))
		btn_yitems.append(b)
		y += 46.0
	if _yitem < 0:
		return
	var use := str(Run.item_def(run.items[_yitem]).get("use", ""))
	var hint := Data.t("yacht.itemDie") if _ydie < 0 else ""
	if use == "die" and run.items[_yitem] == "lead":  # 납 주사위: 방향
		for k in 2:
			var d := 1 if k == 0 else -1
			var lb := _button(_yitems, "small", Vector2(k * 92, y))
			lb.custom_minimum_size = Vector2(84, 34)
			lb.text = "+1" if d > 0 else "-1"
			lb.focus_mode = Control.FOCUS_NONE
			if d == _ylead:
				lb.add_theme_stylebox_override("normal", T.box(T.GOLD, T.GOLD_BRIGHT))
				lb.add_theme_color_override("font_color", T.INK)
			lb.pressed.connect(func() -> void:
				_ylead = d
				_sfx.play("click")
				_refresh())
			btn_yitems.append(lb)
		y += 40.0
	if use == "set" and _ydie >= 0:  # 마술사의 손: 눈 고르기
		hint = Data.t("yacht.itemPip")
		for v in range(1, 7):
			var pb := _button(_yitems, "small", Vector2((v - 1) * 58, y))
			pb.custom_minimum_size = Vector2(52, 34)
			pb.text = str(v)
			pb.focus_mode = Control.FOCUS_NONE
			pb.pressed.connect(func() -> void: _yacht_item_apply(_ydie, v, -1))
			btn_yitems.append(pb)
		y += 40.0
	if use == "brand" and _ydie >= 0:  # 낙인 인두: 유닛 고르기
		hint = Data.t("yacht.itemUnit", {"p": run.yacht.dice[_ydie]})
		var n := 0
		for ui in run.roster.size():
			if Run.is_named(run.roster[ui]["type"]) or n >= 6:
				continue
			var ub := _button(_yitems, "small", Vector2((n % 2) * 180, y + (n / 2) * 38))
			ub.custom_minimum_size = Vector2(174, 32)
			ub.text = "%s (%d)" % [Data.t("unit.%s.name" % run.roster[ui]["type"]), int(run.roster[ui]["pip"])]
			ub.focus_mode = Control.FOCUS_NONE
			ub.pressed.connect(func() -> void: _yacht_item_apply(_ydie, 0, ui))
			btn_yitems.append(ub)
			n += 1
		y += ceilf(n / 2.0) * 38.0
	if hint != "":
		_label(_yitems, hint, T.FONT_BODY, 12, T.GOLD_BRIGHT, Vector2(0, y + 2))


func _yacht_item_pick(i: int) -> void:
	var use := str(Run.item_def(run.items[i]).get("use", ""))
	if use in ["now", "passive"]:
		var id: String = run.items[i]
		if run.use_yacht_item(i):
			_sfx.play("buff")
			_arena._text(Vector2(640, 220), Data.t("item.%s.name" % id) + "!", T.GOLD_BRIGHT, 20, 1.0, true)
		_yitem = -1
	else:
		_yitem = -1 if _yitem == i else i
		_ydie = -1
		_sfx.play("click")
	_refresh()


func _yacht_item_die(d: int) -> void:
	var use := str(Run.item_def(run.items[_yitem]).get("use", ""))
	if use == "die":
		_yacht_item_apply(d, _ylead, -1)
		return
	_ydie = d
	_sfx.play("hold")
	_refresh()


func _yacht_item_apply(d: int, val: int, unit: int) -> void:
	var id: String = run.items[_yitem]
	if run.use_yacht_item(_yitem, d, val, unit):
		_sfx.play("buff")
		_dice3d.sync(run.yacht.dice, run.yacht.held, true)
		_arena._text(Vector2(640, 220), Data.t("item.%s.name" % id) + "!", T.GOLD_BRIGHT, 20, 1.0, true)
	else:
		_sfx.play("deny")
	_yitem = -1
	_ydie = -1
	_refresh()


func _bet(step: int) -> void:
	if run.phase == "yacht" and run.yacht.set_bet(run.yacht.bet + step, run.gold):
		_sfx.play("chips")
		_refresh()


func _refresh_yacht() -> void:
	var on := run.phase == "yacht"
	_yl.visible = on
	if not on:
		_ytable.visible = false
		return
	for row: Dictionary in _rows:  # 잭팟 배율은 퍽(도박사의 손)에 따라 바뀐다
		var m := run.jackpot_mult(row["kind"])
		(row["mult"] as Label).text = Data.t("yacht.multNone") if m <= 0.0 else Data.t("yacht.mult", {"n": str(int(m)) if m == floorf(m) else str(m)})
	btn_take.text = Data.t("yacht.takeRitual" if run.is_boss_floor() and run.floor_no < int(Data.balance()["run"]["floors"]) else "yacht.take")
	var y := run.yacht
	_dice3d.sync(y.dice, y.held, y.rolled > 0)
	var rolling := _dice3d.is_rolling()   # 구르는 동안에는 결과 글자를 숨긴다
	for i in 5:
		_dice[i].value = y.dice[i] if y.rolled > 0 else 0
		_dice[i].held = y.held[i]
		_held_tags[i].visible = y.held[i]
		_dice[i].queue_redraw()
	btn_roll.disabled = not y.can_roll()
	btn_roll.text = Data.t("yacht.noRoll") if not y.can_roll() else Data.t("yacht.rollFirst" if y.rolled == 0 else "yacht.roll", {"n": y.rolls_left})
	btn_take.disabled = y.rolled == 0
	btn_suggest.visible = y.rolled > 0 and y.can_roll()
	btn_suggest.disabled = _dice3d.is_rolling() or y.held == Yacht.suggest(y.dice)
	var p := run.yacht_preview()
	if y.rolled == 0:
		_stop_title.text = Data.t("yacht.notRolled")
		_stop_body.text = ""
	elif rolling:
		_stop_title.text = "…"
		_stop_body.text = ""
	else:
		var kind: String = p["kind"]
		_stop_title.text = Data.t("yacht.stopNone") if kind == "none" else "%s: %s" % [Data.t("yacht.kind." + kind), Data.t("yacht.reward." + kind)]
		var bits: PackedStringArray = []
		if p["units"] > 0:
			bits.append(Data.t("yacht.unitPip", {"pip": p["pip"]}))
		if p["lost"] > 0:
			bits.append(Data.t("yacht.full", {"n": p["lost"]}))
		if y.bet > 0:
			bits.append(Data.t("yacht.payout", {"bet": y.bet, "back": p["payout"]}))
		else:
			bits.append(Data.t("yacht.interest", {"n": p["interest"]}))
		_stop_body.text = " · ".join(bits)
	var got := Data.t("yacht.gotGold", {"n": run.last_gold})
	if _got_unit != "":
		got += "\n" + _got_unit
	_got_body.text = got
	_bet_label.text = str(y.bet)
	btn_bet_down.disabled = y.rolled > 0 or y.bet <= 0
	btn_bet_up.disabled = y.rolled > 0 or y.bet >= mini(y.bet_max, run.gold)
	_bet_note.text = Data.t("yacht.jackpotNote", {"n": run.interest()}) if y.rolled == 0 else (Data.t("yacht.jackpotLocked", {"n": y.bet}) if y.bet > 0 else Data.t("yacht.jackpotOff", {"n": p["interest"]}))
	var kind_now := y.kind()
	var nears: PackedStringArray = []  # 다음 목표: 한 개만 더 맞으면 되는 족보(족보표를 열지 않아도 보이게)
	for k: String in Yacht.ORDER:
		if k != "none" and y.rolled > 0 and y.can_roll() and not rolling and k != kind_now and Yacht.near(y.dice, k):
			nears.append(Data.t("yacht.kind." + k))
	_ynext.text = Data.t("yacht.next", {"kinds": ", ".join(nears)}) if not nears.is_empty() else ""
	_build_yacht_items()
	for r in _rows:
		var k: String = r["kind"]
		var done := y.rolled > 0 and kind_now == k and not rolling
		var near := y.rolled > 0 and y.can_roll() and Yacht.near(y.dice, k) and not rolling
		(r["panel"] as Panel).add_theme_stylebox_override("panel", T.box(T.GOLD if done else T.INK, T.GOLD_BRIGHT if (done or near) else T.STONE_2, 2 if near else 1))
		(r["state"] as Label).text = Data.t("yacht.done") if done else (Data.t("yacht.near") if near else "")
		for l in (r["panel"] as Panel).get_children():
			if l is Label:
				(l as Label).add_theme_color_override("font_color", T.INK if done else (T.GOLD_BRIGHT if l == r["state"] else T.BONE))


# ---------------------------------------------------------------- 승급 확인 창(P3)

func _build_merge() -> void:
	_merge = ColorRect.new()
	_merge.color = Color(T.INK, 0.72)
	_merge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_merge.visible = false
	_game.add_child(_merge)
	var panel := PanelContainer.new()
	var psb := T.box(T.INK_2, T.GOLD)
	psb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", psb)
	panel.position = Vector2(370, 120)
	panel.custom_minimum_size = Vector2(540, 0)
	_merge.add_child(panel)
	_merge_col = VBoxContainer.new()
	_merge_col.add_theme_constant_override("separation", 10)
	panel.add_child(_merge_col)


## a를 b 위에 겹쳤을 때 연다. 되돌릴 수 없는 일이라 한 번 확인한다.
func _open_merge(a: int, b: int) -> void:
	merge_a = a
	_arena.hold_sparkle = true
	merge_b = b
	merge_keep = 0
	merge_pick = ""
	_sfx.play("click")
	_refresh_merge()


func _close_merge() -> void:
	merge_a = -1
	_arena.hold_sparkle = false
	merge_b = -1
	_merge.visible = false


func _slot_box(parent: Node, u: Dictionary, sil: bool = false) -> void:
	var box := Control.new()
	box.custom_minimum_size = Vector2(150, 70)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	_roster_card(box, Rect2(0, 0, 150, 70), u, false, sil)


## 승급 결과 이름. 아직 못 써 본 유닛(처음 만드는 변이·혼혈)은 만들기 전까지 "???".
func _merge_name(type: String) -> String:
	return Data.t("unit.unseen") if run.unseen(type) else Data.t("unit.%s.name" % type)


func _refresh_merge() -> void:
	_merge.visible = merge_a >= 0
	if merge_a < 0:
		return
	_clear(_merge_col)
	btn_merge_pips.clear()
	var ua := run.roster[merge_a]
	var ub := run.roster[merge_b]
	var p := run.merge_preview(merge_a, merge_b, merge_keep, merge_pick)
	var units: Dictionary = Data.balance()["units"]
	var name_a := Data.t("unit.%s.name" % ua["type"])
	var title := _label(_merge_col, Data.t("merge.title", {"a": name_a, "b": _merge_name(p["type"])}), T.FONT_TITLE, 22, T.GOLD_BRIGHT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_merge_col.add_child(row)
	_slot_box(row, ua)
	_slot_box(row, ub)
	var arrow := _label(row, "→", T.FONT_TITLE, 22, T.GOLD_BRIGHT)
	arrow.custom_minimum_size = Vector2(24, 70)
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_slot_box(row, p, run.unseen(p["type"]))  # 눈을 아직 안 골랐으면 눈 없이 보인다. 처음 만드는 유닛은 실루엣

	var opts: Array = p["options"]
	if opts.size() > 1:  # 변이 조건을 채웠다: 일반 / 변이 중 고른다
		_label(_merge_col, Data.t("merge.mutation"), T.FONT_BODY_BOLD, 15, T.GOLD_BRIGHT)
		var mr := HBoxContainer.new()
		mr.add_theme_constant_override("separation", 10)
		_merge_col.add_child(mr)
		for o: String in opts:
			var b := _button(mr, "small")
			b.custom_minimum_size = Vector2(230, 44)
			var is_mut := bool(units[o].get("mutation", false))
			b.text = ("%s · %s" % [Data.t("merge.mutTag"), _merge_name(o)]) if is_mut else _merge_name(o)
			b.tooltip_text = "" if run.unseen(o) else Data.t("unit.%s.skillDesc" % o)
			if o == str(p["type"]):
				for st: String in ["normal", "hover", "pressed"]:
					b.add_theme_stylebox_override(st, T.box(T.GOLD, T.GOLD_BRIGHT))
				for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
					b.add_theme_color_override(fc, T.INK)
			b.pressed.connect(func() -> void:
				merge_pick = o
				_sfx.play("click")
				_refresh_merge())
			btn_merge_pips.append(b)
		_label(_merge_col, Data.t("merge.unseen") if run.unseen(p["type"]) else Data.t("unit.%s.skill" % p["type"]) + " · " + Data.t("unit.%s.skillDesc" % p["type"]), T.FONT_BODY, 13, T.BONE_DIM)
	elif bool(units[p["type"]].get("hybrid", false)):  # 혼혈 조합식(데블고블린: 서로 다른 계통 중급 2체 → 상급)
		_label(_merge_col, Data.t("merge.hybrid", {"name": _merge_name(p["type"])}) + " · " + (Data.t("merge.unseen") if run.unseen(p["type"]) else Data.t("unit.%s.skillDesc" % p["type"])), T.FONT_BODY, 13, T.GOLD_BRIGHT)
	var slots: Array = Data.balance()["merge"]["pipSlots"]
	var before_int := maxi(ua["intel"], ub["intel"])
	var sub := Data.t("merge.slots", {"a": int(slots[int(units[ua["type"]]["tier"])]), "b": p["slots"]}) + " · " + Data.t("merge.intel", {"a": before_int, "b": "%d %s" % [p["intel"], Data.t("intel.%d" % Battle.band_of(p["intel"]))]})
	_label(_merge_col, sub, T.FONT_BODY, 14, T.BONE_DIM)
	var line := ColorRect.new()
	line.color = T.STONE_2
	line.custom_minimum_size = Vector2(0, 1)
	_merge_col.add_child(line)
	_label(_merge_col, Data.t("merge.pips"), T.FONT_BODY_BOLD, 15, T.BONE)
	if ua["pip"] == ub["pip"]:
		_label(_merge_col, Data.t("merge.same", {"p": p["pip"], "name": Data.t("pip.%d" % p["pip"]), "lv": p["boost"]}), T.FONT_BODY, 14, T.GOLD_BRIGHT)
	elif not (p["choose"] as Array).is_empty():
		_label(_merge_col, Data.t("merge.pick"), T.FONT_BODY, 14, T.BONE_DIM)
		var pr := HBoxContainer.new()
		pr.add_theme_constant_override("separation", 10)
		_merge_col.add_child(pr)
		for pip: int in p["choose"]:
			var src := ub if pip == ub["pip"] else ua
			var b := _button(pr, "small")
			b.custom_minimum_size = Vector2(150, 44)
			b.text = "%d %s" % [pip, _pip_text(pip, src["boost"])]
			if pip == merge_keep:
				for st: String in ["normal", "hover", "pressed"]:
					b.add_theme_stylebox_override(st, T.box(T.GOLD, T.GOLD_BRIGHT))
				for fc: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
					b.add_theme_color_override(fc, T.INK)
			b.pressed.connect(func() -> void:
				merge_keep = pip
				_sfx.play("click")
				_refresh_merge())
			btn_merge_pips.append(b)
	else:
		_label(_merge_col, Data.t("merge.both"), T.FONT_BODY, 14, T.GOLD_BRIGHT)
	var extra := Data.t("merge.loseExtra", {"p": "%d %s" % [p["dropped"], Data.t("pip.%d" % p["dropped"])]}) if p["dropped"] > 0 else ""
	_label(_merge_col, Data.t("merge.lose", {"a": name_a, "extra": extra}), T.FONT_BODY, 14, T.BLOOD_BRIGHT)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_END
	btns.add_theme_constant_override("separation", 12)
	_merge_col.add_child(btns)
	btn_merge_cancel = _button(btns, "small")
	btn_merge_cancel.text = Data.t("merge.cancel")
	btn_merge_cancel.custom_minimum_size = Vector2(96, 48)
	btn_merge_cancel.pressed.connect(func() -> void:
		_sfx.play("click")
		_close_merge()
		_refresh())
	btn_merge_ok = _button(btns, "primary")
	btn_merge_ok.text = Data.t("merge.ok")
	btn_merge_ok.disabled = p["pip"] == 0
	btn_merge_ok.pressed.connect(func() -> void:
		var at := _arena.roster_screen_pos(merge_b)
		if run.merge(merge_a, merge_b, merge_keep, merge_pick):
			_sfx.play("merge")
			_arena.merge_burst(at)
		selected = -1
		_close_merge()
		_refresh())


# ---------------------------------------------------------------- 배치 입력(누르기와 끌기 둘 다 된다)

## 화면 좌표가 가리키는 자리: 전장 칸이면 (c, r), 대기석이면 (-1, 번호), 아니면 (-2, -2).
func _target_at(pos: Vector2, snap := false) -> Vector2i:
	for s in Run.bench_slots():
		if bench_rect(s).has_point(pos):
			return Vector2i(-1, s)
	var cell := Arena.cell_at(pos)
	if run.can_place(cell.x, cell.y):
		return cell
	return _snap_cell(Arena.to_field(pos)) if snap else Vector2i(-2, -2)


## 끌어 놓기 보정(통역사처럼): 적 진영·막힌 칸·전장 바로 바깥에 놓으면 가장 가까운 놓을 수 있는 칸으로.
## 너무 멀면(SNAP_REACH 칸 밖) 놓지 않는다. 손이 조금 빗나간 것을 "의도"로 읽어 준다.
const SNAP_REACH := 1.75

func _snap_cell(f: Vector2) -> Vector2i:
	var best := Vector2i(-2, -2)
	var best_d := SNAP_REACH
	for c in run.deploy_cols():
		for r in run.field_h():
			if not run.can_place(c, r):
				continue
			var d := Vector2(c + 0.5, r + 0.5).distance_to(f)
			if d < best_d:
				best_d = d
				best = Vector2i(c, r)
	return best


## 화면 좌표의 칸에 서 있는 적 번호(없으면 -1).
func _enemy_at(pos: Vector2) -> int:
	var cell := Arena.cell_at(pos)
	for i in run.enemies.size():
		if int(floor(float(run.enemies[i]["x"]))) == cell.x and int(floor(float(run.enemies[i]["y"]))) == cell.y:
			return i
	return -1


func _drop_drag() -> void:
	_pressed = false
	_dragging = false
	_arena.drag_idx = -1
	if _ghost != null:
		_ghost.visible = false
	if _drag_layer != null:
		_drag_tip.visible = false
		_drop_ghost.visible = false
		_drag_layer.queue_redraw()


func _on_arena_input(event: InputEvent) -> void:
	if run == null or run.phase != "deploy":
		return
	if _editor.visible and _editor.handle(event):
		return
	if not run.map_intro.is_empty() and event is InputEventMouseButton and event.pressed:
		run.map_intro = {}  # 새 맵 소개 띠는 아무 곳이나 누르면 접힌다
		_refresh()
		return
	if _crown_input(event):
		return
	if event is InputEventMouseMotion:
		var t := _target_at(event.position, _dragging)
		var hover_cell := t if t.x >= 0 else Vector2i(-1, -1)
		var hover_bench := t.y if t.x == -1 else -1
		var changed := hover_cell != _arena.hover or hover_bench != _hover_bench
		_arena.hover = hover_cell
		_hover_bench = hover_bench
		if _pressed and selected >= 0 and not _dragging and event.position.distance_to(_press_pos) > 8.0:
			_dragging = true
			_arena.drag_idx = selected
			_arena.selected = -1  # 끄는 동안 발밑 고리 대신 기물 자체가 손을 따라온다
			_ghost.kind = run.roster[selected]["type"]
			_ghost.visible = int(run.roster[selected]["c"]) < 0  # 전장 유닛은 전장이 직접 끌어 그린다
			changed = true
		if _dragging:
			_arena.drag_pos = event.position
			_ghost.position = event.position - Vector2(_ghost.size.x * 0.5, _ghost.size.y - 26.0)
			_ghost.queue_redraw()
			_arena.queue_redraw()
			_update_drag_tip(event.position)
		else:
			_terrain_tip(event.position)
		if changed:
			_build_strip()
			if _dragging:
				_build_syn()
			_build_pop()
			_arena.queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var t := _target_at(event.position, _dragging and not event.pressed)
		var at := run.unit_at(t.x, t.y) if t.x > -2 else -1
		if event.pressed and _inv.gear_sel >= 0:
			# 가방 장비를 고른 상태: 유닛을 누르면 붙이고, 빈 곳을 누르면 고르기를 푼다.
			if at >= 0:
				_inv.attach_to(at)
			else:
				_inv.gear_sel = -1
			_refresh()
			return
		if event.pressed and sel_inst >= 0:
			# 설치물을 고른 상태: 다른 전장 칸을 누르면 옮긴다.
			if t.x >= 0 and run.move_install(sel_inst, t.x, t.y):
				_sfx.play("click")
			sel_inst = -1
			_refresh()
			return
		if event.pressed:
			_press_pos = event.position
			_deselect_on_release = false
			sel_enemy = -1
			if selected >= 0 and at >= 0 and run.can_merge(selected, at):
				_open_merge(selected, at)
			elif selected >= 0 and at != selected and t.x > -2:
				if run.move_unit(selected, t.x, t.y):
					selected = -1
					_sfx.play("click")
			elif at >= 0 and at == selected:
				_pressed = true
				_deselect_on_release = true
			elif at >= 0:
				selected = at
				_pressed = true
				_sfx.play("click")
				_press_unit(at)
			else:
				selected = -1
				if t.x >= 0 and run.install_at(t.x, t.y) >= 0:
					sel_inst = run.install_at(t.x, t.y)
					_sfx.play("click")
				else:
					sel_enemy = _enemy_at(event.position)  # 적을 누르면 같은 정보 카드에 적 정보
					if sel_enemy >= 0:
						_sfx.play("click")
		else:
			if _dragging:
				if at >= 0 and run.can_merge(selected, at):
					_open_merge(selected, at)
				elif t.x > -2 and at != selected and run.move_unit(selected, t.x, t.y):
					_sfx.play("click")
				selected = -1
			elif _deselect_on_release:
				selected = -1
			_drop_drag()
		_refresh()


## 왕관 끌기(버퍼 3): 왕관을 눌러 다른 출전 아군 위에 놓으면 옮겨진다. 처리했으면 true.
func _crown_input(event: InputEvent) -> bool:
	var ci := run.crown_index()
	if ci < 0 or _tabs.covering():
		_crown_drag = false
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not _crown_drag and event.position.distance_to(_crown_pos(ci)) <= 20.0:
			_crown_drag = true
			_ring(event.position, T.GOLD_BRIGHT, 30.0)
			_sfx.play("press")
			_drag_layer.queue_redraw()
			return true
		if not event.pressed and _crown_drag:
			_crown_drag = false
			var t := _target_at(event.position)
			var at := run.unit_at(t.x, t.y) if t.x >= 0 else -1
			if at >= 0 and at != ci and run.set_crown(at):
				_sfx.play("contract")
				_arena._text(_crown_pos(at), Data.t("syn.crownMoved"), T.GOLD_BRIGHT, 16, 0.9, true)
			_refresh()
			return true
	if event is InputEventMouseMotion and _crown_drag:
		var t := _target_at(event.position)
		_arena.hover = t if t.x >= 0 else Vector2i(-1, -1)
		_drag_layer.queue_redraw()
		return true
	return false


# ---------------------------------------------------------------- 행동 버퍼(영상 기술 1)
# 받을 수 없는 순간(주사위가 구르는 중, 결과 창이 떠오르는 중, 전투 마지막 순간)에 누른 것을
# 버리지 않고 기억했다가 받을 수 있게 되는 순간 실행한다. 셀레스트의 입력 버퍼와 같은 생각.
# 끝이 정해진 연출이 끝나기를 기다리는 동안은 계속 기억하고, 그 밖에는 BUFFER_MAX초 지나면 버린다.
# 스페이스·엔터 = 지금 화면의 주 행동(전투 시작 · 결과 다음 · 굴리기/받기 · 팩 다음 장).
const BUFFER_MAX := 1.0
var _buf_t := -1.0  # 남은 기억 시간(<0이면 기억한 것 없음)
var _buf_act: Callable


## 지금 받을 수 있으면 바로 하고, 아니면 기억해 둔다. act는 실행했으면 true를 돌려준다.
func _buffer(act: Callable) -> void:
	if act.call():
		_buf_t = -1.0
		return
	_buf_act = act
	_buf_t = BUFFER_MAX


func _tick_buffer(delta: float) -> void:
	if _buf_t < 0.0:
		return
	if not _busy():  # 끝이 정해진 연출(구르기·창 떠오르기) 동안은 기억 시간이 줄지 않는다
		_buf_t -= delta
	if _buf_act.call() or _buf_t < 0.0:
		_buf_t = -1.0


func _busy() -> bool:
	return _dice3d.is_rolling() or (_result.visible and _result.modulate.a < 0.99)


func _ready_btn(b: Button) -> bool:
	return b != null and b.is_visible_in_tree() and not b.disabled


func _try_roll() -> bool:
	if _dice3d.is_rolling() or not _ready_btn(btn_roll):
		return false
	btn_roll.pressed.emit()
	return true


func _try_result() -> bool:
	if _result.modulate.a < 0.99 or not _ready_btn(btn_result):
		return false
	btn_result.pressed.emit()
	return true


## 지금 화면의 주 행동 버튼(없으면 null).
func _primary() -> Button:
	if run == null or not _game.visible or _merge.visible:
		return null
	if _inv.btn_reveal_next.is_visible_in_tree():
		return _inv.btn_reveal_next
	if _inv.btn_reveal_close.is_visible_in_tree():
		return _inv.btn_reveal_close
	if _result.visible:
		return btn_result
	if run.phase == "yacht":
		return btn_roll if run.yacht.can_roll() else btn_take
	if run.phase == "deploy":
		return btn_fight
	return null


func _try_primary() -> bool:
	var b := _primary()
	if b == btn_roll:
		return _try_roll()
	if b == btn_result:
		return _try_result()
	if b == btn_take and _dice3d.is_rolling():
		return false
	if not _ready_btn(b):
		return false
	b.pressed.emit()
	return true


func _input(event: InputEvent) -> void:
	# 스페이스·엔터는 포커스 잡힌 버튼보다 먼저 주 행동으로 받는다(마지막에 누른 탭이 다시 눌리지 않게).
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		if run != null and _game.visible and not (_editor != null and _editor.visible):
			_buffer(_try_primary)
			get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: Key = event.keycode
	if k == KEY_F3:
		debug_on = not debug_on
		_debug.visible = debug_on and _game.visible
	elif run != null and run.phase == "battle" and k == KEY_TAB and _meter != null:
		_meter.cycle()  # 딜 순위 지표 바꾸기
		_meter_metric = _meter.metric
	elif run != null and _result.visible and (k == KEY_R or (k == KEY_ESCAPE and _record.visible)):
		_toggle_record()
	elif run != null and run.phase == "deploy" and not _merge.visible:
		# 정비 탭: 1~6으로 바꾸고 Esc로 배치(전장)로 돌아온다
		if k == KEY_ESCAPE and _tabs.confirm:
			_tabs.confirm = false  # 교환 확인 창은 Esc로 닫고 계약서 탭에 남는다
			_refresh()
		elif k == KEY_ESCAPE and _tabs.melt:
			_tabs.melt = false  # 녹이기 확인 창은 Esc로 닫고 유닛 상세에 남는다
			_refresh()
		elif k >= KEY_1 and k <= KEY_6:
			_tabs.open(k - KEY_1)
		elif k == KEY_ESCAPE:
			_tabs.open(PrepTabs.DEPLOY)


func _process(delta: float) -> void:
	_tick_rings(delta)
	_tick_buffer(delta)
	if run == null:
		return
	if run.phase == "battle" and not paused:
		var b: Dictionary = Data.balance()["battle"]
		var tick_len := 1.0 / float(b["tickRate"])
		_arena.time_scale = float(SPEEDS[speed_idx]) * debug_speed
		if not _held.is_empty() and _arena.charge <= 0.0:  # 궁극기 모으기가 끝나면 붙잡아 둔 피해·처치를 터뜨린다
			var held := _held.duplicate()
			_held.clear()
			for e in held:
				_dispatch_event(e)
		if _arena.hitstop <= 0.0 and _arena.charge <= 0.0 and _held.is_empty() and _arena.intro <= 0.0:  # 시작 연출 동안은 전투를 세운다
			_acc += minf(delta, 0.1) * SPEEDS[speed_idx] * debug_speed
		while _acc >= tick_len and run.phase == "battle" and _held.is_empty():
			_acc -= tick_len
			run.tick()
			for e in run.battle.events:
				if _arena.charge > 0.0:  # 궁극기 모으는 중: 같은 틱의 나머지 이벤트는 터질 때까지 붙잡는다
					_held.append(e)
					continue
				_dispatch_event(e)
			if _arena.hitstop > 0.0 or _arena.charge > 0.0:  # 큰 타격의 순간 멈춤: 남은 틱은 다음 프레임으로 넘긴다
				_acc = minf(_acc, tick_len)
				break
		_update_battle_hud()
		if not run.terrain.is_empty():
			_drag_layer.queue_redraw()
		if not _warns.is_empty():
			var k: float = minf(delta, 0.1) * SPEEDS[speed_idx] * debug_speed
			for w in _warns:
				w["t"] = float(w["t"]) - k
			_warns = _warns.filter(func(w: Dictionary) -> bool: return float(w["t"]) > 0.0)
			_drag_layer.queue_redraw()
		if run.phase == "battle":
			_sfx.music(_battle_track())
		if run.phase != "battle":
			for e in _held:  # 마지막 틱이 궁극기였으면 붙잡은 이벤트를 바로 보낸다
				_dispatch_event(e)
			_held.clear()
			_arena.finale("lose" if run.phase in ["lost", "over"] else ("wipe" if run.battle.wipe else "win"))
			_sfx.play("lose" if run.phase in ["lost", "over"] else ("wipe" if run.battle.wipe else "win"))
			_refresh()
	if debug_on:
		_debug_state.text = Data.t("debug.state", {"seed": run.seed_value, "floor": run.floor_no, "tick": run.battle.tick if run.battle else 0, "phase": run.phase})



## 전투 이벤트 하나를 연출·소리로 보낸다(궁극기 모으기 뒤에 늦게 보낼 때도 같은 길).
func _dispatch_event(e: Dictionary) -> void:
	if run == null or run.battle == null:
		return
	_arena.add_event(e, run.battle)
	if e["type"] == "hit":
		_sfx.play("skill" if e["skill"] else "hit_" + str(Data.balance()["units"][run.battle.units[e["from"]].type]["role"]))
	elif e["type"] == "trap":
		_sfx.play("skill")
	elif e["type"] == "death":
		_sfx.play("death")
		_feed_kill(e)
	else:
		_battle_fx(e)

# ---------------------------------------------------------------- 누름 반응

## 버튼이 생기면 누름 반응을 단다: 누르는 순간 살짝 눌리고 밝아지며 고리가 퍼지고, 떼면 튕겨 돌아온다.
## 못 누르는 버튼을 누르면 좌우로 짧게 떨고 낮은 소리.
func _hook_press(n: Node) -> void:
	if not (n is BaseButton) or n.has_meta("press_fx"):
		return
	var b: BaseButton = n
	b.set_meta("press_fx", true)
	b.button_down.connect(_press_down.bind(b))
	b.button_up.connect(_press_up.bind(b))
	b.gui_input.connect(_press_denied.bind(b))


func _press_down(b: BaseButton) -> void:
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "scale", Vector2(0.93, 0.93), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate", Color(1.35, 1.25, 1.1), 0.05)
	_ring(b.get_global_rect().get_center(), T.GOLD_BRIGHT, maxf(b.size.x, b.size.y) * 0.62)
	_sfx.play("press")


func _press_up(b: BaseButton) -> void:
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate", Color.WHITE, 0.18)


func _press_denied(event: InputEvent, b: BaseButton) -> void:
	if not (b.disabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if b.has_meta("shaking"):
		return
	b.set_meta("shaking", true)
	var x0 := b.position.x
	var tw := b.create_tween()
	for dx: float in [-5.0, 5.0, -3.0, 2.0, 0.0]:
		tw.tween_property(b, "position:x", x0 + dx, 0.035)
	tw.tween_callback(func() -> void: b.remove_meta("shaking"))
	_ring(b.get_global_rect().get_center(), T.BLOOD_BRIGHT, maxf(b.size.x, b.size.y) * 0.5)
	_sfx.play("deny")


## 기물(전장·대기석)을 눌렀을 때: 발밑 고리, 전장 유닛은 폴짝.
func _press_unit(i: int) -> void:
	_ring(_arena.roster_screen_pos(i), T.GOLD_BRIGHT, 56.0)
	var u: Dictionary = run.roster[i]
	var key := "a%d:%s" % [i, u["type"]]
	if int(u["c"]) >= 0 and _arena._views.has(key):
		(_arena._views[key] as UnitView).hop()


func _ring(at: Vector2, col: Color, reach: float) -> void:
	_rings.append({"p": at, "t": 0.0, "c": col, "r": clampf(reach, 28.0, 150.0)})
	if _rings.size() > 12:
		_rings.remove_at(0)


func _tick_rings(delta: float) -> void:
	if _rings.is_empty():
		return
	for g in _rings:
		g["t"] = float(g["t"]) + delta
	_rings = _rings.filter(func(g: Dictionary) -> bool: return float(g["t"]) < 0.32)
	_press_layer.queue_redraw()


func _draw_rings() -> void:
	for g in _rings:
		var k := float(g["t"]) / 0.32
		var e := 1.0 - pow(1.0 - k, 3.0)  # 빠르게 퍼졌다가 멎는다
		var c: Color = g["c"]
		_press_layer.draw_arc(g["p"], float(g["r"]) * (0.55 + 0.45 * e), 0.0, TAU, 48, Color(c, 0.85 * (1.0 - k)), 3.0 * (1.0 - k) + 1.0, true)


# ---------------------------------------------------------------- 72악마 · 핑 · 혈통

## 계약서 탭에서 교환이 끝났을 때: 배치 탭으로 돌아와 새 악마를 고르고, 그 자리에서 금빛이 터진다.
func on_exchanged(id: String) -> void:
	_sfx.play("contract")
	_tabs.confirm = false
	_tabs.tab = PrepTabs.DEPLOY
	_tabs.detail = false
	selected = -1
	for i in run.roster.size():
		if run.roster[i]["type"] == id:
			selected = i
	_refresh()
	if selected >= 0:
		_arena.burst(_arena.roster_screen_pos(selected), Data.t("ex.done", {"name": Data.t("unit.%s.name" % id)}), 54)
		_arena.shake(0.3)


## 녹이기 확인에서 "녹이기": 배치 탭으로 돌아와 그 자리에서 얻은 것을 띄운다.
func on_melted(idx: int) -> void:
	var gain := PrepTabs.melt_gain(run.roster[idx]["type"])
	var pos: Vector2 = _arena.roster_screen_pos(idx)
	if not run.melt(idx):
		_refresh()
		return
	_sfx.play("coin")
	_tabs.melt = false
	_tabs.detail = false
	selected = -1
	_refresh()
	_arena.burst(pos, Data.t("melt.done", {"gain": gain}), 40)


## HUD 핑 줄: 찍은 72악마 수와 첫 번째 악마의 재료 상태.
func _refresh_pin() -> void:
	if run.pins.is_empty():
		# 핑이 없어도 목표는 보이게(팰월드식 하나의 목표 · 퀘스트 표식): 재료가 가장 많이 모인 72악마를 흐리게 띄운다
		var near := nearest_demon()
		if near == "":
			_pin_label.text = Data.t("pin.none")
		else:
			_pin_label.text = Data.t("pin.near", {"name": Data.t("unit.%s.name" % near), "state": _tabs._demon_status(run, near, run.demon_state(near))})
		_pin_label.add_theme_color_override("font_color", T.BONE_DIM)
		return
	var id: String = run.pins[0]
	var st: Dictionary = run.demon_state(id)
	_pin_label.text = Data.t("pin.line", {"n": run.pins.size(), "name": Data.t("unit.%s.name" % id), "state": _tabs._demon_status(run, id, st)})
	_pin_label.add_theme_color_override("font_color", T.GOLD_BRIGHT if st["ready"] else T.BONE)


## 핑이 없을 때 HUD에 띄울 72악마: 열린 것 중 재료를 가장 많이 가진 것(같으면 정수가 덜 드는 것). 다 잠겼으면 "".
func nearest_demon() -> String:
	var best := ""
	var best_key := -1000000
	for id: String in Run.demon_types():
		var st: Dictionary = run.demon_state(id)
		if st["locked"]:
			continue
		var key := int(st["have"]) * 100 - int(st["essence"])  # 재료가 없어도 가장 싼 악마를 목표로 보인다
		if key > best_key:
			best_key = key
			best = id
	return best


# ---------------------------------------------------------------- 시너지 목록(와이어프레임 v0.7)

## 유닛의 혈통·역할군·피해 종류 한 줄("고블린 · 통제 · 물리").
func _syn_tags(type: String) -> String:
	var d: Dictionary = Data.balance()["units"][type]
	var parts: PackedStringArray = []
	if Data.balance()["lineage"]["lines"].has(str(d.get("line", ""))):
		parts.append(Data.t("line." + str(d["line"])))
	for r: String in d.get("roles", []):
		parts.append(Data.t("cls." + r))
	parts.append(Data.t("dmg." + str(d.get("dmg", "phys"))))
	return " · ".join(parts)


static func syn_name(key: String) -> String:
	return Data.t("line." + key) if Data.balance()["lineage"]["lines"].has(key) else Data.t("cls." + key)


static func syn_effect(key: String, level: int) -> String:
	return Data.t(("lin.%s.%d" if Data.balance()["lineage"]["lines"].has(key) else "rl.%s.%d") % [key, level])


## 줄 순서: 켜진 것(높은 단계) → 많이 모은 것 → 혈통 먼저.
static func syn_sorted(cnt: Dictionary) -> Array:
	var keys: Array = cnt.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var la := int(cnt[a]["level"])
		var lb := int(cnt[b]["level"])
		if la != lb:
			return la > lb
		if int(cnt[a]["n"]) != int(cnt[b]["n"]):
			return int(cnt[a]["n"]) > int(cnt[b]["n"])
		return cnt[a]["axis"] == "line" and cnt[b]["axis"] != "line")
	return keys


## 끄는 동안 시너지가 어떻게 바뀌나: 대기석에서 전장으로(놓을 칸의 아군과 자리 바꿈), 전장에서 대기석으로.
func _syn_after() -> Dictionary:
	if not _dragging or selected < 0 or selected >= run.roster.size():
		return {}
	var on_field := int(run.roster[selected]["c"]) >= 0
	if not on_field and _arena.hover.x >= 0:
		var at := run.unit_at(_arena.hover.x, _arena.hover.y)
		if at >= 0 and run.can_merge(selected, at):
			return {}
		if at < 0 and run.deployed_count() >= run.deploy_slots():
			return {}
		return Battle.synergy_count(run.deployed_allies(run.roster[selected]["type"], at))
	if on_field and _hover_bench >= 0:
		return Battle.synergy_count(run.deployed_allies("", selected))
	return {}


func _build_syn() -> void:
	_clear(_syn)
	_syn.visible = run != null and run.phase == "deploy" and not _tabs.covering() and bool(Data.balance()["lineage"]["enabled"])
	if not _syn.visible:
		_syn_hover = ""
		return
	var now := Battle.synergy_count(run.deployed_allies())
	var after := _syn_after()
	if not _dragging or _syn_order.is_empty():
		_syn_order = syn_sorted(now)
	_label(_syn, Data.t("syn.title"), T.FONT_TITLE, 16, T.BONE, Vector2(0, 0))
	_label(_syn, Data.t("syn.axes"), T.FONT_BODY, 11, T.BONE_DIM, Vector2(54, 5))
	var y := 28.0
	var off := 0
	for key: String in _syn_order:
		var n := int(now[key]["n"])
		var na := int(after[key]["n"]) if not after.is_empty() else n
		if n == 0 and na == 0:
			off += 1
			if not _syn_all:
				continue
		var h := 50.0 if int(now[key]["level"]) > 0 else 32.0
		if y + h > _syn.size.y - 26.0:
			off += 1
			continue
		_syn_row(key, now[key], after.get(key, {}), y, h)
		y += h + 6.0
	if off > 0 or _syn_all:
		var more := Button.new()
		more.text = Data.t("syn.fold") if _syn_all else Data.t("syn.off", {"n": off})
		more.flat = true
		more.focus_mode = Control.FOCUS_NONE
		more.position = Vector2(0, y + 2.0)
		more.size = Vector2(212, 22)
		more.alignment = HORIZONTAL_ALIGNMENT_LEFT
		more.add_theme_font_override("font", T.FONT_BODY)
		more.add_theme_font_size_override("font_size", 11)
		more.add_theme_color_override("font_color", T.BONE_DIM)
		more.pressed.connect(func() -> void:
			_syn_all = not _syn_all
			_build_syn())
		_syn.add_child(more)


## 목록 한 줄. 켜진 것은 진한 칸에 금색 육각형과 효과 한 줄, 1마리뿐인 것은 이름과 "1 / 2"만.
func _syn_row(key: String, c: Dictionary, a: Dictionary, y: float, h: float) -> void:
	var on := int(c["level"]) > 0
	var lit := _syn_hover == key or (not a.is_empty() and int(a["level"]) > int(c["level"]))
	var row := Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.position = Vector2(0, y)
	row.size = Vector2(212, h)
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := T.box(Color(T.INK_2, 0.96) if on else Color(T.INK, 0.72), T.GOLD_BRIGHT if lit else (T.GOLD if on else T.STONE_2), 2 if lit else 1)
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		row.add_theme_stylebox_override(st, sb)
	row.mouse_entered.connect(func() -> void:
		if _syn_hover != key:
			_syn_hover = key
			_build_pop()
			_drag_layer.queue_redraw())
	row.mouse_exited.connect(func() -> void:
		if _syn_hover == key and _syn_pin != key:
			_syn_hover = ""
			_build_pop()
			_drag_layer.queue_redraw())
	row.pressed.connect(func() -> void:
		_syn_pin = "" if _syn_pin == key else key
		_syn_hover = _syn_pin
		_build_syn()
		_build_pop()
		_drag_layer.queue_redraw())
	_syn.add_child(row)
	var n := int(c["n"])
	var hexc := Control.new()
	hexc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hexc.position = Vector2(8, h * 0.5 - 14.0)
	hexc.size = Vector2(26, 28)
	hexc.draw.connect(func() -> void:
		var pts := PackedVector2Array()
		for k in 6:
			var ang := PI / 6.0 + k * PI / 3.0
			pts.append(Vector2(13, 14) + Vector2(cos(ang), sin(ang)) * 13.0)
		hexc.draw_colored_polygon(pts, T.GOLD if on else T.STONE_2)
		hexc.draw_string(T.FONT_BODY_BOLD, Vector2(0, 19), str(n), HORIZONTAL_ALIGNMENT_CENTER, 26, 13, T.INK if on else T.BONE))
	row.add_child(hexc)
	var nm := _label(row, syn_name(key), T.FONT_BODY_BOLD, 13, T.BONE if on else T.BONE_DIM, Vector2(42, 5 if on else 7))
	var ax := 46.0 + nm.get_minimum_size().x
	if T.ROLE_ICON.has(key):  # 역할군 줄: 이름 옆에 역할 문장(전장·카드와 같은 그림)
		var ic := Control.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(ax, (5.0 if on else 7.0) + 1.0)
		ic.draw.connect(func() -> void: T.draw_role(ic, Vector2(7, 8), 14.0, key, T.role_color([key]), 1.5))
		row.add_child(ic)
		ax += 18.0
	_label(row, Data.t("syn.axis." + str(c["axis"])), T.FONT_BODY, 10, T.BONE_DIM, Vector2(ax, 8 if on else 10))
	var steps: Array = c["steps"]
	var right := ""
	if on:
		right = Data.t("syn.max") if int(c["next"]) == 0 else Data.t("syn.next", {"n": c["next"]})
		if key == "buffer" and int(c["level"]) >= 3:
			right = Data.t("syn.crownOn")
	else:
		right = "%d / %d" % [n, int(steps[0])]
	var rl := _label(row, right, T.FONT_BODY, 11, T.GOLD_BRIGHT if on else T.BONE_DIM, Vector2(120, 7 if on else 9))
	rl.size = Vector2(84, 14)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if not a.is_empty() and int(a["n"]) != n:
		var up := int(a["n"]) > n
		var txt := Data.t("syn.plus" if up else "syn.minus", {"n": a["n"]})
		if int(a["level"]) > int(c["level"]):
			txt += " " + Data.t("syn.lights")
		elif int(a["level"]) < int(c["level"]):
			txt += " " + Data.t("syn.dims")
		var pl := _label(row, txt, T.FONT_BODY_BOLD, 11, T.INK if up else T.BONE, Vector2(42, 27 if on else 7))
		pl.add_theme_stylebox_override("normal", T.box(T.GOLD_BRIGHT if up else T.BLOOD, T.GOLD_BRIGHT if up else T.BLOOD))
		if not on:
			pl.position = Vector2(212 - pl.get_minimum_size().x - 6, 6)
			rl.visible = false
	elif on:
		var ef := _label(row, syn_effect(key, int(c["level"])), T.FONT_BODY, 11, T.BONE_DIM, Vector2(42, 27))
		ef.clip_text = true
		ef.size = Vector2(164, 16)
		if key == "buffer" and int(c["level"]) >= 3 and run.crown_index() >= 0:
			ef.text = Data.t("syn.crownWho", {"name": Data.t("unit.%s.name" % run.roster[run.crown_index()]["type"])})


## 정보 카드 자리에 시너지 상세: 단계별 효과와 이 시너지에 드는 유닛(출전 중·대기석·없음).
func _syn_detail(key: String) -> void:
	var c: Dictionary = Battle.synergy_count(run.deployed_allies())[key]
	_label(_pop_body, syn_name(key), T.FONT_TITLE, 22, T.BONE, Vector2(14, 12))
	_label(_pop_body, Data.t("syn.axis." + str(c["axis"])) + " · " + Data.t("syn.count", {"n": c["n"]}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(14, 44))
	var y := 72.0
	for st: int in c["steps"]:
		var lit := int(c["level"]) >= st
		var box := Panel.new()
		box.add_theme_stylebox_override("panel", T.box(T.INK if lit else Color(T.INK_2, 0.5), T.GOLD if lit else T.STONE_2))
		box.position = Vector2(12, y)
		box.size = Vector2(264, 58)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pop_body.add_child(box)
		var head := str(st) + ("  ♛ " + Data.t("syn.crownName") if key == "buffer" and st == 3 else "")
		_label(box, head, T.FONT_BODY_BOLD, 13, T.GOLD_BRIGHT if lit else T.BONE_DIM, Vector2(8, 4))
		var ef := _label(box, syn_effect(key, st), T.FONT_BODY, 11, T.BONE if lit else T.BONE_DIM, Vector2(8, 22))
		ef.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ef.custom_minimum_size = Vector2(248, 0)
		ef.size = Vector2(248, 32)
		y += 64.0
	_label(_pop_body, Data.t("syn.units"), T.FONT_BODY_BOLD, 12, T.BONE, Vector2(14, y + 4))
	var out_l: PackedStringArray = []
	var bench_l: PackedStringArray = []
	var none_l: PackedStringArray = []
	for type: String in Data.balance()["units"]:
		var d: Dictionary = Data.balance()["units"][type]
		if d.get("minion", false) or d.get("boss", false):
			continue
		if str(d.get("line", "")) != key and not (d.get("roles", []) as Array).has(key):
			continue
		var name := Data.t("unit.%s.name" % type)
		var where := 0
		for u in run.roster:
			if u["type"] == type:
				where = maxi(where, 2 if int(u["c"]) >= 0 else 1)
		if where == 2:
			out_l.append(name)
		elif where == 1:
			bench_l.append(name)
		else:
			none_l.append(name + "(" + Data.t("tier.%d" % int(d["tier"])) + ")")
	var txt := Data.t("syn.out", {"list": ", ".join(out_l) if not out_l.is_empty() else "—"}) + "\n" + Data.t("syn.bench", {"list": ", ".join(bench_l) if not bench_l.is_empty() else "—"}) + "\n" + Data.t("syn.none", {"list": ", ".join(none_l) if not none_l.is_empty() else "—"})
	_card_text(txt, T.BONE, y + 26, 120)
	_card_text(Data.t("syn.note"), T.BONE_DIM, 412, 34)


## 시너지 줄에 커서를 올리면 그 시너지에 드는 아군 발밑에 금색 고리. 버퍼 3이면 왕관 쓴 아군 머리 위에 왕관.
func _draw_syn_marks() -> void:
	if run == null or run.phase != "deploy" or _tabs.covering():
		return
	if _syn_hover != "":
		for u in run.roster:
			if int(u["c"]) < 0:
				continue
			var d: Dictionary = Data.balance()["units"][u["type"]]
			if str(d.get("line", "")) != _syn_hover and not (d.get("roles", []) as Array).has(_syn_hover):
				continue
			var p := Arena.to_screen(float(u["c"]) + 0.5, float(u["r"]) + 0.5)
			_drag_layer.draw_set_transform(p, 0.0, Vector2(1.0, 0.45))
			_drag_layer.draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 40, T.GOLD_BRIGHT, 3.5, true)
			_drag_layer.draw_set_transform(Vector2.ZERO)
	var ci := run.crown_index()
	if ci < 0:
		return
	var head := _crown_pos(ci)
	if _crown_drag:
		head = get_viewport().get_mouse_position()
		if _arena.hover.x >= 0:
			var at := run.unit_at(_arena.hover.x, _arena.hover.y)
			if at >= 0:
				var p2 := Arena.to_screen(_arena.hover.x + 0.5, _arena.hover.y + 0.5)
				_drag_layer.draw_set_transform(p2, 0.0, Vector2(1.0, 0.45))
				_drag_layer.draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 40, T.GOLD_BRIGHT, 3.5, true)
				_drag_layer.draw_set_transform(Vector2.ZERO)
	else:  # 버퍼에서 왕관까지 금색 점선
		for u in run.roster:
			if int(u["c"]) >= 0 and (Data.balance()["units"][u["type"]].get("roles", []) as Array).has("buffer") and u != run.roster[ci]:
				var from := Arena.to_screen(float(u["c"]) + 0.5, float(u["r"]) + 0.5) - Vector2(0, 40)
				_drag_layer.draw_dashed_line(from, head + Vector2(0, 10), Color(T.GOLD_BRIGHT, 0.7), 2.0, 7.0, true)
	var pts := PackedVector2Array([head + Vector2(-14, 10), head + Vector2(-12, -8), head + Vector2(-6, 0), head + Vector2(0, -12), head + Vector2(6, 0), head + Vector2(12, -8), head + Vector2(14, 10)])
	_drag_layer.draw_colored_polygon(pts, T.GOLD_BRIGHT)
	pts.append(pts[0])
	_drag_layer.draw_polyline(pts, T.INK, 2.0, true)


## 왕관 자리(왕관 쓴 유닛 머리 위).
func _crown_pos(idx: int) -> Vector2:
	var u: Dictionary = run.roster[idx]
	return Arena.to_screen(float(u["c"]) + 0.5, float(u["r"]) + 0.5) - Vector2(0, float(Art.info(u["type"]).get("h", 80)) + 18.0)


# ---------------------------------------------------------------- 끌기 바닥 표시

## 끄는 유닛이 지금 칸에 서면: 사거리 칸(옅은 금색), 스킬이 닿는 칸(빗금 붉은 금), 사거리 안 적(붉은 고리).
func _drag_info() -> Dictionary:
	if not _dragging or selected < 0 or _arena.hover.x < 0:
		return {}
	var type: String = run.roster[selected]["type"]
	var info: Dictionary = Data.balance()["units"][type]
	var cell: Vector2i = _arena.hover
	var tower := false
	var ii := run.install_at(cell.x, cell.y)
	if ii >= 0 and run.installs[ii]["type"] == "tower":
		tower = true
	var reach := float(info["range"]) + (float(Data.balance()["installs"]["types"]["tower"]["rangeAdd"]) if tower else 0.0)
	var me := Vector2(cell.x + 0.5, cell.y + 0.5)
	var tiles: Array[Vector2i] = []
	for c in run.field_w():
		for r in run.field_h():
			if Vector2(c + 0.5, r + 0.5).distance_to(me) <= reach + 0.01 and Vector2i(c, r) != cell:
				tiles.append(Vector2i(c, r))
	var foes: Array[int] = []
	var near := -1
	var near_d := INF
	for i in run.enemies.size():
		var e: Dictionary = run.enemies[i]
		var d := Vector2(float(e["x"]), float(e["y"])).distance_to(me)
		if d <= reach + 0.01:
			foes.append(i)
		if d < near_d:
			near_d = d
			near = i
	# 스킬 칸: 가장 가까운 적 쪽으로(적이 없으면 앞쪽으로)
	var sk: Dictionary = info["skill"]
	var aim := Vector2i(mini(cell.x + maxi(1, roundi(reach)), run.field_w() - 1), cell.y)
	if near >= 0:
		aim = Vector2i(int(floor(float(run.enemies[near]["x"]))), int(floor(float(run.enemies[near]["y"]))))
	var skill: Array[Vector2i] = []
	match str(sk.get("kind", "")):
		"charge":
			for k in range(1, int(ceil(float(sk.get("dash", 2.0)))) + 1):
				skill.append(Vector2i(cell.x + k, cell.y))
		"spear":
			var n := int(ceil(float(sk.get("len", 2.0))))
			for k in n:
				skill.append(Vector2i(aim.x + k, aim.y))
		"fire":
			skill.append(aim)
			skill.append(Vector2i(aim.x + int(sk.get("behind", 1)), aim.y))
			if sk.has("zone"):
				skill.append(Vector2i(aim.x, aim.y + 1))
				skill.append(Vector2i(aim.x + 1, aim.y + 1))
			if sk.has("row"):
				for c in range(cell.x + 1, run.field_w()):
					if not skill.has(Vector2i(c, aim.y)):
						skill.append(Vector2i(c, aim.y))
	skill = skill.filter(func(v: Vector2i) -> bool: return v.x >= 0 and v.y >= 0 and v.x < run.field_w() and v.y < run.field_h())
	return {"tiles": tiles, "skill": skill, "foes": foes, "tower": tower}


func _draw_drag() -> void:
	_draw_terrain()
	_draw_warns()
	_draw_syn_marks()
	var d := _drag_info()
	_place_drop_ghost(not d.is_empty())
	if d.is_empty():
		return
	for v: Vector2i in d["tiles"]:
		var tp := _tile_poly(v)
		_drag_layer.draw_colored_polygon(tp, Color(T.GOLD_BRIGHT, 0.24))
		tp.append(tp[0])
		_drag_layer.draw_polyline(tp, Color(T.GOLD_BRIGHT, 0.3), 1.0, true)
	for v: Vector2i in d["skill"]:
		var poly := _tile_poly(v)
		_drag_layer.draw_colored_polygon(poly, Color(T.BLOOD_BRIGHT, 0.36))
		# 빗금
		for k in 4:
			var a := poly[0].lerp(poly[1], (k + 0.5) / 4.0)
			var bb := poly[3].lerp(poly[2], (k + 0.5) / 4.0)
			_drag_layer.draw_line(a, bb, Color(T.GOLD_BRIGHT, 0.55), 1.5, true)
		poly.append(poly[0])
		_drag_layer.draw_polyline(poly, Color(T.GOLD_BRIGHT, 0.7), 1.5, true)
	for i: int in d["foes"]:
		var e: Dictionary = run.enemies[i]
		var p := Arena.to_screen(float(e["x"]), float(e["y"]))
		_drag_layer.draw_set_transform(p, 0.0, Vector2(1.0, 0.5))
		_drag_layer.draw_arc(Vector2.ZERO, 34.0, 0.0, TAU, 40, T.BLOOD_BRIGHT, 3.0, true)
		_drag_layer.draw_set_transform(Vector2.ZERO)


## 놓일 칸: 붉은 칸 테두리 + 유닛 모양 그대로의 투명 빨간 실루엣(전장 유닛과 같은 크기·발 위치).
## 겹치면 승급하는 짝 위로 끌 때는 금빛 반짝임이 대신 알려 주므로 띄우지 않는다.
func _place_drop_ghost(on: bool) -> void:
	var cell: Vector2i = _arena.hover
	var at := run.unit_at(cell.x, cell.y) if on else -1
	if on and at >= 0 and at != selected and run.can_merge(selected, at):
		on = false
	_drop_ghost.visible = on
	if not on:
		return
	var kind: String = run.roster[selected]["type"]
	var info := Art.info(kind)
	var poly := _tile_poly(cell)
	_drag_layer.draw_colored_polygon(poly, Color(T.BLOOD_BRIGHT, 0.3))
	poly.append(poly[0])
	_drag_layer.draw_polyline(poly, T.BLOOD_BRIGHT, 2.0, true)
	if info.is_empty():
		_drop_ghost.visible = false
		return
	var th := float(info["th"])
	var pad := float(info["pad"])
	var k := float(info.get("h", 80)) / (th - pad * 2.0)
	_drop_ghost.texture = Art.unit_tex(kind)
	_drop_ghost.scale = Vector2(k, k)
	_drop_ghost.position = Arena.to_screen(cell.x + 0.5, cell.y + 0.5) - Vector2(float(info["footX"]), th - pad) * k


## 지형 칸 임시 표시(그림이 들어오기 전): 종류별 색 칸 + 글자 한 자. 무너지는 바닥은 남은 초.
const TERRAIN_TINT := {
	"high": Color("ecd08f"), "spikes": Color("d9604c"), "cover": Color("8a7d6a"), "float": Color("9fd8e8"),
	"pool": Color("b0743c"), "scale": Color("c8a25a"), "elevator": Color("b48ce0"), "vent": Color("cfe6ee"),
	"dark": Color("1a1420"), "rotor": Color("e08f4a"), "crumble": Color("7a6450"),
}


func _draw_terrain() -> void:
	return  # 지형 칸 그림은 arena._draw_terrain(바닥, 유닛 아래)이 그린다. 아래는 그림이 없을 때 쓰던 임시 표시
	if run == null or run.terrain.is_empty() or not (run.phase in ["deploy", "battle"]):
		return
	var live: Object = run.battle.terrain if run.phase == "battle" and run.battle != null else null
	var font := T.FONT_TITLE
	for e: Dictionary in run.terrain:
		var v := Vector2i(int(e["c"]), int(e["r"]))
		var kind := str(e["k"])
		var col: Color = TERRAIN_TINT.get(kind, T.BONE)
		var poly := _tile_poly(v)
		var fallen: bool = live != null and live.fallen.has(v)
		var raised: bool = kind == "float" and live != null and live.float_left() > float(Data.balance()["terrain"]["float"]["everySec"]) - float(Data.balance()["terrain"]["float"]["upSec"])
		var a := 0.55 if kind in ["dark", "cover"] or fallen else (0.42 if raised else 0.22)
		_drag_layer.draw_colored_polygon(poly, Color(Color("0b0908") if fallen else col, a))
		poly.append(poly[0])
		_drag_layer.draw_polyline(poly, Color(col, 0.7), 1.5, true)
		var mid := Arena.to_screen(v.x + 0.5, v.y + 0.5)
		var glyph := Data.t("terrain.%s.mark" % kind)
		if kind == "crumble" and not fallen:
			var left: float = live.crumble_left(v) if live != null else float(e["sec"])
			glyph = str(ceili(left))
		elif kind == "vent":
			glyph = "→" if int(e["dx"]) > 0 else ("←" if int(e["dx"]) < 0 else ("↓" if int(e["dy"]) > 0 else "↑"))
		var w := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_drag_layer.draw_string(font, mid + Vector2(-w * 0.5, 6), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(T.BONE, 0.85))


## 보스 기믹 예고: 칠해질 칸이 붉게 깜빡이며 차오른다. 마감 벨은 전장 전체.
func _draw_warns() -> void:
	if run == null or run.phase != "battle":
		_warns.clear()
		return
	for w in _warns:
		var k := 1.0 - float(w["t"]) / maxf(0.01, float(w["sec"]))
		var a := 0.18 + 0.32 * k + 0.1 * sin(float(w["t"]) * 18.0)
		var cells: Array = w["cells"]
		if w["kind"] == "close":
			cells = []
			for c in run.field_w():
				for r in run.field_h():
					cells.append([c, r])
		var wc: Color = TERRAIN_TINT.get(str(w["kind"]), T.BLOOD_BRIGHT) if str(w["kind"]) in ["float", "scale", "vent", "rotor", "crumble"] else T.BLOOD_BRIGHT
		for cell: Array in cells:
			var poly := _tile_poly(Vector2i(int(cell[0]), int(cell[1])))
			_drag_layer.draw_colored_polygon(poly, Color(wc, a))
			poly.append(poly[0])
			_drag_layer.draw_polyline(poly, Color(wc, 0.5 + 0.4 * k), 1.5, true)


func _tile_poly(v: Vector2i) -> PackedVector2Array:
	return PackedVector2Array([Arena.to_screen(v.x, v.y), Arena.to_screen(v.x + 1, v.y), Arena.to_screen(v.x + 1, v.y + 1), Arena.to_screen(v.x, v.y + 1)])


## 커서 옆 한 줄: "사거리 안 적 2 · 망루 위면 +1".
func _update_drag_tip(at: Vector2) -> void:
	_drag_layer.queue_redraw()
	var d := _drag_info()
	_drag_tip.visible = not d.is_empty()
	if d.is_empty():
		return
	var type: String = run.roster[selected]["type"]
	var tower_left := false
	for it in run.installs:
		if it["type"] == "tower":
			tower_left = true
	var txt := Data.t("drag.hint", {"n": (d["foes"] as Array).size()})
	var hv: Vector2i = _arena.hover
	if int(run.roster[selected]["c"]) < 0 and run.unit_at(hv.x, hv.y) < 0 and run.deployed_count() >= run.deploy_slots():
		txt = Data.t("drag.full", {"n": run.deploy_slots()})  # 놓아도 안 되는 까닭을 미리(말없이 실패하지 않게)
	if tower_left and not d["tower"] and float(Data.balance()["units"][type]["range"]) > 1.5:
		txt += Data.t("drag.tower")
	_drag_tip.text = " " + txt + " "
	_drag_tip.size = _drag_tip.get_minimum_size()
	_drag_tip.position = at + Vector2(28, 10)


## 지형 칸 위에 커서: 이름과 하는 일 한 줄.
func _terrain_tip(at: Vector2) -> void:
	var cell := Arena.cell_at(at)
	var hit := {}
	for e: Dictionary in run.terrain:
		if int(e["c"]) == cell.x and int(e["r"]) == cell.y:
			hit = e
	_drag_tip.visible = not hit.is_empty()
	if hit.is_empty():
		return
	_drag_tip.text = " %s · %s " % [Data.t("terrain.%s.name" % hit["k"]), Data.t("terrain.%s.desc" % hit["k"])]
	_drag_tip.size = _drag_tip.get_minimum_size()
	_drag_tip.position = at + Vector2(28, 10)


# ---------------------------------------------------------------- 결과 창의 단서

func _build_clue(col: VBoxContainer) -> void:
	_clue = PanelContainer.new()
	var sb := T.box(T.INK, T.STONE_2)
	sb.set_content_margin_all(10)
	_clue.add_theme_stylebox_override("panel", sb)
	col.add_child(_clue)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_clue.add_child(row)
	var grid := Control.new()
	grid.custom_minimum_size = Vector2(64, 92)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.draw.connect(func() -> void: _draw_heat(grid))
	row.add_child(grid)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 4)
	row.add_child(texts)
	_label(texts, Data.t("result.clue"), T.FONT_BODY_BOLD, 12, T.BONE_DIM)
	_clue_text = _label(texts, "", T.FONT_BODY, 13, T.BONE)
	_clue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clue_text.custom_minimum_size = Vector2(330, 0)
	_clue.set_meta("grid", grid)


## 결과 창의 판 기록(순위표 + 누적 그래프)을 열고 닫는다. R 키·버튼·닫기 버튼·Esc.
func _toggle_record() -> void:
	if _record.visible or run == null or run.battle == null:
		_record.visible = false
		return
	_sfx.play("click")
	if _meter != null and is_instance_valid(_meter):
		_meter_metric = _meter.metric
	_record.metric = _meter_metric
	var secs := roundi(float(run.battle.tick) / float(Data.balance()["battle"]["tickRate"]))
	_record.open(run.battle, Data.t("record.title"), _result_title.text + " · " + Data.t("record.sec", {"n": secs}))


## 4×6 작은 지도: 내 진영 칸마다 받은 피해(진할수록 많이), 가장 많이 맞은 칸은 테두리.
func _draw_heat(grid: Control) -> void:
	var cols := run.deploy_cols()
	var rows := run.field_h()
	var top := 1
	for k: String in _clue_heat:
		top = maxi(top, int(_clue_heat[k]))
	for c in cols:
		for r in rows:
			var rect := Rect2(c * 16.0, r * 15.0, 15.0, 14.0)
			var v := float(_clue_heat.get("%d,%d" % [c, r], 0)) / float(top)
			grid.draw_rect(rect, T.STONE_2.lerp(T.BLOOD_BRIGHT, v) if v > 0.0 else Color(T.STONE_2, 0.35))
			if c == int(_clue_hot[0]) and r == int(_clue_hot[1]):
				grid.draw_rect(rect.grow(1.0), T.GOLD_BRIGHT, false, 2.0)


func _fill_clue(on: bool) -> void:
	_clue.visible = on and not run.last_stats.is_empty()
	if not _clue.visible:
		return
	var st: Dictionary = run.last_stats
	_clue_heat = st["heat"]
	_clue_hot = st["hot"]
	var lines: PackedStringArray = []
	var hot: Array = st["hot"]
	if int(hot[0]) >= 0:
		var cell := Data.t("result.cell", {"col": Data.t("result.col.%d" % clampi(int(hot[0]), 0, 3)), "n": int(hot[1]) + 1})
		lines.append(Data.t("result.hot", {"cell": cell, "n": st["hotTaken"]}))
	if str(st["top"]) != "":
		lines.append(Data.t("result.top", {"name": Data.t("unit.%s.name" % st["top"]), "n": st["topDealt"], "k": st["topKills"]}))
	_clue_text.text = "\n".join(lines)
	(_clue.get_meta("grid") as Control).queue_redraw()


# ---------------------------------------------------------------- 전투 이벤트 글

## 기본 타격·처치 말고 새 이벤트(스킬 부가 효과·궁극기)를 글과 소리로. 그림 연출은 전장 쪽이 붙인다.
func _battle_fx(e: Dictionary) -> void:
	var bt := run.battle
	match str(e["type"]):
		"splash":
			_arena._text(_arena._unit_screen(bt.units[e["to"]]) - Vector2(0, 54), str(e["dmg"]), T.GOLD, 15)
		"burn":
			_arena._text(_arena._unit_screen(bt.units[e["to"]]) - Vector2(0, 46), str(e["dmg"]), Color(1.0, 0.55, 0.2), 12, 0.5)
		"stun":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 92), Data.t("fx.stun"), T.BONE, 15)
			_sfx.play("stun")
		"revive":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 92), Data.t("fx.revive"), T.GOLD_BRIGHT, 18, 1.0)
			_sfx.play("respawn")
		"summon":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 70), Data.t("fx.summon"), T.BONE_DIM, 13)
			_sfx.play("summon")
		"dash":
			_sfx.play("skill")
		"warn":
			_warns.append({"cells": e["cells"], "t": float(e["sec"]), "sec": float(e["sec"]), "kind": e["kind"]})
			_sfx.play("warn")
		"bell":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 60), Data.t("fx.bell"), T.GOLD_BRIGHT, 20, 0.9, true)
			_sfx.play("boss_bell")
			_arena.shake(0.15)
		"phase":
			var bu := bt.units[e["id"]]
			_arena.burst(_arena._world.get_global_transform() * (_arena._unit_screen(bu) - Vector2(0, 90)), Data.t("boss.phase", {"n": e["n"]}), 30)
			_sfx.play("boss_phase")
		"closing":
			_arena._text(Arena.PIVOT - Vector2(0, 80), Data.t("fx.close"), T.BLOOD_BRIGHT, 34, 1.4, true)
			_arena.shake(0.6)
			_sfx.play("closing")
		"heal":
			for i: int in e["to"]:
				_arena._text(_arena._unit_screen(bt.units[i]) - Vector2(0, 70), Data.t("fx.heal"), Color(0.55, 1.0, 0.55), 13, 0.7)
			_sfx.play("heal")
		"buff":
			var bu2 := bt.units[e["id"]]
			_arena._text(_arena._unit_screen(bu2) - Vector2(0, 92), Data.t("fx.crown" if e.get("crown", false) else "fx.buff"), T.GOLD_BRIGHT, 14, 0.8)
			for i: int in e["to"]:
				if i != e["id"]:
					_arena._text(_arena._unit_screen(bt.units[i]) - Vector2(0, 70), "▲", T.GOLD_BRIGHT, 14, 0.6)
			_sfx.play("buff")
		"taunt":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 92), Data.t("fx.taunt"), T.BLOOD_BRIGHT, 16, 0.9, true)
			_sfx.play("taunt")
		"root":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 80), Data.t("fx.root"), T.BONE, 13)
		"repay":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 104), Data.t("fx.repay"), T.GOLD_BRIGHT, 17, 0.9, true)
			_sfx.play("stun")
		"blast":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 60), Data.t("fx.blast"), Color(1.0, 0.55, 0.2), 18, 0.9, true)
			_arena.shake(0.2)
			_sfx.play("blast")
		"spike":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 46), str(e["dmg"]), T.BLOOD_BRIGHT, 12, 0.5)
		"douse":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 80), Data.t("fx.douse"), Color("9fd8e8"), 13, 0.7)
		"elevator":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 92), Data.t("fx.elevator"), Color("b48ce0"), 14, 0.8)
			_sfx.play("dodge")
		"terrain":
			var tk := str(e["kind"])
			var spot := Arena.PIVOT - Vector2(0, 110)
			var cs: Array = e.get("cells", [])
			if not cs.is_empty():
				spot = Arena.to_screen(float(cs[0][0]) + 0.5, float(cs[0][1]) + 0.5) - Vector2(0, 40)
			if tk == "rotate":
				spot = Arena.to_screen(float(e["c"]) + 0.5, float(e["r"]) + 0.5) - Vector2(0, 40)
			if tk == "scale" and int(e["tip"]) < 0:
				return
			_arena._text(spot, Data.t("fx.terrain.%s" % tk), TERRAIN_TINT.get({"wind": "vent", "rotate": "rotor"}.get(tk, tk), T.BONE), 16, 0.9, true)
			_sfx.play("blast" if tk == "crumble" else ("stun" if tk == "scale" else "dodge"))
			if tk == "crumble":
				_arena.shake(0.2)
		"dodge":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 92), Data.t("fx.dodge"), T.BONE_DIM, 12, 0.6)
			_sfx.play("dodge")
		"enrage":
			var eu := bt.units[e["id"]]
			_arena._text(_arena._unit_screen(eu) - Vector2(0, 110), Data.t("battle.enrage"), T.BLOOD_BRIGHT, 30, 1.4, true)
			_sfx.play("boss_phase")
		"slam":
			_sfx.play("blast")
		"fuse":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 80), Data.t("fx.blast"), Color(1.0, 0.55, 0.2), 16, 0.7, true)
		"soul":
			_arena._text(_arena._unit_screen(bt.units[e["id"]]) - Vector2(0, 96), Data.t("battle.soul", {"n": e["n"]}), Color("b48ce0"), 14, 0.8)
		"ult":
			var u := bt.units[e["id"]]
			_arena.burst(_arena._world.get_global_transform() * (_arena._unit_screen(u) - Vector2(0, 60)), Data.t("ult.%s.name" % str(e["kind"])), 40)
			_arena.shake(0.4)
			_sfx.play("ult")

# ---------------------------------------------------------------- 검증용 창구

func state() -> Dictionary:
	if run == null:
		return {"phase": "title"}
	var cells: Array = []
	for u in run.roster:
		cells.append(Vector2i(u["c"], u["r"]))
	return {"phase": run.phase, "floor": run.floor_no, "gold": run.gold, "lives": run.lives, "seed": run.seed_value, "roster": cells,
		"score": run.battle.score.duplicate() if run.battle else [0, 0]}


func cell_center(c: int, r: int) -> Vector2:
	return Arena.to_screen(c + 0.5, r + 0.5)


func bench_center(slot: int) -> Vector2:
	return bench_rect(slot).get_center()
