extends SceneTree
## 序章样板自动测试：完整走一遍（含错误操作：够不着、没挂准、拉到一半松手、拖卡舌、撕一半松手）。
## 运行：godot --headless --path . -s tests/prologue_test.gd -- --test

var P
var passed := 0
var failed := 0
var lines: Array = []

func _initialize() -> void:
	var scene: Node = load("res://prologue.tscn").instantiate()
	root.add_child(scene)
	P = scene
	await process_frame
	await run()
	for l in lines:
		print(l)
	print("RESULT %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1; lines.append("PASS " + what)
	else:
		failed += 1; lines.append("FAIL " + what + "  (shot=%s st=%s n=%s)" % [P.shot, str(P.st), str(P.rec.n)])

func idle(frames := 4) -> void:
	for i in frames:
		await process_frame
	var n := 0
	while P.busy and n < 2000:
		await process_frame
		n += 1
	for i in 2:
		await process_frame

func at(id: String, which: String, local: Vector2) -> Vector2:
	return P.layer(id, which).get_global_transform() * local

func tap(p: Vector2) -> void:
	P.down(p); await process_frame
	await P.up(p)
	await idle()

func drag(pts: Array, steps := 8) -> void:
	P.down(pts[0]); await process_frame
	for i in range(1, pts.size()):
		for k in range(1, steps + 1):
			P.move(pts[i - 1].lerp(pts[i], float(k) / steps))
			await process_frame
	await P.up(pts[pts.size() - 1])
	await idle()

func back() -> void:
	await tap(Vector2(1820, 980))

func run() -> void:
	P.start()
	await idle(10)
	ok(P.shot == "pod" and P.started, "开场后在舱内")
	# 伸手够释放杆：够不着
	await tap(at("pod", "near", Vector2(1750, 620)))
	ok(P.shot == "lever_cu", "点释放杆进特写")
	for i in 3:
		await tap(Vector2(1260, 600))
	ok(P.rec.n.get("reach", 0) == 3 and not P.st.unlocked, "伸手够三次，够不着")
	ok(P.back_zone.visible, "特写里有返回区")
	await back()
	ok(P.shot == "pod" and not P.back_zone.visible, "返回舱内，返回区隐藏")
	# 左腕机械扣：拖卡舌拖不动；点钢索顺着看过去
	await tap(at("pod", "near", Vector2(300, 850)))
	ok(P.shot == "cuff", "点左腕进机械扣特写")
	await drag([Vector2(790, 330), Vector2(790, 160)])
	ok(P.rec.n.get("tongue", 0) == 1 and not P.st.unlocked, "拖卡舌拖不动")
	await tap(Vector2(1400, 777))
	ok(P.shot == "pod" and P.st.lever_seen, "点钢索：回到舱内并顺着钢索看到释放杆")
	# 约束带：随便拖到别处 → 落回原处
	await drag([at("pod", "near", P.BUCKLE_REST), at("pod", "near", Vector2(1450, 420))])
	ok(not P.st.hooked and P.st.strap_touched, "约束带拖到别处，没有挂上")
	await idle(30)
	ok(P.buckle.position.distance_to(P.BUCKLE_REST) < 40.0, "松手后扣头落回原处")
	# 扣头离挂环差一点 → 没挂准
	var ring: Vector2 = P.ring_pos()
	await drag([at("pod", "near", P.buckle.position), at("pod", "near", ring + Vector2(-40, 150))])
	ok(not P.st.hooked and P.rec.n.get("miss", 0) == 1, "差一点没挂准，记一次")
	await idle(30)
	# 挂上并拉到一半松手
	var half: Vector2 = P.PIVOT + Vector2(-16, P.LEVER_LEN).rotated(P.THETA_MAX * 0.45)
	await drag([at("pod", "near", P.buckle.position), at("pod", "near", ring), at("pod", "near", half)])
	ok(P.st.hooked, "扣头靠近挂环自动吸附挂上")
	ok(not P.st.unlocked and P.rec.n.get("half", 0) == 1, "拉到一半松手：没打开")
	await idle(30)
	ok(P.st.theta < 0.02 and P.st.hooked, "杆回弹，扣头还挂着")
	# 拉到底
	var full: Vector2 = P.PIVOT + Vector2(-16, P.LEVER_LEN).rotated(P.THETA_MAX * 1.2)
	await drag([at("pod", "near", P.ring_pos()), at("pod", "near", full)], 16)
	ok(P.st.unlocked and P.term99_pod.visible, "拉到底：机械扣弹开，终端亮起 99")
	await idle(30)
	ok(P.st.theta < 0.02 and P.st.unlocked, "松手杆回弹，手腕不再被锁")
	ok(P.canopy_open and P.canopy.position.y < -200, "舱罩升起")
	# 出舱
	await tap(at("pod", "far", Vector2(900, 420)))
	await idle(10)
	ok(P.shot == "lab" and P.st.out, "出舱进入实验舱室")
	ok(P.term99_lab.visible, "实验舱室终端上 99 常驻")
	P.lab_enter_ms -= 20000
	# 终端
	await tap(at("lab", "near", Vector2(1360, 600)))
	ok(P.shot == "term" and P.term_big.text == "99", "走近终端再看 99")
	await back()
	ok(P.shot == "lab" and P.st.intrusion >= 1, "回头看空的实验舱：记忆侵入出现")
	await tap(Vector2(400, 300))
	ok(P.st.intrusion == 3 and P.ghost.modulate.a == 0.0, "再看是空的")
	# 铭牌：撕一半松手，标签停在那里；再撕到底
	await tap(at("lab", "near", Vector2(910, 800)))
	ok(P.shot == "plate", "点铭牌进特写")
	await drag([Vector2(470, 300), Vector2(760, 430)])
	var pe: float = P.st.peel
	ok(pe > 0.15 and pe < 0.6 and not P.st.peeled, "撕开一角（%.2f）" % pe)
	await idle(10)
	ok(P.st.peel == pe, "松手后标签停在那里不弹回")
	var edge: Vector2 = P.LABEL_RECT.position + P.PEEL_DIR * pe * P.LABEL_RECT.size.dot(P.PEEL_DIR)
	await drag([edge, Vector2(1520, 770)], 12)
	ok(P.st.peeled, "全部撕下露出纪衡")
	ok(P.lab_plate_text.text == "纪　衡", "实验舱室远处的铭牌也变成纪衡")
	await back()
	ok(P.shot == "lab", "回到实验舱室")
	# 舱体特写：约束带还挂在把手上
	await tap(at("lab", "near", Vector2(900, 500)))
	ok(P.shot == "podcu", "点舱体进特写")
	await back()
	# 门：样板在此结束
	await tap(at("lab", "far", Vector2(1760, 500)))
	await idle(10)
	ok(P.st.ended, "点门：样板结束")
	var s: String = P.summary()
	ok(s.contains("伸手够杆 3") and s.contains("扣头没挂准 1") and s.contains("全部撕下"), "试玩记录汇总")
	lines.append(s)
