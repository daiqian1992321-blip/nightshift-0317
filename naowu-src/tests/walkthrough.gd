extends SceneTree
## 《脑雾》S1 自动通关测试（身份线、门槛、证据依赖）：两条完整通关路径 + 错误操作 + 存档读档。
## 路径一（雾视关）：跳过可选 A06；铭牌不撕、照片不对照一路走到大门，验证复原不了，再补上。
## 路径二（雾视开）：按自然顺序全做，含 A06 设备日志、A18 雾视。
## GATES 是测试里的门槛条件，必须和 design/p0_data.py 的 ACTIONS 逐条一致（tools/check_gates.py 核对并出对照表）。
## 运行：godot --headless --path . -s tests/walkthrough.gd -- --test

var G
var C
var passed := 0
var failed := 0
var log_lines: Array = []

# ---- 门槛条件（与 p0_data.py ACTIONS 第一章及序章逐条一致；锁组动作含 FRAG_EVID 的决定性证据）
const GATES := {
	"A00": [],
	"A01": ["M-01"],
	"A02": ["S:出舱"],
	"A17": ["M-0A"],
	"A03": ["S:出舱", "M-01"],
	"A10": ["S:观察室门开"],
	"A11": ["S:观察室门开"],
	"A04": ["I:实验员门卡"],
	"A12": ["S:走廊"],
	"A19": ["S:走廊"],
	"A13": ["C-013"],
	"A14": ["K:物品柜密码"],
	"A15": ["I:手机"],
	"A16": ["I:钥匙串"],
	"A05": ["I:眼镜", "C-015", "S:出舱"],
	"A06": ["I:眼镜", "C-001"],
	"A18": ["S:观察室门开"],
	"A1A": ["I:实验员门卡", "S:走廊"],
	"A1B": ["S:配电间", "I:眼镜"],
	"A1C": ["C-012"],
	"A1D": ["M-0A", "M-01", "M-02", "M-03", "M-04", "C-015", "C-004", "C-019", "C-010", "C-017", "C-013", "C-014"],
	"A1E": ["G:G1", "M-01", "C-010", "C-019", "C-014", "C-018", "C-01A", "C-015", "C-004"],
	"A1F": ["S:B3门有电", "R:1"],
}
var done_actions := {}

func have(tok: String) -> bool:
	match tok:
		"S:出舱": return G.S.out
		"S:观察室门开": return G.S.obs_open
		"S:走廊": return G.S.cor_open
		"S:配电间": return G.S.power_door
		"S:B3门有电": return G.S.power
		"I:实验员门卡": return G.has("keycard")
		"I:手机": return G.has("phone")
		"I:钥匙串": return G.has("keys")
		"I:眼镜": return G.has("glasses") or G.S.glasses     # 戴上后眼镜离开背包
		"K:物品柜密码": return G.S.saw_code
		"G:G1": return G.S.locked.has("G1")
		"R:1": return G.S.r1
	return C.has_clue(tok)

func gate(aid: String, tag: String) -> void:
	## 做某个动作之前：它的门槛条件都已满足
	var miss := []
	for t in GATES[aid]:
		if not have(t):
			miss.append(t)
	ok(miss.is_empty(), tag + "%s 门槛满足 %s" % [aid, str(GATES[aid])] + ("" if miss.is_empty() else " 缺 " + str(miss)))
	done_actions[aid] = true

func no_word(w: String, what: String) -> void:
	var hit := ""
	for t in G.text_log:
		if w in String(t):
			hit = t
	ok(hit == "", what + ("" if hit == "" else "（出现在：" + hit + "）"))

func term(answer: String) -> void:
	await G.panel_submit("terminal", answer)
	await idle()

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	G.fast = true
	await run(false)
	await run(true)
	ok(done_actions.size() == GATES.size(), "GATES 里每个动作都在通关路径里走到过（%d/%d）" % [done_actions.size(), GATES.size()])
	await flash_realtime()
	for l in log_lines:
		print(l)
	print("RESULT %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1; log_lines.append("PASS " + what)
	else:
		failed += 1; log_lines.append("FAIL " + what + "  (room=%s inv=%s)" % [G.room, str(G.inv)])

func idle(frames := 3) -> void:
	for i in frames:
		await process_frame
	var n := 0
	while (G.saying or G.busy) and n < 3000:
		if G.saying:
			G.advanced.emit()
		await process_frame
		n += 1

func center(id: String) -> Vector2:
	var p = C.hotspot_center(G.room, id)
	if p == null:
		log_lines.append("FAIL no hotspot '%s' in room %s" % [id, G.room]); failed += 1
		return Vector2(-1, -1)
	return p

func tap(id: String) -> void:
	G.tap(center(id))
	await idle()
	if G.overlay != null and G.overlay.kind == "doc":
		G.close_ui()
		await idle()

func use(item: String, target: String) -> void:
	G.select(item)
	G.tap(center(target))
	await idle()

func drag(id: String, d: Vector2) -> void:
	await G.drag(id, d)
	await idle()

func panel(kind: String, answer: String) -> void:
	await G.panel_submit(kind, answer)
	await idle()

func back() -> void:
	G.go_back()
	await idle()

func _mb(pos: Vector2, pressed: bool, dev: int) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed; e.position = pos; e.global_position = pos; e.device = dev
	Input.parse_input_event(e)
	await process_frame

func real_tap(canvas_pos: Vector2) -> void:
	## 模拟真机：触摸按下/抬起（引擎自动生成一组模拟鼠标事件），随后浏览器再补发一组兼容鼠标事件
	var pos: Vector2 = G.get_viewport().get_final_transform() * (G.get_viewport().canvas_transform * canvas_pos)
	var t := InputEventScreenTouch.new(); t.position = pos; t.pressed = true
	Input.parse_input_event(t); await process_frame
	var r := InputEventScreenTouch.new(); r.position = pos; r.pressed = false
	Input.parse_input_event(r); await process_frame
	await _mb(pos, true, 32)
	await _mb(pos, false, 32)
	await idle()

func flash_realtime() -> void:
	## 闪回在真实时间里会自己结束（不靠测试代码手动收尾），中途进倒影特写再返回也一样
	G.delete_save()
	await G.new_game()
	await idle(10)
	G.goto("dorm")
	G.S.frags.append("M-03")
	G.fast = false
	G.start_flashback("flash", 1.5)
	await create_timer(0.3).timeout
	G.tap(C.hotspot_center("flash", "reflection"))
	await create_timer(0.3).timeout
	var was_refl: bool = G.room == "cu_refl"
	G.go_back()
	var t := Time.get_ticks_msec()
	while G.room != "dorm" and Time.get_ticks_msec() - t < 4000:
		await process_frame
	ok(was_refl and G.room == "dorm" and G.flash_left < 0.0, "闪回到时间自动结束，回到宿舍（中途看过倒影）")
	G.fast = true
	await idle()

func view(id: String) -> void:
	await G.view_item(id)
	await idle()

func run(fog: bool) -> void:
	var tag := "[雾视%s] " % ("开" if fog else "关")
	var natural := fog      # 雾视开这条走自然顺序（含 A06）；雾视关这条故意漏掉撕标签和对照照片
	G.fog_enabled = fog
	G.delete_save()
	await G.new_game()
	await idle(10)
	# ---------------- 序章
	gate("A00", tag)
	ok(G.room == "pod_in" and G.S.frags.has("M-01"), tag + "A00 冷开场后醒在舱内，M-01 进记忆墙")
	no_word("转录", tag + "冷开场里没有“转录”")
	var pct := false
	for t in G.text_log:
		if "%" in String(t) or "97" in String(t) or "98" in String(t) or "99" in String(t):
			pct = true
	ok(not pct, tag + "冷开场里没有百分比")
	ok("……我叫什么？" in G.text_log, tag + "醒来第一句独白是“……我叫什么？”")
	var early := ""
	for b in C.WALL_BANDS:
		early += C.band_label(b[0]) + " "
	ok(not ("四天" in early) and not ("被带走" in early) and not ("纪远山" in early) and not ("辞职" in early), tag + "开局记忆墙不泄露答案：" + early)
	ok(C.owner_label("L") == "属于我" and C.owner_label("J") == "可能不属于我" and C.owner_label("U") == "暂时无法判断", tag + "记忆墙纵轴：属于我 / 可能不属于我 / 暂时无法判断")
	if not fog:
		await real_tap(center("wrist"))
		ok(G.S.wrist == 1, "真实触摸能点到场景物件，且一次触摸只算一次点击")
		G.S.wrist = 0
	await tap("rwrist")
	ok(not G.S.out and "够不着。右手被扣得死死的。" in G.text_log, tag + "左腕没松时右腕钩扣够不着")
	await drag("lever", Vector2(0, 200))
	ok(not G.S.left_free, tag + "没看手腕前拉杆无效")
	await tap("wrist"); await tap("wrist")
	ok(G.S.c.has("C-002"), tag + "C-002 手腕勒痕")
	await drag("lever", Vector2(0, 200))
	ok(G.S.left_free and not G.S.out, tag + "A01 前半：释放杆松开左腕，还没出舱")
	var n_before: int = G.text_log.size()
	gate("A01", tag)
	await tap("rwrist")
	var said_on_hook: Array = []
	for x in G.text_log.slice(n_before, G.text_log.size()):
		if "。" in String(x) or "？" in String(x) or "！" in String(x):
			said_on_hook.append(x)     # 只看台词（场景贴字如铭牌“林霁”不算）
	ok(G.S.out and G.room == "lab", tag + "A01 后半：左手解开右腕钩扣，出舱到实验舱室")
	ok(said_on_hook == ["腿是软的。"], tag + "解右腕钩扣不配台词（之后只有“腿是软的。”）：" + str(said_on_hook))
	no_word("我叫林霁", tag + "出舱时不再说“我叫林霁”")
	# ---------------- 实验舱室：门
	await tap("door_obs")
	ok(G.room == "lab" and not G.S.obs_open, tag + "终端核对前观察室门锁着")
	await tap("door_cor")
	ok(G.room == "lab", tag + "没刷卡右门进不去")
	# ---------------- 终端 A03
	await tap("terminal")
	ok(G.overlay != null and G.overlay.kind == "terminal" and G.overlay.target == "black", tag + "终端未唤醒：先看到黑屏（反光的脸）")
	gate("A03", tag)
	await term("wake")
	ok(G.overlay != null and G.overlay.target == "session" and C.has_clue("C-001"), tag + "点琥珀色按钮唤醒，会话界面 C-001")
	ok("会话中断 · 进度 99%" in G.text_log and "主供电：离线\n备用供电：已接入\n会话退出方式：未正常结束" in G.text_log, tag + "会话界面：进度 99%（不写是什么的进度）+ 常显供电状态")
	no_word("转录", tag + "终端会话界面里没有“转录”")
	await term("03|供电中断")
	ok(G.S.term == 1 and G._term_msg.text == "受试者编号与会话不符", tag + "编号错：只提示“受试者编号与会话不符”")
	await term("07|人员终止")
	ok(G.S.term == 1 and G._term_msg.text == "中断原因与设备记录不符", tag + "原因错：只提示“中断原因与设备记录不符”")
	await term("09|程序完成")
	ok(G._term_msg.text == "受试者编号与会话不符\n中断原因与设备记录不符", tag + "两项都错：两条提示都给")
	ok(int(G.rec.n.get("term_wrong_id", 0)) == 2 and int(G.rec.n.get("term_wrong_reason", 0)) == 2, tag + "试玩记录：终端输错分编号 / 原因计数")
	G.close_ui(); await idle()
	await tap("terminal")
	ok("编号……刚才那个声音叫过我。" in G.text_log and G.overlay != null and G.overlay.target == "session", tag + "错 3 次后再点终端：兜底独白，会话不锁死")
	await term("07|供电中断")
	ok(G.S.term == 2 and G.S.obs_open and G.overlay == null, tag + "A03 正确：会话结束，舱室内门释放")
	ok("会话已结束\n舱室内门已释放" in G.text_log, tag + "显示“会话已结束 · 舱室内门已释放”")
	await tap("terminal")
	ok(G.overlay != null and G.overlay.target == "black", tag + "之后点终端只有黑屏（和设备日志）")
	G.close_ui(); await idle()
	no_word("转录", tag + "读设备日志之前，终端各界面都没有“转录”")
	# ---------------- 铭牌 A02 / A17
	await tap("plate")
	gate("A02", tag)
	ok(G.room == "cu_plate" and G.S.frags.has("M-0A"), tag + "A02 第一次看铭牌：M-0A")
	if natural:
		gate("A17", tag)
		await drag("label", Vector2(-300, 0))
		ok(not G.S.peeled, tag + "向左拖撕不开（要向右）")
		await drag("label", Vector2(300, 0))
		ok(G.S.peeled and C.has_clue("C-010") and G.S.frags.has("M-12"), tag + "A17 向右撕开标签：纪衡，M-12")
	await back()
	if not natural:
		await tap("plate")
		ok("纸签是新贴的，胶还没干透。标签的边翘起来了。" in G.text_log, tag + "看过没撕：再点铭牌，独白“标签的边翘起来了”")
		await back()
	# ---------------- 观察室
	await tap("door_obs")
	ok(G.room == "obs", tag + "观察室门开了")
	gate("A10", tag)
	await tap("log"); await tap("board")
	ok(C.has_clue("C-011") and C.has_clue("C-019") and C.has_clue("C-01A"), tag + "A10 日志/白板/异常记录")
	gate("A11", tag)
	await tap("chair")
	ok(G.has("keycard"), tag + "A11 实验员门卡")
	if fog:
		gate("A18", tag)
		await tap("monitor")
		C.on_hold_start("obs", "monitor")
		var n := 0
		while not C.has_clue("C-019b") and n < 2000:
			await process_frame; n += 1
		C.on_hold_end("obs", "monitor")
		await idle()
		ok(C.has_clue("C-019b"), tag + "A18 雾视里看到 C-019b")
		n = 0
		while G.fog > 0.0 and n < 2000:
			await process_frame; n += 1
		C.on_hold_start("obs", "monitor")
		n = 0
		while G.room == "obs" and n < 3000:
			await process_frame; n += 1
		await idle(5)
		ok(G.room == "lab" and G.has("keycard"), tag + "雾值满失神，醒在实验舱室，不丢道具")
	else:
		C.on_hold_start("obs", "monitor")
		await idle(10)
		ok(not G.fog_holding and not C.has_clue("C-019b"), tag + "雾视关闭时监视器不能注视")
		await back()
	ok(G.room == "lab", tag + "回到实验舱室")
	if natural:
		await tap("door_obs"); await tap("window")
		ok(G.S.sil, tag + "撕开铭牌后观察窗里的人影")
		await back()
	# ---------------- 右门 A04
	await tap("door_cor")
	ok(G.room == "lab", tag + "门卡在背包里但没拿在手上：右门不开")
	gate("A04", tag)
	await use("keycard", "door_cor")
	ok(G.room == "corridor" and G.S.cor_open, tag + "A04 手持门卡刷开右门，进走廊")
	await back()
	await tap("door_cor")
	ok(G.room == "corridor", tag + "刷过卡后右门直接能走")
	await tap("power_door")
	ok(G.room == "corridor" and not G.S.power_door, tag + "没刷卡进不了配电间")
	await tap("gate")
	ok(G.overlay == null and not G.S.r1, tag + "没电时大门不开")
	await tap("locker")
	await panel("keypad", "1739")
	ok(not G.S.locker_open, tag + "照倒影直读的错码 1739 打不开")
	G.close_ui(); await idle()
	# ---------------- 宿舍
	gate("A12", tag)
	await tap("dorm_door")
	ok(G.room == "dorm" and C.has_clue("C-013"), tag + "A12 插销在门外，进入宿舍")
	await tap("medsheet")
	ok(not C.has_clue("C-014"), tag + "没戴眼镜读不到给药单小字")
	await tap("playlist")
	ok(C.has_clue("C-018"), tag + "C-018 播放表")
	gate("A19", tag)
	await tap("matches"); await tap("noise")
	ok(G.S.frags.has("M-05") and G.S.frags.has("M-06"), tag + "A19 M-05、M-06")
	gate("A13", tag)
	await tap("bed")
	ok(G.room == "flash" and G.S.frags.has("M-03"), tag + "A13 可玩闪回，M-03")
	await tap("reflection")
	ok(G.room == "cu_refl" and G.S.saw_code, tag + "看到柜门倒影里的按键")
	await back()
	await G.end_flashback(); await idle()
	ok(G.room == "dorm" and G.flash_left < 0.0, tag + "闪回结束回到当下宿舍")
	await tap("door")
	# ---------------- 物品柜
	await tap("locker")
	await panel("keypad", "1739")
	ok(G.S.c.has("mirror_tip"), tag + "第二次错码后提示“看到的是倒影”")
	gate("A14", tag)
	await panel("keypad", C.LOCKER_CODE)
	ok(G.S.locker_open and G.has("phone") and G.has("glasses") and G.has("keys") and G.has("badge") and C.has_clue("C-015"), tag + "A14 打开物品柜：手机、眼镜、钥匙串、工牌")
	await view("glasses")
	ok(G.S.glasses and not G.has("glasses"), tag + "戴上眼镜")
	gate("A15", tag)
	await view("phone")
	await panel("phone", "memo")
	await panel("phone", "voice")
	await idle(5)
	ok(C.has_clue("C-016") and C.has_clue("C-017") and G.S.frags.has("M-02"), tag + "A15 备忘录、语音、M-02")
	G.close_ui(); await idle()
	gate("A16", tag)
	await view("keys")
	ok(G.S.frags.has("M-04"), tag + "A16 钥匙串 M-04")
	await tap("dorm_door"); await tap("medsheet")
	ok(C.has_clue("C-014"), tag + "戴眼镜后读到给药单小字 C-014")
	await back()
	# ---------------- 配电间
	gate("A1A", tag)
	await use("keycard", "power_door")
	ok(G.room == "power", tag + "A1A 刷门卡进配电间")
	await tap("panel")
	ok(G.overlay == null, tag + "没读手册不让乱扳")
	gate("A1B", tag)
	await tap("manual")
	ok(C.has_clue("C-012"), tag + "A1B 戴眼镜读设施手册")
	await tap("panel")
	await panel("breaker", "Q2"); await panel("breaker", "R")
	ok(not G.S.power and G.S.bstep == 0, tag + "按错顺序跳闸复位")
	gate("A1C", tag)
	await panel("breaker", "Q2"); await panel("breaker", "Q5"); await panel("breaker", "R")
	ok(G.S.power, tag + "A1C 切到备用发电机支路，B3 大门有电")
	await back()
	# ---------------- 回实验舱室：对照照片 A05 / 设备日志 A06
	if natural:
		await back()
		ok(G.room == "lab", tag + "回到实验舱室")
		await tap("terminal")
		ok(G.overlay != null and G.overlay.target == "black", tag + "戴眼镜回到终端黑屏前")
		gate("A06", tag)
		await term("devlog")
		ok(C.has_clue("C-003") and int(G.rec.n.get("devlog", 0)) == 1, tag + "A06 读设备日志 C-003（试玩记录：读过）")
		ok("转录。把什么，转到什么里？" in G.text_log, tag + "读完日志后的独白")
		gate("A05", tag)
		await term("compare")
		ok(C.has_clue("C-004") and G.overlay != null and G.overlay.kind == "compare", tag + "A05 拿工牌照片对照黑屏里的脸：C-004")
		G.close_ui(); await idle()
		await tap("door_cor")
	# ---------------- 记忆墙
	await tap("gate")
	ok(G.overlay == null and not G.S.r1, tag + "组一没锁定前不出复原题")
	G.wall_place("M-05", "T1", "J"); G.wall_place("M-06", "?", "U")
	G.wall_place("M-01", "T5", "L"); G.wall_place("M-02", "T4", "L"); G.wall_place("M-03", "T4", "L"); G.wall_place("M-04", "T4", "L")
	var msg: String
	if not natural:
		# 一张 M-0A 已有（看过铭牌）；但 C-010（撕标签）和 C-004（对照照片）都没有
		msg = G.wall_place("M-0A", "?", "L")
		ok(msg == "还缺能证明它们的东西。" and not G.S.locked.has("G1"), tag + "没撕标签、没对照照片：组一全对也锁不了（缺证据）")
		await tap("gate")
		ok(G.overlay == null and not G.S.r1, tag + "没撕标签、没对照照片：复原不了")
		# 补撕标签
		await back(); ok(G.room == "lab", tag + "回实验舱室")
		await tap("plate")
		gate("A17", tag)
		await drag("label", Vector2(300, 0))
		ok(G.S.peeled and G.S.frags.has("M-12"), tag + "补撕标签：C-010、M-12")
		await back()
		G.wall_place("M-0A", "T5", "L")
		msg = G.wall_place("M-0A", "?", "L")
		ok(not G.S.locked.has("G1") and msg == "还缺能证明它们的东西。", tag + "撕了标签但没对照照片：组一仍锁不了")
		await tap("terminal")
		ok(G.overlay != null and G.overlay.target == "black", tag + "戴眼镜回到终端黑屏前（跳过可选的设备日志）")
		gate("A05", tag)
		await term("compare")
		ok(C.has_clue("C-004"), tag + "A05 对照照片：C-004")
		G.close_ui(); await idle()
		ok(not C.has_clue("C-003"), tag + "这条路径没读设备日志（A06 可选）")
		await tap("door_cor")
		G.wall_place("M-0A", "T5", "L")
		msg = G.wall_place("M-04", "T5", "L")
		ok(msg == "有些地方不对。" and not G.S.locked.has("G1"), tag + "错两张：只说有些地方不对，不锁定")
		G.wall_place("M-04", "T4", "L")
		gate("A1D", tag)
		msg = G.wall_place("M-0A", "?", "L")
	else:
		gate("A1D", tag)
		msg = G.wall_place("M-0A", "?", "L")
	ok(G.S.locked.has("G1") and msg.find("现在看来是我的") >= 0, tag + "A1D 组一（5 张）全对锁定")
	ok(G.wall_place("M-01", "T1", "J") == "这一组已经锁定。", tag + "锁定后不能再动")
	ok(not G.S.locked.has("G2"), tag + "组二在第一章不会锁定")
	# A1E 自身的门槛：拿掉 C-010 或 C-004 都不出复原题
	for need in ["C-010", "C-004"]:
		G.S.c.erase(need)
		await tap("gate")
		ok(G.overlay == null, tag + "A1E 门槛：缺 %s 时大门前不出复原题" % need)
		G.S.c[need] = true
	# ---------------- 存档读档
	G.save_game()
	var snap := JSON.stringify(G.S); var inv_snap := str(G.inv); var room_snap: String = G.room
	G.S = {}; G.inv = []
	ok(G.load_game() and JSON.stringify(G.S) == snap and str(G.inv) == inv_snap and G.room == room_snap, tag + "存档读档后状态一致")
	G.goto(G.room); await idle()
	# ---------------- 复原题与大门
	gate("A1E", tag)
	await tap("gate")
	ok(G.overlay != null and G.overlay.kind == "quiz" and C.QUIZ[0][0] == "这具身体是谁？", tag + "B3 大门前出现复原题，第一题 K1e“这具身体是谁”")
	await panel("quiz", "纪衡|07|纪衡|四天|有，我拒绝服药后被强制给药")
	ok(not G.S.r1 and G.overlay != null, tag + "K1e 答错：不开门，可重答")
	await panel("quiz", C.QUIZ_ANS)
	await idle(5)
	gate("A1F", tag)      # R:1 由复原产出，大门随即打开
	ok(G.S.r1 and G.S.ended, tag + "A1E 复原全对（含 K1e 林霁），A1F 大门打开，第一章结束")
	ok("这具身体是林霁。" in G.text_log and "07，是我。" in G.text_log and "……为什么我记得他的声音？" in G.text_log, tag + "复原后与章末独白按文本表 v2（T-RES-03、T-END-01..04）")
	ok(not G.has_save(), tag + "通关后清除存档")
	G.clear_overlay(); G.overlay = null
