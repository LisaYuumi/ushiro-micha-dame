class_name BubbleLayout
extends RefCounted
## 頭の上の吹き出しの置き場所を決める(プレイ中・投票の証拠・ネタばらしで同じ決め方)。
## 頭の真上(base)から、決まったずらし方(上へ dys、横へ幅の dxks 倍)を全部ためして、
## 「よけるもの(obstacles)との重なりの広さ × overlap_mult + 頭からのずれ × weight」がいちばん小さい場所にする。
## よけるものは、動かないもの(ほかの吹き出し・名札・▼・ボタン・見出し)だけにする。歩いている鬼などは入れない
## (入れると、鬼が動くたびに吹き出しがあちこちに動いてしまう)。
## 呼ぶ側は、出た瞬間に1回だけ決めて、そのあとは頭からのずれをそのまま使う(動かさない)。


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
