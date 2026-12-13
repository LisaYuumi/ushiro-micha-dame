extends SceneTree
## オンラインの「次へ」「スキップ」「発表へ」をホストに合わせるしくみの自動テスト。
## 本物の画面を2つ(ホストと参加者)同時に動かし、ホストが参加者に送るもの(状態とお知らせ)を、通信なしでそのまま参加者の画面へ渡す。
##   godot --headless -s res://tests/host_pace_test.gd   → 最後に "HOST PACE PASSED" / "FAIL: ..."
## 確かめること:
##  - 参加者の画面には「次へ」「スキップ」「発表へ」が出ず、右下に「ホストが進めるのを待っています…」が出る
##  - ホストが「次へ」を押すと、参加者の画面も同じ件へ進む(いたずらっ子のネタばらし・試合の終わりの演出)
##  - ホストが「スキップ」を押すと、参加者の画面も同時に終わる/記念写真へ
##  - ホストが押さないまま決まった時間がたつと、自動で次へ(テストでは時間を短くする。本番は GameConfig.HOST_NEXT_TIMEOUT = 60秒)
##  - 参加者がタップしても、自分の画面だけ先へ進まない

const MAIN := "res://scenes/main.tscn"
const SCENE := {"event": "prankster", "role": "normal", "rounds": 1, "players": 6, "mirage": ""}
## テストでの「ホストが押さないまま待つ秒数」
const TIMEOUT := 3.0
const HOST := 2
const GUEST := 3

var host: Node
var guest: Node
var gid := -1
var phase := 0
var t := 0.0
var send_t := 0.0
var fails := 0
var passed := {}
## 自動で進むのを待ち始めた時刻(ゲームの中の秒)
var clock := 0.0
var wait_from := -1.0
var pressed_step := -1
var press_t := 0.0
var skip_t := -1.0
## 試合の運びはランダムなので、いたずらっ子の書き換えが2件より少なかった回(「次へ」と「スキップ」を両方試せない)は
## 最初からやり直す(最大 MAX_TRIES 回)
const MAX_TRIES := 5
var tries := 1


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


## 書き換えが2件より少なかった: 画面を作り直して最初から
func _retry() -> void:
	tries += 1
	print("(いたずらっ子の書き換えが2件より少なかったので、やり直し %d 回目)" % tries)
	host.queue_free()
	guest.queue_free()
	passed.clear()
	gid = -1
	phase = 0
	t = 0.0
	send_t = 0.0
	wait_from = -1.0
	pressed_step = -1
	press_t = 0.0
	skip_t = -1.0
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
		guest._on_snapshot(snap)
	if not events.is_empty():
		guest._on_net_events(events)


func _tap() -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.pressed = true
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = Vector2(640, 360)
	return e


func _process(delta: float) -> bool:
	t += delta
	clock += delta
	var hs: GameState = host.state
	var gs: GameState = guest.state
	match phase:
		0:
			if t > 0.5:
				host.start_test(SCENE)
				host.mode = HOST
				host.host_next_timeout = TIMEOUT
				_ok("default", host.host_next_timeout == TIMEOUT and GameConfig.HOST_NEXT_TIMEOUT == 60.0,
						"ホストが押さないで待つ時間は game_config.gd の HOST_NEXT_TIMEOUT(60秒)")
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
			# 遊んでいる間: ホストがときどき言葉を送る(いたずらっ子に書き換えられるように)
			if hs.phase == GameState.Phase.WALKING or hs.phase == GameState.Phase.DROPPED:
				send_t += delta
				if send_t > 1.5:
					send_t = 0.0
					for a in hs.actors:
						if a.role == GameState.Role.SEATED and a.id != hs.local_player_id and hs.stamp_block_reason(hs.local_player_id, a.id) == "":
							host._stamp_target = a.id
							host._send_stamp(Stamps.DROPPED if randf() < 0.5 else Stamps.SAFE)
							break
			if hs.voting_open:
				phase = 2
				t = 0.0
			if t > 240.0:
				_fail("投票の画面まで進まなかった")
				return _end()
		2:
			# 投票: 参加者には「発表へ」が出ない。ホストが押さないと、押せるようになってから TIMEOUT 秒で発表へ
			if hs.voting_open:
				var gb: Button = guest.hud._skip_button
				if gb and gb.is_visible_in_tree():
					_fail("参加者の画面に「発表へ」が出ている")
				if hs.can_skip_vote() and not host._recap_running():
					if wait_from < 0.0:
						wait_from = clock
				else:
					wait_from = -1.0
			else:
				if wait_from >= 0.0:
					var waited := clock - wait_from
					_ok("vote_auto", waited >= TIMEOUT - 0.3 and waited <= TIMEOUT + 1.0,
							"投票: ホストが「発表へ」を押さないと %.1f 秒で自動で発表(%.1f 秒)" % [TIMEOUT, waited])
				wait_from = -1.0
				phase = 3
				t = 0.0
		3:
			# 発表のあとの「次へ」: 参加者には出ない(右下に待っている文字)。押さないと TIMEOUT 秒で次へ
			if hs.can_go_next():
				if wait_from < 0.0:
					wait_from = clock
				# (参加者の画面の発表の演出が終わってから)
				if gs.can_go_next() and t > 0.5 and not passed.has("next_ui"):
					var gb: Button = guest.hud._skip_button
					var gw: Control = guest.hud._next_wait
					var hb: Button = host.hud._skip_button
					_ok("next_ui", (gb == null or not gb.is_visible_in_tree()) and gw != null and gw.is_visible_in_tree()
							and hb != null and hb.is_visible_in_tree(),
							"発表のあと: ホストには「次へ」、参加者にはボタンがなく「ホストが進めるのを待っています…」")
			elif hs.prank_reveal_on:
				var waited := clock - wait_from
				_ok("next_auto", wait_from >= 0.0 and waited >= TIMEOUT - 0.3 and waited <= TIMEOUT + 1.0,
						"発表のあと: ホストが「次へ」を押さないと %.1f 秒で自動で次へ(%.1f 秒)" % [TIMEOUT, waited])
				wait_from = -1.0
				phase = 4
				t = 0.0
			elif hs.match_over or t > 60.0:
				if tries < MAX_TRIES:
					_retry()
					return false
				_fail("いたずらっ子のネタばらしにならなかった(書き換えが0件?)")
				return _end()
		4:
			# いたずらっ子のネタばらし
			var hr = host._prank_reveal
			var gr = guest._prank_reveal
			var h_on: bool = hr != null and is_instance_valid(hr) and hr.is_running()
			var g_on: bool = gr != null and is_instance_valid(gr) and gr.is_running()
			if h_on and g_on and t > 0.3:
				_ok("reveal_ui", hr.controller and not gr.controller and not gr._skip.visible and not gr._next.visible
						and gr._wait.visible and hr._skip.visible and not hr._wait.visible,
						"ネタばらし: ホストには「次へ」「スキップ」、参加者にはボタンがなく「ホストが進めるのを待っています…」")
				if gr._next.visible or gr._skip.visible:
					_fail("参加者の画面にネタばらしのボタンが出た")
				# 参加者がボタンの場所をタップしても進まない
				var before: int = gr.step()
				gr.advance()
				gr.skip()
				if gr.step() != before or not gr.is_running():
					_fail("参加者が自分の画面だけ進められた")
			if h_on and hr._items.size() < 2 and tries < MAX_TRIES:
				_retry()
				return false
			if h_on:
				var items: int = hr._items.size()
				if pressed_step < 0 and hr.waiting_next():
					# ホストが「次へ」を押す
					pressed_step = hr.step()
					press_t = clock
					hr.advance()
				elif pressed_step >= 0 and not passed.has("reveal_next") and g_on:
					if pressed_step + 1 < items:
						if gr.step() == hr.step() and hr.step() == pressed_step + 1:
							_ok("reveal_next", clock - press_t < 1.0, "ネタばらし: ホストが「次へ」を押したら、参加者の画面も同じ件へ進む(%.2f 秒)" % (clock - press_t))
						elif clock - press_t > 1.0:
							_fail("ネタばらし: ホストが「次へ」を押しても参加者の画面が進まない(ホスト %d / 参加者 %d)" % [hr.step(), gr.step()])
							passed["reveal_next"] = false
				elif passed.has("reveal_next") and not passed.has("reveal_auto") and hr.step() + 1 < items:
					# 次の件: ホストが押さないで待つ → 自動で次の件へ
					if hr.waiting_next():
						if wait_from < 0.0:
							wait_from = clock
							pressed_step = hr.step()
					elif wait_from >= 0.0 and hr.step() == pressed_step + 1:
						var waited := clock - wait_from
						_ok("reveal_auto", waited >= TIMEOUT - 0.3 and waited <= TIMEOUT + 1.0,
								"ネタばらし: ホストが「次へ」を押さないと %.1f 秒で自動で次の件へ(%.1f 秒)" % [TIMEOUT, waited])
						wait_from = -1.0
				elif skip_t < 0.0 and (passed.has("reveal_auto") or (passed.has("reveal_next") and hr.step() + 1 >= items)):
					# ホストが「スキップ」
					skip_t = clock
					hr.skip()
			if pressed_step >= 0 and pressed_step + 1 >= int(hr._items.size() if h_on else 0) and not passed.has("reveal_next") and not h_on:
				# (1件だけだった: 最後の「次へ」でホストが終えた → 参加者の画面も消える)
				if not g_on:
					_ok("reveal_next", true, "ネタばらし(1件): ホストが最後の「次へ」を押したら、参加者の画面も終わる")
			if skip_t >= 0.0 and not passed.has("reveal_skip"):
				if not g_on and not hs.prank_reveal_on:
					_ok("reveal_skip", clock - skip_t < 1.0, "ネタばらし: ホストが「スキップ」したら、参加者の画面も同時に終わる(%.2f 秒)" % (clock - skip_t))
				elif clock - skip_t > 1.5:
					_fail("ネタばらし: ホストが「スキップ」しても参加者の画面が終わらない")
					passed["reveal_skip"] = false
			# (1ラウンドの試合なので、ネタばらしが終わるとすぐ試合が終わる。スキップの確かめが終わってから次へ)
			# (1件だけの回は、ホストの最後の「次へ」で試合が終わる。参加者の画面が閉じるのを確かめてから)
			if hs.match_over and (skip_t < 0.0 or passed.has("reveal_skip")) and (not g_on or t > 90.0):
				if not passed.has("reveal_next"):
					_fail("ネタばらし: 「次へ」のテストまで進まなかった")
				phase = 5
				t = 0.0
				skip_t = -1.0
			elif t > 90.0:
				_fail("ネタばらしが終わらなかった")
				return _end()
		5:
			# 試合の終わりの演出(試合終了 → 表彰台 → 称号 → 記念写真)
			var ht = host._title_reveal
			var gt = guest._title_reveal
			if ht == null or gt == null or not is_instance_valid(ht) or not is_instance_valid(gt):
				if t > 10.0:
					_fail("試合の終わりの演出が両方の画面で始まらなかった")
					return _end()
				return false
			if not passed.has("end_ui"):
				_ok("end_ui", gt._host_wait != null and gt._host_wait.visible and gt._skip_button == null and ht._skip_button != null,
						"試合の終わり: ホストには「スキップ」、参加者にはボタンがなく「ホストが進めるのを待っています…」")
				# 参加者がタップしても進まない
				var p0: int = gt.pos()
				gt._unhandled_input(_tap())
				_ok("end_guest_tap", gt.pos() == p0, "試合の終わり: 参加者がタップしても、自分の画面だけ先へ進まない")
				# ホストがタップで次の場面へ
				ht._unhandled_input(_tap())
				press_t = clock
				pressed_step = ht.pos()
			elif not passed.has("end_next"):
				if gt.pos() >= pressed_step:
					_ok("end_next", clock - press_t < 1.0, "試合の終わり: ホストが次の場面へ進めたら、参加者の画面も進む(%.2f 秒)" % (clock - press_t))
				elif clock - press_t > 1.0:
					_fail("試合の終わり: ホストが進めても参加者の画面が進まない(ホスト %d / 参加者 %d)" % [ht.pos(), gt.pos()])
					passed["end_next"] = false
			elif skip_t < 0.0:
				# ホストの「スキップ」(本物のボタンと同じ)
				skip_t = clock
				ht.skip_pressed.emit()
			elif not passed.has("end_skip"):
				if gt.is_done():
					_ok("end_skip", clock - skip_t < 1.0, "試合の終わり: ホストが「スキップ」したら、参加者の画面も記念写真へ(%.2f 秒)" % (clock - skip_t))
					_ok("end_wait_off", not gt._host_wait.visible, "記念写真: 参加者の「ホストが進めるのを待っています…」は消える")
				elif clock - skip_t > 1.5:
					_fail("試合の終わり: ホストが「スキップ」しても参加者の画面が記念写真へ進まない")
					passed["end_skip"] = false
			else:
				return _end()
	return false


func _end() -> bool:
	for k in ["default", "vote_auto", "next_ui", "next_auto", "reveal_ui", "reveal_next", "reveal_skip", "end_ui", "end_next", "end_skip"]:
		if not passed.has(k):
			_fail("確かめられなかった: %s" % k)
	if fails == 0:
		print("HOST PACE PASSED")
	else:
		print("HOST PACE FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
