class_name PrankReveal
extends CanvasLayer
## いたずらっ子のネタばらし(いたずらっ子のラウンドで、書き換えが1つ以上あったときだけ)。
## 投票の結果の画面を「次へ」で閉じたあと、順位の一覧の前に。書き換え1件を1枚の絵で見せる(全部・最大3件)。
## うしろはその舞台をぼかしたもの(キャラ・文字は出さない)。
##   上に「いたずらっ子のしわざ!」、右上に「1 / 3」。左に送った人、右に届いた人(大きく。下に「〇〇 が送った」「〇〇 に届いた」)、
##   左から右へ矢印。次の順で少しずつ(GameConfig.PRANK_REVEAL_STEP_TIME 秒ずつ):
##   1. 左の人の上に、本当に送った言葉の吹き出し
##   2. 矢印の上に、いたずらっ子が登場して「にしし」
##   3. 左の吹き出しの文字に赤い線(読めるまま)。矢印の下に、クレヨンで書いた吹き出し(書き換えた言葉)と「書きかえ!」
##   4. 右の人の上に、届いた言葉
##   5. 結果があれば、下のまん中に「appleはお手つき!」など
## 「あなた」とは書かず、いつも名前(自分のときだけ「(あなた)」をつける)。
## 1件出きったら PRANK_REVEAL_NEXT_WAIT 秒待って次へ。タップで次の件へ、「スキップ ▶▶」で全部とばす(自分の画面だけ)。
## 終わったら finished(オンラインでは、全員が見終わるか時間がたったら、ルールを動かす人が次へ進める)

signal finished

var _state: GameState
var _view: WorldView
var _items: Array = []
var _idx := -1
var _t := 0.0
var _step := 0
var _done := false
var _card: Control
var _skip: Button
var _wait: Label
var _blur: ColorRect

## 1件の絵の部品
var _left_prev: AccessoryPreview
var _right_prev: AccessoryPreview
var _count: Label
var _left_name: Label
var _right_name: Label
var _arrow: Control
var _bub_orig: PanelContainer
var _orig_label: Label
var _strike: ColorRect
var _imp: PrankImp
var _laugh: Label
var _crayon: Control
var _crayon_label: Label
var _bub_got: PanelContainer
var _got_label: Label
var _result: Label

const BLUR_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 4.0).rgb;
	COLOR = vec4(mix(c, vec3(1.0, 0.97, 0.9), 0.35), 1.0);
}
"""


## 見せる件(書き換え全部)。結果(お手つき・見逃し)があればつける
static func split_items(state: GameState) -> Array:
	var items := []
	var res: Dictionary = state.result
	for p in state.prank_log:
		var t := int(p["target"])
		var flipped := str(p["flipped"])
		var outcome := ""
		if Stamps.says_look(flipped) and t in state.round_otetsuki:
			outcome = "otetsuki"
		elif not Stamps.says_look(flipped) and str(res.get("reason", "")) == "missed" and int(res.get("loser", -1)) == t:
			outcome = "missed"
		var it: Dictionary = (p as Dictionary).duplicate()
		it["outcome"] = outcome
		items.append(it)
	return items


## 1件の長さ(秒)
static func item_time(it: Dictionary) -> float:
	var steps := 5 if str(it.get("outcome", "")) != "" else 4
	return GameConfig.PRANK_REVEAL_STEP_TIME * float(steps) + 0.3 + GameConfig.PRANK_REVEAL_NEXT_WAIT


## 全部見たときの長さ(秒。オンラインで、ルールを動かす人が待つ時間の目安)
static func total_time_for(state: GameState) -> float:
	var t := 0.0
	for it in split_items(state):
		t += item_time(it)
	return t


func setup(state: GameState, view: WorldView, _hud: Hud) -> void:
	_state = state
	_view = view
	layer = 3
	_items = split_items(state)
	# うしろ: その舞台をぼかしたもの(キャラは隠す)
	if _view:
		_view.set_people_hidden(true)
	_blur = ColorRect.new()
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BLUR_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_blur.material = mat
	add_child(_blur)
	_build_card()
	_skip = Button.new()
	_skip.text = tr("スキップ ▶▶")
	_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.button(_skip, false, 26, GameConfig.COLOR_INK)
	add_child(_skip)
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.anchor_top = 1.0
	_skip.anchor_bottom = 1.0
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -UiStyle.SAFE
	_skip.offset_bottom = -UiStyle.SAFE
	_wait = _big_label(tr("みんなを待っています…"), 26, GameConfig.COLOR_INK)
	_wait.anchor_left = 0.0
	_wait.anchor_right = 1.0
	_wait.anchor_top = 0.5
	_wait.anchor_bottom = 0.5
	_wait.offset_top = -20
	_wait.offset_bottom = 20
	_wait.visible = false
	add_child(_wait)
	_next_item()


func _big_label(text: String, size: int, color: Color) -> Label:
	var l := UiStyle.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.WHITE)
	l.add_theme_constant_override("outline_size", 10)
	return l


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)


func _bubble(font_size: int) -> Array:
	var st := UiStyle.box(Color.WHITE, true, 20, 5)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 6
	st.content_margin_bottom = 8
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var l := UiStyle.label("", font_size, GameConfig.COLOR_INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return [p, l, st]


## 1件の絵の部品を作る(1回だけ。件ごとに中身を入れかえる)
func _build_card() -> void:
	var vp := _vp()
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var title := _big_label(tr("いたずらっ子のしわざ!"), 52, Color("E5483B"))
	title.position = Vector2(0, 18)
	title.size = Vector2(vp.x, 70)
	_card.add_child(title)
	_count = _big_label("", 30, GameConfig.COLOR_INK)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.position = Vector2(vp.x - UiStyle.SAFE - 160, 30)
	_count.size = Vector2(160, 44)
	_card.add_child(_count)
	# 左右のキャラ(試合のキャラの色・小物で)
	var cw := 270.0
	var ch := 383.0
	var cy := vp.y * 0.5 - ch * 0.5 + 34.0
	_left_prev = AccessoryPreview.new()
	_left_prev.position = Vector2(vp.x * 0.2 - cw * 0.5, cy)
	_left_prev.size = Vector2(cw, ch)
	_card.add_child(_left_prev)
	_right_prev = AccessoryPreview.new()
	_right_prev.position = Vector2(vp.x * 0.8 - cw * 0.5, cy)
	_right_prev.size = Vector2(cw, ch)
	_card.add_child(_right_prev)
	_left_name = _big_label("", 30, GameConfig.COLOR_INK)
	_left_name.position = Vector2(vp.x * 0.2 - 200, cy + ch + 4)
	_left_name.size = Vector2(400, 44)
	_card.add_child(_left_name)
	_right_name = _big_label("", 30, GameConfig.COLOR_INK)
	_right_name.position = Vector2(vp.x * 0.8 - 200, cy + ch + 4)
	_right_name.size = Vector2(400, 44)
	_card.add_child(_right_name)
	# 左から右への矢印
	_arrow = Control.new()
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.position = Vector2(vp.x * 0.33, cy + ch * 0.45)
	_arrow.size = Vector2(vp.x * 0.34, 40)
	_arrow.draw.connect(_draw_arrow)
	_card.add_child(_arrow)
	# 1. 送った言葉の吹き出し(左の人の上)と、3. 赤い線
	var b := _bubble(36)
	_bub_orig = b[0]
	_orig_label = b[1]
	_card.add_child(_bub_orig)
	_strike = ColorRect.new()
	_strike.color = Color("E5483B")
	_strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_strike)
	# 2. いたずらっ子(イベントのいたずらっ子と同じ見た目)と「にしし」
	_imp = PrankImp.new()
	_imp.size = Vector2(120, 120)
	_card.add_child(_imp)
	_laugh = _big_label(tr("にしし"), 34, Color("FF6B9A"))
	_card.add_child(_laugh)
	# 3. クレヨンで書いた吹き出し(矢印の下)と「書きかえ!」
	_crayon = Control.new()
	_crayon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crayon.draw.connect(_draw_crayon)
	_card.add_child(_crayon)
	_crayon_label = UiStyle.label("", 36, GameConfig.COLOR_INK)
	_crayon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var chalk := FontVariation.new()
	chalk.base_font = HudFont.get_chalk_font()
	chalk.fallbacks = [HudFont.get_font()]
	_crayon_label.add_theme_font_override("font", chalk)
	_crayon.add_child(_crayon_label)
	var tag := UiStyle.pill(tr("書きかえ!"), 22)
	UiStyle.set_bg(tag.get_theme_stylebox("panel") as StyleBoxFlat, Color("E5483B"))
	(tag.get_child(0) as Label).add_theme_color_override("font_color", Color.WHITE)
	tag.name = "Tag"
	_crayon.add_child(tag)
	# 4. 届いた言葉(右の人の上)
	var g := _bubble(36)
	_bub_got = g[0]
	_got_label = g[1]
	_card.add_child(_bub_got)
	# 5. 結果
	_result = _big_label("", 40, Color("E5483B"))
	_result.position = Vector2(0, vp.y - 70)
	_result.size = Vector2(vp.x, 56)
	_card.add_child(_result)


func _draw_arrow() -> void:
	var s := _arrow.size
	var ink := GameConfig.COLOR_INK
	var y := s.y * 0.5
	_arrow.draw_line(Vector2(0, y), Vector2(s.x - 26, y), ink, 10.0, true)
	_arrow.draw_colored_polygon(PackedVector2Array([Vector2(s.x, y), Vector2(s.x - 34, y - 22), Vector2(s.x - 34, y + 22)]), ink)


## クレヨンの吹き出し: 少しがたがたした太い線(手で書いたように)
func _draw_crayon() -> void:
	var s := _crayon.size
	if s.x < 4.0:
		return
	var pts := PackedVector2Array()
	var n := 28
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var a := TAU * float(i) / float(n)
		var r := Vector2(s.x * 0.5, s.y * 0.5) * (1.0 + rng.randf_range(-0.04, 0.04))
		pts.append(s * 0.5 + Vector2(cos(a) * r.x, sin(a) * r.y))
	_crayon.draw_colored_polygon(pts, Color("FFF6D8"))
	pts.append(pts[0])
	_crayon.draw_polyline(pts, Color("F08A24"), 6.0, true)


func _name(id: int) -> String:
	var a := _state.get_actor(id)
	var n := Locale.actor_name(a.display_name) if a else "?"
	if id == _state.local_player_id:
		n += tr("(あなた)")
	return n


func _show_word(bubble: PanelContainer, label: Label, style: StyleBoxFlat, sender: int, kind: String) -> void:
	label.text = HeadOverlay.stamp_text(_state, sender, kind)
	label.add_theme_color_override("font_color", HeadOverlay.kind_color(kind))
	style.border_color = HeadOverlay.kind_color(kind)
	bubble.reset_size()


func _pop(c: Control) -> void:
	c.visible = true
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.3, 0.3)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.1, 1.1), 0.12)
	tw.tween_property(c, "scale", Vector2.ONE, 0.08)


func _next_item() -> void:
	_idx += 1
	if _idx >= _items.size():
		_finish()
		return
	_t = 0.0
	_step = 0
	var it: Dictionary = _items[_idx]
	var sid := int(it["sender"])
	var tid := int(it["target"])
	var vp := _vp()
	_count.text = "%d / %d" % [_idx + 1, _items.size()]
	for pair in [[_left_prev, sid], [_right_prev, tid]]:
		var a := _state.get_actor(int(pair[1]))
		var pv: AccessoryPreview = pair[0]
		pv.rebuild(a.color if a else Color.WHITE, a.accessories if a else {})
		pv.set_active(true)
	_left_name.text = tr("%s が送った") % _name(sid)
	_right_name.text = tr("%s に届いた") % _name(tid)
	for c in [_bub_orig, _strike, _imp, _laugh, _crayon, _bub_got]:
		(c as CanvasItem).visible = false
	_result.text = ""
	# 吹き出しの中身と場所(左右の人の上・矢印の上下)
	_show_word(_bub_orig, _orig_label, _bub_orig.get_theme_stylebox("panel") as StyleBoxFlat, sid, str(it["orig"]))
	_show_word(_bub_got, _got_label, _bub_got.get_theme_stylebox("panel") as StyleBoxFlat, sid, str(it["flipped"]))
	var top := _left_prev.position.y - 8.0
	_bub_orig.position = Vector2(vp.x * 0.2 - _bub_orig.size.x * 0.5, top - _bub_orig.size.y)
	_bub_got.position = Vector2(vp.x * 0.8 - _bub_got.size.x * 0.5, top - _bub_got.size.y)
	_crayon_label.text = HeadOverlay.stamp_text(_state, sid, str(it["flipped"]))
	_crayon_label.add_theme_color_override("font_color", HeadOverlay.kind_color(str(it["flipped"])))
	_crayon_label.reset_size()
	var csz := _crayon_label.size + Vector2(56, 30)
	_crayon.size = csz
	_crayon.position = Vector2(vp.x * 0.5 - csz.x * 0.5, _arrow.position.y + 52.0)
	_crayon_label.position = (csz - _crayon_label.size) * 0.5
	var tag: Control = _crayon.get_node("Tag")
	tag.reset_size()
	tag.position = Vector2(csz.x * 0.5 - tag.size.x * 0.5, csz.y - 4.0)
	_crayon.rotation = -0.05
	_crayon.queue_redraw()
	_imp.position = Vector2(vp.x * 0.5 - 60, _arrow.position.y - 132.0)
	_laugh.reset_size()
	_laugh.position = _imp.position + Vector2(118, 26)


func _process(delta: float) -> void:
	if _done or _idx >= _items.size():
		return
	_t += delta
	var it: Dictionary = _items[_idx]
	var stp := GameConfig.PRANK_REVEAL_STEP_TIME
	var want := int(floor((_t - 0.3) / stp)) + 1 if _t >= 0.3 else 0
	while _step < want and _step < 5:
		_step += 1
		_run_step(_step, it)
	if _imp.visible:
		_imp.grin = 1.0 + 0.3 * absf(sin(_t * 12.0))
	if _t >= item_time(it):
		_next_item()


func _run_step(n: int, it: Dictionary) -> void:
	match n:
		1:
			_pop(_bub_orig)
			AudioDirector.sfx("vote_pon", -6.0)
		2:
			_pop(_imp)
			_laugh.visible = true
			AudioDirector.sfx("prank_laugh", -4.0)
		3:
			# 送った言葉に赤い線(読めるまま)。矢印の下に、クレヨンの書きかえ
			var r := _orig_label.get_global_rect()
			_strike.position = Vector2(r.position.x - 6.0, r.get_center().y - 3.0)
			_strike.size = Vector2(r.size.x + 12.0, 6.0)
			_strike.visible = true
			_imp.tool = "crayon"
			_pop(_crayon)
			AudioDirector.sfx("prank_write", -4.0)
		4:
			_imp.tool = ""
			_pop(_bub_got)
			AudioDirector.sfx("vote_pon", -4.0, 1.15)
		5:
			var tid := int(it["target"])
			match str(it["outcome"]):
				"otetsuki":
					_result.text = tr("%sはお手つき!") % _name(tid)
				"missed":
					_result.text = tr("%sは落とされたのに気づかなかった!") % _name(tid)
			if _result.text != "":
				_pop(_result)
				AudioDirector.sfx("gaan", -8.0)


## タップ: 次の件へ
func advance() -> void:
	if not _done:
		_next_item()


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
	if _skip.get_global_rect().grow(8.0).has_point(event.position):
		AudioDirector.click()
		skip()
	else:
		advance()


func _finish() -> void:
	if _done:
		return
	_done = true
	_card.visible = false
	_skip.visible = false
	_left_prev.set_active(false)
	_right_prev.set_active(false)
	finished.emit()


## 先に見終わった: みんなを待っている間の小さな文字(オンライン)
func show_waiting() -> void:
	_wait.visible = true


func _exit_tree() -> void:
	if _view and is_instance_valid(_view):
		_view.set_people_hidden(false)
