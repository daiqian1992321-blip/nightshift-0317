extends SceneTree
## 给 GPT 做界面设计用的干净截图（原版 P1 画面，手机横屏 1688×780）：
## xvfb-run -a $GODOT --path naowu-src --resolution 1688x780 -s tests/ui_input_shots.gd -- --test
## 图在 user://ui_shots/
var G
var C
var n := 1

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	G.fast = true
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/ui_shots")
	G.delete_save()
	await G.new_game(); await f(5)
	G.started = true
	G.S.wrist = 2; G.S.out = true; G.S.glasses = true; G.set_blur(0.0)
	G.S.frags.append("M-01")
	for it in ["keycard", "phone", "keys", "badge"]:
		G.give(it)
	G.goto("lab"); G.refresh_hud(); await f()
	await shot("实验舱室主场景")
	G.inv_panel.visible = true; G.select("keycard"); G._rebuild_inv(); await f()
	await shot("背包打开")
	G.inv_panel.visible = false; G.select("")
	G.goto("dorm"); G.refresh_hud()
	G.show_doc("给药单　受试者07", ["清思宁　每日两次　共四天", "1月11日 — 1月14日", "知情同意：＿＿＿＿＿（空白）"],
		["第2天　备注：B1预演", "第2天　服药：拒服，改为强制"], true)
	await shot("文档特写_给药单")
	G.close_ui()
	G.goto("corridor"); G.open_keypad("locker", "个人物品柜　·　输入四位密码"); await shot("键盘特写_物品柜")
	G.close_ui()
	for m in ["M-02", "M-03", "M-04", "M-05", "M-06"]:
		G.S.frags.append(m)
	G.wall_place("M-01", "T5", "L"); G.wall_place("M-05", "T1", "J"); G.wall_place("M-03", "T4", "L")
	G.wall_sel = "M-02"
	G.goto("lab"); G.open_wall(); await shot("记忆墙")
	G.wall_sel = ""; G.close_ui()
	G.fast = false
	G.fragment("M-01", C.FRAGS["M-01"].img, C.FRAGS["M-01"].lines, [], true)
	await f(90)
	await shot("记忆碎片浮层")
	quit(0)

func f(k := 3) -> void:
	for i in k:
		await process_frame

func shot(name: String) -> void:
	await f(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/ui_shots/%02d_%s.png" % [n, name])
	n += 1
