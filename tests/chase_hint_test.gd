extends SceneTree
## 追いかけっこのスティックの案内と、障害物の「!」の自動テスト。
##   godot --headless -s res://tests/chase_hint_test.gd   → 最後に "CHASE HINT PASSED" / "FAIL: ..."
## 確かめること:
##  - 自分が走り始めたら、スティックがポンと出てゆれる(気づかせる動き)。上に「よける」
##  - 指のお手本は、追いかけっこで走ったのが STICK_DEMO_RUNS 回になるまで(回数は端末に覚える)
##  - 自分の列の前の障害物に、ぶつかる OBSTACLE_WARN_TIME 秒くらい前に「!」。通りすぎたら消える
## (端末に覚えている回数は、終わったら元にもどす)

const MAIN := "res://scenes/main.tscn"

var m: Node
var t := 0.0
var ph := 0
var ct := 0.0
var run := 0
var fails := 0
var passed := {}
var saved_runs := 0
var warn_t := -1.0
var hit_t := -1.0
var ob_id := -1


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	Profile.load_saved()
	Profile.lang = "ja"
	saved_runs = Profile.chase_runs
	Profile.chase_runs = 0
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


## 自分の後ろに落として拾う → 自分が追いかける人(鬼を遠くにして、すぐタッチにならないように)
func _start_chase() -> void:
	var s: GameState = m.state
	var me := s.get_local_player()
	s.drop_target_seat = me.seat_index
	s.drop_angle = s.seat_angle(me.seat_index)
	s._drop()
	# (鬼は少し先にいることにする。すぐそばだと、走り出してすぐタッチで終わってしまう)
	s.oni_angle = s.drop_angle + 1.2
	var oni := s.get_actor(s.oni_id)
	oni.position = s._ring_point(s.oni_angle, GameConfig.ONI_WALK_RADIUS)
	s.pick_up(me.id)
	s.obstacles = []
	var ob := s.script_obstacle(me.id, 6.0, "chair", false)
	ob_id = int(ob["id"])


func _process(delta: float) -> bool:
	t += delta
	var s: GameState = m.state
	match ph:
		0:
			if t > 0.5:
				m.start_test({"role": "normal", "rounds": 5, "players": 6})
				ph = 1
				t = 0.0
		1:
			if s.phase == GameState.Phase.WALKING and t > 1.0:
				_start_chase()
				ph = 2
				ct = 0.0
				warn_t = -1.0
				hit_t = -1.0
		2:
			ct += delta
			var st: VirtualStick = m.touch.stick()
			var me := s.get_local_player()
			if ct > 0.05 and ct < 0.1:
				var demo := run < GameConfig.STICK_DEMO_RUNS
				_ok("intro%d" % run, st.visible and st.is_intro_playing() and st._dodge_label.visible and st._demo_on == demo,
						"%d回目の追いかけっこ: スティックがポンと出てゆれる・上に「よける」・指のお手本は%s" % [run + 1, "あり" if demo else "なし(%d回まで)" % GameConfig.STICK_DEMO_RUNS])
				_ok("count%d" % run, Profile.chase_runs == run + 1, "走った回数を端末に覚える(%d回)" % Profile.chase_runs)
			if run == 0:
				if ct > 0.15 and ct < 0.2:
					_ok("pop", st.scale.x > 1.0, "ポンと大きめに出る(大きさ %.2f)" % st.scale.x)
				# 「!」: ぶつかる少し前に出て、通りすぎたら消える
				if warn_t < 0.0 and m.view.obstacle_warn_count() > 0:
					warn_t = ct
				var ob_left := false
				for ob in s.obstacles:
					if int(ob["id"]) == ob_id and s.is_runner(me):
						var d := fposmod(float(ob["angle"]) - s.runner_angle(me), TAU) * me.run_r
						# (ぶつかった = 転んだ)
						if (d <= GameConfig.OBSTACLE_HIT_ARC + 0.01 or me.slip_left > 0.0) and hit_t < 0.0:
							hit_t = ct
						ob_left = true
				if hit_t >= 0.0 and warn_t >= 0.0 and not passed.has("warn"):
					var lead := hit_t - warn_t
					_ok("warn", lead >= GameConfig.OBSTACLE_WARN_TIME * 0.6 and lead <= GameConfig.OBSTACLE_WARN_TIME * 1.5,
							"障害物の「!」は、ぶつかる %.2f 秒前に出た(GameConfig.OBSTACLE_WARN_TIME = %.1f)" % [lead, GameConfig.OBSTACLE_WARN_TIME])
				if passed.has("warn") and hit_t >= 0.0 and ct > hit_t + 0.3 and not passed.has("warn_off"):
					_ok("warn_off", m.view.obstacle_warn_count() == 0, "ぶつかった・通りすぎたら「!」は消える")
				if not ob_left and hit_t < 0.0 and ct > 0.5 and not passed.has("no_reach"):
					passed["no_reach"] = true
					_fail("障害物まで走れなかった(追いかけっこが先に終わった?)")
			if ct > (5.0 if run == 0 else 0.5):
				run += 1
				if run >= GameConfig.STICK_DEMO_RUNS + 1:
					return _end()
				m.start_test({"role": "normal", "rounds": 5, "players": 6})
				ph = 1
				t = 0.0
	return false


func _end() -> bool:
	var keys := ["pop", "warn", "warn_off"]
	for i in GameConfig.STICK_DEMO_RUNS + 1:
		keys.append("intro%d" % i)
		keys.append("count%d" % i)
	for k in keys:
		if not passed.has(k):
			_fail("確かめられなかった: %s" % k)
	Profile.chase_runs = saved_runs
	Profile.save()
	if fails == 0:
		print("CHASE HINT PASSED")
	else:
		print("CHASE HINT FAILED (%d)" % fails)
	quit(1 if fails > 0 else 0)
	return true
