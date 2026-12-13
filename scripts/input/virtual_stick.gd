class_name VirtualStick
extends Control
## スマホ用のスティック。指でなぞった向きを、矢印キーと同じ操作として送る。
## PC ではマウスでドラッグしても動かせる(キーボードの WASD・矢印キーでも動く)。

## 輪の半径・つまみの半径(前は 90 / 36。見つけやすいように少し大きくした)
const RADIUS := 105.0
const KNOB := 42.0
## コントロールの大きさ(touch_controls が置くときに使う)
const SIZE := 250.0

var _touch_index := -1
## マウスでドラッグしているとき(指の番号のかわり)
const MOUSE := -2
var _knob := Vector2.ZERO # -1〜1

# --- 追いかけっこが始まったときの「気づかせる」動き(見た目だけ。操作は送らない) ---
## ゆれ(0〜1 で進む。1 で止まる)
var _wiggle := 1.0
## 指のお手本(0〜1 で進む。1 で止まる)
var _demo := 1.0
var _demo_on := false
var _tween: Tween
## 上の「よける」
var _dodge_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_label = Label.new()
	_dodge_label.text = "よける"
	_dodge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dodge_label.add_theme_font_override("font", HudFont.get_font())
	_dodge_label.add_theme_font_size_override("font_size", 30)
	_dodge_label.add_theme_color_override("font_color", Color.WHITE)
	_dodge_label.add_theme_color_override("font_outline_color", GameConfig.COLOR_INK)
	_dodge_label.add_theme_constant_override("outline_size", 10)
	_dodge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_label.visible = false
	add_child(_dodge_label)
	_dodge_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_dodge_label.offset_left = -SIZE / 2.0
	_dodge_label.offset_right = SIZE / 2.0
	_dodge_label.offset_top = SIZE / 2.0 - RADIUS - 48.0
	_dodge_label.offset_bottom = SIZE / 2.0 - RADIUS - 6.0
	visibility_changed.connect(func() -> void:
		# 隠れたら、押していた向きを離す
		if not visible:
			_touch_index = -1
			stop_intro()
			_set_knob(Vector2.ZERO))


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_index == -1 and is_visible_in_tree() and get_global_rect().has_point(t.position):
			_touch_index = t.index
			stop_intro()
			_update_knob(t.position)
			get_viewport().set_input_as_handled()
		elif not t.pressed and t.index == _touch_index:
			_touch_index = -1
			_set_knob(Vector2.ZERO)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_index:
			_update_knob(d.position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and _touch_index == -1 and is_visible_in_tree() and get_global_rect().has_point(mb.position):
			_touch_index = MOUSE
			stop_intro()
			_update_knob(mb.position)
			get_viewport().set_input_as_handled()
		elif not mb.pressed and _touch_index == MOUSE:
			_touch_index = -1
			_set_knob(Vector2.ZERO)
	elif event is InputEventMouseMotion and _touch_index == MOUSE:
		_update_knob((event as InputEventMouseMotion).position)


## 上に小さく「よける」を出すか(追いかけっこで走っているとき)
func set_dodge_label(v: bool) -> void:
	if _dodge_label.visible != v:
		_dodge_label.visible = v


## 追いかけっこが始まった: ポンと大きめに出て(STICK_POP_TIME)、左右にピョコピョコゆれる(STICK_WIGGLE_TIME)。
## demo なら、そのあと指のマークがスティックを左右に動かすお手本を1回(STICK_DEMO_TIME)。指でさわったらすぐやめる
func play_intro(demo: bool) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	pivot_offset = size / 2.0
	scale = Vector2.ONE * 0.3
	_wiggle = 0.0
	_demo = 0.0 if demo else 1.0
	_demo_on = demo
	_tween = create_tween()
	var pop := GameConfig.STICK_POP_TIME
	_tween.tween_property(self, "scale", Vector2.ONE * 1.25, pop * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, pop * 0.4)
	_tween.tween_method(_set_wiggle, 0.0, 1.0, GameConfig.STICK_WIGGLE_TIME)
	if demo:
		_tween.tween_method(_set_demo, 0.0, 1.0, GameConfig.STICK_DEMO_TIME)
	_tween.tween_callback(stop_intro)


## 気づかせる動きをやめる(さわった・隠れた)
func stop_intro() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
	scale = Vector2.ONE
	_wiggle = 1.0
	_demo = 1.0
	_demo_on = false
	queue_redraw()


func is_intro_playing() -> bool:
	return _tween != null and _tween.is_valid()


func _set_wiggle(p: float) -> void:
	_wiggle = p
	queue_redraw()


func _set_demo(p: float) -> void:
	_demo = p
	queue_redraw()


## 見た目だけのつまみのずれ(ゆれ・お手本)
func _show_knob() -> Vector2:
	if _touch_index != -1:
		return _knob
	if _demo < 1.0 and _demo_on and _wiggle >= 1.0:
		# 左 → 右 → まん中(なめらかに)
		var x := 0.0
		if _demo < 0.3:
			x = -sin(_demo / 0.3 * PI / 2.0)
		elif _demo < 0.75:
			x = lerpf(-1.0, 1.0, smoothstep(0.0, 1.0, (_demo - 0.3) / 0.45))
		else:
			x = 1.0 - smoothstep(0.0, 1.0, (_demo - 0.75) / 0.25)
		return Vector2(x * 0.85, 0.0)
	if _wiggle < 1.0:
		return Vector2(sin(_wiggle * TAU * 4.0) * 0.45 * (1.0 - _wiggle), 0.0)
	return _knob


func _update_knob(pos: Vector2) -> void:
	var center := get_global_rect().get_center()
	_set_knob(((pos - center) / RADIUS).limit_length(1.0))


func _set_knob(v: Vector2) -> void:
	_knob = v
	_send("move_left", -v.x)
	_send("move_right", v.x)
	_send("move_up", -v.y)
	_send("move_down", v.y)
	queue_redraw()


func _send(action: String, strength: float) -> void:
	if strength > 0.1:
		Input.action_press(action, strength)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _draw() -> void:
	var c := size / 2.0
	# (ゆれている間は、輪ごと左右に少し動く)
	if _wiggle < 1.0:
		c.x += sin(_wiggle * TAU * 4.0) * 12.0 * (1.0 - _wiggle)
	var ink := GameConfig.COLOR_INK
	# 砂浜や教室の床に埋もれないように、ふちは濃い線+白い線の2重
	draw_circle(c, RADIUS, Color(0, 0, 0, 0.22))
	draw_arc(c, RADIUS, 0.0, TAU, 64, ink, 7.0, true)
	draw_arc(c, RADIUS - 5.0, 0.0, TAU, 64, Color(1, 1, 1, 0.95), 4.0, true)
	# 左右の矢印(よける向き)
	for sx in [-1.0, 1.0]:
		var tip := c + Vector2(sx * (RADIUS - 18.0), 0.0)
		var pts := PackedVector2Array([tip, tip + Vector2(-sx * 16.0, -13.0), tip + Vector2(-sx * 16.0, 13.0)])
		draw_colored_polygon(pts, Color(1, 1, 1, 0.85))
	var k := c + _show_knob() * RADIUS
	draw_circle(k, KNOB + 4.0, ink)
	draw_circle(k, KNOB, Color(1, 1, 1, 0.95))
	# 指のお手本: つまみの上に指(下から指先でおさえている形)
	if _demo_on and _demo < 1.0 and _wiggle >= 1.0:
		_draw_finger(k + Vector2(6.0, 10.0), 2.2)


## 上を指す指(手の甲の丸と、人さし指)。指先が p
func _draw_finger(p: Vector2, s: float) -> void:
	var ink := GameConfig.COLOR_INK
	var skin := Color("FFE0BD")
	var finger := Rect2(p + Vector2(-4.5, 0.0) * s, Vector2(9.0, 20.0) * s)
	var palm := p + Vector2(0.0, 30.0) * s
	var r := 13.0 * s
	draw_rect(finger.grow(3.0), ink)
	draw_circle(palm, r + 3.0, ink)
	draw_circle(palm, r, skin)
	draw_rect(finger, skin)
	draw_circle(p + Vector2(0.0, 0.5) * s, 4.5 * s, skin)
