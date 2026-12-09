extends SceneTree
## naowu-v2 界面截图（iPhone 横屏 1688×780，或 16:9 看叠加版按钮）：
## xvfb-run -a $GODOT --path naowu-src --resolution 1688x780 -s tests/v2_shots.gd -- --test
## 图在 user://v2_shots/
var G
var C
var n := 1

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/v2_shots")
	G.fast = false
	G.delete_save()
	G._on_resize()
	G.show_title(); await shot("标题")
	G.clear_overlay(); G.overlay = null
	G.fast = true
	await G.new_game(); await f(5)
	G.started = true
	G.S.wrist = 2; G.S.out = true; G.S.glasses = true; G.set_blur(0.0)
	G.S.frags.append("M-01")
	for it in ["keycard", "phone", "keys", "badge"]:
		G.give(it)
	G.goto("lab"); G.refresh_hud(); G.set_wall_new(true); await f()
	await shot("主场景")
	G.fast = false
	G.say("我叫林霁。"); await f(4); await shot("字幕")
	G.advanced.emit(); await f(2)
	G.fast = true
	G.fast = false
	G.assist = true; G.refresh_hud(); await f(3); await shot("辅助模式"); G.assist = false; G.refresh_hud()
	G.fast = true
	G.inv_panel.visible = true; G.select("keycard"); G._rebuild_inv(); await f()
	await shot("背包打开")
	G.inv_panel.visible = false; G.select("")
	G.item_card("keys"); await shot("道具卡"); G.close_ui()
	G.goto("dorm"); G.refresh_hud()
	G.show_doc("给药单　受试者07", ["清思宁　每日两次　共四天", "1月11日 — 1月14日", "知情同意：＿＿＿＿＿（空白）"],
		["第2天　备注：B1预演", "第2天　服药：拒服，改为强制"], true)
	await shot("文档_给药单"); G.close_ui()
	G.show_doc("白板", ["受试者 07", "（一条往上爬的曲线：对齐度）", "角落里一个名字，被划掉了：纪衡", "夹着一页《受试者异常记录》：", "第2天　07拒绝服药，护卫两人协助强制给药。"])
	await shot("文档_白板"); G.close_ui()
	G.goto("corridor"); G.open_keypad("locker", "个人物品柜　·　输入四位密码"); await f()
	await shot("键盘"); G.close_ui()
	G.open_phone([["memo", "备忘录"], ["voice", "语音"], ["sms", "短信"], ["photo", "相册"], ["weather", "天气"]], "1月16日　00:43　　电量 12%　　无信号")
	G.phone_show("备忘录：周五前交接对齐方案。"); await shot("手机"); G.close_ui()
	for m in ["M-02", "M-03", "M-04", "M-05", "M-06"]:
		G.S.frags.append(m)
	G.wall_place("M-01", "T5", "L"); G.wall_place("M-05", "T1", "J"); G.wall_place("M-03", "T4", "L"); G.wall_place("M-06", "T4", "L")
	G.wall_sel = "M-02"
	G.goto("lab"); G.open_wall(); await shot("记忆墙")
	G.wall_sel = ""; G.close_ui()
	G.open_menu(); await shot("菜单"); G.close_ui()
	G.open_quiz(C.QUIZ); await shot("复原题"); G.close_ui()
	G.goto("obs"); G.refresh_hud(); G.fog = 0.6; G.fog_holding = true; await shot("雾值条"); G.fog_holding = false; G.fog = 0.0
	G.fast = false
	G.fragment("M-01", C.FRAGS["M-01"].img, C.FRAGS["M-01"].lines, [], true)
	await f(90)
	await shot("记忆碎片")
	quit(0)

func f(k := 3) -> void:
	for i in k:
		await process_frame

func shot(name: String) -> void:
	await f(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/v2_shots/%02d_%s.png" % [n, name])
	n += 1
