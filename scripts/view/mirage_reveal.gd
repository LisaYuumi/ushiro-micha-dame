class_name MirageReveal
extends CanvasLayer
## 蜃気楼のネタばらし: 輪の全体が見える上からの1つの構図(投票の画面のカメラのまま。ネタばらしの間は動かさない)で、1つずつ順番に見せる。
## 蜃気楼のラウンドの投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に(いたずらっ子の回想と同じ流れ・同じ待ち方)。
## 1. 見出し「蜃気楼で落とされた人は…」を、中央にカードで大きく出してから左上へ(HeadingCard)
## 2. ニセの落とし物が見えていた席の人のうしろに、ニセの落とし物をゆらゆらさせて出す
## 3. その人の足もとがパッと光って(スポットライト)、頭の上に大きく名前(「dog!」)。ニセが2つなら1人ずつ
## 4. 見出し「蜃気楼を見ていたのは…?!」を、中央にカードで出してから左上へ
## 5. 表彰台の場面のように、蜃気楼チームの人だけが輪のまん中の手前に歩いて並ぶ(カメラのほうを向いて、ちょっと残念そうな顔)。
##    真実チームの人と鬼は並ばない(座ったまま・立ったまま)。全員に名札(鬼は「(鬼)」つきで赤)
## 6. 止まって「次へ ▶」を待つ。「スキップ ▶▶」でいつでも全部とばす(どちらも自分の画面だけ。ボタンは右下)
## 終わったら finished(オンラインでは、全員が見終わるか PRANK_REVEAL_WAIT_MAX 秒たったら、ルールを動かす人が次へ進める)
## (前の「再現VTR」(目線のカメラ)と、全員が1列に並ぶチーム分けはやめた。カメラが近すぎて分かりにくかった)

signal finished

## 落とし物を少し大きく(上からでも見えるように)
const ITEM_SCALE := 1.6
## 1人ずつのスポットライトの間かく・最初のスポットライトまで・見出しの切りかえまでの間(秒)
const T_SHELL := 0.2
const T_SPOT := 1.0
const SPOT_GAP := 1.7
const T_AFTER_SPOT := 1.2
## 蜃気楼チームが歩いて並ぶ時間(秒)と、並ぶ間隔・輪のまん中から手前へ出る距離(m)
const WALK_TIME := 1.3
const LINE_SPACING := 0.85
const LINE_FRONT := 0.35
## 並んだ人の名札のあいだ(ピクセル)・並ぶ列の幅の上限(m。輪の内側(席のない所)に収まる幅)
const LINE_TAG_GAP := 14.0
const LINE_MAX_W := 3.4
const LINE_MAX_SP := 1.0
const LINE_ZIG := 0.55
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
## 並ぶ人: id -> {"from", "to", "yaw"}
var _walk := {}

var _card: HeadingCard
var _skip: Button
var _next: Button
var _wait: Label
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
	_wait = _big_label(tr("みんなを待っています…"), 24, GameConfig.COLOR_INK)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_wait.position = Vector2(UiStyle.SAFE, vp.y - 60)
	_wait.size = Vector2(vp.x * 0.5, 40)
	_wait.visible = false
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
		_start_walk()


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	match _step:
		1:
			_run_fakes()
		3:
			_run_walk()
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


## 見出し2「蜃気楼を見ていたのは…?!」(スポットライトと名前は消す。ニセはそのまま)
func _start_team() -> void:
	_step = 2
	_t = 0.0
	for s in _spots:
		if is_instance_valid(s):
			(s as Node3D).queue_free()
	_spots.clear()
	for l in _names:
		(l as Control).queue_free()
	_names.clear()
	_card.set_title(tr("蜃気楼を見ていたのは…?!"))
	_card.play_intro()


## 蜃気楼チームだけが、輪のまん中の手前(カメラのほう)へ歩いて1列に並ぶ
func _start_walk() -> void:
	var cam := get_viewport().get_camera_3d()
	if _view == null or cam == null or _team.is_empty():
		_wait_next()
		return
	var f := -cam.global_transform.basis.z
	var fh := Vector3(f.x, 0.0, f.z).normalized()
	var rh := cam.global_transform.basis.x
	rh = Vector3(rh.x, 0.0, rh.z).normalized()
	var center := -fh * LINE_FRONT
	var n := _team.size()
	# 間隔: 輪の内側(席のない所)に収まるように狭め(LINE_SPACING〜LINE_MAX_SP)。名札が入りきらないときは、
	# 1人おきに少し手前(LINE_ZIG)に立たせて、名札を上下にずらす(列は表彰台のように、ジグザグの2段)
	var tag_w := 0.0
	for id in _team:
		tag_w = maxf(tag_w, (_tags[int(id)] as Control).get_combined_minimum_size().x if _tags.has(int(id)) else 120.0)
	var px_per_m := (cam.unproject_position(center + rh) - cam.unproject_position(center)).length()
	var sp := clampf((tag_w + LINE_TAG_GAP) / maxf(px_per_m, 1.0), LINE_SPACING, LINE_MAX_SP)
	sp = minf(sp, LINE_MAX_W / maxf(n - 1, 1))
	var zig := (tag_w + LINE_TAG_GAP) / maxf(px_per_m, 1.0) > sp
	# (歩く道が交差しないように、画面の左にいる人から左に並べる)
	var order := _team.duplicate()
	order.sort_custom(func(a, b): return _view.actor_point(int(a), 0.0).dot(rh) < _view.actor_point(int(b), 0.0).dot(rh))
	var yaw := atan2(fh.x, fh.z)
	var faces := {}
	for i in n:
		var id := int(order[i])
		var to := center + rh * (float(i) - float(n - 1) * 0.5) * sp
		if zig and i % 2 == 1:
			to -= fh * LINE_ZIG
		_walk[id] = {"from": _view.actor_point(id, 0.0), "to": to, "yaw": yaw}
		faces[id] = CharacterModel.LOSE
	_view.set_reveal_faces(faces)
	AudioDirector.sfx("vote_pon", -6.0)


func _run_walk() -> void:
	if _view == null:
		return
	var k := clampf(_t / WALK_TIME, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	for id in _walk:
		var w: Dictionary = _walk[id]
		var from: Vector3 = w["from"]
		var to: Vector3 = w["to"]
		var d := to - from
		var yaw: float = w["yaw"] if k >= 1.0 or d.length() < 0.05 else atan2(-d.x, -d.z)
		_view.set_prank_lineup(int(id), from.lerp(to, e), yaw, "walk" if k < 1.0 else "idle")
	if _t >= WALK_TIME + 0.4:
		_wait_next()


func _wait_next() -> void:
	if _waiting_next:
		return
	_waiting_next = true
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
		if cam.is_position_behind(foot):
			pill.visible = false
			continue
		pill.visible = true
		pill.reset_size()
		var sp := cam.unproject_position(foot)
		var pr := BubbleLayout.clamp_into(Rect2(Vector2(sp.x - pill.size.x * 0.5, sp.y + 4.0), pill.size), area)
		for b in [_skip, _next]:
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


## 終わりで「次へ ▶」を待っているか(テスト用)
func waiting_next() -> bool:
	return _waiting_next


# --- ボタン・終わり ---

## 「次へ ▶」: 終わりで押すと閉じる(途中なら何もしない)
func advance() -> void:
	if _done or not _waiting_next:
		return
	_finish()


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
	for c in get_children():
		if c != _wait and c is CanvasItem:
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
	_view.set_prank_scene(false)
	_view.set_vote_pair(-1)


func _exit_tree() -> void:
	if not _done:
		_free_3d()
		_restore_view()
