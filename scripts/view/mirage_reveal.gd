class_name MirageReveal
extends CanvasLayer
## 蜃気楼のネタばらし「再現VTR」: ゲーム中と同じ目線で、同じ瞬間を2回見せて、最後にチーム分け。
## 蜃気楼のラウンドの投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に(いたずらっ子の回想と同じ流れ・同じ待ち方)。
## 変えないこと: スタンプは届いた人の頭の真上(横にずらさない・重なるなら上へ積む。BubbleLayout.stack_above)、鬼にはスタンプなし、見出しは左上。
## ① 「〇〇から見ると…」(蜃気楼チームの目線)。背景は少しセピア(キャラの色はそのまま)、左下に小さく「再現VTR」
##   目線: 自分が蜃気楼チームなら自分 / ちがえば、ニセの席の人に言葉を送ったチームの人 / いなければチームのだれか。
##   カメラはその席に座った目線(ニセの席の人のほうを見る。自分がニセの席の人なら、輪の内側の斜め上から自分を見る)
##   1. 鬼がニセの席のうしろを通り、ニセの落とし物がふっと現れる
##   2. 目線の人がニセの席の人へ送った言葉が、紙ひこうきで飛ぶ(送っていれば。目線の人は画面の下から投げる)
##   3. ほかの人がニセの席の人へ送った言葉も飛んできて、その人の頭の上に積まれる(ニセの席の人への言葉だけ)
##   4. ニセの席の人が振り向いていたら: 振り向く → 何もない(ニセがゆらゆら消える)→「お手つき!」→「蜃気楼が晴れた!」
## ② 「でも実際は…?!」(真実チームの目線。「再現VTR」はそのまま)
##   目線: 自分が本物を見ていたら自分 / ちがえば真実チームのだれか。同じ瞬間を同じ時間で再現:
##   鬼がニセの席を通っても何も出ない →「落ちてなーい!?」。本物を別の席に落としていたら、そこへ首を回して「本物はこっち!」。
##   蜃気楼の間に落としていなかったら、最後に「本当は落としていなかった!」
## ③ チーム分け(表彰台の場面のように立って並ぶ): 左に「蜃気楼チーム」、右に「真実チーム」の札。全員に名札。鬼はまん中のうしろ。
##   蜃気楼チームは少しがっかり、真実チームはえっへん。ニセにだまされてお手つきした人は汗をかいて「だまされた〜」
## ①②③それぞれの終わりで止まって「次へ ▶」を待つ。「スキップ ▶▶」で全部とばす(どちらも自分の画面だけ)。ボタンは右下にまとめる。
## 終わったら finished(オンラインでは、全員が見終わるか PRANK_REVEAL_WAIT_MAX 秒たったら、ルールを動かす人が次へ進める)

signal finished

## 落とし物を少し大きく(遠くの席でも見えるように)
const ITEM_SCALE := 1.7
## 目線のカメラが見る高さ(見る人の足もとから。頭の上の言葉と、席のうしろの床の両方が入るように)
const EYE_LOOK_H := 0.85
## 札の色(左 = 蜃気楼チーム、右 = 真実チーム)
const TEAM_COLORS := [Color("7A45B8"), Color("D9781A")]
## チーム分けの並び: 人の間隔・まん中のすき間(m)
const LINE_SPACING := 0.95
const LINE_GAP := 1.9

var _state: GameState
var _view: WorldView
var _phase := 0
var _t := 0.0
var _done := false
var _waiting_next := false

## 再現の記録
var _a0 := 0.0
var _a1 := 1.0
var _dur := 4.0
var _fakes: Array = []
var _main_fake: Dictionary = {}
var _fake_id := -1
var _real: Dictionary = {}
var _real_id := -1
var _fooled := false
var _true_ids: Array = []
var _team_ids: Array = []
var _pov1 := -1
var _pov2 := -1

## 3D の落とし物: [{"node", "seat", "angle", "shown", "gone"}] と本物
var _fake_nodes: Array = []
var _real_node: Node3D
var _real_shown := false

## 紙ひこうき [{"rec", "sender", "kind", "t0", "node", "from", "landed"}] と、ニセの席の人の頭の上の言葉 [{"panel", "scale"}]
var _planes: Array = []
var _chips: Array = []
var _stamp_layout: Array = []

## 場面の中のできごと(1回だけ)
var _did := {}
var _look_target := -1

## UI
var _title: Label
var _sub: Label
var _vtr: PanelContainer
var _skip: Button
var _next: Button
var _wait: Label
var _center_box: PanelContainer
var _center: Label
var _pop_label: Label
var _here_label: Label
var _tags := {}
var _says := {}
var _signs: Array = []
var _sepia_tw: Tween
var _sepia := 0.0


func setup(state: GameState, view: WorldView, _hud: Hud) -> void:
	_state = state
	_view = view
	layer = 3
	_read_replay()
	_build_ui()
	if _view:
		_view.set_prank_scene(true)
		_view.set_prank_item_behind(state, -1)
		_view.set_vote_pair(-1)
		for f in _fakes:
			var n := _view.make_item_copy()
			_place_item(n, int(f["seat"]))
			n.visible = false
			_fake_nodes.append({"node": n, "seat": int(f["seat"]), "angle": float(f["angle"]), "shown": false, "gone": -1.0})
		if not _real.is_empty():
			_real_node = _view.make_item_copy()
			_place_item(_real_node, int(_real["seat"]))
			_real_node.visible = false
	_set_sepia(GameConfig.MIRAGE_VTR_SEPIA)
	# (ニセが1つも出なかったときは、①をとばして②から)
	_start_phase(1 if _fake_id >= 0 else 2)


# --- 記録を読む ---

func _read_replay() -> void:
	var rp: Dictionary = _state.mirage_replay
	_fakes = (rp.get("fakes", []) as Array).duplicate()
	_real = rp.get("real", {})
	var cleared: Dictionary = rp.get("cleared", {})
	var seated := _seated_ids()
	_true_ids = []
	for id in _state.mirage_true_shown:
		if int(id) in seated:
			_true_ids.append(int(id))
	_team_ids = seated.filter(func(x): return not (x in _true_ids))
	# いちばん大事なニセ: お手つきで晴れた席 / 言葉がいちばん多く届いた人の席 / 最初のニセ
	var stamps: Array = rp.get("stamps", [])
	var best := -1
	for f in _fakes:
		var id := _id_at_seat(int(f["seat"]))
		if id < 0:
			continue
		var score := 0
		if not cleared.is_empty() and int(cleared.get("seat", -1)) == int(f["seat"]):
			score = 100000
		for st in stamps:
			if int(st["target"]) == id:
				score += 1
		if score > best:
			best = score
			_main_fake = f
			_fake_id = id
	_fooled = _fake_id >= 0 and not cleared.is_empty() and int(cleared.get("actor", -1)) == _fake_id
	if not _real.is_empty():
		_real_id = _id_at_seat(int(_real["seat"]))
	# ①の目線: 自分が蜃気楼チームなら自分 / ニセの席の人に言葉を送ったチームの人 / チームのだれか
	var me := _state.local_player_id
	if me in _team_ids:
		_pov1 = me
	else:
		for st in stamps:
			var s := int(st["sender"])
			if int(st["target"]) == _fake_id and s in _team_ids and s != _fake_id:
				_pov1 = s
				break
		if _pov1 < 0:
			for id in _team_ids:
				if int(id) != _fake_id:
					_pov1 = int(id)
					break
		if _pov1 < 0 and not _team_ids.is_empty():
			_pov1 = int(_team_ids[0])
	# ②の目線: 自分が本物を見ていたら自分 / 真実チームのだれか(いなければ①と同じ人)
	# (ニセの席の人が真実チームのときは、ほかの人を選ぶ。ニセの席が何もないところを見せたいので)
	if me in _true_ids:
		_pov2 = me
	else:
		for id in _true_ids:
			if int(id) != _fake_id:
				_pov2 = int(id)
				break
		if _pov2 < 0:
			_pov2 = int(_true_ids[0]) if not _true_ids.is_empty() else _pov1
	# 鬼が歩くところ: ニセが現れた(と本物を落とした)前後だけ
	var angles := []
	for f in _fakes:
		angles.append(float(f["angle"]))
	if not _real.is_empty():
		angles.append(float(_real["angle"]))
	if angles.is_empty():
		angles.append(float(rp.get("start", 0.0)) + 1.0)
	_a0 = angles.min() - 0.6
	_a1 = angles.max() + 0.5
	_dur = clampf((_a1 - _a0) / 0.8, GameConfig.MIRAGE_VTR_WALK_MIN, GameConfig.MIRAGE_VTR_WALK_MAX)


## そのラウンドに座っていた人(鬼以外)
func _seated_ids() -> Array:
	var out := []
	for id in _state.round_lineup:
		if int(id) >= 0 and int(id) != _state.oni_id and _state.get_actor(int(id)) != null:
			out.append(int(id))
	return out


func _id_at_seat(seat: int) -> int:
	if seat < 0 or seat >= _state.round_lineup.size():
		return -1
	return int(_state.round_lineup[seat])


## 鬼の歩く道の上で、その角度を通る時間(秒)
func _t_at(angle: float) -> float:
	return clampf((angle - _a0) / maxf(_a1 - _a0, 0.01), 0.0, 1.0) * _dur


func _place_item(n: Node3D, seat: int) -> void:
	n.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * ITEM_SCALE), _item_pos(seat))


func _item_pos(seat: int) -> Vector3:
	var a := _state.seat_angle(seat)
	return Vector3(sin(a), 0.0, cos(a)) * GameConfig.DROP_RADIUS


# --- UI ---

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, accent: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.button(b, accent, 26, GameConfig.COLOR_PAPER if accent else GameConfig.COLOR_INK)
	add_child(b)
	return b


## 右下に置く(right: 右はしからの距離)
func _corner(b: Control, right: float) -> void:
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	b.offset_right = -right
	b.offset_bottom = -UiStyle.SAFE


func _build_ui() -> void:
	var vp := _vp()
	# 見出しは左上(スタンプの場所をふさがないように)。その下に小さく目線の人
	_title = _big_label("", 34, Color("8A4FD0"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.position = Vector2(UiStyle.SAFE, 8)
	add_child(_title)
	_sub = _big_label("", 24, GameConfig.COLOR_INK)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sub.position = Vector2(UiStyle.SAFE, 54)
	add_child(_sub)
	# 「再現VTR」(左下に小さく。赤い丸つき)
	_vtr = PanelContainer.new()
	var vst := UiStyle.box(Color(0.12, 0.1, 0.1, 0.78), false, 8, 0)
	vst.content_margin_left = 10
	vst.content_margin_right = 12
	vst.content_margin_top = 2
	vst.content_margin_bottom = 4
	_vtr.add_theme_stylebox_override("panel", vst)
	_vtr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vl := UiStyle.label("● " + tr("再現VTR"), 20, Color.WHITE)
	_vtr.add_child(vl)
	add_child(_vtr)
	_vtr.position = Vector2(UiStyle.SAFE, vp.y - 50)
	# 大きな一言(画面の下のほうに、白い札を敷いて)
	_center_box = PanelContainer.new()
	var cst := UiStyle.box(Color.WHITE, true, 22, 5)
	cst.content_margin_left = 28
	cst.content_margin_right = 28
	cst.content_margin_top = 8
	cst.content_margin_bottom = 12
	_center_box.add_theme_stylebox_override("panel", cst)
	_center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center = _big_label("", 48, Color("C2412F"))
	_center_box.add_child(_center)
	_center_box.visible = false
	add_child(_center_box)
	_pop_label = _big_label("", 36, Color("C2412F"))
	_pop_label.visible = false
	add_child(_pop_label)
	_here_label = _big_label(tr("本物はこっち!"), 36, Color("C2412F"))
	_here_label.visible = false
	add_child(_here_label)
	# 名札(全員。足もと。鬼は「(鬼)」つきで赤)
	var seated := _seated_ids()
	for a in _state.actors:
		if a.id != _state.oni_id and not (a.id in seated):
			continue
		var pill := UiStyle.pill(_tag_text(a.id), 20, true)
		(pill.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
		if a.id == _state.oni_id:
			UiStyle.set_pill_color(pill, HeadOverlay.ONI_TAG_BG)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.visible = false
		add_child(pill)
		_tags[a.id] = pill
	# ボタン(右下にまとめる)
	_skip = _button(tr("スキップ ▶▶"), false)
	_corner(_skip, UiStyle.SAFE)
	_next = _button(tr("次へ ▶"), true)
	_next.custom_minimum_size = Vector2(200, 56)
	_corner(_next, UiStyle.SAFE + 230)
	_next.visible = false
	_wait = _big_label(tr("みんなを待っています…"), 24, GameConfig.COLOR_INK)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_wait.position = Vector2(UiStyle.SAFE, vp.y - 96)
	_wait.size = Vector2(vp.x * 0.5, 40)
	_wait.visible = false
	add_child(_wait)
	# (一言・ボタンは、名札や吹き出しより手前に)
	for c in [_center_box, _pop_label, _here_label, _skip, _next, _wait]:
		move_child(c, -1)
		(c as CanvasItem).z_index = 4


## 見出しで使う名前(自分は「あなた」)
func _name(id: int) -> String:
	if id == _state.local_player_id:
		return tr("あなた")
	var a := _state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


## 名札の文字: 名前(自分は「(あなた)」、鬼は「(鬼)」つき)
func _tag_text(id: int) -> String:
	var a := _state.get_actor(id)
	var n := Locale.actor_name(a.display_name) if a else "?"
	if id == _state.local_player_id:
		n += tr("(あなた)")
	if id == _state.oni_id:
		n += tr("(鬼)")
	return n


## 背景(床・壁・物)だけのセピア色を、じわっと変える(キャラ・落とし物・吹き出しは色のまま)
func _set_sepia(to: float) -> void:
	if _sepia_tw and _sepia_tw.is_valid():
		_sepia_tw.kill()
	_sepia_tw = create_tween()
	_sepia_tw.tween_method(func(v: float) -> void:
		_sepia = v
		Toon.set_bg_sepia(v), _sepia, to, GameConfig.PRANK_REVEAL_ENTER_TIME)


func _show_center(text: String) -> void:
	_center.text = text
	_center_box.reset_size()
	_place_center()
	_pop(_center_box)


## 大きな一言: 画面の下のほうのまん中(頭の上の言葉と、右下のボタンにかからないように)
func _place_center() -> void:
	var vp := _vp()
	_center_box.reset_size()
	var sz := _center_box.size
	_center_box.position = Vector2(vp.x * 0.5 - sz.x * 0.5, vp.y - sz.y - 96.0).floor()


func _pop(c: Control) -> void:
	c.visible = true
	c.reset_size()
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.3, 0.3)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.1, 1.1), 0.12)
	tw.tween_property(c, "scale", Vector2.ONE, 0.08)


# --- 場面の切りかえ ---

func _start_phase(p: int) -> void:
	_phase = p
	_t = 0.0
	_did.clear()
	_waiting_next = false
	_next.visible = false
	_center_box.visible = false
	_pop_label.visible = false
	_here_label.visible = false
	_clear_chips()
	if p == 3:
		_start_lineup()
		return
	var mirage := p == 1
	# (その時の顔: お手つきの崩れ顔や汗は出さない。振り向いたらガーン顔になる)
	if _view:
		var faces := {}
		for id in _seated_ids():
			faces[id] = CharacterModel.NORMAL
		_view.set_reveal_faces(faces)
	_title.text = (tr("%sから見ると…") % _name(_pov1)) if mirage else tr("でも実際は…?!")
	_sub.text = "" if mirage else (tr("%sから見ると…") % _name(_pov2))
	_title.add_theme_color_override("font_color", TEAM_COLORS[0] if mirage else TEAM_COLORS[1])
	_vtr.visible = true
	if _view == null:
		return
	# その時の場面: 全員前を向いて座り、落とし物はまだ出ていない
	for a in _state.actors:
		_view.set_prank_look(a.id, false)
		_view.set_prank_gesture(a.id, "")
	for f in _fake_nodes:
		f["shown"] = false
		f["gone"] = -1.0
		(f["node"] as Node3D).visible = false
		_place_item(f["node"], int(f["seat"]))
	_real_shown = false
	if _real_node:
		_real_node.visible = false
	_move_oni(0.0)
	var pov := _pov1 if mirage else _pov2
	_look_target = _fake_id if _fake_id >= 0 else _real_id
	_view.set_vote_eye(pov, _look_target, 0.0, EYE_LOOK_H, GameConfig.MIRAGE_VTR_EYE_HFOV)
	if mirage:
		_plan_planes()


## 鬼を、その時の歩く道の上に(k = 0〜1)
func _move_oni(k: float) -> void:
	if _view == null:
		return
	var a := lerpf(_a0, _a1, k)
	var pos := Vector3(sin(a), 0.0, cos(a)) * GameConfig.ONI_WALK_RADIUS
	var dir := Vector3(cos(a), 0.0, -sin(a))
	_view.set_prank_actor(_state.oni_id, pos, atan2(dir.x, dir.z), "walk" if k < 1.0 else "idle")


## ①の紙ひこうき: ニセの席の人へ届いた言葉だけ。目線の人の言葉が先、そのあとほかの人(送った順)
func _plan_planes() -> void:
	_planes.clear()
	var list: Array = _state.mirage_replay.get("stamps", [])
	var fake_a := float(_main_fake.get("angle", 0.0))
	var mine := []
	var others := []
	for st in list:
		if int(st["target"]) != _fake_id or int(st["sender"]) == _state.oni_id:
			continue
		# (ニセが現れる前の言葉は、ニセのことではないので出さない)
		if st.has("angle") and float(st["angle"]) < fake_a - 0.02:
			continue
		if int(st["sender"]) == _pov1:
			mine.append(st)
		else:
			others.append(st)
	var keep := maxi(GameConfig.MIRAGE_VTR_MAX_CHIPS * 2 - mine.size(), 0)
	if others.size() > keep:
		others = others.slice(others.size() - keep)
	var t0 := _t_at(fake_a) + 0.7
	var k := 0
	for st in mine + others:
		_planes.append({"rec": st, "kind": str(st["kind"]), "sender": int(st["sender"]),
				"t0": t0 + float(k) * GameConfig.MIRAGE_VTR_PLANE_GAP, "node": null, "landed": false})
		k += 1


func _stamps_end() -> float:
	if _planes.is_empty():
		return _t_at(float(_main_fake.get("angle", 0.0))) + 0.7
	return float(_planes[-1]["t0"]) + GameConfig.MIRAGE_VTR_PLANE_TIME


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	match _phase:
		1:
			_run_mirage()
		2:
			_run_truth()
	_update_items()
	_layout(delta)


func _once(key: String) -> bool:
	if _did.has(key):
		return false
	_did[key] = true
	return true


## ① 蜃気楼チームの目線
func _run_mirage() -> void:
	_move_oni(clampf(_t / _dur, 0.0, 1.0))
	for f in _fake_nodes:
		if not f["shown"] and _t >= _t_at(float(f["angle"])):
			f["shown"] = true
			_pop_node(f["node"])
			AudioDirector.sfx("vote_don", -8.0)
	# 紙ひこうき
	for pl in _planes:
		if pl["landed"]:
			continue
		var t0: float = pl["t0"]
		if _t < t0:
			continue
		if pl["node"] == null:
			var n := PaperPlane.new()
			var a := _state.get_actor(int(pl["sender"]))
			n.color = a.color if a else Color.WHITE
			add_child(n)
			pl["node"] = n
			pl["from"] = _plane_from(int(pl["sender"]))
			AudioDirector.sfx("ui_click", -6.0, 1.3)
		var k := clampf((_t - t0) / GameConfig.MIRAGE_VTR_PLANE_TIME, 0.0, 1.0)
		var from: Vector2 = pl["from"]
		var p := from.lerp(_stack_top(), k) + Vector2(0, -90.0 * sin(k * PI))
		var node: PaperPlane = pl["node"]
		if (p - node.position).length() > 0.5:
			node.rotation = (p - node.position).angle()
		node.position = p
		if k >= 1.0:
			pl["landed"] = true
			node.queue_free()
			pl["node"] = null
			_add_chip(pl["rec"], str(pl["kind"]))
			AudioDirector.sfx("vote_pon", -6.0)
	var end := maxf(_dur, _stamps_end())
	if _fooled:
		var t_look := maxf(_stamps_end() + 0.5, _t_at(float(_main_fake.get("angle", 0.0))) + 1.4)
		if _t >= t_look and _once("look"):
			_view.set_prank_look(_fake_id, true)
			AudioDirector.sfx("gaan", -8.0)
		if _t >= t_look + 0.35 and _once("gone"):
			for f in _fake_nodes:
				if int(f["seat"]) == int(_main_fake["seat"]):
					f["gone"] = _t
		if _t >= t_look + 0.6 and _once("oops"):
			_pop_text(_fake_id, tr("お手つき!"))
		if _t >= t_look + 1.6 and _once("clear"):
			_show_center(tr("蜃気楼が晴れた!"))
			AudioDirector.sfx("jajaan", -8.0)
		end = maxf(end, t_look + 1.8)
	if _t >= end + 0.5:
		_wait_next()


## ② 真実チームの目線(同じ瞬間を、同じ時間で)
func _run_truth() -> void:
	_move_oni(clampf(_t / _dur, 0.0, 1.0))
	var t_fake := _t_at(float(_main_fake.get("angle", 0.0))) if _fake_id >= 0 else -1.0
	var end := _dur
	if t_fake >= 0.0:
		if _t >= t_fake + 0.35 and _once("nothing"):
			_show_center(tr("落ちてなーい!?"))
			AudioDirector.sfx("oops", -8.0)
		end = maxf(end, t_fake + 1.9)
	if not _real.is_empty():
		var t_real := _t_at(float(_real["angle"]))
		if _t >= t_real and not _real_shown and _real_node:
			_real_shown = true
			_pop_node(_real_node)
			AudioDirector.sfx("vote_don", -8.0)
		var t_turn := maxf(t_real, t_fake + 1.9) if t_fake >= 0.0 else t_real
		if _t >= t_turn and _once("turn"):
			_center_box.visible = false
			if _real_id >= 0 and _real_id != _look_target and _view:
				_look_target = _real_id
				_view.set_vote_eye(_pov2, _real_id, 0.6, EYE_LOOK_H, GameConfig.MIRAGE_VTR_EYE_HFOV)
		if _t >= t_turn + 0.7 and _once("here"):
			_pop(_here_label)
			AudioDirector.sfx("vote_pon", -4.0)
		end = maxf(end, t_turn + 1.0)
	else:
		var t_none := maxf(_dur, t_fake + 1.9) + 0.2
		if _t >= t_none and _once("none"):
			_show_center(tr("本当は落としていなかった!"))
			AudioDirector.sfx("gaan", -10.0)
		end = maxf(end, t_none + 0.3)
	if _t >= end + 0.6:
		_wait_next()


## 場面の終わり: 止まって「次へ ▶」を待つ
func _wait_next() -> void:
	if _waiting_next:
		return
	_waiting_next = true
	_next.visible = true
	_pop(_next)


func _pop_node(n: Node3D) -> void:
	n.visible = true
	n.scale = Vector3.ONE * 0.2
	n.create_tween().tween_property(n, "scale", Vector3.ONE * ITEM_SCALE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## ニセがゆらゆら消える(振り向いたら何もない)
func _update_items() -> void:
	for f in _fake_nodes:
		var g: float = f["gone"]
		if g < 0.0 or not (f["node"] as Node3D).visible:
			continue
		var n: Node3D = f["node"]
		var k := clampf((_t - g) / GameConfig.MIRAGE_FADE, 0.0, 1.0)
		var sway := sin(_t * 14.0) * 0.12 * (1.0 - k)
		n.transform = Transform3D(Basis(Vector3.UP, sway * 3.0).scaled(Vector3.ONE * ITEM_SCALE * maxf(1.0 - k, 0.001)),
				_item_pos(int(f["seat"])) + Vector3(sway, 0.0, 0.0))
		if k >= 1.0:
			n.visible = false


# --- 紙ひこうきと頭の上の言葉 ---

## 紙ひこうきの出どころ: 目線の人は画面の下のまん中(自分の手もと)。ほかの人は頭(画面の外なら、画面のはし)
func _plane_from(id: int) -> Vector2:
	var vp := _vp()
	if id == _pov1 and _pov1 != _fake_id:
		return Vector2(vp.x * 0.5, vp.y + 10.0)
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return Vector2(vp.x * 0.5, vp.y)
	var p := _view.actor_head_point(id)
	if cam.is_position_behind(p):
		# (カメラのうしろ: 画面の下のはしから)
		var local := cam.global_transform.affine_inverse() * p
		return Vector2(vp.x * (0.0 if local.x < 0.0 else 1.0), vp.y * 0.9)
	var sp := cam.unproject_position(p)
	return Vector2(clampf(sp.x, -10.0, vp.x + 10.0), clampf(sp.y, -10.0, vp.y + 10.0))


func _head_point(id: int) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return _vp() * 0.5
	var p := _view.actor_head_point(id)
	return cam.unproject_position(p) if not cam.is_position_behind(p) else _vp() * 0.5


## 次の1枚が着く場所(いま積んである言葉のいちばん上。なければ頭の上)
func _stack_top() -> Vector2:
	if _stamp_layout.is_empty():
		return _head_point(_fake_id) + Vector2(0, -GameConfig.STAMP_HEAD_GAP - 14.0)
	var r: Rect2 = _stamp_layout[0]["rect"]
	return Vector2(r.position.x + r.size.x * 0.5, r.position.y - 14.0)


## 頭の上の言葉(プレイ中の吹き出しと同じ見た目: 意味の色の地に「送った人:言葉」)
func _add_chip(rec: Dictionary, kind: String) -> void:
	var st := UiStyle.box(HeadOverlay.kind_color(kind), true, 12, 3)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 2
	st.content_margin_bottom = 4
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var l := UiStyle.label("%s:%s" % [HeadOverlay.stamp_who(_state, rec, false), HeadOverlay.stamp_text(_state, int(rec["sender"]), kind)],
			GameConfig.PRANK_REVEAL_CHIP_FONT, Color.WHITE)
	p.add_child(l)
	add_child(p)
	_chips.append({"panel": p, "scale": 0.3})
	# (多すぎるときは古いものから消す)
	while _chips.size() > GameConfig.MIRAGE_VTR_MAX_CHIPS:
		(_chips.pop_front()["panel"] as Control).queue_free()


func _clear_chips() -> void:
	for c in _chips:
		(c["panel"] as Control).queue_free()
	_chips.clear()
	_stamp_layout.clear()
	for pl in _planes:
		if pl["node"] and is_instance_valid(pl["node"]):
			(pl["node"] as Control).queue_free()
	_planes.clear()


## いまの画面のスタンプの場所(テスト用): [{"target", "rect", "head", "area"}]
func stamp_layout() -> Array:
	return _stamp_layout


## いまの場面の終わりで「次へ ▶」を待っているか(テスト用)
func waiting_next() -> bool:
	return _waiting_next


func _layout(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return
	var vp := _vp()
	var area := Rect2(4.0, 8.0, vp.x - 8.0, vp.y - 12.0)
	# 名札(足もと。目線の人の体は隠しているので、その人の名札も出さない)
	var pov := -1
	if _phase == 1:
		pov = _pov1
	elif _phase == 2:
		pov = _pov2
	for id in _tags:
		var pill: Control = _tags[id]
		var foot := _view.actor_point(int(id), 0.0)
		if (int(id) == pov and pov != _look_target) or cam.is_position_behind(foot):
			pill.visible = false
			continue
		var sp := cam.unproject_position(foot)
		if not area.grow(40.0).has_point(sp):
			pill.visible = false
			continue
		pill.visible = true
		pill.reset_size()
		var pr := BubbleLayout.clamp_into(Rect2(Vector2(sp.x - pill.size.x * 0.5, sp.y + 4.0), pill.size), area)
		for b in [_skip, _next]:
			var br := (b as Control).get_global_rect().grow(4.0)
			if (b as Control).visible and pr.intersects(br):
				pr.position.y = br.position.y - pr.size.y - 2.0
		pill.position = pr.position.floor()
	# ニセの席の人の頭の上の言葉: 頭の真上に下から積む(BubbleLayout.stack_above。全部の画面で同じ決め方)
	_stamp_layout.clear()
	if not _chips.is_empty() and _fake_id >= 0:
		var w := 0.0
		var h := 0.0
		var sizes := []
		for c in _chips:
			var p: Control = c["panel"]
			p.reset_size()
			w = maxf(w, p.size.x)
			h += p.size.y + 3.0
			sizes.append(p.size)
		h -= 3.0
		var head := _head_point(_fake_id)
		var blocks := BubbleLayout.stack_above([{"id": _fake_id, "head": head, "size": Vector2(w, h)}], area)
		var best: Rect2 = blocks[_fake_id]
		_stamp_layout.append({"target": _fake_id, "rect": best, "head": head, "area": area})
		var pos := BubbleLayout.stack_items(best, sizes, 3.0)
		for k in _chips.size():
			var c: Dictionary = _chips[k]
			var p: PanelContainer = c["panel"]
			c["scale"] = move_toward(float(c["scale"]), 1.0, delta * 5.0)
			p.pivot_offset = Vector2(p.size.x * 0.5, p.size.y)
			p.scale = Vector2.ONE * float(c["scale"])
			p.position = Vector2(best.position.x + (best.size.x - p.size.x) * 0.5, (pos[k] as Vector2).y).floor()
	if _pop_label.visible and _pop_label.has_meta("who"):
		_place_pop(int(_pop_label.get_meta("who")))
	if _here_label.visible and _real_node:
		var ip := _real_node.global_position + Vector3(0, 0.45, 0)
		if not cam.is_position_behind(ip):
			var s2 := cam.unproject_position(ip)
			_here_label.reset_size()
			var hr := Rect2(s2 - Vector2(_here_label.size.x * 0.5, _here_label.size.y), _here_label.size)
			_here_label.position = BubbleLayout.clamp_into(hr, area).position.floor()
	if _phase == 3:
		_layout_lineup(cam, area)


func _pop_text(id: int, text: String) -> void:
	_pop_label.text = text
	_pop_label.set_meta("who", id)
	_place_pop(id)
	_pop(_pop_label)


## 「お手つき!」: その人の頭の横(頭の上の言葉にはかからない)
func _place_pop(id: int) -> void:
	var vp := _vp()
	_pop_label.reset_size()
	var sz := _pop_label.size
	var h := _head_point(id)
	var pos := Vector2(h.x + 70.0, h.y + 10.0)
	if pos.x + sz.x > vp.x - 8.0:
		pos.x = h.x - 70.0 - sz.x
	pos.x = clampf(pos.x, 8.0, vp.x - sz.x - 8.0)
	pos.y = clampf(pos.y, 8.0, vp.y - sz.y - 90.0)
	_pop_label.position = pos.floor()


# --- ③ チーム分け ---

func _start_lineup() -> void:
	_title.text = tr("蜃気楼のしょうたい!")
	_title.add_theme_color_override("font_color", Color("8A4FD0"))
	_sub.text = ""
	_vtr.visible = false
	_set_sepia(0.0)
	if _view == null:
		_wait_next()
		return
	_view.set_vote_eye(-1)
	_view.set_chairs_visible(false)
	for f in _fake_nodes:
		(f["node"] as Node3D).visible = false
		f["gone"] = -1.0
	if _real_node:
		_real_node.visible = false
	var z := WorldView.PHOTO_Z
	var targets := {}
	var nl := _team_ids.size()
	for i in nl:
		targets[int(_team_ids[i])] = Vector3(-LINE_GAP * 0.5 - float(nl - 1 - i) * LINE_SPACING, 0.0, z)
	for j in _true_ids.size():
		targets[int(_true_ids[j])] = Vector3(LINE_GAP * 0.5 + float(j) * LINE_SPACING, 0.0, z)
	targets[_state.oni_id] = Vector3(0.0, 0.0, z - 0.6)
	var faces := {}
	var min_x := INF
	var max_x := -INF
	for id in targets:
		var p: Vector3 = targets[id]
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		_view.set_prank_lineup(int(id), p, PI)
		var g := ""
		if int(id) in _true_ids:
			# 真実チーム: えっへん
			faces[id] = CharacterModel.WIN
			g = "peace"
		elif int(id) == _fake_id and _fooled:
			# ニセにだまされてお手つき: 汗
			faces[id] = CharacterModel.OOPS
			g = "head"
		elif int(id) in _team_ids:
			# 蜃気楼チーム: 少しがっかり
			faces[id] = CharacterModel.LOSE
		_view.set_prank_gesture(int(id), g)
	_view.set_reveal_faces(faces)
	# 全員(と頭の上の札)が入る距離。正面の少し上から
	var vp := _vp()
	var aspect := vp.x / maxf(vp.y, 1.0)
	var cam := get_viewport().get_camera_3d()
	var vfov := deg_to_rad(cam.fov if cam else 55.0)
	var hfov := 2.0 * atan(tan(vfov / 2.0) * aspect)
	var width := (max_x - min_x) + 2.6
	var dist := clampf(width / 2.0 / tan(hfov / 2.0), 3.6, 8.0)
	var c := Vector3((min_x + max_x) * 0.5, 1.05, z)
	_view.set_vote_fixed_cam(true, Transform3D.IDENTITY.translated(c + Vector3(0, 0.55, dist)).looking_at(c, Vector3.UP))
	# 札(チームの名前)と、だまされた人のひとこと
	for side in 2:
		var ids: Array = _team_ids if side == 0 else _true_ids
		if ids.is_empty():
			continue
		var sign := UiStyle.pill(tr("蜃気楼チーム") if side == 0 else tr("真実チーム"), 30, true)
		UiStyle.set_pill_color(sign, TEAM_COLORS[side])
		(sign.get_child(0) as Label).add_theme_color_override("font_color", Color.WHITE)
		sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cx := 0.0
		for id in ids:
			cx += (targets[int(id)] as Vector3).x
		sign.set_meta("pos", Vector3(cx / float(ids.size()), 2.3, z))
		add_child(sign)
		_signs.append(sign)
		_pop(sign)
	if _fooled and _fake_id >= 0:
		var say := _speech(tr("だまされた〜"))
		_says[_fake_id] = say
		_pop(say)
	for b in [_skip, _next, _wait]:
		move_child(b, -1)
	AudioDirector.sfx("vote_pon", -4.0)
	get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if not _done and _phase == 3:
			_wait_next())


## ひとことの吹き出し(白地に青い字)
func _speech(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var st := UiStyle.box(Color.WHITE, true, 14, 3)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 2
	st.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(UiStyle.label(text, 24, Color("2F6FD0")))
	add_child(p)
	return p


func _layout_lineup(cam: Camera3D, area: Rect2) -> void:
	# (札は見出しの下から。見出しにはかからない)
	var sign_area := Rect2(area.position + Vector2(0, 60.0), area.size - Vector2(0, 60.0))
	for s in _signs:
		var sign: Control = s
		var sp := cam.unproject_position(sign.get_meta("pos"))
		sign.reset_size()
		sign.position = BubbleLayout.clamp_into(Rect2(sp - Vector2(sign.size.x * 0.5, sign.size.y), sign.size), sign_area).position.floor()
	for id in _says:
		var say: Control = _says[id]
		var h := _head_point(int(id))
		say.reset_size()
		say.position = BubbleLayout.clamp_into(Rect2(h - Vector2(say.size.x * 0.5, say.size.y + 6.0), say.size), area).position.floor()


# --- ボタン・終わり ---

## 「次へ ▶」: 次の場面へ(場面の途中なら何もしない)
func advance() -> void:
	if _done or not _waiting_next:
		return
	if _phase >= 3:
		_finish()
	else:
		_start_phase(_phase + 1)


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
	_cleanup()


func _finish() -> void:
	if _done:
		return
	_done = true
	_cleanup()
	finished.emit()


## 先に見終わった: みんなを待っている間の小さな文字(オンライン)
func show_waiting() -> void:
	_wait.visible = true


func _cleanup() -> void:
	if _sepia_tw and _sepia_tw.is_valid():
		_sepia_tw.kill()
	Toon.set_bg_sepia(0.0)
	_clear_chips()
	for c in get_children():
		if c != _wait and c is CanvasItem:
			(c as CanvasItem).visible = false
	_free_items()
	_restore_view()


func _free_items() -> void:
	for f in _fake_nodes:
		if is_instance_valid(f["node"]):
			(f["node"] as Node3D).queue_free()
	_fake_nodes.clear()
	if _real_node and is_instance_valid(_real_node):
		_real_node.queue_free()
	_real_node = null


func _restore_view() -> void:
	if _view == null or not is_instance_valid(_view):
		return
	_view.set_vote_eye(-1)
	_view.set_vote_fixed_cam(false)
	_view.set_reveal_faces({})
	_view.set_chairs_visible(true)
	if _state:
		for a in _state.actors:
			_view.set_prank_gesture(a.id, "")
	_view.set_prank_scene(false)
	_view.set_vote_pair(-1)


func _exit_tree() -> void:
	if not _done:
		if _sepia_tw and _sepia_tw.is_valid():
			_sepia_tw.kill()
		Toon.set_bg_sepia(0.0)
		_free_items()
		_restore_view()
