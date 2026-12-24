extends Control
## 메인화면 = 하우스 VIP 테이블(3D, 동화풍). 달빛 안개 속에 72악마 일곱의 검은 안개 실루엣이 서 있고,
## 테이블 가운데에는 카드로 쌓은 탑과 우리 유닛 셋, 왼쪽에는 밀랍으로 봉한 계약 봉투, 오른쪽에는 펼쳐 세운 LXXII 마도서,
## 앞쪽에는 금고·청구서·탑 등반 명판이 놓여 있다. 물건마다 그대로 버튼이다(올리면 이름표가 뜬다).
## 봉투를 누르면 손앞으로 떠오르고, 밀랍 봉인을 잡아 위로 끌어 올리면 금이 가다 갈라지며 뚜껑이 젖혀진다.
## 틈으로 가장 좋은 카드의 등급 색이 새고, 카드 세 장이 봉투에서 밀려 올라와 부채꼴로 선다. 눌러서 뒤집는다(III·IV는 길게).
## 마도서를 누르면 책이 테이블 가운데로 와서 눕고, 오른쪽 면을 누르면 한 장 넘어간다.
## 3D는 SubViewport에서 SS배로 그리고, 그 위에 픽셀 FX·글·후처리(블룸·입자·비네트)를 얹는다.
## 저장값(칩·VIP·봉투·마도서·청구서)은 meta_save.gd. 하우스 금고에서 칩으로 봉투를 사고,
## 마도서 카드를 눌러 다음 런의 시작 퍽·금지·고정을 찍고, 탑이나 탑 등반 명판을 누르면 climb 신호가 나간다.
## 런이 끝나면 게임 쪽이 settle(stats)를 불러 정산서 연출 → 테이블로 돌아온다.

signal climb(setup: Dictionary)

const UI := preload("res://src/ui/tokens.gd")  # 글꼴·색 (tokens.gd)
const Card3D := preload("res://src/meta/card3d.gd")
const Book3D := preload("res://src/meta/book3d.gd")
const Env3D := preload("res://src/meta/envelope3d.gd")
const Stage := preload("res://src/meta/stage.gd")
const Fx := preload("res://src/ui/fx.gd")
const RAYS := preload("res://src/meta/shaders/rays.gdshader")
const Data := preload("res://src/data.gd")
const MetaSave := preload("res://src/meta/meta_save.gd")
const Sfx := preload("res://src/sound/sfx.gd")
const POST := preload("res://src/ui/shaders/post.gdshader")

const SS := 1.5
const KEY := 4.6
const TABLE_R := 9.6                     # 펠트 반지름(z). x는 TABLE_X배
const TABLE_X := 1.2
const SUITS := ["spade", "club", "diamond", "heart"]
# 테이블 위 자리(가운데 = 탑, 왼쪽 = 봉투, 오른쪽 = 마도서, 앞줄 = 명판·청구서·금고, 뒤 왼쪽 = VIP 금화와 칩)
const TOWER_AT := Vector3(0.0, 0.0, -1.5)
const STACK_AT := Vector3(-6.2, 0.0, 2.7)
const BOOK_AT := Vector3(6.1, 0.0, 1.5)
const SAFE_AT := Vector3(8.0, 0.0, 5.2)
const CLAIM_AT := Vector3(3.3, 0.0, 6.6)
const CLIMB_AT := Vector3(0.0, 0.0, 5.5)
const VIP_AT := Vector3(-4.9, 0.0, -4.3)
const ENV_SCALE := 0.8
const HAND := Vector3(0, 1.62, 3.3)     # 열 봉투가 떠오르는 자리(CAM_OPEN 앞)
const HAND_SCALE := 0.96
const INSIDE_SCALE := 0.62               # 봉투 속에 든 카드의 크기(봉투보다 작아야 숨는다)
const BACK := Vector3(0, 0, -7.0)        # 가까이 보는 장면에서 가운데 무대(탑·유닛)가 물러나는 거리
const CAM_MAIN := [Vector3(0, 16.4, 28.0), Vector3(0, 1.5, 0.2), 30.0]
const CAM_OPEN := [Vector3(0, 7.4, 8.6), Vector3(0, 0.9, 2.2), 36.0]
const CAM_BOOK := [Vector3(0, 9.9, 6.3), Vector3(0, 0, 0.75), 38.0]
const CAM_CLIMB := [Vector3(0, 4.6, 12.5), Vector3(0, 2.6, -1.5), 30.0]
const CAM_SEAL := [Vector3(0, 15.2, 27.2), Vector3(0, 3.0, 0.0), 31.0]   # IV가 나왔을 때: 무대 전체가 보이고 악마들의 눈이 뜬다
# 등급 색(새는 빛·뒷면 예고·쇼케이스): I 없음, II 은빛, III 보랏빛, IV 금빛
const TIER_COL := [Color(0.8, 0.74, 0.62), Color(0.72, 0.84, 1.0), Color(0.72, 0.38, 1.0), Color(1.0, 0.78, 0.32)]
const HOLD_TIME := [0.0, 0.0, 0.0, 0.6, 1.0]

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
var _stack_badge: Label3D
var _envelope: Env3D
var _envelope_ready := false
var _hand_q := Quaternion.IDENTITY
var _kick := 0.0
var _cut := 0.0
var _cracked := false
var _top := 1            # 이번 봉투에서 가장 높은 등급
var _tease := false      # 은빛으로 새다가 마지막에 제 색으로 치솟는 승격 연출
var _dealt := false
var _out := false         # 카드가 봉투에서 나오기 시작했다
var _cards: Array = []
var _card_info: Array = []
var _revealed := 0
var _book: Book3D
var _book_home: Transform3D
var _book_rest: Array[MeshInstance3D] = []   # 책을 기대 세운 받침(책이 가운데로 가면 숨는다)
var _rays: MeshInstance3D
var _sigil: MeshInstance3D
var _candles: Array[OmniLight3D] = []
var _time := 0.0
var _hold := -1.0
var _hold_card := -1
var _shown := -1
var _drag := false
var _press_at := Vector2.ZERO   # 봉투를 누른 자리(끌지 않고 떼면 즉시 개봉)
var _drag_v := 0.0       # 끌어 올리는 빠르기(길 전체/초): 빠르게 끌다 놓으면 한 번에 젖혀진다
var _chip_label: Label3D
var _center: Node3D      # 가운데 무대: 탑·유닛·빛기둥
var _tower: Dictionary = {}
var _demons: Array = []  # [[이름, 재질, 풀림]]
var _eye_flare := 0.0
var _eye_hold := 0.0     # IV 쇼케이스 동안 모든 실루엣의 눈이 떠 있는 정도
var _mouse := Vector2(640, 360)
var _sway := Vector2.ZERO
var _hot := ""           # 마우스가 올라간 물건
var _hot_light: OmniLight3D
var _tag: Label
var _title: Control
var _flash: ColorRect
var _next: Label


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
	_env.background_color = Color(0.022, 0.016, 0.04)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.46, 0.4, 0.62)
	_env.ambient_light_energy = 0.15
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.glow_enabled = true
	_env.glow_intensity = 0.7
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 0.95
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_cam = Camera3D.new()
	_vp.add_child(_cam)
	_set_cam(CAM_MAIN, 0.0)

	# 빛: 테이블 가운데로 떨어지는 등불 하나(주광), 그림자용 해, 뒤에서 드는 달빛
	_key = SpotLight3D.new()
	_key.position = Vector3(0.6, 17, 5.0)
	_key.light_color = Color(1.0, 0.84, 0.66)
	_key.light_energy = KEY
	_key.spot_range = 44
	_key.spot_angle = 32
	_key.spot_attenuation = 0.8
	_key.spot_angle_attenuation = 2.0
	_key.shadow_enabled = false
	_vp.add_child(_key)
	_key.look_at(Vector3(0, 0, 0.9))
	var sun := DirectionalLight3D.new()   # 그림자 담당(스포트 그림자는 펠트에 줄무늬가 생김)
	sun.rotation_degrees = Vector3(-58, 16, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 0.3
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.8
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	_vp.add_child(sun)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-20, 180 + 14, 0)
	moon.light_color = Color(0.56, 0.5, 0.95)
	moon.light_energy = 0.55
	_vp.add_child(moon)

	for at: Vector3 in [STACK_AT, BOOK_AT]:   # 양옆 물건이 어둠에 묻히지 않게 하는 작은 등불
		var fill := OmniLight3D.new()
		fill.position = at + Vector3(0, 4.0, 3.0)
		fill.light_color = Color(1.0, 0.8, 0.62)
		fill.light_energy = 1.1
		fill.omni_range = 8.0
		fill.omni_attenuation = 1.2
		_vp.add_child(fill)
	Stage.backdrop(_vp, _cam)
	_demons = Stage.demons(_vp, _cam)

	# 테이블: 핏빛 펠트 + 검은 호두나무 둘레 + 놋쇠 못 + 금 상감
	var felt := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TABLE_R
	cyl.bottom_radius = TABLE_R
	cyl.height = 0.3
	cyl.radial_segments = 96
	felt.mesh = cyl
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = Card3D.tex("felt")
	fm.albedo_color = Color(0.84, 0.62, 0.78)
	fm.normal_enabled = true
	fm.normal_texture = Card3D.tex("felt_n")
	fm.roughness = 0.95
	fm.uv1_triplanar = true
	fm.uv1_scale = Vector3(0.16, 0.16, 0.16)
	felt.material_override = fm
	felt.scale = Vector3(TABLE_X, 1, 1)
	felt.position.y = -0.15
	_vp.add_child(felt)
	var gold := Stage.std(Color(0.86, 0.64, 0.3), 0.34, 0.55)
	var rimring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = TABLE_R - 0.15
	tor.outer_radius = TABLE_R + 0.6
	tor.rings = 128
	rimring.mesh = tor
	rimring.material_override = Stage.std(Color(0.085, 0.045, 0.04), 0.36, 0.1)
	rimring.scale = Vector3(TABLE_X, 1.2, 1.0)
	_vp.add_child(rimring)
	var inlay := MeshInstance3D.new()
	var tor2 := TorusMesh.new()
	tor2.inner_radius = TABLE_R - 0.3
	tor2.outer_radius = TABLE_R - 0.18
	tor2.rings = 128
	inlay.mesh = tor2
	inlay.material_override = gold
	inlay.scale = Vector3(TABLE_X, 0.5, 1.0)
	inlay.position.y = 0.02
	_vp.add_child(inlay)
	var stud := SphereMesh.new()
	stud.radius = 0.11
	stud.height = 0.16
	for i in 44:
		var a := TAU * (i + 0.5) / 44.0
		var s := MeshInstance3D.new()
		s.mesh = stud
		s.material_override = gold
		s.position = Vector3(cos(a) * (TABLE_R + 0.22) * TABLE_X, 0.44, sin(a) * (TABLE_R + 0.22))
		_vp.add_child(s)
	var ring := MeshInstance3D.new()   # 탑 둘레의 금 고리
	var tor3 := TorusMesh.new()
	tor3.inner_radius = 3.9
	tor3.outer_radius = 3.96
	tor3.rings = 96
	ring.mesh = tor3
	ring.material_override = gold
	ring.scale = Vector3(1.0, 0.2, 1.0)
	ring.position = TOWER_AT + Vector3(0, 0.0, 0.9)
	_vp.add_child(ring)

	# 가운데 무대: 카드 탑, 문 앞의 유닛 셋, 위에서 떨어지는 빛기둥
	_center = Node3D.new()
	_center.position = TOWER_AT
	_vp.add_child(_center)
	_tower = Stage.tower(_center)
	(_tower["node"] as Node3D).scale = Vector3.ONE * 0.94
	Stage.figure(_center, "skeleton", Vector3(-1.9, 0, 2.5), 2.2, false, 0.0)
	Stage.figure(_center, "devil", Vector3(1.95, 0, 2.45), 2.3, true, 2.1)
	Stage.figure(_center, "goblin", Vector3(0.15, 0, 3.4), 1.75, false, 4.0)
	Stage.shaft(_center, _cam, TOWER_AT + Vector3(0, 6.2, 0.3), Vector2(11, 15.5), 0.085)
	Stage.dust(_vp, Vector3(0, 3.6, 1.0), Vector3(8, 3.4, 5), 70)

	_build_candles()
	_build_props()

	_hot_light = OmniLight3D.new()
	_hot_light.light_color = Color(1.0, 0.8, 0.55)
	_hot_light.light_energy = 0.0
	_hot_light.omni_range = 4.5
	_hot_light.omni_attenuation = 1.3
	_vp.add_child(_hot_light)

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


func _build_candles() -> void:
	for p: Vector3 in [Vector3(7.4, 0, -5.2)]:
		var holder := Stage.cyl(_vp, 0.34, 0.4, 0.12, Stage.std(Color(0.86, 0.64, 0.3), 0.34, 0.55), p + Vector3(0, 0.06, 0), 24)
		holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.74, 0.66, 0.56)
		wm.roughness = 0.5
		wm.emission_enabled = true
		wm.emission = Color(0.5, 0.26, 0.12)
		wm.emission_energy_multiplier = 0.35
		Stage.cyl(_vp, 0.15, 0.18, 1.5, wm, p + Vector3(0, 0.87, 0), 20)
		var flame := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.08
		sp.height = 0.3
		flame.mesh = sp
		var flm := StandardMaterial3D.new()
		flm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flm.albedo_color = Color(1.0, 0.78, 0.42)
		flame.material_override = flm
		flame.position = p + Vector3(0, 1.78, 0)
		_vp.add_child(flame)
		Stage.glow(_vp, Vector2(2.6, 2.6), Color(1.0, 0.62, 0.3), 0.55, p + Vector3(0, 1.8, 0.2)).rotation.x = -0.4
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, 2.0, 0.3)
		l.light_color = Color(1.0, 0.55, 0.25)
		l.light_energy = 1.6
		l.omni_range = 9.0
		l.omni_attenuation = 1.4
		_vp.add_child(l)
		_candles.append(l)


## 펠트에 눕히는 판. tilt만큼 뒤쪽을 들어 카메라 쪽으로 세운다(앞 모서리는 펠트에 닿은 채).
func _flat(tname: String, size: Vector2, pos: Vector3, rot_y: float = 0.0, tilt: float = 0.0) -> MeshInstance3D:
	var q := Card3D.quad(size, Card3D.foil(tname))
	q.rotation = Vector3(-PI / 2 + tilt, rot_y, 0)
	q.position = pos + Vector3(0, sin(tilt) * size.y * 0.5, 0)
	_vp.add_child(q)
	if tilt > 0.05 and tilt < 0.9:   # 받침(더 세운 것은 기대 세운 금화처럼 받침 없이 둔다)
		var back := Stage.box(_vp, Vector3(size.x, 0.05, size.y), Stage.std(Color(0.035, 0.025, 0.03), 0.4), q.position)
		back.rotation = Vector3(tilt, rot_y, 0)
		back.position -= back.basis.y * 0.03
	return q


## 테이블에 기대 세워 둔 봉투 한 통의 자리. i = 0이 맨 앞(다음에 열 봉투), 뒤로 갈수록 왼쪽 위로 어긋나게 겹친다.
func _stack_pose(i: int) -> Transform3D:
	var k := float(i)
	var b := Basis.from_euler(Vector3(-0.36, 0.30 + 0.05 * k, 0.045 * k - 0.03)).scaled(Vector3.ONE * ENV_SCALE)
	return Transform3D(b, STACK_AT + Vector3(-0.2 - 0.36 * k, 1.22 * ENV_SCALE + 0.2 * k, 0.1 - 0.3 * k))


func _build_props() -> void:
	# 계약 봉투(왼쪽): 어긋나게 겹쳐 기대 세워 둔다
	_stack_badge = Label3D.new()
	_stack_badge.font = UI.FONT_NUM
	_stack_badge.font_size = 96
	_stack_badge.pixel_size = 0.0062
	_stack_badge.modulate = Color(1.0, 0.84, 0.5)
	_stack_badge.outline_size = 24
	_stack_badge.outline_modulate = Color(0.06, 0.03, 0.05)
	_stack_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_stack_badge.no_depth_test = true
	_stack_badge.position = STACK_AT + Vector3(1.75, 2.75, 0.2)
	_vp.add_child(_stack_badge)
	_rebuild_stack()
	_tally = _flat("tally%d" % mini(MetaSave.pity(), 10), Vector2(3.1, 0.6) * 0.92, STACK_AT + Vector3(-0.9, 0.02, 2.2), 0.0, 0.5)
	_all_plaque = _flat("plaque_all", Vector2(1.6, 0.44) * 1.1, STACK_AT + Vector3(-0.9, 0.02, 3.2), 0.0, 0.55)
	_all_plaque.visible = MetaSave.vip() >= int(MetaSave.rules()["vip_open_all"])
	# LXXII 마도서(오른쪽): 받침에 기대 펼쳐 세워 둔다
	_book = Book3D.new()
	_vp.add_child(_book)
	_book.set_open(1.0)
	var tilt := 0.62
	var bs := 0.56
	_book.scale = Vector3.ONE * bs
	_book.rotation = Vector3(tilt, -0.2, 0)
	_book.position = BOOK_AT + Vector3(0, sin(tilt) * Book3D.PD * 0.5 * bs + 0.06, 0)
	_book_home = _book.transform
	var rest := Stage.box(_vp, Vector3(Book3D.PW * 2 * bs + 0.3, 0.1, Book3D.PD * bs + 0.1), Stage.std(Color(0.04, 0.028, 0.032), 0.85), _book.position)
	rest.rotation = _book.rotation
	rest.position -= rest.basis.y * 0.07
	var prop := Stage.box(_vp, Vector3(2.4, sin(tilt) * Book3D.PD * bs * 0.8, 0.3), Stage.std(Color(0.04, 0.028, 0.032), 0.85),
		BOOK_AT + Vector3(0, sin(tilt) * Book3D.PD * bs * 0.4, -0.55))
	prop.rotation.y = -0.2
	_book_rest = [rest, prop]
	# 탑 등반 명판(앞 가운데)
	var base := Stage.box(_vp, Vector3(3.6, 0.3, 1.0), Stage.std(Color(0.03, 0.02, 0.025), 0.25), CLIMB_AT + Vector3(0, 0.15, -0.1))
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var pq := _flat("plaque_climb", Vector2(3.2, 0.88) * 0.9, CLIMB_AT + Vector3(0, 0.3, 0.1), 0.0, 0.85)
	(pq.material_override as ShaderMaterial).set_shader_parameter("env_strength", 0.3)
	(pq.material_override as ShaderMaterial).set_shader_parameter("dim", 0.2)
	# 하우스 금고(앞 오른쪽)
	var safe := Stage.safe(_vp)
	safe.position = SAFE_AT
	safe.rotation.y = -0.32
	safe.scale = Vector3.ONE * 1.12
	_rebuild_claims()
	# VIP 금화 + 검은 칩 더미(뒤 왼쪽)
	for i in 7:
		Stage.cyl(_vp, 0.42, 0.42, 0.09, Stage.std(Color(0.04, 0.03, 0.035), 0.3),
			VIP_AT + Vector3(randf_range(-0.03, 0.03), 0.045 + i * 0.092, randf_range(-0.03, 0.03)), 28)
	_flat("chip_black", Vector2(0.84, 0.84), VIP_AT + Vector3(0, 0.7, 0), 0.3)
	_vip_coin = _flat("coin_vip%d" % MetaSave.vip(), Vector2(1.25, 1.25), VIP_AT + Vector3(1.55, 0.02, 0.5), -0.15, 0.95)
	_chip_label = Label3D.new()
	_chip_label.text = str(MetaSave.chips())
	_chip_label.font = UI.FONT_NUM
	_chip_label.font_size = 96
	_chip_label.pixel_size = 0.0068
	_chip_label.modulate = Color(0.95, 0.78, 0.42)
	_chip_label.outline_size = 18
	_chip_label.outline_modulate = Color(0.05, 0.03, 0.04)
	_chip_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_chip_label.position = VIP_AT + Vector3(-0.05, 1.25, 0.1)
	_vp.add_child(_chip_label)


## 봉투 더미: 저장된 봉투 수만큼(보이는 건 최대 5개), 맨 앞이 다음에 열 봉투.
func _rebuild_stack() -> void:
	for e in _stack:
		e.queue_free()
	_stack.clear()
	var env := MetaSave.envelopes()
	for i in mini(env.size(), 5):
		var p: Env3D = Env3D.make(str(env[i]))
		_vp.add_child(p)
		p.transform = _stack_pose(i)
		_stack.append(p)
	_stack_badge.text = str(env.size())
	_stack_badge.visible = env.size() > 0


## 청구서(앞줄 오른쪽): 아직 안 끝난 것 세 장을 놋쇠 받침에 세워 둔다. 진행 숫자는 카드 아래.
func _rebuild_claims() -> void:
	for c in _claims:
		c.queue_free()
	_claims.clear()
	var act := MetaSave.active_claims()
	if act.is_empty():
		return
	var rail := Stage.box(_vp, Vector3(0.9 + act.size() * 1.3, 0.12, 0.34), Stage.std(Color(0.86, 0.64, 0.3), 0.34, 0.55), CLAIM_AT + Vector3(0, 0.06, 0))
	_claims.append(rail)
	for i in act.size():
		var c: Dictionary = act[i]
		var x := (i - (act.size() - 1) / 2.0) * 1.34
		var q := Card3D.quad(Vector2(2.3, 1.37) * 0.56, Card3D.foil("claim_" + str(c["id"])))
		q.position = CLAIM_AT + Vector3(x, 0.5, -0.03 * absf(x))
		q.rotation = Vector3(-0.42, -x * 0.1, 0)
		_vp.add_child(q)
		_claims.append(q)
		var l := Label3D.new()
		l.text = "%d / %d" % [mini(int(c["prog"]), int(c["need"])), int(c["need"])]
		l.font = UI.FONT_NUM
		l.font_size = 64
		l.pixel_size = 0.0034
		l.modulate = Color(0.95, 0.8, 0.5)
		l.outline_size = 12
		l.outline_modulate = Color(0.05, 0.03, 0.04)
		l.position = Vector3(-0.36, -0.24, 0.02)
		q.add_child(l)


func _refresh_table() -> void:
	_chip_label.text = str(MetaSave.chips())
	_tally.material_override = Card3D.foil("tally%d" % mini(MetaSave.pity(), 10))
	_vip_coin.material_override = Card3D.foil("coin_vip%d" % MetaSave.vip())
	_all_plaque.visible = MetaSave.vip() >= int(MetaSave.rules()["vip_open_all"])
	_rebuild_claims()
	_light_eyes()


## 풀린 72악마는 눈에 빛이 든다(정산서에서 새로 풀리면 그 자리에서 켜진다).
func _light_eyes() -> void:
	for d: Array in _demons:
		d[2] = Stage.demon_open(str(d[0]))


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


## 검은 옻칠 이름표(물건에 마우스를 올리면 뜨는 것, "다음 봉투" 단추).
func _lacquer(fs: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", UI.FONT_TITLE)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1.0, 0.88, 0.62))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.035, 0.055, 0.94)
	sb.border_color = Color(0.79, 0.62, 0.3, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	l.add_theme_stylebox_override("normal", sb)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	add_child(l)
	return l


func _build_overlay() -> void:
	# 제목(왼쪽 위): 메인 구도에서만 보인다
	_title = Control.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	var name := Label.new()
	name.text = Data.t("vip.title")
	name.add_theme_font_override("font", UI.FONT_TITLE)
	name.add_theme_font_size_override("font_size", 58)
	name.add_theme_color_override("font_color", Color(1.0, 0.86, 0.56))
	name.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.09, 0.95))
	name.add_theme_constant_override("outline_size", 10)
	name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	name.add_theme_constant_override("shadow_offset_y", 4)
	name.position = Vector2(52, 40)
	_title.add_child(name)
	var rule := ColorRect.new()
	rule.color = Color(0.79, 0.64, 0.29, 0.85)
	rule.position = Vector2(58, 120)
	rule.size = Vector2(296, 1)
	_title.add_child(rule)
	var motto := Label.new()
	motto.text = Data.t("vip.motto")
	motto.add_theme_font_override("font", UI.FONT_TITLE)
	motto.add_theme_font_size_override("font_size", 15)
	motto.add_theme_color_override("font_color", Color(0.91, 0.86, 0.78))
	motto.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.11, 0.9))
	motto.add_theme_constant_override("outline_size", 4)
	motto.position = Vector2(60, 128)
	_title.add_child(motto)
	_tag = _lacquer(17)
	_next = _lacquer(19)
	_next.text = Data.t("vip.next")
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
	_flash = ColorRect.new()
	_flash.size = size
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add
	add_child(_flash)
	_post = ColorRect.new()
	_post.size = size
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = POST
	pm.set_shader_parameter("bloom", 0.34)
	pm.set_shader_parameter("threshold", 0.74)
	pm.set_shader_parameter("vignette", 0.66)
	pm.set_shader_parameter("grain", 0.045)
	pm.set_shader_parameter("contrast", 1.08)
	pm.set_shader_parameter("saturation", 1.0)
	_post.material = pm
	add_child(_post)


func set_tip(t: String) -> void:
	_tip.text = t


func _banner_show(k: String, s: String, y: float = 588.0) -> void:
	_banner.text = k
	_banner_sub.text = s
	var tw := create_tween().set_parallel(true)
	_banner.position.y = y + 16.0
	_banner_sub.position.y = y + 58.0
	tw.tween_property(_banner, "modulate:a", 1.0, 0.5)
	tw.tween_property(_banner, "position:y", y, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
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


## 화면이 한순간 그 색으로 번쩍인다(더하기 합성).
func _flash_screen(col: Color, strength: float, dur: float = 0.5) -> void:
	_flash.color = Color(col.r, col.g, col.b, strength)
	create_tween().tween_property(_flash, "color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 뒤쪽 72악마 실루엣의 눈이 한 번 번뜩인다(귀한 카드가 나올 때). 안 풀린 악마의 눈도 잠깐 뜬다.
func _eyes_flare(v: float) -> void:
	_eye_flare = v


# ------------------------------------------------------------------ 카메라
## 메인 구도가 아니면 가운데 무대(탑·유닛)가 뒤로 물러나 테이블 가운데가 빈다(stage = false면 그대로 둔다).
func _set_cam(c: Array, dur: float, stage: bool = true) -> void:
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
	var main := c == CAM_MAIN
	if stage:
		tw.tween_property(_center, "position", TOWER_AT if main else TOWER_AT + BACK, dur)
	tw.tween_property(_title, "modulate:a", 1.0 if main else 0.0, dur * 0.6)
	if not main:
		_set_hot("")


func _process(delta: float) -> void:
	_time += delta
	_cam.look_at(_cam_look)
	# 시차: 마우스를 따라 카메라가 옆으로 조금 밀린다(가까운 것이 더 많이 움직인다)
	var want := ((_mouse - size * 0.5) / (size * 0.5)).clamp(-Vector2.ONE, Vector2.ONE)
	_sway = _sway.lerp(want, 1.0 - exp(-delta * 3.0))
	var k := 1.0 if mode == "main" else 0.3
	_cam.h_offset = lerpf(_cam.h_offset, _sway.x * 0.6 * k, 1.0 - exp(-delta * 4.0))
	_cam.v_offset = lerpf(_cam.v_offset, -_sway.y * 0.28 * k, 1.0 - exp(-delta * 4.0))
	for i in _candles.size():
		_candles[i].light_energy = 1.5 + 0.25 * sin(_time * (7.0 + i)) + 0.15 * sin(_time * 13.0 + i * 2.0)
	var tl: Array = _tower["lights"]
	(tl[0] as OmniLight3D).light_energy = 2.1 + 0.3 * sin(_time * 5.3) + 0.18 * sin(_time * 11.7)
	(tl[1] as OmniLight3D).light_energy = 1.1 + 0.25 * sin(_time * 2.1)
	_eye_flare = maxf(0.0, _eye_flare - delta * 1.1)
	for d: Array in _demons:
		(d[1] as ShaderMaterial).set_shader_parameter("eye_on", (1.0 if d[2] else 0.0) + _eye_flare * (1.0 + 0.5 * sin(_time * 30.0)) + _eye_hold)
	(_post.material as ShaderMaterial).set_shader_parameter("time", _time)
	(_rays.material_override as ShaderMaterial).set_shader_parameter("spin", _time * 0.25)
	_fx = _fx.filter(func(f: Variant) -> bool: return is_instance_valid(f))
	for f: Variant in _fx:
		f.tick(delta)
	# 손에 든 봉투: 마우스 쪽으로 기울어 금박이 번들거리고, 봉인을 뜯는 동안 떨린다
	_kick = maxf(0.0, _kick - delta * 4.0)
	_drag_v = maxf(0.0, _drag_v - delta * 6.0)
	if mode == "slit" and _envelope_ready and is_instance_valid(_envelope):
		var tilt := Quaternion.from_euler(Vector3(_sway.y * 0.14, _sway.x * 0.26 + sin(_time * 0.9) * 0.03, sin(_time * 47.0) * 0.012 * _kick))
		_envelope.quaternion = _envelope.quaternion.slerp(_hand_q * tilt, 1.0 - exp(-delta * 9.0))
		_envelope.position = HAND + Vector3(sin(_time * 61.0) * 0.012 * _kick, sin(_time * 1.6) * 0.035, 0)
	if _hold >= 0.0 and _hold_card >= 0:
		_hold += delta
		var c: Card3D = _cards[_hold_card]
		var need: float = HOLD_TIME[c.rarity]
		var t := clampf(_hold / need, 0.0, 1.0)
		c.set_glow(0.6 + t * 2.2, TIER_COL[c.rarity - 1])
		c.pivot.position.x = sin(_time * 60.0) * 0.022 * t
		if c.rarity == 4:   # 누르는 동안 방이 어두워지고 눈들이 뜨기 시작한다
			_key.light_energy = KEY * lerpf(0.5, 0.06, t)
			_eye_flare = maxf(_eye_flare, t * 0.7)
		if _hold >= need:
			_hold = -1.0
			var hk := _hold_card
			_hold_card = -1
			c.pivot.position.x = 0
			flip(hk)
	# 예고(뒷면): II는 은빛이 옅게, III·IV는 제 색으로 숨 쉬며 떨린다(봉투에서 나오기 시작한 뒤부터)
	if mode == "flip" and _out:
		for i in _cards.size():
			var c: Card3D = _cards[i]
			if c.face_up or i == _hold_card:
				continue
			if c.rarity >= 3:
				c.pivot.rotation.z = sin(_time * 18.0 + i) * 0.012 * (c.rarity - 2)
				c.set_glow(0.55 + 0.35 * sin(_time * 3.0), TIER_COL[c.rarity - 1])
			elif c.rarity == 2:
				c.set_glow(0.2 + 0.1 * sin(_time * 2.0), TIER_COL[1])


# ------------------------------------------------------------------ 메인 구도의 물건(이름표·누르기)
## [이름, 화면에서 재는 자리, 반지름 px]. 앞에 있을수록 먼저 잡힌다.
func _zones() -> Array:
	var z: Array = []
	if _all_plaque.visible:
		z.append(["all", _all_plaque.global_position, 44.0])
	z.append(["open", STACK_AT + Vector3(-0.6, 1.2, -0.2), 100.0])
	z.append(["book", _book.global_position + Vector3(0, 0.3, 0), 112.0])
	z.append(["vault", SAFE_AT + Vector3(0, 0.9, 0), 62.0])
	z.append(["claims", CLAIM_AT + Vector3(0, 0.5, 0), 70.0])
	z.append(["climb", CLIMB_AT + Vector3(0, 0.5, 0), 86.0])
	z.append(["vip", VIP_AT + Vector3(0.7, 0.6, 0), 62.0])
	z.append(["climb", TOWER_AT + Vector3(0, 2.2, 0), 118.0])
	z.append(["climb", TOWER_AT + Vector3(0, 5.4, 0), 82.0])
	return z


func _zone_at(p: Vector2) -> Array:
	for z: Array in _zones():
		if screen_of(z[1]).distance_to(p) < float(z[2]):
			return z
	return []


func _tag_text(id: String) -> String:
	match id:
		"open":
			var n := MetaSave.envelopes().size()
			return Data.t("vip.tagPack", {"n": n}) if n > 0 else Data.t("vip.tagPackEmpty")
		"all":
			return Data.t("vip.tagAll")
		"book":
			return Data.t("vip.tagBook")
		"vault":
			return Data.t("vip.tagVault", {"n": MetaSave.chips()})
		"claims":
			return Data.t("vip.tagClaims", {"n": MetaSave.active_claims().size()})
		"vip":
			return Data.t("vip.tagVip", {"r": _roman(MetaSave.vip()), "n": MetaSave.chips()})
		"climb":
			return Data.t("vip.tagClimb")
	return ""


func _set_hot(id: String, z: Array = []) -> void:
	if id == _hot and id == "":
		return
	var changed := id != _hot
	_hot = id
	_tag.visible = id != ""
	if id == "":
		create_tween().tween_property(_hot_light, "light_energy", 0.0, 0.2)
		return
	var anchor: Vector3 = z[1]
	_tag.text = _tag_text(id)
	_tag.reset_size()
	var sp := screen_of(anchor)
	_tag.position = Vector2(clampf(sp.x - _tag.size.x * 0.5, 8, 1272 - _tag.size.x), clampf(sp.y - float(z[2]) - 30.0, 8, 640))
	if changed:
		_play("click")
		_hot_light.position = anchor + Vector3(0, 1.2, 1.6)
		create_tween().tween_property(_hot_light, "light_energy", 1.5, 0.18)


# ------------------------------------------------------------------ 봉인 뜯기
func _rarity(k: Variant) -> int:
	return int(Card3D.cards()[str(k)]["r"])


func start_open() -> void:
	if mode != "main":
		return
	if MetaSave.envelopes().is_empty():
		_play("deny")
		_main_tip()
		return
	_opened = MetaSave.open_envelope()
	# 좋은 카드가 끝 장에 오도록 등급 낮은 순으로 세운다
	var infos: Array = _opened["cards"]
	var order: Array = range(infos.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra := _rarity(infos[a]["k"])
		var rb := _rarity(infos[b]["k"])
		return ra < rb if ra != rb else a < b)
	var sorted: Array = []
	_top = 1
	for i: int in order:
		sorted.append(infos[i])
		_top = maxi(_top, _rarity(infos[i]["k"]))
	_opened["cards"] = sorted
	_tease = _top >= 3 and not quick and randf() < 0.4
	mode = "slit"
	_cut = 0.0
	_cracked = false
	_dealt = false
	_out = false
	_envelope_ready = false
	_envelope = _stack[0]
	_stack.remove_at(0)
	_fill_envelope()
	for i in _stack.size():   # 남은 봉투가 한 칸씩 앞으로
		create_tween().tween_property(_stack[i], "transform", _stack_pose(i), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_stack_badge.text = str(MetaSave.envelopes().size())
	_stack_badge.visible = MetaSave.envelopes().size() > 0
	_play("press")
	_set_cam(CAM_OPEN, 0.9)
	_hand_q = _face_cam_basis(HAND, 0.0).get_rotation_quaternion()
	var q0 := _envelope.quaternion
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_envelope, "position", HAND, 0.75)
	tw.tween_property(_envelope, "scale", Vector3.ONE * HAND_SCALE, 0.75)
	tw.tween_method(func(t: float) -> void: _envelope.quaternion = q0.slerp(_hand_q, t), 0.0, 1.0, 0.75)
	tw.chain().tween_callback(func() -> void: _envelope_ready = true)
	_dim_table(0.5, 0.8)
	set_tip(Data.t("vip.tipSlit"))


## 봉투 속에 카드 세 장을 미리 넣어 둔다(뚜껑이 들리면 V 틈으로 뒷면이 보인다). 봉투가 기울면 같이 기운다.
func _fill_envelope() -> void:
	_cards.clear()
	_card_info = _opened["cards"]
	_revealed = 0
	for i in _card_info.size():
		var c: Card3D = Card3D.make(_card_info[i]["k"])
		_envelope.add_child(c)
		c.scale = Vector3.ONE * (INSIDE_SCALE / HAND_SCALE)
		c.position = Vector3(0, -0.06, -0.012 - 0.004 * i)
		c.set_face(false)
		_cards.append(c)


## 밀랍을 잡아 끌어 올리는 길의 양 끝(화면 좌표): 밀랍에서 위 모서리 너머까지.
func _pull_ends() -> Array[Vector2]:
	return [screen_of(_envelope.tear_point(0.0)), screen_of(_envelope.tear_point(1.0))]


## 화면의 한 점에서 끌어 올리는 길까지의 거리.
func _pull_dist(p: Vector2) -> float:
	var e := _pull_ends()
	var ab := e[1] - e[0]
	var t := clampf((p - e[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (e[0] + ab * t).distance_to(p)


func _leak_col() -> Color:
	return TIER_COL[1] if _tease else TIER_COL[_top - 1]


func _apply_cut(v: float) -> void:
	_cut = clampf(v, 0.0, 1.0)
	_envelope.set_cut(_cut)
	# 금이 간 동안은 틈으로 가늘게, 뚜껑이 열릴수록 환하게 샌다
	_envelope.set_leak((0.3 + 0.5 * _cut) if _cut > 0.02 else 0.0, _leak_col())
	if not _cracked and _cut >= Env3D.CRACK_AT:   # 밀랍이 둘로 갈라지고 뚜껑이 튀어 오른다
		_cracked = true
		_play("click")
		_kick = 1.0
		burst("shards", screen_of(_envelope.seal_point()), 12, 14.0, 2.0, 150.0)
		burst("spark_ally", screen_of(_envelope.seal_point()), 8, 20.0, 2.0, 110.0)


func set_cut(v: float) -> void:
	if mode != "slit":
		return
	var before := _cut
	_apply_cut(maxf(_cut, v))
	if _cut > before + 0.01:
		var p := screen_of(_envelope.tear_point(_cut if _cracked else 0.0))
		_kick = maxf(_kick, 0.75 if not _cracked else 0.45)
		burst("spark_ally", p, 2, 6.0, 2.0, 80.0)
		if randf() < 0.4:
			fx("ember", p + Vector2(0, -4), 2.0, Vector2(randf_range(-20, 20), -50))
		if int(_cut * 9.0) != int(before * 9.0):
			_play("tick")
	if _cut >= 0.985:
		finish_cut()


func finish_cut() -> void:
	if mode != "slit":
		return
	mode = "flip"
	set_tip("")
	var clean := _cut >= 0.97
	if _cut < 1.0:   # 남은 만큼은 저절로 갈라지고 젖혀진다
		var rip := create_tween()
		rip.tween_method(_apply_cut, _cut, 1.0, 0.05 + 0.3 * (1.0 - _cut)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await rip.finished
	_envelope.spring_open()
	_play("pack_open")
	_kick = 1.0
	var mp := screen_of(_envelope.mouth())
	burst("spark_ally", mp, 18, 140.0, 2.0, 120.0)
	burst("poof", mp, 5, 120.0, 3.0, 30.0)
	if clean:
		MetaSave.add_chips(int(MetaSave.rules()["chips"]["clean_open"]))
		_chip_label.text = str(MetaSave.chips())
		fx("coin", screen_of(_envelope.tear_point(1.0)), 3.0, Vector2(0, -40))
	# 새는 빛: 가장 좋은 카드의 등급 색으로 터진다. 승격 연출이면 은빛에서 한 박자 늦게 제 색으로 치솟는다
	if _tease:
		_leak_flare(TIER_COL[1], 1.1)
		await get_tree().create_timer(0.42).timeout
		_tease = false
		_play("twinkle")
		_kick = 1.0
	var col: Color = TIER_COL[_top - 1]
	_leak_flare(col, 1.0 + 0.35 * (_top - 2))
	if _top >= 3:
		_flash_screen(col, 0.16 + 0.12 * (_top - 3))
		_eyes_flare(0.5 if _top == 3 else 1.2)
		burst("soul" if _top == 3 else "ember", mp, 14, 90.0, 3.0, 70.0)
		_play("summon")
	if _top == 4:
		burst("poof", mp + Vector2(0, -30), 6, 130.0, 3.0, 40.0)
		_dim_table(0.72, 0.4)
	await get_tree().create_timer(0.2 if quick else (0.34 + 0.14 * (_top - 2))).timeout
	_deal()


func _leak_flare(col: Color, peak: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _envelope.set_leak(v, col), peak * 1.7, peak, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 카드 세 장이 봉투 입구에서 한 장씩 밀려 올라와 부채꼴로 선다(끝 장이 가장 좋은 카드).
func _deal() -> void:
	_out = true
	var xs := [-2.55, 0.0, 2.55]
	var envl := _envelope
	var pb := envl.global_basis.orthonormalized()
	for i in _cards.size():
		var c: Card3D = _cards[i]
		c.reparent(_vp)          # 봉투에서 꺼낸다(자리는 그대로)
		c.scale = Vector3.ONE * INSIDE_SCALE
		c.quaternion = pb.get_rotation_quaternion()
		var rise := c.global_position + pb.y * 2.5
		var target := Vector3(xs[i], 2.05 + absf(i - 1) * -0.12, 3.1 + absf(i - 1) * -0.15)
		var q0 := c.quaternion
		var q1 := _face_cam_basis(target, (i - 1) * -0.07).get_rotation_quaternion()
		var wait := 0.05 + i * 0.17
		var tw := create_tween()
		tw.tween_interval(wait)
		tw.tween_callback(func() -> void:
			_play("click")
			burst("spark_ally", screen_of(envl.mouth()), 4, 30.0, 2.0, 90.0))
		tw.tween_property(c, "global_position", rise, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "global_position", target, 0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(c, "scale", Vector3.ONE * 0.68, 0.46)
		tw.parallel().tween_method(func(t: float) -> void: c.quaternion = q0.slerp(q1, t), 0.0, 1.0, 0.46)
	# 빈 봉투는 빛이 꺼지며 아래로 빠진다
	var out := create_tween()
	out.tween_interval(0.7)
	out.tween_method(func(v: float) -> void: envl.set_leak(v, TIER_COL[_top - 1]), 1.0, 0.0, 0.3)
	out.parallel().tween_property(envl, "position", HAND + Vector3(0, -4.6, 0.9), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	out.tween_callback(envl.queue_free)
	_envelope_ready = false
	await get_tree().create_timer(1.15).timeout
	_dealt = true
	var forced := Data.t("vip.tipForced") if _opened.get("forced", false) else ""
	set_tip(Data.t("vip.tipFlipHi" if _top >= 3 else "vip.tipFlip") + forced)


func _face_cam_basis(at: Vector3, roll: float, cam: Variant = null) -> Basis:
	var cam_pos: Vector3 = CAM_OPEN[0] if cam == null else cam
	var t := Transform3D.IDENTITY.translated(at).looking_at(cam_pos, Vector3.UP)
	var b := t.basis.rotated(t.basis.y.normalized(), PI)
	return b.rotated(b.z.normalized(), roll)


func _dim_table(v: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_key, "light_energy", KEY * (1.0 - v), dur)


func press_card(i: int) -> void:
	if mode != "flip" or not _dealt or i < 0 or i >= _cards.size():   # 봉투에서 다 나온 뒤에만 뒤집는다
		return
	var c: Card3D = _cards[i]
	if c.face_up:
		return
	if c.rarity >= 3:
		_hold = 0.0
		_hold_card = i
		_play("hold")
	else:
		flip(i)


func release_card() -> void:
	if _hold_card >= 0:
		var c: Card3D = _cards[_hold_card]
		c.pivot.position.x = 0
		if c.rarity == 4:
			_dim_table(0.5, 0.3)
	_hold = -1.0
	_hold_card = -1


func flip(i: int) -> void:
	var c: Card3D = _cards[i]
	if c.face_up:
		return
	c.set_glow(0.0)
	c.pivot.rotation.z = 0.0
	c.flip(0.42 if c.rarity < 3 else 0.6)
	_revealed += 1
	var p := screen_of(c.global_position)
	_play("hold" if c.rarity < 3 else "summon")
	if c.rarity == 1:
		burst("spark_ally", p, 8, 50.0, 2.0, 90.0)
	elif c.rarity == 2:
		burst("spark_ally", p, 16, 70.0, 2.0, 130.0)
		_flash_screen(TIER_COL[1], 0.05, 0.3)
	elif quick and c.rarity == 3:
		burst("soul", p, 12, 90.0, 3.0, 60.0)
		burst("spark_ally", p, 14, 70.0, 2.0, 120.0)
	else:
		_flash_screen(TIER_COL[c.rarity - 1], 0.22 if c.rarity == 3 else 0.5, 0.6)
		_eyes_flare(0.6 if c.rarity == 3 else 1.6)
		await get_tree().create_timer(0.3).timeout
		await showcase(i)
		return
	await get_tree().create_timer(0.4).timeout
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
	var seal := c.rarity == 4 and not quick
	var cam_at: Vector3 = CAM_SEAL[0] if seal else CAM_OPEN[0]
	var at := Vector3(0, 9.9, 15.6) if seal else Vector3(0, 3.55, 4.3)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "global_position", at, 0.7)
	var b := _face_cam_basis(at, 0.0, cam_at)
	_rays.scale = Vector3.ONE * (1.7 if seal else 1.0)
	if seal:   # 탑이 제자리로 돌아오고, 카드가 그 앞에 크게 뜬다
		_set_cam(CAM_SEAL, 0.9, false)
		var ts := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		ts.tween_property(_center, "position", TOWER_AT, 0.9)
		ts.tween_property(c, "scale", Vector3.ONE * 1.02, 0.7)
		ts.tween_property(self, "_eye_hold", 1.3, 0.9)
	var q0 := c.quaternion
	tw.tween_method(func(t: float) -> void: c.quaternion = q0.slerp(b.get_rotation_quaternion(), t), 0.0, 1.0, 0.7)
	for k in _cards.size():
		if k != i:
			(_cards[k] as Card3D).set_dim(0.6)
	_rays.global_position = at + (cam_at - at).normalized() * -1.5
	_rays.look_at(cam_at)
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
	twr.tween_method(func(t: float) -> void: rm.set_shader_parameter("strength", t), 0.0, 0.55 if c.rarity == 3 else (0.6 if seal else 0.9), 0.8)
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
	if _eye_hold > 0.0:
		create_tween().tween_property(self, "_eye_hold", 0.0, 0.6)
		_set_cam(CAM_OPEN, 0.7)
	var rm := _rays.material_override as ShaderMaterial
	var sm := _sigil.material_override as ShaderMaterial
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var home: Transform3D = c.get_meta("home")
	tw.tween_property(c, "global_position", home.origin, 0.6)
	tw.tween_property(c, "scale", c.get_meta("home_scale"), 0.6)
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
		var more := not MetaSave.envelopes().is_empty() and not quick
		set_tip((Data.t("vip.tipShred", {"n": gain}) if gain > 0 else "") + (Data.t("vip.tipTemper", {"n": tempered}) if tempered > 0 else "")
			+ Data.t("vip.tipFile") + (Data.t("vip.tipNextPack") if more else ""))
		_next.visible = more
		_next.reset_size()
		_next.position = Vector2(1240 - _next.size.x, 610)
		if quick:
			await get_tree().create_timer(0.8).timeout
			to_binder()


func _page_title(id: String) -> String:
	for p: Dictionary in MetaSave.pages()["pages"]:
		if p["id"] == id:
			return p["title"]
	return id


## 펼친 카드 → 마도서로 날아가 꽂힘. next면 테이블로 돌아가지 않고 바로 다음 봉투를 집는다.
func to_binder(next: bool = false) -> void:
	if mode != "done":
		return
	mode = "busy"
	set_tip("")
	_next.visible = false
	_banner_hide()
	next = next and not MetaSave.envelopes().is_empty()
	var book_pos := _book.global_position + Vector3(0, 0.4, 0.2)
	for i in _cards.size():
		var c: Card3D = _cards[i]
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "global_position", book_pos, 0.6).set_delay(i * 0.12)
		tw.tween_property(c, "scale", Vector3.ONE * 0.12, 0.6).set_delay(i * 0.12)
		tw.tween_property(c, "rotation", _book_home.basis.get_euler() + Vector3(-PI / 2, 0, 0), 0.6).set_delay(i * 0.12)
	if not next:
		_set_cam(CAM_MAIN, 1.0)
		_dim_table(0.0, 0.8)
	await get_tree().create_timer(0.95).timeout
	burst("spark_ally", screen_of(book_pos), 20, 60.0, 2.0, 120.0)
	var by := _book_home.origin.y
	var tb := create_tween()
	tb.tween_property(_book, "position:y", by + 0.22, 0.12)
	tb.tween_property(_book, "position:y", by, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_book.refresh()
	_refresh_table()
	_play("coin")
	mode = "main"
	_main_tip()
	if next:
		start_open()


# ------------------------------------------------------------------ 마도서
func open_book() -> void:
	if mode != "main":
		return
	mode = "book"
	_book_tip()
	for r in _book_rest:
		r.visible = false
	_set_cam(CAM_BOOK, 1.0)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_book, "position", Vector3(0, 0.02, 0.45), 0.9)
	tw.tween_property(_book, "rotation", Vector3.ZERO, 0.9)
	tw.tween_property(_book, "scale", Vector3.ONE, 0.9)
	_dim_table(0.2, 0.8)
	await tw.finished
	burst("spark_ally", screen_of(Vector3(0, 0.4, 0.8)), 12, 200.0, 2.0, 40.0)


func close_book() -> void:
	if mode != "book" or _book.turning:
		return
	mode = "busy"
	set_tip("")
	_set_cam(CAM_MAIN, 1.0)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_book, "transform", _book_home, 0.9)
	_dim_table(0.0, 0.8)
	await tw.finished
	for r in _book_rest:
		r.visible = true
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
	_banner_show(Data.t("vip.vault"), Data.t("vip.vaultSub", {"n": MetaSave.chips()}), 22.0)
	for i in SUITS.size():
		var suit: String = SUITS[i]
		var n := Node3D.new()
		var e: Env3D = Env3D.make(suit)
		n.add_child(e)
		e.scale = Vector3.ONE * 0.52
		e.position.y = 0.3
		var lb := Label3D.new()
		lb.text = "%d" % MetaSave.price(suit)
		lb.font = UI.FONT_NUM
		lb.font_size = 96
		lb.pixel_size = 0.006
		lb.modulate = Color(1.0, 0.84, 0.5)
		lb.outline_size = 14
		lb.outline_modulate = Color(0.05, 0.03, 0.02)
		lb.position = Vector3(0, -0.92, 0.1)
		n.add_child(lb)
		var nm := Label3D.new()
		nm.text = MetaSave.rules()["envelope"]["label"][suit]
		nm.font = UI.FONT_TITLE
		nm.font_size = 56
		nm.pixel_size = 0.005
		nm.modulate = Color(0.9, 0.82, 0.66)
		nm.outline_size = 10
		nm.outline_modulate = Color(0.05, 0.03, 0.02)
		nm.position = Vector3(0, -1.38, 0.1)
		n.add_child(nm)
		var at := Vector3(-3.15 + i * 2.1, 1.55, 3.3)
		_vp.add_child(n)
		var home := Transform3D(_face_cam_basis(at, 0.0), at)
		n.global_transform = Transform3D(Basis.from_euler(Vector3(-0.3, -0.4, 0)).scaled(Vector3.ONE * 0.2), SAFE_AT + Vector3(0, 1.2, 0.6))
		var q0 := n.quaternion
		var q1 := home.basis.get_rotation_quaternion()
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position", at, 0.6).set_delay(0.1 + i * 0.08)
		tw.tween_property(n, "scale", Vector3.ONE * 0.86, 0.6).set_delay(0.1 + i * 0.08)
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
	var fly: Env3D = Env3D.make(suit)
	_vp.add_child(fly)
	fly.global_transform = (n.get_child(0) as Node3D).global_transform
	var home := _stack_pose(mini(_stack.size(), 4))
	var top := home.origin
	var q0 := fly.quaternion
	var q1 := home.basis.get_rotation_quaternion()
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(fly, "global_position", top, 0.55)
	tw.tween_property(fly, "scale", Vector3.ONE * ENV_SCALE, 0.55)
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
		tw.tween_property(n, "position", SAFE_AT + Vector3(0, 1.2, 0.6), 0.35)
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
		while not _dealt:
			await get_tree().process_frame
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
	var pp := screen_of(TOWER_AT + Vector3(0, 0.6, 1.9))
	burst("spark_ally", pp, 24, 160.0, 2.0, 120.0)
	burst("ember", pp, 14, 120.0, 3.0, 60.0)
	_eyes_flare(0.8)
	_set_cam(CAM_CLIMB, 1.3, false)
	_dim_table(0.45, 1.2)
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
	var cp := screen_of(VIP_AT + Vector3(0, 0.7, 0))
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
		burst("spark_ally", screen_of(STACK_AT + Vector3(-0.8, 1.4, 0)), 20, 80.0, 2.0, 100.0)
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
	if str(u.get("kind", "")) == "demon":   # 뒤에 선 실루엣들의 눈이 번뜩이고, 풀린 악마는 눈에 빛이 남는다
		_light_eyes()
		_eyes_flare(1.4)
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
	tw.tween_property(_receipt, "global_position", VIP_AT + Vector3(0.8, 0.3, 0), 0.6)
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
		_mouse = mb.position
		if mb.pressed:
			_press(mb.position)
		else:
			if _drag and mode == "slit" and _envelope_ready:
				if _cut > Env3D.CRACK_AT and _drag_v > 1.6:   # 빠르게 끌어 올리다 놓으면 끝까지 젖혀진다
					finish_cut()
				elif _cut < 0.02 and mb.position.distance_to(_press_at) < 10.0 and screen_of(_envelope.global_position).distance_to(mb.position) < 190.0:
					finish_cut()   # 끌지 않고 봉투를 그냥 누르면 즉시 개봉
			_drag = false
			release_card()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		_mouse = mm.position
		if mode == "main":
			var z := _zone_at(mm.position)
			_set_hot("" if z.is_empty() else str(z[0]), z)
		elif _drag and mode == "slit" and _envelope_ready:
			# 밀랍을 잡고 위로 끌어 올리는 만큼 열린다(길에서 조금 벗어나도 따라온다)
			var e := _pull_ends()
			var ab := e[1] - e[0]
			var t := clampf((mm.position - e[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var near := (e[0] + ab * t).distance_to(mm.position) < 110.0
			if near and t <= _cut + 0.45 and t > _cut:
				_drag_v = maxf(_drag_v, (t - _cut) / maxf(get_process_delta_time(), 0.004) * 0.25)
				set_cut(t)


func _press(p: Vector2) -> void:
	match mode:
		"main":
			var z := _zone_at(p)
			match "" if z.is_empty() else str(z[0]):
				"all":
					open_all()
				"open":
					start_open()
				"book":
					open_book()
				"vault":
					open_vault()
				"climb":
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
			_drag_v = 0.0
			_press_at = p
		"flip":
			for i in _cards.size():
				if screen_of(_cards[i].global_position).distance_to(p) < 95:
					press_card(i)
					return
		"show":
			end_showcase()
		"done":
			to_binder(_next.visible and Rect2(_next.position, _next.size).grow(8).has_point(p))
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
	if ev.is_pressed() and (ev as InputEventKey).keycode == KEY_SPACE and mode == "done":
		to_binder(true)
	elif ev.is_pressed() and (ev as InputEventKey).keycode == KEY_SPACE and mode == "flip" and _dealt:
		for i in _cards.size():
			if not _cards[i].face_up and _cards[i].rarity < 3:
				flip(i)
	elif ev.is_pressed() and (ev as InputEventKey).keycode == KEY_ESCAPE and mode == "book":
		close_book()
	elif ev.is_pressed() and (ev as InputEventKey).keycode == KEY_ESCAPE and mode == "vault":
		close_vault()
