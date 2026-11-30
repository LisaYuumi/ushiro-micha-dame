class_name StageIcon
extends Control
## 舞台の小さな絵(準備画面・待合室): 教室 = 黒板と机/夜の教室 = 夜空と月/海辺 = 海と太陽。2D で描くだけ

var stage := "classroom":
	set(v):
		stage = v
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(110, 74)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var ink := GameConfig.COLOR_INK
	match stage:
		"random":
			# おまかせ: サイコロ
			draw_rect(r, Color("FFE27A"))
			var side := minf(r.size.x, r.size.y) * 0.72
			var die := Rect2((r.size - Vector2(side, side)) * 0.5, Vector2(side, side))
			draw_rect(die.grow(2.0), ink)
			draw_rect(die, Color.WHITE)
			for p in [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.5, 0.5), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]:
				draw_circle(die.position + die.size * p, side * 0.08, ink)
		"beach":
			draw_rect(r, Color("8FD3F4"))
			draw_rect(Rect2(0, r.size.y * 0.45, r.size.x, r.size.y * 0.25), Color("2E8BC0"))
			draw_rect(Rect2(0, r.size.y * 0.7, r.size.x, r.size.y * 0.3), Color("F4D58D"))
			draw_circle(Vector2(r.size.x * 0.78, r.size.y * 0.24), r.size.y * 0.13, Color("FFC93C"))
			for i in 3:
				var x := r.size.x * (0.15 + 0.25 * float(i))
				draw_arc(Vector2(x, r.size.y * 0.55), 6.0, PI * 1.1, PI * 1.9, 6, Color.WHITE, 2.0)
		"night":
			draw_rect(r, Color("1E2A55"))
			draw_rect(Rect2(0, r.size.y * 0.72, r.size.x, r.size.y * 0.28), Color("3B3350"))
			var m := Vector2(r.size.x * 0.7, r.size.y * 0.32)
			draw_circle(m, r.size.y * 0.17, Color("FFE58A"))
			draw_circle(m + Vector2(r.size.y * 0.08, -r.size.y * 0.05), r.size.y * 0.15, Color("1E2A55"))
			for p in [Vector2(0.15, 0.2), Vector2(0.32, 0.42), Vector2(0.48, 0.15), Vector2(0.2, 0.55)]:
				draw_circle(Vector2(r.size.x * p.x, r.size.y * p.y), 1.8, Color.WHITE)
		_:
			draw_rect(r, Color("F2E6CF"))
			var board := Rect2(r.size.x * 0.12, r.size.y * 0.12, r.size.x * 0.76, r.size.y * 0.46)
			draw_rect(board.grow(3.0), Color("9A6A3A"))
			draw_rect(board, Color("2F6B4F"))
			draw_line(board.position + Vector2(8, board.size.y * 0.5), board.position + Vector2(board.size.x * 0.6, board.size.y * 0.35), Color.WHITE, 2.0)
			draw_rect(Rect2(0, r.size.y * 0.72, r.size.x, r.size.y * 0.28), Color("E7B866"))
	draw_rect(r, ink, false, 3.0)
