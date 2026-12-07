class_name PrankReveal
extends CanvasLayer
## いたずらっ子のネタばらし: その時の場面を再現する「回想シーン」(いたずらっ子のラウンドで、書き換えが1つ以上あったときだけ)。
## 投票の結果の画面を「次へ」で閉じたあと(矢印・「+1」「手下!」などは消してから)、順位の一覧の前に。書き換え1件ずつ(全部・最大3件)。
## - 画面全体をセピア色(投票前の「さっきの場面を思い出してみよう」と同じ)。上に「いたずらっ子は何を書きかえた?!」と「1 / 3」だけ
## - 投票の画面(真上)から入るときは、0.5秒でセピア色に変わりながら、送った人と届いた人が両方入るカメラへなめらかに動く。
##   件が変わるときも、なめらかに動く。全員その時の席に座り、鬼はその時の場所に立つ
## - 全員の名札(自分は「(あなた)」つき)と、その時みんなの頭の上に出ていた言葉(受け取っていた言葉)を出す(1人最大3枚、小さめ)。
##   場面は止まっているので、カメラが止まったときに1回だけ並べ方を決める(となりの人の吹き出し・名札・ボタンに重ならないように、上や横にずらす)
## - 結果の文字(「お手つき!」「気づかなかった…」)は、届いた人の名札の下(重なるときは画面の下のまん中)
## 1件の再現(ゆっくり。文字の説明は出さない):
##   1. 送った人が手をふって、その人の席から紙飛行機が届く人の席へ飛ぶ(送った人の頭の上には何も出さない)
##   2. 届いた人の頭の上で開いて、本当に送った言葉のまま出る
##   3. いたずらっ子がパッと現れて、吹き出しを少し大きくして、消しゴムで消して、クレヨンで書きかえる。「にしし」と笑って去る
##   4. その後に起きたこと(お手つき: 振り向いて「お手つき!」/気づかなかった: うしろに落とし物が出て「気づかなかった…」)。なければなし
## 1件終わったら止まって「次へ ▶」を待つ(自動では進まない)。「スキップ ▶▶」で全部とばす(どちらも自分の画面だけ)。
## 終わったら finished(オンラインでは、全員が見終わるか PRANK_REVEAL_WAIT_MAX 秒たったら、ルールを動かす人が次へ進める)

signal finished

var _state: GameState
var _view: WorldView
var _items: Array = []
var _idx := -1
var _t := 0.0
var _step := 0
var _done := false
var _waiting_next := false

var _sepia_layer: CanvasLayer
var _title: Label
var _count: Label
var _skip: Button
var _next: Button
var _wait: Label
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
	_title = _big_label(tr("いたずらっ子は何を書きかえた?!"), 40, Color("C2412F"))
	_title.position = Vector2(0, 16)
	_title.size = Vector2(vp.x, 56)
	add_child(_title)
	_count = _big_label("", 28, GameConfig.COLOR_INK)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# (右上の⚙にかからないように、その左に)
	_count.position = Vector2(vp.x - UiStyle.SAFE - 110 - 160, 24)
	_count.size = Vector2(160, 40)
	add_child(_count)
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
	_wait = _big_label(tr("みんなを待っています…"), 26, GameConfig.COLOR_INK)
	_wait.position = Vector2(0, vp.y - 70)
	_wait.size = Vector2(vp.x, 40)
	_wait.visible = false
	add_child(_wait)
	# 名札(全員。足もと)
	for a in state.actors:
		var n := Locale.actor_name(a.display_name)
		if a.id == state.local_player_id:
			n += tr("(あなた)")
		var pill := UiStyle.pill(n, 20, true)
		(pill.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pill)
		_tags[a.id] = pill
	_trail = Control.new()
	_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trail.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trail.draw.connect(_draw_trail)
	add_child(_trail)
	move_child(_trail, 0)
	# (ボタンと待つ文字は、名札や吹き出しより手前に)
	for c in [_skip, _next, _wait]:
		move_child(c, -1)
		(c as CanvasItem).z_index = 4
	_next_item()


## 紙飛行機の点線の軌跡(飛んだあと少しの間残る)
var _trail: Control
var _trail_pts: PackedVector2Array = PackedVector2Array()
var _trail_a := 0.0


func _draw_trail() -> void:
	if _trail_pts.size() < 2 or _trail_a <= 0.0:
		return
	var col := Color(1, 1, 1, 0.9 * _trail_a)
	var ink := Color(GameConfig.COLOR_INK, 0.7 * _trail_a)
	var acc := 0.0
	for i in range(1, _trail_pts.size()):
		var a := _trail_pts[i - 1]
		var b := _trail_pts[i]
		var seg := a.distance_to(b)
		var d := 0.0
		while d < seg:
			if fmod(acc + d, 26.0) < 1.0:
				var p := a.lerp(b, d / seg)
				_trail.draw_circle(p, 7.5, ink)
				_trail.draw_circle(p, 5.5, col)
			d += 1.0
		acc += seg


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


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func _plain_name(id: int) -> String:
	var a := _state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


## 頭の上の言葉(プレイ中の吹き出しと同じ見た目: 意味の色の地に「送った人:言葉」)
func _chip(sender: int, kind: String) -> Dictionary:
	var st := UiStyle.box(HeadOverlay.kind_color(kind), true, 12, 3)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 4
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var l := UiStyle.label("%s:%s" % [_plain_name(sender), HeadOverlay.stamp_text(_state, sender, kind)],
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
	_trail_pts = PackedVector2Array()
	_trail_a = 0.0
	if _trail:
		_trail.queue_redraw()
	_imp.visible = false
	_laugh.visible = false
	_pop_label.visible = false
	if _idx >= _items.size():
		_finish()
		return
	_t = 0.0
	_step = 0
	var it: Dictionary = _items[_idx]
	_count.text = "%d / %d" % [_idx + 1, _items.size()]
	_next.text = tr("次へ ▶")
	# その時の場面: 全員前を向いて座り、鬼はその時の場所に
	if _view:
		_view.set_prank_scene(true, _state.oni_id, it.get("oni_pos", Vector3.INF), float(it.get("oni_yaw", 0.0)))
		for a in _state.actors:
			_view.set_prank_look(a.id, false)
			_view.set_prank_gesture(a.id, "")
		_view.set_prank_item_behind(_state, -1)
		# (送った人と届いた人が両方入るくらいまで寄る。投票の画面からは0.5秒、件が変わるときは少しゆっくり、なめらかに動く)
		_view.set_vote_pair(int(it["sender"]), int(it["target"]),
				GameConfig.PRANK_REVEAL_ENTER_TIME if _idx == 0 else GameConfig.PRANK_REVEAL_MOVE_TIME)
	# その時みんなの頭の上に出ていた言葉(1人最大3枚。新しいものを残す。届く人は、届く1枚の分をあけておく)
	var heads: Dictionary = it.get("heads", {})
	var tid0 := int(it["target"])
	for tid in heads:
		var lst := []
		var src: Array = heads[tid]
		var keep := GameConfig.PRANK_REVEAL_MAX_CHIPS - (1 if int(tid) == tid0 else 0)
		for k in range(maxi(0, src.size() - keep), src.size()):
			var st: Dictionary = src[k]
			lst.append(_chip(int(st["sender"]), str(st["kind"])))
		_heads[int(tid)] = lst
	# 届く1枚(まだ出さない。紙ひこうきが着いたら開く)
	_live = _chip(int(it["sender"]), str(it["orig"]))
	_live["scale"] = 0.3
	_live["pending"] = true
	if not _heads.has(tid0):
		_heads[tid0] = []
	_heads[tid0].append(_live)


func _process(delta: float) -> void:
	if _done or _idx >= _items.size():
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
		# (見逃さないように大きく)
		_plane.scale = Vector2.ONE * GameConfig.PRANK_REVEAL_PLANE_SCALE
		add_child(_plane)
		_plane.position = _head_point(sid)
		_trail_pts = PackedVector2Array([_plane.position])
		_trail_a = 1.0
		AudioDirector.sfx("ui_click", -6.0, 1.3)
	if _step == 1 and _plane and is_instance_valid(_plane):
		var k := clampf((t - T_FLY) / (T_OPEN - T_FLY), 0.0, 1.0)
		var from := _head_point(sid)
		var to := _live_point(tid)
		var p := from.lerp(to, k) + Vector2(0, -110.0 * sin(k * PI))
		if (p - _plane.position).length() > 0.5:
			_plane.rotation = (p - _plane.position).angle()
		_plane.position = p
		if _trail_pts.is_empty() or _trail_pts[_trail_pts.size() - 1].distance_to(p) > 6.0:
			_trail_pts.append(p)
		_trail.queue_redraw()
	# (点線の軌跡は、着いたあと少しして消える)
	if _step >= 2 and _trail_a > 0.0:
		_trail_a = maxf(0.0, 1.0 - (t - T_OPEN - 1.2) / 0.8) if t > T_OPEN + 1.2 else 1.0
		_trail.queue_redraw()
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
		l.text = "%s:%s" % [_plain_name(sid), HeadOverlay.stamp_text(_state, sid, flipped)]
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
		pill.position = Vector2(clampf(sp.x - pill.size.x * 0.5, 4.0, vp.x - pill.size.x - 4.0), minf(sp.y + 4.0, vp.y - pill.size.y - 4.0)).floor()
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


## よけるもの: 名札・上の見出し・右下のボタン
func _obstacles() -> Array[Rect2]:
	var vp := _vp()
	var out: Array[Rect2] = [Rect2(0, 0, vp.x, 72)]
	for id in _tags:
		var pill: Control = _tags[id]
		if pill.visible:
			out.append(Rect2(pill.position, pill.size).grow(3.0))
	for b in [_skip, _next]:
		out.append((b as Control).get_global_rect().grow(6.0))
	return out


static func _overlap(r: Rect2, list: Array[Rect2]) -> float:
	var sum := 0.0
	for o in list:
		var i := r.intersection(o)
		if i.has_area():
			sum += i.get_area()
	return sum


## 頭の上の言葉の並べ方を決める(1回だけ)。届く人から順に、頭の上に置けるか試し、重なるなら上や横にずらす
func _place_all() -> void:
	_placed = true
	_blocks.clear()
	var vp := _vp()
	var avoid := _obstacles()
	var tid := int(_items[_idx]["target"]) if _idx < _items.size() else -1
	var order: Array = _heads.keys()
	# (届く人が先。そのあとは、画面の上の人から)
	order.sort_custom(func(a, b) -> bool:
		if int(a) == tid or int(b) == tid:
			return int(a) == tid
		return _head_point(int(a)).y < _head_point(int(b)).y)
	for id in order:
		var lst: Array = _heads[id]
		if lst.is_empty():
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
		var hp := _head_point(int(id))
		var best := Rect2()
		var best_cost := INF
		for dy in [0.0, -16.0, -32.0, -48.0, -64.0, -84.0, -104.0, -128.0]:
			for dxk in [0.0, -0.6, 0.6, -1.1, 1.1]:
				var dx: float = float(dxk) * (w + 10.0)
				var r := Rect2(hp.x - w * 0.5 + dx, hp.y - 6.0 - h + float(dy), w, h)
				r.position.x = clampf(r.position.x, 4.0, vp.x - w - 4.0)
				r.position.y = clampf(r.position.y, 76.0, vp.y - h - 4.0)
				var cost := _overlap(r, avoid) * 50.0 + absf(dx) * 1.3 + absf(float(dy)) + r.get_center().distance_to(Vector2(hp.x, hp.y - h * 0.5)) * 0.2
				if cost < best_cost:
					best_cost = cost
					best = r
		avoid.append(best.grow(4.0))
		_blocks[int(id)] = best
		# 下から積む(古いものが下、新しいもの(届く1枚)がいちばん上)
		var y := best.end.y
		for c in lst:
			var p: Control = c["panel"]
			y -= p.size.y
			c["pos"] = Vector2(best.position.x, y)
			c["slot_w"] = best.size.x
			y -= 3.0
			if not c.get("pending", false):
				p.visible = true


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
		for b in [_skip, _next]:
			hit.append((b as Control).get_global_rect())
		for t in _tags:
			if int(t) != id and (_tags[t] as Control).visible:
				hit.append(Rect2((_tags[t] as Control).position, (_tags[t] as Control).size))
		if r.end.y <= vp.y - 4.0 and _overlap(r, hit) <= 0.0:
			pos = cand
	_pop_label.position = pos.floor()


## 「次へ ▶」: 次の件へ(1件の途中なら、その件の終わりまでとばす)
func advance() -> void:
	if _done:
		return
	if _waiting_next:
		_next_item()


## スキップ: 全部とばす(自分の画面だけ)
func skip() -> void:
	_finish()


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
	for c in [_title, _count, _skip, _next, _imp, _laugh, _pop_label, _wait]:
		(c as CanvasItem).visible = false
	for id in _tags:
		(_tags[id] as Control).visible = false
	if _plane and is_instance_valid(_plane):
		_plane.queue_free()
	_trail_a = 0.0
	if _trail:
		_trail.queue_redraw()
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


## 先に見終わった: みんなを待っている間の小さな文字(オンライン)
func show_waiting() -> void:
	_wait.visible = true


func _exit_tree() -> void:
	if _sepia_tw and _sepia_tw.is_valid():
		_sepia_tw.kill()
	Toon.set_bg_sepia(0.0)
	if _view and is_instance_valid(_view):
		_view.set_prank_scene(false)
		_view.set_vote_pair(-1)
