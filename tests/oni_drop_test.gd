extends SceneTree
## 人の鬼の「落とす」の範囲と、鬼の画面だけの案内(いすの印・ボタンの名前)の自動テスト。
##   godot --headless -s res://tests/oni_drop_test.gd   → 最後に "ONI DROP PASSED" / "FAIL: ..."
## 確かめること:
##  - いちばん近い人の席を中心に、席の間の DROP_REACH_RATIO まで(まん中の DROP_MIDDLE_DEAD_RATIO はのぞく)で落とせる。
##    真うしろでなくても、その人の席の真うしろに落ちる
##  - 席と席のまん中あたりでは落とせない(印は出ず、ボタンは薄い)
##  - 鬼の画面: 落ちる人のいすの背もたれに黄色いふちどり、いすの上に落とし物のアイコンと▼、ボタンに「〇〇の/うしろに落とす」
##  - 鬼でない人の画面には、印は出ない
## CAP_OUT=フォルダ を付けると、スクリーンショットを保存する(画面のあるときだけ)

const MAIN := "res://scenes/main.tscn"

var m: Node
var t := 0.0
var ph := 0
var fails := 0
var passed := {}
var cap := ""
## 試す場所(席の間に対する、いちばん近い席からのずれ)と、落ちるか
var spots := []
var si := 0
var base_seat := 0
var wait := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = OS.get_environment("CAP_LANG") if OS.get_environment("CAP_LANG") != "" else "ja"
	cap = OS.get_environment("CAP_OUT")
	m = load(MAIN).instantiate()
	root.add_child(m)
	var reach := minf(GameConfig.DROP_REACH_RATIO, 0.5 - GameConfig.DROP_MIDDLE_DEAD_RATIO)
	# [ずれ, 落ちる席(base_seat からいくつ先か。-1 = 落とせない), 名前]
	spots = [
		[0.0, 0, "behind"],
		[reach * 0.85, 0, "near_edge"],
		[-reach * 0.85, 0, "before_edge"],
		[0.5, -1, "middle"],
		[0.5 - GameConfig.DROP_MIDDLE_DEAD_RATIO * 0.5, -1, "middle_side"],
		[1.0 - reach * 0.85, 1, "next_seat"],
	]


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


func _shot(name: String) -> void:
	if cap == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(cap)
	root.get_texture().get_image().save_png(cap.path_join("%s_%s.png" % [Profile.lang, name]))


## 鬼を、席 base_seat の真うしろから、席の間の off だけ進んだところへ(止めておく)
func _put_oni(off: float) -> void:
	var s: GameState = m.state
	var step := TAU / s.seat_count
	s.oni_angle = s.seat_angle(base_seat) + TAU + off * step
	s.oni_max_angle = s.oni_angle
	s.oni_pause_left = 99.0
	# (体とカメラも、その場所へ)
	s._place_on_walk_ring(s.get_actor(s.oni_id), s.oni_angle)


func _process(delta: float) -> bool:
	t += delta
	var s: GameState = m.state
	match ph:
		0:
			if t > 0.5:
				m.start_test({"role": "oni", "rounds": 2, "players": 6})
				ph = 1
				t = 0.0
		1:
			if s.phase == GameState.Phase.WALKING and t > 1.5:
				var me := s.get_local_player()
				_ok("oni", s.oni_id == me.id, "自分が鬼")
				base_seat = 1
				si = 0
				_put_oni(spots[0][0])
				wait = 0
				ph = 2
		2:
			# 1つの場所ごとに、数フレーム待って(画面が追いつくまで)確かめる
			var sp: Array = spots[si]
			_put_oni(sp[0])
			wait += 1
			if wait < (60 if cap != "" else 6):
				return false
			var want: int = -1 if int(sp[1]) < 0 else posmod(base_seat + int(sp[1]), s.seat_count)
			var got := s.oni_drop_seat()
			_ok("seat_" + sp[2], got == want, "%s(ずれ %.2f): 落ちる席 %d(期待 %d)" % [sp[2], sp[0], got, want])
			var ui: Dictionary = m.touch.drop_button_state()
			var mark: int = m.view.drop_mark_seat()
			var frame: Node3D = m.view._drop_frame
			var ui_mark: Control = m.view._drop_mark_ui
			if want >= 0:
				var who := s.get_actor_at_seat(want)
				var nm: String = m._name(who.id)
				var chair_ok: bool = frame != null and frame.visible and frame.position.distance_to(s.seat_positions[want]) < 0.01
				# (アイコンと▼は、そのいすの上に出る)
				var cam := m.get_viewport().get_camera_3d()
				var head_sp := cam.unproject_position(frame.transform * Vector3(0, 1.2, 0.28)) if chair_ok else Vector2(-999, -999)
				var icon_ok: bool = ui_mark != null and ui_mark.visible and absf(ui_mark.position.x + ui_mark.size.x / 2.0 - head_sp.x) < 4.0 \
						and m.view._drop_icon.item == ButtonIcon.item_key(s.stage, s.item_index())
				_ok("ui_" + sp[2], nm in str(ui["text"]) and float(ui["alpha"]) > 0.9 and mark == want and chair_ok and icon_ok,
						"%s: 鬼の画面に、%s のいすの黄色いふちどりとアイコン▼(%s %s)と「%s」" % [sp[2], nm, chair_ok, icon_ok, str(ui["text"]).replace("\n", "")])
			else:
				_ok("ui_" + sp[2], mark < 0 and (frame == null or not frame.visible) and (ui_mark == null or not ui_mark.visible) and float(ui["alpha"]) < 0.6,
						"%s: 席と席のまん中では、印は出ず、ボタンは薄い(%s)" % [sp[2], str(ui["text"]).replace("\n", "")])
			_shot(sp[2])
			si += 1
			wait = 0
			if si >= spots.size():
				ph = 3
		3:
			# まん中で押す → 落ちない。真うしろから少しずれたところで押す → その人の席の真うしろに落ちる
			_put_oni(0.5)
			s.take_events()
			var ok_mid := s.oni_drop(s.oni_id)
			var evs := s.take_events()
			var failed := false
			for e in evs:
				if e.get("type") == "drop_failed":
					failed = true
			_ok("drop_middle", not ok_mid and failed and s.phase == GameState.Phase.WALKING, "まん中で「落とす」を押しても落ちない")
			var reach := minf(GameConfig.DROP_REACH_RATIO, 0.5 - GameConfig.DROP_MIDDLE_DEAD_RATIO)
			_put_oni(reach * 0.8)
			var ok_drop := s.oni_drop(s.oni_id)
			var ang := s.seat_angle(base_seat)
			var spot := Vector3(sin(ang), 0.0, cos(ang)) * GameConfig.DROP_RADIUS
			_ok("drop_off", ok_drop and s.phase == GameState.Phase.DROPPED and s.drop_target_seat == base_seat
					and Vector2(s.handkerchief_position.x, s.handkerchief_position.z).distance_to(Vector2(spot.x, spot.z)) < 0.05,
					"真うしろから席の間の %.2f ずれて押しても、その人の席の真うしろに落ちる" % (reach * 0.8))
			s.oni_pause_left = 0.0
			ph = 4
			t = 0.0
		4:
			if t > 0.3:
				_ok("after_drop", m.view.drop_mark_seat() < 0 and not _mark_visible(), "落としたあとは、印は出ない")
				# 鬼でない人の画面
				m.start_test({"role": "normal", "rounds": 2, "players": 6})
				ph = 5
				t = 0.0
		5:
			if s.phase == GameState.Phase.WALKING and t > 2.0:
				var glow_seen: bool = _mark_visible()
				_ok("others", s.oni_id != s.local_player_id and not glow_seen, "鬼でない人の画面には、印は出ない")
				ph = 6
				t = 0.0
		6:
			if t > 0.5:
				_ok("others2", not _mark_visible(), "鬼でない人の画面には、印は出ない(しばらくたっても)")
				return _end()
	return false


func _mark_visible() -> bool:
	var f: Node3D = m.view._drop_frame
	var u: Control = m.view._drop_mark_ui
	return (f != null and is_instance_valid(f) and f.visible) or (u != null and is_instance_valid(u) and u.visible)


func _end() -> bool:
	var keys := ["oni", "drop_middle", "drop_off", "after_drop", "others", "others2"]
	for sp in spots:
		keys.append("seat_" + sp[2])
		keys.append("ui_" + sp[2])
	for k in keys:
		if not passed.has(k):
			_fail("確かめられなかった: %s" % k)
	if fails == 0:
		print("ONI DROP PASSED")
	else:
		print("ONI DROP FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
