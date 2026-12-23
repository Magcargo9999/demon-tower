extends RefCounted
## 메인화면 무대 장치(동화풍 VIP 테이블): 달빛 안개 배경, 72악마 안개 실루엣, 카드로 쌓은 탑,
## 테이블에 세운 유닛, 금고, 빛기둥과 먼지. vip_table.gd가 불러 쓴다.
## 실루엣 자리(at, h)는 1280×720 화면 기준이고, 카메라에서 거리 d만큼 떨어진 곳에 세운다(멀수록 시차가 작다).

const Card3D := preload("res://src/meta/card3d.gd")
const MetaSave := preload("res://src/meta/meta_save.gd")
const UI := preload("res://src/ui/tokens.gd")
const SMOKE := preload("res://src/meta/shaders/smoke.gdshader")
const BACKDROP := preload("res://src/meta/shaders/backdrop.gdshader")
const SHAFT := preload("res://src/meta/shaders/shaft.gdshader")
const FIGURE := preload("res://src/meta/shaders/figure.gdshader")
const META := "res://assets/processed/meta/"
const UNITS := "res://assets/processed/units/"
const PAD := 1.4

## 전용 그림이 있는 72악마 상위종 일곱. eyes = 그림 안에서 눈 자리(비율).
const DEMONS := [
	{"k": "paimon", "at": Vector2(640, 404), "h": 400.0, "d": 62.0, "flip": false, "eyes": [Vector2(0.572, 0.253), Vector2(0.611, 0.248)]},
	{"k": "barbatos", "at": Vector2(436, 416), "h": 366.0, "d": 58.0, "flip": false, "eyes": [Vector2(0.602, 0.230)]},
	{"k": "eligos", "at": Vector2(852, 416), "h": 356.0, "d": 58.0, "flip": true, "eyes": [Vector2(0.344, 0.233), Vector2(0.379, 0.233)]},
	{"k": "amon", "at": Vector2(258, 418), "h": 300.0, "d": 54.0, "flip": false, "eyes": [Vector2(0.6081, 0.7488), Vector2(0.6618, 0.7471)]},
	{"k": "buer", "at": Vector2(1040, 394), "h": 300.0, "d": 54.0, "flip": false, "eyes": [Vector2(0.5974, 0.4848), Vector2(0.6561, 0.4812)]},
	{"k": "malphas", "at": Vector2(92, 438), "h": 330.0, "d": 50.0, "flip": false, "eyes": [Vector2(0.6647, 0.5534)]},
	{"k": "andromalius", "at": Vector2(1200, 444), "h": 330.0, "d": 50.0, "flip": true, "eyes": [Vector2(0.5977, 0.3471), Vector2(0.7609, 0.3284)]},
]
## 탑 한 층: 반지름, 높이. 아래에서 위로.
const TIERS := [[1.72, 1.26], [1.52, 1.16], [1.32, 1.08], [1.12, 1.0], [0.92, 0.92]]
const FLOOR_H := 0.13


static func noise() -> Texture2D:
	return load(META + "smoke_noise.png") as Texture2D


## 그 72악마를 이미 풀었는가(실루엣 눈에 빛이 든다). 해금 조건이 없는 악마는 처음부터 풀려 있다.
static func demon_open(k: String) -> bool:
	var u := MetaSave.unlock_of(k)
	return u.is_empty() or (u["id"] in (MetaSave.data()["unlocked"] as Array))


static func _quad(size: Vector2, mat: Material) -> MeshInstance3D:
	var mi := Card3D.quad(size, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 카메라를 향해 선 네모를 화면 자리 px(1280×720 기준), 거리 d에 놓는다. 돌려주는 값 = 그 거리에서 화면 1px의 길이.
static func _put(cam: Camera3D, node: Node3D, px: Vector2, d: float) -> float:
	var vp := cam.get_viewport().get_visible_rect().size
	node.global_position = cam.project_position(px * (vp.x / 1280.0), d)
	node.global_basis = cam.global_basis
	return 2.0 * d * tan(deg_to_rad(cam.fov) * 0.5) / 720.0


## 배경: 달빛 안개. 화면보다 넉넉하게 커서 시차로 움직여도 끝이 안 보인다.
static func backdrop(root: Node, cam: Camera3D) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = BACKDROP
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("band_y", 0.50)
	m.render_priority = -20                                  # 실루엣(-8~-2)보다 먼저 그린다
	var q := _quad(Vector2(1, 1), m)
	root.add_child(q)
	var unit := _put(cam, q, Vector2(640, 330), 90.0)
	q.scale = Vector3(1280 * 1.5 * unit, 720 * 1.5 * unit, 1)
	return q


## 72악마 안개 실루엣 일곱. 돌려주는 값 = [[이름, 재질, 풀림]].
static func demons(root: Node, cam: Camera3D) -> Array:
	var out: Array = []
	for i in DEMONS.size():
		var d: Dictionary = DEMONS[i]
		var tex := load(UNITS + "named_%s.png" % d["k"]) as Texture2D
		var m := ShaderMaterial.new()
		m.shader = SMOKE
		m.render_priority = i - 8
		m.set_shader_parameter("shape_tex", tex)
		m.set_shader_parameter("noise_tex", noise())
		m.set_shader_parameter("seed", 0.37 * (i + 1))
		m.set_shader_parameter("pad", PAD)
		m.set_shader_parameter("flip", -1.0 if d["flip"] else 1.0)
		m.set_shader_parameter("density", 0.9)
		var eyes: Array = d["eyes"]
		var ev: Array[Vector4] = []
		for e: Vector2 in eyes:
			ev.append(Vector4(e.x, e.y, 0.011, 0.0))
		while ev.size() < 2:
			ev.append(Vector4(-1, -1, 0.01, 0.0))
		m.set_shader_parameter("eye", ev)
		m.set_shader_parameter("eye_n", eyes.size())
		var open := demon_open(str(d["k"]))
		m.set_shader_parameter("eye_on", 1.0 if open else 0.0)
		var q := _quad(Vector2(1, 1), m)
		root.add_child(q)
		var unit := _put(cam, q, d["at"], float(d["d"]))
		var hh := float(d["h"]) * unit
		var ww := hh * tex.get_width() / float(tex.get_height())
		q.scale = Vector3(ww * PAD, hh * PAD, 1)
		q.global_position += cam.global_basis.y * (hh * 0.5)       # at = 발 자리
		out.append([str(d["k"]), m, open])
	return out


## 테이블에 세운 유닛 한 명(발이 pos). 카메라 쪽으로 살짝 누워 있다.
static func figure(root: Node, art: String, pos: Vector3, height: float, flip: bool, phase: float) -> MeshInstance3D:
	var tex := load(UNITS + art + ".png") as Texture2D
	var m := ShaderMaterial.new()
	m.shader = FIGURE
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("normal_tex", load(UNITS + art + "_n.png"))
	m.set_shader_parameter("flip", -1.0 if flip else 1.0)
	m.set_shader_parameter("phase", phase)
	var size := Vector2(height * tex.get_width() / float(tex.get_height()), height)
	var q := Card3D.quad(size, m)
	var n := Node3D.new()
	n.position = pos
	n.rotation.x = -0.22
	q.position.y = height * 0.5
	n.add_child(q)
	root.add_child(n)
	return q


static func std(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func cyl(root: Node, r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, seg: int = 32) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	root.add_child(mi)
	return mi


static func box(root: Node, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	root.add_child(mi)
	return mi


static func glow(root: Node, size: Vector2, col: Color, strength: float, pos: Vector3) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = SHAFT
	m.set_shader_parameter("mode", 1)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("noise_tex", noise())
	var q := _quad(size, m)
	q.position = pos
	root.add_child(q)
	return q


## 카드로 쌓은 탑. 층마다 하우스 카드 뒷면을 둘러 세우고, 틈으로 속의 등불이 샌다. 문은 +Z(카메라 쪽).
## 돌려주는 값 = {"node": 탑, "lights": [깜빡일 빛], "top": 꼭대기 높이}.
static func tower(root: Node) -> Dictionary:
	var t := Node3D.new()
	root.add_child(t)
	var card := Card3D.foil("card_back", {"env_strength": 0.7})
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.05, 0.02, 0.01)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.5, 0.18)
	lamp.emission_energy_multiplier = 1.5
	var lacquer := std(Color(0.2, 0.025, 0.045), 0.3)
	var black := std(Color(0.035, 0.028, 0.034), 0.32)
	var gold := std(Color(0.86, 0.64, 0.3), 0.34, 0.55)
	var plate := std(Color(0.42, 0.05, 0.08), 0.45)
	var win := StandardMaterial3D.new()
	win.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win.albedo_texture = load(META + "arch.png")
	win.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var door := win.duplicate() as StandardMaterial3D
	door.albedo_texture = load(META + "door.png")
	var y := 0.0
	for i in TIERS.size():
		var r: float = TIERS[i][0]
		var h: float = TIERS[i][1]
		# 바닥판: 붉은 옻칠 칩 + 검은 띠 + 금 테
		cyl(t, r + 0.16, r + 0.16, FLOOR_H, lacquer if i % 2 == 0 else black, Vector3(0, y + FLOOR_H * 0.5, 0), 40)
		cyl(t, r + 0.19, r + 0.19, 0.03, gold, Vector3(0, y + FLOOR_H, 0), 40)
		y += FLOOR_H
		cyl(t, r - 0.16, r - 0.16, h, lamp, Vector3(0, y + h * 0.5, 0), 20)
		var w := h * Card3D.SIZE.x / Card3D.SIZE.y
		var n := int(round(PI / asin(clampf((w + 0.07) / (2.0 * r), 0.05, 0.95))))
		for k in n:
			var a := TAU * (k + (0.5 if i % 2 == 1 else 0.0)) / n
			var q := Card3D.quad(Vector2(w, h), card)
			q.position = Vector3(sin(a) * r, y + h * 0.5, cos(a) * r)
			q.rotation = Vector3(-0.05, a, 0)
			t.add_child(q)
		# 앞면: 층 번호판, 그 위나 옆에 불 켜진 창
		var front := r + 0.03
		var pl := box(t, Vector3(0.5 if i < 2 else 0.44, 0.27, 0.03), plate, Vector3(0, y + h - 0.2, front))
		pl.rotation.x = -0.05
		var lb := Label3D.new()
		lb.text = ["I", "II", "III", "IV", "V"][i]
		lb.font = UI.FONT_NUM
		lb.font_size = 56
		lb.pixel_size = 0.0036
		lb.modulate = Color(1.0, 0.82, 0.45)
		lb.outline_size = 0
		lb.position = Vector3(0, y + h - 0.2, front + 0.02)
		t.add_child(lb)
		if i == 0:
			var dq := Card3D.quad(Vector2(0.5, 0.75), door)
			dq.position = Vector3(0, y + 0.375, front + 0.01)
			t.add_child(dq)
		else:
			for sx: float in [-0.42, 0.42] if i < 4 else [0.0]:
				var a2 := sx / r
				var wq := Card3D.quad(Vector2(0.2, 0.3), win)
				wq.position = Vector3(sin(a2) * front, y + h * (0.42 if i < 4 else 0.36), cos(a2) * front + 0.01)
				wq.rotation.y = a2
				t.add_child(wq)
		y += h
	# 지붕: 검은 뿔 지붕 + 금 꼭지 + 깃발
	var top_r: float = TIERS[TIERS.size() - 1][0]
	cyl(t, top_r + 0.2, top_r + 0.2, 0.1, black, Vector3(0, y + 0.05, 0), 40)
	cyl(t, top_r + 0.23, top_r + 0.23, 0.025, gold, Vector3(0, y + 0.1, 0), 40)
	cyl(t, 0.0, top_r + 0.12, 1.25, std(Color(0.05, 0.035, 0.06), 0.42, 0.2), Vector3(0, y + 0.1 + 0.625, 0), 8)
	y += 1.35
	cyl(t, 0.015, 0.015, 0.6, gold, Vector3(0, y + 0.3, 0), 8)
	var flag := Card3D.quad(Vector2(0.36, 0.2), std(Color(0.55, 0.06, 0.09), 0.6))
	(flag.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	flag.position = Vector3(0.19, y + 0.47, 0)
	t.add_child(flag)
	var bulb := SphereMesh.new()
	bulb.radius = 0.07
	bulb.height = 0.14
	var bm := MeshInstance3D.new()
	bm.mesh = bulb
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.85, 0.55)
	bm.material_override = bmat
	bm.position = Vector3(0, y + 0.02, 0)
	t.add_child(bm)
	var halo := glow(t, Vector2(2.4, 2.4), Color(1.0, 0.72, 0.4), 0.5, Vector3(0, y + 0.02, 0.1))
	var lights: Array = []
	var inner := OmniLight3D.new()                             # 문과 틈으로 새서 발치 펠트를 데운다
	inner.position = Vector3(0, 0.9, TIERS[0][0] + 0.9)
	inner.light_color = Color(1.0, 0.58, 0.26)
	inner.light_energy = 2.2
	inner.omni_range = 5.5
	inner.omni_attenuation = 1.5
	t.add_child(inner)
	lights.append(inner)
	var beacon := OmniLight3D.new()
	beacon.position = Vector3(0, y + 0.3, 0.6)
	beacon.light_color = Color(1.0, 0.74, 0.42)
	beacon.light_energy = 1.2
	beacon.omni_range = 5.0
	t.add_child(beacon)
	lights.append(beacon)
	return {"node": t, "lights": lights, "top": y, "halo": halo}


## 하우스 금고: 검은 무쇠 상자, 놋쇠 다이얼과 손잡이. 문은 +Z.
static func safe(root: Node) -> Node3D:
	var s := Node3D.new()
	root.add_child(s)
	var iron := std(Color(0.17, 0.16, 0.2), 0.5, 0.25)
	var dark := std(Color(0.085, 0.075, 0.1), 0.5, 0.2)
	var brass := std(Color(0.86, 0.64, 0.3), 0.34, 0.55)
	box(s, Vector3(1.9, 1.7, 1.3), iron, Vector3(0, 0.95, 0))
	box(s, Vector3(2.06, 0.12, 1.42), dark, Vector3(0, 0.1, 0))
	box(s, Vector3(2.02, 0.1, 1.4), dark, Vector3(0, 1.85, 0))
	box(s, Vector3(1.5, 1.32, 0.06), dark, Vector3(0, 0.95, 0.66))
	for sx: float in [-0.66, 0.66]:
		for sy: float in [0.38, 1.52]:
			cyl(s, 0.04, 0.04, 0.05, brass, Vector3(sx, sy, 0.7), 10).rotation.x = PI / 2
	var dial := cyl(s, 0.3, 0.3, 0.07, brass, Vector3(-0.18, 1.02, 0.72), 28)
	dial.rotation.x = PI / 2
	cyl(s, 0.1, 0.1, 0.1, dark, Vector3(-0.18, 1.02, 0.75), 16).rotation.x = PI / 2
	box(s, Vector3(0.09, 0.46, 0.07), brass, Vector3(0.42, 1.02, 0.72))
	box(s, Vector3(0.6, 0.05, 0.02), brass, Vector3(0, 1.48, 0.7))
	for sy: float in [0.3, 1.6]:                                # 문 둘레의 놋쇠 띠
		box(s, Vector3(1.56, 0.04, 0.03), brass, Vector3(0, sy, 0.69))
	for sx2: float in [-0.76, 0.76]:
		box(s, Vector3(0.04, 1.34, 0.03), brass, Vector3(sx2, 0.95, 0.69))
	return s


## 위에서 탑으로 떨어지는 빛기둥(카메라를 향해 선다).
static func shaft(root: Node, cam: Camera3D, at: Vector3, size: Vector2, strength: float) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = SHAFT
	m.set_shader_parameter("mode", 0)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("noise_tex", noise())
	var q := _quad(size, m)
	root.add_child(q)
	q.global_position = at
	var b := cam.global_basis
	q.global_basis = Basis(b.x, Vector3.UP, b.x.cross(Vector3.UP).normalized())
	return q


## 등불 빛 속을 떠다니는 먼지.
static func dust(root: Node, at: Vector3, extent: Vector3, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extent
	p.direction = Vector3(0.3, 1, 0)
	p.spread = 60.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.16
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.085, 0.085)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 0.8, 0.55, 0.75)
	var g := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	g.gradient = gr
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 32
	g.height = 32
	m.albedo_texture = g
	q.material = m
	p.mesh = q
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	return p
