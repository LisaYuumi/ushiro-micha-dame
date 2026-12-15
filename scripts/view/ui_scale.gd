class_name UiScale
extends RefCounted
## 画面の文字・ボタンの大きさと、全画面(Web)。
## - ふだんは 1280×720 の画面を、ブラウザの高さに合わせて引きのばす(project.godot の stretch canvas_items / expand)。
##   Android のブラウザはアドレスバーや下のボタンの帯で使える高さが低く、そのぶん文字が小さくなる。
## - Android の Web では、まず最初のタップで全画面にする(Fullscreen API。Profile.fullscreen_auto)。全画面になれば高さが足りて、
##   大きくしなくてすむことが多い。最初のタップまでは大きくしない(全画面にしてから決める)。
## - それでも使える高さが低いとき(Android だけ。全画面にしなかった・できなかったとき)だけ、画面の実際の大きさ
##   (CSS の px。devicePixelRatio をのぞいた大きさ)を見て、文字が MIN_CSS_SCALE より小さくならないように、
##   2D の画面全体を大きくする(Window.content_scale_factor)。大きくするのは MAX_FACTOR(1.3倍)まで。
##   iPhone・PC など、今までちょうどよかった画面では大きくしない(前と同じ)。
## - ⚙の「文字の大きさ: 小・中・大」(Profile.text_size)を、その上にかける(「中」は前と同じ。上限は同じ MAX_FACTOR)。
## - 3D のカメラ(キャラの見える大きさ・角度)は、文字の大きさで変えない: カメラを決めるときに使う「UI の場所(px)」は
##   base_px で前の大きさの画面に直してから使う。スタンプ(頭の上の吹き出し)は HUD ほど大きくしない(stamp_scale)。

## 基準の画面(project.godot の viewport)
const BASE := Vector2(1280, 720)
## ゲームの画面の 1 が、CSS の px でいくつより小さくならないようにするか(Android だけ。28 の文字 → 約 15px。
## 2400×1080 の Android の全画面(CSS の高さ 411)では大きくしない。アドレスバーがあって 340 なら 1.16 倍)
const MIN_CSS_SCALE := 0.55
## 大きくするのは、前の大きさの何倍まで(文字の大きさの「大」もふくめて)
const MAX_FACTOR := 1.3
const MIN_FACTOR := 0.85
## スタンプ(頭の上の吹き出し)は、画面を大きくした分のこれだけ大きくする(0 = 前と同じ大きさ、1 = HUD と同じだけ)
const STAMP_GROWTH := 0.35
## 文字の大きさ: 小・中・大(Profile.text_size 0〜2)
const TEXT_SIZES := [0.88, 1.0, 1.15]
const TEXT_SIZE_NAMES := ["小", "中", "大"]

## テスト・スクショ用: ブラウザの画面の大きさ(CSS の px)を決めうちする(0 なら本物)
static var css_override := Vector2.ZERO
## テスト・スクショ用: Android かどうかを決めうちする(-1 = 本物、0 = ちがう、1 = Android)
static var android_override := -1
## 最初のタップ(Android ではここで全画面にする)があったか。テストでは true にしておく
static var tapped := false
static var _root: Window
static var _factor := 1.0


## 画面の大きさが変わるたびに、大きさを決め直す(main の _ready で1回だけ呼ぶ)
static func setup(root: Window) -> void:
	_root = root
	Profile.load_saved()
	if not root.size_changed.is_connected(apply):
		root.size_changed.connect(apply)
	apply()
	if auto_fullscreen_wanted():
		arm_first_tap_fullscreen()


## 今の大きさ(content_scale_factor)
static func factor() -> float:
	return _factor


## 決め直して、画面にかける
static func apply() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	var f := factor_for(css_size(), Profile.text_size, is_android() and (tapped or not auto_fullscreen_wanted()))
	if absf(f - _root.content_scale_factor) > 0.004:
		_root.content_scale_factor = f
	_factor = f


## ブラウザの画面(ゲームの絵を描く所)の大きさ。CSS の px(Web 以外は、ウィンドウの大きさ ÷ 画面の細かさ)
static func css_size() -> Vector2:
	if css_override != Vector2.ZERO:
		return css_override
	if OS.has_feature("web"):
		var v: Variant = JavaScriptBridge.eval("(function(){var c=document.querySelector('canvas');var w=c&&c.clientWidth?c.clientWidth:innerWidth;var h=c&&c.clientHeight?c.clientHeight:innerHeight;return w+','+h;})()", true)
		var p := str(v).split(",")
		if p.size() == 2 and float(p[0]) > 0.0 and float(p[1]) > 0.0:
			return Vector2(float(p[0]), float(p[1]))
	var sz := Vector2(_root.size) if _root else BASE
	return sz / maxf(DisplayServer.screen_get_scale(), 1.0)


## CSS の px の画面の大きさと、文字の大きさの設定から、content_scale_factor を決める。
## low_boost: 使える高さが低いときに大きくするか(Android の Web で、最初のタップのあと)
static func factor_for(css: Vector2, text_size: int, low_boost: bool) -> float:
	var f := float(TEXT_SIZES[clampi(text_size, 0, TEXT_SIZES.size() - 1)])
	if low_boost and css.x > 0.0 and css.y > 0.0:
		# 引きのばしたときの、ゲームの画面の 1 が CSS の px でいくつか
		var base := minf(css.x / BASE.x, css.y / BASE.y)
		f *= maxf(1.0, MIN_CSS_SCALE / base)
	return snappedf(clampf(f, MIN_FACTOR, MAX_FACTOR), 0.01)


## Android の Web か
static func is_android() -> bool:
	if android_override >= 0:
		return android_override == 1
	return OS.has_feature("web_android")


## 最初のタップ(main の _input から)。Android では全画面にしたあと(画面の大きさが変わったあと)に大きさを決める
static func note_tap() -> void:
	if tapped:
		return
	tapped = true
	if _root and is_instance_valid(_root):
		# (全画面への切りかえは少しあとで画面の大きさが変わる。その時にも決め直す)
		_root.get_tree().create_timer(0.6).timeout.connect(apply)


## 2D の大きさ(px)を、前の大きさ(content_scale_factor = 1)の画面の px に直す。3D のカメラを決めるときに使う
## (文字を大きくしても、カメラは変えない)
static func base_px(px: float) -> float:
	return px * _factor


## スタンプ(頭の上の吹き出し)にかける大きさ(画面全体を f 倍にしたとき、スタンプは 1 + (f-1)×STAMP_GROWTH 倍だけにする)
static func stamp_scale() -> float:
	return (1.0 + (_factor - 1.0) * STAMP_GROWTH) / maxf(_factor, 0.01)


## 文字の大きさを変える(端末に覚えておく)
static func set_text_size(n: int) -> void:
	Profile.text_size = clampi(n, 0, TEXT_SIZES.size() - 1)
	Profile.save()
	apply()


## 「文字の大きさ: 中」
static func text_size_label() -> String:
	return TranslationServer.translate("文字の大きさ: %s") % TranslationServer.translate(TEXT_SIZE_NAMES[clampi(Profile.text_size, 0, 2)])


# --- 全画面(Web) ---

## 全画面にできる端末か(iPhone の Safari などはできない)
static func can_fullscreen() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("!!((document.fullscreenEnabled||document.webkitFullscreenEnabled)&&(document.documentElement.requestFullscreen||document.documentElement.webkitRequestFullscreen))", true))


static func is_fullscreen() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("!!(document.fullscreenElement||document.webkitFullscreenElement)", true))


## 全画面にする/やめる(ボタンを押したときに呼ぶ: ブラウザは、タップのすぐあとでないと全画面にさせてくれない)
static func set_fullscreen(on: bool) -> void:
	if not OS.has_feature("web"):
		return
	Profile.fullscreen_auto = on
	Profile.save()
	if on:
		JavaScriptBridge.eval(JS_ENTER + "window.__umdFs();", true)
	else:
		JavaScriptBridge.eval("(function(){try{var x=document.exitFullscreen||document.webkitExitFullscreen;if(x&&(document.fullscreenElement||document.webkitFullscreenElement))x.call(document);}catch(e){}})();", true)


## 「全画面にする」「全画面をやめる」
static func fullscreen_label() -> String:
	return TranslationServer.translate("全画面をやめる" if is_fullscreen() else "全画面にする")


## Android の Web で、最初のタップで全画面にするか(⚙で「やめる」を選んだ人は、もうしない)
static func auto_fullscreen_wanted() -> bool:
	return OS.has_feature("web_android") and Profile.fullscreen_auto and can_fullscreen()


## 最初のタップ(ブラウザのタップの中)で全画面にする。横向きに固定もしてみる(できない端末では何もしない)
static func arm_first_tap_fullscreen() -> void:
	JavaScriptBridge.eval(JS_ENTER + "(function(){var f=function(){document.removeEventListener('touchend',f,true);document.removeEventListener('click',f,true);window.__umdFs();};document.addEventListener('touchend',f,true);document.addEventListener('click',f,true);})();", true)


const JS_ENTER := "window.__umdFs=window.__umdFs||function(){try{var d=document.documentElement;if(document.fullscreenElement||document.webkitFullscreenElement)return;var r=d.requestFullscreen?d.requestFullscreen({navigationUI:'hide'}):(d.webkitRequestFullscreen?d.webkitRequestFullscreen():null);var lock=function(){try{if(screen.orientation&&screen.orientation.lock)screen.orientation.lock('landscape').catch(function(){});}catch(e){}};if(r&&r.then)r.then(lock).catch(function(){});else lock();}catch(e){}};"
