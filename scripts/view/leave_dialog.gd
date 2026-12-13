class_name LeaveDialog
extends CanvasLayer
## オンラインで抜けるときの小さなお知らせ(画面のまん中の白いパネル。うしろは少し暗くする)。
##  - 参加者: 「ホストが抜けたので、試合が終わりました」+「ロビーにもどる」(押さなくても数秒で自動でもどる)
##  - ホスト: 「あなたが抜けると、みんなの試合が終わります。抜けますか?」+「抜ける」「つづける」
## ボタンは buttons に [文字, 押したときの Callable, オレンジにするか] で渡す。

var _panel: PanelContainer
var _dim: ColorRect
var _count: Label
var _count_fmt := ""
var _left := -1.0
var _on_timeout: Callable


func _init() -> void:
	layer = 30


## text: 本文。buttons: [[文字, Callable, accent], ...]
func setup(text: String, buttons: Array) -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	# (うしろのゲームのボタンを押せないように、タップはここで止める)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_panel = PanelContainer.new()
	var st := UiStyle.box(GameConfig.COLOR_PAPER, true, 26, 5)
	st.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", st)
	_panel.custom_minimum_size = Vector2(740, 0)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	var msg := UiStyle.label(text, 28, GameConfig.COLOR_INK)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size = Vector2(690, 0)
	col.add_child(msg)
	_count = UiStyle.label("", 20, Color(0.4, 0.4, 0.4))
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.visible = false
	col.add_child(_count)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	for b in buttons:
		var btn := Button.new()
		btn.text = str(b[0])
		btn.custom_minimum_size = Vector2(220, 64)
		UiStyle.button(btn, bool(b[2]) if b.size() > 2 else false, 26)
		UiStyle.fit(btn, 26, 200.0)
		btn.pressed.connect(func() -> void: AudioDirector.click())
		btn.pressed.connect(b[1])
		row.add_child(btn)
	_place.call_deferred()
	get_viewport().size_changed.connect(_place)


## seconds 秒たったら on_timeout を呼ぶ。残り秒は fmt(「%d秒で…」)で出す
func start_countdown(seconds: float, fmt: String, on_timeout: Callable) -> void:
	_left = seconds
	_count_fmt = fmt
	_on_timeout = on_timeout
	_count.visible = true
	_count.text = _count_fmt % ceili(_left)


func seconds_left() -> float:
	return _left


func _process(delta: float) -> void:
	if _left < 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_left = -1.0
		_on_timeout.call()
		return
	_count.text = _count_fmt % ceili(_left)


func _place() -> void:
	if is_instance_valid(_dim):
		_dim.position = Vector2.ZERO
		_dim.size = _dim.get_viewport_rect().size
	if is_instance_valid(_panel):
		UiStyle.center(_panel)
