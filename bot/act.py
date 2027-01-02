"""Claude 用の操作 CLI。
  act.py status                 状態を表示
  act.py do [--say '<text>' [--point X,Y]] [--all] [--zoom Z] '<json tasks>'
                                タスクを積み、完了（自動ポーズ）まで待って結果と知らせを表示（持ち物と装備は --all か status）。--say で先に話す（say と同じ）。
                                --point は話で指す物の場所。字幕やつむぎに隠れる時は、話す前に止まる
  act.py goal '<text>'          現在の目標を記録（画面表示用）
  act.py say [--at X,Y [--zoom Z] [--recap]] '<text>'
                                実況のナレーションを記録（動画の場面の区切りにもなる）。--at でその場所の絵にする（レーダーで見えている所だけ。締めのまとめは --recap でどこでも）
  act.py say --replay <tick> '<text>'
                                まとめで、その tick からの前の場面（巣との戦いなど）を流しながら話す。tick を省くと、選べる場面を一覧する
  act.py camera                 カメラ役を観戦モードにしてキャラに追従させる
  act.py lua '<code>'           任意 Lua（観察用）
  act.py map [--section 名前]... [--full] [out.md]
                                工場の地図。既定は研究・困りごと・敵だけ表示（out.md には全部書く）
  act.py stock [品名 ...]       ロボットの空き台数と、その品が入っている箱
  act.py nests X,Y [半径]       地図に表示済みの巣とワームを近い順に
  act.py front X,Y 台数 ファイル  レーザーの前線を X,Y に並べる task を作る（電柱を 2 本の線で引き、巣の側へ詰めて並べ、すぐ引く）。
                                届く巣とワームの数も出す
  act.py ring X,Y ファイル      電柱 1 本のまわりにレーザー 8 台を置く task を作る（虫の群れがいる所を、1 本ずつ進む時に）
  act.py pick X1,Y1 X2,Y2 ファイル [名前 ...]
  act.py mend ファイル
                                範囲のレーザーと中型電柱（か、名前の物）を全部拾う task を作る（前線の片付けに）
  act.py signals X,Y [半径]     レールの、信号を置ける場所と向き、どちらへ走る列車に効くか（既定 10 マス）
  act.py rest_boilers % ファイル  蓄電池の残りが % を下回った時だけボイラーに燃料を入れる task を作る（原子炉があるうちは火力が休む）
  act.py grid X1,Y1 X2,Y2       その範囲の資源・建物・ベルトを文字の絵で表示（置き場所を探す時に）
  act.py area X1,Y1 X2,Y2 [種類 ...] [--enemy] [--max 数]
                                範囲の建物を 1 行ずつ（状態・レシピ・中身・向き・インサーターの from/to・ベルトの車線など）
  act.py trace X,Y [深さ]       その建物か車線の上流と下流をたどる
  act.py rail_path X,Y X,Y [--from-dir 向き] [--to-dir 向き] [--landfill] [--out ファイル]
                                線路の道筋を探し、do に渡せる task を出す
  act.py belt_path X,Y X,Y [--from-dir 向き] [--to-dir 向き] [--name fast-transport-belt] [--margin N] [--out ファイル]
                                ベルトの道筋を探し（ふさがっている所は地下でくぐる）、do に渡せる task を出す
  act.py swap <今の機械> <新しい機械> X1,Y1 X2,Y2 ファイル [モジュール:枚数 ...]
                                範囲の機械を上の段に置き換える task をファイルに書く。レシピとモジュールは引き継ぐ。do --ghost に渡せばロボットがやる
  act.py trains                 列車の状態・時刻表・出発までの見積もり・駅まで歩く時間
  act.py stations [駅名の一部]  駅ごとに、列車へ積む箱・降ろした箱の中身と、前に見た時からの増え方、腕の種類
  act.py ports                  全部の星のロボットポートの網ごとに、ロボットとキットの数（建設ロボットが 0 台の所に印）
  act.py ghosts [X,Y [半径]]    ロボットに頼んだ印の残りと、建たない理由。X,Y を付けると、そのあたりの印を 1 個ずつ向きと一緒に出す
  act.py guard on|off           敵が来た時の割り込みを入れる・切る
  act.py spot turret X Y [数] [safe|attack]
                                ワームの射程を見て、タレットを置ける所を出す
  act.py states [名前か型 ...]  建物の種類ごとに、状態別の台数（省くと かまど・組立機・掘削機・研究所）。
                                品名（advanced-circuit など）なら、それを作る機械を 1 台ずつ、場所・状態・足りない材料つきで
  act.py recipe <名前>          レシピの材料・できる物・時間と、作っている組立機の数
  act.py find <資源名>          地図に表示済みの所（レーダーで見えた所も）から、その資源の場所を近い順に出す（crude-oil など）
  act.py bottleneck [品名] [--want N]
                                その品（省くと研究所）から材料をさかのぼり、詰まっている所と理由を出す。--want で 1 分 N 個に要る台数も
  act.py rate [--1m] [品名か液体 ...] その品の 1 分あたりの生産・消費（直近 10 分）。省くと板・中間品・研究パックなど
  act.py mines [鉱石]           鉱山ごとに、掘削機の台数と状態・1 分に掘れる数・残り・近くの箱の数と、掘る量と運び出しのどちらが上限か
  act.py belts <品名>           その品がどのベルトに何個のっているか、多い所から（手で拾う場所や、たまっている所を探す時に）
  act.py peek <x> <y> | peek X,Y [X,Y ...]
                                その位置の設備の中身・ベルトの車線（L/R）・液体を見るだけ（取り出さない）
  act.py check '<json tasks>'   do に渡す予定の place・walk を先に確かめる（置けない物とふさいでいる物、足りない材料、立てない行き先）
  act.py pipes X1,Y1 X2,Y2      範囲の配管を、流れる液体の字で描く（空きの所も見える）
  act.py fluid X,Y [上限]       液体の建物の口ごとに何用か・中身・口の位置と、管をたどった行き先（管を指せばその流れ）
  act.py alerts                 画面に出ている警告を全部（全部の星と船）と、倉庫に足りない物、ロボットの届かない箱と印、建物の上で点滅する印（弾・燃料・電気がない）、掘る所のない掘削機、使わない品をつかんで止まった腕、壊されて印も残っていない所、片方の車線だけ満杯のベルト、降ろしきれない駅、出口が詰まって止まった精製所、端数で止まったロケット
  act.py turrets                手で弾を入れるタレットと、壊れてもロボットが直せないタレットを、場所ごとに（倒した数・弾・電気）。
                                電柱 1 本が倒れると止まるレーザーも
  act.py rocks <品名> [数]      その品の出る岩（火山岩など）を、いる所から順に割って回る do の中身を出す。縄張りの中の岩は --inside を付けた時だけ入れる
  act.py demolisher             見えている縄張りの持ち主の場所・体力・なおる速さと、つむぎの近くのタレットの弾で倒しきれるかの見積もり
  act.py wait <秒>              何もせずゲームを進める（do に wait の task を渡すのと同じ）
  act.py weak [数]              設備の外れのうち、巣のある側を守るタレットが少ない所から（既定 15 か所）。星を離れる前に見る
  act.py weak X,Y 半径 [数]     その範囲の中だけ
  act.py carried [品名 ...]     物流ロボットがどの箱からどの箱へ何を運んでいるか、太い順（直近 10 分の 1 分あたり。作る数との割合も。--on で別の星も）
  act.py walls [X,Y 半径]       拠点ごとに、壁で囲めているか、壁の外にある設備、歩いて入れる切れ目と幅
  act.py raid X,Y [半径]        襲われている所の様子（虫・立っているタレット・火炎放射の倒した数と油・建っていない印・建設ロボットの仕事。既定 60 マス）
  act.py belt_down X,Y          そのベルトを下流へ終わりまでたどり、曲がり角・分配器・枝と、車線の中身を出す
  act.py platform [名前]        宇宙プラットフォームの様子（状態・足場の広さ・荷物・設備・まだ建っていない印と足りない荷物）
  act.py --on <名前> [--look X,Y] <命令> ...
                                つむぎは地上にいたまま、そのプラットフォームに向けて打つ。使える命令は do・say・check・spot <設備>（置ける所）・area・grid・peek・states・belts・fluid。
                                do の place は印になり、本体が荷物から建てる。mine は撤去の印。カメラは --look（省くと 0,0）を映す
  act.py --on ナウヴィス [--look X,Y] <命令> ...
                                別の星か宇宙にいる間、離れた星に向けて打つ。place は印になり、その星のロボットが倉庫の物で建てる。insert はタレットの弾と燃料だけ。
                                --look を省くと、最初の task の場所を映す。map・ghosts・stock・nests・bottleneck・trace なども使える
  act.py thumb X,Y epNN [zoom] サムネイル用に GUI なし・昼のスクショを thumb/epNN.png に撮る
  act.py power                  今の発電と出せる量、燃料切れのボイラーと原子炉
  act.py save <name>            サーバーで <name>.zip にセーブし、書き終えるまで待つ
  act.py stop [--force]         作業用の写しにセーブしてからサーバーを止める（/quit を直に打たない）。流れの切れた所が残っていると止めない
  act.py cut <from> <to>        その tick の区間を動画では 1 秒の早送りにする（消えない）
  act.py cut <from> <to> --hide その tick の区間のコマを、動画に一切出さない（消した締めの跡など）
  act.py cut <from> end         その tick から後ろを動画に入れない（まとめの後の修理など）
  act.py retake [--force]       最後の goal から後ろの記録を消して、締めを撮り直す（世界は戻らない）
  act.py resume [--say '<セリフ>'] 敵の割り込み（interrupted）で棚上げした作業を積み直して続ける
  act.py research [name ...] [--first] [--available]
                                研究を予約の列に積み、列を表示する（名前なしなら表示だけ）。--available で今積める研究の一覧
"""
import atexit
import collections
import contextlib
import functools
import io
import json
from collections import defaultdict
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

# --on で向けているプラットフォームの名前と、カメラの中心
ON, LOOK = "", {"x": 0, "y": 0}
LOOK_GIVEN = False
SAME_PLANET = False  # つむぎのいる星の、離れた所へ指令を出している
PLANETS = {"ナウヴィス": "nauvis", "ヴルカヌス": "vulcanus", "フルゴラ": "fulgora", "グレバ": "gleba", "アクィロ": "aquilo"}
ON_COMMANDS = ("do", "wait", "say", "check", "spot", "area", "grid", "peek", "states", "belts", "fluid", "pipes", "swap", "thumb", "rate", "power")
ON_TASKS = {"place": "ghost", "ghost": "ghost", "mine": "unbuild", "unbuild": "unbuild", "tile": "tile", "module": "module", "recipe": "recipe",
            "splitter": "splitter", "clear_ghosts": "clear_ghosts", "clear": "clear", "build_wait": "build_wait", "wait": "wait", "craft": "craft", "fly": "fly", "route": "route", "halt": "halt", "drop": "drop", "hub_request": "hub_request",
            "hub_untrash": "hub_untrash", "filter": "filter", "aim": "aim", "wire": "wire", "condition": "condition"}
PLANET_COMMANDS = (*(c for c in ON_COMMANDS), "map", "ghosts", "stock", "nests", "bottleneck", "trace", "rate", "find", "belt_path", "power", "turrets", "weak", "raid", "belt_down", "trains", "research", "carried", "mines", "stations")
PLANET_TASKS = {**{k: v for k, v in ON_TASKS.items() if k not in ("fly", "route", "halt", "drop", "hub_request", "hub_untrash")},
                **{k: k for k in ("insert", "set_bar", "chest_request", "pad_request", "station", "train", "launch", "silo_auto")}}

LOGS = Path(__file__).resolve().parent.parent / "logs"
# 撮影中の話数（logs/current-episode に "ep01" 等）。無ければ試運転時の置き場所を使う。
EPISODE = (LOGS / "current-episode").read_text().strip() if (LOGS / "current-episode").exists() else ""
TIMELINE = LOGS / EPISODE / "timeline.jsonl" if EPISODE else LOGS / "timeline.jsonl"
FRAME_DIR = f"frames/{EPISODE}" if EPISODE else "frames"
# 工場ツアー（TOUR.md）。画面のパネルをミニマップにし、2 倍速で流すので細かく撮る
TOUR = EPISODE.startswith("tour")
NAME = "ずんだもん" if EPISODE.startswith(("oss", "qwen")) else "つむぎ"  # 画面の左上に出す名前。声と立ち絵は video/cast.py
TOUR_TASKS = {"walk", "ride", "wait"}
SHOT_ROOT = Path(__file__).resolve().parent.parent / "camera" / "write" / "script-output"


UNSAID = False


@atexit.register
def tell_unsaid():
    if UNSAID:
        print("この do のセリフは動画に入っていない。直して打ち直す時に、もう一度 --say を付ける")


def record(event, **fields):
    """動画の画面表示（プレイ時間・目標・トークン数）用に、実時刻とゲーム tick の対応を残す。"""
    TIMELINE.parent.mkdir(parents=True, exist_ok=True)
    global UNSAID
    if event == "say":
        UNSAID = False
    fields.update(event=event, at=datetime.now(timezone.utc).isoformat())
    with TIMELINE.open("a") as f:
        f.write(json.dumps(fields, ensure_ascii=False) + "\n")

from rcon import RCON


class SurfaceRCON(RCON):
    """Lua の game.surfaces[1] を、つむぎが今いる星の面に向ける。--on の時は、その星かプラットフォームの面に向ける"""

    def lua(self, code):
        here = ('(function() local c=remote.call("claude","character") return c and c.valid and c.surface or game.surfaces[1] end)()' if not ON else
                f'game.surfaces["{PLANETS[ON]}"]' if ON in PLANETS else
                f"(function() for _,p in pairs(game.forces.player.platforms) do if p.name=={lua_str(ON)} and p.surface then return p.surface end end end)()")
        return super().lua(code.replace("game.surfaces[1]", here))


def aim_away(argv):
    """先頭の --on と --look を外し、向け先を決める"""
    global ON, LOOK, LOOK_GIVEN
    while argv[1:2] and argv[1] in ("--on", "--look"):
        flag, value = argv[1:3]
        del argv[1:3]
        if flag == "--on":
            ON = value
        else:
            x, y = (float(v) for v in value.split(","))
            LOOK, LOOK_GIVEN = {"x": x, "y": y}, True
    if argv[1:2] == ["alerts"]:
        ON = ""  # いつも全部の星の分が出る
    usable = PLANET_COMMANDS if ON in PLANETS else ON_COMMANDS
    if ON and argv[1] not in usable:
        sys.exit(f"--on {ON} で使えるのは {'・'.join(usable)} だけ")


def for_platform(tasks):
    """地上と同じ書き方の task を、プラットフォームか離れた星に印を置く形に直す"""
    usable = PLANET_TASKS if ON in PLANETS else ON_TASKS
    if extra := {str(t.get("type")) for t in tasks} - set(usable):
        sys.exit(f"--on {ON} では使えない task: {'、'.join(sorted(extra))}。ロボットに頼むので、使えるのは {'・'.join(usable)}。何も積んでいない")
    return [{**t, "type": usable[t["type"]], **({} if t["type"] in ("wait", "craft", "fly", "route", "hub_request", "hub_untrash") else {"on": PLANETS.get(ON, ON)})} for t in tasks]


def look_at_planet(r, tasks):
    """離れた星では、映す所を決める。レーダーの届かない所は、画面では見えないので映さない"""
    global LOOK
    if not LOOK_GIVEN:
        spots = [t["position"] for t in tasks if t.get("position")]
        if not spots:
            sys.exit(f"--on {ON} では、映す所を --look X,Y で決める。何も積んでいない")
        p = spots[0]
        LOOK = {"x": p["x"], "y": p["y"]} if isinstance(p, dict) else {"x": p[0], "y": p[1]}
    x, y = int(LOOK["x"] // 32), int(LOOK["y"] // 32)
    if r.lua(f"rcon.print(game.forces.player.is_chunk_visible(game.surfaces[1], {{{x},{y}}}))").strip() != "true":
        sys.exit(f"{ON} の ({LOOK['x']:g}, {LOOK['y']:g}) は今見えていない（レーダーの届く範囲の外）。見える所を --look で決めるか、レーダーを足す。何も積んでいない")


def last_shot():
    """直前の do か say の記録（on は向き先、frame はセリフのために別に撮った絵）"""
    if TIMELINE.exists():
        for line in reversed(TIMELINE.read_text().splitlines()):
            ev = json.loads(line)
            if ev["event"] in ("do", "say"):
                return ev
    return {}


# まとめの絵に入る建物がこれより少なければ、空き地とみなす
EMPTY_VIEW = 8
REPLAY_TICKS = 600


def replay_frames(start):
    """start から話す間ぶんのコマがあるか"""
    folder = SHOT_ROOT / FRAME_DIR
    return any((folder / f"{t:08d}{ext}").exists() for t in range(start, start + REPLAY_TICKS) for ext in (".jpg", ".png"))


def past_scenes(words=("巣", "ワーム", "群れ", "列目")):
    """まとめで流し直せる、戦いの場面。なければ全部のセリフの後ろの方"""
    says = [ev for ev in map(json.loads, TIMELINE.read_text().splitlines()) if ev["event"] == "say"]
    fights = [ev for ev in says if any(w in ev["text"] for w in words)]
    return [f"  {ev['tick']} {ev['text'][:40]}" for ev in (fights or says[-20:])]


def left_failures(tasks):
    """直前の結果の FAIL のうち、今度の tasks が同じ品・同じ種類でやり直さない物。割り込みは resume の側で止める"""
    if not TIMELINE.exists():
        return []
    for line in reversed(TIMELINE.read_text().splitlines()):
        ev = json.loads(line)
        if ev["event"] == "done":
            break
    else:
        return []
    return [f"{f['type']}: {f.get('msg', '')}" for f in ev.get("finished") or []
            if not f["ok"] and f["type"] != "interrupted"
            and not any(t.get("type") == f["type"] and str(t.get("item") or t.get("name") or "") in f.get("msg", "") for t in tasks)]


def at_frame(tick, ext):
    """セリフのために別に撮る絵の置き場所。続きの操作のコマとつなぐ絵は、コマと同じ jpg でないと書き出せない"""
    n = len(list((SHOT_ROOT / FRAME_DIR / "at").glob(f"{tick:08d}-*")))
    return f"{FRAME_DIR}/at/{tick:08d}-{n}.{ext}"


def view(st, zoom):
    """録画が今映している中心と引き。戦いの間は bot.lua がつむぎから離して映すので、止め絵もそれに合わせる"""
    if ON:
        return LOOK, zoom
    cam = st.get("cam")
    return ({"x": cam["x"], "y": cam["y"]}, cam["zoom"]) if cam else (st["position"], zoom)


def say_frame(r, st, zoom):
    """画面が地上と宇宙で切り替わる所は、同じ tick の古い絵を使わないよう、セリフの絵を別に撮る"""
    if not ON and not last_shot().get("on"):
        shoot_still(r, st, zoom)
        return {}
    frame = at_frame(st["tick"], "jpg")
    at, zoom = view(st, zoom)
    shoot_at(r, at, frame, zoom)
    return {"frame": frame, "live": True, "on": ON}


def lua_str(s):
    return "[==[" + s + "]==]"


def status(r):
    st = json.loads(r.lua('rcon.print(remote.call("claude","status"))'))
    # Lua の空テーブルは JSON で {} になる
    if not isinstance(st.get("finished"), list):
        st["finished"] = list((st.get("finished") or {}).values())
    return st


GOAL_NUDGE = 12


def says_since_goal():
    """最後の goal から後の say の数。話の頭で 1 回打ったきりになりやすい（第 16〜18 話）。"""
    n = 0
    if TIMELINE.exists():
        for line in TIMELINE.read_text().splitlines():
            ev = json.loads(line).get("event")
            if ev == "goal":
                n = 0
            elif ev == "say":
                n += 1
    return n


# 読み上げは文脈で読みを変えない。「入れ」は必ず「いれ」と読まれる（第 19 話の「まっすぐ入れたよ」）
AMBIGUOUS = {"入れ": "「いれ」と読まれる。はいれる（入ることができる）の意味なら 入《はい》れ と書く",
             "十分": "「じゅうぶん」と読まれる。時間の意味なら 十《じゅっ》分《ぷん》 と書く"}


def noted(f):
    """f が出す行の頭に「結果の知らせ:」を付ける。結果を grep で絞っても残るように、よく使われる「結果」と「知らせ」の両方を入れる"""
    @functools.wraps(f)
    def run(*args, **kw):
        buf = io.StringIO()
        try:
            with contextlib.redirect_stdout(buf):
                return f(*args, **kw)
        finally:
            for line in buf.getvalue().splitlines():
                print(f"結果の知らせ: {line}" if line.strip() else line)
    return run


def nudge_yomi(text):
    for k, how in AMBIGUOUS.items():
        if re.search(re.escape(k[0]) + "(?!《)" + re.escape(k[1:]), text):
            print(f"読み: {k} は{how}")


# 操作の前の絵で止まったまま話す長さの目安（秒と、1 本の字数）
HEAD_MAX = 2
SAY_MAX = 90


def nudge_length(text):
    sys.path.insert(0, str(LOGS.parent / "video"))
    import pace
    import yomi
    head = pace.split(text)[0]
    if head and (sec := pace.text_seconds(head)) > HEAD_MAX:
        print(f"長さ: 操作の前に約 {sec:.0f} 秒話すので、その間は絵が止まる。{HEAD_MAX} 秒以内が目安（｜ を前へ動かすか、短くする）")
    if (n := len(yomi.display(text))) > SAY_MAX:
        print(f"長さ: 1 本 {n} 字。{SAY_MAX} 字以内が目安。操作を分けて、セリフも 2 本に分ける")


def nudge_goal():
    n = says_since_goal()
    if n >= GOAL_NUDGE:
        print(f"目標「{current_goal()}」を {n} 場面替えていない。今やっていることが画面の目標と違うなら、act.py goal '<今の目標>' で替える")


def current_goal():
    goal = ""
    if TIMELINE.exists():
        for line in TIMELINE.read_text().splitlines():
            ev = json.loads(line)
            if ev.get("event") == "goal":
                goal = ev["goal"]
    return goal


# 1 行にまとめて送るので、この中に -- のコメントを書かない（以降が全部コメントになる）。
# 古い並びの HUD は research・craft の要素が無いので作り直す。空きの銃・弾の枠も空の枠として見せる。
HUD_LUA = """
local p = game.players[1]
if not (p and p.connected) then return end
local data = helpers.json_to_table(%s)
local root = p.gui.screen.claude_hud
if root and not (root.research and root.equip and root.equip.column_count == 6 and root.craft and root.craft.head and root.held and root.map and root.goal) then root.destroy() root = nil end
if not root then
  root = p.gui.screen.add{type="frame", name="claude_hud", direction="vertical", caption="つむぎ"}
  root.add{type="label", name="goal"}
  root.add{type="label", name="doing"}
  local r = root.add{type="flow", name="research", direction="vertical"}
  r.add{type="label", name="now"}
  r.add{type="progressbar", name="bar"}.style.horizontally_stretchable = true
  r.add{type="label", name="next"}
  local eq = root.add{type="table", name="equip", column_count=6}
  eq.style.horizontal_spacing = 6
  for _, k in ipairs{"guns", "ammo", "armor"} do
    eq.add{type="label", caption=({guns="武器", ammo="弾", armor="防具"})[k]}
    eq.add{type="table", name=k, column_count=3}
  end
  local cr = root.add{type="flow", name="craft", direction="vertical"}
  cr.add{type="label", name="head", caption="クラフト中"}
  cr.add{type="progressbar", name="bar"}.style.horizontally_stretchable = true
  cr.add{type="table", name="queue", column_count=10}
  root.add{type="label", name="held", caption="持ち物"}
  root.add{type="table", name="inv", column_count=10}
  local m = root.add{type="minimap", name="map", position={0, 0}, surface_index=1, force="player"}
  m.style.width = 436
  m.style.height = 170
  local mid = m.add{type="flow", name="mid"}
  mid.style.width = 436
  mid.style.height = 170
  mid.style.horizontal_align = "center"
  mid.style.vertical_align = "center"
  local dot = mid.add{type="label", name="dot", caption="●"}
  dot.style.font = "default-large-bold"
  dot.style.font_color = {1, 0.25, 0.2}
end
root.caption = data.title
if root.held then root.held.caption = data.held end
root.equip.visible = not data.away
root.location = {10, 10}
p.game_view_settings.show_surface_list = false
root.goal.caption = "目標: " .. data.goal
root.doing.caption = "今: " .. data.doing

local f = p.force
local r = root.research
local cur = f.current_research
if cur then
  r.now.caption = {"", "研究: ", cur.localised_name, string.format("（%%d%%%%）", math.floor(f.research_progress * 100))}
  r.bar.value = f.research_progress
  r.bar.visible = true
else
  r.now.caption = "研究: なし（研究所が止まっている）"
  r.bar.visible = false
end
local nxt = {""}
for i, t in ipairs(f.research_queue) do
  if i > 1 and i <= 4 then
    nxt[#nxt + 1] = (#nxt > 1) and "、" or "次: "
    nxt[#nxt + 1] = t.localised_name
  end
end
r.next.caption = nxt
r.next.visible = #nxt > 1

local c = remote.call("claude", "character")
p.show_on_map = false
local on = data.surface and game.surfaces[data.surface] or c and c.surface
root.map.visible = c ~= nil and not on.platform
if c then
  root.map.zoom = data.map_zoom
  root.map.surface_index = on.index
  if data.look then root.map.entity = nil root.map.position = data.look else root.map.entity = c end
  root.map.mid.dot.visible = data.look == nil
end
for _, k in ipairs{"guns", "ammo", "armor"} do
  local slots = root.equip[k]
  slots.clear()
  local inv = c and c.get_inventory(defines.inventory["character_" .. k])
  for i = 1, inv and #inv or 0 do
    local st = inv[i]
    if st.valid_for_read then
      slots.add{type="sprite-button", sprite="item/" .. st.name, number=(k == "ammo") and st.count or nil, tooltip=st.name}
    else
      slots.add{type="sprite-button", style="slot_button"}
    end
  end
end

local cr = root.craft
cr.queue.clear()
local q = c and c.crafting_queue_size > 0 and c.crafting_queue or {}
local shown = 0
for _, it in ipairs(q) do
  if shown < 10 then
    shown = shown + 1
    cr.queue.add{type="sprite-button", sprite="recipe/" .. it.recipe, number=it.count, tooltip=it.recipe}
  end
end
cr.visible = #q > 0
cr.head.caption = data.away and "つむぎがクラフト中" or "クラフト中"
if #q > 0 then cr.bar.value = c.crafting_queue_progress end

root.inv.clear()
for _, it in pairs(data.inv) do
  root.inv.add{type="sprite-button", sprite="item/" .. it.name, number=it.count, tooltip=it.name}
end
"""

HUB_LUA = ('local out={} local s=game.surfaces[1] local hub=s and s.find_entities_filtered{type="space-platform-hub",limit=1}[1] '
           'if hub then for _,it in pairs(hub.get_inventory(defines.inventory.hub_main).get_contents()) do out[#out+1]={name=it.name,count=it.count} end end '
           'rcon.print(#out>0 and helpers.table_to_json(out) or "[]")')
# 下の地図が字幕に重ならないように、数の多い 40 種類だけ
DEPOT_LUA = ('local net=game.surfaces[1].find_closest_logistic_network_by_position({%s,%s},"player") local out={} '
             'for _,it in pairs(net and net.get_contents() or {}) do if it.count>0 then out[#out+1]={name=it.name,count=it.count} end end '
             'table.sort(out,function(a,b) return a.count>b.count end) for i=#out,41,-1 do out[i]=nil end '
             'rcon.print(#out>0 and helpers.table_to_json(out) or "[]")')

DOING = {"ghost": "建てる印を置いている", "tile": "足場の印を置いている", "build_wait": "建つのを見ている", "clear": "撤去の印を付けている", "stow": "荷物を箱に預けている", "board": "ロケットで宇宙へ向かっている", "fly": "宇宙を飛んでいる", "land": "星へ降りている", "walk": "移動中", "mine": "採掘中", "craft": "クラフト中", "place": "設置中",
         "insert": "投入中", "take": "回収中", "wait": "様子見",
         "request": "ロボットの荷物を待っている", "launch": "ロケットを待っている", "module": "モジュールを入れている"}


# 場所の名前と、キャラを追うミニマップ。look を渡すと、その場所を中心にして現在地の丸を消す
TOUR_LUA = """
local p = game.players[1]
if not (p and p.connected) then return end
local data = helpers.json_to_table(%s)
if p.gui.screen.claude_hud then p.gui.screen.claude_hud.destroy() end
p.show_on_map = false
local v = p.game_view_settings
v.show_minimap = false
v.show_research_info = false
v.show_side_menu = false
v.show_controller_gui = false
v.show_map_view_options = false
local c = remote.call("claude", "character")
if not c then return end
local root = p.gui.screen.claude_tour
if not root then
  root = p.gui.screen.add{type="frame", name="claude_tour", direction="vertical"}
  root.location = {10, 10}
  root.add{type="label", name="place"}.style.font = "default-large-bold"
  local m = root.add{type="minimap", name="map", position=c.position, surface_index=c.surface.index, force="player"}
  m.style.width = 320
  m.style.height = 320
  local mid = m.add{type="flow", name="mid"}
  mid.style.width = 320
  mid.style.height = 320
  mid.style.horizontal_align = "center"
  mid.style.vertical_align = "center"
  local dot = mid.add{type="label", name="dot", caption="●"}
  dot.style.font = "default-large-bold"
  dot.style.font_color = {1, 0.25, 0.2}
end
root.place.caption = data.place
root.place.visible = data.place ~= ""
root.map.zoom = data.map_zoom
root.map.surface_index = data.surface and game.surfaces[data.surface].index or c.surface.index
if data.look then
  root.map.entity = nil
  root.map.position = data.look
else
  root.map.entity = c
end
root.map.mid.dot.visible = data.look == nil
"""
TOUR_MAP_ZOOM = 2
PLAY_MAP_ZOOM = 1.5


def update_hud(r, st, look=None):
    """カメラ役のプレイヤーの画面に、目標・行動・所持品を表示する。ツアーでは場所の名前とミニマップを出す。"""
    if TOUR:
        data = {"place": current_goal(), "map_zoom": TOUR_MAP_ZOOM, "look": look or (LOOK if ON else None), "surface": r.lua("rcon.print(game.surfaces[1].name)").strip() if ON else None}
        r.lua(TOUR_LUA % lua_str(json.dumps({k: v for k, v in data.items() if v is not None}, ensure_ascii=False)))
        return
    doing = DOING.get(st.get("current"), "考え中") if st.get("current") else "考え中"
    data = {"goal": current_goal(), "doing": doing, "inv": (st.get("inventory") or [])[:40], "title": NAME, "held": "持ち物", "map_zoom": PLAY_MAP_ZOOM}
    if look or ON:
        data["look"] = look or LOOK
    if ON:
        data |= {"title": f"つむぎ → {ON}" + ("の離れた所" if SAME_PLANET else ""), "held": f"{ON}の倉庫" if ON in PLANETS else f"{ON}の荷物", "away": True,
                 "surface": r.lua("rcon.print(game.surfaces[1].name)").strip()}
        data["inv"] = json.loads(r.lua(DEPOT_LUA % (LOOK["x"], LOOK["y"]) if ON in PLANETS else HUB_LUA).strip() or "[]") or []
    r.lua(HUD_LUA % lua_str(json.dumps(data, ensure_ascii=False)))
    # 止まっている間は bot.lua が窓を動かさず、見出しだけ先に変わる（ユーザーが第 61 話の窓を見て気づいた）
    if not look:
        at = LOOK if ON else st.get("cam")
        go = f'p.centered_on=nil p.teleport({{{at["x"]},{at["y"]}}}, game.surfaces[1])' if at else 'p.centered_on=remote.call("claude","character")'
        r.lua('local p=game.players[1] if game.tick_paused and p and p.connected and p.controller_type==defines.controllers.spectator then ' + go + ' end')


SHOT_EVERY_TICKS = 4 if TOUR else 8  # 4 倍速（ツアーは 2 倍速）で動画の 1 秒に 30 コマ
ZOOM = 0.8


def start_recording(r, st, zoom=ZOOM, first=True):
    """動いている間のコマは bot.lua が撮る。ここでは動き出す前の 1 コマを撮り、録画を入れる。

    画像は camera/write/script-output/frames/ に溜まる。
    """
    r.lua(f'remote.call("claude","set","rec",{{dir="{FRAME_DIR}",every={SHOT_EVERY_TICKS},zoom={zoom}'
          + (f',on={lua_str(PLANETS.get(ON, ON))},position={{x={LOOK["x"]},y={LOOK["y"]}}}' if ON else "") + '})')
    if first:
        shoot_still(r, st, zoom)


def shoot_still(r, st, zoom=ZOOM):
    tick = st["tick"]
    # 止まっている間は次の do も同じ tick で撮る。同じ名前に上書きすると、短い画像の後ろに前の画像の残りが付いて壊れる。
    if any((SHOT_ROOT / FRAME_DIR / f"{tick:08d}.{ext}").exists() for ext in ("png", "jpg")):
        return
    at, zoom = view(st, zoom)
    shoot_at(r, at, f"{FRAME_DIR}/{tick:08d}.jpg", zoom)


def shoot_at(r, pos, path, zoom=ZOOM):
    """pos を中心にスクショを撮る。path は script-output からの相対。"""
    r.lua(
            # 夜は「夜と分かる程度」に暗さを抑える（daytime: 0=正午, 0.5=真夜中）
            'local p=game.players[1] if p and p.connected then '
            'local d=game.surfaces[1].daytime if d>0.5 then d=1-d end d=math.min(d,0.32) '
            'game.take_screenshot{player=p, surface=game.surfaces[1], daytime=d, '
            f'position={{{pos["x"]},{pos["y"]}}}, resolution={{1280,720}}, zoom={zoom}, show_gui=true, show_entity_info=true, '
            f'path="{path}"}} end'
    )


def do(r, tasks, timeout=600, zoom=ZOOM):
    """行動を積んで終わるまで待つ。途中で落ちても、ゲームを動かしたままにしない。"""
    try:
        return _do(r, tasks, timeout, zoom)
    except BaseException:
        r.lua('remote.call("claude","clear") game.tick_paused = true')
        raise


def _do(r, tasks, timeout, zoom):
    # カメラが落ちたまま撮ると、その場面の絵が抜ける
    if EPISODE not in ("", "none") and r.lua('rcon.print(#game.connected_players)').strip() == "0":
        sys.exit("カメラがつながっていない。camera/start.sh を起こし、act.py camera が camera ready を返してから do を打つ")
    st0 = status(r)
    # 地上と宇宙が切り替わる所の 1 コマは、同じ tick で終わる前のセリフの絵に混ざる
    before = last_shot()
    switched = bool(ON or before.get("on") or before.get("live"))
    record("do", tick=st0["tick"], tasks=tasks, **({"on": ON} if ON else {}))
    start_recording(r, st0, zoom, first=not switched)
    r.lua('remote.call("claude","enqueue",' + lua_str(json.dumps(tasks)) + ')')
    t0 = time.time()
    finished, held = [], []
    while time.time() - t0 < timeout:
        time.sleep(0.15)
        st = status(r)
        finished += st["finished"]
        held += st.get("held") or []
        update_hud(r, st)
        if st["queue"] == 0:
            # 行動が尽きたら、手作業クラフトの完成を待たずに時間を止める（立ち尽くしを防ぐ）。
            # クラフトは止まっている間は進まず、次の行動と並行して続く。
            if not st["paused"]:
                r.lua("game.tick_paused = true")
                st["paused"] = True
            st["finished"], st["held"] = finished, held
            record("done", tick=st["tick"], finished=finished)
            return st
    # 時間切れのまま戻ると、積んだ行動が残ってゲームが動き続ける。行動を捨てて時間を止める。
    r.lua('remote.call("claude","clear") game.tick_paused = true')
    st = status(r)
    st["finished"], st["held"] = finished + st["finished"], held + (st.get("held") or [])
    st["timeout"] = True
    record("done", tick=st["tick"], finished=st["finished"], timeout=True)
    return st


def save(r, name, timeout=60):
    """セーブを書き終えるまで待つ（/server-save は書き始めた時点で返る）。"""
    path = LOGS.parent / "server" / "write" / "saves" / f"{name}.zip"
    before = path.stat().st_mtime if path.exists() else 0
    r.cmd(f"/server-save {name}")
    t0, last = time.time(), None
    while time.time() - t0 < timeout:
        time.sleep(0.5)
        if path.exists() and path.stat().st_mtime > before:
            size = path.stat().st_size
            if size == last:
                print(f"セーブした: {path.name}（{size // 1024} KB）")
                return
            last = size
    sys.exit(f"{timeout} 秒待っても {path.name} のセーブが終わらない")


# 研究で強い武器・弾・防具が作れるようになったのに着けていない間、毎回知らせる。
# 研究が終わった時だけにすると、見落とした時に二度と出ない。欄が空の時も出す（第 18 話はずっと丸腰だった）。
# 1 行にまとめて送るので、この中に -- のコメントを書かない。
# area と peek が使う、建物 1 つを 1 行にする Lua（1 行で送るので -- のコメントを書かない）。
# 2.x では get_filter・previous_recipe が名前の文字列でなく表やプロトタイプを返すので、nm で名前にそろえる（第 22 話で area が落ちた）
DESCRIBE_LUA = (
    'local n={} for k,v in pairs(defines.entity_status) do n[v]=k end local s=game.surfaces[1] '
    'local ts={} for k,v in pairs(defines.train_state) do ts[v]=k end '
    'local function nm(v) if v==nil then return nil end if type(v)=="string" then return v end '
    'if type(v)=="table" then return nm(v.name) end local ok,x=pcall(function() return v.name end) if ok then return x end return tostring(v) end '
    'local D={[0]="N",[4]="E",[8]="S",[12]="W"} '
    'local function lane(tl) local c={} for _,it in pairs(tl.get_contents()) do c[#c+1]=it.name.."x"..it.count end return #c>0 and table.concat(c,",") or "-" end '
    'local function describe(e) '
    'local l=string.format("%s (%g,%g)",(e.type=="entity-ghost" and "印:"..e.ghost_name or e.name),e.position.x,e.position.y) '
    'if e.supports_direction then l=l.." d"..e.direction end '
    'if e.status then l=l.." "..(n[e.status] or e.status) end '
    'if e.type=="assembling-machine" or e.type=="furnace" then local rc=e.get_recipe() if not rc and e.type=="furnace" then rc=e.previous_recipe end local rn=nm(rc) if rn then l=l.." recipe="..rn end end '
    'if e.health and e.max_health and e.health<e.max_health then l=l..string.format(" hp=%.0f/%.0f",e.health,e.max_health) end '
    'local c={} for k=1,(e.get_max_inventory_index and e.get_max_inventory_index() or 0) do local inv=e.get_inventory(k) '
    'if inv then for _,it in pairs(inv.get_contents()) do c[#c+1]=it.name.."x"..it.count end end end '
    'if #c>0 then l=l.." ["..table.concat(c,",").."]" end '
    'if e.type=="rocket-silo" then local rs for k,v in pairs(defines.rocket_silo_status) do if v==e.rocket_silo_status then rs=k end end '
    'l=l..string.format(" 部品 %d/%d ロケット=%s",e.rocket_parts,e.prototype.rocket_parts_required,rs) end '
    'local okm,mi=pcall(function() return e.get_module_inventory() end) if okm and mi and #mi>0 and e.type~="beacon" then local u=0 for k=1,#mi do if mi[k].valid_for_read then u=u+1 end end '
    'l=l..string.format(" 速さ%.0f%% モジュール%d/%d ビーコン%d台",((e.speed_bonus or 0)+1)*100,u,#mi,#(e.get_beacons() or {})) end '
    'if e.type=="inserter" then l=l..string.format(" from (%g,%g) to (%g,%g)",e.pickup_position.x,e.pickup_position.y,e.drop_position.x,e.drop_position.y) '
    'if e.use_filters then local f={} for k=1,e.filter_slot_count do local fi=nm(e.get_filter(k)) if fi then f[#f+1]=fi end end l=l.." filter="..table.concat(f,"/") end end '
    'if e.type=="transport-belt" or e.type=="underground-belt" or e.type=="splitter" then '
    'l=l.." "..(D[e.direction] or e.direction).." L["..lane(e.get_transport_line(1)).."] R["..lane(e.get_transport_line(2)).."]" '
    'if e.type=="underground-belt" then l=l.." "..e.belt_to_ground_type end end '
    'if e.type=="splitter" then l=l.." out="..e.splitter_output_priority.." in="..e.splitter_input_priority..(e.splitter_filter and (" filter="..nm(e.splitter_filter)) or "") end '
    'local okf,fc=pcall(function() return e.get_fluid_contents() end) if okf and fc then local fl={} for k,v in pairs(fc) do fl[#fl+1]=string.format("%s %.0f",nm(k),v) end if #fl>0 then l=l.." fluid("..table.concat(fl,",")..")" end end '
    'if e.type=="reactor" or e.type=="heat-pipe" or e.name=="heat-exchanger" then local okt,tp=pcall(function() return e.temperature end) if okt and tp then l=l..string.format(" %.0f度",tp) end end '
    'if e.type=="generator" then l=l..string.format(" 発電 %.2fMW",e.energy_generated_last_tick*60/1e6) end '
    'if e.type=="train-stop" then l=l.." name="..e.backer_name end '
    'if e.type=="locomotive" or e.type=="cargo-wagon" or e.type=="fluid-wagon" then l=l.." train="..e.train.id.." "..(e.train.manual_mode and "manual" or "auto").." "..(ts[e.train.state] or "") end '
    'return l end '
)

def held_hurt(st):
    got = st.get("held_hurt")
    if not got:
        return ""
    return ("手持ちに傷んだ物がある: " + "、".join(f'{n} {v["n"]} 個（一番傷んだ物で {v["low"]:.0%}）' for n, v in got.items())
            + "。戦う前に `act.py mend ファイル` で直す")


GEAR_LUA = """
local c = remote.call("claude", "character")
if not c then return end
local f = game.forces.player
local tiers = {
  {"guns", "銃", {"pistol", "submachine-gun"}},
  {"ammo", "弾", {"firearm-magazine", "piercing-rounds-magazine", "uranium-rounds-magazine"}},
  {"armor", "防具", {"light-armor", "heavy-armor", "modular-armor", "power-armor", "power-armor-mk2"}},
}
local main = c.get_main_inventory()
local out = {}
local worn = {}
for _, t in ipairs(tiers) do
  local inv = c.get_inventory(defines.inventory["character_" .. t[1]])
  local have = {}
  if inv then for _, it in pairs(inv.get_contents()) do have[#have + 1] = it.name .. "x" .. it.count end end
  worn[#worn + 1] = t[2] .. " " .. (#have > 0 and table.concat(have, ",") or "なし")
  local cur, best, held = 0, 0, 0
  for i, name in ipairs(t[3]) do
    if inv and inv.get_item_count(name) > 0 then cur = i end
    if main and main.get_item_count(name) > 0 then held = math.max(held, i) end
    local rc = f.recipes[name]
    if (rc and rc.enabled) or held == i then best = math.max(best, i) end
  end
  if cur == 0 and best == 0 then
    out[#out + 1] = t[2] .. "の欄が空（作れる物もまだない）"
  elseif cur < best then
    local now = cur > 0 and t[3][cur] or "なし"
    local how = held >= best and "持ち物にあるので equip で着ける" or "作って equip で着ける"
    out[#out + 1] = t[2] .. ": 今は " .. now .. "、" .. t[3][best] .. " が使える（" .. how .. "）"
  end
end
local suit = c.get_inventory(defines.inventory.character_armor)[1]
if suit.valid_for_read and suit.grid and #suit.grid.equipment == 0 then
  out[#out + 1] = suit.name .. " の枠が空（外骨格・シールド・太陽電池・電池などを作って equip で付ける）"
end
rcon.print("装備: " .. table.concat(worn, " / ") .. (#out > 0 and ("\\n替えられる: " .. table.concat(out, " / ")) or ""))
"""


# 読む所のない成功。do の結果では種類ごとの数にまとめ、FAIL と注意の付いた ok だけを 1 行ずつ出す
PLAIN_OK = re.compile(r"place: placed [^;]*|ghost: (marked|already marked|already there|upgrade marked).*|walk: |wait: .*|mine: (target gone|mined .*)|insert: inserted [^(;]*|"
                      r"craft: (crafted|queued) .*|recipe: [^;]*|repair: repaired .*")


def show(st, every=False, brief=False):
    """brief は持ち物・研究・装備の行を出さない。長いと grep で絞られ、後ろに続く知らせまで捨てられる（第 46 話）"""
    inv = ", ".join(f'{i["name"]}:{i["count"]}' for i in st.get("inventory", []))
    print(f'tick={st["tick"]} pos=({st["position"]["x"]:.1f},{st["position"]["y"]:.1f}) queue={st["queue"]} crafting={st["crafting"]}')
    if not brief:
        print("inv:", inv)
    research = r.lua('local f=game.forces.player local c=f.current_research '
                     'rcon.print(c and string.format("research: %s %d%% (+%d queued)", c.name, '
                     'math.floor(f.research_progress*100), #f.research_queue-1) or "research: NONE (labs idle)")')
    if not brief or "NONE" in research:
        print(research.strip())
    gear = "" if brief else r.lua(GEAR_LUA).strip()
    if gear:
        print(gear)
    hurt = st.get("hurt")
    if hurt or st.get("health", 0) < st.get("max_health", 0):
        print(f'結果の知らせ: 体力 {st["health"]}/{st["max_health"]:.0f}'
              + (f'。この間に {hurt["lost"]} 減った（一番低い時で {hurt["low"]}、相手: {"、".join(hurt["by"])}）' if hurt else ""))
    if st.get("damaged"):
        print(f'結果の知らせ: 傷んだ建物が近くに {st["damaged"]} 個ある（repair_all で直せる）')
    if not brief and held_hurt(st):
        print("結果の知らせ: " + held_hurt(st))
    if st.get("under_attack"):
        ua = st["under_attack"]
        a = ua["position"]
        ago = (st["tick"] - ua.get("last", st["tick"])) / 60
        print(f'結果の知らせ: ALERT: {ua["surface"] + " の" if ua.get("surface") else ""}建物が攻撃されている ({a["x"]:.1f}, {a["y"]:.1f})、最後の被弾は {ago:.0f} 秒前'
              '（10 秒被弾がなければ消える）')
    for h in st.get("held") or []:
        print(f"結果の知らせ: 遠くの襲撃（タレットがそろっていて、まだ何も壊されていないので止めていない）: {h}。片付いたら傷と弾を見る")
    finished = st.get("finished", [])
    plain = {}
    for f in finished:
        msg = str(f.get("msg", ""))
        if f["ok"] and not every and PLAIN_OK.fullmatch(f"{f['type']}: {msg}"):
            plain[f["type"]] = plain.get(f["type"], 0) + 1
        else:
            print(("  ok   " if f["ok"] else "  FAIL ") + f["type"] + ": " + msg)
    if plain:
        print("  ok   " + "、".join(f"{k} {n}" for k, n in plain.items()))
    if finished:
        print(f"  結果: ok {sum(f['ok'] for f in finished)} / FAIL {sum(not f['ok'] for f in finished)}")
    if st.get("timeout"):
        print("  (timeout: still running)")


def bad_args(kind, value, tb):
    # 引数の誤りで例外の山を見せない。spot・rail_path などが ValueError で落ちていた（第 24 話）
    if kind in (ValueError, IndexError, json.JSONDecodeError) and len(sys.argv) > 1:
        print(f"引数が違う（{kind.__name__}: {value}）。使い方は python3 bot/act.py --help")
        sys.exit(2)
    sys.__excepthook__(kind, value, tb)


# 1 話のスクショは約 3.5GB、書き出しは約 2GB 要る。満杯になると、ゲームは進むのにスクショが書けず抜ける（第 24 話）
DISK_STOP_GB = 1.5
DISK_WARN_GB = 5


COAL_LUA = ('local st=game.forces.player.get_item_production_statistics(game.surfaces[1]) local p=defines.flow_precision_index.ten_minutes '
            'rcon.print(st.get_flow_count{name="coal",category="input",precision_index=p}.." "..st.get_flow_count{name="coal",category="output",precision_index=p})')

PLACE_KEYS = {"hurt", "type", "name", "item", "position", "direction", "underground", "filter", "priority", "input_priority",
              "unsafe", "recipe", "bar", "optional", "on", "mirror"}


OPPOSITE = {"north": "south", "south": "north", "east": "west", "west": "east",
            "northeast": "southwest", "southwest": "northeast", "northwest": "southeast", "southeast": "northwest"}


def spread(tasks):
    """line・box・at・replace を付けた task を、1 個ずつの position に開く。壁の座標を作るプログラムを毎話書いていた（第 43・44 話）"""
    out = []
    for t in tasks if isinstance(tasks, list) else [tasks]:
        if isinstance(t, dict) and "heading" in t:
            if t["heading"] not in OPPOSITE or not str(t.get("item") or t.get("name")).endswith("signal"):
                sys.exit(f"heading は信号だけに、列車の進む向き（{'・'.join(OPPOSITE)}）で書く（{t}）。何も積んでいない")
            t = {**{k: v for k, v in t.items() if k != "heading"}, "direction": OPPOSITE[t["heading"]]}
        # bot.lua は知らない向きを北とみなすので、数字で書いた向きが黙って北になる（第 59 話）
        if isinstance(t, dict) and t.get("type") in ("place", "ghost") and t.get("direction") is not None and t["direction"] not in OPPOSITE:
            sys.exit(f"direction は {'・'.join(OPPOSITE)} のどれかで書く（{t}）。何も積んでいない")
        if isinstance(t, dict) and "path" in t:
            pts = t["path"]
            if t.get("type") not in ("place", "ghost") or not str(t.get("item") or t.get("name")).endswith("transport-belt") or t.keys() & {"position", "line", "box", "at", "direction"}:
                sys.exit(f"path はベルトの place だけに、角の [[x,y],…] を流れる順で書く（向きは自分で決まる。{t}）。何も積んでいない")
            if len(pts) < 2 or any((a[0] != b[0]) == (a[1] != b[1]) for a, b in zip(pts, pts[1:])):
                sys.exit(f"path は 2 点以上で、隣どうしは縦か横にまっすぐ並べる（{t}）。何も積んでいない")
            rest = {k: v for k, v in t.items() if k not in ("path", "to_dir")}
            for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
                way = ("east" if xb > xa else "west") if ya == yb else ("south" if yb > ya else "north")
                n = int(max(abs(xb - xa), abs(yb - ya)))
                out += [{**rest, "position": [xa + (xb - xa) * i / n, ya + (yb - ya) * i / n], "direction": way} for i in range(n)]
            out.append({**rest, "position": list(pts[-1]), "direction": t.get("to_dir", way)})
            continue
        if isinstance(t, dict) and "at" in t:
            if not t["at"] or not all(isinstance(p, list) and len(p) == 2 for p in t["at"]) or t.keys() & {"position", "line", "box"}:
                sys.exit(f"at は [[x,y],[x,y],…] の形で、position・line・box とは一緒に書かない（{t}）。何も積んでいない")
            out += spread([{**{k: v for k, v in t.items() if k != "at"}, "position": p} for p in t["at"]])
            continue
        if isinstance(t, dict) and "replace" in t:
            if t.get("type") != "place":
                sys.exit(f"replace は place だけに書く（{t}）。何も積んでいない")
            for one in spread([{k: v for k, v in t.items() if k != "replace"}]):
                out += ([{"type": "mine", "position": one["position"], "name": t["replace"]}] if one["type"] == "place" else []) + [one]
            continue
        if isinstance(t, dict) and "fill" in t:
            item, count = t["fill"]
            for one in spread([{k: v for k, v in t.items() if k != "fill"}]):
                out += [one, {"type": "insert", "position": one["position"], "item": item, "count": count}]
            continue
        if not isinstance(t, dict) or not ("line" in t or "box" in t):
            out.append(t)
            continue
        rest = {k: v for k, v in t.items() if k not in ("line", "box", "step", "gates")}
        if "line" in t:
            sides = [t["line"]]
        else:
            (x1, y1), (x2, y2) = t["box"]
            sides = [[[x1, y1], [x2, y1]], [[x2, y1], [x2, y2]], [[x2, y2], [x1, y2]], [[x1, y2], [x1, y1]]]
        step, gates = t.get("step", 1), {tuple(map(float, g)) for g in t.get("gates", [])}
        seen = set()
        for (xa, ya), (xb, yb) in sides:
            if step <= 0 or (xa != xb and ya != yb):
                sys.exit(f"line と box の辺は縦か横だけ、step は正の数（{t}）。何も積んでいない")
            size = max(abs(xb - xa), abs(yb - ya))
            for i in range(int(size / step + 1e-6) + 1):
                d = i * step / size if size else 0
                at = (float(xa + (xb - xa) * d), float(ya + (yb - ya) * d))
                if at in seen:
                    continue
                seen.add(at)
                one = {**rest, "position": list(at)}
                if at in gates:
                    one = {**one, "item": "gate", "direction": "north" if xa == xb else "east"}
                    one.pop("name", None)
                out.append(one)
        if lost := gates - seen:
            sys.exit(f"gates の {sorted(lost)} が線の上にない。何も積んでいない")
    return out


def refuse_unknown_types(tasks):
    """知らない種類を、セリフを記録する前に断る（第 29 話は remove と書いて、セリフだけ先に流れた）"""
    lua = LOGS.parent / "server" / "write" / "scenarios" / "claude-freeplay" / "bot.lua"
    known = set(re.findall(r"^handlers\.(\w+) =", lua.read_text(), re.M))
    if extra := {str(t.get("type")) for t in tasks} - known:
        turn = "向きを変えるなら、同じ所へ同じ物を place し、direction に新しい向きを書く。" if "rotate" in extra else ""
        sys.exit(f"{turn}知らない種類の task: {'、'.join(sorted(extra))}。使えるのは {'・'.join(sorted(known))}。何も積んでいない")


def robots_stuck(r):
    """荷物の置き場がなくて止まっているロボット（第 32 話は建設ロボットの半分が止まり、画面の警告にユーザーが気づいた）"""
    return r.lua(Path(__file__).with_name("robots.lua").read_text()).strip()


def platform_state(r, name):
    return r.lua(Path(__file__).with_name("platform.lua").read_text().replace("NAME", lua_str(name), 1)).strip()


def withdraw_say(text):
    """最初の task がすぐ失敗した時、絵のないセリフを記録から外す"""
    rows = TIMELINE.read_text().splitlines()
    for i in range(len(rows) - 1, -1, -1):
        ev = json.loads(rows[i])
        if ev["event"] == "say" and ev["text"] == text:
            del rows[i]
            TIMELINE.write_text("".join(x + "\n" for x in rows))
            print("最初の task がすぐ失敗したので、セリフの記録を取り消した。直したら --say を付けてもう一度打つ")
            return


def hidden_by(x, y, text):
    """画面（1280×720）のその点を隠す物の名前。字幕の高さは行数で変わる"""
    lines = -(-len(text) // 21)
    if x < 20 or x > 1260 or y < 20 or y > 700:
        return "画面の外"
    if x < 365 and y < 440:
        return "左上の持ち物と地図の欄"
    if x < (780 if lines > 1 else 40 + 37 * len(text)) and 655 - 45 * lines < y < 690:
        return "左下の字幕"
    if (x > 1010 and y > 300) or (x > 880 and y > 560):
        return "右下のつむぎ"
    if x > 850 and y < 130:
        return "右上の表示"
    return ""


def refuse_hidden(at, stand, text, zoom, tasks=()):
    """--point の物が、話し始めの絵で隠れる所に立っていたら、話す前に止める"""
    px = 32 * zoom

    def why_at(p):
        return hidden_by(640 + (at[0] - p["x"]) * px, 360 + (at[1] - p["y"]) * px, text)

    # 話しながらすぐ近くへ歩くなら、着いた所から見えればよい
    if tasks and tasks[0].get("type") == "walk" and not ON:
        p = tasks[0]["position"]
        to = {"x": p[0], "y": p[1]} if isinstance(p, list) else p
        if abs(to["x"] - stand["x"]) + abs(to["y"] - stand["y"]) <= 15 and not why_at(to):
            return
    if why := why_at(stand):
        sys.exit(f"({at[0]:g}, {at[1]:g}) は{why}で見えない（今の足元 ({stand['x']:.0f}, {stand['y']:.0f})）。"
                 f"({at[0] - 120 / px:.0f}, {at[1] + 100 / px:.0f}) のあたりへ walk してから話す。何も積んでいない")


def refuse_far_this(stand, text, tasks):
    """「この腕」と話す間、まだ遠くの別の所が映っているなら、話す前に止める（第 61 話でユーザーが気づいた）"""
    m = re.search(r"この(?!調子|後|あと|間|まま|前|次|先|話|回|星|とおり|通り|ため|[一二三四五六七八九十0-9]+(?:分|秒|話))[^、。！？｜]{1,6}|ここ(?!まで|から)", text)
    walk = next((t for t in tasks if t.get("type") == "walk"), None)
    if ON or not m or not walk:
        return
    p = walk["position"]
    to = {"x": p[0], "y": p[1]} if isinstance(p, list) else p
    far = ((to["x"] - stand["x"]) ** 2 + (to["y"] - stand["y"]) ** 2) ** 0.5
    if far > 25:
        sys.exit(f"「{m[0]}」と話すが、この do は {far:.0f} マス先へ歩くので、話す間は今いる所が映る。"
                 "先に歩いて、着いてから話す。向かう途中で話すなら「替えに行くね」「北の鉱山は」のように、物を指さない言い方にする。何も積んでいない")


def nudge_pointing(text):
    """場所を指すセリフで、指した物が字幕（左下）に隠れていないかを思い出させる"""
    if m := re.search(r"ここ(?!まで)|こっち|あそこ|見て", text):
        print(f"「{m[0]}」と言っている。指す物の左下（左へ 4・下へ 3 マスくらい）に立って話すと、字幕に隠れない。--say の前に --point X,Y を付ければ、隠れる時は話す前に止まる")


def nudge_side_loads(tasks):
    """束の中のベルトの、横からの合流を知らせる。片方の車線にしか乗らず、材料の漏れもここで起きる（第 29 話）"""
    move = {"north": (0, -1), "east": (1, 0), "south": (0, 1), "west": (-1, 0)}
    belts = {tuple(t["position"]): t for t in tasks if t.get("type") in ("place", "ghost") and isinstance(t.get("position"), list)
             and re.search(r"(transport|underground)-belt$", str(t.get("name"))) and t.get("direction", "north") in move}
    out = []
    for (x, y), t in belts.items():
        if t.get("underground") == "input":
            continue
        d = move[t.get("direction", "north")]
        to = (x + d[0], y + d[1])
        nxt = belts.get(to)
        if not nxt or nxt.get("direction", "north") == t.get("direction", "north"):
            continue
        v = move[nxt.get("direction", "north")]
        behind = belts.get((to[0] - v[0], to[1] - v[1]))
        straight = behind and behind.get("underground") != "input" and behind.get("direction", "north") == nxt.get("direction", "north")
        if d != (-v[0], -v[1]) and (nxt.get("underground") or straight):
            out.append(f"({x:g}, {y:g}) → ({to[0]:g}, {to[1]:g})" + ("（地下の口）" if nxt.get("underground") else ""))
    if out:
        print(f"横からの合流 {len(out)} か所: {'、'.join(out[:5])}。片方の車線にしか乗らない。両方に乗せるなら分配器、つなぐ気がないなら 1 マス空ける")


def belt_touch(r, tasks, refuse=False):
    """今あるベルトとのぶつかり。隣の線の終わりから石炭や鉄が混ざり、地下の口をふつうのベルトで消した（第 57 話）"""
    belts = [{k: t[k] for k in ("name", "position", "direction", "underground") if k in t} for t in tasks
             if t.get("type") in ("place", "ghost") and re.search(r"(transport|underground)-belt$", str(t.get("name")))
             and isinstance(t.get("position"), list) and t.get("direction", "north") in ("north", "east", "south", "west")]
    if not belts:
        return
    for b in belts:
        b.setdefault("direction", "north")
    gone = [t["position"] for t in tasks if t.get("type") in ("mine", "unbuild") and isinstance(t.get("position"), list)]
    out = json.loads(r.lua(Path(__file__).with_name("belt_touch.lua").read_text().replace("ARGS", lua_str(json.dumps({"belts": belts, "gone": gone})), 1)))
    if out["cut"]:
        why = f"地下ベルトの口 {out['cut']} を、ふつうのベルトで置き換えようとしている。地下の道が切れる。同じ速さの地下ベルトに替えるか、わざとなら先に mine・unbuild する"
        if refuse:
            sys.exit(why + "。何も積んでいない")
        print(why)
    if out["slow"]:
        why = f"速いベルトの途中を遅い地下ベルトでくぐろうとしている: {out['slow']}。そこで流れが細る。前後のベルトと同じ速さの地下ベルト（赤なら fast-underground-belt）を使う。手持ちになければ先に作る"
        if refuse:
            sys.exit(why + "。何も積んでいない")
        print(why)
    if out["flow"]:
        print(f"今あるベルトの終わりが、新しい線の途中へ流れ込む: {out['flow']}。つなぐ気がないなら、1 マス外すか離して通す")


def pipe_touch(r, tasks):
    """新しい管が、前の工事で残った別の液体の管とくっつく所（第 61 話で、溶けた鉄と銅がつながりかけた）"""
    pipes = [t["position"] for t in tasks if t.get("type") in ("place", "ghost") and t.get("name") == "pipe" and isinstance(t.get("position"), list)]
    if not pipes:
        return
    gone = [t["position"] for t in tasks if t.get("type") in ("mine", "unbuild") and isinstance(t.get("position"), list)]
    if out := r.lua(Path(__file__).with_name("pipe_touch.lua").read_text().replace("ARGS", lua_str(json.dumps({"pipes": pipes, "gone": gone})), 1)).strip():
        print(out)


def refuse_unknown_keys(tasks):
    """place と set_bar が読まない鍵を断る。黙って捨てると、効いたと思い込む（第 26・27・49 話）。"""
    for i, t in enumerate(tasks, 1):
        if t.get("type") == "set_bar" and (extra := sorted(set(t) - {"type", "position", "name", "slots", "on"})):
            sys.exit(f"{i} 番目の set_bar に知らない鍵がある: {'、'.join(extra)}。使える枠の数は slots で書く（省くと上限なし）。何も積んでいない")
        if t.get("type") in ("place", "ghost") and not t.get("name") and not t.get("item"):
            sys.exit(f"{i} 番目の place に name がない。何も積んでいない")
        extra = sorted(set(t) - PLACE_KEYS) if t.get("type") in ("place", "ghost") else []
        if extra:
            sys.exit(f"{i} 番目の place に知らない鍵がある: {'、'.join(extra)}。使えるのは {'・'.join(sorted(PLACE_KEYS))}。何も積んでいない")


def nudge_unused_keys(tasks):
    """どの task も読まない鍵を知らせる。output_priority などが黙って捨てられていた（第 79 話）"""
    bot = (Path(__file__).parents[1] / "server/write/scenarios/claude-freeplay/bot.lua").read_text()
    read = set(re.findall(r"\btask\.(\w+)", bot)) | set(re.findall(r"""["'](\w+)["']""", Path(__file__).read_text()))
    for t in tasks:
        if extra := sorted(set(t) - read):
            print(f"注意: {t.get('type')} の {'、'.join(extra)} は、どの道具も読まない鍵なので効かない。書き方を play/ で見る")


def nudge_speed_modules(tasks):
    """機械を足せば済む所を、スピードモジュールで補っていた（第 79 話の後でユーザーから）"""
    if any(t.get("type") == "module" and str(t.get("item")).startswith("speed-module") for t in tasks):
        print("注意: 足りない物を増やすためなら、スピードモジュールより先に、同じ機械を横に足す。置く場所がない所・発射台のように増やしにくい物だけにする")


def nudge_coal(r, tasks):
    """石炭を燃やす物を足した時、石炭の作る数と使う数を見せる（第 32 話はボイラーを足して停電した）"""
    if any(t.get("type") == "place" and t.get("name") in ("boiler", "stone-furnace", "steel-furnace") for t in tasks):
        made, used = map(float, r.lua(COAL_LUA).split())
        print(f"石炭（直近 10 分の 1 分あたり）: 作る {made:.0f} / 使う {used:.0f}。ボイラー 1 台は、全力で 1 分に約 27 個使う"
              + ("。【もう足りない。先に石炭を増やす】" if used >= made else ""))


def show_beacons(r, tasks, planned):
    """ビーコンの届く機械と速さを出す。重ねた時の効きの落ち方と、機械の空き枠は、数だけ見ていては気づかない（第 34 話）"""
    modules = [t for t in tasks if t.get("type") == "insert" and "-module" in str(t.get("item"))]
    beacons = [t["position"] for t in tasks if t.get("type") in ("place", "ghost") and "beacon" in (t.get("name"), t.get("item"))]
    if not planned:
        beacons += [t["position"] for t in modules if t["position"] not in beacons]
    if beacons:
        arg = {"new" if planned else "now": beacons, "module": modules[0]["item"] if modules else "speed-module"}
        if out := r.lua(Path(__file__).with_name("beacons.lua").read_text().replace("ARGS", "[==[" + json.dumps(arg) + "]==]", 1)).strip():
            print(out)


LEFT_GHOSTS_LUA = (
    'local c=remote.call("claude","character") local s=game.surfaces[1] if not c or s.platform then return end local f=c.force local by,o={},{} '
    'local function add(what,p) local b=by[what] or {n=0} by[what]=b b.n=b.n+1 '
    'local d=((p.x-c.position.x)^2+(p.y-c.position.y)^2)^0.5 if not b.d or d<b.d then b.d=d b.p=p end end '
    'for _,g in pairs(s.find_entities_filtered{name="entity-ghost",force=f}) do '
    'if #s.find_logistic_networks_by_construction_area(g.position,f)==0 then add("建てる印 "..g.ghost_name,g.position) end end '
    'for _,e in pairs(s.find_entities_filtered{to_be_deconstructed=true}) do '
    'if #s.find_logistic_networks_by_construction_area(e.position,f)==0 then add("撤去の印 "..e.name,e.position) end end '
    'for _,e in pairs(s.find_entities_filtered{type="logistic-container",force=f}) do '
    'if not s.find_logistic_network_by_position(e.position,f) then local i=e.get_inventory(1).get_contents()[1] add("荷物の届かない箱 "..e.name..(i and "（"..i.name.." 入り。ロボットは使えない）" or ""),e.position) end end '
    'for k,b in pairs(by) do o[#o+1]=string.format("%s %d（例 (%g, %g)%s）",k,b.n,b.p.x,b.p.y,c.surface==s and string.format("、近い物で %.0f マス先",b.d) or "") end table.sort(o) '
    'rcon.print(table.concat(o,"、"))')


DROPPED_LUA = (
    'local by,o={},{} for _,t in pairs(storage.suspended or {}) do local k=t.type..(t.type~="walk" and (t.name or t.item or t.recipe) and " "..(t.name or t.item or t.recipe) or "") '
    'if not by[k] then by[k]={} o[#o+1]=k end local p=t.position if p then by[k][#by[k]+1]=string.format("(%g, %g)",p.x or p[1],p.y or p[2]) else by[k][#by[k]+1]="" end end '
    'for i,k in ipairs(o) do local at={} for _,p in ipairs(by[k]) do if p~="" and #at<6 then at[#at+1]=p end end '
    'o[i]=k.." × "..#by[k]..(#at>0 and "（"..table.concat(at," ")..(#by[k]>#at and " ほか" or "").."）" or "") end rcon.print(table.concat(o,"、"))')


# 建設ロボットは、携帯ロボットポートの電気が容量の 2 割（7MJ）貯まるまで飛ばない
PORTABLE_LUA = (
    'local c=remote.call("claude","character") if not c or c.surface.platform or not c.grid then return end '
    'if c.surface.count_entities_filtered{name="entity-ghost",force=c.force,position=c.position,radius=15}==0 then return end '
    'for _,q in pairs(c.grid.equipment) do if q.type=="roboport-equipment" and q.energy<q.max_energy*0.2 then '
    'rcon.print(string.format("携帯ロボットポートの電気が %.1f / %.0f MJ。%.0f MJ 貯まるまで建設ロボットは飛ばない",q.energy/1e6,q.max_energy/1e6,q.max_energy*0.2/1e6)) return end end')


# 回路の条件でわざと休ませているボイラーは、燃料切れに数えない
RESTING_LUA = (
    'local function resting(b) for _,i in pairs(b.surface.find_entities_filtered{type="inserter",position=b.position,radius=4}) do '
    'if i.drop_target==b and i.status==defines.entity_status.disabled_by_control_behavior then return true end end return false end ')

POWER_LUA = (
    RESTING_LUA +
    'local now,cap,dry,rest,off,cold,by=0,0,0,0,0,{},{} for _,e in pairs(game.surfaces.nauvis.find_entities_filtered{type="generator",force="player"}) do '
    # 蒸気の来ていない発電機と、電柱につながっていない発電機は、出せる量に数えない
    'now=now+e.energy_generated_last_tick by[e.name]=(by[e.name] or 0)+e.energy_generated_last_tick if not e.is_connected_to_electric_network() then off=off+1 elseif e.get_fluid_count()>=1 then cap=cap+e.prototype.get_max_energy_production() end end '
    'for _,e in pairs(game.surfaces.nauvis.find_entities_filtered{type="reactor",force="player"}) do if e.status==defines.entity_status.no_fuel then cold[#cold+1]=string.format("(%.0f, %.0f)",e.position.x,e.position.y) end end '
    'for _,b in pairs(game.surfaces.nauvis.find_entities_filtered{type="boiler",force="player"}) do if b.status==defines.entity_status.no_fuel then if resting(b) then rest=rest+1 else dry=dry+1 end end end '
    'local parts={} for n,v in pairs(by) do parts[#parts+1]=string.format("%s %.0f MW",n=="steam-turbine" and "タービン" or n=="steam-engine" and "蒸気機関" or n,v*60/1e6) end table.sort(parts) '
    'if cap>0 and (ALWAYS or now/cap>0.95 or dry>2) then rcon.print(string.format("発電 %.0f / %.0f MW（%.0f%%。内訳 %s）、燃料切れのボイラー %d 台%s%s%s",now*60/1e6,cap*60/1e6,100*now/cap,table.concat(parts,"・"),dry,rest>0 and "、条件で休ませているボイラー "..rest.." 台" or "",#cold>0 and "、燃料切れの原子炉 "..table.concat(cold," ") or "",off>0 and "、電柱につながっていない発電機 "..off.." 台（上限に入れていない）" or "")) end')


SOLAR_LUA = (
    'local s=game.surfaces[1] local n,now=0,0 for _,e in pairs(s.find_entities_filtered{type="solar-panel",force="player"}) do n=n+1 '
    'now=now+e.prototype.get_max_energy_production(e.quality)*s.solar_power_multiplier*s.get_property("solar-power")/100 end '
    'local m,has,room=0,0,0 for _,e in pairs(s.find_entities_filtered{type="accumulator",force="player"}) do m=m+1 has=has+e.energy room=room+e.electric_buffer_size end '
    'if n+m>0 then local o=string.format("太陽電池 %d 枚（昼の最大 %.1f MW）、蓄電池 %d 台（%.0f / %.0f MJ）",n,now*60/1e6,m,has/1e6,room/1e6) '
    'if not s.platform then local d=s.daytime local function to(x) return ((x-d)%1)*s.ticks_per_day/60 end '
    'if d>=s.dusk and d<s.dawn then o=o..string.format("。今は%s。太陽電池が全力に戻るまでゲーム内 %.0f 秒",d<s.evening and "夕方" or d<s.morning and "夜" or "朝方",to(s.dawn)) '
    'else o=o..string.format("。今は昼。暗くなりはじめるまでゲーム内 %.0f 秒",to(s.dusk)) end end rcon.print(o) end')


def nudge_power(r):
    """機械を速くした後に停電しかけるのをくり返したので、余裕がない時だけ出す（第 32・41 話）"""
    if out := r.lua(POWER_LUA.replace("ALWAYS", "false")).strip():
        print(out + "。【機械やモジュールを足す前に、発電と石炭を増やすか、使う電気を減らす】")


def nudge_train_fuel(r):
    """列車が燃料切れで線路の途中に止まっても、trains を打つまで気づけなかった（第 43 話の南の鉄の列車）"""
    import factory_map
    for t in factory_map.train_fuel(r):
        print(f"燃料の少ない{t}。機関車に `insert` で石炭を入れ、駅で補充するインサーターと箱も見る")


def train_block(r, nudge):
    return r.lua(Path(__file__).with_name("train_block.lua").read_text().replace("NUDGE", "true" if nudge else "false", 1)).strip()


def nudge_train_block(r):
    """信号で止まった列車は、普通の待ちとにらみ合いの見分けがつきにくい（ユーザーから）"""
    if out := train_block(r, True):
        print(out + "\n（にらみ合いは、1 本を手動にして下げてから、すれ違う所と信号を直す）" if "にらみ合い" in out else out)


def rail_faults(r, always=False):
    """信号のない交差でぶつかる列車と、どの駅でも燃料の入らない機関車（どちらも第 70 話）"""
    run = lambda name: r.lua(Path(__file__).with_name(name).read_text().replace("ALWAYS", "true" if always else "false")).strip()
    if out := run("rail_cross.lua"):
        print(f"信号のない所で線路が交わり、同時に通るとぶつかる: {out}。どちらの線も、手前に連動式信号、抜けた先に普通の信号を置く")
    if out := run("loco_fed.lua"):
        print(f"どの駅にも燃料を入れる腕がない: {out}。切れると止まるので、止まる位置の横に燃料の箱と腕を置く")


ON_RAIL_LUA = ('local c=remote.call("claude","character") if c and c.valid and not c.vehicle then local p=c.position '
    'if c.surface.count_entities_filtered{type={"straight-rail","curved-rail-a","curved-rail-b","half-diagonal-rail"},area={{p.x-0.9,p.y-0.9},{p.x+0.9,p.y+0.9}}}>0 then rcon.print(string.format("(%.1f, %.1f)",p.x,p.y)) end end')


def refuse_and_waits(tasks):
    """full と time を並べただけだと「両方」になり、満杯まで出発しない（第 70 話）"""
    for t in tasks:
        for st in (t.get("schedule") or []) if t.get("type") == "train" else []:
            w = st.get("wait") or []
            for a, b in zip(w, w[1:]):
                if {a.get("type"), b.get("type")} & {"time", "inactivity"} and "compare" not in b:
                    sys.exit(f"{st.get('station')} の {a.get('type')} と {b.get('type')} は、このままだと両方そろうまで出発しない。"
                             'どちらかでよければ後ろに "compare":"or"、両方なら "compare":"and" を書く。積んでいない')


def alerts(r, always):
    """カメラ役の画面に出ている警告。物がないという警告には、何がいくつ足りないかも付ける"""
    out = r.lua(Path(__file__).with_name("alerts.lua").read_text().replace("ALWAYS", "true" if always else "false")).strip()
    if "倉庫にない" in out and (short := r.lua(Path(__file__).with_name("short.lua").read_text()).strip()):
        out += "\n足りない物: " + short
    return out


def nudge_alerts(r):
    """掘削機に入れるモジュールが足りない警告が出続けていたのに、見ていなかった（工場ツアー #2 の後でユーザーから）"""
    if out := alerts(r, False):
        print("画面に出ている警告:\n" + out)
        if "リペアキットが足りない" in out and (where := empty_ports(r)):
            print(where)


def nudge_no_power(r):
    """ロボットに建てさせた手わたしの腕に電気が来ず、後半まで気づかなかった（第 57 話）"""
    if out := r.lua(Path(__file__).with_name("no_power.lua").read_text()).strip():
        print(f"電柱の給電の範囲の外で、電気が来ていない: {out}")


RESEARCH_LUA = (
    'local t=game.forces.player.current_research if not t then return end local o={} for _,i in pairs(t.research_unit_ingredients) do o[#o+1]=i.name end table.sort(o) '
    'local now={name=t.name,packs=table.concat(o,"・")} local was=storage.told_research storage.told_research=now '
    'if was and was.packs~=now.packs then rcon.print(string.format("研究が %s から %s に替わり、要るパックも変わった（%s → %s）",was.name,now.name,was.packs,now.packs)) end')


def nudge_research(r):
    """要るパックの違う研究どうしで、動いている研究所の数を比べて話した（第 57 話）"""
    if out := r.lua(RESEARCH_LUA).strip():
        print(out + "。動いている研究所の数は、前と比べられない")


def nudge_labs(r):
    """研究所が半分より多く止まっていても、手元の作業中は気づけない（第 43・44 話で 4 回）"""
    if out := r.lua(Path(__file__).with_name("labs.lua").read_text()).strip():
        print(out)
    elif out := packs(r, soon=True):
        print(out)


def packs(r, soon=False):
    """研究の列に要るパックの、作る速さ・要る速さ・在庫がもつ時間。soon なら、今の研究が 3 分以内に切れる時だけ"""
    return r.lua(f"local SOON = {str(soon).lower()} " + Path(__file__).with_name("packs.lua").read_text()).strip()


def nudge_portable(r):
    if out := r.lua(PORTABLE_LUA).strip():
        print(out)


def nudge_left_ghosts(r):
    """ロボットの届かない所の印は、手を出すまで残り続ける（第 36 話の南の巣）。遠くの物も、画面には警告が出続ける"""
    out = r.lua(LEFT_GHOSTS_LUA).strip()
    # 同じ物を毎回出すと読まれなくなるので、顔ぶれが変わった時だけ
    key = lua_str(re.sub(r"、近い物で [^）]*", "", out))
    if r.lua(f"rcon.print(storage.told_left=={key} and 1 or 0) storage.told_left={key}").strip() != "1" and out:
        print(f"ロボットの届く範囲の外: {out}。手で片付けるか、ロボットポートを足すか、要らない印なら clear_ghosts で消す")


BROKEN_LUA = (
    'local c=remote.call("claude","character") local f=game.forces.player local by={} '
    'for _,l in pairs(storage.lost or {}) do if l.surface and not l.told and game.surfaces[l.surface] then l.told=true local k=l.surface.."/"..l.name '
    'local b=by[k] or {n=0,l=l} by[k]=b b.n=b.n+1 end end '
    'for _,b in pairs(by) do local l=b.l local s=game.surfaces[l.surface] local pf=s.platform '
    'local o=(pf and pf.name.."の " or "")..l.name.." "..b.n.." 個（例 ("..l.position.x..", "..l.position.y..")" '
    'if not pf then if c and c.surface==s then o=o.."、"..math.floor(((l.position.x-c.position.x)^2+(l.position.y-c.position.y)^2)^0.5).." マス先" end '
    'local nets=s.find_logistic_networks_by_construction_area(l.position,f) local have=0 for _,n in pairs(nets) do have=have+n.get_item_count(((prototypes.entity[l.name] or {}).items_to_place_this or {{name="wood"}})[1].name) end '
    'local bare=l.name:find("turret") and guarded(s,l.position)~="設備" '
    'if bare then o=o.."、60 マス以内に守る設備がない。直さなくてよい" elseif #nets==0 then o=o.."、ロボットの届かない所。手で置く" elseif have<b.n then o=o.."、ロボットの倉庫に "..have.." 個で建て直せない" else o=o.."、ロボットが建て直す" end '
    # 5 分より間が空いたら別の襲撃として数える
    'local raids,last=0,-math.huge for _,p in pairs(storage.lost) do if p.surface==l.surface and p.tick and (p.position.x-l.position.x)^2+(p.position.y-l.position.y)^2<900 then '
    'if p.tick-last>18000 then raids=raids+1 end last=p.tick end end '
    'if raids>1 and not bare then o=o.."、【このあたりで壊されたのは "..raids.." 回目。直すだけにせず、タレットか壁を増やす】" '
    'local g={} for _,n in pairs(s.find_entities_filtered{type="unit-spawner",force="enemy",position=l.position,radius=250}) do if f.is_chunk_charted(s,{math.floor(n.position.x/32),math.floor(n.position.y/32)}) then '
    'local k=math.floor(n.position.x/64).."/"..math.floor(n.position.y/64) local d=((n.position.x-l.position.x)^2+(n.position.y-l.position.y)^2)^0.5 local q=g[k] or {n=0,d=d,p=n.position} g[k]=q q.n=q.n+1 if d<q.d then q.d,q.p=d,n.position end end end '
    'local near={} for _,q in pairs(g) do near[#near+1]=q end table.sort(near,function(a,b) return a.d<b.d end) '
    'for i=1,math.min(2,#near) do o=o..(i==1 and "【近い巣: " or "、")..string.format("(%.0f, %.0f) に %d、%.0f マス",near[i].p.x,near[i].p.y,near[i].n,near[i].d) end if #near>0 then o=o.."】" end end end '
    'rcon.print(o.."）") end')


NEW_NESTS_LUA = (
    'local by={} for _,n in pairs(storage.new_nests or {}) do local s=game.surfaces[n.surface] if s then '
    'local k=n.surface.."/"..math.floor(n.position.x/32).."/"..math.floor(n.position.y/32) local b=by[k] or {n=0,p=n.position,s=s} by[k]=b b.n=b.n+1 end end '
    'storage.new_nests={} '
    'for _,b in pairs(by) do local best,d for _,e in pairs(b.s.find_entities_filtered{force="player",position=b.p,radius=300}) do '
    'if e.type~="character" and e.type~="entity-ghost" and not e.type:find("rail") and not e.type:find("robot") then local x=((e.position.x-b.p.x)^2+(e.position.y-b.p.y)^2)^0.5 if not d or x<d then best,d=e,x end end end '
    'rcon.print(string.format("%s (%.0f, %.0f) に巣 %d%s",b.s.name=="nauvis" and "" or b.s.name.." の",b.p.x,b.p.y,b.n,best and string.format("。いちばん近い設備は %s (%.0f, %.0f)、%.0f マス",best.name,best.position.x,best.position.y,d) or "")) end')


STILL_BROKEN_LUA = (
    'local c=remote.call("claude","character") if not c or c.surface.platform then return end local s=c.surface local o,more,seen={},0,{} '
    'for _,l in pairs(storage.lost or {}) do local k=l.position.x..","..l.position.y '
    'if l.surface==s.name and not seen[k] and (l.position.x-c.position.x)^2+(l.position.y-c.position.y)^2<1600 then seen[k]=true '
    'local g=s.find_entities_filtered{name="entity-ghost",position=l.position,radius=0.5,limit=1}[1] if g then if #o>=8 then more=more+1 else '
    'local have for _,n in pairs(s.find_logistic_networks_by_construction_area(l.position,c.force)) do have=(have or 0)+n.get_item_count(g.ghost_prototype.items_to_place_this[1].name) end '
    'o[#o+1]=g.ghost_name.." ("..k..")"..(not have and " 手で置く" or have==0 and " ロボットの倉庫にないので手で置く" or " ロボットが直す") end end end end '
    'if #o>0 then rcon.print(table.concat(o,"、")..(more>0 and " ほか "..more or "")) end')


def nudge_still_broken(r):
    """壊れた 5 マスのうち 3 マスだけ直して「なおった」と話した（第 46 話）"""
    if out := r.lua(STILL_BROKEN_LUA).strip():
        print("近くで壊れたまま、まだ直っていない: " + out + "。「直った」と話すのは、これが消えてから")


GHOST_LIST_LUA = (
    'local N={} for k,v in pairs(defines.direction) do N[v]=k end local n=0 '
    'for _,g in pairs(game.surfaces[1].find_entities_filtered{name="entity-ghost",position={%g,%g},radius=%g,force="player"}) do n=n+1 '
    'if n<=150 then rcon.print(string.format("%%s (%%g, %%g)%%s",g.ghost_name,g.position.x,g.position.y,g.supports_direction and " "..N[g.direction] or "")) end end '
    'rcon.print("印 "..n.." 個"..(n>150 and "（150 個まで出した）" or ""))')


def empty_ports(r):
    """建設ロボットのいない拠点は、材料があっても壊れたままになる（第 77 話）"""
    here = Path(__file__)
    found = (r.lua("local ONLY_EMPTY = true " + here.with_name("ports.lua").read_text()).strip(),
             r.lua(here.with_name("stuck_ship.lua").read_text()).strip())
    return "\n".join(x for x in found if x)


def unmended(r, always=False, mendable=False):
    """mendable なら、つむぎが行けない星の、ロボットも届かない所を除く"""
    return r.lua(f"local MENDABLE = {str(mendable).lower()} " + Path(__file__).with_name("unmended.lua").read_text().replace("ALWAYS", "true" if always else "false")).strip()


def nudge_unmended(r):
    """遠くのベルト 2 枚が倉庫になくて直らず、石炭が 1 分 2 個に落ちるまで気づかなかった（第 68 話）"""
    if out := unmended(r):
        print(f"【壊れたまま直せず、流れが切れている】{out}。その品を供給チェストに入れるか、手で置きに行く。直るまで 5 分ごとに出る")


def dead_ends(r, always=False):
    return r.lua(Path(__file__).with_name("dead_end.lua").read_text().replace("ALWAYS", "true" if always else "false")).strip()


def nudge_dead_ends(r):
    """生産力モジュールの出口が要求チェストで、満杯のまま、よその機械がモジュール待ちで止まった（第 69 話）"""
    if out := dead_ends(r):
        print(f"機械の出口が要求チェストで、ほかへ出ていけずに満杯: {out}。供給チェストに替えると、ロボットが配れる")


NO_FUEL_LUA = (
    'local by,n={},0 for _,e in pairs(game.surfaces.nauvis.find_entities_filtered{type={"furnace","mining-drill","inserter"},force="player"}) do '
    'if e.status==defines.entity_status.no_fuel then n=n+1 local b=by[e.name] or {n=0,p=e.position} by[e.name]=b b.n=b.n+1 end end '
    'local told=storage.told_no_fuel or 0 if n<told then storage.told_no_fuel=n end if n<told+3 then return end storage.told_no_fuel=n '
    'local o={} for k,b in pairs(by) do o[#o+1]=string.format("%s %d 台（例 (%g, %g)）",k,b.n,b.p.x,b.p.y) end table.sort(o) rcon.print(table.concat(o,"、"))')


def nudge_no_fuel(r):
    """手前の線を速くしたら、ベルトの終わりのかまど 24 台が燃料切れになり、しばらく気づかなかった（第 47 話）"""
    if out := r.lua(NO_FUEL_LUA).strip():
        print("燃料切れの設備が増えた: " + out + "。石炭のベルトを上流へたどる。手前で足した機械が取っていないかも見る")


REQUESTS_LUA = (
    'local c=remote.call("claude","character") local p=c and c.get_logistic_point(defines.logistic_member_index.character_requester) local told=storage.told_requests or {} '
    'local keep,o={},{} for _,q in pairs(p and p.filters or {}) do local have=c.get_item_count(q.name) '
    'if have>=q.count then keep[q.name]=told[q.name] or game.tick if not told[q.name] or game.tick-told[q.name]>36000 then keep[q.name]=game.tick o[#o+1]=q.name.." "..q.count.."（手持ち "..have.."）" end end end '
    'storage.told_requests=keep if #o>0 then rcon.print(table.concat(o,"、")) end')


def nudge_requests(r):
    """受け取り終えた注文が残っていると、使った分だけロボットが運び続け、工場の分が減る（第 46 話の赤い弾倉 500 個）"""
    if out := r.lua(REQUESTS_LUA).strip():
        print("物流ロボットへの注文が、そろった後も続いている: " + out + "。補充を続けたい物でなければ request の count 0 でやめる")


def nudge_new_nests(r):
    if out := r.lua(NEW_NESTS_LUA).strip():
        print("新しい巣ができた: " + "、".join(x.strip() for x in out.splitlines()) + "。近い所の守りと弾を見る")


def clean_nests(r, always):
    return r.lua(Path(__file__).with_name("clean_nests.lua").read_text().replace("ALWAYS", "true" if always else "false")).strip()


def nudge_clean_nests(r):
    """守りを足すだけで巣を残していると、襲撃が続く（第 62 話の後でユーザーから、時々思い出して掃除するように）"""
    if out := clean_nests(r, False):
        print(out + "。手が空いたら、頼まれなくても 1 か所ずつ掃除する（play/fight.md「巣を攻める前」）")


def refineries(r, always):
    """出口が詰まった精製所。ほかの星は、使う側が満杯で休むのがふつうなので、always の時だけ出す"""
    return r.lua(Path(__file__).with_name("refinery.lua").read_text().replace("ALWAYS", "true" if always else "false")).strip()


def nudge_refineries(r):
    """火力を休ませて固形燃料が余り、精製所が 20 分以上止まっていた（第 66 話）"""
    if out := refineries(r, False):
        print(out + "\n  その液体の使い道（クラッキングなど）をふやすか、使っていた機械を起こす")


def nudge_carried(r):
    """電子回路の 3 割をロボットが 100 マス以上運んでいたのに、聞かれるまで方針の先頭に出なかった（第 65 話の後でユーザーから）"""
    if out := r.lua(Path(__file__).with_name("carried_nudge.lua").read_text()).strip():
        print("ロボットがたくさん運び続けている:\n  " + out + "\n  使い道は carried <品名> で見る。ずっと使う分はベルトに替える候補。箱がたまれば止まる分はそのままでよい")


def nudge_broken(r):
    """遠くや宇宙で壊された物は、画面を見ていないと気づかない（第 40 話の西の壁のタレット）"""
    if out := r.lua(Path(__file__).with_name("guarded.lua").read_text() + BROKEN_LUA).strip():
        print("壊された: " + "、".join(out.splitlines()))


def named(tasks):
    """place は品名を item だけでも書けるので、確かめる側が見る name をそろえる"""
    return [{**t, "name": t["item"]} if t.get("type") == "place" and t.get("item") and not t.get("name") else t
            for t in (tasks if isinstance(tasks, list) else [tasks])]


def nudge_after_place(r, tasks):
    """置いた物の電気・ロボットの網・門の前のふさぎと、混ざったベルトから取るインサーターのフィルターを見る（第 28・43 話）"""
    placed = [{"name": t["name"], "position": t["position"]} for t in tasks if t.get("type") == "place" and t.get("name")]
    if placed:
        out = r.lua(Path(__file__).with_name("after_place.lua").read_text().replace("ARGS", "[==[" + json.dumps(placed) + "]==]", 1)).strip()
        if out:
            lines = out.splitlines()
            print("\n".join(lines[:6]) + (f"\nほか {len(lines) - 6} 件" if len(lines) > 6 else ""))


def nudge_power_cuts(r):
    """電柱を外す工事の間は止まってよいが、つなぎ忘れると停電が続く（第 25・54 話）"""
    if out := r.lua(Path(__file__).with_name("power_cuts.lua").read_text()).strip():
        lines = out.splitlines()
        print("【電気の線が切れたまま】" + "、".join(lines[:4]) + (f"、ほか {len(lines) - 4} か所" if len(lines) > 4 else "")
              + "。工事が終わったら、電柱でつなぎ直す")


OUT_OF_NET_LUA = (
    'local o={} for _,q in pairs(helpers.json_to_table(%s)) do local p={x=q[1],y=q[2]} '
    'if not game.surfaces[1].find_logistic_network_by_position(p,"player") then o[#o+1]="("..p.x..", "..p.y..")" end end rcon.print(table.concat(o,"、"))')


def nudge_out_of_net(r, tasks):
    """要求チェストを置いてから、配達の範囲の外だと気づいた（第 49 話）"""
    at = [t["position"] for t in tasks if t.get("type") in ("place", "ghost") and isinstance(t.get("position"), list)
          and re.match(r"(requester|passive-provider|active-provider|buffer|storage)-chest$", str(t.get("name")))]
    # 同じ束で置くロボットポートは、配達の範囲が中心から 25 マス
    ports = [t["position"] for t in tasks if t.get("name") == "roboport" and isinstance(t.get("position"), list)]
    at = [p for p in at if not any(abs(p[0] - q[0]) <= 25 and abs(p[1] - q[1]) <= 25 for q in ports)]
    if at and (out := r.lua(OUT_OF_NET_LUA % lua_str(json.dumps(at))).strip()):
        print(f"ロボットの配達の範囲の外にチェストを置こうとしている: {out}")


def nudge_rail_ends(r, tasks):
    """分岐の始点が 1 マスずれて、本線とつながらない線路を敷いた（第 48 話）"""
    rails = [{"position": t["position"]} for t in tasks if t.get("type") == "place" and "rail" in str(t.get("name")) and not str(t.get("name")).endswith("signal")]
    if rails:
        if out := r.lua(Path(__file__).with_name("rail_ends.lua").read_text().replace("ARGS", lua_str(json.dumps(rails)), 1)).strip():
            print(out)


MARKS_LUA = (
    'local marks=storage.asked_marks or {} for _,q in pairs(helpers.json_to_table(%s)) do local p=q.position local x,y=p.x or p[1],p.y or p[2] '
    # 置けなかった印や、途中で止まって付けていない印は数えない
    'if game.surfaces[1].find_entities_filtered{name="entity-ghost",ghost_name=q.name,position={x,y},radius=0.8,limit=1}[1] then marks[#marks+1]={name=q.name,x=x,y=y,s=game.surfaces[1].name} end end '
    'storage.asked_marks=marks if #marks==0 then return end '
    'local by,lost={},0 for _,m in pairs(marks) do local s=game.surfaces[m.s] '
    'if s and s.find_entities_filtered{name="entity-ghost",ghost_name=m.name,position={m.x,m.y},radius=0.8,limit=1}[1] then return end '
    'if s and s.find_entities_filtered{name=m.name,position={m.x,m.y},radius=0.8,limit=1}[1] then by[m.name]=(by[m.name] or 0)+1 else lost=lost+1 end end '
    'storage.asked_marks={} local o={} for k,n in pairs(by) do o[#o+1]=k.." "..n end table.sort(o) '
    'rcon.print("ロボットに頼んだ物が全部建った: "..table.concat(o,"、")..(lost>0 and "。【"..lost.." 個は、印も建物もない】" or ""))')


def nudge_marks_built(r, tasks):
    """遠くに頼んだ印が建ち終わったかを、毎回見に行っていた（第 48 話）"""
    asked = [{"name": t.get("name") or t.get("item"), "position": t["position"]} for t in tasks if t.get("type") == "ghost"]
    if out := r.lua(MARKS_LUA % lua_str(json.dumps(asked))).strip():
        print(out)


def nudge_idle_built(r, tasks):
    """建った知らせだけを見て、蒸気の来ていない蒸気機関 9 台に次の増設まで気づかなかった（第 58 話）"""
    asked = [{"name": t.get("name") or t.get("item"), "position": t["position"], "recipe": t.get("recipe")} for t in tasks if t.get("type") == "ghost"]
    if out := r.lua(Path(__file__).with_name("idle_built.lua").read_text().replace("ASKED", lua_str(json.dumps(asked)), 1)).strip():
        print(out)


def nudge_outside(r, tasks):
    """壁の外に置いた設備は、襲われるとすぐ壊れる（第 43 話のロボットポート）"""
    import factory_map
    at = {tuple(t["position"]) for t in tasks if t.get("type") == "place" and isinstance(t.get("position"), list)}
    if at and (out := [e for e in factory_map.outside_walls(r) if any(abs(e[1] - x) <= 1 and abs(e[2] - y) <= 1 for x, y in at)]):
        print("壁の外に置いた: " + "、".join(f"{n} ({x:g}, {y:g})" for n, x, y in out[:6]) + (f" ほか {len(out) - 6} 個" if len(out) > 6 else "")
              + "。同じ話のうちに、まわりごと壁で囲む（中へ移してもよい）。囲めたかは act.py walls で確かめる")


def nudge_belt_speed(r, tasks):
    """速いベルトを置いた所に、遅いベルト 1 本ぶんしか流れ込まないなら知らせる"""
    import factory_map
    at = {tuple(t["position"]) for t in tasks if t.get("type") == "place" and "belt" in str(t.get("name"))
          and not str(t["name"]).startswith(("transport", "underground")) and isinstance(t.get("position"), list)}
    if not at:
        return
    wasted, narrow = factory_map.belt_speed(r)
    if hit := [w for w in wasted if at & {tuple(c) for c in w["cells"]}]:
        print("注意: 速くした意味がまだない: " + "、".join(factory_map.wasted_text(w) for w in hit[:3])
              + "。その上流も速くするか、別の線を合流させる")
    pos = [tuple(map(float, w["at"].strip("()").split(","))) for w in narrow]
    if narrow := [w for w, p in zip(narrow, pos) if any(abs(p[0] - x) + abs(p[1] - y) <= 40 for x, y in at)]:
        print("注意: 速い線の途中に遅いベルトが残っている: " + "、".join(w["at"] for w in narrow[:5]))


def nudge_split(tasks):
    """優先を決めずに分配器を置くと、元の列が半分に細る（第 34 話は鋼を分けすぎて、紫のパックが 1 分 12 → 3 個に落ちた）"""
    if at := [t["position"] for t in tasks if t.get("type") in ("place", "ghost") and str(t.get("name")).endswith("splitter")
              and not {"priority", "filter"} & set(t)]:
        print(f"分配器 {'、'.join(f'({x:g}, {y:g})' for x, y in at[:3])} は流れを半分ずつに分ける。枝を作ったなら、元の列の側に priority を付け、枝には余りだけを流す")


def nudge_trapped(r, tasks):
    """置いた物で自分の出口をふさいでいたら、その場で知らせる（第 33 話は 2 回閉じ込められ、次の walk まで気づかなかった）"""
    if any(t.get("type") == "place" for t in tasks):
        if out := r.lua(Path(__file__).with_name("trapped.lua").read_text()).strip():
            print(out)


def nudge_stood(before, after):
    """手で作る・取り寄せるのを立って待つ絵が続いた（第 76・77 話）"""
    was = before.get("stood") or {}
    rows = {k: (v - was.get(k, 0)) / 60 for k, v in (after.get("stood") or {}).items()}
    names = {"craft": "手で作る", "request": "取り寄せ", "build_wait": "ロボットの工事", "wait": "wait"}
    total = sum(rows.values())
    if total > 10:
        print(f"立ったまま {total:.0f} 秒待った（" + "、".join(f"{names[k]} {v:.0f}" for k, v in rows.items() if v >= 1)
              + "）。次は、先に頼んでおいて（craft は wait:false、request は max_wait:1 と optional）、歩く・外す・見回るなどをしてから使う")


def nudge_short_action(text, ticks):
    """話が操作より長く、絵が止まる秒数を知らせる。say なしの do を続ければ、同じセリフの絵になる（第 28 話は止まる時間の 4 割がこれ）"""
    import pace
    head, tail, _ = pace.split(text)
    spare = pace.text_seconds(tail) - ticks / 60
    if spare > 2:
        print(f"長さ: 操作が先に終わり、話が約 {spare:.0f} 秒余って絵が止まる。次の say の前に、次の場所への walk や次の操作を say なしの do で続ければ、その絵が埋まる")


def nudge_bar(tasks):
    """箱の上限の付け忘れを知らせる。自動工場の出口の箱だと、材料を食い尽くす（第 27 話）。"""
    limited = {tuple(t["position"]) for t in tasks if t.get("type") == "set_bar" and isinstance(t.get("position"), list)}
    chests = [t["position"] for t in tasks if t.get("type") == "place" and str(t.get("name")).endswith("-chest") and t.get("name") != "requester-chest"
              and "bar" not in t and tuple(t["position"]) not in limited]
    if chests:
        print(f"注意: 上限のない箱 {len(chests)} 個（例 {chests[0]}）。組立機の出口に使うなら place に \"bar\": 枠の数 を付ける")


def disk_free_gb():
    import shutil
    return shutil.disk_usage(SHOT_ROOT if SHOT_ROOT.exists() else LOGS).free / 2**30


for _name in [n for n in globals() if n.startswith("nudge_")] + ["withdraw_say"]:
    globals()[_name] = noted(globals()[_name])


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("--help", "-h", "help") or (sys.argv[1] != "say" and "--help" in sys.argv):
        print(__doc__)
        sys.exit(0)
    if sys.argv[1] == "say" and sys.argv[2:] in (["--help"], ["-h"]):
        print(__doc__)
        sys.exit(0)
    sys.excepthook = bad_args
    if sys.argv[1] == "cut":
        # 動画で縮める区間を記録する（道具が固まって時間だけ進んだ間など）。書き出しの前はサーバーが止まっているので、つながずに書く
        a = int(sys.argv[2])
        if sys.argv[3] == "end":
            gone = [json.loads(x) for x in TIMELINE.read_text().splitlines()]
            gone = [ev["text"] for ev in gone if ev["event"] == "say" and ev["tick"] >= a]
            record("end", tick=a)
            print(f"{a} から後ろは動画に入れない" + (f"。この tick からのセリフ {len(gone)} 本も消える（最初は「{gone[0][:30]}」）。まとめのセリフまで消えるなら、この end の記録を消してやり直す" if gone else ""))
            sys.exit(0)
        b = int(sys.argv[3])
        kind = "hide" if "--hide" in sys.argv else "cut"
        record(kind, tick=b, **{"from": a, "to": b})
        print(f"{kind} {a}-{b}")
        sys.exit(0)
    aim_away(sys.argv)
    if sys.argv[1] == "wait":
        sys.argv[1:] = ["do", json.dumps([{"type": "wait", "ticks": round(float(sys.argv[2]) * 60)}])]
    if sys.argv[1] == "do":
        # 積む前に断った時も、結果と同じ FAIL で探せるようにする
        plain_exit = sys.exit
        sys.exit = lambda why=None: plain_exit(f"  FAIL do: {why}" if isinstance(why, str) else why)
    r = SurfaceRCON()
    r.lua("rcon.print(1)")  # 初回の実績無効化警告を吸収
    if ON and r.lua('rcon.print(game.surfaces[1] and 1 or 0)').strip() != "1":
        sys.exit(f"{ON} にはまだ行けない" if ON in PLANETS else f"{ON} という建ったプラットフォームはない（act.py platform で名前を見る）")
    if ON in PLANETS:
        SAME_PLANET = r.lua('local c=remote.call("claude","character") rcon.print(c and c.surface==game.surfaces[1] and 1 or 0)').strip() == "1"
    cmd = sys.argv[1]
    if cmd == "status":
        st = status(r)
        update_hud(r, st)
        show(st)
    elif cmd == "do":
        args = sys.argv[2:]
        drop, every, ghost = "--drop" in args, "--all" in args, "--ghost" in args
        args = [a for a in args if a not in ("--drop", "--all", "--ghost")]
        zoom = ZOOM
        if "--zoom" in args:
            i = args.index("--zoom")
            zoom = float(args[i + 1])
            del args[i:i + 2]
        point = None
        if "--point" in args:
            i = args.index("--point")
            point = [float(v) for v in args[i + 1].split(",")]
            del args[i:i + 2]
        say_text = None
        if args[0] == "--say":
            say_text, UNSAID = args[1], True
            tasks = json.loads(args[2])
        else:
            tasks = json.loads(args[0])
        tasks = spread(tasks)
        if ghost:
            tasks = [{**t, "type": "ghost"} if t.get("type") == "place" else t for t in (tasks if isinstance(tasks, list) else [tasks])]
        if ON:
            tasks = for_platform(tasks if isinstance(tasks, list) else [tasks])
        if ON in PLANETS:
            look_at_planet(r, tasks)
        if TOUR and (extra := {t.get("type") for t in (tasks if isinstance(tasks, list) else [tasks])} - TOUR_TASKS):
            sys.exit(f"ツアーでは工場を変えない。使えるのは {'・'.join(sorted(TOUR_TASKS))} だけ（{'・'.join(map(str, sorted(extra)))} がある）")
        refuse_unknown_types(tasks if isinstance(tasks, list) else [tasks])
        refuse_unknown_keys(tasks if isinstance(tasks, list) else [tasks])
        nudge_unused_keys(tasks if isinstance(tasks, list) else [tasks])
        nudge_speed_modules(tasks if isinstance(tasks, list) else [tasks])
        nudge_bar(named(tasks))
        nudge_side_loads(named(tasks))
        refuse_and_waits(named(tasks))
        if ON and say_text and (at := r.lua(ON_RAIL_LUA).strip()):
            sys.exit(f"つむぎが線路の上 {at} に立っている。よそを映している間に列車にひかれる。先に 3 マスほど離れる。積んでいない")
        belt_touch(r, named(tasks), refuse=True)
        pipe_touch(r, named(tasks))
        nudge_out_of_net(r, named(tasks))
        free = disk_free_gb()
        if free < DISK_STOP_GB:
            sys.exit(f"ディスクの空きが {free:.1f}GB しかない。スクショが書けず抜けるので積まなかった。司令塔に空けてもらう")
        if free < DISK_WARN_GB:
            print(f"注意: ディスクの空きが {free:.1f}GB。書き出しに約 2GB 要るので、司令塔に知らせる")
        # 新しい作業を積むと、割り込みで棚上げした作業は捨てられる。結果の FAIL interrupted を
        # 見落として捨てたことがあるので（第 18 話）、黙って捨てずに止める
        st = status(r)
        susp = st.get("suspended") or []
        tl = named(tasks)
        if susp and not drop and any(t.get("type") != "wait" for t in tl):
            sys.exit(f"割り込みで棚上げした作業が {len(susp)} 個ある（{', '.join(susp)}）。"
                     "続けるなら先に act.py resume。捨てて新しく積むなら do に --drop を付ける")
        dropped = r.lua(DROPPED_LUA).strip() if susp and drop else ""
        if left := left_failures(tl):
            print(f"結果の知らせ: 前の do の FAIL がそのまま（{len(left)} 個）: {' ｜ '.join(x[:150] for x in left[:4])}。"
                  "要らない物でなければ、この後でやり直す")
        shown = last_shot()
        if say_text is None and shown and (shown.get("on") or "") != ON:
            sys.exit(f"直前の場面は{shown.get('on') or '地上'}の絵。映す場所を移る最初の do は、--say を付けて話しながら始める"
                     "（無言で移ると、その操作は動画に映らない）。積んでいない")
        if say_text is not None:
            # 話してから動く。呼び出しが 1 回で済むので、別々に打つよりトークンが減る
            text = say_text
            if point:
                seen, seen_zoom = view(st, zoom)
                refuse_hidden(point, seen, text, seen_zoom, tl)
            refuse_far_this(st["position"], text, tl)
            update_hud(r, st)
            shot = say_frame(r, st, zoom)
            record("say", tick=st["tick"], text=text, **shot)
            nudge_goal()
            nudge_yomi(text)
            nudge_length(text)
            if not ON and not point:
                nudge_pointing(text)
        if dropped:
            print(f"--drop で捨てた、棚上げの作業: {dropped}。要る物は積み直す")
        t0, began = st["tick"], st
        st = do(r, tasks, zoom=zoom)
        show(st, every, brief=not every)
        nudge_stood(began, st)
        nudge_broken(r)
        nudge_still_broken(r)
        nudge_unmended(r)
        nudge_new_nests(r)
        nudge_after_place(r, tl)
        nudge_power_cuts(r)
        nudge_rail_ends(r, tl)
        nudge_marks_built(r, tl)
        nudge_idle_built(r, tl)
        nudge_outside(r, tl)
        nudge_belt_speed(r, tl)
        noted(show_beacons)(r, tl, planned=False)
        nudge_trapped(r, tl)
        nudge_split(tl)
        nudge_coal(r, tl)
        nudge_power(r)
        if not ON or ON in PLANETS:
            nudge_left_ghosts(r)
            nudge_portable(r)
            nudge_requests(r)
            nudge_no_fuel(r)
            nudge_dead_ends(r)
            rail_faults(r)
            if at := r.lua(ON_RAIL_LUA).strip():
                print(f"つむぎが線路の上 {at} に立っている。列車が来るとひかれるので、すぐ離れる")
            nudge_train_fuel(r)
            nudge_train_block(r)
            nudge_no_power(r)
            nudge_alerts(r)
            nudge_clean_nests(r)
            nudge_refineries(r)
            nudge_carried(r)
            nudge_research(r)
            nudge_labs(r)
        if ON and ON not in PLANETS:
            print(platform_state(r, ON))
        elif any(t.get("type") in ("ghost", "build_wait") for t in tl) and (stuck := robots_stuck(r)):
            print(f"結果の知らせ: {stuck}")
        if say_text is not None:
            first = (st.get("finished") or [{}])[0]
            if first.get("ok") is False and first.get("type") != "interrupted" and st["tick"] - t0 < 60:
                withdraw_say(say_text)
            elif any(f.get("type") == "interrupted" for f in st.get("finished") or []):
                print("結果の知らせ: セリフは録れた。残りの操作は resume で続ける（同じセリフを言い直さない）")
            else:
                nudge_short_action(say_text, st["tick"] - t0)
    elif cmd == "spot" and ON and ON not in PLANETS:
        # --on では、その設備の印を置ける中心を向きごとに出す。回収機や推進機は、縁に外を向けてしか置けない
        print(r.lua(
            f'local n={lua_str(sys.argv[2])} local s=game.surfaces[1] if not prototypes.entity[n] then rcon.print(n.." という建物はない") return end '
            'local x1,y1,x2,y2=1e9,1e9,-1e9,-1e9 for _,q in pairs(s.find_tiles_filtered{name="space-platform-foundation"}) do local p=q.position '
            'x1=math.min(x1,p.x) x2=math.max(x2,p.x) y1=math.min(y1,p.y) y2=math.max(y2,p.y) end '
            'local b=prototypes.entity[n].collision_box local function half(w) return math.ceil(w)%2==1 and 0.5 or 0 end '
            'local fx,fy=half(b.right_bottom.x-b.left_top.x),half(b.right_bottom.y-b.left_top.y) local o={} '
            'if n=="asteroid-collector" then o[1]="置ける中心。口の側の 1 列だけを足場の外（宇宙）へ出し、残りの 2 列は足場に載せる" elseif n=="thruster" then o[1]="置ける中心。後ろ（南）に何もない縁に置く" end '
            'for _,k in ipairs{"north","east","south","west"} do local d=defines.direction[k] local wide=d%8==4 local ax,ay=wide and fy or fx,wide and fx or fy local hit={} '
            'for y=y1-3,y2+4 do for x=x1-3,x2+4 do if s.can_place_entity{name=n,position={x+ax,y+ay},direction=d,force="player",build_check_type=defines.build_check_type.manual_ghost} then '
            'hit[#hit+1]=string.format("(%g,%g)",x+ax,y+ay) end end end '
            'o[#o+1]=k..": "..(#hit>0 and table.concat(hit," ",1,math.min(12,#hit))..(#hit>12 and " ほか "..(#hit-12) or "") or "置ける所がない") end '
            'rcon.print(table.concat(o,"\n"))'))
    elif cmd == "power":
        print(r.lua(POWER_LUA.replace("ALWAYS", "true").replace("game.surfaces.nauvis", "game.surfaces[1]")).strip() or "蒸気や燃料の発電機はない")
        if out := r.lua(SOLAR_LUA).strip():
            print(out)
    elif cmd == "alerts":
        print(alerts(r, True) or "画面に警告は出ていない")
        if out := unmended(r, True):
            print(f"壊れたまま直せず、流れが切れている: {out}")
        if out := dead_ends(r, True):
            print(f"機械の出口が要求チェストで、ほかへ出ていけずに満杯: {out}")
        if out := empty_ports(r):
            print(out)
        rail_faults(r, True)
        import factory_map
        if narrow := factory_map.belt_speed(r)[1]:
            print("速い線の途中に、遅いベルトや分配器が残って細っている: "
                  + "、".join(f"{w['at']} の {w['name']}（1 分に {w['carry']}、来る量は {w['come']}）" for w in narrow[:8]))
        if out := r.lua(LEFT_GHOSTS_LUA).strip():
            print(f"ロボットの届く範囲の外: {out}")
        for name in ("idle.lua", "ruins.lua", "lanes.lua"):
            if out := r.lua(Path(__file__).with_name(name).read_text()).strip():
                print(out)
        if out := refineries(r, True):
            print(out)
        import factory_map
        if out := r.lua(factory_map.walls_lua()).strip():
            print(out)
        if out := clean_nests(r, True):
            print(out)
    elif cmd == "platform":
        print(platform_state(r, sys.argv[2] if len(sys.argv) > 2 else ""))
    elif cmd == "resume":
        # 敵の割り込みで棚上げした作業を積み直し、終わるまで待つ
        extra = sys.argv[2:]
        if extra and (extra[0] != "--say" or len(extra) != 2):
            sys.exit("使い方: act.py resume [--say 'セリフ']")
        # 止めておかないと、セリフを録る間に、前に映していた星のコマが撮れて混じる
        n = int(r.lua('rcon.print(remote.call("claude","resume")) game.tick_paused = true').strip() or 0)
        if n == 0:
            print("棚上げした作業はない" + ("。セリフも記録していない" if extra else ""))
        else:
            if extra:
                st = status(r)
                update_hud(r, st)
                shot = say_frame(r, st, ZOOM)
                record("say", tick=st["tick"], text=extra[1], **shot)
                nudge_yomi(extra[1])
                nudge_length(extra[1])
            show(do(r, []), brief=True)
            nudge_broken(r)
            nudge_still_broken(r)
    elif cmd == "spot" and sys.argv[2] == "turret":
        # spot turret <x> <y> [n] [safe|attack]: タレットの置き場所を (x, y) から近い順に探す（20 マス以内）。
        # safe はどのワームからも 26 マス以上（ワームに撃たれない）、attack は最寄りのワームから 18 マス以内（タレットが届く）
        x, y = float(sys.argv[3]), float(sys.argv[4])
        n = int(sys.argv[5]) if len(sys.argv) > 5 else 6
        mode = sys.argv[6] if len(sys.argv) > 6 else "safe"
        if mode not in ("safe", "attack"):
            sys.exit("spot turret の最後は safe か attack")
        print(r.lua(
            f'local s=game.surfaces[1] local cx,cy={x},{y} local attack={"true" if mode == "attack" else "false"} '
            'local worms=s.find_entities_filtered{position={cx,cy},radius=60,type="turret",force="enemy"} '
            'local c={} for px=math.floor(cx)-20,math.floor(cx)+20 do for py=math.floor(cy)-20,math.floor(cy)+20 do '
            'if s.can_place_entity{name="gun-turret",position={px,py},force="player",build_check_type=defines.build_check_type.manual} then '
            'local near=1e9 for _,w in pairs(worms) do local d=math.sqrt((w.position.x-px)^2+(w.position.y-py)^2) if d<near then near=d end end '
            'local ok=(attack and near<=18) or ((not attack) and near>=26) '
            'if ok then c[#c+1]={(px-cx)^2+(py-cy)^2,px,py,near} end end end end '
            'table.sort(c,function(a,b) return a[1]<b[1] end) '
            'local o={#worms.." worms within 60"} local used={} '
            f'for _,v in ipairs(c) do if #o>{n} then break end local clash=false '
            'for _,u in pairs(used) do if math.abs(u[1]-v[2])<2 and math.abs(u[2]-v[3])<2 then clash=true end end '
            'if not clash then used[#used+1]={v[2],v[3]} '
            'o[#o+1]=string.format("%d,%d (worm %s)",v[2],v[3],v[4]<1e9 and string.format("%.0f",v[4]) or "-") end end '
            'rcon.print(table.concat(o,"\\n"))'))
    elif cmd == "area":
        # area <x1,y1> <x2,y2> [種類 ...] [--enemy] [--hurt]: 範囲の建物を、状態・レシピ・中身つきで一覧にする。--hurt は傷んだ物だけ
        (x1, y1), (x2, y2) = ([float(v) for v in a.split(",")] for a in sys.argv[2:4])
        rest = sys.argv[4:]
        force = "enemy" if "--enemy" in rest else "player"
        most = 80
        if "--max" in rest:
            i = rest.index("--max")
            most = int(rest[i + 1])
            del rest[i:i + 2]
        groups = {"belt": ["transport-belt", "underground-belt", "splitter"], "turret": ["ammo-turret", "electric-turret", "fluid-turret"], "pole": ["electric-pole"]}
        kinds = [k for t in rest if not t.startswith("--") for k in (groups.get(t, [t]) if force == "player" else [t])]
        box = f'{{{{{min(x1, x2)},{min(y1, y2)}}},{{{max(x1, x2)},{max(y1, y2)}}}}}'
        print(r.lua(
            DESCRIBE_LUA +
            # 種類は型名（ammo-turret）でも建物の名前（gun-turret）でもよい。inserter のように両方にある名前は型として扱い、高速・長い手も出す
            f'local kinds=helpers.json_to_table({lua_str(json.dumps(kinds))}) local names, types = {{}}, {{}} '
            'for _,k in ipairs(kinds) do if #prototypes.get_entity_filtered{{filter="type",type=k}}>0 then types[#types+1]=k elseif prototypes.entity[k] then names[#names+1]=k else types[#types+1]=k end end '
            # 死体・木・岩・崖・落ちている物は player の物ではないので、力で絞らない
            f'local function ff(t) for _,k in ipairs(t) do if k=="character-corpse" or k=="tree" or k=="simple-entity" or k=="cliff" or k=="item-entity" then return nil end end return "{force}" end '
            f'local es if #kinds==0 then es=s.find_entities_filtered{{area={box},force="{force}"}} else es={{}} '
            f'if #names>0 then for _,e in pairs(s.find_entities_filtered{{area={box},name=names,force=ff(names)}}) do es[#es+1]=e end end '
            f'if #types>0 then for _,e in pairs(s.find_entities_filtered{{area={box},type=types,force=ff(types)}}) do es[#es+1]=e end end end '
            + ('local hurt={} for _,e in pairs(es) do if e.health and e.max_health and e.health<e.max_health then hurt[#hurt+1]=e end end es=hurt ' if "--hurt" in rest else "") +
            'local cnt,sum={},{} for _,e in pairs(es) do cnt[e.name]=(cnt[e.name] or 0)+1 end for k,v in pairs(cnt) do sum[#sum+1]=k.." "..v end table.sort(sum) '
            f'local o={{#es.." entities"..(#es>1 and "（"..table.concat(sum,"、").."）" or "")}} for i,e in ipairs(es) do if i>{most} then o[#o+1]="...（残り "..(#es-{most}).." 件。--max 数 で増やす）" break end '
            'o[#o+1]=describe(e) end rcon.print(table.concat(o,"\\n"))'))
    elif cmd == "belt_path":
        import belt_path
        args, opts = [], {}
        rest = sys.argv[2:]
        while rest:
            a = rest.pop(0)
            if a.startswith("--"):
                opts[a[2:]] = rest.pop(0)
            else:
                args.append([float(v) for v in a.split(",")])
        try:
            path, tasks, note = belt_path.run(r, args[0], args[1], opts.get("from-dir"), opts.get("to-dir"),
                                        opts.get("name", "transport-belt"), int(opts.get("margin", 20)))
        except belt_path.NoPath as e:
            sys.exit(f"引けない: {e}")
        dives = sum(k == "input" for k, *_ in path)
        print(f"道筋: ベルト {len(path) - 2 * dives}、地下 {dives} 組" + (f"。{note}" if note else ""))
        last = None
        for i, (kind, x, y, d) in enumerate(path):
            if kind != "belt" or d != last or i == len(path) - 1:
                print(f"  {i:4d}: {({'belt': 'ベルト', 'input': '地下の入口', 'output': '地下の出口'})[kind]} {d} ({x + 0.5:g}, {y + 0.5:g})")
            last = d
        text = json.dumps(tasks)
        if "out" in opts:
            Path(opts["out"]).write_text(text)
            print(f"task を {opts['out']} に書いた: act.py check \"$(cat {opts['out']})\" で確かめてから do に渡す")
        else:
            print(text)
    elif cmd == "rail_path":
        # rail_path <始点 x,y> <終点 x,y> [--from-dir 向き] [--to-dir 向き] [--landfill] [--out ファイル]
        # 線路の道筋（直線・斜め・曲がり）を、建物と崖を避けて探す。--from-dir を省くと、始点のそばの線路の空いた端から延ばす。
        # 木と岩は切って通す。--landfill で水は埋め立てて通す。出力の task を act.py do にそのまま渡せる
        args = sys.argv[2:]
        def opt(name, default=None):
            return args[args.index(name) + 1] if name in args else default
        valued = {"--from-dir", "--to-dir", "--out", "--margin", "--max-nodes", "--weight"}
        pos_args = [a for i, a in enumerate(args) if not a.startswith("--") and (i == 0 or args[i - 1] not in valued)]
        (fx, fy), (tx, ty) = ([float(v) for v in a.split(",")] for a in pos_args[:2])
        DIRS = {"north": 0, "northeast": 2, "east": 4, "southeast": 6, "south": 8, "southwest": 10, "west": 12, "northwest": 14}
        fd, td = opt("--from-dir"), opt("--to-dir")
        params = {"from": [fx, fy], "to": [tx, ty], "from_rail": fd is None, "from_dir": DIRS.get(fd, 0),
                  "landfill": "--landfill" in args, "margin": int(opt("--margin", 60)), "max_nodes": int(opt("--max-nodes", 60000)),
                  "tree_cost": 0.5, "water_cost": 2, "weight": float(opt("--weight", 1))}
        if td:
            params["to_dir"] = DIRS[td]
        code = (Path(__file__).parent / "rail_path.lua").read_text().replace("ARGS", lua_str(json.dumps(params)), 1)
        res = json.loads(r.lua(code))
        if res.get("error") and "--weight" not in args and res.get("nodes", 0) >= params["max_nodes"]:
            print("まっすぐな道を探しきれないので、粗く探し直した（遠回りが混ざることがある）")
            params.update(weight=1.5, max_nodes=300000)
            code = (Path(__file__).parent / "rail_path.lua").read_text().replace("ARGS", lua_str(json.dumps(params)), 1)
            res = json.loads(r.lua(code))
        if res.get("error"):
            cl = res.get("closest")
            sys.exit(f"道筋が見つからない: {res['error']}（調べた点 {res.get('nodes', 0)}"
                     + (f"、一番近づいたのは ({cl['x']:g}, {cl['y']:g})" if cl else "") + "。--margin を広げるか、--landfill を付けるか、始点・終点を見直す）")
        pieces = res["pieces"]
        ITEMS = {"straight-rail": 1, "half-diagonal-rail": 2, "curved-rail-a": 3, "curved-rail-b": 3}
        rails = sum(ITEMS[p["name"]] for p in pieces)
        curves = sum(p["name"].startswith("curved") for p in pieces)
        tasks = []
        for p in pieces:
            for t in p.get("mine") or []:
                # mine は歩かないので、木ごとにそばへ寄る
                tasks.append({"type": "walk", "position": t["position"], "radius": 2})
                tasks.append({"type": "mine", "position": t["position"], "name": t["name"]})
            if p.get("fill"):
                tasks.append({"type": "tile", "item": "landfill", "positions": p["fill"]})
            tasks.append({"type": "place", "name": p["name"], "position": p["position"], "direction": p["direction"]})
        st = res["start"]
        print(f"道筋: {len(pieces)} 本（曲がり {curves}）、レール {rails} 本、切る木・岩 {res['ntrees']}、埋める水 {res['nwater']} 升"
              f"（始点の端 ({st['x']:g}, {st['y']:g}) 向き {st['d']}、調べた点 {res['nodes']}）")
        last = None
        for i, p in enumerate(pieces):
            kind = (p["name"], p["direction"])
            if kind != last or i == len(pieces) - 1:
                print(f"  {i:4d}: {p['name']} {p['direction']} ({p['position'][0]:g}, {p['position'][1]:g})")
                last = kind
        out = opt("--out")
        if out:
            Path(out).write_text(json.dumps(tasks, ensure_ascii=False))
            print(f"task {len(tasks)} 個を {out} に書いた（act.py do \"$(cat {out})\" で敷ける。長ければ分けて渡す）")
        if rails > 0:
            print(f"レールは {rails} 本要る。手持ちと箱を先に見る")
    elif cmd == "trains":
        # trains: 列車ごとに、状態・時刻表・駅で待っている列車の出発までの見積もり・車両の燃料と積み荷、駅までの距離、片道にかかった時間を出す
        print(r.lua((Path(__file__).with_name("trains.lua")).read_text()))
        if out := train_block(r, False):
            print(out)
    elif cmd == "guard":
        # guard on|off: 敵が来た時の割り込みを入れる・切る（巣を攻める間は off にし、終わったら on に戻す）
        on = {"on": "true", "off": "false"}.get(sys.argv[2] if len(sys.argv) > 2 else "")
        if not on:
            sys.exit("guard on か guard off")
        r.lua(f'remote.call("claude","set","guard",{on})')
        print("割り込み: " + ("入れた" if on == "true" else "切った（巣攻めが終わったら guard on に戻す）"))
        if out := held_hurt(status(r)):
            print("【" + out + "】")
    elif cmd == "spot":
        # spot <resource> <x> <y> [n] [furnace|chest|none]: 東向き採掘機の置き場所（出口側も空き）を近い順に探す
        res, x, y = sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
        n = int(sys.argv[5]) if len(sys.argv) > 5 else 3
        out = sys.argv[6] if len(sys.argv) > 6 else "furnace"
        out_check = {"furnace": 's.can_place_entity{name="stone-furnace",position={px+2,py},force="player"}',
                     "chest": 's.can_place_entity{name="wooden-chest",position={px+1.5,py-0.5},force="player"}',
                     "none": "true"}[out]
        print(r.lua(
            f'local s=game.surfaces[1] local res="{res}" local cx,cy={x},{y} local c={{}} '
            'for px=math.floor(cx)-15,math.floor(cx)+15 do for py=math.floor(cy)-15,math.floor(cy)+15 do '
            'if s.count_entities_filtered{area={{px-1,py-1},{px+1,py+1}},name=res}==4 '
            'and s.can_place_entity{name="burner-mining-drill",position={px,py},direction=defines.direction.east,force="player"} '
            f'and {out_check} then c[#c+1]={{(px-cx)^2+(py-cy)^2,px,py}} end end end '
            'table.sort(c,function(a,b) return a[1]<b[1] end) '
            f'local o={{}} for i=1,math.min({n},#c) do o[#o+1]=c[i][2]..","..c[i][3] end rcon.print(table.concat(o," "))'))
    elif cmd == "camera":
        # 参加したカメラ役を観戦モードにして、ボットのキャラクターに追従させる
        out = r.lua(
            'local p=game.players[1] if not (p and p.connected) then rcon.print("camera not connected") return end '
            'if p.controller_type==defines.controllers.cutscene then p.exit_cutscene() end '
            'local ch=p.character p.set_controller{type=defines.controllers.spectator} '
            'if ch and ch.valid then ch.destroy() end '
            'local c=remote.call("claude","character") p.teleport(c.position) p.centered_on=c '
            # 録画のスクショと同じく、ウィンドウもアルトモードで見せる
            'p.game_view_settings.show_entity_info=true '
            # 前の話の締めの guard off がセーブに残り、襲撃の割り込みがないまま 1 話遊んでいた（第 77 話）
            'remote.call("claude","set","guard",true) '
            'rcon.print("camera ready")').strip()
        print(out)
        if out != "camera ready":
            sys.exit(1)
    elif cmd == "say":
        if sys.argv[2] == "--replay":
            if len(sys.argv) != 5 or not sys.argv[3].isdigit():
                sys.exit("使い方: act.py say --replay <tick> '<text>'。記録していない。この話の場面:\n" + "\n".join(past_scenes()))
            start, text = int(sys.argv[3]), sys.argv[4]
            if not replay_frames(start):
                sys.exit(f"tick {start} からのコマがない。記録していない。この話の場面:\n" + "\n".join(past_scenes()))
            st = status(r)
            record("say", tick=st["tick"], text=text, replay=start)
            nudge_goal()
            nudge_yomi(text)
            sys.exit(0)
        if sys.argv[2].startswith("--") and sys.argv[2] != "--at":
            sys.exit(f"{sys.argv[2]} は --at x,y の後に書く。このままだとセリフとして録れる。記録していない")
        st = status(r)
        update_hud(r, st)
        if sys.argv[2] == "--at":
            # キャラのいない場所の話をする時は、その場所を撮ってセリフの間の絵にする。
            # 遠くが見えるのはレーダーなどで今見えている所だけ、というゲームの中の理屈に合わせる。
            # 締めのまとめで振り返る時は --recap を付ければ、見えていない場所でも撮れる。
            # 攻撃されている建物のまわりは、普通のプレイでも警告から見に行けるので撮ってよい。
            args = sys.argv[3:]
            x, y = (float(v) for v in args.pop(0).split(","))
            zoom, recap, here = ZOOM, False, False
            while args[0].startswith("--"):
                flag = args.pop(0)
                if flag == "--zoom":
                    zoom = float(args.pop(0))
                elif flag == "--recap":
                    recap = True
                elif flag == "--here":
                    here = True
                else:
                    sys.exit(f"知らない指定: {flag}")
            text = args[0]
            if not ON and not here:
                # --on を忘れると、つむぎのいる星の同じ座標が映る（第 52 話）
                now = r.lua("rcon.print(game.surfaces[1].name)").strip()
                if other := [k for k, v in PLANETS.items() if k in text and v != now]:
                    sys.exit(f"{other[0]}の話なのに、--on がないので {now} の ({x:g}, {y:g}) が映る。{other[0]}を映すなら act.py --on {other[0]} say …、"
                             "今いる星を映すなら --here を付ける。記録していない")
            visible = r.lua(f'rcon.print(game.forces.player.is_chunk_visible(game.surfaces[1], {{{x // 32:.0f},{y // 32:.0f}}}))').strip()
            ua = (st.get("under_attack") or {}).get("position")
            attacked = ua and abs(ua["x"] - x) <= 40 and abs(ua["y"] - y) <= 40
            if visible != "true" and not recap and not attacked:
                sys.exit(f"({x},{y}) は今見えていない（レーダーの届く範囲の外）。歩いて行ってから話す（締めのまとめなら --recap）。")
            if recap and int(r.lua(f'rcon.print(game.surfaces[1].count_entities_filtered{{force="player",area={{{{{x - 30},{y - 17}}},{{{x + 30},{y + 17}}}}}}})')) < EMPTY_VIEW:
                sys.exit(f"({x:g}, {y:g}) には、もう何もない。空き地が映るので記録していない。終わった戦いなどは act.py say --replay <tick> で、その時の場面を流しながら話す。この話の場面:\n" + "\n".join(past_scenes()))
            frame = at_frame(st["tick"], "jpg" if ON else "png")
            if TOUR:
                update_hud(r, st, look=[x, y])
            shoot_at(r, {"x": x, "y": y}, frame, zoom)
            record("say", tick=st["tick"], text=text, frame=frame, look=[x, y], **({"on": ON, "live": True} if ON else {}))
        else:
            if ON in PLANETS:
                look_at_planet(r, [])
            shot = say_frame(r, st, ZOOM)
            record("say", tick=st["tick"], text=sys.argv[2], **shot)
        nudge_goal()
        nudge_yomi(text if sys.argv[2] == "--at" else sys.argv[2])
        nudge_length(text if sys.argv[2] == "--at" else sys.argv[2])
    elif cmd == "goal":
        st = status(r)
        record("goal", tick=st["tick"], goal=sys.argv[2])
        # 次の say・do を待たずに、窓の目標をすぐ替える
        update_hud(r, st)
        # 目標の頭に戻れるよう、目標ごとに上書きでセーブしておく（死に方がどうにもならない時の保険）
        if not TOUR:
            r.cmd(f"/server-save {EPISODE or 'trial'}-goal")
    elif cmd == "research":
        # 研究所は一度に 1 つしか研究しないが、予約の列に積んでおけば終わり次第次へ進む
        first = "--first" in sys.argv
        names = [a for a in sys.argv[2:] if not a.startswith("--")]
        for name in names:
            # 積めない理由を分けて出す。研究所で進まない研究（trigger）を「積んだ」と話してしまったことがある（第 18 話）
            print(r.lua(f'local f=game.forces.player local n={lua_str(name)} local t=f.technologies[n] '
                        'if not t then rcon.print("積めない: "..n.."（その名前の研究はない）") return end '
                        'if t.researched then rcon.print("積めない: "..n.."（研究済み）") return end '
                        'local tr=t.prototype.research_trigger '
                        'if tr then local what=tr.item or tr.entity or tr.fluid or (tr.entities and table.concat(tr.entities,"・")) or "" if type(what)=="table" then what=what.name or "" end '
                        'rcon.print("積めない: "..n.."（研究所では進まない研究。条件 "..tr.type..(what~="" and " "..what or "")..(tr.count and " x"..tr.count or "").." を満たすと解ける）") return end '
                        'for _,x in ipairs(f.research_queue) do if x.name==n then rcon.print("もう列にある: "..n) return end end '
                        'local miss={} for pn,p in pairs(t.prerequisites) do if not p.researched then miss[#miss+1]=pn end end '
                        'local ok=f.add_research(n) '
                        'if ok then rcon.print("予約した: "..n..(#miss>0 and "（前提の "..table.concat(miss,"、").." も列に入った）" or "")) return end '
                        'if #miss>0 then rcon.print("積めない: "..n.."（前提が済んでいない: "..table.concat(miss,"、").."）") return end '
                        'rcon.print("積めない: "..n.."（列が一杯か、ほかの理由）")'))
            print(r.lua(f'local f=game.forces.player local n={lua_str(name)} local t=f.technologies[n] if not t then return end '
                        'local made={} for _,sf in pairs(game.surfaces) do for _,e in pairs(sf.find_entities_filtered{force=f,type="assembling-machine"}) do '
                        'local rc=e.get_recipe() if rc then made[rc.name]=true end end end local miss={} '
                        'for _,i in pairs(t.research_unit_ingredients) do if not made[i.name] then miss[#miss+1]=i.name end end '
                        f'if #miss>0 then rcon.print("  注意: {name} に要る "..table.concat(miss,"、").." を作る組立機がない（研究所が止まる）") end'))
        if "--available" in sys.argv:
            print(r.lua(Path(__file__).with_name("research.lua").read_text().replace("ALL", "true", 1)).strip())
        if first and names:
            # --first: 名前を挙げた研究を、挙げた順で列の頭へ動かす（前提が済んでいない物は前提の後になる）
            print(r.lua('local f=game.forces.player local want=helpers.json_to_table(' + lua_str(json.dumps(names)) + ') '
                        'local front, rest, seen = {}, {}, {} for _,n in ipairs(want) do if f.technologies[n] then front[#front+1]=n seen[n]=true end end '
                        'for _,x in ipairs(f.research_queue) do if not seen[x.name] then rest[#rest+1]=x.name end end '
                        'for _,n in ipairs(rest) do front[#front+1]=n end f.research_queue=front rcon.print("列の頭へ動かした")'))
        print(r.lua('local f=game.forces.player local t={} for i,x in ipairs(f.research_queue) do '
                    't[#t+1]=i..". "..x.name..(i==1 and string.format(" (%d%%)", math.floor(f.research_progress*100)) or "") end '
                    'rcon.print(#t>0 and "研究の列: "..table.concat(t," / ") or "研究の列は空（研究所が止まっている）")'))
        if "--available" not in sys.argv and (out := r.lua(Path(__file__).with_name("research.lua").read_text().replace("ALL", "false", 1)).strip()):
            print(out)
        if out := packs(r):
            print("パック（1 分に作る / 全部の研究所を動かすのに要る）:\n" + out)
    elif cmd == "grid":
        # grid X1,Y1 X2,Y2: その範囲の資源・建物・ベルト・水を 1 マス 1 文字で描く
        (x1, y1), (x2, y2) = ([int(float(v)) for v in a.split(",")] for a in sys.argv[2:4])
        print(r.lua(
            f'local s=game.surfaces[1] local R={{["iron-ore"]="i",["copper-ore"]="c",coal="k",stone="s",["crude-oil"]="o",["uranium-ore"]="u"}} '
            'local G={wall="W",gate="G",["ammo-turret"]="T",["electric-turret"]="T",["fluid-turret"]="T",roboport="R",["logistic-container"]="Q",pipe="p",["pipe-to-ground"]="p",'
            '["straight-rail"]="H",["half-diagonal-rail"]="H",["curved-rail-a"]="H",["curved-rail-b"]="H"} '
            'local skip={character=true,["construction-robot"]=true,["logistic-robot"]=true,["character-corpse"]=true} '
            # 飛んでいる酸や弾も敵の物なので、虫と巣とワームだけを E にする
            'local foe={unit=true,turret=true,["unit-spawner"]=true,["spider-unit"]=true,segment=true,["segmented-unit"]=true} '
            'local worm={segment=true,["segmented-unit"]=true} local see=game.forces.player '
            f'local rows={{}} for y={y1},{y2} do local line=string.format("%5d ",y) for x={x1},{x2} do local ch="." '
            'local area={{x+0.1,y+0.1},{x+0.9,y+0.9}} '
            'local t=s.get_tile(x,y) if t.name=="empty-space" then ch="_" elseif t.name:find("lava") then ch="!" elseif t.collides_with("water_tile") then ch="~" end '
            'for _,e in pairs(s.find_entities_filtered{area=area,type="resource"}) do ch=R[e.name] or "r" end '
            'for _,e in pairs(s.find_entities_filtered{area=area}) do if e.type~="resource" and not skip[e.type] and (e.force.name~="enemy" or foe[e.type]) and (not worm[e.type] or see.is_chunk_visible(s,{math.floor(x/32),math.floor(y/32)})) then '
            'if e.force.name=="player" then if e.type=="transport-belt" or e.type=="underground-belt" or e.type=="splitter" then ch=({[0]="↑",[4]="→",[8]="↓",[12]="←"})[e.direction] or "=" '
            'elseif e.type=="electric-pole" then ch="+" else ch=G[e.type] or "#" end '
            'elseif e.type=="cliff" then ch="^" '
            'elseif e.type=="tree" or e.type=="simple-entity" then if ch=="." then ch="t" end '
            'elseif e.force.name=="enemy" then ch="E" end end end '
            'line=line..ch end rows[#rows+1]=line end '
            f'rcon.print("      x={x1}..{x2}  i鉄 c銅 k石炭 s石 o油 rほかの資源 ~水 !溶岩 #建物 ↑→↓←ベルト +電柱 W壁 G門 Tタレット Rロボットポート Q物流チェスト pパイプ H線路 t木・岩 ^崖 E敵 .空き _宇宙") '
            'rcon.print(table.concat(rows,"\\n"))'))
    elif cmd == "belt_down" and "--as" in sys.argv:
        # belt_down X,Y --as fast [--to X,Y] --out <ファイル>: 本線を速いベルトに替える place の束を書き出す
        opt = dict(zip(sys.argv[3::2], sys.argv[4::2]))
        if set(opt) - {"--as", "--to", "--out"} or "--out" not in opt:
            sys.exit("belt_down X,Y --as fast [--to X,Y] --out <ファイル>")
        x, y = map(float, sys.argv[2].split(","))
        tx, ty = map(float, opt["--to"].split(",")) if "--to" in opt else (None, None)
        res = json.loads(r.lua(Path(__file__).with_name("belt_upgrade.lua").read_text()
                               .replace("ARGS", lua_str(json.dumps({"x": x, "y": y, "tx": tx, "ty": ty, "tier": opt["--as"]})), 1)))
        if "error" in res:
            sys.exit(res["error"])
        Path(opt["--out"]).write_text(json.dumps(res["tasks"]))
        need = collections.Counter(t["item"] for t in res["tasks"])
        print(f"{opt['--out']} に {len(res['tasks'])} 個。要る物: " + "、".join(f"{k} {n}" for k, n in need.items()) + f"。止めた所: {res['stop']}")
    elif cmd in ("turrets", "belt_down"):
        at = [float(v) for v in sys.argv[2].split(",")] if cmd == "belt_down" else [0, 0]
        code = Path(__file__).with_name(cmd + ".lua").read_text()
        print(r.lua(Path(__file__).with_name("guarded.lua").read_text() + code.replace("ARGS", lua_str(json.dumps({"x": at[0], "y": at[1]})), 1)).strip())
        if cmd == "turrets" and (out := r.lua(Path(__file__).with_name("one_pole.lua").read_text()).strip()):
            print(out)
    elif cmd == "trace":
        # trace <x>,<y> [深さ]: その建物か車線の上流（どこから何が来るか）と下流（どこへ行くか）をたどる
        import factory_map
        x, y = (float(v) for v in sys.argv[2].split(","))
        depth = int(sys.argv[3]) if len(sys.argv) > 3 else 3
        print(factory_map.trace(factory_map.fetch(r), x, y, depth))
    elif cmd == "bottleneck":
        import bottleneck
        args, want = sys.argv[2:], None
        if "--want" in args:
            i = args.index("--want")
            want = float(args[i + 1])
            del args[i:i + 2]
        print(bottleneck.report(r, args[0] if args else None, want))
    elif cmd == "map":
        import factory_map
        text = factory_map.render(factory_map.fetch(r))
        if stuck := robots_stuck(r):
            head, sep, rest = text.partition("\n## ")
            text = head.rstrip("\n") + f"\n- {stuck}\n" + sep + rest
        args = sys.argv[2:]
        full = "--full" in args
        sections = [args[i + 1] for i, a in enumerate(args) if a == "--section"]
        files = [a for i, a in enumerate(args) if not a.startswith("--") and (i == 0 or args[i - 1] != "--section")]
        for f in files:
            Path(f).write_text(text)
        if full:
            print(text, end="")
        else:
            # 全部は長く、毎回読むとトークンを食う。既定は頭（研究など）・困りごと・敵だけ
            parts = text.split("\n## ")
            keep = [parts[0]] + [p for p in parts[1:] if (sections and any(p.startswith(n) for n in sections))
                                 or (not sections and p.startswith(("止まっている", "敵")))]
            print("\n## ".join(keep).rstrip())
            names = [p.split("\n", 1)[0].split("（")[0] for p in parts[1:]]
            print(f"\n（ほかの節: {'・'.join(names)}。--section 名前 で見る。--full で全部）")
    elif cmd == "rocks":
        # rocks <品名> [数] [--inside]: その品の出る岩を、いる所から順に割って回る do を作る
        if len(sys.argv) < 3:
            sys.exit("使い方: act.py rocks <品名> [岩の数] [--inside]")
        inside = "--inside" in sys.argv
        args = [a for a in sys.argv[2:] if a != "--inside"]
        print(r.lua(Path(__file__).with_name("rocks.lua").read_text().replace("WANT", lua_str(args[0]), 1).replace("COUNT", str(int(args[1]) if len(args) > 1 else 10), 1).replace("INSIDE", str(inside).lower(), 1)).strip())
    elif cmd == "demolisher":
        print(r.lua(Path(__file__).with_name("demolisher.lua").read_text()).strip())
    elif cmd == "find":
        # 地図に表示済みの所（レーダーで見えた所を含む）から、その資源の場所をチャンクごとに、近い順に出す
        name = sys.argv[2]
        out = r.lua(f'local s=game.surfaces[1] local f=game.forces.player local c=remote.call("claude","character") local me=c.surface==s and c.position or f.get_spawn_position(s) '
                    f'local g={{}} for _,e in pairs(s.find_entities_filtered{{name={lua_str(name)}}}) do '
                    'local cx,cy=math.floor(e.position.x/32),math.floor(e.position.y/32) '
                    'if f.is_chunk_charted(s,{cx,cy}) then local k=cx..","..cy local v=g[k] or {n=0,x=0,y=0,a=0} '
                    'v.n=v.n+1 v.x=v.x+e.position.x v.y=v.y+e.position.y v.a=v.a+e.amount g[k]=v end end '
                    'local o={} for _,v in pairs(g) do local x,y=v.x/v.n,v.y/v.n '
                    'o[#o+1]={math.sqrt((x-me.x)^2+(y-me.y)^2),x,y,v.n,v.a} end '
                    'table.sort(o,function(a,b) return a[1]<b[1] end) local t={} '
                    'for i=1,math.min(10,#o) do local v=o[i] t[#t+1]=string.format("(%.0f, %.0f) %d 個 量 %d、%s から %.0f マス",v[2],v[3],v[4],v[5],c.surface==s and "ここ" or "出発点",v[1]) end '
                    'rcon.print(table.concat(t,"|"))').strip()
        print(out.replace("|", "\n") if out else f"{name} は地図に表示済みの所にない（レーダーを外へ置いて探す）")
    elif cmd == "rate":
        # 生産の統計（input が作った数、output が使った数）。2.x の時間幅は five_seconds/one_minute/ten_minutes/...
        # rate [--1m] [品名 ...]: --1m は直近 1 分。直した効き目をすぐ見る時に使う
        recent = "--1m" in sys.argv
        names = [a for a in sys.argv[2:] if a != "--1m"] or [
            "iron-plate", "copper-plate", "steel-plate", "electronic-circuit", "iron-gear-wheel", "automation-science-pack",
            "logistic-science-pack", "chemical-science-pack", "firearm-magazine", "stone-wall"]
        out = (r.lua('local f=game.forces.player local items=f.get_item_production_statistics(game.surfaces[1]) '
                    'local fluids=f.get_fluid_production_statistics(game.surfaces[1]) '
                    f'local p=defines.flow_precision_index.{"one_minute" if recent else "ten_minutes"} local o={{}} '
                    f'for _,n in pairs(helpers.json_to_table({lua_str(json.dumps(names))})) do '
                    'local st=prototypes.item[n] and items or prototypes.fluid[n] and fluids '
                    'o[#o+1]=not st and n..": そんな品も液体もない" or string.format("%s: 作る %.0f / 使う %.0f", n, '
                    'st.get_flow_count{name=n,category="input",precision_index=p}, '
                    'st.get_flow_count{name=n,category="output",precision_index=p}) end '
                    'rcon.print(table.concat(o,"|"))'))
        print("直近 1 分の数" if recent else "直近 10 分の 1 分あたり")
        print(out.strip().replace("|", "\n"))
    elif cmd == "belts":
        known = r.lua(f'rcon.print(prototypes.item[ {lua_str(sys.argv[2])} ] and 1 or 0)').strip() == "1"
        print(r.lua(Path(__file__).with_name("belts.lua").read_text().replace("ITEM", lua_str(sys.argv[2]), 1)).strip()
              if known else f"{sys.argv[2]} という品はない")
    elif cmd == "mines":
        print(r.lua(Path(__file__).with_name("mines.lua").read_text().replace("ITEM", lua_str(sys.argv[2] if len(sys.argv) > 2 else ""), 1)).strip())
    elif cmd == "states":
        # states [名前か型 ...]: 建物の種類ごとに、状態別の台数（かまどの列の working / no_ingredients など）
        kinds = sys.argv[2:] or ["furnace", "assembling-machine", "mining-drill", "lab"]
        # 建物でない品名なら、その品を作る機械を 1 台ずつ出す
        items = json.loads(r.lua(f'local o={{}} for _,k in ipairs(helpers.json_to_table({lua_str(json.dumps(kinds))})) do '
                                 'if prototypes.item[k] and not prototypes.entity[k] then o[k]=true end end rcon.print(helpers.table_to_json(o))'))
        for k in [k for k in kinds if k in items]:
            print(r.lua(Path(__file__).with_name("makers.lua").read_text().replace("ITEM", lua_str(k), 1)).strip())
        kinds = [k for k in kinds if k not in items]
        if not kinds:
            sys.exit(0)
        print(r.lua(
            'local names={} for k,v in pairs(defines.entity_status) do names[v]=k end local o={} '
            f'for _,k in ipairs(helpers.json_to_table({lua_str(json.dumps(kinds))})) do local q={{force="player"}} '
            'if #prototypes.get_entity_filtered{{filter="type",type=k}}>0 then q.type=k else q.name=k end '
            'if q.name and not prototypes.entity[k] then o[#o+1]=k..": その名前の建物はない" else local by={} '
            'for _,e in pairs(game.surfaces[1].find_entities_filtered(q)) do local rc=e.type=="assembling-machine" and e.get_recipe() '
            'local n=e.name..(rc and (" "..rc.name) or "") by[n]=by[n] or {} local st=names[e.status] or "-" by[n][st]=(by[n][st] or 0)+1 end '
            'local keys={} for n in pairs(by) do keys[#keys+1]=n end table.sort(keys) '
            'for _,n in ipairs(keys) do local t={} for st,c in pairs(by[n]) do t[#t+1]=st.." "..c end table.sort(t) o[#o+1]=n..": "..table.concat(t,"、") end '
            # 動いていない研究所が、どのパックを待っているか
            'local cr=game.forces.player.current_research if k=="lab" and cr then local labs=game.surfaces[1].find_entities_filtered{type="lab",force="player"} local t={} '
            'for _,i in pairs(cr.research_unit_ingredients) do local h=0 for _,l in pairs(labs) do if l.get_item_count(i.name)>0 then h=h+1 end end t[#t+1]=i.name.." "..h end '
            'o[#o+1]="  パックを持っている研究所（"..#labs.." 台のうち）: "..table.concat(t,"、") end end end '
            'rcon.print(table.concat(o,"\\n"))'))
    elif cmd == "peek":
        # peek <x> <y> か peek <x,y> [<x,y> ...]: その位置の設備の中身・ベルトの車線・液体を見るだけ（取り出さない）
        args = sys.argv[2:]
        pts = [(float(args[0]), float(args[1]))] if len(args) == 2 and "," not in args[0] else \
            [tuple(float(v) for v in a.split(",")) for a in args]
        print(r.lua(
            DESCRIBE_LUA +
            f'local pts=helpers.json_to_table({lua_str(json.dumps(pts))}) local o={{}} '
            'for _,q in ipairs(pts) do local found=false '
            'for _,e in pairs(s.find_entities_filtered{position={q[1],q[2]},radius=0.8}) do '
            'if e.type~="resource" and e.type~="character" then o[#o+1]=describe(e) found=true end end '
            'if not found then o[#o+1]=string.format("(%g,%g) 何もない",q[1],q[2]) end end '
            'rcon.print(table.concat(o,"\\n"))'))
    elif cmd == "recipe":
        # recipe <名前>: 材料・できる物・時間、研究で解けているか、その品を作る組立機の数（Lua で引いていた。第 24 話）
        name = sys.argv[2]
        print(r.lua(
            f'local n={lua_str(name)} local rc=game.forces.player.recipes[n] '
            'if not rc then local alt={} for k,v in pairs(game.forces.player.recipes) do for _,pr in pairs(v.products) do if pr.name==n then alt[#alt+1]=k end end end '
            'rcon.print(n.." というレシピはない"..(#alt>0 and ("。"..n.." ができるレシピ: "..table.concat(alt,"、")) or "")) return end '
            'local function list(t) local o={} for _,x in pairs(t) do o[#o+1]=x.name.."x"..(x.amount or ((x.amount_min or 0).."-"..(x.amount_max or 0))) end return table.concat(o,"、") end '
            'local made=0 for _,e in pairs(game.surfaces[1].find_entities_filtered{force="player",type={"assembling-machine","furnace"}}) do local r=e.get_recipe() if r and r.name==n then made=made+1 end end '
            'rcon.print(string.format("%s: 材料 %s → %s、%.1f 秒、%s。作っている設備 %d 台",n,list(rc.ingredients),list(rc.products),rc.energy,rc.enabled and "研究で解けている" or "まだ解けていない",made))'))
    elif cmd == "stock":
        # stock [品名 ...]: ロボットの網ごとの空き台数と、その品が入っている箱
        print(r.lua(Path(__file__).with_name("stock.lua").read_text().replace("NAMES", lua_str(json.dumps(sys.argv[2:])) if sys.argv[2:] else '"{}"', 1)).strip())
    elif cmd == "nests":
        # nests X,Y [半径]: 地図に表示済みの巣とワームを近い順に、いま見えている虫の数も
        me = status(r)["position"]
        x, y = (float(v) for v in sys.argv[2].split(",")) if len(sys.argv) > 2 else (me["x"], me["y"])
        radius = float(sys.argv[3]) if len(sys.argv) > 3 else 150
        print(r.lua(Path(__file__).with_name("nests.lua").read_text().replace("XYR", f"{x}, {y}, {radius}", 1)).strip())
    elif cmd == "front":
        if len(sys.argv) != 5 or sys.argv[2].count(",") != 1:
            sys.exit("使い方: act.py front X,Y 台数 書き出すファイル")
        x, y = (float(v) for v in sys.argv[2].split(","))
        got = json.loads(r.lua(Path(__file__).with_name("front.lua").read_text().replace(
            "ARGS", lua_str(json.dumps({"x": x, "y": y, "n": int(sys.argv[3])})), 1)))
        if "error" in got:
            sys.exit(f"並べられない: {got['error']}")
        Path(sys.argv[4]).write_text(json.dumps(got["tasks"]))
        s = got["start"]
        print(f"レーザー {got['lasers']} 台・中型電柱 {got['poles']} 本（電気は ({s['x']:g}, {s['y']:g}) の電柱から）")
        print(f"レーザーの届く所: 巣 {got['hit']['n']}・ワーム {got['hit']['w']}。届かない所: 巣 {got['out']['n']}・ワーム {got['out']['w']}"
              f"（うち、向こうからは届くワーム {got['hurt']}）")
        if got["gaps"]:
            print("電柱を置けなかった所（場所をずらす）: " + "、".join(got["gaps"]))
        if got["bugs"]:
            print(f"列と、そこまでの道から 40 マス以内に、いま見えている虫が {got['bugs']} 匹いる。先に ring で減らしてから出る")
        st = status(r)
        if st.get("health", 0) < st.get("max_health", 0) * 0.8:
            print(f"体力が {st['health']:.0f}/{st['max_health']:.0f} しかない。回復してから出る")
        print(f"task を {sys.argv[4]} に書いた（電柱 → レーザー → 40 マス引く）。guard off にしてから do に渡す")
    elif cmd == "ring":
        if len(sys.argv) != 4 or sys.argv[2].count(",") != 1:
            sys.exit("使い方: act.py ring X,Y 書き出すファイル")
        x, y = (float(v) for v in sys.argv[2].split(","))
        got = json.loads(r.lua(Path(__file__).with_name("ring.lua").read_text().replace("ARGS", lua_str(json.dumps({"x": x, "y": y})), 1)))
        if "error" in got:
            sys.exit(f"並べられない: {got['error']}")
        Path(sys.argv[3]).write_text(json.dumps(got["tasks"]))
        print(f"電柱 ({got['pole']['x']:g}, {got['pole']['y']:g}){'（立てる）' if got['new'] else ''}のまわりに、レーザー {got['lasers']} 台"
              + (f"。いちばん近い敵まで {got['near']['d']:.0f} マス" if got.get("near") else "")
              + f"。task を {sys.argv[3]} に書いた（最後に 300 tick 待つ）。次は、9 マス以内の先の場所でもう一度")
    elif cmd == "mend":
        if len(sys.argv) != 3:
            sys.exit("使い方: act.py mend 書き出すファイル")
        got = json.loads(r.lua(Path(__file__).with_name("mend.lua").read_text().replace("LIMIT", "40")))
        if got.get("none"):
            sys.exit("手持ちに傷んだ建物はない")
        spots = got["spots"]
        if not isinstance(spots, list) or not spots:
            sys.exit("まわり 20 マスに、置いて直せる場所がない。開けた所へ移ってからもう一度")
        out = Path(sys.argv[2])
        tasks = [{"type": "place", "item": p["item"], "position": p["position"], "hurt": True} for p in spots]
        back = [{"type": "mine", "name": p["entity"], "position": p["position"]} for p in spots]
        rest = f"（手持ちの {got['total']} 個のうち。残りは、拾った後にもう一度）" if got["total"] > len(spots) else ""
        if got.get("robots") is not None:
            pick = out.with_name(out.stem + "-pick.json")
            pick.write_text(json.dumps(back))
            print(f"ロボットが直せる所に {len(spots)} 個を並べる task を {out} に書いた{rest}。空いている建設ロボット {got['robots']} 台、キット {got['kits']}。"
                  f"別の仕事をして待ち、`area ... --hurt` で直ったのを見てから、{pick} を do に渡して拾う")
        else:
            if not got["kits"]:
                sys.exit("直せるロボットの範囲の外で、手持ちのリペアキットもない。建設ロボットとキットのあるポートのそばへ移るか、キットを持つ")
            tasks += [{"type": "repair", "name": p["entity"], "position": p["position"]} for p in spots]
            tasks += back
            print(f"直せるロボットの範囲の外なので、{len(spots)} 個を並べて、手持ちのキット {got['kits']} 個で直し、拾うまでの task を {out} に書いた{rest}")
        out.write_text(json.dumps(tasks))
    elif cmd == "swap":
        if len(sys.argv) < 7 or sys.argv[4].count(",") != 1 or sys.argv[5].count(",") != 1:
            sys.exit("使い方: act.py swap <今の機械> <新しい機械> X1,Y1 X2,Y2 書き出すファイル [モジュール:枚数 ...]")
        old, new = sys.argv[2:4]
        (x1, y1), (x2, y2) = ([float(v) for v in a.split(",")] for a in sys.argv[4:6])
        mods = [(m.split(":")[0], int(m.split(":")[1]) if ":" in m else None) for m in sys.argv[7:]]
        got = json.loads(r.lua(Path(__file__).with_name("swap.lua").read_text().replace("ARGS", lua_str(json.dumps(
            {"old": old, "new": new, "x1": min(x1, x2), "y1": min(y1, y2), "x2": max(x1, x2), "y2": max(y1, y2)})), 1)))
        if "error" in got:
            sys.exit(got["error"])
        names = {0: "north", 4: "east", 8: "south", 12: "west"}
        tasks = []
        for e in got["found"]:
            at = [e["x"], e["y"]]
            tasks.append({"type": "place", "item": new, "position": at, "direction": names[e["dir"]]})
            tasks += [{"type": "module", "position": at, "item": m, **({"count": n} if n else {})} for m, n in mods]
        Path(sys.argv[6]).write_text(json.dumps(tasks))
        count = len(got["found"])
        print(f"{old} {count} 台を {new} に替える task を {sys.argv[6]} に書いた（{'、'.join(f'{k} {v}' for k, v in got['recipes'].items())}。レシピと、挿さっているモジュールは引き継ぐ）" + ("。モジュールの task も入れた。--ghost で頼むなら、外して、建ってから挿す" if mods else ""))
        print(f"要る {new} は {count}。手持ち {got['held']}、網の倉庫 {got['stored']}" + ("【足りない。先に組立機で作らせる】" if got["held"] + got["stored"] < count else ""))
    elif cmd == "pipes":
        if len(sys.argv) != 4 or sys.argv[2].count(",") != 1 or sys.argv[3].count(",") != 1:
            sys.exit("使い方: act.py pipes X1,Y1 X2,Y2")
        (x1, y1), (x2, y2) = ([int(float(v) // 1) for v in a.split(",")] for a in sys.argv[2:4])
        x1, x2, y1, y2 = min(x1, x2), max(x1, x2), min(y1, y2), max(y1, y2)
        if x2 - x1 > 120 or y2 - y1 > 120:
            sys.exit("1 度に描けるのは 120 マス四方まで")
        print("       " + "".join(f"{abs(x) % 100:<2}" if x % 2 == 0 else "  " for x in range(x1, x2 + 1)))
        print(r.lua(f"local X1,Y1,X2,Y2={x1},{y1},{x2},{y2} " + Path(__file__).with_name("pipes.lua").read_text()))
    elif cmd == "pick":
        if len(sys.argv) < 5 or sys.argv[2].count(",") != 1 or sys.argv[3].count(",") != 1:
            sys.exit("使い方: act.py pick X1,Y1 X2,Y2 書き出すファイル [名前 ...]")
        (x1, y1), (x2, y2) = ([float(v) for v in a.split(",")] for a in sys.argv[2:4])
        # 電柱を先に外すと、残りのレーザーが止まる
        names = sys.argv[5:] or ["laser-turret", "medium-electric-pole"]
        tasks = []
        for name in names:
            at = json.loads(r.lua(
                'local o={} for _,e in pairs(game.surfaces[1].find_entities_filtered{'
                f'name={lua_str(name)},force="player",area={{{{{min(x1, x2)},{min(y1, y2)}}},{{{max(x1, x2)},{max(y1, y2)}}}}}}}) do '
                'o[#o+1]={e.position.x,e.position.y} end rcon.print(#o>0 and helpers.table_to_json(o) or "[]")'))
            # 12 マスごとの帯を折り返して歩く
            at.sort(key=lambda p: (p[1] // 12, p[0] if p[1] // 12 % 2 == 0 else -p[0]))
            if at:
                tasks.append({"type": "mine", "name": name, "at": at})
        if not tasks:
            sys.exit(f"その範囲に {'・'.join(names)} はない")
        Path(sys.argv[4]).write_text(json.dumps(tasks))
        print("、".join(f"{t['name']} {len(t['at'])}" for t in tasks) + f" を拾う task を {sys.argv[4]} に書いた。守りに残す物が混じっていないかを見てから do に渡す")
    elif cmd == "stations":
        print(r.lua(Path(__file__).with_name("stations.lua").read_text().replace("NAME", lua_str(" ".join(sys.argv[2:])), 1)).strip())
    elif cmd == "signals":
        if len(sys.argv) not in (3, 4) or sys.argv[2].count(",") != 1:
            sys.exit("使い方: act.py signals X,Y [半径]")
        x, y = (float(v) for v in sys.argv[2].split(","))
        got = json.loads(r.lua(Path(__file__).with_name("signals.lua").read_text().replace(
            "ARGS", lua_str(json.dumps({"x": x, "y": y, "r": float(sys.argv[3]) if len(sys.argv) > 3 else 10})), 1)))
        names = {0: "north", 2: "northeast", 4: "east", 6: "southeast", 8: "south", 10: "southwest", 12: "west", 14: "northwest"}
        for g in got["got"][:40] if got["got"] else []:
            print(f"({g['x']:g}, {g['y']:g}) direction {names[g['dir']]}: {g['head']}へ走る列車に効く" + (f"。もう {g['there']} がある" if g.get("there") else ""))
        if not got["got"]:
            print("信号を置ける所がない。半径を広げる")
        if got["skew"]:
            print(f"半斜めの向きで、信号を置けない所が {got['skew']} か所ある")
    elif cmd == "rest_boilers":
        if len(sys.argv) != 4 or not sys.argv[2].isdigit():
            sys.exit("使い方: act.py rest_boilers 蓄電池の残り% 書き出すファイル")
        got = json.loads(r.lua(Path(__file__).with_name("rest_boilers.lua").read_text().replace("LIMIT", sys.argv[2])))
        if "error" in got:
            sys.exit(f"つなげない: {got['error']}")
        Path(sys.argv[3]).write_text(json.dumps(got["tasks"]))
        print(f"ボイラーの腕 {got['arms']} 本を、線 {got['wires']} 本で蓄電池 ({got['acc']['x']:g}, {got['acc']['y']:g}) につなぐ task を {sys.argv[3]} に書いた")
        if got["far"]:
            print("線の届かない腕（近くなら間に電柱を立ててからもう一度。遠くに離れた物は放っておいてよい）: " + "、".join(got["far"]))
    elif cmd == "carried":
        print(r.lua(Path(__file__).with_name("carried.lua").read_text().replace("NAMES", lua_str(json.dumps(sys.argv[2:])) if sys.argv[2:] else '"{}"', 1)).strip())
    elif cmd == "walls":
        import factory_map
        if len(sys.argv) not in (2, 4):
            sys.exit("使い方: act.py walls か act.py walls X,Y 半径")
        near = f"{{{sys.argv[2]}, {float(sys.argv[3])}}}" if len(sys.argv) == 4 else "nil"
        print(r.lua(factory_map.walls_lua(near, every=True)).strip() or "その範囲に、設備が 3 台以上ある拠点はない")
    elif cmd == "weak":
        args = sys.argv[2:]
        near = next((a for a in args if "," in a), None)
        rest = [int(a) for a in args if a != near]
        if near and not rest:
            sys.exit("使い方: act.py weak [数] か act.py weak X,Y 半径 [数]")
        x, y = (float(v) for v in near.split(",")) if near else (0, 0)
        n = rest[near is not None] if len(rest) > (near is not None) else 15
        code = Path(__file__).with_name("weak.lua").read_text().replace("NEAR", f"{{{x}, {y}, {rest[0]}}}" if near else "nil", 1)
        print(r.lua(code.replace("MAX", str(n), 1)).strip())
    elif cmd == "raid":
        if len(sys.argv) < 3:
            sys.exit("使い方: act.py raid X,Y [半径]")
        x, y = (float(v) for v in sys.argv[2].split(","))
        radius = float(sys.argv[3]) if len(sys.argv) > 3 else 60
        print(r.lua(Path(__file__).with_name("raid.lua").read_text().replace("XYR", f"{x}, {y}, {radius}", 1)).strip())
    elif cmd == "ports":
        # ports: 全部の星のロボットポートの網ごとに、建設・物流ロボットとキットの数
        print(r.lua("local ONLY_EMPTY = false " + Path(__file__).with_name("ports.lua").read_text()).strip())
    elif cmd == "ghosts":
        # ghosts: ロボットに頼んだ印の残りと、建たない理由（範囲の外・材料・ロボット・電気）。ghosts X,Y [半径] は、そのあたりの印を 1 個ずつ、向きを付けて出す
        if sys.argv[2:]:
            x, y = map(float, sys.argv[2].split(","))
            print(r.lua(GHOST_LIST_LUA % (x, y, float(sys.argv[3]) if sys.argv[3:] else 40)).strip())
        else:
            print(r.lua(Path(__file__).with_name("ghosts.lua").read_text()).strip())
            print(robots_stuck(r))
    elif cmd == "check":
        # check '<json tasks>': do に渡す予定の task のうち place を、置かずに確かめる。置けない物はふさいでいる物を出し、要る数と手持ちを比べる
        tasks = json.loads(sys.argv[2])
        if isinstance(tasks, dict):
            tasks = [tasks]
        tasks = spread(tasks)
        # do と同じく、置く物を item だけで書いても読む
        tasks = named(tasks)
        if ON:
            for_platform(tasks)
        refuse_unknown_types(tasks)
        refuse_unknown_keys(tasks)
        nudge_bar(tasks)
        nudge_side_loads(tasks)
        belt_touch(r, tasks)
        pipe_touch(r, tasks)
        nudge_out_of_net(r, tasks)
        places = [t for t in tasks if t.get("type") == "place"]
        walks = [t for t in tasks if t.get("type") == "walk"]
        if walks:
            print(r.lua(
                f'local ts=helpers.json_to_table({lua_str(json.dumps(walks))}) local s=game.surfaces[1] local o={{}} '
                'for _,t in ipairs(ts) do local x=t.position[1] or t.position.x local y=t.position[2] or t.position.y local rad=t.radius or 1 '
                'if not s.find_non_colliding_position("character",{x,y},rad,0.25) then local q=s.find_non_colliding_position("character",{x,y},12,0.5) '
                'o[#o+1]=string.format("walk (%g,%g): 半径 %g に立てる所がない（no path になる）。%s",x,y,rad,q and string.format("近くで立てる所は (%.1f,%.1f)",q.x,q.y) or "近くにも立てる所がない") end end '
                'o[#o+1]=#o==0 and "walk の行き先は立てる（道があるかまでは見ていない）" or nil '
                'rcon.print(table.concat(o,"\n"))'))
        if not places:
            sys.exit(None if walks else "place も walk もない。check が確かめるのはこの 2 つだけ")
        show_beacons(r, tasks, planned=True)
        code = (
            f'local ts=helpers.json_to_table({lua_str(json.dumps(places))}) local s=game.surfaces[1] '
            f'local gone=helpers.json_to_table({lua_str(json.dumps([t["position"] for t in tasks if t.get("type") == "mine" and t.get("position")]))}) local swap_n=0 '
            'local function leaves(e) for _,p in pairs(gone) do local b=e.bounding_box local x,y=p[1] or p.x,p[2] or p.y '
            'if x>=b.left_top.x and x<=b.right_bottom.x and y>=b.left_top.y and y<=b.right_bottom.y then return true end end end '
            'local c=remote.call("claude","character") local o={} local need={} local bad=0 local done_n=0 local turn_n=0 '
            'for i,t in ipairs(ts) do local name=t.name local item=nil '
            'if not prototypes.entity[name] and prototypes.item[name] and prototypes.item[name].place_result then item=name name=prototypes.item[name].place_result.name end '
            'local pe=prototypes.entity[name] '
            'if not pe then o[#o+1]=i..". "..tostring(t.name).." その名前の建物はない" bad=bad+1 else '
            'local its=pe.items_to_place_this if not item and its and its[1] then item=its[1].name end '
            'if item then need[item]=(need[item] or 0)+((its and its[1] and its[1].count) or 1) end '
            'local d=t.direction and defines.direction[t.direction] or defines.direction.north '
            'local pos={x=t.position[1] or t.position.x,y=t.position[2] or t.position.y} '
            # 途中で止まった工事の続きで、もう置いた物とまだの物を分けられるように（第 24 話は Lua で判定していた）
            'local same=s.find_entities_filtered{name=name,position=pos,limit=1}[1] '
            # direction は拾う側の向き。運ぶ先の向きと取り違えやすい（第 38 話）
            'if pe.type=="inserter" then local U={[0]={0,-1},[4]={1,0},[8]={0,1},[12]={-1,0}} local v=U[d] local l=name:find("long") and 2 or 1 '
            'if v then local function at(k) local q={pos.x+v[1]*l*k,pos.y+v[2]*l*k} local e for _,x in pairs(s.find_entities_filtered{area={{q[1]-0.1,q[2]-0.1},{q[1]+0.1,q[2]+0.1}}}) do if x.type~="resource" and x.type~="character" then e=x end end '
            'local n=e and (e.type=="entity-ghost" and e.ghost_name.."(印)" or e.name) or nil '
            'if not n then for _,u in ipairs(ts) do local ux=u.position[1] or u.position.x local uy=u.position[2] or u.position.y local up=prototypes.entity[u.name] or (prototypes.item[u.name] and prototypes.item[u.name].place_result) '
            'if up and u~=t and math.abs(ux-q[1])<=up.tile_width/2 and math.abs(uy-q[2])<=up.tile_height/2 then n=u.name.."(この束)" end end end '
            'return string.format("(%g,%g) %s",q[1],q[2],n or "何もない") end '
            'o[#o+1]=string.format("%d. %s (%g,%g): %s から拾い、%s へ置く",i,name,pos.x,pos.y,at(1),at(-1)) end end '
            'if same and (not t.direction or same.direction==d) then done_n=done_n+1 if item then need[item]=need[item]-((its and its[1] and its[1].count) or 1) end '
            'elseif same and same.supports_direction and (pe.tile_width==pe.tile_height or (same.direction-d)%8==0) then turn_n=turn_n+1 if item then need[item]=need[item]-1 end '
            'elseif not s.can_place_entity{name=name,position=pos,direction=t.underground=="output" and (d+8)%16 or d,force="player",build_check_type=defines.build_check_type.manual} then '
            'local bb=pe.collision_box if d%8==4 then bb={left_top={x=bb.left_top.y,y=bb.left_top.x},right_bottom={x=bb.right_bottom.y,y=bb.right_bottom.x}} end local box={{pos.x+bb.left_top.x,pos.y+bb.left_top.y},{pos.x+bb.right_bottom.x,pos.y+bb.right_bottom.y}} '
            'local going=false local w={} for _,e in pairs(s.find_entities_filtered{area=box}) do if e.type~="resource" and e.type~="character" then if leaves(e) then going=true else w[#w+1]=string.format("%s (%g,%g)",e.name,e.position.x,e.position.y) end end end '
            'local water=s.count_tiles_filtered{area=box,collision_mask="water_tile"} if water>0 then w[#w+1]="水 "..water.." 升" end '
            'if #w==0 and going then swap_n=swap_n+1 else bad=bad+1 if #w==0 then w[#w+1]="ふさぐ物は見えない（電柱の線・地面の種類・すでに同じ物がある、など）" end '
            'o[#o+1]=string.format("%d. %s (%g,%g) %s: 置けない。%s",i,name,pos.x,pos.y,t.direction or "north",table.concat(w,"、")) end end end end '
            # ベルトの終わりの 1 マス先に、この束にない既存のベルトがあれば、流れ込むと注意する（第 24 話で、石炭が鋼のベルトへ混ざった）
            'local planned={} for _,t in ipairs(ts) do local x=t.position[1] or t.position.x local y=t.position[2] or t.position.y planned[x..","..y]=true end '
            'local V={north={0,-1},east={1,0},south={0,1},west={-1,0}} '
            'for i,t in ipairs(ts) do local nm=t.name if nm=="transport-belt" or nm=="fast-transport-belt" or nm=="express-transport-belt" or ((nm or ""):find("underground%-belt") and t.underground=="output") then '
            'local v=V[t.direction or "north"] if v then local x=(t.position[1] or t.position.x)+v[1] local y=(t.position[2] or t.position.y)+v[2] '
            'if not planned[x..","..y] and not s.find_entities_filtered{name=nm,position={x-v[1],y-v[2]},limit=1}[1] then local b=s.find_entities_filtered{position={x,y},type={"transport-belt","underground-belt","splitter"},limit=1}[1] '
            'if b then o[#o+1]=string.format("%d. %s (%g,%g) %s: 注意。先の (%g,%g) の %s へ流れ込む（終わりにするなら向きか場所を変える）",i,nm,x-v[1],y-v[2],t.direction or "north",x,y,b.name) end end end end end '
            'local making={} if c.object_name=="LuaEntity" and c.type=="character" and c.crafting_queue_size>0 then for _,q in pairs(c.crafting_queue) do for _,x in pairs(prototypes.recipe[q.recipe].products) do making[x.name]=(making[x.name] or 0)+(x.amount or 0)*q.count end end end '
            'local lack={} for it,n in pairs(need) do local h=c.get_item_count(it) if h<n then lack[#lack+1]=it.." "..n.." 要る・手持ち "..h..((making[it] or 0)>0 and ("・手作り中 "..making[it]) or "") end end '
            'o[#o+1]=string.format("place %d 個のうち置けない %d 個%s",#ts,bad,done_n>0 and ("、もう置いてある "..done_n.." 個（task から外してよい）") or "")..(swap_n>0 and ("、この束の mine で空く所 "..swap_n.." 個") or "")..(turn_n>0 and ("、向きだけ変える "..turn_n.." 個（手持ちは減らない）") or "") '
            'o[#o+1]=#lack>0 and ("足りない: "..table.concat(lack,"、")) or "手持ちは足りている" '
            'rcon.print(table.concat(o,"\\n"))')
        if ON in PLANETS and places:
            p = places[0]["position"]
            x, y = (p["x"], p["y"]) if isinstance(p, dict) else p
            code = (code.replace("defines.build_check_type.manual}", "defines.build_check_type.manual_ghost}")
                    .replace('local c=remote.call("claude","character")', f'local c=s.find_closest_logistic_network_by_position({{{x},{y}}},"player") if not c then rcon.print("ロボットの網がない") return end', 1)
                    .replace("手持ち", "倉庫"))
        elif ON:
            # 印として置けるかを見て、数はプラットフォームの荷物と比べる
            code = (code.replace("defines.build_check_type.manual}", "defines.build_check_type.manual_ghost}")
                    .replace('local c=remote.call("claude","character")',
                             'local c=s.find_entities_filtered{type="space-platform-hub",limit=1}[1].get_inventory(defines.inventory.hub_main)', 1)
                    .replace('"水 "..water.." 升"', '"足場のない所 "..water.." 升（先に tile で足場の印を置けば載る。置ける所の決まりは spot で見る）"').replace("手持ち", "荷物"))
        print(r.lua(code))
    elif cmd == "fluid":
        # fluid <x,y> [上限]: 液体の建物の口ごとに、何用か・中身・口の位置と、そこから管をたどった行き先を出す。管を指せばその流れの行き先
        x, y = (float(v) for v in sys.argv[2].split(","))
        limit = int(sys.argv[3]) if len(sys.argv) > 3 else 400
        code = (Path(__file__).with_name("fluid.lua")).read_text()
        print(r.lua(f"local ARG={{x={x},y={y},limit={limit}}} " + code))
    elif cmd == "retake":
        # retake [--force]: 最後の goal から後ろの記録を消して、締めを撮り直す。世界は戻らない。消した間のコマも隠す
        rows = TIMELINE.read_text().splitlines()
        events = [json.loads(x) for x in rows]
        start = max((i for i, ev in enumerate(events) if ev["event"] == "goal"), default=None)
        if start is None:
            sys.exit("goal の記録がない")
        gone = events[start:]
        built = {t.get("type") for ev in gone if ev["event"] == "do" for t in ev["tasks"]} - {"walk", "wait", "ride"}
        if built and "--force" not in sys.argv:
            sys.exit(f"目標「{events[start]['goal']}」の後で工場を変えている（{'・'.join(sorted(map(str, built)))}）。消すと、動画で急に物が増える。それでもよければ --force")
        TIMELINE.with_name("timeline.before-retake.jsonl").write_text("\n".join(rows) + "\n")
        TIMELINE.write_text("".join(x + "\n" for x in rows[:start]))
        last = max(ev.get("tick", 0) for ev in gone)
        record("hide", tick=last, **{"from": events[start]["tick"], "to": last})
        print(f"目標「{events[start]['goal']}」から後ろの {len(gone)} 件を消した（セリフ {sum(ev['event'] == 'say' for ev in gone)} 本）。元の記録は timeline.before-retake.jsonl。goal から撮り直す")
    elif cmd == "thumb":
        # サムネイル用。GUI なし・昼で撮る。カメラ役のプレイヤーは名前が空なので、つながっている者で撮る
        x, y = map(float, sys.argv[2].split(","))
        zoom = float(sys.argv[4]) if len(sys.argv) > 4 else 0.9
        path = f"thumb/{sys.argv[3]}.png"
        out = r.lua('local p=game.connected_players[1] if not p then rcon.print("none") else '
                    'game.take_screenshot{player=p, surface=game.surfaces[1], daytime=0, '
                    f'position={{{x},{y}}}, resolution={{1920,1080}}, zoom={zoom}, show_gui=false, '
                    f'show_entity_info=true, path="{path}"}} rcon.print("ok") end')
        if out.strip() != "ok":
            sys.exit("カメラのクライアントがつながっていない（act.py camera の画面を開いてから撮る）")
        print(f"撮った: camera/write/script-output/{path}（書き終わるまで数秒かかる）")
    elif cmd == "save":
        save(r, sys.argv[2])
    elif cmd == "stop":
        # 締めの間に折れた電柱に気づかず、止めてしまった（第 72 話）
        if "--force" not in sys.argv and (out := unmended(r, True, mendable=True)):
            sys.exit(f"壊れたまま直せず、流れが切れている: {out}。直してから止める（直せないなら stop --force）。止めていない")
        # 止める前に必ず作業用の写しへセーブする。/quit だけではセーブが残らないことがあった。
        save(r, "_work")
        r.cmd("/quit")
        print("サーバーを止めた")
    elif cmd == "lua":
        # 司令塔が話の後で見直し、よく書く物を道具にするため、書いた Lua を残す
        record("lua", code=sys.argv[2])
        print(r.lua(sys.argv[2]))
