class_name MirageReveal
extends CanvasLayer
## 蜃気楼のネタばらし: 「同じ瞬間に、人によって見えていたものが違った」ことを、左右に分けた画面で見せる。
## 蜃気楼のラウンドの投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に。
## - 上に「蜃気楼のしょうたい!」。左は「本物が見えていた人」、右は「蜃気楼チーム」と、それぞれの名前
## - 左右とも同じ場面を、同じカメラ(投票の場面の、輪の全体が見える少し上からのカメラ)で同時に再生する。
##   同じ 3D の教室を2つのカメラで映し、落とし物だけ見える層を分ける(左 = 本物、右 = ニセ)
## - 背景だけセピア色、キャラは色のまま(いたずらっ子の回想と同じ)
## 再生: 蜃気楼のときの鬼の歩きを、ニセが現れた(と本物を落とした)前後だけ。
##   鬼が席のうしろを通りすぎた瞬間、左には本物の席のうしろに、右にはニセの席のうしろに、落とし物がふっと現れる
##   → 右の落とし物がゆらゆらと消える → 左の落とし物に「本物はこっち!」の矢印(落としていなければ「本当は落としていなかった!」)
## 終わったら止まって「次へ ▶」を待つ。「スキップ ▶▶」でとばす(どちらも自分の画面だけ)。終わったら finished

signal finished

## 落とし物を少し大きく(左右に分けた小さな画面でも見えるように)
const ITEM_SCALE := 2.4
const REAL_LAYER := 18
const FAKE_LAYER := 19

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
var _left: SubViewportContainer
var _right: SubViewportContainer
var _left_cam: Camera3D
var _right_cam: Camera3D
var _arrow: Label
var _skip: Button
var _next: Button
var _wait: Label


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
	_dur = clampf((_a1 - _a0) / 0.9, 3.0, 7.0)
	Toon.set_bg_sepia(1.0)
	if _view:
		_view.set_prank_scene(true)
		_view.set_prank_item_behind(state, -1)
		_view.set_vote_pair(-1)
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


func _place_item(n: Node3D, seat: int) -> void:
	var a := _state.seat_angle(seat)
	n.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * ITEM_SCALE), Vector3(sin(a), 0.0, cos(a)) * GameConfig.DROP_RADIUS)


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	return l


func _names(ids: Array) -> String:
	var out := PackedStringArray()
	for id in ids:
		var a := _state.get_actor(int(id))
		if a:
			out.append(Locale.actor_name(a.display_name) + (tr("(あなた)") if a.id == _state.local_player_id else ""))
	return tr("・").join(out)


func _build_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	var cam := get_viewport().get_camera_3d()
	var top := 132.0
	var gap := 10.0
	var w := (vp.x - gap) * 0.5
	var h := vp.y - top - 8.0
	for side in 2:
		var c := SubViewportContainer.new()
		c.stretch = true
		c.position = Vector2(side * (w + gap), top)
		c.size = Vector2(w, h)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sv := SubViewport.new()
		sv.world_3d = get_viewport().world_3d
		sv.msaa_3d = Viewport.MSAA_2X
		c.add_child(sv)
		var cm := Camera3D.new()
		cm.keep_aspect = Camera3D.KEEP_WIDTH
		# (左右とも同じカメラ: 投票のカメラと同じ向きから、輪の全体(鬼の歩く道まで)が横いっぱいに入るところ)
		var dir := Vector3(0, 0, 1)
		if cam:
			dir = cam.global_position
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)
		var pos := dir * GameConfig.MIRAGE_REVEAL_CAM_DIST + Vector3(0, GameConfig.MIRAGE_REVEAL_CAM_HEIGHT, 0)
		cm.transform = Transform3D.IDENTITY.translated(pos).looking_at(Vector3(0, 0.2, 0), Vector3.UP)
		cm.fov = GameConfig.MIRAGE_REVEAL_CAM_FOV
		# 左は本物だけ、右はニセだけ見える
		var mask := 0xFFFFF
		mask &= ~(1 << ((FAKE_LAYER if side == 0 else REAL_LAYER) - 1))
		cm.cull_mask = mask
		sv.add_child(cm)
		cm.current = true
		add_child(c)
		if side == 0:
			_left = c
			_left_cam = cm
		else:
			_right = c
			_right_cam = cm
	var band := ColorRect.new()
	band.color = Color(GameConfig.COLOR_PAPER, 0.95)
	band.position = Vector2.ZERO
	band.size = Vector2(vp.x, top)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	var title := _big_label(tr("蜃気楼のしょうたい!"), 40, Color("2E7FB8"))
	title.position = Vector2(0, 8)
	title.size = Vector2(vp.x, 52)
	add_child(title)
	var team := []
	for a in _state.actors:
		if a.id != _state.oni_id and not (a.id in _state.mirage_true_shown):
			team.append(a.id)
	var lt := _big_label(tr("本物が見えていた人") + "\n" + _names(_state.mirage_true_shown), 24, Color("1E7A43"))
	lt.position = Vector2(0, 60)
	lt.size = Vector2(w, 70)
	add_child(lt)
	var rt := _big_label(tr("蜃気楼チーム") + "\n" + (_names(team) if team.size() <= 3 else tr("ほか全員")), 24, Color("8A4FC4"))
	rt.position = Vector2(w + gap, 60)
	rt.size = Vector2(w, 70)
	add_child(rt)
	_arrow = _big_label("", 30, Color("C2412F"))
	_arrow.visible = false
	add_child(_arrow)
	_skip = _button(tr("スキップ ▶▶"), false)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -UiStyle.SAFE
	_skip.offset_bottom = -UiStyle.SAFE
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
	_wait.position = Vector2(0, vp.y - 120)
	_wait.size = Vector2(vp.x, 40)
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


func _process(delta: float) -> void:
	if _done:
		return
	if not _waiting:
		_t += delta
	var k := clampf(_t / _dur, 0.0, 1.0)
	_move_oni(k)
	var oni_a := lerpf(_a0, _a1, k)
	# 鬼が通りすぎた瞬間に、落とし物がふっと現れる(左 = 本物、右 = ニセ)
	if not _shown_real and _real_node and oni_a >= _real_angle:
		_shown_real = true
		_pop_node(_real_node)
		AudioDirector.sfx("vote_pon", -8.0)
	for i in _fakes.size():
		var n: Node3D = _fake_nodes[i]
		if not n.visible and _step == 0 and oni_a >= float(_fakes[i]["angle"]):
			_pop_node(n)
			AudioDirector.sfx("vote_pon", -8.0, 1.1)
	# 右の落とし物が、ゆらゆらと消える
	var t2 := _t - _dur
	if _step == 0 and t2 >= 0.6:
		_step = 1
		for n in _fake_nodes:
			var tw := (n as Node3D).create_tween()
			tw.tween_property(n, "rotation:z", 0.25, 0.2)
			tw.tween_property(n, "rotation:z", -0.25, 0.25)
			tw.tween_property(n, "rotation:z", 0.2, 0.25)
			tw.parallel().tween_property(n, "scale", Vector3.ONE * 0.01, 0.6)
		AudioDirector.sfx("wind_gust", -16.0, 1.4)
	# 左の落とし物に「本物はこっち!」(落としていなければ「本当は落としていなかった!」)
	if _step == 1 and t2 >= 1.8:
		_step = 2
		_arrow.text = tr("本物はこっち!") + "\n▼" if _real_node else tr("本当は落としていなかった!")
		_arrow.visible = true
		_arrow.reset_size()
		AudioDirector.sfx("jajaan", -8.0)
	if _arrow.visible:
		var p := Vector2(_left.size.x * 0.5, _left.size.y * 0.45)
		if _real_node and _left_cam and not _left_cam.is_position_behind(_real_node.global_position):
			p = _left_cam.unproject_position(_real_node.global_position + Vector3(0, 0.3, 0))
		_arrow.position = _left.position + p - Vector2(_arrow.size.x * 0.5, _arrow.size.y + 4.0 - (0.0 if _real_node else -_arrow.size.y * 0.5))
	if _step == 2 and not _waiting and t2 >= 2.4:
		_waiting = true
		_next.visible = true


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


func _cleanup() -> void:
	Toon.set_bg_sepia(0.0)
	for n in _fake_nodes:
		if is_instance_valid(n):
			(n as Node3D).queue_free()
	_fake_nodes.clear()
	if _real_node and is_instance_valid(_real_node):
		_real_node.queue_free()
	_real_node = null
	if _view and is_instance_valid(_view):
		_view.set_prank_scene(false)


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
