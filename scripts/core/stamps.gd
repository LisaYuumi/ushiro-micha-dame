class_name Stamps
extends RefCounted
## スタンプの種類。中身(ルール)だけ。言葉は Texts、色と見た目は view 側で決める。

const DROPPED := "dropped" # 落ちてる!(赤)。「見ろ」の意味
const SAFE := "safe"       # まだへいき!(緑)。「見るな」の意味
const TRUST := "trust"     # 信じて!(紫)。「見ろ」の意味

## 選ぶときに並べる順番
const ALL := [DROPPED, SAFE, TRUST]


## 逆の意味のスタンプ(いたずらっ子の書き換えと、あまのじゃくの両方で使う。ここ1か所で決める)。
## 見るな(まだへいき)→ 見ろ(落ちてる)、見ろ(落ちてる・信じて)→ 見るな(まだへいき)。逆が決められないものはそのまま
static func opposite(kind: String) -> String:
	match kind:
		SAFE:
			return DROPPED
		DROPPED, TRUST:
			return SAFE
	return kind


## あまのじゃくの間に、kind の意味を届けたいとき押すスタンプ(押したものの逆が届く)。
## 「信じて」を届けるスタンプはないので、同じ「見ろ」の意味の「落ちてる」が届くものを返す
static func press_for(kind: String) -> String:
	var want := DROPPED if kind == TRUST else kind
	for k in ALL:
		if opposite(k) == want:
			return k
	return kind


## このスタンプは「後ろを見ろ」という意味か(落ちてる・信じて)。まだへいきは「見るな」
static func says_look(kind: String) -> bool:
	return kind == DROPPED or kind == TRUST
