class_name BubbleLayout
extends RefCounted
## スタンプ(吹き出し)の置き場所を決める決め方(stack_above。カメラが動く画面では attach_above)。
## プレイ中・投票の画面・投票前の振り返り・いたずらっ子のネタばらし・表彰台の順位の札の全部が、これを使う。
## 【変えてはいけないルール】(docs/AI_BRIEF.md「変えてはいけないルール」)
##  - スタンプは、必ず受け取った人の頭のすぐ上(横のまん中は頭の真上)
##  - 見出し・ボタン・ほかの人・鬼をよけるために、横にずらさない(横に動くのは、画面のはしで切れるときだけ)
##  - 重なりそうなときは、上に積む(縦にだけずらす。STAMP_MAX_LIFT まで)
##  - 鬼はスタンプを持たない(呼ぶ側が、鬼の分を入れない)
## 吹き出し以外(名札・「ニセモノ!」などの一言)の置き場所は place_near で決めてよい(スタンプには使わない)。


## スタンプのかたまりを、受け取った人の頭の上に並べる。
## stacks: [{"id": int, "head": Vector2(頭の点・画面の位置), "size": Vector2(かたまり全体の大きさ)}]
## area: 画面の中で置いてよい範囲(はしで切れないように、横だけ寄せる。上のはしからははみ出さない)
## lift_obstacles: 重なったら上へ持ち上げる相手(▼など。横にはよけない)
## locked: id -> 持ち上げた高さ(px)。前に決めた高さをそのまま使う(動かさないため)。先に置く
## max_lift: 持ち上げの上限(px。< 0 なら STAMP_MAX_LIFT。表彰台の順位の札は大きくする)
## no_overlap: true なら、上のはしまで積んでも重なるとき、重なった相手のすぐ下に置く(札が読めなくならないように。
##   スタンプには使わない。表彰台の札だけ)
## 戻り値: id -> Rect2(かたまりの場所)。下のふちが頭の点のすぐ上、横のまん中が頭の真上
static func stack_above(stacks: Array, area: Rect2, lift_obstacles: Array[Rect2] = [], locked: Dictionary = {},
		max_lift: float = -1.0, no_overlap: bool = false) -> Dictionary:
	var lift_max := GameConfig.STAMP_MAX_LIFT if max_lift < 0.0 else max_lift
	var out := {}
	var placed: Array[Rect2] = lift_obstacles.duplicate()
	var list := stacks.duplicate()
	# 前に決めたものが先、そのあとは画面の下の人(手前の人)から
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var la := locked.has(a["id"])
		var lb := locked.has(b["id"])
		if la != lb:
			return la
		var ya: float = (a["head"] as Vector2).y
		var yb: float = (b["head"] as Vector2).y
		if not is_equal_approx(ya, yb):
			return ya > yb
		return int(a["id"]) < int(b["id"]))
	for e in list:
		var r := base_rect(e["head"], e["size"], area)
		if locked.has(e["id"]):
			r.position.y -= float(locked[e["id"]])
		else:
			var lifted := 0.0
			for k in 24:
				var hit := _first_hit(r, placed)
				if not hit.has_area():
					break
				var dy := r.end.y - (hit.position.y - 2.0)
				if lifted + dy > lift_max:
					break
				r.position.y -= dy
				lifted += dy
		r.position.y = maxf(r.position.y, area.position.y)
		if no_overlap:
			for k in 24:
				var hit2 := _first_hit(r, placed)
				if not hit2.has_area():
					break
				r.position.y = hit2.end.y + 2.0
		out[e["id"]] = r
		placed.append(r)
	return out


## カメラが動く画面(鬼の画面・追いかけっこなど)のスタンプ: 頭にくっついて動くだけ。
## 頭の点からのずれは決まった値(STAMP_HEAD_GAP)で、カメラが動いても変えない。重なっても、ずらしたり並べ直したりしない。
## 上の帯には押しこめない(帯の中に入った分は呼ぶ側が薄くする)。画面の左右のはしで切れるときだけ、横に寄せる(area の中へ。
## 変えてはいけないルールのとおり、横に動くのは、はしで切れるときだけ)。
## stack_above で毎フレーム積み直すと、カメラが動く間ずっと持ち上がったり下がったりしてガタガタ動いて見えた
static func attach_above(head: Vector2, size: Vector2, area: Rect2 = Rect2()) -> Rect2:
	var r := Rect2(Vector2(head.x - size.x * 0.5, head.y - GameConfig.STAMP_HEAD_GAP - size.y), size)
	if area.size.x > 0.0:
		r.position.x = clampf(r.position.x, area.position.x, maxf(area.position.x, area.end.x - size.x))
	return r


## 持ち上げる前の場所: 頭の真上(横は画面のはしで切れないときだけ寄せる)
static func base_rect(head: Vector2, size: Vector2, area: Rect2) -> Rect2:
	var r := Rect2(Vector2(head.x - size.x * 0.5, head.y - GameConfig.STAMP_HEAD_GAP - size.y), size)
	r.position.x = clampf(r.position.x, area.position.x, maxf(area.position.x, area.end.x - size.x))
	return r


## かたまりの中の1枚ずつ: 下から積む(sizes は下から順)。横のまん中はかたまりのまん中(= 頭の真上)
static func stack_items(block: Rect2, sizes: Array, spacing: float = 2.0) -> Array:
	var out := []
	var y := block.end.y
	for sz in sizes:
		var s: Vector2 = sz
		y -= s.y
		out.append(Vector2(block.get_center().x - s.x * 0.5, y))
		y -= spacing
	return out


## ルールを守れているか(テスト用): 横のまん中が頭の真上(はしで寄せたときは、はしにくっついている)で、
## 下のふちが頭の点より上・持ち上げは STAMP_MAX_LIFT まで
static func is_above_head(r: Rect2, head: Vector2, area: Rect2, tol: float = 3.0) -> bool:
	var want_x := clampf(head.x - r.size.x * 0.5, area.position.x, maxf(area.position.x, area.end.x - r.size.x))
	if absf(r.position.x - want_x) > tol:
		return false
	# (上のはしで止められたとき: 持ち上げは決まった高さまで。頭が上のはしの近くなら、頭にかかってもよい(かたまりの高さまで))
	if r.position.y <= area.position.y + 0.5:
		return head.y - r.end.y <= GameConfig.STAMP_HEAD_GAP + GameConfig.STAMP_MAX_LIFT + tol and r.end.y - head.y <= r.size.y + tol
	if r.end.y > head.y + tol:
		return false
	return head.y - r.end.y <= GameConfig.STAMP_HEAD_GAP + GameConfig.STAMP_MAX_LIFT + tol


static func _first_hit(r: Rect2, list: Array[Rect2]) -> Rect2:
	var best := Rect2()
	for q in list:
		if q.grow(1.0).intersects(r):
			# (いちばん上のものではなく、いちばん下のもの(すぐぶつかるもの)から順に)
			if not best.has_area() or q.end.y > best.end.y:
				best = q
	return best


## area: 置いてよい範囲(画面のはしで切れない・上の見出しにかからないように)
static func place_near(base: Rect2, area: Rect2, obstacles: Array[Rect2], dys: Array, dxks: Array,
		weight: float, overlap_mult: float = 1.0, ky: float = 1.0) -> Rect2:
	var sz := base.size
	var best := clamp_into(base, area)
	var best_cost := INF
	for dy in dys:
		for dxk in dxks:
			var r := base
			r.position += Vector2(float(dxk) * sz.x, float(dy))
			r = clamp_into(r, area)
			var cost := overlap(r, obstacles) * overlap_mult
			cost += (absf(r.position.x - base.position.x) + absf(r.position.y - base.position.y) * ky) * weight
			if cost < best_cost:
				best_cost = cost
				best = r
	return best


## 範囲の中に入れる(はみ出すときは、はしに寄せる)
static func clamp_into(r: Rect2, area: Rect2) -> Rect2:
	r.position.x = clampf(r.position.x, area.position.x, maxf(area.position.x, area.end.x - r.size.x))
	r.position.y = clampf(r.position.y, area.position.y, maxf(area.position.y, area.end.y - r.size.y))
	return r


## 重なりの広さの合計(少しすき間をあけて調べる)
static func overlap(r: Rect2, list: Array[Rect2]) -> float:
	var sum := 0.0
	for q in list:
		var inter := q.grow(2.0).intersection(r)
		if inter.has_area():
			sum += inter.get_area()
	return sum
