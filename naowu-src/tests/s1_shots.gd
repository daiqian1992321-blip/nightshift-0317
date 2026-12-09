extends SceneTree
## S1 交付截图（iPhone 横屏 1688×780）：
## xvfb-run -a $GODOT --path naowu-src --resolution 1688x780 -s tests/s1_shots.gd -- --test
## 图在 user://s1_shots/
var G
var C
var n := 1

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/s1_shots")
	G.fast = true
	G.delete_save()
	G._on_resize()
	await G.new_game(); await f(5)
	G.started = true
	await shot("舱内_醒来")
	G.S.wrist = 2; G.S.left_free = true; G.S.out = true
	G.goto("lab"); G.refresh_hud(); await f()
	await shot("实验舱室")
	C._term_black(); await shot("终端_黑屏未唤醒")
	await G.panel_submit("terminal", "wake"); await idle()
	await shot("终端_会话界面")
	G._term_id.text = "03"
	await G.panel_submit("terminal", "03|供电中断"); await idle()
	await shot("终端_输错编号")
	G._term_id.text = "07"
	await G.panel_submit("terminal", "07|人员终止"); await idle()
	await shot("终端_输错原因")
	G.S.term = 2; G.S.obs_open = true; G.close_ui()
	G.S.glasses = true; G.set_blur(0.0)
	for it in ["keycard", "phone", "keys", "badge"]:
		G.give(it)
	G.S.c["C-015"] = true
	C._term_black(); await shot("终端_黑屏_戴眼镜后")
	await G.panel_submit("terminal", "devlog"); await idle()
	await shot("终端_设备日志")
	G.close_ui()
	G.show_compare(); await shot("对照照片"); G.close_ui()
	G.assist = true; G.refresh_hud(); await shot("辅助模式_框出可点处"); G.assist = false; G.refresh_hud()
	G.open_menu(); await shot("菜单_辅助模式开关"); G.close_ui()
	for m in ["M-0A", "M-02", "M-03", "M-04", "M-05", "M-06", "M-12"]:
		if not G.S.frags.has(m):
			G.S.frags.append(m)
	G.wall_place("M-01", "T5", "L"); G.wall_place("M-05", "T1", "J"); G.wall_place("M-06", "?", "U")
	G.open_wall(); await shot("记忆墙"); G.close_ui()
	G.S.frags.erase("M-0A")
	G.open_wall(); await shot("记忆墙_没看铭牌还差一张"); G.close_ui()
	G.open_quiz(C.QUIZ); await shot("复原页"); G.close_ui()
	quit(0)

func idle() -> void:
	await f(3)
	var k := 0
	while (G.saying or G.busy) and k < 2000:
		if G.saying:
			G.advanced.emit()
		await process_frame
		k += 1

func f(k := 3) -> void:
	for i in k:
		await process_frame

func shot(name: String) -> void:
	await f(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/s1_shots/%02d_%s.png" % [n, name])
	n += 1
