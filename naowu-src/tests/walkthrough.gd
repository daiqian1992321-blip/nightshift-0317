extends SceneTree
## 《脑雾》P1 自动通关测试：雾视关、雾视开各走一遍完整通关，含错误操作与存档读档。
## 运行：godot --headless --path . -s tests/walkthrough.gd -- --test

var G
var C
var passed := 0
var failed := 0
var log_lines: Array = []

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	G.fast = true
	await run(false)
	await run(true)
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
	G.fog_enabled = fog
	G.delete_save()
	await G.new_game()
	await idle(10)
	# ---------------- 序章
	ok(G.room == "pod_in" and G.S.frags.has("M-01"), tag + "A00 苏醒在舱内，拿到 M-01")
	# 记忆墙不能提前给答案：开局时看不到“四天”“被带走”“纪远山”
	var early := ""
	for b in C.WALL_BANDS:
		early += C.band_label(b[0]) + " "
	for o in C.WALL_OWNERS:
		early += C.owner_label(o[0]) + " "
	ok(not ("四天" in early) and not ("被带走" in early) and not ("纪远山" in early) and not ("辞职" in early), tag + "开局记忆墙不泄露答案：" + early)
	if not fog:
		# 真实输入链路：模拟手机触摸（引擎转出的鼠标事件 + 浏览器补发的鼠标事件），必须只算一次点击
		await real_tap(center("wrist"))
		ok(G.S.wrist == 1, "真实触摸能点到场景物件，且一次触摸只算一次点击")
		G.S.wrist = 0
	await drag("lever", Vector2(0, 200))
	ok(not G.S.out, tag + "没看手腕前拉杆无效")
	await tap("wrist"); await tap("wrist")
	ok(G.S.c.has("C-002"), tag + "C-002 手腕勒痕")
	await tap("terminal")
	ok(G.S.c.has("C-001"), tag + "C-001 终端99")
	await drag("lever", Vector2(0, 200))
	ok(G.S.out and G.room == "lab", tag + "A01 出舱到实验舱室")
	# ---------------- 观察室
	await tap("door_obs")
	ok(G.room == "obs", tag + "进入观察室")
	await tap("log"); await tap("board")
	ok(C.has_clue("C-011") and C.has_clue("C-019") and C.has_clue("C-01A"), tag + "A10 日志/白板/异常记录")
	await tap("chair")
	ok(G.has("keycard"), tag + "A11 实验员门卡")
	if fog:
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
		ok(G.fog == 0.0, tag + "松手后雾退去")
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
	# ---------------- 铭牌
	await tap("plate")
	ok(G.room == "cu_plate", tag + "铭牌特写")
	await drag("label", Vector2(300, 0))
	ok(G.S.peeled and C.has_clue("C-010"), tag + "A17 撕开铭牌：纪衡")
	await back()
	await tap("door_obs"); await tap("window")
	ok(G.S.sil, tag + "撕开铭牌后观察窗里的人影（心理恐怖）")
	await back()
	# ---------------- 走廊
	await tap("door_cor")
	ok(G.room == "corridor", tag + "进入走廊")
	await tap("power_door")
	ok(G.room == "corridor" and not G.S.power_door, tag + "没刷卡进不了配电间")
	await tap("gate")
	ok(G.overlay == null and not G.S.r1, tag + "没电时大门不开")
	await tap("locker")
	ok(G.overlay != null and G.overlay.kind == "keypad", tag + "物品柜键盘")
	await panel("keypad", "1739")
	ok(not G.S.locker_open, tag + "照倒影直读的错码 1739 打不开")
	G.close_ui(); await idle()
	# ---------------- 宿舍
	await tap("dorm_door")
	ok(G.room == "dorm" and C.has_clue("C-013"), tag + "A12 插销在门外，进入宿舍")
	await tap("medsheet")
	ok(not C.has_clue("C-014"), tag + "没戴眼镜读不到给药单小字")
	await tap("playlist")
	ok(C.has_clue("C-018"), tag + "C-018 播放表")
	await tap("matches"); await tap("noise")
	ok(G.S.frags.has("M-05") and G.S.frags.has("M-06"), tag + "A19 M-05、M-06")
	await tap("bed")
	ok(G.room == "flash" and G.S.frags.has("M-03"), tag + "A13 可玩闪回，M-03")
	await tap("reflection")
	ok(G.room == "cu_refl" and G.S.saw_code, tag + "看到柜门倒影里的按键")
	await back()
	ok(G.room == "flash", tag + "从倒影回到闪回")
	await G.end_flashback(); await idle()
	ok(G.room == "dorm" and G.flash_left < 0.0, tag + "闪回结束回到当下宿舍")
	await tap("door")
	ok(G.room == "corridor", tag + "宿舍门回走廊")
	# ---------------- 物品柜
	await tap("locker")
	await panel("keypad", "1739")
	ok(G.S.c.has("mirror_tip"), tag + "第二次错码后提示“看到的是倒影”")
	await panel("keypad", C.LOCKER_CODE)
	ok(G.S.locker_open and G.has("phone") and G.has("glasses") and G.has("keys") and C.has_clue("C-015"), tag + "A14 镜像推出密码，打开物品柜")
	await view("glasses")
	ok(G.S.glasses and not G.has("glasses"), tag + "戴上眼镜")
	await view("phone")
	ok(G.overlay != null and G.overlay.kind == "phone", tag + "打开手机")
	await panel("phone", "memo")
	await panel("phone", "voice")
	await idle(5)
	ok(C.has_clue("C-016") and C.has_clue("C-017") and G.S.frags.has("M-02"), tag + "A15 备忘录、语音、M-02")
	await view("keys")
	ok(G.S.frags.has("M-04"), tag + "A16 钥匙串 M-04")
	var t4: String = C.band_label("T4")
	var has4: bool = ("四天" in t4)
	ok(("被带走后" in t4) and has4 == (C.has_clue("C-014") or C.has_clue("C-018")), tag + "看到 M-04 后才显示“被带走后”，有给药单/播放表才显示“四天”")
	ok(C.owner_label("J") == "另一个人", tag + "第一章归属栏不出现纪远山")
	await tap("dorm_door"); await tap("medsheet")
	ok(C.has_clue("C-014"), tag + "戴眼镜后读到给药单小字 C-014")
	await back()
	# ---------------- 配电间
	await use("keycard", "power_door")
	ok(G.room == "power", tag + "A1A 刷门卡进配电间")
	await tap("panel")
	ok(G.overlay == null, tag + "没读手册不让乱扳")
	await tap("manual")
	ok(C.has_clue("C-012"), tag + "A1B 戴眼镜读设施手册")
	await tap("panel")
	ok(G.overlay != null and G.overlay.kind == "breaker", tag + "打开配电面板")
	await panel("breaker", "Q2"); await panel("breaker", "R")
	ok(not G.S.power and G.S.bstep == 0, tag + "按错顺序跳闸复位")
	await panel("breaker", "Q2"); await panel("breaker", "Q5"); await panel("breaker", "R")
	ok(G.S.power, tag + "A1C 切到备用发电机支路，B3 大门有电")
	await back()
	# ---------------- 记忆墙
	await tap("gate")
	ok(G.overlay == null and not G.S.r1, tag + "组一没锁定前不出复原题")
	ok(G.wall_place("M-05", "T1", "J").find("还有碎片没找到") >= 0 and G.wall_place("M-05", "T1", "J").find("都在墙上") < 0, tag + "组二本章缺碎片，不判定")
	G.wall_place("M-06", "?", "U")
	G.wall_place("M-01", "T4", "L"); G.wall_place("M-02", "T4", "L"); G.wall_place("M-03", "T4", "L")
	var msg: String = G.wall_place("M-04", "T4", "L")
	ok(msg == "有些地方不对。" and not G.S.locked.has("G1"), tag + "错一张：只说有些地方不对，不锁定")
	G.wall_place("M-01", "T3", "J"); G.wall_place("M-02", "T3", "J"); G.wall_place("M-03", "T3", "J")
	ok(not G.S.locked.has("G1"), tag + "错四张不锁定")
	G.wall_place("M-02", "T4", "L"); G.wall_place("M-03", "T4", "L")
	msg = G.wall_place("M-01", "T5", "L")
	ok(G.S.locked.has("G1") and msg.find("我的") >= 0, tag + "A1D 组一全对锁定")
	ok(G.wall_place("M-01", "T1", "J") == "这一组已经锁定。" and G.S.wall["M-01"] == "T5|L", tag + "锁定后不能再动")
	ok(not G.S.locked.has("G2"), tag + "组二在第一章不会锁定")
	# ---------------- 存档读档
	G.save_game()
	var snap := JSON.stringify(G.S); var inv_snap := str(G.inv); var room_snap: String = G.room
	G.S = {}; G.inv = []
	ok(G.load_game() and JSON.stringify(G.S) == snap and str(G.inv) == inv_snap and G.room == room_snap, tag + "存档读档后状态一致")
	G.goto(G.room); await idle()
	# ---------------- 复原题与大门
	await tap("gate")
	ok(G.overlay != null and G.overlay.kind == "quiz", tag + "B3 大门前出现复原题")
	await panel("quiz", "07|我自己|四|不是，我拒绝过")
	ok(not G.S.r1 and G.overlay != null, tag + "答错一题：不开门，可重答")
	await panel("quiz", C.QUIZ_ANS)
	await idle(5)
	ok(G.S.r1 and G.S.ended, tag + "A1E 复原全对，A1F 大门打开，第一章结束")
	ok(not G.has_save(), tag + "通关后清除存档")
	G.clear_overlay(); G.overlay = null
