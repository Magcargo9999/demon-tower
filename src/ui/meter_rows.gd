extends RefCounted
## 딜 순위 화면(meter.gd)이 같이 쓰는 표 만들기·숫자·글 맞추기.

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")

const METRICS := ["dealt", "taken", "healed"]


## 지표 순으로 줄 세운 아군 표. 같은 이름이 둘 이상이면 뒤의 것에 번호를 붙인다(고블린, 고블린 2).
static func ranked(bt, metric: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = bt.ally_sheet()
	var seen := {}
	for r in rows:
		var nm := Data.t("unit.%s.name" % r["type"])
		seen[nm] = int(seen.get(nm, 0)) + 1
		r["name"] = nm if int(seen[nm]) == 1 else "%s %d" % [nm, int(seen[nm])]
		r["color"] = T.role_color(Data.balance()["units"].get(r["type"], {}).get("roles", []))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a[metric]) != int(b[metric]):
			return int(a[metric]) > int(b[metric])
		return int(a["id"]) < int(b["id"]))
	return rows


static func num(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


## 글이 폭을 넘으면 글자 크기를 줄여 맞춘다(최소 9).
static func fit(ci: CanvasItem, font: Font, pos: Vector2, text: String, size: int, width: float, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var sz := size
	while sz > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > width:
		sz -= 1
	ci.draw_string(font, pos, text, align, width, sz, color)


## 지표 탭 세 칸. 고른 칸은 금빛으로 채운다.
static func tabs(ci: CanvasItem, rects: Array, metric: int) -> void:
	for i in rects.size():
		var r: Rect2 = rects[i]
		var on := i == metric
		ci.draw_style_box(T.box(T.GOLD if on else T.INK, T.GOLD_BRIGHT if on else T.STONE_2), r)
		ci.draw_string(T.FONT_BODY_BOLD if on else T.FONT_BODY, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 4.5), Data.t("meter." + METRICS[i]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, T.INK if on else T.BONE_DIM)


