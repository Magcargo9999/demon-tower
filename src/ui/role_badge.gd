extends Control
## 역할 문장(시안 A)과 위력 숫자(시안 B) 한 줄: 배치 화면 머리 위, 대기석·전투 줄·팩 카드·정보 카드.
## 문장 고리 색 = 등급(동·은·금·핏빛), 문장 그림 색 = 역할 묶음(앞줄 파랑·딜러 주황·지원 보라).

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Power := preload("res://src/logic/power.gd")

var roles: Array = []
var tier := 0
var power := -1  # 0 이상이면 문장 뒤에 위력 숫자
var r := 9.0  # 문장 반지름
var names := false  # 문장 뒤에 첫 역할 이름도 쓴다
var font_px := 13


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 유닛 종류로 채운다. lv·soul은 카드 위력(단련·필멸 계약).
func of_type(type: String, lv: int = 0, soul: bool = true, with_power: bool = true) -> void:
	var d: Dictionary = Data.balance()["units"].get(type, {})
	roles = d.get("roles", [])
	tier = int(d.get("tier", 0))
	power = Power.of_type(type, lv, soul) if with_power else -1
	fit()


func _text() -> String:
	var parts: PackedStringArray = []
	if names and not roles.is_empty():
		parts.append(Data.t("cls." + str(roles[0])))
	if power >= 0:
		parts.append(Data.t("power.n", {"n": power}))
	return " · ".join(parts)


func fit() -> void:
	var n := maxi(1, roles.size())
	var w := n * (r * 2.0 + 2.0)
	var tx := _text()
	if tx != "":
		w += 4.0 + T.FONT_BODY_BOLD.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	size = Vector2(ceilf(w), r * 2.0 + 2.0)
	queue_redraw()


func _draw() -> void:
	var x := r + 1.0
	var list := roles if not roles.is_empty() else [""]
	for role in list:
		T.draw_role_badge(self, Vector2(x, r + 1.0), r, str(role), tier)
		x += r * 2.0 + 2.0
	var tx := _text()
	if tx == "":
		return
	var base := Vector2(x + 2.0 - r, r + 1.0 + font_px * 0.36)
	draw_string_outline(T.FONT_BODY_BOLD, base, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 4, Color(T.INK, 0.9))
	draw_string(T.FONT_BODY_BOLD, base, tx, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, T.tier_color(tier))
