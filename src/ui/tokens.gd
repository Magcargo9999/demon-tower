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
# 아군 구분(영상 기술 8: 플레이어 쪽은 채도를 조금 올리고 발밑에 옅은 빛. 적은 원래 색 그대로)
const ALLY_SAT := 1.2                   # 아군 그림 채도 배율
const ALLY_FOOT := Color(1.0, 0.78, 0.42, 0.42)  # 아군 발밑 빛(더하기 섞기, 알파 = 세기)

## 역할 묶음 색(딜 순위 막대·역할 표시): 앞줄(탱커·브루저) 파랑, 딜러(암살자·평타·스킬 원딜) 주황, 지원 보라.
const ROLE_FRONT := Color("6f9fd8")
const ROLE_DPS := Color("e0874a")
const ROLE_SUPPORT := Color("a98be0")
## 결과 창 누적 그래프 선 색(순위 순서). 옆 색끼리 밝기도 달라 겹쳐도 구분된다.
const CHART := [Color("ecd08f"), Color("e0874a"), Color("6f9fd8"), Color("a98be0"), Color("7fc4a4"), Color("d9604c"), Color("c8d0d8"), Color("b08a5a")]


## 등급 색(시안 B): 하급 동, 중급 은, 상급 금, 72악마·보스 핏빛. 카드 테와 역할 문장 고리에 쓴다.
const TIER := [Color("c9874a"), Color("c8d0d8"), Color("ecc45a"), Color("e0505a")]


static func tier_color(tier: int) -> Color:
	return TIER[clampi(tier, 0, TIER.size() - 1)]


## 역할 문장(시안 A): 20×20 칸 안의 선(점 목록)과 원([중심 x, 중심 y, 반지름]).
const ROLE_ICON := {
	"tank": {"lines": [[10, 2.5, 16.5, 5, 16.5, 10, 15, 14, 10, 17.5, 5, 14, 3.5, 10, 3.5, 5, 10, 2.5]]},
	"bruiser": {"lines": [[5, 15, 16, 4], [6.5, 10.5, 9.5, 13.5], [3.5, 16.5, 5, 15]]},
	"assassin": {"lines": [[4, 16, 8, 4], [9, 16, 12, 4], [14, 16, 16.5, 6]]},
	"marksman": {"lines": [[4, 16, 16, 4], [11, 4, 16, 4, 16, 9], [4, 12, 4, 16, 8, 16]]},
	"mage": {"lines": [[10, 2.5, 12, 8, 17.5, 8, 13, 11.5, 14.8, 17, 10, 13.6, 5.2, 17, 7, 11.5, 2.5, 8, 8, 8, 10, 2.5]]},
	"healer": {"lines": [[10, 3.5, 10, 16.5], [3.5, 10, 16.5, 10]]},
	"buffer": {"lines": [[4, 11, 10, 5, 16, 11], [4, 16.5, 10, 10.5, 16, 16.5]]},
	"control": {"circles": [[7, 10, 4], [13, 10, 4]]},
	"summoner": {"circles": [[10, 10, 7], [10, 10, 2.5]], "lines": [[10, 3, 10, 7.5], [10, 12.5, 10, 17]]},
	"engineer": {"circles": [[10, 10, 3.5]], "lines": [[10, 2.5, 10, 5.5], [10, 14.5, 10, 17.5], [2.5, 10, 5.5, 10], [14.5, 10, 17.5, 10], [4.7, 4.7, 6.8, 6.8], [13.2, 13.2, 15.3, 15.3], [4.7, 15.3, 6.8, 13.2], [13.2, 6.8, 15.3, 4.7]]},
}


## 역할 문장 하나를 그린다. center는 그림 가운데, px는 한 변 길이.
static func draw_role(ci: CanvasItem, center: Vector2, px: float, role: String, color: Color, width: float = 1.6) -> void:
	var ic: Dictionary = ROLE_ICON.get(role, {})
	var k := px / 20.0
	var o := center - Vector2(10, 10) * k
	for ln: Array in ic.get("lines", []):
		var pts := PackedVector2Array()
		for i in range(0, ln.size(), 2):
			pts.append(o + Vector2(float(ln[i]), float(ln[i + 1])) * k)
		ci.draw_polyline(pts, color, width, true)
	for c: Array in ic.get("circles", []):
		ci.draw_arc(o + Vector2(float(c[0]), float(c[1])) * k, float(c[2]) * k, 0.0, TAU, 24, color, width, true)


## 둥근 문장 패: 먹빛 바탕 + 등급 색 고리 + 역할 그림(역할 묶음 색). r은 반지름.
static func draw_role_badge(ci: CanvasItem, center: Vector2, r: float, role: String, tier: int) -> void:
	ci.draw_circle(center, r, Color(INK, 0.94))
	ci.draw_arc(center, r - 0.8, 0.0, TAU, 28, tier_color(tier), 1.8, true)
	if role != "":
		draw_role(ci, center, r * 1.3, role, role_color([role]), maxf(1.2, r * 0.17))


## 역할군 목록의 첫 역할로 묶음 색을 고른다.
static func role_color(roles: Array) -> Color:
	var r := str(roles[0]) if not roles.is_empty() else ""
	if r in ["tank", "bruiser"]:
		return ROLE_FRONT
	if r in ["assassin", "marksman", "mage"]:
		return ROLE_DPS
	if r == "":
		return BONE_DIM
	return ROLE_SUPPORT

## 글꼴(2026-12-21 사용자 선택: 시안 B + 블랙레터 카드). 라이선스는 assets/fonts/OFL-*.txt, 전부 SIL OFL 1.1.
## 제목 = 함렛(날 선 세리프), 본문 = 프리텐다드, 카드 영문 = Pirata One(블랙레터), 숫자·로마 숫자 = Cinzel.
const FONT_TITLE: Font = preload("res://assets/fonts/Hahmlet-ExtraBold.ttf")
const FONT_TITLE_LIGHT: Font = preload("res://assets/fonts/Hahmlet-Regular.ttf")
const FONT_BODY: Font = preload("res://assets/fonts/Pretendard-Regular.ttf")
const FONT_BODY_BOLD: Font = preload("res://assets/fonts/Pretendard-SemiBold.ttf")
const FONT_CARD: Font = preload("res://assets/fonts/PirataOne-Regular.ttf")    # 카드·팩 영문 제목(짧은 단어만)
const FONT_NUM: Font = preload("res://assets/fonts/Cinzel.ttf")                # 칩·가격·로마 숫자
const FONT_SYMBOL: Font = preload("res://assets/fonts/NotoSansSymbols2-Regular.ttf")


## 빠진 글자 메우기. 한글 폰트들에 없는 기호(− ▴ ▾ ♛ ♦ ✓ …)는 기호 폰트가, 함렛에 없는 드문 한글 음절은
## 프리텐다드가 그린다. 웹판은 시스템 폰트가 없어서 이 목록이 없으면 □로 나온다.
static func _static_init() -> void:
	var chain := {
		FONT_TITLE: [FONT_BODY_BOLD, FONT_SYMBOL], FONT_TITLE_LIGHT: [FONT_BODY, FONT_SYMBOL],
		FONT_BODY: [FONT_SYMBOL], FONT_BODY_BOLD: [FONT_SYMBOL],
		FONT_CARD: [FONT_TITLE, FONT_SYMBOL], FONT_NUM: [FONT_TITLE, FONT_SYMBOL],
	}
	for f: Font in chain:
		f.fallbacks = chain[f]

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
