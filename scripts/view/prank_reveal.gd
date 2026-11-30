class_name PrankReveal
extends CanvasLayer
## いたずらっ子のネタばらし(いたずらっ子のラウンドで、書き換えが1つ以上あったときだけ)。
## 投票の結果のあと「次へ」を押したら、順位の一覧の前に。書き換えられた人(送った人)の目線で、起きたことを再現する。
## じっくり見せる(1件 GameConfig.PRANK_REVEAL_ITEM_TIME 秒)のは、書き換えのせいで受け取った人がお手つきした・
## 落とされたのに気づかなかった件だけ:
##   1. 「〇〇の画面では…」→ カメラを送った人の席の目線にして、受け取った人を見る
##   2. 受け取った人の頭の上の吹き出しに、本当に押した言葉(「あなた:平気👍」)
##   3. いたずらっ子が飛んできて、消しゴムで消して、クレヨンで書き換える(本人の画面と同じ)
##   4. 「△△には、こう届いた!」→ カメラを受け取った人の目線に。紙飛行機で書き換えた言葉が届く
##   5. 結果(「△△はお手つき!」「△△は落とされたのに気づかなかった!」)
## それ以外の件は、最後に1行ずつまとめて出す。タップで次の件へ、「スキップ ▶▶」で全部とばす(自分の画面だけ)。
## 終わったら finished(オンラインでは、全員が見終わるか時間がたったら、ルールを動かす人が次へ進める)

signal finished

var _state: GameState
var _view: WorldView
var _hud: Hud
var _detail: Array = []
var _summary: Array = []
var _t := 0.0
var _phase := "intro" # intro / item / summary / done
var _idx := -1
var _item_t := 0.0
var _imp: PrankImp
var _laugh: Label
var _title: Label
var _bubble: PanelContainer
var _bubble_style: StyleBoxFlat
var _word: Label
var _card: PanelContainer
var _card_style: StyleBoxFlat
var _card_from: Label
var _card_word: Label
var _plane: PaperPlane
var _summary_box: PanelContainer
var _skip: Button
var _wait: Label
var _step := 0

const INTRO_TIME := 1.4
const IMP_SIZE := 120.0


## 見せる件と、まとめる件に分ける
static func split_items(state: GameState) -> Array:
	var detail := []
	var summary := []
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
		if outcome != "":
			detail.append(it)
		else:
			summary.append(it)
	return [detail, summary]


## 全部見たときの長さ(秒。オンラインで、ルールを動かす人が待つ時間の目安)
static func total_time_for(state: GameState) -> float:
	var parts := split_items(state)
	var t := INTRO_TIME + GameConfig.PRANK_REVEAL_ITEM_TIME * (parts[0] as Array).size()
	if not (parts[1] as Array).is_empty():
		t += GameConfig.PRANK_REVEAL_SUMMARY_TIME
	return t


func setup(state: GameState, view: WorldView, hud: Hud) -> void:
	_state = state
	_view = view
	_hud = hud
	layer = 3
	var parts := split_items(state)
	_detail = parts[0]
	_summary = parts[1]
	var vp := _vp()
	# 上のまん中の大きな文字(「〇〇の画面では…」など)
	_title = _big_label("", 40)
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.offset_top = 22
	_title.offset_bottom = 82
	add_child(_title)
	_imp = PrankImp.new()
	_imp.size = Vector2(IMP_SIZE, IMP_SIZE)
	add_child(_imp)
	_imp.position = Vector2(vp.x + 40.0, vp.y * 0.2)
	_laugh = _big_label(tr("にしし"), 40)
	_laugh.add_theme_color_override("font_color", Color("FF6B9A"))
	_laugh.visible = false
	add_child(_laugh)
	# 受け取った人の頭の上の吹き出し(送った人の画面で見えていたもの)
	_bubble_style = UiStyle.box(Color.WHITE, true, 20, 5)
	_bubble_style.content_margin_left = 22
	_bubble_style.content_margin_right = 22
	_bubble_style.content_margin_top = 8
	_bubble_style.content_margin_bottom = 10
	_bubble = PanelContainer.new()
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_theme_stylebox_override("panel", _bubble_style)
	_bubble.visible = false
	add_child(_bubble)
	_word = UiStyle.label("", GameConfig.PRANK_REVEAL_FONT, GameConfig.COLOR_INK)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# (消している・書いている途中も、吹き出しの大きさは変えない)
	_word.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_bubble.add_child(_word)
	# 受け取った人の画面に届いたカード
	_card_style = UiStyle.box(Color.WHITE, true, 18, 6)
	_card_style.content_margin_left = 20
	_card_style.content_margin_right = 20
	_card_style.content_margin_top = 4
	_card_style.content_margin_bottom = 8
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", _card_style)
	_card.visible = false
	add_child(_card)
	var cbox := VBoxContainer.new()
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(cbox)
	_card_from = UiStyle.label("", 22, GameConfig.COLOR_INK)
	cbox.add_child(_card_from)
	_card_word = UiStyle.label("", GameConfig.PRANK_REVEAL_FONT, GameConfig.COLOR_INK)
	cbox.add_child(_card_word)
	_skip = Button.new()
	_skip.text = tr("スキップ ▶▶")
	_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.button(_skip, false, 26, GameConfig.COLOR_INK)
	add_child(_skip)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -UiStyle.SAFE
	_skip.offset_bottom = -UiStyle.SAFE
	_wait = _big_label(tr("みんなを待っています…"), 26)
	_wait.anchor_left = 0.0
	_wait.anchor_right = 1.0
	_wait.anchor_top = 1.0
	_wait.anchor_bottom = 1.0
	_wait.offset_top = -70
	_wait.offset_bottom = -30
	_wait.visible = false
	add_child(_wait)
	if _hud:
		_hud.show_banner(tr("いたずらっ子のしわざ!"), Color("E5483B"), INTRO_TIME, 84)
	AudioDirector.sfx("prank_laugh", -4.0)


func _big_label(text: String, size: int) -> Label:
	var l := UiStyle.label(text, size, GameConfig.COLOR_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 12)
	return l


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func is_running() -> bool:
	return _phase != "done"


func _name(id: int) -> String:
	return HeadOverlay.evidence_name(_state, id)


func _process(delta: float) -> void:
	if _phase == "done":
		return
	_t += delta
	var vp := _vp()
	match _phase:
		"intro":
			var k := clampf(_t / 0.45, 0.0, 1.0)
			var goal := Vector2(vp.x * 0.5 - IMP_SIZE * 0.5, vp.y * 0.3)
			_imp.position = Vector2(vp.x + 40.0, vp.y * 0.15).lerp(goal, 1.0 - pow(1.0 - k, 3.0))
			_imp.grin = 1.0 + 0.3 * absf(sin(_t * 12.0))
			_laugh.visible = _t > 0.4
			_laugh.reset_size()
			_laugh.position = _imp.position + Vector2(IMP_SIZE * 0.9, IMP_SIZE * 0.2 + sin(_t * 14.0) * 4.0)
			if _t >= INTRO_TIME:
				_laugh.visible = false
				_next_item()
		"item":
			_item_t += delta
			_run_item(vp, delta)
			if _item_t >= GameConfig.PRANK_REVEAL_ITEM_TIME:
				_next_item()
		"summary":
			_imp.position = _imp.position.lerp(Vector2(vp.x + 200.0, -200.0), delta * 3.0)
			if _t >= GameConfig.PRANK_REVEAL_SUMMARY_TIME:
				_finish()


func _next_item() -> void:
	_idx += 1
	_bubble.visible = false
	_card.visible = false
	if _plane and is_instance_valid(_plane):
		_plane.queue_free()
	_plane = null
	if _idx >= _detail.size():
		_view.set_vote_eye(-1)
		_title.text = ""
		if _summary.is_empty():
			_finish()
		else:
			_show_summary()
		return
	_phase = "item"
	_item_t = 0.0
	_step = 0
	var it: Dictionary = _detail[_idx]
	var sid := int(it["sender"])
	var tid := int(it["target"])
	_title.text = tr("%sの画面では…") % _name(sid)
	_view.set_vote_eye(sid, tid)
	_imp.tool = ""
	_imp.position = Vector2(_vp().x + 40.0, _vp().y * 0.1)


## 1件: 送った人の目線 → 吹き出しの書き換え → 受け取った人の目線 → 紙飛行機 → 結果
func _run_item(vp: Vector2, delta: float) -> void:
	var it: Dictionary = _detail[_idx]
	var sid := int(it["sender"])
	var tid := int(it["target"])
	var k := _item_t / GameConfig.PRANK_REVEAL_ITEM_TIME
	var orig := str(it["orig"])
	var flipped := str(it["flipped"])
	var cam := get_viewport().get_camera_3d()
	if k < 0.6:
		# 送った人の目線: 受け取った人の頭の上に吹き出し
		if _step == 0 and k >= 0.08:
			_step = 1
			_word.text = "%s:%s" % [tr("あなた"), HeadOverlay.stamp_text(_state, sid, orig)]
			_word.visible_ratio = 1.0
			_word.add_theme_color_override("font_color", HeadOverlay.kind_color(orig))
			_bubble_style.border_color = HeadOverlay.kind_color(orig)
			_bubble.visible = true
			_bubble.reset_size()
			AudioDirector.sfx("vote_pon", -6.0)
		var head := vp * Vector2(0.5, 0.35)
		if cam:
			var p := _view.actor_point(tid, 1.65)
			if not cam.is_position_behind(p):
				head = cam.unproject_position(p)
		var bs := _bubble.size
		var bp := Vector2(clampf(head.x - bs.x * 0.5, UiStyle.SAFE, vp.x - bs.x - UiStyle.SAFE),
				clampf(head.y - bs.y - 10.0, 96.0, vp.y * 0.6))
		_bubble.position = bp
		var spot := bp + Vector2(bs.x - IMP_SIZE * 0.3, -IMP_SIZE * 0.8)
		if k < 0.28:
			_imp.position = _imp.position.lerp(spot, minf(delta * 8.0, 1.0))
		elif k < 0.43:
			_imp.tool = "eraser"
			if _step == 1:
				_step = 2
				AudioDirector.sfx("prank_erase", -4.0)
			var e := (k - 0.28) / 0.15
			_word.visible_ratio = 1.0 - e
			_imp.position = Vector2(bp.x + bs.x * (0.1 + 0.8 * e) - IMP_SIZE * 0.5, spot.y + sin(_item_t * 40.0) * 3.0)
		else:
			_imp.tool = "crayon"
			if _step == 2:
				_step = 3
				_word.text = "%s:%s" % [tr("あなた"), HeadOverlay.stamp_text(_state, sid, flipped)]
				_word.add_theme_color_override("font_color", HeadOverlay.kind_color(flipped))
				_bubble_style.border_color = HeadOverlay.kind_color(flipped)
				_bubble.reset_size()
				AudioDirector.sfx("prank_write", -4.0)
			var w := clampf((k - 0.43) / 0.14, 0.0, 1.0)
			_word.visible_ratio = w
			_imp.position = Vector2(bp.x + bs.x * (0.1 + 0.8 * w) - IMP_SIZE * 0.5, spot.y)
	else:
		# 受け取った人の目線: 紙飛行機で、書き換えた言葉が届く
		if _step < 4:
			_step = 4
			_bubble.visible = false
			_imp.tool = ""
			_title.text = tr("%sには、こう届いた!") % _name(tid)
			_view.set_vote_eye(tid, -1)
			_plane = PaperPlane.new()
			_plane.color = _actor_color(sid)
			add_child(_plane)
			_card_from.text = tr("%sから") % _name(sid)
			_card_word.text = HeadOverlay.stamp_text(_state, sid, flipped)
			_card_word.add_theme_color_override("font_color", HeadOverlay.kind_color(flipped))
			_card_style.border_color = _actor_color(sid)
			_card.reset_size()
		_imp.position = _imp.position.lerp(Vector2(vp.x + 200.0, -200.0), minf(delta * 4.0, 1.0))
		var center := Vector2(vp.x * 0.5, vp.y * 0.62)
		var fly := clampf((k - 0.6) / 0.12, 0.0, 1.0)
		if _plane and is_instance_valid(_plane):
			var from := Vector2(vp.x * 0.5, vp.y * 0.2)
			if cam:
				var sp3 := _view.actor_point(sid, 1.5)
				if not cam.is_position_behind(sp3):
					from = cam.unproject_position(sp3)
			var p2 := from.lerp(center, fly) + Vector2(0, -80.0 * sin(fly * PI))
			if (p2 - _plane.position).length() > 0.5:
				_plane.rotation = (p2 - _plane.position).angle()
			_plane.position = p2
			if fly >= 1.0:
				_plane.queue_free()
				_plane = null
				_card.visible = true
				_card.pivot_offset = _card.size * 0.5
				_card.scale = Vector2(0.3, 0.3)
				_card.create_tween().tween_property(_card, "scale", Vector2(1.2, 1.2), 0.15)
				AudioDirector.sfx("vote_pon", -4.0, 1.15)
		_card.position = center - _card.size * 0.5
		# 結果
		if _step == 4 and k >= 0.82:
			_step = 5
			var res := ""
			match str(it["outcome"]):
				"otetsuki":
					res = tr("%sはお手つき!") % _name(tid)
				"missed":
					res = tr("%sは落とされたのに気づかなかった!") % _name(tid)
			if res != "":
				_title.text = res
				AudioDirector.sfx("gaan", -8.0)


func _actor_color(id: int) -> Color:
	var a := _state.get_actor(id)
	return a.color if a else Color.WHITE


## ほかの書き換えは、1行ずつまとめて
func _show_summary() -> void:
	_phase = "summary"
	_t = 0.0
	_summary_box = PanelContainer.new()
	var st := UiStyle.box(GameConfig.COLOR_PAPER, true, 22, 4)
	st.set_content_margin_all(22)
	_summary_box.add_theme_stylebox_override("panel", st)
	_summary_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_summary_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_summary_box.add_child(col)
	var head := UiStyle.label(tr("いたずらっ子のしわざ") if _detail.is_empty() else tr("ほかにも書き換えられていた!"), 30, Color("E5483B"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	for it in _summary:
		var sid := int(it["sender"])
		var line := tr("%sの『%s』→『%s』") % [_name(sid), HeadOverlay.stamp_text(_state, sid, str(it["orig"])),
				HeadOverlay.stamp_text(_state, sid, str(it["flipped"]))]
		col.add_child(UiStyle.label(line, 26, GameConfig.COLOR_INK))
	_summary_box.reset_size()
	var vp := _vp()
	_summary_box.position = (vp - _summary_box.size) * 0.5


## タップ: 次の件へ
func advance() -> void:
	match _phase:
		"intro":
			_laugh.visible = false
			_next_item()
		"item":
			_next_item()
		"summary":
			_finish()


## スキップ: 全部とばす(自分の画面だけ)
func skip() -> void:
	_finish()


func _input(event: InputEvent) -> void:
	if _phase == "done":
		return
	var tap: bool = (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not tap:
		return
	get_viewport().set_input_as_handled()
	if _skip.get_global_rect().grow(8.0).has_point(event.position):
		AudioDirector.click()
		skip()
	else:
		advance()


func _finish() -> void:
	if _phase == "done":
		return
	_phase = "done"
	if _view and is_instance_valid(_view):
		_view.set_vote_eye(-1)
	for c in [_title, _imp, _laugh, _bubble, _card, _skip]:
		(c as CanvasItem).visible = false
	if _summary_box:
		_summary_box.visible = false
	if _plane and is_instance_valid(_plane):
		_plane.queue_free()
	finished.emit()


## 先に見終わった: みんなを待っている間の小さな文字(オンライン)
func show_waiting() -> void:
	_wait.visible = true


func _exit_tree() -> void:
	if _view and is_instance_valid(_view):
		_view.set_vote_eye(-1)
