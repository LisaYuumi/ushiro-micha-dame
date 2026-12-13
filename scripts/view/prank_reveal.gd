class_name PrankReveal
extends CanvasLayer
## いたずらっ子のネタばらし: その時の場面を再現する「回想シーン」(いたずらっ子のラウンドで、書き換えが1つ以上あったときだけ)。
## 投票の結果の画面を「次へ」で閉じたあと(矢印・「+1」「手下!」などは消してから)、順位の一覧の前に。書き換え1件ずつ(全部・最大3件)。
## - 画面全体をセピア色(投票前の「さっきの場面を思い出してみよう」と同じ)。見出し「いたずらっ子は何を書きかえた?!」は、まず中央にカードで大きく出してから左上へ(HeadingCard。「1 / 3」はカードの右はし)。おさまってから再現を始める
## - カメラは投票の画面のまま(輪の全体が見える上からの視点で固定。1件ごとに寄ったりしない)。0.5秒でセピア色に変わる。
##   全員その時の席に座り、鬼はその時の場所に立つ(届いた人のすぐうしろにいたら、吹き出しが鬼の頭の上に見えないように少し先へずらす)
## - 全員の名札(自分は「(あなた)」つき。画面のはしやボタンの下にかくれないように)と、
##   その件で届いた人の頭の上の言葉だけ(書きかえられた1枚と、その時その人に届いていたほかの言葉。最大3枚)。ほかの人の頭の上には出さない。
##   場面は止まっているので、カメラが止まったときに1回だけ置き場所を決める(BubbleLayout。名札・ボタン・見出しに重ならないように)
## - 結果の文字(「お手つき!」「気づかなかった…」)は、届いた人の名札の下(重なるときは画面の下のまん中)
## 1件の再現(ゆっくり。文字の説明は出さない):
##   1. 送った人が手をふって、その人の席から紙飛行機(ふつうの大きさ。軌跡は出さない)が届く人の席へ飛ぶ(送った人の頭の上には何も出さない)
##   2. 届いた人の頭の上で開いて、本当に送った言葉のまま出る
##   3. いたずらっ子がパッと現れて、吹き出しを少し大きくして、消しゴムで消して、クレヨンで書きかえる。「にしし」と笑って去る
##   4. その後に起きたこと(お手つき: 振り向いて「お手つき!」/気づかなかった: うしろに落とし物が出て「気づかなかった…」)。なければなし
## 1件終わったら止まって「次へ ▶」を待つ(自動では進まない)。「スキップ ▶▶」で全部とばす。
## オンライン: 「次へ」「スキップ」を押せるのはホストだけ(controller)。ホストが押すと advanced(何件目か)を出し、
## 参加者の画面は follow(ホストの件) で同じ件へとぶ(スキップ・最後の「次へ」は、ホストがネタばらしを終えると全員の画面から消える)。
## 参加者の画面にはボタンを出さず、右下に小さく「ホストが進めるのを待っています…」。終わったら finished

signal finished
## ホスト(ひとりのときも): 「次へ」で次の件へ進んだ(何件目か。0から)
signal advanced(step: int)

## 「次へ」「スキップ」を押せるか(ひとり・ホスト。オンラインの参加者は false)。setup の前に決める
var controller := true

var _state: GameState
var _view: WorldView
var _items: Array = []
var _idx := -1
var _t := 0.0
var _step := 0
var _done := false
var _waiting_next := false

var _sepia_layer: CanvasLayer
var _card: HeadingCard
var _skip: Button
var _next: Button
var _wait: Control
## 名札(id -> PanelContainer)と、頭の上の言葉(id -> [{"panel", "label", "style"}])
var _tags := {}
var _heads := {}
var _plane: PaperPlane
var _imp: PrankImp
var _laugh: Label
var _pop_label: Label
## 届いて書きかえられる吹き出し
var _live: Dictionary = {}

## 1件の流れ(秒。GameConfig.PRANK_REVEAL_PACE 倍): 手をふる/紙飛行機/開く/いたずらっ子/消す/書く/にしし/去る/その後/おわり
const T_WAVE := 0.6
const T_FLY := 1.0
const T_OPEN := 2.0
const T_IMP := 2.9
const T_ERASE := 3.5
const T_WRITE := 4.4
const T_LAUGH := 5.3
const T_LEAVE := 6.1
const T_AFTER := 6.9
const T_END := 8.0
const T_END_NOTHING := 6.9
const IMP_SIZE := 110.0


## 見せる件(書き換え全部)。その後に起きたこと(お手つき・気づかなかった)があればつける
static func split_items(state: GameState) -> Array:
	var items := []
	var res: Dictionary = state.result
	for p in state.prank_log:
		var t := int(p["target"])
		var flipped := str(p["flipped"])
		var outcome := ""
		if Stamps.says_look(flipped) and t in state.round_otetsuki:
			outcome = "otetsuki"
		elif not Stamps.says_look(flipped) and str(res.get("reason", "")) == "missed" and int(res.get("loser", -1)) == t:
			outcome = "missed"
		var it: Dictionary = (p as Dictionary).duplicate()
		it["outcome"] = outcome
		items.append(it)
	return items


## 全部見たときの長さの目安(秒)
static func total_time_for(state: GameState) -> float:
	var t := 0.0
	for it in split_items(state):
		t += (T_END if str(it["outcome"]) != "" else T_END_NOTHING) * GameConfig.PRANK_REVEAL_PACE
	return t


func setup(state: GameState, view: WorldView, _hud: Hud) -> void:
	_state = state
	_view = view
	layer = 3
	_items = split_items(state)
	# 背景(床・壁・物)だけセピア色。キャラ・落とし物・吹き出しは色のまま(だれがだれか分かるように)
	# (投票の画面から、0.5秒でじわっとセピア色に変わる)
	Toon.set_bg_sepia(0.0)
	_sepia_tw = create_tween()
	_sepia_tw.tween_method(func(v: float) -> void: Toon.set_bg_sepia(v), 0.0, 1.0, GameConfig.PRANK_REVEAL_ENTER_TIME)
	var vp := _vp()
	# 見出しのカード: はじめは画面の中央に大きく出して、左上(スタンプの場所をふさがない見出しの場所)へ。
	# 「1 / 3」はカードの中の右はし。左上におさまってから1件目の再現を始める
	_card = HeadingCard.new(tr("いたずらっ子は何を書きかえた?!"), Color("C2412F"))
	_card.z_index = 5
	add_child(_card)
	_imp = PrankImp.new()
	_imp.size = Vector2(IMP_SIZE, IMP_SIZE)
	_imp.visible = false
	_imp.z_index = 3
	add_child(_imp)
	_laugh = _big_label(tr("にしし"), 32, Color("FF6B9A"))
	_laugh.visible = false
	_laugh.z_index = 3
	add_child(_laugh)
	_pop_label = _big_label("", 36, Color("C2412F"))
	_pop_label.visible = false
	_pop_label.z_index = 3
	add_child(_pop_label)
	_skip = _button(tr("スキップ ▶▶"), false)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -UiStyle.SAFE
	_skip.offset_bottom = -UiStyle.SAFE
	# 「次へ ▶」は右下(「スキップ ▶▶」の左)。キャラや吹き出しにかからないように
	_next = _button(tr("次へ ▶"), true)
	_next.custom_minimum_size = Vector2(200, 56)
	_next.anchor_left = 1.0
	_next.anchor_right = 1.0
	_next.anchor_top = 1.0
	_next.anchor_bottom = 1.0
	_next.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_next.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_next.offset_right = -UiStyle.SAFE - 230
	_next.offset_bottom = -UiStyle.SAFE
	_next.visible = false
	_wait = UiStyle.host_wait_pill()
	_wait.visible = not controller
	_skip.visible = controller
	add_child(_wait)
	# 名札(全員。足もと。鬼は「(鬼)」つきで赤。件ごとに _set_oni_tag で付けかえる)
	for a in state.actors:
		var pill := UiStyle.pill(_tag_text(a.id, -1), 20, true)
		(pill.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pill)
		_tags[a.id] = pill
	# (ボタンと待つ文字は、名札や吹き出しより手前に)
	for c in [_skip, _next, _wait]:
		move_child(c, -1)
		(c as CanvasItem).z_index = 4
	_next_item()
	_card.play_intro()


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	return l


func _button(text: String, accent: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.button(b, accent, 26, GameConfig.COLOR_PAPER if accent else GameConfig.COLOR_INK)
	add_child(b)
	return b


## 名札の文字: 名前(自分は「(あなた)」、鬼は「(鬼)」つき)
func _tag_text(id: int, oni: int) -> String:
	var a := _state.get_actor(id)
	var n := Locale.actor_name(a.display_name) if a else "?"
	if id == _state.local_player_id:
		n += tr("(あなた)")
	if id == oni:
		n += tr("(鬼)")
	return n


## 名札の「(鬼)」を、その件の鬼に付けかえる(鬼の名札は赤)
func _set_oni_tag(oni: int) -> void:
	for id in _tags:
		var pill: PanelContainer = _tags[id]
		(pill.get_child(0) as Label).text = _tag_text(int(id), oni)
		UiStyle.set_pill_color(pill, HeadOverlay.ONI_TAG_BG if int(id) == oni else GameConfig.COLOR_INK)


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func _plain_name(id: int) -> String:
	var a := _state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


## 頭の上の言葉(プレイ中の吹き出しと同じ見た目: 意味の色の地に「送った人:言葉」)。
## rec: 記録({"sender", "sender_name", "sender_oni"})。送った人は名前で(送ったときに鬼だった人は「名前(鬼)」)
func _chip(rec: Dictionary, kind: String) -> Dictionary:
	var sender := int(rec["sender"])
	var st := UiStyle.box(HeadOverlay.kind_color(kind), true, 12, 3)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 4
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var l := UiStyle.label("%s:%s" % [HeadOverlay.stamp_who(_state, rec, false, false), HeadOverlay.stamp_text(_state, sender, kind)],
			GameConfig.PRANK_REVEAL_CHIP_FONT, Color.WHITE)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	p.add_child(l)
	add_child(p)
	# (並べ方が決まるまでは出さない)
	p.visible = false
	return {"panel": p, "label": l, "style": st, "sender": sender, "scale": 1.0, "pos": Vector2.ZERO}


func _clear_heads() -> void:
	for id in _heads:
		for c in _heads[id]:
			(c["panel"] as Control).queue_free()
	_heads.clear()
	_live = {}


func _next_item() -> void:
	_idx += 1
	_waiting_next = false
	_next.visible = false
	_clear_heads()
	_placed = false
	_pop_label.remove_meta("who")
	if _plane and is_instance_valid(_plane):
		_plane.queue_free()
	_plane = null
	_imp.visible = false
	_laugh.visible = false
	_pop_label.visible = false
	if _idx >= _items.size():
		_finish()
		return
	_t = 0.0
	_step = 0
	var it: Dictionary = _items[_idx]
	_card.set_count("%d / %d" % [_idx + 1, _items.size()])
	_next.text = tr("次へ ▶")
	# その時の場面: 全員前を向いて座り、鬼はその時の場所に
	_set_oni_tag(int(it.get("oni", _state.oni_id)))
	if _view:
		var oni := int(it.get("oni", _state.oni_id))
		var op: Vector3 = it.get("oni_pos", Vector3.INF)
		var oy := float(it.get("oni_yaw", 0.0))
		if op != Vector3.INF:
			var moved := _oni_clear_of(int(it["target"]), op)
			if moved != op:
				op = moved
				oy = _ring_yaw(op)
		_view.set_prank_scene(true, oni, op, oy)
		for a in _state.actors:
			_view.set_prank_look(a.id, false)
			_view.set_prank_gesture(a.id, "")
		_view.set_prank_item_behind(_state, -1)
		# (カメラは投票の画面のまま。寄らない)
		_view.set_vote_pair(-1)
	# その件で届いた人の頭の上だけ: その時その人に届いていた言葉(新しいものを残す)+届く1枚で、最大3枚。
	# ほかの人の頭の上には出さない(鬼の頭の上にも出さない)
	var heads: Dictionary = it.get("heads", {})
	var tid0 := int(it["target"])
	var src: Array = []
	for k in heads:
		if int(k) == tid0:
			src = heads[k]
	var lst := []
	var keep := GameConfig.PRANK_REVEAL_MAX_CHIPS - 1
	for k in range(maxi(0, src.size() - keep), src.size()):
		var st: Dictionary = src[k]
		lst.append(_chip(st, str(st["kind"])))
	_heads[tid0] = lst
	# 届く1枚(まだ出さない。紙ひこうきが着いたら開く)
	_live = _chip(it, str(it["orig"]))
	_live["scale"] = 0.3
	_live["pending"] = true
	_heads[tid0].append(_live)


## 鬼が届いた人のすぐうしろにいたら(上からの視点で、吹き出しが鬼の頭の上に見えてしまう)、歩く輪にそって少し先へずらす
func _oni_clear_of(target: int, op: Vector3) -> Vector3:
	var seat := _state.round_lineup.find(target)
	if seat < 0 or seat >= _state.seat_positions.size():
		return op
	var sp: Vector3 = _state.seat_positions[seat]
	var r := maxf(Vector2(op.x, op.z).length(), 0.1)
	var ang := atan2(op.x, op.z)
	var step := 0.0
	while step < PI and Vector2(sin(ang + step) * r, cos(ang + step) * r).distance_to(Vector2(sp.x, sp.z)) < GameConfig.PRANK_REVEAL_ONI_CLEAR:
		step += 0.05
	var a2 := ang + step
	return Vector3(sin(a2) * r, op.y, cos(a2) * r)


## 歩く輪の上で、進む向き(角度が増える向き)を向く yaw(GameState._place_on_walk_ring と同じ)
static func _ring_yaw(p: Vector3) -> float:
	return atan2(p.x, p.z) - PI / 2.0


func _process(delta: float) -> void:
	if _done or _idx >= _items.size():
		return
	if not _card.is_settled():
		# (見出しのカードが左上におさまるまでは、再現を始めない)
		_layout()
		return
	if not _waiting_next:
		_t += delta / maxf(GameConfig.PRANK_REVEAL_PACE, 0.1)
	_run(_items[_idx], delta)
	_layout()


func _run(it: Dictionary, delta: float) -> void:
	var sid := int(it["sender"])
	var tid := int(it["target"])
	var t := _t
	# 1. 送った人が紙飛行機をふりかぶって、投げる
	if _step == 0 and t >= T_WAVE:
		_step = 1
		_view.set_prank_gesture(sid, "throw_ready")
	if _step == 1 and t >= T_FLY and _plane == null:
		_view.set_prank_gesture(sid, "throw")
		_plane = PaperPlane.new()
		var a := _state.get_actor(sid)
		_plane.color = a.color if a else Color.WHITE
		add_child(_plane)
		_plane.position = _head_point(sid)
		AudioDirector.sfx("ui_click", -6.0, 1.3)
	if _step == 1 and _plane and is_instance_valid(_plane):
		var k := clampf((t - T_FLY) / (T_OPEN - T_FLY), 0.0, 1.0)
		var from := _head_point(sid)
		var to := _live_point(tid)
		var p := from.lerp(to, k) + Vector2(0, -110.0 * sin(k * PI))
		if (p - _plane.position).length() > 0.5:
			_plane.rotation = (p - _plane.position).angle()
		_plane.position = p
	# 2. 届いた人の頭の上で開いて、本当に送った言葉のまま出る
	if _step == 1 and t >= T_OPEN:
		_step = 2
		_view.set_prank_gesture(sid, "")
		if _plane and is_instance_valid(_plane):
			_plane.queue_free()
		_plane = null
		_live.erase("pending")
		_live["scale"] = 0.3
		(_live["panel"] as Control).visible = _placed
		AudioDirector.sfx("vote_pon", -6.0)
	# 3. いたずらっ子がパッと現れる → 吹き出しを少し大きく → 消して書きかえる → にしし → 去る
	if _step == 2 and t >= T_IMP:
		_step = 3
		_imp.visible = true
		_imp.tool = ""
		_imp.scale = Vector2(0.2, 0.2)
		_imp.pivot_offset = Vector2(IMP_SIZE, IMP_SIZE) * 0.5
		_imp.create_tween().tween_property(_imp, "scale", Vector2.ONE, 0.18)
		AudioDirector.sfx("eraser_pon", -8.0, 1.4)
	if _step >= 2 and not _live.is_empty():
		# 開いたとき小さく→ふつう。いたずらっ子が書きかえる間は少し大きく(消して書くところが見えるように)。
		# 大きい間だけ、いちばん手前に出す(書きかえ終わったら元の大きさ・元の重なりに戻す)
		var big := _step >= 3 and t < T_LEAVE
		var want := 1.6 if big else 1.0
		_live["scale"] = move_toward(float(_live["scale"]), want, delta * 4.0)
		var lp: Control = _live["panel"]
		lp.z_index = 2 if big or float(_live["scale"]) > 1.01 else 0
	if _step == 3 and t >= T_ERASE:
		_step = 4
		_imp.tool = "eraser"
		AudioDirector.sfx("prank_erase", -4.0)
	if _step == 4:
		var e := clampf((t - T_ERASE) / (T_WRITE - T_ERASE), 0.0, 1.0)
		(_live["label"] as Label).visible_ratio = 1.0 - e
	if _step == 4 and t >= T_WRITE:
		_step = 5
		_imp.tool = "crayon"
		var flipped := str(it["flipped"])
		var l: Label = _live["label"]
		l.text = "%s:%s" % [HeadOverlay.stamp_who(_state, it, false, false), HeadOverlay.stamp_text(_state, sid, flipped)]
		l.visible_ratio = 0.0
		(_live["style"] as StyleBoxFlat).bg_color = HeadOverlay.kind_color(flipped)
		AudioDirector.sfx("prank_write", -4.0)
	if _step == 5:
		var w := clampf((t - T_WRITE) / (T_LAUGH - T_WRITE), 0.0, 1.0)
		(_live["label"] as Label).visible_ratio = w
	if _step == 5 and t >= T_LAUGH:
		_step = 6
		(_live["label"] as Label).visible_ratio = 1.0
		_imp.tool = ""
		_laugh.visible = true
		AudioDirector.sfx("prank_laugh", -4.0)
	if _step == 6 and t >= T_LEAVE:
		_step = 7
		_laugh.visible = false
		var tw := _imp.create_tween()
		tw.tween_property(_imp, "scale", Vector2(0.1, 0.1), 0.2)
		tw.tween_callback(func() -> void: _imp.visible = false)
	# 4. その後に起きたこと
	var outcome := str(it["outcome"])
	if _step == 7 and t >= T_AFTER and outcome != "":
		_step = 8
		match outcome:
			"otetsuki":
				_view.set_prank_look(tid, true)
				_pop_text(tid, tr("お手つき!"))
				AudioDirector.sfx("gaan", -8.0)
			"missed":
				_view.set_prank_item_behind(_state, tid)
				_pop_text(tid, tr("気づかなかった…"))
				AudioDirector.sfx("oops", -8.0)
	# おわり: 止まって「次へ」を待つ
	var end := T_END if outcome != "" else T_END_NOTHING
	if not _waiting_next and t >= end:
		_waiting_next = true
		if controller:
			_next.visible = true
			_pop(_next)


func _pop_text(id: int, text: String) -> void:
	_pop_label.text = text
	_pop_label.reset_size()
	_pop_label.set_meta("who", id)
	_place_pop(id)
	_pop(_pop_label)


func _pop(c: Control) -> void:
	c.visible = true
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.3, 0.3)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.1, 1.1), 0.12)
	tw.tween_property(c, "scale", Vector2.ONE, 0.08)


## その人の頭の上(画面の位置)
func _head_point(id: int) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return _vp() * 0.5
	# (座っている人は頭が低いので、決まった高さではなく、その人の頭のすぐ上)
	var p := _view.actor_head_point(id)
	return cam.unproject_position(p) if not cam.is_position_behind(p) else _vp() * 0.5


## 吹き出しの並べ方を決めたか(カメラが止まったときに1回だけ)
var _placed := false
## 並べた吹き出しのかたまり(id -> Rect2)
var _blocks := {}


## 届く1枚が開く場所(並べ方が決まる前は頭の上)
func _live_point(id: int) -> Vector2:
	if _placed and not _live.is_empty():
		var p: Vector2 = _live["pos"]
		var c: Control = _live["panel"]
		c.reset_size()
		return p + Vector2(c.size.x * 0.5, c.size.y * 0.5)
	return _head_point(id)


## 名札(足もと)は毎フレーム場所合わせ。頭の上の言葉は、カメラが止まったら1回だけ並べ方を決めて、そのまま
func _layout() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return
	var vp := _vp()
	for id in _tags:
		var pill: Control = _tags[id]
		var foot := _view.actor_point(id, 0.0)
		if cam.is_position_behind(foot):
			pill.visible = false
			continue
		pill.visible = true
		var sp := cam.unproject_position(foot)
		pill.reset_size()
		var pr := Rect2(Vector2(sp.x - pill.size.x * 0.5, sp.y + 4.0), pill.size)
		pr = BubbleLayout.clamp_into(pr, Rect2(4.0, 8.0, vp.x - 8.0, vp.y - 12.0))
		# (「スキップ ▶▶」「次へ ▶」の下にかくれないように、重なるならボタンの上へ)
		for b in [_skip, _next, _wait]:
			if not (b as Control).visible:
				continue
			var br := (b as Control).get_global_rect().grow(4.0)
			if pr.intersects(br):
				pr.position.y = br.position.y - pr.size.y - 2.0
		pill.position = pr.position.floor()
	if not _placed and _view.cam_settled():
		_place_all()
	if _placed:
		for id in _heads:
			for c in _heads[id]:
				var p: PanelContainer = c["panel"]
				p.reset_size()
				var sc: float = c["scale"]
				# (下のまん中を中心に大きくする)
				p.pivot_offset = Vector2(p.size.x * 0.5, p.size.y)
				p.scale = Vector2(sc, sc)
				var slot: Vector2 = c["pos"]
				var w: float = c.get("slot_w", p.size.x)
				# (書きかえで文字の長さが変わっても、場所のまん中はそのまま)
				p.position = Vector2(slot.x + (w - p.size.x) * 0.5, slot.y).floor()
	if not _live.is_empty() and _imp.visible:
		var lp: Control = _live["panel"]
		var r := lp.get_global_rect()
		_imp.position = Vector2(r.end.x - IMP_SIZE * 0.25, r.position.y - IMP_SIZE * 0.8)
		if _step == 4:
			var e := clampf((_t - T_ERASE) / (T_WRITE - T_ERASE), 0.0, 1.0)
			_imp.position.x = r.position.x + r.size.x * (0.1 + 0.8 * e) - IMP_SIZE * 0.5
		elif _step == 5:
			var w := clampf((_t - T_WRITE) / (T_LAUGH - T_WRITE), 0.0, 1.0)
			_imp.position.x = r.position.x + r.size.x * (0.1 + 0.8 * w) - IMP_SIZE * 0.5
		_laugh.reset_size()
		_laugh.position = _imp.position + Vector2(IMP_SIZE * 0.9, IMP_SIZE * 0.2)
	if _pop_label.visible and _pop_label.has_meta("who"):
		_place_pop(int(_pop_label.get_meta("who")))


static func _overlap(r: Rect2, list: Array[Rect2]) -> float:
	var sum := 0.0
	for o in list:
		var i := r.intersection(o)
		if i.has_area():
			sum += i.get_area()
	return sum


## 頭の上の言葉の並べ方を決める(1回だけ)。BubbleLayout.stack_above(全部の画面で同じ決め方):
## 届いた人の頭の真上に、下から積む(古いものが下、届く1枚がいちばん上)。横にはずらさない。鬼の頭の上には出さない
func _place_all() -> void:
	_placed = true
	_blocks.clear()
	_stamp_layout.clear()
	var area := Rect2(4.0, 8.0, _vp().x - 8.0, _vp().y - 12.0)
	var entries := []
	for id in _heads:
		var lst: Array = _heads[id]
		if lst.is_empty() or int(id) == _oni_now():
			continue
		var w := 0.0
		var h := 0.0
		for c in lst:
			var p: Control = c["panel"]
			p.reset_size()
			w = maxf(w, p.size.x)
			h += p.size.y + 3.0
		# (届く1枚は、書きかえで少し長くなることがあるので、横によゆう)
		w += 12.0
		h -= 3.0
		entries.append({"id": int(id), "head": _head_point(int(id)), "size": Vector2(w, h)})
	var blocks := BubbleLayout.stack_above(entries, area)
	for e in entries:
		var id: int = e["id"]
		var best: Rect2 = blocks[id]
		_blocks[id] = best
		_stamp_layout.append({"target": id, "rect": best, "head": e["head"], "area": area})
		var lst: Array = _heads[id]
		var sizes := []
		for c in lst:
			sizes.append((c["panel"] as Control).size)
		var pos := BubbleLayout.stack_items(best, sizes, 3.0)
		for k in lst.size():
			var c: Dictionary = lst[k]
			c["pos"] = Vector2(best.position.x, (pos[k] as Vector2).y)
			c["slot_w"] = best.size.x
			if not c.get("pending", false):
				(c["panel"] as Control).visible = true


## いまの件の鬼
func _oni_now() -> int:
	if _idx >= 0 and _idx < _items.size():
		return int(_items[_idx].get("oni", _state.oni_id))
	return _state.oni_id


## いまの画面のスタンプの場所(テスト用): [{"target", "rect", "head", "area"}]
var _stamp_layout: Array = []


func stamp_layout() -> Array:
	return _stamp_layout


## 結果の文字: 届いた人の名札の下。吹き出し・ボタンに重なるときは、画面の下のまん中
func _place_pop(id: int) -> void:
	var vp := _vp()
	_pop_label.reset_size()
	var sz := _pop_label.size
	var pos := Vector2(vp.x * 0.5 - sz.x * 0.5, vp.y - sz.y - 96.0)
	if _tags.has(id) and (_tags[id] as Control).visible:
		var pill: Control = _tags[id]
		var cand := Vector2(pill.position.x + pill.size.x * 0.5 - sz.x * 0.5, pill.position.y + pill.size.y + 4.0)
		cand.x = clampf(cand.x, 4.0, vp.x - sz.x - 4.0)
		var r := Rect2(cand, sz)
		var hit: Array[Rect2] = []
		for b in _blocks.values():
			hit.append(b)
		for b in [_skip, _next, _wait]:
			if (b as Control).visible:
				hit.append((b as Control).get_global_rect())
		for t in _tags:
			if int(t) != id and (_tags[t] as Control).visible:
				hit.append(Rect2((_tags[t] as Control).position, (_tags[t] as Control).size))
		if r.end.y <= vp.y - 4.0 and _overlap(r, hit) <= 0.0:
			pos = cand
	_pop_label.position = pos.floor()


## 「次へ ▶」(ホスト・ひとり): その件の終わりで押すと次の件へ(途中なら何もしない)
func advance() -> void:
	if _done or not controller:
		return
	if _waiting_next:
		_next_item()
		if not _done:
			advanced.emit(_idx)


## スキップ(ホスト・ひとり): 全部とばす(オンラインでは、ホストがネタばらしを終えると全員の画面から消える)
func skip() -> void:
	if controller:
		_finish()


## 今見せている件(0から)
func step() -> int:
	return _idx


## その件の終わりで「次へ」を待っているか
func waiting_next() -> bool:
	return _waiting_next and not _done


## 参加者: ホストが見せている件まで、すぐとぶ(途中の再現は打ち切る)
func follow(target: int) -> void:
	var guard := 0
	while not _done and _idx < mini(target, _items.size() - 1) and guard < 16:
		_next_item()
		guard += 1


func is_running() -> bool:
	return not _done


func _input(event: InputEvent) -> void:
	if _done:
		return
	var tap: bool = (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not tap:
		return
	get_viewport().set_input_as_handled()
	if _skip.visible and _skip.get_global_rect().grow(8.0).has_point(event.position):
		AudioDirector.click()
		skip()
	elif _next.visible and _next.get_global_rect().grow(8.0).has_point(event.position):
		AudioDirector.click()
		advance()


## すぐ全部消す(試合の終わりの演出に進むとき。finished は出さない)
func close() -> void:
	if _done:
		return
	_done = true
	_hide_all()


var _sepia_tw: Tween


func _hide_all() -> void:
	if _sepia_tw and _sepia_tw.is_valid():
		_sepia_tw.kill()
	_clear_heads()
	for c in [_card, _skip, _next, _imp, _laugh, _pop_label, _wait]:
		(c as CanvasItem).visible = false
	for id in _tags:
		(_tags[id] as Control).visible = false
	if _plane and is_instance_valid(_plane):
		_plane.queue_free()
	Toon.set_bg_sepia(0.0)
	if _view and is_instance_valid(_view):
		_view.set_prank_scene(false)
		_view.set_vote_pair(-1)


func _finish() -> void:
	if _done:
		return
	_done = true
	_hide_all()
	finished.emit()


func _exit_tree() -> void:
	if _sepia_tw and _sepia_tw.is_valid():
		_sepia_tw.kill()
	Toon.set_bg_sepia(0.0)
	if _view and is_instance_valid(_view):
		_view.set_prank_scene(false)
		_view.set_vote_pair(-1)
