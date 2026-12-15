class_name Profile
extends RefCounted
## 自分の名前と体の色。ロビーで決めて、この端末に保存する(次に開いたときも同じ)。
## オンラインでは、参加する人はホストに送り、ホストがその名前と色で登場人物を作る。

const PATH := "user://profile.cfg"
## 名前の長さの上限(文字)
const NAME_MAX := 8
## ロビーで選べる10色(A案の見本)
const COLORS := [
	Color("EE6A4D"), Color("F2AA4C"), Color("EDC94B"), Color("7CC576"), Color("4D96FF"),
	Color("B07CF0"), Color("EF8FB0"), Color("FFFFFF"), Color("C9C2B6"), Color("2E2B28"),
]
const DEFAULT_NAME := "プレイヤー"

static var player_name := DEFAULT_NAME
## 宣伝用の動画を撮るための、ボットの名前(開発用。GameConfig.SHOW_PHOTO_MODE のときだけ使う)。
## ボット1〜9の順。空の人は、ふつうの「ボット1」などのまま
static var bot_names: Array = []
const BOT_NAME_SLOTS := 9
static var color: Color = COLORS[4]
## ボットの性格(「(せっかち)」など)を名前の横に出すか(⚙メニューで切りかえ。はじめはオフ)
static var show_personality := false
## 自分で決めたスタンプの言葉(Stamps の種類 -> 言葉。"" なら初期の言葉)。絵文字と意味は変わらない
static var stamp_words := {}
## スタンプの言葉のシャッフル({kind: セットの何番目か})。ロビーに出ている言葉が、次の試合で使われる
static var stamp_pick := {}
## ほかの人の自作の言葉を表示せず、初期の言葉で表示する
static var hide_custom_words := false
## 自分で選んだ言語("" なら端末の言語に合わせる。Locale)
static var lang := ""
## 音量(0〜1): 全体・BGM・効果音
static var vol_master := 1.0
static var vol_bgm := 0.7
static var vol_sfx := 1.0
## ロビーで選んだ舞台(Items.STAGES)
static var stage := "classroom"
## ひとりで遊ぶときの人数(鬼をふくむ全員。前回選んだ数を覚えておく)
static var players := GameConfig.PLAYER_COUNT_DEFAULT
## 小物(Accessories の形)
static var accessories := {}
## 音の鳴らし方: 1 = なめらか(ブラウザに音を混ぜてもらう・サンプル再生)/0 = ふつう/-1 = おまかせ
## (おまかせ: GPU を使えていない PC のブラウザだけ、なめらか)
static var smooth_mode := -1
## お手つきのときに画面をゆらすか(⚙メニューで切りかえ)
static var screen_shake := true
## チュートリアル: 0 = まだ聞いていない、1 = 「あとで」かスキップ(もう聞かない)、2 = 最後までやった
static var tutorial := 0
## 心臓の音(鬼がうしろにいる合図)の説明を、もう見たか(はじめての1回だけ出す)
static var heart_hint := false
## 追いかけっこで走った回数(スティックの指のお手本は、これが STICK_DEMO_RUNS 回になるまで見せる)
static var chase_runs := 0
## 1試合のラウンド数(準備画面・待合室で選ぶ。GameConfig.ROUNDS_CHOICES のどれか)
static var rounds := GameConfig.ROUNDS_PER_MATCH
## ひとりで遊ぶ: 最初に自分が鬼をやるか(準備画面のチェック)
static var oni_first := false
## みんなで遊ぶ: 「鬼やりたい!🙋」を押しているか(部屋の間だけ。保存しない。ホストに送る)
static var oni_want := false
## 文字の大きさ: 0 = 小・1 = 中・2 = 大(UiScale.TEXT_SIZES)
static var text_size := 1
## Android の Web で、最初のタップで全画面にするか(⚙で「全画面をやめる」を押したら false)
static var fullscreen_auto := true
static var _loaded := false


## 試合が始まったあと: 次の試合の言葉を引いておく(自作の言葉を入れている人は、自動では引き直さない)
static func roll_next_words() -> void:
	if stamp_words.is_empty():
		stamp_pick = Texts.random_pick()
		save()


## ロビーの「シャッフル」: 自作の言葉をやめて、3つの言葉を引き直す
static func shuffle_words() -> void:
	stamp_words = {}
	stamp_pick = Texts.random_pick()
	save()


## 自分のスタンプの言葉(今の言語。自作の言葉があればそれ)
static func my_stamp_word(kind: String) -> String:
	var w: String = stamp_words.get(kind, "")
	return w if w != "" else Texts.stamp_word(kind, int(stamp_pick.get(kind, 0)))


## 音を「なめらか」で鳴らすか(おまかせなら、GPU を使えていない PC のブラウザだけ)
static func smooth_audio() -> bool:
	# おまかせは、いまは「ふつう」(自動でなめらかにしたら、かえって割れたという声があったため)
	return smooth_mode == 1


static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	stamp_pick = Texts.random_pick()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	player_name = clean_name(str(cfg.get_value("profile", "name", DEFAULT_NAME)))
	color = parse_color(str(cfg.get_value("profile", "color", "")), color)
	show_personality = bool(cfg.get_value("profile", "show_personality", false))
	hide_custom_words = bool(cfg.get_value("profile", "hide_custom_words", false))
	lang = str(cfg.get_value("profile", "lang", ""))
	vol_master = clampf(float(cfg.get_value("profile", "vol_master", 1.0)), 0.0, 1.0)
	vol_bgm = clampf(float(cfg.get_value("profile", "vol_bgm", 0.7)), 0.0, 1.0)
	vol_sfx = clampf(float(cfg.get_value("profile", "vol_sfx", 1.0)), 0.0, 1.0)
	stamp_words = clean_words(cfg.get_value("profile", "stamp_words", {}))
	stamp_pick = Texts.clean_pick(cfg.get_value("profile", "stamp_pick", Texts.random_pick()))
	stage = Items.clean_stage(str(cfg.get_value("profile", "stage", "classroom")))
	accessories = Accessories.clean(cfg.get_value("profile", "accessories", {}))
	smooth_mode = clampi(int(cfg.get_value("profile", "smooth_mode", -1)), -1, 1)
	screen_shake = bool(cfg.get_value("profile", "screen_shake", true))
	bot_names = clean_bot_names(cfg.get_value("profile", "bot_names", []))
	tutorial = clampi(int(cfg.get_value("profile", "tutorial", 0)), 0, 2)
	players = clampi(int(cfg.get_value("profile", "players", GameConfig.PLAYER_COUNT_DEFAULT)), GameConfig.PLAYER_COUNT_MIN, GameConfig.PLAYER_COUNT_MAX)
	heart_hint = bool(cfg.get_value("profile", "heart_hint", false))
	chase_runs = maxi(int(cfg.get_value("profile", "chase_runs", 0)), 0)
	rounds = clean_rounds(int(cfg.get_value("profile", "rounds", GameConfig.ROUNDS_PER_MATCH)))
	oni_first = bool(cfg.get_value("profile", "oni_first", false))
	text_size = clampi(int(cfg.get_value("profile", "text_size", 1)), 0, 2)
	fullscreen_auto = bool(cfg.get_value("profile", "fullscreen_auto", true))


## ボットの名前を、正しい形(9人分の文字。空は使わない)に直す
static func clean_bot_names(v: Variant) -> Array:
	var out := []
	var src: Array = v if v is Array else []
	for i in BOT_NAME_SLOTS:
		var t := str(src[i]) if i < src.size() else ""
		out.append(clean_name(t) if t.strip_edges() != "" else "")
	return out


## 試合で使うボットの名前(開発用の機能がオフなら、使わない)
static func active_bot_names() -> Array:
	if not GameConfig.SHOW_PHOTO_MODE:
		return []
	return clean_bot_names(bot_names)


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "color", "#" + color.to_html(false))
	cfg.set_value("profile", "show_personality", show_personality)
	cfg.set_value("profile", "hide_custom_words", hide_custom_words)
	cfg.set_value("profile", "lang", lang)
	cfg.set_value("profile", "vol_master", vol_master)
	cfg.set_value("profile", "vol_bgm", vol_bgm)
	cfg.set_value("profile", "vol_sfx", vol_sfx)
	cfg.set_value("profile", "stamp_words", stamp_words)
	cfg.set_value("profile", "stamp_pick", stamp_pick)
	cfg.set_value("profile", "stage", stage)
	cfg.set_value("profile", "accessories", accessories)
	cfg.set_value("profile", "smooth_mode", smooth_mode)
	cfg.set_value("profile", "screen_shake", screen_shake)
	cfg.set_value("profile", "bot_names", bot_names)
	cfg.set_value("profile", "tutorial", tutorial)
	cfg.set_value("profile", "players", players)
	cfg.set_value("profile", "heart_hint", heart_hint)
	cfg.set_value("profile", "chase_runs", chase_runs)
	cfg.set_value("profile", "rounds", rounds)
	cfg.set_value("profile", "oni_first", oni_first)
	cfg.set_value("profile", "text_size", text_size)
	cfg.set_value("profile", "fullscreen_auto", fullscreen_auto)
	cfg.save(PATH)


## ラウンド数を、選べる値(GameConfig.ROUNDS_CHOICES)にする
static func clean_rounds(n: int) -> int:
	return n if n in GameConfig.ROUNDS_CHOICES else GameConfig.ROUNDS_PER_MATCH


## 名前を整える: 前後の空白と改行をとり、長すぎたら切る。空なら「プレイヤー」
static func clean_name(text: String) -> String:
	var t := text.strip_edges().replace("\n", "").replace("\t", "")
	if t.length() > NAME_MAX:
		t = t.substr(0, NAME_MAX)
	return t if t != "" else DEFAULT_NAME


## 「#4D96FF」や「4D96FF」を色にする。読めなければ fallback
static func parse_color(text: String, fallback: Color) -> Color:
	var t := text.strip_edges()
	if t == "":
		return fallback
	if not t.begins_with("#"):
		t = "#" + t
	if not Color.html_is_valid(t):
		return fallback
	var c := Color.html(t)
	c.a = 1.0
	return c


## スタンプの言葉を整える: 3つの種類だけ、使えない言葉(WordFilter)は消す(初期の言葉になる)
static func clean_words(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in Stamps.ALL:
		var w := WordFilter.clean(str((v as Dictionary).get(k, "")))
		if w != "":
			out[k] = w
	return out


## 音量を名前("vol_master" / "vol_bgm" / "vol_sfx")で読む・書く
static func get_volume(key: String) -> float:
	match key:
		"vol_master":
			return vol_master
		"vol_bgm":
			return vol_bgm
	return vol_sfx


static func set_volume(key: String, v: float) -> void:
	match key:
		"vol_master":
			vol_master = clampf(v, 0.0, 1.0)
		"vol_bgm":
			vol_bgm = clampf(v, 0.0, 1.0)
		_:
			vol_sfx = clampf(v, 0.0, 1.0)


## 通信で送れる形
static func to_dict() -> Dictionary:
	return {"name": player_name, "color": "#" + color.to_html(false), "words": stamp_words, "pick": stamp_pick, "lang": Locale.current(),
			"acc": accessories, "oni_want": oni_want}
