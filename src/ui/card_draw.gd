extends RefCounted
## 카드·장비 그림 공용 함수(전리품, 팩 까기, 가방 칩, 정보 카드 장비 칸).

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Art := preload("res://src/ui/art.gd")
const Gear := preload("res://src/logic/gear.gd")
const Power := preload("res://src/logic/power.gd")

const PIP_COL := [Color("e9dfc8"), Color("c9453a"), Color("6aa0d8"), Color("7fb069"), Color("b8b8c8"), Color("d8a24a"), Color("8e5fc4")]


## 카드 이름.
static func card_name(c: Dictionary) -> String:
	var id := str(c.get("id", ""))
	match str(c.get("kind", "")):
		"unit":
			return Data.t("unit.%s.name" % id)
		"install":
			return Data.t("inst.%s.name" % id)
		"gear":
			return Data.t("gear.%s.name" % id)
		"item":
			return Data.t("item.%s.name" % id)
		"perk":
			return Data.t("perk.%s.name" % id)
	return id


## 카드 한 줄 설명.
static func card_desc(c: Dictionary) -> String:
	var id := str(c.get("id", ""))
	match str(c.get("kind", "")):
		"unit":
			var d: Dictionary = Data.balance()["units"].get(id, {})
			var tier := Data.t("tier.%d" % clampi(int(d.get("tier", 0)), 0, 2))
			if d.get("epic", false):
				return Data.t("unit.%s.skillDesc" % id)
			if d.get("mutation", false):
				tier = Data.t("merge.mutTag") + " " + tier
			elif d.get("hybrid", false):
				tier = Data.t("merge.hybridTag") + " " + tier
			return Data.t("ex.unitSub", {"tier": tier, "pip": int(c.get("pip", 0))})
		"install":
			return Data.t("inst.%s.short" % id)
		"gear":
			return Data.t("gear.%s.desc" % id)
		"item":
			return "%s · %s" % [Data.t("item.%s.when" % id), Data.t("item.%s.desc" % id)]
		"perk":
			return Data.t("perk.%s.desc" % id)
	return ""


## 카드 가운데 그림: 유닛 초상, 설치물 그림, 장비 주사위, 소모품·퍽 문양.
static func draw_icon(ci: CanvasItem, c: Dictionary, rect: Rect2) -> void:
	var id := str(c.get("id", ""))
	match str(c.get("kind", "")):
		"unit":
			Art.draw_portrait(ci, id, rect)
			if int(c.get("pip", 0)) > 0:
				T.draw_pip(ci, rect.position + Vector2(rect.size.x - 4, 8), int(c["pip"]), 9.0)
			draw_unit_tag(ci, id, rect.position + Vector2(2, 2), minf(9.0, rect.size.x * 0.09))
		"install":
			var tex := Art.tex("props/" + id)
			if tex != null:
				var s := minf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height()) * 1.25
				var sz := Vector2(tex.get_width(), tex.get_height()) * s
				ci.draw_texture_rect(tex, Rect2(rect.get_center() - sz / 2.0 + Vector2(0, 6), sz), false)
		"gear":
			draw_gear(ci, id, rect.get_center(), minf(rect.size.x, rect.size.y) * 0.36)
		"item", "perk":
			var cc := rect.get_center()
			var rr := minf(rect.size.x, rect.size.y) * 0.4
			var col := Color("7a1c1a") if str(c["kind"]) == "perk" else Color("3a3048")
			ci.draw_circle(cc, rr, col)
			ci.draw_arc(cc, rr, 0, TAU, 40, T.GOLD, 2.0)
			ci.draw_arc(cc, rr * 0.8, 0, TAU, 40, Color(T.GOLD, 0.4), 1.0)
			var key := "item.%s.name" % id if str(c["kind"]) == "item" else "perk.%s.name" % id
			var mark := Data.t(key).substr(0, 1)
			ci.draw_string(T.FONT_TITLE, cc + Vector2(-rr, rr * 0.36), mark, HORIZONTAL_ALIGNMENT_CENTER, rr * 2.0, int(rr * 1.0), T.GOLD_BRIGHT)


## 장비 그림: 재료는 눈 색 주사위 한 면, 완성은 두 면이 겹친 금테.
static func draw_gear(ci: CanvasItem, id: String, at: Vector2, half: float) -> void:
	if Gear.is_material(id):
		var p := Gear.pip_of(id)
		ci.draw_style_box(T.box(Color(PIP_COL[p], 0.28), PIP_COL[p], 2), Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0))
		T.draw_pip(ci, at, p, half * 0.8)
	elif Gear.is_item(id):
		var a := int(id.substr(1, 1))
		var b := int(id.substr(2, 1))
		var h := half * 0.78
		ci.draw_style_box(T.box(Color(PIP_COL[a], 0.3), PIP_COL[a], 2), Rect2(at - Vector2(half, half), Vector2(h, h) * 2.0))
		T.draw_pip(ci, at - Vector2(half - h, half - h), a, h * 0.75)
		var o := at + Vector2(half - h, half - h)
		ci.draw_style_box(T.box(Color(PIP_COL[b], 0.3), T.GOLD_BRIGHT, 2), Rect2(o - Vector2(h, h), Vector2(h, h) * 2.0))
		T.draw_pip(ci, o, b, h * 0.75)


## 유닛 카드 왼쪽 위: 역할 문장(고리 = 등급 색) + 위력 숫자. 대기석·팩·전리품 카드가 같이 쓴다.
static func draw_unit_tag(ci: CanvasItem, type: String, at: Vector2, r: float, lv: int = 0, soul: bool = true) -> void:
	var d: Dictionary = Data.balance()["units"].get(type, {})
	if d.is_empty():
		return
	var tier := int(d.get("tier", 0))
	var x := at.x + r
	for role in d.get("roles", []):
		T.draw_role_badge(ci, Vector2(x, at.y + r), r, str(role), tier)
		x += r * 2.0 + 2.0
	var tx := Data.t("power.n", {"n": Power.of_type(type, lv, soul)})
	var fs := int(clampf(r * 1.3, 10.0, 13.0))
	var base := Vector2(x - r + 2.0, at.y + r + fs * 0.36)
	ci.draw_string_outline(T.FONT_BODY_BOLD, base, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(T.INK, 0.9))
	ci.draw_string(T.FONT_BODY_BOLD, base, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.tier_color(tier))
