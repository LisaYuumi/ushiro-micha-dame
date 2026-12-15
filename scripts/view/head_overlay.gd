class_name HeadOverlay
extends CanvasLayer
## キャラの名札と言葉の吹き出しを、3D の上に重ねた 2D で出す。
## - 名札は足もと(半透明の黒に白い文字。ひかえめ)。頭の上は言葉の吹き出し専用
## - 吹き出しの色は言葉の意味でそろえる: 見ろ系(落ちてる😨・信じて🥺)は赤、見るな系(平気👍)は青。送った人の色は使わない
## - 距離に関係なく、画面の上で同じ大きさ。画面の端(⚙ボタンの裏など)からはみ出さないように内側に寄せる
## - 重なりそうな札・吹き出しは少しずらす
## - スタンプを送る相手を選んでいるときは、その人の頭の上に「送る相手」の印
## - 投票の間は、落とされた人・お手つきの人の頭の上に「証拠」(大事な時間に届いた言葉を、プレイ中と同じ吹き出しで再現)
## - 牛乳で前が白いときは名札を隠す(吹き出しは牛乳の上に出したまま)
## 見た目だけ。状態は読むだけで変えない(押されたスタンプは main が命令にする)。

const FONT_SIZE := 18
const BUBBLE_FONT := 20
const EVIDENCE_FONT := 24
## 吹き出し・名札を置かない上の帯(左上の札の下から)
const TOP_LIMIT := 70.0
## 送れない相手(8人のときの両どなり・このラウンド送った人)の名札の濃さ
const BLOCKED_ALPHA := 0.4
## 吹き出しの色(見ろ系 = 赤、見るな系 = 青)
const COLOR_LOOK := Color("E5483B")
const COLOR_DONT := Color("2F7FE0")
## 名札の地(半透明の黒)
const TAG_BG := Color(0, 0, 0, 0.55)
## 右上の⚙ボタンのあたり(吹き出しを置かない)
const GEAR_SIZE := Vector2(120, 100)

## id -> {"panel", "label", "model", "bubbles": Array[PanelContainer], "styles": Array[StyleBoxFlat], "labels": Array[Label], "name", "style"}
var _tags := {}
## スタンプを送る相手(-1 = 選んでいない)と、その頭の上の「送る相手」の印
var _target := -1
var _marker: PanelContainer
## 名札の画面の位置(タップで相手を選ぶ。画面に出せる人だけ)と、頭の上の吹き出しのかたまりの位置
var _tag_rects := {}
var _head_rects := {}
## 牛乳で前が白い: 名札を隠す
var _tags_hidden := false
## 投票した人(名札にチェック)と、発表された手下(名札を紫に「手下」)
var _voted := {}
var _revealed := {}
## 全員のキャラ(自分も)
var _models := {}
var _self_id := -1
## 投票の証拠: id -> 吹き出しの配列(大事な人だけ)
var _vote_on := false
var _evidence := {}
var _ev_nodes := {}
## 投票の目印: 落とされた人のうしろの落とし物の上の「▼」(ぴょこぴょこ動く)と、お手つきの人の頭の上の「ガーン!」
var _item_mark: Label
var _item_mark_pos := Vector3.INF
var _oops_marks := {}
## 投票の前の「振り返り」の間は、言葉と目印を少しずつ出す(VoteRecap)。all = true なら全部
var _reveal_all := true
var _reveal_counts := {}
var _reveal_item := true
var _reveal_marks: Array = []
const MARK_SIZE := 58.0
## 頭の上に出す目印などを置かない、画面の下の場所(「発表へ」ボタンなど。main が決める)
var _blocked: Array[Rect2] = []
## 吹き出しを置かない上の帯の高さ(投票の間は、上の「鬼の手下は誰?」の枠の下。main が決める)
var _label_top := TOP_LIMIT


func build(state: GameState, models: Dictionary, show_personality: bool) -> void:
	layer = 1
	for c in get_children():
		c.queue_free()
	_tags.clear()
	_play_lift.clear()
	_play_lift_n.clear()
	_bubble_dim.clear()
	_bubble_height.clear()
	_tag_rects.clear()
	_head_rects.clear()
	_models = models
	_self_id = state.local_player_id
	_vote_on = false
	_evidence.clear()
	_ev_nodes.clear()
	for a in state.actors:
		if a.id == state.local_player_id or not models.has(a.id):
			continue
		var tag_name: String = Locale.actor_name(a.display_name, show_personality)
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tst := _tag_style(TAG_BG)
		p.add_theme_stylebox_override("panel", tst)
		# 名札の中身: [👑(1位のときだけ)] 名前 [点数(言葉を送る相手を選んでいるときだけ。小さく)]
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 4)
		p.add_child(hb)
		var crown := Control.new()
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crown.custom_minimum_size = Vector2(20, 16)
		crown.draw.connect(_draw_crown.bind(crown))
		crown.visible = false
		hb.add_child(crown)
		var tl := UiStyle.label(tag_name, FONT_SIZE, Color.WHITE)
		hb.add_child(tl)
		var sc := UiStyle.label("", 14, Color("FFE27A"))
		sc.visible = false
		hb.add_child(sc)
		p.visible = false
		add_child(p)
		var bubbles: Array[PanelContainer] = []
		var styles: Array[StyleBoxFlat] = []
		var labels: Array[Label] = []
		for i in GameConfig.STAMP_SLOTS:
			var st := _bubble_style(COLOR_LOOK)
			var b := PanelContainer.new()
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_theme_stylebox_override("panel", st)
			var l := UiStyle.label("", BUBBLE_FONT, Color.WHITE)
			b.add_child(l)
			b.visible = false
			add_child(b)
			bubbles.append(b)
			styles.append(st)
			labels.append(l)
		_tags[a.id] = {"panel": p, "label": tl, "model": models[a.id], "bubbles": bubbles, "styles": styles, "labels": labels,
				"name": tag_name, "style": tst, "crown": crown, "score": sc}
	_voted.clear()
	_revealed.clear()
	_marker = UiStyle.pill(Locale.t("送る相手") + " ▼", 20, true)
	(_marker.get_child(0) as Label).add_theme_color_override("font_color", GameConfig.COLOR_PAPER)
	_marker.visible = false
	# (カメラが動く画面ではスタンプに z_index をつけて近い人を手前にするので、印はそれより手前)
	_marker.z_index = 100
	add_child(_marker)
	_target = -1


static func _tag_style(bg: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.set_corner_radius_all(10)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 0
	st.content_margin_bottom = 2
	return st


static func _bubble_style(bg: Color) -> StyleBoxFlat:
	var st := UiStyle.box(bg, true, 12, 3)
	st.shadow_offset = Vector2(2, 3)
	st.content_margin_left = 9
	st.content_margin_right = 9
	st.content_margin_top = 1
	st.content_margin_bottom = 3
	return st


## 言葉の意味の色: 見ろ系(落ちてる・信じて)は赤、見るな系(平気)は青
static func kind_color(kind: String) -> Color:
	if kind == "none":
		return Color("8A8A8A")
	return COLOR_DONT if kind == Stamps.SAFE else COLOR_LOOK


## スタンプを送る相手を選ぶ(-1 でやめる)。その人の頭の上に「送る相手」の印が出る。
## text: 印の文字(投票では「あなたの票」)
func set_send_target(id: int, text: String = "") -> void:
	_target = id
	if _marker:
		var want := (text if text != "" else Locale.t("送る相手")) + " ▼"
		var l := _marker.get_child(0) as Label
		if l.text != want:
			l.text = want


## 投票した人の名札にチェックをつける(だれに入れたかは出さない)
func set_voted(ids: Array) -> void:
	var now := {}
	for id in ids:
		now[int(id)] = true
	if now == _voted:
		return
	_voted = now
	_refresh_marks()


## 発表: 手下だった人の名札を紫にして「手下」をつける(空の配列で元に戻す)
func set_revealed(ids: Array) -> void:
	_revealed.clear()
	for id in ids:
		_revealed[int(id)] = true
	_refresh_marks()


func _refresh_marks() -> void:
	for id in _tags:
		var t: Dictionary = _tags[id]
		var l: Label = t["label"]
		var text: String = t["name"]
		var st: StyleBoxFlat = t["style"]
		if _revealed.has(id):
			text = Locale.t("手下") + " " + text
			st.bg_color = Color(0.55, 0.2, 0.7, 0.95)
			UiStyle.set_font_color(l, Color.WHITE)
		else:
			# (鬼もほかの人と同じ黒い名札。前は投票の画面で赤い「〇〇(鬼)」にしていたが、
			#  赤いスタンプと同じ見た目で、鬼が何か言われたように見えた)
			if _voted.has(id):
				text = "✓ " + text
			st.bg_color = TAG_BG
			UiStyle.set_font_color(l, Color("8EF0B0") if _voted.has(id) else Color.WHITE)
		if l.text != text:
			l.text = text


## 1位の人(同点なら全員)の名札に、小さな👑をつける(空の配列で消す)
func set_leaders(ids: Array) -> void:
	for id in _tags:
		var c: Control = _tags[id]["crown"]
		var on: bool = id in ids
		if c.visible != on:
			c.visible = on


## 言葉を送る相手を選んでいる間だけ、名札の横に今の点数を小さく出す(空の辞書で消す)。scores: id -> 点
func set_tag_scores(scores: Dictionary) -> void:
	for id in _tags:
		var l: Label = _tags[id]["score"]
		var on: bool = scores.has(id)
		if on:
			var text := Locale.t("%d点") % int(scores[id])
			if l.text != text:
				l.text = text
		if l.visible != on:
			l.visible = on


## 小さな王冠(金色・黒いふち)
func _draw_crown(c: Control) -> void:
	var w := c.size.x
	var h := c.size.y
	var pts := PackedVector2Array([Vector2(1, h - 2), Vector2(2, 3), Vector2(w * 0.3, h * 0.55), Vector2(w * 0.5, 1),
			Vector2(w * 0.7, h * 0.55), Vector2(w - 2, 3), Vector2(w - 1, h - 2)])
	c.draw_colored_polygon(pts, Color("FFC83D"))
	var loop := pts.duplicate()
	loop.append(pts[0])
	c.draw_polyline(loop, GameConfig.COLOR_INK, 2.0, true)


func send_target() -> int:
	return _target


## 投票の証拠を出す(on = false で消す)。ev: id -> [{"text", "kind"}](大事な人に届いていた言葉)。
## item_top: 落とされた落とし物のてっぺん(▼を出す。なければ INF)/ oops: お手つきの人(頭の上に「ガーン!」)
func set_vote_evidence(on: bool, ev: Dictionary = {}, item_top: Vector3 = Vector3.INF, oops: Array = []) -> void:
	if not on:
		ev = {}
		oops = []
		item_top = Vector3.INF
	_set_vote_marks(item_top, oops, on)
	if _vote_on == on and ev == _evidence:
		return
	_vote_on = on
	_evidence = ev.duplicate(true)
	_ev_lift.clear()
	for id in _ev_nodes:
		for n in _ev_nodes[id]:
			# (消すときは、ふっと消える)
			var c := n as Control
			if not on and c.visible:
				var tw := c.create_tween()
				tw.tween_property(c, "modulate:a", 0.0, 0.35)
				tw.tween_callback(c.queue_free)
			else:
				c.queue_free()
	_ev_nodes.clear()
	for id in _evidence:
		var list := []
		for line in _evidence[id]:
			var b := PanelContainer.new()
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_theme_stylebox_override("panel", _bubble_style(kind_color(str(line["kind"]))))
			# (文字を大きくした画面でも、スタンプは HUD ほど大きくしない: UiScale.stamp_scale)
			b.add_child(UiStyle.label(str(line["text"]), int(round(EVIDENCE_FONT * UiScale.stamp_scale())), Color.WHITE))
			b.visible = false
			add_child(b)
			list.append(b)
		_ev_nodes[id] = list
	if _marker:
		move_child(_marker, get_child_count() - 1)


func _set_vote_marks(item_top: Vector3, oops: Array, on: bool) -> void:
	_item_mark_pos = item_top
	if item_top != Vector3.INF and _item_mark == null:
		_item_mark = UiStyle.label("▼", 46, Color("FFB020"))
		_item_mark.add_theme_color_override("font_outline_color", GameConfig.COLOR_INK)
		_item_mark.add_theme_constant_override("outline_size", 12)
		_item_mark.visible = false
		# (▼は吹き出しより手前に)
		_item_mark.z_index = 5
		add_child(_item_mark)
	elif item_top == Vector3.INF and _item_mark:
		_fade_free(_item_mark, on)
		_item_mark = null
	for id in _oops_marks.keys():
		if not (id in oops):
			_fade_free(_oops_marks[id], on)
			_oops_marks.erase(id)
	for id in oops:
		if _oops_marks.has(int(id)):
			continue
		# お手つきの目印: ガーン顔の丸いアイコン(言葉の吹き出しとはちがう形)
		var p := Control.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.custom_minimum_size = Vector2(MARK_SIZE, MARK_SIZE)
		p.size = p.custom_minimum_size
		p.pivot_offset = p.size / 2.0
		p.draw.connect(_draw_gaan.bind(p))
		p.visible = false
		add_child(p)
		_oops_marks[int(id)] = p


## ガーン顔: 水色の丸い顔に、小さな黒目の白目・縦に開いた口・おでこの青い縦線・横に汗
func _draw_gaan(c: Control) -> void:
	var r := MARK_SIZE * 0.42
	var o := Vector2(MARK_SIZE / 2.0, MARK_SIZE / 2.0 + 2.0)
	var ink := GameConfig.COLOR_INK
	c.draw_circle(o, r + 3.0, ink)
	c.draw_circle(o, r, Color("CFE0FF"))
	# おでこの縦線
	for k in 3:
		var x := o.x - r * 0.3 + float(k) * r * 0.3
		c.draw_line(Vector2(x, o.y - r * 0.8), Vector2(x, o.y - r * 0.4), Color("3B5BDB"), 3.0, true)
	# 白目と小さな黒目
	for side in [-1.0, 1.0]:
		var e := o + Vector2(side * r * 0.36, -r * 0.08)
		c.draw_circle(e, r * 0.2, ink)
		c.draw_circle(e, r * 0.15, Color.WHITE)
		c.draw_circle(e, r * 0.05, ink)
	# 縦に開いた口
	var mouth := PackedVector2Array()
	for k in 16:
		var a := TAU * float(k) / 16.0
		mouth.append(o + Vector2(cos(a) * r * 0.16, r * 0.42 + sin(a) * r * 0.3))
	c.draw_colored_polygon(mouth, ink)
	# 汗(右上のしずく)
	var d := o + Vector2(r * 1.0, -r * 0.55)
	var drop := PackedVector2Array([d + Vector2(0, -r * 0.42), d + Vector2(r * 0.2, -r * 0.02), d + Vector2(0, r * 0.18), d + Vector2(-r * 0.2, -r * 0.02)])
	c.draw_colored_polygon(drop, Color("7EC8FF"))
	c.draw_polyline(PackedVector2Array([drop[0], drop[1], drop[2], drop[3], drop[0]]), ink, 2.0, true)


## 振り返りの演出: 言葉と目印を少しずつ出す。all = true なら全部出す(投票中はずっと全部)
## counts: id -> 見せる言葉の数 / item: 落とし物の▼を出すか / marks: ガーン顔を出すお手つきの人
func set_evidence_reveal(all: bool, counts: Dictionary = {}, item: bool = true, marks: Array = []) -> void:
	# 新しく見せたものは、ポンと飛び出す
	for id in _ev_nodes:
		var nodes: Array = _ev_nodes[id]
		var before: int = nodes.size() if _reveal_all else int(_reveal_counts.get(id, 0))
		var after: int = nodes.size() if all else int(counts.get(id, 0))
		for i in range(before, mini(after, nodes.size())):
			_pop_in(nodes[i] as Control)
	for id in _oops_marks:
		var was: bool = _reveal_all or id in _reveal_marks
		if not was and (all or id in marks):
			_pop_in(_oops_marks[id] as Control)
	_reveal_all = all
	_reveal_counts = counts.duplicate()
	_reveal_item = item
	_reveal_marks = marks.duplicate()


func _pop_in(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.3, 0.3)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 頭の上の物や名札を置かない場所(画面の下の「発表へ」ボタンなど)
## チュートリアルの説明文の場所(main が毎フレーム渡す)。頭の上の言葉は、重なるときはこの上へ持ち上げる
var text_keepout := Rect2()


func set_blocked(rects: Array[Rect2]) -> void:
	_blocked = rects


## 消すときは、ふっと消える(keep = true なら、すぐ消す)
func _fade_free(c: Control, instant: bool) -> void:
	if c == null or not is_instance_valid(c):
		return
	if instant or not c.visible:
		c.queue_free()
		return
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.35)
	tw.tween_callback(c.queue_free)


## 落とし物の「▼」の位置を変える(投票の間、毎フレーム。落とし物を置いたあとに分かるので)
func set_item_mark(item_top: Vector3) -> void:
	if _vote_on and item_top != _item_mark_pos:
		_set_vote_marks(item_top, _oops_marks.keys(), true)


## 吹き出しを置かない上の帯の高さ(画面の上の枠の下)
func set_label_top(y: float) -> void:
	_label_top = maxf(y, 8.0)


## 牛乳で前が白い間は、名札を隠す(吹き出しは出したまま)
func set_tags_hidden(v: bool) -> void:
	_tags_hidden = v


## 届いている言葉の吹き出しを隠す(夜の教室のフラッシュでまぶしい間)
var _bubbles_hidden := false


func set_bubbles_hidden(v: bool) -> void:
	_bubbles_hidden = v


## 画面のこの位置にある名札の人(なければ -1)
func tag_hit(pos: Vector2) -> int:
	for id in _tags:
		var p: PanelContainer = _tags[id]["panel"]
		if p.visible and p.get_global_rect().grow(8.0).has_point(pos):
			return id
	return -1


func update(state: GameState, cam: Camera3D) -> void:
	if cam == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var me := state.get_local_player()
	var can_stamp := me != null and (me.role == GameState.Role.SEATED or me.role == GameState.Role.ONI or me.role == GameState.Role.OUT) \
			and (state.phase == GameState.Phase.WALKING or state.phase == GameState.Phase.DROPPED)
	var top := _label_top
	var cam_still := cam.global_transform.is_equal_approx(_last_cam_xf)
	_last_cam_xf = cam.global_transform
	_imp_used = false
	_tag_rects.clear()
	_head_rects.clear()
	# 手前(カメラに近い)人から置く
	var order := _models.keys()
	order.sort_custom(func(x, y): return _dist(x, cam) < _dist(y, cam))
	# ⚙ボタンのあたりには置かない
	var placed: Array[Rect2] = [Rect2(Vector2(vp.x - GEAR_SIZE.x, 0), GEAR_SIZE)]
	placed.append_array(_blocked)
	# 1) 名札: 足もとのすぐ下
	for id in order:
		if not _tags.has(id):
			continue
		var t: Dictionary = _tags[id]
		var p: PanelContainer = t["panel"]
		var m: CharacterModel = t["model"]
		var foot := m.global_position
		if cam.is_position_behind(foot) or not m.visible:
			p.visible = false
			continue
		var sp := cam.unproject_position(foot)
		var sz := p.get_combined_minimum_size()
		p.size = sz
		if sp.x < -sz.x or sp.x > vp.x + sz.x or sp.y > vp.y + sz.y * 2.0 or sp.y < 0.0:
			p.visible = false
			continue
		var r := Rect2(Vector2(sp.x - sz.x / 2.0, sp.y + 2.0), sz)
		r = _fit(r, vp, top, placed, sz.y * 0.6, 9)
		# (歩いている鬼の名札は、ほかの名札・吹き出しのよける相手にしない。鬼が動くたびにまわりがずれないように)
		if id != state.oni_id:
			placed.append(r)
		p.visible = not _tags_hidden
		p.position = r.position.floor()
		var blocked := can_stamp and state.stamp_block_reason(me.id, id) in ["neighbor", "already"]
		p.modulate.a = BLOCKED_ALPHA if blocked else 1.0
		_tag_rects[id] = r
	# 2) 頭の上: 届いている言葉(プレイ中)または証拠(投票中)。置き場所は BubbleLayout.stack_above だけで決める
	# (受け取った人の頭の真上に下から積む。横にはずらさない。重なるときは上に持ち上げるだけ。鬼の分は出さない)
	# (落とし物の▼とハンカチ: 重なるときは、その上へ持ち上げる)
	var lift_obs: Array[Rect2] = []
	# (チュートリアルの説明文: 重なるときは、その上へ持ち上げる。横にはずらさない)
	if text_keepout.has_area():
		lift_obs.append(text_keepout)
	if _vote_on and _item_mark and _item_mark_pos != Vector3.INF and not cam.is_position_behind(_item_mark_pos):
		var ip0 := cam.unproject_position(_item_mark_pos)
		var ms0 := _item_mark.get_combined_minimum_size()
		var iw := maxf(ms0.x, 70.0)
		lift_obs.append(Rect2(Vector2(ip0.x - iw * 0.5, ip0.y - ms0.y - 16.0), Vector2(iw, ms0.y + 16.0 + 36.0)))
	# (プレイ中: 鬼が前を通って重なっている間は、動かさずに少し薄くする)
	var oni_areas: Array[Rect2] = []
	if not _vote_on:
		var om: CharacterModel = _models.get(state.oni_id)
		if om and is_instance_valid(om) and om.visible:
			oni_areas.append(_body_area(cam, om))
			if _tag_rects.has(state.oni_id):
				oni_areas.append(_tag_rects[state.oni_id])
	# カメラが動く画面(自分が座っていない: 鬼・抜けた人、追いかけっこ中など): スタンプは頭にくっついて動くだけ
	# (BubbleLayout.attach_above。重なってもずらさない。カメラに近い人のスタンプが手前)。座っている人の画面は今のまま
	var follow := not _vote_on and (me == null or me.role != GameState.Role.SEATED or state.phase == GameState.Phase.CHASE)
	var entries := []
	var per := {}
	for id in order:
		var nodes: Array = []
		if _vote_on:
			nodes = _ev_nodes.get(id, [])
		elif _tags.has(id):
			nodes = _play_bubbles(state, id)
		if _tags.has(id) and _vote_on:
			for b in _tags[id]["bubbles"]:
				(b as Control).visible = false
		var m: CharacterModel = _models.get(id)
		var alive: bool = m != null and is_instance_valid(m) and m.visible
		var anchor: Vector3 = (m.tag_anchor() - Vector3(0, 0.15, 0)) if alive else Vector3.ZERO
		if alive and not _vote_on:
			# (プレイ中: 体のゆれで頭の位置が少し動いても吹き出しが動かないように、席の位置からの決まった高さで)
			if not _bubble_height.has(id):
				_bubble_height[id] = anchor.y - m.global_position.y
			anchor = m.global_position + Vector3(0, float(_bubble_height[id]), 0)
		# 鬼はスタンプを持たない(頭の上にもそばにも出さない)
		if id == state.oni_id:
			for n in nodes:
				(n as Control).visible = false
			nodes = []
		if nodes.is_empty() or not alive or cam.is_position_behind(anchor):
			for n in nodes:
				(n as Control).visible = false
			if nodes.is_empty():
				_play_lift.erase(id)
				_bubble_height.erase(id)
			if alive and not cam.is_position_behind(anchor):
				var hp := cam.unproject_position(anchor)
				_head_rects[id] = Rect2(hp, Vector2.ZERO)
			continue
		var sp := cam.unproject_position(anchor)
		var w := 0.0
		var h := 0.0
		var sizes := []
		# (カメラが動く画面: 遠くの人のは少し小さく・少し薄く。文字が読めるように、小さくするのは FOLLOW_FAR_SCALE まで)
		var far_k := 0.0
		if follow:
			far_k = clampf((cam.global_position.distance_to(anchor) - GameConfig.STAMP_FAR_NEAR) \
					/ (GameConfig.STAMP_FAR_FAR - GameConfig.STAMP_FAR_NEAR), 0.0, 1.0)
		var far_sc := lerpf(1.0, GameConfig.STAMP_FAR_SCALE, far_k)
		# (プレイ中: 新しいものがいちばん上で、古いものほど少し小さく・少し薄く)
		# (文字を大きくした画面(UiScale)でも、スタンプは HUD ほど大きくしない。投票の証拠は文字の大きさで合わせてある)
		var ss := UiScale.stamp_scale()
		for i in nodes.size():
			var age := 0 if _vote_on else nodes.size() - 1 - i
			var sc: float = 1.0 if _vote_on else [1.0, 0.86, 0.76][mini(age, 2)] * far_sc * ss
			var c0 := n_ctrl(nodes[i])
			var bs := c0.get_combined_minimum_size()
			c0.size = bs
			if not _vote_on:
				var fx: float = c0.get_meta("flip", 1.0)
				c0.scale = Vector2(sc * fx, sc)
			w = maxf(w, bs.x * sc)
			h += bs.y * sc + 2.0
			sizes.append(bs * (Vector2(sc, sc) if not _vote_on else Vector2.ONE))
		# (お手つきの人は、吹き出しの上に「ガーン!」の分も)
		if _vote_on and _oops_marks.has(id):
			h += (_oops_marks[id] as Control).get_combined_minimum_size().y + 4.0
		# 投票の証拠: カメラが動いている間は決めない(止まってから決めて、そのあとは動かさない)
		if _vote_on and not _ev_lift.has(id) and not cam_still:
			for n in nodes:
				(n as Control).visible = false
			continue
		# プレイ中: 言葉の数が変わったら、持ち上げる高さを決め直す
		if not _vote_on and int(_play_lift_n.get(id, -1)) != nodes.size():
			_play_lift.erase(id)
			_play_lift_n[id] = nodes.size()
		entries.append({"id": id, "head": sp, "size": Vector2(w, h), "far_a": lerpf(1.0, GameConfig.STAMP_FAR_ALPHA, far_k)})
		per[id] = {"nodes": nodes, "sizes": sizes}
	var locks: Dictionary = _ev_lift if _vote_on else _play_lift
	var area := _bubble_area(vp, top)
	var blocks := {}
	if follow:
		for e in entries:
			blocks[e["id"]] = BubbleLayout.attach_above(e["head"], e["size"], area)
	else:
		blocks = BubbleLayout.stack_above(entries, area, lift_obs, locks)
	_stamp_layout.clear()
	# (カメラが動く画面: 遠くの人の分ほど手前に描かない。order は近い順なので、近い人ほど大きい z)
	var rank := entries.size()
	for e in entries:
		var id: int = e["id"]
		var r: Rect2 = blocks[id]
		if not follow and not locks.has(id):
			locks[id] = BubbleLayout.base_rect(e["head"], e["size"], area).position.y - r.position.y
		_stamp_layout.append({"target": id, "rect": r, "head": e["head"], "area": area, "follow": follow})
		var nodes: Array = per[id]["nodes"]
		rank -= 1
		var dim := 1.0
		if follow:
			# (頭が上のUIの帯の中に入ったら、薄くする)
			if (e["head"] as Vector2).y < top:
				dim = GameConfig.STAMP_UNDER_BAND_ALPHA
			# (遠くの人のは少しだけ薄く。文字は読めるまま)
			dim *= float(e.get("far_a", 1.0))
		if not _vote_on and GameConfig.STAMP_DIM_UNDER_ONI:
			for q in oni_areas:
				if (q as Rect2).intersects(r):
					dim = GameConfig.STAMP_UNDER_ONI_ALPHA
		_bubble_dim[id] = move_toward(float(_bubble_dim.get(id, 1.0)), dim, 0.12)
		_head_rects[id] = r
		var pos := BubbleLayout.stack_items(r, per[id]["sizes"])
		var count: int = nodes.size() if (not _vote_on or _reveal_all) else int(_reveal_counts.get(id, 0))
		for i in nodes.size():
			var c := nodes[i] as Control
			# (カメラが動く画面では、1人分のかたまりごと同じだけ動かす: 1枚ずつ丸めると、ずれ方がちがってふるえる)
			c.position = (r.position.floor() + (pos[i] as Vector2) - r.position) if follow else (pos[i] as Vector2).floor()
			c.z_index = rank if follow else 0
			c.visible = (not _bubbles_hidden or _vote_on) and i < count
			# (チュートリアルの説明文: 上に持ち上げてもよけきれなかった言葉は、説明文の裏に隠れるので出さない。横にはずらさない)
			if c.visible and text_keepout.has_area() and Rect2(c.position, c.size).intersects(text_keepout):
				c.visible = false
			if not _vote_on:
				c.modulate.a = [1.0, 0.85, 0.7][mini(nodes.size() - 1 - i, 2)] * float(_bubble_dim.get(id, 1.0))
	# 投票の目印: 落とし物の上の「▼」(上下にぴょこぴょこ)と、お手つきの人の頭の上(吹き出しの上)の「ガーン!」
	if _item_mark:
		var show := _item_mark_pos != Vector3.INF and not cam.is_position_behind(_item_mark_pos) and (_reveal_all or _reveal_item)
		_item_mark.visible = show
		if show:
			var ip := cam.unproject_position(_item_mark_pos)
			var ms := _item_mark.get_combined_minimum_size()
			var bob := absf(sin(Time.get_ticks_msec() / 1000.0 * 5.0)) * 12.0
			_item_mark.position = Vector2(ip.x - ms.x / 2.0, ip.y - ms.y - 2.0 - bob).floor()
	for id in _oops_marks:
		var mk: Control = _oops_marks[id]
		if not _head_rects.has(id) or not (_reveal_all or id in _reveal_marks):
			mk.visible = false
			continue
		var hr: Rect2 = _head_rects[id]
		var ms2 := mk.get_combined_minimum_size()
		mk.size = ms2
		mk.position = Vector2(clampf(hr.get_center().x - ms2.x / 2.0, 4.0, vp.x - ms2.x - 4.0), hr.position.y).floor()
		mk.visible = true
	# (いたずらっ子の演出が終わった・言葉が消えたら、いたずらっ子も隠す)
	if _imp and not _imp_used:
		_imp.visible = false
		_imp_laugh.visible = false
	# 「送る相手」「あなたの票」の印: 頭の上の吹き出しのさらに上
	_marker.visible = _target >= 0 and _head_rects.has(_target)
	if _marker.visible:
		var r: Rect2 = _head_rects[_target]
		var ms := _marker.get_combined_minimum_size()
		var mx := clampf(r.get_center().x - ms.x / 2.0, 4.0, vp.x - ms.x - GEAR_SIZE.x * 0.5)
		_marker.position = Vector2(mx, maxf(r.position.y - ms.y - 4.0, 4.0)).floor()


## プレイ中に頭の上に出す、届いている言葉の吹き出し(色は言葉の意味。「送った人:言葉」)
func _play_bubbles(state: GameState, id: int) -> Array:
	var t: Dictionary = _tags[id]
	var bubbles: Array = t["bubbles"]
	var all: Array = state.active_stamps.get(id, [])
	# (鬼など、座っていない人の頭の上には出さない。鬼はスタンプを受け取らない役)
	var who_a := state.get_actor(id)
	if who_a == null or who_a.role != GameState.Role.SEATED:
		all = []
	# (1人につき、いちばん新しいものだけ。新しいのが来たら古いのは消える)
	var list: Array = all.slice(maxi(all.size() - GameConfig.HEAD_STAMP_CHIPS, 0))
	var out := []
	for i in bubbles.size():
		var b: PanelContainer = bubbles[i]
		if i >= list.size() or _bubbles_hidden:
			b.visible = false
			continue
		var st: Dictionary = list[i]
		var kind := str(st["kind"])
		var l: Label = t["labels"][i]
		var who := stamp_who(state, st)
		# いたずらっ子に書き換えられた自分の言葉: 自分の画面だけ、はじめは押した言葉 → 消しゴムで消して → クレヨンで書き換える
		var ph := {}
		if st.get("prank", false) and int(st["sender"]) == state.local_player_id:
			ph = _prank_phase(id, st, b)
		var shown := kind
		if not ph.is_empty() and ph["stage"] in ["fly", "erase"]:
			shown = str(st["orig"])
		# あまのじゃく: 送った本人の画面だけ、はじめは押した言葉 → くるっと回って、届いた言葉(逆)に変わる
		# (横の縮みは、並べるところで大きさにかける: meta "flip")
		b.set_meta("flip", 1.0)
		if st.get("amano", false) and int(st["sender"]) == state.local_player_id:
			var k := _amano_flip_k(id, st)
			if k < 0.5:
				shown = str(st.get("orig", kind))
			b.set_meta("flip", maxf(absf(cos(k * PI)), 0.05))
		(t["styles"][i] as StyleBoxFlat).bg_color = kind_color(shown)
		var text := "%s:%s" % [who, stamp_text(state, st["sender"], shown)]
		if st.get("amano", false):
			# (あまのじゃくが出てきたあとの言葉には、小さなマーク)
			text = "🙃" + text
		if l.text != text:
			l.text = text
		l.visible_ratio = 1.0
		l.modulate.a = 1.0
		if not ph.is_empty():
			match str(ph["stage"]):
				"erase":
					# 文字が少しずつかすれて消える
					l.modulate.a = 1.0 - float(ph["k"])
				"write":
					# 一文字ずつ書く(名前のところはそのまま)
					var head := who.length() + 1
					l.visible_characters = head + int(float(text.length() - head) * float(ph["k"]))
		out.append(b)
	return out


## あまのじゃくの「くるっ」: 0〜1(AMANO_FLIP_TIME 秒で回る。はじめて見たときに「くるっ」の音)
var _amano_flips := {}


func _amano_flip_k(target_id: int, st: Dictionary) -> float:
	var key := "%d|%d|%s" % [int(st["sender"]), target_id, str(st.get("born_angle", 0.0))]
	var now := Time.get_ticks_msec()
	if not _amano_flips.has(key):
		_amano_flips[key] = now
		AudioDirector.sfx("amano_flip", -4.0)
	return clampf(float(now - int(_amano_flips[key])) / 1000.0 / GameConfig.AMANO_FLIP_TIME, 0.0, 1.0)


# --- いたずらっ子の演出(書き換えられた本人の画面だけ): 飛んでくる → 消しゴムでゴシゴシ → クレヨンでカキカキ → 「にしし」と去る ---
## 書き換えられた言葉ごとの始まった時刻(ミリ秒)と、鳴らした音
var _prank_anims := {}
var _imp: PrankImp
var _imp_laugh: Label
var _imp_used := false


## その言葉の演出の段階: {"stage": "fly"|"erase"|"write"|"out"|"done", "k": 0〜1}。いたずらっ子も動かす
func _prank_phase(target_id: int, st: Dictionary, bubble: Control) -> Dictionary:
	var key := "%d|%d|%s" % [int(st["sender"]), target_id, str(st.get("born_angle", 0.0))]
	var now := Time.get_ticks_msec()
	if not _prank_anims.has(key):
		_prank_anims[key] = {"t0": now, "sounds": {}}
	var info: Dictionary = _prank_anims[key]
	var t := float(now - int(info["t0"])) / 1000.0
	var t1 := GameConfig.PRANK_FLY_IN
	var t2 := t1 + GameConfig.PRANK_ERASE
	var t3 := t2 + GameConfig.PRANK_WRITE
	var t4 := t3 + GameConfig.PRANK_FLY_OUT
	var out := {"stage": "done", "k": 1.0}
	if t < t1:
		out = {"stage": "fly", "k": t / t1}
	elif t < t2:
		out = {"stage": "erase", "k": (t - t1) / GameConfig.PRANK_ERASE}
		_prank_sound(info, "prank_erase")
	elif t < t3:
		out = {"stage": "write", "k": (t - t2) / GameConfig.PRANK_WRITE}
		_prank_sound(info, "prank_write")
	elif t < t4:
		out = {"stage": "out", "k": (t - t3) / GameConfig.PRANK_FLY_OUT}
		_prank_sound(info, "prank_laugh")
	_move_imp(out, bubble)
	return out


func _prank_sound(info: Dictionary, sound: String) -> void:
	var played: Dictionary = info["sounds"]
	if not played.has(sound):
		played[sound] = true
		AudioDirector.sfx(sound, -4.0)


## いたずらっ子を、画面のすみ → 吹き出しの横 → 画面の外へ
func _move_imp(ph: Dictionary, bubble: Control) -> void:
	if _imp == null:
		_imp = PrankImp.new()
		_imp.z_index = 100
		add_child(_imp)
		_imp_laugh = UiStyle.label("にしし", 22, Color("D9480F"))
		_imp_laugh.add_theme_color_override("font_outline_color", Color.WHITE)
		_imp_laugh.add_theme_constant_override("outline_size", 8)
		_imp_laugh.z_index = 100
		add_child(_imp_laugh)
	var vp := get_viewport().get_visible_rect().size
	var corner := Vector2(vp.x - UiStyle.SAFE - 230.0, 14.0)
	var spot := bubble.position + Vector2(bubble.size.x - 10.0, -_imp.size.y * 0.55)
	var k := float(ph["k"])
	_imp_used = str(ph["stage"]) != "done"
	_imp_laugh.visible = false
	match str(ph["stage"]):
		"fly":
			_imp.visible = true
			_imp.tool = "eraser"
			_imp.position = corner.lerp(spot, k * k * (3.0 - 2.0 * k))
		"erase":
			_imp.visible = true
			_imp.tool = "eraser"
			_imp.position = spot + Vector2(sin(k * 40.0) * 10.0, 0)
		"write":
			_imp.visible = true
			_imp.tool = "crayon"
			_imp.position = spot + Vector2(-bubble.size.x * (1.0 - k) * 0.6, cos(k * 30.0) * 3.0)
		"out":
			_imp.visible = true
			_imp.tool = ""
			_imp.position = spot + Vector2(k * 220.0, -k * 160.0)
			_imp_laugh.visible = true
			_imp_laugh.position = spot + Vector2(-10.0, -28.0 - k * 20.0)
		_:
			_imp.visible = false


## 札を画面の内側に収め、ほかの札と重ならない近くの場所をさがす(上下に少しずつ、少しだけ左右にも)
## プレイ中の頭の上の吹き出しの場所(頭の上の位置からのずれ。出た瞬間に決めて、消えるまで変えない)と、鬼と重なって薄くしている量
## プレイ中: 持ち上げた高さ(id -> px)と、そのときの言葉の数(数が変わったら決め直す)
var _play_lift := {}
var _play_lift_n := {}
## いまの画面のスタンプの場所(テスト用): [{target, rect, head, area}]
var _stamp_layout: Array = []
## 投票の証拠の吹き出し: 頭の上からのずれ(出た瞬間に1回だけ決めて、そのあとは動かさない)
var _ev_lift := {}
## カメラが止まっているか調べるための、前のフレームのカメラの位置
var _last_cam_xf := Transform3D()
var _bubble_dim := {}
var _bubble_height := {}


## 体全体の、画面の上の範囲(鬼が前を通って吹き出しと重なっているか調べる)
func _body_area(cam: Camera3D, m: CharacterModel) -> Rect2:
	var top := m.tag_anchor()
	var foot := m.global_position
	if cam.is_position_behind(top) or cam.is_position_behind(foot):
		return Rect2()
	var a := cam.unproject_position(top)
	var b := cam.unproject_position(foot)
	var half := cam.unproject_position(top + cam.global_transform.basis.x * 0.45).distance_to(a)
	return Rect2(Vector2(a.x - half, a.y), Vector2(half * 2.0, maxf(b.y - a.y, 1.0)))


static func n_ctrl(n: Variant) -> Control:
	return n as Control


## 言葉を送ってくれた人の名札を、一瞬光らせる(自分に言葉が届いたとき)
func flash_tag(id: int) -> void:
	if not _tags.has(id):
		return
	var p: PanelContainer = _tags[id]["panel"]
	p.pivot_offset = p.size * 0.5
	p.self_modulate = Color(2.2, 2.0, 0.8)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2(1.3, 1.3), 0.1)
	tw.tween_property(p, "scale", Vector2.ONE, 0.25)
	tw.parallel().tween_property(p, "self_modulate", Color.WHITE, 0.6)


## いまの画面のスタンプの場所(テスト用): [{"target", "rect", "head", "area"}](BubbleLayout.stack_above で決めたもの)
func stamp_layout() -> Array:
	return _stamp_layout


## 吹き出しを置いてよい範囲(画面のはしで切れないように)
func _bubble_area(vp: Vector2, top: float) -> Rect2:
	return Rect2(UiStyle.SAFE, top, vp.x - UiStyle.SAFE * 2.0, vp.y - 6.0 - top)


func _fit(base: Rect2, vp: Vector2, top: float, placed: Array[Rect2], step: float, tries: int, side := 0.7) -> Rect2:
	var sz := base.size
	var best := base
	var best_cost := INF
	for k in tries:
		var dy := step * float((k + 1) / 2) * (-1.0 if k % 2 == 1 else 1.0)
		for dx in [0.0, -sz.x * side * 0.5, sz.x * side * 0.5, -sz.x * side, sz.x * side]:
			var r := base
			r.position += Vector2(dx, dy)
			r.position.x = clampf(r.position.x, UiStyle.SAFE, vp.x - UiStyle.SAFE - sz.x)
			r.position.y = clampf(r.position.y, top, vp.y - sz.y - 6.0)
			var cost := 0.0
			for q in placed:
				var inter := q.grow(2.0).intersection(r)
				if inter.has_area():
					cost += inter.get_area()
			if cost <= 0.0:
				return r
			if cost < best_cost:
				best_cost = cost
				best = r
	return best


## スタンプの文字: 言葉+絵文字。スタンプは種類とシャッフルの番号で届き、受け取った人の言語で出す。
## 自作の言葉は、送った人と受け取った人の言語が同じときだけ出す(ちがえば、受け取った人の言語のシャッフルの言葉)。
## 「ほかの人の自作の言葉を表示しない」なら、同じ意味のシャッフルの言葉
static func stamp_text(state: GameState, sender: int, kind: String) -> String:
	var word := ""
	var same_lang := str(state.stamp_langs.get(sender, Locale.current())) == Locale.current()
	if sender == state.local_player_id or (not Profile.hide_custom_words and same_lang):
		word = str((state.stamp_words.get(sender, {}) as Dictionary).get(kind, ""))
	if word == "":
		# 自作の言葉がない(または出さない)ときは、その人のシャッフルの言葉を、受け取った人の言語で
		var pick: Dictionary = state.stamp_picks.get(sender, {})
		word = Texts.stamp_word(kind, int(pick.get(kind, 0)))
	return Texts.stamp(kind, word)


## 証拠の名前(自分は「あなた」、鬼は「鬼」)
static func evidence_name(state: GameState, id: int) -> String:
	if id == state.local_player_id:
		return TranslationServer.translate("あなた")
	if id == state.oni_id:
		return TranslationServer.translate("鬼")
	var a := state.get_actor(id)
	return Locale.actor_name(a.display_name) if a else "?"


## 人数が少ないとき(6人まで)は、見える後ろが少ないので、スタンプの送り主は「だれか」にする(送ったときの鬼と自分は別)
static func is_anonymous(state: GameState, id: int, was_oni: bool = false) -> bool:
	return state.seat_count <= GameConfig.STAMP_ANON_MAX_SEATS and not was_oni and id != state.oni_id and id != state.local_player_id


## 送ったときに鬼だったか(記録がなければ、いまの鬼か)
static func sent_as_oni(state: GameState, st: Dictionary) -> bool:
	return bool(st["sender_oni"]) if st.has("sender_oni") else int(st.get("sender", -1)) == state.oni_id


## 送った人の名前(役名ではなく、いつも名前。送ったときに鬼だった人は「name(鬼)」。自分は「あなた」。ボットの性格は出さない)
## anon = true なら、人数が少ないときのルールどおり、鬼と自分以外は「だれか」
## you_word = false: 自分も「あなた」ではなく名前で(ネタばらしの吹き出し。自分は名札の「(あなた)」で分かる)
static func stamp_who(state: GameState, st: Dictionary, anon: bool = true, you_word: bool = true) -> String:
	var id := int(st.get("sender", -1))
	var was_oni := sent_as_oni(state, st)
	var n := ""
	if id == state.local_player_id and you_word:
		n = Locale.t("あなた")
	elif anon and is_anonymous(state, id, was_oni):
		return Locale.t("だれか")
	else:
		var raw := str(st.get("sender_name", ""))
		if raw == "":
			var a := state.get_actor(id)
			raw = a.display_name if a else "?"
		n = Locale.actor_name(raw)
	if was_oni:
		n += Locale.t("(鬼)")
	return n


func _dist(id: int, cam: Camera3D) -> float:
	var m: Node3D = _models.get(id)
	return cam.global_position.distance_to(m.global_position) if m and is_instance_valid(m) else 999.0


## 投票の証拠: 大事な人(落とされた人・お手つきの人)の頭の上に、届いていた言葉を再現する
## (id -> [{"text": "送った人:言葉", "kind"}]。プレイ中の吹き出しと同じ形・意味の色・3つまで)。
## 1つも届いていなければ、灰色の「だれも教えてくれなかった…」
static func evidence_bubbles(state: GameState) -> Dictionary:
	var ev := {}
	for id in state.evidence_key_ids():
		var lines := []
		for x in state.evidence_received(int(id)):
			var kind := str(x["kind"])
			lines.append({"text": ("🙃" if x.get("amano", false) else "") + "%s:%s" % [stamp_who(state, x, false), stamp_text(state, int(x["sender"]), kind)],
					"kind": kind})
		if lines.is_empty():
			lines.append({"text": TranslationServer.translate("だれも教えてくれなかった…"), "kind": "none"})
		ev[int(id)] = lines
	return ev
