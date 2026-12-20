extends RefCounted
## UI 바이블: 색, 글꼴, 간격은 여기서만 정한다. 화면 코드는 색 값을 직접 쓰지 않는다.

const INK := Color("120e0c")           # 가장 어두운 바탕
const INK_2 := Color("1c1613")         # 패널 바탕
const STONE := Color("2b2420")         # 전장 타일
const STONE_2 := Color("3a312b")       # 전장 타일(밝은 쪽), 테두리
const BONE := Color("e9dfc8")          # 본문 글자, 아군
const BONE_DIM := Color("a89e8a")      # 보조 글자
const GOLD := Color("c8a25a")          # 강조, 아군 테두리
const GOLD_BRIGHT := Color("ecd08f")   # 올림 상태, 스킬
const BLOOD := Color("a43a2c")         # 적
const BLOOD_BRIGHT := Color("d9604c")  # 적 강조, 피해 숫자

const FONT_TITLE: Font = preload("res://assets/fonts/NanumMyeongjo-Bold.ttf")
const FONT_TITLE_LIGHT: Font = preload("res://assets/fonts/NanumMyeongjo-Regular.ttf")
const FONT_BODY: Font = preload("res://assets/fonts/NanumGothic-Regular.ttf")
const FONT_BODY_BOLD: Font = preload("res://assets/fonts/NanumGothic-Bold.ttf")

const U := 8  # 간격 단위


## 작은 주사위 한 면(눈 1~6). 유닛 카드와 전장에서 같은 모양을 쓴다. pos는 오른쪽 위 모서리 기준 중심.
static func draw_pip(ci: CanvasItem, center: Vector2, pip: int, half: float) -> void:
	var r := Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)
	var sb := box(BONE, INK, 1)
	sb.set_corner_radius_all(3)
	sb.anti_aliasing = true
	ci.draw_style_box(sb, r)
	var d := half * 0.5
	var spots := {1: [Vector2.ZERO], 2: [Vector2(-d, -d), Vector2(d, d)], 3: [Vector2(-d, -d), Vector2.ZERO, Vector2(d, d)],
		4: [Vector2(-d, -d), Vector2(d, -d), Vector2(-d, d), Vector2(d, d)],
		5: [Vector2(-d, -d), Vector2(d, -d), Vector2.ZERO, Vector2(-d, d), Vector2(d, d)],
		6: [Vector2(-d, -d), Vector2(d, -d), Vector2(-d, 0), Vector2(d, 0), Vector2(-d, d), Vector2(d, d)]}
	for s: Vector2 in spots.get(pip, []):
		ci.draw_circle(center + s, maxf(1.2, half * 0.17), BLOOD if pip == 1 else INK)


static func spaced(font: Font, px: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = font
	fv.spacing_glyph = px
	return fv


static func box(bg: Color, border: Color, border_px: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_px)
	sb.set_corner_radius_all(3)
	sb.anti_aliasing = true
	if bg.a > 0.5 and bg.v < 0.16:  # 어두운 패널은 전장 위에 살짝 떠 보이게 그림자를 깐다
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 8
	return sb


## 버튼의 네 가지 상태(기본·올림·누름·잠김)를 한 번에 입힌다. kind: "primary", "plain", "small"
static func style_button(btn: Button, kind: String) -> void:
	var primary := kind == "primary"
	var small := kind == "small"
	var pad_x := U * 1.5 if small else U * 4.0
	var pad_y := U * 1.0 if small else U * 2.0
	var states := {
		"normal": box(GOLD if primary else INK_2, GOLD),
		"hover": box(GOLD_BRIGHT if primary else STONE, GOLD_BRIGHT if primary else GOLD),
		"pressed": box(GOLD.darkened(0.12) if primary else INK, GOLD),
		"disabled": box(STONE if primary else INK_2, STONE_2),
		"focus": box(Color(0, 0, 0, 0), GOLD_BRIGHT, 2),
	}
	for state: String in states:
		var sb: StyleBoxFlat = states[state]
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y + (2.0 if state == "pressed" else 0.0)
		sb.content_margin_bottom = pad_y - (2.0 if state == "pressed" else 0.0)
		btn.add_theme_stylebox_override(state, sb)
	var text := INK if primary else BONE
	btn.add_theme_color_override("font_color", text)
	btn.add_theme_color_override("font_hover_color", INK if primary else GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", text)
	btn.add_theme_color_override("font_hover_pressed_color", text)
	btn.add_theme_color_override("font_focus_color", text)
	btn.add_theme_color_override("font_disabled_color", BONE_DIM)
	btn.add_theme_font_override("font", FONT_BODY if small else spaced(FONT_TITLE, 2))
	btn.add_theme_font_size_override("font_size", 14 if small else 18)
