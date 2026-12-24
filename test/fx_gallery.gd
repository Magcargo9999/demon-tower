extends SceneTree
## 이펙트 갤러리(개발용). 실제 전장에서 정해 둔 이펙트를 하나씩 터뜨리며 고정 간격으로 찍는다.
## xvfb-run -a godot --path <절대경로> --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 --script res://test/fx_gallery.gd -- [--only=slash,fire] [--step=3] [--n=14] [--enemy]
## --battle=goblin,skeleton,... [--floor=N] [--sec=8] 를 주면 실제 전투를 통째로 돌려 30장/초로 찍는다(test/peek/battle_0000.jpg).
## 결과: test/peek/fx_<이름>_<번호>.png (전장 가운데만 잘라 저장)

const Battle := preload("res://src/logic/battle.gd")
const OUT := "res://test/peek"

## 이름 → [때리는 유닛, 스킬인가, 같이 보낼 이벤트들]
const SCENES := {
	"slash": ["goblin", false, []], "claw": ["batimp", false, []], "thump": ["ogre", false, []], "thrust": ["skeleton", false, []], "bolt": ["devil", false, []], "spear_throw": ["batlord", false, []],
	"charge": ["goblin", true, ["dash", "knock", "stun"]], "quake_skill": ["ogre", true, ["dash", "stun", "splash"]], "spear": ["skeleton", true, ["splash"]],
	"fire": ["devil", true, ["burn"]], "zone": ["archdevil", true, ["zone", "burn"]], "row": ["balrog", true, ["row", "burn"]], "leap": ["batimp", true, ["dash"]],
	"grave": ["skeleton_grave", true, ["summon"]], "roulette": ["epic_roulette", true, ["roulette"]], "tangle": ["bigfur", true, ["root"]],
	"heal": ["emberlamb", null, ["heal"]], "buff": ["piper", null, ["buff"]], "crown": ["bandmaster", null, ["crown"]], "taunt": ["furling", null, ["taunt"]],
	"blast": ["devil", null, ["blast"]], "chain": ["devil", null, ["chain"]], "revive": ["skeleton", null, ["revive"]], "enrage": ["ogre", null, ["enrage"]], "slam": ["ogre", null, ["slam"]],
	"phase": ["ogre", null, ["phase"]], "bell": ["goblin", null, ["bell"]], "repay": ["bigfur", null, ["repay"]], "soul": ["skeleton", null, ["soul"]], "death": ["goblin", null, ["death"]], "gone": ["goblin", null, ["gone"]],
	"status": ["goblin", null, ["status"]], "terrain": ["goblin", null, ["crumble", "wind", "elevator"]],
	"ult_blast": ["amon", null, ["ult:blast"]], "ult_lance": ["eligos", null, ["ult:lance"]], "ult_volley": ["barbatos", null, ["ult:volley"]], "ult_decree": ["paimon", null, ["ult:decree"]],
	"ult_heal": ["buer", null, ["ult:heal"]], "ult_shield": ["malphas", null, ["ult:shield"]], "ult_quake": ["ogre", null, ["ult:quake"]], "ult_frenzy": ["vampbat", null, ["ult:frenzy"]],
}
var _only: PackedStringArray = []
var _step := 3
var _n := 14
var _enemy := false
var _battle: PackedStringArray = []
var _floor := 6
var _sec := 8.0
var _main: Control


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.get_slice("=", 1).split(",")
		elif a.begins_with("--step="):
			_step = int(a.get_slice("=", 1))
		elif a.begins_with("--n="):
			_n = int(a.get_slice("=", 1))
		elif a.begins_with("--battle="):
			_battle = a.get_slice("=", 1).split(",")
		elif a.begins_with("--floor="):
			_floor = int(a.get_slice("=", 1))
		elif a.begins_with("--sec="):
			_sec = float(a.get_slice("=", 1))
		elif a == "--enemy":
			_enemy = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	seed(7)
	_main = load("res://src/ui/main.tscn").instantiate()
	root.add_child(_main)
	if _battle.is_empty():
		_play()
		create_timer(560.0, true, false, true).timeout.connect(quit)   # 스크립트가 넘어져도 끝나게
	else:
		_real()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## 화면에 그리지 않고 연출 시간만 흘린다.
func _warm(ar: Control, n: int) -> void:
	for i in n:
		ar._process(1.0 / 60.0)


func _play() -> void:
	await _frames(5)
	_main.start_run()
	_main.set_process(false)   # 전투 틱은 멈추고 전장 연출만 돌린다
	var ar: Control = _main._arena
	var node: Node = ar   # 전장 말고는 모두 숨긴다
	while node != _main:
		for c in node.get_parent().get_children():
			if c != node and (c is CanvasItem or c is CanvasLayer):
				c.set("visible", false)
		node = node.get_parent()
	for key: String in SCENES:
		if not _only.is_empty() and not key in _only:
			continue
		var sc: Array = SCENES[key]
		var hero := str(sc[0])
		var team := 1 if _enemy else 0
		ar.reset()
		var run: Object = _main.run
		run.roster.clear()
		run.enemies.clear()
		run.roster.append(run._unit(hero if team == 0 else "goblin", 3, 4, 3))
		run.roster.append(run._unit("skeleton", 3, 3, 4))
		run.roster.append(run._unit("devil", 3, 2, 1))
		run.enemies.append({"type": hero if team == 1 else "goblin", "x": 6.5, "y": 3.5})
		run.enemies.append({"type": "furling", "x": 7.5, "y": 2.5})
		run.enemies.append({"type": "skeleton", "x": 8.5, "y": 4.5})
		run.phase = "deploy"
		run.battle = null
		run.start_battle()
		var b: Battle = run.battle
		ar.run = run
		ar.intro = 0.0
		_warm(ar, 90)
		var us: Array = b.units
		var me: Object = null
		var foe: Object = null
		for u: Object in us:
			if u.team == team and me == null:
				me = u
			if u.team != team and foe == null:
				foe = u
		me.x = 4.5; me.y = 3.5; foe.x = 5.6 if ["melee"].has(str(_role(hero))) else 7.5; foe.y = 3.5
		if team == 1:
			var t: float = me.x
			me.x = foe.x
			foe.x = t
		_warm(ar, 40)
		await _frames(2)
		for ev: String in sc[2]:
			if ev in ["dash"]:
				_fire(ar, b, ev, me, foe, us)
		if sc[1] != null:
			ar.add_event({"type": "hit", "from": me.id, "to": foe.id, "dmg": 12 if not sc[1] else 48, "skill": sc[1]}, b)
		for ev: String in sc[2]:
			if not ev in ["dash"]:
				_fire(ar, b, ev, me, foe, us)
		for i in _n:
			await _frames(_step)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img = img.get_region(Rect2i(330, 110, 560, 400))
			img.save_png(ProjectSettings.globalize_path("%s/fx_%s_%02d.png" % [OUT, key + ("_e" if _enemy else ""), i]))
		print("찍음: ", key)
	quit()


## 실제 전투: 편성을 세우고 싸움 단추를 눌러 그대로 찍는다(한 판을 정해진 시간만큼).
func _real() -> void:
	await _frames(5)
	_main.start_run()
	await _frames(3)
	if _main._inv.btn_reveal_next.visible:
		_main._inv.btn_reveal_next.pressed.emit()
		await _frames(150)
		_main._inv.btn_reveal_close.pressed.emit()
		await _frames(5)
	_main.run.roster.clear()
	for j in _battle.size():
		_main.run.roster.append(_main.run._unit(_battle[j], 3, 1 + j % 2, j % 6))
	_main.run.floor_no = _floor
	_main.run._roll_floor()
	_main._refresh()
	await _frames(3)
	_main.btn_fight.pressed.emit()
	seed(7)
	while _main._arena.intro > 0.0:
		await process_frame
	for i in int(_sec * 30.0):
		await _frames(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path("%s/battle_%04d.jpg" % [OUT, i]), 0.92)
	quit()


func _role(t: String) -> String:
	return str(load("res://src/data.gd").balance()["units"][t]["role"])


func _fire(ar: Control, b: Battle, ev: String, me: Object, foe: Object, us: Array) -> void:
	var e := {"type": ev, "id": me.id}
	match ev:
		"dash":
			e["fx"] = me.x - 2.5
			e["fy"] = me.y
		"knock", "stun", "root":
			e["id"] = foe.id
			if ev == "stun": foe.stun = 1.5
			if ev == "root": foe.rooted = 1.5
		"splash", "burn", "chain", "repay":
			var o: Object = us.filter(func(u: Object) -> bool: return u.team == foe.team and u != foe)[0]
			e = {"type": ev, "id": foe.id, "from": me.id if ev != "chain" else foe.id, "to": o.id, "dmg": 8}
			if ev == "burn":
				e["to"] = foe.id
				foe.burn = 2.0
		"zone":
			e = {"type": "zone", "x": foe.x, "y": foe.y, "r": 1.4, "sec": 1.2, "team": me.team}
		"row":
			e = {"type": "row", "y": foe.y, "team": me.team}
		"summon", "soul", "revive", "enrage", "bell", "phase":
			e["n"] = 2
		"roulette":
			e["n"] = 0
		"heal", "buff", "crown":
			e["type"] = "heal" if ev == "heal" else "buff"
			e["crown"] = ev == "crown"
			e["to"] = us.filter(func(u: Object) -> bool: return u.team == me.team and (ev != "crown" or u != me)).map(func(u: Object) -> int: return u.id).slice(0, 1 if ev == "crown" else 3)
			for i: int in e["to"]:
				us[i].buffs = {"piper": {"t": 2.0}}
		"taunt":
			for u: Object in us:
				if u.team != me.team:
					u.taunt_by = me.id
					u.taunt_t = 1.5
			me.guard_t = 1.5
		"blast":
			e = {"type": "blast", "id": foe.id, "x": foe.x, "y": foe.y, "r": 1.5}
		"slam":
			e["cells"] = [[5, 2], [6, 2], [7, 2], [5, 3], [6, 3], [7, 3], [5, 4], [6, 4], [7, 4]]
		"death", "gone":
			foe.gone = ev == "gone"
			foe.hp = 0
			foe.alive = false
			return
		"status":
			for i in us.size():
				var u: Object = us[i]
				u.set(["shield", "guard_t", "rooted", "stun", "haste", "burn"][i % 6], 9.0)
			us[2].buffs = {"piper": {"t": 2.0}}
			us[0].elite = true
			us[1].named = true
			us[3].taunt_t = 9.0
			return
		"crumble":
			e = {"type": "terrain", "kind": "crumble", "cells": [[6, 3], [7, 2]]}
		"wind":
			e = {"type": "terrain", "kind": "wind", "cells": [[2, 1], [3, 1], [4, 1], [5, 1]], "dx": 1, "dy": 0}
		"elevator":
			e["fx"] = 3.0
			e["fy"] = 5.0
		_:
			if ev.begins_with("ult:"):
				e = {"type": "ult", "id": me.id, "kind": ev.get_slice(":", 1)}
	ar.add_event(e, b)
