class_name TouchControls
extends CanvasLayer
## スマホ用の画面ボタン。押すとキーボードと同じ操作(アクション)を送るだけ。
## スマホでは指ごとに扱うので、2本指で同時に押せる。PC ではマウスでクリックして使える。

## ボタンと操作の組 [{"button": Button, "action": String}]
var _buttons := []
## 座っているときだけ出すボタン / 鬼のときだけ出すボタン
var _seated_buttons: Array[Button] = []
var _oni_buttons: Array[Button] = []
## 座っていて、追いかけっこ中だけ出すボタン(バナナの皮)
var _chase_buttons: Array[Button] = []
## 追いかけっこで走っているときのボタン(◀ 内側へ・外側へ ▶)。ジャンプは画面のタップ
var _runner_buttons: Array[Button] = []
var _look_button: Button
## 鬼の「牛乳をかける」ボタンと、表示中の残り回数
var _milk_button: Button
var _milk_label: Label
## 海辺の舞台: 牛乳のかわりに水鉄砲
var _water := false
## 鬼の技: "eraser"(黒板消し)/ "water"(水鉄砲)/ "camera"(カメラのフラッシュ)
var _tool := "eraser"
## 「落とす」「フェイク」のボタンの落とし物の絵(ラウンドごとに変わる)
var _item_icons: Array[ButtonIcon] = []
var _milk_badge: Label
var _milk_icon: ButtonIcon
var _milk_inner: Panel
var _milk_shown := -1
## お手つきで抜けて、真ん中で見ているか(振り向くボタンを隠す)
var _out := false
## ⚙ボタンで開くメニューと、その中の「あそびかた」
var _menu: PanelContainer
var _help_panel: PanelContainer
var _volume_panel: PanelContainer
var _volume_sliders: VolumePanel
var _personality_button: Button
## 画面のゆれ(お手つきのとき)のオン・オフ
var _shake_button: Button
var _text_size_button: Button
var _fullscreen_button: Button
var _menu_grid: GridContainer
## メニューを3列にする画面の高さ(これより低いとき)
const MENU_THREE_COLUMNS_H := 680.0
var _language_button: Button
var _stick: VirtualStick
## 鬼の「落とす」ボタンと、その名前(「〇〇の/うしろに落とす」)
var _drop_button: Button
var _drop_label: Label
var _drop_shown := "?"
## いま追いかけっこで走っているか(走り始めを見つける)
var _stick_chase := false
## 「振り向く」ボタンの矢印・文字・残りの回数のバッジ
var _look_arrow: Control
var _look_title: Label
var _look_badge: PanelContainer
var _look_badge_label: Label
var _looks_shown := -2
var _mode := []
## 結果カードが出ている間は、ゲーム用のボタンを隠す(⚙は残す)
var _result := false
## 押している指の番号 -> 操作
var _touch_action := {}


## ドキドキのハート(振り向くボタンの左上の角から飛び出す)。ボタンよりうしろに置く(ボタンの絵や文字を隠さない)
var heart: ButtonHeart
var _bulge_on := false
var _look_base_pos := Vector2.ZERO


func _ready() -> void:
	layer = 2
	heart = ButtonHeart.new()
	add_child(heart)
	# 右下: 振り向く(押している間)
	_look_button = _add_button("", "look_back", Vector2(1, 1), Rect2(-UiStyle.SAFE - 220, -250, 220, 220), 36)
	_seated_buttons.append(_look_button)
	# 0 回のときは灰色(押せない)
	var gray := UiStyle.box(Color("B9B4AC"))
	_look_button.add_theme_stylebox_override("disabled", gray)
	_build_look_face(_look_button)
	# 鬼のとき: 右下に「落とす」、その左に「牛乳」と「フェイク」
	# (「止まる」ボタンはない。スティックを歩く向きと反対に倒すと止まり、倒し続けると戻る)
	var drop := _add_button("", "oni_drop", Vector2(1, 1), Rect2(-UiStyle.SAFE - 220, -250, 220, 220), 36)
	_drop_label = _icon_face(drop, "drop", "落とす", Vector2(96, 80), 32, GameConfig.COLOR_PAPER)
	_drop_button = drop
	_item_icons.append(drop.get_child(drop.get_child_count() - 1).get_child(0) as ButtonIcon)
	_oni_buttons.append(drop)
	# 牛乳(押す→「えいっ」になる→座っている人をタップしてかける。もう一度押すとやめる。1ラウンド1回)
	_milk_button = _add_button("", "oni_milk", Vector2(1, 1), Rect2(-UiStyle.SAFE - 385, -250, 150, 118), 24)
	# 白地に青の内枠
	_milk_inner = Panel.new()
	_milk_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = ButtonIcon.MILK_BLUE
	inner.set_border_width_all(5)
	inner.set_corner_radius_all(12)
	_milk_inner.add_theme_stylebox_override("panel", inner)
	_milk_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_milk_inner.offset_left = 7
	_milk_inner.offset_top = 7
	_milk_inner.offset_right = -7
	_milk_inner.offset_bottom = -7
	_milk_button.add_child(_milk_inner)
	_milk_label = _icon_face(_milk_button, "eraser", "黒板消し", Vector2(60, 62), 24, GameConfig.COLOR_INK)
	_milk_icon = _milk_button.get_child(_milk_button.get_child_count() - 1).get_child(0) as ButtonIcon
	_milk_badge = _corner_badge(_milk_button, Vector2(150 - 40, -18))
	_oni_buttons.append(_milk_button)
	var fake := _add_button("", "oni_feint", Vector2(1, 1), Rect2(-UiStyle.SAFE - 385, -122, 150, 92), 22)
	_icon_face(fake, "fake", "フェイク", Vector2(84, 46), 22, GameConfig.COLOR_INK)
	_item_icons.append(fake.get_child(fake.get_child_count() - 1).get_child(0) as ButtonIcon)
	_oni_buttons.append(fake)
	# 追いかけっこ中のバナナの皮(下のまん中)
	_chase_buttons.append(_add_button("鬼にバナナ", "banana_oni", Vector2(0.5, 1), Rect2(-300, -110, 280, 90), 28))
	_chase_buttons.append(_add_button("追う人にバナナ", "banana_chaser", Vector2(0.5, 1), Rect2(20, -110, 280, 90), 28))
	# 左下: 走るためのスティック
	var stick := VirtualStick.new()
	add_child(stick)
	stick.anchor_left = 0
	stick.anchor_right = 0
	stick.anchor_top = 1
	stick.anchor_bottom = 1
	stick.offset_left = UiStyle.SAFE
	stick.offset_top = -30 - VirtualStick.SIZE
	stick.offset_right = UiStyle.SAFE + VirtualStick.SIZE
	stick.offset_bottom = -30
	_stick = stick
	# 右上: ⚙ボタン(開発用の操作や「あそびかた」はメニューの中)
	var gear := _add_button("", "", Vector2(1, 0), Rect2(-UiStyle.SAFE - 64, 14, 64, 58), 28, toggle_menu)
	_add_gear_icon(gear)
	_build_menu()
	set_oni_mode(false)


## 「振り向く」ボタンの中身: まん中に回る矢印(↻)と「振り向く」、右上の角に残りの回数のバッジ
func _build_look_face(b: Button) -> void:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 2)
	b.add_child(col)
	var arrow := Control.new()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.custom_minimum_size = Vector2(0, 110)
	arrow.draw.connect(_draw_turn_arrow.bind(arrow))
	col.add_child(arrow)
	_look_arrow = arrow
	var title := UiStyle.label("振り向く", 30, GameConfig.COLOR_PAPER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	UiStyle.fit(title, 30, 196.0)
	_look_title = title
	# 右上の角の数字バッジ(白い丸に黒枠)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = GameConfig.COLOR_PAPER
	st.border_color = GameConfig.COLOR_INK
	st.set_border_width_all(4)
	st.set_corner_radius_all(32)
	badge.add_theme_stylebox_override("panel", st)
	badge.custom_minimum_size = Vector2(64, 64)
	var num := UiStyle.label("2", 36, GameConfig.COLOR_INK)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(num)
	b.add_child(badge)
	badge.position = Vector2(220 - 44, -20)
	badge.visible = false
	_look_badge = badge
	_look_badge_label = num


## 回る矢印(↻): 太い弧と、その先の三角。押している間は少し回る
func _draw_turn_arrow(c: Control) -> void:
	var center := c.size / 2.0
	var r := 36.0
	var color := GameConfig.COLOR_PAPER
	var spin := 0.5 if Input.is_action_pressed("look_back") else 0.0
	var start := deg_to_rad(-60.0) + spin
	var end := deg_to_rad(230.0) + spin
	c.draw_arc(center, r, start, end, 40, color, 12.0, true)
	# 矢じり(弧の終わりの向きに)
	var tip := center + Vector2(cos(end), sin(end)) * r
	var along := Vector2(-sin(end), cos(end))
	var out := Vector2(cos(end), sin(end))
	c.draw_colored_polygon(PackedVector2Array([
		tip + along * 20.0,
		tip - out * 18.0 - along * 4.0,
		tip + out * 18.0 - along * 4.0,
	]), color)


## 「振り向く」ボタンの残りの回数(-1 = 数えない場面: 追いかけっこ中・勝敗のあと)。
## 右上のバッジに数字で出し、0 回になったらボタン全体を灰色にして押せなくする
func set_looks_left(n: int, looking := false) -> void:
	if _look_arrow:
		_look_arrow.queue_redraw()
	if n == _looks_shown and looking == _look_busy:
		return
	_looks_shown = n
	_look_busy = looking
	# 右上の数字のバッジは出さない(試遊の結果。回数は0回で灰色になることだけで伝える)
	_look_badge.visible = false
	_look_badge_label.text = str(maxi(n, 0))
	# 押せないとき(回数が0・振り向いている間)は、灰色で薄く
	var empty := n == 0 or looking
	_look_button.disabled = empty
	_look_button.modulate.a = 0.55 if empty else 1.0
	if n == 0:
		_release_action("look_back")


var _look_busy := false


## 牛乳ボタンの見た目: 使える(白地に青の内枠・牛乳びん)/相手を選んでいる(青く光る・かたむけたパック・「えいっ」)/
## 使ったあと(灰色・倒れた空っぽのパック・「からっぽ」・押せない)。右上の角に残りの回数
## このラウンドの落とし物の絵にする(ButtonIcon.item_key)
func set_item_icon(key: String) -> void:
	for ic in _item_icons:
		if ic:
			ic.item = key


func set_water(v: bool) -> void:
	set_tool("water" if v else "eraser")


func set_tool(tool: String) -> void:
	if _tool == tool:
		return
	_tool = tool
	_water = tool == "water"
	# 次の set_milk_state で描き直す
	_milk_shown = -99


func set_milk_state(n: int, aiming: bool) -> void:
	var key := n * 2 + (1 if aiming else 0)
	if key == _milk_shown:
		return
	_milk_shown = key
	var empty := n <= 0
	_milk_button.disabled = empty
	_milk_badge.text = str(maxi(n, 0))
	var normal: StyleBoxFlat
	if empty:
		normal = UiStyle.box(Color("E6E1D8"), false)
		normal.border_color = Color("9A948C")
		_milk_icon.kind = _tool + "_empty"
		_milk_label.text = "フィルム切れ" if _tool == "camera" else "からっぽ"
		_milk_label.add_theme_color_override("font_color", Color("8A847C"))
	elif aiming:
		normal = UiStyle.box(ButtonIcon.MILK_BLUE, false)
		# 青く光る(まわりにうすい青のふち)
		normal.shadow_color = Color(ButtonIcon.MILK_BLUE, 0.45)
		normal.shadow_size = 10
		normal.shadow_offset = Vector2.ZERO
		_milk_icon.kind = _tool + "_pour"
		_milk_label.text = "えいっ"
		_milk_label.add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
	else:
		normal = UiStyle.box(GameConfig.COLOR_PAPER)
		_milk_icon.kind = _tool
		_milk_label.text = {"water": "水鉄砲", "camera": "カメラ"}.get(_tool, "黒板消し")
		_milk_label.add_theme_color_override("font_color", GameConfig.COLOR_INK)
	_milk_inner.visible = not empty and not aiming
	# (右下の角のボタンは、少し半透明。使えないときは薄く)
	normal.bg_color.a = CORNER_ALPHA
	_milk_button.modulate.a = 0.55 if empty else 1.0
	UiStyle.refit_all()
	for st in ["normal", "hover", "disabled"]:
		_milk_button.add_theme_stylebox_override(st, normal)
	var badge_style := _milk_badge.get_parent().get_theme_stylebox("panel") as StyleBoxFlat
	badge_style.border_color = Color("9A948C") if empty else GameConfig.COLOR_INK
	_milk_badge.add_theme_color_override("font_color", Color("8A847C") if empty else GameConfig.COLOR_INK)
	if empty:
		_release_action("oni_milk")


## ボタンの中身: 上に絵、下に名前
func _icon_face(b: Button, icon: String, text: String, icon_size: Vector2, font_size: int, color: Color) -> Label:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 2)
	b.add_child(col)
	var ic := ButtonIcon.make(icon, icon_size)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(ic)
	var l := UiStyle.label(text, font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	UiStyle.fit(l, font_size, b.offset_right - b.offset_left - 14.0)
	return l


## ボタンの右上の角の数字バッジ(白い丸に黒枠)
func _corner_badge(b: Button, pos: Vector2) -> Label:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = GameConfig.COLOR_PAPER
	st.border_color = GameConfig.COLOR_INK
	st.set_border_width_all(4)
	st.set_corner_radius_all(26)
	badge.add_theme_stylebox_override("panel", st)
	badge.custom_minimum_size = Vector2(52, 52)
	var num := UiStyle.label("1", 28, GameConfig.COLOR_INK)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(num)
	b.add_child(badge)
	badge.position = pos
	return num


## 鬼のとき/座っているとき/座っていて追いかけっこ中/お手つきで抜けたとき/走っているときで、出すボタンを切りかえる
func set_oni_mode(is_oni: bool, seated_in_chase: bool = false, out: bool = false, runner: bool = false) -> void:
	if _mode == [is_oni, seated_in_chase, _result, out, runner]:
		return
	_mode = [is_oni, seated_in_chase, _result, out, runner]
	_out = out
	for b in _seated_buttons:
		b.visible = not is_oni and not seated_in_chase and not _result and not out and not runner
	for b in _oni_buttons:
		b.visible = is_oni and not _result and not runner
	for b in _chase_buttons:
		b.visible = seated_in_chase and not _result
	for b in _runner_buttons:
		b.visible = runner and not _result
	# 切りかえで押しっぱなしになった指を離しておく
	for index in _touch_action.keys():
		var entry: Dictionary = _touch_action[index]
		_send(entry["action"], false)
		UiStyle.show_pressed(entry["button"], false)
	_touch_action.clear()


## A案の見た目でオレンジ地にするボタン(いちばん大事な操作)
const ACCENT_ACTIONS := ["look_back", "oni_drop"]


## ⚙の絵(歯車)
func _add_gear_icon(b: Button) -> void:
	UiStyle.add_gear_icon(b, 1.0, Vector2(-1, -2))


## ⚙メニュー: やり直し・役を変えて新試合・ロビーにもどる・上から見る・ボットの性格の表示・あそびかた・とじる
func _build_menu() -> void:
	_menu = _panel(Vector2(800, 0))
	var col: VBoxContainer = _menu.get_child(0)
	var title := UiStyle.label("メニュー", 30, GameConfig.COLOR_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	# (ボタンが多いので2列に並べる。1列だと画面の高さに入らず、上下がはみ出していた)
	var grid := GridContainer.new()
	_menu_grid = grid
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	col.add_child(grid)
	_menu_button(grid, "やり直し", _menu_action.bind("restart"))
	_menu_button(grid, "役を変えて新しい試合", _menu_action.bind("toggle_role"))
	_menu_button(grid, "ロビーにもどる", _menu_action.bind("back_to_lobby"))
	_menu_button(grid, "上から見る(確認用)", _menu_action.bind("debug_top_camera"))
	_personality_button = _menu_button(grid, "", _toggle_personality)
	_shake_button = _menu_button(grid, "", _toggle_shake)
	_language_button = _menu_button(grid, "", _menu_action.bind("toggle_language"))
	_menu_button(grid, "🔊 音の大きさ", _show_volume)
	# 文字の大きさ(押すたびに 小 → 中 → 大)と、全画面(全画面にできる端末だけ)
	_text_size_button = _menu_button(grid, "", func() -> void:
		UiScale.set_text_size((Profile.text_size + 1) % UiScale.TEXT_SIZES.size())
		_update_menu_texts()
		_recenter_menu.call_deferred())
	if UiScale.can_fullscreen():
		_fullscreen_button = _menu_button(grid, "", func() -> void:
			UiScale.set_fullscreen(not UiScale.is_fullscreen())
			_update_menu_texts.call_deferred())
	_menu_button(grid, "あそびかた", _show_help)
	_menu_button(grid, "チュートリアル(遊び方の練習)", _menu_action.bind("tutorial"))
	if GameConfig.SHOW_PHOTO_MODE:
		_menu_button(grid, "撮影モード(開発用)", _menu_action.bind("photo_mode"))
		_menu_button(grid, "UIを全部消す(撮影用・長押しで戻る)", _menu_action.bind("hide_ui"))
		_menu_button(grid, "次のラウンドを停電にする(開発用)", _menu_action.bind("debug_blackout_next"))
	for b in grid.get_children():
		(b as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_button(col, "とじる", close_menu, true)
	_update_menu_texts()

	# 音量(全体・BGM・効果音)
	_volume_panel = _panel(Vector2(560, 0))
	var vcol: VBoxContainer = _volume_panel.get_child(0)
	_volume_sliders = VolumePanel.new()
	vcol.add_child(_volume_sliders)
	# (心臓の音の大きさを確かめるため。効果音の音量に従う。BGM も下がる)
	if GameConfig.HEART_ENABLED:
		_menu_button(vcol, "心臓の音を試しに鳴らす", func() -> void:
			if AudioDirector.instance:
				AudioDirector.instance.test_heart())
	_menu_button(vcol, "とじる", close_menu, true)

	_help_panel = _panel(Vector2(760, 0))
	var hcol: VBoxContainer = _help_panel.get_child(0)
	var htitle := UiStyle.label("あそびかた", 30, GameConfig.COLOR_INK)
	htitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hcol.add_child(htitle)
	var body := UiStyle.label(HOW_TO_PLAY, 20, GameConfig.COLOR_INK)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(700, 0)
	hcol.add_child(body)
	_menu_button(hcol, "とじる", close_menu, true)


## あそびかたの文(長いので、翻訳ファイルではキー「HOW_TO_PLAY」でまとめて持つ)
const HOW_TO_PLAY := "HOW_TO_PLAY"


func _menu_action(action: String) -> void:
	_tap_action(action)
	close_menu()


func _toggle_shake() -> void:
	Profile.screen_shake = not Profile.screen_shake
	Profile.save()
	_update_menu_texts()


func _toggle_personality() -> void:
	_tap_action("toggle_personality")
	_update_menu_texts()


func _show_volume() -> void:
	_menu.visible = false
	_volume_panel.visible = true
	_volume_sliders.refresh()
	UiStyle.center(_volume_panel)


func _show_help() -> void:
	_menu.visible = false
	_help_panel.visible = true
	UiStyle.center(_help_panel)


## 言語を切りかえたあと: % で作った文字を作り直し、はみ出さない大きさにし直す
func refresh_texts() -> void:
	_update_menu_texts()
	_milk_shown = -1
	_looks_shown = -2


func _update_menu_texts() -> void:
	_language_button.text = "🌐 " + str(Locale.NAMES.get(Locale.current(), Locale.current()))
	_personality_button.text = tr("ボットの性格を表示: %s") % (tr("オン") if Profile.show_personality else tr("オフ"))
	_shake_button.text = tr("画面のゆれ: %s") % (tr("オン") if Profile.screen_shake else tr("オフ"))
	_text_size_button.text = UiScale.text_size_label()
	if _fullscreen_button:
		_fullscreen_button.text = UiScale.fullscreen_label()
	UiStyle.refit_all()


## 画面のまん中に出す白いパネル(中に縦に並べる)
func _panel(min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var st := UiStyle.box(GameConfig.COLOR_PAPER, true, 26, 5)
	st.set_content_margin_all(20)
	p.add_theme_stylebox_override("panel", st)
	add_child(p)
	p.custom_minimum_size = min_size
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	p.visible = false
	return p


func _menu_button(parent: Container, text: String, on_press: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	UiStyle.button(b, accent, 24)
	parent.add_child(b)
	b.pressed.connect(func() -> void: AudioDirector.click())
	b.pressed.connect(on_press)
	_buttons.append({"button": b, "action": "", "call": on_press})
	UiStyle.fit(b, 24, 370.0)
	return b


## 結果カードが出ている間: ゲーム用のボタンとスティックを隠す(⚙とメニューは使える)
func set_result_mode(v: bool) -> void:
	_result = v


## ジョイスティックは、立っているとき(鬼・追いかける人)だけ出す。
## chase = 追いかけっこで走っている: 上に「よける」。走り始めたら、ポンと出てゆれる(はじめの数回は指のお手本も)
func set_stick_visible(v: bool, chase: bool = false) -> void:
	v = v and not _result
	if _stick.visible != v:
		_stick.visible = v
	var run := v and chase
	_stick.set_dodge_label(run)
	if run and not _stick_chase:
		# 走った回数は端末に覚える(指のお手本は STICK_DEMO_RUNS 回まで)
		_stick.play_intro(Profile.chase_runs < GameConfig.STICK_DEMO_RUNS)
		Profile.chase_runs += 1
		Profile.save()
	_stick_chase = run


## 鬼の「落とす」ボタン: いま押したら落ちる人の名前を出す(「〇〇の/うしろに落とす」)。
## walking = 鬼が歩いている(落とす前)。歩いているのに落とせない場所(席と席のまん中・空いた席)では、ボタンを薄くする
func set_drop_target(target_name: String, walking: bool) -> void:
	var key := "%s|%s|%s" % [target_name, walking, TranslationServer.get_locale()]
	if key == _drop_shown:
		return
	_drop_shown = key
	var txt := tr("落とす") if target_name == "" else tr("%sの\nうしろに落とす") % target_name
	_drop_label.text = txt
	var base := 32 if target_name == "" else 26
	_drop_label.add_theme_font_size_override("font_size", UiStyle.fit_size(txt, base, 206.0, 12))
	_drop_button.modulate.a = 0.45 if walking and target_name == "" else 1.0


## いまの「落とす」ボタンの文字と薄さ(テスト用)
func drop_button_state() -> Dictionary:
	return {"text": _drop_label.text, "alpha": _drop_button.modulate.a}


## スティックの「気づかせる」動き(テスト・撮影用)
func stick() -> VirtualStick:
	return _stick


func toggle_menu() -> void:
	if _menu.visible or _help_panel.visible:
		close_menu()
	else:
		_update_menu_texts()
		_menu.visible = true
		# 画面が低いとき(文字を大きくしたスマホなど)は3列にする(それでも入らなければ、center が小さくする)
		var vp := get_viewport().get_visible_rect().size
		_menu_grid.columns = 3 if vp.y < MENU_THREE_COLUMNS_H and vp.x >= 1100.0 else 2
		UiStyle.center(_menu)


## 文字の大きさを変えたあと: 画面の大きさが変わるので、メニューを置き直す
func _recenter_menu() -> void:
	if _menu.visible:
		_menu.visible = false
		toggle_menu()


func close_menu() -> void:
	_menu.visible = false
	_help_panel.visible = false
	_volume_panel.visible = false


func is_menu_open() -> bool:
	return _menu.visible or _help_panel.visible or _volume_panel.visible


## 操作を1回押して離す(メニューから)
func _tap_action(action: String) -> void:
	_send(action, true)
	_send(action, false)


## 右下の角のボタン(振り向く・落とす・牛乳・フェイク): 元の大きさの CORNER_SCALE 倍にして、画面の右下の角に寄せる。
## 地は少し半透明(うしろのキャラが透けて見える)
const CORNER_ACTIONS := ["look_back", "oni_drop", "oni_milk", "oni_feint"]
const CORNER_SCALE := 0.7
## 元の並びの右下の角(右から SAFE、下から 30)と、新しい右下の角(右から・下から CORNER_MARGIN)
const CORNER_OLD := Vector2(-UiStyle.SAFE, -30)
const CORNER_MARGIN := 16.0
const CORNER_ALPHA := 0.82
## 指で「振り向く」をタップしたとき、振り向いたままでいる秒数(キーボードのスペースは押している間)
const LOOK_TAP_HOLD := 1.0


func _add_button(text: String, action: String, anchor: Vector2, rect: Rect2, font_size: int, on_press: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	# A案: 白地かオレンジ地、黒い太い枠、右下の影。スタンプはスタンプの色の文字
	var text_color := Color(0, 0, 0, 0)
	# キーボードのスペースでボタンが反応しないように、フォーカスを受けない(UiStyle.button の中で)
	UiStyle.button(b, action in ACCENT_ACTIONS, font_size, text_color)
	add_child(b)
	b.anchor_left = anchor.x
	b.anchor_right = anchor.x
	b.anchor_top = anchor.y
	b.anchor_bottom = anchor.y
	var r := rect
	if action in CORNER_ACTIONS:
		# 中身はそのままの大きさで作って、全体を小さくする(右下の角を基準に、並びもそのまま縮める)
		var corner_new := Vector2(-CORNER_MARGIN, -CORNER_MARGIN)
		r.position = corner_new + (rect.position - CORNER_OLD) * CORNER_SCALE
		b.scale = Vector2.ONE * CORNER_SCALE
		for sn in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb := (b.get_theme_stylebox(sn) as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.bg_color.a = CORNER_ALPHA
			b.add_theme_stylebox_override(sn, sb)
	b.offset_left = r.position.x
	b.offset_top = r.position.y
	b.offset_right = r.position.x + rect.size.x
	b.offset_bottom = r.position.y + rect.size.y
	# PC のマウス用(ボタンの上で離したときだけ。外にずらして離したら何もしない)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	else:
		b.pressed.connect(_tap_hold.bind(action))
	_buttons.append({"button": b, "action": action, "call": on_press})
	# 長い言葉(英語など)でもはみ出さないように
	if text != "":
		UiStyle.fit(b, font_size, rect.size.x - 28.0)
	return b


## スマホの指: ボタンの上に触れたら押す、その指を離したら離す
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		toggle_menu()
		return
	if event is InputEventScreenDrag:
		_drag_feedback(event as InputEventScreenDrag)
		return
	if not event is InputEventScreenTouch:
		return
	var t := event as InputEventScreenTouch
	if t.pressed:
		# あとから足した(上に重なっている)ボタンから調べる。メニューが開いているときはメニューの中だけ
		for k in range(_buttons.size() - 1, -1, -1):
			var entry: Dictionary = _buttons[k]
			var b: Button = entry["button"]
			if not b.is_visible_in_tree() or b.disabled or not button_rect(b).has_point(t.position):
				continue
			if is_menu_open() and not (_menu.is_ancestor_of(b) or _help_panel.is_ancestor_of(b) or _volume_panel.is_ancestor_of(b)):
				continue
			var call: Callable = entry.get("call", Callable())
			if call.is_valid():
				AudioDirector.click()
				call.call()
				get_viewport().set_input_as_handled()
				return
			# (押した瞬間には動かさない。ボタンの上で指を離したときだけ動く。外にずらして離したら何もしない)
			_touch_action[t.index] = entry
			UiStyle.show_pressed(b, true)
			get_viewport().set_input_as_handled()
			return
		if is_menu_open():
			# メニューの外や背景をタップしても、うしろの画面には届かない
			get_viewport().set_input_as_handled()
	elif _touch_action.has(t.index):
		var entry: Dictionary = _touch_action[t.index]
		_touch_action.erase(t.index)
		var b2: Button = entry["button"]
		UiStyle.show_pressed(b2, false)
		if b2.is_visible_in_tree() and not b2.disabled and button_rect(b2).grow(10.0).has_point(t.position):
			_tap_hold(entry["action"])
		get_viewport().set_input_as_handled()


## 指をずらしている間: ボタンの外に出たら押した見た目をやめ、戻ったらまた押した見た目にする
func _drag_feedback(event: InputEventScreenDrag) -> void:
	if not _touch_action.has(event.index):
		return
	var b: Button = _touch_action[event.index]["button"]
	UiStyle.show_pressed(b, button_rect(b).grow(10.0).has_point(event.position))


## ボタンの画面の範囲(小さくしたボタンも、見えている大きさで)
static func button_rect(b: Control) -> Rect2:
	return b.get_global_transform() * Rect2(Vector2.ZERO, b.size)


## ボタンを押した(タップした)ことにする: 振り向くは LOOK_TAP_HOLD 秒そのまま、ほかは一瞬だけ押す
func _tap_hold(action: String) -> void:
	if action == "":
		return
	_send(action, true)
	var hold := LOOK_TAP_HOLD if action == "look_back" else 0.12
	get_tree().create_timer(hold).timeout.connect(_send.bind(action, false))


## 右下のボタンなど、いま出ているボタンの画面の範囲(言葉の吹き出し・送るバーをそこに置かないため)
func visible_button_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for entry in _buttons:
		var b: Button = entry["button"]
		if b.is_visible_in_tree() and str(entry["action"]) != "":
			out.append(button_rect(b).grow(6.0))
	if _stick and _stick.is_visible_in_tree():
		out.append(_stick.get_global_rect())
	return out


## その操作を押している指を離したことにする(ボタンが押せなくなったときなど)
func _release_action(action: String) -> void:
	for index in _touch_action.keys():
		var entry: Dictionary = _touch_action[index]
		if entry["action"] == action:
			_touch_action.erase(index)
			UiStyle.show_pressed(entry["button"], false)
			_send(action, false)


func _send(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


## ドキドキ: ハートの根もと(振り向くボタン)を毎フレーム渡し、拍に合わせてボタンを少しふくらませる
func _process(_delta: float) -> void:
	if heart == null:
		return
	var shown := _look_button.is_visible_in_tree()
	heart.set_root_rect(button_rect(_look_button) if shown else Rect2())
	var b := heart.bulge if shown else 0.0
	if b > 0.0005:
		if not _bulge_on:
			_bulge_on = true
			_look_base_pos = _look_button.position
		_look_button.scale = Vector2.ONE * CORNER_SCALE * (1.0 + b)
		_look_button.position = _look_base_pos - _look_button.size * CORNER_SCALE * b * 0.5
	elif _bulge_on:
		_bulge_on = false
		_look_button.scale = Vector2.ONE * CORNER_SCALE
		_look_button.position = _look_base_pos
