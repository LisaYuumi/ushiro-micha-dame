class_name MirageReveal
extends CanvasLayer
## 蜃気楼のネタばらし: 前半は輪の全体が見える上からの構図(投票の画面のカメラのまま)、後半は表彰台のような正面からの構図。
## 蜃気楼のラウンドの投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に(いたずらっ子の回想と同じ流れ・同じ待ち方)。
## 1. 見出し「蜃気楼で落とされた人は…」を、中央にカードで大きく出してから左上へ(HeadingCard)
## 2. ニセの落とし物が見えていた席の人のうしろに、ニセの落とし物をゆらゆらさせて出す
## 3. その人の足もとがパッと光って(スポットライト)、頭の上に大きく名前(「dog!」)。ニセが2つなら1人ずつ
## 4. 見出し「蜃気楼を見ていたのは…?!」を、中央にカードで出してから左上へ。カードが出たら、カメラを
##    試合終了の表彰台の場面のような正面からの構図へ FRONT_CAM_TIME 秒でなめらかに切りかえる
## 5. 蜃気楼チームの人だけが横1列に、正面(カメラ)を向いて立つ(表彰台の場面と同じくらいの大きさ。ちょっと残念そうな顔)。
##    真実チームの人と鬼は並ばず、画面に映さない(隠す)。並んだ人の足もとに名札
## 6. 止まって「次へ ▶」を待つ。「スキップ ▶▶」でいつでも全部とばす(ボタンは右下)
## オンライン: 「次へ」「スキップ」を押せるのはホストだけ(controller)。ホストが押してネタばらしを終えると、全員の画面から同時に消える。
## 参加者の画面にはボタンを出さず、右下に小さく「ホストが進めるのを待っています…」。終わったら finished
## (前の「再現VTR」(目線のカメラ)と、全員が1列に並ぶチーム分けはやめた。カメラが近すぎて分かりにくかった)

signal finished
## (いたずらっ子の回想と同じ形。蜃気楼は「次へ」で終わるので、途中の件はない)
signal advanced(step: int)

## 「次へ」「スキップ」を押せるか(ひとり・ホスト。オンラインの参加者は false)。setup の前に決める
var controller := true

## 落とし物を少し大きく(上からでも見えるように)
const ITEM_SCALE := 1.6
## 1人ずつのスポットライトの間かく・最初のスポットライトまで・見出しの切りかえまでの間(秒)
const T_SHELL := 0.2
const T_SPOT := 1.0
const SPOT_GAP := 1.7
const T_AFTER_SPOT := 1.2
## 正面からのカメラへ切りかえる時間(秒)・並ぶ間隔(m)・名札どうしのあいだ(ピクセル)・並び終わってから「次へ」までの間(秒)
const FRONT_CAM_TIME := 0.5
const LINE_SPACING := 0.95
const LINE_TAG_GAP := 12.0
const T_AFTER_LINE := 0.3
const SPOT_COLOR := Color(1.0, 0.93, 0.5)

var _state: GameState
var _view: WorldView
var _done := false
var _waiting_next := false
## 0: 見出し1 / 1: ニセとスポットライト / 2: 見出し2 / 3: 並ぶ
var _step := 0
var _t := 0.0

var _fakes: Array = []
## [{"node", "seat", "id"}]
var _shells: Array = []
var _team: Array = []
var _spot_k := 0
var _spots: Array = []
var _names: Array = []

var _card: HeadingCard
var _skip: Button
var _next: Button
var _wait: Control
var _tags := {}


func setup(state: GameState, view: WorldView, _hud: Hud) -> void:
	_state = state
	_view = view
	layer = 3
	var rp: Dictionary = state.mirage_replay
	for f in rp.get("fakes", []):
		var id := _id_at_seat(int(f["seat"]))
		if id >= 0:
			_fakes.append({"seat": int(f["seat"]), "id": id})
	var true_ids: Array = (state.mirage_true_shown as Array).map(func(x): return int(x))
	for id in state.round_lineup:
		if int(id) >= 0 and int(id) != state.oni_id and state.get_actor(int(id)) != null and not (int(id) in true_ids):
			_team.append(int(id))
	if _view:
		# その時の場面: 全員その時の席に座って前を向く。カメラは投票の画面のまま(動かさない)
		_view.set_prank_scene(true)
		_view.set_prank_item_behind(state, -1)
		_view.set_vote_pair(-1)
		for a in state.actors:
			_view.set_prank_look(a.id, false)
			_view.set_prank_gesture(a.id, "")
	_build_ui()
	if _fakes.is_empty():
		# (ニセが1つも出なかったときは、2つ目の見出しから)
		_start_team()
	else:
		_card.set_title(tr("蜃気楼で落とされた人は…"))
		_card.play_intro()


func _id_at_seat(seat: int) -> int:
	if seat < 0 or seat >= _state.round_lineup.size():
		return -1
	return int(_state.round_lineup[seat])


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 12)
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
	# 名札(全員。足もと。自分は「(あなた)」、鬼は「(鬼)」つきで赤)
	for a in _state.actors:
		if a.id != _state.oni_id and not (a.id in _state.round_lineup):
			continue
		var pill := UiStyle.pill(_tag_text(a.id), 20, true)
		(pill.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
		if a.id == _state.oni_id:
			UiStyle.set_pill_color(pill, HeadOverlay.ONI_TAG_BG)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.visible = false
		add_child(pill)
		_tags[a.id] = pill
	_card = HeadingCard.new("", Color("7A45B8"))
	_card.z_index = 5
	add_child(_card)
	_card.settled.connect(_on_card_settled)
	_skip = _button(tr("スキップ ▶▶"), false)
	_corner(_skip, UiStyle.SAFE)
	_next = _button(tr("次へ ▶"), true)
	_next.custom_minimum_size = Vector2(200, 56)
	_corner(_next, UiStyle.SAFE + 230)
	_next.visible = false
	_wait = UiStyle.host_wait_pill()
	_wait.visible = not controller
	_skip.visible = controller
	add_child(_wait)
	for c in [_skip, _next, _wait]:
		(c as CanvasItem).z_index = 6


func _tag_text(id: int) -> String:
	var a := _state.get_actor(id)
	var n := Locale.actor_name(a.display_name) if a else "?"
	if id == _state.local_player_id:
		n += tr("(あなた)")
	if id == _state.oni_id:
		n += tr("(鬼)")
	return n


func _plain_name(id: int) -> String:
	var a := _state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


func _pop(c: Control) -> void:
	c.visible = true
	c.reset_size()
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.3, 0.3)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.12, 1.12), 0.12)
	tw.tween_property(c, "scale", Vector2.ONE, 0.08)


# --- 流れ ---

func _on_card_settled() -> void:
	if _done:
		return
	_t = 0.0
	if _step == 0:
		_step = 1
	elif _step == 2:
		_step = 3


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	match _step:
		1:
			_run_fakes()
		3:
			if _t >= T_AFTER_LINE:
				_wait_next()
	_update_shells()
	_layout()


## ニセの落とし物 → 1人ずつスポットライトと名前
func _run_fakes() -> void:
	if _t >= T_SHELL and _shells.is_empty() and _view:
		for f in _fakes:
			var n := _view.make_item_copy()
			n.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.2), _item_pos(int(f["seat"])))
			_shells.append({"node": n, "seat": int(f["seat"]), "id": int(f["id"]), "t0": _t})
		AudioDirector.sfx("vote_don", -8.0)
	while _spot_k < _fakes.size() and _t >= T_SPOT + float(_spot_k) * SPOT_GAP:
		_spotlight(int(_fakes[_spot_k]["id"]))
		_spot_k += 1
	if _t >= T_SPOT + float(_fakes.size() - 1) * SPOT_GAP + T_AFTER_SPOT:
		_start_team()


func _item_pos(seat: int) -> Vector3:
	var a := _state.seat_angle(seat)
	return Vector3(sin(a), 0.0, cos(a)) * GameConfig.DROP_RADIUS


## ニセはずっとゆらゆら(出るときはポンと大きくなる)
func _update_shells() -> void:
	for sh in _shells:
		var n: Node3D = sh["node"]
		if not is_instance_valid(n):
			continue
		var k := clampf((_t - float(sh["t0"])) / 0.3, 0.0, 1.0) if _step == 1 else 1.0
		var grow := 0.2 + 0.8 * (1.0 - pow(1.0 - k, 3.0))
		var ph := float(sh["seat"]) * 1.7
		var sway := sin(Time.get_ticks_msec() * 0.006 + ph)
		var base := _item_pos(int(sh["seat"]))
		n.transform = Transform3D(Basis(Vector3.UP, sway * 0.35).rotated(Vector3.FORWARD, sway * 0.12).scaled(Vector3.ONE * ITEM_SCALE * grow),
				base + Vector3(sway * 0.08, 0.04 + absf(sway) * 0.05, 0.0))


## 足もとがパッと光って、頭の上に大きく名前
func _spotlight(id: int) -> void:
	if _view == null:
		return
	var foot := _view.actor_point(id, 0.0)
	var spot := Node3D.new()
	_view.add_child(spot)
	spot.global_position = Vector3(foot.x, 0.02, foot.z)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.8
	dm.bottom_radius = 0.8
	dm.height = 0.02
	disc.mesh = dm
	disc.material_override = _glow_mat(0.8)
	spot.add_child(disc)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.15
	cm.bottom_radius = 0.8
	cm.height = 4.0
	cm.cap_top = false
	cm.cap_bottom = false
	cone.mesh = cm
	cone.position.y = 2.0
	cone.material_override = _glow_mat(0.22)
	spot.add_child(cone)
	spot.scale = Vector3(0.2, 1.0, 0.2)
	spot.create_tween().tween_property(spot, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spots.append(spot)
	var l := _big_label(tr("%s!") % _plain_name(id), 56, Color("C2412F"))
	l.set_meta("who", id)
	l.z_index = 4
	add_child(l)
	_names.append(l)
	_place_name(l)
	_pop(l)
	AudioDirector.sfx("jajaan", -8.0)


func _glow_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(SPOT_COLOR, alpha)
	return m


## 見出し2「蜃気楼を見ていたのは…?!」: スポットライト・名前・ニセを消して、正面からの構図に切りかえ、蜃気楼チームだけを並べる
func _start_team() -> void:
	_step = 2
	_t = 0.0
	_free_3d()
	for l in _names:
		(l as Control).queue_free()
	_names.clear()
	_card.set_title(tr("蜃気楼を見ていたのは…?!"))
	_card.play_intro()
	_line_up()


## 蜃気楼チームだけが横1列に、正面(カメラ)を向いて立つ。ほかの人(真実チーム・鬼)は隠す。
## カメラは、今の投票のカメラと同じ横の向きから、表彰台の場面のような正面の構図へ
func _line_up() -> void:
	var cam := get_viewport().get_camera_3d()
	if _view == null or cam == null or _team.is_empty():
		return
	var f := -cam.global_transform.basis.z
	var fh := Vector3(f.x, 0.0, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector3(0, 0, -1)
	var rh := Vector3(-fh.z, 0.0, fh.x)
	var n := _team.size()
	# 間隔: 名札どうしが重ならない幅(正面のカメラでの 1m のピクセルで決める。広すぎるときは LINE_SPACING の1.6倍まで)
	var tag_w := 0.0
	for id in _team:
		tag_w = maxf(tag_w, (_tags[int(id)] as Control).get_combined_minimum_size().x if _tags.has(int(id)) else 120.0)
	var sp := LINE_SPACING
	var center := Vector3.ZERO
	var t := _view.front_cam_transform(center, fh, float(n - 1) * sp)
	for k in 3:
		var px := _px_per_m(t, center, rh)
		sp = clampf((tag_w + LINE_TAG_GAP) / maxf(px, 1.0), LINE_SPACING, LINE_SPACING * 1.6)
		t = _view.front_cam_transform(center, fh, float(n - 1) * sp)
	# (画面の左にいた人から左に)
	var order := _team.duplicate()
	order.sort_custom(func(a, b): return _view.actor_point(int(a), 0.0).dot(rh) < _view.actor_point(int(b), 0.0).dot(rh))
	var yaw := atan2(fh.x, fh.z)
	var faces := {}
	for i in n:
		var id := int(order[i])
		_view.set_prank_lineup(id, center + rh * (float(i) - float(n - 1) * 0.5) * sp, yaw, "idle")
		faces[id] = CharacterModel.LOSE
	_view.set_reveal_faces(faces)
	_view.set_actors_only(_team)
	_view.set_vote_front_cam(true, t, FRONT_CAM_TIME)
	for id in _tags:
		if not (int(id) in _team):
			(_tags[id] as Control).set_meta("off", true)
	AudioDirector.sfx("vote_pon", -6.0)


## カメラ t で、center の横 1m が画面で何ピクセルか
func _px_per_m(t: Transform3D, center: Vector3, rh: Vector3) -> float:
	var vp := _vp()
	var vfov := deg_to_rad(get_viewport().get_camera_3d().fov)
	var dist := t.origin.distance_to(center + Vector3(0, WorldView.FRONT_CAM_LOOK_H, 0))
	return vp.y / (2.0 * dist * tan(vfov / 2.0)) * rh.length()


func _wait_next() -> void:
	if _waiting_next:
		return
	_waiting_next = true
	if controller:
		_next.visible = true
		_pop(_next)


# --- 画面の上の文字 ---

func _layout() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return
	var vp := _vp()
	var area := Rect2(4.0, 8.0, vp.x - 8.0, vp.y - 12.0)
	for id in _tags:
		var pill: Control = _tags[id]
		var foot := _view.actor_point(int(id), 0.0)
		if pill.get_meta("off", false) or cam.is_position_behind(foot):
			pill.visible = false
			continue
		pill.visible = true
		pill.reset_size()
		var sp := cam.unproject_position(foot)
		var pr := BubbleLayout.clamp_into(Rect2(Vector2(sp.x - pill.size.x * 0.5, sp.y + 4.0), pill.size), area)
		for b in [_skip, _next, _wait]:
			var br := (b as Control).get_global_rect().grow(4.0)
			if (b as Control).visible and pr.intersects(br):
				pr.position.y = br.position.y - pr.size.y - 2.0
		pill.position = pr.position.floor()
	# (並んだ人の名札がとなりと重なるときは、1つおきに少し下へ)
	var ids := _tags.keys().filter(func(i) -> bool: return (_tags[i] as Control).visible)
	ids.sort_custom(func(a, b) -> bool: return (_tags[a] as Control).position.x < (_tags[b] as Control).position.x)
	for i in range(1, ids.size()):
		var a: Control = _tags[ids[i - 1]]
		var b: Control = _tags[ids[i]]
		if Rect2(a.position, a.size).intersects(Rect2(b.position, b.size)):
			b.position.y = a.position.y + a.size.y + 2.0
	for l in _names:
		_place_name(l)


## 大きな名前: その人の頭のすぐ上
func _place_name(l: Label) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _view == null:
		return
	var id := int(l.get_meta("who"))
	var hp := _view.actor_head_point(id)
	if cam.is_position_behind(hp):
		return
	var h := cam.unproject_position(hp)
	l.reset_size()
	var vp := _vp()
	var r := Rect2(Vector2(h.x - l.size.x * 0.5, h.y - l.size.y - 4.0), l.size)
	l.position = BubbleLayout.clamp_into(r, Rect2(4.0, 8.0, vp.x - 8.0, vp.y - 12.0)).position.floor()


## いまの画面のスタンプの場所(テスト用。蜃気楼のネタばらしにはスタンプは出さない)
func stamp_layout() -> Array:
	return []


## 終わりで「次へ ▶」を待っているか
func waiting_next() -> bool:
	return _waiting_next and not _done


## 今見せている件(蜃気楼は1つだけ)
func step() -> int:
	return 0


## 参加者: ホストに合わせる(蜃気楼は途中の件がないので何もしない。ホストが終えると全員の画面から消える)
func follow(_target: int) -> void:
	pass


# --- ボタン・終わり ---

## 「次へ ▶」(ホスト・ひとり): 終わりで押すと閉じる(途中なら何もしない)
func advance() -> void:
	if _done or not _waiting_next or not controller:
		return
	_finish()


## スキップ(ホスト・ひとり): 全部とばす
func skip() -> void:
	if controller:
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


func _cleanup() -> void:
	for c in get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false
	_free_3d()
	_restore_view()


func _free_3d() -> void:
	for sh in _shells:
		if is_instance_valid(sh["node"]):
			(sh["node"] as Node3D).queue_free()
	_shells.clear()
	for s in _spots:
		if is_instance_valid(s):
			(s as Node3D).queue_free()
	_spots.clear()


func _restore_view() -> void:
	if _view == null or not is_instance_valid(_view):
		return
	_view.set_reveal_faces({})
	_view.set_actors_only([])
	_view.set_vote_front_cam(false, Transform3D.IDENTITY, 0.0)
	_view.set_prank_scene(false)
	_view.set_vote_pair(-1)


func _exit_tree() -> void:
	if not _done:
		_free_3d()
		_restore_view()
