extends SceneTree
## カメラが動く画面(人の鬼が歩いている間)のスタンプの自動テスト。
##   godot --headless -s res://tests/oni_stamp_follow_test.gd   → 最後に "STAMP FOLLOW PASSED" / "FAIL: ..."
## 確かめること:
##  - 鬼の画面でも、座っている人が持っているスタンプは全部(1人3枚まで)出る
##  - スタンプは頭にくっついて動くだけ: 頭の点からのずれ(横はまん中、縦は STAMP_HEAD_GAP)が、カメラが動いても変わらない
##    (画面の左右のはしで切れるときだけ、横に寄せて画面の中に入れる)
##    (積み直し・持ち上げ・画面の上の帯への押しこみをしない)。1人分の3枚の並びも変わらない
##  - 近い人のスタンプが手前(z_index が大きい)
##  - 鬼の頭の上には出ない
## CAP_OUT=フォルダ を付けると、歩いている間のスクリーンショットを数枚保存する(画面のあるときだけ)

const MAIN := "res://scenes/main.tscn"
const KINDS := [Stamps.DROPPED, Stamps.SAFE, Stamps.TRUST]

var m: Node
var t := 0.0
var ph := 0
var fails := 0
var passed := {}
var cap := ""
var frames := 0
var shots := 0
var checked := 0
## id -> 前のフレームの「かたまりの中の1枚ずつの、かたまりからのずれ」
var inner := {}


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = OS.get_environment("CAP_LANG") if OS.get_environment("CAP_LANG") != "" else "ja"
	cap = OS.get_environment("CAP_OUT")
	m = load(MAIN).instantiate()
	root.add_child(m)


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


## 座っている人みんなに、スタンプを3枚ずつ(鬼が歩いても消えないように、生まれた場所をいまの鬼の場所にしておく)
func _fill_stamps(s: GameState) -> void:
	for a in s.actors:
		if a.role != GameState.Role.SEATED:
			continue
		var list := []
		for k in GameConfig.STAMP_SLOTS:
			var snd: GameState.Actor = s.actors[(a.seat_index + k + 1) % s.actors.size()]
			list.append({"kind": KINDS[k % KINDS.size()], "orig": KINDS[k % KINDS.size()], "prank": false, "amano": false,
					"mirage": false, "sender": snd.id, "sender_name": snd.display_name, "sender_oni": snd.id == s.oni_id,
					"sender_role": "normal", "born_angle": s.oni_angle, "truthful": true, "looked": false,
					"credited": false, "scorable": false})
		s.active_stamps[a.id] = list


func _process(delta: float) -> bool:
	t += delta
	var s: GameState = m.state
	match ph:
		0:
			if t > 0.5:
				m.start_test({"role": "oni", "rounds": 2, "players": 8})
				ph = 1
				t = 0.0
		1:
			if s.phase == GameState.Phase.WALKING and t > 1.0:
				_ok("oni", s.oni_id == s.local_player_id, "自分が鬼")
				_fill_stamps(s)
				ph = 2
				t = 0.0
				frames = 0
		2:
			# 鬼は何もしなければ歩く。スタンプが消えないように毎フレーム入れ直す(中身は同じ)
			for id in s.active_stamps:
				for st in s.active_stamps[id]:
					st["born_angle"] = s.oni_angle
			s.oni_pause_left = 0.0
			frames += 1
			if frames > 3:
				_check(s)
			if cap != "" and frames % 8 == 0 and shots < 8:
				_shot("walk_%d" % shots)
				shots += 1
			if t > 4.0:
				return _end()
	return false


func _check(s: GameState) -> void:
	var ov: HeadOverlay = m.view._overlay
	var lay: Array = ov.stamp_layout()
	var seen := {}
	for e in lay:
		var id: int = e["target"]
		seen[id] = true
		if id == s.oni_id:
			_fail("鬼(%d)の頭の上にスタンプがある" % id)
		var r: Rect2 = e["rect"]
		var head: Vector2 = e["head"]
		_ok("follow", bool(e.get("follow", false)), "鬼の画面は、頭にくっついて動く置き方")
		# (画面の左右のはしで切れるときだけ、横に寄せてよい: そのときは、はしにくっついている)
		var area: Rect2 = e["area"]
		var want_x := clampf(head.x - r.size.x * 0.5, area.position.x, maxf(area.position.x, area.end.x - r.size.x))
		var dx := r.position.x - want_x
		var dy := head.y - r.end.y - GameConfig.STAMP_HEAD_GAP
		_ok("attach", absf(dx) < 0.6 and absf(dy) < 0.6,
				"スタンプは頭の真上に、決まったずれで出る(はしで切れるときだけ横に寄せる)(ずれ %.1f, %.1f)" % [dx, dy])
		_ok("inside", r.position.x >= area.position.x - 0.6 and r.end.x <= area.end.x + 0.6 or r.size.x > area.size.x,
				"スタンプは画面の左右のはしで切れない")
		checked += 1
		# 1人分の並び(かたまりの左上から1枚ずつのずれ)が変わらない
		var bubbles: Array = ov._tags[id]["bubbles"]
		var offs := []
		var shown := 0
		var z := -1
		for b in bubbles:
			var c := b as Control
			if c.visible:
				shown += 1
				offs.append(c.position - r.position.floor())
				z = c.z_index
		if inner.has(id) and not _same(inner[id], offs):
			_fail("%d の1人分の並びが動いた: %s -> %s" % [id, str(inner[id]), str(offs)])
		inner[id] = offs
		e["z"] = z
		e["shown"] = shown
	# 全員分、3枚ずつ出ている(カメラのうしろの人はのぞく)
	var cam := m.get_viewport().get_camera_3d()
	for a in s.actors:
		if a.role != GameState.Role.SEATED:
			continue
		var mdl: Node3D = m.view._actor_nodes.get(a.id)
		if mdl == null or cam.is_position_behind(mdl.global_position + Vector3(0, 1.4, 0)):
			continue
		_ok("all_" + str(a.id), seen.has(a.id), "鬼の画面でも、%s のスタンプが出る" % a.display_name)
	for e in lay:
		_ok("three", int(e.get("shown", 0)) == GameConfig.STAMP_SLOTS,
				"1人につき、持っているスタンプを全部(%d枚)出す(%d: %d枚)" % [GameConfig.STAMP_SLOTS, e["target"], int(e.get("shown", 0))])
	# 近い人ほど手前
	for i in lay.size():
		for j in lay.size():
			if i == j:
				continue
			var a_id: int = lay[i]["target"]
			var b_id: int = lay[j]["target"]
			var da := cam.global_position.distance_to(m.view._actor_nodes[a_id].global_position)
			var db := cam.global_position.distance_to(m.view._actor_nodes[b_id].global_position)
			if da + 0.05 < db and int(lay[i]["z"]) <= int(lay[j]["z"]):
				_fail("近い人(%d)のスタンプが、遠い人(%d)より奥にある" % [a_id, b_id])


func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if (a[i] as Vector2).distance_to(b[i]) > 0.5:
			return false
	return true


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(cap)
	root.get_texture().get_image().save_png(cap.path_join("%s_%s.png" % [Profile.lang, name]))


func _end() -> bool:
	_ok("checked", checked > 30, "歩いている間に何度も確かめた(%d)" % checked)
	for k in ["oni", "follow", "attach", "three", "checked"]:
		if not passed.has(k):
			_fail("確かめられなかった: " + k)
	if fails == 0:
		print("STAMP FOLLOW PASSED")
	else:
		print("STAMP FOLLOW FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
