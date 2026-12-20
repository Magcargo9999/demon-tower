extends Control
## 쿼터뷰 전장 그리기. 지금은 도형과 글자뿐이고, 그림은 재미 확인 뒤에 얹는다.
## 역할은 형태로, 편은 색으로 구분한다: 근거리=네모, 중거리=마름모, 원거리=동그라미.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Run := preload("res://src/logic/run.gd")
const Battle := preload("res://src/logic/battle.gd")

const TW := 80.0           # 타일 가로
const TH := 40.0           # 타일 세로
const ORIGIN := Vector2(472, 150)  # 전장 (0,0)의 화면 좌표. 왼쪽 버튼과 오른쪽 기둥 사이에 들어간다(와이어프레임 v0.3)
const BODY := 24.0         # 유닛 몸통 중심의 높이

var run: Run = null
var selected := -1
var hover := Vector2i(-1, -1)
var dim := false
var drag_idx := -1  # 끌고 있는 유닛의 편성 번호
var sel_inst := -1  # 고른 설치물 번호
var drag_pos := Vector2.ZERO

var _drawn: Dictionary = {}  # 유닛 id → {pos, fade, flash}: 화면용으로 부드럽게 따라가는 값
var _fx: Array[Dictionary] = []
var _box := StyleBoxFlat.new()


func _ready() -> void:
	_box.set_corner_radius_all(6)
	_box.set_border_width_all(2)
	_box.anti_aliasing = true


static func to_screen(x: float, y: float) -> Vector2:
	return ORIGIN + Vector2((x - y) * TW / 2.0, (x + y) * TH / 2.0)


static func to_field(p: Vector2) -> Vector2:
	var a := (p.x - ORIGIN.x) / (TW / 2.0)
	var b := (p.y - ORIGIN.y) / (TH / 2.0)
	return Vector2((a + b) / 2.0, (b - a) / 2.0)


static func cell_at(p: Vector2) -> Vector2i:
	var f := to_field(p)
	return Vector2i(floori(f.x), floori(f.y))


func reset() -> void:
	_drawn.clear()
	_fx.clear()
	queue_redraw()


func _process(delta: float) -> void:
	var moving := not _fx.is_empty()
	if run != null and run.battle != null:
		for u in run.battle.units:
			if not _drawn.has(u.id):
				_drawn[u.id] = {"pos": Vector2(u.x, u.y), "fade": 1.0, "flash": 0.0}
			var d: Dictionary = _drawn[u.id]
			d["pos"] = (d["pos"] as Vector2).lerp(Vector2(u.x, u.y), minf(1.0, delta * 16.0))
			if not u.alive:
				d["fade"] = maxf(0.0, d["fade"] - delta * 3.0)
			elif d["fade"] < 1.0:  # 부활: 진영 끝에 바로 나타난다
				d["fade"] = 1.0
				d["pos"] = Vector2(u.x, u.y)
			if d["flash"] > 0.0:
				d["flash"] -= delta
		moving = moving or run.phase == "battle"
	for i in range(_fx.size() - 1, -1, -1):
		_fx[i]["t"] += delta
		if _fx[i]["t"] >= _fx[i]["life"]:
			_fx.remove_at(i)
	if moving:
		queue_redraw()


## 전투 이벤트(hit)를 화면 효과로 바꾼다.
func add_hit(e: Dictionary, battle: Battle) -> void:
	var from := battle.units[e["from"]]
	var to := battle.units[e["to"]]
	var p1 := _unit_screen(from) - Vector2(0, BODY)
	var p2 := _unit_screen(to) - Vector2(0, BODY)
	var color := T.GOLD_BRIGHT if from.team == 0 else T.BLOOD_BRIGHT
	var skill: bool = e["skill"]
	if from.attack_range > 1.5:
		_fx.append({"kind": "line", "a": p1, "b": p2, "t": 0.0, "life": 0.22 if skill else 0.12, "color": color, "w": 4.0 if skill else 2.0})
	_fx.append({"kind": "ring", "a": p2, "t": 0.0, "life": 0.3 if skill else 0.16, "r": 34.0 if skill else 18.0, "color": color})
	_fx.append({"kind": "num", "a": p2 - Vector2(0, 30), "t": 0.0, "life": 0.6, "text": str(e["dmg"]), "color": T.BLOOD_BRIGHT if to.team == 0 else T.BONE, "size": 22 if skill else 15})
	if skill:
		_fx.append({"kind": "num", "a": p1 - Vector2(0, 46), "t": 0.0, "life": 0.7, "text": Data.t("unit.%s.skill" % from.type), "color": color, "size": 15})
	if _drawn.has(to.id):
		_drawn[to.id]["flash"] = 0.08


func _unit_screen(u: Battle.Unit) -> Vector2:
	var p: Vector2 = _drawn[u.id]["pos"] if _drawn.has(u.id) else Vector2(u.x, u.y)
	return to_screen(p.x, p.y)


func _draw() -> void:
	var b: Dictionary = Data.balance()["battle"]
	var deploy_on := run != null and run.phase == "deploy"
	_draw_field(int(b["fieldW"]), int(b["fieldH"]), int(b["deployCols"]), deploy_on, 0.8 if dim else 1.0)
	if run == null:
		return

	_draw_installs()
	var list: Array[Dictionary] = []
	var ghosts: Array[Battle.Unit] = []
	var fallen: Array[Vector2] = []  # 쓰러진 결사가 남긴 자리
	if run.battle != null:
		for u in run.battle.units:
			if not _drawn.has(u.id):
				continue
			var d: Dictionary = _drawn[u.id]
			if not u.alive and not u.gone:
				ghosts.append(u)
			if u.gone:
				fallen.append(d["pos"])
			if d["fade"] <= 0.0:
				continue
			list.append({"pip": u.pip, "type": u.type, "team": u.team, "pos": d["pos"], "hp": float(u.hp) / u.max_hp, "gauge": u.skill_ratio(), "alpha": d["fade"], "flash": d["flash"] > 0.0, "selected": false, "pact": u.team == 0 and not u.soul})
	else:
		for i in run.roster.size():
			var u := run.roster[i]
			if u["c"] < 0 or i == drag_idx:
				continue
			list.append({"pip": u["pip"], "type": u["type"], "team": 0, "pos": Vector2(u["c"] + 0.5, u["r"] + 0.5), "hp": -1.0, "gauge": 0.0, "alpha": 1.0, "flash": false, "selected": i == selected, "pact": not u["soul"]})
		for e in run.enemies:
			list.append({"type": e["type"], "team": 1, "pos": Vector2(e["x"], e["y"]), "hp": -1.0, "gauge": 0.0, "alpha": 0.85, "flash": false, "selected": false})
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["pos"].x + p["pos"].y < q["pos"].x + q["pos"].y)
	for g in ghosts:
		_draw_ghost(g)
	for f in fallen:
		var m := to_screen(f.x, f.y) - Vector2(0, BODY * 0.6)
		draw_line(m + Vector2(-9, -9), m + Vector2(9, 9), T.BLOOD_BRIGHT, 3.0, true)
		draw_line(m + Vector2(9, -9), m + Vector2(-9, 9), T.BLOOD_BRIGHT, 3.0, true)
		_text_center(T.FONT_BODY_BOLD, m - Vector2(0, 20), Data.t("battle.gone"), 13, T.BLOOD_BRIGHT)
	for u in list:
		_draw_unit(u)
	_draw_fx()
	if drag_idx >= 0 and drag_idx < run.roster.size() and run.battle == null:
		var f := to_field(drag_pos + Vector2(0, BODY))
		_draw_unit({"type": run.roster[drag_idx]["type"], "team": 0, "pos": f, "hp": -1.0, "gauge": 0.0, "alpha": 0.8, "flash": false, "selected": true})


## 설치물: 칸 안쪽에 색 판과 글자 하나. 판마다 한 번 쓰는 함정은 쓰고 나면 흐려진다.
func _draw_installs() -> void:
	var list: Array = run.battle.installs if run.battle != null else run.installs
	for k in list.size():
		var i: Dictionary = list[k]
		var c := float(i["c"])
		var r := float(i["r"])
		var m := 0.14
		var pts: PackedVector2Array = [to_screen(c + m, r + m), to_screen(c + 1 - m, r + m), to_screen(c + 1 - m, r + 1 - m), to_screen(c + m, r + 1 - m)]
		var fill := T.GOLD
		if i["type"] == "spikes":
			fill = T.BONE_DIM
		elif i["type"] == "altar":
			fill = T.BLOOD
		var alpha := 0.25 if i.get("used", false) else 0.6
		draw_colored_polygon(pts, _a(fill, alpha))
		pts.append(pts[0])
		var lit := run.battle == null and k == sel_inst
		draw_polyline(pts, T.GOLD_BRIGHT if lit else _a(T.INK, 0.8), 2.0 if lit else 1.0, true)
		_text_center(T.FONT_TITLE, to_screen(c + 0.5, r + 0.5), Data.t("inst.%s.mark" % i["type"]), 13, _a(T.BONE, 0.5 if i.get("used", false) else 0.95))


## 죽은 유닛이 부활할 자리와 남은 시간.
func _draw_ghost(u: Battle.Unit) -> void:
	var foot := to_screen(Battle.respawn_x(u.team), u.home_y)
	var mid := foot - Vector2(0, BODY)
	var color := T.GOLD if u.team == 0 else T.BLOOD_BRIGHT
	draw_set_transform(foot, 0.0, Vector2(1.0, 0.45))
	draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 32, _a(color, 0.7), 1.5, true)
	draw_set_transform(Vector2.ZERO)
	_text_center(T.FONT_BODY_BOLD, mid, Data.t("battle.respawnShort", {"n": ceili(maxf(0.0, u.respawn))}), 14, _a(color, 0.95))


func _a(c: Color, alpha: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * alpha)


func _draw_field(w: int, h: int, deploy_cols: int, deploy_on: bool, alpha: float) -> void:
	var depth := Vector2(0, 16)
	var left := to_screen(0, h)
	var bottom := to_screen(w, h)
	var right := to_screen(w, 0)
	draw_colored_polygon([left, bottom, right, right + depth, bottom + depth, left + depth], _a(T.INK, alpha))
	draw_polyline([left, left + depth, bottom + depth, right + depth, right], _a(T.STONE_2, alpha), 1.0)

	for c in w:
		for r in h:
			var pts: PackedVector2Array = [to_screen(c, r), to_screen(c + 1, r), to_screen(c + 1, r + 1), to_screen(c, r + 1)]
			var light := (c + r) % 2 == 0
			draw_colored_polygon(pts, _a(T.STONE_2 if light else T.STONE, alpha * (0.72 if light else 1.0)))
			if deploy_on and c < deploy_cols:
				draw_colored_polygon(pts, _a(T.GOLD, 0.42 if (selected >= 0 or sel_inst >= 0) and hover == Vector2i(c, r) else 0.16))
			elif deploy_on and c >= w - deploy_cols:
				draw_colored_polygon(pts, _a(T.BLOOD, 0.1))
			pts.append(pts[0])
			draw_polyline(pts, _a(T.INK, alpha), 1.0)
	draw_polyline([to_screen(0, 0), to_screen(w, 0), to_screen(w, h), to_screen(0, h), to_screen(0, 0)], _a(T.GOLD, 0.55 * alpha), 1.5, true)


func _text_center(font: Font, pos: Vector2, text: String, size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := pos.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0
	draw_string(font, Vector2(pos.x - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_unit(u: Dictionary) -> void:
	var role: String = Data.balance()["units"][u["type"]]["role"]
	var foot := to_screen(u["pos"].x, u["pos"].y)
	var mid := foot - Vector2(0, BODY)
	var ally: bool = u["team"] == 0
	var alpha: float = u["alpha"]
	var fill := Color.WHITE if u["flash"] else (T.BONE if ally else T.BLOOD)
	var edge := T.GOLD if ally else T.BLOOD_BRIGHT

	draw_set_transform(foot, 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 20.0, Color(0, 0, 0, 0.45 * alpha))
	if u.get("pact", false):  # 결사: 발밑 빨간 테
		draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 40, _a(T.BLOOD_BRIGHT, alpha), 3.0, true)
	if u["selected"]:
		draw_arc(Vector2.ZERO, 28.0, 0.0, TAU, 40, T.GOLD_BRIGHT, 2.5, true)
	draw_set_transform(Vector2.ZERO)

	if role == "melee":
		_box.bg_color = _a(fill, alpha)
		_box.border_color = _a(edge, alpha)
		draw_style_box(_box, Rect2(mid - Vector2(17, 17), Vector2(34, 34)))
	elif role == "mid":
		var pts: PackedVector2Array = [mid + Vector2(0, -21), mid + Vector2(21, 0), mid + Vector2(0, 21), mid + Vector2(-21, 0)]
		draw_colored_polygon(pts, _a(fill, alpha))
		pts.append(pts[0])
		draw_polyline(pts, _a(edge, alpha), 2.5, true)
	else:
		draw_circle(mid, 18.0, _a(fill, alpha))
		draw_arc(mid, 18.0, 0.0, TAU, 32, _a(edge, alpha), 2.5, true)

	_text_center(T.FONT_TITLE, mid, Data.t("unit.%s.mark" % u["type"]), 17, _a(T.INK if ally else T.BONE, alpha))
	if u.get("pip", 0) > 0 and alpha > 0.5:
		T.draw_pip(self, mid + Vector2(20, 14), u["pip"], 8.0)

	if u["hp"] >= 0.0:
		var bar := Rect2(mid + Vector2(-22, -34), Vector2(44, 4))
		draw_rect(bar.grow(1.0).grow_side(SIDE_BOTTOM, 2.0), _a(T.INK, alpha))
		draw_rect(Rect2(bar.position, Vector2(44.0 * u["hp"], 4)), _a(T.GOLD if ally else T.BLOOD_BRIGHT, alpha))
		draw_rect(Rect2(bar.position + Vector2(0, 5), Vector2(44.0 * minf(1.0, u["gauge"]), 1.5)), _a(T.GOLD_BRIGHT, alpha))


func _draw_fx() -> void:
	for f in _fx:
		var k: float = f["t"] / f["life"]
		var color := _a(f["color"], 1.0 - k)
		match f["kind"]:
			"line":
				draw_line(f["a"], f["b"], color, f["w"], true)
			"ring":
				draw_arc(f["a"], f["r"] * (0.4 + 0.6 * k), 0.0, TAU, 32, color, 3.0 * (1.0 - k) + 1.0, true)
			"num":
				_text_center(T.FONT_BODY_BOLD, f["a"] - Vector2(0, 22.0 * k), f["text"], f["size"], color)
