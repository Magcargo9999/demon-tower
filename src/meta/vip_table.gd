extends Control
## 메인화면 = 하우스 VIP 테이블(3D). 봉투 더미·덮인 LXXII 마도서·청구서·메뉴 명판이 펠트 위에 놓여 있고,
## 봉투를 칼로 그어 열면 카드 세 장이 일어나 부채꼴로 서고, 눌러서 뒤집는다(III·IV는 길게).
## 마도서를 누르면 책이 테이블 가운데로 와서 펼쳐지고, 오른쪽 면을 누르면 한 장 넘어간다.
## 3D는 SubViewport에서 SS배로 그리고, 그 위에 픽셀 FX·글·후처리(블룸·입자·비네트)를 얹는다.
## 저장값(칩·VIP·봉투·마도서·청구서)은 meta_save.gd. 하우스 금고에서 칩으로 봉투를 사고,
## 마도서 카드를 눌러 다음 런의 시작 퍽·금지·고정을 찍고, 탑 오르기 명판을 누르면 climb 신호가 나간다.
## 런이 끝나면 게임 쪽이 settle(stats)를 불러 정산서 연출 → 테이블로 돌아온다.

signal climb(setup: Dictionary)

const UI := preload("res://src/ui/tokens.gd")  # 글꼴·색 (tokens.gd)
const Card3D := preload("res://src/meta/card3d.gd")
const Book3D := preload("res://src/meta/book3d.gd")
const Fx := preload("res://src/ui/fx.gd")
const RAYS := preload("res://src/meta/shaders/rays.gdshader")
const Data := preload("res://src/data.gd")
const MetaSave := preload("res://src/meta/meta_save.gd")
const Sfx := preload("res://src/sound/sfx.gd")
const POST := preload("res://src/ui/shaders/post.gdshader")

const SS := 1.5
const KEY := 5.5
const STACK_AT := Vector3(-5.9, 0.0, 1.0)
const SUITS := ["spade", "club", "diamond", "heart"]
const CAM_MAIN := [Vector3(0, 12.6, 12.4), Vector3(0, 0, 1.2), 35.0]
const CAM_OPEN := [Vector3(0, 7.4, 8.6), Vector3(0, 0.9, 2.2), 36.0]
const CAM_BOOK := [Vector3(0, 9.9, 6.3), Vector3(0, 0, 0.75), 38.0]

var mode := "main"       # main / slit / flip / show / done / book / vault / settle / busy
var quick := false       # 모두 까기 중
var _opened: Dictionary = {}
var _sfx: Sfx
var _vault: Array = []
var _receipt: Node3D
var _vip_coin: MeshInstance3D
var _tally: MeshInstance3D
var _claims: Array = []
var _all_plaque: MeshInstance3D
var _vp: SubViewport
var _view: TextureRect
var _cam: Camera3D
var _cam_look := Vector3.ZERO
var _key: SpotLight3D
var _env: Environment
var _fx_layer: Control
var _fx: Array = []
var _tip: Label
var _banner: Label
var _shade: TextureRect
var _banner_sub: Label
var _post: ColorRect
var _stack: Array[Node3D] = []
var _env_node: Node3D
var _strip: MeshInstance3D
var _strip_mat: ShaderMaterial
var _cut := 0.0
var _cards: Array = []
var _card_info: Array = []
var _revealed := 0
var _book: Book3D
var _book_home: Transform3D
var _rays: MeshInstance3D
var _sigil: MeshInstance3D
var _candles: Array[OmniLight3D] = []
var _time := 0.0
var _hold := -1.0
var _hold_card := -1
var _shown := -1
var _drag := false
var _chip_label: Label3D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(1280 * SS), int(720 * SS))
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.positional_shadow_atlas_size = 8192
	_vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.size = size
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_fx_layer = Control.new()
	_fx_layer.size = size
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)
	_sfx = Sfx.new()
	add_child(_sfx)
	_sfx.music("casino")
	_build_world()
	_build_overlay()
	_set_cam(CAM_MAIN, 0.0)
	_main_tip()


func _main_tip() -> void:
	var n := MetaSave.envelopes().size()
	if n > 0:
		set_tip(Data.t("vip.tipMain", {"n": n}))
	else:
		set_tip(Data.t("vip.tipMainEmpty"))


func _play(s: String) -> void:
	if _sfx:
		_sfx.play(s)


# ------------------------------------------------------------------ 세계
func _build_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.016, 0.01, 0.01)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.55, 0.42, 0.45)
	_env.ambient_light_energy = 0.16
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.glow_enabled = true
	_env.glow_intensity = 0.7
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 0.95
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.03, 0.015, 0.015)
	_env.fog_density = 0.018
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_cam = Camera3D.new()
	_vp.add_child(_cam)

	_key = SpotLight3D.new()
	_key.position = Vector3(0.8, 15, 4.5)
	_key.light_color = Color(1.0, 0.86, 0.68)
	_key.light_energy = KEY
	_key.shadow_bias = 0.12
	_key.shadow_normal_bias = 2.5
	_key.spot_range = 40
	_key.spot_angle = 40
	_key.spot_attenuation = 0.9
	_key.spot_angle_attenuation = 2.4
	_key.shadow_enabled = false
	_key.shadow_blur = 2.0
	_vp.add_child(_key)
	_key.look_at(Vector3(0, 0, 0.8))
	var sun := DirectionalLight3D.new()   # 그림자 담당(스포트 그림자는 펠트에 줄무늬가 생김)
	sun.rotation_degrees = Vector3(-62, 14, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 0.28
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 34.0
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, 180 + 20, 0)
	rim.light_color = Color(0.62, 0.48, 0.85)
	rim.light_energy = 0.35
	_vp.add_child(rim)

	# 테이블: 타원 펠트 + 놋쇠 테 + 금 상감 고리 + 검은 나무 둘레
	var felt := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 9.0
	cyl.bottom_radius = 9.0
	cyl.height = 0.3
	cyl.radial_segments = 96
	felt.mesh = cyl
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = Card3D.tex("felt")
	fm.normal_enabled = true
	fm.normal_texture = Card3D.tex("felt_n")
	fm.roughness = 0.95
	fm.uv1_triplanar = true
	fm.uv1_scale = Vector3(0.16, 0.16, 0.16)
	felt.material_override = fm
	felt.scale = Vector3(1.55, 1, 1.0)
	felt.position.y = -0.15
	_vp.add_child(felt)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.86, 0.64, 0.3)
	gold.metallic = 1.0
	gold.roughness = 0.3
	var rimring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 8.85
	tor.outer_radius = 9.55
	tor.rings = 128
	rimring.mesh = tor
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.06, 0.035, 0.03)
	wood.roughness = 0.35
	wood.metallic = 0.1
	rimring.material_override = wood
	rimring.scale = Vector3(1.55, 1.2, 1.0)
	_vp.add_child(rimring)
	var inlay := MeshInstance3D.new()
	var tor2 := TorusMesh.new()
	tor2.inner_radius = 8.7
	tor2.outer_radius = 8.82
	tor2.rings = 128
	inlay.mesh = tor2
	inlay.material_override = gold
	inlay.scale = Vector3(1.55, 0.5, 1.0)
	inlay.position.y = 0.02
	_vp.add_child(inlay)
	var ring := MeshInstance3D.new()
	var tor3 := TorusMesh.new()
	tor3.inner_radius = 4.6
	tor3.outer_radius = 4.66
	tor3.rings = 96
	ring.mesh = tor3
	ring.material_override = gold
	ring.scale = Vector3(1.5, 0.2, 0.62)
	ring.position = Vector3(0, 0.0, 0.6)
	_vp.add_child(ring)

	_build_crowd()
	_build_candles()
	_build_props()

	# 쇼케이스용 빛줄기·바닥 시길
	_rays = MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(16, 16)
	_rays.mesh = rq
	var rmat := ShaderMaterial.new()
	rmat.shader = RAYS
	rmat.set_shader_parameter("strength", 0.0)
	_rays.material_override = rmat
	_vp.add_child(_rays)
	_sigil = MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(9, 9)
	_sigil.mesh = sq
	var smat := ShaderMaterial.new()
	smat.shader = RAYS
	smat.set_shader_parameter("mode", 1)
	smat.set_shader_parameter("mask_tex", Card3D.tex("sigil_glow"))
	smat.set_shader_parameter("reveal", 0.0)
	smat.set_shader_parameter("strength", 0.0)
	_sigil.material_override = smat
	_sigil.rotation.x = -PI / 2
	_sigil.position = Vector3(0, 0.02, 1.6)
	_vp.add_child(_sigil)


func _build_crowd() -> void:
	## 관람석의 지옥 귀족들: 어둠 속 실루엣, 뒤쪽 테두리 빛만 받는다.
	var kinds := ["named_paimon", "devil", "boss_owner", "archdevil", "named_eligos", "goblin", "boss_changer",
		"skeleton", "named_amon", "bat_lord", "boss_vault", "hobgoblin", "named_buer", "sheep_inferno", "deathknight", "balrog"]
	for i in kinds.size():
		var t := float(i) / (kinds.size() - 1)
		var ang := lerpf(-1.15, 1.15, t)
		var s := Sprite3D.new()
		s.texture = load("res://assets/processed/units/%s.png" % kinds[i])
		s.pixel_size = 0.0075 * randf_range(0.9, 1.15)
		s.modulate = Color(0.07, 0.045, 0.045)
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.position = Vector3(sin(ang) * 15.5, 1.4 + randf_range(0, 0.8) + absf(t - 0.5) * 1.2, -cos(ang) * 11.0 - 2.0)
		_vp.add_child(s)
		var eye := OmniLight3D.new()
		eye.light_color = Color(1.0, 0.25, 0.12)
		eye.light_energy = 0.0
		s.add_child(eye)


func _build_candles() -> void:
	for p in [Vector3(-10.2, 0, -2.6), Vector3(10.2, 0, -2.6), Vector3(-5.6, 0, -6.6), Vector3(5.6, 0, -6.6)]:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.16
		cm.bottom_radius = 0.18
		cm.height = 1.2
		c.mesh = cm
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.72, 0.62, 0.5)
		wm.roughness = 0.5
		wm.subsurf_scatter_enabled = false
		c.material_override = wm
		c.position = p + Vector3(0, 0.6, 0)
		_vp.add_child(c)
		var flame := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.08
		sp.height = 0.26
		flame.mesh = sp
		var flm := StandardMaterial3D.new()
		flm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flm.albedo_color = Color(1.0, 0.7, 0.3)
		flm.emission_enabled = true
		flm.emission = Color(1.0, 0.62, 0.25)
		flm.emission_energy_multiplier = 6.0
		flame.material_override = flm
		flame.position = p + Vector3(0, 1.32, 0)
		_vp.add_child(flame)
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, 1.6, 0)
		l.light_color = Color(1.0, 0.55, 0.25)
		l.light_energy = 1.6
		l.omni_range = 9.0
		l.omni_attenuation = 1.4
		_vp.add_child(l)
		_candles.append(l)


func _flat(tname: String, size: Vector2, pos: Vector3, rot_y: float = 0.0, tilt: float = 0.0) -> MeshInstance3D:
	var q := Card3D.quad(size, Card3D.foil(tname))
	q.rotation = Vector3(-PI / 2 + tilt, rot_y, 0)
	q.position = pos
	_vp.add_child(q)
	return q


func _envelope(suit: String) -> Node3D:
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(3.0, 0.05, 2.04)
	body.mesh = b
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.05, 0.04, 0.035)
	bm.roughness = 0.85
	body.material_override = bm
	n.add_child(body)
	var top := Card3D.quad(Vector2(3.0, 2.04), Card3D.foil("env_" + suit, {"normal_depth": 1.5}))
	top.rotation.x = -PI / 2
	top.position.y = 0.027
	n.add_child(top)
	return n


func _build_props() -> void:
	# 봉투 더미(왼쪽)
	_rebuild_stack()
	# 덮인 마도서(오른쪽)
	_book = Book3D.new()
	_vp.add_child(_book)
	_book.scale = Vector3.ONE * 0.6
	_book.rotation.y = -0.12
	_book.position = Vector3(5.5, 0.0, 0.6)
	_book_home = _book.transform
	# 메뉴 명판(가운데 탑 오르기, 아래 금고·마도서)
	var base := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(3.5, 0.16, 1.1)
	base.mesh = bb
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.03, 0.02, 0.02)
	bmat.roughness = 0.25
	base.material_override = bmat
	base.position = Vector3(0, 0.08, 1.3)
	_vp.add_child(base)
	_flat("plaque_climb", Vector2(3.2, 0.88), Vector3(0, 0.17, 1.3))
	_flat("plaque_vault", Vector2(2.0, 0.55), Vector3(-5.8, 0.02, 3.3), 0.05)
	_flat("plaque_binder", Vector2(2.0, 0.55), Vector3(5.6, 0.02, 3.3), -0.05)
	_tally = _flat("tally%d" % mini(MetaSave.pity(), 10), Vector2(3.1, 0.6), Vector3(0, 0.02, -0.9))
	_all_plaque = _flat("plaque_all", Vector2(1.6, 0.44), Vector3(-5.9, 0.02, -0.7), 0.04)
	_all_plaque.visible = MetaSave.vip() >= int(MetaSave.rules()["vip_open_all"])
	_rebuild_claims()
	# VIP 금화 + 검은 칩 더미
	for i in 7:
		var chip := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.42
		cm.height = 0.09
		chip.mesh = cm
		var chm := StandardMaterial3D.new()
		chm.albedo_color = Color(0.04, 0.03, 0.03)
		chm.roughness = 0.3
		chip.material_override = chm
		chip.position = Vector3(5.0 + randf_range(-0.03, 0.03), 0.045 + i * 0.092, -3.0 + randf_range(-0.03, 0.03))
		_vp.add_child(chip)
	_flat("chip_black", Vector2(0.84, 0.84), Vector3(5.0, 0.7, -3.0), 0.3)
	_vip_coin = _flat("coin_vip%d" % MetaSave.vip(), Vector2(1.1, 1.1), Vector3(6.4, 0.03, -3.1), -0.2)
	_label3d("VIP", 48, 0.006, Color(0.86, 0.68, 0.38), Vector3(6.4, 0.02, -2.35))
	_chip_label = Label3D.new()
	_chip_label.text = str(MetaSave.chips())
	_chip_label.font = UI.FONT_NUM
	_chip_label.font_size = 96
	_chip_label.pixel_size = 0.006
	_chip_label.modulate = Color(0.95, 0.78, 0.42)
	_chip_label.outline_size = 0
	_chip_label.rotation.x = -PI / 2
	_chip_label.position = Vector3(5.0, 0.02, -2.2)
	_vp.add_child(_chip_label)


func _label3d(txt: String, fs: int, px: float, col: Color, pos: Vector3, roman: bool = true) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font = UI.FONT_NUM if roman else UI.FONT_TITLE
	l.font_size = fs
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.rotation.x = -PI / 2
	l.position = pos
	_vp.add_child(l)
	return l


## 봉투 더미: 저장된 봉투 수만큼(보이는 건 최대 8개), 맨 위가 다음에 열 봉투.
func _rebuild_stack() -> void:
	for e in _stack:
		e.queue_free()
	_stack.clear()
	var env := MetaSave.envelopes()
	var n := mini(env.size(), 8)
	for i in n:
		var suit: String = env[n - 1 - i]
		var e := _envelope(suit)
		e.position = STACK_AT + Vector3(i * 0.06 * (1 if i % 2 == 0 else -1), 0.04 + i * 0.06, i * 0.04)
		e.rotation.y = [0.16, -0.07, 0.03, 0.11, -0.04, 0.08, -0.1, 0.02][i]
		_vp.add_child(e)
		_stack.push_front(e)


## 청구서(앞줄): 아직 안 끝난 것 세 장 + 진행 숫자.
func _rebuild_claims() -> void:
	for c in _claims:
		c.queue_free()
	_claims.clear()
	var act := MetaSave.active_claims()
	for i in act.size():
		var c: Dictionary = act[i]
		var x := -2.7 + i * 2.7
		var rot: float = [0.05, -0.03, 0.04][i]
		var q := _flat("claim_" + str(c["id"]), Vector2(2.3, 1.37), Vector3(x, 0.015 + i * 0.002, 4.15), rot)
		_claims.append(q)
		var l := _label3d("%d / %d" % [mini(int(c["prog"]), int(c["need"])), int(c["need"])], 64, 0.0045, Color(0.78, 0.68, 0.52),
			Vector3(x - 0.62, 0.03, 4.15 + 0.43))
		l.rotation.y = rot
		_claims.append(l)


func _refresh_table() -> void:
	_chip_label.text = str(MetaSave.chips())
	_tally.material_override = Card3D.foil("tally%d" % mini(MetaSave.pity(), 10))
	_vip_coin.material_override = Card3D.foil("coin_vip%d" % MetaSave.vip())
	_all_plaque.visible = MetaSave.vip() >= int(MetaSave.rules()["vip_open_all"])
	_rebuild_claims()


# ------------------------------------------------------------------ 겉 층(픽셀 FX·글·후처리)
func _label(fs: int, col: Color, bold: bool = true) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", UI.FONT_TITLE if bold else UI.FONT_BODY)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1280, fs + 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_overlay() -> void:
	_tip = _label(18, Color(0.88, 0.8, 0.64), false)
	_tip.position = Vector2(0, 676)
	_shade = TextureRect.new()
	var g := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0))
	gr.set_color(1, Color(0.02, 0.01, 0.01, 0.85))
	g.gradient = gr
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1)
	_shade.texture = g
	_shade.position = Vector2(0, 470)
	_shade.size = Vector2(1280, 250)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.modulate.a = 0.0
	add_child(_shade)
	move_child(_shade, _tip.get_index())
	_banner = _label(46, Color(1.0, 0.86, 0.52))
	_banner.position = Vector2(0, 588)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner_sub = _label(18, Color(0.86, 0.78, 0.62), false)
	_banner_sub.position = Vector2(0, 646)
	_banner.modulate.a = 0.0
	_banner_sub.modulate.a = 0.0
	_post = ColorRect.new()
	_post.size = size
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = POST
	pm.set_shader_parameter("bloom", 0.22)
	pm.set_shader_parameter("threshold", 0.8)
	pm.set_shader_parameter("vignette", 0.62)
	pm.set_shader_parameter("grain", 0.05)
	pm.set_shader_parameter("contrast", 1.06)
	pm.set_shader_parameter("saturation", 1.04)
	_post.material = pm
	add_child(_post)


func set_tip(t: String) -> void:
	_tip.text = t


func _banner_show(k: String, s: String) -> void:
	_banner.text = k
	_banner_sub.text = s
	var tw := create_tween().set_parallel(true)
	_banner.position.y = 604
	tw.tween_property(_banner, "modulate:a", 1.0, 0.5)
	tw.tween_property(_banner, "position:y", 588.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_banner_sub, "modulate:a", 1.0, 0.6).set_delay(0.25)
	tw.tween_property(_shade, "modulate:a", 1.0, 0.5)


func _banner_hide() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.3)
	tw.tween_property(_banner_sub, "modulate:a", 0.0, 0.3)
	tw.tween_property(_shade, "modulate:a", 0.0, 0.4)


func screen_of(p: Vector3) -> Vector2:
	return _cam.unproject_position(p) / SS


func fx(fx_name: String, at: Vector2, px: float = 3.0, vel: Vector2 = Vector2.ZERO, delay: float = 0.0) -> void:
	var f := Fx.make(fx_name, at, px)
	if f.loop:
		f.life = 2.4
	f.vel = vel
	f.delay = delay
	f.visible = delay <= 0.0
	_fx_layer.add_child(f)
	_fx.append(f)


func burst(fx_name: String, at: Vector2, n: int, spread: float, px: float = 3.0, speed: float = 60.0) -> void:
	for i in n:
		var a := randf() * TAU
		var r := randf() * spread
		fx(fx_name, at + Vector2(cos(a), sin(a)) * r, px, Vector2(cos(a), sin(a)) * speed * randf(), randf() * 0.25)


# ------------------------------------------------------------------ 카메라
func _set_cam(c: Array, dur: float) -> void:
	if dur <= 0.0:
		_cam.position = c[0]
		_cam_look = c[1]
		_cam.fov = c[2]
		_cam.look_at(_cam_look)
		return
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_cam, "position", c[0], dur)
	tw.tween_property(self, "_cam_look", c[1], dur)
	tw.tween_property(_cam, "fov", c[2], dur)


func _process(delta: float) -> void:
	_time += delta
	_cam.look_at(_cam_look)
	for i in _candles.size():
		_candles[i].light_energy = 1.5 + 0.25 * sin(_time * (7.0 + i)) + 0.15 * sin(_time * 13.0 + i * 2.0)
	(_post.material as ShaderMaterial).set_shader_parameter("time", _time)
	(_rays.material_override as ShaderMaterial).set_shader_parameter("spin", _time * 0.25)
	_fx = _fx.filter(func(f: Variant) -> bool: return is_instance_valid(f))
	for f: Variant in _fx:
		f.tick(delta)
	if _hold >= 0.0 and _hold_card >= 0:
		_hold += delta
		var c: Card3D = _cards[_hold_card]
		c.set_glow(0.6 + _hold * 2.0, Color(0.7, 0.35, 1.0) if c.rarity == 3 else Color(1.0, 0.8, 0.35))
		c.pivot.position.x = sin(_time * 60.0) * 0.02 * _hold
		if _hold >= 1.0:
			_hold = -1.0
			var k := _hold_card
			_hold_card = -1
			c.pivot.position.x = 0
			flip(k)
	# 예고 흔들림(III·IV 뒷면)
	if mode == "flip":
		for i in _cards.size():
			var c: Card3D = _cards[i]
			if not c.face_up and c.rarity >= 3 and i != _hold_card:
				c.pivot.rotation.z = sin(_time * 18.0 + i) * 0.012 * (c.rarity - 2)
				c.set_glow(0.55 + 0.35 * sin(_time * 3.0), Color(0.7, 0.35, 1.0) if c.rarity == 3 else Color(1.0, 0.78, 0.3))
			elif not c.face_up and c.rarity == 2:
				c.set_glow(0.18 + 0.1 * sin(_time * 2.0), Color(1.0, 0.3, 0.2))


# ------------------------------------------------------------------ 봉투 열기
func start_open() -> void:
	if mode != "main":
		return
	if MetaSave.envelopes().is_empty():
		_play("deny")
		_main_tip()
		return
	_opened = MetaSave.open_envelope()
	mode = "slit"
	_cut = 0.0
	_env_node = _stack[0]
	_stack.remove_at(0)
	_play("press")
	_set_cam(CAM_OPEN, 0.9)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_env_node, "position", Vector3(0, 0.55, 2.5), 0.8)
	tw.tween_property(_env_node, "rotation", Vector3(0.38, 0, 0), 0.8)
	tw.tween_property(_env_node, "scale", Vector3.ONE * 1.25, 0.8)
	_strip_mat = Card3D.foil("env_strip", {"cut": 0.0})
	_strip = Card3D.quad(Vector2(3.0, 0.225), _strip_mat)
	_strip.rotation.x = -PI / 2
	_strip.position = Vector3(0, 0.03, -0.9)
	_env_node.add_child(_strip)
	_dim_table(0.35, 0.8)
	set_tip(Data.t("vip.tipSlit"))


func _strip_ends() -> Array[Vector2]:
	var a := _strip.global_transform * Vector3(-1.45, 0, 0)
	var b := _strip.global_transform * Vector3(1.45, 0, 0)
	return [screen_of(a), screen_of(b)]


func set_cut(v: float) -> void:
	if mode != "slit":
		return
	var before := _cut
	_cut = clampf(maxf(_cut, v), 0.0, 1.0)
	_strip_mat.set_shader_parameter("cut", _cut)
	var e := _strip_ends()
	if _cut > before + 0.01:
		var p := e[0].lerp(e[1], _cut)
		burst("spark_ally", p, 2, 6.0, 2.0, 80.0)
		if randf() < 0.4:
			fx("ember", p + Vector2(0, -4), 2.0, Vector2(randf_range(-20, 20), -50))
	if _cut >= 0.97:
		finish_cut()


func finish_cut() -> void:
	if mode != "slit":
		return
	mode = "flip"
	set_tip("")
	var e := _strip_ends()
	burst("spark_ally", e[0].lerp(e[1], 0.5), 18, 140.0, 2.0, 120.0)
	burst("poof", e[0].lerp(e[1], 0.5), 5, 120.0, 3.0, 30.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_strip, "position", _strip.position + Vector3(1.4, 1.6, -0.8), 0.6).set_ease(Tween.EASE_OUT)
	tw.tween_property(_strip, "rotation", Vector3(-PI / 2 + 0.6, 0.8, 0.9), 0.6)
	tw.tween_property(_strip, "scale", Vector3.ZERO, 0.6).set_delay(0.2)
	_play("pack_open")
	if _cut >= 0.97:
		MetaSave.add_chips(int(MetaSave.rules()["chips"]["clean_open"]))
		_chip_label.text = str(MetaSave.chips())
		fx("coin", e[1], 3.0, Vector2(0, -40))
	await get_tree().create_timer(0.35).timeout
	_deal()


func _deal() -> void:
	_cards.clear()
	_card_info = _opened["cards"]
	_revealed = 0
	var xs := [-2.55, 0.0, 2.55]
	for i in 3:
		var info: Dictionary = _card_info[i]
		var c: Card3D = Card3D.make(info["k"])
		c.scale = Vector3.ONE * 0.35
		_vp.add_child(c)
		c.global_position = _env_node.global_position + Vector3(0, 0.1, 0)
		c.rotation = Vector3(-PI / 2, 0, 0)
		c.set_face(false)
		_cards.append(c)
		var target := Vector3(xs[i], 2.05 + absf(i - 1) * -0.12, 3.1 + absf(i - 1) * -0.15)
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "global_position", target, 0.7).set_delay(0.12 + i * 0.14)
		tw.tween_property(c, "scale", Vector3.ONE * 0.68, 0.7).set_delay(0.12 + i * 0.14)
		var basis := _face_cam_basis(target, (i - 1) * -0.07)
		tw.tween_method(func(t: float) -> void: c.quaternion = Quaternion(Basis.from_euler(Vector3(-PI / 2, 0, 0))).slerp(basis.get_rotation_quaternion(), t), 0.0, 1.0, 0.7).set_delay(0.12 + i * 0.14)
	var tw2 := create_tween().set_parallel(true)
	tw2.tween_property(_env_node, "position", Vector3(0, -0.4, 3.4), 0.6).set_delay(0.3)
	tw2.tween_property(_env_node, "scale", Vector3.ONE * 0.9, 0.6).set_delay(0.3)
	await get_tree().create_timer(1.0).timeout
	_env_node.visible = false
	var hi := 1
	for info: Dictionary in _card_info:
		hi = maxi(hi, int(Card3D.cards()[info["k"]]["r"]))
	var forced := Data.t("vip.tipForced") if _opened.get("forced", false) else ""
	set_tip(Data.t("vip.tipFlipHi" if hi >= 3 else "vip.tipFlip") + forced)


func _face_cam_basis(at: Vector3, roll: float) -> Basis:
	var cam_pos: Vector3 = CAM_OPEN[0]
	var t := Transform3D.IDENTITY.translated(at).looking_at(cam_pos, Vector3.UP)
	var b := t.basis.rotated(t.basis.y.normalized(), PI)
	return b.rotated(b.z.normalized(), roll)


func _dim_table(v: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_key, "light_energy", KEY * (1.0 - v), dur)


func press_card(i: int) -> void:
	if mode != "flip" or i < 0 or i >= _cards.size():
		return
	var c: Card3D = _cards[i]
	if c.face_up:
		return
	if c.rarity >= 3:
		_hold = 0.0
		_hold_card = i
	else:
		flip(i)


func release_card() -> void:
	if _hold_card >= 0:
		var c: Card3D = _cards[_hold_card]
		c.pivot.position.x = 0
	_hold = -1.0
	_hold_card = -1


func flip(i: int) -> void:
	var c: Card3D = _cards[i]
	if c.face_up:
		return
	c.set_glow(0.0)
	c.pivot.rotation.z = 0.0
	c.flip(0.6)
	_revealed += 1
	var p := screen_of(c.global_position)
	_play("hold" if c.rarity < 3 else "summon")
	if c.rarity == 1:
		burst("spark_ally", p, 8, 50.0, 2.0, 90.0)
	elif c.rarity == 2:
		burst("ember", p, 14, 80.0, 3.0, 70.0)
		burst("spark_ally", p, 10, 60.0, 2.0, 120.0)
	elif quick and c.rarity == 3:
		burst("soul", p, 12, 90.0, 3.0, 60.0)
		burst("spark_ally", p, 14, 70.0, 2.0, 120.0)
	else:
		await get_tree().create_timer(0.3).timeout
		await showcase(i)
		return
	await get_tree().create_timer(0.45).timeout
	_stamp(i)
	_check_all()


func showcase(i: int) -> void:
	mode = "show"
	_shown = i
	var c: Card3D = _cards[i]
	var info: Dictionary = _card_info[i]
	var d: Dictionary = Card3D.cards()[info["k"]]
	c.set_meta("home", c.global_transform)
	c.set_meta("home_scale", c.scale)
	var at := Vector3(0, 3.55, 4.3)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "global_position", at, 0.7)
	var b := _face_cam_basis(at, 0.0)
	var q0 := c.quaternion
	tw.tween_method(func(t: float) -> void: c.quaternion = q0.slerp(b.get_rotation_quaternion(), t), 0.0, 1.0, 0.7)
	for k in _cards.size():
		if k != i:
			(_cards[k] as Card3D).set_dim(0.6)
	_rays.global_position = at + (CAM_OPEN[0] - at).normalized() * -1.5
	_rays.look_at(CAM_OPEN[0])
	var rm := _rays.material_override as ShaderMaterial
	_play("contract" if c.rarity == 3 else "jackpot")
	if c.rarity == 3:
		rm.set_shader_parameter("col", Color(0.55, 0.25, 0.9))
		_dim_table(0.75, 0.6)
		burst("soul", screen_of(at), 16, 140.0, 3.0, 60.0)
		burst("summon_ally", screen_of(at) + Vector2(0, 120), 1, 0.0, 4.0)
	else:
		rm.set_shader_parameter("col", Color(1.0, 0.72, 0.3))
		_dim_table(0.92, 0.5)
		var sm := _sigil.material_override as ShaderMaterial
		var tws := create_tween()
		sm.set_shader_parameter("strength", 1.6)
		tws.tween_method(func(t: float) -> void: sm.set_shader_parameter("reveal", t), 0.0, 1.0, 1.4)
		burst("boom_ally", screen_of(at), 3, 40.0, 4.0, 10.0)
		for k in 44:
			fx("coin", Vector2(randf_range(80, 1200), randf_range(-160, -10)), 2.0, Vector2(randf_range(-20, 20), randf_range(220, 360)), randf() * 1.4)
	var twr := create_tween()
	twr.tween_method(func(t: float) -> void: rm.set_shader_parameter("strength", t), 0.0, 0.55 if c.rarity == 3 else 0.9, 0.8)
	await get_tree().create_timer(0.7).timeout
	if c.rarity == 4:
		_banner_show(Data.t("vip.seal", {"name": d["n"]}), Data.t("vip.sealSub", {"t": d["t"]}))
	else:
		var kk := String(d.get("key", ""))
		_banner_show(d["n"], d["t"] + (Data.t("vip.keySub", {"name": kk}) if kk != "" else ""))
	await get_tree().create_timer(0.5).timeout
	_stamp(i)
	set_tip(Data.t("vip.tipNext"))
	if quick:
		await get_tree().create_timer(1.6).timeout
		end_showcase()


func end_showcase() -> void:
	if mode != "show":
		return
	var i := _shown
	var c: Card3D = _cards[i]
	_banner_hide()
	var rm := _rays.material_override as ShaderMaterial
	var sm := _sigil.material_override as ShaderMaterial
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var home: Transform3D = c.get_meta("home")
	tw.tween_property(c, "global_position", home.origin, 0.6)
	var q0 := c.quaternion
	tw.tween_method(func(t: float) -> void: c.quaternion = q0.slerp(home.basis.get_rotation_quaternion(), t), 0.0, 1.0, 0.6)
	tw.tween_method(func(t: float) -> void: rm.set_shader_parameter("strength", t), float(rm.get_shader_parameter("strength")), 0.0, 0.5)
	tw.tween_method(func(t: float) -> void: sm.set_shader_parameter("strength", t), float(sm.get_shader_parameter("strength")), 0.0, 0.6)
	for k in _cards.size():
		(_cards[k] as Card3D).set_dim(0.0)
	_dim_table(0.35, 0.6)
	mode = "flip"
	set_tip("")
	await tw.finished
	_check_all()


func _stamp(i: int) -> void:
	var info: Dictionary = _card_info[i]
	var c: Card3D = _cards[i]
	var wname: String = {"new": "wax_new", "copy": "wax_copy", "gild": "wax_gild", "shred": "wax_chip"}[info["result"]]
	if info["result"] == "gild":
		c.set_gild(1.0)
	if info["result"] == "new":
		_play("twinkle")
	if int(info.get("chips", 0)) > 0:
		var cp := screen_of(c.global_position)
		for k in mini(int(info["chips"]), 12):
			fx("coin", cp + Vector2(randf_range(-30, 30), randf_range(-20, 20)), 2.0, Vector2(randf_range(-30, 30), randf_range(-140, -60)), k * 0.05)
		_play("chips")
	var w := Card3D.quad(Vector2(0.85, 0.85), Card3D.foil(wname, {"normal_depth": 1.6}))
	c.pivot.add_child(w)
	w.position = Vector3(0.82, 1.3, 0.06)
	w.scale = Vector3.ONE * 2.0
	w.rotation.z = randf_range(-0.4, 0.4)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(w, "scale", Vector3.ONE, 0.28)
	w.position.z = 0.07
	var p := screen_of(w.global_position)
	burst("shards" if wname != "wax_gild" else "spark_ally", p, 6, 20.0, 2.0, 80.0)


func _check_all() -> void:
	if mode == "flip" and _revealed >= _cards.size():
		mode = "done"
		var gain := 0
		var page := ""
		for info: Dictionary in _card_info:
			gain += int(info.get("chips", 0))
			if info.get("page", "") != "":
				page = info["page"]
		if page != "":
			_banner_show(Data.t("vip.pageDone"), Data.t("vip.pageDoneSub", {"page": _page_title(page), "n": int(MetaSave.rules()["page_complete_chips"])}))
		var tempered := 0
		for info: Dictionary in _card_info:
			if info["result"] in ["copy", "gild"]:
				tempered += 1
		set_tip((Data.t("vip.tipShred", {"n": gain}) if gain > 0 else "") + (Data.t("vip.tipTemper", {"n": tempered}) if tempered > 0 else "") + Data.t("vip.tipFile"))
		if quick:
			await get_tree().create_timer(0.8).timeout
			to_binder()


func _page_title(id: String) -> String:
	for p: Dictionary in MetaSave.pages()["pages"]:
		if p["id"] == id:
			return p["title"]
	return id


## 펼친 카드 → 덮인 마도서로 날아가 꽂힘.
func to_binder() -> void:
	if mode != "done":
		return
	mode = "busy"
	set_tip("")
	_banner_hide()
	var book_pos := _book.global_position + Vector3(0, 0.5, 0)
	for i in _cards.size():
		var c: Card3D = _cards[i]
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "global_position", book_pos, 0.6).set_delay(i * 0.12)
		tw.tween_property(c, "scale", Vector3.ONE * 0.12, 0.6).set_delay(i * 0.12)
		tw.tween_property(c, "rotation", Vector3(-PI / 2, -0.12, 0), 0.6).set_delay(i * 0.12)
	_set_cam(CAM_MAIN, 1.0)
	_dim_table(0.0, 0.8)
	await get_tree().create_timer(0.95).timeout
	burst("spark_ally", screen_of(book_pos), 20, 60.0, 2.0, 120.0)
	var tb := create_tween()
	tb.tween_property(_book, "position:y", 0.25, 0.12)
	tb.tween_property(_book, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_book.refresh()
	_refresh_table()
	_play("coin")
	mode = "main"
	_main_tip()


# ------------------------------------------------------------------ 마도서
func open_book() -> void:
	if mode != "main":
		return
	mode = "book"
	_book_tip()
	_set_cam(CAM_BOOK, 1.0)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_book, "position", Vector3(0, 0.02, 0.45), 0.9)
	tw.tween_property(_book, "rotation", Vector3.ZERO, 0.9)
	tw.tween_property(_book, "scale", Vector3.ONE, 0.9)
	_dim_table(0.2, 0.8)
	await tw.finished
	var to := create_tween()
	to.tween_method(_book.set_open, 0.0, 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await to.finished
	burst("spark_ally", screen_of(Vector3(0, 0.4, 0.8)), 12, 200.0, 2.0, 40.0)


func close_book() -> void:
	if mode != "book" or _book.turning:
		return
	mode = "busy"
	set_tip("")
	var to := create_tween()
	to.tween_method(_book.set_open, 1.0, 0.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await to.finished
	_set_cam(CAM_MAIN, 1.0)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_book, "transform", _book_home, 0.9)
	_dim_table(0.0, 0.8)
	await tw.finished
	mode = "main"
	_main_tip()


func turn_page() -> void:
	if mode == "book":
		_play("press")
		_book.turn(1.5)


func turn_back() -> void:
	if mode == "book":
		_play("press")
		_book.turn_back(1.5)


func _book_tip() -> void:
	var s := MetaSave.slots()
	set_tip(Data.t("vip.tipBook", {"p": MetaSave.perks().size(), "pm": s["perk"], "b": MetaSave.bans().size(), "bm": s["ban"],
		"f": MetaSave.pins().size(), "fm": s["pin"]}))


## 마도서 카드 누르기: ♥ = 시작 퍽, 나머지 = 금지 → 고정 → 없음.
func mark_card(k: String) -> void:
	var r := MetaSave.toggle_mark(k)
	for h: Array in _book.hits():
		if h[1] == k:
			var c: Card3D = h[0]
			_book.set_mark(c, MetaSave.mark(k))
			var p := screen_of(c.global_position)
			if r.begins_with("full"):
				_play("deny")
				var tw := create_tween()
				for j in 4:
					tw.tween_property(c.pivot, "position:x", 0.12 * (1 if j % 2 == 0 else -1), 0.04)
				tw.tween_property(c.pivot, "position:x", 0.0, 0.04)
			elif r != "":
				_play("press")
				burst("shards" if r == "ban" else "spark_ally", p, 8, 24.0, 2.0, 90.0)
			else:
				_play("click")
	_book_tip()
	if r.begins_with("full"):
		var what := Data.t({"full:perk": "vip.slotPerk", "full:ban": "vip.slotBan", "full:pin": "vip.slotPin"}.get(r, "vip.slotPin"))
		set_tip(Data.t("vip.tipFull", {"what": what}))


# ------------------------------------------------------------------ 하우스 금고(칩으로 봉투 사기)
func open_vault() -> void:
	if mode != "main":
		return
	mode = "vault"
	_play("press")
	_set_cam(CAM_OPEN, 0.9)
	_dim_table(0.45, 0.8)
	_banner.position.y = 40
	_banner_sub.position.y = 98
	_banner_show(Data.t("vip.vault"), Data.t("vip.vaultSub", {"n": MetaSave.chips()}))
	_banner.position.y = 40
	for i in SUITS.size():
		var suit: String = SUITS[i]
		var n := Node3D.new()
		var e := _envelope(suit)
		n.add_child(e)
		e.rotation.x = PI / 2
		var lb := Label3D.new()
		lb.text = "%d" % MetaSave.price(suit)
		lb.font = UI.FONT_NUM
		lb.font_size = 96
		lb.pixel_size = 0.006
		lb.modulate = Color(1.0, 0.84, 0.5)
		lb.outline_size = 14
		lb.outline_modulate = Color(0.05, 0.03, 0.02)
		lb.position = Vector3(0, -1.35, 0.1)
		n.add_child(lb)
		var nm := Label3D.new()
		nm.text = MetaSave.rules()["envelope"]["label"][suit]
		nm.font = UI.FONT_TITLE
		nm.font_size = 56
		nm.pixel_size = 0.005
		nm.modulate = Color(0.9, 0.82, 0.66)
		nm.outline_size = 10
		nm.outline_modulate = Color(0.05, 0.03, 0.02)
		nm.position = Vector3(0, -1.8, 0.1)
		n.add_child(nm)
		var at := Vector3(-4.95 + i * 3.3, 2.4, 2.6)
		_vp.add_child(n)
		var home := Transform3D(_face_cam_basis(at, 0.0), at)
		n.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)).scaled(Vector3.ONE * 0.2), STACK_AT + Vector3(0, 0.3, 0))
		var q0 := n.quaternion
		var q1 := home.basis.get_rotation_quaternion()
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position", at, 0.6).set_delay(0.1 + i * 0.08)
		tw.tween_property(n, "scale", Vector3.ONE * 0.95, 0.6).set_delay(0.1 + i * 0.08)
		tw.tween_method(func(t: float) -> void: n.quaternion = q0.slerp(q1, t), 0.0, 1.0, 0.6).set_delay(0.1 + i * 0.08)
		_vault.append([n, suit])
	set_tip(Data.t("vip.tipVault", {"a": MetaSave.price("spade"), "b": MetaSave.price("heart")}))


func buy(i: int) -> void:
	if mode != "vault" or i < 0 or i >= _vault.size():
		return
	var n: Node3D = _vault[i][0]
	var suit: String = _vault[i][1]
	if not MetaSave.buy_envelope(suit):
		_play("deny")
		var tw := create_tween()
		var x0 := n.position.x
		for j in 4:
			tw.tween_property(n, "position:x", x0 + 0.15 * (1 if j % 2 == 0 else -1), 0.04)
		tw.tween_property(n, "position:x", x0, 0.04)
		set_tip(Data.t("vip.tipPoor", {"n": MetaSave.chips()}))
		return
	_play("chips")
	_chip_label.text = str(MetaSave.chips())
	_banner_sub.text = Data.t("vip.vaultSub", {"n": MetaSave.chips()})
	var p := screen_of(n.global_position)
	burst("spark_ally", p, 12, 60.0, 2.0, 110.0)
	# 산 봉투 한 장이 더미로 날아간다
	var fly := _envelope(suit)
	_vp.add_child(fly)
	fly.global_transform = (n.get_child(0) as Node3D).global_transform
	var top := STACK_AT + Vector3(0, 0.1 + mini(_stack.size(), 8) * 0.06, 0)
	var q0 := fly.quaternion
	var q1 := Quaternion(Basis.from_euler(Vector3(0, 0.05, 0)))
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(fly, "global_position", top, 0.55)
	tw.tween_property(fly, "scale", Vector3.ONE, 0.55)
	tw.tween_method(func(t: float) -> void: fly.quaternion = q0.slerp(q1, t), 0.0, 1.0, 0.55)
	await tw.finished
	fly.queue_free()
	_rebuild_stack()


func close_vault() -> void:
	if mode != "vault":
		return
	mode = "busy"
	_banner_hide()
	for v: Array in _vault:
		var n: Node3D = v[0]
		var tw := create_tween().set_parallel(true)
		tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.35)
		tw.tween_property(n, "position", STACK_AT + Vector3(0, 0.3, 0), 0.35)
		tw.chain().tween_callback(n.queue_free)
	_vault.clear()
	_set_cam(CAM_MAIN, 0.9)
	_dim_table(0.0, 0.8)
	await get_tree().create_timer(0.9).timeout
	_banner.position.y = 588
	_banner_sub.position.y = 646
	mode = "main"
	_main_tip()


# ------------------------------------------------------------------ 모두 까기(VIP IV부터)
func open_all() -> void:
	if mode != "main" or MetaSave.envelopes().is_empty():
		return
	quick = true
	_play("press")
	while not MetaSave.envelopes().is_empty() and quick:
		start_open()
		await get_tree().create_timer(0.75).timeout
		finish_cut()
		await get_tree().create_timer(1.3).timeout
		for i in _cards.size():
			if (_cards[i] as Card3D).rarity < 4:
				flip(i)
				await get_tree().create_timer(0.12).timeout
		for i in _cards.size():
			if (_cards[i] as Card3D).rarity == 4 and not (_cards[i] as Card3D).face_up:
				await flip(i)
		while mode != "main":
			await get_tree().process_frame
	quick = false


# ------------------------------------------------------------------ 탑 오르기
func start_climb() -> void:
	if mode != "main":
		return
	mode = "busy"
	set_tip("")
	_play("contract")
	var setup := {"perks": MetaSave.perks().duplicate(), "bans": MetaSave.bans().duplicate(), "pins": MetaSave.pins().duplicate()}
	_banner_show(Data.t("vip.climb"), Data.t("vip.climbSub", {"p": _names(setup["perks"]), "b": _names(setup["bans"]), "f": _names(setup["pins"])}))
	var pp := screen_of(Vector3(0, 0.2, 1.3))
	burst("spark_ally", pp, 24, 160.0, 2.0, 120.0)
	burst("ember", pp, 14, 120.0, 3.0, 60.0)
	_set_cam([Vector3(0, 5.5, 5.2), Vector3(0, 0, 1.3), 34.0], 1.3)
	_dim_table(0.6, 1.2)
	await get_tree().create_timer(1.5).timeout
	climb.emit(setup)
	# 받는 쪽이 없으면(시안 단독 실행) 테이블로 돌아온다
	if climb.get_connections().is_empty():
		await get_tree().create_timer(0.6).timeout
		_banner_hide()
		_set_cam(CAM_MAIN, 1.0)
		_dim_table(0.0, 0.8)
		await get_tree().create_timer(1.0).timeout
		mode = "main"
		_main_tip()


func _names(a: Array) -> String:
	if a.is_empty():
		return Data.t("vip.none")
	var out: PackedStringArray = []
	for k: String in a:
		out.append(String(Card3D.cards()[k]["n"]))
	return ", ".join(out)


# ------------------------------------------------------------------ 런 끝 정산서
## 게임 쪽이 런이 끝났을 때 부른다. stats는 MetaSave.settle 설명 참고.
func settle(stats: Dictionary) -> void:
	while mode != "main":
		await get_tree().process_frame
	mode = "settle"
	var res := MetaSave.settle(stats)
	_set_cam(CAM_OPEN, 0.9)
	_dim_table(0.55, 0.8)
	set_tip("")
	_receipt = Node3D.new()
	var q := Card3D.quad(Vector2(3.6, 4.9), Card3D.foil("receipt", {"normal_depth": 1.2}))
	_receipt.add_child(q)
	_vp.add_child(_receipt)
	var at := Vector3(0, 1.55, 1.35)
	_receipt.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), Vector3(0, 0.05, 4.4))
	_receipt.scale = Vector3.ONE * 0.85
	var q0 := _receipt.quaternion
	var q1 := _face_cam_basis(at, 0.0).get_rotation_quaternion()
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_receipt, "global_position", at, 0.8)
	tw.tween_method(func(t: float) -> void:
		_receipt.quaternion = q0.slerp(q1, t)
		_receipt.scale = Vector3.ONE * 0.85, 0.0, 1.0, 0.8)
	_play("press")
	await tw.finished
	var lines: Array = res["lines"]
	var y := 1.12
	var step := minf(0.46, 2.85 / maxf(1.0, lines.size()))  # 해금 줄까지 붙으면 간격을 좁혀 합계 줄 위에 맞춘다
	for ln: Array in lines:
		_receipt_line(String(ln[0]), ("+%d" % int(ln[1])) if int(ln[1]) > 0 else (String(ln[2]) if ln.size() > 2 else Data.t("vip.envelope")), y)
		_play("tick")
		y -= step
		await get_tree().create_timer(0.28).timeout
	_receipt_line(Data.t("vip.total"), "+%d" % int(res["chips"]), -1.95, true)
	_play("chips")
	var rp := screen_of(_receipt.global_position + _receipt.global_basis.y * -1.95)
	var cp := screen_of(Vector3(5.0, 0.7, -3.0))
	for k in mini(int(res["chips"]), 30):
		fx("coin", rp + Vector2(randf_range(-40, 40), 0), 2.0, (cp - rp) * randf_range(0.8, 1.2), k * 0.04)
	await get_tree().create_timer(0.8).timeout
	_chip_label.text = str(MetaSave.chips())
	if int(res["vip_after"]) > int(res["vip_before"]):
		_play("jackpot")
		_vip_coin.material_override = Card3D.foil("coin_vip%d" % MetaSave.vip())
		burst("spark_ally", screen_of(_vip_coin.global_position), 30, 50.0, 2.0, 140.0)
		var s := MetaSave.slots()
		_banner_show("VIP %s" % _roman(int(res["vip_after"])), Data.t("vip.rankSub", {"p": s["perk"], "b": s["ban"], "f": s["pin"]}))
	if not (res.get("unlocks", []) as Array).is_empty():
		mode = "busy"  # 봉인 해제 연출 중에는 눌러도 정산서를 닫지 않는다
		for u: Dictionary in res["unlocks"]:
			await _reveal_unlock(u)
		mode = "settle"
	var envs: Array = res["envelopes"]
	if not envs.is_empty():
		_rebuild_stack()
		burst("spark_ally", screen_of(STACK_AT), 20, 80.0, 2.0, 100.0)
	_refresh_table()
	set_tip((Data.t("vip.tipGotEnv", {"n": envs.size()}) if not envs.is_empty() else "") + Data.t("vip.tipToTable"))


## 봉인 해제 연출: 열린 카드를 정산서 앞에 펼쳐 보이고, 조건과 "다음 런부터"를 띄운 뒤 마도서로 날려 보낸다.
func _reveal_unlock(u: Dictionary) -> void:
	var keys: Array = u["keys"]
	var shown: Array[Card3D] = []
	var n := keys.size()
	for i in n:
		var c: Card3D = Card3D.make(str(keys[i]))
		c.scale = Vector3.ONE * 0.2
		_vp.add_child(c)
		var target := Vector3((i - (n - 1) / 2.0) * 2.2, 2.4 - absf(i - (n - 1) / 2.0) * 0.1, 3.3)
		c.global_position = target + Vector3(0, -1.2, 0.6)
		c.quaternion = _face_cam_basis(target, 0.0).get_rotation_quaternion()
		c.set_face(false)
		shown.append(c)
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "global_position", target, 0.6).set_delay(i * 0.12)
		tw.tween_property(c, "scale", Vector3.ONE * 0.6, 0.6).set_delay(i * 0.12)
	await get_tree().create_timer(0.5 + n * 0.12).timeout
	_play("contract" if str(u.get("kind", "")) == "demon" else "jackpot")
	for c in shown:
		c.flip(0.5)
		burst("spark_ally", screen_of(c.global_position), 10, 40.0, 2.0, 90.0)
	_banner_show(Data.t("unlock.banner", {"name": u["name"]}), Data.t("unlock.bannerSub", {"when": u["text"]}))
	await get_tree().create_timer(2.4).timeout
	_banner_hide()
	var home := _book.global_position + Vector3(0, 0.3, 0)
	var tw2 := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for i in shown.size():
		tw2.tween_property(shown[i], "global_position", home, 0.55).set_delay(i * 0.08)
		tw2.tween_property(shown[i], "scale", Vector3.ONE * 0.08, 0.55).set_delay(i * 0.08)
	await tw2.finished
	for c in shown:
		c.queue_free()
	burst("spark_ally", screen_of(home), 14, 30.0, 2.0, 70.0)
	_play("tick")


func _roman(n: int) -> String:
	return ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][clampi(n, 0, 10)]


func _receipt_line(left: String, right: String, y: float, total: bool = false) -> void:
	for side in 2:
		var l := Label3D.new()
		l.text = left if side == 0 else right
		l.font = UI.FONT_TITLE if side == 0 else UI.FONT_NUM
		l.font_size = 64 if total else 46
		l.pixel_size = 0.0042
		l.modulate = Color(0.92, 0.84, 0.7) if side == 0 else Color(1.0, 0.82, 0.45)
		l.outline_size = 0
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.position = Vector3(-1.45 if side == 0 else 1.45, y, 0.02)
		_receipt.add_child(l)
		l.modulate.a = 0.0
		create_tween().tween_property(l, "modulate:a", 1.0, 0.25)


func end_settle() -> void:
	if mode != "settle":
		return
	mode = "busy"
	_banner_hide()
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_receipt, "global_position", Vector3(6.2, 0.05, -3.0), 0.6)
	tw.tween_property(_receipt, "scale", Vector3.ONE * 0.1, 0.6)
	_set_cam(CAM_MAIN, 1.0)
	_dim_table(0.0, 0.8)
	await get_tree().create_timer(1.0).timeout
	_receipt.queue_free()
	mode = "main"
	_main_tip()


# ------------------------------------------------------------------ 입력
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and mode == "book":
			close_book()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and mode == "vault":
			close_vault()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press(mb.position)
		else:
			_drag = false
			release_card()
	elif ev is InputEventMouseMotion and _drag and mode == "slit":
		var e := _strip_ends()
		var p := (ev as InputEventMouseMotion).position
		var ab := e[1] - e[0]
		var t := clampf((p - e[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var near := (e[0] + ab * t).distance_to(p) < 46.0
		if near and t <= _cut + 0.12:
			set_cut(t)


func _press(p: Vector2) -> void:
	match mode:
		"main":
			if _all_plaque.visible and screen_of(_all_plaque.global_position).distance_to(p) < 60:
				open_all()
			elif screen_of(STACK_AT).distance_to(p) < 120:
				start_open()
			elif screen_of(_book.global_position).distance_to(p) < 140:
				open_book()
			elif screen_of(Vector3(-5.8, 0, 3.3)).distance_to(p) < 80:
				open_vault()
			elif screen_of(Vector3(5.6, 0, 3.3)).distance_to(p) < 80:
				open_book()
			elif screen_of(Vector3(0, 0.17, 1.3)).distance_to(p) < 110:
				start_climb()
		"vault":
			for i in _vault.size():
				if screen_of((_vault[i][0] as Node3D).global_position).distance_to(p) < 110:
					buy(i)
					return
			close_vault()
		"settle":
			end_settle()
		"slit":
			_drag = true
			if screen_of(_env_node.global_position).distance_to(p) < 50:
				finish_cut()
		"flip":
			for i in _cards.size():
				if screen_of(_cards[i].global_position).distance_to(p) < 95:
					press_card(i)
					return
		"show":
			end_showcase()
		"done":
			to_binder()
		"book":
			if _book.turning:
				return
			for h: Array in _book.hits():
				if screen_of((h[0] as Node3D).global_position).distance_to(p) < 42:
					mark_card(h[1])
					return
			var rb := _book.ribbons()
			for i in rb.size():
				if screen_of(rb[i].global_position + rb[i].global_basis.z * 0.5).distance_to(p) < 30:
					_play("press")
					_book.jump(Book3D.RIBBONS[i][1])
					return
			if p.x > 640:
				turn_page()
			else:
				turn_back()


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_pressed() and (ev as InputEventKey).keycode == KEY_SPACE and mode == "flip":
		for i in _cards.size():
			if not _cards[i].face_up and _cards[i].rarity < 3:
				flip(i)
	elif ev.is_pressed() and (ev as InputEventKey).keycode == KEY_ESCAPE and mode == "book":
		close_book()
	elif ev.is_pressed() and (ev as InputEventKey).keycode == KEY_ESCAPE and mode == "vault":
		close_vault()
