class_name GameState
extends RefCounted
## ゲームの状態(誰がどこにいるか、ハンカチの位置、勝敗)とルールだけを持つ。
##
## ルール:
## - ノード・画面・キー入力・音には一切さわらない。
## - 状態を変えるのは、このクラスの関数だけ(tick と、これから足す命令の関数)。
## - 画面や音に知らせたいことは events に積む。表示側が take_events() で受け取る。
## 将来のオンライン対戦では、ホストだけがこのクラスを動かし、
## snapshot() と events を全員に配る想定。

## OUT: お手つきで輪から抜けて、真ん中で体育座りしている(そのラウンドの間)
enum Role { SEATED, ONI, CHASER, OUT }
## WALKING: 鬼がハンカチを持って歩いている
## DROPPED: 落とした後、鬼は歩き続けている(もう一周で見逃し)
## CHASE: 拾った人が鬼を追いかけている
## RESULT: 勝敗が決まった
enum Phase { WALKING, DROPPED, CHASE, RESULT }


class Actor:
	var id: int
	var display_name: String
	var is_bot: bool
	var role: int = 0 # Role.SEATED
	## 座っている席の番号(座っていなければ -1)
	var seat_index: int = -1
	## 床の上の位置
	var position: Vector3 = Vector3.ZERO
	## 向き(Y軸まわりの回転・ラジアン)。0 のとき -Z 方向を向く
	var yaw: float = 0.0
	## 仮の体の色
	var color: Color = Color.WHITE
	## 小物(Accessories の形。見た目だけ)
	var accessories: Dictionary = {}
	## 振り向いているか(全員から見える)
	var looking_back: bool = false
	## 外れの振り向きの回数(試合のあいだ数える。表情に使う)
	var otetsuki_count: int = 0
	## 走る向き(追いかけるとき。長さ 0〜1)
	var move_dir: Vector3 = Vector3.ZERO
	## このラウンドで送れるスタンプの残り(-1 = 何回でも)
	var stamps_left: int = 0
	## このラウンドで投げられるバナナの皮の残り
	var bananas_left: int = 0
	## バナナで転んで止まっている残り時間(秒)
	var slip_left: float = 0.0
	## このラウンドで振り向ける残り回数/振り向いた回数
	var looks_left: int = 0
	var looks_used: int = 0
	## このラウンドでスタンプを届けた相手の id(同じ相手には1ラウンド1回まで)
	var stamped_targets: Array = []
	## ボットの性格(Personalities の名前。人は "")
	var personality: String = ""
	## お手つきで抜けた人の、もとの席(次のラウンドはここに戻る。抜けていなければ -1)
	var home_seat: int = -1
	## 牛乳をかけられたときの鬼の角度(INF = かかっていない)。鬼が半周歩くまで画面が白い
	var milk_angle: float = INF
	## 追いかけっこで走っている列(0 内・1 まん中・2 外)と、輪の中心からのいまの距離
	var lane: int = 1
	var run_r: float = 0.0
	## 人が走るとき、スティックの左右(-1 内側 〜 +1 外側)。ボットは使わず lane へ寄る
	var steer: float = 0.0
	var steer_by_stick: bool = false
	## 障害物にもうぶつからない残り時間(秒)
	var immune_left: float = 0.0


## 席の位置(床の上)
var seat_positions: Array[Vector3] = []
## 席の向き(輪の内側を向く yaw)
var seat_yaws: Array[float] = []
## 登場人物(Actor の配列)
var actors: Array = []
## この画面で操作しているプレイヤーの id
var local_player_id: int = 0
## 鬼の id
var oni_id: int = -1
## 鬼を人(この画面のプレイヤー)が操作しているか
var oni_is_player: bool = false
## 人が鬼のとき: 立ち止まっているか(「止まる」を押している間)
## 人の鬼がいちばん進んだ角度(そこから ONI_BACK_LIMIT メートルまでしか後ろに戻れない)
var oni_max_angle: float = 0.0
## 人の鬼がスティックを後ろに倒している時間(ONI_BACK_HOLD 秒たったら後ろに戻りはじめる)
var _oni_back_hold: float = 0.0
## 鬼が歩きはじめた角度(何周したかを数える)
var oni_start_angle: float = 0.0
## 鬼の、輪の中心からの距離(人が鬼で追いかけっこ中は、内側/外側に曲がれる)
var oni_radius: float = GameConfig.ONI_WALK_RADIUS

var phase: int = Phase.WALKING
## 鬼が輪の上のどこにいるか(角度・ラジアン。増え続ける=何周したかもわかる)
var oni_angle: float = 0.0
## ハンカチを落とす相手の席
var drop_target_seat: int = -1
## 鬼がこの角度まで来たら落とす
var drop_angle: float = 0.0
## 次に鬼が席の真後ろを通る角度
var next_seat_crossing: float = 0.0
## 鬼が最後にその席の真後ろを通ってから何秒たったか(席の番号順。まだ通っていなければ INF)
var seat_pass_age: Array[float] = []
## 鬼が立ち止まっている残り時間(秒)
var oni_pause_left: float = 0.0
## ハンカチが床に落ちているか
var handkerchief_on_floor: bool = false
var handkerchief_position: Vector3 = Vector3.ZERO

## 追いかけている人の id(いなければ -1)
var chaser_id: int = -1
## 追いかける人が立って空いた席(鬼が座りに行く)
var vacant_seat: int = -1
## 鬼が空いた席の真後ろに着く角度
var oni_seat_angle: float = 0.0
## 鬼が輪から席に向かって入っているところか
var oni_entering: bool = false
## 勝敗。{"winner": id, "loser": id, "reason": "touched" / "sat" / "missed"}
var result: Dictionary = {}

## 鬼の声: 次に出せるまでの時間/最後に声を出してから何秒たったか/
## 本物を落としたとき声でかき消されたか/ボットの鬼が次に声を出すまで
## 鬼がこのラウンドでかけられる牛乳の残り
var milk_left: int = 0
## ボットの鬼: 牛乳をかける席と、かけてよくなる角度(-1 = かけない)/落とすときに落とす相手にかけるか
var _bot_milk_seat: int = -1
var _bot_milk_after: float = 0.0
var _bot_milk_at_drop: bool = false
## このラウンドが始まったときの点数(お手つきで抜けた人は、ここに戻す = そのラウンド0点)
var _round_base_scores: Dictionary = {}

## 床に落ちているバナナの皮 [{"pos": Vector3, "sender": id}]
## 追いかけっこのコースの障害物: [{"id", "angle", "lane", "kind", "sender"}]
## kind: "bucket"(バケツ)/"chair"(椅子)/"desk"(机)/"banana"(バナナの皮。ぶつかると消える)。どれも左右に動いてよける
var obstacles: Array = []
## 鬼が最後の1周に入ったことを知らせたか(音の合図のため。ルールには関係しない)
var _last_lap_told: bool = false
## 追う人が輪の上をどこまで進んだか(oni_angle と同じく、周を重ねて増えていく角度)。
## 列がちがっても、鬼に追いついた・追い越したらタッチにするため
var chaser_progress: float = 0.0
## 停電イベント: 停電するラウンド(1試合に1回。2〜4ラウンド目のどれか。-1 = なし)と、いま停電中か。
## 停電は見た目だけのイベント(ルールは変わらない)。追いかけっこが始まったら電気がつく
var blackout_round: int = -1
## 1試合に1回のイベント: この試合のイベントと、起きるラウンド(GameConfig.EVENTS_BY_STAGE)。
## 停電と雷は blackout_round のしくみで起きる。ほかは鬼が少し歩いたところで _start_event
var event_kind := ""
var event_round := -1
## 前の試合のイベント(同じイベントが2試合続けて起きにくいように。試合をまたいで残す)
var last_event_kind := ""
## 起きたイベントの記録 [{"round", "kind"}](称号などに使う)
var event_log: Array = []
## 先生の見回りの残り秒(この間はだれも言葉を送れない)/突風の残り秒(画面が見えにくい)/
## チャイム(このラウンドの鬼が速い)/カモメが貝がらを置いた席(-1 ならなし。貝がらは落とし物ではない)
var teacher_left := 0.0
## 先生の見回り(鬼が TEACHER_PATROL_LAPS 周するあいだ)。teacher_write_left > 0 の間は先生がよそ見(出席簿に書いている)で、言葉を送れる
var teacher_on := false
var teacher_write_left := 0.0
var _teacher_end_angle := INF
var _teacher_breaks: Array = []
var gust_left := 0.0
var chime_on := false
var shell_seat := -1
var _event_angle := INF
## いたずらっ子!: このラウンドで書き換えが起きるか・残りの回数・書き換えられた人・最後に書き換えたときの鬼の角度・書き換えの記録
## prank_log: [{"sender", "target", "orig", "flipped"}](投票のあとのネタばらし・称号に使う)
var prank_on := false
var prank_left := 0
var _pranked: Array = []
var _last_prank_angle := -INF
var prank_log: Array = []
## ネタばらしの回想(いたずらっ子は何を書きかえた?!)を見せている間(ルールを動かす人が「次へ」で始め、終わったら次のラウンドへ)
var prank_reveal_on := false
## オンライン: ネタばらしで、ホストが今どの件を見せているか(ホストが「次へ」を押すたびに増える。参加者の画面はこれに合わせて進む)
var reveal_step := 0
## オンライン: 試合の終わりの演出(試合終了 → 表彰台 → 称号 → 記念写真)で、ホストが進めた場面の番号(TitleReveal.pos)。参加者の画面はこれに合わせて進む
var ending_step := 0
## あまのじゃく!: 始まってからラウンドの終わりまで true(この間に送ったスタンプは逆の意味で届く)
var amano_on := false
## 試合が終わったあとの「次の舞台」(ルーム主が記念写真の画面で選ぶ。"" = まだ選んでいない / "random" = おまかせ)
var next_stage := ""
## 蜃気楼!: 起きている間か・本物が見える人(鬼以外から少し。ホストだけが全員分を知る。参加者には自分のことだけ)・
## ニセの場所の席と、鬼がそこを通る角度(この角度を過ぎたらニセが現れる)・現れたニセの席・始まり/終わりの鬼の角度・
## 終わった(true になったら、本物が全員に見える。ニセはすっと消える)
var mirage_on := false
var mirage_true: Array = []
var _mirage_plan: Array = []
## ニセの場所の数(本物が先に落ちたときに、残りを出し直すため)
var _mirage_spots := 0
## ニセが現れてよいいちばん早い角度(蜃気楼が始まってから MIRAGE_FAKE_AFTER_LAPS 周)
var _mirage_fake_earliest := 0.0
## ニセを信じてお手つきした人(蜃気楼が晴れた。-1 = 晴れていない)
var mirage_cleared_by := -1
var mirage_fakes_shown: Array = []
var _mirage_end_angle := INF
var mirage_done := false
## 蜃気楼のネタばらし用(勝敗が出たあとに全員へ): 本物が見えていた人・ニセの場所の席の人
var mirage_true_shown: Array = []
var mirage_fake_people: Array = []
## 蜃気楼のネタばらし(再現VTR)で再現するための記録: {"start", "end", "fakes": [{"seat", "angle"}], "real": {"seat", "angle"} か {},
##   "stamps": [{"sender", "target", "kind", "angle", "sender_name", "sender_oni"}], "cleared": {"actor", "seat", "angle", "name"} か {}}
var mirage_replay: Dictionary = {}
## 砂のお城の大きさ(1 = はじめ。抱えて走ると砂がこぼれて小さくなり、転ぶと崩れてもっと小さくなる)
var castle_size := 1.0
## 投票の「証拠」: このラウンドで落とされた人と、お手つきになった人(大事な人)
var round_dropped_on := -1
var round_otetsuki: Array = []
## 投票の証拠に使う記録: 落とした時刻・落とされた人が振り向いて見つけた時刻(ラウンドの始めからの秒。-1 = 見つけていない)・
## お手つきした瞬間に頭の上に届いていた言葉(id -> [{"sender", "kind"}])。言葉の記録にも送った時刻 "t" を入れる
var round_drop_t := -1.0
var round_found_t := -1.0
var round_otetsuki_seen := {}
## ラウンドの始めの席の並び(席の番号 -> その席の人の id)。投票の画面で、全員を自分の席に戻して場面を再現するのに使う
var round_lineup: Array = []
## 夜の教室: 雷で明るい残りの秒数(0 なら暗いまま)
var lightning_left: float = 0.0
var blackout: bool = false
var _blackout_angle: float = INF
## 停電が終わる鬼の角度(停電してから鬼が BLACKOUT_LAPS 周歩いたら、電気がつく)
var _blackout_end_angle: float = INF
var _next_obstacle_id: int = 0

## 席の数(この試合。鬼は別に1人)
var seat_count: int = GameConfig.SEAT_COUNT
## 宣伝用の動画のための、ボットの名前(ボット1〜の順。空ならふつうの名前。開発用)
var custom_bot_names: Array = []
## オンラインの試合か(最初の鬼は人から選ぶ。次からは、ボットでも負けた人が鬼)
var humans_only_oni: bool = false
## ラウンドを始めるたびに1つ増える(ホスト以外の画面が、見た目を作り直す合図)
var round_serial: int = 0

## 試合: 今のラウンド(0 から)、点数(id -> 点)、試合が終わったか
var round_index: int = 0
## 1試合のラウンド数(GameConfig.ROUNDS_CHOICES のどれか。ひとりなら準備画面、オンラインならホストが選ぶ)
var rounds_per_match: int = GameConfig.ROUNDS_PER_MATCH
## ラウンドごとの落とし物の番号(Items の順。0〜4)。5ラウンドなら 0,1,2,3,4。
## 3ラウンドなら 0 と、1〜4 から2つ(軽い順)。毎試合ちがう落とし物になるように
var item_slots: Array = []
## 試合が終わったあとの画面で選ぶ「次の試合のラウンド数」(0 = まだ選んでいない)と、
## 「鬼やりたい!🙋」を押している人(登場人物の id。名札に🙋を出す。ホストが決めて送る)
var next_rounds := 0
var oni_wants: Array = []
## テストの試合(テストメニュー/URL の ?test=。GameConfig.TEST_MENU_ENABLED のときだけ)。
## test_event: 1ラウンド目に必ず起こすイベント("blackout"/"teacher"/"prankster"/"mirage"/"none")。
## test_role: 自分の役("" おまかせ/"oni"/"minion"/"normal")。test_mirage: 蜃気楼で自分が "" おまかせ/"real" 本物/"fake" 蜃気楼チーム。
## テストの試合の結果は、称号の記録(title_recent など)に入れない
var test_mode := false
var test_event := ""
var test_role := ""
var test_mirage := ""
var _test_me := -1
## 舞台("classroom" / "beach")。試合の前に決める(試合の途中では変えない)
var stage: String = "classroom"
var scores: Dictionary = {}
var match_over: bool = false
var _round_start_lineup: Array = []
var _round_start_oni: int = -1

## いま表示中のスタンプ。受け取った人の id -> 届いた順の配列(STAMP_SLOTS 個まで)
## [{"kind", "sender", "sender_role", "born_angle", "truthful", "looked", "scorable", "credited"}]
var active_stamps: Dictionary = {}

## 鬼の手下(このラウンド。8人のときは2人になることがある)。本人以外には勝敗が出るまで知らせない
## (ホストは snapshot(見る人) で、ほかの人の分からは消して送る)。手下どうしもお互いを知らない
var minion_ids: Array = []
## 1人目の手下(いなければ -1)。古い呼び出しのため。代入すると手下はその1人になる
var minion_id: int:
	get:
		return minion_ids[0] if not minion_ids.is_empty() else -1
	set(v):
		minion_ids = [v] if v >= 0 else []
## このラウンドの手下の人数(鬼だけが知る。ほかの人には勝敗が出るまで -1)
var minion_count: int = 0
## 手下を当てる投票(勝敗が出たあと、教室のまま):
## 勝ち負けの演出の残り(この間は投票前)/ 受けつけ中か / 始まってからの秒数 / だれがだれに投票したか(入れ直せる)/
## 発表の演出の残り(-1 = まだ発表していない / 0 = 演出が終わり、ルーム主の「次へ」を待っている)
var vote_wait: float = 0.0
var voting_open: bool = false
var vote_elapsed: float = 0.0
var votes: Dictionary = {}
var reveal_left: float = -1.0
## このラウンドで、人ごとの嘘のスタンプの数(ボットが投票の参考にする)
var lie_counts: Dictionary = {}
## チュートリアル: ボットの鬼は台本どおりに歩く(気まぐれに止まらない・ニセの音を出さない・牛乳をかけない)
var scripted := false
## 試合中の出来事の回数(称号のため。ホストだけが数える)。id -> {出来事: 回数}。出来事の名前は Titles.LIST
var match_stats: Dictionary = {}
## 試合の最後の称号(試合が終わったら決まる)。発表する順の配列(最大3つ。空もある)。Titles.decide
var titles: Array = []
## 称号の記録(同じルームで続けて遊ぶとき、同じ称号ばかりにならないように。試合をまたいで残す)
## title_recent: 直近の試合の称号(新しい順)/title_counts: 称号ごとの出た回数/title_last_by_name: 名前 -> 直前の試合の称号
var title_recent: Array = []
var title_counts: Dictionary = {}
var title_last_by_name: Dictionary = {}
## 称号のための時計(ラウンドが始まってからの秒数・試合の秒数)と、ラウンド・追いかけっこの中の出来事
var _round_time := 0.0
var _match_clock := 0.0
var _last_fake_clock := -1000.0
var _chase_slips := {}
var _drop_in_blackout := false
var _drop_mona := false
## 人ごとの、自分で決めたスタンプの言葉(id -> {種類: 言葉})。ない人・ない種類は初期の言葉
var stamp_words: Dictionary = {}
## 人ごとの言語(id -> "ja" / "en")。自作の言葉は、受け取った人と言語が同じときだけ出す
var stamp_langs: Dictionary = {}
## スタンプの言葉の選び方(id -> {kind: セットの何番目か})。試合の初めに決まり、試合の間は変わらない
var stamp_picks: Dictionary = {}
## このラウンドに届いたスタンプの記録(見逃しの答え合わせに使う): [{"sender", "target", "kind", "truthful"}]
var stamp_log: Array = []
## 前のラウンドの手下(発表ずみなので、全員が知っている。ボットの信用に使う)
var last_minion_ids: Array = []
var last_minion_id: int:
	get:
		return last_minion_ids[0] if not last_minion_ids.is_empty() else -1
	set(v):
		last_minion_ids = [v] if v >= 0 else []

## 表示側へのお知らせ(Dictionary の配列)
var events: Array = []

var rng := RandomNumberGenerator.new()


## 新しい試合を始める(ラウンド1から)。seed を指定すると毎回同じ展開になる(テスト用)。
## player_is_oni = true なら、この画面のプレイヤーが最初の鬼になる。
## seats: 席の数(鬼は別に1人。8人で遊ぶなら7、5人なら4)
## me_name / me_color: この画面のプレイヤーの名前と体の色(色の a が 0 なら決まった色)
func start_match(seed_value: int = -1, player_is_oni: bool = false, seats: int = GameConfig.SEAT_COUNT,
		me_name: String = "あなた", me_color: Color = Color(0, 0, 0, 0), me_acc: Dictionary = {}) -> void:
	var me := seats if player_is_oni else 0
	_test_me = me
	var colors := {}
	if me_color.a > 0.0:
		colors[me] = me_color
	start_match_custom(seed_value, [me], me if player_is_oni else seats, {me: me_name}, false, seats, colors, {me: me_acc})
	local_player_id = me


## 宣伝用のボットの名前(i 番目のボット。決めていなければ "")。1つでも決めてあれば、空いている枠には
## GameConfig.BOT_SPARE_NAMES から、決めてある名前と重ならない短い英語の名前を順に入れる(「ボット9」にしない)
func _custom_bot_name(i: int) -> String:
	var any := false
	for n in custom_bot_names:
		if str(n) != "":
			any = true
	if not any:
		return ""
	if i < custom_bot_names.size() and str(custom_bot_names[i]) != "":
		return str(custom_bot_names[i])
	var taken := {}
	for n in custom_bot_names:
		taken[str(n).to_lower()] = true
	var k := 0
	for j in i:
		if j >= custom_bot_names.size() or str(custom_bot_names[j]) == "":
			k += 1
	for n in GameConfig.BOT_SPARE_NAMES:
		if taken.has(str(n)):
			continue
		if k == 0:
			return str(n)
		k -= 1
	return ""


## 人とボットの組み合わせを決めて、新しい試合を始める(オンライン対戦のホストが使う)。
## human_ids: 人が操作する登場人物の id(0〜SEAT_COUNT)/first_oni: 最初の鬼の id/
## names: id -> 表示名(書かれていない人はボット名)/humans_only_oni: 鬼は人だけにする/
## colors: id -> 体の色(人が選んだ色。書かれていない人は決まった色から、人の色と重ならないように)
func start_match_custom(seed_value: int, human_ids: Array, first_oni: int, names: Dictionary, humans_only: bool,
		seats: int = GameConfig.SEAT_COUNT, colors: Dictionary = {}, accessories: Dictionary = {}) -> void:
	seat_count = seats
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		# (Web 版では randomize() が毎回同じような値になることがあり、手下などが毎回同じになっていた。
		#  OS の安全な乱数(Web では crypto.getRandomValues)と時刻を合わせて作る)
		rng.seed = fresh_seed()
	print("match seed: %d" % rng.seed)
	_minion_times = {}
	_prev_minions = []
	_init_seats()
	humans_only_oni = humans_only

	var palette := [
		Color(0.95, 0.55, 0.25),
		Color(0.35, 0.65, 0.95),
		Color(0.45, 0.8, 0.45),
		Color(0.9, 0.8, 0.3),
		Color(0.75, 0.5, 0.9),
		Color(0.85, 0.2, 0.2),
		Color(0.3, 0.8, 0.8),
		Color(0.6, 0.45, 0.3),
		Color(0.95, 0.6, 0.75),
		Color(0.4, 0.45, 0.7),
	]
	# 登場人物は試合のあいだ同じ。席に SEAT_COUNT 人、鬼が1人(id は 0〜SEAT_COUNT)
	actors.clear()
	var bot_no := 1
	# 人が選んだ色に近い色は、ほかの人には使わない
	var free_colors := []
	for c in palette:
		var taken := false
		for k in colors:
			var mine: Color = colors[k]
			if Vector3(c.r - mine.r, c.g - mine.g, c.b - mine.b).length() < 0.25:
				taken = true
		if not taken:
			free_colors.append(c)
	if free_colors.is_empty():
		free_colors = palette.duplicate()
	var next_color := 0
	for i in seat_count + 1:
		var actor := Actor.new()
		actor.id = i
		actor.is_bot = not (i in human_ids)
		if names.has(i):
			actor.display_name = names[i]
		else:
			# ボットには性格をつけて、名前の横に出す
			actor.personality = Personalities.ALL[rng.randi_range(0, Personalities.ALL.size() - 1)]
			actor.display_name = "ボット%d(%s)" % [bot_no, Personalities.label(actor.personality)]
			# 宣伝用: 名前を決めてあるボットは、その名前(性格は同じように決まり、動きはふつうのボット)
			var custom := _custom_bot_name(bot_no - 1)
			if custom != "":
				actor.display_name = custom
			bot_no += 1
		actor.accessories = Accessories.clean(accessories.get(i, {}))
		# スタンプの言葉はランダム(人の分は、あとで main がその人の選び方に置きかえる)
		stamp_picks[i] = Texts.random_pick(rng)
		if colors.has(i):
			actor.color = colors[i]
		else:
			actor.color = free_colors[next_color % free_colors.size()]
			next_color += 1
		actors.append(actor)
	scores = {}
	for a in actors:
		scores[a.id] = 0
	match_stats = {}
	titles = []
	round_index = 0
	rounds_per_match = clean_rounds(rounds_per_match)
	item_slots = _pick_item_slots(rounds_per_match)
	next_rounds = 0
	match_over = false
	ending_step = 0
	last_minion_id = -1
	# 停電するラウンドを決めておく(2〜4ラウンド目のどれか1回)
	_choose_event()
	var lineup := []
	for i in seat_count + 1:
		if i != first_oni:
			lineup.append(i)
	if is_night():
		# 夜の教室: 席はラウンドごとにランダム(明るい席・暗い席)
		_shuffle(lineup)
	_begin_round(lineup, first_oni)


func _init_seats() -> void:
	seat_positions.clear()
	seat_yaws.clear()
	for i in seat_count:
		var a := seat_angle(i)
		seat_positions.append(_ring_point(a, GameConfig.RING_RADIUS))
		# 輪の中心を向く向き(-Z が正面なので、角度 a がそのまま中心向き)
		seat_yaws.append(a)


## ラウンド数を正しい値にする(1〜Items の数。テストでは1ラウンドもある)
static func clean_rounds(n: int) -> int:
	return clampi(n, 1, Items.WEIGHTS.size())


## ラウンドごとの落とし物を決める: ラウンド数が落とし物の数と同じなら全部を順に。
## 少ないときは、最初は1番軽いもの、あとは残りからランダムに選んで軽い順(重さは試合が進むほど重くなる)
func _pick_item_slots(n: int) -> Array:
	var total := Items.WEIGHTS.size()
	if n >= total:
		return range(total)
	var rest := range(1, total)
	_shuffle(rest)
	var pick := rest.slice(0, n - 1)
	pick.sort()
	return [0] + pick


## 今のラウンドの落とし物の番号(Items の順)
func item_index() -> int:
	if round_index >= 0 and round_index < item_slots.size():
		return int(item_slots[round_index])
	return clampi(round_index, 0, Items.WEIGHTS.size() - 1)


## 互換用: 新しい試合を始める
func start_round(seed_value: int = -1, player_is_oni: bool = false) -> void:
	start_match(seed_value, player_is_oni)


## 最終ラウンドか(このラウンドで入る点数は FINAL_ROUND_MULT 倍)
func is_final_round() -> bool:
	return round_index == rounds_per_match - 1


## このラウンドで入る点数の倍率(最終ラウンドは FINAL_ROUND_MULT 倍。プラスもマイナスも)
func score_mult() -> int:
	return GameConfig.FINAL_ROUND_MULT if is_final_round() else 1


## 勝敗が出たあと、次のラウンドへ。負けた人が次の鬼になる。
## 最後のラウンドのあとなら試合終了(match_over)。戻り値: 次のラウンドが始まったら true
func next_round() -> bool:
	if phase != Phase.RESULT or match_over:
		return false
	# 投票中なら、ここで締めきる(投票した分は点になる)
	close_vote()
	if round_index + 1 >= rounds_per_match:
		match_over = true
		var ids := []
		for a in actors:
			ids.append(a.id)
		var last_by := {}
		for a in actors:
			if title_last_by_name.has(a.display_name):
				last_by[a.id] = title_last_by_name[a.display_name]
		titles = Titles.decide(match_stats, ids, stage, rng,
				{"recent": title_recent, "counts": title_counts, "last_by_actor": last_by})
		if test_mode:
			# テストの試合は、称号の記録に入れない
			events.append({"type": "match_over", "scores": scores.duplicate(), "titles": titles.duplicate(true)})
			return false
		# 記録を更新する
		var names := []
		title_last_by_name = {}
		for t in titles:
			names.append(t["title"])
			title_counts[t["title"]] = int(title_counts.get(t["title"], 0)) + 1
			var who := get_actor(int(t["id"]))
			if who:
				title_last_by_name[who.display_name] = t["title"]
		title_recent.push_front(names)
		while title_recent.size() > Titles.RECENT_MATCHES:
			title_recent.pop_back()
		events.append({"type": "match_over", "scores": scores.duplicate(), "titles": titles.duplicate(true)})
		return false
	var seats := _lineup_after_result()
	round_index += 1
	if is_night():
		# 夜の教室: 明るい席・暗い席が同じ人にならないように、席はラウンドごとにランダム
		var ids: Array = seats[0]
		_shuffle(ids)
	_begin_round(seats[0], seats[1])
	return true


## 今のラウンドを、同じ並びのまま最初からやり直す
func restart_round() -> void:
	_begin_round(_round_start_lineup.duplicate(), _round_start_oni)


## 今のラウンドの落とし物の名前と重さ(0〜1)
func item_name() -> String:
	return Items.name_of(item_index(), stage)


func item_weight() -> float:
	# 砂のお城は、小さくなるほど軽い
	if is_castle_round():
		return Items.weight_of(item_index()) * lerpf(0.5, 1.0, castle_size)
	return Items.weight_of(item_index())


## 海辺の砂のお城のラウンドか
func is_castle_round() -> bool:
	return stage == "beach" and item_index() == 3


## 配列を、この試合の乱数で並べかえる(同じ種なら同じ並び)
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## 勝敗のあとの並び: [席ごとの id の配列, 次の鬼の id]
func _lineup_after_result() -> Array:
	var seat_ids := []
	seat_ids.resize(seat_count)
	for a in actors:
		if a.role == Role.SEATED and a.seat_index >= 0:
			seat_ids[a.seat_index] = a.id
		elif a.role == Role.OUT and a.home_seat >= 0:
			# お手つきで抜けた人は、もとの席に戻る
			seat_ids[a.home_seat] = a.id
	var next_oni: int = result["loser"]
	match result["reason"]:
		"touched":
			# 鬼が負け: 追いかけた人は自分の席に戻る。鬼はそのまま
			seat_ids[vacant_seat] = chaser_id
		"sat":
			# 鬼はもう空いた席に座っている。追いかけた人が次の鬼
			pass
		"missed":
			# 気づかなかった人が鬼になり、鬼がその席に入る
			seat_ids[drop_target_seat] = oni_id
		"all_out":
			# 全員お手つきで抜けた: 鬼はそのまま
			next_oni = oni_id
	# 負けた人が次の鬼(オンラインでも、ボットが負けたらそのボットが鬼。ボットの鬼はホストが動かす)
	return [seat_ids, next_oni]


## seat_ids[i] の人を席 i に座らせ、oni を鬼にしてラウンドを始める
## ランダムの元(シード)を新しく作る: OS の安全な乱数 8 バイト + 時刻
static func fresh_seed() -> int:
	var b := Crypto.new().generate_random_bytes(8)
	var v := 0
	for i in b.size():
		v = (v << 8) | int(b[i])
	v ^= Time.get_ticks_usec() * 2654435761
	v ^= int(Time.get_unix_time_from_system() * 1000000.0)
	return absi(v) if v != 0 else 1


## この試合で手下になった回数(id -> 回数)と、前のラウンドの手下
var _minion_times := {}
var _prev_minions: Array = []


## 手下を選ぶ: 同じ試合の中でなるべく全員に順番が回るように、まだ手下になっていない(回数の少ない)人から。
## 前のラウンドの手下は、ほかに選べる人がいるかぎり選ばない
func _pick_minions(seat_ids: Array, count: int) -> Array:
	var picks := []
	var pool := seat_ids.duplicate()
	for k in count:
		if pool.is_empty():
			break
		var cands := []
		var fresh := pool.filter(func(x): return not (x in _prev_minions))
		var base: Array = fresh if not fresh.is_empty() else pool
		var least := 1 << 30
		for id in base:
			least = mini(least, int(_minion_times.get(id, 0)))
		for id in base:
			if int(_minion_times.get(id, 0)) == least:
				cands.append(id)
		var pick: int = cands[rng.randi_range(0, cands.size() - 1)]
		pool.erase(pick)
		picks.append(pick)
		_minion_times[pick] = int(_minion_times.get(pick, 0)) + 1
	_prev_minions = picks.duplicate()
	return picks


func _begin_round(seat_ids: Array, oni: int) -> void:
	events.clear()
	_round_time = 0.0
	_chase_slips = {}
	round_dropped_on = -1
	round_otetsuki = []
	round_drop_t = -1.0
	round_found_t = -1.0
	round_otetsuki_seen = {}
	_drop_in_blackout = false
	_drop_mona = false
	round_serial += 1
	_round_start_lineup = seat_ids.duplicate()
	round_lineup = seat_ids.duplicate()
	_round_start_oni = oni
	for a in actors:
		a.looking_back = false
		a.move_dir = Vector3.ZERO
		a.stamps_left = GameConfig.STAMPS_PER_ROUND
		a.bananas_left = GameConfig.BANANAS_PER_ROUND
		a.looks_left = GameConfig.LOOKS_PER_ROUND
		a.looks_used = 0
		a.stamped_targets = []
		a.slip_left = 0.0
		a.home_seat = -1
		a.milk_angle = INF
	for i in seat_ids.size():
		_sit(get_actor(seat_ids[i]), i)
	oni_id = oni
	var oni_actor := get_actor(oni)
	oni_actor.role = Role.ONI
	# 鬼はスタンプを受け取らない役: 鬼になった人が受け取っていたスタンプは消す(座る人にもどったら、空から始まる)
	_drop_received(oni)
	# 鬼を人が操作しているか(ボットの鬼は自動で歩いて落とす)
	oni_is_player = not oni_actor.is_bot

	# 鬼は席と席の間から歩きはじめる
	oni_angle = seat_angle(0) + TAU / (seat_count * 2)
	oni_start_angle = oni_angle
	oni_radius = GameConfig.ONI_WALK_RADIUS
	oni_max_angle = oni_angle
	_oni_back_hold = 0.0
	_place_on_walk_ring(oni_actor, oni_angle)

	phase = Phase.WALKING
	handkerchief_on_floor = false
	oni_pause_left = 0.0
	seat_pass_age.clear()
	for i in seat_count:
		seat_pass_age.append(INF)
	chaser_id = -1
	vacant_seat = -1
	oni_entering = false
	result = {}
	active_stamps = {}
	obstacles = []
	milk_left = GameConfig.MILK_PER_ROUND
	_round_base_scores = scores.duplicate()
	# 停電するラウンドなら、鬼が歩きはじめてから少しして、とつぜん停電する
	blackout = false
	lightning_left = 0.0
	_blackout_angle = INF
	if round_index == blackout_round:
		_blackout_angle = oni_angle + TAU * rng.randf_range(GameConfig.BLACKOUT_START_LAPS_MIN, GameConfig.BLACKOUT_START_LAPS_MAX)
	# ほかのイベント(先生の見回り・突風・チャイム・カモメ)も、鬼が少し歩いたところで起きる
	teacher_left = 0.0
	teacher_on = false
	teacher_write_left = 0.0
	_teacher_end_angle = INF
	_teacher_breaks = []
	gust_left = 0.0
	castle_size = 1.0
	chime_on = false
	shell_seat = -1
	_event_angle = INF
	prank_on = false
	prank_left = 0
	_pranked = []
	_last_prank_angle = -INF
	prank_log = []
	prank_reveal_on = false
	reveal_step = 0
	amano_on = false
	mirage_on = false
	mirage_true = []
	_mirage_plan = []
	_mirage_spots = 0
	mirage_cleared_by = -1
	mirage_fakes_shown = []
	_mirage_end_angle = INF
	mirage_done = false
	mirage_true_shown = []
	mirage_fake_people = []
	mirage_replay = {}
	if round_index == event_round and not (event_kind in ["blackout", "lightning", "mirage"]):
		_event_angle = oni_angle + TAU * rng.randf_range(GameConfig.BLACKOUT_START_LAPS_MIN, GameConfig.BLACKOUT_START_LAPS_MAX)
		if event_kind == "amanojaku":
			# (あまのじゃくは、ラウンドの後半にあまのじゃくの時間が残るように早めに)
			_event_angle = oni_angle + TAU * rng.randf_range(GameConfig.AMANO_START_LAPS_MIN, GameConfig.AMANO_START_LAPS_MAX)
	var step := TAU / seat_count
	next_seat_crossing = ceilf(oni_angle / step) * step
	if oni_is_player:
		# 人が鬼のときは、いつ誰に落とすかは本人が決める
		drop_target_seat = -1
		drop_angle = INF
	else:
		_plan_drop()
		_plan_bot_milk()
	events.append({"type": "round_start", "round": round_index, "item": item_name()})
	# 蜃気楼は、落とす前に始める(鬼が歩き出したらすぐ)
	if round_index == event_round and event_kind == "mirage":
		_start_mirage()
	_stat(oni, "oni_rounds")
	# 座っている人(ボットも)から手下を選ぶ。8人のときは、ときどき2人。本人にだけ知らせる(手下どうしも知らない)
	var count := 1
	if seat_count >= GameConfig.MINION_TWO_MIN_SEATS and rng.randf() < GameConfig.MINION_TWO_CHANCE:
		count = 2
	minion_ids = _pick_minions(seat_ids, count)
	if test_mode and round_index == 0 and _test_me >= 0 and _test_me in seat_ids:
		# テスト: 自分の役を「手下」「ふつう」にする
		if test_role == "minion" and not (_test_me in minion_ids):
			minion_ids[0] = _test_me
		elif test_role == "normal" and _test_me in minion_ids:
			var others := seat_ids.filter(func(x): return x != _test_me and not (x in minion_ids))
			if not others.is_empty():
				minion_ids[minion_ids.find(_test_me)] = others[rng.randi_range(0, others.size() - 1)]
		_prev_minions = minion_ids.duplicate()
	minion_count = count
	for m in minion_ids:
		events.append({"type": "minion", "actor": m, "private_to": m})
	# 鬼には、手下の人数だけ知らせる(だれかは知らない)
	events.append({"type": "minion_count", "count": count, "private_to": oni})
	voting_open = false
	vote_wait = 0.0
	vote_elapsed = 0.0
	reveal_left = -1.0
	votes = {}
	lie_counts = {}
	stamp_log = []


## 時間を delta 秒すすめる。
func tick(delta: float) -> void:
	_match_clock += delta
	if phase == Phase.WALKING or phase == Phase.DROPPED:
		_round_time += delta
	_tick_vote(delta)
	_tick_stamps(delta)
	for i in seat_pass_age.size():
		seat_pass_age[i] += delta
	if lightning_left > 0.0:
		lightning_left = maxf(lightning_left - delta, 0.0)
	teacher_left = maxf(teacher_left - delta, 0.0)
	_tick_teacher(delta)
	gust_left = maxf(gust_left - delta, 0.0)
	if (phase == Phase.WALKING or phase == Phase.DROPPED) and oni_angle >= _event_angle:
		_event_angle = INF
		_start_event(event_kind)
	_tick_mirage()
	if is_night() and (phase == Phase.WALKING or phase == Phase.DROPPED) and oni_angle >= _blackout_angle:
		# 夜の教室は停電の代わりに雷: 一瞬だけ部屋全体が明るくなり、暗い席のうしろも見える
		_blackout_angle = INF
		lightning_left = GameConfig.LIGHTNING_TIME
		events.append({"type": "lightning"})
		event_log.append({"round": round_index, "kind": "lightning"})
	elif not blackout and (phase == Phase.WALKING or phase == Phase.DROPPED) and oni_angle >= _blackout_angle:
		_blackout_angle = INF
		blackout = true
		_blackout_end_angle = oni_angle + TAU * GameConfig.BLACKOUT_LAPS
		events.append({"type": "blackout"})
		event_log.append({"round": round_index, "kind": "blackout"})
	elif blackout and oni_angle >= _blackout_end_angle:
		# 鬼が1周したら、電気がつく
		_lights_on()
	match phase:
		Phase.WALKING, Phase.DROPPED:
			_tick_walking(delta)
		Phase.CHASE:
			_tick_chase(delta)


func _tick_walking(delta: float) -> void:
	if oni_pause_left > 0.0:
		oni_pause_left -= delta
		return

	var oni := get_actor(oni_id)
	oni_angle += _oni_walk_speed(oni, delta) / GameConfig.ONI_WALK_RADIUS * delta
	# 後ろに戻れるのは、いちばん進んだ地点から ONI_BACK_LIMIT メートル(3歩分)まで
	oni_angle = maxf(oni_angle, oni_max_angle - GameConfig.ONI_BACK_LIMIT / GameConfig.ONI_WALK_RADIUS)
	oni_max_angle = maxf(oni_max_angle, oni_angle)
	if oni_is_player and phase == Phase.WALKING and drop_angle == INF \
			and oni_angle - oni_start_angle >= GameConfig.ONI_MAX_LAPS_BEFORE_DROP * TAU \
			and get_actor_at_seat(_seat_at_angle(next_seat_crossing)) != null:
		# 何周しても落とさない: 次の席の後ろで自動的に落とす
		drop_angle = next_seat_crossing
		drop_target_seat = _seat_at_angle(next_seat_crossing)
		events.append({"type": "auto_drop", "seat": drop_target_seat})
	if oni_angle >= next_seat_crossing:
		# ちょうど席の真後ろで止まれるように位置をそろえる
		oni_angle = next_seat_crossing
		next_seat_crossing += TAU / seat_count
		_on_pass_behind_seat()
	_place_on_walk_ring(oni, oni_angle)


# --- 命令(プレイヤーの入力やボットから呼ばれる) ---

## 振り向く/前を向く。振り向いた瞬間に、後ろにハンカチがあるかを判定する。
func set_looking_back(actor_id: int, value: bool) -> void:
	var a := get_actor(actor_id)
	if a == null or a.role != Role.SEATED or a.looking_back == value:
		return
	var judged := phase == Phase.WALKING or phase == Phase.DROPPED
	if value and judged:
		# 振り向ける回数には限りがある
		if a.looks_left <= 0:
			events.append({"type": "no_looks", "actor": actor_id})
			return
		a.looks_left -= 1
		a.looks_used += 1
		_stat(actor_id, "looks")
	a.looking_back = value
	# 追いかけっこ中・勝敗が出た後は、振り向いて見物してもお手つきにならない
	if not value or not judged:
		return
	var shown: Array = active_stamps.get(actor_id, [])
	for st in shown:
		# スタンプが出ている間に振り向いた(「まだ平気」は、教えるのもだますのも失敗)
		st["looked"] = true
	if has_handkerchief_behind(a):
		events.append({"type": "found", "actor": actor_id})
		if actor_id == round_dropped_on and round_found_t < 0.0:
			round_found_t = _round_time
		_count_found(actor_id)
		_count_instinct(actor_id)
		# 本当の「落ちてる!」などで振り向けた: 教えた人に点
		for st in shown:
			if st["scorable"] and not st.get("prank", false) and Stamps.says_look(st["kind"]) and st["truthful"] and not st["credited"]:
				st["credited"] = true
				_award_help(st, actor_id)
	else:
		# 外れの振り向き: 減点はしない。回数だけ数える(表情と、だました人の点数に使う)
		a.otetsuki_count += 1
		_stat(actor_id, "otetsuki")
		if not (actor_id in round_otetsuki):
			round_otetsuki.append(actor_id)
			# (振り向いた瞬間に頭の上に届いていた言葉を、投票の画面で再現するために覚えておく)
			var seen := []
			for st in shown:
				seen.append({"sender": st["sender"], "kind": st["kind"], "amano": st.get("amano", false),
						"sender_name": st.get("sender_name", ""), "sender_oni": st.get("sender_oni", false)})
			round_otetsuki_seen[actor_id] = seen
		if shell_seat >= 0 and shell_seat == a.seat_index:
			# カモメの貝がらにだまされた
			_stat(actor_id, "gull_fooled")
		if blackout or dark_hides(a.seat_index):
			_stat(actor_id, "otetsuki_dark")
		# 早とちり: ラウンドが始まってすぐのお手つき
		if _round_time <= Titles.EARLY_SECONDS:
			_stat(actor_id, "early_otetsuki")
			_stat_min(actor_id, "early_sec", maxi(1, ceili(_round_time)))
		# 「落ちてる」を2人以上から受け取って振り向いたのに、何もなかった
		var look_senders := {}
		for st in shown:
			if st["kind"] == Stamps.DROPPED:
				look_senders[st["sender"]] = true
		if look_senders.size() >= 2:
			_stat(actor_id, "trusted_wrong")
		# 鬼のフェイクの音にだまされた
		if _match_clock - _last_fake_clock <= Titles.FAKE_WINDOW:
			_stat(oni_id, "fake_hits")
		events.append({
			"type": "otetsuki",
			"actor": actor_id,
			"count": a.otetsuki_count,
		})
		# 嘘の「落ちてる!」などにだまされて振り向いた: 送った人に点
		for st in shown:
			if st["scorable"] and not st.get("prank", false) and Stamps.says_look(st["kind"]) and not st["truthful"] and not st["credited"]:
				st["credited"] = true
				_award_deceive(st, actor_id)
			# いたずらっ子に書き換えられた言葉のせいで振り向いた: 送った人は「いたずらっ子の被害者」
			if st.get("prank", false) and Stamps.says_look(st["kind"]):
				_stat(st["sender"], "prank_victim")
				_set_words(int(st["sender"]), "prank_words", [sender_word(int(st["sender"]), str(st["orig"])), sender_word(int(st["sender"]), str(st["kind"]))])
			# 蜃気楼を信じた言葉で振り向いた
			if st.get("mirage", false):
				_stat(actor_id, "mirage_fooled")
		# ニセの席の人が振り向いてお手つき: 蜃気楼が晴れる(ニセは蜃気楼チームにしか見えないが、その席の人が
		#  真実チームでも、まわりの「落ちてる!」= ニセを信じて振り向いたので晴れる。前は真実チームの人だと晴れなかった)
		var clears := mirage_on and not mirage_done and a.seat_index in mirage_fakes_shown
		var clear_seat := a.seat_index
		# 1回でもお手つきしたら、輪から抜けて真ん中で体育座り(このラウンドは0点)
		_go_out(a)
		if clears and not mirage_done:
			_clear_mirage(actor_id, clear_seat)


## お手つきした人が輪から抜ける。席は空いたまま残り、次のラウンドで戻る。
## 抜けた人は全員の後ろが見え、だれにでもスタンプを送れ、バナナも投げられる。このラウンドの点は0点
func _go_out(a: Actor) -> void:
	a.looking_back = false
	a.home_seat = a.seat_index
	a.seat_index = -1
	a.role = Role.OUT
	a.milk_angle = INF
	# 輪の真ん中に、もとの席の方を向いて座る
	var ang := seat_angle(a.home_seat)
	a.position = _ring_point(ang, GameConfig.OUT_SIT_RADIUS)
	a.yaw = ang + PI
	# このラウンドで取った点はなし(0点)
	scores[a.id] = _round_base_scores.get(a.id, scores.get(a.id, 0))
	# この人あてのスタンプは消える(点数は決めない)
	for st in active_stamps.get(a.id, []):
		events.append({"type": "stamp_end", "target": a.id, "sender": st["sender"]})
	active_stamps.erase(a.id)
	events.append({"type": "out", "actor": a.id})
	# ボットの鬼が落とす予定だった人が抜けたら、ほかの人を選び直す
	if not oni_is_player and phase == Phase.WALKING and drop_target_seat == a.home_seat:
		_plan_drop_from_here()
	if _bot_milk_seat == a.home_seat:
		_bot_milk_seat = -1
	# 全員が抜けて、もう落とす相手がいない: 鬼の勝ち(負けた人はいない)
	if phase == Phase.WALKING and _occupied_seats().is_empty():
		_finish(oni_id, -1, "all_out")


## 人が座っている席の番号
func _occupied_seats() -> Array:
	var out := []
	for i in seat_count:
		if get_actor_at_seat(i) != null:
			out.append(i)
	return out


## 牛乳が晴れるまでの残り(1 = かかったばかり、0 = 晴れた)
func milk_left_ratio(a: Actor) -> float:
	if not is_milked(a):
		return 0.0
	return 1.0 - (oni_angle - a.milk_angle) / (milk_laps() * TAU)


## 牛乳がかかっていて、画面が白いか(鬼が半周歩くまで)
func is_milked(a: Actor) -> bool:
	return a != null and a.milk_angle != INF and oni_angle - a.milk_angle < milk_laps() * TAU


## 鬼の技で画面が白い長さ(鬼が歩く周の割合)。夜の教室のフラッシュは数秒だけ
func milk_laps() -> float:
	if stage == "night":
		return GameConfig.FLASH_SECONDS * GameConfig.ONI_WALK_SPEED / (TAU * GameConfig.ONI_WALK_RADIUS)
	return GameConfig.MILK_LAPS


## 夜の教室か
func is_night() -> bool:
	return stage == "night"


## 夜の教室: この席は暗いか(廊下側。窓側は月の光で明るい)
func is_dark_seat(seat: int) -> bool:
	if not is_night() or seat < 0 or seat >= seat_positions.size():
		return false
	return seat_positions[seat].x > GameConfig.NIGHT_DARK_SEAT_X


## 夜の教室: 暗くて、この席のうしろが見えないか(雷の間と、懐中電灯のラウンドは見える。懐中電灯は暗い席で目立つ)
func dark_hides(seat: int) -> bool:
	return is_dark_seat(seat) and lightning_left <= 0.0 and item_index() != Items.NIGHT_FLASHLIGHT


## 後ろのハンカチを拾って立ち上がる。
## 振り向いていなければ、まず振り向く(後ろに何もなければ、ふつうに振り向いたときと同じくお手つき)。
func pick_up(actor_id: int) -> void:
	var a := get_actor(actor_id)
	if a == null or a.role != Role.SEATED:
		return
	if not a.looking_back:
		set_looking_back(actor_id, true)
	if not a.looking_back:
		return # もう振り向けない
	if phase != Phase.DROPPED or not has_handkerchief_behind(a):
		return
	vacant_seat = a.seat_index
	a.role = Role.CHASER
	a.seat_index = -1
	a.looking_back = false
	a.position = handkerchief_position
	a.yaw = drop_angle - PI / 2.0
	chaser_id = a.id
	handkerchief_on_floor = false
	phase = Phase.CHASE
	# 追いかけっこが始まったらスタンプは消える
	_clear_stamps(false)
	# 鬼は気づいてすぐ走り出す。空いた席まで(少なくとも一度は)輪を回ってから座る
	oni_pause_left = 0.0
	oni_entering = false
	# 輪の外側を CHASE_LAPS 周してから、空いた席に座る
	var target := seat_angle(vacant_seat)
	oni_seat_angle = target + ceilf((oni_angle - target + 0.001) / TAU) * TAU + float(GameConfig.CHASE_LAPS - 1) * TAU
	var oni := get_actor(oni_id)
	for runner in [a, oni]:
		var r := Vector2(runner.position.x, runner.position.z).length()
		runner.run_r = r
		runner.lane = nearest_lane(r)
		runner.steer = 0.0
		runner.steer_by_stick = false
		runner.immune_left = 0.0
	# 鬼も内側の列から走り出す(追う人だけが近道を走れないように。スティックを倒すまでは内側へ寄る)
	oni.lane = 0
	oni_radius = oni.run_r
	# 追う人は鬼の後ろ(鬼より先に進んでいない)から始まる
	chaser_progress = oni_angle - fposmod(oni_angle - runner_angle(a), TAU)
	_last_lap_told = false
	_build_obstacles()
	# 追いかけっこが始まったら、電気がつく
	_lights_on()
	events.append({"type": "picked_up", "actor": a.id})
	_chase_slips = {}
	if item_weight() >= Titles.HEAVY_WEIGHT:
		_stat(a.id, "heavy")
	if is_night() and item_index() == Items.NIGHT_SKELETON:
		_stat(a.id, "skeleton")


## この人にスタンプを送れるか。送れるなら ""、送れないなら理由:
## "neighbor"(8人のときの両どなり)/"already"(このラウンドもう送った)/"full"(表示中が3つ)/
## "phase"(追いかけっこ中など)/"invalid"(自分・座っていない人など)
func stamp_block_reason(sender_id: int, target_id: int) -> String:
	var sender := get_actor(sender_id)
	var target := get_actor(target_id)
	if sender == null or target == null or sender_id == target_id:
		return "invalid"
	if (sender.role != Role.SEATED and sender.role != Role.ONI and sender.role != Role.OUT) or target.role != Role.SEATED:
		return "invalid"
	if phase != Phase.WALKING and phase != Phase.DROPPED:
		return "phase"
	# 先生の見回り中は、鬼のほかはだれも言葉を送れない(しーっ!)。先生がよそ見をしている間だけ送れる
	if teacher_blocks(sender_id):
		return "teacher"
	if sender.stamps_left == 0:
		return "invalid"
	if sender.role == Role.SEATED and is_stamp_neighbor(sender.seat_index, target.seat_index):
		return "neighbor"
	if target_id in sender.stamped_targets:
		return "already"
	if active_stamps.get(target_id, []).size() >= GameConfig.STAMP_SLOTS:
		return "full"
	return ""


## 席 a と席 b が両どなりで、スタンプを送れない組か(8人のときだけ。5人のときは送れる)
func is_stamp_neighbor(a: int, b: int) -> bool:
	if seat_count < GameConfig.STAMP_NEIGHBOR_BLOCK_MIN_SEATS:
		return false
	var d := posmod(b - a, seat_count)
	return d == 1 or d == seat_count - 1


## スタンプを送る。座っている人と鬼から、座っている人へ。追いかけっこの前まで。
## 1人に表示されるのは STAMP_SLOTS 個まで(早い者勝ち)。同じ相手には1ラウンド1回。
## 届かなかったときは、その相手への1回を使わない。戻り値: 届いたら true
func send_stamp(sender_id: int, target_id: int, kind: String) -> bool:
	if not (kind in Stamps.ALL):
		return false
	var reason := stamp_block_reason(sender_id, target_id)
	if reason != "":
		if reason != "invalid":
			events.append({"type": "stamp_blocked", "sender": sender_id, "target": target_id,
					"reason": reason, "private_to": sender_id})
		return false
	var sender := get_actor(sender_id)
	var target := get_actor(target_id)
	if sender.stamps_left > 0:
		sender.stamps_left -= 1
	sender.stamped_targets.append(target_id)
	# あまのじゃく: 押した言葉の逆が届く。本当かウソかは「届いた言葉」で決める
	var pressed := kind
	var amano := amano_on
	if amano:
		kind = Stamps.opposite(pressed)
	# 本当のことを言ったか(あとで点数に使う)。「信じて!」は「見ろ」の意味として扱う。
	# (蜃気楼の間は、送った人に見えていたもので決める。蜃気楼のせいで間違えた言葉はウソにしない)
	var truthful := Stamps.says_look(kind) == perceived_item_behind(sender_id, target)
	if amano and stamp_role_of(sender_id) == "normal":
		# あまのじゃくの称号: まちがえずに本当のことを届けた回数/逆にするのを忘れてウソを届けた回数(手下と鬼は除く)
		_stat(sender_id, "amano_sent")
		if not truthful:
			_stat(sender_id, "amano_slip")
			_set_words(sender_id, "amano_words", [sender_word(sender_id, pressed), sender_word(sender_id, kind)])
	var mirage_word := mirage_on and not mirage_done and not mirage_sees_real(sender_id) and Stamps.says_look(kind) \
			and target.seat_index in mirage_fakes_shown
	if mirage_on and not mirage_done and mirage_sees_real(sender_id) and truthful \
			and (target.id == round_dropped_on or target.seat_index in mirage_fakes_shown):
		# 蜃気楼の中で本物が見えていて、本当のことを伝えた
		_stat(sender_id, "truth_seer")
		_set_words(sender_id, "truth_words", [_name_of(target_id), sender_word(sender_id, kind)])
	if not truthful:
		lie_counts[sender_id] = int(lie_counts.get(sender_id, 0)) + 1
		_stat(sender_id, "lies")
		if stamp_role_of(sender_id) == "normal":
			_stat(sender_id, "lies_normal")
		if kind == Stamps.DROPPED:
			_stat(sender_id, "wolf")
	_stat(sender_id, "stamps_sent")
	if truthful:
		_stat(sender_id, "stamps_true")
	# いたずらっ子: ときどき、逆の意味の言葉に書き換える(点数は本人が押した言葉で決める)
	var shown_kind := kind
	var pranked := _should_prank(sender_id)
	if pranked:
		shown_kind = flip_stamp(kind)
		prank_left -= 1
		_pranked.append(sender_id)
		_last_prank_angle = oni_angle
		# (ネタばらしの回想で、その時の場面を再現するため: みんなの頭の上に出ていた言葉と、鬼のいた場所も残す)
		# (鬼の頭の上には何も出さない。送った人の名前と役は、送ったときのものを残す)
		var heads := {}
		for tid in active_stamps:
			if int(tid) == oni_id:
				continue
			var lst := []
			for st0 in active_stamps[tid]:
				lst.append({"sender": int(st0["sender"]), "kind": str(st0["kind"]),
						"sender_name": str(st0.get("sender_name", "")), "sender_oni": bool(st0.get("sender_oni", false))})
			heads[int(tid)] = lst
		var oni_a := get_actor(oni_id)
		prank_log.append({"sender": sender_id, "target": target_id, "orig": kind, "flipped": shown_kind,
				"sender_name": sender.display_name, "sender_oni": sender_id == oni_id, "oni": oni_id,
				"heads": heads, "oni_pos": oni_a.position if oni_a else Vector3.ZERO, "oni_yaw": oni_a.yaw if oni_a else 0.0})
		events.append({"type": "pranked", "sender": sender_id, "target": target_id, "orig": kind, "flipped": shown_kind,
				"private_to": sender_id})
	if not active_stamps.has(target_id):
		active_stamps[target_id] = []
	active_stamps[target_id].append({
		"kind": shown_kind,
		"orig": pressed if amano else kind,
		"prank": pranked,
		"amano": amano,
		"mirage": mirage_word,
		"sender": sender_id,
		# 送った人の名前と、送ったときに鬼だったか(あとで鬼が変わっても、送ったときのまま出す)
		"sender_name": sender.display_name,
		"sender_oni": sender_id == oni_id,
		# 点数は、送ったときの役で決まる(普通の人/手下/鬼)
		"sender_role": stamp_role_of(sender_id),
		# 鬼がここから半周歩いたら消える
		"born_angle": oni_angle,
		"truthful": truthful,
		"looked": false,
		"credited": false,
		# 鬼がついさっき後ろを通った人へのスタンプだけ、点数の対象
		"scorable": seat_pass_age[target.seat_index] <= GameConfig.STAMP_SCORE_RECENT_PASS,
	})
	# (ほかの人には、書き換えたあとの言葉を、ふつうの言葉と同じタイミングで届ける)
	events.append({"type": "stamp", "sender": sender_id, "target": target_id, "kind": shown_kind, "amano": amano})
	stamp_log.append({"sender": sender_id, "target": target_id, "kind": shown_kind, "truthful": truthful, "t": _round_time, "amano": amano,
			"sender_name": sender.display_name, "sender_oni": sender_id == oni_id})
	# 蜃気楼のしょうたいで、蜃気楼の間に送られた言葉を紙ひこうきで再現するために覚えておく
	if mirage_on and not mirage_done and mirage_replay.has("stamps"):
		(mirage_replay["stamps"] as Array).append({"sender": sender_id, "target": target_id, "kind": shown_kind,
				"angle": oni_angle, "sender_name": sender.display_name, "sender_oni": sender_id == oni_id})
	return true


## スタンプの点数を決める役: "oni"/"minion"/"normal"
func stamp_role_of(actor_id: int) -> String:
	if actor_id == oni_id:
		return "oni"
	if is_minion(actor_id):
		return "minion"
	return "normal"


## 走る向きの希望を伝える(追いかける人だけ)。dir は床の上の向き、長さ 0〜1。
## 追いかける人は自動で前に走るので、使われるのは「内側/外側」の成分だけ。
func set_move(actor_id: int, dir: Vector3) -> void:
	var a := get_actor(actor_id)
	if a == null:
		return
	dir.y = 0.0
	a.move_dir = dir.limit_length(1.0)


# --- 人が鬼のときの命令 ---

## 牛乳をかける(人の鬼の命令)。タップで選んだ座っている人にかける(1ラウンド MILK_PER_ROUND 回。どこからでも)。
## かかった人は、鬼が半周歩くまで画面が白くなる(見た目だけ。音は聞こえる)。かけられたら true
func oni_milk(actor_id: int, target_id: int) -> bool:
	if not _is_player_oni(actor_id):
		return false
	var target := get_actor(target_id)
	if not can_milk(target_id):
		if target == null and (phase == Phase.WALKING or phase == Phase.DROPPED):
			events.append({"type": "milk_failed", "actor": actor_id, "private_to": actor_id})
		return false
	return _milk(target)


## この人に、いま牛乳をかけられるか(座っている人だけ。残りがあり、追いかけっこの前)
func can_milk(target_id: int) -> bool:
	var t := get_actor(target_id)
	return t != null and t.role == Role.SEATED and milk_left > 0 \
			and (phase == Phase.WALKING or phase == Phase.DROPPED)


func _milk(target: Actor) -> bool:
	if milk_left <= 0 or target == null or target.role != Role.SEATED:
		return false
	if phase != Phase.WALKING and phase != Phase.DROPPED:
		return false
	milk_left -= 1
	target.milk_angle = oni_angle
	_stat(target.id, "tool_hit")
	events.append({"type": "milk", "sender": oni_id, "target": target.id})
	return true


## ボットの鬼が牛乳をかける予定: 落とすときに落とす相手にかけるか、どこかの席でかける
func _plan_bot_milk() -> void:
	_bot_milk_seat = -1
	_bot_milk_at_drop = false
	if rng.randf() >= GameConfig.BOT_ONI_MILK_CHANCE:
		return
	if rng.randf() < GameConfig.BOT_ONI_MILK_AT_DROP:
		_bot_milk_at_drop = true
		return
	_bot_milk_seat = rng.randi_range(0, seat_count - 1)
	_bot_milk_after = oni_angle + TAU * rng.randf_range(0.3, 1.5)


## バナナの皮を投げる。座っている人(お手つきで抜けた人も)が、追いかけっこ中に、鬼か追いかける人を狙う。
## 狙った人の少し前の、いま走っている列に落ちる(左右に動けばよけられる)。投げられたら true
func throw_banana(sender_id: int, target_id: int) -> bool:
	var sender := get_actor(sender_id)
	var target := get_actor(target_id)
	if sender == null or target == null or phase != Phase.CHASE:
		return false
	if (sender.role != Role.SEATED and sender.role != Role.OUT) or sender.bananas_left == 0:
		return false
	if target_id != oni_id and target_id != chaser_id:
		return false
	if sender.bananas_left > 0:
		sender.bananas_left -= 1
	var r: float = GameConfig.LANE_RADII[target.lane]
	var ang := fposmod(runner_angle(target) + GameConfig.BANANA_AHEAD / r, TAU)
	var ob := _add_obstacle(ang, target.lane, "banana")
	ob["sender"] = sender_id
	events.append({"type": "banana", "sender": sender_id, "target": target_id, "pos": obstacle_position(ob)})
	return true


## 走る人(人)がスティックを左右に倒す: -1 で内側、+1 で外側へ動く(倒している間だけ)
func chase_steer(actor_id: int, x: float) -> void:
	var a := get_actor(actor_id)
	if not is_runner(a):
		return
	a.steer = clampf(x, -1.0, 1.0)
	a.steer_by_stick = true


## 走る人が列を変える(dir: -1 で内側、+1 で外側)
func chase_lane(actor_id: int, dir: int) -> void:
	var a := get_actor(actor_id)
	if not is_runner(a):
		return
	a.lane = clampi(a.lane + signi(dir), 0, GameConfig.LANE_RADII.size() - 1)
	a.steer_by_stick = false


## 追いかけっこで走っている人か(追いかける人と、鬼)
func is_runner(a: Actor) -> bool:
	return a != null and phase == Phase.CHASE and (a.id == chaser_id or a.id == oni_id)


## 走る人の、輪の上の角度(0〜TAU)
func runner_angle(a: Actor) -> float:
	return fposmod(atan2(a.position.x, a.position.z), TAU)


## いちばん近い列の番号
static func nearest_lane(r: float) -> int:
	var best := 0
	for i in GameConfig.LANE_RADII.size():
		if absf(float(GameConfig.LANE_RADII[i]) - r) < absf(float(GameConfig.LANE_RADII[best]) - r):
			best = i
	return best


## 障害物の床の上の位置
func obstacle_position(ob: Dictionary) -> Vector3:
	return _ring_point(ob["angle"], GameConfig.LANE_RADII[ob["lane"]])


## この人の前(同じ列)で、いちばん近い障害物と、そこまでの距離(メートル)。within より遠ければ {}
func obstacle_ahead(a: Actor, lane: int, within: float) -> Dictionary:
	var ang := runner_angle(a)
	var r: float = GameConfig.LANE_RADII[lane]
	var best := {}
	var best_d := within
	for ob in obstacles:
		if ob["lane"] != lane:
			continue
		var d := fposmod(float(ob["angle"]) - ang, TAU) * r
		if d < best_d:
			best_d = d
			best = ob
	if best.is_empty():
		return {}
	return {"obstacle": best, "dist": best_d}


func _add_obstacle(angle: float, lane: int, kind: String) -> Dictionary:
	var ob := {"id": _next_obstacle_id, "angle": angle, "lane": lane, "kind": kind,
			"sender": -1}
	_next_obstacle_id += 1
	obstacles.append(ob)
	return ob


## コースに障害物を置く(後ろに寄せた机・椅子・バケツ)。数・場所・列・種類は毎回ランダム。
## ただし近すぎないように間をあけ(OBSTACLE_MIN_GAP)、走りはじめた2人のすぐ前には置かない
func _build_obstacles() -> void:
	obstacles = []
	var mid: float = GameConfig.LANE_RADII[1]
	var n := rng.randi_range(GameConfig.OBSTACLE_COUNT_MIN, GameConfig.OBSTACLE_COUNT_MAX)
	var starts := [runner_angle(get_actor(chaser_id)), runner_angle(get_actor(oni_id))]
	var placed: Array[float] = []
	var tries := 0
	while placed.size() < n and tries < 200:
		tries += 1
		var ang := rng.randf() * TAU
		var ok := true
		for st in starts:
			var ahead := fposmod(ang - float(st), TAU) * mid
			if ahead < GameConfig.OBSTACLE_START_CLEAR or ahead > TAU * mid - 1.0:
				ok = false
		for p in placed:
			if absf(wrapf(ang - p, -PI, PI)) * mid < GameConfig.OBSTACLE_MIN_GAP:
				ok = false
		if not ok:
			continue
		placed.append(ang)
		var pick := rng.randf()
		var kind := "bucket"
		var acc := 0.0
		for kname in GameConfig.OBSTACLE_KINDS:
			acc += float(GameConfig.OBSTACLE_KINDS[kname])
			if pick <= acc:
				kind = kname
				break
		_add_obstacle(ang, rng.randi_range(0, GameConfig.LANE_RADII.size() - 1), kind)


func oni_drop(actor_id: int) -> bool:
	if not _is_player_oni(actor_id) or phase != Phase.WALKING:
		return false
	var crossing := _nearest_seat_crossing()
	if not _drop_in_reach():
		# (席と席のまん中あたり: どちらに落ちるか分かりにくいので落とせない)
		events.append({"type": "drop_failed", "actor": actor_id})
		return false
	if get_actor_at_seat(_seat_at_angle(crossing)) == null:
		# お手つきで抜けた人の空いた席には落とせない
		events.append({"type": "drop_failed", "actor": actor_id, "reason": "empty"})
		return false
	# 真うしろでなくても、その人の席の真うしろに落ちる
	drop_angle = crossing
	drop_target_seat = _seat_at_angle(crossing)
	_drop()
	return true


## 落とすふり: いちばん近い席の後ろで、本物と同じ物音だけを出す
## 「落とす音」: 落とさずに、いちばん近い席の後ろで本物と同じ置く音だけを出す(人の鬼の命令)
func oni_feint(actor_id: int) -> void:
	if not _is_player_oni(actor_id):
		return
	_emit_fake_drop()


func _emit_fake_drop() -> void:
	if phase != Phase.WALKING and phase != Phase.DROPPED:
		return
	_last_fake_clock = _match_clock
	var crossing := _nearest_seat_crossing()
	events.append({
		"type": "rustle",
		"seat": _seat_at_angle(crossing),
		"pos": _ring_point(crossing, GameConfig.DROP_RADIUS),
		"weight": item_weight(),
		"feint": true,
	})


func _is_player_oni(actor_id: int) -> bool:
	return oni_is_player and actor_id == oni_id


## 人の鬼が、いま「落とす」を押したら、だれの席のうしろに落ちるか(席の番号)。落とせないなら -1
## (席と席のまん中あたり・空いた席・歩いているとき以外)。鬼の画面の光る地面とボタンの名前もこれを使う
func oni_drop_seat() -> int:
	if phase != Phase.WALKING or seat_count <= 0 or not _drop_in_reach():
		return -1
	var seat := _seat_at_angle(_nearest_seat_crossing())
	return seat if get_actor_at_seat(seat) != null else -1


## 鬼がいちばん近い席の「落とせる範囲」にいるか(GameConfig.DROP_REACH_RATIO・DROP_MIDDLE_DEAD_RATIO)
func _drop_in_reach() -> bool:
	var step := TAU / seat_count
	var off := absf(oni_angle - _nearest_seat_crossing()) / step
	return off <= minf(GameConfig.DROP_REACH_RATIO, 0.5 - GameConfig.DROP_MIDDLE_DEAD_RATIO)


## 鬼にいちばん近い「席の真後ろ」の角度
func _nearest_seat_crossing() -> float:
	var step := TAU / seat_count
	return roundf(oni_angle / step) * step


## 鬼が歩く速さ(マイナスなら後ろに戻る)。ボットの鬼はいつも同じ。
## 人の鬼: スティックを倒さなければ自動で前へ歩く。歩く向きに倒すと速く、反対に倒すと止まり、
## 倒し続けると(ONI_BACK_HOLD 秒たつと)後ろに戻る
func _oni_walk_speed(oni: Actor, delta: float = 0.0) -> float:
	# 落とすまでは重い落とし物を持っているので遅い
	var carry := lerpf(1.0, GameConfig.ONI_CARRY_SPEED_HEAVY, item_weight()) if phase == Phase.WALKING else 1.0
	# チャイムのラウンドは、鬼が少し速い
	if chime_on:
		carry *= GameConfig.CHIME_ONI_SPEED
	if not oni_is_player:
		return GameConfig.ONI_WALK_SPEED * carry
	var ang := oni_angle
	var forward := Vector3(cos(ang), 0.0, -sin(ang))
	var f := clampf(oni.move_dir.dot(forward), -1.0, 1.0)
	if f <= -GameConfig.ONI_BACK_DEADZONE:
		_oni_back_hold += delta
		if _oni_back_hold < GameConfig.ONI_BACK_HOLD:
			return 0.0
		return -GameConfig.ONI_BACK_SPEED
	_oni_back_hold = 0.0
	return lerpf(GameConfig.ONI_WALK_SPEED, GameConfig.ONI_WALK_SPEED_MAX, maxf(f, 0.0)) * carry


## この人の後ろにハンカチが落ちているか
func has_handkerchief_behind(a: Actor) -> bool:
	return handkerchief_on_floor and a.role == Role.SEATED and a.seat_index == drop_target_seat


## たまったお知らせを受け取る(受け取ると空になる)。
func take_events() -> Array:
	var out := events
	events = []
	return out


## 席 i の、輪の上での角度(ラジアン)。席0 は +Z 側。
func seat_angle(i: int) -> float:
	return TAU * float(i) / float(seat_count)


func get_actor(id: int) -> Actor:
	for a in actors:
		if a.id == id:
			return a
	return null


func get_local_player() -> Actor:
	return get_actor(local_player_id)


## 席 from に座っている人から、席 to の人の後ろが見えるか。
## 両どなりは見えない(向かい側だけ見える)。見え方はカメラ(SEAT_CAM_HFOV)と合わせてある
func can_see_behind(from_seat: int, to_seat: int) -> bool:
	var n := seat_count
	var d := posmod(to_seat - from_seat, n)
	return d >= 2 and d <= n - 2


## この人から、席 to_seat の後ろが見えるか(役も考える)。
## 手下は両どなりも見える。鬼は全部見える。自分の後ろはだれでも見えない
func sees_behind(viewer_id: int, to_seat: int) -> bool:
	var v := get_actor(viewer_id)
	if v == null:
		return false
	if v.role == Role.ONI or v.role == Role.OUT:
		# 鬼と、お手つきで真ん中に抜けた人は、全員の後ろが見える(夜は、抜けた人も暗い席のうしろは見えない)
		return v.role == Role.ONI or not dark_hides(to_seat)
	if v.role != Role.SEATED or v.seat_index == to_seat:
		return false
	if is_minion(viewer_id):
		return true
	# 夜の教室: 暗い席のうしろは見えない(手下と鬼は見える)
	if dark_hides(to_seat):
		return false
	return can_see_behind(v.seat_index, to_seat)


## この人は手下か
func is_minion(actor_id: int) -> bool:
	return actor_id in minion_ids


## 席に座っている人(いなければ null)
func get_actor_at_seat(seat: int) -> Actor:
	for a in actors:
		if a.seat_index == seat:
			return a
	return null


## 通信や保存に使える、ただのデータ(Dictionary)に変換する。
## viewer: この状態を受け取る人の id。手下がだれかは、手下本人と、勝敗が出たあとだけ入れる
## (-1 = 全部入れる。ホスト自身やテスト用)
func snapshot(viewer: int = -1) -> Dictionary:
	# 手下は、本人(自分のことだけ)と、勝敗が出たあとだけ。人数は鬼と、勝敗が出たあとだけ
	var minions_shown: Array = minion_ids.duplicate()
	var count_shown := minion_count
	if viewer >= 0 and phase != Phase.RESULT:
		minions_shown = [viewer] if is_minion(viewer) else []
		if viewer != oni_id:
			count_shown = -1
	var list := []
	for a in actors:
		list.append({
			"id": a.id,
			"name": a.display_name,
			"is_bot": a.is_bot,
			"color": a.color,
			"acc": a.accessories,
			"role": a.role,
			"seat": a.seat_index,
			"pos": a.position,
			"yaw": a.yaw,
			"slip": a.slip_left,
			"looking_back": a.looking_back,
			"otetsuki": a.otetsuki_count,
			"stamps_left": a.stamps_left,
			"looks_left": a.looks_left,
			"bananas_left": a.bananas_left,
			"stamped": a.stamped_targets,
			"personality": a.personality,
			"home_seat": a.home_seat,
			"milk_angle": a.milk_angle,
			"lane": a.lane,
			"run_r": a.run_r,
		})
	return {
		"actors": list,
		"phase": phase,
		"oni_id": oni_id,
		"oni_is_player": oni_is_player,
		"oni_angle": oni_angle,
		"oni_start_angle": oni_start_angle,
		"drop_target_seat": drop_target_seat,
		"handkerchief_on_floor": handkerchief_on_floor,
		"handkerchief_pos": handkerchief_position,
		"chaser": chaser_id,
		"vacant_seat": vacant_seat,
		"result": result,
		"stamps": _stamps_for(viewer),
		# いたずらっ子・蜃気楼(人ごとに見えるものがちがう。だれが本物を見ているかは本人のことだけ)
		"prank_on": prank_on,
		"amano_on": amano_on,
		"mirage_on": mirage_on,
		"mirage_done": mirage_done,
		"mirage_real": mirage_sees_real(viewer) if viewer >= 0 else true,
		"mirage_fakes": mirage_fakes_shown if viewer < 0 or not mirage_sees_real(viewer) else [],
		"prank_log": prank_log if phase == Phase.RESULT else [],
		"prank_reveal_on": prank_reveal_on,
		"reveal_step": reveal_step,
		"ending_step": ending_step,
		"mirage_true_shown": mirage_true_shown if phase == Phase.RESULT else [],
		"mirage_fake_people": mirage_fake_people if phase == Phase.RESULT else [],
		"mirage_replay": mirage_replay if phase == Phase.RESULT else {},
		"round": round_index,
		"rounds": rounds_per_match,
		"item_slots": item_slots,
		"next_rounds": next_rounds,
		"oni_wants": oni_wants,
		"test": test_mode,
		"stage": stage,
		"next_stage": next_stage,
		"scores": scores,
		"match_over": match_over,
		"titles": titles,
		"obstacles": obstacles,
		"milk_left": milk_left,
		"blackout": blackout,
		"lightning_left": lightning_left,
		"teacher_left": teacher_left,
		"teacher_on": teacher_on,
		"teacher_write_left": teacher_write_left,
		"gust_left": gust_left,
		"chime_on": chime_on,
		"shell_seat": shell_seat,
		"castle_size": castle_size,
		# 投票の証拠(勝敗が出てから。本当かウソかは送らない)
		"round_dropped_on": round_dropped_on if phase == Phase.RESULT else -1,
		"round_otetsuki": round_otetsuki if phase == Phase.RESULT else [],
		"round_stamps": _public_stamp_log() if phase == Phase.RESULT else [],
		"round_drop_t": round_drop_t,
		"round_lineup": round_lineup,
		"round_found_t": round_found_t,
		"round_otetsuki_seen": round_otetsuki_seen if phase == Phase.RESULT else {},
		"stamp_words": stamp_words,
		"stamp_langs": stamp_langs,
		"stamp_picks": stamp_picks,
		"round_serial": round_serial,
		"seat_count": seat_count,
		"minion_ids": minions_shown,
		"minion_count": count_shown,
		"last_minion_ids": last_minion_ids,
		"voting_open": voting_open,
		"vote_wait": vote_wait,
		"vote_elapsed": vote_elapsed,
		"reveal_left": reveal_left,
		"voted": votes.keys(),
		"voter_count": voter_count(),
	}


## snapshot() の中身をこの状態に写す(オンライン対戦で、ホスト以外が受け取った状態を表示するため)。
## 写したあとはルールを動かさず(tick しない)、表示に使うだけ。
func apply_snapshot(s: Dictionary) -> void:
	var seats: int = s.get("seat_count", GameConfig.SEAT_COUNT)
	if seat_positions.is_empty() or seats != seat_count:
		seat_count = seats
		_init_seats()
	var list: Array = s["actors"]
	if actors.size() != list.size():
		actors.clear()
		for i in list.size():
			actors.append(Actor.new())
	for i in list.size():
		var d: Dictionary = list[i]
		var a: Actor = actors[i]
		a.id = d["id"]
		a.display_name = d["name"]
		a.is_bot = d["is_bot"]
		a.color = d["color"]
		a.accessories = Accessories.clean(d.get("acc", {}))
		a.role = d["role"]
		a.seat_index = d["seat"]
		a.position = d["pos"]
		a.yaw = d["yaw"]
		a.slip_left = float(d.get("slip", 0.0))
		a.looking_back = d["looking_back"]
		a.otetsuki_count = d["otetsuki"]
		a.stamps_left = d["stamps_left"]
		a.looks_left = d["looks_left"]
		a.bananas_left = d["bananas_left"]
		a.stamped_targets = d.get("stamped", [])
		a.personality = d.get("personality", "")
		a.home_seat = d.get("home_seat", -1)
		a.milk_angle = d.get("milk_angle", INF)
		a.lane = d.get("lane", 1)
		a.run_r = d.get("run_r", 0.0)
	phase = s["phase"]
	oni_id = s["oni_id"]
	oni_is_player = s["oni_is_player"]
	oni_angle = s["oni_angle"]
	oni_start_angle = s["oni_start_angle"]
	drop_target_seat = s["drop_target_seat"]
	handkerchief_on_floor = s["handkerchief_on_floor"]
	handkerchief_position = s["handkerchief_pos"]
	chaser_id = s["chaser"]
	vacant_seat = s["vacant_seat"]
	result = s["result"]
	active_stamps = s["stamps"]
	prank_on = s.get("prank_on", false)
	amano_on = s.get("amano_on", false)
	mirage_on = s.get("mirage_on", false)
	mirage_done = s.get("mirage_done", false)
	mirage_true = [local_player_id] if bool(s.get("mirage_real", true)) and mirage_on else []
	mirage_fakes_shown = s.get("mirage_fakes", [])
	prank_log = s.get("prank_log", [])
	prank_reveal_on = bool(s.get("prank_reveal_on", false))
	reveal_step = int(s.get("reveal_step", 0))
	ending_step = int(s.get("ending_step", 0))
	mirage_true_shown = s.get("mirage_true_shown", [])
	mirage_fake_people = s.get("mirage_fake_people", [])
	mirage_replay = s.get("mirage_replay", {})
	round_index = s["round"]
	rounds_per_match = int(s.get("rounds", rounds_per_match))
	item_slots = s.get("item_slots", item_slots)
	next_rounds = int(s.get("next_rounds", 0))
	oni_wants = s.get("oni_wants", [])
	test_mode = bool(s.get("test", false))
	stage = Items.clean_stage(str(s.get("stage", "classroom")))
	next_stage = str(s.get("next_stage", ""))
	scores = s["scores"]
	match_over = s["match_over"]
	titles = s.get("titles", [])
	obstacles = s.get("obstacles", [])
	milk_left = s.get("milk_left", 0)
	blackout = s.get("blackout", false)
	lightning_left = s.get("lightning_left", 0.0)
	teacher_left = s.get("teacher_left", 0.0)
	teacher_on = bool(s.get("teacher_on", false))
	teacher_write_left = float(s.get("teacher_write_left", 0.0))
	gust_left = s.get("gust_left", 0.0)
	chime_on = s.get("chime_on", false)
	shell_seat = s.get("shell_seat", -1)
	castle_size = s.get("castle_size", 1.0)
	round_dropped_on = s.get("round_dropped_on", -1)
	round_otetsuki = s.get("round_otetsuki", [])
	round_drop_t = s.get("round_drop_t", -1.0)
	round_lineup = s.get("round_lineup", [])
	round_found_t = s.get("round_found_t", -1.0)
	round_otetsuki_seen = s.get("round_otetsuki_seen", {})
	# (言葉の記録は結果の場面だけ届く。ほかの場面では、ゲストの記録をそのままにする)
	if phase == Phase.RESULT and s.has("round_stamps"):
		stamp_log = s["round_stamps"]
	stamp_words = s.get("stamp_words", {})
	stamp_langs = s.get("stamp_langs", {})
	stamp_picks = s.get("stamp_picks", {})
	round_serial = s["round_serial"]
	minion_ids = s.get("minion_ids", [])
	minion_count = s.get("minion_count", -1)
	last_minion_ids = s.get("last_minion_ids", [])
	voting_open = s.get("voting_open", false)
	vote_wait = s.get("vote_wait", 0.0)
	_snap_voter_count = int(s.get("voter_count", -1))
	vote_elapsed = s.get("vote_elapsed", 0.0)
	reveal_left = s.get("reveal_left", -1.0)
	votes = {}
	for v in s.get("voted", []):
		votes[v] = -1


# --- 内部の処理 ---

## チュートリアル: 鬼を角度 angle から歩かせ、席 drop_seat の真後ろに来たら落とす(-1 なら落とさない)。
## minion は手下にする人(-1 なら手下なし)
func script_round(angle: float, drop_seat: int, minion: int) -> void:
	scripted = true
	oni_angle = angle
	oni_start_angle = angle
	oni_max_angle = angle
	next_seat_crossing = ceilf(angle / (TAU / seat_count) + 0.0001) * (TAU / seat_count)
	_place_on_walk_ring(get_actor(oni_id), oni_angle)
	_bot_milk_seat = -1
	_bot_milk_at_drop = false
	if drop_seat < 0 or oni_is_player:
		drop_target_seat = -1 if drop_seat < 0 else drop_target_seat
		drop_angle = INF
	else:
		drop_target_seat = drop_seat
		var target := seat_angle(drop_seat)
		drop_angle = target + ceilf((angle - target) / TAU) * TAU
	minion_ids = [minion] if minion >= 0 else []
	minion_count = minion_ids.size()


## チュートリアル: 走っている人の前(同じ列)ahead メートルに障害物を置く。clear = true なら、ほかの障害物は消す
func script_obstacle(actor_id: int, ahead: float, kind: String, clear: bool) -> Dictionary:
	if clear:
		obstacles = []
	var a := get_actor(actor_id)
	if a == null:
		return {}
	var r: float = GameConfig.LANE_RADII[a.lane]
	return _add_obstacle(fposmod(runner_angle(a) + ahead / r, TAU), a.lane, kind)


## 先生の見回りが始まる: 鬼が TEACHER_PATROL_LAPS 周するあいだ。よそ見(出席簿に書く)を 2〜3 回、ランダムなところで
func _start_teacher() -> void:
	teacher_on = true
	teacher_write_left = 0.0
	var span := GameConfig.TEACHER_PATROL_LAPS * TAU
	_teacher_end_angle = oni_angle + span
	_teacher_breaks = []
	var n := rng.randi_range(GameConfig.TEACHER_BREAKS_MIN, GameConfig.TEACHER_BREAKS_MAX)
	# (はじめの少し(先生が歩いてくる間)と終わりの少しはさけて、だいたい均等にばらす)
	for i in n:
		var lo := 0.15 + 0.75 * float(i) / float(n)
		var hi := 0.15 + 0.75 * float(i + 1) / float(n)
		_teacher_breaks.append(oni_angle + span * rng.randf_range(lo, lerpf(lo, hi, 0.7)))


func _tick_teacher(delta: float) -> void:
	if not teacher_on:
		return
	if phase != Phase.WALKING and phase != Phase.DROPPED:
		teacher_on = false
		teacher_write_left = 0.0
		return
	if teacher_write_left > 0.0:
		teacher_write_left = maxf(teacher_write_left - delta, 0.0)
		if teacher_write_left <= 0.0:
			events.append({"type": "teacher_look"})
	elif not _teacher_breaks.is_empty() and oni_angle >= float(_teacher_breaks[0]):
		_teacher_breaks.pop_front()
		teacher_write_left = GameConfig.TEACHER_BREAK_TIME
		events.append({"type": "teacher_write"})
	if oni_angle >= _teacher_end_angle and teacher_write_left <= 0.0:
		teacher_on = false
		events.append({"type": "teacher_end"})


## 先生が見ていて、この人は言葉を送れない(鬼は送れる。よそ見の間はみんな送れる)
func teacher_blocks(actor_id: int) -> bool:
	if not teacher_on or teacher_write_left > 0.0:
		return false
	var a := get_actor(actor_id)
	return a != null and a.role != Role.ONI


## 先生がよそ見をしている(出席簿に書いている)
func teacher_writing() -> bool:
	return teacher_on and teacher_write_left > 0.0


## この試合のイベントを決める: ステージに合ったものからランダム(前の試合と同じものは、ほかがあれば選ばない)。
## 起きるラウンドは2〜4ラウンド目のどれか。停電と雷は blackout_round のしくみで起きる
func _choose_event() -> void:
	var cands: Array = (GameConfig.EVENTS_BY_STAGE.get(stage, GameConfig.EVENTS_BY_STAGE["classroom"]) as Array).filter(
			func(k): return not (k in GameConfig.EVENTS_OFF))
	if cands.is_empty():
		cands = ["teacher"]
	if cands.size() > 1:
		cands.erase(last_event_kind)
	event_kind = cands[rng.randi_range(0, cands.size() - 1)]
	# 起きるラウンド: 1ラウンド目はふつうのルールに慣れてもらうため、2ラウンド目から(3ラウンドなら2か3ラウンド目)
	var last := rounds_per_match - 1
	event_round = rng.randi_range(mini(GameConfig.BLACKOUT_ROUND_MIN, last), clampi(GameConfig.BLACKOUT_ROUND_MAX, GameConfig.BLACKOUT_ROUND_MIN, last))
	if test_mode and test_event != "":
		# テスト: 選んだイベントを1ラウンド目に必ず("none" ならイベントなし)
		event_kind = "" if test_event == "none" else test_event
		event_round = 0 if event_kind != "" else -1
	blackout_round = event_round if event_kind in ["blackout", "lightning"] else -1
	last_event_kind = event_kind
	event_log = []


## イベントが起きる(停電と雷のほか)
func _start_event(kind: String) -> void:
	var e := {"type": "event", "kind": kind}
	match kind:
		"teacher":
			_start_teacher()
		"gust":
			gust_left = GameConfig.GUST_TIME
		"chime":
			chime_on = true
		"amanojaku":
			amano_on = true
		"prankster":
			prank_on = true
			var players := 0
			for a in actors:
				if a.id != oni_id:
					players += 1
			prank_left = GameConfig.PRANK_COUNT_SMALL if players <= GameConfig.PRANK_SMALL_MAX_PLAYERS else GameConfig.PRANK_COUNT
			_last_prank_angle = oni_angle - GameConfig.PRANK_MIN_GAP_LAPS * TAU * 0.5
		"gull":
			# だれかのうしろに貝がら(落とし物が置かれる予定の席と、もう落ちている席はさける)
			var seats := []
			for i in _occupied_seats():
				if i != drop_target_seat:
					seats.append(i)
			if seats.is_empty():
				seats = _occupied_seats()
			if seats.is_empty():
				return
			shell_seat = seats[rng.randi_range(0, seats.size() - 1)]
			e["seat"] = shell_seat
			e["pos"] = _ring_point(seat_angle(shell_seat), GameConfig.DROP_RADIUS)
		_:
			return
	event_log.append({"round": round_index, "kind": kind})
	events.append(e)


## 参加者に送る、頭の上の言葉: 書き換える前の言葉(と書き換えられたこと)は、送った本人にだけ
func _stamps_for(viewer: int) -> Dictionary:
	if viewer < 0:
		return active_stamps
	var out := {}
	for id in active_stamps:
		var list := []
		for st in active_stamps[id]:
			var c: Dictionary = (st as Dictionary).duplicate()
			if int(c["sender"]) != viewer:
				# (押した言葉は送った本人だけが知る: いたずらっ子の書き換え前・あまのじゃくの逆にする前)
				c["orig"] = c["kind"]
				c["prank"] = false
			c.erase("mirage")
			list.append(c)
		out[id] = list
	return out


# --- いたずらっ子! ---

## 逆の意味の言葉(Stamps.opposite。あまのじゃくと同じ組み合わせ)
static func flip_stamp(kind: String) -> String:
	return Stamps.opposite(kind)


## この言葉を書き換えるか: いたずらっ子のラウンドで、回数が残っていて、その人はまだ書き換えられていなくて、
## 前の書き換えから鬼が少し進んでいる(前半と後半にばらけるように)
func _should_prank(sender_id: int) -> bool:
	if not prank_on or prank_left <= 0 or sender_id in _pranked:
		return false
	if test_mode and sender_id == _test_me:
		# テスト: 自分が送った言葉は、1回は必ず書き換える(演出とネタばらしを確かめられるように)
		return true
	if oni_angle - _last_prank_angle < GameConfig.PRANK_MIN_GAP_LAPS * TAU:
		return false
	return rng.randf() < GameConfig.PRANK_CHANCE


## 称号の理由に使う、実際の言葉(最後のものを残す)
## その人のスタンプの言葉(画面に出たとおり: 自作の言葉、なければその人のシャッフルの言葉。絵文字つき)。
## 称号の理由の文に使う(前は決まった言葉「落ちてる」などを使っていて、いたずらっ子に「来てるよ!」に書きかえられたのに
## 「落ちてる」と出て、起きたことと合っていなかった)。HeadOverlay.stamp_text と同じ決め方
func sender_word(sender_id: int, kind: String) -> String:
	var word := str((stamp_words.get(sender_id, {}) as Dictionary).get(kind, ""))
	if word == "":
		var pick: Dictionary = stamp_picks.get(sender_id, {})
		word = Texts.stamp_word(kind, int(pick.get(kind, 0)))
	return Texts.stamp(kind, word)


func _set_words(actor_id: int, key: String, words: Array) -> void:
	if not match_stats.has(actor_id):
		match_stats[actor_id] = {}
	match_stats[actor_id][key] = words


func _name_of(actor_id: int) -> String:
	var a := get_actor(actor_id)
	return a.display_name if a else "?"


# --- 蜃気楼! ---

func _start_mirage() -> void:
	mirage_on = true
	mirage_done = false
	# ニセが現れるのは、鬼が MIRAGE_FAKE_AFTER_LAPS 周以上歩いてから、さらに MIRAGE_FAKE_WINDOW_LAPS 周のあいだ
	_mirage_fake_earliest = oni_angle + GameConfig.MIRAGE_FAKE_AFTER_LAPS * TAU
	var fake_until := _mirage_fake_earliest + GameConfig.MIRAGE_FAKE_WINDOW_LAPS * TAU
	# (蜃気楼そのものは、晴れるまでラウンドの最後まで)
	_mirage_end_angle = INF
	mirage_replay = {"start": oni_angle, "end": fake_until, "fakes": [], "real": {}, "stamps": [], "cleared": {}}
	# 本物が見える人(真実チーム): 鬼以外を、この試合の乱数で半々に分ける(奇数なら蜃気楼チームが1人多い)
	var others := []
	for a in actors:
		if a.id != oni_id and a.role == Role.SEATED:
			others.append(a.id)
	_shuffle(others)
	mirage_true = others.slice(0, mirage_true_count(others.size()))
	if test_mode and _test_me in others:
		# テスト: 自分を「本物が見える人」/「蜃気楼チーム」にする
		if test_mirage == "real" and not (_test_me in mirage_true):
			mirage_true[0] = _test_me
		elif (test_mirage == "fake" or test_mirage == "fakeseat") and _test_me in mirage_true:
			var rest := others.filter(func(x): return not (x in mirage_true))
			if rest.is_empty():
				mirage_true.erase(_test_me)
			else:
				mirage_true[mirage_true.find(_test_me)] = rest[0]
	# ニセの場所: 本物が落とされる予定の席とは別の席。鬼がそこを通りすぎた瞬間に現れる(蜃気楼が終わる前のどこか)
	var team := others.size() - mirage_true.size()
	var spots := GameConfig.MIRAGE_FAKE_SPOTS_BIG if team >= GameConfig.MIRAGE_TWO_SPOTS_MIN else GameConfig.MIRAGE_FAKE_SPOTS
	# ニセは本物より先に出す(あとから出ると、先に落ちた方が本物だとすぐわかる)。
	# (前は本物を落とす角度の手前の席だけから選んでいたので、候補が1席しかないことが多く、いつも同じ席に出ていた。
	#  いまは窓の中の席全部から、この試合の乱数で選ぶ。蜃気楼チームには本物の落ちる音は聞こえないので、本物のあとに出てもよい)
	var limit := fake_until
	var cands := []
	for i in _occupied_seats():
		if i == drop_target_seat:
			continue
		var ang := seat_angle(i)
		while ang < _mirage_fake_earliest:
			ang += TAU
		if ang < limit:
			cands.append({"seat": i, "angle": ang})
	_shuffle(cands)
	if test_mode and test_mirage == "fakeseat" and _test_me >= 0:
		# テスト: 自分の席にニセを出す(本物は自分には落とさない)
		var me := get_actor(_test_me)
		if me and me.seat_index >= 0:
			if drop_target_seat == me.seat_index and not oni_is_player:
				var others_seats := _occupied_seats().filter(func(x): return x != me.seat_index)
				if not others_seats.is_empty():
					drop_target_seat = others_seats[rng.randi_range(0, others_seats.size() - 1)]
					var ta := seat_angle(drop_target_seat)
					drop_angle = ta + ceilf((drop_angle - 0.001 - ta) / TAU) * TAU
			var mine := seat_angle(me.seat_index)
			while mine < _mirage_fake_earliest:
				mine += TAU
			cands = [{"seat": me.seat_index, "angle": mine}]
			if drop_angle != INF and drop_angle <= mine + 0.05:
				# 本物はニセのあと(自分がニセを見て振り向けるように)
				drop_angle += TAU
	_mirage_plan = cands.slice(0, mini(spots, cands.size()))
	_mirage_spots = spots
	event_log.append({"round": round_index, "kind": "mirage"})
	events.append({"type": "event", "kind": "mirage"})


func _tick_mirage() -> void:
	if not mirage_on or mirage_done:
		return
	if phase == Phase.RESULT:
		_end_mirage()
		return
	if phase == Phase.CHASE:
		# 本物で振り向いて追いかけっこが始まった: 蜃気楼が晴れる(ニセが残ったままだと変に見えるので)
		var ch := get_actor(chaser_id)
		_clear_mirage(chaser_id, ch.home_seat if ch else -1, "chase")
		return
	for p in _mirage_plan.duplicate():
		if oni_angle >= float(p["angle"]):
			_mirage_plan.erase(p)
			_show_mirage_fake(int(p["seat"]))
	if oni_angle >= _mirage_end_angle:
		_end_mirage()


func _show_mirage_fake(seat: int) -> void:
	# (人の鬼が、もうその席に本当に落としていたら、ニセは出さない)
	if handkerchief_on_floor and seat == drop_target_seat:
		return
	if seat in mirage_fakes_shown:
		return
	mirage_fakes_shown.append(seat)
	(mirage_replay["fakes"] as Array).append({"seat": seat, "angle": oni_angle})
	if not oni_is_player and not scripted and phase == Phase.WALKING:
		# ボットの鬼は、ニセの場所でも本当に落とすときと同じように立ち止まる(チームには、そこで落としたように見える)
		oni_pause_left = GameConfig.ONI_PAUSE_TIME
	# 蜃気楼チームには、本物を落としたときとまったく同じ音と見え方(本物が見える人には何も起きない)
	events.append({"type": "mirage_fake", "seat": seat, "pos": _ring_point(seat_angle(seat), GameConfig.DROP_RADIUS),
			"weight": item_weight(), "not_for": mirage_true + [oni_id]})


## 蜃気楼が晴れる。ここからはふつうのラウンド: 全員に本物が見える
## reason: "otetsuki"(ニセを信じたお手つき)/"chase"(本物で振り向いて追いかけっこが始まった)
func _clear_mirage(actor_id: int, seat: int, reason: String = "otetsuki") -> void:
	mirage_cleared_by = actor_id
	_mirage_plan = []
	if not mirage_replay.is_empty():
		mirage_replay["cleared"] = {"actor": actor_id, "seat": seat, "angle": oni_angle, "name": _name_of(actor_id), "reason": reason}
	_end_mirage()
	events.append({"type": "mirage_clear", "actor": actor_id, "reason": reason})


func _end_mirage() -> void:
	mirage_done = true
	mirage_true_shown = mirage_true.duplicate()
	mirage_fake_people = []
	for seat in mirage_fakes_shown:
		var a := get_actor_at_seat(int(seat))
		if a:
			mirage_fake_people.append(a.id)
	events.append({"type": "mirage_end"})


## 本物が先に落ちたとき: まだ出ていないニセのうち、本物と同じ席のものだけ別の席に選び直す(ほかの予定はそのまま。いつも同じ席にならないように)
func _mirage_after_real_drop() -> void:
	var before := _mirage_plan.size()
	_mirage_plan = _mirage_plan.filter(func(p): return int(p["seat"]) != drop_target_seat)
	if _mirage_plan.size() == before:
		return
	# (やめた分は、まだ通っていない別の席から、この試合の乱数で選び直す。半周たってから)
	var step := TAU / seat_count
	var from := maxf(_mirage_fake_earliest, oni_angle + 0.01)
	var cands := []
	for k in seat_count:
		var ang := from + step * float(k)
		var seat := _seat_at_angle(ang)
		if seat == drop_target_seat or seat in mirage_fakes_shown or get_actor_at_seat(seat) == null:
			continue
		var sa := seat_angle(seat)
		while sa < from:
			sa += TAU
		cands.append({"seat": seat, "angle": sa})
	_shuffle(cands)
	while _mirage_plan.size() < before and not cands.is_empty():
		_mirage_plan.append(cands.pop_back())


## 本物が見える人(真実チーム)の数: 鬼以外 n 人のうち MIRAGE_TRUE_RATIO(切り捨て)。2人以上いれば、どちらのチームも1人以上
## 順位(どの画面もこれでそろえる): id -> 順位。同じ点数は同じ順位で、次の順位はつめる(1位・2位・2位・3位…)
static func dense_ranks(scores: Dictionary) -> Dictionary:
	var vals := []
	for id in scores:
		var v := int(scores[id])
		if not (v in vals):
			vals.append(v)
	vals.sort()
	vals.reverse()
	var out := {}
	for id in scores:
		out[id] = vals.find(int(scores[id])) + 1
	return out


static func mirage_true_count(n: int) -> int:
	if n <= 1:
		return 0
	return clampi(floori(n * GameConfig.MIRAGE_TRUE_RATIO), 1, n - 1)


## 蜃気楼チーム(鬼と本物が見える人のほか、全員)
func mirage_team() -> Array:
	var out := []
	for a in actors:
		if a.id != oni_id and not (a.id in mirage_true):
			out.append(a.id)
	return out


## 蜃気楼の間、この人には本物が見えるか(鬼と、本物が見える人。蜃気楼でなければ全員)
func mirage_sees_real(viewer_id: int) -> bool:
	if not mirage_on or mirage_done:
		return true
	return viewer_id == oni_id or viewer_id in mirage_true


## この人に、その席のうしろに落とし物が見えているか(見えるはずの席だけ。蜃気楼チームには、本物のかわりにニセ)
func perceived_item_behind(viewer_id: int, target: Actor) -> bool:
	if target == null:
		return false
	if mirage_sees_real(viewer_id):
		return has_handkerchief_behind(target)
	return target.seat_index in mirage_fakes_shown


## 投票の証拠: このラウンドの大事な人(落とされた人・お手つきになった人)
func evidence_key_ids() -> Array:
	var out := []
	if round_dropped_on >= 0:
		out.append(round_dropped_on)
	for id in round_otetsuki:
		if not (id in out):
			out.append(id)
	return out


## 投票の証拠: その大事な人の頭の上に再現する言葉(届いた順。プレイ中と同じく3つまで)[{"sender", "kind"}]
## - 落とされた人: 落とされたあとに届いた言葉のうち、最後の3つ(振り向いた人は振り向く直前の3つ、気づかなかった人はラウンドが終わる直前の3つ)
##   (落とされる前に届いた言葉は出さない。そのときは本当に何もなかったので、正直な人がウソつきに見えないように)
## - お手つきの人: 振り向いた瞬間に頭の上に届いていた言葉(round_otetsuki_seen。そのときに記録しておく)
func evidence_received(actor_id: int) -> Array:
	var out := []
	if actor_id == round_dropped_on and round_drop_t >= 0.0:
		for st in stamp_log:
			if int(st["target"]) != actor_id:
				continue
			var t: float = st.get("t", -1.0)
			if t >= round_drop_t - 0.001 and (round_found_t < 0.0 or t <= round_found_t + 0.001):
				out.append({"sender": int(st["sender"]), "kind": st["kind"], "amano": st.get("amano", false),
						"sender_name": st.get("sender_name", ""), "sender_oni": st.get("sender_oni", false)})
	elif round_otetsuki_seen.has(actor_id):
		for st in round_otetsuki_seen[actor_id]:
			out.append({"sender": int(st["sender"]), "kind": st["kind"], "amano": st.get("amano", false),
					"sender_name": st.get("sender_name", ""), "sender_oni": st.get("sender_oni", false)})
	if out.size() > GameConfig.STAMP_SLOTS:
		out = out.slice(out.size() - GameConfig.STAMP_SLOTS)
	return out


## 参加者に送ってよい言葉の記録(本当かウソかは消す)
func _public_stamp_log() -> Array:
	var out := []
	for st in stamp_log:
		out.append({"sender": st["sender"], "target": st["target"], "kind": st["kind"], "t": st.get("t", -1.0), "amano": st.get("amano", false),
				"sender_name": st.get("sender_name", ""), "sender_oni": st.get("sender_oni", false)})
	return out


## この人のうしろに、カモメの貝がらがあるか
func has_shell_behind(a: Actor) -> bool:
	return a != null and shell_seat >= 0 and a.role == Role.SEATED and a.seat_index == shell_seat


## 落とす相手と、落とすタイミング(角度)を決める。
## 相手はプレイヤーもボットも含めてランダム。
func _plan_drop() -> void:
	drop_target_seat = rng.randi_range(0, seat_count - 1)
	var laps := rng.randf_range(GameConfig.ONI_LAPS_BEFORE_DROP_MIN, GameConfig.ONI_LAPS_BEFORE_DROP_MAX)
	var earliest := oni_angle + TAU * laps
	var target := seat_angle(drop_target_seat)
	# earliest 以降で、はじめて相手の真後ろを通る角度
	drop_angle = target + ceilf((earliest - target) / TAU) * TAU


## 落とす相手を、座っている人から選び直す(ボットの鬼。今の位置から先で、はじめて後ろを通るとき)
func _plan_drop_from_here() -> void:
	var seats := _occupied_seats()
	if seats.is_empty():
		return
	drop_target_seat = seats[rng.randi_range(0, seats.size() - 1)]
	var target := seat_angle(drop_target_seat)
	var earliest := oni_angle + 0.001
	drop_angle = target + ceilf((earliest - target) / TAU) * TAU


## 鬼が席の真後ろに来たとき: 本当に落とす/ニセで立ち止まる/そのまま通りすぎる
func _on_pass_behind_seat() -> void:
	var passed_seat := _seat_at_angle(oni_angle)
	seat_pass_age[passed_seat] = 0.0
	if phase == Phase.DROPPED and absf(oni_angle - (drop_angle + TAU)) < 0.001:
		# 一周して戻ってきても気づかれなかった: 落とされた人の負け
		var target := get_actor_at_seat(drop_target_seat)
		_finish(oni_id, target.id, "missed")
		return
	if phase == Phase.WALKING and absf(oni_angle - drop_angle) < 0.001:
		oni_pause_left = GameConfig.ONI_PAUSE_TIME
		if not oni_is_player and _bot_milk_at_drop:
			# ボットの鬼: 落とす相手に牛乳をかけてから落とす(影が見えなくなる)
			_bot_milk_at_drop = false
			_milk(get_actor_at_seat(drop_target_seat))
		_drop()
	elif oni_is_player or scripted:
		# 人が鬼のときは、立ち止まるのも物音も牛乳も本人が決める(チュートリアルのボットの鬼は、台本のとおりだけ)
		return
	elif get_actor_at_seat(passed_seat) == null:
		# お手つきで抜けた人の空いた席: 立ち止まらない
		return
	elif _bot_milk_seat == passed_seat and oni_angle >= _bot_milk_after:
		_bot_milk_seat = -1
		oni_pause_left = GameConfig.ONI_PAUSE_TIME
		_milk(get_actor_at_seat(passed_seat))
	elif rng.randf() < GameConfig.DECOY_STOP_CHANCE:
		oni_pause_left = GameConfig.ONI_PAUSE_TIME
		if rng.randf() < GameConfig.BOT_ONI_FAKE_DROP_CHANCE:
			# ボットの鬼が、わざと「落とす音」を出す
			_emit_fake_drop()


## この人あてのスタンプを全部消す(点数は決めない)。鬼になった人・座っていない人に使う
func _drop_received(actor_id: int) -> void:
	for st in active_stamps.get(actor_id, []):
		events.append({"type": "stamp_end", "target": actor_id, "sender": st["sender"]})
	active_stamps.erase(actor_id)


func _tick_stamps(_delta: float) -> void:
	for id in active_stamps.keys():
		# (座っていない人(鬼・追いかける人・抜けた人)の頭の上には、スタンプを残さない)
		var ta := get_actor(int(id))
		if ta == null or ta.role != Role.SEATED:
			_drop_received(int(id))
			continue
		var list: Array = active_stamps[id]
		for st in list.duplicate():
			# 鬼が半周歩いたら消える(空いた枠に次のスタンプが届く)
			if oni_angle - st["born_angle"] >= GameConfig.STAMP_EXPIRE_LAPS * TAU:
				list.erase(st)
				_end_stamp(id, st, true)
		if list.is_empty():
			active_stamps.erase(id)


## スタンプを全部消す(追いかけっこが始まったとき・勝敗が出たとき)。
## judge = true なら、「まだ平気」の点数を消えるときと同じく決める
func _clear_stamps(judge: bool) -> void:
	for id in active_stamps.keys():
		for st in active_stamps[id]:
			_end_stamp(id, st, judge)
	active_stamps = {}


func _end_stamp(target_id: int, st: Dictionary, judge: bool) -> void:
	events.append({"type": "stamp_end", "target": target_id, "sender": st["sender"]})
	# 「まだ平気」「ニセかも」(見るな)で、出ている間に振り向かなかった:
	#   本当は落ちていた → だました / 本当に落ちていない → 教えた(振り向かずにすんだ)
	# いたずらっ子に書き換えられた言葉は、本人が押した言葉で決める: 本当のことを送っていたら「教えた」(損をしないように)
	if st.get("prank", false):
		if judge and st["scorable"] and st["truthful"] and not st["credited"]:
			st["credited"] = true
			_award_help(st, target_id)
		return
	if judge and not Stamps.says_look(st["kind"]) and st["scorable"] and not st["looked"]:
		if st["truthful"]:
			_award_help(st, target_id)
		else:
			_award_deceive(st, target_id)


## 教えた点。送ったときの役で点数が変わる(0点なら何もしない)
func _award_help(st: Dictionary, target_id: int) -> void:
	var points: int = {"normal": GameConfig.SCORE_HELP_NORMAL, "minion": GameConfig.SCORE_HELP_MINION,
			"oni": GameConfig.SCORE_HELP_ONI}[st["sender_role"]]
	var sender_id: int = st["sender"]
	# お手つきで抜けた人は、このラウンドは0点
	if points == 0 or _is_out(sender_id):
		return
	points *= score_mult()
	scores[sender_id] = scores.get(sender_id, 0) + points
	# 点が入ったことは送った本人にだけ知らせる(手下がばれないように)
	events.append({
		"type": "helped",
		"sender": sender_id,
		"target": target_id,
		"points": points,
		"private_to": sender_id,
	})


## だました点。送ったときの役で点数が変わる(0点なら何もしない)
func _award_deceive(st: Dictionary, target_id: int) -> void:
	var points: int = {"normal": GameConfig.SCORE_DECEIVE_NORMAL, "minion": GameConfig.SCORE_DECEIVE_MINION,
			"oni": GameConfig.SCORE_DECEIVE_ONI}[st["sender_role"]]
	var sender_id: int = st["sender"]
	# 称号のための回数(点にならなくても数える)
	_stat(sender_id, "deceived")
	_stat(target_id, "fooled")
	if st["sender_role"] == "minion":
		_stat(sender_id, "minion_deceived")
	if _is_out(sender_id) and Stamps.says_look(st["kind"]):
		# お手つきで抜けたあと、自分の言葉でほかの人をお手つきにさせた
		_stat(sender_id, "dragged")
	# お手つきで抜けた人は、このラウンドは0点
	if points == 0 or _is_out(sender_id):
		return
	points *= score_mult()
	scores[sender_id] = scores.get(sender_id, 0) + points
	events.append({
		"type": "deceived",
		"sender": sender_id,
		"target": target_id,
		"kind": st["kind"],
		"points": points,
		"private_to": sender_id,
	})


func _is_out(actor_id: int) -> bool:
	var a := get_actor(actor_id)
	return a != null and a.role == Role.OUT


func _tick_chase(delta: float) -> void:
	var oni := get_actor(oni_id)
	var chaser := get_actor(chaser_id)
	_run(chaser, delta, false)

	var sat := false
	if oni_entering:
		var seat_pos := seat_positions[vacant_seat]
		var to_seat := seat_pos - oni.position
		if to_seat.length() > 0.001:
			oni.yaw = atan2(-to_seat.x, -to_seat.z)
		oni.position = oni.position.move_toward(seat_pos, GameConfig.CHASE_SPEED * delta)
		sat = oni.position.distance_to(seat_pos) < 0.01
	else:
		_run(oni, delta, true)
		oni_entering = oni_angle >= oni_seat_angle
		# 鬼が最後の1周に入った(2周目の合図の音のため)
		if not _last_lap_told and GameConfig.CHASE_LAPS >= 2 and oni_angle >= oni_seat_angle - TAU:
			_last_lap_told = true
			events.append({"type": "last_lap"})

	# タッチ: 周回も数えて、追う人が鬼のすぐ後ろまで追いついたら。列がちがっても、輪の上で追いついた・追い越したらタッチ。
	# 体がすぐそばにいても、追う人がほぼ1周遅れ(鬼が後ろから近づいてきた)ならタッチにしない
	var gap_m := chaser_gap_m()
	var caught := gap_m <= GameConfig.TOUCH_DISTANCE * 0.5
	var near := gap_m <= GameConfig.TOUCH_DISTANCE * 1.5 and _flat_distance(chaser.position, oni.position) <= GameConfig.TOUCH_DISTANCE
	if caught or near:
		_finish(chaser_id, oni_id, "touched")
	elif sat:
		_sit(oni, vacant_seat)
		_finish(oni_id, chaser_id, "sat")


## 追う人が鬼から、輪の上で何メートル後ろにいるか(周回も数える。0 以下なら追いついた)
func chaser_gap_m() -> float:
	return (oni_angle - chaser_progress) * float(GameConfig.LANE_RADII[1])


## 走る人を1こま進める: 自動で前へ(鬼と同じ向き・同じ速さ)、選んだ列へ横に寄る、ジャンプ、障害物
func _run(a: Actor, delta: float, is_oni: bool) -> void:
	a.immune_left = maxf(a.immune_left - delta, 0.0)
	if a.slip_left > 0.0:
		a.slip_left -= delta
		return
	var side := 0.0
	var inner: float = GameConfig.LANE_RADII[0]
	var outer: float = GameConfig.LANE_RADII[GameConfig.LANE_RADII.size() - 1]
	if a.steer_by_stick:
		# 人: スティックを倒している間だけ、内側・外側へなめらかに動く(コースの端まで)
		side = clampf(a.run_r + a.steer * GameConfig.LANE_CHANGE_SPEED * delta, inner, outer) - a.run_r
		a.lane = nearest_lane(a.run_r + side)
	else:
		# ボット: ねらった列へ寄る
		var want: float = GameConfig.LANE_RADII[a.lane]
		side = clampf(want - a.run_r, -GameConfig.LANE_CHANGE_SPEED * delta, GameConfig.LANE_CHANGE_SPEED * delta)
	a.run_r += side
	var ang := oni_angle if is_oni else runner_angle(a)
	# 内側の近道は、少しだけ効く(LANE_SHORTCUT)。回る速さは「まん中の列に近づけた半径」で決める
	var mid: float = GameConfig.LANE_RADII[1]
	var eff_r := mid + (a.run_r - mid) * GameConfig.LANE_SHORTCUT
	var speed := GameConfig.CHASE_SPEED
	var castle := not is_oni and a.id == chaser_id and is_castle_round()
	if castle:
		# 砂のお城を抱えて走る人は、お城が大きいほど少し遅い。走ると砂がこぼれて小さくなる
		speed *= 1.0 - GameConfig.CASTLE_SLOW * castle_size
		castle_size = maxf(GameConfig.CASTLE_MIN, castle_size - speed * delta * GameConfig.CASTLE_SHRINK_PER_M)
	var step := speed * delta / maxf(eff_r, 0.5)
	ang += step
	if is_oni:
		ang = minf(ang, oni_seat_angle)
		oni_angle = ang
		oni_radius = a.run_r
	else:
		chaser_progress += step
	a.position = _ring_point(ang, a.run_r)
	# 走る向き(列を変えている間は少し斜め)
	var forward := Vector3(cos(ang), 0.0, -sin(ang))
	var outward := Vector3(sin(ang), 0.0, cos(ang))
	var dir := (forward * GameConfig.CHASE_SPEED + outward * side / maxf(delta, 0.0001)).normalized()
	a.yaw = atan2(-dir.x, -dir.z)
	_check_obstacles(a)


## 障害物にぶつかったら転ぶ(鬼も追いかける人も同じ)。よけるには左右に動くしかない。
## 重い物を持っている人(追いかける人)は、起き上がるまでが長い。バナナは踏むと消える
func _check_obstacles(a: Actor) -> void:
	if a.immune_left > 0.0:
		return
	var ang := runner_angle(a)
	for i in obstacles.size():
		var ob: Dictionary = obstacles[i]
		if absf(a.run_r - float(GameConfig.LANE_RADII[ob["lane"]])) > GameConfig.OBSTACLE_LANE_HALF:
			continue
		var arc := absf(wrapf(float(ob["angle"]) - ang, -PI, PI)) * a.run_r
		if arc > GameConfig.OBSTACLE_HIT_ARC:
			continue
		var t := GameConfig.SLIP_TIME
		if a.id == chaser_id:
			t *= lerpf(1.0, GameConfig.SLIP_HEAVY_MULT, item_weight())
		a.slip_left = t
		a.immune_left = t + GameConfig.HIT_IMMUNE_TIME
		_chase_slips[a.id] = int(_chase_slips.get(a.id, 0)) + 1
		if a.id == chaser_id and is_castle_round():
			# 転んだら、お城がザザーッと崩れて砂山に(起き上がったら、小さくなったお城を拾い直して走る)
			castle_size = maxf(GameConfig.CASTLE_MIN, castle_size * GameConfig.CASTLE_CRUMBLE_KEEP)
			events.append({"type": "castle_crumble", "actor": a.id, "pos": a.position, "size": castle_size})
		_stat_max(a.id, "max_slips", int(_chase_slips[a.id]))
		if ob["kind"] == "banana":
			obstacles.remove_at(i)
			_stat(a.id, "banana")
			if int(ob.get("sender", -1)) >= 0 and int(ob["sender"]) != a.id:
				_stat(int(ob["sender"]), "banana_hits")
		events.append({"type": "slip", "actor": a.id, "sender": ob["sender"], "kind": ob["kind"]})
		return


## 勝敗のあと: 演出 → 投票 → 発表 → 次のラウンド(ルールを動かす人だけが進める)
func _tick_vote(delta: float) -> void:
	if phase != Phase.RESULT or match_over:
		return
	if vote_wait > 0.0:
		vote_wait -= delta
		if vote_wait <= 0.0:
			vote_wait = 0.0
			voting_open = true
			vote_elapsed = 0.0
			events.append({"type": "vote_start"})
	elif voting_open:
		vote_elapsed += delta
		if vote_elapsed >= GameConfig.VOTE_TIMEOUT:
			close_vote()
		elif vote_recap_hold > 0.0 and vote_elapsed >= vote_recap_hold and _all_voted():
			# 振り返りの演出の間に全員が投票していたら、演出が終わってから発表
			close_vote()
	elif reveal_left > 0.0:
		# 発表の演出が終わったら、ルーム主が「次へ」を押すまで待つ(自動では進まない)
		reveal_left = maxf(reveal_left - delta, 0.0)


## 発表の演出が終わって、ルーム主の「次へ」を待っているか
func can_go_next() -> bool:
	return phase == Phase.RESULT and not match_over and not voting_open and vote_wait <= 0.0 and reveal_left == 0.0 \
			and not prank_reveal_on


## 発表の演出の長さ(この間は「次へ」を出さない)
static func reveal_time() -> float:
	return GameConfig.REVEAL_ARROWS_TIME + GameConfig.REVEAL_DRUM_TIME + GameConfig.REVEAL_SHOW_TIME \
			+ GameConfig.REVEAL_POINTS_TIME + GameConfig.REVEAL_HOLD_TIME


## 手下を当てる投票ができる人(手下以外の全員。鬼も: 鬼は手下がだれか知らない)。全員がそろうまでは入れ直せる
func can_vote(actor_id: int) -> bool:
	return voting_open and get_actor(actor_id) != null and not is_minion(actor_id)


## 投票の前の「振り返り」の演出の間は、全員が投票しても発表に進まない秒数(main がふつうの試合で VOTE_RECAP_TIME にする。
## テストやチュートリアルでは 0 = すぐ発表)
var vote_recap_hold := 0.0


func _all_voted() -> bool:
	for a in actors:
		if not is_minion(a.id) and not votes.has(a.id):
			return false
	return true


## 投票する人の数(手下以外の全員)。参加者は手下がだれか知らないので、ホストから届いた数
var _snap_voter_count := -1


func voter_count() -> int:
	if _snap_voter_count >= 0:
		return _snap_voter_count
	var n := 0
	for a in actors:
		if not is_minion(a.id):
			n += 1
	return n


## ルーム主の「発表へ」: 投票が始まって VOTE_SKIP_DELAY 秒たっていれば、投票していない人がいても発表へ
func can_skip_vote() -> bool:
	return voting_open and vote_elapsed >= maxf(GameConfig.VOTE_SKIP_DELAY, vote_recap_hold)


func skip_vote() -> bool:
	if not can_skip_vote():
		return false
	close_vote()
	return true


## 投票の相手にできる人(自分と鬼以外。鬼は手下ではないので)
func vote_candidates(voter_id: int) -> Array:
	var out := []
	for a in actors:
		if a.id != voter_id and a.id != oni_id:
			out.append(a.id)
	return out


## 手下だと思う人に投票する(1人だけ。入れ直すと前の票は消える)。全員が投票したら発表。投票できたら true
func cast_vote(voter_id: int, target_id: int) -> bool:
	if not can_vote(voter_id) or not (target_id in vote_candidates(voter_id)):
		return false
	votes[voter_id] = target_id
	events.append({"type": "voted", "voter": voter_id})
	if _all_voted() and vote_elapsed >= vote_recap_hold:
		close_vote()
	return true


## 投票を締めきって発表する: 手下に当てた人(手下が2人なら、どちらかに当てた人)に +SCORE_VOTE_CORRECT。
## 手下ごとに: 1票も入らなかったら「だましきった!」で手下に +SCORE_MINION_FOOLED、投票した全員が入れたら「バレバレ!」。
## 投票していない人は、投票なし。発表の演出のあと、ルーム主の「次へ」で次のラウンドへ
func close_vote() -> void:
	if not voting_open and vote_wait <= 0.0:
		return
	voting_open = false
	vote_wait = 0.0
	var correct := []
	var tally := {}
	for voter in votes:
		var target: int = votes[voter]
		tally[target] = int(tally.get(target, 0)) + 1
		if is_minion(target):
			correct.append(voter)
			_stat(voter, "vote_correct")
			scores[voter] = scores.get(voter, 0) + GameConfig.SCORE_VOTE_CORRECT * score_mult()
	# 名探偵: 当てた人が投票した人の半分以下のとき、当てた人だけ(みんながだまされる中で見抜いた)
	if not correct.is_empty() and correct.size() * 2 <= votes.size():
		for v in correct:
			_stat(v, "vote_sharp")
	# 投票で集めた票: 手下じゃない人は「疑われた」票、手下は「ほぼノーマーク」(0〜1票)
	var top_votes := 0
	for id in tally:
		top_votes = maxi(top_votes, int(tally[id]))
	for a in actors:
		var got_votes := int(tally.get(a.id, 0))
		if is_minion(a.id):
			if got_votes <= 1 and not votes.is_empty():
				_stat(a.id, "minion_low_votes")
		else:
			if got_votes > 0:
				_stat(a.id, "votes_innocent", got_votes)
			if got_votes > 0 and got_votes == top_votes:
				_stat(a.id, "top_voted_innocent")
	var fooled := []
	var busted := []
	for m in minion_ids:
		var got: int = int(tally.get(m, 0))
		if got == 0:
			fooled.append(m)
			# 投票した全員をだました
			_stat(m, "minion_deceived", votes.size())
			scores[m] = scores.get(m, 0) + GameConfig.SCORE_MINION_FOOLED * score_mult()
		elif got == votes.size():
			busted.append(m)
	result["voting"] = false
	result["votes"] = votes.duplicate()
	result["vote_correct"] = correct
	result["scores"] = scores.duplicate()
	reveal_left = reveal_time()
	events.append({"type": "vote_result", "votes": votes.duplicate(), "correct": correct, "tally": tally,
			"minions": minion_ids.duplicate(), "fooled": fooled, "busted": busted, "scores": scores.duplicate()})


## 停電が終わって電気がつく(停電中でなければ何もしない)
func _lights_on() -> void:
	_blackout_angle = INF
	_blackout_end_angle = INF
	if blackout:
		blackout = false
		events.append({"type": "lights_on"})


func _finish(winner_id: int, loser_id: int, reason: String) -> void:
	_lights_on()
	phase = Phase.RESULT
	# 蜃気楼はラウンドの終わりで必ず終わる(ネタばらし用の記録もここで確定)
	if mirage_on and not mirage_done:
		_end_mirage()
	result = {"winner": winner_id, "loser": loser_id, "reason": reason}
	match reason:
		"sat":
			scores[winner_id] += GameConfig.SCORE_ONI_SAT * score_mult()
			_stat(winner_id, "escaped")
			# あと一歩: 追いかけた人が、あと少しで追いつけた
			if loser_id >= 0 and chaser_gap_m() / GameConfig.CHASE_SPEED <= Titles.SO_CLOSE_SECONDS:
				_stat(loser_id, "so_close")
			if is_night() and item_index() == Items.NIGHT_SKELETON:
				_stat(loser_id, "skeleton_fail")
		"missed":
			scores[winner_id] += GameConfig.SCORE_ONI_UNNOTICED * score_mult()
			_stat(loser_id, "missed")
			# いたずらっ子に「見るな」に書き換えられた言葉のせいで見逃した: 送った人は「いたずらっ子の被害者」
			for p in prank_log:
				if int(p["target"]) == loser_id and not Stamps.says_look(str(p["flipped"])):
					_stat(int(p["sender"]), "prank_victim")
					_set_words(int(p["sender"]), "prank_words", [sender_word(int(p["sender"]), str(p["orig"])), sender_word(int(p["sender"]), str(p["flipped"]))])
			_stat(winner_id, "ninja")
			if _drop_in_blackout:
				_stat(loser_id, "blackout_missed")
			if _drop_mona:
				_stat(loser_id, "mona_missed")
		"all_out":
			scores[winner_id] += GameConfig.SCORE_ONI_ALL_OUT * score_mult()
		"touched":
			scores[winner_id] += GameConfig.SCORE_CHASER_TOUCHED * score_mult()
			_stat(winner_id, "touched")
			_stat(loser_id, "oni_caught")
			if int(_chase_slips.get(winner_id, 0)) == 0:
				_stat(winner_id, "clean_catch")
	if loser_id >= 0:
		scores[loser_id] += GameConfig.SCORE_LOSE * score_mult()
	# 表示中のスタンプは、ここで消える(「まだ平気」の点もここで決まる)
	_clear_stamps(true)
	# 鬼が勝ったら、手下にも点(手下が負けた本人のとき・お手つきで抜けたときはもらえない)
	var minion_bonus := false
	var bonuses := {}
	for m in minion_ids:
		var got: bool = (reason == "sat" or reason == "missed" or reason == "all_out") and m != loser_id and not _is_out(m)
		if got:
			scores[m] += GameConfig.SCORE_MINION_ONI_WIN * score_mult()
			minion_bonus = true
		bonuses[m] = got
	result["minion"] = minion_id
	result["minions"] = minion_ids.duplicate()
	result["minion_bonus"] = minion_bonus
	result["minion_bonuses"] = bonuses
	last_minion_ids = minion_ids.duplicate()
	# 勝ち負けの演出を見せてから、手下を当てる投票を始める(手下以外の全員。鬼も)
	votes = {}
	voting_open = false
	vote_elapsed = 0.0
	reveal_left = -1.0
	vote_wait = GameConfig.VOTE_INTRO_TIME
	if reason == "missed":
		# 見逃しの答え合わせ: 気づかなかった人に届いたスタンプ(送った人・言葉・ホントかウソか)と、落とした場所。
		# 演出のぶん、投票の時間をのばす
		var to_loser := []
		for st in stamp_log:
			if st["target"] == loser_id:
				to_loser.append(st.duplicate())
		result["missed_stamps"] = to_loser
		result["drop_angle"] = drop_angle
		result["drop_pos"] = handkerchief_position
		vote_wait = GameConfig.MISSED_SCENE_TIME
	result["voting"] = true
	result["scores"] = scores.duplicate()
	for a in actors:
		a.move_dir = Vector3.ZERO
	var e := result.duplicate()
	e["type"] = "result"
	events.append(e)


## 称号のための回数を足す
func _stat(actor_id: int, key: String, n: int = 1) -> void:
	if actor_id < 0:
		return
	if not match_stats.has(actor_id):
		match_stats[actor_id] = {}
	match_stats[actor_id][key] = int(match_stats[actor_id].get(key, 0)) + n


func _stat_min(actor_id: int, key: String, v: int) -> void:
	if actor_id < 0:
		return
	if not match_stats.has(actor_id):
		match_stats[actor_id] = {}
	match_stats[actor_id][key] = mini(int(match_stats[actor_id].get(key, v)), v)


func _stat_max(actor_id: int, key: String, v: int) -> void:
	if actor_id < 0:
		return
	if not match_stats.has(actor_id):
		match_stats[actor_id] = {}
	match_stats[actor_id][key] = maxi(int(match_stats[actor_id].get(key, 0)), v)


## だれからも言葉を受け取らずに見つけた(野生の勘)
func _count_instinct(actor_id: int) -> void:
	for st in stamp_log:
		if st["target"] == actor_id:
			return
	_stat(actor_id, "instinct")


func _count_found(actor_id: int) -> void:
	_stat(actor_id, "found")
	if lightning_left > 0.0:
		_stat(actor_id, "found_lightning")


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _seat_at_angle(angle: float) -> int:
	var n := seat_count
	return posmod(roundi(angle / TAU * n), n)


func _drop() -> void:
	phase = Phase.DROPPED
	handkerchief_on_floor = true
	handkerchief_position = _ring_point(drop_angle, GameConfig.DROP_RADIUS)
	var drop_ev := {
		"type": "dropped",
		"seat": drop_target_seat,
		"pos": handkerchief_position,
		"weight": item_weight(),
	}
	if mirage_on and not mirage_done:
		# 蜃気楼チームには本物の落ちる音を聞かせない(チームごとに「落ちた音」は1回だけ: 本物が見える人は本物、チームはニセ)
		_mirage_after_real_drop()
		if not mirage_fakes_shown.is_empty() or not _mirage_plan.is_empty():
			drop_ev["not_for"] = mirage_team()
	events.append(drop_ev)
	# 振り向いたまま待っていた人の後ろに落とした場合は、その場で見つかる
	var target := get_actor_at_seat(drop_target_seat)
	if target:
		_stat(target.id, "dropped_on")
		round_dropped_on = target.id
		round_drop_t = _round_time
		# (晴れたあとに落としたときも、ネタばらしの左のパネルに本物の場所を出す)
		if mirage_on and (not mirage_done or mirage_cleared_by >= 0) and not mirage_replay.is_empty():
			mirage_replay["real"] = {"seat": drop_target_seat, "angle": oni_angle}
	_drop_in_blackout = blackout
	_drop_mona = is_night() and item_index() == Items.NIGHT_MONA_LISA
	if target and target.looking_back:
		events.append({"type": "found", "actor": target.id})
		round_found_t = _round_time
		_count_found(target.id)
		_count_instinct(target.id)


func _sit(actor: Actor, seat: int) -> void:
	actor.role = Role.SEATED
	actor.seat_index = seat
	actor.position = seat_positions[seat]
	actor.yaw = seat_yaws[seat]


## 鬼が歩く輪の上、角度 angle の位置に置き、進行方向(角度が増える向き)を向かせる。
func _place_on_walk_ring(actor: Actor, angle: float) -> void:
	actor.seat_index = -1
	actor.position = _ring_point(angle, GameConfig.ONI_WALK_RADIUS)
	actor.yaw = angle - PI / 2.0


func _ring_point(angle: float, radius: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle)) * radius
