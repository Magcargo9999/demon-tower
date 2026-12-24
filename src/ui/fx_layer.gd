extends Node
## 전투 이펙트 전용 도트 화면(v.0.26 "정돈 픽셀 + 빛").
## 시트·도형·알갱이를 모두 작은 화면(640×360, 도트 한 알 = 전장 좌표 2칸)에 그린 뒤 최근접으로 키운다.
## 그래서 돌리거나 기울여도 도트 크기가 하나로 맞는다. 층은 둘: 바닥(유닛 아래)·위(유닛 위).
## 빛은 fx_glow 셰이더가 밝은 색만 모양대로 번지게 해 더하기로 얹는다. 아무것도 없으면 그리기를 멈춘다.

const Fx := preload("res://src/ui/fx.gd")
const GLOW_SHADER := preload("res://src/ui/shaders/fx_glow.gdshader")
const GRID := 2.0
const SIZE := Vector2i(640, 360)
const GLOW_SIZE := Vector2i(320, 180)
const MAX_BITS := 420   # 알갱이 상한(웹판에서도 가볍게)

## tools/make_fx.py RAMPS와 같은 값. 어두운 쪽 → 밝은 쪽.
const RAMPS := {
	"gold": [Color("3a1a1e"), Color("8a3b1c"), Color("d97a22"), Color("ffb93a"), Color("ffe58a"), Color("fffbe6")],
	"blood": [Color("2b0a20"), Color("6e1230"), Color("c2203a"), Color("ff5546"), Color("ffab84"), Color("fff0e2")],
	"fire": [Color("3a0f1c"), Color("8f1f1a"), Color("e0481a"), Color("ff8a24"), Color("ffd257"), Color("fffbe0")],
	"bone": [Color("26263f"), Color("565a80"), Color("9aa0c4"), Color("d3d8ea"), Color("ffffff")],
	"smoke": [Color("1a1418"), Color("362c33"), Color("5a4c52"), Color("7d6d6c"), Color("9c8c86")],
	"dust": [Color("4d352b"), Color("745740"), Color("947558"), Color("a08868")],
	"mist": [Color("1b1326"), Color("3a2c4d"), Color("5d4a73"), Color("83709a")],
	"soul": [Color("1f1240"), Color("4a2a8c"), Color("8354d8"), Color("b995ff"), Color("ece0ff"), Color("ffffff")],
	"leaf": [Color("0f2e2a"), Color("1f6a45"), Color("4fb456"), Color("a2ea70"), Color("eaffc0")],
}
const INK := Color("1a0f14")

## 도트 글리프(알갱이 모양). '#' = 칠한다.
const GLYPHS := {
	"plus": ["..#..", "..#..", "#####", "..#..", "..#.."],
	"note": ["..##", "..#.", "..#.", "###.", "###."],
	"up": ["..#..", ".###.", "##.##", "#...#"],
	"star": ["..#..", ".###.", "#####", ".###.", "..#.."],
	"chip": [".##.", "####", "####", ".##."],
	"bone": ["##..", "###.", ".###", "..##"],
	"bang": ["##", "##", "##", "..", "##"],
}


class Paper:
	extends Node2D
	var fn: Callable

	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


var ground_view: Sprite2D
var top_view: Sprite2D
var glow_view: Sprite2D
var draw_ground: Callable   # arena가 바닥층에 직접 그리는 것(장판·인장). 좌표는 전장 좌표 그대로
var draw_top: Callable      # 위층에 직접 그리는 것(상태 표시)
var _vp_low: SubViewport
var _vp_top: SubViewport
var _vp_glow: SubViewport
var _low: Node2D            # 바닥 시트가 달리는 곳
var _top: Node2D
var _papers: Array[Paper] = []
var _bits: Array[Dictionary] = []     # 알갱이
var _shapes: Array[Dictionary] = []   # 코드 도형(고리·줄기·번개·불기둥 줄 …)
var _idle := 0


func _init() -> void:
	_vp_low = _screen(SIZE)
	_vp_top = _screen(SIZE)
	_low = _stage(_vp_low, true)
	_top = _stage(_vp_top, false)
	_vp_glow = SubViewport.new()
	_vp_glow.size = GLOW_SIZE
	_vp_glow.disable_3d = true
	_vp_glow.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var r := ColorRect.new()
	r.size = GLOW_SIZE
	var m := ShaderMaterial.new()
	m.shader = GLOW_SHADER
	r.material = m
	_vp_glow.add_child(r)
	add_child(_vp_low)
	add_child(_vp_top)
	add_child(_vp_glow)
	ground_view = _show(_vp_low, GRID, CanvasItem.TEXTURE_FILTER_NEAREST)
	top_view = _show(_vp_top, GRID, CanvasItem.TEXTURE_FILTER_NEAREST)
	glow_view = _show(_vp_glow, 1280.0 / GLOW_SIZE.x, CanvasItem.TEXTURE_FILTER_LINEAR)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_view.material = add
	glow_view.modulate = Color(1.0, 0.9, 0.8) * 0.95
	_set_live(false)


func _ready() -> void:
	var m := (_vp_glow.get_child(0) as ColorRect).material as ShaderMaterial
	m.set_shader_parameter("top_tex", _vp_top.get_texture())
	m.set_shader_parameter("low_tex", _vp_low.get_texture())


func _screen(s: Vector2i) -> SubViewport:
	var v := SubViewport.new()
	v.size = s
	v.transparent_bg = true
	v.disable_3d = true
	v.snap_2d_transforms_to_pixel = true
	v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return v


## 작은 화면 안의 무대: 전장 좌표를 그대로 쓰도록 1/GRID로 줄여 둔다. 도형 종이 → 시트 → 알갱이 순서로 겹친다.
func _stage(vp: SubViewport, low: bool) -> Node2D:
	var root := Node2D.new()
	root.scale = Vector2.ONE / GRID
	vp.add_child(root)
	var under := Paper.new()
	under.fn = _paint_shapes.bind(low)
	root.add_child(under)
	var sheets := Node2D.new()
	root.add_child(sheets)
	var bits := Paper.new()
	bits.fn = _paint_bits.bind(low)
	root.add_child(bits)
	_papers.append(under)
	_papers.append(bits)
	return sheets


func _show(vp: SubViewport, k: float, filter: CanvasItem.TextureFilter) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = vp.get_texture()
	s.centered = false
	s.scale = Vector2(k, k)
	s.texture_filter = filter
	return s


func _set_live(on: bool) -> void:
	for vp: SubViewport in [_vp_low, _vp_top, _vp_glow]:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	for v: Sprite2D in [ground_view, top_view, glow_view]:
		v.visible = on


func clear() -> void:
	_bits.clear()
	_shapes.clear()
	for n: Node2D in [_low, _top]:
		for f in n.get_children():
			f.queue_free()


# ---------------------------------------------------------------- 내보내기

## 시트 하나. k는 크기 배율(1 = 시트 그대로, 도트는 항상 한 격자). low = 유닛 아래 바닥층.
func sheet(fx_name: String, at: Vector2, k: float = 1.0, rot: float = 0.0, delay: float = 0.0, low: bool = false) -> Fx:
	var f: Fx = Fx.make(fx_name, at, GRID * k, false)
	f.rotation = rot
	f.delay = delay
	f.visible = delay <= 0.0
	(_low if low else _top).add_child(f)
	return f


## 알갱이 n개를 뿌린다. o: ramp, dir(라디안), spread, v0·v1(속도), g(중력), drag, life, size(도트), floor(튕길 바닥 y), kind(streak·dot·puff·글리프 이름), low, r(흩어진 반경), delay
func spray(at: Vector2, n: int, o: Dictionary) -> void:
	for i in n:
		if _bits.size() >= MAX_BITS:
			return
		var a: float = float(o.get("dir", 0.0)) + (randf() - 0.5) * float(o.get("spread", TAU))
		var sp := lerpf(float(o.get("v0", 60.0)), float(o.get("v1", 160.0)), randf())
		var r := float(o.get("r", 0.0))
		var off := Vector2(randf() - 0.5, (randf() - 0.5) * 0.6) * 2.0 * r
		var v := Vector2(cos(a), sin(a)) * sp
		if o.get("to", null) == null:
			off += v * 0.03   # 한가운데 뭉쳐 시작하지 않게
		_bits.append({
			"p": at + off, "v": v,
			"g": float(o.get("g", 0.0)), "drag": float(o.get("drag", 2.0)),
			"t": -float(o.get("delay", 0.0)) - randf() * float(o.get("jitter", 0.0)),
			"life": float(o.get("life", 0.4)) * randf_range(0.65, 1.15),
			"s": float(o.get("size", 1.0)) * randf_range(0.8, 1.2), "ramp": RAMPS[str(o.get("ramp", "gold"))],
			"kind": str(o.get("kind", "streak")), "low": bool(o.get("low", false)),
			"floor": float(o.get("floor", INF)), "sway": randf() * TAU if o.get("sway", false) else -1.0,
			"to": o.get("to", null), "from": at + off})


## 코드 도형 하나. kind와 값은 _paint_shapes 참고. life초 뒤 사라진다. t를 음수로 주면 늦게 시작한다.
func shape(d: Dictionary) -> void:
	if not d.has("t"):
		d["t"] = 0.0
	_shapes.append(d)


# ---------------------------------------------------------------- 매 프레임

func tick(dt: float, always: bool) -> void:
	for n: Node2D in [_low, _top]:
		for f in n.get_children():
			(f as Fx).tick(dt)
	for i in range(_bits.size() - 1, -1, -1):
		var b: Dictionary = _bits[i]
		b["t"] += dt
		var t: float = b["t"]
		if t < 0.0:
			continue
		if t >= float(b["life"]):
			_bits.remove_at(i)
			continue
		if b["to"] != null:   # 목표로 빨려 드는 알갱이(영혼·회복)
			var k: float = t / float(b["life"])
			b["p"] = (b["from"] as Vector2).lerp(b["to"], k * k * (3.0 - 2.0 * k)) + (b["v"] as Vector2) * sin(k * PI) * 0.35
			continue
		var v: Vector2 = b["v"]
		v *= maxf(0.0, 1.0 - float(b["drag"]) * dt)
		v.y += float(b["g"]) * dt
		var p: Vector2 = (b["p"] as Vector2) + v * dt
		if p.y > float(b["floor"]) and v.y > 0.0:
			p.y = float(b["floor"])
			v = Vector2(v.x * 0.5, -v.y * 0.35)
		if float(b["sway"]) >= 0.0:
			p.x += sin(t * 9.0 + float(b["sway"])) * 22.0 * dt
		b["v"] = v
		b["p"] = p
	for i in range(_shapes.size() - 1, -1, -1):
		_shapes[i]["t"] += dt
		if float(_shapes[i]["t"]) >= float(_shapes[i]["life"]):
			_shapes.remove_at(i)
	var busy := always or not _bits.is_empty() or not _shapes.is_empty() or _low.get_child_count() > 0 or _top.get_child_count() > 0
	_idle = 0 if busy else _idle + 1
	if _idle < 3:   # 비운 화면을 두 번 그린 뒤에 멈춘다(마지막 그림이 남지 않게)
		_set_live(true)
		for p in _papers:
			p.queue_redraw()
	elif _idle == 3:
		_set_live(false)


# ---------------------------------------------------------------- 도트 그리기 도구(전장 좌표를 받아 격자에 맞춘다)

static func snap(p: Vector2) -> Vector2:
	return (p / GRID).floor() * GRID


static func ramp_at(ramp: Array, k: float) -> Color:
	return ramp[clampi(int(k * ramp.size()), 0, ramp.size() - 1)]


static func px(ci: CanvasItem, p: Vector2, w: int, h: int, col: Color) -> void:
	ci.draw_rect(Rect2(snap(p) - Vector2(w / 2, h / 2) * GRID, Vector2(w, h) * GRID), col)


## 격자 타원 고리. step = 점 사이 각도 간격이 1칸이 되게 알아서 정한다. gap(0~1)이 커지면 끊긴 점선이 된다.
static func ring(ci: CanvasItem, at: Vector2, rx: float, ry: float, w: int, col: Color, gap: float = 0.0, seg: int = 12, turn: float = 0.0) -> void:
	var n := clampi(int(TAU * maxf(rx, ry) / GRID * 1.1), 8, 400)
	var last := Vector2(INF, INF)
	for i in n:
		var k := float(i) / n
		if gap > 0.0 and fposmod(k * seg + turn, 1.0) < gap:
			continue
		var a := k * TAU
		var p := snap(at + Vector2(cos(a) * rx, sin(a) * ry))
		if p == last:
			continue
		last = p
		ci.draw_rect(Rect2(p, Vector2(w, maxi(1, w - 1)) * GRID), col)


## 격자 타원 채우기(줄 단위).
static func disc(ci: CanvasItem, at: Vector2, rx: float, ry: float, col: Color) -> void:
	var y := snap(Vector2(0, at.y - ry)).y
	while y <= at.y + ry:
		var q := 1.0 - pow((y + GRID * 0.5 - at.y) / maxf(ry, 0.1), 2.0)
		if q > 0.0:
			var hw := snap(Vector2(rx * sqrt(q), 0)).x
			ci.draw_rect(Rect2(snap(Vector2(at.x, 0)).x - hw, y, hw * 2.0 + GRID, GRID), col)
		y += GRID


## 끝이 뾰족한 줄기: 굵기 w(전장 좌표), 꼬리 a → 머리 b. 먹선 + 램프 두 겹 + 흰 심.
static func lance(ci: CanvasItem, a: Vector2, b: Vector2, w: float, ramp: Array, k: float, ink: bool = true) -> void:
	var d := b - a
	if d.length() < 4.0 or w < 0.5:
		return
	var n := d.normalized().orthogonal()
	var neck := b - d.normalized() * minf(d.length() * 0.35, w * 3.0)
	var top := ramp.size() - 1
	var drop := int(k * 3.0)
	var layers: Array = [[w + GRID, INK], [w, ramp[maxi(1, top - 3 - drop)]], [w * 0.62, ramp[maxi(1, top - 1 - drop)]], [w * 0.28, ramp[maxi(1, top - drop)]]]
	for i in range(0 if ink else 1, layers.size()):
		var h: float = layers[i][0]
		if h < 0.9:
			continue
		ci.draw_colored_polygon([a, neck + n * h, b + d.normalized() * (h if i == 0 else 0.0), neck - n * h], layers[i][1])


## 지그재그 번개. seed가 같으면 같은 모양.
static func zigzag(a: Vector2, b: Vector2, amp: float, seed_v: int) -> PackedVector2Array:
	var pts: PackedVector2Array = [a]
	var n := maxi(3, int(a.distance_to(b) / 16.0))
	var o := (b - a).normalized().orthogonal()
	for i in range(1, n):
		var h := fposmod(sin(float(seed_v) * 12.9 + i * 78.2) * 43758.5, 1.0) - 0.5
		pts.append(a.lerp(b, float(i) / n) + o * h * 2.0 * amp)
	pts.append(b)
	return pts


static func glyph(ci: CanvasItem, name: String, at: Vector2, col: Color, s: int = 1, ink: bool = false) -> void:
	var g: Array = GLYPHS[name]
	var w := (g[0] as String).length()
	var o := snap(at) - Vector2(w * s / 2, g.size() * s / 2) * GRID
	for pass_i in (2 if ink else 1):
		for y in g.size():
			var line: String = g[y]
			for x in w:
				if line[x] != "#":
					continue
				var r := Rect2(o + Vector2(x, y) * s * GRID, Vector2(s, s) * GRID)
				if ink and pass_i == 0:
					ci.draw_rect(Rect2(r.position - Vector2(GRID, 0), r.size + Vector2(GRID * 2.0, 0)), INK)
					ci.draw_rect(Rect2(r.position - Vector2(0, GRID), r.size + Vector2(0, GRID * 2.0)), INK)
				else:
					ci.draw_rect(r, col)


# ---------------------------------------------------------------- 알갱이·도형 그리기

func _paint_bits(ci: CanvasItem, low: bool) -> void:
	for b in _bits:
		var t: float = b["t"]
		if t < 0.0 or bool(b["low"]) != low:
			continue
		var k: float = t / float(b["life"])
		var ramp: Array = b["ramp"]
		var col := ramp_at(ramp, 1.0 - k * 0.8)
		var p: Vector2 = b["p"]
		match str(b["kind"]):
			"streak":   # 빠를수록 길게 늘어난다
				var tail: Vector2 = (b["v"] as Vector2) * 0.032 * (1.0 - k)
				var n := clampi(int(tail.length() / GRID), 0, 7)
				for i in range(n, 0, -1):
					px(ci, p - tail * (float(i) / n), 1, 1, ramp_at(ramp, (1.0 - k * 0.8) * (1.0 - 0.6 * i / n)))
				var s := 2 if float(b["s"]) > 1.4 and k < 0.6 else 1
				px(ci, p, s, s, col)
			"dot":
				var s := maxi(1, roundi(float(b["s"]) * (1.0 - k * 0.7)))
				px(ci, p, s, s, col)
			"chunk":    # 돌·뼈 조각: 두 단 명암 + 먹선
				var s := maxi(1, roundi(float(b["s"]) * (1.0 if k < 0.7 else 0.6)))
				if s > 1:
					px(ci, p + Vector2(GRID, GRID), s, s, INK)   # 오른쪽 아래만 어둡게(작은 조각을 다 두르면 구슬처럼 보인다)
				px(ci, p, s, s, ramp[mini(ramp.size() - 2, 2)])
				px(ci, p - Vector2(GRID * 0.5, GRID * 0.5), maxi(1, s - 1), maxi(1, s / 2), ramp[ramp.size() - 1])
			"puff":     # 뭉게 한 덩이: 커졌다가 줄어든다
				var r := float(b["s"]) * GRID * sin(clampf(k * 1.1 + 0.12, 0.0, 1.0) * PI)
				if r > 1.0:
					disc(ci, p, r + GRID * 0.5, r, ramp[1])
					disc(ci, p - Vector2(r * 0.2, r * 0.28), r * 0.72, r * 0.68, ramp[mini(ramp.size() - 1, 2 + int(1.0 - k + 0.4))])
			_:          # 글리프
				if k > 0.8 and int(t * 30.0) % 2 == 0:
					continue
				glyph(ci, str(b["kind"]), p, ramp_at(ramp, 0.95 - k * 0.45), 1, true)


func _paint_shapes(ci: CanvasItem, low: bool) -> void:
	if low and draw_ground.is_valid():
		draw_ground.call(ci)
	for s in _shapes:
		var t: float = s["t"]
		if t < 0.0 or bool(s.get("low", false)) != low:
			continue
		var k: float = t / float(s["life"])
		var ramp: Array = RAMPS[str(s.get("ramp", "gold"))]
		var top := ramp.size() - 1
		match str(s["kind"]):
			"ring":     # 퍼지는 고리: p, r, w. 굵은 앞면이 가늘어지다 점선으로 끊긴다
				var r := float(s["r"]) * (1.0 - pow(1.0 - k, 2.6))
				var w := maxi(1, roundi(float(s.get("w", 3)) * (1.0 - k)))
				var c: Color = ramp[clampi(top - 1 - int(k * 3.0), 1, top)]
				if w > 1:
					ring(ci, s["p"], r - w * GRID * 0.7, (r - w * GRID * 0.7) * 0.5, w, ramp[clampi(top - 3 - int(k * 2.0), 1, top)], maxf(0.0, k - 0.5) * 1.2, 14)
				ring(ci, s["p"], r, r * 0.5, w, c, maxf(0.0, k - 0.45) * 1.5, 14)
			"halo":     # 서 있는 고리(벨·포효): 바닥이 아니라 화면을 보고 둥글게
				var r := float(s["r"]) * (1.0 - pow(1.0 - k, 2.2))
				ring(ci, s["p"], r, r * 0.86, maxi(1, roundi(3.0 * (1.0 - k))), ramp[clampi(top - 1 - int(k * 3.0), 1, top)], maxf(0.0, k - 0.35) * 1.3, 10)
			"lance":    # 찌르기 한 줄: a → b로 뻗었다가 꼬리부터 접힌다
				var a: Vector2 = s["a"]
				var b: Vector2 = s["b"]
				var head := a.lerp(b, ease(minf(1.0, k * 3.2), 0.4))
				var tail := a.lerp(b, clampf(k * 1.35 - 0.3, 0.0, 0.94))
				lance(ci, tail, head, float(s["w"]) * (1.0 - k * 0.7), ramp, k, bool(s.get("ink", true)))
			"dash":     # 돌진 잔상: 길이가 다른 바람 줄 여럿이 꼬리부터 사라진다
				var a: Vector2 = s["a"]
				var b: Vector2 = s["b"]
				var o := (b - a).normalized().orthogonal()
				for j in 6:
					var h := fposmod(sin(j * 7.3 + a.x) * 91.7, 1.0)
					var off := o * (j - 2.5) * 9.0 * float(s.get("k", 1.0))
					var q0 := clampf(h * 0.4 + k * 1.25, 0.0, 1.0)
					var q1 := clampf(0.75 + h * 0.3, 0.0, 1.0)
					if q0 < q1:
						ci.draw_line(snap(a.lerp(b, q0) + off), snap(a.lerp(b, q1) + off), ramp[clampi(top - 1 - int(h * 3.0) - int(k * 2.0), 1, top)], GRID * (2.0 if j % 3 == 1 and k < 0.5 else 1.0))
			"bolt":     # 번개: 세 번 모양이 바뀌며 튄다
				var pts := zigzag(s["a"], s["b"], 11.0 * (1.0 - k * 0.5), int(t * 26.0) + int(s.get("seed", 0)))
				if k < 0.75:
					ci.draw_polyline(pts, ramp[1], GRID * 3.0)
				ci.draw_polyline(pts, ramp[top if k < 0.5 else top - 1], GRID)
			"stream":   # 이어 주는 빛줄(회복·지휘·도발): 굽은 길을 따라 구슬이 흘러간다
				var a: Vector2 = s["a"]
				var b: Vector2 = s["b"]
				var mid := (a + b) * 0.5 - Vector2(0, minf(70.0, a.distance_to(b) * 0.28))
				var n := maxi(6, int(a.distance_to(b) / 9.0))
				for i in n + 1:
					var q := float(i) / n
					var front := k * 1.9
					if q > front or q < front - 0.8:
						continue
					var p := a.lerp(mid, q).lerp(mid.lerp(b, q), q)
					var near := 1.0 - (front - q) / 0.8
					var w := maxi(1, roundi(float(s.get("w", 2.0)) * near + 0.4))
					px(ci, p, w, w, ramp[clampi(1 + int(near * (top - 0.5)), 1, top)])
			"beam":     # 굵은 광선: 먹선 + 세 겹, 가장자리가 떨린다
				var a: Vector2 = s["a"]
				var b: Vector2 = s["b"]
				var w := float(s["w"]) * (1.0 - pow(k, 2.0)) * (0.85 + 0.15 * sin(t * 90.0))
				var head := a.lerp(b, minf(1.0, k * 5.0))
				for l: Array in [[w + GRID * 2.0, ramp[1]], [w, ramp[top - 2]], [w * 0.5, ramp[top]]]:
					ci.draw_line(a, head, l[1], maxf(GRID, float(l[0])))
	if not low and draw_top.is_valid():
		draw_top.call(ci)
