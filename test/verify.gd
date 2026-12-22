extends SceneTree
## 규칙 검증. 화면 없이 돈다.
## 사용법: godot --headless --path . --script res://test/verify.gd -- [판 수]
## 수치, 문구 키, 시드 재현, 배치 규칙을 검사하고 봇을 돌려 test/report.md에 리포트를 쓴다.

const Rng := preload("res://src/logic/rng.gd")
const Battle := preload("res://src/logic/battle.gd")
const Run := preload("res://src/logic/run.gd")
const Data := preload("res://src/data.gd")
const Bot := preload("res://test/bot.gd")
const MeterRows := preload("res://src/ui/meter_rows.gd")
const Power := preload("res://src/logic/power.gd")
const Tok := preload("res://src/ui/tokens.gd")

const Y_KINDS := ["none", "triple", "small", "fullhouse", "large", "four", "yacht"]
var _failed := 0
var _error := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := 3000
	var digest_only := false
	for a in args:
		if a == "--digest":
			digest_only = true
		elif a.is_valid_int():
			runs = int(a)
	if digest_only:  # HTML 실험판과 결과를 맞춰 볼 때 쓴다
		for s: int in [1, 7, 12345, 4294967295]:
			print("%d %s" % [s, _fight(s)])
		quit(0)
		return

	_check("버전 형식과 CHANGELOG", _check_version)
	_check("수치: 전부 0 이상의 유한한 수", _check_numbers)
	_check("문구: 코드가 쓰는 키가 strings.json에 모두 있음", _check_strings)
	_check("문체: 빼기 기호·변수 뒤 조사·용어집(필멸·낙인·특전·처치…)", _check_style)
	_check("규칙 코드에 엔진 난수 없음", _check_no_engine_random)
	_check("시드: 같은 시드는 같은 전투, 다른 시드는 다른 전투", _check_seed)
	_check("배치: 구역 밖은 거절, 겹치면 자리 맞바꿈, 대기석과 출전 칸 수", _check_deploy)
	_check("전투(퍼즐식): 부활 없음, 적 전멸이면 승리, 아니면 패배", _check_battle)
	_check("주사위 눈: 편성 족보 판정과 효과", _check_pips)
	_check("요트: 족보 판정, 굴림 횟수, 고정, 잭팟, 보상", _check_yacht)
	_check("승급: 같은 유닛 2마리, 눈 남기기와 강화", _check_merge)
	_check("스킬 쿨타임과 지능 3구간 AI", _check_ai)
	_check("결사와 혼 계약: 런에서 사라짐, 아군 전멸이면 패배·전리품 없음", _check_soul)
	_check("설치물: 상점·한도·옮기기·판매, 망루·가시 함정·피의 제단, 적 지능", _check_installs)
	_check("맵 전환: 계승 의식 칸·정수 환산·퍽·완충 층·저장", _check_ritual)
	_check("고유 스킬: 돌진·관통·화상·뼈 잡몹, 72악마 궁극기", _check_skills)
	_check("상점 없음·출전 칸·72악마 교환", _check_shop_demons)
	_check("역할군별 움직임: 배후 잡기·길목 막기·힐러 곁·스킬 원딜 자리 지키기", _check_role_move)
	_check("하우스 함정: 칩 지뢰·압류 철창·룰렛 바닥·감시 등·독촉 종, 전멸 판정에 안 셈", _check_hazards)
	_check("맵 크기와 지형 11종: 맵마다 넓어짐, 층 배치 원칙, 칸마다 규칙", _check_terrain)
	_check("10층 보스 벨보이장: 벨 기절·손님·마감 벨·보스 판정", _check_bellboy)
	_check("시너지: 혈통 7·역할군 10, 같은 유닛 한 번, 왕관·도발·회복·은신·방어/저항", _check_synergy)
	_check("72악마 엔진·변이·에픽·♦ 장비", _check_engines_gear)
	_check("카드팩·전리품·장비 가방·변이 승급·소모품·서커스 설치물", _check_cards_items)
	_check("메인 화면 설정: 시작 퍽 6종·금지·마도서에 없는 카드·금박·정산서 기록", _check_meta_setup)
	_check("진화 트리: 승급 길·변이·혼혈·72악마 재료·역할군 유지·시리즈 에픽", _check_tree)
	_check("해금 표: 기본 세트가 닫혀 있음·마도서 카드·잠긴 유닛이 팩·요트·교환에 안 샘", _check_unlocks)
	_check("전투 개편(v.0.24): 필살기 기세·적 고유 기믹·편성·5층 중간 보스·유물·시작 공통팩", _check_overhaul)
	_check("딜 순위: 준·받은 피해·회복 합계, 잡몹은 부른 유닛 몫, 1초 기록", _check_meter)
	_check("역할 문장·위력: 모든 역할군에 그림, 승급·단련·계약이면 위력이 오름", _check_power)
	_check("레벨 시트: 막 × 박자 강도·쉬운/어려운 편성 풀·적 진형", _check_level_sheet)

	var rep := {}
	_check("봇 %d판: 막힘과 오류 없음" % runs, func() -> String:
		rep = Bot.simulate(runs)
		var f := FileAccess.open("res://test/report.md", FileAccess.WRITE)
		f.store_string(Bot.report_markdown(rep))
		f.close()
		if rep["demons"] == 0 or rep["bought"] == 0:
			_error = "봇이 하우스 팩 사기(%d)·72악마 교환(%d) 중 하나를 한 번도 못 함" % [rep["bought"], rep["demons"]]
		if not rep["problems"].is_empty():
			_error = "%d건. 첫 번째: 시드 %d, %s" % [rep["problems"].size(), rep["problems"][0]["seed"], rep["problems"][0]["what"]]
		if rep["essenceBought"] == 0 or rep["melts"] == 0:
			_error = "봇이 정수 사기(%d)·녹이기(%d) 중 하나를 한 번도 못 함" % [rep["essenceBought"], rep["melts"]]
		return "전투 %d회, 72악마 교환 %d회, 궁극기 %d회, 정수 사기 %d회, 녹이기 %d회" % [rep["battles"], rep["demons"], rep["ults"], rep["essenceBought"], rep["melts"]])

	if not rep.is_empty():
		print("\n" + Bot.report_markdown(rep))
	print("실패 %d건" % _failed if _failed > 0 else "전부 통과")
	quit(1 if _failed > 0 else 0)


func _check(title: String, fn: Callable) -> void:
	_error = ""
	var note: Variant = fn.call()
	if _error != "":
		_failed += 1
		print("실패  %s\n      %s" % [title, _error])
	else:
		print("통과  %s%s" % [title, "  (%s)" % note if note is String and note != "" else ""])


## 검사용 런: 시작 유닛이 없어진 뒤에도 예전 검사들이 기대하는 3체(고블린·데블·스켈레톤, 계약)를 세워 준다.
static func _rn(s: int, run_setup: Dictionary = {}) -> Run:
	var run := Run.new(s, run_setup)
	var roll := Rng.new(Rng.mix(run.seed_value, 0x9195))
	var trio := [["goblin", 3, 2], ["devil", 1, 1], ["skeleton", 2, 4]]
	var extra := run.roster.duplicate()
	run.roster.clear()
	for e: Array in trio:
		run.roster.append(Run._unit(e[0], 1 + roll.int_below(6), e[1], e[2]))
		run.roster[-1]["soul"] = true
	run.roster.append_array(extra)
	run._save_layout()
	return run


func _expect(cond: bool, msg: String) -> void:
	if not cond and _error == "":
		_error = msg


func _check_version() -> String:
	var v: String = Data.meta()["version"]
	var re := RegEx.create_from_string("^0\\.\\d\\d$")
	_expect(re.search(v) != null, "버전 형식이 0.NN이 아님: " + v)
	var log_text := FileAccess.get_file_as_string("res://CHANGELOG.md")
	_expect(log_text.contains("v.%s " % v), "CHANGELOG.md에 v.%s 줄이 없음" % v)
	_expect(ProjectSettings.get_setting("application/config/version") == v, "project.godot의 버전이 meta.json과 다름(tools/build.py를 돌릴 것)")
	_expect(ProjectSettings.get_setting("application/config/name") == Data.meta()["name"], "project.godot의 이름이 meta.json과 다름")
	return "v." + v


func _walk_numbers(v: Variant, where: String, count: Array) -> void:
	if v is float or v is int:
		count[0] += 1
		_expect(is_finite(v) and v >= 0, "%s = %s" % [where, v])
	elif v is Dictionary:
		for k: String in v:
			_walk_numbers(v[k], where + "." + k, count)
	elif v is Array:
		for i in v.size():
			_walk_numbers(v[i], "%s[%d]" % [where, i], count)


func _check_numbers() -> String:
	var bal := Data.balance()
	var count := [0]
	_walk_numbers(bal, "balance", count)
	for k: String in bal["units"]:
		var u: Dictionary = bal["units"][k]
		if u.get("hazard", false):  # 하우스 함정은 치지도 움직이지도 않는다
			_expect(u["hp"] > 0, "%s.hp가 0 이하" % k)
			continue
		for f: String in ["hp", "atk", "range", "atkCd", "move"]:
			_expect(u[f] > 0 or (f == "move" and u.get("turret", false)), "%s.%s가 0 이하" % [k, f])
		_expect(u["role"] in ["melee", "mid", "ranged"], k + ".role이 잘못됨")
	var r: Dictionary = bal["run"]
	var cells := {}
	var run := Run.new(1)
	_expect(run.roster.is_empty() and run.pending_packs == ["start"], "시작 유닛 없이 시작 공통팩만 받아야 함")
	for cell: Array in r["startCells"]:
		cells[str(cell)] = true
		_expect(run.can_place(int(cell[0]), int(cell[1])), "시작 칸 %s이 배치 구역 밖" % str(cell))
	_expect(cells.size() == r["startUnits"].size(), "시작 칸이 겹치거나 수가 맞지 않음")
	return "%d개" % count[0]


func _gd_files(dir_path: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			out.append(dir_path + "/" + f)
	for d in DirAccess.get_directories_at(dir_path):
		_gd_files(dir_path + "/" + d, out)


func _check_strings() -> String:
	var files: PackedStringArray = []
	_gd_files("res://src", files)
	var source := ""
	for f in files:
		source += FileAccess.get_file_as_string(f)
	var used := {}
	var re := RegEx.create_from_string("\\bt\\(\\s*\"([a-z][\\w.]*\\w)\"")
	for m in re.search_all(source):
		used[m.get_string(1)] = true
	for m in RegEx.create_from_string("\"(debug\\.[\\w.]+)\"").search_all(source):
		used[m.get_string(1)] = true
	for t in 3:
		used["tier.%d" % t] = true
		used["intel.%d" % t] = true
		used["intel.desc.%d" % t] = true
	for n in [1, 2]:
		used["ritual.step%d" % n] = true
	for id: String in Data.balance()["units"]:
		for f: String in ["name", "mark", "skill", "skillDesc"]:
			used["unit.%s.%s" % [id, f]] = true
		var ud: Dictionary = Data.balance()["units"][id]
		if ud.has("ult"):  # 필살기를 가진 유닛
			used["ult.%s.name" % ud["ult"]["kind"]] = true
			used["ult.%s.desc" % ud["ult"]["kind"]] = true
	used["tier.3"] = true
	for id: String in Data.balance()["demons"]["types"]:
		var dm: Dictionary = Data.balance()["demons"]["types"][id]
		used["rank." + str(dm["rank"])] = true
		used["ult.%s.name" % dm["ult"]["kind"]] = true
		used["ult.%s.desc" % dm["ult"]["kind"]] = true
	for line: String in Data.balance()["lineage"]["lines"]:
		used["line." + line] = true
		for n in ["2", "4"]:
			used["lin.%s.%s" % [line, n]] = true
	for r: String in Data.balance()["lineage"]["roles"]:
		used["cls." + r] = true
		for n: String in Data.balance()["lineage"]["roles"][r]:
			used["rl.%s.%s" % [r, n]] = true
	for ks: Array in Data.balance()["terrain"]["byMap"]:
		for k: String in ks:
			for f: String in ["name", "mark", "desc"]:
				used["terrain.%s.%s" % [k, f]] = true
	for k: String in ["float", "scale", "wind", "rotate", "crumble"]:
		used["fx.terrain." + k] = true
	for k: String in ["dmg.phys", "dmg.magic", "syn.axis.line", "syn.axis.role"]:
		used[k] = true
	for n in 4:
		used["result.col.%d" % n] = true
	for w: String in ["bench", "field"]:
		used["contract.where." + w] = true
	for id: String in Data.balance()["perks"]["types"]:
		used["perk.%s.name" % id] = true
		used["perk.%s.desc" % id] = true
	for id: String in Data.balance()["installs"]["types"]:
		for f: String in ["name", "mark", "desc", "short"]:
			used["inst.%s.%s" % [id, f]] = true
	for id: String in Data.balance()["relics"]["pool"]:
		used["relic.%s.name" % id] = true
		used["relic.%s.desc" % id] = true
	for id: String in Data.balance()["encounters"]["list"]:
		used["enc.%s.name" % id] = true
		used["enc.%s.hint" % id] = true
	for r: String in ["melee", "mid", "ranged"]:
		used["role." + r] = true
	for p in range(1, 7):
		used["pip.%d" % p] = true
		used["pip.%d.desc" % p] = true
	for k: String in ["none", "pair", "triple", "fullhouse", "straight", "yacht"]:
		used["combo." + k] = true
		if k != "none":
			used["combo.%s.desc" % k] = true
	for k: String in Y_KINDS:
		used["yacht.kind." + k] = true
		if k != "none":
			used["yacht.reward." + k] = true
	for j: String in ["subj", "obj"]:
		for e: String in ["c", "v"]:
			used["josa.%s.%s" % [j, e]] = true
	for k: String in ["wipe", "win", "lose", "over", "clear"]:
		for f: String in ["title", "btn"]:
			used["result.%s.%s" % [k, f]] = true
	var gj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gear.json"))
	for id: String in gj["materials"].keys() + gj["items"].keys():
		used["gear.%s.name" % id] = true
		used["gear.%s.desc" % id] = true
	for id: String in gj["consumables"]:
		for f: String in ["name", "when", "desc"]:
			used["item.%s.%s" % [id, f]] = true
	for k: String in ["spade", "club", "diamond", "heart"]:
		used["card.suit." + k] = true
	for n in 3:
		used["card.rarity.%d" % n] = true
	for k: String in ["start", "house", "shop", "vault"]:
		used["card.src." + k] = true
	for sd: Dictionary in Data.balance()["packs"]["series"]:
		used["series.%s.name" % sd["id"]] = true
		used["series.%s.desc" % sd["id"]] = true
	for n in 3:
		used["fx.roulette.%d" % n] = true
	for n in 5:  # 맵별 방 이름(arena._follow_floor)
		used["arena.room.%d" % n] = true
	for id: String in Data.balance()["encounters"]["list"]:  # 적 진형 이름(정찰 탭)
		var form := str(Data.balance()["encounters"]["list"][id].get("form", ""))
		if form != "":
			used["form.%s.name" % form] = true
	for k: String in ["card.material", "card.gearItem", "card.consumable"]:
		used[k] = true
	var strings := Data.strings()
	var missing: PackedStringArray = []
	for k: String in used:
		if not strings.has(k):
			missing.append(k)
	_expect(missing.is_empty(), "없는 키: " + ", ".join(missing))
	var unused: PackedStringArray = []
	for k: String in strings:
		if not used.has(k) and not source.contains("\"%s\"" % k):
			unused.append(k)
	_expect(unused.is_empty(), "쓰지 않는 키: " + ", ".join(unused))
	return "%d개" % used.size()


## 문체 가이드(건조한 하우스 계약서체) 자동 검사. 바뀐 용어나 존댓말이 다시 들어오면 실패한다.
func _check_style() -> String:
	var texts := {}
	for k: String in Data.strings():
		texts["strings:" + k] = str(Data.strings()[k])
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards.json"))
	for k: String in cards:
		for f: String in ["n", "t", "x"]:
			if cards[k].has(f):
				texts["cards:%s.%s" % [k, f]] = str(cards[k][f])
	var rules := [
		["\u2212", "빼기는 ASCII -"],
		["\\}(이|가|을|를|은|는|와|과|로|으로)(?![가-힣])", "변수 뒤 조사(받침에 따라 비문)"],
		["(습니다|ㅂ니다|세요|해요|어요|아요|에요|예요)", "존댓말 종결(계약서체 아님)"],
		["(결사|골드|데빌|녹이|녹인|마리|(?<!스)킬|쿨타임|(?<![가-힣])쿨(?![가-힣])|퍽|(?<![가-힣])핑(?![가-힣])|기물|까기|깝니다|샀음)", "용어집 밖 낱말"],
	]
	var bad: PackedStringArray = []
	for r: Array in rules:
		var re := RegEx.create_from_string(r[0])
		for k: String in texts:
			var m := re.search(texts[k])
			if m:
				bad.append("%s [%s: %s]" % [k, r[1], m.get_string()])
	_expect(bad.is_empty(), "문체 위반: " + ", ".join(bad))
	return "%d줄" % texts.size()


func _check_no_engine_random() -> String:
	var files: PackedStringArray = []
	_gd_files("res://src/logic", files)
	var re := RegEx.create_from_string("\\b(randf|randi|randf_range|randi_range|randomize|randfn|RandomNumberGenerator|shuffle|pick_random)\\b")
	var comment := RegEx.create_from_string("#[^\\n]*")
	for f in files:
		var m := re.search(comment.sub(FileAccess.get_file_as_string(f), "", true))
		_expect(m == null, "%s에서 엔진 난수 사용: %s" % [f, m.get_string(0) if m else ""])
	return "%d개 파일" % files.size()


func _fight(s: int) -> String:
	var run := _rn(s)
	run.start_battle()
	while run.phase == "battle":
		run.tick()
	return run.battle.digest()


func _check_seed() -> String:
	for s: int in [1, 7, 12345, 4294967295]:
		_expect(_fight(s) == _fight(s), "시드 %d의 결과가 매번 다름" % s)
	var kinds := {}
	for s in range(1, 9):
		kinds[_fight(s)] = true
	_expect(kinds.size() > 1, "시드를 바꿔도 전투가 똑같음")
	var a := Rng.new(42)
	var b := Rng.new(42)
	for i in 100:
		_expect(a.next() == b.next(), "난수열이 다름")
	return ""


func _check_deploy() -> String:
	var run := _rn(1)
	var a := run.roster[0]
	var b := run.roster[1]
	var cols := run.deploy_cols()
	_expect(not run.move_unit(0, cols, 0), "배치 구역 밖으로 옮겨짐")
	_expect(not run.move_unit(0, 0, -1), "전장 밖으로 옮겨짐")
	var before := Vector2i(a["c"], a["r"])
	_expect(run.move_unit(0, b["c"], b["r"]), "자리 맞바꿈이 거절됨")
	_expect(Vector2i(b["c"], b["r"]) == before, "맞바꾼 상대의 자리가 틀림")
	# 대기석: 내려보내기, 맞바꾸기, 출전 칸 한도
	var slots := run.deploy_slots()
	_expect(run.move_unit(0, -1, 0), "대기석으로 내려가지 않음")
	_expect(run.deployed_count() == run.roster.size() - 1, "대기석으로 내린 뒤 출전 수가 틀림")
	_expect(not run.move_unit(0, -1, Run.bench_slots()), "없는 대기석 칸으로 옮겨짐")
	_expect(run.move_unit(0, b["c"], b["r"]), "대기석 유닛과 전장 유닛의 맞바꿈이 거절됨")
	_expect(b["c"] == -1 and b["r"] == 0, "맞바꾼 상대가 대기석으로 가지 않음")
	while run.roster.size() <= slots:
		run.roster.append({"type": run.roster[0]["type"], "c": -1, "r": run.roster.size()})
	for i in run.roster.size():
		if run.roster[i]["c"] < 0:
			run.move_unit(i, 0, i)
	_expect(run.deployed_count() == slots, "출전 칸 한도(%d)를 넘겨 나감: %d" % [slots, run.deployed_count()])
	run.start_battle()
	_expect(not run.move_unit(0, 0, 0), "전투 중에 배치가 바뀜")
	var empty := _rn(2)
	for i in empty.roster.size():
		empty.move_unit(i, -1, i)
	_expect(not empty.start_battle(), "출전 유닛이 없는데 전투가 시작됨")
	return ""


func _check_yacht() -> String:
	var Y := preload("res://src/logic/yacht.gd")
	var cases := [[[1, 1, 1, 2, 4], "triple"], [[1, 2, 3, 4, 6], "small"], [[2, 2, 3, 3, 3], "fullhouse"], [[2, 3, 4, 5, 6], "large"], [[5, 5, 5, 5, 1], "four"], [[6, 6, 6, 6, 6], "yacht"], [[1, 2, 4, 5, 6], "none"], [[1, 1, 2, 2, 6], "none"]]
	for c: Array in cases:
		_expect(Y.best(c[0]) == c[1], "%s가 %s가 아니라 %s" % [str(c[0]), c[1], Y.best(c[0])])
	_expect(Y.near([1, 1, 1, 2, 4], "four") and not Y.near([1, 2, 4, 5, 6], "yacht"), "1개 더 판정이 틀림")
	var y := Y.new(99, 2, 10)
	_expect(not y.toggle(0), "굴리기 전에 주사위를 고정할 수 있음")
	_expect(y.set_bet(50, 30) and y.bet == 10, "잭팟 한도가 적용되지 않음")
	y.roll()
	var keep := y.dice[0]
	_expect(y.toggle(0), "굴린 뒤 고정이 안 됨")
	_expect(not y.set_bet(1, 30), "굴린 뒤에 잭팟을 바꿀 수 있음")
	y.roll()
	_expect(y.dice[0] == keep, "고정한 주사위가 바뀜")
	_expect(not y.roll() and not y.toggle(1), "굴림 횟수를 넘겨 굴리거나 고정함")
	# 결과별 굴림 횟수와 보상 받기
	var rolls := {}
	for s in range(1, 30):
		var run := _rn(s)
		run.start_battle()
		while run.phase == "battle":
			run.tick()
		if run.phase in ["over", "clear"]:
			continue
		var key: String = "wipe" if run.battle.wipe else run.battle.result
		_expect(run.yacht_rolls() == int(Data.balance()["yachtRolls"][key]), "굴림 횟수가 결과와 맞지 않음")
		rolls[key] = true
		run.to_yacht()
		_expect(not run.yacht_take(), "굴리기 전에 받을 수 있음")
		var g := run.gold
		run.yacht.set_bet(2, run.gold)
		var bet := run.yacht.bet
		run.yacht_roll()
		_expect(run.gold == g - bet, "잭팟 금액이 빠지지 않음")
		var p := run.yacht_preview()
		var n := run.roster.size()
		_expect(run.yacht_take() and run.phase == "deploy", "받기 뒤 다음 층 정비로 가지 않음")
		_expect(run.roster.size() == n + p["units"], "요트 유닛 수가 맞지 않음")
		_expect(run.gold == g - bet + p["gold"] + p["payout"] + p["interest"], "요트 뒤 금화 계산이 틀림")
	return "결과: " + ", ".join(rolls.keys())


func _check_merge() -> String:
	var run := _rn(4)
	run.roster.clear()
	run.roster.append(Run._unit("goblin", 2, 0, 0))
	run.roster.append(Run._unit("goblin", 5, -1, 0))
	run.roster.append(Run._unit("devil", 2, 1, 1))
	_expect(not run.can_merge(0, 2), "다른 유닛끼리 승급됨")
	_expect(not run.merge(1, 0), "중급에서 눈을 고르지 않았는데 승급됨")
	_expect(run.merge(1, 0, 5), "눈을 골랐는데 승급이 거절됨")
	_expect(run.roster.size() == 2 and run.roster[0]["type"] == "hobgoblin" and run.roster[0]["pip"] == 5 and run.roster[0]["c"] == 0, "하급 2마리가 그 자리의 중급 1마리가 되지 않음")
	run.roster.append(Run._unit("hobgoblin", 5, -1, 1))
	_expect(run.merge(2, 0) and run.roster[0]["type"] == "ogre" and run.roster[0]["boost"] == 1 and run.roster[0]["pip2"] == 0, "같은 눈끼리 합성했는데 강화되지 않음")
	run.roster.append(Run._unit("ogre", 3, -1, 2))
	_expect(not run.can_merge(2, 0), "상급끼리 승급됨(다음 등급 없음)")
	run.roster.append(Run._unit("hobgoblin", 1, -1, 3))
	run.roster.append(Run._unit("hobgoblin", 4, -1, 0))
	var n := run.roster.size()
	_expect(run.merge(n - 1, n - 2) and run.roster[n - 2]["pip"] == 1 and run.roster[n - 2]["pip2"] == 4, "상급은 다른 두 눈이 모두 남아야 함")
	run.roster.append(Run._unit("goblin", 1, -1, 3))
	run.roster.append(Run._unit("goblin", 1, -1, 0))
	n = run.roster.size()
	run.roster[n - 1]["intel"] = 3
	_expect(run.merge_preview(n - 2, n - 1)["intel"] == 4, "승급 지능이 두 재료 중 높은 값 +1이 아님")
	run.roster[n - 1]["intel"] = int(Data.balance()["merge"]["intMax"])
	_expect(run.merge_preview(n - 2, n - 1)["intel"] == int(Data.balance()["merge"]["intMax"]), "승급 지능이 최대치를 넘음")
	return ""


static func _u(type: String, x: float, y: float, intel: int = -1, pip: int = 0) -> Dictionary:
	var d := {"type": type, "x": x, "y": y, "pip": pip}
	if intel >= 0:
		d["intel"] = intel
	return d


func _check_soul() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var a0 := Battle.new(2, [{"type": "goblin", "x": 5.0, "y": 3.0, "soul": false}], [_u("ogre", 6.0, 3.0)])
	var a1 := Battle.new(2, [{"type": "goblin", "x": 5.0, "y": 3.0, "soul": true}], [_u("ogre", 6.0, 3.0)])
	_expect(a0.units[0].atk > a1.units[0].atk, "결사인데 공격력이 오르지 않음")
	var ticks := 0
	while a0.result == "" and ticks < 3000:
		a0.step()
		ticks += 1
	_expect(a0.units[0].gone and not a0.units[0].alive, "결사가 쓰러졌는데 빠지지 않음")
	_expect(a0.result == "lose" and a0.ally_wiped and ticks < int(Data.balance()["battle"]["timeLimitSec"]) * int(Data.balance()["battle"]["tickRate"]), "아군이 다 빠졌는데 바로 판정패가 아님")

	var run := _rn(9)
	for u in run.roster:
		_expect(u["soul"], "시작 유닛이 계약 상태가 아님")
	run.roster.append(Run._unit("goblin", 3, -1, 0))
	var last := run.roster.size() - 1
	_expect(not run.roster[last]["soul"], "새로 얻은 유닛이 결사가 아님")
	run.gold = 1
	_expect(not run.contract(last), "금화가 모자란데 계약됨")
	run.gold = 10
	_expect(run.contract(last) and run.gold == 10 - int(Data.balance()["contract"]["cost"][0]) and run.roster[last]["soul"], "혼 계약 값이나 상태가 틀림")

	# 결사 1마리만 강한 적과 싸우면: 쓰러져 런에서 사라지고, 판정패 수입은 깎이지 않는다.
	var lose := _rn(13)
	lose.roster = [Run._unit("goblin", 2, 0, 2)]
	lose.enemies = [{"type": "ogre", "x": 6.5, "y": 2.5, "scale": 4.0}]
	var gold0 := lose.gold
	var lives0 := lose.lives
	lose.start_battle()
	var guard := 0
	while lose.phase == "battle" and guard < 3000:
		lose.tick()
		guard += 1
	_expect(lose.phase == "lost" and lose.lives == lives0 - 1, "결사 전멸이 판정패가 아님: %s" % lose.phase)
	_expect(lose.roster.is_empty() and lose.last_lost == ["goblin"], "쓰러진 결사 유닛이 런에 남음")
	_expect(lose.last_gold == lose.last_base and lose.gold == gold0 + lose.last_base, "판정패 수입이 기본값이 아님")
	_expect(not lose.can_take() and lose.choices.is_empty(), "퍼즐식인데 지고도 전리품을 받음")

	# 승급: 재료 하나라도 계약이면 결과도 계약.
	var m := _rn(4)
	m.roster = [Run._unit("goblin", 2, 0, 0), Run._unit("goblin", 2, -1, 0)]
	m.roster[0]["soul"] = true
	_expect(m.merge(1, 0) and m.roster[0]["soul"], "계약 재료로 승급했는데 결과가 결사임")
	return ""


func _check_ritual() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var rt: Dictionary = Data.balance()["ritual"]
	_expect(int(Data.balance()["run"]["floors"]) == 50 and per == 10, "런이 50층·맵 10층이 아님")
	_expect(Battle.strength_floor(11) == int(rt["bufferFromFloor"]) and Battle.strength_floor(10 + int(rt["bufferFloors"]) + 1) == 10 + int(rt["bufferFloors"]) + 1 and Battle.strength_floor(5) == 5, "새 맵 처음 층의 완충 강도가 틀림")
	var run := _rn(5)
	run.floor_no = per
	run.gold = 200
	run.installs.append({"type": "altar", "c": 0, "r": 0, "paid": 6})
	run.roster.append(Run._unit("hobgoblin", 2, -1, 0))
	run.roster.append(Run._unit("ogre", 3, -1, 1))
	for u in run.roster:
		u["soul"] = true
	run.start_battle()
	while run.phase == "battle":
		run.tick()
	run.to_yacht()
	run.yacht_roll()
	_expect(run.yacht_take() and run.phase == "ritual", "보스 층 요트 뒤에 계승 의식이 열리지 않음")
	_expect(run.perk_offer.is_empty() and not run.pending_packs.has("vault"), "간부 금고 팩이 아직 나옴")
	_expect(run.can_finish_ritual() and run.heir >= 0 and run.heir < run.roster.size() and not Run.is_named(run.roster[run.heir]["type"]), "데려갈 유닛이 무작위로 정해지지 않음")
	_expect(run.relic_offer != "" and Run.relic_ids().has(run.relic_offer), "받을 유물이 정해지지 않음")
	var heir_type: String = run.roster[run.heir]["type"]
	var relic := run.relic_offer
	var e0 := run.essence
	_expect(run.finish_ritual() and run.phase == "deploy" and run.floor_no == per + 1, "의식을 마치고 다음 막으로 가지 않음")
	_expect(run.roster.size() == 1 and run.roster[0]["type"] == heir_type and run.roster[0]["soul"], "계승 뒤 유닛이 하나(계약)가 아님")
	_expect(run.installs.is_empty() and run.items.is_empty() and run.gold == 0 and run.essence == e0, "계승 뒤 설치물·아이템·금화·정수가 틀림")
	_expect(run.relics == [relic] and run.pending_packs.has("start"), "유물이나 새 막 시작 공통팩이 없음")
	_expect(not run.map_intro.is_empty() and run.map_no() == 1, "새 막 소개가 없음")
	var back = Run.from_save(JSON.parse_string(JSON.stringify(run.to_save())))
	_expect(back.floor_no == run.floor_no and back.gold == run.gold and back.roster == run.roster and back.perks == run.perks and back.relics == run.relics and back.enemies.size() == run.enemies.size(), "저장본으로 되살린 런이 다름")
	# 같은 시드면 같은 유닛·유물
	var r2 := _rn(5)
	r2.floor_no = per
	r2.roster.append(Run._unit("hobgoblin", 2, -1, 0))
	r2.roster.append(Run._unit("ogre", 3, -1, 1))
	r2._begin_ritual()
	var r3 := _rn(5)
	r3.floor_no = per
	r3.roster.append(Run._unit("hobgoblin", 2, -1, 0))
	r3.roster.append(Run._unit("ogre", 3, -1, 1))
	r3._begin_ritual()
	_expect(r2.heir == r3.heir and r2.relic_offer == r3.relic_offer, "의식 뽑기가 시드로 정해지지 않음")
	# 퍽 효과
	var pr := _rn(6)
	pr.perks.append("halfPact")
	pr.perks.append("architect")
	pr.perks.append("gambler")
	pr.perks.append("usury")
	pr.roster.append(Run._unit("goblin", 1, 0, 0))
	pr.roster[0]["soul"] = false
	_expect(pr.contract_cost(0) == ceili(int(Data.balance()["contract"]["cost"][0]) / 2.0), "반값 계약이 안 먹음")
	_expect(pr.install_limit() == int(Data.balance()["installs"]["limitByMap"][0]) + 1, "건축가가 안 먹음")
	_expect(pr.jackpot_mult("yacht") == 15.0 and pr.jackpot_mult("small") == float(Data.balance()["yacht"]["jackpot"]["small"]), "도박사의 손 배율이 틀림")
	pr.gold = 999
	_expect(pr.interest() == int(Data.balance()["perks"]["usuryInterestMax"]), "고리대금 이자 한도가 틀림")
	var Pips := preload("res://src/logic/pips.gd")
	_expect(Pips.combo([2, 3, 4])["kind"] != "straight" and Pips.combo([2, 3, 4], 3)["kind"] == "straight", "외길 숭배 스트레이트가 틀림")
	return "데려감 %s, 유물 %s" % [heir_type, relic]


func _check_installs() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var types: Dictionary = Data.balance()["installs"]["types"]
	var run := _rn(21)
	_expect(run.shop.size() == int(Data.balance()["installs"]["shopSlots"]), "설치물 진열 수가 밸런스와 다름(카드팩으로만 얻음)")
	run.shop = ["spikes", "tower"]  # 아래는 설치 규칙 검사용 진열
	for e in run.enemies:
		_expect(int(e["intel"]) >= 1 and int(e["intel"]) <= 10, "적 지능이 1~10이 아님")
	run.gold = 0
	_expect(not run.buy(0), "금화가 없는데 설치물을 삼")
	run.gold = 100
	var first := run.shop[0]
	_expect(run.buy(0) and run.installs.size() == 1 and run.gold == 100 - int(types[first]["cost"]), "설치물을 산 값이나 개수가 틀림")
	var i0: Dictionary = run.installs[0]
	_expect(run.can_place(i0["c"], i0["r"]), "설치물이 내 진영 밖에 놓임")
	_expect(run.buy(0) and run.installs.size() == run.install_limit(), "두 번째 설치물을 살 수 없음")
	run.shop.append("tower")
	_expect(not run.buy(0), "설치 한도를 넘어 삼")
	_expect(not run.move_install(0, run.installs[1]["c"], run.installs[1]["r"]), "다른 설치물 칸으로 옮겨짐")
	_expect(not run.move_install(0, run.deploy_cols(), 0), "내 진영 밖으로 옮겨짐")
	var g := run.gold
	var paid: int = run.installs[0]["paid"]
	_expect(run.sell(0) and run.gold == g + int(paid * float(Data.balance()["installs"]["sellRatio"])), "판매 값이 산 값의 절반이 아님")

	# 망루: 위에 선 아군 사거리 +1
	var tb := Battle.new(1, [_u("devil", 1.5, 2.5)], [_u("goblin", 11.5, 2.5)], [{"type": "tower", "c": 1, "r": 2}])
	_expect(is_equal_approx(tb._range(tb.units[0]), tb.units[0].attack_range + float(types["tower"]["rangeAdd"])), "망루 위인데 사거리가 늘지 않음")
	# 가시 함정: 지능 낮은 적은 밟고, 높은 적은 피한다
	for c: Array in [[1, true], [9, false]]:
		var sb := Battle.new(3, [_u("goblin", 0.5, 2.5, 1)], [_u("goblin", 2.95, 2.5, c[0])], [{"type": "spikes", "c": 2, "r": 2}])
		for k in 10:
			sb.step()
		_expect(sb.installs[0]["used"] == c[1], "지능 %d 적의 가시 함정 결과가 틀림" % c[0])
	# 피의 제단: 옆에서 쓰러진 결사는 정수
	var ab := Battle.new(4, [{"type": "goblin", "x": 0.5, "y": 2.5, "soul": false, "intel": 1}], [{"type": "ogre", "x": 1.6, "y": 2.5, "scale": 4.0}], [{"type": "altar", "c": 0, "r": 2}])
	var guard := 0
	while ab.result == "" and guard < 2000:
		ab.step()
		guard += 1
	_expect(ab.units[0].gone and ab.altar_essence == int(types["altar"]["essencePer"]), "제단 옆 결사가 쓰러졌는데 정수가 안 나옴")
	return ""


func _check_ai() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var top: Array = Data.balance()["ai"]["bandTop"]
	_expect(Battle.band_of(1) == 0 and Battle.band_of(int(top[0])) == 0 and Battle.band_of(int(top[0]) + 1) == 1 and Battle.band_of(int(top[1]) + 1) == 2 and Battle.band_of(10) == 2, "지능 구간 경계가 틀림")
	var tr := float(Data.balance()["battle"]["tickRate"])

	# 쿨타임: 같은 유닛의 스킬 사이 간격이 쿨타임보다 짧으면 안 된다.
	var bt := Battle.new(11, [_u("goblin", 5.0, 3.0, 1)], [_u("ogre", 6.0, 3.0)])
	var last := -1
	var casts := 0
	for i in int(20 * tr):
		bt.step()
		for e in bt.events:
			if e["type"] == "hit" and e["skill"] and e["from"] == 0:
				if last >= 0:
					_expect(float(bt.tick - last) / tr >= bt.units[0].skill_cd - 0.01, "스킬이 쿨타임보다 빨리 나감")
				last = bt.tick
				casts += 1
		if bt.result != "" or not bt.units[0].alive:
			break
	_expect(casts >= 1, "본능형이 쿨이 돌았는데 스킬을 안 씀")

	# 스트레이트: 전원 쿨타임 감소.
	var plain := Battle.new(1, [_u("goblin", 1.0, 1.0, -1, 1)], [_u("goblin", 11.0, 1.0)])
	var st := Battle.new(1, [_u("goblin", 1.0, 1.0, -1, 1), _u("goblin", 1.0, 2.0, -1, 2), _u("goblin", 1.0, 3.0, -1, 3), _u("goblin", 1.0, 4.0, -1, 4)], [_u("goblin", 11.0, 1.0)])
	_expect(st.combo["kind"] == "straight" and st.units[0].skill_cd < plain.units[0].skill_cd, "스트레이트인데 스킬 쿨타임이 줄지 않음")

	# 타깃: 본능형은 가까운 적, 전술형은 체력 낮은 적, 책략형은 원거리 먼저.
	var enemies := [_u("goblin", 4.0, 3.0), _u("goblin", 5.5, 3.0), _u("devil", 5.0, 4.0)]
	for c: Array in [[1, 1], [5, 2], [9, 3]]:
		var tb := Battle.new(3, [_u("skeleton", 3.0, 3.0, c[0])], enemies)
		tb.units[2].hp = 10
		tb.units[2].max_hp = 200
		tb.units[3].hp = tb.units[3].max_hp
		var want: int = c[1]
		var got: int = tb._pick_target(tb.units[0]).id
		_expect(got == want, "지능 %d: 노린 적이 %d가 아니라 %d" % [c[0], want, got])

	# 전술형은 체력이 낮고 적이 사거리 밖이면 물러난다.
	var rb := Battle.new(5, [_u("goblin", 6.0, 3.0, 5)], [_u("goblin", 10.0, 3.0)])
	rb.units[0].hp = 1
	var x0: float = rb.units[0].x
	rb.step()
	_expect(rb.units[0].x < x0, "전술형이 체력이 낮은데 물러나지 않음")

	# 같은 편성에 지능만 바꾸면 전투가 달라진다. 스킬 발동 횟수(1분당)도 잰다.
	var digests := {}
	var per_min: PackedStringArray = []
	for intel: int in [2, 5, 9]:
		var wins := 0
		var skills := 0
		var alive_ticks := 0
		for seed in range(1, 21):
			var b2 := Battle.new(seed, [_u("goblin", 1.5, 1.5, intel), _u("skeleton", 2.5, 3.5, intel), _u("devil", 0.5, 4.5, intel)], [_u("goblin", 9.5, 1.5), _u("skeleton", 10.5, 3.5), _u("devil", 11.5, 2.5)])
			var guard := 0
			while b2.result == "" and guard < 2000:
				b2.step()
				guard += 1
				for u in b2.units:
					if u.team == 0 and u.alive:
						alive_ticks += 1
				for e in b2.events:
					if e["type"] == "hit" and e["skill"] and b2.units[e["from"]].team == 0:
						skills += 1
			if b2.result == "win":
				wins += 1
			if seed == 1:
				digests[b2.digest()] = true
		var rate := float(skills) / (float(alive_ticks) / tr / 60.0)
		per_min.append("지능 %d: 20판 중 %d승, 스킬 1분당 %.1f회" % [intel, wins, rate])
		_expect(rate >= 4.0 and rate <= 20.0, "지능 %d: 스킬이 1분에 %.1f회(설계 8~15회에서 너무 벗어남)" % [intel, rate])
	_expect(digests.size() == 3, "지능을 바꿔도 전투가 똑같음")
	return " / ".join(per_min)



func _check_skills() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var seen := {}
	var cases := [["goblin", 3.0, "dash"], ["goblin", 3.0, "stun"], ["skeleton", 3.0, "splash"], ["devil", 3.0, "burn"], ["hobgoblin", 3.0, "dash"], ["archdevil", 3.0, "zone"], ["balrog", 3.0, "burn"]]
	for c: Array in cases:
		var bt := Battle.new(7, [_u(c[0], c[1], 3.0, 1)], [_u("ogre", c[1] + 2.4, 3.0), _u("ogre", c[1] + 3.3, 3.0)])
		bt.units[0].skill_t = 0.0
		var got := false
		for i in 400:
			bt.step()
			for e in bt.events:
				if e["type"] == c[2]:
					got = true
			if got or bt.result != "":
				break
		_expect(got, "%s의 스킬에서 %s가 나오지 않음" % [c[0], c[2]])
		seen[c[2]] = true
	# 데스나이트: 스킬로 쓰러뜨린 자리에 뼈 잡몹, 잡몹은 킬 점수 0이고 시간이 지나면 사라진다.
	var dk := Battle.new(3, [_u("deathknight", 3.0, 3.0, 1)], [_u("goblin", 5.0, 3.0), _u("goblin", 9.0, 1.0)])
	dk.units[1].hp = 5
	dk.units[0].skill_t = 0.0
	var summoned := -1
	for i in 600:
		dk.step()
		for e in dk.events:
			if e["type"] == "summon":
				summoned = e["id"]
		if summoned >= 0 or dk.result != "":
			break
	_expect(summoned >= 0 and dk.units[summoned].minion and dk.units[summoned].team == 0, "데스나이트가 뼈 잡몹을 부르지 않음")
	# 72악마 궁극기: 부에르는 아군이 다치면 판당 한 번 회복.
	var bu := Battle.new(5, [_u("buer", 2.0, 3.0, 7), _u("goblin", 2.0, 1.0, 1)], [_u("ogre", 10.0, 3.0)])
	bu.units[1].hp = 10
	var ults := 0
	for i in int(Data.balance()["battle"]["tickRate"]) * 30:
		bu.step()
		for e in bu.events:
			if e["type"] == "ult" and bu.units[e["id"]].type == "buer":
				ults += 1
		if bu.result != "":
			break
	_expect(ults == 1, "부에르 궁극기가 판당 한 번이 아님(%d번)" % ults)
	# 혈통 시너지 세기(켜고 끄는 것과 상관없이 수는 센다)
	var lc := Battle.lineage_count([{"type": "goblin"}, {"type": "hobgoblin"}, {"type": "skeleton"}, {"type": "malphas"}])
	_expect(int(lc["goblin"]["n"]) == 3 and int(lc["goblin"]["level"]) == 2 and int(lc["skeleton"]["level"]) == 0, "혈통 수 세기가 틀림")
	return "스킬 효과 %s" % ", ".join(seen.keys())


func _check_role_move() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var tr := int(Data.balance()["battle"]["tickRate"])
	# 암살자(책략형): 앞줄을 지나 뒷줄 스켈레톤 등 뒤로 돌아가 친다, 뒤에서 치면 더 아프다
	# (앞줄은 역할 움직임이 없는 버퍼. 홉고블린은 2026-12-21 진화 트리 검수로 제어 역할이 되어 돌진으로 길을 막는다)
	var bt := Battle.new(11, [_u("batimp", 2.5, 0.5, 9)], [_u("drummer", 7.5, 3.5, 2), _u("skeleton", 10.5, 2.0, 2)])
	var hit_back := false
	for i in tr * 6:
		bt.step()
		for e in bt.events:
			if e["type"] == "hit" and int(e["from"]) == 0 and int(e["to"]) == 2 and bt.units[0].x > bt.units[2].x:
				hit_back = true
	_expect(hit_back, "암살자가 뒷줄 스켈레톤 등 뒤에서 치지 않음")
	var b0 := Battle.new(12, [_u("batimp", 5.0, 2.5, 9)], [_u("skeleton", 6.0, 2.5, 2)])
	var b1 := Battle.new(12, [_u("batimp", 7.0, 2.5, 9)], [_u("skeleton", 6.0, 2.5, 2)])
	var front := b0._deal(b0.units[0], b0.units[1], 100.0, false)
	var behind := b1._deal(b1.units[0], b1.units[1], 100.0, false)
	_expect(behind > front, "뒤에서 친 피해가 더 크지 않음(%d, %d)" % [front, behind])
	# 탱커: 뒷줄 데블에게 다가오는 적과 데블 사이에 선다
	var b2 := Battle.new(13, [_u("bigfur", 3.5, 0.5, 9), _u("devil", 0.5, 2.5, 9)], [_u("hobgoblin", 6.5, 2.5, 2)])
	var between := false
	for i in tr * 4:
		b2.step()
		var tk = b2.units[0]
		var dv = b2.units[1]
		var en = b2.units[2]
		if en.alive and tk.x > dv.x and tk.x < en.x and absf(tk.y - en.y) < 1.2:
			between = true
	_expect(between, "탱커가 뒷줄로 가는 길목을 막지 않음")
	# 스킬 원딜: 사거리 안에 적이 있으면 자리를 지킨다
	var b3 := Battle.new(14, [_u("archdevil", 1.5, 2.5, 9)], [_u("goblin", 5.5, 2.5, 2), _u("goblin", 5.5, 3.2, 2)])
	var x0: float = b3.units[0].x
	for i in tr * 1:
		b3.step()
	_expect(absf(b3.units[0].x - x0) < 0.3, "스킬 원딜이 자리를 지키지 않음")
	# 힐러: 체력이 가장 낮은 아군 2칸 안으로 간다
	var b4 := Battle.new(15, [_u("emberlamb", 0.5, 4.5, 9), _u("hobgoblin", 3.5, 0.5, 9), _u("goblin", 2.5, 4.5, 9)], [_u("goblin", 11.5, 2.5, 2)])
	b4.units[1].hp = b4.units[1].max_hp / 3
	for i in tr * 3:
		b4.step()
	_expect(b4._dist(b4.units[0], b4.units[1]) <= float(Data.balance()["ai"]["roleMove"]["healerNear"]) + 0.3, "힐러가 다친 아군 곁으로 가지 않음")
	# 부활 직후 보호: 맞지 않는다
	var b5 := Battle.new(16, [_u("goblin", 1.5, 2.5, 2)], [_u("goblin", 10.5, 2.5, 2)])
	b5.units[1].spawn_safe = 0.5
	_expect(b5._deal(b5.units[0], b5.units[1], 50.0, false) == 0, "부활 직후 보호 중인데 피해를 받음")
	return ""


func _check_engines_gear() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var Gear := preload("res://src/logic/gear.gd")
	var Pips := preload("res://src/logic/pips.gd")
	var tr := int(Data.balance()["battle"]["tickRate"])
	var caps: Dictionary = Data.balance()["engineCaps"]
	# 서열 배율: 왕 체력이 총재의 2배를 넘지 않는다(성능 차이 크지 않게)
	var units: Dictionary = Data.balance()["units"]
	_expect(float(units["paimon"]["hp"]) < float(units["buer"]["hp"]) * 2.0, "왕과 총재 능력치 차이가 너무 큼")
	# 장비: 재료 둘 → 완성, 3칸, 눈 맞춤 1.5배, 계승 때 재료로 풀림
	_expect(Gear.attach(["m1"], "m3") == ["c13"], "재료 둘이 완성 장비가 되지 않음")
	_expect(Gear.attach(["c11", "c22", "c33"], "c44").is_empty(), "장비 칸 3을 넘어 붙음")
	_expect(is_equal_approx(float(Gear.stats(["m6"], 6)["atk"]), 0.15 * float(Gear.data()["eyeMatch"])), "눈 맞춤 배율이 안 들어감")
	_expect(Gear.unpack(["c25", "m4"]) == ["m2", "m5", "m4"], "완성 장비가 재료로 풀리지 않음")
	_expect((Gear.data()["items"] as Dictionary).size() == 21 and (Gear.data()["materials"] as Dictionary).size() == 6, "재료 6·완성 21이 아님")
	# 와일드 눈: 뼈 딜러가 페어를 트리플로
	_expect(Pips.combo([3, 3, -1])["kind"] == "triple", "와일드 눈이 족보에서 아무 눈으로 치지 않음")
	var bd := Battle.new(1, [_u("epic_dealer", 1.5, 1.5, 7, 0), _u("goblin", 1.5, 2.5, 3, 4), _u("goblin", 1.5, 3.5, 3, 4)], [_u("goblin", 10.5, 2.5, 2)])
	_expect(bd.combo["kind"] == "triple", "뼈 딜러가 편성 족보에 와일드로 들지 않음: " + str(bd.combo))
	# 파이몬 무한 시전: 버퍼 버프를 받을 때마다 쿨이 줄고, 최소 cdMin
	var bp := Battle.new(2, [_u("paimon", 2.5, 2.5, 8), _u("piper", 1.5, 1.5, 5), _u("drummer", 1.5, 3.5, 5), _u("bandmaster", 0.5, 2.5, 5)], [_u("furgiant", 10.5, 2.5, 2)])
	var base := bp.units[0].skill_base
	var engine_n := 0
	for i in tr * 12:
		bp.step()
		for e in bp.events:
			if e["type"] == "engine" and int(e["id"]) == 0:
				engine_n = maxi(engine_n, int(e["n"]))
	_expect(engine_n >= 2, "파이몬 무한 시전 중첩이 쌓이지 않음(%d)" % engine_n)
	_expect(bp.units[0].skill_cd >= float(caps["cdMin"]) - 0.001 and bp.units[0].skill_cd >= base * (1.0 - float(caps["cdrMax"])) - 0.001, "쿨 바닥을 넘어 줄어듦")
	# 엘리고스: 같은 줄 아군이 시작에 함께 돌격
	var be := Battle.new(3, [_u("eligos", 1.5, 2.5, 8), _u("goblin", 0.5, 2.5, 3), _u("goblin", 0.5, 4.5, 3)], [_u("goblin", 10.5, 2.5, 2)])
	_expect(be.units[1].x > 1.5 and be.units[2].x < 1.0, "엘리고스 돌격이 같은 줄 아군에게만 걸리지 않음")
	# 장비가 능력치에 들어간다: 선봉 투구 체력, 파멸 칼날 공격
	var g0 := _u("goblin", 1.5, 2.5, 3, 1)
	var g1 := _u("goblin", 1.5, 2.5, 3, 1)
	g1["gear"] = ["m1", "m6"]
	var b0 := Battle.new(4, [g0], [_u("goblin", 10.5, 2.5, 2)])
	var b1 := Battle.new(4, [g1], [_u("goblin", 10.5, 2.5, 2)])
	_expect(b1.units[0].max_hp > b0.units[0].max_hp and b1.units[0].atk > b0.units[0].atk, "장비가 능력치에 안 들어감")
	# 무덤 해골: 뼈 잡몹을 부른다, 룰렛 마녀: 룰렛 이벤트
	var bg := Battle.new(5, [_u("skeleton_grave", 2.5, 2.5, 6), _u("epic_roulette", 1.5, 1.5, 7)], [_u("hobgoblin", 6.5, 2.5, 2), _u("hobgoblin", 6.5, 3.5, 2)])
	var seen := {}
	for i in tr * 15:
		bg.step()
		for e in bg.events:
			seen[e["type"]] = true
		if bg.result != "":
			break
	_expect(seen.has("summon") and seen.has("roulette"), "무덤 해골 소환·룰렛 마녀 룰렛이 안 나옴: %s" % str(seen.keys()))
	return "엔진 중첩 최대 %d, 쿨 %.1f→%.1f초" % [engine_n, base, bp.units[0].skill_cd]


func _check_synergy() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var lg: Dictionary = Data.balance()["lineage"]
	_expect((lg["lines"] as Dictionary).size() == 7 and (lg["roles"] as Dictionary).size() == 10, "혈통 7·역할군 10이 아님")
	for k: String in lg["roles"]:
		_expect(Battle.synergy_steps(k) == ([2, 3] if k == "buffer" else [2, 4]), "역할군 단계가 2·4(버퍼 2·3)가 아님: " + k)
	# 모든 비잡몹 유닛은 혈통 하나와 역할군 1~2개
	for t: String in Data.balance()["units"]:
		var d: Dictionary = Data.balance()["units"][t]
		if d.get("minion", false) or d.get("boss", false) or d.get("enemy", false) or d.get("mid", false):
			continue
		_expect((lg["lines"] as Dictionary).has(str(d.get("line", ""))), "혈통 없음: " + t)
		var rs: Array = d.get("roles", [])
		var two: bool = d.get("named", false) or d.get("epic", false) or (int(d.get("tier", 0)) == 2 and not d.get("mutation", false))
		_expect(rs.size() == (2 if two else 1), "역할군 수가 맞지 않음(하급·중급 1, 상급·에픽·72악마 2): " + t)
	# 같은 유닛 두 마리는 하나로 센다
	var c := Battle.synergy_count([{"type": "goblin"}, {"type": "goblin"}, {"type": "hobgoblin"}])
	_expect(int(c["goblin"]["n"]) == 2 and int(c["goblin"]["level"]) == 2, "같은 유닛을 두 번 셈")
	# 버퍼 3 → 왕관: 행진곡이 왕관 쓴 아군 한 명에게만, +60%
	var tr := int(Data.balance()["battle"]["tickRate"])
	var allies := [_u("piper", 1.5, 1.5, 5), _u("drummer", 1.5, 2.5, 5), _u("bandmaster", 1.5, 3.5, 5), _u("hobgoblin", 2.5, 2.5, 3), _u("goblin", 2.5, 4.5, 3)]
	allies[3]["crown"] = true
	var bt := Battle.new(5, allies, [_u("furling", 10.5, 2.5, 2)])
	_expect(bt.crown_id == 3 and bt.units[3].crowned, "왕관이 정한 아군에게 없음")
	var buffs := {}
	for i in tr * 6:
		bt.step()
		for e in bt.events:
			if e["type"] == "buff":
				for j: int in e["to"]:
					buffs[j] = true
	_expect(buffs.size() == 1 and buffs.has(3), "몰아주기 중 왕관 아닌 아군이 버프를 받음: %s" % str(buffs.keys()))
	# 도발: 털뭉치 곁의 적은 털뭉치를 노린다
	var b2 := Battle.new(6, [_u("furling", 3.5, 2.5, 2), _u("devil", 0.5, 2.5, 6)], [_u("goblin", 5.0, 2.5, 2)])
	var taunted := false
	for i in tr * 8:
		b2.step()
		for e in b2.events:
			if e["type"] == "taunt" and int(e["n"]) > 0:
				taunted = true
	_expect(taunted, "털뭉치가 도발하지 않음")
	# 불씨 나눔: 다친 아군을 고친다
	var b3 := Battle.new(7, [_u("emberlamb", 1.5, 2.5, 4), _u("ogre", 2.5, 2.5, 4)], [_u("goblin", 10.5, 2.5, 2)])
	b3.units[1].hp = b3.units[1].max_hp / 2
	var healed := false
	for i in tr * 6:
		b3.step()
		for e in b3.events:
			if e["type"] == "heal" and (e["to"] as Array).has(1):
				healed = true
	_expect(healed, "불씨 양이 다친 아군을 고치지 않음")
	# 암살자 2: 박쥐 둘이 숨은 채 적 뒷줄로
	var b4 := Battle.new(8, [_u("batimp", 1.5, 1.5, 5), _u("vampbat", 1.5, 3.5, 5)], [_u("goblin", 9.0, 2.5, 2), _u("devil", 11.0, 2.5, 6)])
	_expect(b4.units[0].stealth > 0.0 and b4.units[0].x > 8.0, "암살자 2가 숨어서 뒷줄로 가지 않음")
	# 방어: 같은 공격도 방어 높은 대상이 덜 아프다
	var b5 := Battle.new(9, [_u("goblin", 1.5, 2.5, 2)], [_u("ogre", 9.5, 1.5, 2), _u("skeleton", 9.5, 3.5, 2)])
	var hard := b5._deal(b5.units[0], b5.units[1], 100.0, false)
	var soft := b5._deal(b5.units[0], b5.units[2], 100.0, false)
	_expect(hard < soft, "방어가 피해를 줄이지 않음 (%d vs %d)" % [hard, soft])
	return "시너지 %d개, 몰아주기 대상 %s" % [c.size(), str(buffs.keys())]


func _check_hazards() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var tr := int(Data.balance()["battle"]["tickRate"])
	# 칩 지뢰: 아군이 밟으면 터져 최대 체력 20%
	var b1 := Battle.new(21, [_u("ogre", 4.5, 2.5, 2)], [_u("chipmine", 5.0, 2.5), _u("goblin", 11.5, 5.5, 2)])
	var hp0: int = b1.units[0].hp
	for i in tr:
		b1.step()
	_expect(not b1.units[1].alive and b1.units[0].hp < hp0, "칩 지뢰가 밟혀도 터지지 않음")
	# 압류 철창: 뒤에 선 적은 원거리 피해 반감
	var b2 := Battle.new(22, [_u("devil", 1.5, 2.5, 2)], [_u("cage", 7.5, 2.5), _u("goblin", 8.3, 2.5, 2)])
	var b2n := Battle.new(22, [_u("devil", 1.5, 2.5, 2)], [_u("goblin", 8.3, 2.5, 2)])
	var covered := b2._deal(b2.units[0], b2.units[2], 100.0, false)
	var open := b2n._deal(b2n.units[0], b2n.units[1], 100.0, false)
	_expect(covered < open, "철창 뒤인데 원거리 피해가 줄지 않음(%d, %d)" % [covered, open])
	# 감시 등: 같은 줄 아군 은신 해제
	var b3 := Battle.new(23, [_u("batimp", 2.5, 3.5, 2)], [_u("lamp", 6.5, 3.5), _u("goblin", 11.5, 0.5, 2)])
	b3.units[0].stealth = 5.0
	b3.step()
	_expect(b3.units[0].stealth <= 0.0, "감시 등 빛줄에서 은신이 풀리지 않음")
	# 독촉 종: 주기마다 주변 아군 기절(예고 뒤)
	var b4 := Battle.new(24, [_u("ogre", 6.0, 2.5, 2)], [_u("dunbell", 6.5, 3.5), _u("goblin", 11.5, 0.5, 2)])
	_sturdy(b4)
	b4.units[0].ult_left = 0  # 오우거 필살기(땅울림)가 종을 먼저 부수지 않게
	b4.units[2].max_hp = 999999  # 종이 울리기 전에 판이 끝나지 않게
	b4.units[2].hp = 999999
	var warned := false
	var stunned := false
	for i in tr * 9:
		b4.step()
		for e in b4.events:
			warned = warned or (e["type"] == "warn" and e["kind"] == "dunbell")
			stunned = stunned or (e["type"] == "stun" and b4.units[e["id"]].team == 0)
	_expect(warned and stunned, "독촉 종이 예고하고 기절시키지 않음")
	# 룰렛 바닥: 예고 뒤 폭발, 노릴 수 없음, 적이 다 쓰러지면 함정이 남아도 승리
	var b5 := Battle.new(25, [_u("ogre", 6.5, 2.5, 2)], [_u("roulette", 6.5, 2.5), _u("goblin", 11.5, 0.5, 1)])
	_sturdy(b5)
	b5.units[2].max_hp = 999999
	b5.units[2].hp = 999999
	var rwarn := false
	for i in tr * 6:
		b5.step()
		for e in b5.events:
			rwarn = rwarn or (e["type"] == "warn" and e["kind"] == "roulette")
	b5._kill(b5.units[2], b5.units[0])
	b5.step()
	_expect(rwarn, "룰렛 바닥이 예고하지 않음")
	_expect(b5.result == "win" and b5.units[1].alive, "함정이 남았는데 승리가 아니거나 룰렛 바닥이 부서짐(%s)" % b5.result)
	# 맵마다 새 함정: 1맵 2층부터 칩 지뢰, 2맵 1층에 압류 철창
	var f2 := Battle.roll_enemies(31, 2)
	var f11 := Battle.roll_enemies(32, 11)
	var k2 := f2.map(func(e: Dictionary) -> String: return str(e["type"]))
	var k11 := f11.map(func(e: Dictionary) -> String: return str(e["type"]))
	_expect(k2.has("chipmine") and not k2.has("cage"), "1맵 2층 함정이 칩 지뢰가 아님: %s" % str(k2))
	_expect(k11.has("cage"), "2맵 첫 층에 압류 철창이 없음: %s" % str(k11))
	return ""


func _check_terrain() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var Terrain := preload("res://src/logic/terrain.gd")
	var tr := int(Data.balance()["battle"]["tickRate"])
	# 크기: 맵마다 넓어지고 배치 열이 는다
	_expect(Battle.field_of(1) == Vector3i(12, 6, 4) and Battle.field_of(10) == Vector3i(12, 6, 4), "1맵 크기가 12×6·4열이 아님")
	_expect(Battle.field_of(11) == Vector3i(13, 7, 4) and Battle.field_of(41) == Vector3i(16, 9, 5), "2맵·5맵 크기가 명세와 다름")
	var run := _rn(5)
	run.floor_no = 21
	_expect(run.deploy_cols() == 5 and run.field_h() == 8 and run.can_place(4, 7) and not run.can_place(5, 0), "3맵 배치 구역이 5열×8줄이 아님")
	var big := Battle.new(1, [_u("ogre", 0.5, 0.5)], [_u("goblin", 15.5, 8.5)], [], 0, 41)
	_expect(big.fw == 16 and big.fh == 9 and big.units[1].x == 15.5, "5맵 전투가 16×9가 아님")
	# 층 배치: 1~3층 하나씩, 보스방 고정, 한 층 최대 3종, 칸은 전장 안·겹치지 않음, 적은 막힌 칸에 안 섬
	_expect(Terrain.kinds_of(9, 1) == ["high"] and Terrain.kinds_of(9, 2) == ["spikes"] and Terrain.kinds_of(9, 3) == ["cover"], "1맵 1~3층이 높은 단·가시·엄폐 하나씩이 아님")
	_expect(Terrain.kinds_of(9, 10) == ["high", "spikes"] and Terrain.kinds_of(9, 50) == ["rotor", "crumble"], "보스방 지형이 고정이 아님")
	var seen := {}
	for f in range(1, 51):
		for sd in [3, 77]:
			var fd := Battle.field_of(f)
			var list := Battle.terrain_of(sd, f)
			var ks := Terrain.kinds_in(list)
			_expect(ks.size() <= 3, "%d층 지형이 3종 넘음: %s" % [f, str(ks)])
			if f % 10 != 0 and f % 10 <= 3:
				_expect(ks.size() >= 1, "%d층에 지형이 없음" % f)
			var at := {}
			for e: Dictionary in list:
				seen[e["k"]] = true
				var v := Vector2i(int(e["c"]), int(e["r"]))
				_expect(v.x >= 0 and v.y >= 0 and v.x < fd.x and v.y < fd.y and not at.has(v), "%d층 지형 칸이 전장 밖이거나 겹침: %s" % [f, str(e)])
				at[v] = true
			var blocked := Terrain.blocked_cells(list)
			for e: Dictionary in Battle.roll_enemies(sd, f):
				_expect(not blocked.has(Vector2i(int(floorf(e["x"])), int(floorf(e["y"])))), "%d층 적이 막힌 칸에 섬" % f)
	_expect(seen.size() == 11, "50층 동안 나온 지형이 11종이 아님: %s" % str(seen.keys()))
	# 높은 단: 원거리 사거리 +1(근접은 그대로)
	var bh := Battle.new(41, [_u("skeleton", 1.5, 2.5), _u("ogre", 2.5, 2.5)], [_u("goblin", 11.5, 0.5)], [], 0, 1, [{"k": "high", "c": 1, "r": 2}, {"k": "high", "c": 2, "r": 2}])
	_expect(is_equal_approx(bh._range(bh.units[0]), bh.units[0].attack_range + 1.0) and is_equal_approx(bh._range(bh.units[1]), bh.units[1].attack_range), "높은 단 사거리가 틀림")
	# 가시 바닥: 초당 최대 체력 3%
	var bs := Battle.new(42, [_u("ogre", 3.5, 2.5)], [_u("goblin", 11.5, 0.5)], [], 0, 1, [{"k": "spikes", "c": 3, "r": 2}])
	bs.units[0].rooted = 99.0
	bs.units[1].rooted = 99.0
	for i in tr * 2:
		bs.step()
	var lost := bs.units[0].max_hp - bs.units[0].hp
	_expect(lost >= int(bs.units[0].max_hp * 0.05) and lost <= int(bs.units[0].max_hp * 0.07) + 1, "가시 바닥 2초 피해가 최대 체력 6%% 근처가 아님(%d/%d)" % [lost, bs.units[0].max_hp])
	# 엄폐: 뒤에 선 유닛 원거리 피해 감소, 막힌 칸엔 못 들어감
	var bc := Battle.new(43, [_u("devil", 1.5, 2.5)], [_u("goblin", 8.5, 2.5)], [], 0, 1, [{"k": "cover", "c": 7, "r": 2}])
	var bn := Battle.new(43, [_u("devil", 1.5, 2.5)], [_u("goblin", 8.5, 2.5)])
	var hid := bc._deal(bc.units[0], bc.units[1], 100.0, false)
	var bare := bn._deal(bn.units[0], bn.units[1], 100.0, false)
	_expect(hid < bare, "엄폐 뒤인데 원거리 피해가 줄지 않음(%d, %d)" % [hid, bare])
	bc.units[1].x = 7.4
	bc._clamp_to_field(bc.units[1])
	_expect(int(floorf(bc.units[1].x)) != 7, "엄폐 칸 안에 들어감")
	_expect(not run.can_place(-1, 0), "전장 밖에 놓임")
	# 부유칸: 떠오르면 무적·기절 무시·행동 정지
	var bf := Battle.new(44, [_u("ogre", 1.5, 1.5)], [_u("goblin", 11.5, 0.5)], [], 0, 11, [{"k": "float", "c": 1, "r": 1}])
	bf.units[0].rooted = 99.0
	bf.units[1].rooted = 99.0
	var fwarn := false
	var up := false
	for i in tr * 6 + 2:
		bf.step()
		for e in bf.events:
			fwarn = fwarn or (e["type"] == "warn" and e["kind"] == "float")
			up = up or (e["type"] == "terrain" and e["kind"] == "float")
	_expect(fwarn and up and bf.units[0].float_t > 0.0, "부유칸이 예고하고 떠오르지 않음")
	_expect(bf._deal(bf.units[1], bf.units[0], 500.0, true) == 0, "떠 있는 유닛이 피해를 받음")
	bf._stun(bf.units[0], 2.0)
	_expect(bf.units[0].stun <= 0.0, "떠 있는 유닛이 기절함")
	# 술 웅덩이: 이동 −40%, 화상 꺼짐
	var bp := Battle.new(45, [_u("ogre", 4.5, 2.5)], [_u("goblin", 11.5, 0.5)], [], 0, 11, [{"k": "pool", "c": 4, "r": 2}])
	_expect(is_equal_approx(bp.terrain.move_mul(bp.units[0]), 0.6), "술 웅덩이 이동 감소가 40%가 아님")
	bp.units[0].burn = 3.0
	bp.units[0].burn_dps = 10.0
	bp.step()
	_expect(bp.units[0].burn <= 0.0, "술 웅덩이에서 화상이 꺼지지 않음")
	# 저울 발판: 무거운 쪽 기절
	var bw := Battle.new(46, [_u("ogre", 3.5, 1.5), _u("hobgoblin", 3.5, 2.5)], [_u("goblin", 11.5, 5.5)], [], 0, 11,
		[{"k": "scale", "c": 3, "r": 1, "side": 0}, {"k": "scale", "c": 3, "r": 2, "side": 0}, {"k": "scale", "c": 9, "r": 1, "side": 1}, {"k": "scale", "c": 9, "r": 2, "side": 1}])
	for u in bw.units:
		u.rooted = 99.0
	var tipped := false
	for i in tr * 6 + 2:
		bw.step()
		for e in bw.events:
			tipped = tipped or (e["type"] == "terrain" and e["kind"] == "scale" and int(e["tip"]) == 0)
	_expect(tipped and bw.units[0].stun > 0.0 and bw.units[1].stun > 0.0, "저울이 무거운 쪽(아군 2)을 기절시키지 않음")
	# 엘리베이터: 1초 뒤 짝 칸으로
	var be := Battle.new(47, [_u("ogre", 0.5, 0.5)], [_u("goblin", 13.5, 0.5)], [], 0, 21, [{"k": "elevator", "c": 0, "r": 0, "to": [12, 7]}, {"k": "elevator", "c": 12, "r": 7, "to": [0, 0]}])
	be.units[0].rooted = 99.0
	be.units[1].rooted = 99.0
	for i in int(tr * 1.2):
		be.step()
	_expect(int(floorf(be.units[0].x)) == 12 and int(floorf(be.units[0].y)) == 7, "엘리베이터가 짝 칸으로 보내지 않음(%.1f, %.1f)" % [be.units[0].x, be.units[0].y])
	# 환풍구 바람: 줄 위 유닛이 한 칸 밀림, 견고(눈 4)는 안 밀림
	var bv := Battle.new(48, [_u("ogre", 3.5, 3.5), _u("hobgoblin", 3.5, 5.5, -1, 4)], [_u("goblin", 14.5, 0.5)], [], 0, 31, [{"k": "vent", "c": 0, "r": 3, "dx": 1, "dy": 0}, {"k": "vent", "c": 0, "r": 5, "dx": 1, "dy": 0}])
	for u in bv.units:
		u.rooted = 99.0
	for i in tr * 11 + 2:
		bv.step()
	_expect(bv.units[0].x > 4.3 and bv.units[0].x < 4.7, "바람에 한 칸 밀리지 않음(%.2f)" % bv.units[0].x)
	_expect(is_equal_approx(bv.units[1].x, 3.5), "견고(눈 4)가 바람에 밀림")
	# 어둠: 서 있으면 은신, 공격하면 풀림
	var bd := Battle.new(49, [_u("ogre", 3.5, 3.5)], [_u("goblin", 14.5, 0.5)], [], 0, 31, [{"k": "dark", "c": 3, "r": 3}])
	bd.units[0].rooted = 99.0
	bd.units[1].rooted = 99.0
	bd.step()
	_expect(bd.units[0].stealth > 0.0, "어둠 칸에서 은신하지 않음")
	# 회전 판: 10초마다 시계 방향 90도
	var rot: Array = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			rot.append({"k": "rotor", "c": 7 + dx, "r": 4 + dy, "cc": 7, "cr": 4})
	var br := Battle.new(50, [_u("ogre", 6.5, 4.5)], [_u("goblin", 15.5, 0.5)], [], 0, 41, rot)
	br.units[0].rooted = 99.0
	br.units[1].rooted = 99.0
	_sturdy(br)
	for i in tr * 10 + 2:
		br.step()
	_expect(int(floorf(br.units[0].x)) == 7 and int(floorf(br.units[0].y)) == 3, "회전 판이 돌리지 않음(%.1f, %.1f)" % [br.units[0].x, br.units[0].y])
	# 무너지는 바닥: 시간이 되면 막힌 칸, 위 유닛은 옆으로
	var bk := Battle.new(51, [_u("ogre", 5.5, 4.5)], [_u("goblin", 15.5, 0.5)], [], 0, 41, [{"k": "crumble", "c": 5, "r": 4, "sec": 2}])
	bk.units[0].rooted = 99.0
	bk.units[1].rooted = 99.0
	for i in tr * 2 + 2:
		bk.step()
	_expect(bk.blocked(5, 4) and not (int(floorf(bk.units[0].x)) == 5 and int(floorf(bk.units[0].y)) == 4), "무너진 바닥이 막히지 않거나 위 유닛이 남음")
	return ""


## 검증용: 아군을 잘 안 죽게(퍼즐식엔 부활이 없어 기믹을 보기 전에 판이 끝나지 않게).
static func _sturdy(bt) -> void:
	for u in bt.units:
		if u.team == 0:
			u.max_hp = 999999
			u.hp = u.max_hp


func _check_bellboy() -> String:
	var Battle := preload("res://src/logic/battle.gd")
	var per := int(Data.balance()["run"]["floorsPerMap"])
	_expect(Battle.boss_of_floor(per) == 1 and Battle.boss_of_floor(per - 1) == 0, "10층에 벨보이장이 안 나오거나 다른 층에 나옴")
	var foes := Battle.roll_enemies(11, per)
	var n_bells := 0
	var has_boss := false
	for e: Dictionary in foes:
		n_bells += 1 if e["type"] == "bell" else 0
		has_boss = has_boss or int(e.get("boss", 0)) == 1
	_expect(has_boss and n_bells == 4, "10층 적 구성에 보스나 벨 4개가 없음")
	# 아군 하나를 첫 벨 줄(0행)에 세우고 1페이즈 기절이 오는지
	var bt := Battle.new(9, [_u("skeleton", 2.0, 0.5, 1)], foes)
	_sturdy(bt)
	var bells := bt.bells.duplicate()
	var bell_pos := Vector2(bt.units[bells[0]].x, bt.units[bells[0]].y)
	var kinds := {}
	var stunned := false
	for i in int(Data.balance()["battle"]["tickRate"]) * 12:
		bt.step()
		for e in bt.events:
			kinds[e["type"]] = true
			if e["type"] == "stun" and bt.units[e["id"]].team == 0:
				stunned = true
		if bt.result != "":
			break
	_expect(kinds.has("warn") and kinds.has("bell"), "벨이 예고하고 울리지 않음")
	_expect(stunned, "1페이즈 벨 십자 줄의 아군이 기절하지 않음")
	_expect(Vector2(bt.units[bells[0]].x, bt.units[bells[0]].y).distance_to(bell_pos) < 0.001, "벨이 움직임")
	# 2페이즈: 보스 체력을 60%로 → 벨이 울리면 손님 입장
	var b2 := Battle.new(9, [_u("skeleton", 1.0, 3.0, 1)], foes)
	_sturdy(b2)
	var boss := b2.units[b2.boss_id]
	boss.hp = roundi(boss.max_hp * 0.6)
	var guests := 0
	var phases: Array = []
	for i in int(Data.balance()["battle"]["tickRate"]) * 10:
		b2.step()
		for e in b2.events:
			if e["type"] == "summon":
				guests += 1
			if e["type"] == "phase":
				phases.append(e["n"])
		if b2.result != "":
			break
	_expect(phases.has(2) and guests >= 2, "2페이즈에 손님이 들어오지 않음(페이즈 %s, 손님 %d)" % [phases, guests])
	# 3페이즈: 마감 벨(남은 벨마다 전원 기절), 벨이 다 부서져 있으면 취소
	for cut_bells: bool in [false, true]:
		var b3 := Battle.new(9, [_u("skeleton", 1.0, 3.0, 1)], foes)
		_sturdy(b3)
		var bs := b3.units[b3.boss_id]
		bs.hp = roundi(bs.max_hp * 0.3)
		if cut_bells:
			for i in b3.bells:
				b3.units[i].alive = false
				b3.units[i].gone = true
		var closing := false
		for i in int(Data.balance()["battle"]["tickRate"]) * 25:
			b3.step()
			for e in b3.events:
				closing = closing or e["type"] == "closing"
			if b3.result != "":
				break
		_expect(closing != cut_bells, "마감 벨이 %s" % ("벨이 다 부서졌는데 울림" if cut_bells else "울리지 않음"))
	# 보스를 쓰러뜨리면 전멸승, 보스는 부활하지 않음
	var b4 := Battle.new(9, [_u("skeleton", 9.5, 3.0, 1)], foes)
	b4.units[b4.boss_id].hp = 1
	for i in 600:
		b4.step()
		if b4.result != "":
			break
	_expect(b4.result == "win" and b4.wipe, "보스를 쓰러뜨렸는데 전멸승이 아님(%s)" % b4.result)
	return "벨 %d개, 이벤트 %s" % [n_bells, ", ".join(kinds.keys())]


func _check_shop_demons() -> String:
	var units: Dictionary = Data.balance()["units"]
	var pairs: Dictionary = {}
	for id: String in Data.balance()["demons"]["types"]:
		var mats: Array = Data.balance()["demons"]["types"][id]["mats"]
		for mt: String in mats:
			_expect(units.has(mt) or mt == "*tier2", "72악마 %s의 재료 %s가 units에 없음" % [id, mt])
		var sorted_mats: Array = mats.duplicate()
		sorted_mats.sort()
		var key := str(sorted_mats)
		_expect(not pairs.has(key), "72악마 %s와 %s의 재료가 같음" % [id, pairs.get(key, "")])
		pairs[key] = id
	var run := _rn(9)
	run.gold = 100
	var sh: Dictionary = Data.balance()["shop"]
	_expect(not run.has_method("buy_unit") and not "units_shop" in run, "상점(유닛 진열)이 남아 있음")
	var g := run.gold
	var slots := run.deploy_slots()
	var costs: Array = sh["deployCosts"]
	g = run.gold
	_expect(run.buy_slot() and run.deploy_slots() == slots + 1 and run.gold == g - int(costs[0]), "출전 칸 사기가 틀림")
	_expect(run.slot_cost() == int(costs[1]), "다음 출전 칸 값이 틀림")
	# 72악마: 부에르 = 본나이트 + 아크데블 + 정수 2
	var r2 := _rn(4)
	r2.roster.clear()
	r2.roster.append(Run._unit("boneknight", 4, 1, 1))
	r2.roster.append(Run._unit("archdevil", 2, -1, 0))
	r2.roster.append(Run._unit("goblin", 3, 2, 2))
	r2.essence = 1
	_expect(not r2.demon_state("buer")["ready"], "정수가 모자란데 교환 가능")
	r2.essence = 3
	_expect(r2.demon_state("buer")["ready"], "재료와 정수가 있는데 교환이 안 켜짐")
	_expect(r2.exchange("buer"), "부에르 교환이 거절됨")
	var bu: Dictionary = r2.roster[-1]
	_expect(r2.roster.size() == 2 and bu["type"] == "buer" and bu["soul"] and bu["pip"] == 4 and bu["pip2"] == 2 and int(bu["pip3"]) >= 1, "교환 결과가 틀림(재료 제거·혼 계약·눈 물려받기)")
	_expect(bu["c"] == 1 and bu["r"] == 1 and r2.essence == 1, "악마 자리나 정수가 틀림")
	_expect(not r2.demon_state("barbatos")["locked"], "일반 재료(박쥐 군주+털 거인)인 바르바토스가 잠김")
	r2.roster.append(Run._unit("deathknight", 5, -1, 1))
	r2.essence = int(Run.demon_def("paimon")["essence"])
	_expect(r2.exchange("paimon") and r2.roster[-1]["type"] == "paimon" and r2.essence == 0, "네임드 재료(부에르)로 파이몬 교환이 안 됨")
	# 정수 사기(층당 한도)와 녹이기(하급 금화 1, 중급 정수 1, 상급 정수 2, 72악마 불가)
	var r3 := _rn(5)
	r3.gold = 100
	var e0 := r3.essence
	var bought := 0
	while r3.buy_essence():
		bought += 1
	_expect(bought == int(sh["essencePerFloor"]) and r3.essence == e0 + bought and r3.gold == 100 - bought * int(sh["essenceCost"]), "정수 사기 값이나 층당 한도가 틀림")
	r3.roster.append(Run._unit("hobgoblin", 2, -1, 0))
	r3.roster.append(Run._unit("ogre", 3, -1, 1))
	r3.roster.append(Run._unit("buer", 4, -1, 2))
	var g3 := r3.gold
	var e3 := r3.essence
	_expect(not r3.can_melt(r3.roster.size() - 1), "72악마를 녹일 수 있음")
	_expect(r3.melt(r3.roster.size() - 2) and r3.essence == e3 + 2, "상급을 녹이면 정수 2")
	_expect(r3.melt(r3.roster.size() - 2) and r3.essence == e3 + 3, "중급을 녹이면 정수 1")
	_expect(r3.melt(0) and r3.gold == g3 + 1 and r3.essence == e3 + 3, "하급을 녹이면 금화 1")
	# 72악마는 계승하지 않는다
	r2.phase = "won"
	r2._begin_ritual()
	_expect(r2.heir < 0 or not Run.is_named(r2.roster[r2.heir]["type"]), "72악마를 계승함")
	return "출전 칸 %s" % str(costs)


func _check_pips() -> String:
	var Pips := preload("res://src/logic/pips.gd")
	var cases := [[[3, 5], "none"], [[4, 4, 2], "pair"], [[6, 6, 6], "triple"], [[2, 2, 2, 5, 5], "fullhouse"], [[1, 2, 3, 4], "straight"], [[3, 3, 3, 3, 3], "yacht"], [[1, 2, 3, 5, 6], "none"], [[], "none"]]
	for c: Array in cases:
		var got: String = Pips.combo(c[0])["kind"]
		_expect(got == c[1], "%s의 족보가 %s가 아니라 %s" % [str(c[0]), c[1], got])
	var pair := Pips.combo([4, 4, 2])
	_expect(Pips.effects([[4, 0]], pair).get(4, 0.0) > 1.0 and Pips.effects([[2, 0]], pair).get(2, 0.0) == 1.0, "페어 효과가 해당 눈 유닛에만 걸리지 않음")
	var fh := Pips.combo([2, 2, 2, 5, 5])
	_expect(Pips.effects([[1, 0]], fh).has(2) and Pips.effects([[1, 0]], fh).has(5), "풀하우스 효과가 전원에게 가지 않음")
	_expect(Pips.effects([[4, 1]], Pips.combo([4])).get(4, 0.0) > 1.0, "강화된 눈의 효과가 커지지 않음")
	var run := _rn(5)
	for u in run.roster:
		_expect(u["pip"] >= 1 and u["pip"] <= 6, "시작 유닛의 눈이 1~6이 아님")
	for i in run.roster.size():
		run.roster[i]["pip"] = 4
	run.start_battle()
	var bt := run.battle
	_expect(bt.combo["kind"] == "triple", "출전 유닛 눈 4,4,4가 트리플로 켜지지 않음")
	var base: int = int(Data.balance()["units"][bt.units[0].type]["hp"])
	_expect(bt.units[0].max_hp > base, "견고(눈 4) 트리플인데 체력이 늘지 않음")
	return ""


func _check_battle() -> String:
	var limit := int(Data.balance()["battle"]["timeLimitSec"]) + int(Data.balance()["battle"]["overtimeSec"])
	var cap := limit * int(Data.balance()["battle"]["tickRate"]) + 5
	var respawns := 0
	var kinds := {}
	for s in range(1, 41):
		var run := _rn(s)
		var lives := run.lives
		run.start_battle()
		var bt := run.battle
		var ticks := 0
		var deaths := 0
		while run.phase == "battle" and ticks < cap:
			run.tick()
			ticks += 1
			for e in bt.events:
				if e["type"] == "death" and not bt.units[e["id"]].minion:
					deaths += 1
				elif e["type"] == "respawn":
					respawns += 1
		_expect(run.phase != "battle", "시드 %d: 전투가 끝나지 않음" % s)
		_expect(bt.score[0] + bt.score[1] == deaths, "시드 %d: 킬 점수 합이 사망 수와 다름" % s)
		# 퍼즐식: 이기면 언제나 적 전멸, 지면 목숨 −1
		if bt.result == "win":
			_expect(bt.wipe, "시드 %d: 이겼는데 적이 남음" % s)
			kinds["승리"] = true
		else:
			var left := 0
			for u in bt.units:
				left += 1 if (u.team == 1 and u.alive and not u.minion) else 0
			_expect(left > 0 or bt.ally_wiped, "시드 %d: 적을 다 잡았는데 패배" % s)
			_expect(run.lives == lives - 1, "패배했는데 목숨이 줄지 않음")
			kinds["패배"] = true
	var pick := _rn(3)
	pick.start_battle()
	while pick.phase == "battle":
		pick.tick()
	if pick.phase == "won":
		var n := pick.roster.size()
		_expect(pick.choices.size() == int(Data.balance()["run"]["rewardChoices"]), "전리품 카드 수가 틀림")
		for c: Dictionary in pick.choices:
			_expect(c["kind"] != "unit" and int(c["rarity"]) < 2, "전리품에 유닛이나 에픽이 나옴: %s" % str(c))
		_expect(not pick.pick_reward(9), "없는 선택지를 고를 수 있음")
		_expect(pick.pick_reward(0) and pick.roster.size() == n, "전리품을 고르지 못하거나 유닛이 늘어남")
		_expect(not pick.pick_reward(1), "전리품을 두 번 고를 수 있음")
	_expect(respawns == 0, "퍼즐식인데 판 중에 부활함(%d번)" % respawns)
	return "40판: " + ", ".join(kinds.keys())



func _check_cards_items() -> String:
	var Gear := preload("res://src/logic/gear.gd")
	var Battle := preload("res://src/logic/battle.gd")
	var Cards := preload("res://src/logic/cards.gd")
	var Rng := preload("res://src/logic/rng.gd")
	var run := _rn(77)
	var n0 := run.roster.size()
	var pd: Dictionary = Data.balance()["packs"]
	_expect(run.pending_packs == ["start"], "시작 공통팩이 하나가 아님: %s" % str(run.pending_packs))
	var first := run.open_pending()
	var kinds0: Array = []
	for c: Dictionary in first["cards"]:
		kinds0.append(str(c["kind"]))
	_expect(first["cards"].size() == (pd["start"]["cards"] as Array).size(), "시작 공통팩 장 수가 틀림: %d" % first["cards"].size())
	_expect(kinds0.count("unit") == 3 and kinds0.has("install") and kinds0.has("item"), "시작 공통팩이 유닛 3·설치물·소모품을 한 번에 주지 않음: %s" % str(kinds0))
	for c: Dictionary in first["cards"]:
		if c["kind"] == "unit":
			_expect(int(c["rarity"]) == 0 and ["goblin", "skeleton", "devil"].has(c["id"]), "시작 공통팩 유닛이 1시리즈 하급이 아님: %s" % c["id"])
	_expect(run.roster.size() == n0 + 3, "시작 공통팩 유닛이 대기석에 안 들어감")
	# 시리즈: 맵마다 나오는 기물이 다르다(2맵 = 고블린·박쥐·양)
	run.floor_no = 11
	_expect(run.counter_series() == [1, 0], "2맵 카운터 시리즈가 틀림: %s" % str(run.counter_series()))
	var rs := Rng.new(3)
	for k in 200:
		var c := Cards.pack_card(rs, 0, [], [], Cards.series(1), "unit")
		_expect(["goblin", "bat", "sheep"].has(str(Data.balance()["units"][c["id"]]["line"])), "2시리즈에 다른 계통 %s" % c["id"])
	run.floor_no = 1
	# 하우스 팩: 3장, 첫 장 기물. 천장과 황금 칩은 팩 마지막 장을 에픽으로
	run.gold = 999
	var hp := run.buy_pack()
	_expect(hp["cards"].size() == int(pd["house"]["cards"]) and hp["cards"][0]["kind"] == "unit", "하우스 팩 구성이 틀림: %s" % str(hp["cards"]))
	_expect(not run.can_buy_pack(3), "카운터에 없는 시리즈를 살 수 있음")
	run.pity = int(pd["pity"]) - 1
	run.packs_bought = 0
	hp = run.buy_pack()
	var has_ep := false
	for c: Dictionary in hp["cards"]:
		has_ep = has_ep or int(c["rarity"]) == 2
	_expect(has_ep and run.pity < int(pd["pity"]), "천장에서 에픽이 안 나옴")
	run.packs_bought = 0
	run.golden_chip = true
	hp = run.buy_pack()
	has_ep = false
	for c: Dictionary in hp["cards"]:
		has_ep = has_ep or int(c["rarity"]) == 2
	_expect(has_ep and not run.golden_chip, "황금 칩이 에픽을 확정하지 않음")
	run.buy_pack()
	_expect(not run.can_buy_pack() and run.buy_pack().is_empty(), "층당 팩 한도를 넘어 삼")
	# 중복 카드 단련: 이미 가진 에픽은 단련 +1
	var tr := _rn(81)
	tr.roster.append(Run._unit("epic_chip", 1, -1, 0))
	var n1 := tr.roster.size()
	var tg := tr.gain_card(Cards.card("unit", "epic_chip", 2, 1))
	_expect(tg["temper"] == "epic_chip" and tr.roster.size() == n1 and int(tr.roster[-1].get("lv", 0)) == 1, "겹친 에픽이 단련으로 안 바뀜: %s" % str(tg))
	for k in 10:
		tr.gain_card(Cards.card("unit", "epic_chip", 2, 1))
	_expect(int(tr.roster[-1]["lv"]) == Run.temper_max(), "단련이 한도를 넘음")
	var b0 := Battle.new(1, [{"type": "goblin", "x": 1.5, "y": 1.5, "pip": 1}], [{"type": "goblin", "x": 8.5, "y": 1.5}])
	var b2 := Battle.new(1, [{"type": "goblin", "x": 1.5, "y": 1.5, "pip": 1, "lv": 2}], [{"type": "goblin", "x": 8.5, "y": 1.5}])
	_expect(b2.units[0].max_hp > b0.units[0].max_hp and b2.units[0].atk > b0.units[0].atk, "단련이 전투 스탯을 안 올림")
	# 공격력 등급: 1~6, 왕만 7
	for k: String in Data.balance()["units"]:
		var gd := Data.grade(k)
		var king: bool = Data.balance()["demons"]["types"].has(k) and str(Data.balance()["demons"]["types"][k]["rank"]) == "king"
		var bd: Dictionary = Data.balance()["units"][k]
		var big: bool = bd.get("boss", false) or bd.get("mid", false)  # 보스도 왕과 같은 한도
		_expect(gd <= (7 if king or big else 6), "%s 공격 등급 %d가 한도를 넘음" % [k, gd])
		if king:
			_expect(gd == 7, "왕 %s가 공격 7이 아님" % k)
	var ep := -1
	for i in run.roster.size():
		if Run.is_epic(run.roster[i]["type"]):
			ep = i
	if ep >= 0:
		_expect(run.contract_cost(ep) == int(Data.balance()["epics"]["contractCost"]) and not run.can_melt(ep), "에픽 혼 계약 값이나 녹이기 금지가 틀림")
	# 카드 통계: 상점 팩 2000장, 전리품 300번
	var kinds := {}
	var epics := 0
	var roll := Rng.new(5)
	for k in 2000:
		var c := Cards.pack_card(roll, Cards._rarity(roll, Data.balance()["packs"]["rarity"]), [], [], Cards.series(k % 5))
		kinds[c["kind"]] = int(kinds.get(c["kind"], 0)) + 1
		_expect(Cards.kind_of(c["id"]) != "", "모르는 카드 키 %s" % c["id"])
		if int(c["rarity"]) == 2:
			epics += 1
	for k in 300:
		for c: Dictionary in Cards.loot(roll, 3, [], ["tower"]):
			_expect(c["kind"] != "unit" and c["id"] != "tower", "전리품에 유닛이나 금지 카드가 나옴")
	# 둘 곳이 없으면 정수
	var full := _rn(78)
	for k in int(Gear.data()["carry"]):
		full.items.append("smoke")
	var e0 := full.essence
	var got := full.gain_card(Cards.card("item", "plus", 0))
	_expect(int(got["essence"]) >= 1 and full.essence == e0 + int(got["essence"]) and full.items.size() == int(Gear.data()["carry"]), "소모품 칸이 찼는데 정수로 안 바뀜")
	full.perks.append("twin")
	_expect(int(full.gain_card(Cards.card("perk", "twin", 1))["essence"]) == int(Data.balance()["packs"]["perkDupEssence"]), "겹친 퍽이 정수로 안 바뀜")
	# 장비 가방: 붙이기·합치기·녹이면 돌려받기
	var g := _rn(79)
	g.gear_bag.append("m6")
	g.gear_bag.append("m2")
	_expect(g.attach_gear(0, 0) == ["m6"] and g.attach_gear(0, 0) == ["c26"], "재료 둘이 완성 장비로 안 합쳐짐")
	g.roster.append(Run._unit("goblin", 3, -1, 0))
	g.roster[0]["c"] = -1
	g.roster[0]["r"] = 1
	_expect(g.melt(0) and g.gear_bag == ["c26"], "녹인 유닛의 장비가 가방으로 안 돌아옴: %s" % str(g.gear_bag))
	# 변이 승급: 처치 8 이상 고블린이면 선택지에 피맛 홉고블린, 홉고블린+아크데블 = 데블고블린
	var m := _rn(80)
	m.roster = [Run._unit("goblin", 2, 0, 0), Run._unit("goblin", 2, 0, 1), Run._unit("hobgoblin", 1, 1, 0), Run._unit("archdevil", 4, 1, 1)]
	_expect(m.merge_options(0, 1) == ["hobgoblin"], "조건 없이 변이가 뜸")
	m.roster[0]["kills"] = 9
	_expect(m.merge_options(0, 1) == ["hobgoblin", "goblin_blood"], "처치 8 넘은 고블린에 변이 선택지가 없음: %s" % str(m.merge_options(0, 1)))
	_expect(m.merge(0, 1, 0, "goblin_blood") and m.roster[0]["type"] == "goblin_blood", "변이를 골랐는데 일반이 나옴")
	var hi := -1
	var ai := -1
	for i in m.roster.size():
		if m.roster[i]["type"] == "hobgoblin":
			hi = i
		if m.roster[i]["type"] == "archdevil":
			ai = i
	_expect(Run.merge_result("hobgoblin", "archdevil") == "devilgoblin" and m.merge(hi, ai, 1) and m.roster.any(func(u: Dictionary) -> bool: return u["type"] == "devilgoblin"), "홉고블린+아크데블이 데블고블린이 안 됨")
	_expect(Run.merge_result("goblin_blood", "hobgoblin") == "ogre" and Run.merge_result("devilgoblin", "hobgoblin") == "" and Run.merge_result("devilgoblin", "devilgoblin") == "" and Run.merge_result("skeleton_grave", "skeleton_grave") == "deathknight", "변이 → 상급 승급 길이 틀림")
	_expect(Run.merge_result("epic_chip", "epic_chip") == "", "에픽이 승급됨")
	# 요트 아이템
	var y := _rn(81)
	y.start_battle()
	while y.phase == "battle":
		y.tick()
	y.to_yacht()
	y.items.append("plus")
	y.items.append("hand")
	y.items.append("mirror")
	var r0: int = y.yacht.rolls_left
	_expect(not y.use_yacht_item(1, 0, 6), "굴리기 전에 손 아이템이 써짐")
	_expect(y.use_yacht_item(0) and y.yacht.rolls_left == r0 + 1, "더한 패가 굴림을 안 늘림")
	y.yacht_roll()
	_expect(y.use_yacht_item(0, 2, 6) and y.yacht.dice[2] == 6 and y.items == ["mirror"], "마술사의 손이 눈을 안 바꿈")
	y.yacht.dice = [2, 2, 2, 5, 1]
	y.yacht.twoface = 3
	_expect(y.yacht.kind() == "fullhouse", "두 얼굴 주사위 풀하우스가 안 됨: %s" % y.yacht.kind())
	# 전투 소모품·서커스 설치물
	var allies := [{"type": "skeleton", "x": 1.5, "y": 2.5, "pip": 1}]
	var bt := Battle.new(9, allies, [{"type": "goblin", "x": 9.5, "y": 2.5}], [{"type": "drum", "c": 1, "r": 2}, {"type": "tar", "c": 5, "r": 2}])
	_expect(not Data.balance()["installs"]["types"].has("wall") and not Data.balance()["installs"]["types"].has("bars"), "고를 이유 없는 벽 설치물이 남아 있음")
	_expect(bt._aura(bt.units[0], "haste") > 0.0, "전투 북 오라가 옆 아군에게 안 걸림")
	bt.use_items(["holy", "smoke"])
	_expect(bt.holy_left == 1 and bt.units[0].stealth > 0.0, "성수병·연막탄이 안 먹음")
	var kinds_txt := []
	for k in kinds:
		kinds_txt.append("%s %d" % [k, kinds[k]])
	return "팩 2000장: %s, 에픽 %d" % [", ".join(kinds_txt), epics]


func _check_meta_setup() -> String:
	var Cards := preload("res://src/logic/cards.gd")
	var base := _rn(91)
	var setup := {"perks": ["prepaid", "regular", "ace", "credit", "reserved", "heirloom"], "bans": ["ogre"], "pins": ["spikes"],
		"locked": ["bat", "vamp", "roulette", "cage", "hand"], "gilded": ["goblin"]}
	var run := _rn(91, setup)
	_expect(run.gold == base.gold + 4, "선불 칩: 시작 골드 +4가 아님")
	_expect(run.roster.size() == base.roster.size() + 2, "단골 손님: 하급 2마리를 더 받지 않음")
	_expect(run.items.size() == 1 and not run.is_battle_item(run.items[0]), "숨긴 에이스: 요트 아이템 1개가 없음 %s" % str(run.items))
	_expect(run.deploy_slots() == base.deploy_slots() + 1, "예약석: 출전 칸 +1이 아님")
	var free := -1
	for i in run.roster.size():
		if not run.roster[i]["soul"]:
			free = i
	_expect(free >= 0 and run.contract_cost(free) == 0, "외상 계약: 첫 혼 계약이 무료가 아님")
	run.gold = 99
	run.contract(free)
	var other := -1
	for i in run.roster.size():
		if not run.roster[i]["soul"]:
			other = i
	_expect(other < 0 or run.contract_cost(other) > 0, "외상 계약이 두 번 무료")
	for k: String in ["ogre", "batimp", "vampbat", "epic_roulette", "banner", "hand"]:
		_expect(run.bans.has(k), "금지·잠금 카드 %s가 런 금지 목록에 없음" % k)
	_expect(run.meta_pins.has("spikes"), "고정 카드가 런에 안 넘어감")
	_expect(Cards.gilded.has("goblin"), "금박 카드가 뽑기 무게에 안 넘어감")
	for i in 200:
		var c: Dictionary = Cards.pack_card(preload("res://src/logic/rng.gd").new(500 + i), 0, [], run.bans, {}, "unit")
		_expect(c["id"] != "batimp", "마도서에 없는 박쥐 악마가 팩에 나옴")
	var Rng := preload("res://src/logic/rng.gd")
	for i in 300:
		var c: Dictionary = Cards.loot(Rng.new(1000 + i), 3, [], run.bans)[0]
		_expect(not run.bans.has(str(c["id"])), "금지 카드가 전리품에 나옴: %s" % c["id"])
	# 상속된 납 주사위: 첫 요트 첫 굴림 뒤 주사위 하나가 고정돼 있다
	run.phase = "won"
	run.to_yacht()
	run.yacht.rolls_left = 3
	run.yacht_roll()
	_expect(run.yacht.held.has(true) and not run.heirloom, "상속된 납 주사위: 첫 굴림 뒤 고정된 주사위가 없음")
	# 정산서 기록
	var r2 := _rn(92)
	var res := r2.meta_result()
	_expect(res.has("floors") and res.has("clean_streak") and res["run_end"] == "quit", "정산서 기록 형식이 틀림")
	# 저장·불러오기에 퍽 상태가 남는다
	var back = Run.from_save(run.to_save())
	_expect(back.bonus_slots == 1 and back.free_contracts == 0, "저장본에 시작 퍽 상태가 안 남음")
	_rn(1)  # 금박 무게를 비운다
	_expect(Cards.gilded.is_empty(), "설정 없는 런이 금박 무게를 비우지 않음")
	return "퍽 6종, 잠금 %d장" % run.bans.size()


## 플레이어 유닛(적·보스·소환물·72악마 제외, 계통 있음).
func _player_units() -> Array:
	var out: Array = []
	var u: Dictionary = Data.balance()["units"]
	for k: String in u:
		var d: Dictionary = u[k]
		if not d.has("line") or d.get("minion", false) or d.get("boss", false) or d.get("enemy", false) or d.get("mid", false) or int(d["tier"]) >= 3:
			continue
		out.append(k)
	return out


## 진화 트리 검수(2026-12-21): 꼬인 곳이 다시 생기면 실패한다.
func _check_tree() -> String:
	var u: Dictionary = Data.balance()["units"]
	var mu: Dictionary = Data.balance()["mutations"]
	var n := 0
	for k: String in _player_units():
		var d: Dictionary = u[k]
		if d.has("next"):
			n += 1
			var nx := str(d["next"])
			_expect(u.has(nx), "%s의 승급 결과 %s가 없음" % [k, nx])
			if not u.has(nx):
				continue
			_expect(int(u[nx]["tier"]) == int(d["tier"]) + 1, "%s(%d) → %s(%d): 한 단계 위가 아님" % [k, d["tier"], nx, u[nx]["tier"]])
			_expect(str(u[nx].get("line", "")) == str(d["line"]), "%s → %s: 계통이 바뀜" % [k, nx])
			if not d.get("mutation", false):
				for r: String in d.get("roles", []):
					_expect((u[nx].get("roles", []) as Array).has(r), "%s → %s: 역할군 %s를 잃음(승급하면 시너지가 깨짐)" % [k, nx, r])
		if d.get("hybrid", false):
			_expect(int(d["tier"]) == 2 and not d.has("next"), "혼혈 %s는 상급이고 더 승급하지 않아야 함" % k)
		if d.get("epic", false):
			_expect(not d.has("next"), "에픽 %s에 승급 길이 있음" % k)
	for m: String in mu:
		if not (mu[m] is Dictionary) or m == "upgrade":
			continue
		_expect(u.has(m), "변이·혼혈 %s가 유닛 표에 없음" % m)
		if mu[m].has("from"):
			_expect(u.has(str(mu[m]["from"])) and int(u[m]["tier"]) == int(u[str(mu[m]["from"])]["tier"]) + 1, "변이 %s: 재료 다음 단계가 아님" % m)
		if mu[m].has("recipe"):
			var rc: Array = mu[m]["recipe"]
			_expect(u[m].get("hybrid", false) and str(u[rc[0]].get("line")) != str(u[rc[1]].get("line")) and int(u[rc[0]]["tier"]) + 1 == int(u[m]["tier"]),
				"혼혈 %s: 서로 다른 계통 같은 등급 2체 → 한 단계 위가 아님" % m)
			_expect(Run.merge_result(str(rc[0]), str(rc[1])) == m, "혼혈 %s 조합식이 승급 판정에서 안 나옴" % m)
	for m: String in mu.get("upgrade", {}):
		var to := str(mu["upgrade"][m])
		_expect(u.has(m) and u.has(to) and str(u[to].get("line")) == str(u[m].get("line")) and int(u[to]["tier"]) == int(u[m]["tier"]) + 1, "변이 승급 %s → %s가 같은 계통 한 단계 위가 아님" % [m, to])
	# 72악마: 재료가 있고, 혈통은 재료 계통 중 하나
	var dm: Dictionary = Data.balance()["demons"]["types"]
	for id: String in dm:
		var mats: Array = dm[id]["mats"]
		var lines: Array = []
		for m: String in mats:
			if m.begins_with("*"):
				continue
			_expect(u.has(m), "72악마 %s 재료 %s가 없음" % [id, m])
			if u.has(m):
				lines.append(str(u[m].get("line", "")))
		if not lines.is_empty():
			_expect(lines.has(str(u[id].get("line", ""))), "72악마 %s 혈통 %s가 재료 계통 %s 밖" % [id, u[id].get("line"), str(lines)])
	# 시리즈 에픽은 그 시리즈 계통
	for ser: Dictionary in Data.balance()["packs"]["series"]:
		var sl: Array = ser.get("lines", [])
		if sl.is_empty():
			continue
		for e: String in ser.get("epics", []):
			_expect(sl.has(str(u[e].get("line", ""))), "시리즈 %s에 계통 밖 에픽 %s" % [ser["id"], e])
	# 마도서 72악마 카드 열쇠 = balance 에픽 열쇠
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards.json"))
	var keys: Dictionary = Data.balance()["epics"]["keys"]
	for k: String in cards:
		if cards[k].has("key"):
			var id := Run.meta_key(k)
			_expect(keys.has(id), "에픽 카드 %s의 런 키 %s에 열쇠 표가 없음" % [k, id])
	return "승급 길 %d개" % n


func _check_unlocks() -> String:
	var MetaSave := preload("res://src/meta/meta_save.gd")
	var Cards := preload("res://src/logic/cards.gd")
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards.json"))
	var ul: Dictionary = MetaSave.unlocks()
	var base: Array = ul["base"]["cards"]
	var gated := {}
	for e: Dictionary in ul["unlocks"]:
		for k: String in e["cards"]:
			_expect(cards.has(k), "해금 표 카드 %s가 마도서에 없음" % k)
			_expect(not base.has(k), "%s가 기본이면서 해금 대상" % k)
			_expect(not gated.has(k), "%s가 해금 항목 두 곳에 있음" % k)
			gated[k] = true
		_expect(MetaSave.unlock_text(e) != "", "해금 %s 조건 문구가 비었음" % e["id"])
	# 플레이어 유닛과 72악마는 전부 마도서 카드가 있고, 기본이거나 해금 대상이다(어디서도 못 얻는 유닛 없음)
	var binder_of := {}
	for k: String in cards:
		binder_of[Run.meta_key(k)] = k
	for t: String in _player_units() + Run.demon_types():
		_expect(binder_of.has(t), "유닛 %s에 마도서 카드가 없음" % t)
		if binder_of.has(t):
			var bk: String = binder_of[t]
			_expect(base.has(bk) or gated.has(bk) or int(cards[bk]["r"]) == 3, "유닛 %s(%s)가 기본도 해금도 봉투 에픽도 아님" % [t, bk])
	# 기본 세트는 닫혀 있다: 기본 유닛의 승급 결과·기본 72악마의 재료가 모두 기본
	var base_ids: Array = base.map(func(k: String) -> String: return Run.meta_key(k))
	for t: String in base_ids:
		var d: Dictionary = Data.balance()["units"][t]
		if d.has("next"):
			_expect(base_ids.has(str(d["next"])), "기본 %s의 승급 결과 %s가 잠겨 있음" % [t, d["next"]])
		if Data.balance()["demons"]["types"].has(t):
			for m: String in Data.balance()["demons"]["types"][t]["mats"]:
				_expect(m.begins_with("*") or base_ids.has(m), "기본 72악마 %s의 재료 %s가 잠겨 있음" % [t, m])
	# 처음 시작한 사람(기본 카드만): 잠긴 유닛이 시작 팩·하우스 팩·요트·72악마 교환으로 새지 않는다
	var locked: Array = []
	for k: String in cards:
		if gated.has(k) or int(cards[k]["r"]) == 3:
			locked.append(k)
	var leaks := 0
	var seen := 0
	for s in 40:
		var run := Run.new(700 + s, {"locked": locked})
		for f in [1, 12, 25, 33, 45]:
			run.floor_no = f
			for i in 3:
				for c: Dictionary in run.open_pack("house")["cards"]:
					if str(c.get("kind", "")) == "unit":
						seen += 1
						if run.bans.has(str(c["id"])):
							leaks += 1
		for u: Dictionary in run.roster:
			if run.bans.has(str(u["type"])):
				leaks += 1
		for tier in 3:
			for t: String in run.unlocked_types(tier):
				if run.bans.has(t):
					leaks += 1
		for id: String in Run.demon_types():
			var st := run.demon_state(id)
			if run.bans.has(id):
				_expect(st["sealed"] and not st["ready"], "잠긴 72악마 %s를 교환할 수 있음" % id)
	_expect(leaks == 0, "잠긴 유닛이 %d번 샘" % leaks)
	# 실루엣: 마도서에 없는 유닛·72악마는 "못 써 본 것", 금지한 기본 유닛은 아님, 이번 런에서 만들면 정체가 드러난다
	var sr := Run.new(77, {"locked": locked, "bans": ["goblin"]})
	_expect(sr.unseen("devilgoblin") and sr.unseen("amon") and sr.unseen("batimp"), "잠긴 유닛·72악마가 실루엣이 아님")
	_expect(not sr.unseen("goblin") and not sr.unseen("buer") and not sr.unseen("hobgoblin"), "가진(금지 포함) 유닛이 실루엣으로 나옴")
	sr._note_made("devilgoblin")
	_expect(not sr.unseen("devilgoblin"), "이번 런에서 만든 유닛이 여전히 실루엣")
	_expect(seen > 100, "시험 팩에서 유닛 카드가 너무 적음(%d)" % seen)
	return "해금 항목 %d개, 기본 카드 %d장, 시험 유닛 카드 %d장 누수 0" % [(ul["unlocks"] as Array).size(), base.size(), seen]

func _check_meter() -> String:
	var tr := int(Data.balance()["battle"]["tickRate"])
	# 소환사(무덤 스켈레톤)·힐러(엠버램)·앞줄이 섞인 판을 끝까지 돌린다
	var b := Battle.new(41, [_u("skeleton_grave", 2.0, 2.0, 5, 1), _u("emberlamb", 1.5, 4.0, 5, 1), _u("ogre", 3.5, 3.0, 5, 1)], [_u("hobgoblin", 8.0, 2.0, 5), _u("hobgoblin", 8.0, 4.0, 5), _u("archdevil", 10.0, 3.0, 5)])
	var guard := 0
	while b.result == "" and guard < tr * 200:
		b.step()
		guard += 1
	var sheet := b.ally_sheet()
	var want := {"dealt": 0, "taken": 0, "healed": 0, "kills": 0}
	var minions := 0
	for u in b.units:
		if u.team != 0 or u.hazard or (u.minion and u.owner < 0):
			continue
		minions += 1 if u.minion else 0
		_expect(not u.minion or not b.units[u.owner].minion, "잡몹을 부른 유닛이 또 잡몹임")
		for k: String in want:
			want[k] = int(want[k]) + int(u.get(k))
	var got := {"dealt": 0, "taken": 0, "healed": 0, "kills": 0}
	for row in sheet:
		_expect(not b.units[int(row["id"])].minion, "딜 순위에 잡몹이 따로 줄을 차지함")
		for k: String in got:
			got[k] = int(got[k]) + int(row[k])
	_expect(got == want, "딜 순위 합계가 유닛 합과 다름(%s / %s)" % [got, want])
	_expect(sheet.size() == 3, "딜 순위 줄 수가 출전 유닛 수와 다름(%d)" % sheet.size())
	_expect(minions > 0, "소환사가 잡몹을 부르지 않아 합치기를 못 봄")
	_expect(int(got["healed"]) > 0, "힐러 회복이 기록되지 않음")
	_expect(b.timeline.size() == b.tick / tr, "1초 기록 수가 전투 시간과 다름(%d, %d틱)" % [b.timeline.size(), b.tick])
	var last: Dictionary = b.timeline[-1] if not b.timeline.is_empty() else {}
	for row in sheet:
		var s: Array = last.get(int(row["id"]), [0, 0, 0])
		_expect(int(s[0]) <= int(row["dealt"]), "누적 기록이 마지막 값보다 큼")
	var rows := MeterRows.ranked(b, "dealt")
	_expect(int(rows[0]["dealt"]) >= int(rows[-1]["dealt"]), "딜 순위가 큰 순서가 아님")
	return "%d초, 잡몹 %d, 준 피해 %d, 회복 %d" % [b.timeline.size(), minions, int(got["dealt"]), int(got["healed"])]


func _check_power() -> String:
	var used := {}
	for type: String in Data.balance()["units"]:
		for r in Data.balance()["units"][type].get("roles", []):
			used[str(r)] = true
	for r: String in used:
		_expect(Tok.ROLE_ICON.has(r), "역할 문장 그림이 없음: " + r)
	for line: Array in [["goblin", "hobgoblin", "ogre"], ["skeleton", "boneknight", "deathknight"], ["devil", "archdevil", "balrog"]]:
		var a := Power.of_type(line[0])
		var b := Power.of_type(line[1])
		var c := Power.of_type(line[2])
		_expect(a > 0 and a < b and b < c, "승급할수록 위력이 오르지 않음: %s %d·%d·%d" % [line[0], a, b, c])
	_expect(Power.of_type("goblin", 2) > Power.of_type("goblin"), "단련해도 위력이 그대로")
	_expect(Power.of_type("goblin", 0, false) > Power.of_type("goblin"), "필멸 계약 공격 보너스가 위력에 안 들어감")
	var b := Battle.new(5, [_u("ogre", 2.0, 3.0, 5, 1)], [_u("e_thug", 9.0, 3.0, 5)])
	var live := Power.of_unit(b.units[0])
	_expect(absi(live - Power.of_type("ogre")) <= maxi(3, Power.of_type("ogre") / 20), "전장 위력과 카드 위력이 너무 다름(%d, %d)" % [live, Power.of_type("ogre")])
	return "역할 %d종, 고블린 %d → 오우거 %d" % [used.size(), Power.of_type("goblin"), Power.of_type("ogre")]


func _check_overhaul() -> String:
	var tr := int(Data.balance()["battle"]["tickRate"])
	# 필살기 기세: 0에서 시작해 차오르고, 판당 한 번
	var b1 := Battle.new(31, [_u("hobgoblin", 3.0, 3.0, 5, 1)], [_u("ogre", 6.0, 3.0, 5)])
	b1.units[1].ult_left = 0
	_sturdy(b1)
	b1.units[1].max_hp = 999999
	b1.units[1].hp = 999999
	_expect(b1.units[0].mana == 0.0 and b1.units[0].mana_ratio() == 0.0, "기세가 0에서 시작하지 않음")
	var ults := 0
	for i in tr * 40:
		b1.step()
		for e in b1.events:
			if e["type"] == "ult" and e["id"] == 0:
				ults += 1
	_expect(ults == 1 and b1.units[0].mana_ratio() < 0.0, "홉고블린 필살기가 판당 한 번이 아님(%d번)" % ults)
	var g := Battle.new(1, [_u("goblin", 3.0, 3.0, 5, 1)], [_u("goblin", 6.0, 3.0, 5)])
	_expect(g.units[0].mana_ratio() < 0.0, "하급에게 필살기 기세가 있음")
	# 방패 경비: 정면 물리 피해만 줄어든다
	var b2 := Battle.new(32, [_u("goblin", 2.0, 3.0, 5, 1), _u("goblin", 10.0, 3.0, 5, 1)], [_u("e_guard", 6.0, 3.0, 5)])
	var front := b2._deal(b2.units[0], b2.units[2], 100.0, false)
	b2.units[2].hp = b2.units[2].max_hp
	var back := b2._deal(b2.units[1], b2.units[2], 100.0, false)
	_expect(front > 0 and float(front) < float(back) * 0.75, "방패 경비 정면 피해가 줄지 않음(%d, %d)" % [front, back])
	# 저격 수금원: 가장 약한 적을 노린다
	var b3 := Battle.new(33, [_u("ogre", 4.0, 3.0, 5, 1), _u("goblin", 1.0, 0.5, 5, 1)], [_u("e_sniper", 12.0, 3.0, 5)])
	b3.units[1].hp = 5
	_expect(b3._pick_target(b3.units[2]) == b3.units[1], "저격 수금원이 가장 약한 적을 노리지 않음")
	# 칩 폭탄수: 붙으면 스스로 터진다
	var b4 := Battle.new(34, [_u("ogre", 4.0, 3.0, 5, 1)], [_u("e_bomber", 5.2, 3.0, 5), _u("goblin", 12.0, 0.5, 5)])
	_sturdy(b4)
	var fused := false
	for i in tr * 6:
		b4.step()
		for e in b4.events:
			fused = fused or e["type"] == "fuse"
	_expect(fused and not b4.units[1].alive, "칩 폭탄수가 붙어도 터지지 않음")
	# 편성과 중간 보스
	_expect(Battle.encounter_of(Rng.mix(1, 1), 1) == ["brawl"], "1층 편성이 빚쟁이 패거리가 아님")
	var per := int(Data.balance()["run"]["floorsPerMap"])
	_expect(Battle.mid_of_floor(per / 2) != "" and Battle.mid_of_floor(1) == "" and Battle.mid_of_floor(per) == "", "중간 보스 층이 맵 가운데가 아님")
	var enemies := Battle.roll_enemies(Rng.mix(5, per / 2), per / 2)
	var b5 := Battle.new(35, [_u("ogre", 2.0, 3.0, 5, 1)], enemies, [], 0, per / 2)
	_expect(b5.mid_no > 0 and b5.boss_id >= 0 and b5.units[b5.boss_id].mid, "중간 보스가 서지 않음")
	_expect(b5.time_limit_ticks() == int(Data.balance()["bosses"]["mid"]["timeSec"]) * tr, "중간 보스 층 시간이 틀림")
	var warned := false
	_sturdy(b5)
	for i in tr * 12:
		b5.step()
		for e in b5.events:
			warned = warned or (e["type"] == "warn" and e["kind"] in ["slam", "sweep", "summon"])
	_expect(warned, "중간 보스가 예고 패턴을 쓰지 않음")
	# 유물: 거인의 허리띠는 맨 앞 아군 체력 2배
	var plain := Battle.new(36, [_u("ogre", 3.0, 3.0, 5, 1)], [_u("goblin", 10.0, 3.0)])
	var belt := Battle.new(36, [_u("ogre", 3.0, 3.0, 5, 1)], [_u("goblin", 10.0, 3.0)], [], 0, 1, [], {"relics": ["belt"]})
	_expect(belt.units[0].max_hp == plain.units[0].max_hp * 2, "거인의 허리띠가 체력을 2배로 안 함")
	for id: String in Data.balance()["relics"]["pool"]:
		_expect(Data.balance()["relics"]["types"].has(id), "유물 %s 수치가 없음" % id)
	# 시작 공통팩: 유닛 3체가 계약 상태로 바로 전장에
	var r := Run.new(37)
	r.open_pending()
	_expect(r.roster.size() == 3 and r.deployed_count() == 3 and r.roster.all(func(u) -> bool: return u["soul"]), "시작 공통팩 유닛이 계약 상태로 전장에 서지 않음")
	return "필살기 %d회, 정면 피해 %d/%d" % [ults, front, back]


## 레벨 시트(balance levelSheet): 50층 모두 강도가 양수, 쉬운 층은 쉬운 풀(그 층에 처음 열리는 편성만 예외),
## 진형대로 적이 적 배치 구역 안 서로 다른 칸에, 보스 몸은 시트 배율대로.
func _check_level_sheet() -> String:
	var ls: Dictionary = Data.balance()["levelSheet"]
	var per := int(Data.balance()["run"]["floorsPerMap"])
	var list: Dictionary = Data.balance()["encounters"]["list"]
	_expect(ls["floors"].size() == per and ls["maps"].size() == 5, "레벨 시트 층·막 수가 맞지 않음")
	for id: String in list:
		_expect(str(list[id].get("pool", "")) in ["easy", "hard"], "편성 %s의 풀이 easy/hard가 아님" % id)
		_expect(str(list[id].get("form", "")) in ["wall", "pincer", "battery", "rush", "flank"], "편성 %s의 진형이 없음" % id)
	var forms := {}
	for f in range(1, 51):
		var sh := Battle.sheet_of(f)
		_expect(float(sh["scale"]) > 0.0 and int(sh["count"]) >= 1, "%d층 시트 강도·적 수가 이상함" % f)
		for s in 3:
			var seed := Rng.mix(0x1e5e + s, f)
			var enc := Battle.encounter_of(seed, f)
			var in_map := (f - 1) % per + 1
			if str(sh["pool"]) == "easy":
				for id: String in enc:
					var fr: Array = list[id]["from"]
					var fresh := int(fr[0]) == (f - 1) / per and int(fr[1]) == in_map
					_expect(fresh or str(list[id]["pool"]) == "easy", "%d층(쉬운 층)에 어려운 편성 %s" % [f, id])
			var foes := Battle.roll_enemies(seed, f)
			var fd := Battle.field_of(f)
			var cells := {}
			for e: Dictionary in foes:
				if e.has("boss") or e.has("mid") or str(e["type"]) == "bell" or Data.balance()["hazards"].has(str(e["type"])):
					continue
				var c := Vector2i(int(floorf(float(e["x"]))), int(floorf(float(e["y"]))))
				_expect(c.x >= fd.x - fd.z and c.x < fd.x and c.y >= 0 and c.y < fd.y, "%d층 적이 적 배치 구역 밖 %s" % [f, str(c)])
				_expect(not cells.has(c), "%d층 적 둘이 같은 칸 %s" % [f, str(c)])
				cells[c] = true
				_expect(absf(float(e["scale"]) - float(sh["scale"])) < 0.0001, "%d층 일반 적 강도가 시트와 다름" % f)
			for e: Dictionary in foes:
				if e.has("boss") or e.has("mid"):
					_expect(absf(float(e["scale"]) - float(sh["scale"]) * float(sh["bossMul"])) < 0.0001, "%d층 보스 강도가 시트 배율과 다름" % f)
			forms[Battle.formation_of(seed, f)] = true
	# 집게 진형: 적이 위·아래 끝 쪽으로 갈라진다(가운데 줄이 비어 있음)
	var roll := Rng.new(7)
	var cells2: Array[Vector2i] = []
	for c in range(8, 12):
		for r in 6:
			cells2.append(Vector2i(c, r))
	var kinds: Array[String] = ["e_thug", "e_thug", "e_croupier", "e_croupier"]
	var spots := Battle._form_cells(roll, "pincer", kinds, cells2, 12, 6, 4)
	var ys: Array = spots.map(func(v: Vector2i) -> int: return v.y)
	_expect(ys.min() <= 1 and ys.max() >= 4, "집게 진형이 위아래로 갈라지지 않음 %s" % str(ys))
	return "막 5 × 층 10, 진형 %s" % ", ".join(forms.keys().filter(func(k: String) -> bool: return k != ""))
