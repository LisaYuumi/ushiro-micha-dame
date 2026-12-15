extends Node3D
## 全体のつなぎ役。
##   GameState(状態) ← 入力(PlayerInput)・ボット(BotBrain)が命令を出す
##   GameState(状態) → WorldView / Hud が読んで表示する
## オンライン対戦:
##   ホスト   … ひとりのときと同じくルールを動かし、状態とお知らせを参加者に配る
##   参加者   … ルールは動かさない。操作をホストに送り、届いた状態を表示するだけ

enum Mode { LOBBY, SOLO, HOST, GUEST }

var state: GameState
var bots := BotBrain.new()
var mode := Mode.LOBBY
## ホストが参加者1人に送った(テスト用: 通信なしで、もう1つの画面へそのまま渡す)。snap は送らなかったフレームでは {}
signal sent_to_guest(peer_id: int, events: Array, snap: Dictionary)
## 命令の送り先(ひとり/ホスト: state、参加者: RemoteCommands)
var cmds: Object
## 確認用: 最後に鳴った物音が本物かニセか
var _last_sound := ""
## スタンプを送る相手(画面でタップして選ぶ。-1 は未選択)
var _stamp_target := -1
## 鬼が牛乳ボタンを押して、かける相手を選んでいるところか(「えいっ」の状態)
var _milk_aiming := false
## ひとりで遊ぶとき、この画面のプレイヤーが鬼をやるか
var _player_is_oni := false
## この試合の席の数(遊ぶ人数 - 鬼1人)
var _seats: int = GameConfig.SEAT_COUNT
## ホスト: 参加者の peer id -> 登場人物の id
var _peer_actor := {}
## ホスト: 参加者の peer id -> {"name", "color"}(ロビーで決めた名前と色)
var _peer_profile := {}
## ホスト: 状態を配るまでの時間
var _snapshot_left := 0.0
## 参加者: 最後に見た目を作ったラウンド
var _built_serial := -1
## ラウンドが始まったときの点数(結果カードで「このラウンドで何点ふえたか」を出す)
var _round_start_scores := {}
## 撮影モード(開いている間はゲームを止める)
var _studio: PhotoStudio
var _lobby_was_visible := false

const SNAPSHOT_INTERVAL := 0.05

@onready var view: WorldView = $WorldView
@onready var hud: Hud = $Hud
@onready var touch: TouchControls = $TouchControls
@onready var net: NetSession = $Net
@onready var lobby: Lobby = $Lobby
var audio: AudioDirector
## 結果のジングルを鳴らしている間は BGM を止めておく残り時間(秒)
var _jingle_hold := 0.0


func _ready() -> void:
	InputSetup.register()
	# 文字・ボタンの大きさ(端末の画面の実際の大きさと、⚙の文字の大きさで決める)と、Android の全画面
	UiScale.setup(get_tree().root)
	# (randf() などのランダムも、毎回ちがう元から。Web 版で同じ並びにならないように)
	seed(GameState.fresh_seed())
	# GPU を使えていないブラウザでは、軽い動きにする(1秒30コマまで。CPU を休ませて、熱で遅くなるのを防ぐ)
	print("GPU: %s, light mode: %s" % [Device.gpu_name(), Device.light_mode()])
	if Device.light_mode():
		Engine.max_fps = 30
	# 音の出力の余裕(ブラウザの開発者ツールで確かめる用)
	print("audio output latency: %.3f s, mix rate: %d, smooth audio: %s" % [AudioServer.get_output_latency(), AudioServer.get_mix_rate(), Profile.smooth_audio()])
	# 音: BGM と、場所のない効果音(ボタン・チャイム・ジングルなど)
	audio = AudioDirector.new()
	add_child(audio)
	# 心臓の音に合わせて、画面のふちが脈打つ/はじめて聞いたときだけ意味を説明する
	audio.heart_beat.connect(func(k: float) -> void: touch.heart.pulse(k))
	audio.heart_started.connect(_on_heart_started)
	audio.heart_stopped.connect(func() -> void: touch.heart.relief())
	hud.card_opened.connect(_on_card_opened)
	audio.play_bgm("bgm_lobby")
	state = GameState.new()
	cmds = state
	# 後ろに見える教室だけ先に作っておく(ロビーの背景)
	state.start_match(-1, false)
	_build_view()
	# 結果カードで、手下だと思う人の札をタップした
	hud.vote_pressed.connect(_on_vote_pressed)
	hud.skip_vote_pressed.connect(_on_skip_vote)
	# 見逃しの演出
	view.missed_scene_done.connect(_on_missed_scene_done)
	lobby.solo_pressed.connect(_on_solo)
	lobby.host_pressed.connect(_on_host)
	lobby.join_pressed.connect(_on_join)
	lobby.start_pressed.connect(_on_host_start)
	lobby.language_pressed.connect(func() -> void: set_language(Locale.next_language()))
	# ロビーで名前・色・小物・スタンプの言葉を変えたら、部屋に入っているならホストに送り直す
	lobby.profile_changed.connect(func() -> void:
		if net.is_online and not net.is_host:
			net.send_profile(Profile.to_dict()))
	net.status_changed.connect(lobby.set_status)
	net.peers_changed.connect(_on_peers_changed)
	net.connected_to_host.connect(func() -> void:
		net.send_profile(Profile.to_dict())
		lobby.show_waiting(tr("つながりました! ホストがスタートするのを待っています")))
	net.profile_received.connect(func(pid: int, p: Dictionary) -> void:
		_peer_profile[pid] = p
		# (待合室: 名前や「鬼やりたい!🙋」が変わったら、みんなに送り直す)
		if mode == Mode.LOBBY and net.is_host:
			_on_peers_changed(multiplayer.get_peers())
		elif mode == Mode.HOST:
			_refresh_oni_wants())
	net.lobby_received.connect(_on_lobby_info)
	net.snapshot_received.connect(_on_snapshot)
	net.events_received.connect(_on_net_events)
	net.command_received.connect(_on_remote_command)
	net.host_lost.connect(_on_host_lost)
	lobby.tutorial_pressed.connect(start_tutorial)
	# 「鬼やりたい!🙋」: 参加者はホストに送る。ホストは待合室のみんなに送り直す
	lobby.oni_want_changed.connect(func() -> void:
		if net.is_online and not net.is_host:
			net.send_profile(Profile.to_dict())
		elif net.is_host and mode == Mode.LOBBY:
			_on_peers_changed(multiplayer.get_peers()))
	lobby.test_start_pressed.connect(start_test)
	# 待合室でホストが人数・舞台を変えた: 席の数を変えて、参加者にも舞台を知らせる
	lobby.room_changed.connect(func() -> void:
		if mode == Mode.LOBBY and net.is_host:
			_seats = lobby.players - 1
			_on_peers_changed(multiplayer.get_peers()))
	# テスト: URL の ?test=mirage&role=normal&rounds=1(Web)や、コマンドラインの -- test=mirage でも、すぐその試合
	var tcfg := _test_cfg_from_args()
	if not tcfg.is_empty():
		start_test.call_deferred(tcfg)
	elif DisplayServer.get_name() == "headless":
		# 自動チェックのときは、すぐひとりで始める
		_on_solo()


# --- ロビー ---

# --- チュートリアル(はじめて遊ぶ人向け。オフライン・ボットだけ・教室) ---
var _tutorial: Tutorial


## チュートリアルを始める(ロビーか、ひとりで遊んでいるときだけ)
func start_tutorial() -> void:
	if mode == Mode.HOST or mode == Mode.GUEST or _tutorial:
		return
	mode = Mode.SOLO
	lobby.visible = false
	cmds = state
	_close_titles()
	hud.hide_result_card()
	_tutorial = Tutorial.new()
	add_child(_tutorial)
	_tutorial.finished.connect(_end_tutorial)
	_tutorial.setup(self)


## チュートリアルの場面: 教室・5人の新しい試合(player_oni = true なら自分が鬼)。ボットの名前は決まったもの
func tutorial_scene(player_oni: bool) -> void:
	state.stage = "classroom"
	state.custom_bot_names = []
	state.test_mode = false
	_test_cfg = {}
	hud.set_test_badge(false)
	state.rounds_per_match = GameConfig.ROUNDS_PER_MATCH
	state.start_match(Tutorial.SEED, player_oni, Tutorial.SEAT_COUNT, Profile.player_name, Profile.color, Profile.accessories)
	_apply_stamp_words(true)
	# 手下のお知らせなどは出さない(台本で決める)
	state.take_events()
	_refresh_round()
	hud.hide_message()
	hud.hide_result_card()
	audio.play("chime", -6.0)


## チュートリアルが終わった(completed = 最後まで / false = スキップ): 端末に覚えて、ロビーへもどる
func _end_tutorial(completed: bool) -> void:
	Profile.tutorial = maxi(Profile.tutorial, 2 if completed else 1)
	Profile.save()
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.queue_free()
	_tutorial = null
	state.scripted = false
	back_to_lobby()


## ロビーにもどる(ひとりで遊んでいるとき)
func back_to_lobby() -> void:
	if mode == Mode.HOST or mode == Mode.GUEST:
		return
	mode = Mode.LOBBY
	_close_titles()
	_close_picker()
	hud.hide_result_card()
	hud.clear_announcements()
	hud.hide_message()
	hud.set_vote_ui(false)
	hud.set_next_ui(false, false)
	if _reveal and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = null
	_test_cfg = {}
	state.test_mode = false
	hud.set_test_badge(false)
	state.start_match(-1, false)
	_refresh_round()
	lobby.visible = true
	lobby.show_menu()

func _on_solo() -> void:
	_seats = lobby.players - 1
	_player_is_oni = Profile.oni_first
	_test_cfg = {}
	mode = Mode.SOLO
	lobby.visible = false
	cmds = state
	_start_round()


var _lobby_ui_hidden := false


func _on_host() -> void:
	_seats = lobby.players - 1
	mode = Mode.LOBBY
	Profile.oni_want = false
	_prev_oni_keys = []
	net.host_room()
	lobby.show_host(tr("(作成中)"), 1)
	lobby.set_members(_lobby_members([]))
	net.status_changed.connect(func(_t: String) -> void:
		if net.is_host and mode == Mode.LOBBY:
			lobby.show_host(net.room_code, 1 + multiplayer.get_peers().size()))


func _on_join(code: String) -> void:
	Profile.oni_want = false
	net.join_room(code)
	lobby.show_waiting(tr("部屋 %s をさがしています…") % code)


func _on_peers_changed(peer_ids: Array) -> void:
	if mode == Mode.LOBBY:
		# スタート前: 入れるのは席と鬼をあわせた人数まで
		lobby.show_host(net.room_code, 1 + peer_ids.size())
		var members := _lobby_members(peer_ids)
		lobby.set_members(members)
		for pid in peer_ids:
			net.send_lobby(pid, {"started": false, "players": 1 + peer_ids.size(), "stage": Profile.stage,
					"rounds": Profile.rounds, "members": members})
	elif mode == Mode.HOST:
		# 試合中に入ってきた人: 次の試合から参加できる
		for pid in peer_ids:
			if not _peer_actor.has(pid):
				net.send_lobby(pid, {"started": false, "late": true, "players": 1 + peer_ids.size()})
		# 試合中に抜けた人の席は、ボットが引き継ぐ
		for pid in _peer_actor.keys():
			if not (pid in peer_ids):
				var a := state.get_actor(_peer_actor[pid])
				if a:
					a.is_bot = true
					a.display_name += "(ボット)"
				_peer_actor.erase(pid)
				hud.show_message(tr("%s が抜けたのでボットが代わります") % (Locale.actor_name(a.display_name) if a else "?"), Color(0.3, 0.3, 0.3), 2.0)


## 待合室のメンバー: [{"name", "want"}](ホストが先頭)
func _lobby_members(peer_ids: Array) -> Array:
	var out := [{"name": Profile.player_name, "want": Profile.oni_want}]
	for pid in peer_ids:
		var prof: Dictionary = _peer_profile.get(pid, {})
		out.append({"name": Profile.clean_name(str(prof.get("name", tr("プレイヤー")))), "want": bool(prof.get("oni_want", false))})
	return out


## 前の試合で鬼をやった人(ホストは "host"、参加者は通信の peer id)。最初の鬼を決めるときに、やっていない人を優先する
var _prev_oni_keys: Array = []


## 最初の鬼を決める: 「鬼やりたい!🙋」の人から。何人もいたら前の試合で鬼をやっていない人を優先、それでも何人もいたらランダム。
## だれもいなければ、前の試合で鬼をやっていない人からランダム(全員やっていたら全員から)。
## humans: 人の登場人物の id/keys: id -> "host" か peer id/wants: 🙋の人の id
static func pick_first_oni(humans: Array, keys: Dictionary, wants: Array, prev_keys: Array) -> int:
	var pool: Array = humans.filter(func(x): return x in wants)
	if pool.is_empty():
		pool = humans.duplicate()
	var fresh: Array = pool.filter(func(x): return not (keys.get(x, x) in prev_keys))
	if not fresh.is_empty():
		pool = fresh
	return pool[randi_range(0, pool.size() - 1)]


## 「鬼やりたい!🙋」の人(登場人物の id)を state.oni_wants に入れる(試合が終わったあとの画面の名札の🙋。参加者にも送る)
func _refresh_oni_wants() -> void:
	var ids := []
	if mode == Mode.SOLO:
		if Profile.oni_first:
			ids.append(state.local_player_id)
	else:
		if Profile.oni_want:
			ids.append(0)
		for pid in _peer_actor:
			if bool((_peer_profile.get(pid, {}) as Dictionary).get("oni_want", false)):
				ids.append(_peer_actor[pid])
	state.oni_wants = ids


## 試合が終わったあとの画面の「鬼やりたい!🙋」(ひとりのときは「最初に鬼をやる」と同じ)
func _toggle_oni_want() -> void:
	if mode == Mode.SOLO:
		Profile.oni_first = not Profile.oni_first
		Profile.save()
		_player_is_oni = Profile.oni_first
		_refresh_oni_wants()
		return
	Profile.oni_want = not Profile.oni_want
	if mode == Mode.GUEST:
		net.send_profile(Profile.to_dict())
		# (ホストから届くまで待たずに、自分の名札の🙋をすぐ変える)
		var me := state.local_player_id
		if Profile.oni_want and not (me in state.oni_wants):
			state.oni_wants.append(me)
		elif not Profile.oni_want:
			state.oni_wants.erase(me)
	else:
		_refresh_oni_wants()


## ホストが「スタート」: 人は id 0(ホスト)から順に、残りはボット。最初の鬼は pick_first_oni
func _on_host_start() -> void:
	var peers := multiplayer.get_peers()
	# 前の試合(試合のあとの「もう一度あそぶ」)で鬼をやった人を覚えておく
	if mode == Mode.HOST and not state.match_stats.is_empty():
		var key_of := {0: "host"}
		for pid in _peer_actor:
			key_of[_peer_actor[pid]] = pid
		_prev_oni_keys = []
		for id in state.match_stats:
			if int((state.match_stats[id] as Dictionary).get("oni_rounds", 0)) > 0 and key_of.has(id):
				_prev_oni_keys.append(key_of[id])
	var max_humans := _seats + 1
	_peer_actor.clear()
	var humans := [0]
	var names := {0: Profile.player_name}
	var colors := {0: Profile.color}
	var accs := {0: Profile.accessories}
	var next_id := 1
	for pid in peers:
		if next_id >= max_humans:
			break
		_peer_actor[pid] = next_id
		humans.append(next_id)
		# ロビーで決めた名前と色(届いていなければ「プレイヤーN」と決まった色)
		var prof: Dictionary = _peer_profile.get(pid, {})
		names[next_id] = Profile.clean_name(str(prof.get("name", "プレイヤー%d" % (next_id + 1))))
		var c := Profile.parse_color(str(prof.get("color", "")), Color(0, 0, 0, 0))
		if c.a > 0.0:
			colors[next_id] = c
		accs[next_id] = Accessories.clean(prof.get("acc", {}))
		next_id += 1
	var keys := {0: "host"}
	var wants := []
	if Profile.oni_want:
		wants.append(0)
	for pid in _peer_actor:
		keys[_peer_actor[pid]] = pid
		if bool((_peer_profile.get(pid, {}) as Dictionary).get("oni_want", false)):
			wants.append(_peer_actor[pid])
	var first_oni: int = pick_first_oni(humans, keys, wants, _prev_oni_keys)
	state.stage = Profile.stage
	state.custom_bot_names = Profile.active_bot_names()
	state.test_mode = false
	state.rounds_per_match = Profile.rounds
	state.start_match_custom(-1, humans, first_oni, names, true, _seats, colors, accs)
	mode = Mode.HOST
	_apply_stamp_words(true)
	state.local_player_id = 0
	mode = Mode.HOST
	_set_unload_guard(true)
	cmds = state
	lobby.visible = false
	for pid in _peer_actor:
		net.send_lobby(pid, {"started": true, "your_id": _peer_actor[pid]})
	_refresh_oni_wants()
	_refresh_round()
	_snapshot_left = 0.0


func _on_lobby_info(info: Dictionary) -> void:
	if info.get("started", false):
		mode = Mode.GUEST
		cmds = RemoteCommands.new(net)
		state.local_player_id = info["your_id"]
		_built_serial = -1
		lobby.visible = false
		hud.show_message(tr("スタート!"), Color(0.3, 0.3, 0.3), 1.0)
		# この試合の言葉はホストに送ってある。次の試合の言葉を引いて、ホストに送っておく
		Profile.roll_next_words()
		lobby.refresh_texts()
		net.send_profile(Profile.to_dict())
	elif info.get("late", false):
		lobby.show_waiting(tr("つながりました! いまは試合中です。\n次の試合から参加できます(ホストが新しい試合を始めるまで待ってください)"))
	else:
		lobby.show_waiting(tr("つながりました! いま %d人。ホストがスタートするのを待っています") % info.get("players", 0),
				Items.clean_stage(str(info.get("stage", ""))) if info.has("stage") else "", Profile.clean_rounds(int(info.get("rounds", 0))) if info.has("rounds") else 0)
		if info.has("members"):
			lobby.set_members(info["members"])


## 参加者: ホストが抜けた(ホストがロビーにもどった・ページを閉じた・通信が切れた)。
## 「ホストが抜けたので、試合が終わりました」と「ロビーにもどる」を出す。押さなくても HOST_LEFT_LOBBY_SECONDS 秒で自動でもどる
func _on_host_lost() -> void:
	if net.is_host or not net.is_online or not (mode == Mode.GUEST or mode == Mode.LOBBY):
		return
	_close_leave_dialog()
	_leave_dialog = LeaveDialog.new()
	add_child(_leave_dialog)
	var text := tr("ホストが抜けたので、試合が終わりました") if mode == Mode.GUEST else tr("ホストが抜けたので、部屋がなくなりました")
	_leave_dialog.setup(text, [[tr("ロビーにもどる"), leave_online, true]])
	_leave_dialog.start_countdown(GameConfig.HOST_LEFT_LOBBY_SECONDS, tr("%d秒で自動でロビーにもどります"), leave_online)


# --- オンラインから抜ける ---
## ホストの確認・参加者の「ホストが抜けた」のパネル
var _leave_dialog: LeaveDialog


func _close_leave_dialog() -> void:
	if _leave_dialog and is_instance_valid(_leave_dialog):
		_leave_dialog.queue_free()
	_leave_dialog = null


## ⚙メニューの「ロビーにもどる」
func _on_back_to_lobby_pressed() -> void:
	match mode:
		Mode.HOST:
			# ホストが抜けると、みんなの試合が終わる。確かめてから
			_close_leave_dialog()
			_leave_dialog = LeaveDialog.new()
			add_child(_leave_dialog)
			_leave_dialog.setup(tr("あなたが抜けると、みんなの試合が終わります。\n抜けますか?"),
					[[tr("抜ける"), leave_online, false], [tr("つづける"), _close_leave_dialog, true]])
		Mode.GUEST:
			leave_online()
		Mode.SOLO:
			if _tutorial:
				_end_tutorial(false)
			else:
				back_to_lobby()


## オンラインの部屋から抜けて、ロビー(入口)へもどる。ホストが抜けると、参加者の画面には「ホストが抜けた」が出る
func leave_online() -> void:
	_close_leave_dialog()
	_set_unload_guard(false)
	net.leave()
	_peer_actor.clear()
	_pace_key = ""
	cmds = state
	_built_serial = -1
	if _recap and is_instance_valid(_recap):
		_recap.queue_free()
	_recap = null
	if _prank_reveal and is_instance_valid(_prank_reveal):
		_prank_reveal.queue_free()
	_prank_reveal = null
	_close_picker()
	hud.hide_message()
	# (back_to_lobby はひとりのときだけ動くので、先にひとりの形にもどす)
	mode = Mode.SOLO
	back_to_lobby()


## Web: ホストが試合中にページを閉じる・読み込み直すときに、ブラウザの「このページを離れますか?」を出す
## (ブラウザの決まった文で、こちらの文は出せない)
func _set_unload_guard(on: bool) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("window.onbeforeunload = %s;" % ("function(e){e.preventDefault();e.returnValue='';return '';}" if on else "null"), true)


# --- 参加者: ホストから届いた状態とお知らせ ---

func _on_snapshot(snap: Dictionary) -> void:
	if mode != Mode.GUEST:
		return
	state.apply_snapshot(snap)
	# 試合が終わった状態が届いた = ホストが決めた称号も入っている
	if state.match_over and not _titles_known:
		_titles_known = true
		if _title_reveal and is_instance_valid(_title_reveal):
			_title_reveal.set_awards(state.titles)
	elif not state.match_over:
		_titles_known = false
	if state.round_serial != _built_serial:
		_built_serial = state.round_serial
		_refresh_round()


func _on_net_events(events: Array) -> void:
	if mode != Mode.GUEST:
		return
	for e in events:
		view.on_event(e)
		_show_event(e)
	_update_help()


# --- ホスト: 参加者から届いた命令を、その人の登場人物として実行する ---

func _on_remote_command(peer_id: int, cmd: String, args: Array) -> void:
	if mode != Mode.HOST or not _peer_actor.has(peer_id):
		return
	var id: int = _peer_actor[peer_id]
	match cmd:
		"set_looking_back":
			state.set_looking_back(id, bool(args[0]))
		"set_move":
			state.set_move(id, args[0])
		"pick_up":
			state.pick_up(id)
		"oni_drop":
			state.oni_drop(id)
		"oni_feint":
			state.oni_feint(id)
		"oni_milk":
			state.oni_milk(id, int(args[0]))
		"throw_banana":
			state.throw_banana(id, int(args[0]))
		"chase_steer":
			state.chase_steer(id, float(args[0]))
		"send_stamp":
			state.send_stamp(id, int(args[0]), str(args[1]))
		"cast_vote":
			state.cast_vote(id, int(args[0]))



# --- 試合 ---

func _i_am_oni() -> bool:
	return state.oni_id == state.local_player_id


## 新しい試合を始める(ひとりのとき。ホストは「スタート」から)
## 試合のあとに選んだ次の舞台を決める(おまかせなら、今遊んだ舞台とはなるべくちがう舞台をランダムに)。
## ロビーの準備画面の舞台にも覚えておく
func _resolve_next_stage() -> void:
	var ch := state.next_stage
	state.next_stage = ""
	if ch == "":
		return
	if ch == "random":
		var others: Array = Items.STAGES.filter(func(x): return x != state.stage)
		ch = others[randi() % others.size()] if not others.is_empty() else state.stage
	Profile.stage = Items.clean_stage(ch)
	Profile.save()


func _start_round() -> void:
	_resolve_next_stage()
	# 試合のあとの画面で選んだラウンド数(ロビーの設定にも覚える)
	if state.next_rounds > 0:
		if not _test_cfg.is_empty():
			_test_cfg["rounds"] = state.next_rounds
		else:
			Profile.rounds = Profile.clean_rounds(state.next_rounds)
			Profile.save()
		state.next_rounds = 0
	if mode == Mode.HOST:
		_on_host_start()
		return
	if not _test_cfg.is_empty():
		start_test(_test_cfg)
		return
	state.stage = Profile.stage
	state.custom_bot_names = Profile.active_bot_names()
	state.test_mode = false
	hud.set_test_badge(false)
	state.rounds_per_match = Profile.rounds
	state.start_match(-1, _player_is_oni, _seats, Profile.player_name, Profile.color, Profile.accessories)
	_refresh_oni_wants()
	_apply_stamp_words(true)
	_refresh_round()


# --- テストの試合(GameConfig.TEST_MENU_ENABLED のときだけ。テストメニュー/URL の ?test=) ---
## いまのテストの設定(「もう一度あそぶ」でも同じ設定。ロビーにもどったら消す)
var _test_cfg: Dictionary = {}
## URL・コマンドラインのイベントの名前 -> 中のイベントの名前
const TEST_EVENT_NAMES := {"blackout": "blackout", "amanojaku": "amanojaku", "prank": "prankster", "prankster": "prankster", "mirage": "mirage", "none": "none"}


## テストの設定を URL(Web: ?test=prank&role=normal&rounds=1)かコマンドライン(-- test=prank role=normal)から読む。
## なければ・名前がまちがっていたら {}(ふつうのロビー)
func _test_cfg_from_args() -> Dictionary:
	if not GameConfig.TEST_MENU_ENABLED:
		return {}
	var q := {}
	if OS.has_feature("web"):
		var search = JavaScriptBridge.eval("window.location.search", true)
		for part in str(search if search != null else "").trim_prefix("?").split("&", false):
			var kv := part.split("=")
			q[kv[0].uri_decode()] = kv[1].uri_decode() if kv.size() > 1 else ""
	for a in OS.get_cmdline_user_args():
		var kv := str(a).trim_prefix("--").split("=")
		q[kv[0]] = kv[1] if kv.size() > 1 else ""
	return parse_test_query(q)


## {"test": "mirage", "role": "normal", "rounds": "1", "players": "8", "mirage": "real"} -> テストの設定。まちがいは {}
static func parse_test_query(q: Dictionary) -> Dictionary:
	var ev := str(q.get("test", "")).to_lower()
	if not TEST_EVENT_NAMES.has(ev):
		return {}
	var cfg := {"event": TEST_EVENT_NAMES[ev], "role": "", "rounds": 1, "players": Profile.players, "mirage": ""}
	if q.has("role"):
		var r := str(q["role"]).to_lower()
		if not (r in ["oni", "minion", "normal"]):
			return {}
		cfg["role"] = r
	if q.has("rounds"):
		if not str(q["rounds"]).is_valid_int():
			return {}
		cfg["rounds"] = clampi(int(q["rounds"]), 1, Items.WEIGHTS.size())
	if q.has("players") and str(q["players"]).is_valid_int():
		cfg["players"] = clampi(int(q["players"]), GameConfig.PLAYER_COUNT_MIN, GameConfig.PLAYER_COUNT_MAX)
	if q.has("mirage"):
		var mv := str(q["mirage"]).to_lower()
		if not (mv in ["real", "fake", "fakeseat"]):
			return {}
		cfg["mirage"] = mv
	return cfg


## イベントが起きる舞台(今の舞台で起きるならそのまま。起きなければ、起きる舞台の最初のもの)
static func stage_for_event(ev: String, current: String) -> String:
	if ev == "none" or ev == "":
		return current
	var ok := func(st: String) -> bool:
		var list: Array = GameConfig.EVENTS_BY_STAGE.get(st, [])
		return ev in list and not (ev in GameConfig.EVENTS_OFF)
	if ok.call(current):
		return current
	for st in Items.STAGES:
		if ok.call(st):
			return st
	return current


## テストの試合を始める(ひとりで遊ぶ)。cfg: {"event", "role", "players", "rounds", "mirage"}
func start_test(cfg: Dictionary) -> void:
	if not GameConfig.TEST_MENU_ENABLED or mode == Mode.HOST or mode == Mode.GUEST:
		return
	if _tutorial:
		return
	_test_cfg = cfg.duplicate()
	mode = Mode.SOLO
	lobby.visible = false
	cmds = state
	_close_titles()
	_seats = clampi(int(cfg.get("players", lobby.players)), GameConfig.PLAYER_COUNT_MIN, GameConfig.PLAYER_COUNT_MAX) - 1
	var role := str(cfg.get("role", ""))
	var oni := role == "oni" or (role == "" and randi_range(0, _seats) == 0)
	state.stage = stage_for_event(str(cfg.get("event", "none")), Profile.stage)
	state.custom_bot_names = Profile.active_bot_names()
	state.test_mode = true
	state.test_event = str(cfg.get("event", "none"))
	state.test_role = role
	state.test_mirage = str(cfg.get("mirage", ""))
	state.rounds_per_match = clampi(int(cfg.get("rounds", 1)), 1, Items.WEIGHTS.size())
	state.start_match(-1, oni, _seats, Profile.player_name, Profile.color, Profile.accessories)
	_refresh_oni_wants()
	_apply_stamp_words(true)
	_refresh_round()
	hud.set_test_badge(true)


## 3D の画面を作り直す。舞台が海辺なら、牛乳のボタンと画面の白いたれを水鉄砲・水しぶきにする
func _build_view() -> void:
	view.build(state)
	var water := state.stage == "beach"
	var tool := "water" if water else ("camera" if state.stage == "night" else "eraser")
	hud.set_tool(tool)
	touch.set_tool(tool)
	# 「落とす」「フェイク」のボタンの絵は、このラウンドの落とし物
	touch.set_item_icon(ButtonIcon.item_key(state.stage, state.item_index()))
	# 送るボタンの言葉(参加者は、ホストから届いた自分の言葉)
	_update_send_words()


## ラウンドが変わったときに、画面とボットを作り直す
func _refresh_round() -> void:
	var t0 := Time.get_ticks_usec()
	_refresh_round_inner()
	print("round rebuild %dms" % ((Time.get_ticks_usec() - t0) / 1000))


func _refresh_round_inner() -> void:
	_seen_serial = state.round_serial
	_close_titles()
	_my_vote = -1
	if _reveal and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = null
	hud.set_vote_ui(false)
	hud.set_next_ui(false, false)
	hud.hide_result_card()
	bots.reset()
	_missed_result = {}
	var prev_scores := _round_start_scores.duplicate()
	_round_start_scores = state.scores.duplicate()
	_show_round_standings(prev_scores)
	_round_notes = []
	# 試合の始め: 「最初の鬼は 〇〇!」
	if state.round_index == 0 and _tutorial == null and mode != Mode.LOBBY:
		hud.announce_message(tr("最初の鬼は %s!") % (tr("あなた") if _i_am_oni() else _name(state.oni_id)), Color(0.85, 0.25, 0.2), 1.8)
	# 最終ラウンドの始め: 大きく「最終ラウンド! 点数2倍!」
	if state.is_final_round() and _tutorial == null and GameConfig.FINAL_ROUND_MULT > 1:
		hud.show_event(tr("最終ラウンド!"), tr("点数%d倍!") % GameConfig.FINAL_ROUND_MULT, Color(0.85, 0.55, 0.05))
	touch.set_oni_mode(_i_am_oni())
	_last_sound = ""
	# 前のラウンドで開いていた「◯◯に送る」は閉じる
	_close_picker()
	_milk_aiming = false
	_apply_stamp_words()
	hud.show_my_stamps([])
	hud.hide_message()
	_build_view()
	_update_help()


func _physics_process(delta: float) -> void:
	if mode == Mode.LOBBY or _studio:
		return
	if mode == Mode.GUEST and _built_serial < 0:
		return # まだ最初の状態が届いていない
	var t0 := Time.get_ticks_usec()
	var slow := []
	_look_tame()
	PlayerInput.apply(state, cmds, view.get_camera_basis())
	_update_milk()
	if mode != Mode.GUEST:
		# ルールを動かすのは、ひとりのときとホストだけ(チュートリアルの間は、ボットは台本どおり)
		if _tutorial:
			_tutorial.update(delta)
		else:
			bots.update(state, delta)
		state.tick(delta)
		var t1 := Time.get_ticks_usec()
		if t1 - t0 > 8000:
			slow.append("tick %dms" % ((t1 - t0) / 1000))
		var events := state.take_events()
		for e in events:
			var te := Time.get_ticks_usec()
			view.on_event(e)
			if _tutorial:
				_tutorial.on_event(e)
			else:
				bots.on_event(state, e)
			_show_event(e)
			_update_help()
			var ms := (Time.get_ticks_usec() - te) / 1000
			if ms >= 8:
				slow.append("%s %dms" % [e.get("type", "?"), ms])
		if mode == Mode.HOST:
			_send_to_guests(events, delta)
		# 発表のあと、自動で次のラウンドになった: 画面を作り直す
		if state.round_serial != _seen_serial and not state.match_over:
			_refresh_round()
			# (順位の一覧を出すときは、次のラウンドのお知らせは一覧の下に書いてある)
			if not _standings_this_round:
				hud.announce_message(tr("ラウンド %d: %s") % [state.round_index + 1, state.item_name()], Color(0.3, 0.3, 0.3), 2.0)
	if _stamp_target >= 0 and (state.get_actor(_stamp_target) == null or state.get_actor(_stamp_target).role != GameState.Role.SEATED
			or (state.phase != GameState.Phase.WALKING and state.phase != GameState.Phase.DROPPED)):
		_close_picker()
	if _stamp_target >= 0 and Time.get_ticks_msec() - _picker_opened > int(PICKER_TIMEOUT * 1000.0):
		_close_picker()
	view.set_stamp_target(state, _stamp_target)
	var me := state.get_local_player()
	if me == null:
		return
	_update_my_stamps()
	var out := me.role == GameState.Role.OUT
	if out and state.phase != GameState.Phase.RESULT:
		hud.set_role_badge(tr("お手つきでお休み中(このラウンド0点)"), Color(0.35, 0.45, 0.6))
	else:
		var badge := ""
		if state.phase != GameState.Phase.RESULT:
			if state.is_minion(me.id):
				badge = tr("あなたは鬼の手下")
			elif _i_am_oni() and state.minion_count > 0:
				# 鬼は、手下の人数だけ知っている(だれかは知らない)
				badge = tr("今回の手下は%d人(だれかはひみつ)") % state.minion_count
		hud.set_role_badge(badge, Color(0.55, 0.2, 0.7))
	# 手下の間は、画面の四すみに紫のカギ形を出す(途中で自分が手下か忘れないように)
	hud.set_minion_mark(state.is_minion(me.id) and state.phase != GameState.Phase.RESULT and not out)
	# 牛乳がかかっている間は、画面が白い
	# 追いかけっこで走っている間は、手で牛乳をぬぐって下のほうが見える(すぐ転ばないように)
	hud.set_milk(state.is_milked(me) and state.phase != GameState.Phase.RESULT, state.milk_left_ratio(me), state.is_runner(me))
	# 突風: 砂でみんなの画面が見えにくい(はじめと終わりは少しずつ)
	var g := 0.0
	if state.gust_left > 0.0 and state.phase != GameState.Phase.RESULT:
		g = GameConfig.GUST_ALPHA * clampf(minf(state.gust_left, GameConfig.GUST_TIME - state.gust_left) / 0.5, 0.0, 1.0)
	hud.set_gust(g)
	# 蜃気楼のあいだずっと、画面に薄いモヤ(いつからいつまでか分かるように。追いかけっこの間も続く)
	hud.set_mirage_haze(state.mirage_on and not state.mirage_done and state.phase != GameState.Phase.RESULT)
	# いたずらっ子のラウンドの間は、画面のすみにいたずらっ子
	hud.set_prankster(state.prank_on and (state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED))
	hud.set_amanojaku(state.amano_on and (state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED))
	# ドキドキ: 鬼がうしろに近いとき、振り向くボタンからハートが飛び出す(心臓の音と同じ強さ)
	touch.heart.set_level(view.oni_near_level() if GameConfig.HEART_ENABLED else 0.0)
	touch.heart.set_avoid([hud.send_panel_rect(), hud.my_cards_rect()])
	touch.set_milk_state(state.milk_left, _milk_aiming)
	# 人の鬼の画面だけ: いま落とすと、だれのうしろに落ちるか(その人のいすの背もたれの黄色いふちどりと、いすの上のアイコン▼・ボタンに名前)。
	# 席と席のまん中では光らせず、ボタンを薄くする。ほかの人の画面には出さない(落とし場所のヒントにならないように)
	var oni_walking := _i_am_oni() and state.phase == GameState.Phase.WALKING
	var drop_seat := state.oni_drop_seat() if oni_walking else -1
	var drop_who := state.get_actor_at_seat(drop_seat) if drop_seat >= 0 else null
	touch.set_drop_target(_name(drop_who.id) if drop_who else "", oni_walking)
	view.set_drop_hint(state, drop_seat, delta)
	var judged := state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED
	touch.set_looks_left(me.looks_left if judged else -1, judged and me.looking_back)
	# 勝敗が出ている間は、名札とゲーム用のボタンを隠して結果カードだけにする(⚙は残す)
	var showing_result := state.phase == GameState.Phase.RESULT
	touch.set_result_mode(showing_result)
	var runner := state.is_runner(me)
	touch.set_oni_mode(_i_am_oni(),
			(me.role == GameState.Role.SEATED or out) and state.phase == GameState.Phase.CHASE, out, runner)
	# スティックは、鬼が歩いているときと、追いかけっこで走っているとき(左右によける)
	touch.set_stick_visible(me.role == GameState.Role.ONI or runner, runner)
	# 手下を当てる投票(教室のまま)と発表: 少し高いところから全員を映し、名札を出す
	var voting := showing_result and state.voting_open and not state.match_over
	var revealing := showing_result and not state.voting_open and state.reveal_left >= 0.0 and not state.match_over
	view.set_vote_view(voting or revealing, state)
	# 勝敗が出たあと、投票の前(「鬼のかち!」「つかまえた!」): 全体が見える正面の1つの角度(見逃しの演出が終わってから)
	var prank_on: bool = _prank_reveal != null and is_instance_valid(_prank_reveal)
	view.set_result_view(showing_result and not voting and not revealing and not state.match_over and not prank_on
			and _tutorial == null and not view.in_ceremony(), state)
	_update_evidence(voting, revealing)
	_update_recap(voting)
	_update_prank_reveal()
	_update_host_pace(voting, get_physics_process_delta_time())
	# 発表が終わったら、ルーム主が「次へ」を押すまで、手下が出た画面のまま待つ
	var waiting_next := state.can_go_next()
	if voting and _recap_running():
		# 振り返りの演出の間は、上の枠と「発表へ」を出さない
		hud.set_vote_ui(false)
	elif voting:
		# (上は「鬼の手下は誰?」と「3/8人 投票済み」だけ。手下だけには、投票しない理由のひとこと)
		var hint := tr("あなたは手下。バレないように!") if state.is_minion(me.id) else ""
		hud.set_vote_ui(true, state.votes.size(), state.voter_count(), hint, mode != Mode.GUEST, state.can_skip_vote())
		# (参加者: 投票し終わったら、右下に小さく「ホストが進めるのを待っています…」)
		hud.set_host_wait(mode == Mode.GUEST and (state.votes.has(me.id) or not state.can_vote(me.id)))
	elif waiting_next and _tutorial == null:
		hud.set_next_ui(true, mode != Mode.GUEST)
		_show_spoiler()
	else:
		hud.set_vote_ui(false)
		hud.set_next_ui(false, false)
	if not voting and not (waiting_next and _tutorial == null):
		hud.set_host_wait(false)
	# チュートリアルの説明文の場所には、ほかの文字(お知らせ・点数のふきだし・名札など)を出さない
	hud.set_keepout(_tutorial.keepout_rect() if _tutorial and is_instance_valid(_tutorial) else Rect2())
	view.text_keepout = hud.keepout_rect()
	var ov := view.get_overlay()
	if ov:
		# 牛乳がかかっている間は名札も見えない(鬼の名札で場所がわからないように)。吹き出しは出したまま
		# (夜の教室のフラッシュは、まぶしい間は言葉の吹き出しも見えない)
		# (お手つきで自分の顔を大きく映している間は、名札が顔にかぶらないように隠す)
		ov.visible = (not showing_result or voting or revealing) and not _play_ui_hidden and not view.self_close_up and not view.in_ceremony()
		# (いたずらっ子のネタばらしの間は、名札・吹き出しを出さない。場面の絵だけ)
		if _prank_reveal and is_instance_valid(_prank_reveal) and _prank_reveal.is_running():
			ov.visible = false
		ov.set_tags_hidden(state.is_milked(me) and not showing_result)
		ov.set_bubbles_hidden(_flashed(me) and not showing_result)
		if showing_result:
			ov.set_voted(state.votes.keys() if voting else [])
			ov.set_send_target(_my_vote if voting else -1, tr("あなたの票"))
		# 画面の上の「UI 専用の帯」(ラウンド・落とし物・点数・役の札・投票の枠)には、名札や吹き出しを入れない。
		# 右下のボタン(振り向く・落とす)・スティック・言葉を送るバー・「発表へ」「次へ」のボタンにも重ねない
		ov.set_label_top(maxf(hud.top_band_bottom(), 0.0) + 6.0)
		var blocked: Array[Rect2] = touch.visible_button_rects()
		# (チュートリアルの説明文の場所にも、名札や吹き出しを置かない)
		if hud.keepout_rect().has_area():
			blocked.append(hud.keepout_rect())
		ov.text_keepout = hud.keepout_rect()
		for r in [hud.send_panel_rect(), hud.vote_button_rect(), hud.my_cards_rect()]:
			if (r as Rect2).has_area():
				blocked.append(r)
		blocked.append_array(hud.reason_rects())
		ov.set_blocked(blocked)
	# 先生の見回り: 送るバーを薄く/よそ見の間は明るく「今だ!」
	hud.set_send_teacher(state.teacher_blocks(state.local_player_id), state.teacher_writing() and _i_can_stamp())
	# 左上の札(鬼の周回・自分の点数)を毎回更新する(参加者の点数は状態といっしょに届く)
	_update_help()
	_update_score_hints()
	# 重かったときは、何をしていたかをコンソールに出す(調べる用)
	_perf_phys_us += Time.get_ticks_usec() - t0
	_perf_phys_n += 1
	var total := (Time.get_ticks_usec() - t0) / 1000
	if total >= 25:
		print("slow physics %dms: %s" % [total, ", ".join(slow)])


## 振り向く瞬間のタメ: 「振り向く」を押した瞬間に「ザッ…」と集中線(見た目と音だけ。
## 当たり・ハズレの判定や立ち上がりは、押した瞬間のまま遅らせない)
func _look_tame() -> void:
	if not (Input.is_action_just_pressed("look_back") or Input.is_action_just_pressed("pick_up")):
		return
	var me := state.get_local_player()
	if me == null or me.role != GameState.Role.SEATED or me.looking_back:
		return
	var judged := state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED
	if judged and me.looks_left <= 0:
		return
	audio.play("look_zah", -2.0)
	if judged:
		hud.speed_lines()


## BGM: ロビー・結果は明るい曲、ラウンド中は控えめな曲(ラウンドが進むほど楽器が増える)、追いかけっこは速い曲。
## 鬼との距離では変えない(BGM で鬼の場所がわからないように)
func _update_music(delta: float) -> void:
	_jingle_hold = maxf(_jingle_hold - delta, 0.0)
	var want := "bgm_lobby"
	if _title_reveal and is_instance_valid(_title_reveal) and _studio == null:
		# 試合の終わり: 行進曲で盛り上げて、記念写真で明るい曲(途切れさせない)
		want = "bgm_photo" if _title_reveal.is_done() else "bgm_ending"
	elif mode != Mode.LOBBY and _studio == null:
		match state.phase:
			GameState.Phase.WALKING, GameState.Phase.DROPPED:
				# 教室は小学校っぽい曲(リコーダー・木琴・鍵盤ハーモニカ)、海辺はハワイアン、夜の教室はちょっと怖い曲
				var fmt := {"beach": "bgm_beach_%d", "night": "bgm_night_%d"}.get(state.stage, "bgm_school_%d") as String
				want = fmt % _round_level()
			GameState.Phase.CHASE:
				want = "bgm_chase"
			_:
				want = "" if _jingle_hold > 0.0 else "bgm_lobby"
	audio.play_bgm(want)


## ラウンド中の曲の段階: 1〜2ラウンド目 = 1、3〜4ラウンド目 = 2、最後のラウンド = 3
func _round_level() -> int:
	if state.round_index >= state.rounds_per_match - 1:
		return 3
	return 1 if state.round_index < 2 else 2


## 重さの記録(ブラウザの開発者ツールのコンソールに、5秒ごとに出す)
var _perf_left := 5.0
var _perf_frames := 0
var _perf_worst := 0.0
## 5秒の間の合計(マイクロ秒): 3D の動きの更新(sync)・ゲームの進行(physics)
var _perf_sync_us := 0
var _perf_phys_us := 0
var _perf_phys_n := 0


func _log_perf(delta: float) -> void:
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, delta)
	_perf_left -= delta
	if _perf_left > 0.0:
		return
	# いまの場面(重くなったときに、何をしていたかわかるように)
	var scene := "lobby"
	if not lobby.visible:
		scene = str(GameState.Phase.keys()[state.phase]).to_lower()
		if state.blackout:
			scene += "+blackout"
		var me := state.get_local_player()
		if me and state.is_milked(me):
			scene += "+milk"
	print("perf [%s] fps=%d worst=%.0fms sync=%.1fms game=%.1fms process=%.1fms physics=%.1fms draws=%d objects=%d prims=%dk nodes=%d" % [
		scene, Engine.get_frames_per_second(), _perf_worst * 1000.0,
		float(_perf_sync_us) / 1000.0 / maxf(_perf_frames, 1),
		float(_perf_phys_us) / 1000.0 / maxf(_perf_phys_n, 1),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	_perf_left = 5.0
	_perf_frames = 0
	_perf_worst = 0.0
	_perf_sync_us = 0
	_perf_phys_us = 0
	_perf_phys_n = 0


## 重い機種で 3D の細かさを自動で下げる(画面が細かいスマホなどだけ)
var _aq_step := 0
var _aq_time := 0.0
var _aq_frames := 0


func _auto_quality(delta: float) -> void:
	if lobby.visible or _studio or _aq_step >= GameConfig.AUTO_QUALITY_STEPS.size() - 1:
		return
	_aq_time += delta
	_aq_frames += 1
	if _aq_time < GameConfig.AUTO_QUALITY_WINDOW:
		return
	var fps := _aq_frames / _aq_time
	_aq_time = 0.0
	_aq_frames = 0
	if fps >= GameConfig.AUTO_QUALITY_FPS:
		return
	# 画面が細かい(スマホなど)ときだけ下げる。GPU を使えていない PC では、粗く描いて引きのばすと
	# かえって重くなり音も割れたことがあるので、下げない(docs/AI_BRIEF.md)
	if Device.pixel_ratio() < 1.5 or Device.light_mode():
		return
	_aq_step += 1
	var vp := get_tree().root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = GameConfig.AUTO_QUALITY_STEPS[_aq_step]
	print("auto quality: fps=%.0f -> 3D scale %.2f (pixel ratio %.1f)" % [fps, vp.scaling_3d_scale, Device.pixel_ratio()])


func _process(delta: float) -> void:
	_log_perf(delta)
	_auto_quality(delta)
	if _play_ui_hidden and _hold_start >= 0 and Time.get_ticks_msec() - _hold_start > 800:
		_hold_start = -1
		_set_play_ui_hidden(false)
	_update_music(delta)
	if _titles_wait > 0.0:
		_titles_wait -= delta
		if _titles_wait <= 0.0 and state.match_over:
			_open_titles()
	if _studio:
		return
	# ロビーの間は、うしろに教室(みんな座ってゆるく動く。カメラはゆっくり回る)。GPU を使えないブラウザでは描かない(重いので)
	var in_lobby := lobby.visible
	var show_3d := not in_lobby or lobby.wants_3d()
	if view.visible != show_3d:
		view.set_shown(show_3d)
	view.set_lobby_view(in_lobby and show_3d)
	if in_lobby != _lobby_ui_hidden:
		# (ロビーの間は、ゲームの札やボタンを隠す)
		_lobby_ui_hidden = in_lobby
		_set_ui_tree_visible(hud, not in_lobby and not _play_ui_hidden)
		_set_ui_tree_visible(touch, not in_lobby and not _play_ui_hidden)
	var ts := Time.get_ticks_usec()
	view.heart_enabled = mode != Mode.LOBBY and not lobby.visible
	view.sync(state, delta)
	_perf_sync_us += Time.get_ticks_usec() - ts
	var sync_ms := (Time.get_ticks_usec() - ts) / 1000
	if sync_ms >= 25:
		print("slow sync %dms" % sync_ms)


## ホスト: 参加者1人ずつに、その人が知ってよいお知らせと状態だけを送る
## (手下がだれかは本人にだけ。点が入ったお知らせは送った本人にだけ)
func _send_to_guests(events: Array, delta: float) -> void:
	_snapshot_left -= delta
	var send_snapshot := _snapshot_left <= 0.0
	if send_snapshot:
		_snapshot_left = SNAPSHOT_INTERVAL
	for pid in _peer_actor:
		var id: int = _peer_actor[pid]
		# (本人だけのお知らせ・蜃気楼のニセ(本物が見える人と鬼には送らない))
		var mine := events.filter(func(e: Dictionary) -> bool: return e.get("private_to", id) == id and not (id in e.get("not_for", [])))
		net.send_events(pid, mine)
		var snap: Dictionary = state.snapshot(id) if send_snapshot else {}
		if send_snapshot:
			net.send_snapshot(pid, snap)
		sent_to_guest.emit(pid, mine, snap)


## 自分に届いているスタンプ(3つまで)を、画面の下に送り主つきで並べる
## 夜の教室のフラッシュでまぶしい間か(言葉も見えない)
func _flashed(me: GameState.Actor) -> bool:
	return state.is_night() and state.is_milked(me)


## 人の色(キャラクターの色)
## 自分に届いた言葉の紙飛行機が開いた(1通ずつ): 画面のふちが光る・送った人の名札が光る・音・ふるえる
func _on_card_opened(sender_id: int, kind: String) -> void:
	if WorldView.STAMP_COLORS.has(kind):
		hud.flash_stamp(WorldView.STAMP_COLORS[kind])
	var ovs := view.get_overlay()
	if ovs and sender_id >= 0:
		ovs.flash_tag(sender_id)
	if kind != "":
		view.play_stamp_sound(kind)
	# 対応しているスマホ(主に Android)では短く震える
	Input.vibrate_handheld(150)


## 自分が言葉を送れる立場か(座っている・お手つき・鬼で、鬼が歩いている間)
func _i_can_stamp() -> bool:
	var me := state.get_local_player()
	return me != null and (me.role == GameState.Role.SEATED or me.role == GameState.Role.OUT or me.role == GameState.Role.ONI) \
			and (state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED)


func _actor_color(id: int) -> Color:
	var a := state.get_actor(id)
	return a.color if a else Color.WHITE


## 人の頭のあたりの、画面の上の位置(カメラのうしろにいるときは、画面の下のはし)
func _actor_screen_pos(id: int) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var cam := get_viewport().get_camera_3d()
	if cam == null or state.get_actor(id) == null:
		return Vector2(vp.x * 0.5, vp.y * 0.3)
	var p := view.actor_point(id, 1.2)
	var sp := cam.unproject_position(p)
	if cam.is_position_behind(p):
		sp = Vector2(vp.x - sp.x, vp.y + 40.0)
	return Vector2(clampf(sp.x, 0.0, vp.x), clampf(sp.y, -40.0, vp.y + 40.0))


func _update_my_stamps() -> void:
	var list := []
	var me := state.get_local_player()
	if me and _flashed(me) and state.phase != GameState.Phase.RESULT:
		# フラッシュでまぶしい間は、自分に届いた言葉も見えない(消えるのではなく、見えないだけ)
		hud.set_my_cards_hidden(true)
		return
	hud.set_my_cards_hidden(false)
	# (自分に届いた言葉は、ゲームのルールの言葉(active_stamps)と同じ。鬼が進むと古いものから消えて、また届くようになる。
	#  「いっぱい」の数と、画面に見えているカードの数がいつも同じになるように)
	var mine: Array = state.active_stamps.get(state.local_player_id, [])
	for st in mine.slice(maxi(mine.size() - GameConfig.MY_STAMP_CARDS, 0)):
		list.append({
			"card_id": "%d|%s|%d" % [int(st["sender"]), str(st["kind"]), int(float(st.get("born_angle", 0.0)) * 1000.0)],
			"kind": st["kind"],
			"text": HeadOverlay.stamp_text(state, st["sender"], st["kind"]),
			"sender": HeadOverlay.stamp_who(state, st),
			"sender_id": int(st["sender"]),
			"sender_color": _actor_color(int(st["sender"])),
			"amano": st.get("amano", false),
			"from": _actor_screen_pos(int(st["sender"])),
		})
	hud.show_my_stamps(list)

## 見逃しの演出が終わった(またはタップでとばした): 結果の音と見出し
var _missed_result := {}
## 投票: 自分が入れた人(印を出す。入れ直せる)と、発表の演出
var _my_vote := -1
var _reveal: VoteReveal
## ルールを動かす人(ひとり・ホスト)が、最後に画面を作ったラウンド(発表のあと自動で次のラウンドになったら作り直す)
var _seen_serial := -1


## ルーム主の「発表へ」(投票が始まって5秒たってから押せる)と、発表のあとの「次へ」
func _on_skip_vote() -> void:
	if mode == Mode.GUEST:
		return
	if state.voting_open:
		state.skip_vote()
	elif state.can_go_next():
		# いたずらっ子のラウンドで書き換えがあったら、順位の前にネタばらしの場面(終わったら次のラウンドへ)
		# (蜃気楼のラウンドは、左右の画面のネタばらし)
		if (not state.prank_log.is_empty() or not state.mirage_replay.is_empty()) and _prank_reveal_round != state.round_serial and _tutorial == null:
			_prank_reveal_round = state.round_serial
			state.prank_reveal_on = true
			state.reveal_step = 0
			return
		_on_restart_pressed()


func _on_missed_scene_done() -> void:
	if _missed_result.is_empty():
		return
	var e := _missed_result
	_missed_result = {}
	_play_result_sounds(e)
	_show_result(e)


## 見逃しの演出中は、画面のどこをタップしてもとばせる
func _input(event: InputEvent) -> void:
	# 最初のタップ: Android ではここで全画面になる(UiScale)。そのあとで文字の大きさを決める
	if not UiScale.tapped and ((event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed)):
		UiScale.note_tap()
	_check_ui_hold(event)
	if not view.is_missed_scene_playing():
		return
	var tap: bool = (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if tap:
		# (始まってすぐのタップ(鬼が来て思わず振り向くボタンを押した、など)と、ゲームのボタンの上のタップではとばさない。
		#  前は、思わず押したタップで演出がとんで、動きが出ないことがあった)
		if view.missed_scene_time() < GameConfig.MISSED_SKIP_GRACE:
			return
		var pos: Vector2 = event.position
		for r in touch.visible_button_rects():
			if (r as Rect2).has_point(pos):
				return
		view.skip_missed_scene()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _studio:
		return
	if event.is_action_pressed("hide_ui") and mode != Mode.LOBBY:
		_set_play_ui_hidden(not _play_ui_hidden)
	elif event.is_action_pressed("photo_mode"):
		_open_studio()
	elif event.is_action_pressed("debug_top_camera"):
		view.toggle_top_camera()
		_update_help()
	elif _tutorial and (event.is_action_pressed("restart") or event.is_action_pressed("toggle_role")
			or event.is_action_pressed("debug_finish") or event.is_action_pressed("debug_blackout_next")):
		# チュートリアルの間は、やり直し・役の切りかえなどは使えない(台本が崩れるので)
		return
	elif event.is_action_pressed("back_to_lobby"):
		_on_back_to_lobby_pressed()
	elif event.is_action_pressed("tutorial"):
		if mode == Mode.HOST or mode == Mode.GUEST:
			hud.show_message(tr("チュートリアルは、ひとりのときに遊べます"), Color(0.3, 0.3, 0.3), 1.5)
		else:
			start_tutorial()
	elif event.is_action_pressed("restart"):
		if mode == Mode.GUEST:
			hud.show_message(tr("次へ進むのはホストです"), Color(0.3, 0.3, 0.3), 1.2)
		elif mode != Mode.LOBBY:
			_on_restart_pressed()
	elif event.is_action_pressed("toggle_role"):
		if mode != Mode.SOLO:
			hud.show_message(tr("オンラインでは、鬼は負けた人がやります"), Color(0.3, 0.3, 0.3), 1.5)
			return
		# 最初の鬼を自分にするかどうかを切りかえて、新しい試合を始める
		_player_is_oni = not _player_is_oni
		_start_round()
		hud.show_message(tr("あなたが鬼で新しい試合") if _player_is_oni else tr("座る側で新しい試合"), Color(0.3, 0.3, 0.3), 1.2)
	elif event.is_action_pressed("toggle_personality"):
		Profile.load_saved()
		Profile.show_personality = not Profile.show_personality
		Profile.save()
		_build_view()
	elif event.is_action_pressed("debug_finish"):
		# 確認用(ひとりのときだけ): いまのラウンドをすぐ「見逃し」で終わらせて、結果カードを見る
		if mode == Mode.SOLO and state.phase != GameState.Phase.RESULT and state.phase != GameState.Phase.CHASE:
			var loser := state.get_actor_at_seat(maxi(state.drop_target_seat, 0))
			if loser:
				state._finish(state.oni_id, loser.id, "missed")
	elif event.is_action_pressed("toggle_language"):
		set_language(Locale.next_language())
	elif event.is_action_pressed("debug_blackout_next"):
		# 開発用: 次のラウンドを停電にする(ひとり・ホストのとき)
		if mode == Mode.SOLO or mode == Mode.HOST:
			state.blackout_round = state.round_index + 1
			hud.show_message(tr("次のラウンドは停電"), Color(0.15, 0.15, 0.35), 1.5)
	elif event.is_action_pressed("debug_milk"):
		# 確認用(ひとりのときだけ): 自分に牛乳をかけて、白い画面を見る
		var me := state.get_local_player()
		if mode == Mode.SOLO and me and me.role == GameState.Role.SEATED:
			me.milk_angle = state.oni_angle
	elif event.is_action_pressed("debug_slip"):
		view.debug_slip_all()
	elif event.is_action_pressed("sound_test"):
		view.play_test_beep()
	elif event.is_action_pressed("quit"):
		get_tree().quit()
	else:
		for i in Stamps.ALL.size():
			# (1・2・3キーは、鬼のときも。鬼は Z・X・C でも)
			if event.is_action_pressed("stamp_%d" % i):
				_send_stamp(Stamps.ALL[i])
				return
			if _i_am_oni() and event.is_action_pressed("oni_stamp_%d" % i):
				_send_stamp(Stamps.ALL[i])
				return
		# 追いかけっこで走っているとき: 操作はスティックだけ(タップしても何もしない)
		if state.is_runner(state.get_local_player()):
			return
		# 画面に映っている人をタップ/クリックすると、スタンプを送る相手になる
		var pos := Vector2(-1, -1)
		if event is InputEventScreenTouch and event.pressed:
			pos = event.position
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pos = event.position
		if pos.x >= 0.0:
			_on_tap(pos)


## 「次へ・やり直し」: 勝敗が出ていれば次のラウンドへ、試合が終わっていれば新しい試合、
## ラウンドの途中なら、そのラウンドをやり直す
func _on_restart_pressed() -> void:
	if state.match_over:
		_start_round()
	elif state.phase == GameState.Phase.RESULT and (state.voting_open or state.vote_wait > 0.0):
		# (確認用のキー: 投票をすぐ締めきって発表へ)
		state.close_vote()
	elif state.phase == GameState.Phase.RESULT:
		if state.next_round():
			_refresh_round()
			# (順位の一覧を出すときは、次のラウンドのお知らせは一覧の下に書いてある)
			if not _standings_this_round:
				hud.announce_message(tr("ラウンド %d: %s") % [state.round_index + 1, state.item_name()], Color(0.3, 0.3, 0.3), 2.0)
		else:
			_show_match_result()
	else:
		state.restart_round()
		_refresh_round()


## 試合が終わった: 順位のカード(1位に★)を見せてから、称号の発表(TitleReveal)。
## ホストは next_round と match_over のお知らせの両方から呼ばれるので、1試合に1回だけ
var _title_reveal: TitleReveal
var _titles_wait := -1.0
var _match_shown_serial := -1


func _show_match_result() -> void:
	if _match_shown_serial == state.round_serial:
		return
	_match_shown_serial = state.round_serial
	# (いたずらっ子・蜃気楼のネタばらしが残っていたら、ボタンごとすぐ消す)
	if _prank_reveal and is_instance_valid(_prank_reveal):
		if _prank_reveal.has_method("close"):
			_prank_reveal.close()
		_prank_reveal.queue_free()
	_prank_reveal = null
	# 手下の発表の表示(投票の矢印・指マーク・「だましきった!」などの吹き出し・スポットライト)は、ここで全部消す
	if _reveal and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = null
	view.set_vote_view(false)
	var ids := state.scores.keys()
	ids.sort_custom(func(a, b): return state.scores[a] > state.scores[b])
	var rows := []
	var ranks := GameState.dense_ranks(state.scores)
	var top_name := ""
	for i in ids.size():
		var rank: int = ranks[ids[i]]
		if rank == 1 and top_name == "":
			top_name = _name(ids[i])
		var row := _score_row_for(ids[i], state.scores, false)
		row["mark"] = "★" if rank == 1 else tr("%d位") % rank
		row["place"] = rank
		row["title_id"] = ids[i]
		rows.append(row)
	hud.hide_message()
	# 試合の終わりの演出(試合終了 → 表彰台 → 称号発表 → 記念写真。TitleReveal)を、そのまま始める
	_title_rows = rows
	_open_titles()


var _title_rows: Array = []
## 参加者: ホストが決めた称号が届いたか(届くまでは「試合終了!」のまま待つ)
var _titles_known := false


## 称号の発表を始める(点数のカードと入れかえ)
func _open_titles() -> void:
	_close_titles()
	hud.hide_result_card()
	hud.hide_message()
	if _reveal and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = null
	_title_reveal = TitleReveal.new()
	add_child(_title_reveal)
	# 次の舞台: はじめは今遊んだ舞台(そのまま押せば同じ舞台)。選べるのはルーム主(ひとりなら自分)だけ
	if mode != Mode.GUEST:
		state.next_stage = state.stage
	_title_reveal.show_lobby_button = mode == Mode.SOLO
	if mode == Mode.GUEST:
		# (称号がまだ届いていなければ、届くまで「試合終了!」のまま待つ)
		_title_reveal.awards_pending = not _titles_known
		_title_reveal.setup(view, state, _title_rows, state.titles, "", tr("ホストが次の試合を始めるのを待っています…"))
	else:
		_title_reveal.setup(view, state, _title_rows, state.titles, tr("もう一度あそぶ ▶"), "")
	_title_reveal.next_pressed.connect(hud._press_next)
	_title_reveal.stage_changed.connect(func(choice: String) -> void:
		if mode != Mode.GUEST:
			state.next_stage = choice)
	_title_reveal.lobby_pressed.connect(back_to_lobby)
	# 次の試合のラウンド数(ルーム主)と「鬼やりたい!🙋」(みんな。ひとりなら「最初に鬼をやる」)
	_title_reveal.rounds_changed.connect(func(n: int) -> void:
		if mode != Mode.GUEST:
			state.next_rounds = n)
	_title_reveal.oni_want_pressed.connect(_toggle_oni_want)
	# ルーム主の「スキップ」: 全員が記念写真へ(お知らせで参加者にも送る)
	_title_reveal.skip_pressed.connect(func() -> void:
		if mode != Mode.GUEST:
			state.ending_step = maxi(state.ending_step, _title_reveal.photo_pos())
			state.events.append({"type": "ending_skip"}))
	# ホストがタップで次の場面へ進めた: 参加者の画面も同じ場面へ(状態といっしょに届く)
	_title_reveal.advanced.connect(func(p: int) -> void:
		if mode != Mode.GUEST:
			state.ending_step = maxi(state.ending_step, p))
	# 称号発表と記念写真の間は、ゲームのボタンや札を隠す(スクショがきれいに撮れるように)
	_set_ui_tree_visible(hud, false)
	_set_ui_tree_visible(touch, false)


func _close_titles() -> void:
	_titles_wait = -1.0
	if _title_reveal and is_instance_valid(_title_reveal):
		_title_reveal.queue_free()
		_set_ui_tree_visible(hud, not _play_ui_hidden)
		_set_ui_tree_visible(touch, not _play_ui_hidden)
	_title_reveal = null
	view.ceremony_end()


# --- 投票の前の「振り返り」(VoteRecap)。ラウンドごとに1回。チュートリアルでは出さない ---
var _recap: VoteRecap
var _recap_round := -1


func _recap_running() -> bool:
	return _recap != null and is_instance_valid(_recap) and _recap.is_running()


func _update_recap(voting: bool) -> void:
	if not voting:
		if _recap and is_instance_valid(_recap):
			_recap.queue_free()
		_recap = null
		return
	if _recap != null or _recap_round == state.round_serial or _tutorial != null:
		return
	_recap_round = state.round_serial
	_recap = VoteRecap.new()
	add_child(_recap)
	_recap.setup(state, view, hud)
	# (ルールを動かす人: 振り返りの間は、全員が投票しても発表に進まない)
	if mode != Mode.GUEST:
		state.vote_recap_hold = _recap.total_time()


# --- いたずらっ子のネタばらし(PrankReveal)。「次へ」のあと、順位の一覧の前に、みんなの画面で ---
## ネタばらし(PrankReveal または MirageReveal)
var _prank_reveal: CanvasLayer
var _prank_reveal_round := -1


func _update_prank_reveal() -> void:
	var want := state.prank_reveal_on and state.phase == GameState.Phase.RESULT
	if not want:
		if _prank_reveal and is_instance_valid(_prank_reveal):
			_prank_reveal.queue_free()
		_prank_reveal = null
		return
	if _prank_reveal != null:
		return
	# (投票の結果の矢印・「+1」「手下!」などは全部消してから)
	if _reveal and is_instance_valid(_reveal):
		_reveal.queue_free()
	_reveal = null
	hud.set_vote_ui(false)
	hud.set_next_ui(false, false)
	hud.set_caption("")
	_prank_reveal = PrankReveal.new() if not state.prank_log.is_empty() else MirageReveal.new()
	# (オンライン: 「次へ」「スキップ」はホストだけ。参加者の画面はホストに合わせて進む)
	_prank_reveal.controller = mode != Mode.GUEST
	add_child(_prank_reveal)
	_prank_reveal.setup(state, view, hud)
	_prank_reveal.finished.connect(_on_prank_reveal_done)
	_prank_reveal.advanced.connect(func(step: int) -> void:
		if mode != Mode.GUEST:
			state.reveal_step = step)


## ネタばらしが終わった(ホスト・ひとりの「次へ」「スキップ」): 次のラウンドへ。参加者の画面は、ホストが終えると消える
func _on_prank_reveal_done() -> void:
	if mode == Mode.GUEST or not state.prank_reveal_on:
		return
	_end_prank_reveal()


## オンライン: 「次へ」「スキップ」「発表へ」を押せるのはホストだけ。参加者の画面はホストに合わせて進む
## (ネタばらしは state.reveal_step、試合の終わりの演出は state.ending_step。状態といっしょに届く)。
## ホストが押さないまま host_next_timeout 秒たったら、自動で次へ(GameConfig.HOST_NEXT_TIMEOUT。テストでは短くする)
var host_next_timeout := GameConfig.HOST_NEXT_TIMEOUT
var _pace_key := ""
var _pace_t := 0.0


func _update_host_pace(voting: bool, delta: float) -> void:
	var rv_on := _prank_reveal != null and is_instance_valid(_prank_reveal)
	if mode == Mode.GUEST:
		if rv_on:
			_prank_reveal.follow(state.reveal_step)
		if _title_reveal and is_instance_valid(_title_reveal):
			_title_reveal.follow(state.ending_step)
		return
	if mode != Mode.HOST:
		_pace_key = ""
		return
	# 試合の終わりの演出: ホストの画面が自動で進んだ場面も送る(参加者の画面も同じ順番・同じタイミングで進む)
	if _title_reveal and is_instance_valid(_title_reveal):
		state.ending_step = maxi(state.ending_step, _title_reveal.pos())
	# (いま、ホストのどのボタンを待っているか。変わったら数え直す)
	var key := ""
	if rv_on and _prank_reveal.is_running() and _prank_reveal.waiting_next():
		key = "reveal:%d:%d" % [state.round_serial, _prank_reveal.step()]
	elif voting and not _recap_running() and state.can_skip_vote():
		key = "vote:%d" % state.round_serial
	elif state.can_go_next() and _tutorial == null:
		key = "next:%d" % state.round_serial
	if key != _pace_key:
		_pace_key = key
		_pace_t = 0.0
	if key == "":
		return
	_pace_t += delta
	if _pace_t < host_next_timeout:
		return
	_pace_key = ""
	_pace_t = 0.0
	if key.begins_with("reveal"):
		_prank_reveal.advance()
	else:
		# (投票の「発表へ」と、発表のあとの「次へ」は同じボタン)
		_on_skip_vote()


## 今ホストのボタンを待っている秒数(テスト用)
func host_pace_time() -> float:
	return _pace_t


func _end_prank_reveal() -> void:
	state.prank_reveal_on = false
	if state.phase == GameState.Phase.RESULT and not state.match_over:
		_on_restart_pressed()


# --- 投票の証拠: このラウンドで「だれが、大事な人に、何と言ったか」 ---
var _evidence_on := false
var _evidence_sig := ""


## 投票と発表の間は、ラウンドの場面を再現する(WorldView.set_vote_view)。いつもの左上の札は隠す。
## 投票の間: 落とされた人・お手つきの人の足もとを光らせ、頭のすぐ上に「大事な時間」に届いた言葉を出す。
## 発表(票の矢印)が始まったら、言葉と足もとの光はふっと消す。本当かウソかは出さない(プレイヤーが見比べて考える)
func _update_evidence(voting: bool, revealing: bool) -> void:
	var ov := view.get_overlay()
	hud.set_vote_screen(voting or revealing)
	if ov and voting:
		ov.set_item_mark(view.vote_item_top())
	if not voting:
		if _evidence_on:
			_evidence_on = false
			_evidence_sig = ""
			if ov:
				ov.set_vote_evidence(false)
		return
	var keys := state.evidence_key_ids()
	var sig := "%s|%d" % [str(keys), state.stamp_log.size()]
	if _evidence_on and sig == _evidence_sig:
		return
	_evidence_on = true
	_evidence_sig = sig
	if ov:
		ov.set_vote_evidence(true, HeadOverlay.evidence_bubbles(state), view.vote_item_top(), state.round_otetsuki)


## 投票の発表が終わったら、蜃気楼のネタばらしを短く(本物が見えていた人)。いたずらっ子は「次へ」のあとの場面(PrankReveal)で
var _spoiler_round := -1


func _show_spoiler() -> void:
	# (蜃気楼のネタばらしは、「次へ」のあとの左右の画面(MirageReveal)で。文字だけのネタばらしはやめた)
	_spoiler_round = state.round_serial


func _ev_name(id: int) -> String:
	return HeadOverlay.evidence_name(state, id)


## はじめて心臓の音を聞いたときだけ、意味を小さく説明する(端末に覚えておく。2回目からは出さない)
func _on_heart_started() -> void:
	if Profile.heart_hint or _tutorial != null or not GameConfig.HEART_ENABLED:
		return
	Profile.heart_hint = true
	Profile.save()
	hud.set_caption(tr("ドクン…うしろを鬼が通っている!"), GameConfig.HEART_HINT_TIME)


# --- 点数は「必要な場面だけ」(GameConfig.SHOW_*)。全員の点数を常に出すことはしない ---

## 順位(同じ点なら同じ順位、次の順位はつめる。GameState.dense_ranks): id -> 順位
func _ranks_of(scores: Dictionary) -> Dictionary:
	var sc := {}
	for a in state.actors:
		sc[a.id] = int(scores.get(a.id, 0))
	return GameState.dense_ranks(sc)


## ラウンドの合間: 順位と点数の一覧を少しだけ(前のラウンドから上がった人↑・下がった人↓)。最初のラウンドとチュートリアルでは出さない
var _standings_this_round := false
## このラウンドで自分が点をもらった理由(「catを助けた +1」など。ラウンドの合間の順位に小さく出す)
var _round_notes: Array = []


func _show_round_standings(prev_scores: Dictionary) -> void:
	_standings_this_round = false
	if not GameConfig.SHOW_ROUND_STANDINGS or state.round_index <= 0 or _tutorial != null or state.match_over:
		return
	_standings_this_round = true
	var now := _ranks_of(state.scores)
	# (前の点数がみんな0点(最初のラウンドのあと)のときは、↑↓をつけない。みんな同点の1位からの比べになるので)
	var any_prev := false
	for v in prev_scores.values():
		if int(v) != 0:
			any_prev = true
	var before := _ranks_of(prev_scores) if any_prev else now
	var ids := []
	for a in state.actors:
		ids.append(a.id)
	# (前のラウンドの並び。上がった人の行が、下から上へ入れかわる動きのため)
	var prev_ids := ids.duplicate()
	prev_ids.sort_custom(func(x, y): return int(prev_scores.get(x, 0)) > int(prev_scores.get(y, 0)))
	ids.sort_custom(func(x, y): return int(state.scores.get(x, 0)) > int(state.scores.get(y, 0)))
	var rows := []
	var me_id := state.local_player_id
	for id in ids:
		var a := state.get_actor(id)
		var move := signi(int(before.get(id, now[id])) - int(now[id]))
		var row := {"rank": now[id], "name": tr("あなた") if id == me_id else Locale.actor_name(a.display_name),
				"score": int(state.scores.get(id, 0)), "move": move, "me": id == me_id, "color": a.color,
				"prev_index": prev_ids.find(id) if any_prev else ids.find(id)}
		# 最終ラウンドの前: 自分の行の横に「1位まであと〇点!」(自分が1位なら「2位と〇点差!」)
		if id == me_id and state.is_final_round():
			var mine := int(state.scores.get(id, 0))
			if int(now[id]) == 1:
				var second: int = -1000000
				for o in ids:
					if o != id:
						second = maxi(second, int(state.scores.get(o, 0)))
				if second > -1000000:
					row["gap"] = tr("2位と%d点差!") % (mine - second)
			else:
				row["gap"] = tr("1位まであと%d点!") % (int(state.scores.get(ids[0], 0)) - mine)
		rows.append(row)
	var sub := tr("次は ラウンド %d: %s") % [state.round_index + 1, state.item_name()]
	if not _round_notes.is_empty():
		sub = tr("あなた: %s") % tr("、").join(_round_notes) + "\n" + sub
	hud.show_standings(tr("ここまでの順位"), rows, sub, GameConfig.ROUND_STANDINGS_TIME)


## プレイ中の点数の手がかり: 1位の人の名札に👑・右上に自分の順位・言葉を送る相手を選んでいる間だけ名札に点数。
## どれも、そのラウンドが始まったときの点数で出す(途中の「だました」の点で、手下が分からないように)
func _update_score_hints() -> void:
	var ov := view.get_overlay()
	var playing := state.phase != GameState.Phase.RESULT and mode != Mode.LOBBY and _tutorial == null
	var sc := _round_start_scores
	var top := 0
	for a in state.actors:
		top = maxi(top, int(sc.get(a.id, 0)))
	var leaders := []
	if GameConfig.SHOW_LEADER_CROWN and playing and top > 0:
		for a in state.actors:
			if int(sc.get(a.id, 0)) == top:
				leaders.append(a.id)
	if ov:
		ov.set_leaders(leaders)
		var picking := {}
		if GameConfig.SHOW_SCORES_WHEN_PICKING and _stamp_target >= 0:
			for a in state.actors:
				if a.id != state.local_player_id:
					picking[a.id] = int(sc.get(a.id, 0))
		ov.set_tag_scores(picking)
	var rank_text := ""
	if GameConfig.SHOW_MY_RANK and playing and top > 0:
		var r := int(_ranks_of(sc).get(state.local_player_id, 0))
		rank_text = tr("%d位") % r
	hud.set_my_rank(rank_text)


## 結果カードの1行。delta: このラウンドで増えた分も出すか
func _score_row_for(id: int, scores: Dictionary, delta: bool) -> Dictionary:
	var a := state.get_actor(id)
	var n: String = tr("あなた") if id == state.local_player_id else (Locale.actor_name(a.display_name) if a else "?")
	var sc: int = scores.get(id, 0)
	return {
		"name": n,
		"color": a.color if a else Color.WHITE,
		"score": sc,
		"delta": sc - int(_round_start_scores.get(id, sc)) if delta else 0,
		"me": id == state.local_player_id,
	}


## 遊んでいる画面の UI を全部消す(撮影用: スクリーンショット・紹介動画)。見た目だけで、ゲームの進行は変わらない。
## PC は H キー、スマホは⚙メニューから。消している間は、画面を長押し(0.8秒)すると戻る
var _play_ui_hidden := false
var _hold_start := -1
var _hold_pos := Vector2.ZERO


func _set_play_ui_hidden(v: bool) -> void:
	_play_ui_hidden = v
	_set_ui_tree_visible(hud, not v)
	_set_ui_tree_visible(touch, not v)
	if _reveal and is_instance_valid(_reveal):
		_reveal.visible = not v
	var ov := view.get_overlay()
	if ov:
		ov.visible = not v
	if v:
		touch.close_menu()


## CanvasLayer を、中に入っている CanvasLayer(上に重ねる札など)もまとめて出す/隠す
## (CanvasLayer の visible は、中の CanvasLayer には効かないので)
func _set_ui_tree_visible(layer: CanvasLayer, v: bool) -> void:
	layer.visible = v
	for c in layer.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = v


## UI を消している間の長押し(スマホで戻すため)
func _check_ui_hold(event: InputEvent) -> void:
	if not _play_ui_hidden:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		_hold_start = Time.get_ticks_msec() if t.pressed else -1
		_hold_pos = t.position
	elif event is InputEventScreenDrag and _hold_start >= 0:
		if (event as InputEventScreenDrag).position.distance_to(_hold_pos) > 30.0:
			_hold_start = -1


## 撮影モードを開く(ゲームは止まる)。オンライン対戦中は、ほかの人のゲームも止まってしまうので開かない
func _open_studio() -> void:
	if _studio or not GameConfig.SHOW_PHOTO_MODE:
		return
	if mode == Mode.HOST or mode == Mode.GUEST:
		hud.show_message(tr("撮影モードは、ひとりで遊ぶときだけ"), Color(0.3, 0.3, 0.3), 1.5)
		return
	_close_picker()
	_studio = PhotoStudio.new()
	add_child(_studio)
	_studio.closed.connect(_close_studio)
	view.set_shown(false)
	_set_ui_tree_visible(hud, false)
	_set_ui_tree_visible(touch, false)
	if _reveal and is_instance_valid(_reveal):
		_reveal.visible = false
	if _title_reveal and is_instance_valid(_title_reveal):
		_title_reveal.visible = false
	_lobby_was_visible = lobby.visible
	lobby.visible = false


func _close_studio() -> void:
	if _studio == null:
		return
	_studio.queue_free()
	_studio = null
	view.set_shown(true)
	_set_ui_tree_visible(hud, not _play_ui_hidden)
	_set_ui_tree_visible(touch, not _play_ui_hidden)
	if _reveal and is_instance_valid(_reveal):
		_reveal.visible = not _play_ui_hidden
	if _title_reveal and is_instance_valid(_title_reveal):
		_title_reveal.visible = true
	lobby.visible = _lobby_was_visible


## 画面をタップした: スタンプの選択肢を押した/人(か名札)をタップした/外をタップした
func _on_tap(pos: Vector2) -> void:
	var ov := view.get_overlay()
	if ov == null:
		return
	# ラウンドの合間の順位の一覧は、タップで早く閉じる(そのタップはほかに使わない)
	if hud.is_standings_open():
		hud.hide_standings()
		return
	# 手下を当てる投票: 人(か名札)をタップすると、その人に投票(全員がそろうまで入れ直せる)
	if state.phase == GameState.Phase.RESULT:
		# 振り返りの演出の間のタップは、早送りだけ(投票にはしない)
		if _recap_running():
			_recap.skip()
			# (早送りしたら、全員が投票していればすぐ発表に進めるように)
			if mode != Mode.GUEST:
				state.vote_recap_hold = minf(state.vote_recap_hold, state.vote_elapsed)
			return
		var me_id := state.local_player_id
		if state.voting_open and state.can_vote(me_id):
			var vid := ov.tag_hit(pos)
			if vid < 0:
				vid = view.pick_any_actor(state, pos)
			if vid in state.vote_candidates(me_id):
				_my_vote = vid
				AudioDirector.click()
				cmds.cast_vote(me_id, vid)
		return
	# 下のまん中の言葉のボタン
	var kind := hud.send_panel_hit(pos)
	if kind == "close":
		AudioDirector.click()
		_close_picker()
		return
	if kind != "":
		_send_stamp(kind)
		return
	if hud.send_panel_contains(pos):
		return # ボタンのすき間: 何もしない
	var id := ov.tag_hit(pos)
	if id < 0:
		id = view.pick_actor_at(state, pos)
	# 鬼が牛乳ボタンを押したあと(「えいっ」): タップした座っている人にかける(スタンプは出さない)
	if _milk_aiming:
		if _tutorial and not _tutorial.allows_milk():
			return
		if id >= 0 and state.can_milk(id):
			cmds.oni_milk(state.local_player_id, id)
			_milk_aiming = false
		return
	if _stamp_target >= 0:
		# 選んでいるときは、同じ人か外をタップしたら閉じる。ほかの人なら、その人を選び直す
		var was := _stamp_target
		_close_picker()
		if id == was or id < 0:
			return
	if id < 0:
		return
	# チュートリアル中は、言われた人にだけ送れる
	if _tutorial and not _tutorial.allows_stamp_target(id):
		return
	# 送れない相手(8人のときの両どなり・このラウンド送った人)は、タップしても何もしない(名札が薄い)
	var why := state.stamp_block_reason(state.local_player_id, id)
	if why != "" and why != "full":
		return
	# 足もとが光り、頭の上に「送る相手」の印。下のまん中に「◯◯に送る」と3つの言葉
	_stamp_target = id
	_picker_opened = Time.get_ticks_msec()
	ov.set_send_target(id)
	_open_send_bar(id)


## 言語を切りかえる(ロビーの言語ボタン・⚙メニューから)。端末に保存し、画面の文字を作り直す
func set_language(lang: String) -> void:
	Profile.lang = lang
	Profile.save()
	Locale.setup(lang)
	lobby.refresh_texts()
	touch.refresh_texts()
	UiStyle.refit_all()
	if mode != Mode.LOBBY:
		_apply_stamp_words()
		if mode == Mode.GUEST:
			net.send_profile(Profile.to_dict())
		_build_view()
		_update_help()


## スタンプの言葉を状態に入れる(ひとり・ホストだけ。参加者の分はロビーで届いた言葉を、もう一度チェックして使う)。
## new_match: 試合の初めだけ、言葉(シャッフルの番号・自作の言葉)を決める。試合の途中では変えない。
## 決めたら、次の試合の言葉を引いておく(ロビーに出る。自作の言葉を入れている人は引き直さない)
func _apply_stamp_words(new_match: bool = false) -> void:
	if mode != Mode.GUEST:
		var me := state.local_player_id
		if new_match:
			state.stamp_words[me] = Profile.stamp_words.duplicate()
			state.stamp_picks[me] = Profile.stamp_pick.duplicate()
			for pid in _peer_actor:
				var prof: Dictionary = _peer_profile.get(pid, {})
				state.stamp_words[_peer_actor[pid]] = Profile.clean_words(prof.get("words", {}))
				state.stamp_picks[_peer_actor[pid]] = Texts.clean_pick(prof.get("pick", {}))
			Profile.roll_next_words()
			lobby.refresh_texts()
		state.stamp_langs[me] = Locale.current()
		for pid in _peer_actor:
			var prof2: Dictionary = _peer_profile.get(pid, {})
			state.stamp_langs[_peer_actor[pid]] = Locale.pick(str(prof2.get("lang", "")))
	_update_send_words()


## 送るボタンの言葉: この試合の自分の言葉(自作の言葉があればそれ、なければシャッフルの言葉)
func _update_send_words() -> void:
	var me := state.local_player_id
	var custom: Dictionary = state.stamp_words.get(me, {})
	var pick: Dictionary = state.stamp_picks.get(me, Profile.stamp_pick)
	var words := {}
	for kind in Stamps.ALL:
		var w := str(custom.get(kind, ""))
		words[kind] = w if w != "" else Texts.stamp_word(kind, int(pick.get(kind, 0)))
	hud.set_send_words(words)


## 鬼の牛乳: ボタンを押すと「えいっ」(相手を選ぶ)になり、もう一度押すとやめる。
## 牛乳がなくなった・追いかけっこになったなどで、選ぶのをやめる
func _update_milk() -> void:
	var usable := _i_am_oni() and state.milk_left > 0 \
			and (state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED)
	if _milk_aiming and not usable:
		_milk_aiming = false
	if usable and Input.is_action_just_pressed("oni_milk"):
		_milk_aiming = not _milk_aiming
		if _milk_aiming:
			_close_picker()
			hud.show_message(tr("かける人をタップ!"), Color(0.3, 0.45, 0.7), 1.0)
	view.set_milk_aim(_milk_aiming)


## 言葉を送るバーを出す: 画面の下の、右下のボタン(振り向く・落とす)とスティックにかからない場所
func _open_send_bar(id: int) -> void:
	var vp := get_viewport().get_visible_rect().size
	var left := 0.0
	var right := vp.x
	for r in touch.visible_button_rects():
		if r.end.y < vp.y - 160.0:
			continue
		if r.get_center().x > vp.x * 0.5:
			right = minf(right, r.position.x)
		else:
			left = maxf(left, r.end.x)
	hud.open_send_panel(_short_name(id), left, right)


## 言葉を送るバーを開いてから(ミリ秒)。何もしないまま PICKER_TIMEOUT 秒たったら閉じる
var _picker_opened := 0
const PICKER_TIMEOUT := 3.0


func _close_picker() -> void:
	_stamp_target = -1
	hud.close_send_panel()
	var ov := view.get_overlay()
	if ov:
		ov.set_send_target(-1)


func _send_stamp(kind: String) -> void:
	if _stamp_target < 0:
		return
	if _tutorial and not (_tutorial.allows_stamp_target(_stamp_target) and _tutorial.allows_stamp_kind(kind)):
		return
	# 先生が見ている間は送れない: 先生が「しーっ!」(バーは開いたまま。よそ見のすきに送れる)
	if state.teacher_blocks(state.local_player_id):
		view.teacher_shh()
		return
	cmds.send_stamp(state.local_player_id, _stamp_target, kind)
	# 押したときの短い効果音
	view.play_stamp_sound(kind)
	# 同じ相手には1ラウンド1回なので、送ったら閉じる
	_close_picker()


func _show_event(e: Dictionary) -> void:
	var me := state.local_player_id
	if e.get("private_to", me) != me or me in e.get("not_for", []):
		return # ほかの人だけが知るお知らせ(ホストの画面でも出さない)
	match e.get("type"):
		"pranked":
			# いたずらっ子に自分の言葉を書き換えられた(本人だけ): 演出が終わったら知らせる
			var total := GameConfig.PRANK_FLY_IN + GameConfig.PRANK_ERASE + GameConfig.PRANK_WRITE + GameConfig.PRANK_FLY_OUT
			var text := tr("いたずらっ子が、あなたの『%s』を『%s』に書き換えたよ!(%sに届いた)") % [
					HeadOverlay.stamp_text(state, me, str(e["orig"])), HeadOverlay.stamp_text(state, me, str(e["flipped"])),
					_short_name(int(e["target"]))]
			# (長い文なので、画面の幅に収まる下の字幕で)
			get_tree().create_timer(total).timeout.connect(func() -> void: hud.set_caption(text, 3.0))
		"minion":
			if e["actor"] == me:
				hud.show_popup_card(tr("あなたは鬼の手下!"), [tr("だまして +1点"), tr("鬼が勝てば +2点")],
						Color(0.55, 0.2, 0.7), tr("ほかの人にはないしょだよ"), 3.0)
		"minion_count":
			if int(e["count"]) >= 2:
				hud.show_message(tr("今回は手下が2人!\n(だれかはひみつ)"), Color(0.55, 0.2, 0.7), 2.2)
		"vote_start":
			_my_vote = -1
		"vote_result":
			# 発表: 票が飛ぶ → ため → 手下にスポットライト → 点数(このあと自動で次のラウンドへ)
			_my_vote = -1
			if _reveal and is_instance_valid(_reveal):
				_reveal.queue_free()
			_reveal = VoteReveal.new()
			add_child(_reveal)
			_reveal.setup(state, e, view, view.get_overlay())
			# 自分に点が入ったら、点数が出るころに理由のふきだし(手下を当てた・手下でだましきった)
			var at := GameConfig.REVEAL_ARROWS_TIME + GameConfig.REVEAL_DRUM_TIME + GameConfig.REVEAL_SHOW_TIME
			if me in (e.get("correct", []) as Array):
				get_tree().create_timer(at).timeout.connect(func() -> void:
					hud.score_pop(HudPoints.text(GameConfig.SCORE_VOTE_CORRECT * state.score_mult(), state.score_mult()), Color(0.1, 0.6, 0.4), tr("手下を当てた!")))
			if me in (e.get("fooled", []) as Array):
				get_tree().create_timer(at).timeout.connect(func() -> void:
					hud.score_pop(HudPoints.text(GameConfig.SCORE_MINION_FOOLED * state.score_mult(), state.score_mult()), Color(0.6, 0.3, 0.8), tr("だましきった!")))
			_update_help()
		"stamp":
			pass # (自分に届いた言葉の光・音・ふるえは、紙飛行機が開いたとき: _on_card_opened)
		"helped":
			if e["sender"] == me:
				# (画面の真ん中には出さず、上の点数の横に小さく「+1」。だれを助けたかは、ラウンドの合間の順位のときに)
				_update_help()
				hud.score_pop(HudPoints.text(int(e["points"]), state.score_mult()), Color(0.1, 0.6, 0.4), tr("%sを助けた!") % _name(e["target"]))
				_round_notes.append(tr("%sを助けた +%d") % [_name(e["target"]), int(e["points"])])
		"deceived":
			if e["sender"] == me:
				_update_help()
				hud.score_pop(HudPoints.text(int(e["points"]), state.score_mult()), Color(0.6, 0.3, 0.8), tr("だました!"))
				_round_notes.append(tr("%sをだました +%d") % [_name(e["target"]), int(e["points"])])
		"stamp_blocked":
			if e["sender"] == me:
				var why := {
					"neighbor": tr("となりの人には送れない"),
					"already": tr("この人には、このラウンドもう送った"),
					"full": tr("この人はスタンプがいっぱい(%d つ)\n鬼が進むと空く。また送れるよ") % GameConfig.STAMP_SLOTS,
					"teacher": tr("しーっ! 先生が見ている"),
				}
				if e.get("reason", "") == "teacher":
					view.teacher_shh()
				else:
					hud.show_message(why.get(e.get("reason", ""), tr("いまは送れない")), Color(0.3, 0.3, 0.3), 1.4)
		"dropped":
			_last_sound = "本物"
		"rustle":
			_last_sound = "ニセ"
		"banana":
			var who := tr("あなた") if e["sender"] == me else _name(e["sender"])
			var whom := tr("鬼") if e["target"] == state.oni_id else tr("追う人")
			if e["target"] == me:
				whom = tr("あなた")
			hud.show_top_message(tr("%s が %s にバナナ!") % [who, whom], Color(0.85, 0.7, 0.0), 1.2)
		"slip":
			hud.show_top_message(tr("つるっ! %s が転んだ") % (tr("あなた") if e["actor"] == me else _name(e["actor"])), Color(0.85, 0.7, 0.0), 1.2)
		"no_looks":
			if e["actor"] == me and _tutorial:
				# チュートリアル: 「拾おう」と言うまでは振り向けない
				hud.show_message(tr("まだだよ!みんなの言葉を待とう"), Color(0.3, 0.3, 0.3), 1.2)
			elif e["actor"] == me:
				hud.show_message(tr("もう振り向けない!\n(1ラウンド%d回まで)") % GameConfig.LOOKS_PER_ROUND, Color(0.3, 0.3, 0.3), 1.2)
		"drop_failed":
			if e["actor"] == me:
				var empty: bool = e.get("reason", "") == "empty"
				hud.show_message(tr("空いた席には落とせない") if empty else tr("席と席のまん中では落とせない"), Color(0.3, 0.3, 0.3), 1.0)
		"milk_failed":
			if e["actor"] == me:
				hud.show_message(tr("かける人をタップしてね"), Color(0.3, 0.3, 0.3), 1.0)
		"milk":
			if state.stage == "night":
				# 夜の教室: カメラのフラッシュ
				if e["target"] == me:
					hud.show_top_message(tr("フラッシュでまぶしい!"), Color(0.3, 0.45, 0.7), 1.2)
				elif e["sender"] == me:
					hud.show_top_message(tr("%s をパシャッ!") % _name(e["target"]), Color(0.3, 0.45, 0.7), 1.0)
			elif e["target"] == me:
				hud.show_top_message(tr("水鉄砲でかけられた!") if state.stage == "beach" else tr("黒板消しでポンポンされた!"), Color(0.3, 0.45, 0.7), 1.2)
			elif e["sender"] == me:
				hud.show_top_message((tr("%s に水鉄砲!") if state.stage == "beach" else tr("%s を黒板消しでポンポン!")) % _name(e["target"]), Color(0.3, 0.45, 0.7), 1.0)
		"out":
			if e["actor"] == me:
				# ハズレ: 「ガーン!」(画面のゆれと音は WorldView)。そのあと、どうなったかの説明
				hud.show_banner(tr("ガーン!"), Color("6EA8F0"), 0.9)
				# 自分の顔のアップと崩れ落ちるところを見せてから、説明を出す
				get_tree().create_timer(1.6).timeout.connect(func() -> void:
					hud.show_message(tr("お手つき!\n真ん中でお休み(このラウンド0点)"), Color(0.85, 0.1, 0.1), 1.6))
				_close_picker()
				_update_help()
		"auto_drop":
			if _i_am_oni():
				hud.show_message(tr("4周したので\n次の席で自動で落とす"), Color(0.3, 0.3, 0.3), 1.5)
		"found":
			if e["actor"] == me:
				# 当たり: 画面の上のほうに「あったー!!」(0.5秒。前の障害物が見えるように上のほう)
				hud.show_banner(tr("あったー!!"), Color("FFB020"), 0.5)
		"picked_up":
			if e["actor"] == me:
				# 「あったー!!」が消えたら、上のほうに小さく操作の案内(まん中には出さない: 前が見えるように)
				get_tree().create_timer(0.5).timeout.connect(func() -> void:
					if state.phase == GameState.Phase.CHASE:
						hud.show_banner(tr("追いかけろ!\nスティックを左右に倒してよける"), Color(0.1, 0.5, 0.9), 1.8, 34))
			elif _i_am_oni():
				hud.show_message(tr("気づかれた! 逃げろ!\nスティックを左右に倒してよける"), Color(0.85, 0.1, 0.1), 2.2)
			else:
				hud.show_top_message(tr("%s が追いかけた!") % _name(e["actor"]), Color(0.3, 0.3, 0.3), GameConfig.MESSAGE_TIME)
		"result":
			if e.get("reason", "") == "missed":
				# 見逃し: トントン → 振り向く → 放心 → 答え合わせ → とぼとぼ のあとに、結果カード(タップでとばせる)
				_missed_result = e
				# 答え合わせのリプレイの最後に出す、このラウンドで入った点数
				var gains := {}
				var sc: Dictionary = e.get("scores", state.scores)
				for id in sc:
					gains[id] = int(sc[id]) - int(_round_start_scores.get(id, sc[id]))
				e["round_gains"] = gains
				view.play_missed_scene(state, e)
			else:
				_play_result_sounds(e)
				_show_result(e)
		"match_over":
			# 参加者: 称号と最後の点数は、このお知らせの中身を使う(状態(snapshot)は別の道で届くので、
			# お知らせのほうが先に着くと、称号がまだ空のまま発表を始めて、称号発表を飛ばしていた)
			if mode == Mode.GUEST and e.has("titles"):
				state.titles = (e["titles"] as Array).duplicate(true)
				if e.has("scores"):
					state.scores = (e["scores"] as Dictionary).duplicate()
				state.match_over = true
				_titles_known = true
			_show_match_result()
		"ending_skip":
			# ルーム主が試合の終わりの演出をスキップした: 記念写真へ
			if _title_reveal and is_instance_valid(_title_reveal):
				_title_reveal.jump_to_photo()
		"round_start":
			# ラウンド開始: 学校のチャイムのような音
			# (海辺はスチールドラムのジングル)
			audio.play("beach_start" if state.stage == "beach" else "chime", -6.0)
		"lightning":
			# 夜の教室の雷(音と光は WorldView)。一瞬だけ、暗い席のうしろも見える
			hud.show_event(tr("カミナリ!"), tr("一瞬だけ、暗い席のうしろも見える"), Color(0.35, 0.4, 0.8))
		"blackout":
			# 停電イベント(音は WorldView が鳴らす)
			hud.show_event(tr("停電!"), tr("鬼が1周するまで、まっくら"), Color(0.3, 0.3, 0.55))
		"event":
			# 1試合に1回のイベント(音と見た目は WorldView)
			match str(e.get("kind", "")):
				"teacher":
					hud.show_event(tr("先生の見回り!"), tr("先生が見ている間は、しゃべれない!よそ見のすきをねらえ!"), Color(0.25, 0.5, 0.35))
				"gust":
					hud.show_event(tr("突風!"), tr("砂が舞って、しばらく見えにくい"), Color(0.7, 0.5, 0.2))
				"chime":
					hud.show_event(tr("チャイム!"), tr("このラウンドは、鬼が少し速くなる"), Color(0.75, 0.4, 0.2))
				"gull":
					hud.show_event(tr("カモメ!"), tr("だれかのうしろに貝がらが…"), Color(0.3, 0.55, 0.8))
				"prankster":
					hud.show_event(tr("いたずらっ子!"), tr("言葉が勝手に書き換えられるかも…"), Color(0.95, 0.55, 0.15))
				"amanojaku":
					hud.show_event(tr("あまのじゃく登場!"), tr("ここから、スタンプが全部さかさまの意味で届く!"), Color(0.3, 0.65, 0.55))
					hud.amano_intro()
				"mirage":
					hud.show_event(tr("蜃気楼!"), tr("見えているものが、本物とはかぎらない…"), Color(0.2, 0.6, 0.85))
					hud.mirage_shimmer(GameConfig.MIRAGE_SHIMMER)
		"mirage_clear":
			# 蜃気楼が晴れた(ニセを信じたお手つき/本物で追いかけっこが始まった。ここからはふつうのラウンド)
			var show_clear := func() -> void:
				hud.show_event(tr("蜃気楼が晴れた!"), "", Color(0.2, 0.6, 0.85))
				hud.mirage_shimmer(GameConfig.MIRAGE_CLEAR_SHIMMER)
			if e["actor"] == me and str(e.get("reason", "otetsuki")) == "otetsuki":
				# お手つきした本人は「ガーン!」→「真ん中でお休み」を見てから(大きなお知らせを重ねない)
				get_tree().create_timer(3.3).timeout.connect(show_clear)
			else:
				show_clear.call()
		"last_lap":
			# 鬼が最後の1周に入った合図
			audio.play("lap", -4.0)


## 勝敗の音: タッチ「パシッ✨」/座れた「ストン」、そのあと勝ち・負けのジングル(BGM は少し止める)
func _play_result_sounds(r: Dictionary) -> void:
	var me := state.local_player_id
	match r["reason"]:
		"touched":
			audio.play("touch", -2.0)
		"sat":
			audio.play("sit", -2.0)
	var jingle := "win" if r["winner"] == me else ("lose" if r["loser"] == me else "win")
	var vol := -4.0 if (r["winner"] == me or r["loser"] == me) else -10.0
	_jingle_hold = 2.6
	get_tree().create_timer(0.45).timeout.connect(func() -> void: audio.play(jingle, vol))


## ラウンドが終わった: 結果のページは出さず、教室のまま見出しと一言をポンと出す(このあと手下を当てる投票)
func _show_result(r: Dictionary) -> void:
	var me := state.local_player_id
	var win := Color("FFB020")
	var lose := Color("6C8CFF")
	var plain := GameConfig.COLOR_ACCENT
	var title := ""
	var sub := ""
	var color := plain
	var winner := _name(r["winner"])
	var loser := _name(r["loser"])
	match r["reason"]:
		"touched":
			if r["winner"] == me:
				title = tr("タッチ成功!")
				sub = tr("鬼をつかまえた! やったね")
				color = win
			elif r["loser"] == me:
				title = tr("つかまっちゃった…")
				sub = tr("%s にタッチされた") % winner
				color = lose
			else:
				title = tr("タッチ!")
				sub = tr("%s が鬼をつかまえた!") % winner
		"sat":
			if r["winner"] == me:
				title = tr("セーフ!")
				sub = tr("空いた席にすわれた〜!")
				color = win
			elif r["loser"] == me:
				title = tr("すわられちゃった…")
				sub = tr("あとちょっとだったのに!")
				color = lose
			else:
				title = tr("鬼のかち!")
				sub = tr("%s の席にすわった!") % loser
		"missed":
			if r["loser"] == me:
				title = tr("気づかなかった〜!")
				sub = tr("うしろに落ちてたよ…")
				color = lose
			elif r["winner"] == me:
				title = tr("気づかれなかった!")
				sub = tr("%s はぜんぜん気づかなかった") % loser
				color = win
			else:
				title = tr("鬼のかち!")
				sub = tr("%s が気づかなかった!") % loser
		"all_out":
			if r["winner"] == me:
				title = tr("全員お手つき!")
				sub = tr("だれも残らなかった〜!")
				color = win
			else:
				title = tr("全員お手つき…")
				sub = tr("鬼のかち! みんな振り向きすぎ!")
	hud.hide_message()
	if r["winner"] == me:
		hud.confetti()
	hud.show_banner(title, color, GameConfig.VOTE_INTRO_TIME - 0.2, 72)
	hud.show_message(sub, Color(0.3, 0.3, 0.3), GameConfig.VOTE_INTRO_TIME - 0.2)
	# 勝ち負けの点: 「あなた 〇点」の横に「−3」、すぐ下に「−3 負けちゃった…」(勝った人は「+3 勝ち!」)。
	# 前は何も出ず、点数の札が急に下がって、教えた点が消えたように見えた。本人の画面だけ
	var mult := state.score_mult()
	if r["loser"] == me:
		hud.score_pop(HudPoints.text(GameConfig.SCORE_LOSE * mult, mult), Color(0.85, 0.2, 0.2), tr("負けちゃった…"))
	elif r["winner"] == me:
		var pts: int = {"sat": GameConfig.SCORE_ONI_SAT, "missed": GameConfig.SCORE_ONI_UNNOTICED,
				"all_out": GameConfig.SCORE_ONI_ALL_OUT, "touched": GameConfig.SCORE_CHASER_TOUCHED}.get(str(r["reason"]), 0)
		if pts != 0:
			hud.score_pop(HudPoints.text(pts * mult, mult), Color(0.85, 0.5, 0.05), tr("勝ち!"))


## 結果カードで、手下だと思う人に投票した
func _on_vote_pressed(target_id: int) -> void:
	if state.phase != GameState.Phase.RESULT:
		return
	hud.mark_my_vote(target_id)
	cmds.cast_vote(state.local_player_id, target_id)


## 札に出す短い名前(「ボット2(せっかち)」→「ボット2」、鬼は「鬼」)
func _short_name(id: int) -> String:
	if id == state.oni_id:
		return tr("鬼")
	var a := state.get_actor(id)
	if a == null:
		return "?"
	return Locale.actor_name(a.display_name)


func _name(id: int) -> String:
	if id == state.local_player_id:
		return tr("あなた")
	var a := state.get_actor(id)
	if a == null:
		return "?"
	# ボットの性格は、⚙メニューでオンにしたときだけ出す。ボットの名前は今の言語で
	return Locale.actor_name(a.display_name, Profile.show_personality)


## 画面の札(左上: ラウンド・落とし物・鬼の周回、右上: 全員の点数)を更新する。説明文は出さない
func _update_help() -> void:
	var me := state.get_local_player()
	if me == null:
		return
	var extra := ""
	if _i_am_oni() and state.phase == GameState.Phase.WALKING:
		var laps := int((state.oni_angle - state.oni_start_angle) / TAU) + 1
		extra = tr("鬼 %d周目(%d周で自動で落とす)") % [laps, GameConfig.ONI_MAX_LAPS_BEFORE_DROP]
	elif _i_am_oni() and state.phase != GameState.Phase.CHASE:
		extra = tr("あなたは鬼")
	hud.set_round_info(tr("ラウンド %d/%d") % [state.round_index + 1, state.rounds_per_match],
			tr("いまの落とし物:%s") % state.item_name(), extra, tr("あなた %d点") % state.scores.get(state.local_player_id, 0))


