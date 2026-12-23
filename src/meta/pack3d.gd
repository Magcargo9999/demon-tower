extends Node3D
## 포일 카드팩 한 개(3D). 앞면은 +Z. 개봉선을 따라 왼쪽에서 오른쪽으로 뜯는다(set_cut 0~1).
## 그림은 tools/make_cards.py pack()이 구운 pack_<무늬>(.png/_m/_n), 재질은 shaders/pack.gdshader.
## 몸통·뜯는 띠·뒤판 세 겹이고, 입구에는 등급 색으로 새는 빛(leak)이 있다.

const PACK := preload("res://src/meta/shaders/pack.gdshader")
const SHAFT := preload("res://src/meta/shaders/shaft.gdshader")
const Card3D := preload("res://src/meta/card3d.gd")

const SIZE := Vector2(2.5, 4.0)
const TEAR_V := 150.0 / 1024.0       # make_cards.py PK_TEAR / PKH
const LINE_KEY := "vip.packLine"     # 팩 앞면에 구워 넣는 글귀(strings.json, make_cards.py pack이 읽는다)

var suit := "spade"
var cut := 0.0
var body: MeshInstance3D
var strip: MeshInstance3D
var back: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _leak: MeshInstance3D
var _halo: MeshInstance3D


static func make(s: String) -> Node3D:
	var p: Node3D = new()
	p.setup(s)
	return p


func _mat(part: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PACK
	m.set_shader_parameter("albedo_tex", Card3D.tex("pack_" + suit))
	m.set_shader_parameter("mat_tex", Card3D.tex("pack_" + suit + "_m"))
	m.set_shader_parameter("normal_tex", Card3D.tex("pack_" + suit + "_n"))
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("tear_v", TEAR_V)
	m.set_shader_parameter("size", SIZE)
	_mats.append(m)
	return m


func _sheet(part: int, sub: int) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = SIZE
	pm.subdivide_width = sub
	pm.subdivide_depth = maxi(1, sub / 4)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = _mat(part)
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
	back = _sheet(2, 1)
	back.position.z = -0.03
	body = _sheet(0, 12)
	strip = _sheet(1, 48)
	strip.position.z = 0.002
	# 입구에서 위로 퍼지는 빛(위가 넓게: 빛기둥 네모를 뒤집어 쓴다)
	_leak = _light(0, Vector2(3.6, 4.4))
	_leak.rotation.z = PI
	_leak.position = Vector3(0, tear_y() + 2.0, -0.015)
	_halo = _light(1, Vector2(4.2, 1.9))
	_halo.position = Vector3(0, tear_y() + 0.1, 0.03)


## 개봉선의 높이(로컬 y).
func tear_y() -> float:
	return (0.5 - TEAR_V) * SIZE.y


## 개봉선 위의 한 점(t 0 왼쪽 ~ 1 오른쪽, 전역 좌표).
func tear_point(t: float) -> Vector3:
	return global_transform * Vector3((t - 0.5) * SIZE.x, tear_y(), 0.02)


func mouth() -> Vector3:
	return tear_point(0.5)


func set_cut(v: float) -> void:
	cut = clampf(v, 0.0, 1.0)
	for m in _mats:
		m.set_shader_parameter("cut", cut)


func set_puff(v: float) -> void:
	_mats[1].set_shader_parameter("puff", v)


func set_dim(v: float) -> void:
	for m in _mats:
		m.set_shader_parameter("dim", v)


## 틈에서 새는 빛. v 0이면 끈다.
func set_leak(v: float, col: Color) -> void:
	_leak.visible = v > 0.001
	_halo.visible = v > 0.001
	(_leak.material_override as ShaderMaterial).set_shader_parameter("strength", v * 0.3)
	(_leak.material_override as ShaderMaterial).set_shader_parameter("col", col)
	(_halo.material_override as ShaderMaterial).set_shader_parameter("strength", v * 0.5)
	(_halo.material_override as ShaderMaterial).set_shader_parameter("col", col)
	for m in _mats:
		m.set_shader_parameter("glow", v)
		m.set_shader_parameter("glow_col", col)


## 다 뜯긴 띠가 떨어져 날아간다.
func drop_strip() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(strip, "position", strip.position + Vector3(1.9, 1.5, 0.9), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(strip, "rotation", Vector3(0.5, 0.7, -1.3), 0.55)
	tw.tween_property(strip, "scale", Vector3.ONE * 0.01, 0.3).set_delay(0.35)
	tw.chain().tween_callback(func() -> void: strip.visible = false)
