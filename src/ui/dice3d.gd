extends Control
## 요트 화면의 입체 주사위. 작은 3D 무대(붉은 펠트 받침) 위에서 뼈 주사위 다섯 개가 실제로 굴러 떨어진다.
## 나올 눈은 규칙 코드(yacht.gd)가 이미 정했고, 여기서는 그 눈이 위로 오도록 구르는 모습만 만든다.
## 잡아 둔 주사위는 떠올라 금빛 테를 두르고, 아직 굴리지 않았을 때는 공중에서 천천히 돈다.

const Art := preload("res://src/ui/art.gd")
const T := preload("res://src/ui/tokens.gd")

signal landed(index: int)   # 주사위가 바닥에 닿을 때(소리용)
signal settled              # 굴린 주사위가 모두 멈췄을 때

const N := 5
const SS := 2               # 3D 그림을 화면보다 몇 배로 그릴지
const HALF := 0.5

var centers: Array[Vector2] = []   # 주사위가 멈출 자리(이 컨트롤 안의 좌표)

var _vp: SubViewport
var _cam: Camera3D
var _dice: Array[Node3D] = []
var _hull: Array[MeshInstance3D] = []
var _hull_mat: Array[StandardMaterial3D] = []
var _state: Array[Dictionary] = []
var _rolled := false
var _rolling := false
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(size.x) * SS, int(size.y) * SS)
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var view := TextureRect.new()
	view.texture = _vp.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.size = size
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("120a0c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.52, 0.62)
	env.ambient_light_energy = 0.36
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.position = Vector3(0, 7.4, 2.9)
	_vp.add_child(_cam)
	_cam.look_at(Vector3(0, 0, 0.15))

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -32, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 40.0
	_vp.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-4.5, 3.0, 2.0)
	lamp.light_color = Color(1.0, 0.55, 0.25)
	lamp.light_energy = 1.2
	lamp.omni_range = 12.0
	_vp.add_child(lamp)

	# 받침: 붉은 펠트
	var felt := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 16)
	felt.mesh = plane
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	noise.seed = 6
	var nt := NoiseTexture2D.new()
	nt.noise = noise
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("3a0f12"), Color("5a1a1c")])
	nt.color_ramp = grad
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = nt
	fm.uv1_scale = Vector3(7, 4, 1)
	fm.roughness = 1.0
	felt.material_override = fm
	_vp.add_child(felt)

	var mesh := _rounded_cube(0.2, 7)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = Art.tex("ui/dice")
	mat.roughness = 0.42
	mat.metallic_specular = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in N:
		var d := Node3D.new()
		var body := MeshInstance3D.new()
		body.mesh = mesh
		body.material_override = mat
		d.add_child(body)
		# 먹선 테두리: 뒤집은 껍데기
		var hull := MeshInstance3D.new()
		hull.mesh = mesh
		hull.scale = Vector3.ONE * 1.07
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.albedo_color = Color("140e10")
		hm.cull_mode = BaseMaterial3D.CULL_FRONT
		hull.material_override = hm
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(hull)
		_vp.add_child(d)
		_dice.append(d)
		_hull.append(hull)
		_hull_mat.append(hm)
		_state.append({"value": 1, "held": false, "t": 1.0, "dur": 1.0, "from": Vector3.ZERO, "rest": Vector3.ZERO, "basis": Basis.IDENTITY, "axis": Vector3.UP,
			"spin": 0.0, "bounced": 0, "lift": 0.0})


## 모서리가 둥근 주사위. 면마다 그림의 한 칸(3x2)을 쓴다. 면 순서: +Y=1, +X=2, +Z=3, -Z=4, -X=5, -Y=6.
func _rounded_cube(r: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK, 0],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN, 1],
		[Vector3.BACK, Vector3.RIGHT, Vector3.DOWN, 2],
		[Vector3.FORWARD, Vector3.LEFT, Vector3.DOWN, 3],
		[Vector3.LEFT, Vector3.BACK, Vector3.DOWN, 4],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, 5]]
	for f: Array in faces:
		var nrm: Vector3 = f[0]
		var ax: Vector3 = f[1]
		var ay: Vector3 = f[2]
		var cell := int(f[3])
		var grid: Array = []
		for j in n + 1:
			for i in n + 1:
				var u := float(i) / n
				var v := float(j) / n
				var c := (nrm + ax * (u * 2.0 - 1.0) + ay * (v * 2.0 - 1.0)) * HALF
				var lim := HALF - r
				var inner := Vector3(clampf(c.x, -lim, lim), clampf(c.y, -lim, lim), clampf(c.z, -lim, lim))
				var dir := (c - inner)
				var nn := dir.normalized() if dir.length() > 0.0001 else nrm
				var uv := Vector2((cell % 3 + 0.04 + u * 0.92) / 3.0, (cell / 3 + 0.04 + v * 0.92) / 2.0)
				grid.append([inner + nn * r, nn, uv])
		for j in n:
			for i in n:
				var a: Array = grid[j * (n + 1) + i]
				var b: Array = grid[j * (n + 1) + i + 1]
				var c2: Array = grid[(j + 1) * (n + 1) + i + 1]
				var d: Array = grid[(j + 1) * (n + 1) + i]
				var tri := [a, b, c2, a, c2, d]
				# 바깥을 보게 감는 방향을 맞춘다
				var face_n := ((b[0] as Vector3) - (a[0] as Vector3)).cross((c2[0] as Vector3) - (a[0] as Vector3))
				if face_n.dot(nrm) > 0.0:
					tri = [a, c2, b, a, d, c2]
				for p: Array in tri:
					st.set_normal(p[1])
					st.set_uv(p[2])
					st.add_vertex(p[0])
	return st.commit()


static func _face_up(value: int) -> Basis:
	match value:
		2:
			return Basis(Vector3.BACK, PI / 2.0)
		3:
			return Basis(Vector3.RIGHT, -PI / 2.0)
		4:
			return Basis(Vector3.RIGHT, PI / 2.0)
		5:
			return Basis(Vector3.BACK, -PI / 2.0)
		6:
			return Basis(Vector3.RIGHT, PI)
	return Basis.IDENTITY


func _rest(i: int) -> Vector3:
	# 화면의 주사위 자리로 광선을 쏘아 받침 위(주사위 중심 높이)의 점을 찾는다
	var p := centers[i] * SS if i < centers.size() else Vector2(_vp.size) / 2.0
	var o := _cam.project_ray_origin(p)
	var n := _cam.project_ray_normal(p)
	var k := (HALF - o.y) / n.y
	return o + n * k


## 굴리지 않고 상태만 맞춘다(잡기·놓기, 화면을 다시 열 때).
func sync(values: Array, held: Array, rolled: bool) -> void:
	_rolled = rolled
	for i in N:
		var s := _state[i]
		s["held"] = bool(held[i])
		s["rest"] = _rest(i)
		if float(s["t"]) >= 1.0 and rolled and int(s["value"]) != int(values[i]):
			s["value"] = int(values[i])
			s["basis"] = _face_up(int(values[i]))


## 잡지 않은 주사위를 던진다. values는 이미 정해진 결과.
func roll(values: Array, held: Array) -> void:
	_rolled = true
	_rolling = true
	var order := 0
	for i in N:
		var s := _state[i]
		s["held"] = bool(held[i])
		s["rest"] = _rest(i)
		if bool(held[i]):
			continue
		s["value"] = int(values[i])
		var yaw := (randi() % 4) * PI / 2.0 + randf_range(-0.22, 0.22)
		s["basis"] = Basis(Vector3.UP, yaw) * _face_up(int(values[i]))
		s["t"] = -0.06 * order
		s["dur"] = 0.62 + 0.07 * order + randf() * 0.1
		s["from"] = (s["rest"] as Vector3) + Vector3(randf_range(1.5, 3.2), 0.0, randf_range(3.2, 4.4))
		s["axis"] = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized()
		s["spin"] = randf_range(9.0, 14.0)
		s["bounced"] = 0
		order += 1
	if order == 0:
		_rolling = false


func is_rolling() -> bool:
	return _rolling


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	var any := false
	for i in N:
		var s := _state[i]
		var d := _dice[i]
		var rest: Vector3 = s["rest"]
		var held: bool = s["held"]
		s["lift"] = move_toward(float(s["lift"]), 1.0 if (held and _rolled) else 0.0, delta * 9.0)
		var lift: float = ease(float(s["lift"]), -1.6)
		_hull_mat[i].albedo_color = Color("140e10").lerp(Color(T.GOLD_BRIGHT), lift)
		_hull[i].scale = Vector3.ONE * (1.07 + 0.05 * lift)
		if not _rolled:
			# 굴리기 전: 공중에서 천천히 도는 주사위
			d.position = rest + Vector3(0, 0.5 + 0.1 * sin(_time * 2.0 + i * 1.3), 0)
			d.basis = Basis(Vector3(0.3, 1.0, 0.2).normalized(), _time * 0.9 + i * 1.1) * Basis(Vector3.RIGHT, 0.6)
			continue
		var t: float = s["t"]
		if t < 1.0:
			any = true
			t += delta / float(s["dur"])
			s["t"] = t
			if t <= 0.0:
				d.position = (s["from"] as Vector3) + Vector3(0, 2.4, 0)
				d.basis = (s["basis"] as Basis) * Basis(s["axis"], float(s["spin"]))
				continue
			var k := clampf(t, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 2.4)
			var pos := (s["from"] as Vector3).lerp(rest, e)
			# 세 번 튀고 멈춘다
			var hops := 2.6
			var ph := k * hops
			var hop_i := int(ph)
			var height := absf(sin(ph * PI)) * 2.3 * pow(1.0 - k, 1.7)
			if k < 1.0 / (hops * 2.0):
				height = lerpf(2.4, height, k * hops * 2.0)
			pos.y = HALF + height
			if hop_i > int(s["bounced"]):
				s["bounced"] = hop_i
				landed.emit(i)
			d.position = pos
			d.basis = (s["basis"] as Basis) * Basis(s["axis"], float(s["spin"]) * pow(1.0 - k, 2.0))
			if t >= 1.0:
				landed.emit(i)
		else:
			d.position = rest + Vector3(0, 0.42 * lift, -0.12 * lift)
			d.basis = (s["basis"] as Basis) * Basis(Vector3(1, 0, 0.4).normalized(), 0.12 * lift * sin(_time * 2.2 + i))
	if _rolling and not any:
		_rolling = false
		settled.emit()
