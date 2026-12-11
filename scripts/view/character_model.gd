class_name CharacterModel
extends Node3D
## 人型のキャラクター(A案「放課後ポップ」)。正面は -Z。
## - 骨組みと動き: Quaternius「Universal Animation Library」(CC0。docs/CREDITS.md)
##   付属の人形は使わず、骨に「丸い頭・カプセルの胴・短い手足(指なし)」をくっつけて見せる
## - 顔: 点の目と線の口。表情(set_expression)とお手つきの崩れ(set_fluster)
## - 動き: 座る/歩く/走る/立っている(set_pose)。振り向きは頭→上半身の順に少し遅れて回る(set_look)
## 状態(GameState)は持たない。WorldView が毎フレーム表情と姿勢を決めて渡す。

const NORMAL := "normal"       # ふだん: 点の目・まっすぐな口
const SURPRISED := "surprised" # 振り向いた/スタンプが届いた: 丸い大きな目・「o」の口
const OOPS := "oops"           # お手つき: 汗・「へ」の口
const PANIC := "panic"         # 追いかける/逃げる: 細い目・汗・「o」の口・前のめり
const WIN := "win"             # 勝ち: にっこり(「^」の目・U の口)
const LOSE := "lose"           # 負け: しょんぼり(下がった目・への字の口・うなだれる)
const SMIRK := "smirk"         # ニヤニヤ(見逃しで振り向かれた鬼): 細めた目・片方が上がった笑い口・つり眉
const AWKWARD := "awkward"     # 気まずい: 困り眉・汗・目をそらす・ゆがんだ口
const SHOCK := "shock"         # ガーン!(見逃して振り向いた人): 白目に小さな黒目・あごが外れたように縦に開いた口・おでこの青い縦線・汗

## お手つきでだんだん崩れる顔(set_fluster)
## 0: ふだん / 1: 困り眉・汗 / 2: 汗2つ・目がちぐはぐ・への字口・ふるえる / 3: 放心(×の目・ぽかん口・ふらふら)
const FLUSTER_MAX := 3

## 顔の部品は、頭の球の中心を原点にした「顔」ノードの上に置く
const HEAD_Y := 0.0
const FACE_Z := -0.222

## 骨組みと動きの素材
const RIG_SCENE := preload("res://assets/characters/ual/AnimationLibrary_Godot_Standard.gltf")
## 素材の人形(身長 約1.75m)の大きさの倍率(転ぶときの物理演算のため 1.0 のまま)
const BODY_SCALE := 1.0
## 座っているとき、腰が椅子の上に来るように体全体を前へずらす量(メートル。体の向きで前)
const SEAT_SHIFT := 0.33
## 体育座り(床に座る): 座る動きから、ももを上げてひざを立て、すねを手前にたたみ、腕でひざをかかえる。
## 腰は床まで下げ、体は少しだけ後ろへ傾ける。角度は度(+ で前へ曲げる/- で前へ上げる)
const FLOOR_LEAN := 0.12
const FLOOR_BEND := {
	"DEF-thigh.L": -55.0, "DEF-thigh.R": -55.0,
	"DEF-shin.L": 85.0, "DEF-shin.R": 85.0,
	"DEF-spine.001": 14.0,
	"DEF-upper_arm.L": -35.0, "DEF-upper_arm.R": -35.0,
}
## ひざから崩れ落ちる(お手つきの「ガーン!」): 立った姿から、ひざを折ってすねを後ろにたたみ、背中を丸めて
## 頭をたれ、腕を前に落とす(床に手をつく感じ)。角度は度(+ で前へ曲げる/- で前へ上げる)
const KNEEL_BEND := {
	"DEF-thigh.L": -8.0, "DEF-thigh.R": -8.0,
	"DEF-shin.L": 95.0, "DEF-shin.R": 95.0,
	"DEF-spine.001": 22.0, "DEF-spine.003": 18.0,
	"DEF-neck": 18.0, "DEF-head": 15.0,
	"DEF-upper_arm.L": -30.0, "DEF-upper_arm.R": -30.0,
}
## 崩れ落ちたときに、腰が下がる高さ(すねの長さくらい。ひざが床につく)
const KNEEL_DROP := 0.4
## いすに座ったときの腰の高さ/体育座りの腰の高さ(メートル)
const SIT_HIP_HEIGHT := 0.5
const FLOOR_HIP_HEIGHT := 0.14
## 転ぶ: 物理演算でぐにゃっと倒れる時間と、起き上がる(動きに戻る)時間(秒)。合わせて GameConfig.SLIP_TIME くらい
const RAGDOLL_FALL_TIME := 0.7
const RAGDOLL_RISE_TIME := 0.35
## 物理演算で動かす骨 [骨, 次の関節(長さを測る), 太さ]。次の関節が "" なら球
const RAGDOLL_BONES := [
	["DEF-hips", "DEF-spine.001", 0.17],
	["DEF-spine.001", "DEF-neck", 0.18],
	["DEF-head", "", 0.21],
	["DEF-upper_arm.L", "DEF-forearm.L", 0.065],
	["DEF-forearm.L", "DEF-hand.L", 0.06],
	["DEF-upper_arm.R", "DEF-forearm.R", 0.065],
	["DEF-forearm.R", "DEF-hand.R", 0.06],
	["DEF-thigh.L", "DEF-shin.L", 0.085],
	["DEF-shin.L", "DEF-foot.L", 0.075],
	["DEF-thigh.R", "DEF-shin.R", 0.085],
	["DEF-shin.R", "DEF-foot.R", 0.075],
]
## 転ぶ体がぶつかる層(床)と、体の層(体どうしはぶつからない)
const FLOOR_LAYER := 1
const RAGDOLL_LAYER := 2


## 頭の球の大きさと、首の骨からの高さ(素材の大きさで。BODY_SCALE がかかる)
const HEAD_RADIUS := 0.22
const HEAD_LIFT := 0.16
## 振り向くとき、骨ごとにひねる角度(度)。合わせて約180度。頭が先、上半身があと
const LOOK_TWIST := {"DEF-spine.002": 30.0, "DEF-spine.003": 35.0, "DEF-neck": 50.0, "DEF-head": 65.0}
const LOOK_HEAD_TIME := 0.12
const LOOK_BODY_TIME := 0.32

## 姿勢ごとの動き(素材の動きの名前)
const ANIM_SIT := "Sitting_Idle_Loop"
const ANIM_SIT_DOWN := "Sitting_Enter"
const ANIM_STAND_UP := "Sitting_Exit"
const ANIM_RUN := "Sprint_Loop"
const ANIM_WALK := "Walk_Loop"
const ANIM_IDLE := "Idle_Loop"

var _pivot: Node3D
var _rig: Node3D
var _skel: Skeleton3D
## 転ぶときの物理演算
var _sim: PhysicalBoneSimulator3D
var _pbones: Array[PhysicalBone3D] = []
## 骨の番号 -> その骨の物理演算の体
var _pb_by_bone := {}
var _ragdoll_t := -1.0
## 倒れたまま起き上がらない(撮影モード用)
var _ragdoll_hold := false
## 物理演算の形をどれだけ見た目に使うか(1 = 倒れている、0 = ふつうの動き)
var _ragdoll_w := 0.0
## 体の部品をくっつけた骨 [{"node": 骨についていく Node3D, "bone": 骨の番号}]
var _attachments: Array = []
var _anim: AnimationPlayer
var _face: Node3D
var _pose := ""
var _seat_shift := 0.0
## 体育座りの度合い(0 = いす、1 = 床)
var _floor_w := 0.0
## ひざから崩れ落ちている度合い(0〜1)と、曲げる骨(骨の番号 -> 角度)
var _kneel := false
var _kneel_w := 0.0
var _kneel_bones := {}
## 体育座りで曲げる骨(骨の番号 -> 角度・ラジアン)
var _bend_bones := {}
var _look_target := 0.0
## きょろきょろ(ロビーのうしろの教室など): 頭だけ左右に向ける角度(ラジアン。+ で左)。なめらかに近づく
var glance := 0.0
var _glance_now := 0.0
var _look_head := 0.0
var _look_body := 0.0
## ひねる骨の番号 -> 角度(ラジアン)
var _twist_bones := {}
## 動きの名前(小文字、「_loop」なしも)-> 読みこんだあとの本当の名前
var _anim_names := {}
## 頭の上の名札(札と文字)
var _name_label: Label3D
var _name_tag: Node3D
## 目・口・眉の色(体の色が暗いときは白)
var _face_color: Color = GameConfig.COLOR_INK
var _body_color := Color.WHITE
var _eyes: Array[MeshInstance3D] = []
var _happy_eyes: Array[Node3D] = []
var _mouth_flat: MeshInstance3D
var _mouth_o: MeshInstance3D
var _mouth_smile: Node3D
var _mouth_frown: Node3D
var _sweat: MeshInstance3D
var _sweat2: MeshInstance3D
var _brows: Array[MeshInstance3D] = []
var _x_eyes: Array[Node3D] = []
## ガーン!の顔の部品(白目と黒目・縦に長い口・おでこの縦線)と、口がガクッと開いていく時間
var _shock_root: Node3D
var _shock_mouth: MeshInstance3D
var _shock_t := 0.0
var _expression := ""
var _fluster := -1
var _hop := 0.0
var _lean := 0.0
var _slump := 0.0
var _time := 0.0
var _slip := 0.0
## 転んでいる(前にばったり倒れている)度合い 0〜1。物理演算は使わず、決まった動きで倒れて起き上がる
## (画面のコマが遅くても速くても同じように動く。前は物理演算で、コマが遅いと体が飛んだりした)
var _down := false
var _down_hold := false
var _down_timer := 0.0
var _down_w := 0.0
## 倒れる向き: false = 前へばったり(転ぶ)/true = 後ろへズッコケ(お手つき)
var _down_back := false
## まばたき: 次のまばたきまでの時間と、目を閉じている残り時間
var _blink_wait := randf_range(1.5, 4.0)
var _blink_left := 0.0
## 鬼だけがかぶる、学校の黄色い帽子
var _hat: Node3D
## 海辺の鬼がかぶる麦わら帽子(ふだんは作らない。はじめてかぶるときに作る)
var _straw_hat: Node3D
## 小物(帽子・メガネ・リボン・豚の鼻)を置く場所と、小物の帽子(鬼の帽子をかぶる間は隠す)
var _acc_root: Node3D
var _acc_hat: Node3D
var _oni_hat_on := false
## 体の表示レイヤー(あとから作る部品にも同じレイヤーをつける)
var _layer_bits := 1
const COLOR_HAT := Color("FFD43B")
const COLOR_HAT_BAND := Color("F2B705")


func build(color: Color, display_name: String, font: Font) -> void:
	# 黒っぽい体では、目と口を白にする(黒い顔の部品が見えなくなるので)
	_face_color = GameConfig.COLOR_PAPER if color.get_luminance() < 0.25 else GameConfig.COLOR_INK
	_body_color = color
	_pivot = Node3D.new()
	add_child(_pivot)
	_build_rig()
	_build_body(color)

	_face = Node3D.new()
	_attach("DEF-head", _face, _head_transform())
	_build_hat()
	_acc_root = Node3D.new()
	_attach("DEF-head", _acc_root, _head_transform())

	# 点の目
	for x in [-0.08, 0.08]:
		var eye_mesh := SphereMesh.new()
		eye_mesh.radius = 0.03
		eye_mesh.height = 0.06
		var eye := _mesh(eye_mesh, _face_color)
		eye.position = Vector3(x, HEAD_Y + 0.04, FACE_Z + 0.005)
		_face.add_child(eye)
		_eyes.append(eye)
		# にっこりの「^」の目
		var happy := _bent_line(Vector3(x, HEAD_Y + 0.045, FACE_Z), 0.05, 0.4)
		_face.add_child(happy)
		_happy_eyes.append(happy)

	# 口のいろいろ
	_mouth_flat = _box(Vector3(0.1, 0.016, 0.01), Vector3(0, HEAD_Y - 0.08, FACE_Z))
	_face.add_child(_mouth_flat)
	var o_mesh := SphereMesh.new()
	o_mesh.radius = 0.035
	o_mesh.height = 0.07
	_mouth_o = _mesh(o_mesh, Color(0.25, 0.05, 0.05))
	_mouth_o.position = Vector3(0, HEAD_Y - 0.09, FACE_Z + 0.01)
	_face.add_child(_mouth_o)
	_mouth_smile = _bent_line(Vector3(0, HEAD_Y - 0.09, FACE_Z), 0.06, -0.5)
	_face.add_child(_mouth_smile)
	_mouth_frown = _bent_line(Vector3(0, HEAD_Y - 0.1, FACE_Z), 0.06, 0.5)
	_face.add_child(_mouth_frown)

	# 汗(水色のしずく)
	var sweat_mesh := SphereMesh.new()
	sweat_mesh.radius = 0.04
	sweat_mesh.height = 0.11
	_sweat = _mesh(sweat_mesh, Color(0.45, 0.75, 1.0))
	_sweat.position = Vector3(0.2, HEAD_Y + 0.1, -0.08)
	_face.add_child(_sweat)
	_sweat2 = _mesh(sweat_mesh, Color(0.45, 0.75, 1.0))
	_sweat2.position = Vector3(-0.21, HEAD_Y + 0.02, -0.1)
	_face.add_child(_sweat2)

	# 困り眉(ハの字)と、放心の「×」の目
	for x in [-0.08, 0.08]:
		var brow := _box(Vector3(0.075, 0.015, 0.01), Vector3(x, HEAD_Y + 0.115, FACE_Z + 0.01))
		brow.rotation.z = 0.4 if x < 0.0 else -0.4
		_face.add_child(brow)
		_brows.append(brow)
		var xe := Node3D.new()
		xe.position = Vector3(x, HEAD_Y + 0.04, FACE_Z)
		for r in [0.785, -0.785]:
			var bar := _box(Vector3(0.07, 0.014, 0.01), Vector3.ZERO)
			bar.rotation.z = r
			xe.add_child(bar)
		_face.add_child(xe)
		_x_eyes.append(xe)

	_build_shock_face()
	_build_name_tag(display_name, font)
	# (物理演算で倒れる仕組みは使わない: コマが遅いと体が飛ぶので。転ぶ動きは animate で決まった動きにする)

	set_expression(NORMAL)
	set_pose("sit")


## 頭の上の名札の位置の目印(名札そのものは HeadOverlay が 2D で出す)。頭といっしょに動く
func _build_name_tag(_display_name: String, _font: Font) -> void:
	var tag := Node3D.new()
	var at := _head_transform()
	at.origin += Vector3(0, HEAD_RADIUS + 0.22, 0)
	at.basis = Basis.IDENTITY
	_attach("DEF-head", tag, at)
	_name_tag = tag


## 骨の今の位置と向き(世界の座標)。手に持つ・背負う物の位置に使う
func bone_world(bone: String) -> Transform3D:
	var i := _skel.find_bone(bone) if _skel else -1
	for a in _attachments:
		if a["bone"] == i:
			return (a["node"] as Node3D).global_transform
	# 部品がついていない骨(背骨の上など)は、骨組みから直接位置を求める
	if i >= 0:
		return _skel.global_transform * _skel.get_bone_global_pose(i)
	return global_transform


## 名札を出す位置(世界の座標)
## 頭のいちばん上(帽子などのきせかえもふくむ)。表彰台の順位の札をこの上に出す
func top_point() -> Vector3:
	var top := tag_anchor() - Vector3(0, 0.22, 0)
	for root in [_acc_hat, _acc_root]:
		if root == null or not is_instance_valid(root) or not (root as Node3D).is_inside_tree():
			continue
		for n in _visuals_under(root as Node3D):
			var vi := n as VisualInstance3D
			if not vi.is_visible_in_tree():
				continue
			var box: AABB = vi.global_transform * vi.get_aabb()
			top.y = maxf(top.y, box.end.y)
	return top


func _visuals_under(n: Node3D) -> Array:
	var out := []
	if n is VisualInstance3D:
		out.append(n)
	for c in n.get_children():
		if c is Node3D:
			out.append_array(_visuals_under(c))
	return out


func tag_anchor() -> Vector3:
	return _name_tag.global_position if _name_tag and _name_tag.is_inside_tree() else global_position + Vector3(0, 2.0, 0)


## 転ぶときの物理演算の体: 骨ごとにカプセルの当たりをつけ、関節は自由に曲がる(ぐにゃっと倒れる)
func _build_ragdoll() -> void:
	_sim = PhysicalBoneSimulator3D.new()
	_skel.add_child(_sim)
	for def in RAGDOLL_BONES:
		var bone: String = def[0]
		var child: String = def[1]
		var radius: float = def[2]
		var i := _skel.find_bone(bone)
		if i < 0:
			continue
		var length := 0.0 if child == "" else _rest_pos(bone).distance_to(_rest_pos(child))
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bone
		pb.bone_name = bone
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_PIN
		# 体の中心は骨の中ほど、関節は骨の根もと
		pb.body_offset = Transform3D(Basis.IDENTITY, Vector3(0, length / 2.0 if child != "" else HEAD_LIFT, 0))
		pb.joint_offset = Transform3D(Basis.IDENTITY, Vector3(0, -length / 2.0 if child != "" else -HEAD_LIFT, 0))
		pb.mass = 3.0 if bone == "DEF-hips" or bone == "DEF-spine.001" else 1.0
		pb.linear_damp = 0.3
		pb.angular_damp = 1.5
		pb.friction = 0.9
		pb.collision_layer = 1 << (RAGDOLL_LAYER - 1)
		pb.collision_mask = 1 << (FLOOR_LAYER - 1)
		var cs := CollisionShape3D.new()
		if child == "":
			var sph := SphereShape3D.new()
			sph.radius = radius
			cs.shape = sph
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = radius
			cap.height = maxf(length + radius * 2.0, radius * 2.0 + 0.01)
			cs.shape = cap
		pb.add_child(cs)
		_sim.add_child(pb)
		_pbones.append(pb)
		_pb_by_bone[i] = pb


## 骨組みと動きを読みこむ。付属の人形(皮膚のメッシュ)は使わないので消す
func _build_rig() -> void:
	_rig = RIG_SCENE.instantiate()
	# 素材は +Z が正面。このキャラは -Z が正面なので半回転
	_rig.rotation.y = PI
	_rig.scale = Vector3.ONE * BODY_SCALE
	_pivot.add_child(_rig)
	_skel = _rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		mi.queue_free()
	_anim = _rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	# 動きはこちらで進める(振り向きのひねりを、動きのあとに足すため)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# 読みこむときに名前の「_Loop」が外れることがあるので、どちらの名前でも探せるようにする
	for anim_name in _anim.get_animation_list():
		_anim_names[anim_name.to_lower()] = anim_name
		_anim_names[anim_name.to_lower().trim_suffix("_loop")] = anim_name
	for base in [ANIM_SIT, ANIM_RUN, ANIM_WALK, ANIM_IDLE]:
		var real := anim_of(base)
		if real != "":
			_anim.get_animation(real).loop_mode = Animation.LOOP_LINEAR
	for bone_name in LOOK_TWIST:
		var i := _skel.find_bone(bone_name)
		if i >= 0:
			_twist_bones[i] = deg_to_rad(LOOK_TWIST[bone_name])
	for bone_name in FLOOR_BEND:
		var i := _skel.find_bone(bone_name)
		if i >= 0:
			_bend_bones[i] = deg_to_rad(FLOOR_BEND[bone_name])
	for bone_name in KNEEL_BEND:
		var k := _skel.find_bone(bone_name)
		if k >= 0:
			_kneel_bones[k] = deg_to_rad(KNEEL_BEND[bone_name])


## 骨にくっつける体の部品: 丸い頭、カプセルの胴、短い手足(指なし)。全部同じ体の色。
## 部品ごとに描くと 1人で約30回描くことになり重いので、全部を「骨といっしょに動く1つの形」(スキンメッシュ)に
## まとめる。描くのは塗りと輪郭線の2回だけ。それぞれの部品は1本の骨にだけついていく(曲がらない)
var _body_parts: Array = []


func _build_body(color: Color) -> void:
	var line := GameConfig.OUTLINE_WIDTH / BODY_SCALE
	_body_parts.clear()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = HEAD_RADIUS
	head_mesh.height = HEAD_RADIUS * 2.0
	_body_parts.append(["DEF-head", head_mesh, _head_transform()])
	# 胴: 腰から首まで。お腹は丸く
	_limb("DEF-spine.001", "DEF-hips", "DEF-neck", 0.19, color, line)
	# 腕・脚(関節から次の関節まで)
	for side in ["L", "R"]:
		_limb("DEF-upper_arm." + side, "DEF-upper_arm." + side, "DEF-forearm." + side, 0.065, color, line)
		_limb("DEF-forearm." + side, "DEF-forearm." + side, "DEF-hand." + side, 0.06, color, line)
		_limb("DEF-thigh." + side, "DEF-thigh." + side, "DEF-shin." + side, 0.085, color, line)
		_limb("DEF-shin." + side, "DEF-shin." + side, "DEF-foot." + side, 0.075, color, line)
		_limb("DEF-foot." + side, "DEF-foot." + side, "DEF-toe." + side, 0.07, color, line)
		# 手は指のない丸
		var hand := SphereMesh.new()
		hand.radius = 0.075
		hand.height = 0.15
		var at := Transform3D(Basis.IDENTITY, _rest_pos("DEF-hand." + side) + _bone_dir("DEF-hand." + side) * 0.05)
		_body_parts.append(["DEF-hand." + side, hand, at])
	_build_skinned_body(color, line)


## 集めた部品(骨の名前・形・立った形のときの位置)を、1つのスキンメッシュにする
func _build_skinned_body(color: Color, line: float) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var skin := Skin.new()
	var bind_of := {}
	for part in _body_parts:
		var bone_name: String = part[0]
		var m: PrimitiveMesh = part[1]
		var xf: Transform3D = part[2]
		Toon.lighten(m)
		if not bind_of.has(bone_name):
			var bi := _skel.find_bone(bone_name)
			bind_of[bone_name] = skin.get_bind_count()
			skin.add_named_bind(bone_name, _skel.get_bone_global_rest(bi).affine_inverse())
		var b: int = bind_of[bone_name]
		var arr := m.get_mesh_arrays()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for k in pv.size():
			verts.append(xf * pv[k])
			norms.append((nb * pn[k]).normalized())
			bones.append_array(PackedInt32Array([b, 0, 0, 0]))
			weights.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		for k in pi:
			idx.append(base + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := _mesh(mesh, color, line)
	mi.name = "Body"
	_skel.add_child(mi)
	mi.skin = skin
	mi.skeleton = NodePath("..")
	# 動いても見えなくならないように、見える範囲(画面の外かの判定)は大きめに
	mi.custom_aabb = AABB(Vector3(-1.2, -0.6, -1.2), Vector3(2.4, 2.8, 2.4))
	_body_parts.clear()


const COLOR_STRAW := Color("EAC66A")


## 学校の黄色い帽子: 丸い山と、ぐるっと一周のつば、帽子の帯(ふだんは隠しておく)
func _build_hat() -> void:
	var line := GameConfig.OUTLINE_WIDTH / BODY_SCALE
	_hat = Node3D.new()
	_attach("DEF-head", _hat, _head_transform())
	var crown := SphereMesh.new()
	crown.radius = 0.215
	crown.height = 0.215
	crown.is_hemisphere = true
	var crown_mi := _mesh(crown, COLOR_HAT, line)
	crown_mi.position = Vector3(0, HEAD_Y + 0.13, 0)
	crown_mi.scale = Vector3(1.0, 0.8, 1.0)
	_hat.add_child(crown_mi)
	var band := CylinderMesh.new()
	band.top_radius = 0.218
	band.bottom_radius = 0.222
	band.height = 0.04
	band.radial_segments = 24
	var band_mi := _mesh(band, COLOR_HAT_BAND, 0.0)
	band_mi.position = Vector3(0, HEAD_Y + 0.155, 0)
	_hat.add_child(band_mi)
	var brim := CylinderMesh.new()
	brim.top_radius = 0.3
	brim.bottom_radius = 0.31
	brim.height = 0.022
	brim.radial_segments = 28
	var brim_mi := _mesh(brim, COLOR_HAT, line)
	brim_mi.position = Vector3(0, HEAD_Y + 0.13, 0)
	# つばは前(-Z)が少し下がる
	brim_mi.rotation.x = -0.08
	_hat.add_child(brim_mi)
	_hat.visible = false


## 目の位置(世界の座標)。停電のとき、暗い中で目だけ光らせるのに使う。目を閉じている表情のときは、目の真ん中
## カメラの方を向いている目だけの位置(頭のまん中から目への向きが、カメラの方を向いているか)。
## 後ろを向いている人の目は、頭の裏から透けて見えないように入れない
func eye_points_facing(cam_pos: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _face == null or not _face.is_inside_tree():
		return out
	var center := _face.global_position
	for e in _eyes:
		var p: Vector3 = e.global_position
		if (p - center).dot(cam_pos - p) > 0.0:
			out.append(p)
	return out


func eye_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _face == null or not _face.is_inside_tree():
		return out
	for e in _eyes:
		out.append(e.global_position)
	return out


## 帽子をかぶる/ぬぐ(鬼だけがかぶる)
## straw = true なら麦わら帽子(海辺)
func set_hat(v: bool, straw: bool = false) -> void:
	if straw and v and _straw_hat == null:
		_build_straw_hat()
	if _hat:
		_hat.visible = v and not straw
	if _straw_hat:
		_straw_hat.visible = v and straw
	# 鬼の帽子をかぶっている間は、小物の帽子は隠す
	_oni_hat_on = v
	if _acc_hat:
		_acc_hat.visible = not v


## 小物をつける(Accessories の形。前につけていた物は外す)
func set_accessories(acc: Dictionary) -> void:
	if _acc_root == null:
		return
	for c in _acc_root.get_children():
		_acc_root.remove_child(c)
		c.queue_free()
	_acc_hat = null
	var a := Accessories.clean(acc)
	var line := GameConfig.OUTLINE_WIDTH / BODY_SCALE
	if a["hat"] != "":
		_acc_hat = _build_acc_hat(str(a["hat"]), Accessories.color_of(a, "hat"), line)
		_acc_hat.visible = not _oni_hat_on
		_acc_root.add_child(_acc_hat)
	if a["glasses"] != "":
		_acc_root.add_child(_build_glasses(str(a["glasses"]), Accessories.color_of(a, "glasses"), line))
	if a["ribbon"] != "":
		_acc_root.add_child(_build_ribbon(Accessories.color_of(a, "ribbon"), line))
	if a["nose"] != "":
		_acc_root.add_child(_build_pig_nose(Accessories.color_of(a, "nose"), line))
	_set_layers_rec(_acc_root, _layer_bits)


## 小物の帽子: キャップ(つばが前)・ニット帽(折り返しとぼんぼり)・シルクハット(高い筒と帯)
func _build_acc_hat(kind: String, col: Color, line: float) -> Node3D:
	var root := Node3D.new()
	match kind:
		"cap":
			var crown := SphereMesh.new()
			crown.radius = 0.228
			crown.height = 0.228
			crown.is_hemisphere = true
			var cm := _mesh(crown, col, line)
			cm.position = Vector3(0, HEAD_Y + 0.11, 0)
			cm.scale = Vector3(1.0, 0.8, 1.0)
			root.add_child(cm)
			var visor := _mesh(StaticBatch.chamfer_mesh(Vector3(0.3, 0.025, 0.2), 0.012), col.darkened(0.12), line)
			visor.position = Vector3(0, HEAD_Y + 0.13, -0.27)
			visor.rotation.x = -0.12
			root.add_child(visor)
			var button := SphereMesh.new()
			button.radius = 0.025
			button.height = 0.03
			var bm := _mesh(button, col.darkened(0.12), 0.0)
			bm.position = Vector3(0, HEAD_Y + 0.29, 0)
			root.add_child(bm)
		"beanie":
			var crown := SphereMesh.new()
			crown.radius = 0.235
			crown.height = 0.235
			crown.is_hemisphere = true
			var cm := _mesh(crown, col, line)
			cm.position = Vector3(0, HEAD_Y + 0.06, 0)
			cm.scale = Vector3(1.0, 1.05, 1.0)
			root.add_child(cm)
			var rim := CylinderMesh.new()
			rim.top_radius = 0.236
			rim.bottom_radius = 0.24
			rim.height = 0.08
			rim.radial_segments = 24
			var rm := _mesh(rim, col.darkened(0.15), line)
			rm.position = Vector3(0, HEAD_Y + 0.09, 0)
			root.add_child(rm)
			var pom := SphereMesh.new()
			pom.radius = 0.065
			pom.height = 0.13
			var pm := _mesh(pom, col.lightened(0.35), line)
			pm.position = Vector3(0, HEAD_Y + 0.32, 0)
			root.add_child(pm)
		_:
			var brim := CylinderMesh.new()
			brim.top_radius = 0.3
			brim.bottom_radius = 0.3
			brim.height = 0.025
			brim.radial_segments = 28
			var bm := _mesh(brim, col, line)
			bm.position = Vector3(0, HEAD_Y + 0.17, 0)
			root.add_child(bm)
			var tube := CylinderMesh.new()
			tube.top_radius = 0.17
			tube.bottom_radius = 0.165
			tube.height = 0.3
			tube.radial_segments = 24
			var tm := _mesh(tube, col, line)
			tm.position = Vector3(0, HEAD_Y + 0.33, 0)
			root.add_child(tm)
			var band := CylinderMesh.new()
			band.top_radius = 0.169
			band.bottom_radius = 0.169
			band.height = 0.05
			band.radial_segments = 24
			var dark := col.get_luminance() < 0.3
			var bdm := _mesh(band, Color("E5483B") if dark else Color("2E2B28"), 0.0)
			bdm.scale = Vector3(1.02, 1.0, 1.02)
			bdm.position = Vector3(0, HEAD_Y + 0.21, 0)
			root.add_child(bdm)
	return root


## メガネ: 目のまわりのふち(丸か四角)・まん中のブリッジ・耳へのつる
func _build_glasses(kind: String, col: Color, line: float) -> Node3D:
	var root := Node3D.new()
	var z := FACE_Z - 0.02
	var y := HEAD_Y + 0.04
	var w := 0.012
	for x in [-0.085, 0.085]:
		if kind == "round":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.048
			ring.outer_radius = 0.048 + w * 1.3
			ring.rings = 20
			ring.ring_segments = 6
			var rm := _mesh(ring, col, line * 0.5)
			rm.rotation.x = PI / 2.0
			rm.position = Vector3(x, y, z)
			root.add_child(rm)
		else:
			var half := Vector2(0.06, 0.045)
			for side in [-1.0, 1.0]:
				var hb := _mesh(StaticBatch.chamfer_mesh(Vector3(half.x * 2.0 + w, w, w), 0.003), col, line * 0.5)
				hb.position = Vector3(x, y + side * half.y, z)
				root.add_child(hb)
				var vb := _mesh(StaticBatch.chamfer_mesh(Vector3(w, half.y * 2.0 + w, w), 0.003), col, line * 0.5)
				vb.position = Vector3(x + side * half.x, y, z)
				root.add_child(vb)
	var bridge := _mesh(StaticBatch.chamfer_mesh(Vector3(0.05, w, w), 0.003), col, line * 0.5)
	bridge.position = Vector3(0, y + 0.01, z - 0.005)
	root.add_child(bridge)
	for side in [-1.0, 1.0]:
		var temple := _mesh(StaticBatch.chamfer_mesh(Vector3(w, w, 0.2), 0.003), col, line * 0.5)
		temple.position = Vector3(side * 0.19, y + 0.01, z + 0.1)
		temple.rotation.y = side * 0.35
		root.add_child(temple)
	return root


## リボン: 頭の右上に、2つの輪と結び目と、たれる2本の端
func _build_ribbon(col: Color, line: float) -> Node3D:
	var root := Node3D.new()
	# 頭の右の横(帽子のつばの下)に、少し前を向けて
	root.position = Vector3(0.2, HEAD_Y + 0.1, -0.03)
	root.rotation = Vector3(0.0, 0.5, -0.9)
	root.scale = Vector3.ONE * 1.25
	for side in [-1.0, 1.0]:
		var loop := SphereMesh.new()
		loop.radius = 0.06
		loop.height = 0.12
		var lm := _mesh(loop, col, line * 0.6)
		lm.scale = Vector3(1.1, 0.75, 0.45)
		lm.position = Vector3(side * 0.065, 0, 0)
		lm.rotation.z = side * 0.25
		root.add_child(lm)
		var tail := _mesh(StaticBatch.chamfer_mesh(Vector3(0.03, 0.09, 0.02), 0.006), col.darkened(0.08), line * 0.5)
		tail.position = Vector3(side * 0.025, -0.06, 0.005)
		tail.rotation.z = side * 0.35
		root.add_child(tail)
	var knot := SphereMesh.new()
	knot.radius = 0.028
	knot.height = 0.056
	var km := _mesh(knot, col.darkened(0.12), line * 0.6)
	root.add_child(km)
	return root


## 豚の鼻: 顔のまん中に、平たい円柱と2つの鼻の穴
func _build_pig_nose(col: Color, line: float) -> Node3D:
	var root := Node3D.new()
	var snout := CylinderMesh.new()
	snout.top_radius = 0.055
	snout.bottom_radius = 0.058
	snout.height = 0.045
	snout.radial_segments = 20
	var sm := _mesh(snout, col, line * 0.6)
	sm.rotation.x = PI / 2.0
	sm.scale = Vector3(1.15, 1.0, 0.85)
	sm.position = Vector3(0, HEAD_Y - 0.02, FACE_Z - 0.012)
	root.add_child(sm)
	for x in [-0.022, 0.022]:
		var hole := SphereMesh.new()
		hole.radius = 0.013
		hole.height = 0.026
		var hm := _mesh(hole, col.darkened(0.55), 0.0)
		hm.scale = Vector3(0.8, 1.2, 0.4)
		hm.position = Vector3(x, HEAD_Y - 0.02, FACE_Z - 0.036)
		root.add_child(hm)
	return root


## 麦わら帽子: 低い山と、広いつば、赤いリボン
func _build_straw_hat() -> void:
	var line := GameConfig.OUTLINE_WIDTH / BODY_SCALE
	_straw_hat = Node3D.new()
	_attach("DEF-head", _straw_hat, _head_transform())
	var crown := CylinderMesh.new()
	crown.top_radius = 0.17
	crown.bottom_radius = 0.215
	crown.height = 0.16
	crown.radial_segments = 24
	var crown_mi := _mesh(crown, COLOR_STRAW, line)
	crown_mi.position = Vector3(0, HEAD_Y + 0.22, 0)
	_straw_hat.add_child(crown_mi)
	var band := CylinderMesh.new()
	band.top_radius = 0.205
	band.bottom_radius = 0.218
	band.height = 0.05
	band.radial_segments = 24
	var band_mi := _mesh(band, Color("E5483B"), 0.0)
	band_mi.position = Vector3(0, HEAD_Y + 0.17, 0)
	_straw_hat.add_child(band_mi)
	var brim := CylinderMesh.new()
	brim.top_radius = 0.42
	brim.bottom_radius = 0.43
	brim.height = 0.02
	brim.radial_segments = 32
	var brim_mi := _mesh(brim, COLOR_STRAW, line)
	brim_mi.position = Vector3(0, HEAD_Y + 0.15, 0)
	brim_mi.rotation.x = -0.06
	_straw_hat.add_child(brim_mi)
	_set_layers_rec(_straw_hat, _layer_bits)


## 頭の球の位置と向き(骨組みの座標で)。顔の -Z が体の正面(素材の +Z)を向く
func _head_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), _rest_pos("DEF-head") + Vector3(0, HEAD_LIFT, 0))


## 関節 from から関節 to まで、太さ radius のカプセルを bone にくっつける
func _limb(bone: String, from: String, to: String, radius: float, color: Color, line: float) -> void:
	var a := _rest_pos(from)
	var b := _rest_pos(to)
	var length := a.distance_to(b)
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = length + radius * 2.0
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var b3 := Basis(x, y, x.cross(y).normalized())
	_body_parts.append([bone, cap, Transform3D(b3, (a + b) / 2.0)])


## 骨組みの座標で決めた位置(立った形のとき)に node を置き、骨 bone といっしょに動くようにする。
## 骨についていく役は自分で動かす(_follow_bones。転んでいる間は物理演算の体についていく)
func _attach(bone: String, node: Node3D, rest_transform: Transform3D) -> void:
	var i := _skel.find_bone(bone)
	var holder: Node3D = null
	for a in _attachments:
		if a["bone"] == i:
			holder = a["node"]
	if holder == null:
		holder = Node3D.new()
		holder.name = "On_" + bone
		_skel.add_child(holder)
		holder.transform = _skel.get_bone_global_rest(i)
		_attachments.append({"node": holder, "bone": i})
	holder.add_child(node)
	node.transform = _skel.get_bone_global_rest(i).affine_inverse() * rest_transform


## 体の部品を骨の位置に動かす。転んでいる間は、物理演算の体の位置とまぜる
func _follow_bones() -> void:
	var to_skel := Transform3D.IDENTITY
	if _ragdoll_w > 0.0:
		to_skel = _skel.global_transform.affine_inverse()
	for a in _attachments:
		var bone: int = a["bone"]
		var t := _skel.get_bone_global_pose(bone)
		if _ragdoll_w > 0.0:
			var rt := _ragdoll_pose(bone, to_skel)
			t = t.interpolate_with(rt, _ragdoll_w)
		(a["node"] as Node3D).transform = t


## 転んでいる間の骨の形(骨組みの座標で)。物理演算の体がない骨は、いちばん近い親の体についていく
func _ragdoll_pose(bone: int, to_skel: Transform3D) -> Transform3D:
	var b := bone
	while b >= 0 and not _pb_by_bone.has(b):
		b = _skel.get_bone_parent(b)
	if b < 0:
		return _skel.get_bone_global_pose(bone)
	var pb: PhysicalBone3D = _pb_by_bone[b]
	var anc := to_skel * pb.global_transform * pb.body_offset.affine_inverse()
	if b == bone:
		return anc
	return anc * (_skel.get_bone_global_rest(b).affine_inverse() * _skel.get_bone_global_rest(bone))


func _rest_pos(bone: String) -> Vector3:
	return _skel.get_bone_global_rest(_skel.find_bone(bone)).origin


## 骨の向き(骨組みの座標で。骨は +Y の向きにのびている)
func _bone_dir(bone: String) -> Vector3:
	return _skel.get_bone_global_rest(_skel.find_bone(bone)).basis.y.normalized()


## 素材の動きの名前から、読みこんだあとの本当の名前を返す(なければ "")
func anim_of(base: String) -> String:
	var k := base.to_lower()
	return _anim_names.get(k, _anim_names.get(k.trim_suffix("_loop"), ""))


func _play(base: String, blend: float = -1.0, speed: float = 1.0) -> void:
	var real := anim_of(base)
	if real != "":
		_anim.play(real, blend, speed)


func _queue(base: String) -> void:
	var real := anim_of(base)
	if real != "":
		_anim.queue(real)


## 姿勢: "sit"(座る)/"floor"(体育座り)/"walk"(歩く)/"run"(走る)/"idle"(立っている)
## 座っている→走るときは立ち上がってから、立っている→座るときは座ってから続ける
func set_pose(pose: String) -> void:
	if pose == _pose or _anim == null:
		return
	var prev := _pose
	_pose = pose
	_anim.clear_queue()
	match pose:
		"sit", "floor":
			if prev == "sit" or prev == "floor":
				return
			if prev == "":
				_play(ANIM_SIT)
			else:
				_play(ANIM_SIT_DOWN, 0.15, 2.0)
				_queue(ANIM_SIT)
		"run":
			if prev == "sit" or prev == "floor":
				_play(ANIM_STAND_UP, 0.1, 3.0)
				_queue(ANIM_RUN)
			else:
				_play(ANIM_RUN, 0.2)
		"walk":
			_play(ANIM_WALK, 0.25)
		_:
			_play(ANIM_IDLE, 0.25)
	if prev == "":
		_anim.advance(0.0)


## 振り向く(true)/前を向く(false)。頭が先に回り、上半身が少し遅れてついてくる
func set_look(back: bool) -> void:
	_look_target = 1.0 if back else 0.0


## 頭の上の名前を出す/消す(自分の名前は自分の画面には出さない)
func set_name_visible(v: bool) -> void:
	if _name_tag:
		_name_tag.visible = v


func get_layers() -> int:
	return _layer_bits


## 自分のカメラから隠すときなどに、すべての見た目のレイヤーをまとめて変える
func set_layers(layer_bits: int) -> void:
	_layer_bits = layer_bits
	_set_layers_rec(self, layer_bits)


func set_expression(expr: String) -> void:
	if expr == _expression:
		return
	_expression = expr
	if expr == SHOCK:
		# ガーン!になった瞬間から、口がガクッと開いていく
		_shock_t = 0.0
	_apply_face()


## お手つきの回数に合わせて、顔をだんだん崩す(0〜FLUSTER_MAX)
func set_fluster(level: int) -> void:
	level = clampi(level, 0, FLUSTER_MAX)
	if level == _fluster:
		return
	_fluster = level
	_apply_face()


func _apply_face() -> void:
	var expr := _expression
	var happy := expr == WIN
	for e in _eyes:
		e.visible = not happy
	for h in _happy_eyes:
		h.visible = happy
	var shock := expr == SHOCK
	if _shock_root:
		_shock_root.visible = shock
	for e in _eyes:
		e.visible = not happy and not shock
	_mouth_flat.visible = expr == NORMAL or expr == AWKWARD
	_mouth_o.visible = expr == SURPRISED or expr == PANIC
	_mouth_smile.visible = expr == WIN or expr == SMIRK
	_mouth_frown.visible = expr == OOPS or expr == LOSE
	_sweat.visible = expr == OOPS or expr == PANIC or expr == AWKWARD or shock
	# ニヤニヤ・気まずいでは、口を少し傾け、目を横へずらす(ほかの顔ではもとの位置)
	_mouth_smile.rotation.z = 0.28 if expr == SMIRK else 0.0
	_mouth_smile.position.x = 0.015 if expr == SMIRK else 0.0
	_mouth_flat.rotation.z = -0.25 if expr == AWKWARD else 0.0
	for i in _eyes.size():
		_eyes[i].position.x = (-0.08 if i == 0 else 0.08) + (0.03 if expr == AWKWARD else 0.0)
	for i in _brows.size():
		var base := 0.4 if i == 0 else -0.4
		_brows[i].rotation.z = -base if expr == SMIRK else base
	var eye_scale := Vector3.ONE
	match expr:
		SMIRK:
			eye_scale = Vector3(1.3, 0.4, 1.0)
		AWKWARD:
			eye_scale = Vector3(0.8, 0.8, 1.0)
		SURPRISED:
			eye_scale = Vector3(1.7, 1.7, 1.7)
		PANIC:
			eye_scale = Vector3(1.3, 0.45, 1.0)
		LOSE:
			eye_scale = Vector3(1.2, 0.5, 1.0)
	for e in _eyes:
		e.scale = eye_scale

	# --- お手つきで崩れた顔を上からかぶせる(勝ち・負け・走っているときは、その顔を優先) ---
	var f := maxi(_fluster, 0)
	var calm := expr == NORMAL or expr == SURPRISED or expr == OOPS
	for b in _brows:
		b.visible = ((f >= 1 and expr != WIN) or expr == SMIRK or expr == AWKWARD) and expr != SHOCK
	_sweat.visible = _sweat.visible or f >= 1
	_sweat2.visible = f >= 2
	for xe in _x_eyes:
		xe.visible = false
	if not calm:
		return
	if f >= 3:
		# 放心: ×の目・ぽかん口
		for e in _eyes:
			e.visible = false
		for xe in _x_eyes:
			xe.visible = true
		_mouth_flat.visible = false
		_mouth_frown.visible = false
		_mouth_o.visible = true
	elif f >= 2 and expr == NORMAL:
		# 目がちぐはぐ・への字口
		_eyes[0].scale = Vector3(1.5, 1.5, 1.0)
		_eyes[1].scale = Vector3(0.75, 0.75, 1.0)
		_mouth_flat.visible = false
		_mouth_frown.visible = true


## ガーン!の顔: 白目に小さな黒目、あごが外れたように縦に長く開いた口、おでこの青い縦線(顔の左半分。ふだんは隠す)
func _build_shock_face() -> void:
	_shock_root = Node3D.new()
	_face.add_child(_shock_root)
	for x in [-0.08, 0.08]:
		var white := SphereMesh.new()
		white.radius = 0.048
		white.height = 0.096
		white.radial_segments = 14
		white.rings = 7
		var w := _mesh(white, Color.WHITE, 0.008)
		w.position = Vector3(x, HEAD_Y + 0.05, FACE_Z + 0.004)
		w.scale = Vector3(1.0, 1.15, 0.45)
		_shock_root.add_child(w)
		var pupil := SphereMesh.new()
		pupil.radius = 0.013
		pupil.height = 0.026
		pupil.radial_segments = 8
		pupil.rings = 4
		var pm := _mesh(pupil, GameConfig.COLOR_INK)
		pm.position = Vector3(x, HEAD_Y + 0.045, FACE_Z - 0.018)
		_shock_root.add_child(pm)
	var mouth := SphereMesh.new()
	mouth.radius = 0.045
	mouth.height = 0.09
	mouth.radial_segments = 12
	mouth.rings = 6
	_shock_mouth = _mesh(mouth, Color(0.25, 0.05, 0.05), 0.006)
	_shock_mouth.position = Vector3(0, HEAD_Y - 0.12, FACE_Z + 0.006)
	_shock_mouth.scale = Vector3(0.8, 0.6, 0.45)
	_shock_root.add_child(_shock_mouth)
	# おでこの青い縦線: 顔の半分(正面から見て左側)だけ。いちばん左が長く、右へ行くほど短い(上のはしはそろえる)。
	# (顔の正面は -Z なので、正面から見た左は +X)
	var top := HEAD_Y + 0.2
	for i in 4:
		var x := 0.125 - 0.035 * float(i)
		var length := 0.12 - 0.025 * float(i)
		var y := top - length / 2.0
		var line := _box(Vector3(0.011, length, 0.006), Vector3.ZERO)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.38, 0.78)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		line.material_override = m
		var z := -sqrt(maxf(HEAD_RADIUS * HEAD_RADIUS - (y - HEAD_Y) * (y - HEAD_Y) - x * x, 0.0)) - 0.004
		line.position = Vector3(x, y, z)
		line.rotation.x = asin(clampf((y - HEAD_Y) / HEAD_RADIUS, -1.0, 1.0))
		_shock_root.add_child(line)
	_shock_root.visible = false


## 振り向いたときなどに、ピョンと跳ねる
func hop() -> void:
	_hop = 1.0


## バナナの皮で、つるっと転ぶ: 物理演算でぐにゃっと倒れて、少しして起き上がる。
## hold = true なら倒れたまま(撮影モード用。stop_ragdoll で元に戻す)
func slip(hold: bool = false) -> void:
	_slip = 1.0
	_down_hold = hold
	_down_timer = GameConfig.SLIP_TIME


## 倒れているのをやめて、ふつうの動きに戻す
func stop_ragdoll() -> void:
	_down_hold = false
	_down_timer = 0.0
	_down = false
	if _ragdoll_t < 0.0:
		return
	_sim.physical_bones_stop_simulation()
	_ragdoll_t = -1.0
	_ragdoll_w = 0.0
	_ragdoll_hold = false
	_slip = 0.0


## 転んでいる間の物理演算を進める: 倒れきったら、だんだん元の動きに戻す(起き上がる)
func _update_ragdoll(delta: float) -> void:
	if _ragdoll_t < 0.0:
		return
	_ragdoll_t += delta
	if _ragdoll_hold:
		return
	if _ragdoll_t > RAGDOLL_FALL_TIME:
		_ragdoll_w = clampf(1.0 - (_ragdoll_t - RAGDOLL_FALL_TIME) / RAGDOLL_RISE_TIME, 0.0, 1.0)
	if _ragdoll_t >= RAGDOLL_FALL_TIME + RAGDOLL_RISE_TIME:
		_sim.physical_bones_stop_simulation()
		_ragdoll_t = -1.0
		_ragdoll_w = 0.0


## 転んでいるか(状態の「転んで止まっている残り時間」から、毎フレーム渡す)。back = true なら後ろへズッコケる
func set_down(v: bool, back: bool = false) -> void:
	_down = v
	if v:
		_down_back = back


## ひざから崩れ落ちる(お手つきの「ガーン!」)/立ち上がる
func set_kneel(v: bool) -> void:
	_kneel = v


## 毎フレームの動き。running: 走っている(大げさに揺れる)
## びしょぬれ: 体の色を少し濃い水色寄りにする(水鉄砲をかけられている間)
var _wet := false
var _dry_mat: Material
var _wet_mat: ShaderMaterial


func set_wet(v: bool) -> void:
	if v == _wet or _skel == null:
		return
	_wet = v
	var body := _skel.get_node_or_null("Body") as MeshInstance3D
	if body == null:
		return
	if _dry_mat == null:
		_dry_mat = body.material_override
		var m := _dry_mat as ShaderMaterial
		if m == null:
			return
		_wet_mat = m.duplicate(true) as ShaderMaterial
		_wet_mat.set_shader_parameter("albedo", _body_color.lerp(Color(0.22, 0.42, 0.62), 0.32).darkened(0.12))
	body.material_override = _wet_mat if v and _wet_mat else _dry_mat


## ぶるぶると体をふるう(seconds 秒)
var _shiver_left := 0.0


func shiver(seconds: float) -> void:
	_shiver_left = maxf(_shiver_left, seconds)


func animate(delta: float, running: bool) -> void:
	_time += delta
	_update_blink(delta)
	if _shock_root and _shock_root.visible:
		# ガーン!: 口がガクッと縦に開き(あごが外れたように)、少しだけふるえる
		_shock_t += delta
		var k := clampf(_shock_t / 0.22, 0.0, 1.0)
		k = 1.0 - pow(1.0 - k, 3.0)
		var wob := 0.04 * sin(_time * 40.0) * clampf(1.0 - _shock_t / 0.8, 0.0, 1.0)
		_shock_mouth.scale = Vector3(0.8, lerpf(0.6, 2.0, k) + wob, 0.45)
		_shock_mouth.position.y = HEAD_Y - 0.12 - 0.035 * k
	_update_rig(delta)
	_update_ragdoll(delta)
	_follow_bones()
	_hop = maxf(_hop - delta * 4.0, 0.0)
	_lean = move_toward(_lean, 1.0 if running else 0.0, delta * 5.0)
	_slump = move_toward(_slump, 1.0 if _expression == LOSE else 0.0, delta * 3.0)
	var hop_y := sin(_hop * PI) * 0.18
	# 走るときは前(-Z)に傾けて小刻みに揺らす。負けたらうなだれる
	var bob := sin(_time * 18.0) * 0.04 * _lean
	_pivot.position = Vector3(0, hop_y + bob, 0)
	_slip = maxf(_slip - delta / GameConfig.SLIP_TIME, 0.0)
	_pivot.rotation.z = 0.0
	# お手つきが重なるほど落ち着きがなくなる: 2回でふるえ、放心でふらふら
	if _fluster == 2:
		_pivot.position.x = sin(_time * 45.0) * 0.012
	elif _fluster >= 3:
		_pivot.rotation.z += sin(_time * 2.5) * 0.15
		_pivot.position.x = 0.0
	else:
		_pivot.position.x = 0.0
	# ぶるぶる(水をかけられて、体をふるう。犬がぬれた体をふるうように左右に速く)
	if _shiver_left > 0.0:
		_shiver_left = maxf(_shiver_left - delta, 0.0)
		var sk := clampf(_shiver_left / 0.3, 0.0, 1.0)
		_pivot.rotation.z += sin(_time * 48.0) * 0.12 * sk
		_pivot.position.x += sin(_time * 48.0 + 1.3) * 0.02 * sk
	# 座っているときは、ゆっくり少し揺れる
	if _pose == "sit" or _pose == "floor":
		_pivot.rotation.z += sin(_time * 1.6 + float(get_instance_id() % 7)) * 0.025
	# 走る動きは素材が前のめりなので、ここでは少しだけ足す
	_pivot.rotation.x = -0.1 * _lean * (1.0 - _slip) - 0.25 * _slump
	_pivot.scale = Vector3(1.0, 1.0 - 0.08 * _slump, 1.0)
	# 転ぶ: 足もとを中心に、前(-Z)へばったり倒れる(すばやく倒れて、ゆっくり起き上がる)
	_down_timer = maxf(_down_timer - delta, 0.0)
	var want_down := _down or _down_hold or _down_timer > 0.0
	_down_w = move_toward(_down_w, 1.0 if want_down else 0.0, delta / (0.22 if want_down else 0.4))
	if _down_w > 0.0:
		var e := _ease(_down_w)
		_pivot.rotation.x += (1.25 if _down_back else -1.38) * e
		_pivot.rotation.z += sin(_time * 7.0) * 0.06 * e if want_down else 0.0
		_pivot.position.y += 0.16 * e
	# 体育座り: 腰を中心に後ろへ傾ける(ひざが立つ)。腰が床の上に来るように下げる
	# ひざから崩れ落ちる: がくっと速く下がり、立ち上がるのは少しゆっくり
	_kneel_w = move_toward(_kneel_w, 1.0 if _kneel else 0.0, delta / (0.35 if _kneel else 0.45))
	if _kneel_w > 0.0:
		var ke := _ease(_kneel_w)
		_pivot.position.y -= KNEEL_DROP * ke
		_pivot.rotation.x += -0.12 * ke
	_floor_w = move_toward(_floor_w, 1.0 if _pose == "floor" else 0.0, delta * 2.5)
	if _floor_w > 0.0:
		var lean := FLOOR_LEAN * _floor_w
		_pivot.rotation.x += lean
		var hip_y := lerpf(SIT_HIP_HEIGHT, FLOOR_HIP_HEIGHT, _floor_w)
		_pivot.position += Vector3(0, hip_y - SIT_HIP_HEIGHT * cos(lean), -SIT_HIP_HEIGHT * sin(lean))
	# 汗はぷるぷる揺れる
	if _sweat.visible:
		_sweat.position.y = HEAD_Y + 0.1 + sin(_time * 10.0) * 0.015
	if _sweat2.visible:
		_sweat2.position.y = HEAD_Y + 0.02 + sin(_time * 12.0 + 1.0) * 0.015


## まばたき: ときどき一瞬だけ目を細くする(点の目のときだけ)
func _update_blink(delta: float) -> void:
	if _blink_left > 0.0:
		_blink_left -= delta
		if _blink_left <= 0.0:
			_apply_face()
		return
	_blink_wait -= delta
	if _blink_wait > 0.0:
		return
	_blink_wait = randf_range(2.0, 5.0)
	if _expression == NORMAL or _expression == OOPS:
		_blink_left = 0.12
		for e in _eyes:
			if e.visible:
				e.scale = Vector3(e.scale.x, 0.15, e.scale.z)


## 骨の動きを進め、座っているときの位置と、振り向きのひねりを足す
func _update_rig(delta: float) -> void:
	if _anim == null:
		return
	# ひねる骨は、いったん元に戻してから動きを当てる(ひねりが積み重ならないように)
	for i in _twist_bones:
		_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion())
	for i in _bend_bones:
		_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion())
	_anim.advance(delta)
	# 体育座り: 骨組みの横の軸(素材の +X)のまわりに曲げる(素材は +Z が正面なので、+ の角度で前へ曲がる)
	if _floor_w > 0.0:
		for i in _bend_bones:
			var g := _skel.get_bone_global_pose(i).basis.get_rotation_quaternion()
			var axis := (g.inverse() * Vector3.RIGHT).normalized()
			_skel.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i) * Quaternion(axis, _bend_bones[i] * _ease(_floor_w)))
	# ひざから崩れ落ちる: 骨を曲げる(立った姿の上に足す)
	if _kneel_w > 0.0:
		for i in _kneel_bones:
			var g := _skel.get_bone_global_pose(i).basis.get_rotation_quaternion()
			var axis := (g.inverse() * Vector3.RIGHT).normalized()
			_skel.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i) * Quaternion(axis, _kneel_bones[i] * _ease(_kneel_w)))
	# 座る動きは腰が後ろに下がるので、体全体を前へずらして椅子の上に乗せる
	_seat_shift = move_toward(_seat_shift, SEAT_SHIFT if _pose == "sit" or _pose == "floor" else 0.0, delta / 0.5 * SEAT_SHIFT)
	_rig.position = Vector3(0, 0, -_seat_shift)
	_apply_tuck(delta)
	_apply_gesture(delta)
	# きょろきょろ: 首と頭を少しだけ左右に
	_glance_now = move_toward(_glance_now, glance, delta * 1.6)
	if absf(_glance_now) > 0.001:
		for i in _twist_bones:
			var bn := _skel.get_bone_name(i)
			if bn == "DEF-neck" or bn == "DEF-head":
				_skel.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i) * Quaternion(Vector3.UP, _glance_now * 0.5))
	# 振り向き: 頭は速く、上半身はゆっくり
	_look_head = move_toward(_look_head, _look_target, delta / LOOK_HEAD_TIME)
	_look_body = move_toward(_look_body, _look_target, delta / LOOK_BODY_TIME)
	for i in _twist_bones:
		var bone_name := _skel.get_bone_name(i)
		var t := _look_head if bone_name == "DEF-neck" or bone_name == "DEF-head" else _look_body
		if t <= 0.0:
			continue
		var angle: float = _twist_bones[i] * _ease(t)
		_skel.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i) * Quaternion(Vector3.UP, angle))


## 右の脇に物をはさむ(モナリザ): 二の腕を少し外へ開いて下ろし、ひじから先は少し前と内へ曲げて、物の下を手で支える。
## 腕は物の外側に来る(物は体と腕のあいだ)。走る動きの右腕の振りは止める
const TUCK_TIME := 0.2
var _tuck := false
var _tuck_w := 0.0


func set_tuck(v: bool) -> void:
	_tuck = v


func _apply_tuck(delta: float) -> void:
	_tuck_w = move_toward(_tuck_w, 1.0 if _tuck else 0.0, delta / TUCK_TIME)
	if _tuck_w <= 0.0:
		return
	var ua := _skel.find_bone("DEF-upper_arm.R")
	var fa := _skel.find_bone("DEF-forearm.R")
	var ual := _skel.find_bone("DEF-upper_arm.L")
	if ua < 0 or fa < 0 or ual < 0:
		return
	# 骨組みの中での向き: 右(右腕の付け根 - 左腕の付け根)、前(素材は +Z)
	var right := (_skel.get_bone_global_pose(ua).origin - _skel.get_bone_global_pose(ual).origin)
	right.y = 0.0
	right = right.normalized()
	var fwd := Vector3(0, 0, 1)
	_aim_bone(ua, (Vector3.DOWN + right * 0.45).normalized(), _ease(_tuck_w))
	_aim_bone(fa, (Vector3.DOWN - right * 0.3 + fwd * 0.45).normalized(), _ease(_tuck_w))


## 記念写真・称号発表のポーズ(腕の形と、手に持つ小道具)。"" でふつう
## cheer(両手を上げる)/wave(手を振る)/peace(ピース)/magnifier(虫めがね)/banana(バナナを持つ)/
## chin(あごに手。ニヤリ)/shrug(手を広げる)/head(頭をかかえる)/hug(前で両腕にかかえる)
const GESTURE_TIME := 0.25
var _gesture := ""
var _gesture_shown := ""
var _gesture_w := 0.0
var _gesture_t := 0.0
var _props := {}


func set_gesture(g: String) -> void:
	if g == _gesture:
		return
	_gesture = g
	if g != "":
		_gesture_shown = g
		_show_prop(g)


func _apply_gesture(delta: float) -> void:
	_gesture_t += delta
	_gesture_w = move_toward(_gesture_w, 1.0 if _gesture != "" else 0.0, delta / GESTURE_TIME)
	if _gesture_w <= 0.0:
		if _gesture_shown != "":
			_gesture_shown = ""
			_show_prop("")
		return
	var uar := _skel.find_bone("DEF-upper_arm.R")
	var far := _skel.find_bone("DEF-forearm.R")
	var ual := _skel.find_bone("DEF-upper_arm.L")
	var fal := _skel.find_bone("DEF-forearm.L")
	if uar < 0 or far < 0 or ual < 0 or fal < 0:
		return
	var rt := (_skel.get_bone_global_pose(uar).origin - _skel.get_bone_global_pose(ual).origin)
	rt.y = 0.0
	rt = rt.normalized()
	var fw := Vector3(0, 0, 1)
	var up := Vector3.UP
	var w := _ease(_gesture_w)
	# [右の二の腕, 右のひじから先, 左の二の腕, 左のひじから先](Vector3.ZERO はその腕を動かさない)
	var dirs := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	match _gesture_shown:
		"cheer":
			dirs = [up + rt * 0.35, up + rt * 0.1, up - rt * 0.35, up - rt * 0.1]
		"wave":
			dirs = [up * 0.8 + rt * 0.65, up + rt * sin(_gesture_t * 9.0) * 0.6, Vector3.ZERO, Vector3.ZERO]
		"peace":
			dirs = [rt * 0.6 - up * 0.5 + fw * 0.35, up + fw * 0.25 - rt * 0.2, Vector3.ZERO, Vector3.ZERO]
		"magnifier":
			dirs = [fw * 0.8 - up * 0.45 + rt * 0.2, fw * 0.9 + up * 0.35 - rt * 0.15, Vector3.ZERO, Vector3.ZERO]
		"banana":
			dirs = [rt * 0.4 - up * 0.4 + fw * 0.6, fw + up * 0.25, Vector3.ZERO, Vector3.ZERO]
		"chin":
			dirs = [fw * 0.5 - up * 0.8 + rt * 0.15, up + fw * 0.3 - rt * 0.45, Vector3.ZERO, Vector3.ZERO]
		"shrug":
			dirs = [-up + rt * 0.6, rt * 0.7 + fw * 0.6 + up * 0.2, -up - rt * 0.6, -rt * 0.7 + fw * 0.6 + up * 0.2]
		"head":
			dirs = [up * 0.6 + rt * 0.8, up * 0.4 - rt * 0.9, up * 0.6 - rt * 0.8, up * 0.4 + rt * 0.9]
		"throw_ready":
			# 紙飛行機を投げる前: 右手を頭のうしろへふりかぶる
			dirs = [up * 0.85 - fw * 0.35 + rt * 0.35, up * 0.9 - fw * 0.45, Vector3.ZERO, Vector3.ZERO]
		"throw":
			# 投げた: 右手を前へのばす
			dirs = [fw * 0.9 + up * 0.25 + rt * 0.1, fw + up * 0.15, Vector3.ZERO, Vector3.ZERO]
		"clipboard":
			# 先生: 右手で出席簿を胸の前に持つ
			dirs = [fw * 0.45 - up * 0.85 + rt * 0.1, fw * 0.9 + up * 0.2 - rt * 0.35, Vector3.ZERO, Vector3.ZERO]
		"write":
			# 先生: 出席簿を少し上げて、左手のえんぴつで書く(手が小さく動く)
			dirs = [fw * 0.55 - up * 0.7 + rt * 0.1, fw * 0.8 + up * 0.45 - rt * 0.4,
					fw * 0.55 - up * 0.7 - rt * 0.1, fw * 0.8 + up * 0.35 + rt * (0.35 + 0.08 * sin(_gesture_t * 14.0))]
		"flashlight":
			# 夜の先生: 右手の懐中電灯で前を照らす。左手に出席簿
			dirs = [fw * 0.95 - up * 0.15 + rt * 0.15, fw + up * 0.05, fw * 0.45 - up * 0.85 - rt * 0.1, fw * 0.9 + up * 0.2 + rt * 0.35]
		"flashlight_write":
			# 夜の先生のよそ見: 懐中電灯を下に向けて、左手の出席簿を照らす
			dirs = [fw * 0.6 - up * 0.65 + rt * 0.1, fw * 0.55 - up * 0.75 - rt * 0.35, fw * 0.55 - up * 0.7 - rt * 0.1, fw * 0.8 + up * 0.4 + rt * 0.35]
		"hug":
			# 大きな物を前で両腕にかかえる
			dirs = [fw * 0.7 - up * 0.45 + rt * 0.35, fw * 0.8 - rt * 0.55 + up * 0.1,
					fw * 0.7 - up * 0.45 - rt * 0.35, fw * 0.8 + rt * 0.55 + up * 0.1]
	var bones := [uar, far, ual, fal]
	for i in 4:
		var d: Vector3 = dirs[i]
		if d != Vector3.ZERO:
			_aim_bone(bones[i], d.normalized(), w)


## 手に持つ小道具(右手の骨についていく。骨の +Y が指先の向き)
func _show_prop(g: String) -> void:
	# ジェスチャーごとの小道具: [小道具, 手の骨] の並び
	var table := {"peace": [["peace", "DEF-hand.R"]], "magnifier": [["magnifier", "DEF-hand.R"]], "banana": [["banana", "DEF-hand.R"]],
			"clipboard": [["clipboard", "DEF-hand.R"]], "write": [["clipboard", "DEF-hand.R"], ["pencil", "DEF-hand.L"]],
			"flashlight": [["flashlight", "DEF-hand.R"], ["clipboard_l", "DEF-hand.L"]],
			"flashlight_write": [["flashlight", "DEF-hand.R"], ["clipboard_l", "DEF-hand.L"]]}
	var wants: Array = table.get(g, [])
	var names := []
	for w in wants:
		var kind: String = w[0]
		names.append(kind)
		if not _props.has(kind) and _skel:
			var hand := _skel.find_bone(w[1])
			if hand >= 0:
				var node := _build_prop(kind)
				_attach(w[1], node, _skel.get_bone_global_rest(hand))
				_props[kind] = node
	for k in _props:
		(_props[k] as Node3D).visible = k in names


func _build_prop(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"clipboard", "clipboard_l":
			# 出席簿: 茶色の板に白い紙、上に銀色のクリップ(手の先から前に立てる)
			var board := Toon.mesh(_box_mesh(Vector3(0.26, 0.34, 0.02)), Color("8A5A34"), 0.01)
			board.position = Vector3(0, 0.16, 0.03)
			root.add_child(board)
			var paper := Toon.mesh(_box_mesh(Vector3(0.22, 0.28, 0.006)), Color("FBF7EE"), 0.0)
			paper.position = Vector3(0, 0.15, 0.045)
			root.add_child(paper)
			var clip := Toon.mesh(_box_mesh(Vector3(0.1, 0.035, 0.03)), Color("C9CED6"), 0.006)
			clip.position = Vector3(0, 0.31, 0.04)
			root.add_child(clip)
			for i in 3:
				var line := Toon.mesh(_box_mesh(Vector3(0.16, 0.008, 0.004)), Color("8EA4C8"), 0.0)
				line.position = Vector3(0, 0.22 - 0.05 * i, 0.05)
				root.add_child(line)
		"pencil":
			var c := CylinderMesh.new()
			c.top_radius = 0.012
			c.bottom_radius = 0.012
			c.height = 0.16
			var pm := Toon.mesh(c, Color("F2C14E"), 0.006)
			pm.position = Vector3(0, 0.08, 0)
			root.add_child(pm)
		"flashlight":
			# 懐中電灯: 黒い筒と、先から出る光(手の先の向き = 骨の +Y)
			var c := CylinderMesh.new()
			c.top_radius = 0.035
			c.bottom_radius = 0.028
			c.height = 0.2
			var fm := Toon.mesh(c, Color("2F3542"), 0.008)
			fm.position = Vector3(0, 0.1, 0)
			root.add_child(fm)
			var lens := CylinderMesh.new()
			lens.top_radius = 0.033
			lens.bottom_radius = 0.033
			lens.height = 0.01
			var lm := Toon.mesh(lens, Color("FFF4B0"), 0.0)
			lm.position = Vector3(0, 0.205, 0)
			root.add_child(lm)
			var spot := SpotLight3D.new()
			spot.light_color = Color("FFF1C2")
			spot.light_energy = 5.0
			spot.spot_range = 7.0
			spot.spot_angle = 22.0
			spot.shadow_enabled = false
			# (SpotLight3D は -Z を照らすので、骨の +Y(指先の向き)へ向ける)
			spot.rotation.x = PI / 2.0
			spot.position = Vector3(0, 0.21, 0)
			root.add_child(spot)
			# 光の筋(うすい黄色の円すい。暗い夜の教室でも、どこを照らしているか分かるように)
			var cone := CylinderMesh.new()
			cone.top_radius = 0.04
			cone.bottom_radius = 0.75
			cone.height = 2.6
			cone.radial_segments = 16
			cone.cap_top = false
			cone.cap_bottom = false
			var cm := StandardMaterial3D.new()
			cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			cm.cull_mode = BaseMaterial3D.CULL_DISABLED
			cm.albedo_color = Color(1.0, 0.92, 0.6, 0.22)
			var beam := MeshInstance3D.new()
			beam.mesh = cone
			beam.material_override = cm
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.position = Vector3(0, 0.21 + 1.3, 0)
			beam.rotation.x = PI
			root.add_child(beam)
		"peace":
			# ピースの2本の指
			for side in [-1.0, 1.0]:
				var c := CapsuleMesh.new()
				c.radius = 0.018
				c.height = 0.11
				var mi := Toon.mesh(c, _body_color, 0.008)
				mi.position = Vector3(side * 0.022, 0.1, 0.0)
				mi.rotation.z = -side * 0.28
				root.add_child(mi)
		"magnifier":
			# 虫めがね: 黒い柄の先に、金色のわくとレンズ
			var h := CylinderMesh.new()
			h.top_radius = 0.016
			h.bottom_radius = 0.016
			h.height = 0.14
			var hm := Toon.mesh(h, Color("3A2E2A"), 0.008)
			hm.position = Vector3(0, 0.06, 0)
			root.add_child(hm)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.075
			ring.outer_radius = 0.095
			ring.rings = 20
			ring.ring_segments = 8
			var rm := Toon.mesh(ring, Color("E0B030"), 0.008)
			rm.position = Vector3(0, 0.22, 0)
			rm.rotation.x = PI / 2.0
			root.add_child(rm)
			var lens := CylinderMesh.new()
			lens.top_radius = 0.076
			lens.bottom_radius = 0.076
			lens.height = 0.008
			var lm := Toon.mesh(lens, Color(0.75, 0.9, 1.0), 0.0)
			lm.position = Vector3(0, 0.22, 0)
			lm.rotation.x = PI / 2.0
			root.add_child(lm)
		"banana":
			# バナナ: 黄色い弓なりの実(3つの丸い部品)と茶色い先
			for i in 3:
				var c := CapsuleMesh.new()
				c.radius = 0.035
				c.height = 0.13
				var mi := Toon.mesh(c, Color("F5D23A"), 0.01)
				mi.position = Vector3(sin(float(i - 1) * 0.5) * 0.06, 0.08 + float(i) * 0.08, 0.0)
				mi.rotation.z = float(i - 1) * -0.45
				root.add_child(mi)
			var tip := SphereMesh.new()
			tip.radius = 0.02
			tip.height = 0.04
			var tm := Toon.mesh(tip, Color("6B4A2A"), 0.006)
			tm.position = Vector3(0.05, 0.3, 0)
			root.add_child(tm)
	return root


## 骨の向き(骨の +Y)を、骨組みの中の dir に向ける(w = 0 で元の動きのまま、1 で dir)
func _aim_bone(i: int, dir: Vector3, w: float) -> void:
	var g := _skel.get_bone_global_pose(i)
	var cur := g.basis.y.normalized()
	var target := cur.slerp(dir, w).normalized()
	var rot := Quaternion(cur, target) if cur.cross(target).length() > 0.0001 else Quaternion.IDENTITY
	var want := Basis(rot) * g.basis
	var parent := _skel.get_bone_parent(i)
	var pg := _skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	_skel.set_bone_pose_rotation(i, (pg.inverse() * want).get_rotation_quaternion())


func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


# --- 部品づくり ---

## 「^」や「U」のような折れ線(2本の棒)。bend > 0 で山形、< 0 で谷形
func _bent_line(center: Vector3, width: float, bend: float) -> Node3D:
	var n := Node3D.new()
	n.position = center
	for side in [-1.0, 1.0]:
		var bar := _box(Vector3(width * 0.6, 0.016, 0.01), Vector3(side * width * 0.27, 0, 0))
		bar.rotation.z = -side * bend
		n.add_child(bar)
	return n


func _box(size: Vector3, pos: Vector3) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var mi := _mesh(m, _face_color)
	mi.position = pos
	return mi


## アニメ塗りの見た目。outline > 0 なら黒い輪郭線もつける(顔の点や線にはつけない)
func _mesh(mesh: Mesh, color: Color, outline: float = 0.0) -> MeshInstance3D:
	return Toon.mesh(mesh, color, outline)


func _set_layers_rec(node: Node, bits: int) -> void:
	for c in node.get_children():
		if c is VisualInstance3D:
			c.layers = bits
		_set_layers_rec(c, bits)
