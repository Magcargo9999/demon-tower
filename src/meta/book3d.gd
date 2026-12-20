extends Node3D
## LXXII 마도서(3D). 책등은 Z축(원점), 오른쪽 면은 +X, 왼쪽 면은 -X.
## 가죽 표지 + 금칠한 책배(두께) + 가운데로 살짝 휘어 들어가는 면 + 넘어가는 한 장(휘며 돈다).
## 면 그림은 tools/make_cards.py가 구운 page_<id>(카드 없음)·page_<id>_full(카드 찍힘).
## 펼친 면 위의 카드는 진짜 3D 카드(card3d.gd)라 빛을 받는다. 넘어가는 동안만 찍힌 그림으로 바꾼다.

const Card3D := preload("res://src/meta/card3d.gd")
const SHEET := preload("res://src/meta/shaders/sheet.gdshader")
const FOIL := preload("res://src/meta/shaders/foil.gdshader")

const PW := 3.6          # 한 면 너비
const PD := 4.93         # 한 면 높이(책 위아래)
const T := 0.32          # 한쪽 종이 두께
const BOARD := 0.07      # 표지 두께
const TEX_W := 760.0
const TEX_H := 1040.0
const SLOT_W := 176.0
const SEG := 36

var book: Dictionary
var spread := 0
var opened := 0.0        # 0 덮임 ~ 1 펼침
var _hinge: Node3D
var _left_block: MeshInstance3D
var _bt := 0.2
var _right_block: MeshInstance3D
var _left_page: MeshInstance3D
var _right_page: MeshInstance3D
var _sheet: MeshInstance3D
var _sheet_mat: ShaderMaterial
var _cards_l: Array = []
var _cards_r: Array = []
var _ribbons: Array[Node3D] = []
var turning := false
var _turn_t := 0.0


func _ready() -> void:
	book = JSON.parse_string(FileAccess.get_file_as_string("res://data/binder_demo.json"))
	_build()
	set_open(0.0)


func _leather() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = Card3D.tex("leather")
	m.normal_enabled = true
	m.normal_texture = Card3D.tex("leather_n")
	m.normal_scale = 1.4
	m.roughness = 0.62
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	return m


func _edge_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = Card3D.tex("page_edge")
	m.metallic = 0.55
	m.roughness = 0.38
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(6, 6, 6)
	return m


func _box(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## 면의 높이: 책등 쪽으로 휘어 내려간다(x = 책등에서 거리).
static func page_y(x: float) -> float:
	var ax := absf(x)
	return T + BOARD - 0.16 * exp(-ax / 0.32)


func _page_mesh(side: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEG:
		var a := float(i) / SEG
		var b := float(i + 1) / SEG
		var quad := [[a, 0.0], [b, 0.0], [b, 1.0], [a, 0.0], [b, 1.0], [a, 1.0]]
		if side < 0:
			quad = [[a, 0.0], [b, 1.0], [b, 0.0], [a, 0.0], [a, 1.0], [b, 1.0]]
		for q in quad:
			var u: float = q[0]
			var v: float = q[1]
			var x: float = u * PW if side > 0 else -PW + u * PW
			var dist: float = x if side > 0 else -x
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, page_y(dist), (v - 0.5) * PD))
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func _build() -> void:
	var lea := _leather()
	var edge := _edge_mat()
	# 뒤표지 판(아래), 책등
	_box(Vector3(PW + 0.25, BOARD, PD + 0.3), lea, Vector3(PW / 2.0 + 0.12, BOARD / 2.0, 0))
	var spine := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = PD + 0.3
	spine.mesh = cyl
	spine.material_override = lea
	spine.rotation.x = PI / 2
	spine.position = Vector3(0, 0.12, 0)
	spine.scale = Vector3(1, 1, 0.5)
	add_child(spine)
	var bt := page_y(0.35) - BOARD - 0.012
	_bt = bt
	_right_block = _box(Vector3(PW - 0.3, bt, PD - 0.02), edge, Vector3((PW + 0.3) / 2.0, BOARD + bt / 2.0, 0))
	_left_block = _box(Vector3(PW - 0.3, bt, PD - 0.02), edge, Vector3(-(PW + 0.3) / 2.0, BOARD + bt / 2.0, 0))
	_right_page = MeshInstance3D.new()
	_right_page.mesh = _page_mesh(1)
	add_child(_right_page)
	_left_page = MeshInstance3D.new()
	_left_page.mesh = _page_mesh(-1)
	add_child(_left_page)
	# 앞표지(경첩으로 돈다). 덮였을 때 오른쪽 위에 얹힘.
	_hinge = Node3D.new()
	_hinge.position = Vector3(0, BOARD + T + BOARD / 2.0, 0)
	add_child(_hinge)
	var board := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(PW + 0.25, BOARD, PD + 0.3)
	board.mesh = bb
	board.material_override = lea
	board.position = Vector3(PW / 2.0 + 0.12, 0, 0)
	_hinge.add_child(board)
	var face := Card3D.quad(Vector2(PW + 0.1, PD + 0.16), Card3D.foil("cover", {"normal_depth": 1.6}))
	face.rotation.x = -PI / 2
	face.position = Vector3(PW / 2.0 + 0.12, BOARD / 2.0 + 0.004, 0)
	_hinge.add_child(face)
	# 넘어가는 장
	_sheet = MeshInstance3D.new()
	_sheet_mat = ShaderMaterial.new()
	_sheet_mat.shader = SHEET
	_sheet.material_override = _sheet_mat
	_sheet.visible = false
	add_child(_sheet)
	# 가름끈(문양 탭): 책 위쪽 끝에서 늘어짐
	var cols := [Color(0.95, 0.78, 0.4), Color(0.5, 0.07, 0.06), Color(0.5, 0.07, 0.06), Color(0.5, 0.07, 0.06), Color(0.5, 0.07, 0.06)]
	for i in cols.size():
		var r := Node3D.new()
		var rm := StandardMaterial3D.new()
		rm.albedo_texture = Card3D.tex("ribbon")
		rm.albedo_color = cols[i] * (2.0 if i == 0 else 1.0)
		rm.metallic = 0.5 if i == 0 else 0.0
		rm.roughness = 0.32
		var strip := _box(Vector3(0.24, 0.012, 0.9 - 0.08 * i), rm, Vector3.ZERO)
		remove_child(strip)
		r.add_child(strip)
		strip.position = Vector3(0, 0, 0.45 - 0.04 * i)
		r.position = Vector3(0.7 + i * 0.55, BOARD + T * 0.6, PD / 2.0 - 0.1)
		r.rotation = Vector3(-0.05, 0.06 * (i - 2), 0)
		add_child(r)
		_ribbons.append(r)
	set_spread(0)


func _page_tex(mi: MeshInstance3D, id: String) -> void:
	mi.material_override = Card3D.foil("page_" + id, {"normal_depth": 1.0, "env_strength": 0.8})


func _page(id: String) -> Dictionary:
	for p: Dictionary in book["pages"]:
		if p["id"] == id:
			return p
	return {}


## 면 위 카드들(3D). 텍스처 좌표 → 책 좌표.
func _place_cards(id: String, side: int) -> Array:
	var out: Array = []
	var p := _page(id)
	var list: Array = []
	if p["kind"] == "cards":
		var slots: Array = p["slots"]
		for i in slots.size():
			var s: Dictionary = slots[i]
			if s.has("card"):
				list.append([i, s["card"], bool(s.get("gild", false))])
	else:
		var from := int(p["from"])
		for n: String in (p["own"] as Dictionary):
			list.append([int(n) - from, p["own"][n], false])
	for e in list:
		var i: int = e[0]
		var cx: float = [0.24, 0.5, 0.76][i % 3]
		var cy: float = [0.305, 0.565, 0.825][i / 3]
		var c: Card3D = Card3D.make(e[1])
		c.set_face(true)
		if e[2]:
			c.set_gild(1.0)
		var s := SLOT_W / TEX_W * PW / Card3D.SIZE.x
		c.scale = Vector3.ONE * s
		var x: float = cx * PW if side > 0 else -PW + cx * PW
		var dist: float = x if side > 0 else -x
		c.position = Vector3(x, page_y(dist) + 0.012, (cy - 0.5) * PD)
		c.rotation = Vector3(-PI / 2, 0, randf_range(-0.03, 0.03))
		add_child(c)
		out.append(c)
	return out


func set_spread(i: int) -> void:
	spread = i
	var sp: Array = book["spreads"][i]
	_page_tex(_left_page, sp[0])
	_page_tex(_right_page, sp[1])
	for c in _cards_l + _cards_r:
		c.queue_free()
	_cards_l = _place_cards(sp[0], -1)
	_cards_r = _place_cards(sp[1], 1)
	_apply_open()


func set_open(v: float) -> void:
	opened = v
	_apply_open()


func _apply_open() -> void:
	if _hinge == null:
		return
	_hinge.rotation.z = opened * PI
	# 덮였을 때는 왼쪽 종이 뭉치가 없다(전부 오른쪽 아래). 펼칠수록 나눠진다.
	var lv := opened > 0.5
	_left_block.visible = lv
	_left_page.visible = lv
	for c in _cards_l:
		c.visible = opened > 0.97 and not turning
	for c in _cards_r:
		c.visible = opened > 0.02
	_right_page.visible = opened > 0.02
	# 덮였을 때 표지는 오른쪽 종이 위, 펼치면 왼쪽 종이 아래(뒤표지처럼 테이블에 닿음)
	var lift := sin(opened * PI) * 0.25
	_hinge.position.y = lerpf(BOARD + T + BOARD / 2.0, BOARD / 2.0 - 0.001, smoothstep(0.55, 1.0, opened)) + lift
	_left_block.scale.y = clampf((opened - 0.55) / 0.45, 0.02, 1.0)
	_left_block.position.y = BOARD + _bt * _left_block.scale.y / 2.0
	_left_page.position.y = (_left_block.scale.y - 1.0) * _bt


## 한 장 넘기기(오른쪽 → 왼쪽). 다음 펼침이 있어야 한다.
func turn(dur: float = 1.4) -> void:
	if turning or spread + 1 >= (book["spreads"] as Array).size():
		return
	var cur: Array = book["spreads"][spread]
	var nxt: Array = book["spreads"][spread + 1]
	turning = true
	_sheet_mat.set_shader_parameter("front_tex", Card3D.tex("page_%s_full" % cur[1]))
	_sheet_mat.set_shader_parameter("front_mat", Card3D.tex("page_%s_full_m" % cur[1]))
	_sheet_mat.set_shader_parameter("back_tex", Card3D.tex("page_%s_full" % nxt[0]))
	_sheet_mat.set_shader_parameter("back_mat", Card3D.tex("page_%s_full_m" % nxt[0]))
	for c in _cards_r:
		c.queue_free()
	_page_tex(_right_page, nxt[1])
	_cards_r = _place_cards(nxt[1], 1)
	_sheet.visible = true
	_turn_t = 0.0
	_sheet_pose(0.0)
	var tw := create_tween()
	tw.tween_method(_sheet_pose, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	_sheet.visible = false
	spread += 1
	_page_tex(_left_page, nxt[0])
	for c in _cards_l:
		c.queue_free()
	_cards_l = _place_cards(nxt[0], -1)
	turning = false


## 넘어가는 장의 모양: 책등에서 바깥으로 조각마다 각도가 조금씩 늦게 따라온다(종이가 휨).
func _sheet_pose(p: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var theta := p * PI
	var bend := sin(p * PI) * 1.1
	var pts: Array[Vector2] = [Vector2(0.0, page_y(0.0) + 0.02)]
	var seg := PW / SEG
	for i in SEG:
		var f := float(i) / SEG
		var phi := theta - bend * f * (1.0 - f * 0.35)
		if p < 0.02:
			phi = 0.0
		var lift := 0.0
		var prev: Vector2 = pts[i]
		var nxt := prev + Vector2(cos(phi), sin(phi)) * seg
		if p < 0.5:
			nxt.y = maxf(nxt.y, page_y(nxt.x) + 0.02 + lift)
		pts.append(nxt)
	for i in SEG:
		var a := pts[i]
		var b := pts[i + 1]
		var ua := float(i) / SEG
		var ub := float(i + 1) / SEG
		var z0 := -PD / 2.0
		var z1 := PD / 2.0
		for q in [[a, ua, z0, 0.0], [b, ub, z0, 0.0], [b, ub, z1, 1.0], [a, ua, z0, 0.0], [b, ub, z1, 1.0], [a, ua, z1, 1.0]]:
			var v2: Vector2 = q[0]
			st.set_uv(Vector2(q[1], q[3]))
			st.add_vertex(Vector3(v2.x, v2.y, q[2]))
	st.generate_normals()
	_sheet.mesh = st.commit()


## 펼친 면 위 카드(화면 고르기용).
func cards_on_page() -> Array:
	return _cards_l + _cards_r
