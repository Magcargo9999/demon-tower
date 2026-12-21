extends Node2D
## 전장의 유닛 하나(또는 구경꾼). 원화 한 장을 셰이더와 작은 스프링으로 움직인다:
## 숨쉬기, 걷기(통통 뛰며 기울기), 공격(뒤로 당겼다가 내지르기), 피격(섬광·밀림·찌그러짐),
## 사망(먹물이 타들어 가듯 사라짐), 부활, 눈 깜빡임, 부위 흔들림(귀·망토·불꽃).
## 이 노드의 위치가 곧 발 위치다(쿼터뷰 화면 좌표).

const Art := preload("res://src/ui/art.gd")
const UNIT_SHADER := preload("res://src/ui/shaders/unit.gdshader")
const SHADOW_SHADER := preload("res://src/ui/shaders/shadow.gdshader")
const T := preload("res://src/ui/tokens.gd")

var kind := ""
var team := -1          # 0 아군, 1 적, -1 구경꾼
var height := 80.0      # 화면에서의 키(px)
var facing := 1.0       # 보는 방향(+1 오른쪽)
var hover_y := 0.0      # 떠 있는 종류(박쥐)의 높이
var selected := false
var pact := false
var dead := false       # 소멸이 끝나 안 보이는 상태
var partner := 0.0      # 합칠 짝일 때 반짝이는 정도(0~1, 끌어다 대면 1)
var mat: ShaderMaterial

var _body: Node2D
var _sprite: Sprite2D
var _shadow: Sprite2D
var _shadow_mat: ShaderMaterial
var _foot: Sprite2D  # 아군 발밑 빛(영상 기술 8)
static var _foot_tex: Texture2D
var _art_face := 1.0
var _scale := 1.0
var _phase := 0.0
var _walk := 0.0
var _moving := 0.0       # 0~1, 걷는 정도
var _last_pos := Vector2.ZERO
var _has_last := false
var _q := 0.0            # 찌그러짐 스프링(양수면 납작)
var _qv := 0.0
var _lean := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _knock := Vector2.ZERO
var _atk_t := -1.0
var _atk_dir := Vector2.RIGHT
var _atk_melee := true
var _atk_power := 1.0
var _dissolve := 0.0
var _dissolve_to := 0.0
var _dissolve_speed := 2.2
var _blink_t := 2.0
var _blink := 0.0
var _glow := 0.0         # 스킬 시전 때 테두리 빛
var _alpha := 1.0


var is_static := false  # 설치물·하우스 함정(숨쉬기·돌아서기·걷기 없음)
## 맵이 커서 전장을 줄일 때의 배율(Arena.set_field가 정한다). 키(height)에 곱해 그림·그림자·머리 위 표시가 함께 줄어든다.
static var world_k := 1.0
var _base_h := 80.0
var _net_h := 1.0


func setup(unit_kind: String, unit_team: int) -> void:
	kind = unit_kind
	team = unit_team
	var info := Art.info(kind)
	_base_h = float(info.get("h", 80))
	height = _base_h * world_k
	_art_face = -1.0 if info.get("face", "right") == "left" else 1.0
	facing = -1.0 if team == 1 else 1.0
	is_static = bool(info.get("static", false))
	if is_static:
		facing = 1.0
	_phase = fmod(float(hash(get_instance_id())) * 0.001, TAU)
	_blink_t = 1.0 + fmod(_phase * 3.7, 3.5)
	var poly := team == 1   # 적은 폴리곤 덩어리(사용자 지시 2026-12-20)
	var t := Art.unit_tex(kind, poly)
	var th: float = info["th"]
	var pad: float = info["pad"]
	_net_h = th - pad * 2.0
	_scale = height / _net_h

	if team == 0 and not is_static:
		_foot = Sprite2D.new()
		_foot.texture = _foot_texture()
		var fm := CanvasItemMaterial.new()
		fm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_foot.material = fm
		add_child(_foot)

	_shadow = Sprite2D.new()
	_shadow.texture = t
	_shadow.centered = false
	_shadow.offset = Vector2(-float(info["footX"]), -(th - pad))
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = SHADOW_SHADER
	_shadow.material = _shadow_mat
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_shadow)

	_body = Node2D.new()
	add_child(_body)
	_sprite = Sprite2D.new()
	_sprite.texture = t
	_sprite.centered = false
	_sprite.offset = Vector2(-float(info["footX"]), -(th - pad))
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat = ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	mat.set_shader_parameter("normal_tex", Art.unit_normal(kind, poly))
	mat.set_shader_parameter("aspect", float(info["w"]) / th)
	mat.set_shader_parameter("phase", _phase)
	mat.set_shader_parameter("sharpen", float(info.get("sharpen", Art.SHARPEN)))
	mat.set_shader_parameter("texel_k", 1.0 / maxf(_scale, 0.05))
	mat.set_shader_parameter("breath_speed", 1.6 + 60.0 / height)
	if is_static:
		mat.set_shader_parameter("breath_amp", 0.0)
		mat.set_shader_parameter("sharpen", 0.0)
	var pa: Array[Vector4] = []
	var pb: Array[Vector4] = []
	for p: Dictionary in info.get("pins", []):
		if pa.size() >= 4:
			break
		var at: Array = p["at"]
		var dir: Array = p["dir"]
		var radial := 1.0 if is_zero_approx(float(dir[0])) and is_zero_approx(float(dir[1])) else 0.0
		pa.append(Vector4(float(at[0]), float(at[1]), float(p["r"]), float(p["freq"])))
		pb.append(Vector4(float(dir[0]), float(dir[1]), float(p["amp"]), radial))
	mat.set_shader_parameter("pin_n", pa.size())
	while pa.size() < 4:
		pa.append(Vector4.ZERO)
		pb.append(Vector4.ZERO)
	mat.set_shader_parameter("pin_a", pa)
	mat.set_shader_parameter("pin_b", pb)
	var eyes: Array[Vector4] = []
	for e: Array in info.get("eyes", []):
		if eyes.size() < 2:
			eyes.append(Vector4(float(e[0]), float(e[1]), maxf(0.012, float(e[2]) * 1.15), 0.0))
	mat.set_shader_parameter("eye_n", eyes.size())
	while eyes.size() < 2:
		eyes.append(Vector4.ZERO)
	mat.set_shader_parameter("eye", eyes)
	if team == 1:
		mat.set_shader_parameter("rim_col", Color(1.0, 0.25, 0.18, 0.2))
	elif team == 0:
		mat.set_shader_parameter("rim_col", Color(1.0, 0.84, 0.5, 0.14))
		mat.set_shader_parameter("sat", T.ALLY_SAT)
	_sprite.material = mat
	_body.add_child(_sprite)
	_apply(0.0)


## 그림 꼭대기까지의 높이(체력 막대 자리).
func top() -> float:
	return height + hover_y


## 맵 배율이 바뀌었을 때(같은 유닛을 그대로 두고 키만 맞춘다).
func rescale() -> void:
	height = _base_h * world_k
	_scale = height / _net_h


func face(dir: float) -> void:
	if is_static:  # 설치물·하우스 함정 그림은 돌아서지 않는다(쿼터뷰 그림이 뒤집히면 안 됨)
		return
	if absf(dir) > 0.01:
		facing = signf(dir)


## 공격 동작. toward는 화면에서 상대가 있는 방향, power는 스킬이면 크게.
func attack(toward: Vector2, melee: bool, power: float = 1.0) -> void:
	_atk_t = 0.0
	_atk_dir = toward.normalized() if toward.length() > 0.01 else Vector2(facing, 0)
	_atk_melee = melee
	_atk_power = power
	face(toward.x)
	if power > 1.0:
		_glow = 1.0


## melee_k: 근접에 맞으면 더 크게 밀리고 찌그러진다(1.5).
func hurt(from: Vector2, strong: bool, melee_k: float = 1.0) -> void:
	_flash = 1.0
	_flash_col = Color.WHITE
	var away := (position - from).normalized() if position.distance_to(from) > 0.01 else Vector2(-facing, 0)
	_knock += away * (9.0 if strong else 4.5) * melee_k
	_qv += (9.0 if strong else 5.0) * melee_k


## 잠깐 색을 입힌다(화상·회복).
func tint(col: Color, amount: float) -> void:
	_flash = maxf(_flash, amount)
	_flash_col = col


func die(gone: bool) -> void:
	_dissolve_to = 1.0
	_dissolve_speed = 1.5 if gone else 2.4
	_flash = 0.8
	_flash_col = Color(1.0, 0.3, 0.2) if gone else Color(0.1, 0.05, 0.12)
	mat.set_shader_parameter("burn_col", Color(1.0, 0.25, 0.15) if gone else Color(1.0, 0.6, 0.2))


func spawn() -> void:
	dead = false
	visible = true
	_dissolve = 1.0
	_dissolve_to = 0.0
	_dissolve_speed = 3.2
	_flash = 0.7
	_flash_col = Color(1.0, 0.95, 0.8)
	_qv = -7.0
	_has_last = false
	mat.set_shader_parameter("burn_col", Color(1.0, 0.9, 0.55) if team == 0 else Color(1.0, 0.4, 0.3))


func set_alpha(a: float) -> void:
	_alpha = a


func hop() -> void:
	_qv -= 6.0


func tick(delta: float, anim_time: float, lights_pos: PackedVector3Array, lights_col: PackedVector3Array, light_n: int) -> void:
	# 걷기: 위치가 변한 만큼 걸음이 진행된다
	var speed := 0.0
	if _has_last and delta > 0.0:
		var dv := position - _last_pos
		speed = dv.length() / delta
		if speed > 12.0 and speed < 900.0:
			_walk += dv.length() * (0.16 + 3.0 / height)
			if _atk_t < 0.0:
				face(dv.x)
	_last_pos = position
	_has_last = true
	_moving = move_toward(_moving, 1.0 if (speed > 12.0 and speed < 900.0) else 0.0, delta * 7.0)

	# 찌그러짐 스프링
	_qv = clampf(_qv, -12.0, 12.0)
	var left := minf(delta, 0.25)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		_qv += (-_q * 190.0 - _qv * 13.0) * h
		_q += _qv * h
		left -= h
	_q = clampf(_q, -0.35, 0.35)

	_flash = maxf(0.0, _flash - delta * 7.5)
	_glow = maxf(0.0, _glow - delta * 2.2)
	_knock = _knock.lerp(Vector2.ZERO, minf(1.0, delta * 14.0))
	if _dissolve != _dissolve_to:
		_dissolve = move_toward(_dissolve, _dissolve_to, delta * _dissolve_speed)
		if _dissolve >= 1.0:
			dead = true
			visible = false

	# 깜빡임
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink_t = 2.2 + fmod(anim_time * 1.37 + _phase, 3.2)
	_blink = clampf(1.0 - absf(_blink_t - 0.09) / 0.09, 0.0, 1.0) if _blink_t < 0.18 else 0.0

	# 공격 동작. 근접: 0~30% 크게 젖히며 웅크림 → 30~45% 튀어 나가며 늘어남 → 45~58% 끝까지 뻗은 채 멈춤 → 돌아옴.
	# 원거리: 살짝 뒤로 젖혔다가 쏘는 반동.
	var off := Vector2.ZERO
	var atk_lean := 0.0
	var atk_sq := 0.0
	if _atk_t >= 0.0:
		_atk_t += delta / (0.38 if _atk_melee else 0.26)
		var k := 0.0
		var t := _atk_t
		if _atk_melee:
			if t < 0.3:
				k = -0.45 * sin(t / 0.3 * PI * 0.5)
				atk_sq = 0.13 * sin(t / 0.3 * PI * 0.5)
			elif t < 0.45:
				var u := ease((t - 0.3) / 0.15, 0.3)
				k = lerpf(-0.45, 1.0, u)
				atk_sq = lerpf(0.13, -0.14, u)
			elif t < 0.58:
				k = 1.0
				atk_sq = lerpf(-0.14, 0.06, (t - 0.45) / 0.13)
			else:
				k = 1.0 - ease(clampf((t - 0.58) / 0.42, 0.0, 1.0), -1.8)
				atk_sq = 0.06 * (1.0 - clampf((t - 0.58) / 0.2, 0.0, 1.0))
			var reach := 0.36 * height * minf(_atk_power, 1.6)
			off = _atk_dir * k * reach + Vector2(0, -absf(sin(clampf((t - 0.3) / 0.28, 0.0, 1.0) * PI)) * height * 0.07)
			atk_lean = k * 0.28 if k > 0.0 else k * 0.4
		else:
			if t < 0.25:
				k = -0.3 * sin(t / 0.25 * PI * 0.5)
			elif t < 0.45:
				k = lerpf(-0.3, 1.0, ease((t - 0.25) / 0.2, 0.35))
			else:
				k = 1.0 - ease(clampf((t - 0.45) / 0.55, 0.0, 1.0), -1.8)
			off = _atk_dir * k * (-0.09 * height * minf(_atk_power, 1.6))
			atk_lean = k * -0.1
		if _atk_t >= 1.0:
			_atk_t = -1.0
			_qv += 3.0

	var hop_h := absf(sin(_walk)) * (3.0 + height * 0.045) * _moving
	var bob := sin(anim_time * 2.1 + _phase) * 2.5 if hover_y > 0.0 else 0.0
	_body.position = off + _knock + Vector2(0, -hop_h - hover_y - bob)
	var flip := facing * _art_face
	_body.scale = Vector2(_scale * flip, _scale)
	_lean = lerpf(_lean, (0.07 * _moving + atk_lean) * _art_face, minf(1.0, delta * 18.0))

	mat.set_shader_parameter("anim_time", anim_time)
	mat.set_shader_parameter("flip", flip)
	mat.set_shader_parameter("lean", _lean)
	mat.set_shader_parameter("squash", Vector2(1.0 + (_q + atk_sq) * 0.55, 1.0 - (_q + atk_sq)))
	mat.set_shader_parameter("flash", _flash)
	mat.set_shader_parameter("flash_col", _flash_col)
	mat.set_shader_parameter("dissolve", _dissolve)
	mat.set_shader_parameter("blink", _blink)
	mat.set_shader_parameter("fade", _alpha)
	var tw := 0.0
	if partner > 0.0:
		tw = partner * (0.55 + 0.45 * sin(anim_time * 9.0 + _phase))
		_flash = maxf(_flash, 0.18 * partner * maxf(0.0, sin(anim_time * 4.5 + _phase)))
		_flash_col = Color(1.0, 0.92, 0.6)
	var want_outline := selected or _glow > 0.0 or tw > 0.0
	mat.set_shader_parameter("outline", (3.0 + 2.0 * tw) / _scale if want_outline else 0.0)
	mat.set_shader_parameter("outline_col", Color(1.0, 0.86, 0.5, 1.0 if selected else maxf(_glow, tw)))
	mat.set_shader_parameter("light_n", light_n)
	mat.set_shader_parameter("light_pos", lights_pos)
	mat.set_shader_parameter("light_col", lights_col)
	_apply(hop_h + hover_y)


func _apply(lift: float) -> void:
	# 그림자: 뒤집어 눕힌 실루엣. 떠오를수록 작고 옅어진다
	var flip := facing * _art_face
	var shrink := 1.0 / (1.0 + lift * 0.012)
	_shadow.scale = Vector2(_scale * flip * shrink, -_scale * 0.34 * shrink)
	_shadow.skew = -0.5 * flip
	_shadow.position = Vector2(lift * 0.25, 1.0)
	_shadow_mat.set_shader_parameter("strength", 0.46 * (1.0 - _dissolve) * _alpha * shrink)
	if _foot != null:
		# 발밑에 납작한 빛 웅덩이. 숨쉬기에 맞춰 아주 조금 커졌다 작아진다
		var w := height * 0.0105 * (1.0 + 0.04 * sin(_phase + float(Time.get_ticks_msec()) * 0.0018))
		_foot.scale = Vector2(w, w * 0.36)
		_foot.position = Vector2(0, -1.0)
		_foot.modulate = Color(T.ALLY_FOOT, T.ALLY_FOOT.a * (1.0 - _dissolve) * _alpha * shrink)


## 발밑 빛 무늬(가운데가 밝고 가장자리로 사라지는 원, 64px). 모든 아군이 나눠 쓴다.
static func _foot_texture() -> Texture2D:
	if _foot_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 64
		gt.height = 64
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		_foot_tex = gt
	return _foot_tex
