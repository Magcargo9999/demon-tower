extends SceneTree
## 새 원화 확인용: 전장 배경 위에 유닛을 게임 크기 그대로 세워 찍는다(규칙은 안 돌림).
## godot --path . --rendering-driver opengl3 --script res://test/art_lineup.gd  (xvfb-run, 1280x720)
## 결과: res://test/peek/lineup-*.png

const Art := preload("res://src/ui/art.gd")
const UnitView := preload("res://src/ui/unit_view.gd")
const T := preload("res://src/ui/tokens.gd")

const SHEETS := {
	"lineup-1-lines": [
		["박쥐 · 불씨 양", ["batimp", "vampbat", "batlord", "", "emberlamb", "flameram", "hellsheep"]],
		["백파이프 · 털뭉치", ["piper", "drummer", "bandmaster", "", "furling", "bigfur", "furgiant"]],
		["고블린 · 해골 (변이 포함)", ["goblin", "hobgoblin", "ogre", "goblin_blood", "devilgoblin", "", "skeleton", "skeleton_grave"]],
		["기존 비교", ["devil", "archdevil", "balrog", "", "boneknight", "deathknight"]],
	],
	"lineup-2-epic-demons": [
		["에픽 기물 6", ["epic_ledger", "epic_roulette", "epic_boss", "epic_chip", "epic_dealer", "epic_keeper"]],
		["72악마 (총재 · 후작 · 공작 · 왕 · 새 그림)", ["buer", "malphas", "amon", "eligos", "barbatos", "paimon", "andromalius"]],
		["갈래 후보(다른 안)", ["batlord#b", "ogre#b", "hellsheep#b", "devilgoblin#b", "furgiant#b", "paimon#b"]],
	],
}


func _init() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test/peek"))
	for name: String in SHEETS:
		var holder := Node2D.new()
		root.add_child(holder)
		var bg := Sprite2D.new()
		bg.texture = Art.tex("bg/arena")
		bg.centered = false
		bg.modulate = Color(0.62, 0.58, 0.56)
		holder.add_child(bg)
		var rows: Array = SHEETS[name]
		var row_h := 640.0 / rows.size()
		for i in rows.size():
			var base_y := 60.0 + row_h * (i + 1) - 30.0
			var lab := Label.new()
			lab.text = rows[i][0]
			lab.position = Vector2(24, base_y - row_h + 34)
			lab.add_theme_color_override("font_color", T.GOLD_BRIGHT)
			lab.add_theme_font_size_override("font_size", 18)
			holder.add_child(lab)
			var kinds: Array = rows[i][1]
			var x := 140.0
			for k: String in kinds:
				if k == "":
					x += 50.0
					continue
				var kind := _alt(k)
				var v := UnitView.new()
				holder.add_child(v)
				v.setup(kind, 0)
				v.position = Vector2(x, base_y)
				var tag := Label.new()
				var info := Art.info(kind)
				tag.text = "%s %d" % [k.replace("#b", "(다른 안)"), int(info.get("h", 0))]
				tag.position = Vector2(x - 60, base_y + 4)
				tag.size = Vector2(120, 20)
				tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				tag.add_theme_font_size_override("font_size", 12)
				tag.add_theme_color_override("font_color", Color(0.95, 0.9, 0.82))
				holder.add_child(tag)
				x += 150.0
		var lp := PackedVector3Array([Vector3(640, 200, 260)])
		var lc := PackedVector3Array([Vector3(1.0, 0.8, 0.6)])
		for f in 30:
			for v in holder.get_children():
				if v is UnitView:
					v.tick(1.0 / 60.0, f / 60.0, lp, lc, 1)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://test/peek/%s.png" % name))
		print("찍음: ", name)
		holder.queue_free()
		await process_frame
	quit()


## "kind#b" = altArt의 다른 그림으로 같은 유닛 크기 규칙을 적용한 임시 종류
func _alt(k: String) -> String:
	if not k.ends_with("#b"):
		return k
	var base := k.trim_suffix("#b")
	var e := Art.info(base).duplicate()
	var tex := str(Art._read("art")["altArt"][base])
	var size: Dictionary = Art._read("art_sizes").get(tex, {})
	e["tex"] = tex
	e["w"] = float(size.get("w", 100))
	e["th"] = float(size.get("h", 100))
	e["footX"] = float(size.get("footX", 50))
	e["pad"] = float(size.get("pad", 0))
	e["eyes"] = size.get("eyes", [])
	Art._info[k] = e
	return k
