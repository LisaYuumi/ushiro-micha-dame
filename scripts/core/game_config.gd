class_name GameConfig
extends RefCounted
## ゲームの調整用の数値をまとめた場所。
## 遊びながら変えたい数値は、すべてここに置く。

# --- 配置 ---
## 席の数(座る人の数。鬼は別に1人なので、全部で SEAT_COUNT + 1 人。企画書は4〜8人)
const SEAT_COUNT := 7
## 選べる人数(全員の数 = 席 + 鬼1人)。ロビーの「− 8人 +」で1人ずつ選ぶ
const PLAYER_COUNT_MIN := 5
const PLAYER_COUNT_MAX := 10
const PLAYER_COUNT_DEFAULT := 8
## 届いたスタンプの送り主を「だれか」にする席の数(この数以下。5席 = 6人まで)
const STAMP_ANON_MAX_SEATS := 5
## 重い機種(画面が細かいスマホなど。devicePixelRatio 1.5 以上)で、3D の細かさを自動で下げる(文字やボタンはそのまま)。
## 遊んでいる間 AUTO_QUALITY_WINDOW 秒ごとに平均のコマ数を見て、AUTO_QUALITY_FPS より少なければ一段下げる(上げはしない)
const AUTO_QUALITY_FPS := 40.0
const AUTO_QUALITY_WINDOW := 4.0
const AUTO_QUALITY_STEPS := [1.0, 0.8, 0.65, 0.5]
## 席が並ぶ輪の半径(メートル)
const RING_RADIUS := 3.0
## 鬼が歩く輪の半径(席の輪より外側)
const ONI_WALK_RADIUS := 4.3
## ハンカチが落ちる位置の半径(席の真後ろ。背もたれに隠れない距離)
const DROP_RADIUS := 3.8

# --- 鬼の動き ---
## 鬼が歩く速さ(メートル/秒)。1周 約46秒(席の後ろで止まる時間込み)。
## 遅いほど、スタンプを送ったり考えたりする時間が長くなる
const ONI_WALK_SPEED := 0.7
## 席の後ろで立ち止まる時間(秒)。本当に落とすときも、ニセの物音のときも同じ
const ONI_PAUSE_TIME := 1.5
## 席の後ろを通るたびに、ニセで立ち止まる確率(0〜1)。
## 1.0 = 毎回どの席の後ろでも止まる(止まったことでは、どこに落としたかわからない)
const DECOY_STOP_CHANCE := 1.0
## ボットの鬼が、立ち止まったときに「落とす音」(本物と同じ置く音)をわざと出す確率(0〜1)
const BOT_ONI_FAKE_DROP_CHANCE := 0.15
## ハンカチを落とすまでに最低何周歩くか(この範囲でランダム)
const ONI_LAPS_BEFORE_DROP_MIN := 0.3
const ONI_LAPS_BEFORE_DROP_MAX := 1.0

# --- 音 ---
## 足音を鳴らす間隔(歩いた距離・メートル)
const FOOTSTEP_STRIDE := 0.7
## 足音の大きさ(dB。小さいほど静か)
const FOOTSTEP_VOLUME_DB := -1.0
## 足音が聞こえる広さ(大きいほど遠くまで聞こえる)。大きすぎると鬼の場所が簡単にわかってしまう
const FOOTSTEP_UNIT_SIZE := 2.6
## 追いかけっこの足音(走る): 歩幅(メートル)と大きさ(dB)
const RUN_STRIDE := 0.8
const RUN_STEP_VOLUME_DB := -6.0
## 環境音の大きさ(dB): 校庭のざわめき・時計・カーテン(ごく小さく)
const AMBIENT_VOLUME_DB := -33.0
const CLOCK_VOLUME_DB := -22.0
const CURTAIN_VOLUME_DB := -20.0
## ハンカチを置いた音(とニセの物音)の大きさ(dB)。ハンカチは足音にまぎれるくらい小さく
const DROP_VOLUME_DB := -8.0
## 置いた音が、この距離(メートル)より離れると急に小さくなる。
## 小さいほど「自分のすぐ後ろ」でないと聞こえない
const DROP_SOUND_RANGE := 1.2

# --- 見え方 ---
## 自分の席から見える左右の幅(度)。画面の形(横長のスマホなど)に関係なく同じになる。
## 両どなりの人の姿まで見える広さ。両どなりの後ろに落ちた物は、見え方のルール
## (GameState.can_see_behind)で自分の画面には映さない
const SEAT_CAM_HFOV := 100.0
## 5人で遊ぶ(席が4〜5つ)ときの見える幅。席が少ないほど両どなりが正面寄りになるので狭くてよい
const SEAT_CAM_HFOV_SMALL := 80.0

# --- 振り向き ---
## 振り向くのにかかる時間(秒)
const LOOK_BACK_TIME := 0.15
## 前を向いているときのカメラの下向き角度(度)
const SEAT_CAM_PITCH_FRONT := -16.0
## 前を向いているとき、カメラを頭より後ろ・上に引く量(メートル)。輪の全体と正面の人の顔が見えるように。
## 両どなりは画面の端に少し見えるくらいになる
const SEAT_CAM_BACK := 0.6
const SEAT_CAM_HEIGHT := 1.8
## 振り向いたときのカメラの高さ(頭の位置)
const SEAT_CAM_HEIGHT_BACK := 1.45
## 振り向いたときのカメラの下向き角度(度)。床のハンカチが見えるように深く
const SEAT_CAM_PITCH_BACK := -55.0
## 振り向いたとき、頭が後ろへ乗り出す距離(メートル)
const LOOK_BACK_LEAN := 0.2
## 「お手つき!」などの表示時間(秒)
const MESSAGE_TIME := 1.5

# --- 追いかけっこ ---
## 鬼が輪の外側を何周したら、空いた席に座れるか(座れたら鬼の勝ち。それまでにタッチされたら負け)
const CHASE_LAPS := 2
## 鬼と追いかける人の走る速さ(メートル/秒)。同じ速さ。走るのは自動
const CHASE_SPEED := 3.2
## この距離(メートル)まで近づいたらタッチ成立
const TOUCH_DISTANCE := 1.0
## コースの3つの列(内・まん中・外)の、輪の中心からの距離(メートル)。内側ほど近道
const LANE_RADII := [3.8, 4.4, 5.0]
## 内側の近道がどれだけ効くか(1 = 本当の近道どおり、0 = どの列でも同じ)。
## 1 だと内側が外側より約3割速く回れて、追う人が強すぎたので弱めてある(内側とまん中の差は約6%)
const LANE_SHORTCUT := 0.4
## 横に動く速さ(メートル/秒)。人はスティックを左右に倒している間だけ、この速さで内側・外側へ動く
## (ボットは、ねらった列へこの速さで寄る)
const LANE_CHANGE_SPEED := 3.0
## 障害物にぶつかる距離(通り道にそって・メートル)と、同じ列とみなす横のずれ(メートル)
const OBSTACLE_HIT_ARC := 0.4
const OBSTACLE_LANE_HALF := 0.38
## 障害物の数(毎回この範囲でランダム)と、障害物どうしの最低の間かく(メートル、まん中の列で)。
## 走りはじめの人の前、OBSTACLE_START_CLEAR メートルには置かない
const OBSTACLE_COUNT_MIN := 4
const OBSTACLE_COUNT_MAX := 7
const OBSTACLE_MIN_GAP := 2.2
const OBSTACLE_START_CLEAR := 3.5
## 障害物の種類と、その割合(どれも左右に動いてよける。ジャンプはない)
const OBSTACLE_KINDS := {"bucket": 0.5, "chair": 0.25, "desk": 0.25}
## 重い物を持って転ぶと、起き上がるまでがこの倍まで長くなる(教卓で最大)
const SLIP_HEAVY_MULT := 2.2
## 転んだあと、この秒数は同じ障害物にもう一度ぶつからない
const HIT_IMMUNE_TIME := 0.6
## ボットが障害物に気づかずにぶつかる確率(同じ速さなので、ぶつかるとタッチや逃げ切りのチャンスになる)
const BOT_DODGE_MISS := 0.25

# --- ボット ---
## 後ろにハンカチを落とされたボットが気づくまでの時間(秒)。この範囲でランダム。
## 鬼がもう一周してくるまで(約46秒)に気づかなければ見逃し
const BOT_NOTICE_TIME_MIN := 10.0
const BOT_NOTICE_TIME_MAX := 46.0

# --- 追いかけるときのカメラ ---
## 自分が追いかけるとき、カメラを輪の外側のどれだけ後ろ・上に置くか(メートル)
const CHASE_CAM_DISTANCE := 3.2
## 走る人の、どれだけ先を見るか(メートル。後ろから追うカメラ)
const CHASE_CAM_LOOK_AHEAD := 4.0
const CHASE_CAM_HEIGHT := 2.4
## 自分が鬼のときのカメラ(追いかける人より近く。鬼の背中ごしに輪が見えるくらい)
const ONI_CAM_DISTANCE := 1.9
const ONI_CAM_HEIGHT := 2.0
## 鬼のカメラが見る高さ(鬼の足もとからの高さ)。座っている人の頭と名札まで映るように、少し上を見る
const ONI_CAM_LOOK_HEIGHT := 1.5

# --- スタンプ ---
## 1人に同時に表示されるスタンプの数(早い者勝ち。空きができたら次が届く)
const STAMP_SLOTS := 3
## 自分に届いた言葉のカードを同時に出しておく数(多くなったら、いちばん古いものから消す。時間では消さない。ラウンドが終わったら全部消す)
const MY_STAMP_CARDS := 3
## 点が入った理由のふきだし(「+1 dogを助けた!」)を出しておく秒数
const SCORE_REASON_TIME := 1.5
## ロビーのうしろの教室: カメラが回る速さ(ラジアン/秒)
const LOBBY_CAM_SPEED := 0.06
## ほかの人どうしの言葉: 頭の上に出す数(今その人が持っている言葉を全部。新しいものが上。STAMP_SLOTS と同じにする)
const HEAD_STAMP_CHIPS := 3
## 歩いている鬼が前を通って、頭の上の言葉と重なっている間に薄くするか(いまは薄くしない。ちらついて変に見えたので。
## 言葉はいつも同じ濃さで、鬼より手前に出る)と、薄くするときの濃さ
const STAMP_DIM_UNDER_ONI := false
const STAMP_UNDER_ONI_ALPHA := 0.35
## カメラが動く画面(鬼の画面・追いかけっこなど)のスタンプ: 頭が上のUIの帯の中に入ったときの薄さ
const STAMP_UNDER_BAND_ALPHA := 0.35
## カメラが動く画面: 遠くの人のスタンプは少し小さく・少し薄く(STAMP_FAR_NEAR m までは そのまま、STAMP_FAR_FAR m で いちばん小さい)
const STAMP_FAR_NEAR := 4.0
const STAMP_FAR_FAR := 10.0
const STAMP_FAR_SCALE := 0.85
const STAMP_FAR_ALPHA := 0.85
## 自分に届いた言葉: 送った人の席から紙飛行機が飛んでくる時間(秒)・紙飛行機の大きさ
const STAMP_PLANE_TIME := 0.4
const STAMP_PLANE_SIZE := 34.0
## 開いたカード: 言葉の文字の大きさ・ふち(送った人の色)の太さ・画面の下からの高さ(スティックの上)
const STAMP_CARD_FONT := 26
const STAMP_CARD_FROM_FONT := 17
const STAMP_CARD_BORDER := 5
const STAMP_CARD_BOTTOM := 96.0
## 届いたカードを、まず画面の下のまん中で少し大きめに見せる秒数と大きさ(そのあと左のカード置き場へ)
const STAMP_CARD_INTRO_TIME := 0.6
## 同時に届いた言葉を、1通ずつ順番に届ける間かく(秒)
const STAMP_ARRIVE_INTERVAL := 1.0
const STAMP_CARD_POP_SCALE := 1.5
## 届いたスタンプは、鬼がこの周数だけ歩いたら消える(0.5 = 半周)
const STAMP_EXPIRE_LAPS := 0.5
## 1人が1ラウンドに送れる数。-1 = 何回でも送れる(同じ相手には1ラウンド1回まで)
const STAMPS_PER_ROUND := -1
## 席がこの数以上のとき(8人で遊ぶとき)は、両どなりにはスタンプを送れない
const STAMP_NEIGHBOR_BLOCK_MIN_SEATS := 6
## 普通のボットが、見える相手に本当のことを言う確率(0〜1)
const BOT_NORMAL_HONEST_CHANCE := 0.9
## 普通のボットが、後ろが見えない相手(5人のときの両どなり)に当てずっぽうで「落ちてる!」と言う確率
const BOT_GUESS_LOOK_CHANCE := 0.3
## 手下ボットが本当のことを言う確率(バレにくいように、ウソは鬼の役に立つときに絞る)
## 後ろに何もない人には、ふだんは本当のことを言う(ウソは2割だけ)/落とされた人には「平気」とウソをつきやすい
const BOT_MINION_HONEST_WHEN_EMPTY := 0.8
const BOT_MINION_HONEST_WHEN_DROPPED := 0.35
## 鬼ボットが本当のことを言う確率と、スタンプを送る間隔(秒)
const BOT_ONI_HONEST_CHANCE := 0.3
const BOT_ONI_STAMP_INTERVAL_MIN := 10.0
const BOT_ONI_STAMP_INTERVAL_MAX := 20.0
## ボットが届いたスタンプを信じて振り向く確率のもと(性格でかわる)
const BOT_TRUST_CHANCE := 0.6
## ボットが、前のラウンドで手下だった人のスタンプを数えるときの重さ(1 = ふつう)
const BOT_PREV_MINION_WEIGHT := 0.3
## ボットが、鬼から届いたスタンプを数えるときの重さ(鬼はだいたい嘘なので、あまり信用しない)
const BOT_ONI_STAMP_WEIGHT := 0.3
## ボットがスタンプを送る間隔(秒)。この範囲でランダム(性格でかわる)
const BOT_STAMP_INTERVAL_MIN := 8.0
const BOT_STAMP_INTERVAL_MAX := 18.0
## ボットは、鬼がこの秒数以内に後ろを通った人にだけスタンプを送る
## (鬼が通ってもいないのに「落ちてる!」と言わないように)
const BOT_STAMP_RECENT_PASS := 10.0 # STAMP_SCORE_RECENT_PASS と同じにしておく
## ボットが振り向いてから前を向くまで(秒)
const BOT_LOOK_TIME := 0.8
## ボットは、鬼が自分の後ろを通ってからこの秒数がたつまで振り向かない(気づいたとき・声やスタンプでも)。
## 鬼が一度も後ろを通っていないときも振り向かない。置いた瞬間に振り向かれると、逃げる鬼に
## バナナを置く間がなくなるため
const BOT_TURN_MIN_AFTER_PASS := 5.0

# --- 人が鬼をやるとき ---
## 歩く速さの範囲(メートル/秒)。スティック左でゆっくり、右で速く。何もしなければ ONI_WALK_SPEED
const ONI_WALK_SPEED_MIN := 0.3
const ONI_WALK_SPEED_MAX := 1.2
## 人の鬼の「落とす」: 押したら、いちばん近い人の席のうしろに自動で落ちる(真うしろでなくてよい)。
## 落とせるのは、その席を中心に、となりの席までのきょりの DROP_REACH_RATIO まで(輪にそって)。
## ただし、席と席のまん中から、席の間の DROP_MIDDLE_DEAD_RATIO 以内では落とせない(どちらに落ちるか分かりにくいので)。
## 2つのうち、せまいほうが効く(0.6 と 0.1 なら、席から席の間の 0.4 まで。まん中の 2割 は落とせない)
const DROP_REACH_RATIO := 0.6
const DROP_MIDDLE_DEAD_RATIO := 0.1
## この周数を歩いても落とさなければ、次の席の後ろで自動的に落とす
const ONI_MAX_LAPS_BEFORE_DROP := 4
## 鬼の「ふり」の物音で、その席のボットがだまされて振り向く確率(0〜1)
const BOT_FEINT_FOOL_CHANCE := 0.2

# --- 試合 ---
## 1試合のラウンド数(ふつう)。ひとりは準備画面、オンラインはホストが待合室・試合のあとの画面で ROUNDS_CHOICES から選ぶ。
## 落とし物は、ラウンド数が5なら Items の順に全部。3なら1番軽いものと、残りからランダムに2つ(軽い順)
const ROUNDS_PER_MATCH := 3
## 選べるラウンド数: 3(ふつう)/ 5(じっくり)
const ROUNDS_CHOICES := [3, 5]
## 点数(企画書の仮の点数表)
const SCORE_ONI_SAT := 3
## 鬼が最後まで気づかれなかった(落とされた人が気づかないまま鬼が1周した)とき / 座っている人が全員お手つきで抜けたときの、鬼の点数
## (前は鬼には点が入らず、手下の +2 だけだった。鬼が勝つ形はどれも同じ点にしておく)
const SCORE_ONI_UNNOTICED := 3
const SCORE_ONI_ALL_OUT := 3
const SCORE_CHASER_TOUCHED := 3
## 負けた人(座られた・タッチされた・気づかなかった)
const SCORE_LOSE := -3
## スタンプの点数(教えた・だました)は、鬼が相手の後ろを通ってからこの秒数以内に送ったものだけ
const STAMP_SCORE_RECENT_PASS := 10.0
## スタンプの点数(送った人の役ごと)。
## 教えた: 本当の「落ちてる!」などで相手が振り向けた / 本当の「まだ平気」で相手が振り向かずにすんだ
## だました: 嘘の「落ちてる!」などで相手がお手つき / 嘘の「まだ平気」で相手が振り向かなかった
const SCORE_HELP_NORMAL := 1
const SCORE_DECEIVE_NORMAL := 0
const SCORE_HELP_MINION := 0
const SCORE_DECEIVE_MINION := 1
const SCORE_HELP_ONI := 0
const SCORE_DECEIVE_ONI := 1
## 8人のとき(席がこの数以上)、手下が2人になる確率
const MINION_TWO_MIN_SEATS := 7
const MINION_TWO_CHANCE := 0.33
## 勝敗のあとの、手下を当てる投票(教室のまま。話し合いの時間を兼ねる。残り時間は出さない)
## 手下に投票した人の点数 / 手下に1票も入らなかったときの手下の点数(だましきった!)
const SCORE_VOTE_CORRECT := 1
const SCORE_MINION_FOOLED := 1
## 勝ち負けの演出(見出しの文字)を見せてから投票を始めるまでの秒数(見逃しのときは MISSED_SCENE_TIME)
const VOTE_INTRO_TIME := 2.2
## ルーム主の「発表へ」は、投票が始まってこの秒数たってから押せる(押し間違いを防ぐ)
const VOTE_SKIP_DELAY := 5.0
## 投票の前の「振り返り」の演出の長さ(秒)。この間は、全員が投票しても発表に進まない(GameState.vote_recap_hold)
const VOTE_RECAP_TIME := 7.5
## 点数を出す場面(あとで調整できるように、それぞれ切りかえられる)。全員の点数を常に出すことはしない
## - プレイ中: 1位の人(同点なら全員)の名札に小さな👑 / 右上に自分の順位「3位」
## - ラウンドの合間: 順位と点数の一覧を ROUND_STANDINGS_TIME 秒(タップで閉じる。上がった人↑・下がった人↓)
## - 言葉を送る相手を選んでいる間: 名札の横に今の点数を小さく
## (プレイ中に出す順位・点数は、そのラウンドが始まったときの点数。途中の「だました」の点で手下が分からないように)
const SHOW_LEADER_CROWN := true
const SHOW_MY_RANK := true
const SHOW_ROUND_STANDINGS := true
const ROUND_STANDINGS_TIME := 3.0
const SHOW_SCORES_WHEN_PICKING := true
## 画面には出さないが、投票が始まってこの秒数たったら自動で発表へ(ルーム主がいなくなったときの安全策)
const VOTE_TIMEOUT := 120.0
## 発表の演出の秒数: 票が飛ぶ / ため(ドラムロール) / 手下の発表 / 点数 / ルーム主の「次へ」が出るまでの余韻
## (発表のあとは、ルーム主が「次へ」を押すまで、手下が出た画面のまま待つ)
const REVEAL_ARROWS_TIME := 1.0
const REVEAL_DRUM_TIME := 0.5
const REVEAL_SHOW_TIME := 1.0
const REVEAL_POINTS_TIME := 0.5
const REVEAL_HOLD_TIME := 0.4
## 見逃しの演出(トントン→振り向く→顔のアップ→放心→とぼとぼ)のぶん、投票を始めるのを遅らせる(秒)
## (下の演出の秒数の合計より長くしておく)
const MISSED_SCENE_TIME := 6.0
## 見逃しの演出を、タップでとばせるようになるまでの秒数(思わず押したタップで、演出がとばないように)
const MISSED_SKIP_GRACE := 2.0
## 見逃しの演出の秒数: トントンから振り向きはじめるまで / 振り向いてから顔のアップまで / 顔のアップ / 放心(チーン)
const MISSED_LOOK_TIME := 0.7
const MISSED_TURN_TIME := 0.35
const MISSED_FACE_TIME := 1.3
const MISSED_CHIIN_TIME := 1.2
## ボットが投票するまでの時間(秒。この範囲でランダム)
const BOT_VOTE_DELAY_MIN := 1.0
const BOT_VOTE_DELAY_MAX := 4.0
## 鬼が勝った(席に座れた・最後まで気づかれなかった)とき、手下の点数(手下が負けた本人のときはもらえない)
const SCORE_MINION_ONI_WIN := 2
## 最終ラウンドは、そのラウンドで入る点数(プラスもマイナスも)を全部この倍にする(逆転できるように)
const FINAL_ROUND_MULT := 2
## ラウンドの合間の順位: 順位が変わった人の行が入れかわる秒数
const STANDINGS_SWAP_TIME := 0.5
## 1ラウンドに振り向ける回数(「拾う」も1回使う)。追いかけっこ中・勝敗が出た後は数えない
const LOOKS_PER_ROUND := 2
## 外れの振り向き(お手つき)は減点しない。1回でもしたら輪から抜けて、そのラウンドは0点。
## 外れの回数は、表情(困り眉→汗だく→放心)と、だました人の点数に使う
## この回数外れると、顔が放心顔になる(見た目だけ)
const OTETSUKI_DAZED_COUNT := 3

# --- 落とし物の重さ(重さ 0 = ハンカチ、1 = 教卓) ---
## 置く音の大きさ(dB)と、聞こえる距離。重いほど大きく遠くまで
const DROP_VOLUME_DB_HEAVY := 6.0
const DROP_SOUND_RANGE_HEAVY := 8.0
## 落とすまで鬼が持ち歩く間の速さの倍率
const ONI_CARRY_SPEED_HEAVY := 0.8
## ボットが気づくまでの時間の倍率(重いほど音が大きく、早く気づく)
const BOT_NOTICE_HEAVY := 0.45

# --- 鬼の影 ---
## 鬼が自分の後ろのこの距離(メートル)以内に来ると、自分の前の床に影が映る
const ONI_SHADOW_RANGE := 3.0
## 影のいちばん濃いときの濃さ(0〜1)
const ONI_SHADOW_ALPHA := 0.8
## 鬼が自分のうしろ(影がのびる距離 ONI_SHADOW_RANGE の中)にいる間の「ドキドキ」(心臓の音「ドク・ドクン」):
## 3mあたり = 1分に70回・小さめ → すぐうしろ = 1分に140回・いちばん大きく。鳴っている間は BGM を下げる(半分くらい)
## ドキドキの演出(心臓の音・振り向くボタンから飛び出すハート・はじめての説明・⚙の「試しに鳴らす」)を使うか。
## いまは使わない(静けさで緊張させる。鬼がうしろにいる間は BGM を下げて、足音と落とした音を聞かせる)
const HEART_ENABLED := false
## 鬼が自分のうしろにいる間に BGM を下げるか(いまは下げない。急に小さくなって違和感があったので。
## かわりに、鬼の足音と落とした音を BGM に埋もれない音にしている)
const ONI_BEHIND_DUCK_ENABLED := false
## 鬼が自分のうしろにいる間(条件はドキドキと同じ)に BGM を下げる量(dB)と、離れたあと元にもどる秒数
const ONI_BEHIND_BGM_DUCK_DB := -10.0
const ONI_BEHIND_DUCK_RELEASE := 1.0
## 落とした音が鳴ったときに BGM を下げるか(いまは下げない。BGM の大きさはずっと同じ)
const DROP_DUCK_ENABLED := false
## 落とし物を落とした音(本物もフェイクも)が鳴ったとき、ほかの音(BGM)を少しの間下げる量(dB)と秒数(落とした音の大きさはそのまま)
const DROP_BGM_DUCK_DB := -12.0
const DROP_DUCK_TIME := 1.2
## 心臓の音のファイル(assets/sounds/ の名前)。候補: "heartbeat"(ボヨンと弾む)/ "heartbeat_a"(やわらかいドクン)/
## "heartbeat_b"(ゴムのボヨン)/ "heartbeat_c"(太鼓のドッ・ドン)/ "heartbeat_d"(マスク風のビヨヨ〜ン)/ "heartbeat_e"(ゴムまりのポン・ポーン)
const HEART_SOUND := "heartbeat"
const HEART_BPM_FAR := 70.0
const HEART_BPM_NEAR := 140.0
const HEART_DB_FAR := -9.0
const HEART_DB_NEAR := 0.0
## 鳴っている間に BGM を下げる量(dB。-14 でほぼ聞こえないくらい)
const HEART_BGM_DUCK_DB := -14.0
## 鬼が離れて止まったときの「ふぅ…」の大きさ(dB)/はじめて心臓の音を聞いたときの説明を出す秒数
const HEART_SIGH_DB := -8.0
const HEART_HINT_TIME := 2.0
## 振り向くボタンから飛び出すハート(自分の画面だけ。ButtonHeart)。大きさ・距離は、振り向くボタンの見えているはばに対する倍率。
## ふだん角にくっついている大きさ / 飛び出しきったときの大きさ(遠いとき → すぐうしろ。すぐうしろはボタンの2〜3倍)
const HEART_REST_SIZE := 0.42
const HEART_PEAK_FAR := 0.9
const HEART_PEAK_NEAR := 2.5
## 飛び出す距離(ハートの中心まで。遠いとき → すぐうしろ)・向き(度。180=左、270=上、225=左上=画面のまん中のほう)
const HEART_DIST_FAR := 0.8
const HEART_DIST_NEAR := 2.3
const HEART_DIR_DEG := 222.0
## 飛び出す速さ(飛び出しきるまでの秒数。遠いとき → すぐうしろ)・引っ込むときのバネ(弾む速さ・止まる速さ)
const HEART_OUT_FAR := 0.13
const HEART_OUT_NEAR := 0.08
const HEART_SPRING := 13.0
const HEART_DAMP := 6.0
## 拍に合わせて振り向くボタンがふくらむ量(倍率)
const HEART_BUTTON_BULGE := 0.07
## ドキドキの強さが目標に追いつく速さ(1秒あたり。鬼が離れたら1〜2秒かけて小さくなって止まる)
const HEART_RISE := 3.0
const HEART_FALL := 0.7
## 鬼がうしろに近いとき、歩く足音を大きくする分(dB。いちばん近いとき)
const ONI_NEAR_STEP_BOOST_DB := 13.0

# --- 人の鬼の歩き方 ---
## スティックを歩く向きと反対に、この割合より倒したら止まる
const ONI_BACK_DEADZONE := 0.4
## 反対に倒し続けて、この秒数たったら後ろに戻りはじめる
const ONI_BACK_HOLD := 0.35
## 後ろに戻る速さ(メートル/秒)
const ONI_BACK_SPEED := 1.0
## いちばん進んだ地点から、後ろに戻れる距離(メートル。3歩分)
const ONI_BACK_LIMIT := 2.0

# --- 鬼の牛乳 ---
## 鬼が1ラウンドにかけられる回数
const MILK_PER_ROUND := 1
## かかった人の画面が白い長さ(鬼が歩く周の割合。0.5 = 半周)
const MILK_LAPS := 0.5
## 夜の教室の鬼の技「カメラのフラッシュ」: 画面が真っ白になる秒数(黒板消し・水鉄砲より短い)
const FLASH_SECONDS := 4.0
## ボットの鬼が、そのラウンドで牛乳を使う確率/使うとき、落とす相手に落とす瞬間かける確率
const BOT_ONI_MILK_CHANCE := 0.8
const BOT_ONI_MILK_AT_DROP := 0.5
## 煙・水がかかったまま走るとき(追いかけっこ)、手でゴシゴシこすって薄くする:
## こすりきるまでの秒数と、どこまで薄くするか(1 = 消える。0.8 なら 2割の濃さが残る)
const MILK_WIPE_TIME := 1.2
const MILK_WIPE_FADE := 0.8
## 牛乳がかかっているボットが、落とされたのに気づくまでの時間の倍率
const BOT_MILK_NOTICE_MULT := 1.6

# --- 停電イベント ---
## 停電するラウンド(1試合に1回。この範囲のラウンドからランダム。0 = 1ラウンド目)
## 夜の教室(停電の代わりに雷。明るい席と暗い席):
## 雷で部屋全体が明るくなり、暗い席のうしろも見える秒数
const LIGHTNING_TIME := 1.0
## 3D の明るさ(1 = 昼)。暗い席のあたり / 月の光が当たる窓側(窓側を中心にした丸い範囲が明るい)
const NIGHT_BRIGHTNESS := 0.38
const NIGHT_MOON_BRIGHTNESS := 0.85
const NIGHT_MOON_CENTER := Vector3(-4.6, 0.0, 0.0)
const NIGHT_MOON_RADIUS := 6.2
## 夜の青っぽさ(色の彩度を下げて青へ寄せる割合。雷のときは少し弱くなる)
const NIGHT_TINT := 0.42
## 席が暗いか: 窓(x = -8)と反対側(x がこれより大きい席)
const NIGHT_DARK_SEAT_X := 0.4
## メトロノーム: 床で鳴り続ける「カチ」の大きさ(鬼のフェイクの音とまぎれないように、とても小さく)と、1秒に何回ゆれるか
const METRONOME_VOLUME_DB := -18.0
const METRONOME_HZ := 1.6
## ボット: 明るい席のうしろの懐中電灯は、月の光にまぎれて気づかないことがある(この確率で見えないものとして考える)
const BOT_FLASHLIGHT_BRIGHT_MISS := 0.5
const BLACKOUT_ROUND_MIN := 1
const BLACKOUT_ROUND_MAX := 3
## 停電するまで、鬼がどれだけ歩くか(周の割合。この範囲でランダム)
const BLACKOUT_START_LAPS_MIN := 0.25
const BLACKOUT_START_LAPS_MAX := 0.8
## 停電してから、鬼が何周歩いたら電気がつくか(それより前に追いかけっこが始まったら、そこでつく)
const BLACKOUT_LAPS := 1.0
## 停電中の明るさ(0 = 真っ黒、1 = ふだんどおり)
const BLACKOUT_BRIGHTNESS := 0.03
## 稲光の間かく(秒。この範囲でランダム)と、稲光で見える明るさ
const BLACKOUT_LIGHTNING_MIN := 6.0
const BLACKOUT_LIGHTNING_MAX := 12.0
const BLACKOUT_LIGHTNING_BRIGHTNESS := 0.45
## 鬼の懐中電灯で見える丸の大きさ(鬼の足もとからのメートル)と、その中の明るさ
const BLACKOUT_FLASHLIGHT_RADIUS := 2.6
const BLACKOUT_FLASHLIGHT_BRIGHTNESS := 0.6

# --- お手つきで抜けた人 ---
## 輪の真ん中で体育座りする位置(中心からの距離・メートル)
const OUT_SIT_RADIUS := 0.75
## 抜けた人のカメラ: 輪の上の高いところから全員を見下ろす(位置・見る点・縦の見える角度)
const OUT_CAM_POS := Vector3(0, 7.4, 4.4)
const OUT_CAM_LOOK := Vector3(0, 0, -0.3)
const OUT_CAM_FOV := 60.0

# --- バナナの皮 ---
## 1人が1ラウンドに投げられる数(-1 = 何回でも)。ボットは追いかけっこ1回につき1回まで
const BANANAS_PER_ROUND := -1
## 狙った人の、どれだけ前(メートル、通り道にそって)に落ちるか(狙った人のいまの列に落ちる)
const BANANA_AHEAD := 3.0
## 転んで止まる時間(秒)
const SLIP_TIME := 1.0
## ボットが追いかけっこ中にバナナを投げる確率と、投げるまでの時間(秒)
const BOT_BANANA_CHANCE := 0.35
const BOT_BANANA_DELAY_MIN := 0.5
const BOT_BANANA_DELAY_MAX := 3.0

# --- 開発用 ---
## テスト用の仕組み(隠しのテストメニューと、URL の ?test=...)をまとめてオン・オフ。
## Web のテスト版は true のまま。Steam 版を作るときは false にする(隠しメニューも URL も効かなくなる)
const TEST_MENU_ENABLED := true
## ⚙のバージョンの表示を、続けて何回タップしたらテストメニューを開くか(タップとタップの間はこの秒数まで)
const TEST_MENU_TAPS := 5
const TEST_MENU_TAP_GAP := 0.8
## ⚙メニューに「撮影モード」(SNS 画像や宣伝素材の見本を撮る画面)を出すか。本番では false にして隠す
const SHOW_PHOTO_MODE := true

# --- 見た目(A案「放課後ポップ」) ---
## 空・壁の上のほうの色
const COLOR_SKY := Color("8FD3E8")
## 床の色(あとでホストが舞台を選ぶときに変えられるように、ここで持つ)
const COLOR_FLOOR := Color("F6C945")
## 主要ボタンなどのアクセントの色
const COLOR_ACCENT := Color("FF6B4A")
## 文字・輪郭線の色
const COLOR_INK := Color("1E1B18")
## 名札やボタンの地の色
const COLOR_PAPER := Color("FFFFFF")
## キャラ・小物・家具の輪郭線の太さ(メートル)
const OUTLINE_WIDTH := 0.025

## 試合の最後: 点数のカードを見せてから、称号の発表を始めるまで(秒)。称号の発表の長さは TitleReveal
const TITLE_DELAY := 3.0

# --- 1試合に1回のイベント(ラウンド2〜4のどこか。BLACKOUT_ROUND_MIN〜MAX。始まる時は停電と同じ BLACKOUT_START_LAPS_*) ---
## ステージごとに起きるイベント(この中からランダム。同じイベントは2試合続けて起きにくい)
const EVENTS_BY_STAGE := {
	"classroom": ["blackout", "teacher", "prankster", "amanojaku"],
	"night": ["teacher", "prankster", "lightning", "amanojaku"],
	"beach": ["prankster", "mirage", "gust", "gull", "chime"],
}
## いまは起こさないイベント(コードは残してある。ここから外すと、また候補になる)。
## このイベントでしか出ない称号(Titles の "event")も出さない
const EVENTS_OFF := ["lightning", "gust", "chime", "gull", "teacher"]

# --- あまのじゃく!(教室・夜の教室): 途中から、全員が送るスタンプが逆の意味(Stamps.opposite)で届く ---
## 始まるまでに鬼が歩く周の割合(この範囲でランダム。ラウンドの後半に、あまのじゃくの時間がちゃんと残るように早め)
const AMANO_START_LAPS_MIN := 0.2
const AMANO_START_LAPS_MAX := 0.45
## ボットのうっかり: 送るときに逆にするのを忘れる確率/受け取ったときに読みまちがえる(逆に読んでしまう)確率
const AMANO_BOT_FORGET := 0.2
const AMANO_BOT_MISREAD := 0.2
## 送った本人の画面で、吹き出しがくるっと回って届く言葉に変わる時間(秒)と、始まりの登場の長さ(秒)
const AMANO_FLIP_TIME := 0.5
const AMANO_INTRO_TIME := 2.2
## あまのじゃくマスター: あまのじゃくの間に何回以上送っていて(全部本当)
const AMANO_MASTER_MIN := 2

# --- いたずらっ子!(教室・海辺・夜の教室): 送った言葉が、勝手に逆の意味に書き換えられる ---
## 1ラウンドに書き換える回数(同じ人は1回まで)。座っている人が4人以下のときは PRANK_COUNT_SMALL
const PRANK_COUNT := 3
const PRANK_COUNT_SMALL := 2
const PRANK_SMALL_MAX_PLAYERS := 4
## 書き換えるかどうかの確率(書き換えられる言葉のうち)と、書き換えと書き換えの間に、鬼がすすむ最低の角度(周の割合)
const PRANK_CHANCE := 0.45
const PRANK_MIN_GAP_LAPS := 0.22
## 送った本人の画面の演出の長さ(秒): 飛んでくる・消す・書く・去る
const PRANK_FLY_IN := 0.25
const PRANK_ERASE := 0.35
const PRANK_WRITE := 0.4
const PRANK_FLY_OUT := 0.3
## いたずらっ子のラウンドで、ボットが届いた言葉を信じる確率の倍率
const PRANK_BOT_TRUST_MULT := 0.75
## いたずらっ子のネタばらし(投票の結果のあと「次へ」で): 書き換え1つあたりの秒数・吹き出しの文字の大きさ
## ネタばらしの回想: 1件の再現の速さ(1 = ふつう。大きいほどゆっくり)
const PRANK_REVEAL_PACE := 1.0
## オンライン: 「次へ」「スキップ」「発表へ」を押せるのはホストだけ。ホストが押さないまま、この秒数たったら自動で次へ進む
const HOST_NEXT_TIMEOUT := 60.0
## オンライン: ホストが抜けたとき、参加者の画面が「ロビーにもどる」を押さなくても自動でロビーへもどるまでの秒数
const HOST_LEFT_LOBBY_SECONDS := 10.0

# --- 追いかけっこのスティック(スマホ)・障害物の「!」 ---
## 追いかけっこが始まったとき: スティックがポンと出る秒数・そのあと左右にゆれる秒数
const STICK_POP_TIME := 0.3
const STICK_WIGGLE_TIME := 1.5
## 指のお手本(スティックを左右に動かす)を見せるのは、追いかけっこで走ったのがこの回数になるまで(端末に覚える)
const STICK_DEMO_RUNS := 3
## 指のお手本の秒数(左 → 右 → まん中)
const STICK_DEMO_TIME := 1.6
## 自分の列の前の障害物に、ぶつかる何秒前に「!」を出すか(いまの走る速さから計算)
const OBSTACLE_WARN_TIME := 1.0
## 蜃気楼のネタばらし(左右の画面)のカメラ: 輪のまん中からのきょり・高さ(m)・横の見える角度(度)
## スタンプ(吹き出し)の置き場所(BubbleLayout.stack_above。全部の画面で同じ。変えてはいけないルールは AI_BRIEF の「変えてはいけないルール」):
## 頭の点と、いちばん下の吹き出しのすき間(px)/ほかの人の吹き出しと重なるときに、上へ持ち上げてよい高さ(px。これより上へは行かず、重なったままにする)
const STAMP_HEAD_GAP := 4.0
const STAMP_MAX_LIFT := 150.0
## 「鬼のかち!」の全体のカメラから、真上の投票のカメラへ動く時間(秒)
const VOTE_CAM_BLEND_TIME := 1.0
## いたずらっ子の回想に入るとき: セピア色に変わる時間(秒)
const PRANK_REVEAL_ENTER_TIME := 0.5
## いたずらっ子の回想: 1人の頭の上に出す吹き出しの数の上限と、文字の大きさ
const PRANK_REVEAL_MAX_CHIPS := 3
const PRANK_REVEAL_CHIP_FONT := 19
## いたずらっ子の回想: 鬼が届いた人のすぐうしろにいたら、これだけ(m)離れるまで歩く輪にそって先へずらす
const PRANK_REVEAL_ONI_CLEAR := 2.2
const PRANK_REVEAL_FONT := 48

# --- 蜃気楼!(海辺だけ): 本物が見えるのは少しの人だけ。ほかの全員には、同じ場所にニセの落とし物が見える ---
## 本物が見える人(真実チーム)の割合。鬼以外のうち、この割合(切り捨て)が真実チーム、残りが蜃気楼チーム
## (0.5 = 半々。奇数のときは蜃気楼チームが1人多い。7人なら真実3・蜃気楼4)。どちらのチームも1人以上。分け方は試合ごとにランダム
const MIRAGE_TRUE_RATIO := 0.5
## ニセの場所の数(蜃気楼チームが MIRAGE_TWO_SPOTS_MIN 人以上のときは MIRAGE_FAKE_SPOTS_BIG)
const MIRAGE_FAKE_SPOTS := 1
const MIRAGE_FAKE_SPOTS_BIG := 1
const MIRAGE_TWO_SPOTS_MIN := 6
## 蜃気楼が晴れるのは: ニセを信じて振り向いてお手つきしたとき/本物で振り向いて追いかけっこが始まったとき。
## どちらも起きなければ、ラウンドの最後まで蜃気楼のまま(投票・ネタばらしのときにふつうの見え方にもどる)
## ニセが現れるのは、蜃気楼が始まってから鬼がこの周回数(0.5 = 半周)以上歩いたあと。それまでは蜃気楼チームにもニセは見えない
## (早く出すと、それを信じた人のお手つきで「見えているのにお手つき?」とすぐバレるため)
const MIRAGE_FAKE_AFTER_LAPS := 0.5
## ニセが現れる範囲: MIRAGE_FAKE_AFTER_LAPS から、さらにこの周回数のあいだのどこか(鬼がその席のうしろを通りすぎた瞬間)。
## 1.0 = どの席にも出うる(0.5 だと、鬼が歩き出した場所の反対側の半分の席にしか出ず、いつも同じ席に見えた)
const MIRAGE_FAKE_WINDOW_LAPS := 1.0
## 蜃気楼が晴れたときの画面のふちのゆらゆら(秒)
const MIRAGE_CLEAR_SHIMMER := 1.0
## 終わったときに、ニセがすっと薄くなる秒数/始まったときに画面のふちがゆらゆらする秒数
const MIRAGE_FADE := 1.0
const MIRAGE_SHIMMER := 1.0
## 先生の見回り: 鬼が何周するあいだ見回るか(0.5 = 半周)。この間は、鬼のほかはだれも言葉を送れない
const TEACHER_PATROL_LAPS := 0.5
## 先生のよそ見(出席簿に何か書く): 1回の秒数・見回りの間に何回(最小〜最大。ランダム)。よそ見の間だけ、みんな言葉を送れる
const TEACHER_BREAK_TIME := 1.5
const TEACHER_BREAKS_MIN := 2
const TEACHER_BREAKS_MAX := 3
## (見た目)先生が歩く速さ(m/秒)・見回すときに向きを変える速さ(ラジアン/秒)・大きさ・見回り中の透けぐあい(向こうの席が隠れないように)
const TEACHER_WALK_SPEED := 2.6
const TEACHER_TURN_SPEED := 0.55
const TEACHER_SCALE := 1.06
const TEACHER_SEE_THROUGH := 0.45
## ボット: よそ見が始まったら、待っていた言葉を送るまでの時間(秒。全員が同時にならないように、この中でばらばらに)
const BOT_TEACHER_BREAK_DELAY_MAX := 0.9
## 突風: 砂でみんなの画面が見えにくい時間(秒)と、見えにくさ(0〜1)
const GUST_TIME := 5.0
const GUST_ALPHA := 0.82
## チャイム: そのラウンドの鬼の歩く速さの倍率
const CHIME_ONI_SPEED := 1.25
## カモメ: ボットが、ほかの人のうしろの貝がらを落とし物だと思う確率/自分のうしろに置かれた貝がらに振り向いてしまう確率
const GULL_BOT_FOOL_CHANCE := 0.5
const GULL_BOT_LOOK_CHANCE := 0.3

# --- 海辺の砂のお城(4ラウンド目の落とし物) ---
## 抱えて走ると、1メートルごとにこれだけ小さくなる(大きさ 1 = はじめ)。いちばん小さくてこの大きさ
const CASTLE_SHRINK_PER_M := 0.008
const CASTLE_MIN := 0.35
## 転んで崩れたとき、残る大きさの割合
const CASTLE_CRUMBLE_KEEP := 0.7
## 大きさ 1 のお城を抱えていると、走る速さがこれだけ遅い(小さくなるほど軽くなって速くなる)
const CASTLE_SLOW := 0.06

## 追いかけっこ中の短いお知らせ(「つるっ!〇〇が転んだ」など)の文字の大きさと、画面の上からの位置
const TOP_MESSAGE_SIZE := 40
const TOP_MESSAGE_Y := 92.0

## ボットの名前(宣伝用・開発用の「ボットの名前」)を1つでも決めてあるとき、空いている枠に使う短い英語の名前
## (10人で遊ぶと9人目・10人目が「ボット9」のようになっていた。決めてある名前と同じものは使わない)
const BOT_SPARE_NAMES := ["cake", "bean", "moon", "mint", "plum", "kiwi", "sock", "taco", "star", "puff", "nori", "bun"]
