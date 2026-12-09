class_name HeadingCard
extends PanelContainer
## 見出しのカード(白い札に色の文字。右はしに「1 / 3」などの小さな数)。
## はじめは画面の中央に大きく出し(HOLD 秒)、小さくなりながら、なめらかに画面の左上(見出しの場所)へ動いておさまる。
## いたずらっ子のネタばらし・蜃気楼のネタばらし・投票の「鬼の手下は誰?」で同じ出し方(intro)を使う。
## 見出しは最後は左上(スタンプの場所をふさがないように。docs/AI_BRIEF.md「変えてはいけないルール」)

signal settled

## 中央に出しておく秒数・左上へ動く秒数・中央での大きさ(左上での大きさの何倍か)
const HOLD := 1.5
const MOVE := 0.55
const BIG := 1.7

var title: Label
var count: Label
var _tw: Tween
var _settled := false


func _init(text: String = "", color: Color = Color("C2412F"), font_size: int = 34) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := UiStyle.box(Color(1, 1, 1, 0.95), true, 18, 4)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 2
	st.content_margin_bottom = 6
	add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	title = UiStyle.label(text, font_size, color)
	title.add_theme_color_override("font_outline_color", Color.WHITE)
	title.add_theme_constant_override("outline_size", 10)
	row.add_child(title)
	count = UiStyle.label("", int(font_size * 0.72), GameConfig.COLOR_INK)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count.visible = false
	row.add_child(count)


func set_title(text: String, color: Color = Color(0, 0, 0, 0)) -> void:
	title.text = text
	if color.a > 0.0:
		title.add_theme_color_override("font_color", color)
	reset_size()


## 右はしの小さな数(「1 / 3」など。"" で隠す)
func set_count(text: String) -> void:
	count.text = text
	count.visible = text != ""
	reset_size()


func is_settled() -> bool:
	return _settled


## 中央に大きく → 左上へ(終わったら settled)。final_pos: おさまる場所(左上)
func play_intro(final_pos: Vector2 = Vector2(UiStyle.SAFE, 8)) -> void:
	_settled = false
	visible = true
	intro(self, final_pos, func() -> void:
		_settled = true
		settled.emit())


## どの Control にも使える出し方(投票の「鬼の手下は誰?」の枠など)。done: おさまったときに呼ぶ
static func intro(c: Control, final_pos: Vector2, done: Callable = Callable()) -> Tween:
	var old: Tween = c.get_meta("intro_tw") if c.has_meta("intro_tw") else null
	if old and old.is_valid():
		old.kill()
	c.reset_size()
	var vp := c.get_viewport_rect().size
	var sz := c.size
	var big := minf(BIG, (vp.x - 40.0) / maxf(sz.x, 1.0))
	c.pivot_offset = Vector2.ZERO
	c.scale = Vector2.ONE * big * 0.6
	c.position = ((vp - sz * big) * 0.5).floor()
	c.modulate.a = 0.0
	var tw := c.create_tween()
	c.set_meta("intro_tw", tw)
	# (ポンと出る)。※ set_parallel(true) にすると、次の段も前の段(待ち時間)と同時に動いてしまうので .parallel() を使う
	tw.tween_property(c, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(c, "scale", Vector2.ONE * big, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD)
	# (小さくなりながら左上へ)
	tw.tween_property(c, "position", final_pos, MOVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(c, "scale", Vector2.ONE, MOVE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if done.is_valid():
		tw.tween_callback(done)
	return tw


## すぐ左上におさめる(スキップ・作り直しのとき)
static func finish_now(c: Control, final_pos: Vector2) -> void:
	var old: Tween = c.get_meta("intro_tw") if c.has_meta("intro_tw") else null
	if old and old.is_valid():
		old.kill()
	c.scale = Vector2.ONE
	c.modulate.a = 1.0
	c.position = final_pos
