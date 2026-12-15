extends SceneTree
## オンラインの参加者の画面でも、試合のあとの称号発表が出るかの自動テスト。
## 本物の画面を2つ(ホストと参加者)同時に動かし、ホストが送るものを通信なしで参加者の画面へ渡す。
## 本当の通信と同じように、お知らせ(確実に届く)は すぐ、状態(snapshot)は SNAP_DELAY 秒おくれて届くようにする
## (前は、お知らせ「試合が終わった」が状態より先に着くと、参加者の画面は称号が空のまま発表を始め、称号発表を飛ばしていた)。
##   godot --headless -s res://tests/guest_titles_test.gd   → 最後に "GUEST TITLES PASSED" / "FAIL: ..."
## 確かめること:
##  - 参加者の画面にも、ホストと同じ称号が届く(だれに・どの称号・理由の文)
##  - 参加者の画面でも、称号を1人ずつ(スポットライトとカード)ホストと同じ順番で紹介する
##  - 称号が届くまでは「試合終了!」のまま。届く前に記念写真などへ進まない
##  - 参加者の記念写真の名札の称号は、ホストと同じ

const MAIN := "res://scenes/main.tscn"
const SCENE := {"event": "none", "role": "normal", "rounds": 1, "players": 6}
const SNAP_DELAY := 0.8
const HOST := 2
const GUEST := 3
const MAX_TRIES := 4

var host: Node
var guest: Node
var gid := -1
var phase := 0
var t := 0.0
var clock := 0.0
var fails := 0
var passed := {}
var tries := 1
## おくれて届く状態: [[届く時刻, snap]]
var snaps: Array = []
## 参加者の画面で見た場面の並びと、称号のカードを出した順
var g_scenes: Array = []
var g_cards: Array = []
var h_cards: Array = []


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = "ja"
	Engine.time_scale = 2.0
	_spawn()


func _spawn() -> void:
	host = load(MAIN).instantiate()
	root.add_child(host)
	guest = load(MAIN).instantiate()
	root.add_child(guest)


func _retry() -> void:
	tries += 1
	print("(称号が出なかった試合だったので、やり直し %d 回目)" % tries)
	host.queue_free()
	guest.queue_free()
	passed.clear()
	snaps.clear()
	g_scenes.clear()
	g_cards.clear()
	h_cards.clear()
	gid = -1
	phase = 0
	t = 0.0
	_spawn()


func _fail(msg: String) -> void:
	fails += 1
	if fails <= 30:
		print("FAIL: ", msg)


func _ok(key: String, cond: bool, msg: String) -> void:
	if cond:
		if not passed.has(key):
			passed[key] = true
			print("ok: ", msg)
	else:
		_fail(msg)


func _forward(_pid: int, events: Array, snap: Dictionary) -> void:
	if not snap.is_empty():
		snaps.append([clock + SNAP_DELAY, snap.duplicate(true)])
	if not events.is_empty():
		guest._on_net_events(events.duplicate(true))


func _deliver_snaps() -> void:
	while not snaps.is_empty() and float(snaps[0][0]) <= clock:
		var s: Dictionary = snaps.pop_front()[1]
		guest._on_snapshot(s)


## 今カードを出している称号(なければ "")
func _card(tr: TitleReveal) -> String:
	if tr.scene() == "award" and tr._card.visible:
		return Titles.title_text(tr._awards[tr._award_i]) + "|" + str(tr._awards[tr._award_i]["id"])
	return ""


func _process(delta: float) -> bool:
	t += delta
	clock += delta
	_deliver_snaps()
	var hs: GameState = host.state
	match phase:
		0:
			if t > 0.5:
				host.start_test(SCENE)
				host.mode = HOST
				host.host_next_timeout = 1.0
				for a in hs.actors:
					if a.id != hs.local_player_id and a.id != hs.oni_id and a.is_bot:
						gid = a.id
						break
				host._peer_actor[999] = gid
				host.sent_to_guest.connect(_forward)
				guest._on_lobby_info({"started": true, "your_id": gid})
				phase = 1
				t = 0.0
		1:
			# 試合が終わって、両方の画面で演出が始まるまで(ホストは押さない: 決まった時間で自動に進む)
			var ht = host._title_reveal
			var gt = guest._title_reveal
			if ht != null and is_instance_valid(ht) and gt != null and is_instance_valid(gt):
				if hs.titles.is_empty():
					if tries < MAX_TRIES:
						_retry()
						return false
					_fail("称号が1つも出ない試合しかなかった")
					return _end()
				phase = 2
				t = 0.0
			elif t > 200.0:
				_fail("試合の終わりの演出が両方の画面で始まらなかった")
				return _end()
		2:
			var ht: TitleReveal = host._title_reveal
			var gt: TitleReveal = guest._title_reveal
			if ht == null or gt == null or not is_instance_valid(ht) or not is_instance_valid(gt):
				_fail("演出の途中で画面が閉じた")
				return _end()
			if g_scenes.is_empty() or g_scenes[g_scenes.size() - 1] != gt.scene():
				g_scenes.append(gt.scene())
			var gc := _card(gt)
			if gc != "" and (g_cards.is_empty() or g_cards[g_cards.size() - 1] != gc):
				g_cards.append(gc)
			var hc := _card(ht)
			if hc != "" and (h_cards.is_empty() or h_cards[h_cards.size() - 1] != hc):
				h_cards.append(hc)
			# 称号が届くまでは「試合終了!」のまま
			if gt.get("awards_pending") == true and gt.scene() != "end":
				_fail("参加者の画面: 称号が届く前に「%s」へ進んだ" % gt.scene())
			if gt.is_done() and gt._flashed and gt._photo_ui != null and t > 3.0 and ht.is_done():
				_check_result(hs, ht, gt)
				return _end()
			if t > 120.0:
				_fail("参加者の画面が記念写真まで進まなかった(場面 %s)" % str(g_scenes))
				return _end()
	return false


func _check_result(hs: GameState, ht: TitleReveal, gt: TitleReveal) -> void:
	var gs: GameState = guest.state
	var want := []
	for a in hs.titles:
		want.append("%s|%s|%s" % [a["id"], a["title"], Titles.reason_text(a)])
	var got := []
	for a in gs.titles:
		got.append("%s|%s|%s" % [a["id"], a["title"], Titles.reason_text(a)])
	_ok("same_titles", want == got, "参加者にも、ホストと同じ称号(だれに・どの称号・理由の文)が届く(%s)" % str(got))
	_ok("award_scene", "award" in g_scenes and g_scenes[0] == "end",
			"参加者の画面でも、試合終了 → … → 称号発表 → 記念写真(%s)" % str(g_scenes))
	_ok("same_cards", g_cards == h_cards and g_cards.size() == hs.titles.size(),
			"参加者の画面でも、ホストと同じ順番で称号を1人ずつ紹介する(参加者 %s / ホスト %s)" % [str(g_cards), str(h_cards)])
	var gp: Array = gt.photo_titles()
	var hp: Array = ht.photo_titles()
	gp.sort()
	hp.sort()
	_ok("photo_titles", gp == hp and not gp.is_empty(), "参加者の記念写真の名札にも、ホストと同じ称号(%s)" % str(gp))
	var gi: Array = gt.introduced_titles()
	gi.sort()
	_ok("introduced", gi == gp, "参加者の画面: 記念写真の称号は、全部紹介したもの(紹介 %s / 名札 %s)" % [str(gi), str(gp)])


func _end() -> bool:
	for k in ["same_titles", "award_scene", "same_cards", "photo_titles", "introduced"]:
		if not passed.has(k):
			_fail("確かめられなかった: %s" % k)
	if fails == 0:
		print("GUEST TITLES PASSED")
	else:
		print("GUEST TITLES FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
