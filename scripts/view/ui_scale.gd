class_name UiScale
extends RefCounted
## 画面の文字・ボタンの大きさと、全画面(Web)。
## - ふだんは 1280×720 の画面を、ブラウザの高さに合わせて引きのばす(project.godot の stretch canvas_items / expand)。
##   Android のブラウザはアドレスバーや下のボタンの帯で使える高さが低く、そのぶん文字が小さくなる。
##   そこで、画面の実際の大きさ(CSS の px。devicePixelRatio をのぞいた大きさ)を見て、
##   文字が MIN_CSS_SCALE より小さくならないように、ゲームの画面全体を大きくする(Window.content_scale_factor)。
##   大きくすると、ゲームの画面(論理の大きさ)はそのぶん狭くなる。狭くなりすぎないよう MIN_LOGICAL_H / MIN_LOGICAL_W まで
## - ⚙の「文字の大きさ: 小・中・大」(Profile.text_size)を、その上にかける(HUD・スタンプ・名札・ボタン・説明文、2D の文字は全部)
## - 全画面: Android の Web では、最初のタップで全画面にする(Fullscreen API。Profile.fullscreen_auto)。
##   全画面にできない端末(iPhone の Safari など)では何もしない。⚙で「全画面にする/やめる」

## 基準の画面(project.godot の viewport)
const BASE := Vector2(1280, 720)
## ゲームの画面の 1 が、CSS の px でいくつより小さくならないようにするか(28 の文字 → 約 17px)
const MIN_CSS_SCALE := 0.6
## 大きくしても、ゲームの画面(論理の大きさ)はこれより狭くしない
const MIN_LOGICAL_H := 500.0
const MIN_LOGICAL_W := 960.0
## 文字の大きさ: 小・中・大(Profile.text_size 0〜2)
const TEXT_SIZES := [0.88, 1.0, 1.15]
const TEXT_SIZE_NAMES := ["小", "中", "大"]

## テスト・スクショ用: ブラウザの画面の大きさ(CSS の px)を決めうちする(0 なら本物)
static var css_override := Vector2.ZERO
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
	var f := factor_for(css_size(), Profile.text_size)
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


## CSS の px の画面の大きさと、文字の大きさの設定から、content_scale_factor を決める
static func factor_for(css: Vector2, text_size: int) -> float:
	if css.x <= 0.0 or css.y <= 0.0:
		return 1.0
	# 引きのばしたときの、ゲームの画面の 1 が CSS の px でいくつか
	var base := minf(css.x / BASE.x, css.y / BASE.y)
	var f := maxf(1.0, MIN_CSS_SCALE / base) * float(TEXT_SIZES[clampi(text_size, 0, TEXT_SIZES.size() - 1)])
	# 大きくすると、ゲームの画面は css / (base × f) になる。狭くなりすぎないように
	var f_max := minf(css.y / (base * MIN_LOGICAL_H), css.x / (base * MIN_LOGICAL_W))
	f = minf(f, maxf(f_max, 1.0))
	return snappedf(clampf(f, 0.8, 2.0), 0.01)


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
