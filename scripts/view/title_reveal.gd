class_name TitleReveal
extends CanvasLayer
## 試合の終わりの演出(手下の発表のあと)。同じ教室の中でカメラが動いて、場面をつなぐ(黒や白の画面は挟まない。
## 白いフラッシュは記念写真の1回だけ)。みんなの画面で同じ流れ(順位と称号はホストが決めて match_over で届く)。
##   1. 試合終了: 照明が少し落ちて「試合終了!」。みんなが立ち上がって表彰台のまわりへ歩いて集まる
##   2. 表彰台: 3位 → 2位 → 1位の順に台に上がり、点数が0から数え上がる。1位で紙ふぶきとファンファーレ、1位は喜ぶ。
##      4位からは、下に名前と点数を並べる。自分は色と枠で分かる
##   3. 「そして…称号発表!」(カメラが少し引く。称号がなければ、とばして記念写真へ)
##   4. 称号を1人ずつ(最大3人。最後がオチ): カメラがその人へすーっと動いて寄る(スポットライトも移る)。
##      名前を大きく → ドラムロール(最後だけ長め)→ カードがくるっと回って称号(いい称号は金色とファンファーレ、
##      笑える称号は紫とガーン)→ 理由を大きく1行
##   5. 記念写真: みんなが横に並ぶ →「はい、チーズ!」→ パシャッ(白いフラッシュ)。称号のバッジは頭のすぐ上、
##      名前と順位・点数は足もと。ルーム主には「新しい試合へ」。この画面のまま止まる(スクショ・撮影用)
## 場面の文字は、前の文字が消えてから次を出す。画面をタップ(またはスペースキー)すると次の場面へ早送り。
## ルーム主の「スキップ」は、全員が記念写真へ(main がお知らせで送る)。見た目だけ(状態は変えない)
## オンライン: タップの早送りと「スキップ」はホストだけ(advanced で場面の番号を出し、参加者の画面は follow でそこへとぶ)。
## 参加者の画面には、記念写真までの間、右下に小さく「ホストが進めるのを待っています…」

signal next_pressed
## 次の舞台を変えた(ルーム主・ひとりのとき。"classroom" / "beach" / "night" / "random")
signal stage_changed(choice: String)
## 「ロビーにもどる」(ひとりのとき)
signal lobby_pressed
## ルーム主が「スキップ」を押した(main が全員に送る)
signal skip_pressed
## ホスト(ひとりのときも)がタップで次の場面へ早送りした(場面の番号 pos())
signal advanced(pos: int)
## 次の試合のラウンド数を変えた(ルーム主・ひとりのとき)
signal rounds_changed(n: int)
## 「鬼やりたい!🙋」(ひとりのときは「最初に鬼をやる」)を押した
signal oni_want_pressed

## 場面の長さ(秒)。全体で30秒くらい
const END_TIME := 2.4
const PODIUM_STEP_AT := [0.3, 1.5, 2.7]    # 3位・2位・1位が台に上がる
const PODIUM_TIME := 6.0                   # (1位のあと、紙ふぶきが落ちきるまで)
const COUNT_TIME := 0.8                    # 点数が数え上がる時間
const INTRO_TIME := 1.7
const AWARD_NAME_AT := 0.35
const AWARD_ROLL := 1.0                    # ドラムロール
const AWARD_ROLL_LAST := 2.0               # 最後の称号だけ長め
const AWARD_AFTER := 2.0                   # カードが出てから次まで
const CHEESE_AT := 1.3
const FLASH_AT := 2.3

const COLOR_GOLD := Color("F6C945")
const COLOR_GOLD_DARK := Color("B07A10")
const COLOR_FUNNY := Color("6E56A8")
const COLOR_TITLE := Color("7A3FB8")
## 称号のない人のポーズ(順番に。全員が同じ棒立ちにならないように)
## 記念写真で、称号のない人(1位でない人)のポーズ(大きなポーズの cheer は1位だけ)
const OTHER_GESTURES := ["peace", "wave", "", "peace", "wave", "", "peace", "wave", "", "peace"]

const DIM_SHADER := """
shader_type canvas_item;
uniform float dim = 0.0;
uniform vec2 size = vec2(1.0);
uniform vec3 hole = vec3(-1000.0, -1000.0, 1.0);
void fragment() {
	vec2 px = UV * size;
	float d = distance(px, hole.xy);
	float lit = 1.0 - smoothstep(hole.z * 0.55, hole.z, d);
	COLOR = vec4(0.02, 0.02, 0.06, dim * (1.0 - lit));
}
"""

var _view: WorldView
var _state: GameState
var _rows: Array = []
var _awards: Array = []
var _next_label := ""
var _footer_text := ""
var _is_host := false
## 場面: "end" / "podium" / "intro" / "award" / "photo"
var _scene := ""
var _award_i := -1
## 参加者: ホストが決めた称号がまだ届いていない(届くまで「試合終了!」の場面から先へ進まない。set_awards で届く)
var awards_pending := false
## 紹介した称号の文字・今のカードを出したときの _st・参加者が追いかけるときにカードを見せるいちばん短い時間
var _introduced: Array = []
var _card_at_st := 0.0
const FOLLOW_CARD_MIN := 0.8
var _st := 0.0
var _steps_done := 0
var _photo := false
var _flashed := false

var _dim: ColorRect
var _mat: ShaderMaterial
var _fx: Control
var _banner: Label
var _card: PanelContainer
var _card_style: StyleBoxFlat
var _card_title: Label
var _award_name: Label
var _reason: Label
var _podium_ui: Control
var _podium_tags := {}
var _photo_ui: Control
## 記念写真の名札の中の称号・名前の文字(id -> Label)と、名札の幅
var _tag_titles := {}
var _tag_names := {}
var _tag_w := 140.0
var _names := {}
var _next_button: Button
var _skip_button: Button
## 3D の画面(カメラ・キャラの並び)を動かすか(撮影モードの4K保存用の写しは false)
var controls_view := true


## rows: 順位の高い順に {"title_id", "name", "color", "score", "mark", "me"}。awards: Titles.decide の配列(発表する順)。
## next_label が "" ならボタンを出さず footer の案内だけ(ルーム主でない人)。instant = true なら演出なしで記念写真
func setup(view: WorldView, state: GameState, rows: Array, awards: Array, next_label: String, footer: String,
		instant: bool = false) -> void:
	layer = 3
	_view = view
	_state = state
	_rows = rows
	_awards = awards
	_next_label = next_label
	_footer_text = footer
	_is_host = next_label != ""
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = DIM_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_dim.material = _mat
	add_child(_dim)
	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_banner = _big_label("", 92, COLOR_GOLD)
	_banner.visible = false
	add_child(_banner)
	_award_name = _big_label("", 56, Color.WHITE)
	_award_name.visible = false
	add_child(_award_name)
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_style = UiStyle.box(COLOR_GOLD, true, 30, 6)
	_card_style.shadow_offset = Vector2(8, 10)
	_card_style.set_content_margin_all(26)
	_card.add_theme_stylebox_override("panel", _card_style)
	_card.visible = false
	add_child(_card)
	_card_title = _big_label("", 76, Color.WHITE)
	_card.add_child(_card_title)
	_reason = _big_label("", 42, Color.WHITE)
	_reason.visible = false
	add_child(_reason)
	# ルーム主だけ: 「スキップ」(全員が記念写真へ)
	if _is_host and not instant:
		_skip_button = Button.new()
		_skip_button.text = tr("スキップ ▶▶")
		_skip_button.focus_mode = Control.FOCUS_NONE
		UiStyle.button(_skip_button, false, 20)
		_skip_button.anchor_left = 1.0
		_skip_button.anchor_right = 1.0
		_skip_button.offset_left = -UiStyle.SAFE - 170
		_skip_button.offset_right = -UiStyle.SAFE
		_skip_button.offset_top = 14
		_skip_button.offset_bottom = 62
		_skip_button.pressed.connect(func() -> void:
			AudioDirector.click()
			skip_pressed.emit())
		add_child(_skip_button)
	# オンラインの参加者: ボタンの代わりに右下の小さな文字(記念写真になったら消す)
	if not _is_host and not instant:
		_host_wait = UiStyle.host_wait_pill()
		add_child(_host_wait)
	if instant:
		_enter("photo", true)
	else:
		_enter("end")


var _host_wait: Control


## 今の場面の番号(試合終了 0・表彰台 1・称号発表 2・称号 3〜・記念写真・撮ったあと)。ホストに合わせるのに使う
func pos() -> int:
	match _scene:
		"end":
			return 0
		"podium":
			return 1
		"intro":
			return 2
		"award":
			return 3 + _award_i
	return photo_pos() + (1 if _flashed else 0)


## 参加者: ホストが決めた称号が届いた(届くまでは「試合終了!」のまま待っている)
func set_awards(awards: Array) -> void:
	_awards = awards
	awards_pending = false
	if _skip_wanted:
		_skip_wanted = false
		jump_to_photo()


var _skip_wanted := false


## 記念写真の場面の番号
func photo_pos() -> int:
	return 3 + _awards.size()


## 参加者: ホストが進めた場面まで、すぐとぶ(自分の画面の方が先なら何もしない)
## (称号は、ホストより遅れていても1つずつカードを見せてから次へ: 紹介しないまま記念写真に出る称号を作らない)
func follow(target: int) -> void:
	# (称号がまだ届いていなければ、「試合終了!」のまま待つ: 称号の数で場面の番号が変わるので、先へ進むと称号発表を飛ばしてしまう)
	if awards_pending:
		return
	var guard := 0
	while pos() < target and guard < 32:
		guard += 1
		if _scene == "award":
			if not _card.visible:
				_reveal_card_now()
				return
			if _st - _card_at_st < FOLLOW_CARD_MIN:
				return
		advance()


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", GameConfig.COLOR_INK)
	l.add_theme_constant_override("outline_size", maxi(6, size / 8))
	return l


## 記念写真まで来たか
func is_done() -> bool:
	return _photo


## 今の場面(テスト用)
func scene() -> String:
	return _scene


## 次の場面へ早送り(タップ・スペースキー)
func advance() -> void:
	if awards_pending and _scene == "end":
		return
	match _scene:
		"end":
			_enter("podium")
		"podium":
			_finish_podium()
			_enter("intro" if not _awards.is_empty() else "photo")
		"intro":
			_award_i = 0
			_enter("award")
		"award":
			# カードがまだなら、まずカードを出す(タップでドラムロールを早送りしても、称号は飛ばさない)
			if not _card.visible:
				_reveal_card_now()
				return
			if _award_i + 1 < _awards.size():
				_award_i += 1
				_enter("award")
			else:
				_enter("photo")
		"photo":
			if not _flashed:
				_take_photo()


## 記念写真まで飛ばす(ルーム主の「スキップ」)
func jump_to_photo() -> void:
	# (称号がまだ届いていなければ、届いてから記念写真へ: 記念写真の名札に称号を出すため)
	if awards_pending:
		_skip_wanted = true
		return
	if _scene == "photo":
		if not _flashed:
			_take_photo()
		return
	if _scene == "podium" or _scene == "end":
		_finish_podium()
	_enter("photo")


func _enter(scene: String, instant := false) -> void:
	_scene = scene
	_st = 0.0
	_hide_texts()
	match scene:
		"end":
			# 照明を少し落として「試合終了!」。みんなが立ち上がって表彰台のまわりへ
			_show_banner(tr("試合終了!"), Color.WHITE)
			AudioDirector.sfx("match_end", -4.0)
			if controls_view:
				_view.ceremony_gather(_ranked(), _places())
		"podium":
			_build_podium_ui()
		"intro":
			if controls_view:
				_view.ceremony_view("wide")
			_show_banner(tr("そして…称号発表!"), COLOR_GOLD)
			AudioDirector.sfx("vote_don", -3.0)
		"award":
			_focus(_award_i)
		"photo":
			_start_photo(instant)


func _hide_texts() -> void:
	_banner.visible = false
	_card.visible = false
	_reason.visible = false
	_award_name.visible = false
	if _podium_ui and is_instance_valid(_podium_ui):
		_podium_ui.queue_free()
	_podium_ui = null
	# (台の前面の札は、そのあとの場面でも台に残す。数え上げの途中なら最後の点数に)
	for id in _podium_tags:
		var pl: Dictionary = _podium_tags[id]["plate"]
		if not pl.is_empty() and is_instance_valid(pl["score"]) and float(_podium_tags[id]["start"]) >= 0.0:
			(pl["score"] as Label3D).text = tr("%d点") % int(_podium_tags[id]["score"])
	_podium_tags.clear()


func _show_banner(text: String, color: Color) -> void:
	_banner.text = text
	UiStyle.set_font_color(_banner, color)
	_banner.visible = true
	_place_center(_banner, 0.32)
	_pop(_banner, 0.4)


func _process(delta: float) -> void:
	_st += delta
	_refresh_stage()
	_refresh_extras()
	match _scene:
		"end":
			if _st >= END_TIME and not awards_pending:
				_enter("podium")
		"podium":
			while _steps_done < _podium_steps().size() and _st >= _step_at(_steps_done):
				_step_up(_steps_done)
			if _st >= PODIUM_TIME:
				_enter("intro" if not _awards.is_empty() else "photo")
		"intro":
			if _st >= INTRO_TIME:
				_award_i = 0
				_enter("award")
		"award":
			_update_award()
		"photo":
			if not _flashed and _st >= CHEESE_AT and not _banner.visible:
				_show_banner(tr("はい、チーズ!"), Color.WHITE)
			if not _flashed and _st >= FLASH_AT:
				_take_photo()
	_update_podium_ui()
	_update_dim()
	if _photo:
		_update_photo_ui()
		if _foot and is_instance_valid(_foot) and not _foot.visible:
			_foot_wait -= delta
			if _foot_wait <= 0.0:
				_foot.visible = true
				_foot.create_tween().tween_property(_foot, "modulate:a", 1.0, 0.35)
	_fx.queue_redraw()


# --- 表彰台 ---

func _ranked() -> Array:
	return _rows.map(func(r): return int(r["title_id"]))


## id -> 順位(同じ点数なら同じ順位。次の順位はつめる: 1位・2位・2位・3位…。GameState.dense_ranks)
func _places() -> Dictionary:
	var out := {}
	for i in _rows.size():
		out[int(_rows[i]["title_id"])] = int(_rows[i].get("place", i + 1))
	return out


## 台に上がる順: 3位の台 → 2位の台 → 1位の台(同じ順位の人は同じときに、同じ台へ)。だれもいない台はとばす
func _podium_steps() -> Array:
	var steps := []
	for g in [2, 1, 0]:
		var ids := []
		for r in _rows:
			if int(r.get("place", 99)) == g + 1:
				ids.append(int(r["title_id"]))
		if not ids.is_empty():
			steps.append({"place": g + 1, "ids": ids})
	return steps


## 台に上がる(i: 何番目の段。最後が1位)
func _step_up(i: int) -> void:
	_steps_done = i + 1
	var steps := _podium_steps()
	if i >= steps.size():
		return
	var st: Dictionary = steps[i]
	for id in st["ids"]:
		if controls_view:
			_view.ceremony_step_up(int(id))
		if _podium_tags.has(int(id)):
			var tag: Dictionary = _podium_tags[int(id)]
			tag["start"] = _st
			var pl: Dictionary = tag["plate"]
			if not pl.is_empty():
				(pl["root"] as Node3D).visible = true
				(pl["score"] as Label3D).text = tr("%d点") % 0
	if int(st["place"]) == 1:
		# 1位: 紙ふぶきとファンファーレ。喜ぶ
		AudioDirector.sfx("jajaan", -2.0)
		_confetti()
		if controls_view:
			for id in st["ids"]:
				_view.ceremony_set_face(int(id), CharacterModel.WIN, "cheer")
	else:
		AudioDirector.sfx("title_pon", -4.0)


## i 番目の段が台に上がる時間(1位がいつも最後の時間になるように、段が少ないときは後ろからつめる)
func _step_at(i: int) -> float:
	var n := _podium_steps().size()
	return PODIUM_STEP_AT[clampi(PODIUM_STEP_AT.size() - n + i, 0, PODIUM_STEP_AT.size() - 1)]


## 表彰台をとばしたとき: まだ上がっていない人も台に上げる
func _finish_podium() -> void:
	while _steps_done < _podium_steps().size():
		_step_up(_steps_done)


## 表彰台の文字: 1〜3位は、乗っている台の前面の札(その人の真下)に名前と点数(0から数え上がる。WorldView.podium_plate)。
## 4位からは画面の下に並べる。自分は札の色と枠で分かる
func _build_podium_ui() -> void:
	_podium_ui = Control.new()
	_podium_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_podium_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_podium_ui)
	var vp := get_viewport().get_visible_rect().size
	var listed := []
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var place := int(r.get("place", i + 1))
		if place > 3:
			listed.append(r)
			continue
		var id := int(r["title_id"])
		_podium_tags[id] = {"plate": _view.podium_plate(id) if _view else {}, "score": int(r["score"]), "start": -1.0,
				"rank": place - 1}
	if not listed.is_empty():
		# 4位からは、下に1列に並べる(読みやすい大きさ。入りきらないときだけ少し小さく)
		var flow := HBoxContainer.new()
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_theme_constant_override("separation", 12)
		var fs := 30 if listed.size() <= 5 else 26
		var pills := []
		for r in listed:
			var p := _pill(r, fs, fs)
			(p.get_meta("score_label") as Label).text = "%s  %s" % [str(r.get("mark", "")), tr("%d点") % int(r["score"])]
			flow.add_child(p)
			pills.append(p)
		_podium_ui.add_child(flow)
		flow.reset_size()
		while flow.get_combined_minimum_size().x > vp.x - 24.0 and fs > 16:
			fs -= 2
			for p in pills:
				var row: Control = (p as Control).get_child(0)
				for c in row.get_children():
					if c is Label:
						(c as Label).add_theme_font_size_override("font_size", fs)
			flow.reset_size()
		flow.size = flow.get_combined_minimum_size()
		flow.position = Vector2((vp.x - flow.size.x) / 2.0, vp.y - flow.size.y - 18.0)


## 名前と点数の札(自分はオレンジの枠と黄色)
func _pill(r: Dictionary, name_size: int, score_size: int) -> PanelContainer:
	var me: bool = r.get("me", false)
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := UiStyle.box(Color("FFF1B8") if me else Color.WHITE, true, 14, 4 if me else 3)
	st.border_color = GameConfig.COLOR_ACCENT if me else r["color"]
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var dot := UiStyle.dot(r["color"], 18)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var nl := UiStyle.label(str(r["name"]), name_size, GameConfig.COLOR_INK)
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(nl)
	var sl := UiStyle.label(tr("%d点") % 0, score_size, GameConfig.COLOR_ACCENT.darkened(0.25))
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(sl)
	p.set_meta("score_label", sl)
	return p


## 台の前面の札の点数を、0から数え上げる(札の場所は台に固定。動かない)
func _update_podium_ui() -> void:
	for id in _podium_tags:
		var tag: Dictionary = _podium_tags[id]
		var pl: Dictionary = tag["plate"]
		if float(tag["start"]) < 0.0 or pl.is_empty() or not is_instance_valid(pl["score"]):
			continue
		var k := clampf((_st - float(tag["start"])) / COUNT_TIME, 0.0, 1.0)
		(pl["score"] as Label3D).text = tr("%d点") % roundi(float(tag["score"]) * k)


func _confetti() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 120
	p.lifetime = 2.6
	p.explosiveness = 0.85
	var vp := get_viewport().get_visible_rect().size
	p.position = Vector2(vp.x / 2.0, -20)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(vp.x / 2.0, 10)
	p.direction = Vector2(0, 1)
	p.spread = 35.0
	p.gravity = Vector2(0, 420)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 320.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 8.0
	p.scale_amount_max = 14.0
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("EE6A4D"), Color("F2C14E"), Color("6DB58A"), Color("5B8FD9"), Color("B07CF0"), Color("EF8FB0")])
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	p.color_initial_ramp = g
	add_child(p)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)


# --- 称号 ---

## その人へカメラを動かす(スポットライトも移る)
func _focus(i: int) -> void:
	var a: Dictionary = _awards[i]
	if controls_view:
		_view.ceremony_focus(int(a["id"]), _face_of(a), false, _gesture_of(a))
	AudioDirector.sfx("drumroll", -8.0)


## ドラムロールを早送りして、今の称号のカードをすぐ出す
func _reveal_card_now() -> void:
	_st = maxf(_st, AWARD_NAME_AT + _roll_time())
	_update_award()


## 紹介した(カードを出した)称号の文字(テスト用: 記念写真の名札の称号と同じになる)
func introduced_titles() -> Array:
	return _introduced.duplicate()


## 記念写真の名札に出ている称号の文字(テスト用)
func photo_titles() -> Array:
	var out := []
	for id in _tag_titles:
		var l = _tag_titles[id]
		if l != null and is_instance_valid(l):
			out.append(str((l as Label).text))
	return out


func _roll_time() -> float:
	return AWARD_ROLL_LAST if _award_i == _awards.size() - 1 else AWARD_ROLL


func _update_award() -> void:
	var a: Dictionary = _awards[_award_i]
	var card_at := AWARD_NAME_AT + _roll_time()
	if _st >= AWARD_NAME_AT and not _award_name.visible and not _card.visible:
		# 名前を大きく
		_award_name.text = _name_of(int(a["id"]))
		_award_name.visible = true
		var vp := get_viewport().get_visible_rect().size
		UiStyle.fit(_award_name, 56, vp.x * 0.42, 26)
		_award_name.reset_size()
		_award_name.size = _award_name.get_combined_minimum_size()
		_award_name.position = Vector2(vp.x * 0.75 - _award_name.size.x / 2.0, vp.y * 0.16)
		_pop(_award_name, 0.5)
		if _award_i == _awards.size() - 1:
			# 最後はドラムロールを長めに(オチ)
			AudioDirector.sfx("drumroll", -6.0)
	if _st >= card_at and not _card.visible:
		_show_card(a)
	if _st >= card_at + 0.4 and _card.visible and not _reason.visible:
		_reason.visible = true
		_reason.modulate.a = 0.0
		_reason.create_tween().tween_property(_reason, "modulate:a", 1.0, 0.2)
	if _st >= card_at + AWARD_AFTER:
		advance()


## 大きな称号のカード(くるっと回って表が出る)と、下に理由
func _show_card(a: Dictionary) -> void:
	_card_at_st = _st
	var t := Titles.title_text(a)
	if not t in _introduced:
		_introduced.append(t)
	var good := str(a.get("tone", "good")) == "good"
	_card_title.text = Titles.title_text(a)
	UiStyle.set_font_color(_card_title, GameConfig.COLOR_INK if good else Color.WHITE)
	_card_title.add_theme_color_override("font_outline_color", Color.WHITE if good else GameConfig.COLOR_INK)
	_card_style.bg_color = COLOR_GOLD if good else COLOR_FUNNY
	_card_style.border_color = COLOR_GOLD_DARK if good else GameConfig.COLOR_INK
	_reason.text = Titles.reason_text(a)
	var vp := get_viewport().get_visible_rect().size
	var w := vp.x * 0.46
	_card.custom_minimum_size = Vector2(w, vp.y * 0.3)
	UiStyle.fit(_card_title, 76, w - 60.0, 30)
	UiStyle.fit(_reason, 42, vp.x * 0.48, 22)
	_card.reset_size()
	_card.size = _card.get_combined_minimum_size()
	var top := _award_name.position.y + _award_name.size.y + 10.0
	_card.position = Vector2(vp.x * 0.75 - _card.size.x / 2.0, top)
	_card.position.x = minf(_card.position.x, vp.x - _card.size.x - 12.0)
	_card.pivot_offset = _card.size / 2.0
	_card.visible = true
	_card.scale = Vector2(0.0, 1.0)
	_card.rotation = 0.0 if good else deg_to_rad(-3.0)
	var tw := _card.create_tween()
	tw.tween_property(_card, "scale", Vector2(1.08, 1.08), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.1)
	_reason.reset_size()
	_reason.size = _reason.get_combined_minimum_size()
	_reason.position = Vector2(clampf(_card.position.x + (_card.size.x - _reason.size.x) / 2.0, 8.0, vp.x - _reason.size.x - 12.0),
			_card.position.y + _card.size.y + 14.0)
	if good:
		AudioDirector.sfx("jajaan", -3.0)
	else:
		AudioDirector.sfx("gaan", -3.0)
	AudioDirector.sfx("title_pon", -6.0)


## 称号のポーズ(称号の表 Titles.LIST の gesture)
func _gesture_of(a: Dictionary) -> String:
	if a.has("gesture"):
		return str(a["gesture"])
	return str(Titles.find(str(a.get("title", ""))).get("gesture", "shrug"))


func _face_of(a: Dictionary) -> String:
	var f := str(a.get("face", ""))
	match f:
		"shock":
			return CharacterModel.SHOCK
		"awkward":
			return CharacterModel.AWKWARD
		"smirk":
			return CharacterModel.SMIRK
	return CharacterModel.WIN


# --- 記念写真 ---

## みんなが横に並ぶ(このあと「はい、チーズ!」→ パシャッ)。instant なら、すぐ並んで撮ったあと
func _start_photo(instant: bool) -> void:
	_photo = true
	if _host_wait and is_instance_valid(_host_wait):
		_host_wait.visible = false
	if _skip_button and is_instance_valid(_skip_button):
		_skip_button.visible = false
	var by := Titles.by_actor(_awards)
	var places := _places()
	var ranked := []
	var faces := {}
	var gestures := {}
	var other := 0
	for i in _rows.size():
		var id := int(_rows[i]["title_id"])
		ranked.append(id)
		faces[id] = _face_of(by[id]) if by.has(id) else CharacterModel.WIN
		# 1位の人(同点なら全員)だけ、大きなポーズ(両手を上げる)。ほかの人は大きなポーズにしない
		if int(places.get(id, i + 1)) == 1:
			gestures[id] = "cheer"
		elif by.has(id) and _gesture_of(by[id]) != "cheer":
			gestures[id] = _gesture_of(by[id])
		else:
			gestures[id] = str(OTHER_GESTURES[other % OTHER_GESTURES.size()])
			other += 1
	if controls_view:
		_view.ceremony_photo(ranked, faces, gestures, instant, places)
	if instant:
		_build_photo_ui()
		_flashed = true


## パシャッ: 白いフラッシュと音、記念写真の文字とボタン
func _take_photo() -> void:
	_flashed = true
	_banner.visible = false
	AudioDirector.sfx("flash_pasha", -4.0)
	var w := ColorRect.new()
	w.color = Color.WHITE
	w.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(w)
	var tw := w.create_tween()
	tw.tween_property(w, "color:a", 0.0, 0.45)
	tw.tween_callback(w.queue_free)
	_build_photo_ui()


func _build_photo_ui() -> void:
	if _photo_ui and is_instance_valid(_photo_ui):
		return
	var by := Titles.by_actor(_awards)
	_photo_ui = Control.new()
	_photo_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_photo_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_photo_ui)
	var vp := get_viewport().get_visible_rect().size
	# 写真の外(白いふちのまわりと、下のボタンの場所)と、白いふち。写真の中の大きさは、下のボタンを作ってから決める
	_photo_bg = []
	for i in 4:
		var bg := ColorRect.new()
		bg.color = PHOTO_DESK
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_photo_ui.add_child(bg)
		_photo_bg.append(bg)
	_photo_frame = Panel.new()
	var fst := StyleBoxFlat.new()
	fst.draw_center = false
	fst.border_color = Color.WHITE
	fst.set_border_width_all(int(PHOTO_FRAME))
	fst.border_width_bottom = int(PHOTO_FRAME_BOTTOM)
	fst.shadow_color = Color(0, 0, 0, 0.35)
	fst.shadow_size = 6
	_photo_frame.add_theme_stylebox_override("panel", fst)
	_photo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_ui.add_child(_photo_frame)
	# 写真の左上に小さく「うしろ見ちゃダメ! ・ 海辺 ・ 12月15日」(写真の日付の文字のような見た目)
	var d := Time.get_date_dict_from_system()
	_photo_date = UiStyle.label("%s ・ %s ・ %s" % [tr("うしろ見ちゃダメ!"), tr(Items.STAGE_NAMES.get(_state.stage, "教室")),
			tr("%d月%d日") % [d["month"], d["day"]]], 18, PHOTO_DATE_COLOR)
	_photo_date.add_theme_color_override("font_outline_color", Color(0.35, 0.1, 0.0, 0.85))
	_photo_date.add_theme_constant_override("outline_size", 5)
	_photo_date.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 足もとの名札: 上から「称号」(称号のある人だけ。金色か紫の帯)「名前」「順位・点数」
	for r in _rows:
		var id := int(r["title_id"])
		var me: bool = r.get("me", false)
		var np := PanelContainer.new()
		np.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nst := UiStyle.box(Color("FFF1B8") if me else Color.WHITE, false, 12, 4 if me else 3)
		nst.border_color = GameConfig.COLOR_ACCENT if me else r["color"]
		nst.set_content_margin_all(0)
		np.add_theme_stylebox_override("panel", nst)
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", -4)
		nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		np.add_child(nv)
		if by.has(id):
			var a: Dictionary = by[id]
			var good := str(a.get("tone", "good")) == "good"
			var band := PanelContainer.new()
			band.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bst := StyleBoxFlat.new()
			bst.bg_color = COLOR_GOLD if good else COLOR_FUNNY
			bst.corner_radius_top_left = 9
			bst.corner_radius_top_right = 9
			bst.content_margin_left = 6
			bst.content_margin_right = 6
			bst.content_margin_top = 2
			bst.content_margin_bottom = 4
			band.add_theme_stylebox_override("panel", bst)
			var tl := UiStyle.label(Titles.title_text(a), TAG_TITLE_FONT, GameConfig.COLOR_INK if good else Color.WHITE)
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			band.add_child(tl)
			nv.add_child(band)
			_tag_titles[id] = tl
		var nrow := HBoxContainer.new()
		nrow.alignment = BoxContainer.ALIGNMENT_CENTER
		nrow.add_theme_constant_override("separation", 2)
		nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := UiStyle.label(str(r["name"]), 20, GameConfig.COLOR_INK)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nrow.add_child(nl)
		# 「鬼やりたい!🙋」を押している人は、名前の横に🙋
		var wl := UiStyle.label("🙋", 18, GameConfig.COLOR_INK)
		wl.visible = id in _state.oni_wants
		nrow.add_child(wl)
		_want_marks[id] = wl
		nv.add_child(nrow)
		_tag_names[id] = nl
		var place := int(r.get("place", 0))
		var rank_text := (tr("%d位") % place + "  ") if place > 0 else ""
		var sl := UiStyle.label(rank_text + tr("%d点") % int(r["score"]), 17,
				GameConfig.COLOR_ACCENT.darkened(0.2) if place == 1 else GameConfig.COLOR_INK.lightened(0.3))
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nv.add_child(sl)
		_photo_ui.add_child(np)
		_names[id] = np
	_photo_ui.add_child(_photo_date)
	# 下: 「次の舞台: ◀ 教室 ▶」と「もう一度あそぶ ▶」「ロビーにもどる」/待っている案内。
	# (舞台を切りかえても何も動かないように、どれも決まった幅・決まった場所に置く)
	# 写真を PHOTO_FOOT_DELAY 秒見せてから、写真の外(白いふちの下)にまとめて出す(キャラと名札にかからない)
	_foot = Control.new()
	_foot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_ui.add_child(_foot)
	# (写真をなるべく大きくするため、下は2段にまとめる: 上の段に「ラウンド・鬼」と「次の舞台」、下の段に「もう一度あそぶ」「ロビーにもどる」)
	var bottom_row: Array = []
	if _next_label != "":
		var nb := Button.new()
		nb.text = _next_label
		nb.focus_mode = Control.FOCUS_NONE
		UiStyle.button(nb, true, 28)
		UiStyle.fit(nb, 28, FOOT_BUTTON_W - 30.0)
		nb.pressed.connect(func() -> void:
			AudioDirector.click()
			next_pressed.emit())
		nb.size = Vector2(FOOT_BUTTON_W, 56)
		_foot.add_child(nb)
		_next_button = nb
		bottom_row.append(nb)
	if _footer_text != "":
		var fl := _big_label(_footer_text, 22, Color.WHITE)
		fl.reset_size()
		fl.size = Vector2(fl.get_combined_minimum_size().x, 56)
		fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_foot.add_child(fl)
		bottom_row.append(fl)
	if show_lobby_button:
		_lobby_button = _small_button(tr("ロビーにもどる"), func() -> void: lobby_pressed.emit())
		_lobby_button.size = Vector2(FOOT_BUTTON_W * 0.7, 48)
		UiStyle.fit(_lobby_button, 24, FOOT_BUTTON_W * 0.7 - 24.0)
		_foot.add_child(_lobby_button)
		bottom_row.append(_lobby_button)
	# 舞台を選ぶところ: 名前の場所は、いちばん長い名前(英語もふくむ)に合わせた決まった幅で、真ん中そろえ
	var font: Font = HudFont.get_font()
	var name_w := 0.0
	for st in STAGE_CHOICES:
		var nm := tr("おまかせ") if st == "random" else Items.stage_name(st)
		name_w = maxf(name_w, font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, STAGE_NAME_FONT).x)
	name_w = minf(name_w + 12.0, STAGE_NAME_MAX_W)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot.add_child(srow)
	var stage_head := _big_label(tr("次の舞台:"), 24, Color.WHITE)
	srow.add_child(stage_head)
	if _is_host:
		_stage_prev = _small_button("◀", func() -> void: _step_stage(-1))
		srow.add_child(_stage_prev)
	_stage_icon = StageIcon.new()
	_stage_icon.custom_minimum_size = Vector2(72, 48)
	_stage_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	srow.add_child(_stage_icon)
	_stage_label = _big_label("", STAGE_NAME_FONT, Color.WHITE)
	_stage_label.custom_minimum_size = Vector2(name_w, 0)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_stage_label.clip_text = true
	_stage_name_w = name_w
	srow.add_child(_stage_label)
	if _is_host:
		_stage_next = _small_button("▶", func() -> void: _step_stage(1))
		srow.add_child(_stage_next)
	_refresh_stage()
	srow.reset_size()
	var ssz := srow.get_combined_minimum_size()
	srow.size = ssz
	# その上: 「ラウンド: [3] [5]」(ルーム主だけ選べる。ほかの人には数だけ)と「鬼やりたい!🙋」
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 10)
	orow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot.add_child(orow)
	orow.add_child(_big_label(tr("ラウンド:"), 24, Color.WHITE))
	if _is_host:
		for n in GameConfig.ROUNDS_CHOICES:
			var k: int = n
			var rb := _small_button(str(k), func() -> void:
				rounds_changed.emit(k)
				_refresh_extras())
			rb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			orow.add_child(rb)
			_round_buttons.append(rb)
	else:
		_rounds_label = _big_label("", 26, Color.WHITE)
		_rounds_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		orow.add_child(_rounds_label)
	_oni_button = _small_button("", func() -> void:
		oni_want_pressed.emit()
		_refresh_extras())
	_oni_button.custom_minimum_size = Vector2(220, 52)
	orow.add_child(_oni_button)
	_refresh_extras()
	orow.reset_size()
	var osz := orow.get_combined_minimum_size()
	orow.size = osz
	# 下の段(ボタンを横に並べて、まん中そろえ)
	var y := vp.y - 8.0
	var bw := 0.0
	var bh := 0.0
	for c in bottom_row:
		bw += (c as Control).size.x
		bh = maxf(bh, (c as Control).size.y)
	bw += 14.0 * maxf(bottom_row.size() - 1, 0)
	y -= bh
	var x := (vp.x - bw) / 2.0
	for c in bottom_row:
		var cc := c as Control
		cc.position = Vector2(x, y + (bh - cc.size.y) / 2.0).floor()
		x += cc.size.x + 14.0
	# 上の段: 「ラウンド・鬼」と「次の舞台」を横に並べる(入りきらない細い画面では2段)
	var gap := 36.0
	if osz.x + gap + ssz.x <= vp.x - 24.0:
		var hh := maxf(osz.y, ssz.y)
		y -= hh + 6.0
		var x0 := (vp.x - (osz.x + gap + ssz.x)) / 2.0
		orow.position = Vector2(x0, y + (hh - osz.y) / 2.0).floor()
		srow.position = Vector2(x0 + osz.x + gap, y + (hh - ssz.y) / 2.0).floor()
	else:
		y -= ssz.y + 6.0
		srow.position = Vector2((vp.x - ssz.x) / 2.0, y).floor()
		y -= osz.y + 6.0
		orow.position = Vector2((vp.x - osz.x) / 2.0, y).floor()
	_foot_h = vp.y - y + 4.0
	_foot.visible = false
	_foot.modulate.a = 0.0
	_foot_wait = PHOTO_FOOT_DELAY
	# 写真(白いふちの内側): 画面の上と左右に少しすき間をあけ、下はボタンの上まで
	var m := PHOTO_MARGIN + PHOTO_FRAME
	_photo_rect = Rect2(m, m, vp.x - m * 2.0, maxf(vp.y - _foot_h - PHOTO_FRAME_BOTTOM - m, 120.0))
	var outer := _photo_rect.grow_individual(PHOTO_FRAME, PHOTO_FRAME, PHOTO_FRAME, PHOTO_FRAME_BOTTOM)
	_photo_frame.position = outer.position
	_photo_frame.size = outer.size
	# 写真の外(上・左・右・下)をうめる
	var r_bg: Array = [Rect2(0, 0, vp.x, outer.position.y), Rect2(0, 0, outer.position.x, vp.y),
			Rect2(outer.end.x, 0, vp.x - outer.end.x, vp.y), Rect2(0, outer.end.y, vp.x, vp.y - outer.end.y)]
	for i in 4:
		(_photo_bg[i] as ColorRect).position = (r_bg[i] as Rect2).position
		(_photo_bg[i] as ColorRect).size = (r_bg[i] as Rect2).size
	_photo_date.reset_size()
	_photo_date.position = _photo_rect.position + Vector2(10, 6)
	# 名札の幅は、となりの人との間隔に合わせる。カメラの距離は名札の高さで決まるので、2回くり返して合わせる
	for k in 2:
		var tag_h := _fit_photo_tags()
		if controls_view:
			_view.ceremony_photo_reserve(_photo_rect.position.y + PHOTO_DATE_ROOM, vp.y - _photo_rect.end.y + tag_h + 6.0)


## 名札の幅を決める(となりの人との間隔に入る幅。長い称号は2行に折り返し、それでも入らなければ文字を小さく)。
## 戻り値: いちばん高い名札の高さ(px)
func _fit_photo_tags(slot: float = -1.0) -> float:
	if slot < 0.0:
		slot = _view.photo_slot_px() if controls_view and _view else 140.0
	var w := clampf(slot - TAG_GAP, TAG_MIN_W, TAG_MAX_W)
	_tag_w = w
	var font: Font = HudFont.get_font()
	var hmax := 0.0
	for id in _names:
		var inner := w - 12.0
		if _tag_titles.has(id):
			var tl: Label = _tag_titles[id]
			# 1行に入るなら1行(TAG_TITLE_ONE_LINE_MIN まで小さくしてよい)。入らなければ2行に、同じくらいの長さで分ける
			# (幅を文字の長さの半分にして折り返す。英語は単語の途中で切らない)。それでも入らなければ文字を小さく
			var fs := TAG_TITLE_FONT
			while fs > TAG_TITLE_ONE_LINE_MIN and font.get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > inner:
				fs -= 1
			var tw := font.get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if tw <= inner:
				tl.autowrap_mode = TextServer.AUTOWRAP_OFF
				tl.custom_minimum_size = Vector2.ZERO
			else:
				fs = TAG_TITLE_FONT
				while fs > TAG_TITLE_MIN and font.get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5 + fs * 1.5 > inner:
					fs -= 1
				tw = font.get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				tl.custom_minimum_size = Vector2(minf(ceilf(tw * 0.5 + fs * 1.5), inner), 0)
			tl.add_theme_font_size_override("font_size", fs)
		var nl: Label = _tag_names[id]
		var want: Control = _want_marks.get(id)
		nl.custom_minimum_size = Vector2(minf(font.get_string_size(nl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 2.0,
				inner - (24.0 if want and want.visible else 0.0)), 0)
		var np: Control = _names[id]
		np.custom_minimum_size = Vector2(w, 0)
		np.reset_size()
		np.size = np.get_combined_minimum_size()
		hmax = maxf(hmax, np.size.y)
	return hmax


## 名札は足もと(床の高さ。1位は台の下)。名札の上のまん中を、足もとの真下に。写真の外にはみ出さない
func _update_photo_ui() -> void:
	if _photo_ui == null or not is_instance_valid(_photo_ui):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# (名札の幅は、画面の上での、となりの人との足もとの間隔に合わせる。カメラが動き終わったら測り直す)
	var xs: Array = []
	for id in _names:
		var np: Control = _names[id]
		var feet := _view.actor_point(id, 0.0)
		feet.y = -0.02
		if cam.is_position_behind(feet):
			continue
		var p := cam.unproject_position(feet)
		xs.append(p.x)
		np.size = np.get_combined_minimum_size()
		np.position = Vector2(clampf(p.x - np.size.x / 2.0, _photo_rect.position.x + 2.0, _photo_rect.end.x - np.size.x - 2.0),
				minf(p.y + 2.0, _photo_rect.end.y - np.size.y - 2.0)).floor()
	if xs.size() >= 2 and (not controls_view or _view.ceremony_settled()):
		xs.sort()
		var gap := INF
		for i in range(1, xs.size()):
			gap = minf(gap, float(xs[i]) - float(xs[i - 1]))
		var want := clampf(gap - TAG_GAP, TAG_MIN_W, TAG_MAX_W)
		if absf(want - _tag_w) > 3.0:
			_fit_photo_tags(gap)


# --- 画面の暗さと飾り ---

## 試合終了で照明を少し落とす。称号の人にスポットライト(カメラといっしょに動く)
func _update_dim() -> void:
	var vp := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("size", vp)
	var dim := 0.0
	var hole := Vector3(-1000, -1000, 1)
	match _scene:
		"end":
			dim = 0.3 * clampf(_st / 0.4, 0.0, 1.0)
		"podium":
			dim = 0.3 * (1.0 - clampf(_st / 0.6, 0.0, 1.0))
		"intro":
			dim = 0.35 * clampf(_st / 0.5, 0.0, 1.0)
		"award":
			dim = 0.6
			var cam := get_viewport().get_camera_3d()
			var p3 := _view.actor_point(int(_awards[_award_i]["id"]), 1.0)
			if cam and not cam.is_position_behind(p3):
				var p := cam.unproject_position(p3)
				hole = Vector3(p.x, p.y, vp.y * 0.42)
		"photo":
			dim = 0.0
	_mat.set_shader_parameter("dim", dim)
	_mat.set_shader_parameter("hole", hole)


## カードのまわりの飾り(いい称号は金色の星、笑える称号は青い縦線)
func _draw_fx() -> void:
	if _photo:
		return
	if _scene != "award" or not _card.visible:
		return
	var good := str(_awards[_award_i].get("tone", "good")) == "good"
	var r := Rect2(_card.position, _card.size * _card.scale)
	var tt := Time.get_ticks_msec() / 1000.0
	if good:
		for i in 10:
			var a := TAU * float(i) / 10.0 + tt * 0.6
			# (下の理由の文字にかからないように、カードの上と横だけ)
			if sin(a) > 0.3:
				continue
			var c := r.get_center() + Vector2(cos(a) * r.size.x * 0.6, sin(a) * r.size.y * 0.75)
			var s := 9.0 + 6.0 * sin(tt * 5.0 + float(i))
			var pts := PackedVector2Array([c + Vector2(0, -s * 2), c + Vector2(s * 0.5, -s * 0.5), c + Vector2(s * 2, 0),
					c + Vector2(s * 0.5, s * 0.5), c + Vector2(0, s * 2), c + Vector2(-s * 0.5, s * 0.5),
					c + Vector2(-s * 2, 0), c + Vector2(-s * 0.5, -s * 0.5)])
			_fx.draw_colored_polygon(pts, Color(1.0, 0.92, 0.45))
	else:
		for i in 6:
			var x := r.position.x + 30.0 + float(i) * 22.0
			var len := 70.0 - float(i) * 9.0
			_fx.draw_line(Vector2(x, r.position.y - 12.0), Vector2(x, r.position.y - 12.0 - len), Color("6EA8F0"), 5.0, true)


func _name_of(id: int) -> String:
	for r in _rows:
		if int(r["title_id"]) == id:
			return str(r["name"])
	return ""


func _place_center(c: Control, y_ratio: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	c.reset_size()
	c.size = c.get_combined_minimum_size()
	c.position = Vector2((vp.x - c.size.x) / 2.0, vp.y * y_ratio - c.size.y / 2.0)
	c.pivot_offset = c.size / 2.0


func _pop(c: Control, from: float) -> void:
	c.scale = Vector2(from, from)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.1, 1.1), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, 0.1)


func _exit_tree() -> void:
	if controls_view and _view and is_instance_valid(_view):
		_view.ceremony_end()


## スマホの指: 「もう一度あそぶ」「スキップ」「◀ ▶」「ロビーにもどる」を押す
func _input(event: InputEvent) -> void:
	if visible:
		UiStyle.tap_buttons(event, [_next_button, _skip_button, _stage_prev, _stage_next, _lobby_button, _oni_button] + _round_buttons)
		# PC: ← → キーでも舞台を切りかえる
		if _is_host and _stage_icon and event is InputEventKey and event.pressed and not event.echo:
			if (event as InputEventKey).keycode == KEY_LEFT:
				_step_stage(-1)
				get_viewport().set_input_as_handled()
			elif (event as InputEventKey).keycode == KEY_RIGHT:
				_step_stage(1)
				get_viewport().set_input_as_handled()


# --- 次の舞台(記念写真の画面の下) ---
const STAGE_CHOICES := ["classroom", "beach", "night", "random"]
## 「ロビーにもどる」を出すか(ひとりのとき。main が setup の前に決める)
var show_lobby_button := false
## 下のボタンの幅・舞台の名前の文字の大きさと、名前の場所のいちばん広い幅
const FOOT_BUTTON_W := 380.0
const STAGE_NAME_FONT := 26
const STAGE_NAME_MAX_W := 200.0
var _stage_name_w := 160.0
## 下の「次の舞台・もう一度あそぶ」のかたまりの高さ(足もとの名前をその上に置く)
var _foot_h := 0.0
## 記念写真の下の帯(ボタン)。写真を少し見せてから出す
var _foot: Control
var _foot_wait := 0.0
const PHOTO_FOOT_DELAY := 2.0
## 記念写真: 写真の中(白いふちの内側)の場所・白いふち・写真の外・左上の日付の文字
var _photo_rect := Rect2()
var _photo_frame: Panel
var _photo_bg: Array = []
var _photo_date: Label
## 写真の外のすき間・白いふちの太さ(下は少し太く)・写真の外の色・日付の文字の色と、その分あける高さ
const PHOTO_MARGIN := 10.0
const PHOTO_FRAME := 12.0
const PHOTO_FRAME_BOTTOM := 18.0
const PHOTO_DESK := Color("3A3346")
const PHOTO_DATE_COLOR := Color("FFA53A")
const PHOTO_DATE_ROOM := 30.0
## 名札: となりの名札とのすき間・幅の範囲・称号の文字の大きさ(長いときは TAG_TITLE_MIN まで小さく)
const TAG_GAP := 6.0
const TAG_MIN_W := 72.0
const TAG_MAX_W := 220.0
const TAG_TITLE_FONT := 18
const TAG_TITLE_MIN := 12
const TAG_TITLE_ONE_LINE_MIN := 15
var _stage_prev: Button
var _stage_next: Button
var _lobby_button: Button
var _stage_icon: StageIcon
var _stage_label: Label
var _stage_shown := ""
## 次の試合のラウンド数のボタン(ルーム主)/数の表示(ほかの人)と、「鬼やりたい!🙋」のボタン・名札の🙋
var _round_buttons: Array = []
var _rounds_label: Label
var _oni_button: Button
var _want_marks := {}
var _extras_sig := ""


## ラウンド数・🙋の見た目を、今の状態に合わせる(参加者は、ホストから届くとすぐ変わる)
func _refresh_extras() -> void:
	if _oni_button == null:
		return
	var rounds := _state.next_rounds if _state.next_rounds > 0 else Profile.rounds if _is_host else _state.rounds_per_match
	var me_want := _state.local_player_id in _state.oni_wants
	var sig := "%d|%s|%s" % [rounds, me_want, str(_state.oni_wants)]
	if sig == _extras_sig:
		return
	_extras_sig = sig
	for i in _round_buttons.size():
		UiStyle.button(_round_buttons[i], GameConfig.ROUNDS_CHOICES[i] == rounds, 24)
	if _rounds_label:
		_rounds_label.text = str(rounds)
	if show_lobby_button:
		_oni_button.text = ("☑ " if me_want else "☐ ") + tr("最初に鬼をやる")
	else:
		_oni_button.text = tr("鬼やりたい!🙋")
	UiStyle.button(_oni_button, me_want, 22)
	for id in _want_marks:
		(_want_marks[id] as Control).visible = id in _state.oni_wants


func _small_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(56, 52)
	b.focus_mode = Control.FOCUS_NONE
	UiStyle.button(b, false, 24)
	b.pressed.connect(func() -> void:
		AudioDirector.click()
		on_press.call())
	return b


func _step_stage(d: int) -> void:
	var cur := _state.next_stage if _state.next_stage != "" else _state.stage
	var i := STAGE_CHOICES.find(cur)
	var choice: String = STAGE_CHOICES[posmod(i + d, STAGE_CHOICES.size())]
	stage_changed.emit(choice)
	_refresh_stage()


## 次の舞台の絵と名前(参加者は、ホストが変えるとすぐ変わる)
func _refresh_stage() -> void:
	if _stage_icon == null:
		return
	var cur := _state.next_stage if _state.next_stage != "" else _state.stage
	if cur == _stage_shown:
		return
	_stage_shown = cur
	_stage_label.text = tr("おまかせ") if cur == "random" else Items.stage_name(cur)
	# (決まった幅に入りきらないときは、文字を少し小さく。幅そのものは変えない)
	_stage_label.add_theme_font_size_override("font_size", UiStyle.fit_size(_stage_label.text, STAGE_NAME_FONT, _stage_name_w - 4.0, 14))
	_stage_icon.stage = cur


## 画面をタップ(またはスペースキー)すると、次の場面へ早送り
func _unhandled_input(ev: InputEvent) -> void:
	if not visible or (_photo and _flashed):
		return
	var tap: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) \
			or (ev is InputEventScreenTouch and ev.pressed) \
			or (ev is InputEventKey and ev.pressed and not ev.echo and (ev as InputEventKey).keycode == KEY_SPACE)
	if tap:
		get_viewport().set_input_as_handled()
		# (オンラインの参加者は早送りしない: ホストに合わせる)
		if not _is_host:
			return
		advance()
		advanced.emit(pos())
