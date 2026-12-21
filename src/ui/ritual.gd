extends Control
## 유물 의식(맵 끝, 2026-12-21 개편: 무작위 유닛 하나 + 유물 하나)과 새 맵 소개 띠(S7). 와이어프레임 v0.4(/mnt/project-files/ui/wireframes-v0.4.html)를 따르고,
## v0.5(화면 나누기)에 따라 의식을 두 단계로 나눈다: ① 데려갈 것 고르기 → ② 퍽 사기. 남겨질 것 합계는 두 단계 모두 위에 한 줄.
## 그리기 도구(_label, _button, _roster_card, _chip)는 main.gd 것을 빌려 쓴다. 규칙은 전부 run.gd에 있다.
## 72악마 승천(S6b)은 72악마 교환이 들어올 때 같이 붙인다(지금은 오를 악마가 없다).

const T := preload("res://src/ui/tokens.gd")
const Data := preload("res://src/data.gd")
const Battle := preload("res://src/logic/battle.gd")
const Run := preload("res://src/logic/run.gd")

var host: Control  # main.gd
var btn_finish: Button
var banner: Panel  # 새 맵 소개 띠(정비 화면 위)
var btn_quit: Button
var _body: Control


func setup(main: Control) -> void:
	host = main
	position = Vector2(0, 72)
	size = Vector2(1280, 648)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = T.INK  # 불투명: 아래 대기석이 비치지 않게
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	btn_finish = host._button(self, "primary", Vector2(840, 548))
	btn_finish.custom_minimum_size = Vector2(416, 84)
	btn_finish.size = Vector2(416, 84)
	btn_finish.pressed.connect(_on_finish)
	visible = false


## 유물 의식: 무작위로 정해진 유닛 하나와 유물 하나를 크게 보여 주고, 남겨질 것을 한 줄로.
func refresh() -> void:
	var run = host.run
	visible = run != null and run.phase == "ritual"
	if not visible:
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	host._label(_body, Data.t("ritual.title"), T.FONT_TITLE, 26, T.BONE, Vector2(24, 8))
	host._label(_body, Data.t("ritual.sub"), T.FONT_BODY, 13, T.BONE_DIM, Vector2(24, 46))
	# 왼쪽: 살아남은 유닛
	var left := _panel(Rect2(24, 84, 600, 420), T.GOLD)
	host._label(left, Data.t("ritual.heir"), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(24, 18))
	if run.heir >= 0 and run.heir < run.roster.size():
		var u: Dictionary = run.roster[run.heir]
		host._roster_card(left, Rect2(24, 56, 260, 120), u, true)
		var info: Dictionary = Data.balance()["units"][u["type"]]
		host._label(left, Data.t("unit.%s.name" % u["type"]), T.spaced(T.FONT_TITLE, 2), 28, T.BONE, Vector2(304, 60))
		host._label(left, Data.t("ritual.unitLine", {"tier": Data.t("tier.%d" % int(info["tier"])), "intel": u["intel"], "soul": Data.t("ritual.soulKept")}), T.FONT_BODY, 13, T.BONE_DIM, Vector2(304, 104))
		_wrap(host._label(left, Data.t("ritual.heirNote"), T.FONT_BODY, 13, T.BONE, Vector2(24, 200)), 552, 80)
	else:
		_wrap(host._label(left, Data.t("ritual.noHeir"), T.FONT_BODY, 14, T.BONE_DIM, Vector2(24, 60)), 552, 60)
	# 오른쪽: 유물
	var right := _panel(Rect2(656, 84, 600, 420), T.GOLD)
	host._label(right, Data.t("ritual.relic"), T.FONT_BODY_BOLD, 14, T.GOLD_BRIGHT, Vector2(24, 18))
	if run.relic_offer != "":
		host._label(right, Data.t("relic.%s.name" % run.relic_offer), T.spaced(T.FONT_TITLE, 2), 30, T.BONE, Vector2(24, 56))
		_wrap(host._label(right, Data.t("relic.%s.desc" % run.relic_offer), T.FONT_BODY, 16, T.BONE, Vector2(24, 110)), 552, 120)
	else:
		_wrap(host._label(right, Data.t("ritual.noRelic"), T.FONT_BODY, 14, T.BONE_DIM, Vector2(24, 60)), 552, 60)
	if not run.relics.is_empty():
		var names: PackedStringArray = []
		for id: String in run.relics:
			names.append(Data.t("relic.%s.name" % id))
		_wrap(host._label(right, Data.t("ritual.owned", {"names": ", ".join(names)}), T.FONT_BODY, 12, T.BONE_DIM, Vector2(24, 360)), 552, 40)
	# 남겨질 것
	var left_units: int = maxi(0, run.roster.size() - (1 if run.heir >= 0 else 0))
	var l: Label = host._label(_body, Data.t("ritual.leftLine", {"n": left_units, "i": run.installs.size(), "g": run.gold, "e": run.essence}), T.FONT_BODY, 13, T.BONE_DIM, Vector2(24, 520))
	_wrap(l, 790, 60)
	btn_finish.text = Data.t("ritual.finish", {"n": run.map_no() + 2})
	btn_finish.disabled = not run.can_finish_ritual()


func _panel(rect: Rect2, edge: Color) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", T.box(T.INK_2, edge, 2))
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(p)
	return p


func _wrap(l: Label, w: float, h: float) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 0)
	l.size = Vector2(w, h)
	return l


func _on_finish() -> void:
	var run = host.run
	if run == null or run.phase != "ritual":
		return
	if run.finish_ritual():
		host._sfx.play("win")
		host.selected = -1
		host.sel_inst = -1
		host._arena.reset()
		host._save_run()
	host._refresh()


# ---------------------------------------------------------------- 새 맵 소개 띠(S7)

## 정비 화면 전장 위에 뜨는 띠. 누르면 접힌다. 저장은 의식을 마칠 때 이미 했다.
func build_banner(parent: Control) -> void:
	banner = Panel.new()
	banner.add_theme_stylebox_override("panel", T.box(Color(T.INK_2, 0.96), T.GOLD, 2))
	banner.position = Vector2(300, 150)
	banner.size = Vector2(640, 250)
	banner.visible = false
	parent.add_child(banner)
	banner.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and host.run != null:
			host.run.map_intro = {}
			host._refresh())
	btn_quit = host._button(banner, "small", Vector2(500, 156))
	btn_quit.custom_minimum_size = Vector2(120, 34)
	btn_quit.size = Vector2(120, 34)
	btn_quit.text = Data.t("map.quit")
	btn_quit.pressed.connect(func() -> void:
		host._sfx.play("click")
		host._show_title())


func refresh_banner() -> void:
	var run = host.run
	var on: bool = run != null and run.phase == "deploy" and not run.map_intro.is_empty()
	banner.visible = on
	if not on:
		return
	for c in banner.get_children():
		if c != btn_quit:
			banner.remove_child(c)
			c.queue_free()
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var m := int(run.map_intro["map"])
	host._label(banner, Data.t("map.title", {"n": m + 1}), T.spaced(T.FONT_TITLE, 3), 34, T.GOLD_BRIGHT, Vector2(22, 10))
	host._label(banner, Data.t("map.range", {"a": m * per + 1, "b": (m + 1) * per}), T.FONT_BODY, 15, T.BONE, Vector2(110, 26))
	var chips: Array = [Data.t("map.limit", {"n": run.install_limit()}), Data.t("map.buffer", {"n": int(Data.balance()["ritual"]["bufferFloors"])})]
	if not run.perks.is_empty():
		chips.append(Data.t("map.perks", {"n": run.perks.size()}))
	if not run.relics.is_empty():
		chips.append(Data.t("map.relics", {"n": run.relics.size()}))
	var x := 22.0
	for t: String in chips:
		var w := T.FONT_BODY_BOLD.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 22.0
		var chip := Panel.new()
		var sb := T.box(T.INK, T.STONE_2)
		sb.set_corner_radius_all(13)
		chip.add_theme_stylebox_override("panel", sb)
		chip.position = Vector2(x, 66)
		chip.size = Vector2(w, 26)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(chip)
		var l: Label = host._label(chip, t, T.FONT_BODY_BOLD, 12, T.BONE)
		l.size = chip.size
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		x += w + 8.0
	var names: PackedStringArray = []
	for k: Array in run.map_intro["kept"]:
		names.append(Data.t(("unit.%s.name" if k[0] == "u" else ("relic.%s.name" if k[0] == "r" else "inst.%s.name")) % k[1]))
	var kept_text := Data.t("map.kept", {"names": ", ".join(names) if not names.is_empty() else Data.t("map.none")})
	host._label(banner, kept_text, T.FONT_BODY, 13, T.BONE, Vector2(22, 108))
	var line := ColorRect.new()
	line.color = T.STONE_2
	line.position = Vector2(22, 146)
	line.size = Vector2(596, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(line)
	host._label(banner, Data.t("map.saved"), T.FONT_BODY, 12, T.BONE_DIM, Vector2(22, 164))
	host._label(banner, Data.t("map.close"), T.FONT_BODY, 11, Color(T.BONE_DIM, 0.7), Vector2(22, 214))
