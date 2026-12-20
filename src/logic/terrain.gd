extends RefCounted
## 전장 지형(명세 9절). 칸마다 지형 하나, 적·아군 공통.
## 배치(roll)는 층 시드로 정해지는 정적 함수, 판 중 규칙(step 등)은 Battle이 만든 인스턴스가 맡는다.
##
## 칸 기록(저장·화면 공용): {"k": 종류, "c": 열, "r": 줄, ...}
##   high 높은 단(원거리 사거리 +1) · spikes 가시 바닥(초당 최대 체력 3%) · cover 칩 더미 엄폐(막힌 칸, 뒤 유닛 원거리 피해 −50%)
##   float 부유칸(6초마다 1.5초 떠올라 무적·정지) · pool 술 웅덩이(이동 −40%, 화상 꺼짐)
##   scale 저울 발판("side" 0/1, 무거운 쪽 2초 기절) · elevator 엘리베이터("to" [c, r] 짝 칸으로 1초 뒤 이동)
##   vent 환풍구("dx","dy": 이 줄(열)로 8초마다 3초 바람, 1칸 밀림, 견고(눈 4)는 안 밀림)
##   dark 어둠(은신, 공격하면 1초 풀림, 감시 등 빛줄이면 없음) · rotor 회전 판("cc","cr" 가운데, 10초마다 90도)
##   crumble 무너지는 바닥("sec" 뒤 막힌 칸)

const Rng := preload("res://src/logic/rng.gd")
const Data := preload("res://src/data.gd")

const BLOCKING := ["cover"]

var b: Object  # Battle
var cells := {}  # Vector2i → 칸 기록
var fallen := {}  # 무너져 막힌 칸 Vector2i → true
var _float_t := 0.0
var _float_up := 0.0
var _scale_t := 0.0
var _vent_t := 0.0
var _blow := 0.0
var _rotor_t := 0.0
var _elapsed := 0.0
var _warned := {}  # 한 번만 예고할 것(무너짐)


static func cfg() -> Dictionary:
	return Data.balance()["terrain"]


# ---------------------------------------------------------------- 층 배치

## 층의 지형 종류(최대 maxKinds). 맵 1~3층은 새 지형 하나씩, 4~6층은 섞고, 7~9층은 앞 맵 지형과 엮고, 보스방은 고정.
static func kinds_of(floor_seed: int, floor_no: int) -> Array:
	var t := cfg()
	if not bool(t.get("enabled", true)):
		return []
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var by_map: Array = t["byMap"]
	var m := clampi((floor_no - 1) / per, 0, by_map.size() - 1)
	var in_map := (floor_no - 1) % per + 1
	var roll := Rng.new(Rng.mix(floor_seed, 0x7e2))
	var fresh: Array = (by_map[m] as Array).duplicate()
	var old: Array = []
	for k in m:
		old.append_array(by_map[k])
	if in_map == per:
		return (t["bossRoom"].get(str(m + 1), []) as Array).duplicate()
	var out: Array = []
	if in_map <= 3:
		out.append(fresh[(in_map - 1) % fresh.size()])
		if fresh.size() == 1 and in_map > 1 and not old.is_empty():
			out.append(old[roll.int_below(old.size())])
	elif in_map <= 6:
		_take(out, fresh, 2, roll)
		if out.size() < 2:
			_take(out, old, 2 - out.size(), roll)
	else:
		_take(out, fresh, 1 + roll.int_below(mini(2, fresh.size())), roll)
		_take(out, old if not old.is_empty() else fresh, int(t["maxKinds"]) - out.size(), roll)
	return out.slice(0, int(t["maxKinds"]))


static func _take(out: Array, from: Array, n: int, roll: Rng) -> void:
	var pool := from.filter(func(k: Variant) -> bool: return not out.has(k))
	for i in n:
		if pool.is_empty():
			return
		out.append(pool.pop_at(roll.int_below(pool.size())))


## 층의 지형 칸 목록. avoid: 비워 둘 칸(보스·벨 자리).
static func roll(floor_seed: int, floor_no: int, fw: int, fh: int, dc: int, avoid: Array = []) -> Array:
	var t := cfg()
	var roll_r := Rng.new(Rng.mix(floor_seed, 0x7e3))
	var used := {}
	for v: Vector2i in avoid:
		used[v] = true
	var out: Array = []
	for kind: String in kinds_of(floor_seed, floor_no):
		var d: Dictionary = t[kind]
		var span: Array = d.get("cells", [2, 3])
		var n := int(span[0]) + roll_r.int_below(int(span[1]) - int(span[0]) + 1)
		var mid := Vector2i(dc, fw - dc)  # 가운데 열 [x, y)
		match kind:
			"high":  # 아군 진영 하나, 적 진영 하나, 나머지 가운데
				_put(out, used, kind, _free(used, roll_r, 0, dc, 0, fh))
				_put(out, used, kind, _free(used, roll_r, fw - dc, fw, 0, fh))
				for i in n - 2:
					_put(out, used, kind, _free(used, roll_r, mid.x, mid.y, 0, fh))
			"float":
				_put(out, used, kind, _free(used, roll_r, 0, dc, 0, fh))
				for i in n - 1:
					_put(out, used, kind, _free(used, roll_r, mid.x, mid.y, 0, fh))
			"spikes":  # 가운데 한 열에 이어진 띠
				var c := mid.x + roll_r.int_below(maxi(1, mid.y - mid.x))
				var r0 := roll_r.int_below(maxi(1, fh - n + 1))
				for i in n:
					_put(out, used, kind, Vector2i(c, r0 + i))
			"pool":  # 2칸 너비 웅덩이
				var c := mid.x + roll_r.int_below(maxi(1, mid.y - mid.x - 1))
				var r0 := roll_r.int_below(maxi(1, fh - (n + 1) / 2 + 1))
				for i in n:
					_put(out, used, kind, Vector2i(c + i % 2, r0 + i / 2))
			"cover", "dark", "crumble":
				for i in n:
					var at := _free(used, roll_r, mid.x, mid.y, 1 if kind == "cover" else 0, fh - (1 if kind == "cover" else 0))
					var e := _put(out, used, kind, at)
					if kind == "crumble" and not e.is_empty():
						e["sec"] = int(d["secMin"]) + roll_r.int_below(int(d["secMax"]) - int(d["secMin"]) + 1)
			"scale":  # 아군 앞줄 발판 대 적 앞줄 발판
				var r0 := roll_r.int_below(fh - 1)
				var r1 := roll_r.int_below(fh - 1)
				for i in int(d["panCells"]):
					var e0 := _put(out, used, kind, Vector2i(dc - 1, r0 + i))
					if not e0.is_empty():
						e0["side"] = 0
					var e1 := _put(out, used, kind, Vector2i(fw - dc, r1 + i))
					if not e1.is_empty():
						e1["side"] = 1
			"elevator":  # 아군 진영 끝줄 ↔ 적 진영 반대 끝줄
				var top := roll_r.int_below(2) == 0
				var a := _free(used, roll_r, 0, dc, 0 if top else fh - 1, 1 if top else fh)
				var z := _free(used, roll_r, fw - dc, fw, fh - 1 if top else 0, fh if top else 1)
				if a != Vector2i(-1, -1) and z != Vector2i(-1, -1):
					_put(out, used, kind, a)["to"] = [z.x, z.y]
					_put(out, used, kind, z)["to"] = [a.x, a.y]
			"vent":  # 줄 바람(가로로 밀기) 또는 열 바람(세로로 밀기)
				for i in clampi(n, 1, 2):
					if roll_r.int_below(2) == 0:
						var r := 1 + roll_r.int_below(fh - 2)
						var dx := 1 if roll_r.int_below(2) == 0 else -1
						var e := _put(out, used, kind, Vector2i(0 if dx > 0 else fw - 1, r))
						if not e.is_empty():
							e["dx"] = dx
							e["dy"] = 0
					else:
						var c := mid.x + roll_r.int_below(maxi(1, mid.y - mid.x))
						var dy := 1 if roll_r.int_below(2) == 0 else -1
						var e := _put(out, used, kind, Vector2i(c, 0 if dy > 0 else fh - 1))
						if not e.is_empty():
							e["dx"] = 0
							e["dy"] = dy
			"rotor":  # 가운데 3×3
				for tries in 12:
					var cc := mid.x + 1 + roll_r.int_below(maxi(1, mid.y - mid.x - 2))
					var cr := 1 + roll_r.int_below(maxi(1, fh - 2))
					var ok := true
					for dx in range(-1, 2):
						for dy in range(-1, 2):
							if used.has(Vector2i(cc + dx, cr + dy)):
								ok = false
					if not ok:
						continue
					for dx in range(-1, 2):
						for dy in range(-1, 2):
							var e := _put(out, used, kind, Vector2i(cc + dx, cr + dy))
							e["cc"] = cc
							e["cr"] = cr
					break
	return out


static func _free(used: Dictionary, roll_r: Rng, c0: int, c1: int, r0: int, r1: int) -> Vector2i:
	var opts: Array[Vector2i] = []
	for c in range(c0, c1):
		for r in range(r0, r1):
			if not used.has(Vector2i(c, r)):
				opts.append(Vector2i(c, r))
	if opts.is_empty():
		return Vector2i(-1, -1)
	return opts[roll_r.int_below(opts.size())]


static func _put(out: Array, used: Dictionary, kind: String, at: Vector2i) -> Dictionary:
	if at.x < 0 or used.has(at):
		return {}
	used[at] = true
	var e := {"k": kind, "c": at.x, "r": at.y}
	out.append(e)
	return e


## 칸 기록 목록에서 막힌 칸(엄폐) 모음.
static func blocked_cells(list: Array) -> Dictionary:
	var out := {}
	for e: Dictionary in list:
		if BLOCKING.has(e["k"]):
			out[Vector2i(int(e["c"]), int(e["r"]))] = true
	return out


static func kinds_in(list: Array) -> Array:
	var out: Array = []
	for e: Dictionary in list:
		if not out.has(e["k"]):
			out.append(e["k"])
	return out


# ---------------------------------------------------------------- 판 중 규칙

func _init(battle: Object, list: Array) -> void:
	b = battle
	for e: Dictionary in list:
		cells[Vector2i(int(e["c"]), int(e["r"]))] = e
	var t := cfg()
	_float_t = float(t["float"]["everySec"])
	_scale_t = float(t["scale"]["everySec"])
	_vent_t = float(t["vent"]["everySec"])
	_rotor_t = float(t["rotor"]["everySec"])


func is_empty() -> bool:
	return cells.is_empty()


func kind_at(x: float, y: float) -> String:
	var e: Dictionary = cells.get(Vector2i(int(floorf(x)), int(floorf(y))), {})
	return str(e.get("k", ""))


func blocked(c: int, r: int) -> bool:
	var v := Vector2i(c, r)
	if fallen.has(v):
		return true
	var e: Dictionary = cells.get(v, {})
	return not e.is_empty() and BLOCKING.has(e["k"])


func range_add(u: Object) -> float:
	var d: Dictionary = cfg()["high"]
	if u.attack_range >= float(d["minRange"]) and kind_at(u.x, u.y) == "high":
		return float(d["rangeAdd"])
	return 0.0


func move_mul(u: Object) -> float:
	return 1.0 - float(cfg()["pool"]["moveCut"]) if kind_at(u.x, u.y) == "pool" else 1.0


## _deal에 더할 받는 피해 비율: 엄폐 뒤 원거리 피해 감소.
func taken_add(src: Object, t: Object, kind: String) -> float:
	if kind == "burn" or src == t:
		return 0.0
	var d: Dictionary = cfg()["cover"]
	if Vector2(src.x, src.y).distance_to(Vector2(t.x, t.y)) <= 1.5:
		return 0.0
	for v: Vector2i in cells:
		if cells[v]["k"] != "cover":
			continue
		var p := Vector2(v.x + 0.5, v.y + 0.5)
		if p.distance_to(Vector2(t.x, t.y)) <= float(d["coverDist"]) and (p - Vector2(t.x, t.y)).dot(Vector2(src.x - t.x, src.y - t.y)) > 0.0:
			return -float(d["rangedCut"])
	return 0.0


## 막힌 칸 안에 들어간 유닛을 가장 가까운 칸 가장자리로 밀어낸다.
func push_out(u: Object) -> void:
	var c := int(floorf(u.x))
	var r := int(floorf(u.y))
	if not blocked(c, r):
		return
	var best := Vector2(u.x, u.y)
	var best_d := INF
	for o: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nc := c + o.x
		var nr := r + o.y
		if nc < 0 or nr < 0 or nc >= b.fw or nr >= b.fh or blocked(nc, nr):
			continue
		var p := Vector2(u.x, u.y)
		if o.x != 0:
			p.x = float(c) - 0.02 if o.x < 0 else float(c + 1) + 0.02
		else:
			p.y = float(r) - 0.02 if o.y < 0 else float(r + 1) + 0.02
		var d := p.distance_to(Vector2(u.x, u.y))
		if d < best_d:
			best_d = d
			best = p
	if best_d == INF:  # 사방이 막혔으면 가장 가까운 빈칸 가운데로
		best = nearest_free(u.x, u.y)
	u.x = best.x
	u.y = best.y


func nearest_free(x: float, y: float) -> Vector2:
	var best := Vector2(x, y)
	var best_d := INF
	for c in b.fw:
		for r in b.fh:
			if blocked(c, r):
				continue
			var d := Vector2(c + 0.5, r + 0.5).distance_to(Vector2(x, y))
			if d < best_d:
				best_d = d
				best = Vector2(c + 0.5, r + 0.5)
	return best


## 엘리베이터로 돌아가는 게 빠르면 그 입구를 목표로(암살자·책략형).
func route(u: Object, goal: Vector2) -> Vector2:
	if not (u.prole() == "assassin" or u.band >= 2):
		return goal
	var here := Vector2(u.x, u.y)
	var direct := here.distance_to(goal)
	var best := goal
	var best_d := direct - float(cfg()["elevator"]["shortcut"])
	for v: Vector2i in cells:
		var e: Dictionary = cells[v]
		if e["k"] != "elevator":
			continue
		var a := Vector2(v.x + 0.5, v.y + 0.5)
		var z := Vector2(float(e["to"][0]) + 0.5, float(e["to"][1]) + 0.5)
		var via: float = here.distance_to(a) + z.distance_to(goal) + float(cfg()["elevator"]["delaySec"]) * u.move
		if via < best_d:
			best_d = via
			best = a
	return best


func _lane(e: Dictionary) -> Array:
	var out: Array = []
	if int(e["dx"]) != 0:
		for c in b.fw:
			out.append([c, int(e["r"])])
	else:
		for r in b.fh:
			out.append([int(e["c"]), r])
	return out


func _cells_of(kind: String) -> Array:
	var out: Array = []
	for v: Vector2i in cells:
		if cells[v]["k"] == kind and not fallen.has(v):
			out.append([v.x, v.y])
	return out


func _warn(kind: String, cells_v: Array, sec: float, extra: Dictionary = {}) -> void:
	var ev := {"type": "warn", "kind": kind, "id": -1, "cells": cells_v, "sec": sec}
	ev.merge(extra)
	b.events.append(ev)


func step(dt: float) -> void:
	if cells.is_empty():
		return
	var t := cfg()
	_elapsed += dt
	var rate := float(Data.balance()["battle"]["tickRate"])
	# 칸 위 유닛: 가시·웅덩이·어둠·엘리베이터
	for u in b.units:
		if not u.alive or u.structure or u.tile:
			continue
		if u.float_t > 0.0:
			u.float_t -= dt
		if u.elev_cd > 0.0:
			u.elev_cd -= dt
		var v := Vector2i(int(floorf(u.x)), int(floorf(u.y)))
		var e: Dictionary = cells.get(v, {})
		var k := str(e.get("k", ""))
		if k != "elevator":
			u.elev_t = 0.0
		match k:
			"spikes":
				if u.float_t <= 0.0 and not u.hazard and u.boss == 0:  # 보스는 가시를 밟아도 버틴다
					u.spike_acc += float(u.max_hp) * float(t["spikes"]["dpsMaxHp"]) * dt
					if u.spike_acc >= 1.0 and fmod(float(b.tick), rate * 0.5) < 1.0:
						var dmg := int(u.spike_acc)
						u.spike_acc -= dmg
						u.hp -= dmg
						u.taken += dmg
						b.events.append({"type": "spike", "id": u.id, "dmg": dmg})
						if u.hp <= 0:
							b._kill(u, u)
			"pool":
				if u.burn > 0.0:
					u.burn = 0.0
					u.burn_dps = 0.0
					b.events.append({"type": "douse", "id": u.id})
			"dark":
				if float(b.tick - u.last_hit_tick) >= rate * float(t["dark"]["revealSec"]) and not _lit(u):
					u.stealth = maxf(u.stealth, 2.0 / rate)
			"elevator":
				if u.elev_cd <= 0.0 and not u.hazard:
					u.elev_t += dt
					if u.elev_t >= float(t["elevator"]["delaySec"]):
						var to: Array = e["to"]
						b.events.append({"type": "elevator", "id": u.id, "fx": u.x, "fy": u.y})
						u.x = float(to[0]) + 0.5
						u.y = float(to[1]) + 0.5
						u.elev_t = 0.0
						u.elev_cd = float(t["elevator"]["cdSec"])
	_float_step(dt, t["float"])
	_scale_step(dt, t["scale"])
	_vent_step(dt, t["vent"])
	_rotor_step(dt, t["rotor"])
	_crumble_step(t["crumble"])


func _lit(u: Object) -> bool:
	for h in b.units:
		if h.alive and h.type == "lamp" and h.team != u.team and int(floorf(h.y)) == int(floorf(u.y)):
			return true
	return false


func _float_step(dt: float, d: Dictionary) -> void:
	var fc := _cells_of("float")
	if fc.is_empty():
		return
	var warn := float(d["warnSec"])
	var before := _float_t
	_float_t -= dt
	if before > warn and _float_t <= warn:
		_warn("float", fc, warn)
		_float_aim(fc, warn)
	if _float_t > 0.0:
		return
	_float_t = float(d["everySec"])
	var ids: Array = []
	for u in b.units:
		if u.alive and not u.structure and not u.tile and fc.has([int(floorf(u.x)), int(floorf(u.y))]):
			u.float_t = float(d["upSec"]) + (float(d["pip5Add"]) if u.pip == 5 or u.fx.has(5) else 0.0)
			u.stun = 0.0
			ids.append(u.id)
	b.events.append({"type": "terrain", "kind": "float", "cells": fc, "ids": ids, "sec": float(d["upSec"])})


## 떠오르기 직전: 위험(예고 칸 위·체력 낮음)한 지능 높은 유닛이 가까운 부유칸으로 올라탄다.
func _float_aim(fc: Array, sec: float) -> void:
	var danger := {}
	for w in b._warns:
		for c: Array in w["cells"]:
			danger[Vector2i(int(c[0]), int(c[1]))] = true
	for w in b._haz_warns:
		for c: Array in w["cells"]:
			danger[Vector2i(int(c[0]), int(c[1]))] = true
	var taken := {}
	for u in b.units:
		if u.alive and fc.has([int(floorf(u.x)), int(floorf(u.y))]):
			taken[Vector2i(int(floorf(u.x)), int(floorf(u.y)))] = true
	for u in b.units:
		if not u.alive or u.structure or u.tile or u.hazard or u.band < 1:
			continue
		var in_danger := danger.has(Vector2i(int(floorf(u.x)), int(floorf(u.y))))
		var low: bool = u.band >= 2 and float(u.hp) < float(u.max_hp) * 0.4
		if not (in_danger or low):
			continue
		var best := Vector2.ZERO
		var best_d := INF
		for c: Array in fc:
			var v := Vector2i(int(c[0]), int(c[1]))
			if taken.has(v):
				continue
			var p := Vector2(v.x + 0.5, v.y + 0.5)
			var dd := p.distance_to(Vector2(u.x, u.y))
			if dd < best_d:
				best_d = dd
				best = p
		var reach: float = u.move * (sec + (0.5 if u.pip == 5 or u.fx.has(5) else 0.0))
		if best_d <= reach:
			taken[Vector2i(int(best.x), int(best.y))] = true
			u.dodge_to = best
			u.dodge_t = sec
			b.events.append({"type": "dodge", "id": u.id})


func _scale_step(dt: float, d: Dictionary) -> void:
	var pans := [[], []]
	for v: Vector2i in cells:
		if cells[v]["k"] == "scale":
			pans[int(cells[v]["side"])].append([v.x, v.y])
	if pans[0].is_empty():
		return
	var warn := float(d["warnSec"])
	var before := _scale_t
	_scale_t -= dt
	if before > warn and _scale_t <= warn:
		_warn("scale", pans[0] + pans[1], warn)
	if _scale_t > 0.0:
		return
	_scale_t = float(d["everySec"])
	var on := [[], []]
	for u in b.units:
		if not u.alive or u.structure or u.tile or u.hazard or u.float_t > 0.0:
			continue
		for s in 2:
			if (pans[s] as Array).has([int(floorf(u.x)), int(floorf(u.y))]):
				on[s].append(u)
	if on[0].size() == on[1].size():
		b.events.append({"type": "terrain", "kind": "scale", "cells": pans[0] + pans[1], "tip": -1})
		return
	var heavy := 0 if on[0].size() > on[1].size() else 1
	b.events.append({"type": "terrain", "kind": "scale", "cells": pans[heavy], "tip": heavy})
	for u in on[heavy]:
		b._stun(u, float(d["stunSec"]))


func _vent_step(dt: float, d: Dictionary) -> void:
	var vents: Array = []
	for v: Vector2i in cells:
		if cells[v]["k"] == "vent":
			vents.append(cells[v])
	if vents.is_empty():
		return
	var warn := float(d["warnSec"])
	var before := _vent_t
	_vent_t -= dt
	if before > warn and _vent_t <= warn:
		for e: Dictionary in vents:
			_warn("vent", _lane(e), warn, {"dx": int(e["dx"]), "dy": int(e["dy"])})
	if _vent_t <= 0.0:
		_vent_t = float(d["everySec"])
		_blow = float(d["blowSec"])
		for e: Dictionary in vents:
			b.events.append({"type": "terrain", "kind": "wind", "cells": _lane(e), "dx": int(e["dx"]), "dy": int(e["dy"]), "sec": _blow})
	if _blow <= 0.0:
		return
	_blow -= dt
	var speed := float(d["push"]) / float(d["blowSec"])
	for e: Dictionary in vents:
		for u in b.units:
			if not u.alive or u.structure or u.tile or u.hazard or u.float_t > 0.0 or u.pip == 4 or u.fx.has(4):
				continue
			var in_lane := int(floorf(u.y)) == int(e["r"]) if int(e["dx"]) != 0 else int(floorf(u.x)) == int(e["c"])
			if not in_lane:
				continue
			u.x += float(e["dx"]) * speed * dt
			u.y += float(e["dy"]) * speed * dt
			b._clamp_to_field(u)


func _rotor_step(dt: float, d: Dictionary) -> void:
	var centres := {}
	for v: Vector2i in cells:
		if cells[v]["k"] == "rotor":
			centres[Vector2i(int(cells[v]["cc"]), int(cells[v]["cr"]))] = true
	if centres.is_empty():
		return
	var warn := float(d["warnSec"])
	var before := _rotor_t
	_rotor_t -= dt
	if before > warn and _rotor_t <= warn:
		_warn("rotor", _cells_of("rotor"), warn)
	if _rotor_t > 0.0:
		return
	_rotor_t = float(d["everySec"])
	for cv: Vector2i in centres:
		var mid := Vector2(cv.x + 0.5, cv.y + 0.5)
		var ids: Array = []
		for u in b.units:
			if not u.alive or u.structure or u.tile or u.float_t > 0.0:
				continue
			if absi(int(floorf(u.x)) - cv.x) > 1 or absi(int(floorf(u.y)) - cv.y) > 1:
				continue
			var o := Vector2(u.x, u.y) - mid
			u.x = mid.x - o.y  # 시계 방향 90도
			u.y = mid.y + o.x
			b._clamp_to_field(u)
			ids.append(u.id)
		b.events.append({"type": "terrain", "kind": "rotate", "c": cv.x, "r": cv.y, "ids": ids})


func _crumble_step(d: Dictionary) -> void:
	for v: Vector2i in cells:
		var e: Dictionary = cells[v]
		if e["k"] != "crumble" or fallen.has(v):
			continue
		var left := float(e["sec"]) - _elapsed
		if left <= float(d["warnSec"]) and not _warned.has(v):
			_warned[v] = true
			_warn("crumble", [[v.x, v.y]], float(d["warnSec"]))
		if left > 0.0:
			continue
		fallen[v] = true
		b.events.append({"type": "terrain", "kind": "crumble", "cells": [[v.x, v.y]]})
		for u in b.units:
			if u.alive and not u.tile and int(floorf(u.x)) == v.x and int(floorf(u.y)) == v.y:
				if u.structure or u.hazard:
					u.hp = 0
					b._kill(u, u)
					continue
				var p := nearest_free(u.x, u.y)
				u.x = p.x
				u.y = p.y
				b._stun(u, float(d["stunSec"]))


## 무너지기까지 남은 초(화면 숫자용). 무너졌거나 무너지는 칸이 아니면 -1.
func crumble_left(v: Vector2i) -> float:
	var e: Dictionary = cells.get(v, {})
	if e.get("k", "") != "crumble" or fallen.has(v):
		return -1.0
	return maxf(0.0, float(e["sec"]) - _elapsed)


## 부유칸이 떠오르기까지 남은 초(화면용).
func float_left() -> float:
	return _float_t
