extends Control
## 쿼터뷰 전장. 밤의 원형경기장 배경 위에 원화 유닛이 살아 움직인다.
## 층 구성(아래 → 위): 배경 그림 → 횃불·구경꾼 눈 → 바닥 표시(배치 칸·설치물·발밑 고리) → 유닛(발 위치 순)
##   → 픽셀 FX → 안개 → 후처리(블룸·색 보정·비네트) → 체력 막대·숫자.
## 규칙 코드(src/logic)는 건드리지 않는다. 전투 이벤트(hit·death 등)를 받아 화면 연출로만 바꾼다.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Run := preload("res://src/logic/run.gd")
const Battle := preload("res://src/logic/battle.gd")
const Art := preload("res://src/ui/art.gd")
const UnitView := preload("res://src/ui/unit_view.gd")
const Fx := preload("res://src/ui/fx.gd")
const POST_SHADER := preload("res://src/ui/shaders/post.gdshader")
const FOG_SHADER := preload("res://src/ui/shaders/fog.gdshader")

const TW := 80.0           # 타일 가로
const TH := 40.0           # 타일 세로
const ORIGIN := Vector2(472, 174)  # 전장 (0,0)의 화면 좌표. 정비 탭 줄(y 80~118) 아래로 24px 내림(v.0.16)
const BODY := 24.0         # 유닛 몸통 중심의 높이(끌어 놓기 판정용)
const PIVOT := Vector2(592, 354)   # 전장 가운데(확대·흔들림의 중심)
const MAX_LIGHTS := 8
const TORCH_COL := Vector3(1.0, 0.56, 0.24)


## 그리기만 맡는 얇은 층.
class DrawLayer:
	extends Node2D
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


var run: Run = null
var selected := -1
var hover := Vector2i(-1, -1)
var dim := false
var drag_idx := -1  # 끌고 있는 유닛의 편성 번호
var sel_inst := -1  # 고른 설치물 번호
var drag_pos := Vector2.ZERO
var hitstop := 0.0  # 큰 타격 때 잠깐 멈춤(초). main이 이 동안 전투 틱을 멈춘다
var charge := 0.0   # 궁극기 모으기(초). main이 이 동안 전투 틱과 그 틱의 나머지 이벤트를 붙잡는다. 연출은 제 속도로 돈다
var _ult_dim := 0.0  # 궁극기 모으는 동안 화면을 어둡게(post dim)
var time_scale := 1.0  # 전투 배속(연출도 같이 빨라진다)
signal partner_hover  # 합칠 짝 위에 끌어다 댔을 때(소리용)

var hold_sparkle := false  # 승급 확인 창이 떠 있는 동안 짝 반짝임을 멈춘다
var bench_rect_fn: Callable  # main.bench_rect: 대기석 칸 번호 → 화면 사각형
var intro := 0.0  # 전투 시작 연출이 남은 시간(초). main이 이 동안 전투 틱을 시작하지 않는다

var _world: Node2D
var _ground: DrawLayer
var _units: Node2D
var _fxl: Node2D
var _over: DrawLayer
var _post: ColorRect
var _post_mat: ShaderMaterial
var _fog_mat: ShaderMaterial
var _glows: Array[Sprite2D] = []
var _views: Dictionary = {}   # 키 → UnitView
var _drawn: Dictionary = {}   # 전투 유닛 id → {pos(전장 좌표), lag(체력 잔상), alive}
var _texts: Array[Dictionary] = []   # 떠오르는 숫자·글자
var _pending: Array[Dictionary] = []  # 조금 뒤에 터질 타격 {t, fn}
var _flashes: Array[Dictionary] = []  # 잠깐 번쩍이는 빛 {pos, col, t, life, r}
var _zones: Array[Dictionary] = []    # 바닥 장판 {p(규칙 좌표), r, t, life, team}
var _rows: Array[Dictionary] = []     # 줄 공격이 훑고 가는 빛 {y, team, t}
var _trails: Array[Dictionary] = []   # 돌진 잔상 {a, b, team, t}
var _rings: Array[Dictionary] = []   # 퍼지는 소리 고리(벨) {p, t, life, col, r}
var _expired := {}                    # 시간이 다 돼 사라진 잡몹 id(처치 글자를 띄우지 않음)
var _crowned := {}                    # 버퍼 왕관을 받은 유닛 id(버프가 남아 있는 동안 머리 위 왕관)
var _links: Array[Dictionary] = []    # 잠깐 이어지는 빛줄(회복·버프·도발) {a, b, col, t, life}
var _decor: Array[UnitView] = []
var _bat: UnitView
var _time := 0.0
var _anim := 0.0
var _trauma := 0.0
var _zoom := 1.0
var _zoom_v := 0.0
var _stop_cool := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _aberration := 0.0
var _frenzy := 0.0
var _mode := ""
var _lpos := PackedVector3Array()
var _lcol := PackedVector3Array()
var _ln := 0
var _box := StyleBoxFlat.new()
var _fg: Sprite2D
var _bg: Sprite2D
var _torch_nodes: Array[Node] = []
var _shown_w := 12
var _shown_h := 6
var _props: Dictionary = {}   # "종류:칸:줄" → Sprite2D
var _intro_len := 1.0
var _intro_title := ""
var _intro_sub := ""
var _go := 0.0          # "시작!" 글자가 남은 시간
var _slow := 0.0        # 마지막 일격 느린 화면이 남은 시간(실제 초)
var _focus := Vector2.ZERO   # 마지막으로 쓰러진 자리(느린 화면 때 그쪽으로 당긴다)
var _focus_k := 0.0
var _desat := 0.0       # 결사 영구 사망 때 잠깐 색이 빠진다
var _top: DrawLayer          # 화면 UI보다 위(대기석 카드 위 반짝임, 합성 빠밤)
var _stars: Array[Dictionary] = []   # 반짝이 알갱이 {p, v, t, life, s, c}
var _partners: Array[Vector2] = []   # 지금 반짝일 짝의 화면 자리
var _hot := Vector2(-9999, -9999)    # 끌어다 댄 짝
var _banner := 0.0                   # "승급!" 글자
var _shown_floor := -1               # 층이 바뀌면 지형을 한 번 크게 알린다
var _terrain_pulse := 0.0            # 지형 칸이 번쩍이는 남은 초
var _grew := false                   # 맵이 넓어졌다(다음 정비 시작에 알린다)
var _notice := 0.0                   # 정비 시작 띠(맵·지형 알림) 남은 초
const NOTICE_LEN := 2.8
var _notice_title := ""
var _notice_sub := ""
var _notice_big := false             # 새 맵(금빛 제목)
var _last_terrain := ""              # 앞 층 지형 이름들(같으면 띠를 다시 안 띄움)
var _banner_at := Vector2.ZERO
var _banner_text := ""
var _sep: Dictionary = {}    # 몰린 유닛을 비켜 세우는 화면 오프셋(규칙 좌표는 그대로)
var _pan := Vector2.ZERO      # 타이틀에서는 무대를 오른쪽으로 밀고 조금 당겨 본다
var _cam := 1.0


func _ready() -> void:
	_box.set_corner_radius_all(2)
	_lpos.resize(MAX_LIGHTS)
	_lcol.resize(MAX_LIGHTS)
	RenderingServer.set_default_clear_color(Color(0.035, 0.028, 0.035))
	_world = Node2D.new()
	add_child(_world)

	_bg = Sprite2D.new()
	_bg.texture = Art.tex("bg/arena")
	_bg.centered = false
	_bg.scale = Vector2(0.5, 0.5)
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_world.add_child(_bg)

	_build_torches()

	_ground = DrawLayer.new()
	_ground.fn = _draw_ground
	_world.add_child(_ground)

	_units = Node2D.new()
	_units.y_sort_enabled = true
	_world.add_child(_units)

	_fxl = Node2D.new()
	_world.add_child(_fxl)

	var fog := ColorRect.new()
	fog.position = Vector2(0, 180)
	fog.size = Vector2(1280, 460)
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = FOG_SHADER
	fog.material = _fog_mat
	_world.add_child(fog)

	# 무대 위를 떠다니는 먼지와 불티
	_world.add_child(_embers(PIVOT + Vector2(0, 40), 26, Vector2(420, 150), 7.0, Color(1.0, 0.8, 0.55, 0.35)))

	# 앞쪽 관람석(구경꾼 뒷모습). 무대보다 가까워서 흔들릴 때 더 크게 움직인다
	var meta := Art._read("props")
	_fg = Sprite2D.new()
	_fg.texture = Art.tex("bg/foreground")
	_fg.centered = false
	_fg.scale = Vector2(0.5, 0.5)
	_fg.position = Vector2(0, 720.0 - float(meta.get("fgHeight", 260)))
	_fg.set_meta("base", _fg.position)
	add_child(_fg)

	_post = ColorRect.new()
	_post.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SHADER
	_post.material = _post_mat
	add_child(_post)

	_over = DrawLayer.new()
	_over.fn = _draw_over
	add_child(_over)

	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_top = DrawLayer.new()
	_top.fn = _draw_top
	layer.add_child(_top)

	_make_decor()


## 작은 네모 불티가 천천히 떠오른다(가산 혼합).
func _embers(at: Vector2, amount: int, area: Vector2, life: float, col: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = at
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = area
	p.direction = Vector2(0.15, -1)
	p.spread = 35.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 16.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 2.6
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(col, 0.0), col, Color(col.r, col.g * 0.6, col.b * 0.5, col.a * 0.6), Color(col, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	p.color_ramp = g
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	return p


## 횃불: 번지는 빛(가산) + 픽셀 불꽃. 맵 크기가 바뀌면 배경과 함께 다시 놓는다.
func _build_torches() -> void:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.62, 0.28, 0.85), Color(1.0, 0.45, 0.15, 0.25), Color(1.0, 0.4, 0.1, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for n in _torch_nodes:
		n.queue_free()
	_torch_nodes.clear()
	_glows.clear()
	for t: Array in _meta().get("torches", []):
		var p := Vector2(float(t[0]), float(t[1]))
		var g := Sprite2D.new()
		g.texture = gt
		g.material = add_mat
		g.position = p - Vector2(0, 6)
		g.scale = Vector2(1.5, 1.5)
		_world.add_child(g)
		_world.move_child(g, _bg.get_index() + 1)
		_glows.append(g)
		_torch_nodes.append(g)
		var f := Fx.make("flame", p - Vector2(0, 20), 2.0)
		f.set_meta("keep", true)
		f._t = float(_glows.size()) * 0.13
		_world.add_child(f)
		_world.move_child(f, _bg.get_index() + 1)
		f.add_to_group("arena_flames")
		_torch_nodes.append(f)
		var em := _embers(p - Vector2(0, 26), 5, Vector2(5, 3), 2.6, Color(1.0, 0.62, 0.22, 0.95))
		_world.add_child(em)
		_world.move_child(em, _bg.get_index() + 1)
		_torch_nodes.append(em)



## 맵 크기별 배경 그림과 횃불·눈 자리(data/arena[_WxH].json).
static func _bg_tag() -> String:
	return "" if field_w == 12 and field_h == 6 else "_%dx%d" % [field_w, field_h]


static func _meta() -> Dictionary:
	return Art._read("arena" + _bg_tag())


## 런의 맵 크기를 따라간다(정비·전투 모두). 바뀌면 배경·횃불·유닛 크기를 바꾼다.
func _follow_field() -> void:
	var w := 12
	var h := 6
	if run != null:
		w = run.field_w()
		h = run.field_h()
	if w == _shown_w and h == _shown_h:
		return
	var grew := w * h > _shown_w * _shown_h
	set_field(w, h)
	_shown_w = w
	_shown_h = h
	_bg.texture = Art.tex("bg/arena" + _bg_tag())
	_build_torches()
	for v in _views.values():
		(v as UnitView).rescale()
	for v in _decor:
		v.position = to_screen(v.get_meta("fx", 0.0), v.get_meta("fy", 0.0)) if v.has_meta("fx") else v.position
		v.rescale()
	for k in _props.keys():
		(_props[k] as Node).queue_free()
	_props.clear()
	_ground.queue_redraw()
	if grew and run != null:  # 새 맵: 전장이 넓어졌다는 걸 정비 시작 띠로 크게 보여 준다
		_grew = true


## 새 층의 정비가 시작되면 이 층 지형을 글로 알리고 지형 칸을 번쩍이게 한다.
func _follow_floor() -> void:
	if run == null or run.phase != "deploy" or run.floor_no == _shown_floor:
		return
	_shown_floor = run.floor_no
	var names: Array[String] = []
	for e: Dictionary in run.terrain:
		var n := Data.t("terrain.%s.name" % str(e["k"]))
		if not names.has(n):
			names.append(n)
	var room := Data.t("arena.room.%d" % clampi(run.map_no(), 0, 4))
	var same := " · ".join(names) == _last_terrain
	_last_terrain = " · ".join(names)
	if _grew:
		_grew = false
		_notice_big = true
		_notice_title = Data.t("arena.wider", {"w": field_w, "h": field_h})
		_ring(PIVOT, T.GOLD_BRIGHT, 4, (field_w + field_h) * TW * 0.5 * vs)
		_light(PIVOT, T.GOLD_BRIGHT, 0.6, 700.0)
		_zoom_v += 0.6
	elif not names.is_empty() and not same:
		_notice_big = false
		_notice_title = room + " · %d×%d" % [field_w, field_h]
	else:
		return
	_notice_sub = room if names.is_empty() else Data.t("arena.terrain", {"list": " · ".join(names)})
	_notice = NOTICE_LEN
	if names.is_empty():
		return
	_terrain_pulse = maxf(_terrain_pulse, 2.4)
	var i := 0
	for e: Dictionary in run.terrain:
		if i < 24:
			_rings.append({"p": to_screen(float(e["c"]) + 0.5, float(e["r"]) + 0.5), "col": T.GOLD_BRIGHT, "r": 70.0 * vs, "t": -0.04 * i, "life": 0.7})
		i += 1


## 맵이 커지면(명세 9절, 12×6 → 16×9) 전장 가운데(PIVOT)를 그대로 두고 view_scale만큼 줄여 같은 자리에 담는다.
## 12×6은 예전 식(ORIGIN + ...)과 똑같다. 배경 그림도 같은 식으로 굽는다(tools/make_bg.py W H).
static var field_w := 12
static var field_h := 6
static var vs := 1.0


static func view_scale(w: int, h: int) -> float:
	return minf(1.0, pow(18.0 / float(w + h), 0.4))  # 판 폭 = 720 × ((W+H)/18)^0.6: 맵마다 조금씩 커진다(12×6 720px → 16×9 877px)


static func set_field(w: int, h: int) -> void:
	field_w = w
	field_h = h
	vs = view_scale(w, h)
	UnitView.world_k = 1.0 - (1.0 - vs) * 0.5  # 유닛은 판보다 덜 줄여서, 큰 맵일수록 판이 넓어 보이게


static func to_screen(x: float, y: float) -> Vector2:
	return PIVOT + Vector2((x - y - (field_w - field_h) * 0.5) * TW / 2.0, (x + y - (field_w + field_h) * 0.5) * TH / 2.0) * vs


static func to_field(p: Vector2) -> Vector2:
	var a := (p.x - PIVOT.x) / (TW / 2.0 * vs) + (field_w - field_h) * 0.5
	var b := (p.y - PIVOT.y) / (TH / 2.0 * vs) + (field_w + field_h) * 0.5
	return Vector2((a + b) / 2.0, (b - a) / 2.0)


static func cell_at(p: Vector2) -> Vector2i:
	var f := to_field(p)
	return Vector2i(floori(f.x), floori(f.y))


func reset() -> void:
	_drawn.clear()
	_texts.clear()
	_pending.clear()
	charge = 0.0
	_flashes.clear()
	hitstop = 0.0
	_trauma = 0.0
	for k: String in _views.keys():
		(_views[k] as UnitView).queue_free()
	_views.clear()
	_expired.clear()
	_crowned.clear()
	_links.clear()
	for f in _fxl.get_children():
		f.queue_free()
	_ground.queue_redraw()
	_over.queue_redraw()


# ---------------------------------------------------------------- 구경꾼

func _make_decor() -> void:
	# 무대 밖 통로에 선 구경꾼 악마들. 규칙과는 무관한 분위기 요소다.
	for d: Array in [["bagpiper", -1.2, 6.6, 1.0], ["ember_lamb", -1.5, 0.9, 1.0], ["furball", 6.6, -1.7, -1.0]]:
		if not Art.has(d[0]):
			continue
		var v := UnitView.new()
		_units.add_child(v)
		v.setup(d[0], -1)
		v.facing = d[3]
		v.position = to_screen(d[1], d[2])
		v.set_meta("fx", float(d[1]))
		v.set_meta("fy", float(d[2]))
		_decor.append(v)
	if Art.has("bat"):
		_bat = UnitView.new()
		_units.add_child(_bat)
		_bat.setup("bat", -1)
		_bat.hover_y = 185.0
		_decor.append(_bat)


# ---------------------------------------------------------------- 매 프레임

func _process(delta: float) -> void:
	_follow_field()
	_follow_floor()
	delta = minf(delta, 0.1)
	if _terrain_pulse > 0.0:
		_terrain_pulse = maxf(0.0, _terrain_pulse - delta)
		_ground.queue_redraw()
	if _notice > 0.0:
		_notice = maxf(0.0, _notice - delta)
		if run == null or run.phase != "deploy":
			_notice = 0.0
	_time += delta
	_stop_cool = maxf(0.0, _stop_cool - delta)
	var frozen := hitstop > 0.0
	if frozen:
		hitstop = maxf(0.0, hitstop - delta)
	if charge > 0.0:
		charge = maxf(0.0, charge - delta)
		frozen = false
	_ult_dim = move_toward(_ult_dim, 0.5 if charge > 0.0 else 0.0, delta * (4.0 if charge > 0.0 else 1.8))
	var dt := delta * (0.05 if frozen else clampf(time_scale, 1.0, 2.5))
	if run == null or run.battle == null:
		dt = delta
	if _slow > 0.0:
		_slow = maxf(0.0, _slow - delta)
		dt = delta * 0.22
	if intro > 0.0:
		intro = maxf(0.0, intro - delta)
		if intro <= 0.0:
			_go = 0.7
			shake(0.35)
			_zoom_v += 0.5
	_go = maxf(0.0, _go - delta)
	_desat = maxf(0.0, _desat - delta * 1.4)
	_focus_k = move_toward(_focus_k, 1.0 if _slow > 0.0 else 0.0, delta * (5.0 if _slow > 0.0 else 2.0))
	_anim += dt

	_update_lights(delta)
	_sync_views(dt)
	for v: UnitView in _decor:
		v.tick(dt, _anim, _lpos, _lcol, _ln)
	if _bat != null:
		var a := _time * 0.35
		_bat.position = PIVOT + Vector2(cos(a) * 470.0, sin(a * 1.3) * 36.0 - 20.0)
		_bat.face(-sin(a))

	for i in range(_pending.size() - 1, -1, -1):
		_pending[i]["t"] -= dt
		if _pending[i]["t"] <= 0.0:
			var fn: Callable = _pending[i]["fn"]
			_pending.remove_at(i)
			fn.call()
	for f in _fxl.get_children():
		(f as Fx).tick(dt)
	for f in get_tree().get_nodes_in_group("arena_flames"):
		(f as Fx).tick(delta)
	for i in range(_texts.size() - 1, -1, -1):
		_texts[i]["t"] += dt
		if _texts[i]["t"] >= _texts[i]["life"]:
			_texts.remove_at(i)
	for i in range(_flashes.size() - 1, -1, -1):
		_flashes[i]["t"] += dt
		if _flashes[i]["t"] >= _flashes[i]["life"]:
			_flashes.remove_at(i)
	for arr: Array[Dictionary] in [_zones, _rows, _trails, _rings, _links]:
		for i in range(arr.size() - 1, -1, -1):
			arr[i]["t"] += dt
			if arr[i]["t"] >= float(arr[i].get("life", 0.45)):
				arr.remove_at(i)

	# 화면 흔들림과 확대 반동
	_trauma = maxf(0.0, _trauma - delta * 1.9)
	var sh := _trauma * _trauma
	var shake := Vector2(sin(_time * 71.0) + sin(_time * 113.0 + 1.3), sin(_time * 83.0 + 2.1) + sin(_time * 97.0)) * 4.5 * sh
	# 확대 반동 스프링. 프레임이 느려도 터지지 않게 잘게 나눠 풀고, 범위를 묶는다
	_zoom_v = clampf(_zoom_v, -1.4, 1.4)
	var left := delta
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		_zoom_v += ((1.0 - _zoom) * 160.0 - _zoom_v * 14.0) * h
		_zoom += _zoom_v * h
		left -= h
	_zoom = clampf(_zoom, 0.97, 1.07)
	var title_on := run == null
	_pan = _pan.lerp(Vector2(190, 6) if title_on else Vector2.ZERO, minf(1.0, delta * 3.0))
	_cam = lerpf(_cam, 1.16 if title_on else 1.0, minf(1.0, delta * 3.0))
	var z := _zoom * _cam * (1.0 + 0.14 * _focus_k)
	var piv := PIVOT.lerp(_focus, _focus_k * 0.85)
	_world.scale = Vector2(z, z)
	_world.position = piv * (1.0 - z) + shake + _pan
	_fg.position = (_fg.get_meta("base") as Vector2) + shake * 1.7 + Vector2(_pan.x * 0.25 - 16.0, (z - 1.0) * 60.0)
	_fg.scale = Vector2(0.5, 0.5) * 1.03
	_over.scale = _world.scale
	_over.position = _world.position

	var battle_on := run != null and run.battle != null and run.phase == "battle"
	_frenzy = move_toward(_frenzy, 1.0 if (battle_on and run.battle.frenzy()) else 0.0, delta * 2.0)
	_flash = maxf(0.0, _flash - delta * 5.0)
	_aberration = maxf(0.0, _aberration - delta * 0.05)
	_post_mat.set_shader_parameter("time", _time)
	_post_mat.set_shader_parameter("flash", _flash * 0.35)
	_post_mat.set_shader_parameter("flash_col", _flash_col)
	_post_mat.set_shader_parameter("aberration", _aberration)
	_post_mat.set_shader_parameter("frenzy", _frenzy)
	_post_mat.set_shader_parameter("dim", _ult_dim)
	_post_mat.set_shader_parameter("saturation", 1.0 - 0.75 * _desat)
	_fog_mat.set_shader_parameter("time", _time)
	_update_partners(delta)
	for i in range(_stars.size() - 1, -1, -1):
		var st: Dictionary = _stars[i]
		st["t"] += delta
		st["p"] += (st["v"] as Vector2) * delta
		st["v"] *= 1.0 - minf(1.0, delta * 3.0)
		if st["t"] >= st["life"]:
			_stars.remove_at(i)
	_banner = maxf(0.0, _banner - delta)
	_top.queue_redraw()
	_ground.queue_redraw()
	_over.queue_redraw()


func _update_lights(_delta: float) -> void:
	var xf := _world.get_global_transform()
	var n := 0
	var torches: Array = _meta().get("torches", [])
	for i in torches.size():
		var flick := 0.86 + 0.09 * sin(_time * 9.0 + i * 2.3) + 0.06 * sin(_time * 23.0 + i * 5.1)
		var p := Vector2(float(torches[i][0]), float(torches[i][1]))
		if i < _glows.size():
			_glows[i].scale = Vector2(1.5, 1.5) * flick * vs
			_glows[i].modulate.a = 0.75 * flick
		if n < MAX_LIGHTS - 3:
			var gp := xf * (p + Vector2(0, 60))
			_lpos[n] = Vector3(gp.x, gp.y, 470.0)
			_lcol[n] = TORCH_COL * (0.36 * flick)
			n += 1
	for f in _flashes:
		if n >= MAX_LIGHTS:
			break
		var k: float = 1.0 - f["t"] / f["life"]
		var gp := xf * (f["pos"] as Vector2)
		var c: Color = f["col"]
		_lpos[n] = Vector3(gp.x, gp.y, float(f["r"]))
		_lcol[n] = Vector3(c.r, c.g, c.b) * (k * k * 1.6)
		n += 1
	_ln = n


## 그림 이름: 10층 보스면 하우스 간부 그림(boss1~5), 아니면 유닛 종류 그대로.
static func art_kind(type: String, boss: int) -> String:
	return "boss%d" % boss if boss > 0 else type


## 보스 번호(1~5, 아니면 0). 보스 규칙은 battle.gd 담당 스레드가 Unit.boss로 넣는다. 아직 없으면 0.
const BOSS_NAMES := ["boss.1.name", "boss.2.name", "boss.3.name", "boss.4.name", "boss.5.name"]


static func boss_name(n: int) -> String:
	return Data.t(BOSS_NAMES[clampi(n, 1, 5) - 1])


static func boss_of(u: Object) -> int:
	var b: Variant = u.get("boss")
	return int(b) if b != null else 0


func _view(key: String, kind: String, team: int) -> UnitView:
	if _views.has(key):
		return _views[key]
	var v := UnitView.new()
	_units.add_child(v)
	v.setup(kind, team)
	_views[key] = v
	return v


func _sync_views(dt: float) -> void:
	var want := {}
	var mode := "title"
	if run != null:
		mode = "battle" if run.battle != null else "deploy"
	if mode != _mode:
		if mode == "battle":
			_begin_intro()
		_mode = mode
	if mode == "battle":
		for u in run.battle.units:
			var key := "b%d" % u.id
			want[key] = true
			var fresh := not _views.has(key)
			var v := _view(key, art_kind(u.type, boss_of(u)), u.team)
			if fresh and intro > 0.0 and u.alive:
				# 입장: 진영별로 차례로 소환진에서 솟아난다
				v.visible = false
				var wait := 0.12 + 0.11 * float(u.id % 6) + (0.0 if u.team == 0 else 0.18)
				var vv := v
				var tm := u.team
				var big := boss_of(u) > 0 or u.mid
				if big:
					wait += 0.35
				_later(wait, func() -> void:
					if not is_instance_valid(vv):
						return
					vv.spawn()
					if big:   # 보스 등장: 소환진을 크게, 붉은 빛, 흔들림
						_spawn_fx("summon_enemy", vv.position - Vector2(0, 90), 3.4)
						_light(vv.position - Vector2(0, 60), T.BLOOD_BRIGHT, 0.9, 340.0)
						shake(0.6)
					_spawn_fx("summon_ally" if tm == 0 else "summon_enemy", vv.position - Vector2(0, 62), 2.0)
					_light(vv.position - Vector2(0, 30), T.GOLD_BRIGHT if tm == 0 else T.BLOOD_BRIGHT, 0.3, 200.0))
			if not _drawn.has(u.id):
				_drawn[u.id] = {"pos": Vector2(u.x, u.y), "lag": 1.0, "alive": u.alive}
				if not u.alive:
					v.dead = true
					v.visible = false
			var d: Dictionary = _drawn[u.id]
			if u.alive and not d["alive"]:      # 부활: 진영 끝에 바로 나타난다
				d["pos"] = Vector2(u.x, u.y)
				d["lag"] = 1.0
				v.position = to_screen(u.x, u.y)
				v.spawn()
				_spawn_fx("summon_ally" if u.team == 0 else "summon_enemy", v.position - Vector2(0, 62), 2.0)
				_light(v.position - Vector2(0, 30), T.GOLD_BRIGHT if u.team == 0 else T.BLOOD_BRIGHT, 0.4, 220.0)
			elif not u.alive and d["alive"]:    # 사망
				_on_death(u, v)
			d["alive"] = u.alive
			if u.alive:
				d["pos"] = (d["pos"] as Vector2).lerp(Vector2(u.x, u.y), minf(1.0, dt * 16.0))
				d["lag"] = maxf(float(u.hp) / u.max_hp, move_toward(d["lag"], float(u.hp) / u.max_hp, dt * 0.55))
			v.position = to_screen(d["pos"].x, d["pos"].y)
			v.pact = u.team == 0 and not u.soul
			v.selected = false
			v.set_alpha(1.0)
			if fresh and u.alive:
				v.face(1.0 if u.team == 0 else -1.0)
		_separate(run.battle)
	elif mode == "deploy":
		for i in run.roster.size():
			var u: Dictionary = run.roster[i]
			if u["c"] < 0:
				continue
			var key := "a%d:%s" % [i, u["type"]]
			want[key] = true
			var fresh := not _views.has(key)
			var v := _view(key, u["type"], 0)
			var target := to_screen(u["c"] + 0.5, u["r"] + 0.5)
			if i == drag_idx:
				target = drag_pos + Vector2(0, BODY - 6.0)
				v.set_alpha(0.85)
			else:
				v.set_alpha(1.0)
			if fresh:
				v.position = target
				v.hop()
			else:
				v.position = v.position.lerp(target, minf(1.0, dt * 22.0))
			v.selected = i == selected
			v.pact = not u["soul"]
			v.facing = 1.0
		for i in run.enemies.size():
			var e: Dictionary = run.enemies[i]
			var kind := art_kind(e["type"], int(e.get("boss", 0)))
			var key := "e%d:%s" % [i, kind]
			want[key] = true
			var v := _view(key, kind, 1)
			v.position = to_screen(e["x"], e["y"])
			v.facing = -1.0
			v.set_alpha(0.92)
	else:
		# 타이틀: 유닛들이 무대에 늘어서 있다
		var line := [["boneknight", 7.4, 1.2], ["hobgoblin", 5.3, 2.5], ["deathknight", 9.7, 2.2], ["goblin", 3.1, 4.3], ["archdevil", 7.5, 3.9],
			["skeleton", 4.7, 5.3], ["devil", 6.4, 5.5], ["balrog", 10.3, 4.8]]
		for i in line.size():
			var key := "t%d" % i
			want[key] = true
			var v := _view(key, line[i][0], -1)
			v.position = to_screen(line[i][1], line[i][2])
			v.facing = -1.0
	for key: String in _views.keys():
		if not want.has(key):
			(_views[key] as UnitView).queue_free()
			_views.erase(key)
	_sync_props()
	for key: String in _views:
		(_views[key] as UnitView).tick(dt, _anim, _lpos, _lcol, _ln)


# ---------------------------------------------------------------- 합성 반짝임과 빠밤

## 대기석·전장의 편성 번호 i 유닛이 화면 어디에 있는지(카드 가운데 또는 발 위 몸통).
func roster_screen_pos(i: int) -> Vector2:
	if run == null or i < 0 or i >= run.roster.size():
		return PIVOT
	var u: Dictionary = run.roster[i]
	if u["c"] < 0:
		if bench_rect_fn.is_valid():
			return (bench_rect_fn.call(int(u["r"])) as Rect2).get_center()
		return PIVOT
	var key := "a%d:%s" % [i, u["type"]]
	if _views.has(key):
		var v: UnitView = _views[key]
		return _world.get_global_transform() * (v.position - Vector2(0, v.height * 0.45))
	return _world.get_global_transform() * to_screen(u["c"] + 0.5, u["r"] + 0.5)


## 고르거나 끌고 있는 유닛과 합칠 수 있는 짝을 찾아 반짝이게 한다. 끌어다 대면 더 세게.
func _update_partners(delta: float) -> void:
	_partners.clear()
	for key: String in _views:
		(_views[key] as UnitView).partner = 0.0
	var src := drag_idx if drag_idx >= 0 else selected
	var hot := Vector2(-9999, -9999)
	if run != null and run.phase == "deploy" and src >= 0 and not hold_sparkle:
		for j in run.roster.size():
			if not run.can_merge(src, j):
				continue
			var p := roster_screen_pos(j)
			_partners.append(p)
			var u: Dictionary = run.roster[j]
			var near := false
			if drag_idx >= 0:
				if u["c"] < 0 and bench_rect_fn.is_valid():
					near = (bench_rect_fn.call(int(u["r"])) as Rect2).has_point(drag_pos)
				else:
					near = hover == Vector2i(int(u["c"]), int(u["r"]))
			if near:
				hot = p
			var key := "a%d:%s" % [j, u["type"]]
			if _views.has(key):
				(_views[key] as UnitView).partner = 1.0 if near else 0.55
			# 짝 둘레에 별이 돋는다(끌어다 대면 더 많이)
			if randf() < delta * (26.0 if near else 7.0):
				var r := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * (Vector2(46, 40) if near else Vector2(36, 32))
				_stars.append({"p": p + r, "v": Vector2(0, -randf_range(8.0, 26.0)), "t": 0.0, "life": randf_range(0.35, 0.7),
					"s": randf_range(3.0, 7.0) * (1.3 if near else 1.0), "c": T.GOLD_BRIGHT if randf() < 0.7 else Color(1, 1, 1)})
	if hot.x > -9000 and _hot.distance_to(hot) > 1.0:
		partner_hover.emit()
	_hot = hot


## 합성 완료: 금빛 고리가 터지고 별이 흩어지며 "승급!".
func merge_burst(at: Vector2) -> void:
	burst(at, Data.t("merge.pop"), 46)
	_flash = 0.55
	_flash_col = Color(1.0, 0.9, 0.6)
	shake(0.35)
	_zoom_v += 0.6
	_light(_world.get_global_transform().affine_inverse() * at, T.GOLD_BRIGHT, 0.6, 320.0)


## 화면 맨 위에서 터지는 금빛 별과 글자(합성·요트 족보 완성에 같이 쓴다).
func burst(at: Vector2, text: String, amount: int = 30) -> void:
	for i in amount:
		var a := randf() * TAU
		var sp := randf_range(90.0, 340.0)
		_stars.append({"p": at, "v": Vector2(cos(a), sin(a) * 0.8) * sp, "t": 0.0, "life": randf_range(0.5, 1.0),
			"s": randf_range(4.0, 10.0), "c": T.GOLD_BRIGHT if i % 3 else Color(1, 1, 1)})
	_stars.append({"p": at, "v": Vector2.ZERO, "t": 0.0, "life": 0.55, "s": 0.0, "c": T.GOLD_BRIGHT, "ring": true})
	_banner = 1.1
	_banner_at = at
	_banner_text = text


func _draw_top(ci: CanvasItem) -> void:
	for st in _stars:
		var k: float = st["t"] / st["life"]
		var c: Color = st["c"]
		if st.get("ring", false):
			var rr := 20.0 + 150.0 * ease(k, 0.4)
			ci.draw_set_transform(st["p"], 0.0, Vector2(1.0, 0.62))
			ci.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 48, _a(c, 1.0 - k), 6.0 * (1.0 - k) + 1.0, true)
			ci.draw_set_transform(Vector2.ZERO)
			continue
		# 네 갈래 별: 커졌다가 사라진다(도트처럼 각지게)
		var s := float(st["s"]) * sin(minf(1.0, k * 1.2) * PI)
		if s < 0.6:
			continue
		var p: Vector2 = (st["p"] as Vector2).round()
		var al := 1.0 - k * k
		ci.draw_rect(Rect2(p - Vector2(s, 1), Vector2(s * 2.0, 2)), _a(c, al))
		ci.draw_rect(Rect2(p - Vector2(1, s), Vector2(2, s * 2.0)), _a(c, al))
		ci.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), _a(Color(1, 1, 1), al))
	_draw_boss_bar(ci)
	if _banner > 0.0:
		var k := 1.0 - _banner / 1.1
		var size := int(round(lerpf(70.0, 46.0, ease(minf(1.0, k / 0.2), 0.4))))
		var at := _banner_at + Vector2(0, -60.0 - 26.0 * k)
		_text_center(ci, T.FONT_TITLE, at, _banner_text, size, _a(T.GOLD_BRIGHT, 1.0 - pow(k, 3.0)), 8)


## 보스 층: 점수판 아래에 보스 이름과 긴 체력 막대(쓰러져 부활을 기다리는 동안은 비어 있다).
func _draw_boss_bar(ci: CanvasItem) -> void:
	if run == null or run.battle == null or run.phase != "battle" or intro > 0.0:
		return
	for u in run.battle.units:
		var bn := boss_of(u)
		if bn <= 0 and not u.mid:
			continue
		var r := Rect2(430, 174, 420, 12)
		var k := float(u.hp) / maxf(1.0, u.max_hp) if u.alive else 0.0
		var lag: float = _drawn[u.id]["lag"] if _drawn.has(u.id) and u.alive else 0.0
		var title := boss_name(bn) if bn > 0 else Data.t("unit.%s.name" % u.type)
		if u.enraged and u.alive:
			title += "  " + Data.t("battle.enrage")
		_text_center(ci, T.FONT_TITLE, Vector2(640, 158), title, 18, T.BLOOD_BRIGHT if u.enraged else T.BONE, 5)
		ci.draw_rect(r.grow(3), Color(0.06, 0.04, 0.05, 0.85))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * lag, r.size.y)), _a(T.BONE, 0.55))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * k, r.size.y)), T.BLOOD_BRIGHT)
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * k, 3)), _a(Color(1, 0.75, 0.6), 0.5))
		for i in range(1, 4):
			var x := r.position.x + r.size.x * i / 4.0
			ci.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0.06, 0.04, 0.05, 0.9), 2.0)
		ci.draw_rect(r.grow(3), T.GOLD, false, 1.5)
		return


## 같은 자리에 몰린 유닛을 화면에서만 조금씩 비켜 세운다(누가 누군지 읽히게). 규칙 좌표는 건드리지 않는다.
func _separate(battle: Battle) -> void:
	var list: Array = []
	for u in battle.units:
		var key := "b%d" % u.id
		if u.alive and _views.has(key):
			list.append(key)
	var push := {}
	for i in list.size():
		push[list[i]] = Vector2.ZERO
	for i in list.size():
		var a: UnitView = _views[list[i]]
		for j in range(i + 1, list.size()):
			var b: UnitView = _views[list[j]]
			var d := a.position - b.position
			d.y *= 2.0   # 쿼터뷰라 세로 거리는 두 배로 본다
			var reach := 30.0 + (a.height + b.height) * 0.17
			var l := d.length()
			if l < reach:
				var dir := d / l if l > 0.5 else Vector2(1.0 if i % 2 == 0 else -1.0, 0.3)
				var f := (reach - l) * 0.5
				push[list[i]] += Vector2(dir.x, dir.y * 0.5) * f
				push[list[j]] -= Vector2(dir.x, dir.y * 0.5) * f
	for key: String in list:
		var cur: Vector2 = _sep.get(key, Vector2.ZERO)
		cur = cur.lerp((push[key] as Vector2).limit_length(44.0), 0.15)
		_sep[key] = cur
		(_views[key] as UnitView).position += cur


func _begin_intro() -> void:
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var in_map := (run.floor_no - 1) % per + 1
	_intro_title = Data.t("map.title", {"n": run.map_no() + 1}) + " " + Data.t("hud.floor", {"n": in_map})
	_intro_sub = Data.t("hud.bossFloor") if run.is_boss_floor() else Data.t("info.title")
	var enc := str(run.battle.encounter)
	if enc != "" and not run.is_boss_floor():
		_intro_sub = Data.t("enc.%s.name" % enc.split(",")[0])
	for u in run.battle.units:
		if boss_of(u) > 0:
			_intro_sub = Data.t("boss.intro", {"name": boss_name(boss_of(u))})
		elif u.mid:
			_intro_sub = Data.t("boss.intro", {"name": Data.t("unit.%s.name" % u.type)})
	_intro_len = 1.5 / clampf(time_scale, 1.0, 4.0)
	intro = _intro_len
	_sep.clear()


## 설치물 그림. 유닛과 같은 층에서 발 위치 순으로 그려져, 뒤에 선 유닛은 가리고 위에 선 유닛은 앞에 온다.
func _sync_props() -> void:
	var want := {}
	if run != null:
		var list: Array = run.battle.installs if run.battle != null else run.installs
		var meta := Art._read("props")
		var anchor: Array = meta.get("anchor", [60, 96])
		for i: Dictionary in list:
			if run.battle != null and str(Data.balance()["installs"]["types"].get(i["type"], {}).get("kind", "")) == "block":
				continue  # 돌벽·철창 방벽은 전투에서 구조물 유닛으로 그린다
			var key := "%s:%d:%d" % [i["type"], i["c"], i["r"]]
			want[key] = true
			if not _props.has(key):
				var sp := Sprite2D.new()
				sp.texture = Art.tex("props/" + str(i["type"]))
				sp.centered = false
				sp.scale = Vector2(0.5, 0.5) * vs
				sp.offset = Vector2(-float(anchor[0]) * 2.0, -float(anchor[1]) * 2.0 + 24.0)
				sp.position = to_screen(float(i["c"]) + 0.5, float(i["r"]) + 0.5) - Vector2(0, 12)
				sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				_units.add_child(sp)
				_props[key] = sp
			(_props[key] as Sprite2D).modulate = Color(0.5, 0.46, 0.56, 0.75) if i.get("used", false) else Color.WHITE
	for key: String in _props.keys():
		if not want.has(key):
			(_props[key] as Sprite2D).queue_free()
			_props.erase(key)


# ---------------------------------------------------------------- 전투 이벤트 → 연출

func _spawn_fx(fx_name: String, at: Vector2, px: float = 3.0, rot: float = 0.0, delay: float = 0.0) -> Fx:
	var f: Fx = Fx.make(fx_name, at, px)
	f.rotation = rot
	f.delay = delay
	f.visible = delay <= 0.0
	_fxl.add_child(f)
	return f


func _light(at: Vector2, col: Color, life: float, radius: float) -> void:
	_flashes.append({"pos": at, "col": col, "t": 0.0, "life": life, "r": radius})
	if _flashes.size() > 6:
		_flashes.remove_at(0)


func _later(t: float, fn: Callable) -> void:
	_pending.append({"t": t, "fn": fn})


func _text(at: Vector2, text: String, color: Color, size: int, life: float = 0.7, big: bool = false) -> void:
	_texts.append({"a": at + Vector2(randf_range(-6.0, 6.0), 0), "t": 0.0, "life": life, "text": text, "color": color, "size": size, "big": big,
		"drift": Vector2(randf_range(-14.0, 14.0), -randf_range(26.0, 40.0))})
	if _texts.size() > 60:
		_texts.remove_at(0)


func shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


func _stop(sec: float) -> void:
	if _stop_cool <= 0.0 and time_scale <= 2.0:
		hitstop = sec
		_stop_cool = 0.35


func _unit_screen(u: Battle.Unit) -> Vector2:
	var p: Vector2 = _drawn[u.id]["pos"] if _drawn.has(u.id) else Vector2(u.x, u.y)
	return to_screen(p.x, p.y)


## 전투 이벤트 하나를 화면 연출로 바꾼다(main이 틱마다 넘겨 준다).
func add_event(e: Dictionary, battle: Battle) -> void:
	match e["type"]:
		"hit":
			add_hit(e, battle)
		"trap":
			var u := battle.units[e["id"]]
			var p := _unit_screen(u)
			_spawn_fx("spark_ally", p - Vector2(0, 20), 3.0)
			_text(p - Vector2(0, 50), str(e["dmg"]), T.GOLD_BRIGHT, 20)
			if _views.has("b%d" % u.id):
				(_views["b%d" % u.id] as UnitView).hurt(p + Vector2(0, 30), true)
			shake(0.25)
		"altar":
			var u := battle.units[e["id"]]
			_text(_unit_screen(u) - Vector2(0, 70), Data.t("hud.essence", {"n": "+1"}), T.BLOOD_BRIGHT, 18, 1.1)
		_:
			_effect_event(e, battle)


## 스킬 부가 효과·궁극기의 그림 연출(v.0.18 전투 이벤트). 글과 소리는 main.gd가 붙인다.
func _effect_event(e: Dictionary, battle: Battle) -> void:
	var kind := str(e["type"])
	if kind == "item":  # 소모품을 썼다: 전장 가운데 금빛 글자와 번쩍임
		var it := str(e["id"])
		_text(PIVOT - Vector2(0, 120), Data.t("item.%s.name" % it), T.GOLD_BRIGHT, 26, 1.2, true)
		_light(PIVOT - Vector2(0, 60), T.GOLD_BRIGHT, 0.5, 420.0)
		for k in 10:
			_spawn_fx("spark_ally", PIVOT - Vector2(0, 80) + Vector2(cos(k * 0.63) * 120.0, sin(k * 0.63) * 40.0), 2.0, 0.0, 0.03 * k)
		return
	var u: Battle.Unit = battle.units[int(e["id"])] if e.has("id") else null
	var v: UnitView = _views.get("b%d" % u.id) if u != null else null
	match kind:
		"engine":  # 72악마 엔진 중첩: 머리 위 금빛 ×n(늘 보이는 숫자는 _draw_status)
			if v != null:
				var head := _unit_screen(u) - Vector2(0, v.top() + 18.0)
				_text(head, "×%d" % int(e["n"]), T.GOLD_BRIGHT, 18, 0.7, false)
				_spawn_fx("spark_ally" if u.team == 0 else "spark_enemy", head + Vector2(0, 10), 1.8)
		"roulette":  # 룰렛 마녀: 0 피해 2배 · 1 아군 회복 · 2 적 기절
			if v != null:
				var head := _unit_screen(u) - Vector2(0, v.top() + 22.0)
				var n := int(e["n"])
				var col: Color = [T.BLOOD_BRIGHT, Color(0.5, 0.95, 0.55), Color(0.75, 0.8, 1.0)][clampi(n, 0, 2)]
				_text(head, Data.t("fx.roulette.%d" % clampi(n, 0, 2)), col, 20, 0.9, false)
				_ring(_unit_screen(u) - Vector2(0, 4), col, 2, 46.0 * vs)
				_light(head, col, 0.35, 160.0)
		"dash":   # 돌진: 출발점에서 지금 자리까지 잔상 줄과 먼지
			var a := to_screen(float(e["fx"]), float(e["fy"]))
			var b := _unit_screen(u)
			_trails.append({"a": a, "b": b, "team": u.team, "t": 0.0, "life": 0.35})
			_spawn_fx("poof", a - Vector2(0, 8), 2.2)
			if v != null:
				v.attack(b - a, true, 1.3)
			shake(0.15)
		"knock":  # 밀쳐짐: 크게 휘청, 발밑 먼지
			var p := _unit_screen(u)
			_spawn_fx("poof", p - Vector2(0, 6), 2.6)
			if v != null:
				v.hurt(p + Vector2(-40.0 if u.team == 1 else 40.0, 0), true, 1.8)
		"stun":   # 기절: 머리 위 별은 _draw_status가 u.stun 동안 그린다. 여기서는 번쩍임
			if v != null:
				_spawn_fx("spark_" + ("enemy" if u.team == 0 else "ally"), _unit_screen(u) - Vector2(0, v.top() - 6.0), 2.6)
		"splash", "burn":
			var to: Battle.Unit = battle.units[int(e["to"])]
			var tv: UnitView = _views.get("b%d" % to.id)
			var p := _unit_screen(to) - Vector2(0, 40)
			if kind == "splash":
				var side := "ally" if battle.units[int(e["from"])].team == 0 else "enemy"
				_spawn_fx("spark_" + side, p, 2.6, randf() * TAU, 0.05)
				if tv != null:
					tv.hurt(_unit_screen(battle.units[int(e["from"])]), false)
			else:
				_spawn_fx("flame", p + Vector2(randf_range(-10, 10), 6), 2.0).life = 0.45
				if tv != null:
					tv.tint(Color(1.0, 0.5, 0.2), 0.5)
		"zone":   # 장판: 바닥에 번지는 원(규칙 좌표 반지름)이 sec 동안 남는다
			_zones.append({"p": Vector2(float(e["x"]), float(e["y"])), "r": float(e["r"]), "t": 0.0, "life": float(e["sec"]), "team": int(e["team"])})
			var c := to_screen(float(e["x"]), float(e["y"]))
			_spawn_fx("boom_" + ("ally" if int(e["team"]) == 0 else "enemy"), c - Vector2(0, 20), 3.0)
			_light(c, Color(1.0, 0.45, 0.2), 0.5, 240.0)
		"row":    # 줄 공격: 그 줄을 끝에서 끝까지 훑는 빛
			_rows.append({"y": float(e["y"]), "team": int(e["team"]), "t": 0.0, "life": 0.45})
			shake(0.2)
		"summon":
			if v != null:
				v.spawn()
			var p := _unit_screen(u)
			_spawn_fx("summon_" + ("ally" if u.team == 0 else "enemy"), p - Vector2(0, 52), 1.6)
			_light(p - Vector2(0, 20), T.BONE, 0.25, 140.0)
		"revive":  # 해골이 다시 일어남: 금빛 기둥과 영혼이 내려앉음
			var p := _unit_screen(u)
			if v != null:
				v.spawn()
			_spawn_fx("soul", p - Vector2(0, 70), 3.0)
			_spawn_fx("aura_" + ("ally" if u.team == 0 else "enemy"), p - Vector2(0, 26), 3.0)
			_light(p - Vector2(0, 40), T.GOLD_BRIGHT, 0.6, 260.0)
		"expire":
			_expired[u.id] = true
		"bell":   # 벨이 울림: 종이 흔들리고 금빛 소리 고리가 퍼진다
			var p := _unit_screen(u)
			if v != null:
				v.hurt(p + Vector2(30, 0), false, 1.4)
				v.tint(Color(1.0, 0.85, 0.4), 0.6)
			_ring(p - Vector2(0, 34), Color(1.0, 0.82, 0.4), 3, 110.0)
			_light(p - Vector2(0, 30), T.GOLD_BRIGHT, 0.4, 200.0)
		"closing":  # 마감 벨: 남은 벨이 한꺼번에 울리고 화면 가장자리가 붉게
			for o in battle.units:
				if o.alive and o.structure:
					_ring(_unit_screen(o) - Vector2(0, 34), T.BLOOD_BRIGHT, 2, 90.0)
			_flash = 0.3
			_flash_col = Color(0.6, 0.05, 0.05)
			_desat = maxf(_desat, 0.5)
			shake(0.35)
		"phase":  # 보스 페이즈: 멈칫, 붉은 섬광, 큰 고리, 보스가 부풀었다 돌아온다
			var p := _unit_screen(u)
			_stop(0.12)
			_slow = maxf(_slow, 0.35)
			_focus = p - Vector2(0, 80)
			_flash = 0.45
			_flash_col = Color(0.7, 0.08, 0.06)
			_aberration = 0.01
			_zoom_v += 0.8
			shake(0.8)
			_ring(p - Vector2(0, 50), T.BLOOD_BRIGHT, 4, 220.0)
			_spawn_fx("summon_enemy", p - Vector2(0, 100), 4.0)
			_light(p - Vector2(0, 80), T.BLOOD_BRIGHT, 1.0, 420.0)
			if v != null:
				v.tint(Color(1.0, 0.3, 0.2), 0.9)
				v.hop()
		"heal":   # 불씨 나눔: 시전자는 제 몸을 태우고(불씨), 받는 쪽엔 초록 빛줄과 영혼 불빛
			var p := _unit_screen(u)
			_spawn_fx("ember", p - Vector2(0, 40), 2.2)
			if v != null:
				v.tint(Color(1.0, 0.55, 0.25), 0.5)
			var green := Color(0.6, 1.0, 0.55)
			for i in (e["to"] as Array).size():
				var to: Battle.Unit = battle.units[int(e["to"][i])]
				var q := _unit_screen(to)
				_links.append({"a": p - Vector2(0, 40), "b": q - Vector2(0, 40), "col": green, "t": -0.05 * i, "life": 0.45})
				_spawn_fx("soul", q - Vector2(0, 56), 2.0, 0.0, 0.06 * i)
				_light(q - Vector2(0, 30), green, 0.4, 110.0)
				var tv: UnitView = _views.get("b%d" % to.id)
				if tv != null:
					tv.tint(Color(0.75, 1.0, 0.65), 0.6)
		"buff":   # 북소리·지휘: 금빛 고리, 받는 쪽 반짝. 왕관 몰아주기면 한 명에게 굵은 빛줄과 왕관
			var p := _unit_screen(u)
			var crown := bool(e.get("crown", false))
			_ring(p - Vector2(0, 30), T.GOLD_BRIGHT, 1 if crown else 2, 46.0 if crown else 90.0)
			if v != null:
				v.hop()
			for i in (e["to"] as Array).size():
				var to: Battle.Unit = battle.units[int(e["to"][i])]
				var q := _unit_screen(to)
				if crown:
					_crowned[to.id] = true
					_links.append({"a": p - Vector2(0, 50), "b": q - Vector2(0, 60), "col": T.GOLD_BRIGHT, "t": 0.0, "life": 0.6, "w": 6.0})
					_spawn_fx("aura_ally" if to.team == 0 else "aura_enemy", q - Vector2(0, 26), 3.2)
					_light(q - Vector2(0, 50), T.GOLD_BRIGHT, 0.6, 220.0)
				elif to.id != u.id:
					_spawn_fx("coin", q - Vector2(0, 70), 1.6, 0.0, 0.04 * i)
				var tv: UnitView = _views.get("b%d" % to.id)
				if tv != null:
					tv.tint(Color(1.0, 0.85, 0.45), 0.7 if crown else 0.4)
		"taunt":  # 도발: 붉은 고리가 퍼지고, 걸린 적마다 붉은 줄이 시전자를 가리킨다
			var p := _unit_screen(u)
			_ring(p - Vector2(0, 30), T.BLOOD_BRIGHT, 3, 150.0)
			_light(p - Vector2(0, 40), T.BLOOD_BRIGHT, 0.4, 200.0)
			if v != null:
				v.hop()
				v.tint(Color(1.0, 0.35, 0.25), 0.6)
			for o in battle.units:
				if o.alive and o.taunt_by == u.id and o.taunt_t > 0.0:
					_links.append({"a": _unit_screen(o) - Vector2(0, 50), "b": p - Vector2(0, 50), "col": T.BLOOD_BRIGHT, "t": 0.0, "life": 0.5})
			shake(0.12)
		"root":   # 속박: 발밑 먼지와 묶인 표시(_draw_status가 rooted 동안 그물 고리를 그림)
			var p := _unit_screen(u)
			_spawn_fx("poof", p - Vector2(0, 6), 2.0)
			if v != null:
				v.hurt(p + Vector2(-20.0 if u.team == 1 else 20.0, 0), false, 0.6)
		"blast":  # 죽을 때 폭발: 반경(규칙 좌표)만큼 불 고리, 불꽃, 큰 빛
			var c := to_screen(float(e["x"]), float(e["y"]))
			var rr := float(e.get("r", 1.0)) * TW * 0.7 * vs
			_ring(c - Vector2(0, 8), Color(1.0, 0.55, 0.2), 2, rr)
			_spawn_fx("boom_" + ("ally" if u.team == 0 else "enemy"), c - Vector2(0, 30), 3.6)
			for i in 5:
				var ang := TAU * i / 5.0
				_spawn_fx("flame", c + Vector2(cos(ang) * rr * 0.5, sin(ang) * rr * 0.28 - 8.0), 2.0, 0.0, 0.03 * i).life = 0.5
			_light(c - Vector2(0, 20), Color(1.0, 0.5, 0.2), 0.6, rr * 2.4)
			_flash = maxf(_flash, 0.15)
			_flash_col = Color(1.0, 0.5, 0.2)
			shake(0.3)
		"dodge":  # 예고 칸 피하기: 지금 자리에 잔상 먼지, 가려는 칸까지 옅은 줄
			var p := _unit_screen(u)
			_spawn_fx("poof", p - Vector2(0, 6), 1.8)
			_trails.append({"a": p, "b": to_screen(u.dodge_to.x, u.dodge_to.y), "team": u.team, "t": 0.0, "life": 0.3})
		"repay":  # 안드로말리우스 되갚기: 당한 아군 → 건 적으로 금빛 줄, 적 발밑 고리와 번쩍임
			var from: Battle.Unit = battle.units[int(e["from"])]
			var p := _unit_screen(u)
			_links.append({"a": _unit_screen(from) - Vector2(0, 50), "b": p - Vector2(0, 50), "col": T.GOLD_BRIGHT, "t": 0.0, "life": 0.55, "w": 5.0})
			_ring(p - Vector2(0, 4), T.GOLD_BRIGHT, 2, 52.0 * vs)
			_light(p - Vector2(0, 40), T.GOLD_BRIGHT, 0.4, 160.0)
			if v != null:
				_spawn_fx("spark_ally", p - Vector2(0, v.top() - 6.0), 2.6)
				v.hurt(p + Vector2(-30.0 if u.team == 1 else 30.0, 0), true, 1.2)
		"ult":
			_ult_fx(u, str(e["kind"]), battle)
			if e.has("to"):  # 뱀의 심판: 시전자에서 대상까지 굵은 줄, 대상 발밑 겹고리
				var tu: Battle.Unit = battle.units[int(e["to"])]
				var q := _unit_screen(tu)
				_links.append({"a": _unit_screen(u) - Vector2(0, 60), "b": q - Vector2(0, 40), "col": Color(0.45, 0.85, 0.5), "t": 0.0, "life": 0.9, "w": 9.0})
				_ring(q - Vector2(0, 4), Color(0.45, 0.85, 0.5), 3, 70.0 * vs)
				_spawn_fx("poof", q - Vector2(0, 6), 3.0)
		"slam":   # 보스 내려찍기·줄 쓸기: 예고 칸마다 폭발, 크게 흔들림
			var cs: Array = e["cells"]
			for i in cs.size():
				var cp := to_screen(float(cs[i][0]) + 0.5, float(cs[i][1]) + 0.5)
				_spawn_fx("boom_" + ("ally" if u.team == 0 else "enemy"), cp - Vector2(0, 24), 3.2, 0.0, 0.025 * i)
			if not cs.is_empty():
				var mid_c: Array = cs[cs.size() / 2]
				_light(to_screen(float(mid_c[0]) + 0.5, float(mid_c[1]) + 0.5), Color(1.0, 0.4, 0.2), 0.6, 320.0)
			if v != null:
				v.attack(Vector2(-60.0, 0.0), true, 2.0)
			_flash = maxf(_flash, 0.25)
			_flash_col = Color(0.8, 0.2, 0.1)
			shake(0.6)
		"enrage":  # 격노: 붉은 섬광, 붉은 기운이 계속 감돈다
			var p := _unit_screen(u)
			_ring(p - Vector2(0, 50), T.BLOOD_BRIGHT, 3, 200.0)
			_spawn_fx("aura_enemy", p - Vector2(0, 30), 4.0)
			_light(p - Vector2(0, 60), T.BLOOD_BRIGHT, 0.8, 360.0)
			_flash = 0.3
			_flash_col = Color(0.7, 0.05, 0.05)
			if v != null:
				v.tint(Color(1.0, 0.25, 0.2), 1.2)
				v.hop()
			shake(0.5)
		"soul":   # 영혼 자루: 처치마다 영혼이 처치한 아군에게 빨려 든다
			if v != null:
				_spawn_fx("soul", _unit_screen(u) - Vector2(0, v.top() * 0.6), 2.0)
		"chain":  # 고리 사슬: 맞은 적에서 옆 적으로 번개 줄
			var a: Battle.Unit = battle.units[int(e["from"])]
			var b: Battle.Unit = battle.units[int(e["to"])]
			_links.append({"a": _unit_screen(a) - Vector2(0, 40), "b": _unit_screen(b) - Vector2(0, 40), "col": Color(0.75, 0.85, 1.0), "t": 0.0, "life": 0.3})
			_spawn_fx("spark_ally", _unit_screen(b) - Vector2(0, 40), 1.8)


## 퍼지는 고리 n겹(소리·충격파). 지름은 r까지.
func _ring(at: Vector2, col: Color, n: int, r: float) -> void:
	for i in n:
		_rings.append({"p": at, "col": col, "r": r, "t": -0.09 * i, "life": 0.55})


## 72악마 궁극기(v.0.25): 모으기 → 터짐 두 박자.
## 모으기 = 화면이 어두워지고 시전자에게 불티가 빨려 든다. 이 동안 charge가 전투 틱과 그 틱의 피해 이벤트를 붙잡는다(main).
## 터짐 = 번쩍임·흔들림·바닥 충격파와 종류별 연출. 평타보다 확실히 커야 한다(평타는 작고 짧게).
func _ult_fx(u: Battle.Unit, kind: String, battle: Battle) -> void:
	var side := "ally" if u.team == 0 else "enemy"
	var col := T.GOLD_BRIGHT if u.team == 0 else T.BLOOD_BRIGHT
	var p := _unit_screen(u)
	var big := u.named or u.mid or boss_of(u) > 0  # 72악마·보스는 화면을 크게, 중급·상급 필살기는 조금 작게
	var hold := 0.34 if big else 0.24   # 연출 시간(배속이 붙은 dt 기준)
	charge = hold / clampf(time_scale, 1.0, 2.5)
	_spawn_fx("aura_" + side, p - Vector2(0, 30), 4.5)
	var g := _spawn_fx("ult_gather_" + side, p - Vector2(0, 60), 4.0 if big else 3.0)
	g.glow_k = 1.4 if big else 1.0
	_light(p - Vector2(0, 60), col, hold + 0.1, 140.0)
	_zoom_v += 0.25
	_focus = p - Vector2(0, 60)
	_later(hold, _ult_burst.bind(u, kind, battle, p, big, side, col))


func _ult_burst(u: Battle.Unit, kind: String, battle: Battle, p: Vector2, big: bool, side: String, col: Color) -> void:
	_spawn_fx("summon_" + side, p - Vector2(0, 90), 3.0)
	var sh := _spawn_fx("shock_" + side, p - Vector2(0, 4), 4.0 * vs if big else 3.0 * vs)
	sh.glow_k = 1.2 if big else 0.8
	_light(p - Vector2(0, 60), col, 0.9 if big else 0.6, 460.0 if big else 280.0)
	_flash = 0.7 if big else 0.4
	_flash_col = Color(1.0, 0.95, 0.85).lerp(col, 0.35)
	_zoom_v += 0.8 if big else 0.4
	_aberration = 0.009 if big else 0.004
	if big:
		_stop(0.08)
	shake(0.6 if big else 0.35)
	var friends: Array = []
	var foes: Array = []
	for o in battle.units:
		if o.alive:
			(friends if o.team == u.team else foes).append(o)
	match kind:
		"heal":
			for i in friends.size():
				var a: Battle.Unit = friends[i]
				_spawn_fx("soul", _unit_screen(a) - Vector2(0, 60), 2.4, 0.0, 0.05 * i)
				_light(_unit_screen(a) - Vector2(0, 30), Color(0.7, 1.0, 0.6), 0.5, 120.0)
				if _views.has("b%d" % a.id):
					(_views["b%d" % a.id] as UnitView).tint(Color(0.75, 1.0, 0.65), 0.7)
		"shield":
			for a: Battle.Unit in friends:
				_spawn_fx("aura_" + side, _unit_screen(a) - Vector2(0, 20), 2.6)
		"blast":
			for i in foes.size():
				var o: Battle.Unit = foes[i]
				var crowd := 1.0 if foes.size() <= 2 else 0.8   # 여럿이 맞으면 터짐끼리 덮지 않게 조금 작게
				var bb := _spawn_fx("ult_burst_" + side, _unit_screen(o) - Vector2(0, 40), (2.8 if big else 2.3) * crowd * vs, 0.0, 0.03 + 0.07 * i)
				bb.glow_k = 1.3 if big else 1.0
				_spawn_fx("shock_" + side, _unit_screen(o) - Vector2(0, 4), 2.6 * vs, 0.0, 0.03 + 0.05 * i)
		"lance", "volley":
			for i in foes.size():
				var o: Battle.Unit = foes[i]
				var m1 := p - Vector2(0, 60)
				var d := (_unit_screen(o) - Vector2(0, 40)) - m1
				var fly := clampf(d.length() / 900.0, 0.08, 0.25)
				var b := _spawn_fx(("spear_" if kind == "lance" else "bolt_") + side, m1, 3.0, d.angle(), 0.04 * i)
				b.life = fly
				b.vel = d / fly
		"decree":
			for o: Battle.Unit in foes:
				_spawn_fx("spark_" + side, _unit_screen(o) - Vector2(0, 70), 3.4)
			for a: Battle.Unit in friends:
				_spawn_fx("aura_" + side, _unit_screen(a) - Vector2(0, 20), 2.4)
		"quake":  # 땅울림: 발밑에서 충격파 고리 세 겹, 둘레 적에 먼지
			_ring(p - Vector2(0, 6), Color(1.0, 0.7, 0.35), 3, 150.0 * vs)
			_spawn_fx("ult_burst_" + side, p - Vector2(0, 20), 3.8)
			for o: Battle.Unit in foes:
				if Vector2(o.x - u.x, o.y - u.y).length() <= 2.2:
					_spawn_fx("poof", _unit_screen(o) - Vector2(0, 8), 2.4)
			if _views.has("b%d" % u.id):
				(_views["b%d" % u.id] as UnitView).hop()
			shake(0.7)
		"frenzy":  # 광란: 붉은 기운을 두르고 몸을 떤다
			_spawn_fx("aura_" + side, p - Vector2(0, 26), 3.6)
			_ring(p - Vector2(0, 40), T.BLOOD_BRIGHT, 2, 90.0)
			if _views.has("b%d" % u.id):
				(_views["b%d" % u.id] as UnitView).tint(Color(1.0, 0.35, 0.3), 1.5)


func add_hit(e: Dictionary, battle: Battle) -> void:
	var from := battle.units[e["from"]]
	var to := battle.units[e["to"]]
	if not _views.has("b%d" % from.id) or not _views.has("b%d" % to.id):
		return
	var fv: UnitView = _views["b%d" % from.id]
	var tv: UnitView = _views["b%d" % to.id]
	var p1 := _unit_screen(from)
	var p2 := _unit_screen(to)
	var m1 := p1 - Vector2(0, fv.height * 0.5)
	var m2 := p2 - Vector2(0, tv.height * 0.45)
	var role: String = Data.balance()["units"][from.type]["role"]
	var skill: bool = e["skill"]
	var side := "ally" if from.team == 0 else "enemy"
	var col := T.GOLD_BRIGHT if from.team == 0 else T.BLOOD_BRIGHT
	var dir := m2 - m1
	fv.attack(p2 - p1, role == "melee", 1.7 if skill else 1.0)
	var wait := 0.12
	if role == "melee":
		# 뻗은 끝(공격 동작 45%)에 맞춘다: 베기 궤적 두 겹(큰 것 + 반대 방향 작은 것)
		wait = 0.17
		var s := _spawn_fx("slash_" + side, m2 - dir.normalized() * 8.0, 5.0 if skill else 3.6, dir.angle(), 0.15)
		s.flip_v = dir.x < 0.0
		if skill:  # 평타는 베기 한 줄만(v.0.25 정돈), 스킬만 반대 방향 두 번째 베기
			var s2 := _spawn_fx("slash_" + side, m2 + Vector2(0, -6), 3.6, dir.angle() + 0.9, 0.2)
			s2.flip_v = dir.x >= 0.0
	elif role == "mid":
		var t := _spawn_fx("thrust_" + side, (m1 + m2) / 2.0, 3.0, dir.angle(), 0.08)
		t.scale = Vector2(maxf(1.5, dir.length() / 58.0), 4.0 if skill else 3.0)
	else:
		var fly := clampf(dir.length() / 760.0, 0.1, 0.32)
		var proj := "spear_" if str(Art.info(from.type).get("proj", "")) == "spear" else "bolt_"
		var b := _spawn_fx(proj + side, m1, (3.0 if skill else 2.0) if proj == "spear_" else (4.0 if skill else 3.0), dir.angle(), 0.1)
		b.life = fly
		b.vel = dir / fly
		b.offset = Vector2(-8, 0)
		wait = 0.1 + fly
	if skill:
		_spawn_fx("aura_" + side, p1 - Vector2(0, 30), 3.0)
		_text(m1 - Vector2(0, fv.height * 0.62), Data.t("unit.%s.skill" % from.type), col, 17, 0.9, true)
	var dmg: int = e["dmg"]
	var to_team := to.team
	var melee := role == "melee"
	_later(wait, func() -> void:
		if not is_instance_valid(tv):
			return
		tv.hurt(p1, skill, 1.6 if melee else 1.0)
		_spawn_fx(("boom_" if skill else "spark_") + side, m2, (3.6 if melee else 3.0) if skill else 2.4, randf() * TAU)
		if melee and not skill:  # 발밑 먼지는 뺐다(v.0.25 정돈): 평타는 베기 + 작은 별 하나
			_stop(0.035)
			shake(0.18)
			_light(m2, Color(1.0, 0.95, 0.85), 0.1, 120.0)
		_light(m2, col, 0.22 if skill else 0.12, 260.0 if skill else 150.0)
		_text(m2 - Vector2(0, tv.height * 0.45), str(dmg), T.BLOOD_BRIGHT if to_team == 0 else T.BONE, 26 if skill else 17, 0.75, skill)
		if skill:
			shake(0.42)
			_zoom_v += 0.55
			_aberration = 0.006
			_stop(0.05)
		elif not melee:
			shake(0.1))


func _on_death(u: Battle.Unit, v: UnitView) -> void:
	v.die(u.gone)
	var p := v.position
	_spawn_fx("poof", p - Vector2(0, v.height * 0.4), 3.0, 0.0, 0.12)
	_spawn_fx("soul", p - Vector2(0, v.height * 0.7), 3.0, 0.0, 0.2)
	_light(p - Vector2(0, 30), Color(0.7, 0.45, 1.0) if not u.gone else T.BLOOD_BRIGHT, 0.35, 240.0)
	shake(0.55 if u.gone else 0.32)
	_aberration = maxf(_aberration, 0.004)
	_stop(0.07)
	_focus = p - Vector2(0, v.height * 0.4)
	if u.gone:
		# 결사 영구 사망: 깨지는 조각, 붉은 섬광, 화면 색이 잠깐 빠진다
		_text(p - Vector2(0, v.height + 16.0), Data.t("battle.gone"), T.BLOOD_BRIGHT, 24, 1.8, true)
		_spawn_fx("shards", p - Vector2(0, v.height * 0.45), 3.0)
		_light(p - Vector2(0, 30), T.BLOOD_BRIGHT, 0.6, 340.0)
		_desat = 1.0
		_flash = 0.5
		_flash_col = Color(0.55, 0.04, 0.04)
		_slow = maxf(_slow, 0.35)
	elif _expired.has(u.id):
		_expired.erase(u.id)
	elif u.team == 1 and boss_of(u) > 0:
		# 보스가 쓰러짐: 덩어리가 깨져 흩어지고 금빛 섬광
		_text(p - Vector2(0, v.height + 10.0), Data.t("battle.killPop"), T.GOLD_BRIGHT, 30, 1.2, true)
		_spawn_fx("shards", p - Vector2(0, v.height * 0.45), 4.2)
		_light(p - Vector2(0, 40), T.GOLD_BRIGHT, 0.7, 380.0)
		shake(0.75)
		_flash = 0.35
		_flash_col = Color(1.0, 0.8, 0.45)
		_slow = maxf(_slow, 0.3)
	elif u.team == 1:
		_text(p - Vector2(0, v.height + 10.0), Data.t("battle.killPop"), T.GOLD_BRIGHT, 20, 0.8, true)


## 판이 끝났을 때의 한 방(전멸 승리는 크게).
func finale(kind: String) -> void:
	_slow = (0.9 if kind == "wipe" else 0.55) / clampf(time_scale, 1.0, 4.0)
	if kind == "wipe":
		_flash = 1.0
		_flash_col = Color(1.0, 0.92, 0.7)
		shake(0.8)
		_zoom_v += 1.2
	elif kind == "win":
		_flash = 0.5
		_flash_col = Color(1.0, 0.92, 0.7)
	else:
		_flash = 0.7
		_flash_col = Color(0.5, 0.05, 0.05)
		shake(0.5)


func _a(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * alpha)


# ---------------------------------------------------------------- 바닥 표시

func _tile(c: float, r: float, m: float = 0.0) -> PackedVector2Array:
	return [to_screen(c + m, r + m), to_screen(c + 1 - m, r + m), to_screen(c + 1 - m, r + 1 - m), to_screen(c + m, r + 1 - m)]


func _ellipse(ci: CanvasItem, at: Vector2, radius: float, color: Color, width: float, fill: bool = false) -> void:
	ci.draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
	if fill:
		ci.draw_circle(Vector2.ZERO, radius, color)
	else:
		ci.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, color, width, true)
	ci.draw_set_transform(Vector2.ZERO)


## 지형 칸 그림(tools/make_terrain.py). 캔버스 160×200의 마름모 위 꼭짓점 (80,120)을 칸의 (c, r)에 맞춘다.
## 판 중 상태: 무너진 칸은 구멍, 무너지기까지 남은 초, 떠오른 부유칸은 들려서 빛남, 바람 부는 환풍구는 바람 줄, 회전 판은 원판이 돈다.
func _draw_terrain(ci: CanvasItem) -> void:
	if run.terrain.is_empty() or not (run.phase in ["deploy", "battle"]):
		return
	var live: Object = run.battle.terrain if run.phase == "battle" and run.battle != null else null
	var tc: Dictionary = Data.balance()["terrain"]
	var sc := 0.5 * vs
	var raised := false
	if live != null:
		raised = live.float_left() > float(tc["float"]["everySec"]) - float(tc["float"]["upSec"])
	var dials := {}
	var list: Array = run.terrain.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["c"]) + int(a["r"]) < int(b["c"]) + int(b["r"]))
	for e: Dictionary in list:
		var v := Vector2i(int(e["c"]), int(e["r"]))
		var kind := str(e["k"])
		var top := to_screen(v.x, v.y)
		var name := kind
		var lift := 0.0
		if kind == "crumble" and live != null and live.fallen.has(v):
			name = "crumble_hole"
		if kind == "float" and raised:
			lift = (10.0 + 3.0 * sin(_time * 6.0)) * vs
		var tex := Art.tex("terrain/" + name)
		if tex == null:
			continue
		var at := top - Vector2(80, 120) * sc - Vector2(0, lift)
		var mod := Color.WHITE
		if kind == "float" and raised:
			mod = Color(1.25, 1.35, 1.45)
		if _terrain_pulse > 0.0:  # 층 시작: 지형 칸이 몇 번 밝게 숨쉰다
			var k := minf(1.0, _terrain_pulse) * (0.5 + 0.5 * sin(_time * 9.0))
			mod = mod * Color(1.0 + 0.7 * k, 1.0 + 0.6 * k, 1.0 + 0.4 * k)
		ci.draw_texture_rect(tex, Rect2(at, Vector2(160, 200) * sc), false, mod)
		var mid := to_screen(v.x + 0.5, v.y + 0.5)
		if kind == "crumble" and name == "crumble":
			var left: float = live.crumble_left(v) if live != null else float(e.get("sec", 0))
			if left >= 0.0:
				_tile_text(ci, mid, str(ceili(left)), Color(1.0, 0.85, 0.6) if left < 4.0 else T.BONE)
		elif kind == "vent":
			var dir := Vector2(float(e.get("dx", 0)), float(e.get("dy", 0)))
			var blowing: bool = live != null and float(live.get("_blow")) > 0.0
			var d := to_screen(v.x + 0.5 + dir.x, v.y + 0.5 + dir.y) - mid
			var n := 3 if blowing else 1
			for k in n:
				var ph := fmod(_time * (2.2 if blowing else 0.6) + k / float(n), 1.0)
				var a := mid + d * (ph - 0.5) * 0.9 + Vector2(0, -6.0 - 5.0 * k) * vs
				ci.draw_line(a, a + d * 0.28, Color(0.85, 0.95, 1.0, (0.75 if blowing else 0.35) * (1.0 - ph)), 2.0 * vs, true)
				ci.draw_line(a + d * 0.28, a + d * 0.28 - d.rotated(0.5) * 0.1, Color(0.85, 0.95, 1.0, (0.75 if blowing else 0.35) * (1.0 - ph)), 2.0 * vs, true)
		elif kind == "elevator" and e.has("to"):
			var to: Array = e["to"]
			var b := to_screen(float(to[0]) + 0.5, float(to[1]) + 0.5)
			var k := fmod(_time * 0.5, 1.0)
			ci.draw_line(mid, b, Color(0.79, 0.64, 0.94, 0.12), 2.0, true)
			ci.draw_circle(mid.lerp(b, k), 3.0 * vs, Color(0.79, 0.64, 0.94, 0.5 * (1.0 - k)))
		elif kind == "scale":
			_tile_text(ci, mid + Vector2(0, -4) * vs, "I" if int(e.get("side", 0)) == 0 else "II", Color(0.35, 0.24, 0.1, 0.9))
		elif kind == "rotor" and e.has("cc"):
			dials[Vector2i(int(e["cc"]), int(e["cr"]))] = true
	for cv: Vector2i in dials:
		var c := to_screen(cv.x + 0.5, cv.y + 0.5)
		var ang := 0.0
		if live != null:
			var every := float(tc["rotor"]["everySec"])
			var el := float(live.get("_elapsed"))
			var turns := floorf(el / every)
			var since := el - turns * every
			ang = turns * PI * 0.5 - (PI * 0.5 * (1.0 - ease(since / 0.45, 0.4)) if since < 0.45 and turns > 0 else 0.0)
		var dial := Art.tex("terrain/rotor_dial")
		ci.draw_set_transform_matrix(Transform2D(ang, Vector2(sc, sc), 0.0, Vector2.ZERO).scaled(Vector2(1.0, 0.5)).translated(c))
		ci.draw_texture_rect(dial, Rect2(Vector2(-240, -240), Vector2(480, 480)), false, Color(1, 1, 1, 0.9))
		ci.draw_set_transform(Vector2.ZERO)


func _tile_text(ci: CanvasItem, at: Vector2, txt: String, col: Color) -> void:
	var font := T.FONT_TITLE
	var fs := int(15 * vs) + 2
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string_outline(font, at + Vector2(-w * 0.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.05, 0.03, 0.03, 0.8))
	ci.draw_string(font, at + Vector2(-w * 0.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 어둠 칸: 유닛 위에 옅은 검보라 안개를 덧그린다(은신이 읽히게).
func _draw_dark(ci: CanvasItem) -> void:
	if run == null or run.terrain.is_empty() or not (run.phase in ["deploy", "battle"]):
		return
	for e: Dictionary in run.terrain:
		if str(e["k"]) != "dark":
			continue
		var mid := to_screen(float(e["c"]) + 0.5, float(e["r"]) + 0.5)
		for k in 3:
			var o := Vector2(sin(_time * 0.7 + k * 2.1 + float(e["c"])) * 10.0, -18.0 - k * 14.0) * vs
			ci.draw_set_transform(mid + o, 0.0, Vector2(1.0, 0.5))
			ci.draw_circle(Vector2.ZERO, (34.0 - k * 6.0) * vs, Color(0.05, 0.03, 0.08, 0.28))
		ci.draw_set_transform(Vector2.ZERO)


func _draw_ground(ci: CanvasItem) -> void:
	var b: Dictionary = Data.balance()["battle"]
	var w := field_w
	var h := field_h
	var cols := run.deploy_cols() if run != null else int(Data.balance()["battle"]["deployCols"])
	# 아치 속 구경꾼의 눈: 가끔 깜빡인다
	for e: Array in _meta().get("eyes", []):
		var seed_v: float = float(e[0]) * 0.37 + float(e[1]) * 0.11
		var open := 0.0 if fmod(_time * 0.31 + seed_v, 1.0) > 0.94 else 1.0
		var p := Vector2(float(e[0]), float(e[1]))
		var glow := (0.55 + 0.25 * sin(_time * 1.3 + seed_v * 5.0)) * open
		var s := float(e[2]) * 0.55
		ci.draw_circle(p - Vector2(s * 1.6, 0), s, Color(1.0, 0.7, 0.25, glow))
		ci.draw_circle(p + Vector2(s * 1.6, 0), s, Color(1.0, 0.7, 0.25, glow))
	if run == null:
		return
	_draw_terrain(ci)
	var deploy_on := run.phase == "deploy"
	if deploy_on:
		var pulse := 0.5 + 0.5 * sin(_time * 2.4)
		for c in cols:
			for r in h:
				var lit := (selected >= 0 or sel_inst >= 0 or drag_idx >= 0) and hover == Vector2i(c, r)
				ci.draw_colored_polygon(_tile(c, r, 0.04), _a(T.GOLD_BRIGHT, 0.46 if lit else 0.07 + 0.04 * pulse))
		var edge: PackedVector2Array = [to_screen(0, 0), to_screen(cols, 0), to_screen(cols, h), to_screen(0, h), to_screen(0, 0)]
		ci.draw_polyline(edge, _a(T.GOLD_BRIGHT, 0.55 + 0.3 * pulse), 2.0, true)
		for c in range(w - cols, w):
			for r in h:
				ci.draw_colored_polygon(_tile(c, r, 0.04), _a(T.BLOOD_BRIGHT, 0.07))
		var edge2: PackedVector2Array = [to_screen(w - cols, 0), to_screen(w, 0), to_screen(w, h), to_screen(w - cols, h), to_screen(w - cols, 0)]
		ci.draw_polyline(edge2, _a(T.BLOOD_BRIGHT, 0.4), 1.5, true)
	_draw_installs(ci)
	# 발밑 고리: 편은 색으로(아군 금색, 적 붉은색), 결사는 굵은 붉은 테, 고른 유닛은 밝게 뛴다
	for key: String in _views:
		var v: UnitView = _views[key]
		if v.dead or v.team < 0:
			continue
		var rad := 13.0 + v.height * 0.16
		_ellipse(ci, v.position, rad, _a(T.GOLD_BRIGHT if v.team == 0 else T.BLOOD_BRIGHT, 0.5), 1.6)
		if v.pact:
			_ellipse(ci, v.position, rad + 3.5, T.BLOOD_BRIGHT, 2.6)
		if v.selected:
			_ellipse(ci, v.position, rad + 7.0 + 2.0 * sin(_time * 6.0), T.GOLD_BRIGHT, 2.5)
	if run.battle != null:
		for u in run.battle.units:
			if u.alive or not _drawn.has(u.id):
				continue
			if not u.gone and not is_finite(u.respawn):  # 퍼즐식: 쓰러지면 부활하지 않는다(respawn = INF) → 부활 고리·초를 그리지 않는다
				continue
			if u.gone:
				var m := to_screen(_drawn[u.id]["pos"].x, _drawn[u.id]["pos"].y)
				ci.draw_line(m + Vector2(-10, -5), m + Vector2(10, 5), _a(T.BLOOD_BRIGHT, 0.8), 3.0, true)
				ci.draw_line(m + Vector2(10, -5), m + Vector2(-10, 5), _a(T.BLOOD_BRIGHT, 0.8), 3.0, true)
			else:
				# 부활할 자리: 남은 시간만큼 고리가 차오른다
				var foot := to_screen(Battle.respawn_x(u.team, field_w), u.home_y)
				var color := T.GOLD_BRIGHT if u.team == 0 else T.BLOOD_BRIGHT
				_ellipse(ci, foot, 20.0, _a(color, 0.25), 1.5)
				ci.draw_set_transform(foot, 0.0, Vector2(1.0, 0.5))
				var total := maxf(1.0, float(b["respawnSec"]) + u.deaths * float(b["enemyRespawnAddSec"]) * (1.0 if u.team == 1 else 0.0))
				ci.draw_arc(Vector2.ZERO, 20.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(1.0 - u.respawn / total, 0.0, 1.0), 32, _a(color, 0.9), 2.5, true)
				ci.draw_set_transform(Vector2.ZERO)

	_draw_zones(ci)
	_draw_named(ci)


## 상태 표시: 기절(머리 위 도는 별), 방패(몸을 두른 반투명 테), 가속(옆으로 흐르는 선). 돌진 잔상과 줄 공격 빛도 여기서.
func _draw_status(ci: CanvasItem) -> void:
	for rg in _rings:
		var k: float = rg["t"] / rg["life"]
		if k < 0.0:
			continue
		var rr: float = 10.0 + float(rg["r"]) * ease(k, 0.45)
		ci.draw_set_transform(rg["p"], 0.0, Vector2(1.0, 0.55))
		ci.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 40, _a(rg["col"], 0.85 * (1.0 - k)), 4.0 * (1.0 - k) + 1.0, true)
		ci.draw_set_transform(Vector2.ZERO)
	for tr in _trails:
		var k: float = tr["t"] / tr["life"]
		var col: Color = T.GOLD_BRIGHT if int(tr["team"]) == 0 else T.BLOOD_BRIGHT
		var a: Vector2 = tr["a"] - Vector2(0, 30)
		var b: Vector2 = tr["b"] - Vector2(0, 30)
		for j in 3:
			var off := Vector2(0, (j - 1) * 10.0)
			ci.draw_line(a.lerp(b, k * 0.8) + off, b + off, _a(col, (0.55 - 0.15 * j) * (1.0 - k)), 5.0 - j, true)
	for ln in _links:
		var k: float = ln["t"] / ln["life"]
		if k < 0.0:
			continue
		var a: Vector2 = ln["a"]
		var b: Vector2 = ln["b"]
		var head := a.lerp(b, ease(minf(1.0, k * 2.5), 0.4))
		var w: float = ln.get("w", 3.0)
		ci.draw_line(a, head, _a(ln["col"], 0.3 * (1.0 - k)), w * 3.0, true)
		ci.draw_line(a, head, _a(Color(1, 0.97, 0.9), 0.75 * (1.0 - k)), w, true)
	for rw in _rows:
		var k: float = rw["t"] / rw["life"]
		var col: Color = T.GOLD_BRIGHT if int(rw["team"]) == 0 else T.BLOOD_BRIGHT
		var w := float(field_w)
		var x0 := 0.0 if int(rw["team"]) == 0 else w
		var x1 := w if int(rw["team"]) == 0 else 0.0
		var head := lerpf(x0, x1, ease(minf(1.0, k * 1.6), 0.5))
		var a := to_screen(x0, rw["y"]) - Vector2(0, 26)
		var b := to_screen(head, rw["y"]) - Vector2(0, 26)
		ci.draw_line(a, b, _a(col, 0.35 * (1.0 - k)), 16.0, true)
		ci.draw_line(a, b, _a(Color(1, 0.95, 0.85), 0.7 * (1.0 - k)), 4.0, true)
	for u in run.battle.units:
		if not u.alive or not _views.has("b%d" % u.id):
			continue
		var v: UnitView = _views["b%d" % u.id]
		var top := v.position - Vector2(0, v.top())
		if u.stun > 0.0:
			for j in 3:
				var ang := _time * 5.0 + j * TAU / 3.0
				var sp := top + Vector2(cos(ang) * 16.0, sin(ang) * 5.0 - 6.0)
				var c := Color(1.0, 0.92, 0.5)
				ci.draw_rect(Rect2(sp.round() - Vector2(3, 1), Vector2(6, 2)), c)
				ci.draw_rect(Rect2(sp.round() - Vector2(1, 3), Vector2(2, 6)), c)
		if u.shield > 0.0:
			var mid := v.position - Vector2(0, v.height * 0.45)
			ci.draw_set_transform(mid, 0.0, Vector2(1.0, 1.25))
			ci.draw_arc(Vector2.ZERO, v.height * 0.42, 0.0, TAU, 40, _a(Color(0.75, 0.85, 1.0), 0.35 + 0.15 * sin(_time * 6.0)), 2.5, true)
			ci.draw_circle(Vector2.ZERO, v.height * 0.42, _a(Color(0.6, 0.75, 1.0), 0.07))
			ci.draw_set_transform(Vector2.ZERO)
		if u.rooted > 0.0:   # 속박: 발밑에 감긴 털·그물 고리
			ci.draw_set_transform(v.position - Vector2(0, 4), 0.0, Vector2(1.0, 0.45))
			for j in 3:
				var rr := v.height * (0.22 + 0.06 * j)
				var a0 := _time * (2.0 - j) + j * 1.3
				ci.draw_arc(Vector2.ZERO, rr, a0, a0 + PI * 1.3, 18, _a(Color(0.85, 0.2, 0.18), 0.75), 3.0, true)
			ci.draw_set_transform(Vector2.ZERO)
		if u.taunt_t > 0.0:   # 도발당함: 머리 위 붉은 느낌표
			var ex := (top + Vector2(0, -10)).round()
			ci.draw_rect(Rect2(ex - Vector2(2, 12), Vector2(4, 9)), T.BLOOD_BRIGHT)
			ci.draw_rect(Rect2(ex - Vector2(2, 1), Vector2(4, 4)), T.BLOOD_BRIGHT)
		if u.guard_t > 0.0:   # 도발 중(피해 감소): 앞쪽 붉은 방패 호
			var mid2 := v.position - Vector2(0, v.height * 0.45)
			ci.draw_set_transform(mid2, 0.0, Vector2(1.0, 1.3))
			var fa := 0.0 if v.facing > 0.0 else PI
			ci.draw_arc(Vector2.ZERO, v.height * 0.44, fa - 0.9, fa + 0.9, 16, _a(T.BLOOD_BRIGHT, 0.5 + 0.2 * sin(_time * 8.0)), 3.0, true)
			ci.draw_set_transform(Vector2.ZERO)
		if not u.buffs.is_empty():
			if _crowned.has(u.id):   # 왕관 몰아주기: 머리 위 도트 왕관
				var cp := (top + Vector2(0, -14 + 2.0 * sin(_time * 3.0))).round()
				var gold := T.GOLD_BRIGHT
				ci.draw_rect(Rect2(cp + Vector2(-9, 0), Vector2(18, 5)), gold)
				for j in 3:
					var tall := 8.0 if j == 1 else 6.0
					ci.draw_rect(Rect2(cp + Vector2(-9 + j * 7, -tall), Vector2(4, tall)), gold)
				ci.draw_rect(Rect2(cp + Vector2(-1, -6), Vector2(2, 3)), Color(1.0, 0.4, 0.3))
			else:   # 버프 받음: 발밑 금빛 위로 오르는 점 두 개
				for j in 2:
					var yy := fmod(_time * 30.0 + j * 14.0, 28.0)
					var px := v.position + Vector2((j * 2 - 1) * v.height * 0.22, -yy)
					ci.draw_rect(Rect2(px.round(), Vector2(2, 4)), _a(T.GOLD_BRIGHT, 1.0 - yy / 28.0))
		elif _crowned.has(u.id):
			_crowned.erase(u.id)
		if u.elite:  # 정예: 발밑 금빛 이중 테
			ci.draw_set_transform(v.position, 0.0, Vector2(1.0, 0.5))
			ci.draw_arc(Vector2.ZERO, v.height * 0.42, 0.0, TAU, 40, _a(T.GOLD_BRIGHT, 0.75 + 0.2 * sin(_time * 4.0)), 2.5, true)
			ci.draw_arc(Vector2.ZERO, v.height * 0.42 + 5.0, 0.0, TAU, 40, _a(T.GOLD, 0.45), 1.5, true)
			ci.draw_set_transform(Vector2.ZERO)
		if not u.engine.is_empty() and u.stacks > 0:  # 72악마 엔진 중첩 숫자(머리 오른쪽)
			var bp := (top + Vector2(v.height * 0.32 + 10.0, -4.0)).round()
			ci.draw_circle(bp, 9.0, _a(T.INK, 0.85))
			ci.draw_arc(bp, 9.0, 0.0, TAU, 20, T.GOLD_BRIGHT, 1.5, true)
			_text_center(ci, T.FONT_BODY_BOLD, bp, str(u.stacks), 12, T.GOLD_BRIGHT)
		if u.haste > 0.0:
			var side := -1.0 if v.facing > 0.0 else 1.0
			for j in 3:
				var y := v.position.y - v.height * (0.25 + 0.2 * j)
				var x := v.position.x + side * (v.height * 0.32 + fmod(_time * 120.0 + j * 17.0, 24.0))
				ci.draw_line(Vector2(x, y), Vector2(x + side * 14.0, y), _a(T.GOLD_BRIGHT, 0.6), 2.0)


## 72악마 표식: 발밑에 천천히 도는 금빛 인장(그림을 빌려 써도 72악마인 게 보이게).
func _draw_named(ci: CanvasItem) -> void:
	var feet: Array = []
	var units: Dictionary = Data.balance()["units"]
	if run.battle != null:
		for u in run.battle.units:
			if u.alive and u.named and _views.has("b%d" % u.id):
				feet.append([(_views["b%d" % u.id] as UnitView).position, u.team])
	else:
		for i in run.roster.size():
			var r: Dictionary = run.roster[i]
			var key := "a%d:%s" % [i, r["type"]]
			if r["c"] >= 0 and _views.has(key) and int(units.get(r["type"], {}).get("tier", 0)) >= 3:
				feet.append([(_views[key] as UnitView).position, 0])
	for f: Array in feet:
		var col := T.GOLD_BRIGHT if int(f[1]) == 0 else T.BLOOD_BRIGHT
		ci.draw_set_transform(f[0], 0.0, Vector2(1.0, 0.5))
		ci.draw_circle(Vector2.ZERO, 36.0, _a(col, 0.1))
		ci.draw_arc(Vector2.ZERO, 36.0, 0.0, TAU, 48, _a(col, 0.85), 2.5, true)
		ci.draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 48, _a(col, 0.3), 1.0, true)
		for j in 7:
			var a := _time * 0.6 + j * TAU / 7.0
			var d := Vector2(cos(a), sin(a))
			ci.draw_line(d * 27.0, d * 36.0, _a(col, 0.9), 2.5, true)
			var b := a + TAU / 14.0
			ci.draw_circle(Vector2(cos(b), sin(b)) * 30.5, 1.6, _a(col, 0.7))
		ci.draw_set_transform(Vector2.ZERO)


## 장판: 진영 색으로 번지는 타원, 가장자리 고리가 숨쉬고 끝날 때 옅어진다.
func _draw_zones(ci: CanvasItem) -> void:
	for z in _zones:
		var c := to_screen(z["p"].x, z["p"].y)
		var k: float = z["t"] / z["life"]
		var grow := ease(minf(1.0, z["t"] / 0.25), 0.4)
		var r: float = float(z["r"]) * TW * 0.5 * 1.41 * grow * vs
		var col: Color = Color(1.0, 0.42, 0.18) if int(z["team"]) == 0 else Color(0.75, 0.15, 0.3)
		var fade := 1.0 - pow(k, 3.0)
		ci.draw_set_transform(c, 0.0, Vector2(1.0, 0.5))
		ci.draw_circle(Vector2.ZERO, r, _a(col, 0.16 * fade))
		ci.draw_circle(Vector2.ZERO, r * 0.6, _a(col, 0.12 * fade))
		ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, _a(col.lightened(0.3), (0.55 + 0.25 * sin(_time * 9.0)) * fade), 3.0, true)
		ci.draw_set_transform(Vector2.ZERO)


## 설치물 바닥 표시: 그림(_sync_props) 아래에 깔리는 그림자와, 골랐을 때의 금빛 테.
func _draw_installs(ci: CanvasItem) -> void:
	var list: Array = run.battle.installs if run.battle != null else run.installs
	for k in list.size():
		var i: Dictionary = list[k]
		var c := float(i["c"])
		var r := float(i["r"])
		_ellipse(ci, to_screen(c + 0.5, r + 0.5) + Vector2(3, 2), 30.0, Color(0, 0, 0, 0.32), 0.0, true)
		if run.battle == null and k == sel_inst:
			var pts := _tile(c, r, 0.06)
			pts.append(pts[0])
			ci.draw_polyline(pts, T.GOLD_BRIGHT, 2.5, true)


func _text_center(ci: CanvasItem, font: Font, pos: Vector2, text: String, size: int, color: Color, outline: int = 0) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := pos.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0
	var at := Vector2(pos.x - w / 2.0, baseline)
	if outline > 0:
		ci.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(T.INK, color.a))
	ci.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# ---------------------------------------------------------------- 체력 막대와 숫자(후처리 위)

func _draw_over(ci: CanvasItem) -> void:
	if run == null:
		return
	_draw_dark(ci)
	if run.battle != null:
		# 체력 막대가 겹치면 뒤(위)쪽 유닛의 막대를 위로 밀어 올린다
		var bars: Array = []
		for u in run.battle.units:
			if u.alive and _drawn.has(u.id) and _views.has("b%d" % u.id):
				var v: UnitView = _views["b%d" % u.id]
				bars.append([v.position + Vector2(0, -v.top() - 12.0), u, v])
		_draw_status(ci)
		bars.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y > (b[0] as Vector2).y)
		var placed: Array[Rect2] = []
		for b: Array in bars:
			var v: UnitView = b[2]
			var w := clampf(30.0 + v.height * 0.2, 36.0, 60.0)
			var at: Vector2 = b[0] - Vector2(w / 2.0, 0)
			for k in 6:
				var r := Rect2(at - Vector2(2, 2), Vector2(w + 18, 12))
				var hit := false
				for q in placed:
					if q.intersects(r):
						at.y = q.position.y - 12.0
						hit = true
				if not hit:
					break
			placed.append(Rect2(at - Vector2(2, 2), Vector2(w + 18, 12)))
			_draw_bar(ci, v, b[1], _drawn[(b[1] as Battle.Unit).id], at)
		for u in run.battle.units:
			if not _drawn.has(u.id) or not _views.has("b%d" % u.id) or u.alive:
				continue
			if not u.gone and is_finite(u.respawn):
				var foot := to_screen(Battle.respawn_x(u.team, field_w), u.home_y)
				_text_center(ci, T.FONT_BODY_BOLD, foot - Vector2(0, 16), Data.t("battle.respawnShort", {"n": ceili(maxf(0.0, u.respawn))}), 14, T.GOLD_BRIGHT if u.team == 0 else T.BLOOD_BRIGHT, 4)
	else:
		for i in run.roster.size():
			var u: Dictionary = run.roster[i]
			var key := "a%d:%s" % [i, u["type"]]
			if u["c"] < 0 or not _views.has(key) or int(u["pip"]) <= 0:
				continue
			var v: UnitView = _views[key]
			T.draw_pip(ci, v.position + Vector2(v.height * 0.3 + 6.0, -v.height * 0.25), u["pip"], 8.0)
	_draw_intro(ci)
	for f in _texts:
		var k: float = f["t"] / f["life"]
		var pop := 1.0 + 0.9 * maxf(0.0, 1.0 - f["t"] / 0.12) if f["big"] else 1.0 + 0.5 * maxf(0.0, 1.0 - f["t"] / 0.09)
		var at: Vector2 = f["a"] + (f["drift"] as Vector2) * (1.0 - pow(1.0 - k, 2.0))
		var alpha := 1.0 - pow(k, 3.0)
		var size := int(round(float(f["size"]) * pop))
		_text_center(ci, T.FONT_TITLE if f["big"] else T.FONT_BODY_BOLD, at, f["text"], size, _a(f["color"], alpha), 6 if f["big"] else 4)


## 전투 시작 띠: "1맵 3층 / 이번 층: 결투" → "시작!". 확대·흔들림과 무관하게 화면 가운데.
func _draw_intro(ci: CanvasItem) -> void:
	if intro <= 0.0 and _go <= 0.0 and _notice <= 0.0:
		return
	var inv := _over.get_global_transform().affine_inverse()
	ci.draw_set_transform_matrix(inv)
	var c := Vector2(640, 300)
	if _notice > 0.0 and intro <= 0.0 and _go <= 0.0:  # 정비 시작 띠: 새 맵이면 "전장이 넓어졌습니다", 아니면 방 이름과 이번 층 지형
		var t := 1.0 - _notice / NOTICE_LEN
		var a := clampf(t / 0.12, 0.0, 1.0) * clampf((1.0 - t) / 0.25, 0.0, 1.0)
		var w := 1280.0 * clampf(t / 0.18, 0.0, 1.0)
		var cy := 236.0
		ci.draw_rect(Rect2(c.x - w / 2.0, cy - 40, w, 80), Color(T.INK, 0.7 * a))
		ci.draw_rect(Rect2(c.x - w / 2.0, cy - 40, w, 1.5), _a(T.GOLD, a))
		ci.draw_rect(Rect2(c.x - w / 2.0, cy + 38.5, w, 1.5), _a(T.GOLD, a))
		var slide := (1.0 - ease(clampf(t / 0.22, 0.0, 1.0), 0.3)) * 50.0
		_text_center(ci, T.FONT_TITLE, Vector2(c.x - slide, cy - 8), _notice_title, 34, _a(T.GOLD_BRIGHT if _notice_big else T.BONE, a), 6)
		_text_center(ci, T.FONT_BODY_BOLD, Vector2(c.x + slide, cy + 24), _notice_sub, 15, _a(T.GOLD_BRIGHT, a), 4)
	if intro > 0.0:
		var t := 1.0 - intro / _intro_len
		var a := clampf(t / 0.15, 0.0, 1.0) * clampf((1.0 - t) / 0.2, 0.0, 1.0)
		var w := 1280.0 * clampf(t / 0.2, 0.0, 1.0)
		ci.draw_rect(Rect2(c.x - w / 2.0, c.y - 46, w, 92), Color(T.INK, 0.72 * a))
		ci.draw_rect(Rect2(c.x - w / 2.0, c.y - 46, w, 1.5), _a(T.GOLD, a))
		ci.draw_rect(Rect2(c.x - w / 2.0, c.y + 44.5, w, 1.5), _a(T.GOLD, a))
		var slide := (1.0 - ease(clampf(t / 0.25, 0.0, 1.0), 0.3)) * 60.0
		_text_center(ci, T.FONT_TITLE, c + Vector2(-slide, -8), _intro_title, 44, _a(T.BONE, a), 6)
		_text_center(ci, T.FONT_BODY_BOLD, c + Vector2(slide, 28), _intro_sub, 16, _a(T.GOLD_BRIGHT, a), 4)
	elif _go > 0.0:
		var k := 1.0 - _go / 0.7
		var size := int(round(lerpf(96.0, 60.0, ease(minf(1.0, k / 0.25), 0.4))))
		_text_center(ci, T.FONT_TITLE, c, Data.t("battle.go"), size, _a(T.GOLD_BRIGHT, 1.0 - pow(k, 2.0)), 8)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_bar(ci: CanvasItem, v: UnitView, u: Battle.Unit, d: Dictionary, at: Vector2) -> void:
	var ally := u.team == 0
	var w := clampf(30.0 + v.height * 0.2, 36.0, 60.0)
	var hp := clampf(float(u.hp) / u.max_hp, 0.0, 1.0)
	ci.draw_rect(Rect2(at - Vector2(2, 2), Vector2(w + 4, 10)), Color(T.INK, 0.92))
	ci.draw_rect(Rect2(at - Vector2(2, 2), Vector2(w + 4, 10)), _a(T.GOLD if ally else T.BLOOD, 0.9), false, 1.0)
	ci.draw_rect(Rect2(at, Vector2(w * clampf(d["lag"], 0.0, 1.0), 4)), Color(1, 1, 1, 0.85))
	ci.draw_rect(Rect2(at, Vector2(w * hp, 4)), T.GOLD_BRIGHT if ally else T.BLOOD_BRIGHT)
	var g := u.skill_ratio()
	ci.draw_rect(Rect2(at + Vector2(0, 5), Vector2(w * minf(1.0, g), 2)), Color(0.55, 0.8, 1.0) if g < 1.0 else Color(1, 1, 1))
	var mr := u.mana_ratio()  # 필살기 기세: 차오르면 보랏빛, 가득 차면 금빛으로 깜빡인다
	if mr >= 0.0:
		ci.draw_rect(Rect2(at + Vector2(-2, 8), Vector2(w + 4, 5)), Color(T.INK, 0.92))
		var full := mr >= 1.0
		var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.018)
		ci.draw_rect(Rect2(at + Vector2(0, 9), Vector2(w * minf(1.0, mr), 3)), _a(T.GOLD_BRIGHT, blink) if full else Color(0.72, 0.45, 1.0))
	if u.pip > 0:
		T.draw_pip(ci, at + Vector2(w + 12.0, 2.0), u.pip, 7.0)
	if not (u.minion or u.hazard or u.structure or u.tile):  # 역할 문장(고리 = 등급 색): 체력 막대 왼쪽
		T.draw_role_badge(ci, at + Vector2(-12.0, 3.0), 8.0, u.prole(), u.tier)
