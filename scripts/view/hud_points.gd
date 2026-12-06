class_name HudPoints
extends RefCounted
## 点数の文字: 「+1」。最終ラウンド(倍率が 2 以上)は「+2(2倍!)」


static func text(points: int, mult: int = 1) -> String:
	var t := "%+d" % points
	if mult > 1:
		t += TranslationServer.translate("(%d倍!)") % mult
	return t
