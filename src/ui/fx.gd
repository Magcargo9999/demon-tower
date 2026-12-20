extends Sprite2D
## 픽셀 FX 한 번 재생(또는 반복). 시트는 tools/make_fx.py가 만든 가로 띠다.
## 정수 배율 + 최근접 필터로만 키워서 도트가 뭉개지지 않게 한다.

const Art := preload("res://src/ui/art.gd")

var fps := 20.0
var loop := false
var life := -1.0          # 반복 FX의 수명(초). 음수면 끝없이
var delay := 0.0
var vel := Vector2.ZERO
var done: Callable
var _t := 0.0
var _n := 1


static func make(fx_name: String, at: Vector2, px: float = 3.0) -> Sprite2D:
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
	return f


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
	elif i >= _n:
		_finish()
	else:
		frame = i


func _finish() -> void:
	if done.is_valid():
		done.call()
	queue_free()
