extends RefCounted
## 회차 밖 저장(메타). 검은 칩·VIP 등급(누적 층)·마도서(카드 사본/금박)·장부 눈금(천장)·쌓인 봉투·
## 다음 런 세팅(시작 퍽·금지·고정)·청구서 진행을 user://meta.json 하나에 둔다.
## 규칙 수치는 data/meta_rules.json(전부 봇 추천안, 사용자 확인 전).
##
## 게임 쪽에서 쓰는 곳(전부 static, preload로 부른다):
##   const MetaSave := preload("res://src/meta/meta_save.gd")
##   MetaSave.allowed(key)   런 상점·카드팩·전리품에 이 카드가 나와도 되나(마도서에 있고 금지 아님). cards.json에 없는 키는 늘 true
##   MetaSave.weight(key)    등장 무게(0 = 안 나옴, 금박 1.5, 보통 1)
##   MetaSave.pins()         1~10층 사이에 반드시 한 번 나올 카드 키들
##   MetaSave.perks()        시작 퍽(♥ 카드 키)
##   MetaSave.settle(stats)  런 끝 정산. vip_table.settle(stats)가 이걸 부르고 연출까지 한다
##   MetaSave.unlock_of(key)  이 카드를 여는 해금 항목(없으면 {} = 처음부터 열림·봉투 카드)
##   MetaSave.unlock_text(u)  해금 조건 한 줄(마도서 빈 칸·계약서·정산서에 같은 문구)

const Data := preload("res://src/data.gd")
const Packs := preload("res://src/meta/packs.gd")
const Cards := preload("res://src/meta/card3d.gd")

static var path := "user://meta.json"
static var _d: Dictionary = {}
static var _rules: Dictionary = {}
static var _pages: Dictionary = {}
static var _unlocks: Dictionary = {}
static var _rng := RandomNumberGenerator.new()
## 시험·시안용: 비어 있지 않으면 다음 봉투는 이 키들로 나온다(앞에서부터 하나씩 꺼냄).
static var script_next: Array = []


static func rules() -> Dictionary:
	if _rules.is_empty():
		_rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/meta_rules.json"))
	return _rules


static func pages() -> Dictionary:
	if _pages.is_empty():
		_pages = JSON.parse_string(FileAccess.get_file_as_string("res://data/binder_pages.json"))
	return _pages


static func unlocks() -> Dictionary:
	if _unlocks.is_empty():
		_unlocks = JSON.parse_string(FileAccess.get_file_as_string("res://data/unlocks.json"))
	return _unlocks


static func data() -> Dictionary:
	if _d.is_empty():
		if FileAccess.file_exists(path):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if v is Dictionary and int((v as Dictionary).get("v", 0)) == 1:
				_d = v
				if _migrate():
					save()
		if _d.is_empty():
			_d = fresh()
			save()
	return _d


static func fresh() -> Dictionary:
	var st: Dictionary = rules()["starter"]
	var b := {}
	for k: String in st["cards"] + unlocks()["base"]["cards"]:
		b[k] = 1
	return {"v": 1, "chips": int(st["chips"]), "climbed": 0, "runs": 0, "binder": b, "pity": 0, "opened": 0,
		"envelopes": (st["envelopes"] as Array).duplicate(), "loadout": {"perks": [], "bans": [], "pins": []},
		"claims": {}, "claims_done": [], "bosses": 0, "pages_done": [], "unlocked": []}


## 예전 저장(해금 표 전)을 맞춘다: 기본 카드를 채우고, 계통 카드를 한 장이라도 가졌으면 그 계통을 통째로 연다.
## 바뀐 것이 있으면 true.
static func _migrate() -> bool:
	var b: Dictionary = _d["binder"]
	var changed := false
	if not _d.has("unlocked"):
		_d["unlocked"] = []
		changed = true
	for k: String in unlocks()["base"]["cards"]:
		if int(b.get(k, 0)) <= 0:
			b[k] = 1
			changed = true
	for u: Dictionary in unlocks()["unlocks"]:
		var any := false
		for k: String in u["cards"]:
			if int(b.get(k, 0)) > 0:
				any = true
		if not any:
			continue
		for k: String in u["cards"]:
			if int(b.get(k, 0)) <= 0:
				b[k] = 1
				changed = true
		if not (u["id"] in _d["unlocked"]):
			_d["unlocked"].append(u["id"])
			changed = true
	return changed


# ------------------------------------------------------------------ 해금(봉인 해제)
## 이 카드를 여는 해금 항목. 처음부터 열린 카드·봉투로 모으는 카드(에픽·함정·도구·특전)는 {}.
static func unlock_of(k: String) -> Dictionary:
	for u: Dictionary in unlocks()["unlocks"]:
		if k in u["cards"]:
			return u
	return {}


## 해금 조건 한 줄. 문구는 strings.json unlock.when.*
static func unlock_text(u: Dictionary) -> String:
	var w: Dictionary = u.get("when", {})
	if w.has("card"):
		return Data.t("unlock.when.card", {"name": str(Cards.cards().get(str(w["card"]), {}).get("n", w["card"]))})
	if w.has("made"):
		return Data.t("unlock.when.made", {"name": Data.t("unit.%s.name" % str(w["made"]))})
	if w.has("madeTier"):
		return Data.t("unlock.when.madeTier", {"tier": Data.t("tier.%d" % int(w["madeTier"]))})
	var need := int(w.get("need", 0))
	match str(w.get("stat", "")):
		"floors":
			if need % 10 == 0:
				return Data.t("unlock.when.boss", {"act": need / 10, "n": need})
			return Data.t("unlock.when.floors", {"n": need})
		"demons":
			return Data.t("unlock.when.demon1") if need <= 1 else Data.t("unlock.when.demons", {"n": need})
	return ""


## 해금 항목의 이름(정산서·배너): 계통이면 "박쥐 계통", 하나짜리면 그 카드 이름.
static func unlock_name(u: Dictionary) -> String:
	if str(u.get("kind", "")) == "line":
		return Data.t("unlock.line", {"name": str(Cards.cards()[u["cards"][0]]["n"])})
	return str(Cards.cards()[u["cards"][0]]["n"])


## 조건을 채웠나. stats = 런 정산 값(floors, demons, made...). 런 밖에서 부르면 stats = {} (카드 조건만 본다).
static func _met(u: Dictionary, stats: Dictionary) -> bool:
	var w: Dictionary = u.get("when", {})
	if w.has("card"):
		return copies(str(w["card"])) > 0
	var made: Array = stats.get("made", [])
	if w.has("made"):
		return made.has(str(w["made"]))
	if w.has("madeTier"):
		for t: String in made:
			var d: Dictionary = Data.balance()["units"].get(t, {})
			if int(d.get("tier", -1)) == int(w["madeTier"]) and not d.get("epic", false):
				return true
		return false
	if w.has("stat"):
		return int(stats.get(str(w["stat"]), 0)) >= int(w["need"])
	return false


## 조건을 채운 항목을 연다(카드를 마도서에 넣음). 새로 연 항목 목록 [{id, name, text, cards:[add_card 결과]}].
## 카드 열쇠(에픽 → 봉인 공작)는 연쇄로 열릴 수 있어 한 번 더 돈다.
static func check_unlocks(stats: Dictionary) -> Array:
	var out: Array = []
	var done: Array = data()["unlocked"]
	for _pass in 2:
		for u: Dictionary in unlocks()["unlocks"]:
			if u["id"] in done or not _met(u, stats):
				continue
			var got: Array = []
			for k: String in u["cards"]:
				if copies(k) <= 0:
					got.append(add_card(k))
			done.append(u["id"])
			out.append({"id": u["id"], "name": unlock_name(u), "text": unlock_text(u), "kind": u["kind"], "cards": got, "keys": u["cards"]})
	if not out.is_empty():
		save()
	return out


static func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d, " "))


static func reset() -> void:
	_d = fresh()
	save()


## 시안·캡처용 상태: VIP IV, 마도서 절반쯤, 눈금 7, 봉투 세 개.
static func demo() -> void:
	path = "user://meta_demo.json"
	_d = fresh()
	_d["chips"] = 23
	_d["climbed"] = 78
	_d["runs"] = 6
	_d["pity"] = 7
	_d["opened"] = 9
	_d["bosses"] = 1
	for k: String in ["goblin", "skeleton", "devil", "bat", "ember", "hobgoblin", "boneknight", "archdevil", "vamp", "ogre",
			"spikes", "wall", "tar", "lead", "plus", "hand", "prepaid", "regular", "banseal", "credit", "amon"]:
		_d["binder"][k] = 1
	_d["binder"]["devil"] = 2
	_d["binder"]["skeleton"] = 3
	_d["binder"]["prepaid"] = 3
	_d["binder"]["goblin"] = 4
	_d["envelopes"] = ["spade", "heart", "spade"]
	_d["claims"] = {"yacht3": 2, "bound10": 6}
	_d["claims_done"] = ["boss1"]
	_d["loadout"] = {"perks": ["prepaid"], "bans": ["ogre"], "pins": []}
	_rng.seed = 72


# ------------------------------------------------------------------ 읽기
static func chips() -> int:
	return int(data()["chips"])


static func vip() -> int:
	var c := int(data()["climbed"])
	var lv := 1
	var fl: Array = rules()["vip_floors"]
	for i in fl.size():
		if c >= int(fl[i]):
			lv = i + 1
	return lv


## 다음 VIP까지 [지금 누적, 다음 문턱] (X면 문턱 = 지금)
static func vip_progress() -> Array:
	var fl: Array = rules()["vip_floors"]
	var v := vip()
	var c := int(data()["climbed"])
	return [c, int(fl[v]) if v < fl.size() else c]


static func slots() -> Dictionary:
	var i := vip() - 1
	var r := rules()
	return {"perk": int(r["vip_perk_slots"][i]), "ban": int(r["vip_ban_slots"][i]), "pin": int(r["vip_pin_slots"][i])}


static func copies(k: String) -> int:
	return int((data()["binder"] as Dictionary).get(k, 0))


static func gilded(k: String) -> bool:
	return copies(k) >= int(rules()["gild_copies"])


static func allowed(k: String) -> bool:
	if not Cards.cards().has(k):
		return true
	return copies(k) > 0 and not (k in bans())


static func weight(k: String) -> float:
	if not allowed(k):
		return 0.0
	return 1.5 if Cards.cards().has(k) and gilded(k) else 1.0


static func perks() -> Array:
	return data()["loadout"]["perks"]


static func bans() -> Array:
	return data()["loadout"]["bans"]


static func pins() -> Array:
	return data()["loadout"]["pins"]


static func envelopes() -> Array:
	return data()["envelopes"]


static func pity() -> int:
	return int(data()["pity"])


static func pity_max() -> int:
	return int(rules()["envelope"]["pity"])


## 카드에 찍힌 세팅 표시: "" / "perk" / "ban" / "pin"
static func mark(k: String) -> String:
	if k in perks():
		return "perk"
	if k in bans():
		return "ban"
	if k in pins():
		return "pin"
	return ""


## 마도서에서 카드를 누를 때: ♥는 시작 퍽 넣기/빼기, 나머지는 없음 → 금지 → 고정 → 없음. 자리 수는 VIP 등급.
## 돌려주는 값: 바뀐 뒤 표시. 자리가 꽉 차서 못 바꾸면 "full:<종류>".
static func toggle_mark(k: String) -> String:
	var d: Dictionary = Cards.cards().get(k, {})
	if d.is_empty() or int(d["r"]) >= 4 or copies(k) == 0:
		return "none"
	var lo: Dictionary = data()["loadout"]
	var s := slots()
	var cur := mark(k)
	for kind: String in ["perks", "bans", "pins"]:
		(lo[kind] as Array).erase(k)
	var res := ""
	if d["s"] == "heart":
		if cur == "":
			if (lo["perks"] as Array).size() < s["perk"]:
				lo["perks"].append(k)
				res = "perk"
			else:
				res = "full:perk"
	else:
		var order := ["ban", "pin", ""]
		var start := 0 if cur == "" else (1 if cur == "ban" else 2)
		res = ""
		for j in range(start, 3):
			var want: String = order[j]
			if want == "":
				res = ""
				break
			var lst: Array = lo[want + "s"]
			if lst.size() < int(s[want]):
				lst.append(k)
				res = want
				break
	save()
	return res


## 마도서 한 면이 얼마나 찼나 [가진 장, 칸 수]
static func page_progress(p: Dictionary) -> Array:
	var keys: Array = p["slots"] if p["kind"] == "cards" else (p["cards"] as Dictionary).values()
	var have := 0
	for k: String in keys:
		if copies(k) > 0:
			have += 1
	return [have, keys.size()]


# ------------------------------------------------------------------ 쓰기
static func add_chips(n: int) -> void:
	data()["chips"] = chips() + n
	save()


## 카드 한 장 넣기. 1장째 new, 2장째 copy, gild_copies장째 gild(금박), 그 뒤 shred(칩으로 바꿈).
static func add_card(k: String) -> Dictionary:
	var b: Dictionary = data()["binder"]
	var n := int(b.get(k, 0)) + 1
	var r := int((Cards.cards().get(k, {"r": 1}) as Dictionary)["r"])
	var g := int(rules()["gild_copies"])
	var out := {"k": k, "r": r, "chips": 0, "page": ""}
	if n == 1:
		out["result"] = "new"
	elif n < g:
		out["result"] = "copy"
	elif n == g:
		out["result"] = "gild"
	else:
		out["result"] = "shred"
		out["chips"] = int(rules()["shred_chips"][r - 1])
		n = g
	b[k] = n
	if out["result"] == "new":
		for p: Dictionary in pages()["pages"]:
			var keys: Array = p["slots"] if p["kind"] == "cards" else (p["cards"] as Dictionary).values()
			if not (k in keys):
				continue
			var pr := page_progress(p)
			if pr[0] == pr[1] and not (p["id"] in data()["pages_done"]):
				data()["pages_done"].append(p["id"])
				out["page"] = p["id"]
				out["chips"] = int(out["chips"]) + int(rules()["page_complete_chips"])
	data()["chips"] = chips() + int(out["chips"])
	return out


## 맨 위 봉투를 연다. {suit, cards:[add_card 결과...], pity_before, pity_after, forced}
static func open_envelope() -> Dictionary:
	var env: Array = data()["envelopes"]
	if env.is_empty():
		return {}
	var suit: String = env.pop_front()
	var rl := rules()
	var force := 0
	var first: bool = int(data()["opened"]) == 0 and bool(rl["starter"].get("first_epic", false))
	var pb := pity()
	if first or pb + 1 >= pity_max():
		force = 3
	var keys: Array
	if not script_next.is_empty():
		keys = script_next.pop_front()
	else:
		keys = Packs.roll(suit, rl, _rng, data()["binder"], force)
	var hi := 0
	var res: Array = []
	for k: String in keys:
		res.append(add_card(k))
		hi = maxi(hi, int((Cards.cards()[k] as Dictionary)["r"]))
	data()["pity"] = 0 if hi >= 3 else pb + 1
	data()["opened"] = int(data()["opened"]) + 1
	var ul := check_unlocks({})  # 열쇠 에픽이 들어오면 봉인 공작이 열린다
	save()
	return {"suit": suit, "cards": res, "pity_before": pb, "pity_after": pity(), "forced": force > 0, "unlocks": ul}


static func price(suit: String) -> int:
	return int(rules()["envelope"]["price"][suit])


static func buy_envelope(suit: String) -> bool:
	var p := price(suit)
	if chips() < p:
		return false
	data()["chips"] = chips() - p
	(data()["envelopes"] as Array).append(suit)
	save()
	return true


## 지금 테이블에 놓일 청구서(완료 안 된 것 앞에서부터 claims_shown장). 각 항목에 "prog" 붙임.
static func active_claims() -> Array:
	var out: Array = []
	for c: Dictionary in rules()["claims"]:
		if c["id"] in data()["claims_done"]:
			continue
		var e := c.duplicate()
		e["prog"] = int((data()["claims"] as Dictionary).get(c["id"], 0))
		out.append(e)
		if out.size() >= int(rules()["claims_shown"]):
			break
	return out


## 런 끝 정산. stats = {floors, bosses, run_end("dead"/"clear"/"quit"), 청구서 stat 키들(bound_only_floors, yacht_hands,
## no_demon_boss20, clean_streak ...)}. 칩·VIP·청구서·보스 첫 처치 봉투를 반영하고 정산서 줄을 돌려준다.
static func settle(stats: Dictionary) -> Dictionary:
	var rl := rules()
	var d := data()
	var vb := vip()
	var floors := int(stats.get("floors", 0))
	var bosses := int(stats.get("bosses", 0))
	var lines: Array = []
	var total := 0
	var c1 := floors * int(rl["chips"]["per_floor"])
	lines.append([Data.t("ledger.floors", {"n": floors}), c1])
	total += c1
	if bosses > 0:
		var c2 := bosses * int(rl["chips"]["per_boss"])
		lines.append([Data.t("ledger.bosses", {"n": bosses}), c2])
		total += c2
	var envs: Array = []
	var bf: Array = rl["boss_first_kill"]
	for i in range(int(d["bosses"]), mini(bosses, bf.size())):
		envs.append(bf[i])
		lines.append([Data.t("ledger.bossFirst", {"label": rl["envelope"]["label"][bf[i]]}), 0])
	d["bosses"] = maxi(int(d["bosses"]), bosses)
	var done: Array = []
	var stats2 := stats.duplicate()
	stats2["floors"] = floors
	stats2["bosses"] = bosses
	for c: Dictionary in active_claims():
		var v := int(stats2.get(c["stat"], 0))
		var p := int(c["prog"])
		p = p + v if c.get("mode", "run") == "total" else maxi(p, v)
		(d["claims"] as Dictionary)[c["id"]] = p
		if p >= int(c["need"]):
			d["claims_done"].append(c["id"])
			done.append(c["id"])
			if c.has("chips"):
				lines.append([Data.t("ledger.claim", {"title": c["title"]}), int(c["chips"])])
				total += int(c["chips"])
			if c.has("envelope"):
				envs.append(c["envelope"])
				lines.append([Data.t("ledger.claim", {"title": c["title"]}), 0])
	d["chips"] = chips() + total
	d["climbed"] = int(d["climbed"]) + floors
	d["runs"] = int(d["runs"]) + 1
	for e: String in envs:
		(d["envelopes"] as Array).append(e)
	# 봉인 해제: 이번 런 기록으로 채운 조건 → 다음 런부터 하우스 팩·72악마 교환에 나온다
	var ul := check_unlocks(stats2)
	for u: Dictionary in ul:
		lines.append([Data.t("unlock.receipt", {"name": u["name"]}), 0, Data.t("unlock.receiptTag")])
	save()
	return {"lines": lines, "chips": total, "vip_before": vb, "vip_after": vip(), "envelopes": envs, "claims_done": done, "unlocks": ul}
