extends SceneTree
## 임시: 층별 승률 재기. godot --headless --script res://test/_tune.gd -- runs key=value ...
const Bot := preload("res://test/bot.gd")
const Data := preload("res://src/data.gd")
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0])
	var r: Dictionary = Data.balance()["run"]
	for a in args.slice(1):
		var kv := a.split("=")
		var path := kv[0].split(".")
		var d: Dictionary = Data.balance()
		for i in path.size() - 1:
			d = d[path[i]]
		d[path[-1]] = float(kv[1])
	var fights := {}
	var wins := {}
	var lens := {}
	for s in runs:
		var o: Dictionary = Bot.play_run(1000 + s)
		for b: Dictionary in o["battles"]:
			var f := int(b["floor"])
			fights[f] = int(fights.get(f, 0)) + 1
			wins[f] = int(wins.get(f, 0)) + (1 if b["timeout"] else 0)
			lens[f] = float(lens.get(f, 0.0)) + float(b["ticks"]) / 20.0
	var line := ""
	var keys := fights.keys()
	keys.sort()
	for f in keys:
		line += "%d:%d%%/%ds(%d) " % [f, roundi(100.0 * wins[f] / fights[f]), roundi(lens[f] / fights[f]), fights[f]]
	print(line)
	quit()
