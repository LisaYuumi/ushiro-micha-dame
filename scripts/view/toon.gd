class_name Toon
extends RefCounted
## A案「放課後ポップ」の塗り: アニメ塗り(2〜3段の陰影)+太い黒の輪郭線。
## 輪郭線は「少し大きくした裏返しのコピーを黒で描く」軽い方法(スマホのブラウザでも重くならない)。
## 色は GameConfig の見た目の設定から取る。

## アニメ塗り: 光の当たり方を3段階にする。リアルな陰影や光沢は使わない
const _TOON_CODE := """
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float shade_mid = 0.82;
uniform float shade_dark = 0.66;

// 停電: 3D の明るさ(1 = ふつう)と、鬼の懐中電灯(鬼の足もとのまわりだけ明るい。半径 0 なら無し)
global uniform float dark_bright;
// 夜の教室: 色を少し青っぽく(彩度を下げて青へ寄せる)割合。0 = 昼
global uniform float night_mix;
global uniform vec3 dark_flash_pos;
global uniform float dark_flash_r;
global uniform float dark_flash_bright;
varying vec3 dark_wpos;

float dark_k() {
	float b = dark_bright;
	if (dark_flash_r > 0.0) {
		float k = smoothstep(dark_flash_r * 0.35, dark_flash_r, distance(dark_wpos.xz, dark_flash_pos.xz));
		b = mix(max(dark_flash_bright, b), b, k);
	}
	return b;
}

void vertex() {
	dark_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = albedo.rgb;
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))) * vec3(0.62, 0.74, 1.3), night_mix);
	// 停電のときは、前の暗い幕と同じ紺色にうっすら寄せる
	EMISSION = vec3(0.0015, 0.0024, 0.007) * (1.0 - dark_bright);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = ndl > 0.25 ? 1.0 : (ndl > -0.25 ? shade_mid : shade_dark);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, vec3(band) * dark_k());
}
"""

## 輪郭線: 形の中心から外へ少しふくらませて、裏側だけを黒で描く
## (箱の角でも線が切れないように、法線ではなく中心からの向きでふくらませる)
const _OUTLINE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.118, 0.106, 0.094, 1.0);
uniform float width = 0.03;
// 停電のときは線も暗くする
global uniform float dark_bright;

void vertex() {
	vec3 dir = length(VERTEX) > 0.0001 ? normalize(VERTEX) : NORMAL;
	VERTEX += normalize(mix(NORMAL, dir, 0.5)) * width;
}

void fragment() {
	ALBEDO = mix(vec3(0.0015, 0.0024, 0.007), ink.rgb, dark_bright);
}
"""

## まとめた背景用の塗り: 頂点の明るさ(COLOR)をかける(床に近いほど暗く・部品ごとの色むら)
const _TOON_BATCHED_CODE := """
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float shade_mid = 0.82;
uniform float shade_dark = 0.66;

// 停電: 3D の明るさ(1 = ふつう)と、鬼の懐中電灯(鬼の足もとのまわりだけ明るい。半径 0 なら無し)
global uniform float dark_bright;
// 夜の教室: 色を少し青っぽく(彩度を下げて青へ寄せる)割合。0 = 昼
global uniform float night_mix;
// 回想(ネタばらし)のときの、背景だけセピア色(キャラはふつうの塗りなので、色のまま)
global uniform float bg_sepia;
global uniform vec3 dark_flash_pos;
global uniform float dark_flash_r;
global uniform float dark_flash_bright;
varying vec3 dark_wpos;

float dark_k() {
	float b = dark_bright;
	if (dark_flash_r > 0.0) {
		float k = smoothstep(dark_flash_r * 0.35, dark_flash_r, distance(dark_wpos.xz, dark_flash_pos.xz));
		b = mix(max(dark_flash_bright, b), b, k);
	}
	return b;
}

void vertex() {
	dark_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 頂点の色: RGB が箱の色(Godot が明るさの決まりに直して渡す)、A が明るさ(床に近いほど暗い・部品ごとの色むら)
	ALBEDO = albedo.rgb * COLOR.rgb * (COLOR.a * 1.1);
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))) * vec3(0.62, 0.74, 1.3), night_mix);
	float sep_g = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(ALBEDO, vec3(sep_g * 1.08 + 0.06, sep_g * 0.96 + 0.03, sep_g * 0.76), bg_sepia * 0.85);
	EMISSION = vec3(0.0015, 0.0024, 0.007) * (1.0 - dark_bright);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = ndl > 0.25 ? 1.0 : (ndl > -0.25 ? shade_mid : shade_dark);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, vec3(band) * dark_k());
}
"""

## まとめた背景用の輪郭線: 箱ごとの中心(CUSTOM0)からふくらませる
const _OUTLINE_BATCHED_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.118, 0.106, 0.094, 1.0);
uniform float width = 0.03;

global uniform float dark_bright;

void vertex() {
	vec3 d = VERTEX - CUSTOM0.xyz;
	vec3 dir = length(d) > 0.0001 ? normalize(d) : NORMAL;
	VERTEX += normalize(mix(NORMAL, dir, 0.5)) * width;
}

void fragment() {
	ALBEDO = mix(vec3(0.0015, 0.0024, 0.007), ink.rgb, dark_bright);
}
"""

static var _toon_shader: Shader
static var _outline_shader: Shader
static var _outline_batched_shader: Shader
static var _toon_batched_shader: Shader
## 同じ色・同じ太さの材質は使い回す(色ごとに1つ)
static var _cache := {}


## アニメ塗りの材質。outline > 0 なら、その太さ(メートル)の黒い輪郭線もつける
## 透けて見せる塗り(先生の見回り: 向こうの席が隠れないように)。網目のように点を抜く(不透明のまま軽い)。
## ふつうの塗りに入れると、全部のキャラに余計な計算がかかるので、使うときだけ別の材料にする
const _SEE_CUT := """
uniform float see_through = 0.0;
bool see_through_cut(vec2 fc) {
	ivec2 p = ivec2(fc) % 4;
	int i = p.x + p.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0 < see_through;
}
"""
static var _see_toon: Shader
static var _see_outline: Shader
static var _see_cache := {}


static func _see_code(code: String) -> String:
	var c := code.replace("void fragment() {", _SEE_CUT + "\nvoid fragment() {\n\tif (see_through_cut(FRAGCOORD.xy)) { discard; }")
	return c


## ふつうの塗り(material の結果)を、透けて見せる塗りにしたもの(t = 0〜1。0.05 きざみで使い回す)
static func see_through_material(base: Material, t: float) -> Material:
	if not (base is ShaderMaterial):
		return base
	var key := "%d|%.2f" % [base.get_instance_id(), snappedf(t, 0.05)]
	if _see_cache.has(key):
		return _see_cache[key]
	if _see_toon == null:
		_see_toon = Shader.new()
		_see_toon.code = _see_code(_TOON_CODE)
		_see_outline = Shader.new()
		_see_outline.code = _see_code(_OUTLINE_CODE)
	var b := base as ShaderMaterial
	if b.shader != _toon_shader:
		return base
	var m := ShaderMaterial.new()
	m.shader = _see_toon
	for p in ["albedo", "shade_mid", "shade_dark"]:
		var v: Variant = b.get_shader_parameter(p)
		if v != null:
			m.set_shader_parameter(p, v)
	m.set_shader_parameter("see_through", t)
	if b.next_pass is ShaderMaterial:
		var lb := b.next_pass as ShaderMaterial
		var l := ShaderMaterial.new()
		l.shader = _see_outline
		l.set_shader_parameter("ink", lb.get_shader_parameter("ink"))
		l.set_shader_parameter("width", lb.get_shader_parameter("width"))
		l.set_shader_parameter("see_through", t)
		m.next_pass = l
	_see_cache[key] = m
	return m


static func material(color: Color, outline: float = GameConfig.OUTLINE_WIDTH) -> Material:
	var key := "%s|%.3f" % [color.to_html(), outline]
	if _cache.has(key):
		return _cache[key]
	if _toon_shader == null:
		ensure_globals()
		_toon_shader = Shader.new()
		_toon_shader.code = _TOON_CODE
		_outline_shader = Shader.new()
		_outline_shader.code = _OUTLINE_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _toon_shader
	mat.set_shader_parameter("albedo", color)
	if outline > 0.0:
		var line := ShaderMaterial.new()
		line.shader = _outline_shader
		line.set_shader_parameter("ink", GameConfig.COLOR_INK)
		line.set_shader_parameter("width", outline)
		mat.next_pass = line
	_cache[key] = mat
	return mat


## まとめた背景(StaticBatch)用の材質。塗りは同じ、輪郭線は箱ごとの中心からふくらませる
static func material_batched(color: Color, outline: float) -> Material:
	var key := "B|%s|%.3f" % [color.to_html(), outline]
	if _cache.has(key):
		return _cache[key]
	if _toon_batched_shader == null:
		ensure_globals()
		_toon_batched_shader = Shader.new()
		_toon_batched_shader.code = _TOON_BATCHED_CODE
	var base := ShaderMaterial.new()
	base.shader = _toon_batched_shader
	base.set_shader_parameter("albedo", color)
	if outline > 0.0:
		if _outline_batched_shader == null:
			ensure_globals()
			_outline_batched_shader = Shader.new()
			_outline_batched_shader.code = _OUTLINE_BATCHED_CODE
		var line := ShaderMaterial.new()
		line.shader = _outline_batched_shader
		line.set_shader_parameter("ink", GameConfig.COLOR_INK)
		line.set_shader_parameter("width", outline)
		base.next_pass = line
	_cache[key] = base
	return base


## メッシュに材質をつけた MeshInstance3D を作る(影は落とさない: アニメ塗りなので)
static func mesh(m: Mesh, color: Color, outline: float = GameConfig.OUTLINE_WIDTH) -> MeshInstance3D:
	lighten(m)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material(color, outline)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 丸い形(球・カプセル・円柱・ドーナツ)の細かさを、見た目が変わらない程度に下げる(スマホで軽くするため)。
## Godot の初期の細かさ(球は 64×32 で約4000個の三角形)のときだけ下げる。自分で細かさを決めた形はそのまま。
## 輪郭線で同じ形をもう1回描くので、三角形の数はそのまま2倍効いてくる
static func lighten(m: Mesh) -> void:
	if m is SphereMesh:
		var sp := m as SphereMesh
		if sp.radial_segments == 64 and sp.rings == 32:
			var n := clampi(int(sp.radius * 110.0), 10, 24)
			sp.radial_segments = n
			sp.rings = maxi(n / 2, 5)
	elif m is CapsuleMesh:
		var cp := m as CapsuleMesh
		if cp.radial_segments == 64 and cp.rings == 8:
			cp.radial_segments = clampi(int(cp.radius * 110.0), 10, 20)
			cp.rings = 4
	elif m is CylinderMesh:
		var cy := m as CylinderMesh
		if cy.radial_segments == 64:
			cy.radial_segments = clampi(int(maxf(cy.top_radius, cy.bottom_radius) * 110.0), 10, 28)
			if cy.rings == 4:
				cy.rings = 0
	elif m is TorusMesh:
		var tm := m as TorusMesh
		if tm.rings == 64 and tm.ring_segments == 32:
			tm.rings = 24
			tm.ring_segments = 8


## 停電のための、全部の塗りが読む値(シェーダーのグローバル)。塗りの材質を作る前に用意する
static var _globals_ready := false


static func ensure_globals() -> void:
	# (一覧を読む関数はエディタの外では使えないので、1回だけ足したかを自分で覚えておく)
	if not _globals_ready:
		_globals_ready = true
		RenderingServer.global_shader_parameter_add("dark_bright", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0)
		RenderingServer.global_shader_parameter_add("dark_flash_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
		RenderingServer.global_shader_parameter_add("dark_flash_r", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
		RenderingServer.global_shader_parameter_add("dark_flash_bright", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.6)
		RenderingServer.global_shader_parameter_add("night_mix", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
		RenderingServer.global_shader_parameter_add("bg_sepia", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)


## 回想(ネタばらし)の、背景だけのセピア色(0 = ふつう、1 = セピア)。キャラ・落とし物・吹き出しは色のまま
static func set_bg_sepia(v: float) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("bg_sepia", clampf(v, 0.0, 1.0))


## 夜の教室の青っぽさ(0 = 昼。部屋を作り直すときや昼の舞台では 0 に戻す)
static func set_night(mix: float) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set("night_mix", clampf(mix, 0.0, 1.0))


## 停電の暗さを決める(bright: 1 = ふつう。flash_r > 0 なら、flash_pos のまわり flash_r メートルが明るい)
static func set_darkness(bright: float, flash_pos: Vector3 = Vector3.ZERO, flash_r: float = 0.0, flash_bright: float = 0.6) -> void:
	ensure_globals()
	# 塗りの明るさは「リニア」の色でかかる(画面ではガンマで明るく見える)ので、見た目の明るさにそろえる
	bright = pow(clampf(bright, 0.0, 1.0), 2.2)
	flash_bright = pow(clampf(flash_bright, 0.0, 1.0), 2.2)
	RenderingServer.global_shader_parameter_set("dark_bright", bright)
	RenderingServer.global_shader_parameter_set("dark_flash_pos", flash_pos)
	RenderingServer.global_shader_parameter_set("dark_flash_r", flash_r)
	RenderingServer.global_shader_parameter_set("dark_flash_bright", flash_bright)
