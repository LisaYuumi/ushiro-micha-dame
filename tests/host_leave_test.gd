extends SceneTree
## オンラインでホストが抜けるときの自動テスト(ホストの引きつぎはない。参加者が困らないようにするだけ)。
## 本物の画面を2つ(ホストと参加者)同時に動かす(host_pace_test と同じく、通信なしでホストの状態を参加者へ渡す)。
##   godot --headless -s res://tests/host_leave_test.gd   → 最後に "HOST LEAVE PASSED" / "FAIL: ..."
## 確かめること:
##  - ホストが試合中に ⚙「ロビーにもどる」→「あなたが抜けると、みんなの試合が終わります。抜けますか?」(「抜ける」「つづける」)
##  - 「つづける」で試合にもどる。「抜ける」でホストはロビーへ
##  - 参加者の画面: 「ホストが抜けたので、試合が終わりました」と「ロビーにもどる」。押さなくても10秒で自動でロビーへ
##  - 参加者が「ロビーにもどる」を押したら、すぐロビーへ
## CAP_OUT=フォルダ を付けると、2つのパネルのスクリーンショットを保存する(画面のあるときだけ)

const MAIN := "res://scenes/main.tscn"
const SCENE := {"role": "normal", "rounds": 2, "players": 6}
## main.gd の Mode(LOBBY, SOLO, HOST, GUEST)
const LOBBY := 0
const HOST := 2
const GUEST := 3

var host: Node
var guest: Node
var phase := 0
var t := 0.0
var fails := 0
var passed := {}
var cap := ""


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = "ja"
	Engine.time_scale = 2.0
	cap = OS.get_environment("CAP_OUT")
	host = load(MAIN).instantiate()
	root.add_child(host)
	guest = load(MAIN).instantiate()
	root.add_child(guest)


func _fail(msg: String) -> void:
	fails += 1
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


func _press_menu(n: Node) -> void:
	var ev := InputEventAction.new()
	ev.action = "back_to_lobby"
	ev.pressed = true
	n._unhandled_input(ev)


## パネルの中の、この文字のボタン
func _button(d: Node, text: String) -> Button:
	if d == null or not is_instance_valid(d):
		return null
	for c in d.find_children("*", "Button", true, false):
		if (c as Button).text == text:
			return c
	return null


func _dialog_text(d: Node) -> String:
	if d == null or not is_instance_valid(d):
		return ""
	var out := ""
	for c in d.find_children("*", "Label", true, false):
		out += (c as Label).text + "\n"
	return out


func _shot(name: String) -> void:
	if cap == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(cap)
	root.get_texture().get_image().save_png(cap.path_join(name + ".png"))


func _guest_start() -> void:
	var gid := -1
	var hs: GameState = host.state
	for a in hs.actors:
		if a.id != hs.local_player_id and a.id != hs.oni_id and a.is_bot:
			gid = a.id
			break
	host._peer_actor[999] = gid
	host.sent_to_guest.connect(_forward)
	guest._on_lobby_info({"started": true, "your_id": gid})


func _process(delta: float) -> bool:
	t += delta
	match phase:
		0:
			if t > 0.5:
				host.start_test(SCENE)
				host.mode = HOST
				_guest_start()
				phase = 1
				t = 0.0
		1:
			# 遊んでいる間に、ホストが ⚙「ロビーにもどる」
			if t > 3.0:
				_press_menu(host)
				phase = 2
				t = 0.0
		2:
			if t > 0.3:
				var d: Node = host._leave_dialog
				_ok("confirm", d != null and is_instance_valid(d) and "あなたが抜けると、みんなの試合が終わります。\n抜けますか?" in _dialog_text(d)
						and _button(d, "抜ける") != null and _button(d, "つづける") != null,
						"ホスト: 試合中の「ロビーにもどる」で「あなたが抜けると、みんなの試合が終わります。抜けますか?」(「抜ける」「つづける」)")
				_ok("still", host.mode == HOST, "ホスト: 確認が出ている間は、まだ試合の中")
				_shot("host_confirm")
				var keep := _button(d, "つづける")
				if keep:
					keep.pressed.emit()
				phase = 3
				t = 0.0
		3:
			if t > 0.3:
				_ok("keep", host.mode == HOST and (host._leave_dialog == null or not is_instance_valid(host._leave_dialog)),
						"ホスト: 「つづける」で確認が消えて、試合をつづける")
				_press_menu(host)
				phase = 4
				t = 0.0
		4:
			if t > 0.3:
				var leave := _button(host._leave_dialog, "抜ける")
				if leave == null:
					_fail("ホスト: 2回目の確認が出ない")
					return _end()
				leave.pressed.emit()
				# (ホストが抜けると、参加者の画面では通信が切れる。テストでは本当にはつながっていないので、
				#  ここでだけ「つながっていた」ことにする。前からだと、参加者の命令を送ろうとしてしまう)
				guest.net.is_online = true
				guest.net.is_host = false
				guest.net.host_lost.emit()
				phase = 5
				t = 0.0
		5:
			if t > 0.3:
				_ok("host_lobby", host.mode == LOBBY and host.lobby.visible, "ホスト: 「抜ける」でロビーへもどる")
				var d: Node = guest._leave_dialog
				_ok("guest_msg", d != null and is_instance_valid(d) and "ホストが抜けたので、試合が終わりました" in _dialog_text(d)
						and _button(d, "ロビーにもどる") != null and "秒で自動でロビーにもどります" in _dialog_text(d),
						"参加者: 「ホストが抜けたので、試合が終わりました」と「ロビーにもどる」(10秒で自動)")
				_ok("guest_wait", guest.mode == GUEST, "参加者: 押すまでは(10秒たつまでは)そのまま")
				# (ホストの画面は、ここで片づける。スクリーンショットに重ならないように)
				host.queue_free()
				phase = 6
				t = 0.0
		6:
			# 押さないで待つ → 10秒で自動でロビーへ
			if t > 0.3 and not passed.has("shot"):
				passed["shot"] = true
				_shot("guest_host_left")
			if guest.mode == LOBBY:
				_ok("guest_auto", t >= GameConfig.HOST_LEFT_LOBBY_SECONDS - 1.0 and t <= GameConfig.HOST_LEFT_LOBBY_SECONDS + 1.0 and guest.lobby.visible
						and (guest._leave_dialog == null or not is_instance_valid(guest._leave_dialog)),
						"参加者: 押さなくても %.0f 秒で自動でロビーへ(%.1f 秒)" % [GameConfig.HOST_LEFT_LOBBY_SECONDS, t])
				# もう一度: 今度は参加者が「ロビーにもどる」を押す
				guest.mode = GUEST
				guest.lobby.visible = false
				guest.net.is_online = true
				guest.net.host_lost.emit()
				phase = 7
				t = 0.0
			elif t > GameConfig.HOST_LEFT_LOBBY_SECONDS + 3.0:
				_fail("参加者: 10秒たってもロビーにもどらない")
				return _end()
		7:
			if t > 0.3:
				var b := _button(guest._leave_dialog, "ロビーにもどる")
				if b == null:
					_fail("参加者: 「ロビーにもどる」が出ない(2回目)")
					return _end()
				b.pressed.emit()
				phase = 8
				t = 0.0
		8:
			if t > 0.2:
				_ok("guest_press", guest.mode == LOBBY and guest.lobby.visible, "参加者: 「ロビーにもどる」を押したら、すぐロビーへ")
				return _end()
	return false


func _end() -> bool:
	for k in ["confirm", "still", "keep", "host_lobby", "guest_msg", "guest_wait", "guest_auto", "guest_press"]:
		if not passed.has(k):
			_fail("確かめられなかった: %s" % k)
	if fails == 0:
		print("HOST LEAVE PASSED")
	else:
		print("HOST LEAVE FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
