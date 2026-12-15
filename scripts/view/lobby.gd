class_name Lobby
extends CanvasLayer
## ロビー。「入口」と「準備画面」に分ける(押せるものは少なく、ボタンは大きく)。
## - 入口: まん中上にロゴ、うしろは教室(みんな座ってまばたき・きょろきょろ。WorldView.set_lobby_view)。
##   ボタンは「みんなで遊ぶ」(いちばん大きい)・「ひとりで遊ぶ」・「あそびかた」(チュートリアル)の3つだけ。右上に⚙(言語・音の大きさ・バージョン)
## - 準備画面(どちらで遊ぶかを選んだあと): 左に自分のキャラ(くるっと回る・手をふる)、右に名前・キャラの色・「きせかえ ▶」。
##   ひとり: 人数・舞台・スタート/みんな: 「部屋を作る」「部屋に入る」
## - きせかえ(小物とスタンプの言葉・シャッフル)、自作の言葉、合言葉の入力、待合室(ホストは人数と舞台を選ぶ)、参加者の待ち画面、設定
## 画面の表示とボタンだけ。つなぐ処理は NetSession、試合を始めるのは main がやる。

signal solo_pressed
## チュートリアル(遊び方の練習)
signal tutorial_pressed
signal host_pressed
signal join_pressed(code: String)
signal start_pressed
## 言語ボタン(日本語 ⇔ English)。切りかえは main がする(画面全体の文字を作り直すため)
signal language_pressed
## 名前・色・小物・スタンプの言葉が変わった(オンラインのときは、ホストに送り直す)
signal profile_changed
## 待合室で、ホストが人数か舞台を変えた(main が参加者に知らせる)
signal room_changed
## 「鬼やりたい!🙋」を押した(みんなで遊ぶ。Profile.oni_want が変わった)
signal oni_want_changed
## テストメニューの「この設定で始める」: {"event", "role", "players", "rounds", "mirage"}
signal test_start_pressed(cfg: Dictionary)

## 遊ぶ人数(鬼をふくむ全員の数)。ひとりで遊ぶとき・部屋を作るときに使う(前回の数を覚えておく)
var players: int = GameConfig.PLAYER_COUNT_DEFAULT

var _bg: ColorRect
var _status: Label
## 画面(名前 -> Control)と、いま出している画面
var _screens := {}
var _screen := ""
## 準備画面: "solo" / "multi"
var _setup_mode := "solo"
var _setup_title: Label
var _solo_box: VBoxContainer
var _multi_box: VBoxContainer
var _preview_holder_setup: Control
var _preview_holder_acc: Control
var _acc_preview: AccessoryPreview
## 名前と色(Profile に保存する)
var _name_button: Button
var _name_edit: LineEdit
var _name_hint: Label
var _code_edit: LineEdit
var _color_buttons: Array[Button] = []
## 人数の「− 8人 +」(準備画面と待合室)
var _players_labels: Array[Label] = []
var _players_minus: Array[Button] = []
var _players_plus: Array[Button] = []
## 舞台の「< 海辺 >」(準備画面と待合室)
var _stage_labels: Array[Label] = []
var _stage_icons: Array[StageIcon] = []
## スマホの指で押せるように、ボタンは自分で当たり判定をする
var _buttons: Array[Button] = []
## スタンプの言葉(きせかえの中)と、自作の言葉の画面
var _words_label: Label
var _word_buttons := {}
var _word_edits := {}
var _hide_words_button: Button
var _lang_button: Button
var _volume_panel: VolumePanel
## ブラウザ版の入力の窓(ページを止めないので、入力している間も音が止まらない)
var _web_input: WebInput
## 小物の形のボタン(slot -> {kind("" = なし) -> Button})と色のボタン(slot -> [Button])
var _acc_kind_buttons := {}
var _acc_color_buttons := {}
## 宣伝用: ボットの名前(開発用。GameConfig.SHOW_PHOTO_MODE のときだけ)
var _bot_edits: Array = []
## 合言葉の入力
var _code := ""
var _code_label: Label
## 待合室(ホスト)・参加者の待ち画面
var _host_info: Label
var _wait_info: Label
var _wait_stage_icon: StageIcon
var _wait_stage_label: Label
## 入口の「あそびかた」と、はじめての人への吹き出し
var _tutorial_button: Button
## ラウンド数のボタン(準備画面・待合室): [[3のボタン, 5のボタン], ...]
var _rounds_buttons: Array = []
var _oni_first_button: Button
var _oni_want_buttons: Array[Button] = []
## 待合室のメンバー一覧(ホスト/参加者)と、参加者に見せるラウンド数
var _host_members: Label
var _wait_members: Label
var _wait_rounds: Label
## テストメニュー(隠し)
var _ver_taps := 0
var _ver_tap_at := 0
var _test := {"event": "mirage", "role": "", "players": GameConfig.PLAYER_COUNT_DEFAULT, "rounds": 1, "mirage": ""}
var _test_labels := {}
var _test_mirage_row: Control
var _tutorial_bubble: Control

const TOP_H := 92.0
## 入口のロゴとボタンの列(画面が低いときは並べ方を変える)
var _logo: TextureRect
var _entrance_col: VBoxContainer
## 画面ごとの、上の帯の下の入れ物(入りきる高さを測る)
var _bodies := {}
## ロゴの大きさ(絵の比)
const LOGO_SIZE := Vector2(660, 274)


func _ready() -> void:
	layer = 10
	_web_input = WebInput.new()
	add_child(_web_input)
	Profile.load_saved()
	players = Profile.players
	# 言語: 自分で選んだ言語、なければ端末の言語
	Locale.setup(Profile.lang)
	# うしろ: 教室が見えるとき(wants_3d)は薄い幕、見えないとき(GPU を使えないブラウザ)は水色
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_build_entrance()
	_build_setup()
	_build_acc()
	_build_words()
	if GameConfig.SHOW_PHOTO_MODE:
		_build_bots()
	_build_join()
	_build_host_room()
	_build_guest_wait()
	_build_settings()
	if GameConfig.TEST_MENU_ENABLED:
		_build_test_menu()

	_status = _label("", 24)
	_status.anchor_left = 0.0
	_status.anchor_right = 1.0
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_top = -64
	_status.offset_bottom = -26
	_status.add_theme_color_override("font_outline_color", Color.WHITE)
	_status.add_theme_constant_override("outline_size", 8)
	add_child(_status)

	show_menu()
	# 画面が低いとき(文字を大きくしたスマホなど)に、入りきるように並べ直す
	get_viewport().size_changed.connect(_fit_screens_soon)
	_fit_screens_soon()
	# 見本のキャラは、ここで1回だけ作っておく(開くたびに作ると重くて音が止まるので)
	_acc_preview.prepare(Profile.color, Profile.accessories)
	_acc_preview.warm_up()
	visibility_changed.connect(_update_preview_active)
	# ほかの画面(ボタン)が先にできていても、決まった言語の文字の長さで大きさを合わせ直す
	UiStyle.refit_all()


## うしろに教室(3D)を見せるか(GPU を使えないブラウザでは見せない。重いので)
func wants_3d() -> bool:
	return not Device.light_mode()


# --- 画面の切りかえ ---

func _new_screen(screen_name: String) -> Control:
	var s := Control.new()
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.visible = false
	add_child(s)
	_screens[screen_name] = s
	return s


func _show(screen_name: String) -> void:
	_screen = screen_name
	for k in _screens:
		(_screens[k] as Control).visible = k == screen_name
	# うしろの幕: 入口は教室がよく見えるように薄く、ほかの画面は文字が読めるように濃く
	var sky := GameConfig.COLOR_SKY
	if not wants_3d():
		sky.a = 1.0
	elif screen_name == "entrance":
		sky.a = 0.12
	else:
		sky.a = 0.78
	_bg.color = sky
	# 見本のキャラは、準備画面ときせかえで使う(同じものを持ちかえる)
	match screen_name:
		"setup":
			_move_preview(_preview_holder_setup, true)
		"acc":
			_move_preview(_preview_holder_acc, false)
			_update_acc()
	_update_preview_active()
	set_status("")
	_fit_screens_soon()


var _fit_queued := false


func _fit_screens_soon() -> void:
	if _fit_queued:
		return
	_fit_queued = true
	(func() -> void:
		_fit_queued = false
		_fit_screens()).call_deferred()


## 画面が低いとき: 入口はロゴとボタンを横に並べ(横もせまいときはロゴを小さく)、
## ほかの画面は、入りきらない分だけ画面ごと小さくする(ふだんの 720 の高さがあれば、そのまま)
func _fit_screens() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	_layout_entrance(vp)
	for k in _screens:
		var sc: Control = _screens[k]
		var need := 0.0
		if k == "entrance":
			need = _entrance_need()
		elif _bodies.has(k):
			var b: Control = _bodies[k]
			need = TOP_H + 8.0 + b.get_combined_minimum_size().y + 18.0
		var f := clampf(vp.y / need, 0.6, 1.0) if need > 0.0 else 1.0
		sc.set_anchors_preset(Control.PRESET_TOP_LEFT)
		sc.position = Vector2.ZERO
		sc.scale = Vector2(f, f)
		sc.size = vp / f


func _entrance_need() -> float:
	if _entrance_col == null:
		return 0.0
	return _entrance_col.position.y + _entrance_col.get_combined_minimum_size().y + 44.0


## 入口: 高さが足りれば、ロゴの下にボタン(ふだん)。低くて横が広ければ、左にロゴ・右にボタン。
## 低くて横もせまければ、ロゴを小さくして上下に
func _layout_entrance(vp: Vector2) -> void:
	if _logo == null:
		return
	var col_size := _entrance_col.get_combined_minimum_size()
	var col_w := maxf(540.0, col_size.x)
	var col_h := col_size.y
	var bottom_room := 44.0
	for c in [_logo, _entrance_col]:
		(c as Control).set_anchors_preset(Control.PRESET_TOP_LEFT)
	if vp.y >= 22.0 + LOGO_SIZE.y + 16.0 + col_h + bottom_room:
		_logo.size = LOGO_SIZE
		_logo.position = Vector2((vp.x - LOGO_SIZE.x) / 2.0, 22.0)
		_entrance_col.size = Vector2(col_w, col_h)
		_entrance_col.position = Vector2((vp.x - col_w) / 2.0, 22.0 + LOGO_SIZE.y + 16.0)
	elif vp.x >= col_w * 2.0 + UiStyle.SAFE * 2.0:
		var half := vp.x / 2.0
		var lw := minf(LOGO_SIZE.x, half - UiStyle.SAFE - 20.0)
		var lh := minf(lw * LOGO_SIZE.y / LOGO_SIZE.x, vp.y - 60.0)
		_logo.size = Vector2(lw, lh)
		_logo.position = Vector2(UiStyle.SAFE + (half - UiStyle.SAFE - lw) / 2.0, (vp.y - bottom_room - lh) / 2.0)
		_entrance_col.size = Vector2(col_w, col_h)
		_entrance_col.position = Vector2(half + (half - col_w) / 2.0, maxf(100.0, (vp.y - bottom_room - col_h) / 2.0))
	else:
		var lh := clampf(vp.y - col_h - bottom_room - 22.0 - 12.0, 110.0, LOGO_SIZE.y)
		_logo.size = Vector2(lh * LOGO_SIZE.x / LOGO_SIZE.y, lh)
		_logo.position = Vector2((vp.x - _logo.size.x) / 2.0, 16.0)
		_entrance_col.size = Vector2(col_w, col_h)
		_entrance_col.position = Vector2((vp.x - col_w) / 2.0, 16.0 + lh + 12.0)


func _move_preview(holder: Control, spin: bool) -> void:
	if _acc_preview.get_parent() != holder:
		if _acc_preview.get_parent():
			_acc_preview.get_parent().remove_child(_acc_preview)
		holder.add_child(_acc_preview)
	_acc_preview.spin = spin
	_acc_preview.prepare(Profile.color, Profile.accessories)


func _update_preview_active() -> void:
	if _acc_preview:
		_acc_preview.set_active(visible and (_screen == "setup" or _screen == "acc"))


## 上の帯: 左に「← もどる」(back が空なら出さない)、まん中に題名
func _top_bar(parent: Control, title: String, back: Callable) -> Label:
	if back.is_valid():
		var b := _button("← もどる", back, Vector2(210, 66))
		b.position = Vector2(UiStyle.SAFE, 16)
		parent.add_child(b)
	var t := _label(title, 40)
	t.anchor_left = 0.0
	t.anchor_right = 1.0
	t.offset_left = 260
	t.offset_right = -260
	t.offset_top = 20
	t.offset_bottom = 80
	t.add_theme_color_override("font_outline_color", Color.WHITE)
	t.add_theme_constant_override("outline_size", 10)
	parent.add_child(t)
	return t


## 上の帯の下の、画面いっぱいの入れ物
func _body(parent: Control) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.offset_top = TOP_H + 8
	m.offset_left = UiStyle.SAFE
	m.offset_right = -UiStyle.SAFE
	m.offset_bottom = -18
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(m)
	for k in _screens:
		if _screens[k] == parent:
			_bodies[k] = m
	return m


# --- 1. 入口 ---

func _build_entrance() -> void:
	var s := _new_screen("entrance")
	# ロゴ(ストア用に作った絵)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.anchor_left = 0.5
	logo.anchor_right = 0.5
	logo.offset_left = -330
	logo.offset_right = 330
	logo.offset_top = 22
	logo.offset_bottom = 296
	s.add_child(logo)
	_logo = logo
	# ボタンは3つだけ
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 16)
	col.anchor_left = 0.5
	col.anchor_right = 0.5
	col.offset_left = -270
	col.offset_right = 270
	col.offset_top = 312
	col.offset_bottom = 660
	s.add_child(col)
	_entrance_col = col
	var multi := _button("みんなで遊ぶ", func() -> void: _open_setup("multi"), Vector2(540, 112), true)
	UiStyle.button(multi, true, 42)
	UiStyle.fit(multi, 42, 500.0)
	col.add_child(multi)
	var solo := _button("ひとりで遊ぶ", func() -> void: _open_setup("solo"), Vector2(460, 88))
	UiStyle.button(solo, false, 34)
	UiStyle.fit(solo, 34, 420.0)
	solo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(solo)
	# 「あそびかた」(小さめ)。チュートリアルを最後までやっていない人には「はじめてならこちら!」の吹き出し
	var trow := HBoxContainer.new()
	trow.alignment = BoxContainer.ALIGNMENT_CENTER
	trow.add_theme_constant_override("separation", 10)
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(trow)
	_tutorial_button = _button("あそびかた", func() -> void: tutorial_pressed.emit(), Vector2(260, 64))
	UiStyle.button(_tutorial_button, false, 26)
	UiStyle.fit(_tutorial_button, 26, 230.0)
	trow.add_child(_tutorial_button)
	var bubble := UiStyle.pill("◀ はじめてならこちら!", 22)
	UiStyle.set_bg(bubble.get_theme_stylebox("panel") as StyleBoxFlat, Color("FFE27A"))
	trow.add_child(bubble)
	_tutorial_bubble = bubble
	# (ふわふわと少し大きくなったり小さくなったり。並びの中なので位置は動かさない)
	bubble.resized.connect(func() -> void: bubble.pivot_offset = Vector2(0, bubble.size.y * 0.5))
	var tw := bubble.create_tween().set_loops()
	tw.tween_property(bubble, "scale", Vector2(1.08, 1.08), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
	# 右上の⚙(言語・音の大きさ・バージョン)
	# (文字の⚙はスマホのフォントで□になることがあるので、ゲーム中と同じ歯車の絵を描く)
	var gear := _button("", func() -> void: _show("settings"), Vector2(80, 80))
	UiStyle.button(gear, false, 40)
	UiStyle.add_gear_icon(gear, 1.3, Vector2(-2, -3))
	gear.anchor_left = 1.0
	gear.anchor_right = 1.0
	gear.offset_left = -UiStyle.SAFE - 80
	gear.offset_right = -UiStyle.SAFE
	gear.offset_top = 16
	gear.offset_bottom = 96
	s.add_child(gear)
	# 下に小さく: イヤホン推奨(音が手がかりになるゲームなので)
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -10
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(bottom)
	var phones := _label("🎧 イヤホン推奨", 22)
	phones.add_theme_color_override("font_outline_color", Color.WHITE)
	phones.add_theme_constant_override("outline_size", 8)
	bottom.add_child(phones)
	# GPU を使えていないブラウザ: 重くなる理由と、直し方を出す
	if Device.light_mode():
		var note := _label("このブラウザは GPU を使っていないので重くなります(軽い動きにしています)。\nChrome の設定 → システム →「グラフィック アクセラレーションが使用可能な場合は使用する」をオンにすると軽くなります", 16)
		note.add_theme_color_override("font_color", Color("B4372B"))
		bottom.add_child(note)


# --- 2. 準備画面 ---

func _open_setup(mode: String) -> void:
	_setup_mode = mode
	_setup_title.text = tr("ひとりで遊ぶ") if mode == "solo" else tr("みんなで遊ぶ")
	_solo_box.visible = mode == "solo"
	_multi_box.visible = mode == "multi"
	_update_profile()
	_show("setup")


func _build_setup() -> void:
	var s := _new_screen("setup")
	_setup_title = _top_bar(s, "ひとりで遊ぶ", func() -> void: show_menu())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body(s).add_child(body)
	# 左半分: 自分のキャラを大きく
	_preview_holder_setup = AspectRatioContainer.new()
	(_preview_holder_setup as AspectRatioContainer).ratio = 240.0 / 340.0
	_preview_holder_setup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_holder_setup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_holder_setup.size_flags_stretch_ratio = 0.85
	body.add_child(_preview_holder_setup)
	_acc_preview = AccessoryPreview.new()
	_preview_holder_setup.add_child(_acc_preview)
	# 右半分: 名前・色・きせかえ、その下に遊び方ごとのボタン
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(col)
	_build_name_row(col)
	_build_color_row(col)
	col.add_child(_button("きせかえ ▶", func() -> void: _show("acc"), Vector2(0, 54)))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)
	# ひとりで遊ぶ: 人数・舞台・スタート
	_solo_box = VBoxContainer.new()
	_solo_box.add_theme_constant_override("separation", 8)
	col.add_child(_solo_box)
	_build_players_row(_solo_box)
	_build_stage_row(_solo_box)
	# ラウンド数と「最初に鬼をやる」は1行に
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 10)
	_solo_box.add_child(orow)
	_build_rounds_row(orow)
	_oni_first_button = _button("", func() -> void:
		Profile.oni_first = not Profile.oni_first
		Profile.save()
		_update_oni_buttons(), Vector2(0, 54))
	_oni_first_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orow.add_child(_oni_first_button)
	_update_oni_buttons()
	var start := _button("スタート", func() -> void: solo_pressed.emit(), Vector2(0, 74), true)
	UiStyle.button(start, true, 40)
	_solo_box.add_child(start)
	# みんなで遊ぶ: 部屋を作る・部屋に入る(人数と舞台は、部屋を作った人が待合室で選ぶ)
	_multi_box = VBoxContainer.new()
	_multi_box.add_theme_constant_override("separation", 14)
	col.add_child(_multi_box)
	var host := _button("部屋を作る(ホスト)", func() -> void: host_pressed.emit(), Vector2(0, 96), true)
	UiStyle.button(host, true, 32)
	_multi_box.add_child(host)
	var join := _button("部屋に入る(合言葉)", func() -> void: _show_join(), Vector2(0, 96))
	UiStyle.button(join, false, 32)
	_multi_box.add_child(join)


## 名前(タップで入力)。まだ決めていないときは目立たせる
func _build_name_row(parent: VBoxContainer) -> void:
	if OS.has_feature("web"):
		# ブラウザ: 画面に重ねる入力の窓で聞く(WebInput)
		_name_button = _button("", func() -> void: _ask_name(), Vector2(0, 70))
		parent.add_child(_name_button)
	else:
		_name_edit = LineEdit.new()
		_name_edit.text = "" if _name_unset() else Profile.player_name
		_name_edit.max_length = Profile.NAME_MAX
		_name_edit.placeholder_text = "名前を入れてね"
		_name_edit.custom_minimum_size = Vector2(0, 70)
		_name_edit.add_theme_font_override("font", HudFont.get_font())
		_name_edit.add_theme_font_size_override("font_size", 36)
		_name_edit.add_theme_color_override("font_color", GameConfig.COLOR_INK)
		_name_edit.add_theme_color_override("font_placeholder_color", Color("9A6A2A"))
		_name_edit.text_changed.connect(func(t: String) -> void: _set_name(t))
		parent.add_child(_name_edit)
	_name_hint = _label("↑ タップして、名前を決めよう!", 20)
	_name_hint.add_theme_color_override("font_color", Color("D2541E"))
	parent.add_child(_name_hint)


## キャラの色(10色の丸と、カラーコード)。選んだらすぐ左のキャラの色が変わる
func _build_color_row(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	for c in Profile.COLORS:
		var col: Color = c
		var b := Button.new()
		b.custom_minimum_size = Vector2(54, 54)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: AudioDirector.click())
		b.pressed.connect(func() -> void: _set_color(col))
		grid.add_child(b)
		_buttons.append(b)
		_color_buttons.append(b)
	if OS.has_feature("web"):
		grid.add_child(_button("#", func() -> void: _ask_color(), Vector2(54, 54)))
	else:
		_code_edit = LineEdit.new()
		_code_edit.placeholder_text = "#4D96FF"
		_code_edit.custom_minimum_size = Vector2(130, 54)
		_code_edit.add_theme_font_override("font", HudFont.get_font())
		_code_edit.add_theme_font_size_override("font_size", 22)
		_code_edit.text_submitted.connect(func(t: String) -> void: _set_color(Profile.parse_color(t, Profile.color)))
		grid.add_child(_code_edit)


## 人数「− 8人 +」(5〜10人)
func _build_players_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var minus := _button("−", func() -> void: _change_players(-1), Vector2(80, 56))
	row.add_child(minus)
	var mid := PanelContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_theme_stylebox_override("panel", UiStyle.box(GameConfig.COLOR_PAPER, false, 14, 3))
	var l := UiStyle.label("", 30, GameConfig.COLOR_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mid.add_child(l)
	row.add_child(mid)
	var plus := _button("+", func() -> void: _change_players(1), Vector2(80, 56))
	row.add_child(plus)
	_players_labels.append(l)
	_players_minus.append(minus)
	_players_plus.append(plus)
	_update_players_button()


## 舞台「< 海辺 >」(左右で切りかえ。小さな絵つき)
func _build_stage_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_button("<", func() -> void: _step_stage(-1), Vector2(80, 60)))
	var mid := PanelContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_theme_stylebox_override("panel", UiStyle.box(GameConfig.COLOR_PAPER, false, 14, 3))
	var inner := HBoxContainer.new()
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 14)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(inner)
	var icon := StageIcon.new()
	icon.custom_minimum_size = Vector2(72, 48)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inner.add_child(icon)
	var l := UiStyle.label("", 30, GameConfig.COLOR_INK)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	inner.add_child(l)
	row.add_child(mid)
	row.add_child(_button(">", func() -> void: _step_stage(1), Vector2(80, 60)))
	_stage_labels.append(l)
	_stage_icons.append(icon)
	_update_stage_button()


# --- きせかえ(小物・スタンプの言葉) ---

func _build_acc() -> void:
	var s := _new_screen("acc")
	_top_bar(s, "きせかえ", func() -> void: _show("setup"))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body(s).add_child(body)
	_preview_holder_acc = AspectRatioContainer.new()
	(_preview_holder_acc as AspectRatioContainer).ratio = 240.0 / 340.0
	_preview_holder_acc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_holder_acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_holder_acc.size_flags_stretch_ratio = 0.6
	body.add_child(_preview_holder_acc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(col)
	for sl in Accessories.SLOTS:
		var slot: String = sl
		# 1行目: 小物の名前と色のボタン/2行目: 「なし」と形のボタン
		var crow := HBoxContainer.new()
		crow.add_theme_constant_override("separation", 5)
		col.add_child(crow)
		var name_l := _label(Accessories.SLOT_NAMES[slot], 24)
		name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crow.add_child(name_l)
		_acc_color_buttons[slot] = []
		for i in Accessories.COLORS.size():
			var idx: int = i
			var cb := Button.new()
			cb.custom_minimum_size = Vector2(34, 34)
			cb.focus_mode = Control.FOCUS_NONE
			cb.pressed.connect(func() -> void: AudioDirector.click())
			cb.pressed.connect(func() -> void: _set_acc_color(slot, idx))
			crow.add_child(cb)
			_buttons.append(cb)
			_acc_color_buttons[slot].append(cb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		_acc_kind_buttons[slot] = {}
		var kinds: Array = [""] + Accessories.KINDS[slot]
		for k in kinds:
			var kind: String = k
			var label: String = "なし" if kind == "" else Accessories.KIND_NAMES[kind]
			var b := _button(label, func() -> void: _set_acc(slot, kind), Vector2(120, 48))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
			_acc_kind_buttons[slot][kind] = b
	# スタンプの言葉(次の試合で使う)と「シャッフル」「自分で作る」
	var wl := _label("スタンプの言葉", 24)
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(wl)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 10)
	col.add_child(wrow)
	var words_panel := PanelContainer.new()
	words_panel.add_theme_stylebox_override("panel", UiStyle.box(GameConfig.COLOR_PAPER, false, 16, 3))
	words_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrow.add_child(words_panel)
	_words_label = _label("", 22)
	_words_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	words_panel.add_child(_words_label)
	wrow.add_child(_button("シャッフル", func() -> void: _shuffle_words(), Vector2(150, 58), true))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	col.add_child(brow)
	var make := _button("言葉を自分で作る ▶", func() -> void: _show_words(), Vector2(0, 56))
	make.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(make)
	if GameConfig.SHOW_PHOTO_MODE:
		var bots := _button("ボットの名前(宣伝用) ▶", func() -> void: _show_bots(), Vector2(0, 56))
		bots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		brow.add_child(bots)


# --- 自作のスタンプの言葉: 絵文字は決まっていて、言葉だけ変えられる(6文字まで・使えない言葉はチェック) ---

func _build_words() -> void:
	var s := _new_screen("words")
	_top_bar(s, "スタンプの言葉", func() -> void: _show("acc"))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 220
	m.offset_right = -220
	m.add_child(col)
	col.add_child(_label(tr("%d文字まで。絵文字は変わりません") % WordFilter.MAX_LEN, 24))
	for k in Stamps.ALL:
		var kind: String = k
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		col.add_child(row)
		var emoji := _label(Texts.STAMP_EMOJI[kind], 44)
		emoji.custom_minimum_size = Vector2(70, 0)
		row.add_child(emoji)
		if OS.has_feature("web"):
			# スマホのブラウザ: 入力の窓で聞く(名前と同じ)
			var b := _button("", func() -> void: _ask_word(kind), Vector2(0, 66))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(b)
			_word_buttons[kind] = b
		else:
			var e := LineEdit.new()
			e.max_length = WordFilter.MAX_LEN
			e.placeholder_text = Profile.my_stamp_word(kind)
			e.custom_minimum_size = Vector2(0, 66)
			e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			e.add_theme_font_override("font", HudFont.get_font())
			e.add_theme_font_size_override("font_size", 30)
			e.add_theme_stylebox_override("normal", UiStyle.box(GameConfig.COLOR_PAPER))
			e.add_theme_stylebox_override("focus", UiStyle.box(GameConfig.COLOR_PAPER))
			e.add_theme_color_override("font_color", GameConfig.COLOR_INK)
			e.text_submitted.connect(func(t: String) -> void: _set_word(kind, t))
			e.focus_exited.connect(func() -> void: _set_word(kind, e.text))
			row.add_child(e)
			_word_edits[kind] = e
	_hide_words_button = _button("", func() -> void: _toggle_hide_words(), Vector2(0, 62))
	col.add_child(_hide_words_button)
	_update_words()


# --- 宣伝用: ボット1〜9の名前(空ならふつうの「ボット1」など)。次に始める試合から使う ---

func _build_bots() -> void:
	var s := _new_screen("bots")
	_top_bar(s, "ボットの名前(宣伝用)", func() -> void: _show("acc"))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body(s).add_child(col)
	col.add_child(_label(tr("ボットの名前(宣伝用・開発用。空ならふつうの名前。次の試合から)"), 22))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	_bot_edits.clear()
	for i in Profile.BOT_NAME_SLOTS:
		var slot := i
		if OS.has_feature("web"):
			var b := _button("", func() -> void: _ask_bot_name(slot), Vector2(250, 56))
			grid.add_child(b)
			_bot_edits.append(b)
		else:
			var e := LineEdit.new()
			e.max_length = Profile.NAME_MAX
			e.placeholder_text = "ボット%d" % (slot + 1)
			e.custom_minimum_size = Vector2(250, 56)
			e.add_theme_font_override("font", HudFont.get_font())
			e.add_theme_font_size_override("font_size", 26)
			e.add_theme_stylebox_override("normal", UiStyle.box(GameConfig.COLOR_PAPER))
			e.add_theme_stylebox_override("focus", UiStyle.box(GameConfig.COLOR_PAPER))
			e.add_theme_color_override("font_color", GameConfig.COLOR_INK)
			e.text_submitted.connect(func(t: String) -> void: _set_bot_name(slot, t))
			e.focus_exited.connect(func() -> void: _set_bot_name(slot, e.text))
			grid.add_child(e)
			_bot_edits.append(e)
	col.add_child(_button("全部ふつうの名前にもどす", func() -> void: _clear_bot_names(), Vector2(0, 60)))


func _show_bots() -> void:
	_show("bots")
	_update_bot_names()


func _ask_bot_name(slot: int) -> void:
	var names := Profile.clean_bot_names(Profile.bot_names)
	_web_input.ask(tr("ボット%dの名前(空ならふつうの名前)") % (slot + 1), str(names[slot]), Profile.NAME_MAX,
			func(t: String) -> void: _set_bot_name(slot, t))


func _set_bot_name(slot: int, text: String) -> void:
	var names := Profile.clean_bot_names(Profile.bot_names)
	names[slot] = Profile.clean_name(text) if text.strip_edges() != "" else ""
	Profile.bot_names = names
	Profile.save()
	_update_bot_names()


func _clear_bot_names() -> void:
	Profile.bot_names = []
	Profile.save()
	_update_bot_names()


func _update_bot_names() -> void:
	var names := Profile.clean_bot_names(Profile.bot_names)
	for i in _bot_edits.size():
		var n: String = names[i]
		if _bot_edits[i] is LineEdit:
			var e := _bot_edits[i] as LineEdit
			if not e.has_focus():
				e.text = n
		else:
			(_bot_edits[i] as Button).text = n if n != "" else tr("ボット%d") % (i + 1)


# --- 合言葉の入力(4桁を数字ボタンで。スマホでもキーボードいらず) ---

func _build_join() -> void:
	var s := _new_screen("join")
	_top_bar(s, "部屋に入る", func() -> void: _open_setup("multi"))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 300
	m.offset_right = -300
	m.add_child(col)
	_code_label = _label("合言葉: ____", 44)
	col.add_child(_code_label)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)
	for d in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "けす", "0", "入る"]:
		var digit: String = d
		var b := _button(digit, func() -> void: _on_key(digit), Vector2(0, 72), digit == "入る")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)


func _show_join() -> void:
	_show("join")
	_code = ""
	_update_code()
	set_status("ホストの画面に出ている4桁の数字を入れてください")


func _on_key(key: String) -> void:
	match key:
		"けす":
			_code = _code.substr(0, maxi(_code.length() - 1, 0))
		"入る":
			if _code.length() == 4:
				join_pressed.emit(_code)
			else:
				set_status("4桁入れてください")
		_:
			if _code.length() < 4:
				_code += key
	_update_code()


func _update_code() -> void:
	_code_label.text = tr("合言葉: %s") % (_code + "____".substr(0, 4 - _code.length()))


# --- 待合室(ホスト): 合言葉・入っている人数・人数と舞台(ホストが選ぶ)・スタート ---

func _build_host_room() -> void:
	var s := _new_screen("host")
	_top_bar(s, "待合室", Callable())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 260
	m.offset_right = -260
	m.add_child(col)
	_host_info = _label("", 24)
	col.add_child(_host_info)
	_host_members = _label("", 22)
	col.add_child(_host_members)
	_build_players_row(col)
	_build_stage_row(col)
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 10)
	col.add_child(orow)
	_build_rounds_row(orow)
	orow.add_child(_oni_want_button())
	var start := _button("スタート", func() -> void: start_pressed.emit(), Vector2(0, 90), true)
	UiStyle.button(start, true, 40)
	col.add_child(start)


## ホスト: 合言葉と、入っている人数を出す
func show_host(code: String, joined: int) -> void:
	_show("host")
	_host_info.text = tr("合言葉: %s\n入っている人: %d人(あなたをふくむ)\n足りない席はボットが座ります") % [code, joined]
	_update_oni_buttons()


# --- 参加者の待ち画面(ホストが選んだ舞台も見える) ---

func _build_guest_wait() -> void:
	var s := _new_screen("wait")
	_top_bar(s, "待合室", Callable())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 200
	m.offset_right = -200
	m.add_child(col)
	_wait_info = _label("", 28)
	col.add_child(_wait_info)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 14)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(srow)
	_wait_stage_icon = StageIcon.new()
	_wait_stage_icon.custom_minimum_size = Vector2(110, 74)
	_wait_stage_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	srow.add_child(_wait_stage_icon)
	_wait_stage_label = _label("", 30)
	_wait_stage_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	srow.add_child(_wait_stage_label)
	_wait_stage_icon.visible = false
	_wait_stage_label.visible = false
	_wait_rounds = _label("", 26)
	_wait_rounds.visible = false
	col.add_child(_wait_rounds)
	_wait_members = _label("", 22)
	col.add_child(_wait_members)
	var wb := _oni_want_button()
	wb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wb.custom_minimum_size = Vector2(320, 64)
	col.add_child(wb)


## 参加者: ホストがスタートするのを待つ(stage: ホストが選んだ舞台。"" なら出さない)
func show_waiting(text: String, stage: String = "", rounds: int = 0) -> void:
	_show("wait")
	_wait_info.text = text
	_wait_rounds.visible = rounds > 0
	if rounds > 0:
		_wait_rounds.text = tr("ラウンド: %d") % rounds
	_update_oni_buttons()
	_wait_stage_icon.visible = stage != ""
	_wait_stage_label.visible = stage != ""
	if stage != "":
		_wait_stage_icon.stage = stage
		_wait_stage_label.text = tr("舞台: %s") % Items.stage_name(stage)


# --- 設定(⚙): 言語・音の大きさ・バージョン ---

func _build_settings() -> void:
	var s := _new_screen("settings")
	_top_bar(s, "設定", func() -> void: show_menu())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 280
	m.offset_right = -280
	m.add_child(col)
	# 言語の切りかえ(どの言語の人にもわかるように、地球の印と言語の名前で)
	_lang_button = _button("", func() -> void: language_pressed.emit(), Vector2(0, 70))
	col.add_child(_lang_button)
	_update_language_button()
	_volume_panel = VolumePanel.new()
	col.add_child(_volume_panel)
	# 文字の大きさ: 小・中・大(端末に覚えておく。ゲーム中の⚙メニューからも変えられる)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(trow)
	var tl := _label("文字の大きさ:", 26)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trow.add_child(tl)
	_text_size_buttons.clear()
	for i in UiScale.TEXT_SIZES.size():
		var k := i
		var b := _button(UiScale.TEXT_SIZE_NAMES[i], func() -> void:
			UiScale.set_text_size(k)
			_update_text_size_buttons(), Vector2(0, 60))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trow.add_child(b)
		_text_size_buttons.append(b)
	_update_text_size_buttons()
	# 全画面(全画面にできる端末だけ。iPhone の Safari などでは出さない)
	if UiScale.can_fullscreen():
		_fullscreen_button = _button("", func() -> void:
			UiScale.set_fullscreen(not UiScale.is_fullscreen()), Vector2(0, 60))
		col.add_child(_fullscreen_button)
		get_viewport().size_changed.connect(_update_fullscreen_button)
		_update_fullscreen_button()
	# どのバージョンか(古いページが残っていないか確かめる用)
	# (テストメニューがオンなら、ここを続けて TEST_MENU_TAPS 回タップするとテストメニューが開く)
	var ver := Button.new()
	ver.text = "ver. " + BuildInfo.ID
	ver.flat = true
	ver.focus_mode = Control.FOCUS_NONE
	ver.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ver.add_theme_font_override("font", HudFont.get_font())
	ver.add_theme_font_size_override("font_size", 20)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		ver.add_theme_color_override(c, GameConfig.COLOR_INK.lightened(0.3))
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		ver.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	ver.pressed.connect(_on_version_tap)
	_buttons.append(ver)
	col.add_child(ver)


var _text_size_buttons: Array[Button] = []
var _fullscreen_button: Button


## 選んでいる文字の大きさを、オレンジに
func _update_text_size_buttons() -> void:
	for i in _text_size_buttons.size():
		UiStyle.button(_text_size_buttons[i], i == Profile.text_size, 26)


func _update_fullscreen_button() -> void:
	if _fullscreen_button:
		_fullscreen_button.text = UiScale.fullscreen_label()


# --- ラウンド数・最初の鬼 ---

## 「ラウンド: [3] [5]」(選んでいるほうがオレンジ)。ひとりの準備画面と、ホストの待合室
func _build_rounds_row(parent: Container) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var l := _label("ラウンド:", 24)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var pair := []
	for n in GameConfig.ROUNDS_CHOICES:
		var k: int = n
		var b := _button(str(k), func() -> void: _set_rounds(k), Vector2(64, 54))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(b)
		pair.append(b)
	_rounds_buttons.append(pair)
	_update_rounds_buttons()


func _set_rounds(n: int) -> void:
	Profile.rounds = Profile.clean_rounds(n)
	Profile.save()
	_update_rounds_buttons()
	room_changed.emit()


func _update_rounds_buttons() -> void:
	for pair in _rounds_buttons:
		for i in (pair as Array).size():
			var b: Button = pair[i]
			UiStyle.button(b, GameConfig.ROUNDS_CHOICES[i] == Profile.rounds, 28)


## 「鬼やりたい!🙋」(みんなで遊ぶ。押すと名札に🙋。もう一度押すと取り消し)
func _oni_want_button() -> Button:
	var b := _button("鬼やりたい!🙋", func() -> void:
		Profile.oni_want = not Profile.oni_want
		_update_oni_buttons()
		oni_want_changed.emit(), Vector2(0, 58))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_oni_want_buttons.append(b)
	return b


func _update_oni_buttons() -> void:
	if _oni_first_button:
		_oni_first_button.text = ("☑ " if Profile.oni_first else "☐ ") + tr("最初に鬼をやる")
		UiStyle.button(_oni_first_button, Profile.oni_first, 24)
	for b in _oni_want_buttons:
		UiStyle.button(b, Profile.oni_want, 24)


## 待合室のメンバー一覧: [{"name", "want"}]。🙋は「鬼やりたい!」を押している人
func set_members(list: Array) -> void:
	var parts := []
	for m in list:
		parts.append(str(m.get("name", "?")) + ("🙋" if m.get("want", false) else ""))
	var t := tr("メンバー: %s") % tr("・").join(parts) if not parts.is_empty() else ""
	if _host_members:
		_host_members.text = t
	if _wait_members:
		_wait_members.text = t


# --- テストメニュー(隠し。GameConfig.TEST_MENU_ENABLED のときだけ) ---
const TEST_EVENTS := ["blackout", "amanojaku", "prankster", "mirage", "none"]
const TEST_ROLES := ["", "oni", "minion", "normal"]
const TEST_MIRAGE := ["", "real", "fake", "fakeseat"]


## ⚙のバージョンの表示を、続けて TEST_MENU_TAPS 回タップしたら開く
func _on_version_tap() -> void:
	if not GameConfig.TEST_MENU_ENABLED:
		return
	var now := Time.get_ticks_msec()
	_ver_taps = _ver_taps + 1 if now - _ver_tap_at <= int(GameConfig.TEST_MENU_TAP_GAP * 1000.0) else 1
	_ver_tap_at = now
	if _ver_taps >= GameConfig.TEST_MENU_TAPS:
		_ver_taps = 0
		_test["players"] = players
		_update_test_menu()
		_show("test")


static func test_event_name(k: String) -> String:
	match k:
		"blackout":
			return "停電"
		"amanojaku":
			return "あまのじゃく"
		"prankster":
			return "いたずらっ子"
		"mirage":
			return "蜃気楼"
	return "イベントなし"


static func test_role_name(k: String) -> String:
	match k:
		"oni":
			return "鬼"
		"minion":
			return "手下"
		"normal":
			return "ふつう(座っている人)"
	return "おまかせ"


static func test_mirage_name(k: String) -> String:
	match k:
		"real":
			return "本物が見える人"
		"fake":
			return "蜃気楼チーム"
		"fakeseat":
			return "ニセの落とし物の席の人"
	return "おまかせ"


func _build_test_menu() -> void:
	var s := _new_screen("test")
	_top_bar(s, "テストメニュー", func() -> void: _show("settings"))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := _body(s)
	m.offset_left = 200
	m.offset_right = -200
	m.add_child(col)
	_test_row(col, "イベント", "event", func(d: int) -> void: _test_cycle("event", TEST_EVENTS, d))
	_test_row(col, "自分の役", "role", func(d: int) -> void: _test_cycle("role", TEST_ROLES, d))
	_test_mirage_row = _test_row(col, "蜃気楼", "mirage", func(d: int) -> void: _test_cycle("mirage", TEST_MIRAGE, d))
	_test_row(col, "人数", "players", func(d: int) -> void:
		_test["players"] = clampi(int(_test["players"]) + d, GameConfig.PLAYER_COUNT_MIN, GameConfig.PLAYER_COUNT_MAX)
		_update_test_menu())
	_test_row(col, "ラウンド数", "rounds", func(d: int) -> void:
		_test["rounds"] = clampi(int(_test["rounds"]) + d, 1, Items.WEIGHTS.size())
		_update_test_menu())
	var start := _button("この設定で始める", func() -> void: test_start_pressed.emit(_test.duplicate()), Vector2(0, 80), true)
	UiStyle.button(start, true, 32)
	col.add_child(start)
	_update_test_menu()


## 1行: 「名前  [<]  値  [>]」
func _test_row(parent: VBoxContainer, title: String, key: String, step: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var t := _label(title, 24)
	t.custom_minimum_size = Vector2(170, 0)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(t)
	row.add_child(_button("<", func() -> void: step.call(-1), Vector2(70, 56)))
	var mid := PanelContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_theme_stylebox_override("panel", UiStyle.box(GameConfig.COLOR_PAPER, false, 14, 3))
	var l := UiStyle.label("", 26, GameConfig.COLOR_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mid.add_child(l)
	row.add_child(mid)
	row.add_child(_button(">", func() -> void: step.call(1), Vector2(70, 56)))
	_test_labels[key] = l
	return row


func _test_cycle(key: String, list: Array, d: int) -> void:
	_test[key] = list[posmod(list.find(_test[key]) + d, list.size())]
	_update_test_menu()


func _update_test_menu() -> void:
	if _test_labels.is_empty():
		return
	(_test_labels["event"] as Label).text = tr(test_event_name(_test["event"]))
	(_test_labels["role"] as Label).text = tr(test_role_name(_test["role"]))
	(_test_labels["mirage"] as Label).text = tr(test_mirage_name(_test["mirage"]))
	(_test_labels["players"] as Label).text = tr("%d人") % int(_test["players"])
	(_test_labels["rounds"] as Label).text = tr("%dラウンド") % int(_test["rounds"])
	_test_mirage_row.visible = _test["event"] == "mirage"


# --- 名前・色・小物・言葉 ---

func _set_acc(slot: String, kind: String) -> void:
	var a := Accessories.clean(Profile.accessories)
	a[slot] = kind
	Profile.accessories = a
	Profile.save()
	_acc_preview.set_accessories(a)
	_update_acc()
	profile_changed.emit()


func _set_acc_color(slot: String, idx: int) -> void:
	var a := Accessories.clean(Profile.accessories)
	a[slot + "_c"] = idx
	# 色を選んだら、つけていなければつける(いちばん目の形)
	if a[slot] == "":
		a[slot] = Accessories.KINDS[slot][0]
	Profile.accessories = a
	Profile.save()
	_acc_preview.set_accessories(a)
	_update_acc()
	profile_changed.emit()


## 選んでいる形のボタンはオレンジ、選んでいる色は太いふち
func _update_acc() -> void:
	var a := Accessories.clean(Profile.accessories)
	for slot in _acc_kind_buttons:
		for kind in _acc_kind_buttons[slot]:
			var b: Button = _acc_kind_buttons[slot][kind]
			UiStyle.button(b, a[slot] == kind, 26)
		var list: Array = _acc_color_buttons[slot]
		for i in list.size():
			var c: Color = Accessories.COLORS[i]
			var chosen := int(a[slot + "_c"]) == i
			var st := UiStyle.box(c, false, 20, 5 if chosen else 2)
			st.border_color = GameConfig.COLOR_ACCENT if chosen else GameConfig.COLOR_INK
			for k in ["normal", "hover", "pressed", "hover_pressed"]:
				(list[i] as Button).add_theme_stylebox_override(k, st)
	UiStyle.refit_all()


func _show_words() -> void:
	_show("words")
	_update_words()


func _ask_word(kind: String) -> void:
	var now: String = Profile.my_stamp_word(kind)
	_web_input.ask(tr("%s の言葉(%d文字まで)") % [Texts.STAMP_EMOJI[kind], WordFilter.MAX_LEN], now, WordFilter.MAX_LEN,
			func(t: String) -> void:
				if t != "":
					_set_word(kind, t))


## 言葉を決める: チェックを通ったら保存。だめなら理由を出して、前の言葉のまま
func _set_word(kind: String, text: String) -> void:
	var w := text.strip_edges()
	if w == "" or w == Texts.stamp_word(kind, int(Profile.stamp_pick.get(kind, 0))):
		Profile.stamp_words.erase(kind)
	else:
		var why := WordFilter.check(w)
		if why != "":
			set_status(WordFilter.reason_text(why))
			_update_words()
			return
		Profile.stamp_words[kind] = w
	Profile.save()
	set_status("")
	_update_words()
	profile_changed.emit()


## 「シャッフル」: 自作の言葉をやめて、3つの言葉をその場で引き直す(何度でも)
func _shuffle_words() -> void:
	Profile.shuffle_words()
	_update_words()
	profile_changed.emit()


func _toggle_hide_words() -> void:
	Profile.hide_custom_words = not Profile.hide_custom_words
	Profile.save()
	_update_words()


func _update_words() -> void:
	for k in Stamps.ALL:
		var word: String = Profile.stamp_words.get(k, "")
		if _word_buttons.has(k):
			(_word_buttons[k] as Button).text = tr("%s(タップで変える)") % Profile.my_stamp_word(k)
		if _word_edits.has(k):
			var e: LineEdit = _word_edits[k]
			if not e.has_focus():
				e.text = word
	if _hide_words_button:
		_hide_words_button.text = tr("ほかの人の自作の言葉: %s") % (tr("表示しない(シャッフルの言葉で表示)") if Profile.hide_custom_words else tr("表示する"))
	# きせかえの中の、今の3つの言葉(次の試合で使う)
	if _words_label:
		var parts := PackedStringArray()
		for k in Stamps.ALL:
			parts.append(Profile.my_stamp_word(k) + Texts.STAMP_EMOJI[k])
		_words_label.text = "  ".join(parts)
		_words_label.add_theme_font_size_override("font_size", UiStyle.fit_size(_words_label.text, 22, 400.0, 12))


func _ask_name() -> void:
	_web_input.ask(tr("名前(%d文字まで)") % Profile.NAME_MAX, "" if _name_unset() else Profile.player_name, Profile.NAME_MAX,
			func(t: String) -> void:
				if t != "":
					_set_name(t))


func _ask_color() -> void:
	_web_input.ask(tr("カラーコード(例: #4D96FF)"), "#" + Profile.color.to_html(false), 9, _set_color_code)


func _set_color_code(t: String) -> void:
	if t == "":
		return
	var c := Profile.parse_color(t, Color(0, 0, 0, 0))
	if c.a == 0.0:
		set_status("カラーコードが読めませんでした(例: #4D96FF)")
		return
	_set_color(c)


func _set_name(text: String) -> void:
	Profile.player_name = Profile.clean_name(text)
	Profile.save()
	_update_profile()
	profile_changed.emit()


func _set_color(c: Color) -> void:
	Profile.color = c
	Profile.save()
	_update_profile()
	profile_changed.emit()
	# 見本のキャラも、すぐ新しい色にする
	_acc_preview.prepare(Profile.color, Profile.accessories)


## 名前をまだ決めていない(はじめのままの「プレイヤー」)
func _name_unset() -> bool:
	return Profile.player_name == Profile.DEFAULT_NAME


func _update_profile() -> void:
	var unset := _name_unset()
	if _name_button:
		_name_button.text = (tr("名前を入れてね") if unset else Locale.actor_name(Profile.player_name)) + "  ✎"
		# 名前をまだ決めていないときは、目立つ色
		UiStyle.button(_name_button, unset, 36)
		UiStyle.fit(_name_button, 36, 560.0)
	if _name_edit:
		var st := UiStyle.box(Color("FFE27A") if unset else GameConfig.COLOR_PAPER, true, 18, 5 if unset else 3)
		_name_edit.add_theme_stylebox_override("normal", st)
		_name_edit.add_theme_stylebox_override("focus", st)
	if _name_hint:
		_name_hint.visible = unset
	for i in _color_buttons.size():
		var c: Color = Profile.COLORS[i]
		var chosen := c.is_equal_approx(Profile.color)
		var st := UiStyle.box(c, false, 30, 7 if chosen else 3)
		st.border_color = GameConfig.COLOR_ACCENT if chosen else GameConfig.COLOR_INK
		for k in ["normal", "hover", "pressed", "hover_pressed"]:
			_color_buttons[i].add_theme_stylebox_override(k, st)


func _change_players(d: int) -> void:
	players = clampi(players + d, GameConfig.PLAYER_COUNT_MIN, GameConfig.PLAYER_COUNT_MAX)
	Profile.players = players
	Profile.save()
	_update_players_button()
	room_changed.emit()


func _step_stage(d: int) -> void:
	var list: Array = Items.STAGES
	Profile.stage = list[posmod(list.find(Profile.stage) + d, list.size())]
	Profile.save()
	_update_stage_button()
	room_changed.emit()


func _update_stage_button() -> void:
	for l in _stage_labels:
		l.text = Items.stage_name(Profile.stage)
	for icon in _stage_icons:
		icon.stage = Profile.stage


func _update_language_button() -> void:
	if _lang_button:
		_lang_button.text = "🌐 " + str(Locale.NAMES.get(Locale.current(), Locale.current()))


## 言語を切りかえたあと: 名前・人数・スタンプの言葉など、% で作った文字を作り直す
## (そのままの文字は、Godot が自動で新しい言語にする)
func refresh_texts() -> void:
	_update_language_button()
	_update_profile()
	_update_players_button()
	_update_stage_button()
	_update_words()
	_update_oni_buttons()
	_update_test_menu()
	if _screen == "setup":
		_setup_title.text = tr("ひとりで遊ぶ") if _setup_mode == "solo" else tr("みんなで遊ぶ")


func _update_players_button() -> void:
	for l in _players_labels:
		l.text = tr("%d人") % players
	# 端まで来たら、その向きのボタンは薄くする
	for b in _players_minus:
		b.disabled = players <= GameConfig.PLAYER_COUNT_MIN
	for b in _players_plus:
		b.disabled = players >= GameConfig.PLAYER_COUNT_MAX


## 入口にもどる
func show_menu() -> void:
	_tutorial_bubble.visible = Profile.tutorial < 2
	_show("entrance")


func set_status(text: String) -> void:
	if _status:
		_status.text = text


# --- 部品 ---

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", HudFont.get_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GameConfig.COLOR_INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, on_press: Callable, min_size := Vector2(0, 66), accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	UiStyle.button(b, accent, 28)
	b.pressed.connect(func() -> void: AudioDirector.click())
	b.pressed.connect(on_press)
	_buttons.append(b)
	# 英語など言葉が長くても、ボタンからはみ出さないように(広がるボタンは、半分の幅を目安に)
	UiStyle.fit(b, 28, (min_size.x if min_size.x > 0.0 else 400.0) - 28.0)
	return b


## スマホの指: 見えているボタンの上をタップしたら押す(PC のマウスは、ボタンがそのまま受け取る)
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventScreenTouch or not event.pressed:
		return
	for b in _buttons:
		if b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(event.position):
			b.pressed.emit()
			get_viewport().set_input_as_handled()
			return
