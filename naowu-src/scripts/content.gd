extends RefCounted
## 《脑雾》第一部 P1 内容层：序章《99%》+ 第一章 B3 实验层。
## 编号对应 design/p0_data.py（2026-12-09 身份线修订）的 ACTIONS(A..)、CLUES(C-)、FRAGS(M-)。只通过 G 的接口做事。
## 台词按《脑雾》第一章文本表 v2（T-xxx，Drive 只读副本 2026-12-09）取用；S1 只接入通关必需的部分，其余沿用旧文本。

var G
const START_ROOM := "pod_in"
const LOCKER_CODE := "3917"
const BLUR := 1.2            # 没戴眼镜时的模糊
const FLASH_SECS := 25.0     # 可玩闪回时长

# ---------------------------------------------------------------- 房间与热区（1920×1080）
const ROOMS := {
	"pod_in": {"bg": "res://art/bg/bg_pod_inside", "back": "", "spots": {
		"wrist": Rect2(0, 720, 470, 360), "rwrist": Rect2(940, 760, 560, 320), "terminal": Rect2(1230, 330, 240, 450), "lever": Rect2(1680, 140, 210, 640)}},
	"lab": {"bg": "res://art/bg/bg_lab", "back": "", "spots": {
		"pod": Rect2(700, 300, 450, 420), "plate": Rect2(800, 735, 220, 140), "terminal": Rect2(1260, 420, 200, 380),
		"door_obs": Rect2(57, 98, 276, 774), "door_cor": Rect2(1650, 126, 216, 770)}},
	"cu_plate": {"bg": "res://art/cu/cu_nameplate", "back": "lab", "spots": {
		"label": Rect2(413, 287, 1057, 471)}},
	"obs": {"bg": "res://art/bg/bg_obs", "back": "lab", "spots": {
		"board": Rect2(34, 126, 490, 500), "window": Rect2(700, 80, 720, 470), "monitor": Rect2(1430, 440, 400, 300),
		"log": Rect2(640, 610, 420, 140), "chair": Rect2(140, 690, 560, 390)}},
	"corridor": {"bg": "res://art/bg/bg_corridor", "back": "lab", "spots": {
		"dorm_door": Rect2(57, 60, 330, 860), "locker": Rect2(459, 270, 240, 670), "gate": Rect2(900, 400, 270, 300),
		"power_door": Rect2(1584, 80, 300, 820)}},
	"dorm": {"bg": "res://art/bg/bg_dorm", "back": "corridor", "spots": {
		"bed": Rect2(0, 560, 670, 360), "noise": Rect2(680, 570, 160, 150), "playlist": Rect2(1500, 110, 380, 470),
		"medsheet": Rect2(1460, 730, 300, 120), "matches": Rect2(1700, 770, 200, 130), "door": Rect2(860, 230, 290, 330)}},
	"flash": {"bg": "res://art/bg/bg_dorm_d2", "back": "__flash", "spots": {
		"reflection": Rect2(900, 300, 220, 480), "bed": Rect2(0, 560, 670, 360)}},
	"cu_refl": {"bg": "res://art/cu/cu_reflection", "back": "flash", "spots": {
		"keys": Rect2(720, 220, 420, 560)}},
	"power": {"bg": "res://art/bg/bg_power", "back": "corridor", "spots": {
		"panel": Rect2(465, 270, 995, 470), "manual": Rect2(100, 300, 230, 420)}},
}

const ITEMS := {
	"keycard": ["实验员门卡", "it_keycard"], "phone": ["手机", "it_phone"], "glasses": ["眼镜", "it_glasses"],
	"keys": ["钥匙串", "it_keys"], "badge": ["明识工牌", "it_badge"],
}

# ---------------------------------------------------------------- 记忆墙
const WALL_BANDS := [["T1", "早年"], ["T2", "在明识时"], ["T3", "辞职后\n被带走前"], ["T4", "被带走后\n的四天"], ["T5", "今晚"], ["?", "时间不明"]]
const WALL_OWNERS := [["L", "属于我"], ["J", "可能不属于我"], ["U", "暂时无法判断"]]   # T-WALL-01
# 组一（A1D）：成员 + 每张的决定性证据（p0_data FRAG_EVID）合起来就是锁定门槛
const GROUPS := {
	"G1": {"label": "组一", "members": ["M-0A", "M-01", "M-02", "M-03", "M-04"],
		"evidence": ["C-015", "C-004", "C-019", "C-010", "C-017", "C-013", "C-014"],
		"lock": "这些，现在看来是我的。\n……现在看来。"},
	"G2": {"label": "组二", "members": ["M-05", "M-06", "M-11", "M-12"], "evidence": ["C-02C", "C-024"], "lock": ""},
}
# 卡面标题按文本表 T-MEM-*（不暴露答案）
const FRAGS := {
	"M-0A": {"name": "一张表格", "group": "G1", "ans": "?|L", "img": "",
		"lines": ["（一张表格。表头被雾遮住了。）", "我的手，在写一个名字。"]},
	"M-01": {"name": "天花板的灯", "group": "G1", "ans": "T5|L", "img": "res://art/fr/fr_m01",
		"lines": ["灯。一格一格，从头顶掠过去。", "“07号，放松。”"]},
	"M-02": {"name": "一段语音", "group": "G1", "ans": "T4|L", "img": "res://art/fr/fr_m02",
		"lines": ["妈妈　1月11日 20:16　未读", "“霁霁，周末回来吃饭吗？”"]},
	"M-03": {"name": "柜门上的倒影", "group": "G1", "ans": "T4|L", "img": "res://art/bg/bg_dorm_d2",
		"lines": ["两天前。灯亮着，门开着。", "护卫在走廊开我的柜子。", "我在床板背面，用右手刻下第三道。"]},
	"M-04": {"name": "楼道口", "group": "G1", "ans": "T4|L", "img": "res://art/fr/fr_m04",
		"lines": ["傍晚。我站在楼道口。", "下着雨。江对岸是北岸的灯，起雾了。", "门口停着一辆车。", "车门开着。"]},
	"M-05": {"name": "一根火柴", "group": "G2", "ans": "T1|J", "img": "res://art/fr/fr_m05",
		"lines": ["一只手划着火柴。", "左手。", "另一只手捏着火柴盒，手指上一枚旧戒指。", "窗外是码头的吊机。"]},
	"M-06": {"name": "雨声", "group": "G2", "ans": "?|U", "img": "res://art/fr/fr_m06",
		"lines": ["雨。", "江边的码头，路灯在雨里化开。", "看不清是哪一岸，也看不出是哪一年。"]},
	"M-12": {"name": "一个孩子的声音", "group": "G2", "ans": "T1|J", "img": "",
		"lines": ["“爷爷——”", "（伸过去的那只手上，戴着一枚旧戒指。）"]},
}

# 第一章复原（A1E）
# 第一章复原（A1E）：题目与选项按文本表 T-RES-K1e/K1c/K1a/K1b/K1d
const QUIZ_TITLE := "把我知道的，一件一件对上。"
const QUIZ := [
	["这具身体是谁？", ["林霁", "纪衡", "07 只是编号，不是名字", "无法判断"]],
	["我是几号受试者？", ["01", "07", "J-01", "不知道"]],
	["这个舱原本是为谁准备的？", ["林霁", "纪衡", "07", "另一个受试者"]],
	["我在这里被关了几天？", ["两天", "三天", "四天", "一周"]],
	["实验期间，我是否被强制接受过处置？", ["没有，一切按流程进行", "有，我拒绝服药后被强制给药", "无法判断，记录里只有空白的同意栏", "有，护卫按着我签了同意书"]],   # T-RES-K1d v2
]
const QUIZ_ANS := "林霁|07|纪衡|四天|有，我拒绝服药后被强制给药"
# A1E 需要：G:G1 + 下面这些（p0_data ACTIONS A1E）
const QUIZ_NEED := ["M-01", "C-010", "C-019", "C-014", "C-018", "C-01A", "C-015", "C-004"]

# 终端（A03）：正确答案 07 + 供电中断
const TERM_REASONS := ["供电中断", "人员终止", "程序完成"]
const TERM_ID := "07"
const TERM_REASON := "供电中断"
const DEVLOG := "设备日志\n类型：转录　源：J-01 → 目标：07\n对齐度：0.91　模式：自动　开始：22:00"   # T-LAB-28

const BREAKER_INIT := [true, true, true, false, false]
const BREAKER_LABELS := ["照明-B3", "", "通风-B3", "", ""]
const BREAKER_SEQ := ["Q2", "Q5", "R"]   # 断开电池总闸 → 合上发电机支路-B3 → 门禁复位

var fog_fx := {}         # 这次雾视里已经出现的东西
var guard_turned := false
var refl_running := false
var intro_running := false   # 开场黑屏期间由 start() 自己安排声音
var after_doc: Array = []  # 关掉文档后要说的话

# ================================================================ 状态

func init_state() -> void:
	G.S = {"frags": [], "wall": {}, "locked": [], "c": {}, "out": false, "wrist": 0, "peeled": false,
		"glasses": false, "card": false, "power_door": false, "power": false, "breaker": BREAKER_INIT.duplicate(),
		"bstep": 0, "locker_open": false, "saw_code": false, "flash_n": 0, "sil": false, "fog_n": 0,
		"wrong_code": 0, "playlist_n": 0, "met_door": false, "r1": false, "ended": false,
		"left_free": false, "plate_n": 0, "term": 0, "term_wrong": 0, "face_n": 0, "obs_open": false, "cor_open": false}

func after_load() -> void:
	pass

func clue(id: String) -> void:
	G.S.c[id] = true

func has_clue(id: String) -> bool:
	return G.S.c.has(id) or G.S.frags.has(id)

func item_name(id: String) -> String:
	return ITEMS[id][0] if ITEMS.has(id) else id

func item_icon(id: String) -> String:
	return ITEMS[id][1] if ITEMS.has(id) else ""

func room_bg(id: String) -> String:
	return ROOMS[id].bg

func is_main_room(id: String) -> bool:
	return id in ["lab", "obs", "corridor", "dorm", "power"]

const BGM := "bgm_main"      # 背景音乐（Jack 选定后放 audio/bgm_main.ogg；缺文件就没有音乐）

func room_ambience(id: String) -> void:
	## 每个房间自己的环境底噪，不共用（来源见 design/sound_inventory.md）
	match id:
		"pod_in":
			if intro_running:
				return                       # 开场由 start() 自己安排
			G.ambience("amb_pod", -22.0)     # 舱壳里：闷住的灯管声 + 设备冷却的咔哒
		"lab":
			G.ambience("sfx_red_hum", -14.0) # 实验舱：头顶的灯管嗡声
		"obs":
			G.ambience("amb_obs", -6.0)      # 观察室：隔着玻璃听实验舱的灯管
		"corridor":
			G.ambience("amb_corridor", -10.0) # 走廊：滴水回声
		"power":
			G.ambience("amb_power", -24.0)   # 配电间：变压器 50Hz 嗡声
		"flash", "cu_refl":
			G.ambience("", 0.0)              # 闪回里突然安静
		"dorm":
			# 白噪音机在放雨声；M-06 之后雨声停了，只剩隔墙的楼体嗡声
			if not G.S.frags.has("M-06"):
				G.ambience("sfx_rain_noise", -12.0)
			else:
				G.ambience("amb_dorm_still", -20.0)
		_:
			pass                             # 特写画面沿用所在房间的底噪
	if G.S.get("out", false):
		G.bgm(BGM, -22.0)
	# 音乐：闪回里淡出；撕开铭牌后再进观察室（窗里的人影之前）先静下来
	var quiet: bool = id in ["flash", "cu_refl"] or (id == "obs" and G.S.peeled and not G.S.sil)
	G.music(not quiet, 1.0 if quiet else 3.0)

func door_sfx(from: String, to: String) -> Array:
	## 换房间的门声：每扇门不一样
	var pair := [from, to]
	pair.sort()
	match pair:
		["corridor", "lab"]:
			return ["sfx_door_slide", -4.0]  # 实验层主门，重型滑门
		["lab", "obs"]:
			return ["sfx_door_iron", -2.0]   # 观察室的铁推门
		["corridor", "dorm"]:
			if to == "dorm":
				return ["sfx_door_dorm", -6.0]   # 插销在门外：先拔插销再推门
			return ["sfx_door_iron", -4.0]
		["corridor", "power"]:
			return ["sfx_door_power", -2.0]  # 配电间门禁铁门，更沉
	return []

func fragment_sfx(id: String) -> Array:
	## 碎片进入音：只用画面里本来就有的声音；没有的就安静进入
	match id:
		"M-01":
			return ["sfx_frag_m01", 0.0]     # 头顶的灯一格一格掠过
		"M-04":
			return ["sfx_frag_m04", -8.0]    # 楼道口外下着雨
		"M-06":
			return ["sfx_frag_m06", -8.0]    # 白噪音机的雨变成码头的雨
	return []

func room_back(id: String) -> String:
	return ROOMS[id].back if ROOMS.has(id) else ""

func save_room(id: String) -> String:
	match id:
		"flash", "cu_refl": return "dorm"
		"cu_plate": return "lab"
	return id

# ================================================================ 热区

func spots(room: String) -> Dictionary:
	var out := {}
	for id in ROOMS[room].spots:
		if room == "pod_in" and id == "lever" and G.S.wrist < 1:
			continue
		out[id] = ROOMS[room].spots[id]
	return out

func hotspot_at(room: String, pos: Vector2) -> String:
	var sp := spots(room)
	for id in sp:
		if sp[id].has_point(pos):
			return id
	return ""

func hotspot_center(room: String, id: String):
	if not ROOMS.has(room) or not ROOMS[room].spots.has(id):
		return null
	return ROOMS[room].spots[id].get_center()

func visible_spots(room: String) -> Array:
	return spots(room).values()

func is_hold(room: String, id: String) -> bool:
	return room == "obs" and id == "monitor" and G.fog_enabled

func is_drag(room: String, id: String) -> bool:
	return (room == "pod_in" and id == "lever") or (room == "cu_plate" and id == "label")

# ================================================================ 序章

# 冷开场（S1 最简占位：黑屏字幕 + “07号，放松” + 闷响 + 黑屏；完整演出留到 S3）。不出现百分比，不出现“转录”。
const INTRO := [
	["（轮子压过地面的声音。有人在呼吸，很近。）", ""],     # T-OP-01
	["“07号，放松。”", "vo_relax"],                       # T-OP-06（语音；缺配音文件时静音，只显示字幕）
	["（一声闷响。所有声音同时断了。）", "sfx_thump_far"],   # T-OP-16
]

func start() -> void:
	intro_running = true
	G.goto("pod_in", false)
	G.block(true)
	G.overlay = {"kind": "intro", "target": ""}
	G.set_hud(false)
	G.ev("A00")
	var r: ColorRect = G._ov_panel(Color(0, 0, 0, 1))
	if not G.fast:
		G.ambience("sfx_ventilator", -8.0)
	var y := 330
	for it in INTRO:
		if it[1] != "" and not G.fast:
			if it[1] == "sfx_thump_far":
				G.ambience("", 0.0)
			G.sfx(it[1], -2.0)
		var lab: Label = G.make_label(it[0], Vector2(0, y), Vector2(1920, 70), 44 if it[0].begins_with("（") else 52, Color(0.75, 0.8, 0.78))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r.add_child(lab)
		y += 110
		if not G.fast:
			await G.wait(2.0)
	if not G.fast:
		await G.wait(0.6)
		for c in r.get_children():
			c.queue_free()
		await G.wait(2.5)
		r.add_child(G.make_btn("点击", Rect2(810, 480, 300, 120), func(): _after_intro(), 48))
		G.block(false)
	else:
		G.block(false)
		await _after_intro()

func _after_intro() -> void:
	intro_running = false
	G.clear_overlay(); G.overlay = null
	G.goto("pod_in")
	# A00：冷开场本身就是 M-01（现场版），进记忆墙，之后可无限回听
	if not G.S.frags.has("M-01"):
		G.S.frags.append("M-01")
	G.set_wall_btn(true)
	G.set_wall_new(true)
	await G.says(["（嗡——是灯管镇流器的声音。远处有水在滴。）", "……我叫什么？"])   # T-PR-01、T-PR-02
	G.save_game()

# ================================================================ 进房间

func on_enter(room: String) -> void:
	G.set_blur(0.0 if G.S.glasses else BLUR)
	match room:
		"pod_in":
			G.patch_rect(Rect2(0, 0, 1920, 1080), Color(0.25, 0.0, 0.0, 0.12))
		"lab":
			_plate_patch(Vector2(848, 778), 34)
		"cu_plate":
			G.S.plate_n += 1
			if G.S.plate_n == 1:
				_plate_first()
			elif not G.S.peeled:
				_plate_again()
			if G.S.peeled:
				G.patch_sprite("res://art/cu/cu_nameplate_peeled", Vector2.ZERO)
				G.patch_label("纪　衡", Vector2(765, 450), 130, Color(0.62, 0.64, 0.62, 0.85))
			else:
				G.patch_label("林　霁", Vector2(720, 430), 130, Color(0.12, 0.12, 0.14, 0.9))
		"obs":
			G.patch_label("受试者07", Vector2(385, 262), 30, Color(0.12, 0.14, 0.32))
			G.patch_label("纪衡", Vector2(120, 492), 34, Color(0.2, 0.2, 0.25))
			G.patch_rect(Rect2(112, 515, 90, 5), Color(0.6, 0.1, 0.1))
		"corridor":
			if G.S.power:
				G.patch_sprite("res://art/bg/bg_corridor_power", Vector2.ZERO)   # 恢复供电：灯亮了，大门指示灯变绿
		"flash":
			guard_turned = false
			G.set_blur(1.2)
			if G.S.flash_n == 0 and not G.S.frags.has("M-03"):
				G.S.frags.append("M-03")    # A13：M-03
				G.set_wall_btn(false)
				_flash_intro()
		"cu_refl":
			G.set_blur(0.6)
			G.S.saw_code = true            # A13：知道物品柜密码
			_refl_grid()

func _plate_first() -> void:
	# A02：第一次看铭牌 → M-0A
	await G.wait(0.1)
	await G.say("铭牌上贴着一张纸签，手写的：林霁。")          # T-LAB-03
	await G.fragment("M-0A", FRAGS["M-0A"].img, FRAGS["M-0A"].lines, ["林霁……", "是我吗？"])   # T-LAB-04
	G.ev("A02")

func _plate_again() -> void:
	await G.wait(0.1)
	await G.say("纸签是新贴的，胶还没干透。标签的边翘起来了。")   # T-LAB-05（漏撕兜底）

func _plate_patch(pos: Vector2, fs: int) -> void:
	if G.S.peeled:
		G.patch_label("纪衡", pos + Vector2(20, 0), fs, Color(0.2, 0.2, 0.22))
	else:
		G.patch_label("林霁", pos + Vector2(20, 0), fs, Color(0.15, 0.15, 0.15))

func _flash_intro() -> void:
	await G.wait(0.2)
	await G.says(["……灯是亮的。门开着。", "这是——两天前？"])
	G.toast("记忆墙上多了一张碎片")

# 倒影：左右镜像的键盘，护卫依次按下四个键（不显示数字）
const REFL_SEQ := [0, 6, 2, 8]   # 镜像格子：3、9、1、7 的倒影位置
func _refl_grid() -> void:
	# 倒影图是左右镜像的柜门键盘；高亮按画面里的位置（3 列 × 4 行）
	var cells := []
	var xs := [806, 921, 1047]
	var ys := [299, 425, 563, 677]
	for i in 12:
		var r := Rect2(xs[i % 3] - 50, ys[i / 3] - 50, 100, 100)
		cells.append(G.patch_rect(r, Color(1, 0.95, 0.8, 0.0)))
	if refl_running:
		return
	refl_running = true
	while G.room == "cu_refl" and not G.fast:
		for k in REFL_SEQ:
			if G.room != "cu_refl":
				break
			var c: ColorRect = cells[k]
			if not is_instance_valid(c):
				break
			c.color = Color(1, 0.95, 0.8, 0.55)
			await G.get_tree().create_timer(0.55).timeout
			if is_instance_valid(c):
				c.color = Color(1, 0.95, 0.8, 0.0)
			await G.get_tree().create_timer(0.25).timeout
		await G.get_tree().create_timer(1.4).timeout
	refl_running = false

# ================================================================ 点击

func on_tap(room: String, id: String) -> void:
	match [room, id]:
		# ---------------- 序章：舱内
		["pod_in", "wrist"]:
			if G.S.left_free:
				await G.say("左手松开了。")
			elif G.S.wrist == 0:
				G.S.wrist = 1
				G.sfx("sfx_tongue_stuck", -4.0)            # 机械扣卡住的金属声
				G.nudge()                                   # 拽了一下，扣件晃了晃，没开
				await G.say("起不来。手腕被绑着。")             # T-PR-05
				await G.say("左边是机械扣，卡死了。旁边有根拉杆。")   # T-PR-06
				G.glint(ROOMS["pod_in"].spots["lever"])
			else:
				G.S.wrist = 2
				clue("C-002")
				await G.say("勒痕很深，一圈压着一圈。不是今天才有的。")   # T-PR-07
		["pod_in", "rwrist"]:
			if not G.S.left_free:
				G.sfx("sfx_tongue_stuck", -6.0)
				G.nudge()
				await G.say("够不着。右手被扣得死死的。")     # T-PR-09
			elif not G.S.out:
				# A01 后半：左手解开右腕钩扣（F-029b：只用动作，不配台词）
				G.block(true)
				G.S.out = true
				clue("C-002")
				G.sfx("sfx_buckle_clink", -2.0)
				await G.wait(0.5)
				G.block(false)
				G.ev("A01")
				await G.say("腿是软的。")                       # T-PR-11
				G.goto("lab")
				G.toast("第一章　B3 实验层")
		["pod_in", "terminal"]:
			await G.say("远处有一台终端。屏幕是黑的。")
		["pod_in", "lever"]:
			await G.say("释放杆。往下拉。")
		# ---------------- 实验舱室
		["lab", "pod"]:
			await G.say("我刚才就躺在这里面。")                  # T-LAB-01
		["lab", "plate"]:
			G.goto("cu_plate")
		["lab", "terminal"]:
			await _terminal()
		["lab", "door_obs"]:
			if G.S.obs_open:
				G.goto("obs")
			else:
				await G.say("门把手不动。门上的小窗里，是另一个房间。")   # T-LAB-31
		["lab", "door_cor"]:
			if G.S.cor_open:
				G.goto("corridor")
			else:
				await G.say("锁着。门边有个刷卡器，指示灯还亮着。")   # T-LAB-33
		["cu_plate", "label"]:
			if G.S.peeled:
				await G.says(["纪衡……是刻上去的。", "林霁，是后来贴上去的。"])   # T-LAB-09 v2
			else:
				await G.say("纸签是新贴的，胶还没干透。标签的边翘起来了。")   # T-LAB-05
		# ---------------- 观察室
		["obs", "log"]:
			clue("C-011")
			after_doc = ["他们走了。实验还开着，他们就走了。"] if not G.S.c.has("log_seen") else []
			G.S.c["log_seen"] = true
			G.show_doc("实验日志", ["22:00　对齐程序启动（自动模式）", "23:44　人员撤离", "23:47　供电异常"])
		["obs", "board"]:
			clue("C-019"); clue("C-01A")
			after_doc = ["07……", "……我拒绝过。"] if not G.S.c.has("board_seen") else []
			G.S.c["board_seen"] = true
			G.show_doc("白板", ["受试者 07", "（一条往上爬的曲线：对齐度）", "角落里一个名字，被划掉了：纪衡",
				"夹着一页《受试者异常记录》：", "第2天　07拒绝服药，护卫两人协助强制给药。"])
		["obs", "chair"]:
			if not G.S.card:
				G.S.card = true
				G.give("keycard")
				await G.says(["椅子下面有一张门卡。挂绳断了。", "有人走得很急。"])
			else:
				await G.say("一把被推开的椅子。")
		["obs", "window"]:
			if G.S.peeled and not G.S.sil:
				G.S.sil = true
				G.bus_fade("Amb", -40.0, 0.1)               # 人影出现：底噪一下子没了
				G.block(true)
				var s = G.patch_sprite("res://art/bg/bg_obs_sil", Vector2.ZERO)
				await G.wait(0.4)
				G.block(false)
				await G.say("……舱里有人。")
				if is_instance_valid(s):
					s.queue_free()
				G.bus_fade("Amb", 0.0, 2.5)
				await G.says(["……空的。", "刚才那是——我躺着的样子？"])
				G.music(true, 4.0)
			else:
				await G.say("窗那边就是实验舱。")
		["obs", "monitor"]:
			if G.fog_enabled:
				if not G.S.c.has("fog_tip"):
					G.S.c["fog_tip"] = true
					await G.says(["屏幕上残留的画面在慢慢流动。", "（长按注视）"])
				else:
					await G.say("残留的画面还在流。")
			else:
				await G.say("屏幕上有些残影。看久了头疼。")
		# ---------------- 走廊
		["corridor", "dorm_door"]:
			if not G.S.met_door:
				G.S.met_door = true
				clue("C-013")
				await G.say("插销在门外面。")   # T-COR-02 v2
			G.goto("dorm")
		["corridor", "locker"]:
			if G.S.locker_open:
				await G.say("柜子空了。")
			else:
				G.open_keypad("locker", "个人物品柜　·　输入四位密码")
		["corridor", "power_door"]:
			if G.S.power_door:
				G.goto("power")
			else:
				await G.say("要刷卡。")
		["corridor", "gate"]:
			await _gate()
		# ---------------- 宿舍
		["dorm", "bed"]:
			if G.S.flash_n > 0:
				await G.say("床板背面的三道刻痕。……再看一次。")
			G.start_flashback("flash", FLASH_SECS)
		["dorm", "noise"]:
			if not G.S.frags.has("M-06"):
				await G.say("白噪音机，还在放雨声。")
				await G.fragment("M-06", FRAGS["M-06"].img, FRAGS["M-06"].lines, ["……雨声停了。"])
				room_ambience("dorm")
			else:
				await G.say("白噪音机不响了。")
		["dorm", "door"]:
			G.goto("corridor")
		["dorm", "matches"]:
			if not G.S.frags.has("M-05"):
				await G.say("一盒旧火柴。盒底贴着标签：对齐素材　道具3。")
				await G.fragment("M-05", FRAGS["M-05"].img, FRAGS["M-05"].lines, ["那不是我的手。我用右手。", "……对吧？"])
			else:
				await G.say("对齐素材，道具3。")
		["dorm", "medsheet"]:
			if G.S.glasses:
				clue("C-014")
			else:
				after_doc = ["小字看不清。要是有眼镜就好了。"]
			G.show_doc("给药单　受试者07", ["清思宁　每日两次　共四天", "1月11日 — 1月14日", "知情同意：＿＿＿＿＿（空白）"],
				["第2天　备注：B1预演", "第2天　服药：拒服，改为强制"], G.S.glasses)
		["dorm", "playlist"]:
			clue("C-018")
			G.S.playlist_n += 1
			after_doc = ["四天。我在这里四天。"] if G.S.playlist_n == 1 else (["苏婉是谁？"] if G.S.playlist_n == 2 else [])
			G.show_doc("对齐素材播放表　受试者07", ["素材提供：纪先生办公室",
				"第1天　苏婉照片（缩略图）　访谈：渡口街17号的童年", "第2天　家庭录像　访谈：码头",
				"第3天　上午 家庭录像　　下午 ——（空了一段）", "第4天　苏婉照片　访谈：渡口街17号的童年"])
		# ---------------- 闪回（D-2）
		["flash", "reflection"]:
			G.goto("cu_refl", false)
		["flash", "bed"]:
			await G.says(["我在床板背面刻下一道。用右手。", "第三道。"])
		["cu_refl", "keys"]:
			await G.say("柜门上的倒影。他按了四下。")
		# ---------------- 配电间
		["power", "manual"]:
			var small := ["各层门禁接 UPS，断电时保持锁闭。", "（旁边有人用笔写了一句：保密优先）",
				"B3 大门由实验层独立电池供电。电池耗尽时：", "① 断开“实验层电池总闸”", "② 合上“备用发电机支路-B3”", "③ 按“门禁复位”",
				"接线图（从左到右）：1 照明-B3　2 实验层电池组　3 通风-B3", "4 备用发电机 → B2 层　5 备用发电机 → B3 大门　⊙ 复位"]
			if G.S.glasses:
				clue("C-012")
			else:
				after_doc = ["字太小了。我得找到眼镜。"]
			G.show_doc("设施手册　·　供电", [], small, G.S.glasses)
		["power", "panel"]:
			if G.S.power:
				await G.say("发电机支路在走。别再碰了。")
			elif not G.S.c.has("C-012"):
				await G.say("标签掉了一半。乱扳会出事……先找找有没有说明。")
			else:
				G.open_breaker(G.S.breaker, BREAKER_LABELS)

func _gate() -> void:
	if not G.S.power:
		await G.say("大门的指示灯是黑的。没电。")                # T-COR-14
	elif not G.S.locked.has("G1"):
		await G.says(["门有电了。", "出去之前，我得先弄清楚，我到底知道些什么。"])   # T-COR-15 v2
	else:
		for n in QUIZ_NEED:
			if not has_clue(n):
				await G.says(["出去之前，我得先弄清楚。", "……还有些事我没看明白。"])
				return
		G.open_quiz(QUIZ)

# ================================================================ 拖动 / 长按

func on_drag(room: String, id: String, d: Vector2) -> void:
	if room == "pod_in" and id == "lever" and d.y >= 0.0 and G.S.wrist >= 1 and not G.S.left_free and G.S.frags.has("M-01"):
		# A01 前半：释放杆松开左腕
		G.block(true)
		G.S.left_free = true
		G.sfx("sfx_lever")
		await G.wait(0.3)
		G.sfx("sfx_cuff_open", -2.0)                    # 咔——机械扣弹开
		G.nudge()
		G.block(false)
		await G.say("——松了。")                          # T-PR-08
	elif room == "cu_plate" and id == "label" and not G.S.peeled and G.S.frags.has("M-0A") and d.x > 0.0:
		# A17 撕开铭牌（要先看过铭牌 M-0A；向右拖）
		G.S.peeled = true
		G.sfx("sfx_tape_peel")
		clue("C-010")
		G.goto("cu_plate", false)
		await G.say("下面还有字。刻在金属上的。")            # T-LAB-06
		await G.fragment("M-12", FRAGS["M-12"].img, FRAGS["M-12"].lines, ["……那不是我的声音。", "那个孩子，我不认识他。"])   # T-LAB-08
		G.ev("A17")

func on_hold_start(room: String, id: String) -> void:
	if room == "obs" and id == "monitor" and G.fog_enabled:
		fog_fx = {}
		G.fog_holding = true
		G.ambience("sfx_fog_drone", -8.0)       # 雾视：低频压过底噪

func on_hold_end(room: String, id: String) -> void:
	G.fog_holding = false
	room_ambience(G.room)
	if room != "obs" or fog_fx.has("full"):
		return
	var lines := []
	if fog_fx.has("c019b") and not G.S.c.has("c019b_said"):
		G.S.c["c019b_said"] = true
		lines.append("我见过这行字。他们推我经过这里的时候。")
	if G.S.fog_n == 0:
		lines.append("刚才那是什么？")
	G.S.fog_n += 1
	await G.says(lines)

func on_fog(v: float) -> void:
	if G.room != "obs":
		return
	if v > 0.25 and not fog_fx.has("c019b"):
		fog_fx["c019b"] = true
		clue("C-019b")    # A18 雾视（可选）
		var l = G.patch_label("07　对齐度 0.91　可执行", Vector2(90, 150), 40, Color(0.55, 0.12, 0.12, 0.9))
		l.name = "fog_c019b"
	if v > 0.45 and not fog_fx.has("river"):
		fog_fx["river"] = true
		var r = G.patch_sprite("res://art/sp/sp_obs_river", Vector2(700, 90))
		if r.texture == null:
			r.queue_free()
			G.patch_rect(Rect2(720, 100, 1110, 460), Color(0.03, 0.06, 0.11, 0.88))
			G.patch_label("（窗外是夜里的江面）", Vector2(1080, 300), 36, Color(0.5, 0.6, 0.7))
	if v > 0.65 and not fog_fx.has("hand") and G.S.frags.has("M-05"):
		fog_fx["hand"] = true
		_flash_hand()

func _flash_hand() -> void:
	var tr = G.patch_sprite("res://art/fr/fr_m05", Vector2(0, 0))
	tr.modulate = Color(1, 1, 1, 0.55)
	await G.wait(0.25)
	if is_instance_valid(tr):
		tr.queue_free()

func on_fog_full() -> void:
	# 雾值满：短暂失神，醒在实验舱室，不丢道具
	fog_fx["full"] = true
	G.block(true)
	G.fog = 0.0
	await G.wait(0.6)
	G.goto("lab")
	G.block(false)
	await G.says(["……", "我怎么回到这里了？", "东西都还在。"])

func on_fog_gone() -> void:
	if G.room == "obs" and not fog_fx.is_empty():
		fog_fx = {}
		G.clear_patches()
		on_enter("obs")

# ================================================================ 闪回

func on_flash_tick(left: float) -> void:
	if left < 6.0 and not guard_turned and G.room == "flash":
		guard_turned = true
		G.patch_sprite("res://art/bg/bg_dorm_d2_turn", Vector2.ZERO)   # 护卫转过头来

func on_flash_end() -> void:
	var first: bool = G.S.flash_n == 0
	G.S.flash_n += 1
	G.goto("dorm")
	var lines := ["……回来了。"]
	if first:
		lines += ["床板背面——", "三道刻痕。"]
	if guard_turned:
		lines.append("他看见我了吗？")
	await G.says(lines)

# ================================================================ 道具

func use_item(room: String, item: String, target: String) -> bool:
	if room == "lab" and target == "door_cor" and item == "keycard":
		# A04 刷开右门，进走廊
		G.S.cor_open = true
		G.sfx("sfx_card_ok")
		G.ev("A04")
		await G.say("滴。绿了。")                        # T-LAB-34
		G.goto("corridor")
		return true
	if room == "lab" and target == "terminal" and item == "badge":
		await _compare()
		return true
	if room == "corridor" and target == "power_door" and item == "keycard":
		# A1A
		G.S.power_door = true
		G.sfx("sfx_card_ok")
		await G.say("嘀。门开了。")
		G.goto("power")
		return true
	return false

func combine(a: String, b: String) -> bool:
	return false

func on_item_view(id: String) -> void:
	match id:
		"glasses":
			if not G.S.glasses:
				G.S.glasses = true
				G.take("glasses")
				G.set_blur(0.0)
				await G.says(["……", "清楚了。"])
				G.save_game()
		"phone":
			G.open_phone([["memo", "备忘录"], ["voice", "语音"], ["sms", "短信"], ["photo", "相册"], ["weather", "天气"]],
				"1月16日　00:43　　电量 12%　　无信号")
		"keys":
			if not G.S.frags.has("M-04"):
				await G.say("钥匙串。圆门禁扣上印着：南岸江景小区。")
				await G.fragment("M-04", FRAGS["M-04"].img, FRAGS["M-04"].lines, ["……"])
			else:
				await G.say("南岸江景小区。我家。")
		"badge":
			await G.says(["明识认知实验室　林霁　交互设计组　工号 MS-2186", "照片上的人，眉尾有颗小痣。" if G.S.glasses else "林霁。照片上的人戴着眼镜，在笑。"])   # T-LCK-04/05/06
		"keycard":
			await G.say("实验员门卡。")

# ================================================================ 面板

func on_panel(room: String, target: String, kind: String, answer: String) -> void:
	match kind:
		"keypad":
			if answer == LOCKER_CODE:
				# A14
				G.S.locker_open = true
				G.close_ui()
				G.sfx("sfx_locker_open")
				for it in ["phone", "glasses", "keys", "badge"]:
					G.give(it)
				clue("C-015")
				var look = G.patch_sprite("res://art/cu/cu_locker_open", Vector2.ZERO)
				await G.says(["咔哒。", "手机、眼镜、钥匙串……工牌。", "是我的东西。"])
				if is_instance_valid(look):
					look.queue_free()
			else:
				G.S.wrong_code += 1
				if G.S.wrong_code >= 2 and G.S.saw_code and not G.S.c.has("mirror_tip"):
					G.S.c["mirror_tip"] = true
					await G.says(["不对。", "……等等。我看到的是倒影。"])
				else:
					await G.say("不对。")
		"phone":
			match answer:
				"memo":
					clue("C-016")
					G.phone_show("8月14日\nv2.3.1 / v2.3.1b　帧数不对，多了 3 帧。\n\n8月14日\n许言说别再查了。")
				"voice":
					clue("C-017")
					if not G.S.frags.has("M-02"):
						G.close_ui()
						await G.fragment("M-02", FRAGS["M-02"].img, FRAGS["M-02"].lines, ["……妈。"])
					else:
						G.phone_show("妈妈　1月11日 20:16\n“霁霁，周末回来吃饭吗？”")
				"sms":
					G.S.c["sms"] = true
					G.phone_show("【快递】1月10日\n您的包裹已放入 南岸江景小区 3 栋快递柜。")
				"photo":
					G.S.c["photo"] = true
					G.phone_show("相册\n妈妈在厨房，系着那条格子围裙。")
				"weather":
					G.S.c["weather"] = true
					G.phone_show("天气 · 江城\n1月11日 夜间　大雾黄色预警")
		"breaker":
			await _breaker(answer)
		"terminal":
			await _terminal_input(answer)
		"quiz":
			if answer == QUIZ_ANS:
				# A1E 复原1 → A1F 打开 B3 大门
				G.S.r1 = true
				G.close_ui()
				G.block(true)
				await G.wait(0.3)
				G.block(false)
				G.ev("A1E")
				await G.says(["这具身体是林霁。", "07，是我。"])            # T-RES-03 v2
				await G.says(["门开了。", "工牌上的人是我。", "可那个孩子喊的是爷爷。", "……为什么我记得他的声音？"])   # T-END-01..04 v2
				G.end_game()
				G.show_end(["第一章　完", "（S1 试玩版到这里结束）"])
			else:
				G.quiz_msg("有些地方不对。")
				G.cnt("quiz_wrong")

func _breaker(a: String) -> void:
	var st: Array = G.S.breaker
	var step: int = G.S.bstep
	if step < BREAKER_SEQ.size() and a == BREAKER_SEQ[step]:
		G.sfx("sfx_breaker" if a.begins_with("Q") else "sfx_reset")
		if a.begins_with("Q"):
			var i := int(a.substr(1)) - 1
			st[i] = not st[i]
		G.S.bstep = step + 1
		if G.S.bstep == BREAKER_SEQ.size():
			# A1C B3 大门有电
			G.S.power = true
			G.close_ui()
			G.sfx("sfx_relay_unlock")
			await G.says(["……嗡。", "走廊那头，好像有什么亮了。"])
			return
		G.open_breaker(st, BREAKER_LABELS)
	else:
		G.sfx("sfx_breaker_trip")
		G.S.breaker = BREAKER_INIT.duplicate()
		G.S.bstep = 0
		G.open_breaker(G.S.breaker, BREAKER_LABELS)
		await G.say("啪——跳闸了。面板全弹回了原位。")

func on_overlay_closed(kind: String) -> void:
	if kind == "doc" and after_doc.size() > 0:
		var l := after_doc
		after_doc = []
		await G.says(l)

# ================================================================ 记忆墙

# 记忆墙的栏目名：拿到相应证据之前不公开（免得墙本身泄露答案）
func band_label(code: String) -> String:
	var taken: bool = G.S.frags.has("M-04")                 # 看到楼道口那辆车：知道自己是被带走的
	match code:
		"T2":
			return "在明识时" if has_clue("C-015") else "工作那几年"
		"T3":
			if not taken:
				return "（还不清楚）"
			return "辞职后\n被带走前" if has_clue("C-024") else "被带走前"
		"T4":
			if not taken:
				return "（还不清楚）"
			return "被带走后\n的四天" if (has_clue("C-014") or has_clue("C-018")) else "被带走后"
	for b in WALL_BANDS:
		if b[0] == code:
			return b[1]
	return code

func owner_label(code: String) -> String:
	for o in WALL_OWNERS:
		if o[0] == code:
			return o[1]
	return code

func frag_info(m: String) -> Dictionary:
	var f: Dictionary = FRAGS[m]
	var g: Dictionary = GROUPS[f.group]
	var got := 0
	for x in g.members:
		if G.S.frags.has(x):
			got += 1
	var gl: String = g.label
	var miss: int = g.members.size() - got
	if miss == 1 and f.group == "G1":
		gl += "（还差一张）"                 # T-WALL-04（组一缺 M-0A）
	elif miss > 1:
		gl += "（还缺碎片）"
	return {"name": f.name, "group": f.group, "group_label": gl}

func check_group(gid: String) -> String:
	var g: Dictionary = GROUPS[gid]
	var miss := 0
	for m in g.members:
		if not G.S.frags.has(m):
			miss += 1
	if miss == 1 and gid == "G1":
		return "已放置。这一组还差一张。"
	elif miss > 1:
		return "已放置。这一组还有碎片没找到，找齐后再一起核对。"
	var wrong := 0
	for m in g.members:
		if not G.S.wall.has(m):
			return ""
		if G.S.wall[m] != FRAGS[m].ans:
			wrong += 1
	if wrong == 0:
		for e in g.evidence:
			if not has_clue(e):
				return "还缺能证明它们的东西。"            # T-WALL-03
		G.S.locked.append(gid)
		G.save_game()
		return g.lock
	elif wrong <= 2:
		return "有些地方不对。"
	return "……还拼不起来。"

func replay_fragment(m: String) -> void:
	if m == "M-01":
		G.cnt("m01_replay")                      # 试玩记录：回听“07号，放松”
		G.sfx("vo_relax", -2.0)
	await G.fragment(m, FRAGS[m].img, FRAGS[m].lines, [], true)

# ================================================================ 终端（A03 / A05 / A06）

func _terminal() -> void:
	match int(G.S.term):
		0:
			G.S.face_n += 1
			if G.S.glasses:
				await G.say("看清了。……这张脸，我说不上来熟不熟。")   # T-LAB-12
			elif G.S.face_n == 1:
				await G.says(["黑屏上有一张脸。糊的。", "我连自己的脸都看不清。"])   # T-LAB-10
			else:
				await G.say("它跟着我动。那就是我。")             # T-LAB-11
			_term_black()
		1:
			if G.S.term_wrong >= 3:
				await G.say("编号……刚才那个声音叫过我。")       # T-LAB-24（玩家点了才出，不自动弹）
			_term_session()
		_:
			if G.S.c.has("C-004"):
				await G.says(["这具身体是林霁。", "那我呢？"])     # T-LAB-14
			_term_black()

func _term_black() -> void:
	var opts := {"clear": G.S.glasses, "wake": int(G.S.term) == 0,
		"compare": G.S.glasses and G.has("badge"), "devlog": int(G.S.term) == 2}
	if int(G.S.term) == 2 and G.S.c.has("C-003"):
		opts["log_text"] = DEVLOG
	G.open_terminal("black", opts)

func _term_session() -> void:
	G.open_terminal("session", {"reasons": TERM_REASONS})

func _terminal_input(a: String) -> void:
	match a:
		"wake":
			G.close_ui()
			G.S.term = 1
			clue("C-001")
			G.sfx("sfx_term_hum", -6.0)
			await G.say("还有一点电。")                      # T-LAB-15
			_term_session()
			G.ev("C-001")
			G.save_game()
		"compare":
			await _compare()
		"devlog":
			if not G.S.glasses:
				G.close_ui()
				await G.say("屏幕底下还留着一排小字。看不清。")   # T-LAB-27
				return
			# A06（可选）：戴眼镜读设备日志——“转录”二字第一次出现
			var first: bool = not G.S.c.has("C-003")
			clue("C-003")
			G.cnt("devlog")
			G.close_ui()
			_term_black()
			if first:
				G.ev("A06")
				await G.wait(0.1)
				await G.says(["转录。把什么，转到什么里？", "J-01 是谁？"])   # T-LAB-29
		_:
			# 核对会话信息：编号 + 中断原因
			var parts := a.split("|")
			var id_ok: bool = parts.size() == 2 and parts[0].is_valid_int() and int(parts[0]) == int(TERM_ID)
			var rs_ok: bool = parts.size() == 2 and parts[1] == TERM_REASON
			if id_ok and rs_ok:
				# A03 完成：会话结束，观察室门释放
				G.S.term = 2
				G.S.obs_open = true
				G.ev("A03")
				G.sfx("sfx_relay_unlock", -2.0)
				await G.term_done(["会话已结束", "舱室内门已释放"])   # T-LAB-25
				G.close_ui()
				await G.says(["07。", "它认了。"])             # T-LAB-26
				G.save_game()
				return
			var msgs := []
			if not id_ok:
				msgs.append("受试者编号与会话不符")              # T-LAB-22
				G.cnt("term_wrong_id")
			if not rs_ok:
				msgs.append("中断原因与设备记录不符")            # T-LAB-23
				G.cnt("term_wrong_reason")
			G.S.term_wrong += 1
			G.sfx("sfx_breaker_trip", -14.0)
			G.term_msg("\n".join(msgs))

func _compare() -> void:
	# A05：戴眼镜，拿工牌照片对照终端黑屏里的脸 → C-004
	if not G.S.glasses:
		G.close_ui()
		await G.say("看不清。屏幕上的脸是糊的。")
		return
	if not G.has("badge") or not has_clue("C-015"):
		return
	G.close_ui()
	G.show_compare()
	var first: bool = not G.S.c.has("C-004")
	clue("C-004")
	G.cnt("compare")
	if first:
		G.ev("A05")
	await G.says(["眉骨，鼻梁，左边眉尾那颗小痣。", "是同一个人。"])   # T-LAB-13
	G.save_game()
