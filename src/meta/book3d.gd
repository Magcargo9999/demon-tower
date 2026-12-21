extends Node3D
## LXXII 마도서(3D). 책등은 Z축(원점), 오른쪽 면은 +X, 왼쪽 면은 -X.
## 가죽 표지 + 금칠한 책배(두께) + 가운데로 살짝 휘어 들어가는 면 + 넘어가는 한 장(휘며 돈다).
## 면 바탕은 tools/make_cards.py가 구운 page_<id>(카드 없음), 면 목록은 data/binder_pages.json.
## 가진 카드만(MetaSave) 진짜 3D 카드(card3d.gd)로 꽂혀 빛을 받는다. 없는 칸은 "?".
## 넘어가는 동안만 바탕+카드를 합친 그림(실행 중에 만들어 둠)으로 바꾼다.

const UI := preload("res://src/ui/tokens.gd")  # 글꼴·색 (tokens.gd)
const Card3D := preload("res://src/meta/card3d.gd")
const SHEET := preload("res://src/meta/shaders/sheet.gdshader")
const FOIL := preload("res://src/meta/shaders/foil.gdshader")
const MetaSave := preload("res://src/meta/meta_save.gd")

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
var _hits: Array = []          # [[Node3D, key]] 지금 펼친 면에서 누를 수 있는 카드
var _full: Dictionary = {}     # 면 id → 합친 그림(ImageTexture)
var _slot_img: Dictionary = {}
const RIBBONS := [["♠", 0], ["♣", 1], ["♦♥", 2], ["LXXII", 3]]


func _ready() -> void:
	book = MetaSave.pages()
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
	# 가름끈(문양 탭): 책 아래쪽 끝에서 늘어짐. 누르면 그 문양 펼침으로 간다.
	for i in RIBBONS.size():
		var r := Node3D.new()
		var rm := StandardMaterial3D.new()
		rm.albedo_texture = Card3D.tex("ribbon")
		rm.albedo_color = Color(1.6, 1.2, 0.6) if i == 3 else Color(1, 1, 1)
		rm.metallic = 0.4 if i == 3 else 0.0
		rm.roughness = 0.4
		var strip := _box(Vector3(0.26, 0.012, 0.95), rm, Vector3.ZERO)
		remove_child(strip)
		r.add_child(strip)
		strip.position = Vector3(0, 0, 0.47)
		# 끝을 제비꼬리처럼 자른 느낌: 끝에 작은 금 문양 표
		var tag := Label3D.new()
		tag.text = RIBBONS[i][0]
		tag.font = UI.FONT_NUM if i == 3 else UI.FONT_TITLE
		tag.font_size = 64
		tag.pixel_size = 0.0032 if i == 3 else 0.004
		tag.modulate = Color(1.0, 0.84, 0.5)
		tag.outline_size = 0
		tag.rotation.x = -PI / 2
		tag.position = Vector3(0, 0.01, 0.78)
		r.add_child(tag)
		r.position = Vector3(0.75 + i * 0.62, BOARD + T * 0.55, PD / 2.0 - 0.06)
		r.rotation = Vector3(-0.04, 0.05 * (i - 1.5), 0)
		add_child(r)
		_ribbons.append(r)
	set_spread(0)


func _page_tex(mi: MeshInstance3D, id: Variant) -> void:
	var t := "page_end" if id == null else "page_" + str(id)
	mi.material_override = Card3D.foil(t, {"normal_depth": 1.0, "env_strength": 0.8})


func _page(id: Variant) -> Dictionary:
	if id == null:
		return {}
	for p: Dictionary in book["pages"]:
		if p["id"] == id:
			return p
	return {}


## 면 위 칸 목록: [[칸 번호, 카드 키]] (72악마 면은 시길 원 번호)
func _slots(p: Dictionary) -> Array:
	var out: Array = []
	if p.is_empty():
		return out
	if p["kind"] == "cards":
		var sl: Array = p["slots"]
		for i in sl.size():
			out.append([i, sl[i]])
	else:
		var from := int(p["from"])
		for n: String in (p["cards"] as Dictionary):
			out.append([int(n) - from, p["cards"][n]])
	return out


static func slot_uv(i: int, seal: bool) -> Vector2:
	var cx: float = [0.24, 0.5, 0.76][i % 3]
	var cy: float = [0.305, 0.565, 0.825][i / 3]
	if seal:
		cy -= 18.0 / TEX_H
	return Vector2(cx, cy)


func _on_page(uv: Vector2, side: int, lift: float) -> Vector3:
	var x: float = uv.x * PW if side > 0 else -PW + uv.x * PW
	var dist: float = x if side > 0 else -x
	return Vector3(x, page_y(dist) + lift, (uv.y - 0.5) * PD)


func _flat_label(txt: String, fsize: int, px: float, col: Color, pos: Vector3, roman: bool = false) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font = UI.FONT_NUM if roman else UI.FONT_TITLE
	l.font_size = fsize
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.rotation.x = -PI / 2
	l.position = pos
	add_child(l)
	return l


## 면 위 3D 카드·표시를 올린다. 가진 카드만 꽂히고, 없는 칸은 "?"(유닛은 실루엣), 머리에 "가진 장 / 칸".
func _place_cards(id: Variant, side: int) -> Array:
	var out: Array = []
	var p := _page(id)
	if p.is_empty():
		return out
	var seal: bool = p["kind"] == "seals"
	for e in _slots(p):
		var i: int = e[0]
		var k: String = e[1]
		var pos := _on_page(slot_uv(i, seal), side, 0.012)
		var n := MetaSave.copies(k)
		if n <= 0:
			var who: Dictionary = Card3D.cards().get(k, {})
			if not seal and not (str(who.get("s", "")) == "spade" and who.has("a")):  # 유닛 칸은 면에 구운 실루엣이 대신한다
				out.append(_flat_label("?", 96, 0.006, Color(0.62, 0.48, 0.26, 0.55), pos + Vector3(0, 0, -0.1), true))
			continue
		var c: Card3D = Card3D.make(k)
		c.set_face(true)
		if MetaSave.gilded(k):
			c.set_gild(1.0)
		c.scale = Vector3.ONE * (SLOT_W / TEX_W * PW / Card3D.SIZE.x)
		c.position = pos
		c.rotation = Vector3(-PI / 2, 0, (hash(k) % 7 - 3) * 0.008)
		add_child(c)
		out.append(c)
		_hits.append([c, k])
		set_mark(c, MetaSave.mark(k))
		if n >= 2:
			var tag := "×%d" % n if n < int(MetaSave.rules()["gild_copies"]) else "AVR"
			var lb := Label3D.new()
			lb.text = tag
			lb.font = UI.FONT_NUM
			lb.font_size = 72
			lb.pixel_size = 0.006
			lb.modulate = Color(1.0, 0.84, 0.5)
			lb.outline_size = 12
			lb.outline_modulate = Color(0.05, 0.03, 0.02)
			lb.position = Vector3(-0.78, -1.42, 0.03)
			c.pivot.add_child(lb)
	var pr := MetaSave.page_progress(p)
	var hp := _on_page(Vector2(1.0 - 120.0 / TEX_W, 92.0 / TEX_H), side, 0.05)
	var done: bool = pr[0] == pr[1]
	out.append(_flat_label("%d / %d" % pr, 64, 0.0042, Color(1.0, 0.82, 0.45) if done else Color(0.72, 0.58, 0.36), hp, true))
	return out


## 카드 위 밀랍 표시(시작 퍽·금지·고정). 빈 문자열이면 뗀다.
func set_mark(c: Card3D, m: String) -> void:
	var old := c.pivot.get_node_or_null("mark")
	if old:
		old.queue_free()
	if m == "":
		c.set_dim(0.0)
		return
	var w := Card3D.quad(Vector2(1.1, 1.1), Card3D.foil("wax_" + m, {"normal_depth": 1.6}))
	w.name = "mark"
	c.pivot.add_child(w)
	w.position = Vector3(0.7, 1.2, 0.05)
	w.rotation.z = -0.25
	c.set_dim(0.45 if m == "ban" else 0.0)


func _spreads() -> Array:
	return book["spreads"]


func set_spread(i: int) -> void:
	spread = i
	var sp: Array = _spreads()[i]
	_page_tex(_left_page, sp[0])
	_page_tex(_right_page, sp[1])
	for c in _cards_l + _cards_r:
		c.queue_free()
	_hits.clear()
	_cards_l = _place_cards(sp[0], -1)
	_cards_r = _place_cards(sp[1], 1)
	_apply_open()


## 저장값이 바뀌었을 때(봉투를 깐 뒤) 다시 올림
func refresh() -> void:
	_full.clear()
	set_spread(spread)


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


## 넘어가는 장에 쓸 그림: 구운 바탕 위에 가진 카드 그림을 칸에 찍는다(면마다 한 번 만들어 둠).
func _full_tex(id: Variant) -> Texture2D:
	var key := str(id)
	if _full.has(key):
		return _full[key]
	var base := Card3D.tex("page_end" if id == null else "page_" + key).get_image()
	var img := base.duplicate() as Image
	img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var p := _page(id)
	var seal: bool = not p.is_empty() and p["kind"] == "seals"
	for e in _slots(p):
		var k: String = e[1]
		if MetaSave.copies(k) <= 0:
			continue
		if not _slot_img.has(k):
			var ci := Card3D.tex("card_" + k).get_image().duplicate() as Image
			ci.decompress()
			ci.clear_mipmaps()
			ci.convert(Image.FORMAT_RGBA8)
			ci.resize(int(SLOT_W), int(SLOT_W * 716.0 / 512.0), Image.INTERPOLATE_LANCZOS)
			_slot_img[k] = ci
		var cimg: Image = _slot_img[k]
		var uv := slot_uv(int(e[0]), seal)
		var at := Vector2i(int(uv.x * TEX_W - cimg.get_width() / 2.0), int(uv.y * TEX_H - cimg.get_height() / 2.0))
		img.blend_rect(cimg, Rect2i(Vector2i.ZERO, cimg.get_size()), at)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_full[key] = t
	return t


func _sheet_tex(front: Variant, back: Variant) -> void:
	_sheet_mat.set_shader_parameter("front_tex", _full_tex(front))
	_sheet_mat.set_shader_parameter("front_mat", Card3D.tex("page_end_m" if front == null else "page_%s_m" % front))
	_sheet_mat.set_shader_parameter("back_tex", _full_tex(back))
	_sheet_mat.set_shader_parameter("back_mat", Card3D.tex("page_end_m" if back == null else "page_%s_m" % back))


## 한 장 넘기기(오른쪽 → 왼쪽). 다음 펼침이 있어야 한다.
func turn(dur: float = 1.4) -> void:
	if turning or spread + 1 >= _spreads().size():
		return
	var cur: Array = _spreads()[spread]
	var nxt: Array = _spreads()[spread + 1]
	turning = true
	_sheet_tex(cur[1], nxt[0])
	for c in _cards_r:
		c.queue_free()
	_hits.clear()
	_page_tex(_right_page, nxt[1])
	_cards_r = _place_cards(nxt[1], 1)
	_sheet.visible = true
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


## 한 장 되넘기기(왼쪽 → 오른쪽).
func turn_back(dur: float = 1.4) -> void:
	if turning or spread <= 0:
		return
	var cur: Array = _spreads()[spread]
	var prv: Array = _spreads()[spread - 1]
	turning = true
	_sheet_tex(prv[1], cur[0])
	for c in _cards_l:
		c.queue_free()
	_hits.clear()
	_page_tex(_left_page, prv[0])
	_cards_l = _place_cards(prv[0], -1)
	_apply_open()
	_sheet.visible = true
	_sheet_pose(1.0)
	var tw := create_tween()
	tw.tween_method(_sheet_pose, 1.0, 0.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	_sheet.visible = false
	spread -= 1
	_page_tex(_right_page, prv[1])
	for c in _cards_r:
		c.queue_free()
	_cards_r = _place_cards(prv[1], 1)
	turning = false
	_apply_open()


## 가름끈: 그 펼침까지 빠르게 넘긴다.
func jump(to: int) -> void:
	to = clampi(to, 0, _spreads().size() - 1)
	while to != spread:
		if to > spread:
			await turn(0.55)
		else:
			await turn_back(0.55)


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


## 펼친 면 위 카드(화면 고르기용): [[Card3D, key]]
func hits() -> Array:
	return _hits.filter(func(h: Array) -> bool: return is_instance_valid(h[0]))


func ribbons() -> Array[Node3D]:
	return _ribbons
