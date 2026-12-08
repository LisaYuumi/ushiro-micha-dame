class_name MirageReveal
extends CanvasLayer
## 蜃気楼のしょうたい: 「同じ瞬間に、人によって見えていたものが違った」ことを、左右のパネルで見せる。
## 蜃気楼のラウンドの投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に(いたずらっ子の回想と同じ流れ・同じ待ち方)。
## - 上に大きく「蜃気楼のしょうたい!」
## - 左右のパネル(背景の色がちがう。左 = 本物が見えていた人の色、右 = 蜃気楼チームの色)。
##   左の上「〇〇・△△ には…」(小さく「(本物が見えていた)」)、右の上「ほかのみんなには…」(少ないときは名前。小さく「(蜃気楼が見えていた)」)
## - 各パネルに、輪の全員を真上から大きめに(パネルいっぱいに輪が入るように)。キャラは試合のキャラそのもの
##   (パネルのカメラはキャラと落とし物だけを映す。WorldView.set_actors_extra_layer)。全員に名札。
##   そのパネルのチームの人は、まわりに丸いハイライト。チームではない人は薄く(パネルの色を上から重ねる)。鬼はそのまま
## 流れ(左右同時に、ゆっくり):
##   1. 鬼が通りすぎた瞬間を再現。左は本物、右はニセの落とし物が席のうしろにふっと現れ、大きな▼(右のニセはゆらゆら)
##   2. そのチームの人が蜃気楼の間に送った言葉を、紙ひこうきで再現。届いた人の頭の上に出す(同じ言葉は「落ちてる!×3」とまとめる)
##   3. 右のニセがゆらゆら消えて「ニセモノ!」
##   4. 左の本物に「本物!」。蜃気楼の間に落とさなかったときは、左には何も出ず、最後に画面の真ん中に大きく「本当は落としていなかった!」
##   5. その後に起きたこと(ニセを信じて振り向いた人の「お手つき!」。その人のお手つきで蜃気楼が晴れたなら「〇〇 がお手つき!蜃気楼が晴れた」、本物に気づかなかった人の「気づかなかった…」)を、そのパネルの中で
## 終わったら止まって「次へ ▶」を待つ。「スキップ ▶▶」でとばす(どちらも自分の画面だけ)。ボタンは右下(パネルにはかからない)。
## 終わったら finished

signal finished

## 落とし物を少し大きく(パネルでも見えるように)
const ITEM_SCALE := 2.8
const REAL_LAYER := 18
const FAKE_LAYER := 19
## パネルのカメラが映すキャラの層
const CHAR_LAYER := 17
## パネルの色(左 = 本物チーム、右 = 蜃気楼チーム)と、見出しの文字の色
const PANEL_COLORS := [Color("F8EACB"), Color("EBDFF8")]
const TEAM_COLORS := [Color("C2412F"), Color("7A45B8")]
## チームの人のまわりの光(黄色)
const GLOW_COLOR := Color("FFE65A")
## 上の見出しの高さ・下のボタンの帯の高さ・パネルの見出しの高さ
const TOP_H := 64.0
const BOTTOM_H := 84.0
const HEAD_H := 64.0
## 1件ずつの時間(秒)
const T_INTRO := 0.6
const PLANE_TIME := 0.9
const PLANE_GAP := 0.5
const T_FAKE_GONE := 1.0
const T_REAL := 1.4
const T_AFTER := 1.3
const T_END := 1.4

var _state: GameState
var _view: WorldView
var _t := 0.0
var _dur := 4.0
var _a0 := 0.0
var _a1 := 0.0
var _real_angle := INF
var _real_seat := -1
var _fakes: Array = []
var _real_node: Node3D
var _fake_nodes: Array = []
var _shown_real := false
var _step := 0
var _done := false
var _waiting := false
## 左右のパネル: [{"rect", "cam", "box"(SubViewportContainer), "over"(Control), "team"(ids), "bubbles"(id -> {kind -> [senders]}),
##   "bub_nodes"(id -> Control), "planes"[{node, from, to, t0, target, kind, sender, landed}], "marks"[{node, pos3}], "texts"[{node, pos3}]}]
var _panels: Array = []
var _skip: Button
var _next: Button
var _wait: Label
var _center: Label
var _center_box: PanelContainer
var _tags := {}
## パネルごとの名札 [{id -> Control}]
var _panel_tags: Array = [{}, {}]
var _stamp_t0 := 0.0
var _stamp_end := 0.0
var _fake_wobble := 0.0


func setup(state: GameState, view: WorldView, _hud: Hud) -> void:
	_state = state
	_view = view
	layer = 3
	var rp: Dictionary = state.mirage_replay
	_fakes = (rp.get("fakes", []) as Array).duplicate()
	var real: Dictionary = rp.get("real", {})
	if not real.is_empty():
		_real_angle = float(real["angle"])
		_real_seat = int(real["seat"])
	# 鬼が歩くところ: ニセが現れた(と本物を落とした)前後だけ
	var angles := []
	for f in _fakes:
		angles.append(float(f["angle"]))
	if _real_angle != INF:
		angles.append(_real_angle)
	if angles.is_empty():
		angles.append(float(rp.get("start", 0.0)) + 1.0)
	_a0 = angles.min() - 0.55
	_a1 = angles.max() + 0.45
	_dur = clampf((_a1 - _a0) / 0.8, 3.0, 7.0)
	if _view:
		_view.set_prank_scene(true)
		_view.set_prank_item_behind(state, -1)
		_view.set_vote_pair(-1)
		_view.set_actors_extra_layer(1 << (CHAR_LAYER - 1), true, (1 << (REAL_LAYER - 1)) | (1 << (FAKE_LAYER - 1)))
	_build_ui()
	# 落とし物(左だけに見える本物と、右だけに見えるニセ)
	if _view:
		if _real_seat >= 0:
			_real_node = _view.make_item_copy()
			_place_item(_real_node, _real_seat)
			_view.set_item_layers(_real_node, 1 << (REAL_LAYER - 1))
			_real_node.visible = false
		for f in _fakes:
			var n := _view.make_item_copy()
			_place_item(n, int(f["seat"]))
			_view.set_item_layers(n, 1 << (FAKE_LAYER - 1))
			n.visible = false
			_fake_nodes.append(n)
	_move_oni(0.0)
	_plan_stamps()


func _place_item(n: Node3D, seat: int) -> void:
	var a := _state.seat_angle(seat)
	n.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * ITEM_SCALE), Vector3(sin(a), 0.0, cos(a)) * GameConfig.DROP_RADIUS)


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _names(ids: Array) -> String:
	var out := PackedStringArray()
	for id in ids:
		out.append(_name(int(id)))
	return tr("・").join(out)


func _name(id: int) -> String:
	var a := _state.get_actor(id)
	if a == null:
		return "?"
	return Locale.actor_name(a.display_name) + (tr("(あなた)") if a.id == _state.local_player_id else "")


## そのラウンドに座っていた人(鬼以外)
func _seated_ids() -> Array:
	var out := []
	for id in _state.round_lineup:
		if int(id) >= 0 and int(id) != _state.oni_id:
			out.append(int(id))
	return out


func _build_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	# うしろの教室は見せない(紙の色で全部おおう)
	var bg := ColorRect.new()
	bg.color = GameConfig.COLOR_PAPER
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var title := _big_label(tr("蜃気楼のしょうたい!"), 44, Color("8A4FD0"))
	title.position = Vector2(0, 6)
	title.size = Vector2(vp.x, TOP_H - 6)
	add_child(title)
	var true_ids: Array = (_state.mirage_true_shown as Array).map(func(x): return int(x))
	var team: Array = _seated_ids().filter(func(x): return not (x in true_ids))
	var gap := 12.0
	var side_pad := UiStyle.SAFE
	var w := (vp.x - side_pad * 2.0 - gap) * 0.5
	var h := vp.y - TOP_H - BOTTOM_H
	for side in 2:
		var rect := Rect2(side_pad + side * (w + gap), TOP_H, w, h)
		var ids: Array = true_ids if side == 0 else team
		var panel := Panel.new()
		var st := UiStyle.box(PANEL_COLORS[side], true, 18, 4)
		panel.add_theme_stylebox_override("panel", st)
		panel.position = rect.position
		panel.size = rect.size
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)
		# 見出し: 「〇〇 には…」(小さく「(本物が見えていた)」)
		var who: String
		if side == 0:
			who = tr("%s には…") % _names(ids)
		elif ids.size() <= 3:
			who = tr("%s には…") % _names(ids)
		else:
			who = tr("ほかのみんなには…")
		var hl := _big_label(who, 28, GameConfig.COLOR_INK)
		hl.position = rect.position + Vector2(8, 4)
		hl.size = Vector2(rect.size.x - 16, 34)
		hl.clip_text = true
		add_child(hl)
		var sub := _big_label(tr("(本物が見えていた)") if side == 0 else tr("(蜃気楼が見えていた)"), 18, Color("6B6B78"))
		sub.position = rect.position + Vector2(8, 36)
		sub.size = Vector2(rect.size.x - 16, 22)
		add_child(sub)
		# 3D: キャラと落とし物だけを、真上から(パネルいっぱいに輪が入るように)
		var area := Rect2(rect.position + Vector2(6, HEAD_H), rect.size - Vector2(12, HEAD_H + 6))
		var c := SubViewportContainer.new()
		c.stretch = true
		c.position = area.position
		c.size = area.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sv := SubViewport.new()
		sv.world_3d = get_viewport().world_3d
		sv.msaa_3d = Viewport.MSAA_2X
		c.add_child(sv)
		var cm := Camera3D.new()
		cm.projection = Camera3D.PROJECTION_ORTHOGONAL
		cm.keep_aspect = Camera3D.KEEP_HEIGHT
		# (ほとんど真上から。少しだけ手前から見て、体の色が分かるように)
		var tilt := deg_to_rad(GameConfig.MIRAGE_REVEAL_CAM_TILT)
		var dist := 20.0
		var pos := Vector3(0, cos(tilt) * dist, sin(tilt) * dist)
		cm.transform = Transform3D.IDENTITY.translated(pos).looking_at(Vector3.ZERO, Vector3(0, 0, -1) if tilt < 0.01 else Vector3.UP)
		# (輪 = 席と、そのうしろの落とし物まで。鬼の歩く道はパネルのはしぎりぎり)
		var r := GameConfig.DROP_RADIUS + GameConfig.MIRAGE_REVEAL_RING_MARGIN
		var aspect := area.size.x / maxf(area.size.y, 1.0)
		cm.size = maxf(r * 2.0 * cos(tilt) + 0.6, r * 2.0 / aspect)
		# (背景はパネルの色。光の当たり方は試合と同じ)
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = PANEL_COLORS[side]
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(1, 1, 1)
		env.ambient_light_energy = 0.5
		cm.environment = env
		cm.near = 1.0
		cm.far = 60.0
		cm.cull_mask = (1 << (CHAR_LAYER - 1)) | (1 << ((REAL_LAYER if side == 0 else FAKE_LAYER) - 1))
		sv.add_child(cm)
		cm.current = true
		add_child(c)
		# 2D の重ね(ハイライト・薄く・名札・▼・吹き出し・紙ひこうき)。パネルの外には出さない
		var over := Control.new()
		over.position = area.position
		over.size = area.size
		over.clip_contents = true
		over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(over)
		var shade := Control.new()
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		over.add_child(shade)
		var pd := {"rect": area, "cam": cm, "box": c, "over": over, "shade": shade, "team": ids, "side": side,
				"bubbles": {}, "bub_nodes": {}, "bub_pos": {}, "bub_lift": {}, "planes": [], "marks": [], "texts": [], "lines": []}
		shade.draw.connect(_draw_shade.bind(pd))
		_panels.append(pd)
		# 名札(全員)
		for id in _seated_ids() + [_state.oni_id]:
			var tag := UiStyle.pill(_name(int(id)) + (tr("(鬼)") if int(id) == _state.oni_id else ""), 18, true)
			if int(id) == _state.oni_id:
				UiStyle.set_pill_color(tag, HeadOverlay.ONI_TAG_BG)
			(tag.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not (int(id) in ids) and int(id) != _state.oni_id:
				tag.modulate.a = 0.55
			over.add_child(tag)
			_panel_tags[side][int(id)] = tag
	# (真ん中に大きく。うしろに白い札を敷いて、パネルの上でも読めるように)
	_center_box = PanelContainer.new()
	var cst := UiStyle.box(Color.WHITE, true, 22, 5)
	cst.content_margin_left = 28
	cst.content_margin_right = 28
	cst.content_margin_top = 10
	cst.content_margin_bottom = 14
	_center_box.add_theme_stylebox_override("panel", cst)
	_center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center = _big_label(tr("本当は落としていなかった!"), 52, Color("C2412F"))
	_center_box.add_child(_center)
	_center_box.visible = false
	add_child(_center_box)
	_skip = _button(tr("スキップ ▶▶"), false)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -UiStyle.SAFE
	_skip.offset_bottom = -12.0
	_next = _button(tr("次へ ▶"), true)
	_next.custom_minimum_size = Vector2(200, 56)
	_next.anchor_left = 1.0
	_next.anchor_right = 1.0
	_next.anchor_top = 1.0
	_next.anchor_bottom = 1.0
	_next.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_next.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_next.offset_right = -UiStyle.SAFE - 230
	_next.offset_bottom = -12.0
	_next.visible = false
	_wait = _big_label(tr("みんなを待っています…"), 24, GameConfig.COLOR_INK)
	_wait.position = Vector2(UiStyle.SAFE, vp.y - 56)
	_wait.size = Vector2(vp.x * 0.5, 40)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_wait.visible = false
	add_child(_wait)


func _button(text: String, accent: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.button(b, accent, 26, GameConfig.COLOR_PAPER if accent else GameConfig.COLOR_INK)
	add_child(b)
	return b


## パネルの中の画面の位置(3D の点 → パネルの左上からの位置)
func _pt(pd: Dictionary, p: Vector3) -> Vector2:
	var cm: Camera3D = pd["cam"]
	return cm.unproject_position(p)


func _head(pd: Dictionary, id: int) -> Vector2:
	return _pt(pd, _view.actor_head_point(id) if _view else Vector3.ZERO)


func _foot(pd: Dictionary, id: int) -> Vector2:
	return _pt(pd, _view.actor_point(id, 0.0) if _view else Vector3.ZERO)


## チームの人のまわりの丸いハイライトと、チームではない人を薄くする丸(パネルの色を重ねる)
func _draw_shade(pd: Dictionary) -> void:
	var shade: Control = pd["shade"]
	var side: int = pd["side"]
	var team: Array = pd["team"]
	var rad := _body_radius(pd)
	# (届いた言葉: 送った人から届いた人へ、細い線を残す)
	for ln in pd["lines"]:
		shade.draw_line(_head(pd, int(ln[0])), _head(pd, int(ln[1])), Color(GameConfig.COLOR_INK, 0.45), 2.0, true)
	for id in _seated_ids():
		var c := (_head(pd, id) + _foot(pd, id)) * 0.5
		if id in team:
			# チームの人: まわりに黄色い光(2D は 3D の上に重なるので、体にかからない太い輪にする)
			shade.draw_arc(c, rad * 1.45, 0.0, TAU, 48, Color(GLOW_COLOR, 0.35), rad * 0.5, true)
			shade.draw_arc(c, rad * 1.2, 0.0, TAU, 48, Color(GLOW_COLOR, 0.85), rad * 0.3, true)
		else:
			shade.draw_circle(c, rad * 1.15, Color(PANEL_COLORS[side], 0.62))


## 画面の上での体の半径(だいたい)
func _body_radius(pd: Dictionary) -> float:
	var cm: Camera3D = pd["cam"]
	var a := cm.unproject_position(Vector3.ZERO)
	var b := cm.unproject_position(cm.global_transform.basis.x * 0.55)
	return maxf(a.distance_to(b), 12.0)


## 鬼を、その時の歩く道の上に(k = 0〜1)
func _move_oni(k: float) -> void:
	if _view == null:
		return
	var a := lerpf(_a0, _a1, k)
	var pos := Vector3(sin(a), 0.0, cos(a)) * GameConfig.ONI_WALK_RADIUS
	var dir := Vector3(cos(a), 0.0, -sin(a))
	_view.set_prank_actor(_state.oni_id, pos, atan2(dir.x, dir.z), "walk" if k < 1.0 else "idle")


func _pop_node(n: Node3D) -> void:
	n.visible = true
	n.scale = Vector3.ONE * 0.2
	n.create_tween().tween_property(n, "scale", Vector3.ONE * ITEM_SCALE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 大きな▼(落とし物の上)をパネルに足す
func _add_mark(pd: Dictionary, p3: Vector3, col: Color) -> void:
	var l := _big_label("▼", 44, col)
	l.add_theme_constant_override("outline_size", 8)
	(pd["over"] as Control).add_child(l)
	(pd["marks"] as Array).append({"node": l, "pos": p3})


## パネルの中の一言(「ニセモノ!」「本物!」「お手つき!」など)
func _add_text(pd: Dictionary, p3: Vector3, text: String, col: Color, size: int = 32) -> void:
	var l := _big_label(text, size, col)
	l.add_theme_constant_override("outline_size", 10)
	(pd["over"] as Control).add_child(l)
	(pd["texts"] as Array).append({"node": l, "pos": p3})
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2(0.3, 0.3)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.14)
	tw.tween_property(l, "scale", Vector2.ONE, 0.08)


func _item_pos(seat: int) -> Vector3:
	var a := _state.seat_angle(seat)
	return Vector3(sin(a), 0.0, cos(a)) * GameConfig.DROP_RADIUS


## 紙ひこうきの予定: そのパネルのチームの人が、蜃気楼の間に送った言葉
func _plan_stamps() -> void:
	var list: Array = _state.mirage_replay.get("stamps", [])
	var latest := 0.0
	for pd in _panels:
		var k := 0
		for st in list:
			var sid := int(st["sender"])
			if not (sid in (pd["team"] as Array)):
				continue
			(pd["planes"] as Array).append({"sender": sid, "target": int(st["target"]), "kind": str(st["kind"]),
					"t0": float(k) * PLANE_GAP, "node": null, "landed": false})
			k += 1
		if k > 0:
			latest = maxf(latest, float(k - 1) * PLANE_GAP + PLANE_TIME)
	_stamp_end = latest


func _process(delta: float) -> void:
	if _done:
		return
	if not _waiting:
		_t += delta
	var t := _t - T_INTRO
	var k := clampf(t / _dur, 0.0, 1.0)
	_move_oni(k)
	var oni_a := lerpf(_a0, _a1, k)
	# 1. 鬼が通りすぎた瞬間に、落とし物がふっと現れる(左 = 本物、右 = ニセ)。大きな▼
	if not _shown_real and _real_node and t >= 0.0 and oni_a >= _real_angle:
		_shown_real = true
		_pop_node(_real_node)
		_add_mark(_panels[0], _item_pos(_real_seat), Color("E5483B"))
		AudioDirector.sfx("vote_pon", -8.0)
	for i in _fakes.size():
		var n: Node3D = _fake_nodes[i]
		if not n.visible and _step == 0 and t >= 0.0 and oni_a >= float(_fakes[i]["angle"]):
			_pop_node(n)
			_add_mark(_panels[1], _item_pos(int(_fakes[i]["seat"])), Color("9A6AD8"))
			AudioDirector.sfx("vote_pon", -8.0, 1.1)
	# (右のニセは、ずっとゆらゆら)
	if _step < 3:
		_fake_wobble += delta
		for n in _fake_nodes:
			if (n as Node3D).visible:
				(n as Node3D).rotation.z = sin(_fake_wobble * 5.0) * 0.18
				(n as Node3D).rotation.x = cos(_fake_wobble * 3.7) * 0.1
	# 2. 紙ひこうき(鬼が歩き終わってから)
	var t2 := t - _dur
	if _step == 0 and t2 >= 0.3:
		_step = 1
		_stamp_t0 = _t
	if _step >= 1:
		_run_planes(_t - _stamp_t0)
	var t3 := _t - _stamp_t0 - _stamp_end if _step >= 1 else -1.0
	# 3. 右のニセが、ゆらゆらと消えて「ニセモノ!」
	if _step == 1 and t3 >= 0.5:
		_step = 2
		for i in _fake_nodes.size():
			var n: Node3D = _fake_nodes[i]
			var tw := n.create_tween()
			tw.tween_property(n, "rotation:z", 0.35, 0.2)
			tw.tween_property(n, "rotation:z", -0.35, 0.25)
			tw.tween_property(n, "rotation:z", 0.3, 0.25)
			tw.parallel().tween_property(n, "scale", Vector3.ONE * 0.01, 0.7)
			_add_text(_panels[1], _item_pos(int(_fakes[i]["seat"])), tr("ニセモノ!"), Color("7A45B8"))
		for m in _panels[1]["marks"]:
			var tw2 := (m["node"] as Control).create_tween()
			tw2.tween_property(m["node"], "modulate:a", 0.0, 0.5)
		AudioDirector.sfx("wind_gust", -16.0, 1.4)
	# 4. 左の本物に「本物!」(落としていなければ、真ん中に大きく「本当は落としていなかった!」)
	if _step == 2 and t3 >= 0.5 + T_FAKE_GONE:
		_step = 3
		if _real_node:
			_add_text(_panels[0], _item_pos(_real_seat), tr("本物!"), Color("C2412F"), 36)
		else:
			_center_box.visible = true
			_center_box.reset_size()
			var vp := get_viewport().get_visible_rect().size
			_center_box.position = Vector2(vp.x * 0.5 - _center_box.size.x * 0.5, vp.y * 0.5 - _center_box.size.y * 0.5)
			_center_box.pivot_offset = _center_box.size * 0.5
			_center_box.scale = Vector2(0.3, 0.3)
			var tw3 := _center_box.create_tween()
			tw3.tween_property(_center_box, "scale", Vector2(1.1, 1.1), 0.16)
			tw3.tween_property(_center_box, "scale", Vector2.ONE, 0.1)
		AudioDirector.sfx("jajaan", -8.0)
	# 5. その後に起きたこと
	if _step == 3 and t3 >= 0.5 + T_FAKE_GONE + T_REAL:
		_step = 4
		_show_after()
	if _step == 4 and not _waiting and t3 >= 0.5 + T_FAKE_GONE + T_REAL + T_AFTER:
		_waiting = true
		_next.visible = true
	_layout()


## その後に起きたこと: ニセの席の人がお手つき → 右に「お手つき!」/本物に気づかなかった → 左に「気づかなかった…」
func _show_after() -> void:
	var played := false
	for f in _fakes:
		var seat := int(f["seat"])
		if seat < 0 or seat >= _state.round_lineup.size():
			continue
		var id := int(_state.round_lineup[seat])
		if id in _state.round_otetsuki:
			if _view:
				_view.set_prank_look(id, true)
			var cleared: Dictionary = _state.mirage_replay.get("cleared", {})
			var word := tr("お手つき!")
			if int(cleared.get("actor", -1)) == id:
				# この人のお手つきで蜃気楼が晴れた
				var who := str(cleared.get("name", ""))
				var a := _state.get_actor(id)
				if a:
					who = a.display_name
				if id == _state.local_player_id:
					who = tr("あなた")
				word = tr("%s がお手つき!\n蜃気楼が晴れた") % who
				# (真ん中の「本当は落としていなかった!」が重ならないように、ここで引っこめる)
				if _center_box.visible:
					var tw := _center_box.create_tween()
					tw.tween_property(_center_box, "modulate:a", 0.0, 0.3)
					tw.tween_callback(_center_box.hide)
			_add_text(_panels[1], _view.actor_head_point(id) + Vector3(0, 0.3, 0) if _view else Vector3.ZERO, word, Color("C2412F"), 28)
			played = true
	var res: Dictionary = _state.result
	if _real_seat >= 0 and _real_seat < _state.round_lineup.size():
		var rid := int(_state.round_lineup[_real_seat])
		if str(res.get("reason", "")) == "missed" and int(res.get("loser", -1)) == rid:
			_add_text(_panels[0], _view.actor_head_point(rid) + Vector3(0, 0.3, 0) if _view else Vector3.ZERO, tr("気づかなかった…"), Color("2F7FE0"), 26)
			played = true
	if played:
		AudioDirector.sfx("gaan", -10.0)


func _run_planes(t: float) -> void:
	for pd in _panels:
		var over: Control = pd["over"]
		for p in pd["planes"]:
			if p["landed"]:
				continue
			var lt: float = t - float(p["t0"])
			if lt < 0.0:
				continue
			if p["node"] == null:
				var pl := PaperPlane.new()
				var a := _state.get_actor(int(p["sender"]))
				pl.color = a.color if a else Color.WHITE
				pl.scale = Vector2.ONE * 1.3
				over.add_child(pl)
				p["node"] = pl
				AudioDirector.sfx("ui_click", -10.0, 1.3)
			var kk := clampf(lt / PLANE_TIME, 0.0, 1.0)
			var from := _head(pd, int(p["sender"]))
			var to := _head(pd, int(p["target"]))
			var pos := from.lerp(to, kk) + Vector2(0, -60.0 * sin(kk * PI))
			var node: Control = p["node"]
			if (pos - node.position).length() > 0.5:
				node.rotation = (pos - node.position).angle()
			node.position = pos
			if kk >= 1.0:
				p["landed"] = true
				node.queue_free()
				p["node"] = null
				_add_bubble(pd, int(p["target"]), str(p["kind"]), int(p["sender"]))
				(pd["lines"] as Array).append([int(p["sender"]), int(p["target"])])
				AudioDirector.sfx("vote_pon", -10.0, 1.0 + 0.05 * float((pd["bubbles"] as Dictionary).size()))


## 届いた人の頭の上の吹き出し。同じ言葉が何人分も届いたら「落ちてる!×3」とまとめる
func _add_bubble(pd: Dictionary, target: int, kind: String, sender: int) -> void:
	var bub: Dictionary = pd["bubbles"]
	if not bub.has(target):
		bub[target] = {}
	var by_kind: Dictionary = bub[target]
	if not by_kind.has(kind):
		by_kind[kind] = []
	(by_kind[kind] as Array).append(sender)
	var nodes: Dictionary = pd["bub_nodes"]
	if nodes.has(target):
		(nodes[target] as Control).queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kd in by_kind:
		var senders: Array = by_kind[kd]
		var text := ""
		if senders.size() == 1:
			text = "%s:%s" % [_name_short(int(senders[0])), HeadOverlay.stamp_text(_state, int(senders[0]), str(kd))]
		else:
			text = "%s ×%d" % [Texts.stamp(str(kd)), senders.size()]
		var st := UiStyle.box(HeadOverlay.kind_color(str(kd)), true, 12, 3)
		st.content_margin_left = 10
		st.content_margin_right = 10
		st.content_margin_top = 2
		st.content_margin_bottom = 4
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", st)
		p.add_child(UiStyle.label(text, 20, Color.WHITE))
		box.add_child(p)
	(pd["over"] as Control).add_child(box)
	nodes[target] = box
	# (置き場所は、出たときに決めて動かさない。増えたら、決め直す)
	(pd["bub_pos"] as Dictionary).erase(target)
	(pd["bub_lift"] as Dictionary).erase(target)


func _name_short(id: int) -> String:
	var a := _state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


## 名札・▼・一言・吹き出しの場所(パネルの中。はしで切れず、ボタンの下にもかからない)
func _layout() -> void:
	for pd in _panels:
		var over: Control = pd["over"]
		var area := Rect2(Vector2(4, 6), over.size - Vector2(8, 10))
		(pd["shade"] as Control).queue_redraw()
		var avoid: Array[Rect2] = []
		var side: int = pd["side"]
		for id in _panel_tags[side]:
			var tag: Control = _panel_tags[side][id]
			tag.reset_size()
			var f := _foot(pd, int(id))
			var r := BubbleLayout.clamp_into(Rect2(Vector2(f.x - tag.size.x * 0.5, f.y + 2.0), tag.size), area)
			tag.position = r.position.floor()
			if int(id) != _state.oni_id:
				avoid.append(r)
		var bob := absf(sin(Time.get_ticks_msec() / 1000.0 * 5.0)) * 8.0
		for m in pd["marks"]:
			var l: Control = m["node"]
			l.reset_size()
			var p := _pt(pd, m["pos"] + Vector3(0, 0.5, 0))
			var r := BubbleLayout.clamp_into(Rect2(Vector2(p.x - l.size.x * 0.5, p.y - l.size.y - bob), l.size), area)
			l.position = r.position.floor()
			avoid.append(Rect2(r.position + Vector2(0, bob), r.size))
		var nodes: Dictionary = pd["bub_nodes"]
		var pos: Dictionary = pd["bub_pos"]
		# 一言(「ニセモノ!」「お手つき!」など): 出たときに1回だけ、吹き出し・名札・▼・ほかの一言をよけて決める
		var txt_avoid: Array[Rect2] = avoid.duplicate()
		for o in pos:
			txt_avoid.append(Rect2(pos[o], (nodes[o] as Control).size))
		for tx in pd["texts"]:
			var l: Control = tx["node"]
			if not tx.has("at"):
				var p := _pt(pd, tx["pos"] + Vector3(0, 0.6, 0))
				var base := Rect2(Vector2(p.x - l.size.x * 0.5, p.y - l.size.y - 30.0), l.size)
				var r := BubbleLayout.place_near(base, area, txt_avoid, [0.0, -24.0, 24.0, -48.0, 48.0, -72.0, 72.0],
						[0.0, -0.6, 0.6, -1.0, 1.0], 1.0, 30.0)
				tx["at"] = r.position
			l.position = (tx["at"] as Vector2).floor()
			txt_avoid.append(Rect2(tx["at"], l.size))
		# スタンプ: BubbleLayout.stack_above(全部の画面で同じ決め方)。届いた人の頭の真上に置き、重なるときは上へ持ち上げるだけ
		var entries := []
		for id in nodes:
			var b: Control = nodes[id]
			if int(id) == _state.oni_id:
				b.visible = false
				continue
			b.reset_size()
			entries.append({"id": id, "head": _head(pd, int(id)), "size": b.size})
		var locks: Dictionary = pd["bub_lift"]
		var blocks := BubbleLayout.stack_above(entries, area, [], locks)
		for e in entries:
			var id = e["id"]
			var r: Rect2 = blocks[id]
			if not locks.has(id):
				locks[id] = BubbleLayout.base_rect(e["head"], e["size"], area).position.y - r.position.y
			pos[id] = r.position
			(nodes[id] as Control).position = r.position.floor()
		pd["stamp_layout"] = []
		for e in entries:
			(pd["stamp_layout"] as Array).append({"target": int(e["id"]), "rect": blocks[e["id"]], "head": e["head"], "area": area})


## いまの画面のスタンプの場所(テスト用。左右のパネルの中の位置): [{"target", "rect", "head", "area", "side"}]
func stamp_layout() -> Array:
	var out := []
	for pd in _panels:
		for x in pd.get("stamp_layout", []):
			var d: Dictionary = (x as Dictionary).duplicate()
			d["side"] = pd["side"]
			out.append(d)
	return out


func advance() -> void:
	if _waiting:
		_finish()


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


var _cleaned := false


func _cleanup() -> void:
	if _cleaned:
		return
	_cleaned = true
	for n in _fake_nodes:
		if is_instance_valid(n):
			(n as Node3D).queue_free()
	_fake_nodes.clear()
	if _real_node and is_instance_valid(_real_node):
		_real_node.queue_free()
	_real_node = null
	if _view and is_instance_valid(_view):
		_view.set_actors_extra_layer(1 << (CHAR_LAYER - 1), false, (1 << (REAL_LAYER - 1)) | (1 << (FAKE_LAYER - 1)))
		_view.set_prank_scene(false)


## すぐ全部消す(試合の終わりの演出に進むとき。finished は出さない)
func close() -> void:
	if _done:
		return
	_done = true
	for c in get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false
	_cleanup()


func _finish() -> void:
	if _done:
		return
	_done = true
	for c in get_children():
		if c is CanvasItem and c != _wait:
			(c as CanvasItem).visible = false
	_cleanup()
	finished.emit()


func show_waiting() -> void:
	_wait.visible = true


func _exit_tree() -> void:
	_cleanup()
