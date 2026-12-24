extends Sprite2D
## 픽셀 FX 한 번 재생(또는 반복). 시트는 tools/make_fx.py가 만든 가로 띠다.
## 정수 배율 + 최근접 필터로만 키워서 도트가 뭉개지지 않게 한다.
## 빛 번짐(v.0.25 A2안): fx.json에 glow(색)·gk(세기)가 있으면 부드러운 원형 빛을 가산 합성으로 뒤에 깐다.
## 도트 모양은 또렷하게 두고 빛만 매끄럽게 번지게 해서 수채 원화 위에서도 겉돌지 않게 한다.

const Art := preload("res://src/ui/art.gd")

var fps := 20.0
var loop := false
var life := -1.0          # 반복 FX의 수명(초). 음수면 끝없이
var delay := 0.0
var vel := Vector2.ZERO
var done: Callable
var glow_k := 1.0         # 부르는 쪽이 빛 세기를 더 키우거나 줄일 때(궁극기 = 크게)
var _t := 0.0
var _n := 1
var _glow: Sprite2D
var _gk := 0.0

static var _glow_tex: GradientTexture2D
static var _add_mat: CanvasItemMaterial


## lit = 원형 빛을 달지. 전장은 fx_layer가 모양대로 번지게 하므로 끈다(메인 화면 등 바로 쓰는 곳만 켠다).
static func make(fx_name: String, at: Vector2, px: float = 3.0, lit: bool = true) -> Sprite2D:
	var info := Art.fx(fx_name)
	var f: Sprite2D = new()
	f.texture = info["tex"]
	f.hframes = int(info["frames"])
	f.fps = float(info["fps"])
	f.loop = bool(info["loop"])
	f._n = int(info["frames"])
	f.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	f.scale = Vector2(px, px)
	f.position = at
	if not lit and info.has("foot"):  # 바닥에서 솟는 시트: at = 발 자리
		f.offset = Vector2(0, float(info["foot"]) - float(info["h"]) * 0.5)
	if lit and info.has("glow"):
		f._add_glow(info)
	return f


func _add_glow(info: Dictionary) -> void:
	if _glow_tex == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 128
		_glow_tex.height = 128
		_add_mat = CanvasItemMaterial.new()
		_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var c: Array = info["glow"]
	_gk = float(info.get("gk", 0.6))
	_glow = Sprite2D.new()
	_glow.texture = _glow_tex
	_glow.material = _add_mat
	_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_glow.show_behind_parent = true
	# 시트 한 칸보다 조금 넓게 번진다(부모 배율을 그대로 물려받는다)
	var span := maxf(float(info["w"]), float(info["h"])) * 1.5 / 128.0
	_glow.scale = Vector2(span, span)
	_glow.modulate = Color(float(c[0]), float(c[1]), float(c[2]), 0.0)
	add_child(_glow)


func tick(delta: float) -> void:
	if delay > 0.0:
		delay -= delta
		visible = delay <= 0.0
		return
	visible = true
	_t += delta
	position += vel * delta
	var i := int(_t * fps)
	if loop:
		frame = i % _n
		if life >= 0.0 and _t >= life:
			_finish()
			return
	elif i >= _n:
		_finish()
		return
	else:
		frame = i
	if _glow != null:
		# 처음 두 칸에 확 밝았다가 끝으로 갈수록 사그라든다. 반복 FX는 은은하게 고정.
		var k := 0.55 if loop else clampf(1.0 - _t * fps / float(_n), 0.0, 1.0)
		var pop := 1.0 + 0.6 * clampf(1.0 - _t * fps / 2.0, 0.0, 1.0) if not loop else 1.0
		_glow.modulate.a = clampf(_gk * glow_k * k * k * pop * 0.5, 0.0, 1.0)


func _finish() -> void:
	if done.is_valid():
		done.call()
	queue_free()
