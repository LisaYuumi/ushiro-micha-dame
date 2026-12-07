class_name AmanojakuImp
extends Control
## あまのじゃく!: 腕組みをした、ひねくれた顔の小さなキャラクター(2D で描く)。
## 水色がかった緑の体に、黄色い小さな角が1本、紫のはね毛。半分とじた目で横を見て、口はへの字(ぷいっ)。
## (いたずらっ子の黄色い顔・ピエロの帽子とも、手下の紫とも、ちがう色と形)

## 話しているとき(口を開ける)
var talking := false
var _t := 0.0

const SKIN := Color("6CC7A8")
const SKIN_DARK := Color("4FA88B")
const HORN := Color("FFD54A")
const HAIR := Color("7A4FB8")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(60, 60)
	size = custom_minimum_size


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _outlined_circle(c: Vector2, r: float, col: Color, w: float) -> void:
	draw_circle(c, r + w, GameConfig.COLOR_INK)
	draw_circle(c, r, col)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var ink := GameConfig.COLOR_INK
	var w := maxf(s * 0.035, 1.5)
	# 体(下の丸)と頭(上の丸)
	var body := Vector2(size.x * 0.5, size.y * 0.8)
	var head := Vector2(size.x * 0.5, size.y * 0.45)
	var hr := s * 0.27
	var br := s * 0.2
	_outlined_circle(body, br, SKIN_DARK, w)
	# 角(1本。頭の右上)
	var hb := head + Vector2(hr * 0.35, -hr * 0.85)
	var horn := PackedVector2Array([hb + Vector2(-hr * 0.22, 0), hb + Vector2(hr * 0.12, -hr * 0.62), hb + Vector2(hr * 0.26, hr * 0.05)])
	draw_colored_polygon(horn, HORN)
	var hl := horn.duplicate()
	hl.append(horn[0])
	draw_polyline(hl, ink, w, true)
	_outlined_circle(head, hr, SKIN, w)
	# はね毛(左上に3本)
	for k in 3:
		var a := -PI * 0.75 + k * 0.28
		var p0 := head + Vector2(cos(a), sin(a)) * hr * 0.85
		var p1 := head + Vector2(cos(a - 0.25), sin(a - 0.25)) * hr * 1.35
		draw_line(p0, p1, ink, w * 3.2, true)
		draw_line(p0, p1, HAIR, w * 1.6, true)
	# 眉(への字につり上がって、ひねくれた感じ)
	for side in [-1.0, 1.0]:
		var e := head + Vector2(side * hr * 0.38, -hr * 0.32)
		draw_line(e + Vector2(-side * hr * 0.2, -hr * 0.1), e + Vector2(side * hr * 0.16, hr * 0.02), ink, w * 1.4, true)
	# 目: 半分とじて、横(右)を見る
	for side in [-1.0, 1.0]:
		var e := head + Vector2(side * hr * 0.38, -hr * 0.05)
		draw_circle(e, hr * 0.17, Color.WHITE)
		draw_circle(e + Vector2(hr * 0.07, hr * 0.03), hr * 0.08, ink)
		# まぶた(上半分をふさぐ)
		draw_rect(Rect2(e - Vector2(hr * 0.2, hr * 0.2), Vector2(hr * 0.4, hr * 0.17)), SKIN)
		draw_line(e + Vector2(-hr * 0.19, -hr * 0.03), e + Vector2(hr * 0.19, -hr * 0.03), ink, w, true)
	# 口: への字(話しているときは、少しあける)
	var m := head + Vector2(0, hr * 0.42)
	if talking and fmod(_t, 0.24) < 0.12:
		draw_circle(m, hr * 0.13, ink)
	else:
		draw_polyline(PackedVector2Array([m + Vector2(-hr * 0.22, hr * 0.06), m + Vector2(0, -hr * 0.05), m + Vector2(hr * 0.22, hr * 0.06)]),
				ink, w * 1.2, true)
	# 腕組み: 体の前で、2本の腕を交差させる
	var y := body.y - br * 0.15
	for d in [[-1.0, 0.18], [1.0, -0.18]]:
		var side: float = d[0]
		var a := body + Vector2(side * br * 1.05, -br * 0.35)
		var b := Vector2(body.x - side * br * 0.55, y + br * float(d[1]))
		draw_line(a, b, ink, br * 0.5 + w * 2.0, true)
		draw_line(a, b, SKIN, br * 0.5, true)
		draw_circle(b, br * 0.26 + w, ink)
		draw_circle(b, br * 0.26, SKIN)
