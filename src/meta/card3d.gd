extends Node3D
## 하우스 트럼프 한 장(3D). 앞면은 +Z, 뒷면은 -Z. 뒤집기는 pivot을 Y축으로 돌린다.
## 재질은 tools/make_cards.py가 구운 card_<키>(.png/_m/_n)를 foil 셰이더로 읽는다.

const FOIL := preload("res://src/meta/shaders/foil.gdshader")
const DIR := "res://assets/processed/cards/"
const SIZE := Vector2(2.5, 3.5)

static var _tex: Dictionary = {}
static var _cards: Dictionary = {}

var key := ""
var rarity := 1
var pivot: Node3D
var front_mat: ShaderMaterial
var back_mat: ShaderMaterial
var face_up := false


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".png") as Texture2D
	return _tex[name]


static func cards() -> Dictionary:
	if _cards.is_empty():
		_cards = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards.json"))
	return _cards


static func foil(name: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FOIL
	m.set_shader_parameter("albedo_tex", tex(name))
	m.set_shader_parameter("mat_tex", tex(name + "_m"))
	m.set_shader_parameter("normal_tex", tex(name + "_n"))
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func quad(size: Vector2, mat: Material) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	return mi


static func make(k: String) -> Node3D:
	var c: Node3D = new()
	c.setup(k)
	return c


func setup(k: String) -> void:
	key = k
	rarity = int((cards().get(k, {}) as Dictionary).get("r", 1))
	pivot = Node3D.new()
	add_child(pivot)
	front_mat = foil("card_" + k, {"holo_strength": 1.2 if rarity == 3 else 0.6})
	back_mat = foil("card_back")
	var f := quad(SIZE, front_mat)
	f.position.z = 0.008
	pivot.add_child(f)
	var b := quad(SIZE, back_mat)
	b.position.z = -0.008
	b.rotation.y = PI
	pivot.add_child(b)
	var edge := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(SIZE.x - 0.1, SIZE.y - 0.1, 0.014)
	edge.mesh = box
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.08, 0.06, 0.05) if rarity < 4 else Color(0.55, 0.4, 0.15)
	em.metallic = 0.6 if rarity == 4 else 0.0
	em.roughness = 0.5
	edge.material_override = em
	pivot.add_child(edge)
	set_face(false)


func set_face(up: bool) -> void:
	face_up = up
	pivot.rotation.y = 0.0 if up else PI


func set_glow(v: float, col: Color = Color(1.0, 0.75, 0.35)) -> void:
	back_mat.set_shader_parameter("glow", v)
	back_mat.set_shader_parameter("glow_col", col)


func set_gild(v: float) -> void:
	front_mat.set_shader_parameter("gild", v)


func set_dim(v: float) -> void:
	front_mat.set_shader_parameter("dim", v)
	back_mat.set_shader_parameter("dim", v)


## 뒤집기: 살짝 들리며 반 바퀴. 끝나면 face_up.
func flip(t: float = 0.55) -> Tween:
	var tw := create_tween()
	var from := pivot.rotation.y
	var to := from - PI
	tw.set_parallel(true)
	tw.tween_property(pivot, "rotation:y", to, t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "position:z", 0.9, t * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(pivot, "position:z", 0.0, t * 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	face_up = true
	return tw
