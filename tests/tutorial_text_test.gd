extends SceneTree
## チュートリアルの説明文と、ほかの文字が重ならないかの自動テスト。
## 本物の画面でチュートリアルを最後まで自動で進め、説明文が出ている間、毎フレーム
## 画面の文字(お知らせ・「つるっ!〇〇が転んだ」・点数のふきだし・イベントのカード・名札など。Hud と HeadOverlay のラベル)と、
## 頭の上にポンと出る文字(WorldView の Label3D)が、説明文の場所に入っていないかを確かめる。
##   godot --headless -s res://tests/tutorial_text_test.gd   → 最後に "TUTORIAL TEXT PASSED" / "FAIL: ..."
## (出たばかりの1〜2フレームは、置き場所を決める前なので数えない)

var main
var t := 0.0
var since := 0.0
var last := ""
var started := false
var fails := 0
var seen := {}
var hits := {}
var checked := 0
## CAP_OUT を決めて画面ありで動かすと、場面ごとに、ほかの文字が出ているときのスクリーンショットを保存する(確認用)
var cap_out := OS.get_environment("CAP_OUT")
var shots := {}


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = "ja"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _texts(n: Node, acc: Array) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	if n is Label and (n as Label).text.strip_edges() != "":
		acc.append(n)
	for c in n.get_children():
		_texts(c, acc)


func _check(st: String) -> void:
	var tu = main._tutorial
	if not tu._bubble.visible:
		hits = {}
		return
	var br: Rect2 = Rect2(tu._bubble.position, tu._bubble.size)
	var cur := {}
	var acc := []
	_texts(main.hud, acc)
	var ov = main.view.get_overlay()
	if ov:
		_texts(ov, acc)
	for l in acc:
		var c := l as Control
		if c.modulate.a * c.self_modulate.a < 0.05:
			continue
		var r := Hud.text_rect(c).grow(-4.0)
		var key := "%s|%s" % [st, (l as Label).text.left(16)]
		if r.intersects(br):
			cur[key] = int(hits.get(key, 0)) + 1
			if int(cur[key]) == 3:
				_fail("%s: 「%s」が説明文と重なっている(%s / %s / 説明文 %s)" % [st, (l as Label).text.replace("\n", " "), str(l.get_path()), str(r), str(br)] + " keep=%s vp=%s cards=%d parent=%s" % [str(main.hud.keepout_rect()), str(main.hud.get_viewport().get_visible_rect().size), main.hud._card_keys.size(), str(l.get_parent().get_parent().get_parent())])
	var cam: Camera3D = main.view.get_viewport().get_camera_3d()
	for n in main.view.get_children():
		var l3 := n as Label3D
		if l3 == null or cam == null or l3.scale.x < 0.5 or cam.is_position_behind(l3.global_position):
			continue
		var key := "%s|3d|%s" % [st, l3.text]
		if br.has_point(cam.unproject_position(l3.global_position)):
			cur[key] = int(hits.get(key, 0)) + 1
			if int(cur[key]) == 3:
				_fail("%s: 頭の上の「%s」が説明文と重なっている" % [st, l3.text])
	hits = cur
	checked += 1
	if cap_out != "" and not shots.has(st) and since > 0.6:
		var busy := false
		for c in [main.hud._top_msg, main.hud._banner, main.hud._message, main.hud._popup]:
			if c and is_instance_valid(c) and (c as Control).is_visible_in_tree() and (c as Control).modulate.a > 0.6:
				busy = true
		if busy or since > 1.0:
			shots[st] = true
			DirAccess.make_dir_recursive_absolute(cap_out)
			root.get_texture().get_image().save_png("%s/%s.png" % [cap_out, st])


func _fail(msg: String) -> void:
	fails += 1
	if fails <= 30:
		print("FAIL: ", msg)


func _process(delta: float) -> bool:
	t += delta
	if t < 0.5:
		return false
	if not started:
		started = true
		main.start_tutorial()
		return false
	var tu = main._tutorial
	if tu == null:
		return _end()
	var st: String = tu.step()
	if st != last:
		last = st
		since = 0.0
		seen[st] = true
	since += delta
	var s: GameState = main.state
	_check(st)
	if since > 1.2:
		match st:
			"banana_done":
				if since > 8.0:
					tu._on_next()
			"intro", "see_back", "look_rule", "words", "minion", "revealed", "oni_intro", "oni_done":
				if since > 2.0:
					tu._on_next()
			"out":
				if since > 4.5:
					tu._on_next()
			"try_look", "pick":
				s.set_looking_back(s.local_player_id, true)
				s.pick_up(s.local_player_id)
			"teach":
				main._stamp_target = Tutorial.PICK_BOT
				main._send_stamp(Stamps.DROPPED)
			"vote_now":
				main._on_vote_pressed(Tutorial.MINION_ID)
			"banana":
				if since > 2.0:
					s.throw_banana(s.local_player_id, s.oni_id)
			"fake":
				s.oni_feint(s.local_player_id)
			"oni_stamp":
				main._stamp_target = s.get_actor_at_seat(2).id
				main._send_stamp(Stamps.SAFE)
			"eraser":
				s.oni_milk(s.local_player_id, s.get_actor_at_seat(1).id)
			"drop":
				s.oni_drop(s.local_player_id)
			"end":
				tu._end(true)
	if t > 400.0:
		_fail("チュートリアルが最後まで進まなかった(%s)" % st)
		return _end()
	return false


func _end() -> bool:
	print("steps: ", seen.keys(), " checked frames: ", checked)
	for need in ["banana", "banana_done", "out", "chase", "vote_now", "drop", "oni_done"]:
		if not seen.has(need):
			_fail("場面 %s まで進まなかった" % need)
	if fails == 0:
		print("TUTORIAL TEXT PASSED")
	else:
		print("TUTORIAL TEXT FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
