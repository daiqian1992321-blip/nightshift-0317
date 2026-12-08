extends SceneTree
## 声音冒烟测试：非快速模式下把每个房间的底噪、门声、碎片音、总线压低/恢复、音乐都调一遍，确认文件都在、没有脚本错误。
## 运行：godot --headless --path . -s tests/sound_smoke.gd -- --test
func _initialize() -> void:
	var G = load("res://main.tscn").instantiate()
	root.add_child(G)
	await process_frame
	var C = G.C
	G.fast = false
	C.init_state(); G.started = true
	var bad := 0
	for n in ["amb_pod","sfx_red_hum","amb_obs","amb_corridor","amb_power","sfx_rain_noise","amb_dorm_still",
			"sfx_door_slide","sfx_door_iron","sfx_door_dorm","sfx_door_power","sfx_reset","sfx_frag_m01","sfx_frag_m04","sfx_frag_m06",
			"sfx_tongue_stuck","sfx_cuff_open"]:
		if G._snd(n) == null:
			print("MISSING ", n); bad += 1
	G.S.out = true
	for r in ["pod_in","lab","obs","corridor","dorm","power","flash","cu_refl","cu_plate"]:
		C.room_ambience(r)
		for i in 5: await process_frame
		print(r, " amb=", G._amb_name, " music_on=", G._music_on)
	for p in [["lab","obs"],["obs","lab"],["lab","corridor"],["corridor","dorm"],["dorm","corridor"],["corridor","power"],["power","corridor"]]:
		var d = C.door_sfx(p[0], p[1])
		print(p, " -> ", d)
		if d.size() != 2: bad += 1
		G.sfx(d[0], d[1]) if d.size() == 2 else null
	for m in ["M-01","M-02","M-04","M-05","M-06"]:
		print(m, " -> ", C.fragment_sfx(m))
	G.memory_mix(true); await create_timer(1.0).timeout
	print("amb bus in memory ", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Amb")))
	G.memory_mix(false); await create_timer(1.7).timeout
	print("amb bus after ", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Amb")))
	G.bgm("bgm_main")
	print("RESULT bad=", bad)
	quit(1 if bad else 0)
