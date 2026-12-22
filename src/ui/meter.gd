extends RefCounted
## 딜 순위: 전투 중 오른쪽 "전황" 칸의 실시간 순위(Live)와 결과 창의 "판 기록"(Board: 순위표 + 시간별 누적 그래프).
## 수치는 Battle.ally_sheet()(잡몹은 부른 유닛 몫)와 Battle.timeline(1초마다 기록)에서 읽는다. 표 만들기는 meter_rows.gd.


## 전투 중 실시간 순위. 위에 지표 탭(누르거나 Tab), 아래에 최근 처치 두 줄.
class Live extends Control:
	const T := preload("res://src/ui/tokens.gd")
	const Data := preload("res://src/data.gd")
	const R := preload("res://src/ui/meter_rows.gd")
	const ROW := 28.0
	var bt = null
	var metric := 0
	var feed: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func tab_rects() -> Array:
		var out := []
		for i in 3:
			out.append(Rect2(14 + i * 86, 42, 80, 24))
		return out

	## 줄 수에 맞춘 높이(전황 칸 크기를 이것에 맞춘다).
	func want_height() -> float:
		var n := 0 if bt == null else (bt.ally_sheet() as Array).size()
		return 80.0 + n * ROW + 22.0 + 2.0 * 18.0 + 10.0

	func cycle() -> void:
		metric = (metric + 1) % 3
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var rs := tab_rects()
			for i in rs.size():
				if (rs[i] as Rect2).has_point(event.position):
					metric = i
					queue_redraw()
					accept_event()
					return

	func _draw() -> void:
		draw_string(T.FONT_TITLE, Vector2(14, 30), Data.t("meter.title"), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, T.BONE)
		draw_string(T.FONT_BODY, Vector2(150, 28), Data.t("meter.tabHint"), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 164, 11, T.BONE_DIM)
		R.tabs(self, tab_rects(), metric)
		if bt == null:
			return
		var key: String = R.METRICS[metric]
		var rows: Array[Dictionary] = R.ranked(bt, key)
		var total := 0
		var top := 1
		for r in rows:
			total += int(r[key])
			top = maxi(top, int(r[key]))
		var y := 80.0
		for i in rows.size():
			var r: Dictionary = rows[i]
			var v := int(r[key])
			var alive := true
			if int(r["id"]) < bt.units.size():
				alive = bt.units[int(r["id"])].alive
			var dim := 1.0 if alive else 0.55
			draw_string(T.FONT_BODY_BOLD, Vector2(10, y + 13), str(i + 1), HORIZONTAL_ALIGNMENT_RIGHT, 18, 12, Color(T.GOLD_BRIGHT if i == 0 and v > 0 else T.BONE_DIM, dim))
			R.fit(self, T.FONT_BODY, Vector2(36, y + 13), r["name"], 13, 120, Color(T.BONE, dim))
			draw_string(T.FONT_BODY_BOLD, Vector2(150, y + 13), R.num(v), HORIZONTAL_ALIGNMENT_RIGHT, 72, 13, Color(T.BONE, dim))
			var share := "" if total <= 0 else "%d%%" % roundi(100.0 * v / total)
			draw_string(T.FONT_BODY, Vector2(222, y + 13), share, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 236, 11, T.BONE_DIM)
			var bw := size.x - 50.0
			draw_rect(Rect2(36, y + 18, bw, 6), Color(T.STONE_2, 0.7))
			if v > 0:
				draw_rect(Rect2(36, y + 18, maxf(2.0, bw * v / top), 6), Color(r["color"], dim))
			y += ROW
		y += 8.0
		draw_line(Vector2(14, y), Vector2(size.x - 14, y), Color(T.STONE_2, 0.9), 1.0)
		draw_string(T.FONT_BODY_BOLD, Vector2(14, y + 16), Data.t("feed.title"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, T.BONE_DIM)
		if feed.is_empty():
			draw_string(T.FONT_BODY, Vector2(14, y + 34), Data.t("feed.empty"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.BONE_DIM)
		var shown := feed.slice(maxi(0, feed.size() - 2))
		for i in shown.size():
			var line: Dictionary = shown[i]
			R.fit(self, T.FONT_BODY, Vector2(14, y + 34 + i * 18), line["text"], 12, size.x - 28, T.GOLD_BRIGHT if line["ally"] else T.BLOOD_BRIGHT)


## 결과 창의 판 기록: 왼쪽 순위표(준 피해·받은 피해·회복·처치), 오른쪽 시간별 누적 그래프.
## 그래프 지표는 위 탭으로, 표의 줄을 누르면 그 유닛 선만 밝게.
class Board extends ColorRect:
	const T := preload("res://src/ui/tokens.gd")
	const Data := preload("res://src/data.gd")
	const R := preload("res://src/ui/meter_rows.gd")
	const PANEL := Rect2(110, 34, 1060, 652)
	var bt = null
	var title := ""
	var sub := ""
	var metric := 0
	var focus := -1  # 밝게 볼 유닛 번호(-1이면 모두)
	var _rows: Array[Dictionary] = []
	var _colors := {}  # 유닛 번호 → 표 막대·그래프 선 색
	signal closed

	func _init() -> void:
		color = Color(T.INK, 0.86)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func open(battle, head: String, line: String) -> void:
		bt = battle
		title = head
		sub = line
		focus = -1
		visible = true
		queue_redraw()

	func tab_rects() -> Array:
		var out := []
		for i in 3:
			out.append(Rect2(PANEL.position.x + 560 + i * 92, PANEL.position.y + 80, 86, 26))
		return out

	func close_rect() -> Rect2:
		return Rect2(PANEL.end.x - 150, PANEL.position.y + 20, 126, 36)

	func _row_rect(i: int) -> Rect2:
		return Rect2(PANEL.position.x + 26, PANEL.position.y + 148 + i * 34, 508, 32)

	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			return
		accept_event()
		if close_rect().has_point(event.position):
			visible = false
			closed.emit()
			return
		var rs := tab_rects()
		for i in rs.size():
			if (rs[i] as Rect2).has_point(event.position):
				metric = i
				queue_redraw()
				return
		for i in _rows.size():
			if _row_rect(i).has_point(event.position):
				var id := int(_rows[i]["id"])
				focus = -1 if focus == id else id
				queue_redraw()
				return

	func _draw() -> void:
		if bt == null:
			return
		var p := PANEL
		draw_style_box(T.box(T.INK_2, T.GOLD), p)
		draw_string(T.spaced(T.FONT_TITLE, 4), p.position + Vector2(26, 52), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, T.GOLD_BRIGHT)
		var tw := T.spaced(T.FONT_TITLE, 4).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		R.fit(self, T.FONT_BODY, p.position + Vector2(46 + tw, 48), sub, 14, p.size.x - 260 - tw, T.BONE_DIM)
		var cr := close_rect()
		draw_style_box(T.box(T.INK, T.STONE_2), cr)
		draw_string(T.FONT_BODY_BOLD, Vector2(cr.position.x, cr.position.y + 23), Data.t("record.close"), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, 13, T.BONE)
		# 순위표: 준 피해 순(그래프 탭과 상관없이 고정). 선 색도 이 순서로 정해 표 막대와 그래프 선 색을 맞춘다
		_rows = R.ranked(bt, "dealt")
		_colors.clear()
		for i in _rows.size():
			_colors[int(_rows[i]["id"])] = T.CHART[i % T.CHART.size()]
		var x0 := p.position.x + 26
		draw_string(T.FONT_BODY_BOLD, Vector2(x0, p.position.y + 100), Data.t("record.rank"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.BONE)
		var cols := [[0.0, "#", 24.0], [28.0, Data.t("record.unit"), 120.0], [152.0, Data.t("meter.dealt"), 170.0], [326.0, Data.t("meter.taken"), 66.0], [396.0, Data.t("meter.healed"), 60.0], [460.0, Data.t("meter.kills"), 46.0]]
		for c: Array in cols:
			draw_string(T.FONT_BODY, Vector2(x0 + float(c[0]), p.position.y + 136), str(c[1]), HORIZONTAL_ALIGNMENT_LEFT, float(c[2]), 12, T.BONE_DIM)
		var most := {"taken": -1, "healed": -1}
		var best := {"taken": 0, "healed": 0}
		var top := 1
		for r in _rows:
			top = maxi(top, int(r["dealt"]))
			for k: String in most:
				if int(r[k]) > int(best[k]):
					best[k] = int(r[k])
					most[k] = int(r["id"])
		for i in _rows.size():
			var r: Dictionary = _rows[i]
			var rr := _row_rect(i)
			var lit := focus < 0 or focus == int(r["id"])
			if focus == int(r["id"]):
				draw_rect(rr, Color(T.GOLD, 0.16))
			var a := 1.0 if lit else 0.45
			var by := rr.position.y + 21
			draw_string(T.FONT_BODY_BOLD, Vector2(x0, by), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(T.GOLD_BRIGHT if i == 0 else T.BONE_DIM, a))
			R.fit(self, T.FONT_BODY_BOLD, Vector2(x0 + 28, by), r["name"], 13, 118, Color(T.BONE, a))
			var tag := ""
			if i == 0 and int(r["dealt"]) > 0:
				tag = Data.t("record.mostDealt")
			elif int(most["taken"]) == int(r["id"]):
				tag = Data.t("record.mostTaken")
			elif int(most["healed"]) == int(r["id"]):
				tag = Data.t("record.mostHealed")
			if tag != "":
				draw_string(T.FONT_BODY, Vector2(x0 + 28, by + 11), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(T.GOLD_BRIGHT, a))
			var bw := 104.0 * int(r["dealt"]) / top
			if int(r["dealt"]) > 0:
				draw_rect(Rect2(x0 + 152, by - 8, maxf(2.0, bw), 8), Color(_colors[int(r["id"])], a))
			draw_string(T.FONT_BODY_BOLD, Vector2(x0 + 262, by), R.num(int(r["dealt"])), HORIZONTAL_ALIGNMENT_RIGHT, 58, 13, Color(T.BONE, a))
			draw_string(T.FONT_BODY, Vector2(x0 + 326, by), R.num(int(r["taken"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(T.BONE if int(most["taken"]) == int(r["id"]) else T.BONE_DIM, a))
			draw_string(T.FONT_BODY, Vector2(x0 + 396, by), R.num(int(r["healed"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(T.BONE if int(most["healed"]) == int(r["id"]) else T.BONE_DIM, a))
			draw_string(T.FONT_BODY, Vector2(x0 + 460, by), str(int(r["kills"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(T.BONE, a))
			draw_line(Vector2(rr.position.x, rr.end.y), Vector2(rr.end.x, rr.end.y), Color(T.STONE_2, 0.6), 1.0)
		draw_string(T.FONT_BODY, Vector2(x0, p.end.y - 22), Data.t("record.hint"), HORIZONTAL_ALIGNMENT_LEFT, 508, 11, T.BONE_DIM)
		# 그래프
		draw_string(T.FONT_BODY_BOLD, Vector2(p.position.x + 560, p.position.y + 66), Data.t("record.chart"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, T.BONE)
		R.tabs(self, tab_rects(), metric)
		_chart(Rect2(p.position.x + 606, p.position.y + 136, 330, 440))

	## 1초 단위 누적선. 끝점 옆에 이름(겹치면 위아래로 벌린다).
	func _chart(r: Rect2) -> void:
		var key: String = R.METRICS[metric]
		var mi := metric
		var rows: Array[Dictionary] = R.ranked(bt, key)
		var secs := maxf(1.0, float(bt.tick) / float(Data.balance()["battle"]["tickRate"]))
		var vmax := 1
		for row in rows:
			vmax = maxi(vmax, int(row[key]))
		var step := _nice(vmax / 4.0)
		var ymax := step * ceili(float(vmax) / step)
		for g in 5:
			var gy := r.end.y - r.size.y * g / 4.0
			draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(T.STONE_2, 0.7), 1.0)
			draw_string(T.FONT_BODY, Vector2(r.position.x - 50, gy + 4), R.num(roundi(ymax * g / 4.0)), HORIZONTAL_ALIGNMENT_RIGHT, 44, 10, T.BONE_DIM)
		for s: float in [0.0, secs * 0.5, secs]:
			var sx := r.position.x + r.size.x * s / secs
			draw_string(T.FONT_BODY, Vector2(sx - 30, r.end.y + 16), Data.t("record.sec", {"n": roundi(s)}), HORIZONTAL_ALIGNMENT_CENTER, 60, 10, T.BONE_DIM)
		var ends: Array = []
		for i in rows.size():
			var row: Dictionary = rows[i]
			var id := int(row["id"])
			var pts := PackedVector2Array([Vector2(r.position.x, r.end.y)])
			for s in bt.timeline.size():
				var smp: Dictionary = bt.timeline[s]
				var v := int((smp[id] as Array)[mi]) if smp.has(id) else 0
				pts.append(Vector2(r.position.x + r.size.x * (s + 1) / secs, r.end.y - r.size.y * v / ymax))
			var end := Vector2(r.end.x, r.end.y - r.size.y * int(row[key]) / ymax)
			pts.append(end)
			var lit := focus < 0 or focus == id
			var col: Color = _colors.get(id, T.BONE_DIM)
			draw_polyline(pts, Color(col, 1.0 if lit else 0.25), 3.0 if focus == id or (focus < 0 and i == 0) else 2.0, true)
			ends.append({"y": end.y, "name": row["name"], "col": Color(col, 1.0 if lit else 0.35)})
		ends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))
		var last := -INF
		for e: Dictionary in ends:
			var y := maxf(float(e["y"]), last + 14.0)
			last = y
			R.fit(self, T.FONT_BODY_BOLD, Vector2(r.end.x + 8, y + 4), e["name"], 11, 96, e["col"])

	static func _nice(v: float) -> int:
		var mag := pow(10.0, floorf(log(maxf(1.0, v)) / log(10.0)))
		for m: float in [1.0, 2.0, 5.0, 10.0]:
			if m * mag >= v:
				return maxi(1, roundi(m * mag))
		return maxi(1, roundi(10.0 * mag))
