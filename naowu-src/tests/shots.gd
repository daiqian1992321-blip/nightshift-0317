extends SceneTree
## 截图检查（需要显示环境，如 xvfb-run）：按 iPhone 横屏比例截关键画面到 user://shots/
var G
var C
var n := 0

func _initialize() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	root.add_child(scene)
	G = scene
	await process_frame
	C = G.C
	G.fast = true
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/shots")
	G.delete_save()
	G.show_title(); await shot("title")
	G.clear_overlay(); G.overlay = null
	G.fast = true
	await G.new_game(); await f(5)
	G.started = true; G.refresh_hud()
	await shot("pod_in_blur")
	G.S.wrist = 2; G.S.out = true
	G.goto("lab"); await f(); G.sub_panel.visible = true; G.sub.text = "我叫林霁。"; await shot("lab_sub"); G.sub_panel.visible = false
	G.goto("cu_plate"); await shot("plate")
	G.S.peeled = true; G.goto("cu_plate"); await shot("plate_peeled")
	G.give("keycard"); G.goto("obs"); await shot("obs")
	await G.C.on_tap("obs", "board"); await shot("doc_board")
	G.close_ui()
	G.fog = 0.6; C.on_fog(0.6); await shot("obs_fog"); G.fog = 0.0; C.on_fog_gone()
	G.goto("corridor"); await shot("corridor")
	G.open_keypad("locker", "个人物品柜　·　输入四位密码"); await shot("keypad"); G.close_ui()
	G.goto("dorm"); await shot("dorm")
	await G.C.on_tap("dorm", "playlist"); await shot("doc_playlist"); G.close_ui()
	G.flash_left = 20.0; G.flash_total = 25.0; G.goto("flash", false); await shot("flash"); G.S.frags.erase("M-03")
	G.goto("cu_refl", false); await shot("reflection")
	G.flash_left = -1.0
	for it in ["phone", "glasses", "keys", "badge"]:
		G.give(it)
	G.S.glasses = true
	G.goto("power"); G.inv_panel.visible = true; G._rebuild_inv(); await shot("power_inv"); G.inv_panel.visible = false
	await G.C.on_tap("power", "manual"); await shot("doc_manual"); G.close_ui()
	G.S.c["C-012"] = true
	await G.C.on_tap("power", "panel"); await shot("breaker"); G.close_ui()
	await G.view_item("phone"); await G.panel_submit("phone", "memo"); await shot("phone"); G.close_ui()
	for m in ["M-02", "M-03", "M-04", "M-05", "M-06"]:
		G.S.frags.append(m)
	G.wall_place("M-01", "T5", "L"); G.wall_place("M-05", "T1", "J")
	G.wall_sel = "M-02"
	G.open_wall(); await shot("wall")
	G.close_ui()
	G.open_quiz(C.QUIZ); await shot("quiz"); G.close_ui()
	G.fast = false
	G.fragment("M-05", C.FRAGS["M-05"].img, C.FRAGS["M-05"].lines); await f(80); await shot("fragment")
	quit(0)

func f(k := 3) -> void:
	for i in k:
		await process_frame

func shot(name: String) -> void:
	await f(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/shots/%02d_%s.png" % [n, name])
	n += 1
