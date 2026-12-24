extends Node3D
## 밀랍으로 봉한 계약 봉투 한 통(3D, 가로로 긴 봉투). 앞면은 +Z.
## 밀랍 봉인을 잡아 위로 끌어 올리면(set_cut 0~1) 먼저 밀랍에 금이 가고, 둘로 갈라진 뒤 뚜껑이 손을 따라 젖혀진다.
## 그림은 tools/make_cards.py envelope()·seal()이 구운 env_<무늬>·seal_<무늬>(.png/_m/_n), 재질은 shaders/envelope.gdshader.
## 뒤판·앞판·뚜껑·밀랍 두 쪽으로 되어 있고, 속에는 등급 색으로 새는 빛(leak)이 있다.

const ENVELOPE := preload("res://src/meta/shaders/envelope.gdshader")
const SHAFT := preload("res://src/meta/shaders/shaft.gdshader")
const Card3D := preload("res://src/meta/card3d.gd")

const SIZE := Vector2(3.82, 2.6)
const APEX_V := 0.52           # 뚜껑 꼭짓점 높이(위에서, 비율). make_cards.py EN_APEX
const SEAL := 0.92             # 밀랍 네모 한 변
const CRACK_AT := 0.26         # 이만큼 끌어 올리면 밀랍이 둘로 갈라진다(그 전에는 금만 간다)
const REACH := 0.9             # 끌어 올리는 길이 위 모서리보다 이만큼 더 올라간다
const OPEN_MAX := 3.3          # 다 젖혀진 뚜껑의 각(라디안). 반 바퀴보다 조금 더 넘어가야 올라오는 카드 뒤에 선다

var suit := "spade"
var cut := 0.0
var _mats: Array[ShaderMaterial] = []
var _leak: MeshInstance3D
var _halo: MeshInstance3D
var _open := 0.0               # 지금 뚜껑 각
var _want := 0.0               # 손이 가리키는 뚜껑 각(따라간다)
var _glow := 0.0
var _glow_col := Color(1, 1, 1)


static func make(s: String) -> Node3D:
	var p: Node3D = new()
	p.setup(s)
	return p


func _mat(part: int, tname: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ENVELOPE
	m.set_shader_parameter("albedo_tex", Card3D.tex(tname))
	m.set_shader_parameter("mat_tex", Card3D.tex(tname + "_m"))
	m.set_shader_parameter("normal_tex", Card3D.tex(tname + "_n"))
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("apex_v", APEX_V)
	m.set_shader_parameter("size", SIZE)
	_mats.append(m)
	return m


func _sheet(part: int, rows: int, z: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = SIZE
	pm.subdivide_depth = rows
	pm.center_offset = Vector3(0, 0, z)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _mat(part, "env_" + suit)
	add_child(mi)
	return mi


func _seal(part: int, z: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(SEAL, SEAL)
	pm.subdivide_depth = 6
	pm.center_offset = Vector3(0, seal_y(), z)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _mat(part, "seal_" + suit)
	(mi.material_override as ShaderMaterial).set_shader_parameter("normal_depth", 2.2)
	add_child(mi)
	return mi


func _light(mode: int, size: Vector2) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = SHAFT
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("strength", 0.0)
	m.set_shader_parameter("noise_tex", load("res://assets/processed/meta/smoke_noise.png"))
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi


func setup(s: String) -> void:
	suit = s
	_sheet(2, 1, -0.03)            # 뒤판
	_sheet(0, 1, 0.0)              # 앞판
	_sheet(1, 20, 0.0)             # 뚜껑(높이는 셰이더가 정한다)
	_seal(3, 0.034)                # 봉투에 남는 밀랍 반쪽
	_seal(4, 0.022)                # 뚜껑을 따라가는 밀랍 반쪽(뚜껑 면에서 뜬 높이)
	# 입구에서 위로 퍼지는 빛(위가 넓게: 빛기둥 네모를 뒤집어 쓴다)과 틈에 고이는 빛
	_leak = _light(0, Vector2(4.6, 4.4))
	_leak.rotation.z = PI
	_leak.position = Vector3(0, SIZE.y * 0.5 + 1.9, -0.02)
	_halo = _light(1, Vector2(4.4, 2.6))
	set_process(false)


func _process(delta: float) -> void:
	_set_open(lerpf(_open, _want, 1.0 - exp(-delta * 24.0)))
	if absf(_open - _want) < 0.002:
		_set_open(_want)
		set_process(false)


## 밀랍 자리의 높이(로컬 y).
func seal_y() -> float:
	return (0.5 - APEX_V) * SIZE.y


## 끌어 올리는 길 위의 한 점(t 0 밀랍 ~ 1 위 모서리 너머, 전역 좌표).
func tear_point(t: float) -> Vector3:
	return global_transform * Vector3(0, lerpf(seal_y(), SIZE.y * 0.5 + REACH, t), 0.06)


func seal_point() -> Vector3:
	return tear_point(0.0)


## 봉투 입구(위 모서리 가운데).
func mouth() -> Vector3:
	return global_transform * Vector3(0, SIZE.y * 0.5, 0.0)


func set_cut(v: float) -> void:
	cut = clampf(v, 0.0, 1.0)
	var crack := clampf(cut / CRACK_AT, 0.0, 1.0)
	for m in _mats:
		m.set_shader_parameter("crack", crack)
	if cut < CRACK_AT:     # 밀랍이 버티는 동안은 뚜껑 끝이 살짝 들리기만 한다
		_want = crack * 0.07
	else:                  # 갈라진 뒤로는 뚜껑 끝이 손 높이를 그대로 따라온다
		var len := APEX_V * SIZE.y
		var y := lerpf(-len, REACH, cut)
		_want = acos(clampf(-y / len, -1.0, 1.0))
	set_process(true)


func _set_open(a: float) -> void:
	_open = a
	for m in _mats:
		m.set_shader_parameter("open", a)
	_lights()


func set_dim(v: float) -> void:
	for m in _mats:
		m.set_shader_parameter("dim", v)


## 속에서 새는 빛. v 0이면 끈다. 금이 간 동안은 밀랍 둘레에만 고이고, 뚜껑이 열릴수록 위로 솟는다.
func set_leak(v: float, col: Color) -> void:
	_glow = v
	_glow_col = col
	for m in _mats:
		m.set_shader_parameter("glow", v)
		m.set_shader_parameter("glow_col", col)
	_lights()


func _lights() -> void:
	var on := _glow > 0.001
	var k := clampf(_open / 2.3, 0.0, 1.0)
	_leak.visible = on and k > 0.3
	_halo.visible = on
	if not on:
		return
	(_leak.material_override as ShaderMaterial).set_shader_parameter("strength", _glow * 0.3 * smoothstep(0.3, 1.0, k))
	(_leak.material_override as ShaderMaterial).set_shader_parameter("col", _glow_col)
	(_halo.material_override as ShaderMaterial).set_shader_parameter("strength", _glow * lerpf(0.3, 0.16, k))
	(_halo.material_override as ShaderMaterial).set_shader_parameter("col", _glow_col)
	_halo.position = Vector3(0, lerpf(seal_y(), SIZE.y * 0.5 - 0.1, k), 0.07)
	_halo.scale = Vector3.ONE * lerpf(0.42, 0.9, k)


## 끝까지 끌어 올렸다: 뚜껑이 튕기듯 활짝 젖혀진다.
func spring_open() -> void:
	set_process(false)
	_want = OPEN_MAX
	var tw := create_tween()
	tw.tween_method(_set_open, _open, OPEN_MAX, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
