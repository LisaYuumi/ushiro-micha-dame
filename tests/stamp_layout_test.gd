extends SceneTree
## スタンプ(吹き出し)の置き場所の自動テスト(変えてはいけないルール。docs/AI_BRIEF.md「変えてはいけないルール」)。
## 本物の画面を動かして、遊んでいる間・投票の画面(振り返りもふくむ)・いたずらっ子のネタばらしで、
## どのスタンプも「受け取った人の頭の真上(BubbleLayout.is_above_head)」にあり、鬼の頭の上には1つもないことを毎フレーム確かめる。
## 使い方: godot --headless -s res://tests/stamp_layout_test.gd   → 最後に "STAMP LAYOUT PASSED" / "FAIL: ..."

var main: Node
var t := 0.0
var scene_i := 0
var phase := 0
var send_t := 0.0
var fails := 0
## 画面ごとに確かめたスタンプの数
var checked := {"play": 0, "vote": 0, "prank": 0}
## 蜃気楼のネタばらしにはスタンプは出さない(出ていたら失敗)
var mirage_seen := false
const SCENES := [
	{"event": "prankster", "role": "normal", "rounds": 1, "players": 8, "mirage": ""},
	{"event": "mirage", "role": "normal", "rounds": 1, "players": 8, "mirage": "fake"},
]


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = "ja"
	Engine.time_scale = 2.0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _fail(msg: String) -> void:
	fails += 1
	if fails <= 20:
		print("FAIL: ", msg)


func _check_list(where: String, list: Array, oni: int, offset := Vector2.ZERO) -> void:
	for e in list:
		var r: Rect2 = e["rect"]
		var head: Vector2 = e["head"]
		var area: Rect2 = e["area"]
		if int(e["target"]) == oni:
			_fail("%s: 鬼(%d)の頭の上にスタンプがある" % [where, oni])
		if not BubbleLayout.is_above_head(r, head, area):
			_fail("%s: %d へのスタンプが頭の上にない(吹き出し %s / 頭 %s)" % [where, int(e["target"]), str(r), str(head)])
		checked[where] += 1


func _process(delta: float) -> bool:
	t += delta
	var s: GameState = main.state
	var ov: HeadOverlay = main.view.get_overlay() if main.view else null
	match phase:
		0:
			if t > 0.5:
				main.start_test(SCENES[scene_i])
				phase = 1
				t = 0.0
		1:
			# 遊んでいる間: 自分もときどき言葉を送る(いたずらっ子に書き換えられるように)
			if s.phase == GameState.Phase.WALKING or s.phase == GameState.Phase.DROPPED:
				send_t += delta
				if send_t > 1.5:
					send_t = 0.0
					# (蜃気楼: ニセが出たら、ニセの席の人へ送る)
					var sent := false
					for seat in s.mirage_fakes_shown:
						var fa := s.get_actor_at_seat(int(seat))
						if fa and fa.id != s.local_player_id and s.stamp_block_reason(s.local_player_id, fa.id) == "":
							main._stamp_target = fa.id
							main._send_stamp(Stamps.DROPPED)
							sent = true
							break
					for a in s.actors:
						if sent:
							break
						if a.role == GameState.Role.SEATED and a.id != s.local_player_id and s.stamp_block_reason(s.local_player_id, a.id) == "":
							main._stamp_target = a.id
							main._send_stamp(Stamps.DROPPED if randf() < 0.5 else Stamps.SAFE)
							break
				if ov:
					_check_list("play", ov.stamp_layout(), s.oni_id)
			if s.voting_open:
				phase = 2
				t = 0.0
			if t > 240.0:
				_fail("投票の画面まで進まなかった")
				return _end()
		2:
			# 投票の画面(はじめの振り返りもふくむ)
			if ov:
				_check_list("vote", ov.stamp_layout(), s.oni_id)
			if t > 14.0 and s.voting_open:
				s.close_vote()
			if s.can_go_next():
				main._on_skip_vote()
				phase = 3
				t = 0.0
		3:
			var rv: CanvasLayer = main._prank_reveal
			if rv and is_instance_valid(rv) and rv.has_method("stamp_layout"):
				if rv is PrankReveal:
					_check_list("prank", rv.stamp_layout(), s.oni_id)
				else:
					mirage_seen = true
					if not rv.stamp_layout().is_empty():
						_fail("蜃気楼のネタばらしにスタンプが出ている")
				if rv is PrankReveal and (rv as PrankReveal)._waiting_next:
					(rv as PrankReveal).advance()
				elif rv is MirageReveal and (rv as MirageReveal).waiting_next():
					(rv as MirageReveal).advance()
			if t > 60.0 or (t > 1.0 and (rv == null or not is_instance_valid(rv) or not rv.is_running())):
				scene_i += 1
				if scene_i >= SCENES.size():
					return _end()
				main.back_to_lobby()
				phase = 0
				t = 0.0
	return false


func _end() -> bool:
	print("checked stamps: ", checked)
	if not mirage_seen:
		_fail("蜃気楼のネタばらしまで進まなかった")
	for k in checked:
		if int(checked[k]) == 0:
			_fail("%s の画面でスタンプを1つも確かめられなかった" % k)
	if fails == 0:
		print("STAMP LAYOUT PASSED")
	else:
		print("STAMP LAYOUT FAILED (%d)" % fails)
	return true
