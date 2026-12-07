class_name BotBrain
extends RefCounted
## ボットの判断。プレイヤーと同じ命令(振り向く・拾う・走る・スタンプ)を GameState に出すだけ。
## (オンライン対戦では、ホストだけがボットを動かす)

var rng := RandomNumberGenerator.new()
## 後ろに落とされたボットが気づくまでの残り時間(id -> 秒)
var _notice_left := {}
## 次にスタンプを送るまでの時間(id -> 秒)
var _stamp_left := {}
## 振り向いている残り時間(id -> 秒)
var _look_left := {}
## バナナを投げるまでの時間(id -> 秒。-1 は今回の追いかけっこでは投げない)
var _banana_left := {}
## 振り向いてよくなる前に届いたスタンプを、あとで考え直す人(id -> true)
var _stamp_pending := {}
## 先生の見回り: 見られていて送るのを待っているボット(id -> true)と、よそ見が始まってから送るまでの残り秒
var _teacher_wait := {}
var _teacher_delay := {}
## 走るボットが、その障害物をよけるか(「走る人の id|障害物の id」 -> true/false。気づかずにぶつかることがある)
var _dodge := {}
## ボットが投票するまでの残り時間(id -> 秒)
var _vote_left := {}
## カモメの貝がらに振り向くか、もう考えた人(id -> true)
var _shell_checked := {}


func reset(seed_value: int = -1) -> void:
	_notice_left.clear()
	_stamp_left.clear()
	_look_left.clear()
	_banana_left.clear()
	_stamp_pending.clear()
	_teacher_wait.clear()
	_teacher_delay.clear()
	_dodge.clear()
	_vote_left.clear()
	_shell_checked.clear()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.seed = GameState.fresh_seed()


func update(state: GameState, delta: float) -> void:
	if state.shell_seat < 0 and not _shell_checked.is_empty():
		_shell_checked.clear()
	if state.voting_open:
		_update_votes(state, delta)
	for a in state.actors:
		if not a.is_bot:
			continue
		match a.role:
			GameState.Role.ONI:
				if state.phase == GameState.Phase.CHASE:
					_update_runner(state, a)
				else:
					# 鬼のボットも、ときどきスタンプを送る(だいたい嘘)
					_update_stamp(state, a, delta)
			GameState.Role.SEATED:
				_update_seated(state, a, delta)
				_update_look(state, a, delta)
				_update_stamp(state, a, delta)
				_update_banana(state, a, delta)
			GameState.Role.CHASER:
				_update_chaser(state, a)
			GameState.Role.OUT:
				# お手つきで抜けたボット: 全員の後ろが見えるので、スタンプとバナナだけ
				_update_stamp(state, a, delta)
				_update_banana(state, a, delta)


## 勝敗のあとの投票: ボットも、数秒考えてから手下だと思う人に投票する(1回だけ)。
## このラウンドで嘘のスタンプを送った人(鬼をのぞく)を選びやすい。とくに自分に嘘を送ってきた人は2倍あやしい。
## 手がかりがなければ当てずっぽう
func _update_votes(state: GameState, delta: float) -> void:
	for a in state.actors:
		# (人は入れ直せるが、ボットは1回だけ投票する)
		if not a.is_bot or not state.can_vote(a.id) or state.votes.has(a.id):
			continue
		if not _vote_left.has(a.id):
			_vote_left[a.id] = rng.randf_range(GameConfig.BOT_VOTE_DELAY_MIN, GameConfig.BOT_VOTE_DELAY_MAX)
		_vote_left[a.id] -= delta
		if _vote_left[a.id] > 0.0:
			continue
		_vote_left.erase(a.id)
		var cands: Array = state.vote_candidates(a.id)
		if cands.is_empty():
			continue
		var to_me := {}
		for st in state.stamp_log:
			if int(st["target"]) == a.id and not bool(st.get("truthful", true)):
				to_me[int(st["sender"])] = int(to_me.get(int(st["sender"]), 0)) + 1
		var best := -1
		var best_lies := 0
		for c in cands:
			var n: int = int(state.lie_counts.get(c, 0)) + int(to_me.get(c, 0))
			if n > best_lies or (n == best_lies and n > 0 and rng.randf() < 0.5):
				best = c
				best_lies = n
		if best < 0 or rng.randf() < 0.25:
			best = cands[rng.randi_range(0, cands.size() - 1)]
		state.cast_vote(a.id, best)


## GameState からのお知らせを見て反応する(届いたスタンプ・鬼の「ふり」の物音)
func on_event(state: GameState, e: Dictionary) -> void:
	if e.get("type") == "rustle" and e.get("feint", false):
		# 人の鬼が「ふり」をした: その席のボットがときどきだまされて振り向く
		var fooled := state.get_actor_at_seat(e["seat"])
		if fooled and fooled.is_bot and fooled.role == GameState.Role.SEATED and may_turn(state, fooled) \
				and rng.randf() < GameConfig.BOT_FEINT_FOOL_CHANCE:
			state.pick_up(fooled.id)
			_look_left[fooled.id] = GameConfig.BOT_LOOK_TIME
		return
	if e.get("type") != "stamp":
		return
	var me := state.get_actor(e["target"])
	if me == null or not me.is_bot or me.role != GameState.Role.SEATED:
		return
	if not may_turn(state, me):
		# まだ振り向いてよくない: 振り向いてよくなったら考え直す
		_stamp_pending[me.id] = true
		return
	_consider_stamps(state, me)


## 鬼が自分の後ろを通ってから BOT_TURN_MIN_AFTER_PASS 秒たっているか(一度も通っていなければ false)。
## ボットはこれが true のときだけ振り向く
static func may_turn(state: GameState, a: GameState.Actor) -> bool:
	if a.seat_index < 0 or a.seat_index >= state.seat_pass_age.size():
		return false
	var age: float = state.seat_pass_age[a.seat_index]
	return age != INF and age >= GameConfig.BOT_TURN_MIN_AFTER_PASS


## 届いているスタンプを見て、振り向くか決める
func _consider_stamps(state: GameState, me: GameState.Actor) -> void:
	# 届いているスタンプの多数決: 「見ろ」は +1、「まだ平気」は -1。
	# 前のラウンドで手下だった人のスタンプは、あまり信用しない
	var vote := 0.0
	for st in state.active_stamps.get(me.id, []):
		var w := 1.0
		if st["sender"] in state.last_minion_ids:
			w = GameConfig.BOT_PREV_MINION_WEIGHT
		elif st["sender"] == state.oni_id:
			# 鬼のスタンプはだいたい嘘なので、あまり信用しない
			w = GameConfig.BOT_ONI_STAMP_WEIGHT
		var look := Stamps.says_look(st["kind"])
		if st.get("amano", false) and rng.randf() < GameConfig.AMANO_BOT_MISREAD:
			# あまのじゃく: 届いた言葉がそのまま本当の意味(送った人が逆にしてくれている)。
			# でも、ときどき頭がこんがらがって、さらに逆に読んでしまう(うっかり)
			look = not look
		vote += w if look else -w
	var p := Personalities.params(me.personality)
	var need: float = p["threshold"]
	if me.looks_left <= 1:
		# 最後の1回は拾うために取っておきたいので、よほどそろわないと振り向かない
		need += 1.0
	if vote < need - 0.001:
		return
	# (いたずらっ子のラウンドは、届いた言葉を少し疑う)
	var trust_mult := GameConfig.PRANK_BOT_TRUST_MULT if state.prank_on else 1.0
	if rng.randf() < GameConfig.BOT_TRUST_CHANCE * p["trust"] * trust_mult:
		# 信じて振り向く。後ろにあれば拾い、なければお手つき
		state.pick_up(me.id)
		_look_left[me.id] = GameConfig.BOT_LOOK_TIME


## 座っているボット: 後ろに落とされたら、しばらくして気づいて拾う
func _update_seated(state: GameState, a: GameState.Actor, delta: float) -> void:
	if _stamp_pending.has(a.id) and may_turn(state, a):
		_stamp_pending.erase(a.id)
		if not state.active_stamps.get(a.id, []).is_empty():
			_consider_stamps(state, a)
	# カモメが自分のうしろに貝がらを置いた: 落とし物だと思って振り向いてしまうことがある(1回だけ考える)
	if state.has_shell_behind(a) and not state.has_handkerchief_behind(a) and not _shell_checked.has(a.id):
		_shell_checked[a.id] = true
		if rng.randf() < GameConfig.GULL_BOT_LOOK_CHANCE:
			_notice_left[a.id] = rng.randf_range(GameConfig.BOT_NOTICE_TIME_MIN, GameConfig.BOT_NOTICE_TIME_MAX)
	if not state.has_handkerchief_behind(a) and not (state.has_shell_behind(a) and _notice_left.has(a.id)):
		return
	if not _notice_left.has(a.id):
		# 重い落とし物ほど置く音が大きいので、早く気づく
		var k := lerpf(1.0, GameConfig.BOT_NOTICE_HEAVY, state.item_weight())
		if state.is_milked(a):
			# 牛乳がかかって前が白いと、気づくのが遅れる
			k *= GameConfig.BOT_MILK_NOTICE_MULT
		# せっかちな性格ほど早く気づく
		k *= Personalities.params(a.personality)["notice"]
		_notice_left[a.id] = rng.randf_range(GameConfig.BOT_NOTICE_TIME_MIN, GameConfig.BOT_NOTICE_TIME_MAX) * k
	_notice_left[a.id] -= delta
	# 気づいても、鬼がまだすぐ後ろ(通って BOT_TURN_MIN_AFTER_PASS 秒以内)なら待つ
	if _notice_left[a.id] <= 0.0 and may_turn(state, a):
		state.pick_up(a.id)


## 振り向いたボットは、しばらくしたら前を向く
func _update_look(state: GameState, a: GameState.Actor, delta: float) -> void:
	if not _look_left.has(a.id):
		return
	_look_left[a.id] -= delta
	if _look_left[a.id] <= 0.0:
		_look_left.erase(a.id)
		state.set_looking_back(a.id, false)


## ときどき、鬼がついさっき後ろを通った人にスタンプを送る。
## 落とされた人だけでなく、鬼が通った人にまんべんなく送る(スタンプの数で答えがわからないように)。
## 本当か嘘かは役で決まる: 普通の人はだいたい本当、手下と鬼はだいたい嘘
func _update_stamp(state: GameState, a: GameState.Actor, delta: float) -> void:
	if a.stamps_left == 0:
		return
	# 停電中は、だれの後ろも見えないので、ボットはスタンプを送らない(電気がついたら、また送る)
	if state.blackout:
		return
	# 突風で砂が舞っている間も、だれの後ろも見えにくいので送らない
	if state.gust_left > 0.0:
		return
	# 先生の見回り: 見られている間は送らずに待つ。よそ見が始まったら、少しずつずらして待っていた言葉を送る
	if state.teacher_blocks(a.id):
		_teacher_wait[a.id] = true
		_teacher_delay.erase(a.id)
		return
	var waited := false
	if _teacher_wait.has(a.id) and state.teacher_writing():
		if not _teacher_delay.has(a.id):
			_teacher_delay[a.id] = rng.randf_range(0.05, GameConfig.BOT_TEACHER_BREAK_DELAY_MAX)
		_teacher_delay[a.id] -= delta
		if _teacher_delay[a.id] > 0.0:
			return
		_teacher_wait.erase(a.id)
		_teacher_delay.erase(a.id)
		_stamp_left[a.id] = 0.0
		waited = true
	var is_oni := a.role == GameState.Role.ONI
	if not _stamp_left.has(a.id):
		if is_oni:
			_stamp_left[a.id] = rng.randf_range(GameConfig.BOT_ONI_STAMP_INTERVAL_MIN, GameConfig.BOT_ONI_STAMP_INTERVAL_MAX)
		else:
			_stamp_left[a.id] = rng.randf_range(GameConfig.BOT_STAMP_INTERVAL_MIN, GameConfig.BOT_STAMP_INTERVAL_MAX) \
					* Personalities.params(a.personality)["interval"]
	_stamp_left[a.id] -= delta
	if _stamp_left[a.id] > 0.0:
		return
	_stamp_left.erase(a.id)

	# 送れる相手のうち、表示中のスタンプがいちばん少ない人を選ぶ
	var targets := []
	var fewest := INF
	for t in state.actors:
		if t.role != GameState.Role.SEATED or state.stamp_block_reason(a.id, t.id) != "":
			continue
		# (先生に待たされていたときは、少し前に鬼が通った人にも送る)
		if state.seat_pass_age[t.seat_index] > GameConfig.BOT_STAMP_RECENT_PASS * (4.0 if waited else 1.0):
			continue
		var n: int = state.active_stamps.get(t.id, []).size()
		if n < fewest:
			fewest = n
			targets = [t]
		elif n == fewest:
			targets.append(t)
	if targets.is_empty():
		return
	var target: GameState.Actor = targets[rng.randi_range(0, targets.size() - 1)]
	var say_look := false
	var sees := state.sees_behind(a.id, target.seat_index)
	# 夜の教室: 明るい席のうしろの懐中電灯は、月の光にまぎれて気づかないことがある
	if sees and state.is_night() and state.item_index() == Items.NIGHT_FLASHLIGHT and not state.is_dark_seat(target.seat_index) \
			and state.has_handkerchief_behind(target) and state.stamp_role_of(a.id) == "normal" \
			and rng.randf() < GameConfig.BOT_FLASHLIGHT_BRIGHT_MISS:
		sees = false
	if sees:
		var honest_chance := GameConfig.BOT_NORMAL_HONEST_CHANCE
		# (蜃気楼の間は、自分に見えているもの: 本物が見えるボットには本物、蜃気楼チームのボットにはニセ)
		var behind := state.perceived_item_behind(a.id, target)
		# カモメの貝がら: 遠くからは落とし物と見分けにくいので、落とし物だと思ってしまうことがある
		if not behind and state.has_shell_behind(target) and rng.randf() < GameConfig.GULL_BOT_FOOL_CHANCE:
			behind = true
		match state.stamp_role_of(a.id):
			"minion":
				# 手下: 何もない人にはだいたい本当(ふつうの人と見分けにくく)、落とされた人には「平気」とウソをつきやすい
				honest_chance = GameConfig.BOT_MINION_HONEST_WHEN_DROPPED if behind else GameConfig.BOT_MINION_HONEST_WHEN_EMPTY
			"oni":
				honest_chance = GameConfig.BOT_ONI_HONEST_CHANCE
		say_look = behind if rng.randf() < honest_chance else not behind
	else:
		# 後ろが見えない相手(5人のときの両どなり)には当てずっぽう。間違えることがある
		say_look = rng.randf() < GameConfig.BOT_GUESS_LOOK_CHANCE
	var kind := Stamps.SAFE
	if say_look:
		kind = Stamps.DROPPED if rng.randf() < 0.65 else Stamps.TRUST
	if state.amano_on and rng.randf() >= GameConfig.AMANO_BOT_FORGET:
		# あまのじゃく: 届けたい意味の逆を押す(ときどき、逆にするのを忘れる)
		kind = Stamps.press_for(kind)
	state.send_stamp(a.id, target.id, kind)


## 追いかけっこ中、ときどき鬼か追いかける人にバナナの皮を投げる
func _update_banana(state: GameState, a: GameState.Actor, delta: float) -> void:
	if state.phase != GameState.Phase.CHASE or a.bananas_left == 0:
		return
	if not _banana_left.has(a.id):
		var go := rng.randf() < GameConfig.BOT_BANANA_CHANCE
		_banana_left[a.id] = rng.randf_range(GameConfig.BOT_BANANA_DELAY_MIN, GameConfig.BOT_BANANA_DELAY_MAX) if go else -1.0
	if _banana_left[a.id] < 0.0:
		return
	_banana_left[a.id] -= delta
	if _banana_left[a.id] <= 0.0:
		_banana_left[a.id] = -1.0
		var target := state.oni_id if rng.randf() < 0.5 else state.chaser_id
		state.throw_banana(a.id, target)


## 追いかけるボット
func _update_chaser(state: GameState, a: GameState.Actor) -> void:
	_update_runner(state, a)


## 走るボット(鬼も追いかける人も): 前の障害物を見て、列を変えてよける
## (ときどき気づかずにぶつかる)。障害物がなければ内側(近道)を走る。
## 追いかける人は、鬼のすぐ後ろまで来たら鬼と同じ列に入る(タッチしやすいように)
func _update_runner(state: GameState, a: GameState.Actor) -> void:
	if a.slip_left > 0.0:
		return
	var look := state.obstacle_ahead(a, a.lane, 3.0)
	if not look.is_empty():
		var ob: Dictionary = look["obstacle"]
		var d: float = look["dist"]
		var key := "%d|%d" % [a.id, ob["id"]]
		if not _dodge.has(key):
			_dodge[key] = rng.randf() >= GameConfig.BOT_DODGE_MISS
		if _dodge[key] and d < 2.4:
			var to := _free_lane(state, a)
			if to != a.lane:
				state.chase_lane(a.id, to - a.lane)
		return
	if a.id == state.chaser_id:
		var oni := state.get_actor(state.oni_id)
		# 周回も数えた、鬼までの道のり(ほぼ1周遅れのときに、後ろから来た鬼を追いついたと思わないように)
		var gap := state.chaser_gap_m()
		if gap < 3.0 and oni.lane != a.lane and state.obstacle_ahead(a, oni.lane, 2.5).is_empty():
			state.chase_lane(a.id, oni.lane - a.lane)
			return
	# 何もなければ内側へ(近道)
	if a.lane > 0 and state.obstacle_ahead(a, a.lane - 1, 3.0).is_empty():
		state.chase_lane(a.id, -1)


## となりの列で、前に障害物がない列(内側を先に見る)。なければ今の列
func _free_lane(state: GameState, a: GameState.Actor) -> int:
	for cand in [a.lane - 1, a.lane + 1]:
		if cand < 0 or cand >= GameConfig.LANE_RADII.size():
			continue
		if state.obstacle_ahead(a, cand, 2.6).is_empty():
			return cand
	return a.lane
