extends Node2D
## 《脑雾》序章样板（舱内 + 实验舱室）。设计依据：P1 体验重设计方案 v0.2 · 序章样板专项。
## 只用两种手势：点、拖。没有按钮、背包、提示框；特写里只有右下角半透明返回区。
## 画面层：每个镜头（shot）是一个 Node2D，里面分远景/近景两层做视差；进特写用镜头推近，不硬切。

const VW := 1920.0
const VH := 1080.0
const TAP_NUDGE := false         # 点空处镜头轻偏：Jack 盲测嫌晃，关掉，改用落点圈反馈

# ---------------------------------------------------------------- 状态
var fast := false                # 自动测试：所有演出时长压到 0
var hints_on := false            # 分级独白（盲测默认关；网址加 ?hints=1 打开）
var fx_low := false              # 画面效果低：关视差和粒子
var started := false
var busy := false
var shot := ""                   # 当前镜头 id
var parent_of := {}              # 特写 → 回到哪个镜头、推近时对准的区域
var st := {
	"hooked": false, "theta": 0.0, "unlocked": false, "out": false,
	"peel": 0.0, "peeled": false, "lever_seen": false, "strap_touched": false,
	"intrusion": 0, "ended": false,
}
var rec := {"ev": [], "n": {}}   # 匿名试玩记录
var t_wake := 0

# ---------------------------------------------------------------- 节点
var shots := {}                  # id → Node2D
var layers := {}                 # id → {far, near}
var look := Vector2.ZERO         # 视线偏移（-1..1）
var nudge := Vector2.ZERO
var jolt := Vector2.ZERO                  # 挣一下时近景层的短促一顿
var sub_label: Label
var sys_label: Label
var back_zone: Control
var black: ColorRect
var ui: CanvasLayer
var end_box: Control

# 舱内
var strap: Line2D
var strap_pts: Array = []
var strap_prev: Array = []
var buckle: Node2D
var lever: Node2D
var cable_r: Line2D
var cuff_block: Polygon2D
var cuff_tongue_small: Polygon2D
var term99_pod: Label
var wrist_patch: Sprite2D
var canopy: Sprite2D
var canopy_open := false
var lab_plate_text: Label
var pod_hand: Polygon2D
const ANCHOR := Vector2(1235, 900)       # 右腕上约束带的根
const BUCKLE_REST := Vector2(1010, 965)
const STRAP_MAX := 1000.0
const PIVOT := Vector2(1768, 445)         # 释放杆转轴（支架下口）
const LEVER_LEN := 326.0                  # 转轴到挂环
const THETA_MAX := 0.70                   # 约 40°
const SNAP := 72.0
const N_STRAP := 18

# 特写：左腕
var cu_tongue: Sprite2D
var cu_block: Node2D
var cu_cable: Line2D
var has_n1 := false
var TONGUE_PIVOT := Vector2(690, 420)
# 特写：释放杆（伸手）
var reach_hand: Node2D
var hand_rest := Vector2(420, 1100)
var hand_reach := Vector2(1260, 860)
# 实验舱室
var term99_lab: Label
var ghost: Sprite2D
var drip_player: AudioStreamPlayer2D
var hum_player: AudioStreamPlayer2D
var door_light: Polygon2D
# 铭牌
var label_vp: SubViewport
var label_poly: Polygon2D
var flap_poly: Polygon2D
var flap_shadow: Polygon2D
var _flap_fallen := false
var lin_char: Label
const LABEL_RECT := Rect2(450, 290, 1055, 465)   # 镜像后的标签区域
const PEEL_DIR := Vector2(0.915, 0.403)

# 输入
var press := false
var press_pos := Vector2.ZERO
var last_pos := Vector2.ZERO
var press_ms := 0
var moved := 0.0
var drag_kind := ""
var drag_speed := 0.0

# ================================================================ 启动

func _ready() -> void:
	fast = OS.get_cmdline_user_args().has("--test")
	if OS.has_feature("web"):
		var q := str(JavaScriptBridge.eval("location.search"))
		hints_on = q.contains("hints=1")
		fx_low = q.contains("fx=low") or str(JavaScriptBridge.eval("navigator.userAgent")).contains("Android")
		if q.contains("fx=high"):
			fx_low = false
	_build_audio()
	_build_pod()
	_build_cuff()
	_build_lever_cu()
	_build_lab()
	_build_plate()
	_build_term()
	_build_podcu()
	_build_ui()
	for id in shots:
		shots[id].visible = false
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	if fast:
		return
	_show_title()

func dur(x: float) -> float:
	return 0.0 if fast else x

func wait(x: float) -> void:
	if fast:
		await get_tree().process_frame
	else:
		await get_tree().create_timer(x).timeout

func tex(path: String) -> Texture2D:
	for ext in [".jpg", ".png"]:
		if ResourceLoader.exists(path + ext):
			return load(path + ext)
	return null

func art(real: String, ph: String) -> Texture2D:
	## 正式图（N1–N4）到位就用正式图，否则用占位
	var t := tex(real)
	return t if t != null else tex(ph)

# ================================================================ 记录（匿名，只记操作和时间）

func ev(name: String, data = null) -> void:
	var t := (Time.get_ticks_msec() - t_wake) / 1000.0 if t_wake > 0 else 0.0
	rec.ev.append([snappedf(t, 0.1), name] if data == null else [snappedf(t, 0.1), name, data])
	_save_log()

func cnt(name: String, k := 1) -> int:
	rec.n[name] = int(rec.n.get(name, 0)) + k
	_save_log()
	return rec.n[name]

func first(name: String) -> void:
	if not rec.n.has("t_" + name):
		rec.n["t_" + name] = snappedf((Time.get_ticks_msec() - t_wake) / 1000.0, 0.1)
		_save_log()

func _save_log() -> void:
	if OS.has_feature("web") and not fast:
		JavaScriptBridge.eval("try{localStorage.setItem('naowu_proto_log', %s)}catch(e){}" % JSON.stringify(JSON.stringify(rec)))

func summary() -> String:
	var n: Dictionary = rec.n
	var order: Array = []
	var after := false
	var names := {"plate": "铭牌", "term": "终端", "podcu": "舱体", "cables": "线缆", "left": "左门", "right": "右门"}
	for e in rec.ev:
		if e[1] == "out": after = true
		if after and (e[1] == "look" or e[1] == "door") and names.has(e[2]) and not order.has(names[e[2]]):
			order.append(names[e[2]])
	var lines := [
		"苏醒到出舱 %ss · 首次碰约束带 %ss" % [n.get("t_out", "-"), n.get("t_strap", "-")],
		"拖卡舌 %d · 伸手够杆 %d · 扣头没挂准 %d · 拉到一半松手 %d" % [n.get("tongue", 0), n.get("reach", 0), n.get("miss", 0), n.get("half", 0)],
		"独白 一级%s 二级%s 三级%s（%s）" % [n.get("hint1", 0), n.get("hint2", 0), n.get("hint3", 0), "开" if hints_on else "关"],
		"出舱后查看顺序：" + " → ".join(order),
		"撕标签 %s · 回看99 %d 次" % ["全部撕下" if st.peeled else ("撕了一部分" if st.peel > 0.02 else "没撕"), n.get("term", 0)],
		("记忆侵入 出现了 · 之后舱附近点了 %d 次，停留 %ss" % [n.get("ghost_taps", 0), n.get("ghost_dwell", "-")]) if st.intrusion >= 1 else "记忆侵入 没出现",
		"总时长 %ss" % snappedf((Time.get_ticks_msec() - t_wake) / 1000.0, 1),
	]
	return "\n".join(lines)

# ================================================================ 声音

var _cache := {}
var _pool: Array = []
var breath: AudioStreamPlayer
var tinn: AudioStreamPlayer
var vent: AudioStreamPlayer
var strap_snd: AudioStreamPlayer
var creak_snd: AudioStreamPlayer
var peel_snd: AudioStreamPlayer
var tension := 0.0
var _lp: AudioEffectLowPassFilter

func snd(name: String, loop := false) -> AudioStream:
	var key := name + ("#l" if loop else "")
	if _cache.has(key):
		return _cache[key]
	var st_: AudioStream = null
	var p := "res://audio/%s.ogg" % name
	if ResourceLoader.exists(p):
		st_ = load(p)
		if loop and st_ is AudioStreamOggVorbis:
			st_ = st_.duplicate(); st_.loop = true
	_cache[key] = st_
	return st_

func sfx(names, db := 0.0, pitch_var := 0.05, from := 0.0, length := 0.0) -> void:
	## names 可以是一个名字或备选列表（第一个存在的生效）；常用动作每次音高略变，避免机械重复
	if fast:
		return
	var s: AudioStream = null
	for n in (names if names is Array else [names]):
		s = snd(n)
		if s != null:
			break
	if s == null:
		return
	var p: AudioStreamPlayer = null
	for q in _pool:
		if not q.playing:
			p = q; break
	if p == null:
		p = AudioStreamPlayer.new(); add_child(p); _pool.append(p)
	p.stream = s; p.volume_db = db; p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play(from)
	if length > 0.0:
		var pp := p
		get_tree().create_timer(length).timeout.connect(func():
			if pp.stream == s: create_tween().tween_property(pp, "volume_db", -60.0, 0.12).finished.connect(pp.stop))

func _loop_player(name: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new(); add_child(p)
	p.stream = snd(name, true); p.volume_db = db
	return p

func _build_audio() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLowPassFilter:
			_lp = AudioServer.get_bus_effect(0, i)
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new(); AudioServer.add_bus_effect(0, _lp)
	_lp.cutoff_hz = 20000.0
	breath = _loop_player("sfx_breath", -40.0)
	tinn = _loop_player("sfx_tinnitus", -60.0)
	vent = _loop_player("sfx_ventilator", -8.0)
	strap_snd = _loop_player("sfx_strap_drag", -60.0)
	creak_snd = _loop_player("sfx_lever_creak", -60.0)
	peel_snd = _loop_player("sfx_tape_peel", -60.0)

func play_loop(p: AudioStreamPlayer) -> void:
	if p.stream != null and not p.playing and not fast:
		p.play(randf() * max(0.0, p.stream.get_length() - 1.0))

func _process(delta: float) -> void:
	if not started:
		return
	var t := Time.get_ticks_msec() / 1000.0
	# 视线：拖动转动 + 呼吸般的极轻漂移 + 点空处的轻偏（慢慢回中）
	nudge = nudge.lerp(Vector2.ZERO, min(1.0, delta * 1.5))
	var drift := Vector2.ZERO                      # 呼吸式漂移已去掉（盲测：镜头晃动太多）
	var v := look + nudge + drift
	var L: Dictionary = layers.get(shot, {})
	if L.has("far"):
		var k := 0.0 if fx_low else 1.0
		L.far.position = -v * Vector2(14, 6) * k        # 拖动转头的幅度减半
		L.near.position = -v * Vector2(36, 16) * k + jolt
	# 紧张度 → 呼吸
	tension = max(0.0, tension - delta * 0.06)
	if breath.stream != null and breath.playing:
		# 平时几乎听不到，只有紧张（挣扎、惊吓）时才浮上来；不再变调
		var base := -60.0 if st.out else -46.0
		breath.volume_db = lerp(breath.volume_db, base + clamp(tension * 1.4, 0.0, 1.0) * 22.0, delta * 1.5)
	# 拖动声随速度
	drag_speed = lerp(drag_speed, 0.0, min(1.0, delta * 8.0))
	_set_loop_level(strap_snd, drag_speed if drag_kind == "strap" else 0.0, -26.0, 0.0)
	_set_loop_level(creak_snd, drag_speed if drag_kind == "lever" else 0.0, -24.0, 0.0)
	_set_loop_level(peel_snd, drag_speed if drag_kind == "peel" else 0.0, -20.0, 2.0)
	# 约束带物理
	if shot == "pod" or shots.pod.visible:
		_strap_step(delta)
	# 终端“99”轻微故障闪烁（数字不变）
	for l in [term99_pod, term99_lab, term_big]:
		if l != null and l.visible:
			var fl := 0.85 + 0.15 * sin(t * 23.0) * sin(t * 3.1)
			if randf() < 0.01: fl = 0.45
			l.modulate.a = fl
	_tick_ambient(delta)
	_tick_hints(delta)
	if st.intrusion >= 2 and shot == "lab" and not dwell_done:
		ghost_dwell += delta
	if shot == "lab" and st.intrusion == 0 and not busy and lab_time_s() > 40.0 and Time.get_ticks_msec() - press_ms > 3000:
		_maybe_intrusion()

func _set_loop_level(p: AudioStreamPlayer, speed: float, maxdb: float, gain: float) -> void:
	if p.stream == null or fast:
		return
	var a: float = clamp(speed / 900.0 + (0.15 if speed > 30.0 else 0.0), 0.0, 1.0)
	if a > 0.02:
		play_loop(p)
		p.volume_db = lerp(-40.0, maxdb + gain, a)
		p.pitch_scale = 0.9 + a * 0.25
	elif p.playing:
		p.volume_db -= 3.0
		if p.volume_db < -45.0:
			p.stop()

var _tick_t := 3.0
var _drip_t := 4.0
func _tick_ambient(delta: float) -> void:
	# 舱体金属冷却的咔嗒：呼吸机停后偶发，出舱后变少
	_tick_t -= delta
	if _tick_t <= 0.0 and t_wake > 0:
		_tick_t = randf_range(4.0, 9.0) * (2.5 if st.out else 1.0)
		var s := snd("sfx_cool_tick")
		if s != null:
			sfx("sfx_cool_tick", -14.0 if st.out else -8.0, 0.08, randf() * max(0.0, s.get_length() - 0.5), 0.35)
	if st.out and drip_player != null and drip_player.stream != null:
		_drip_t -= delta
		if _drip_t <= 0.0:
			_drip_t = randf_range(3.0, 8.0)
			drip_player.position.x = randf_range(1000, 1400)
			drip_player.play(randf() * max(0.0, drip_player.stream.get_length() - 1.5))
			get_tree().create_timer(1.3).timeout.connect(drip_player.stop)

# ================================================================ 镜头

func _new_shot(id: String, far_tex: Texture2D, near_tex: Texture2D = null) -> Node2D:
	var root := Node2D.new(); add_child(root); shots[id] = root
	var holder := Node2D.new(); root.add_child(holder)
	# 视差会露边，所以整体放大一点
	var over := 1.0 if near_tex == null else 1.07
	holder.scale = Vector2(over, over); holder.position = Vector2(VW, VH) * (1.0 - over) / 2.0
	var far := Node2D.new(); holder.add_child(far)
	var fs := Sprite2D.new(); fs.centered = false; fs.texture = far_tex; far.add_child(fs)
	if far_tex != null:
		fs.scale = Vector2(VW, VH) / far_tex.get_size()
	var near := Node2D.new(); holder.add_child(near)
	if near_tex != null:
		var ns := Sprite2D.new(); ns.centered = false; ns.texture = near_tex; near.add_child(ns)
		layers[id] = {"far": far, "near": near}
	return root

func layer(id: String, which: String) -> Node2D:
	return shots[id].get_child(0).get_child(0 if which == "far" else 1)

func to_layer(id: String, which: String, canvas: Vector2) -> Vector2:
	return layer(id, which).get_global_transform().affine_inverse() * canvas

func show_shot(id: String) -> void:
	for k in shots:
		shots[k].visible = k == id
		shots[k].scale = Vector2.ONE; shots[k].position = Vector2.ZERO; shots[k].modulate.a = 1.0
	shot = id
	look = Vector2.ZERO
	_update_back_zone()

func push(to: String, rect: Rect2) -> void:
	## 镜头推近：当前画面放大到 rect 填满屏幕，同时特写从 rect 的位置长大到全屏
	if busy:
		return
	busy = true
	var from := shot
	parent_of[to] = {"shot": from, "rect": rect}
	ev("look", to)
	var a: Node2D = shots[from]
	var b: Node2D = shots[to]
	var s := VW / rect.size.x
	b.visible = true; b.modulate.a = 0.0
	b.scale = Vector2.ONE / s; b.position = rect.position
	var d := dur(0.42)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(a, "scale", Vector2(s, s), d)
	tw.tween_property(a, "position", -rect.position * s, d)
	tw.tween_property(b, "scale", Vector2.ONE, d)
	tw.tween_property(b, "position", Vector2.ZERO, d)
	tw.tween_property(b, "modulate:a", 1.0, d * 0.6).set_delay(d * 0.25)
	await tw.finished
	if fast:
		await get_tree().process_frame
	show_shot(to)
	busy = false
	_on_enter(to)

func pull() -> void:
	## 返回：特写缩回原处，上一层画面从放大状态拉远
	if busy or not parent_of.has(shot):
		return
	busy = true
	var from := shot
	var info: Dictionary = parent_of[from]
	var to: String = info.shot
	var rect: Rect2 = info.rect
	var a: Node2D = shots[from]
	var b: Node2D = shots[to]
	var s := VW / rect.size.x
	b.visible = true; b.modulate.a = 1.0
	b.scale = Vector2(s, s); b.position = -rect.position * s
	move_child(a, -1)
	var d := dur(0.38)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(b, "scale", Vector2.ONE, d)
	tw.tween_property(b, "position", Vector2.ZERO, d)
	tw.tween_property(a, "scale", Vector2.ONE / s, d)
	tw.tween_property(a, "position", rect.position, d)
	tw.tween_property(a, "modulate:a", 0.0, d * 0.7).set_delay(d * 0.3)
	await tw.finished
	if fast:
		await get_tree().process_frame
	show_shot(to)
	busy = false
	_on_return(from, to)

func glide(id: String, path: Array, zoom: float, secs: float, hold: float) -> void:
	## 镜头沿一串点移动（顺着钢索 / 线缆看过去），然后回到原位
	busy = true
	var r: Node2D = shots[id]
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in path.size():
		var p: Vector2 = path[i]
		var d := dur(secs / path.size())
		tw.tween_property(r, "scale", Vector2(zoom, zoom), d)
		tw.parallel().tween_property(r, "position", Vector2(VW, VH) / 2.0 - p * zoom, d)
	tw.tween_interval(dur(hold))
	tw.tween_property(r, "scale", Vector2.ONE, dur(0.6))
	tw.parallel().tween_property(r, "position", Vector2.ZERO, dur(0.6))
	await tw.finished
	busy = false

func _update_back_zone() -> void:
	if back_zone != null:
		back_zone.visible = parent_of.has(shot) and started and not st.ended

# ================================================================ 舱内（N 主画面）

func _build_pod() -> void:
	var root := _new_shot("pod", tex("res://art/pro/pod_far"), tex("res://art/pro/pod_near"))
	var far := layer("pod", "far")
	var near := layer("pod", "near")
	# 舱罩单独一层：开锁后升起，玩家从这里出去
	canopy = Sprite2D.new(); canopy.centered = false; canopy.texture = tex("res://art/pro/pod_canopy")
	near.add_child(canopy)
	# 终端屏幕：机械扣弹开后亮起残留的“99”
	term99_pod = _num99(Rect2(1282, 360, 140, 88), 64)
	far.add_child(term99_pod); term99_pod.visible = false
	# 右侧钢索：从转轴沿侧板往下
	cable_r = _cable([Vector2(1792, 172), Vector2(1828, 200), Vector2(1846, 560), Vector2(1872, 820), Vector2(1900, 1090)])
	near.add_child(cable_r)
	# 左侧钢索：从左腕机械扣沿舱沿出画面
	near.add_child(_cable([Vector2(372, 842), Vector2(440, 890), Vector2(520, 965), Vector2(560, 1090)]))
	# 锁止块（很小，拉杆时能看到它后退）
	cuff_block = _box(Vector2(352, 822), Vector2(22, 18))
	near.add_child(cuff_block)
	cuff_tongue_small = Polygon2D.new()
	cuff_tongue_small.polygon = PackedVector2Array([Vector2(0, -10), Vector2(76, -10), Vector2(76, 8), Vector2(0, 8)])
	cuff_tongue_small.position = Vector2(268, 805)
	cuff_tongue_small.color = Color(0.72, 0.74, 0.74); cuff_tongue_small.visible = false
	near.add_child(cuff_tongue_small)
	# 灰盒占位块：正式图里看不出是什么，只留逻辑不画（反馈靠手腕回抽和声音）
	cuff_block.self_modulate.a = 0.0; cuff_tongue_small.self_modulate.a = 0.0
	# 释放杆（程序画，能绕转轴摆动）
	lever = Node2D.new(); lever.position = PIVOT; near.add_child(lever)
	var lv := Sprite2D.new(); lv.centered = false; lv.texture = tex("res://art/pro/lever_cut")
	lv.position = Vector2(1700, 430) - PIVOT; lever.add_child(lv)
	var ring := Line2D.new(); ring.width = 5; ring.default_color = Color(0.5, 0.52, 0.53)
	ring.closed = true; ring.points = _circle(Vector2(-14, LEVER_LEN - 7), 11, 18); lever.add_child(ring)
	# 约束带 + 金属扣头
	strap = Line2D.new(); strap.width = 34; strap.default_color = Color(0.06, 0.06, 0.07)
	strap.joint_mode = Line2D.LINE_JOINT_ROUND
	strap.texture_mode = Line2D.LINE_TEXTURE_NONE
	near.add_child(strap)
	var edge := Line2D.new(); edge.name = "edge"; edge.width = 3; edge.default_color = Color(0.3, 0.3, 0.33, 0.6)
	strap.add_child(edge)
	buckle = Node2D.new(); near.add_child(buckle)
	var n4s := tex("res://art/pro/n4_strap")
	var n4b := tex("res://art/pro/n4_buckle")
	if n4s != null and n4b != null:
		# 正式 N4：带身用平铺纹理，扣头用切出来的图（原点在扣框中心）
		strap.texture = n4s; strap.texture_mode = Line2D.LINE_TEXTURE_TILE
		strap.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		strap.default_color = Color(0.82, 0.82, 0.86); strap.width = 40
		strap.joint_mode = Line2D.LINE_JOINT_ROUND
		edge.visible = false
		var bs := Sprite2D.new(); bs.texture = n4b; bs.centered = false; bs.scale = Vector2(0.5, 0.5)
		bs.position = -Vector2(31.6, 28.7); buckle.add_child(bs)
		hook_off = Vector2(64.4, -12.1)
	else:
		var frame := Line2D.new(); frame.width = 8; frame.default_color = Color(0.7, 0.72, 0.72); frame.closed = true
		frame.points = PackedVector2Array([Vector2(-22, -26), Vector2(22, -26), Vector2(22, 26), Vector2(-22, 26)])
		buckle.add_child(frame)
		var hook := Line2D.new(); hook.width = 7; hook.default_color = Color(0.78, 0.8, 0.8)
		hook.points = PackedVector2Array([Vector2(22, -14), Vector2(48, -18), Vector2(62, -2), Vector2(56, 16), Vector2(42, 18)])
		buckle.add_child(hook)
	buckle.position = BUCKLE_REST
	for i in N_STRAP:
		var p := ANCHOR.lerp(BUCKLE_REST, float(i) / (N_STRAP - 1))
		strap_pts.append(p); strap_prev.append(p)
	_strap_rest_shape()
	# 左手腕（机械扣弹开时手腕往回抽一下）
	wrist_patch = Sprite2D.new(); wrist_patch.centered = false
	wrist_patch.texture = tex("res://art/pro/wrist_patch"); wrist_patch.position = Vector2(120, 720); wrist_patch.visible = false
	near.add_child(wrist_patch)
	near.move_child(wrist_patch, 1)

func _num99(r: Rect2, fs: int) -> Label:
	var l := Label.new(); l.text = "99"; l.position = r.position; l.size = r.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(0.55, 0.85, 0.65))
	l.add_theme_color_override("font_shadow_color", Color(0.3, 0.9, 0.5, 0.5))
	l.add_theme_constant_override("shadow_outline_size", 10)
	var bg := ColorRect.new(); bg.color = Color(0.05, 0.12, 0.09, 0.85); bg.size = r.size; bg.show_behind_parent = true
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; l.add_child(bg)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _cable(pts: Array) -> Line2D:
	var c := Line2D.new(); c.width = 7; c.default_color = Color(0.05, 0.05, 0.06)
	c.points = PackedVector2Array(pts)
	var h := Line2D.new(); h.width = 2; h.default_color = Color(0.45, 0.47, 0.5, 0.5)
	h.points = PackedVector2Array(pts.map(func(p): return p + Vector2(-2, -2))); c.add_child(h)
	return c

func _box(pos: Vector2, size: Vector2) -> Polygon2D:
	var b := Polygon2D.new()
	b.polygon = PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])
	b.color = Color(0.4, 0.42, 0.43)
	return b

func _circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var a := PackedVector2Array()
	for i in n:
		a.append(c + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return a

func ring_pos() -> Vector2:
	return PIVOT + Vector2(-16, LEVER_LEN).rotated(st.theta)

func _strap_rest_shape() -> void:
	# 静止：带子从右腕绕过来搭在腿上
	var c := (ANCHOR + BUCKLE_REST) / 2.0 + Vector2(0, 28)
	for i in N_STRAP:
		var t := float(i) / (N_STRAP - 1)
		var p := ANCHOR.lerp(c, t).lerp(c.lerp(BUCKLE_REST, t), t)
		strap_pts[i] = p; strap_prev[i] = p

var strap_idle := true
var buckle_target := BUCKLE_REST
var hook_off := Vector2.ZERO               # 扣框中心 → 钩口（N4 时钩口挂在挂环上）

func _strap_step(delta: float) -> void:
	var n := N_STRAP
	if strap_idle and not st.hooked:
		var c := (ANCHOR + buckle.position) / 2.0 + Vector2(0, 28)
		for i in n:
			var t := float(i) / (n - 1)
			var p := ANCHOR.lerp(c, t).lerp(c.lerp(buckle.position, t), t)
			strap_pts[i] = strap_pts[i].lerp(p, min(1.0, delta * 12.0)); strap_prev[i] = strap_pts[i]
	else:
		var end: Vector2 = (ring_pos() - hook_off.rotated(buckle.rotation) + (Vector2.ZERO if hook_off != Vector2.ZERO else Vector2(10, 4))) if st.hooked else buckle_target
		buckle.position = end
		var d := ANCHOR.distance_to(end)
		var seg: float = clamp(d * 1.12, 240.0, STRAP_MAX) / (n - 1)
		var g := Vector2(0, 1800) * delta * delta
		for i in range(1, n - 1):
			var p: Vector2 = strap_pts[i]
			var v: Vector2 = (p - strap_prev[i]) * 0.96
			strap_prev[i] = p
			strap_pts[i] = p + v + g
		for _k in 14:
			strap_pts[0] = ANCHOR; strap_pts[n - 1] = end
			for i in n - 1:
				var a: Vector2 = strap_pts[i]; var b: Vector2 = strap_pts[i + 1]
				var dd := b - a; var l := dd.length()
				if l < 0.001: continue
				var diff := (l - seg) / l * 0.5
				if i > 0: strap_pts[i] = a + dd * diff
				if i + 1 < n - 1: strap_pts[i + 1] = b - dd * diff
		strap_pts[0] = ANCHOR; strap_pts[n - 1] = end
	# 画的时候平滑几遍：物理点在松弛时会折成锯齿，带子纹理一折就像拧麻花
	var sm: Array = strap_pts.duplicate()
	for _k in 3:
		for i in range(1, n - 1):
			sm[i] = sm[i].lerp((sm[i - 1] + sm[i + 1]) * 0.5, 0.6)
	strap.points = PackedVector2Array(sm)
	var e: Line2D = strap.get_node("edge")
	e.points = PackedVector2Array(strap_pts.map(func(p): return p + Vector2(0, -12)))
	# 扣头朝向跟着带子末端
	var dir: Vector2 = strap_pts[n - 1] - strap_pts[n - 3]
	buckle.rotation = dir.angle()
	lever.rotation = st.theta
	# 钢索随拉杆绷紧
	var k: float = st.theta / THETA_MAX
	cable_r.points = PackedVector2Array([Vector2(1792, 172), Vector2(1828, 200), Vector2(1846 - 10 * k, 560), Vector2(1872 - 6 * k, 820), Vector2(1900, 1090)])
	cable_r.get_child(0).points = PackedVector2Array(Array(cable_r.points).map(func(p): return p + Vector2(-2, -2)))
	if not st.unlocked:
		cuff_block.position = Vector2(-10, 10) * k

# ---------------------------------------------------------------- 舱内：输入

func pod_grab(p: Vector2) -> String:
	var q := to_layer("pod", "near", p)
	if st.hooked and (q.distance_to(ring_pos()) < 110.0 or q.distance_to(buckle.position) < 110.0):
		return "lever"
	if not st.hooked and q.distance_to(buckle.position) < 95.0:
		return "strap"
	# 拖带子中段也算拿起带子（手指不必正好按在扣头上）
	if not st.hooked:
		for i in range(N_STRAP / 2, N_STRAP):
			if q.distance_to(strap_pts[i]) < 50.0:
				return "strap"
	return ""

func pod_drag(p: Vector2, kind: String) -> void:
	var q := to_layer("pod", "near", p)
	if kind == "strap":
		if strap_idle:
			strap_idle = false
			st.strap_touched = true; first("strap"); cnt("strap_grab")
			ev("strap_grab")
		var off := q - ANCHOR
		if off.length() > STRAP_MAX:
			q = ANCHOR + off.normalized() * STRAP_MAX
		var old := buckle_target
		buckle_target = q
		_buckle_clinks(old, q)
		var dr: float = min(q.distance_to(ring_pos()), (q + hook_off.rotated(buckle.rotation)).distance_to(ring_pos()))
		nearest_ring = min(nearest_ring, dr)
		if dr < SNAP:
			st.hooked = true
			drag_kind = "lever"
			sfx(["sfx_buckle_clink", "sfx_key_press"], -2.0, 0.08)
			_vibrate(25)
			ev("hooked")
			first("hooked")
	elif kind == "lever":
		var v := q - PIVOT
		var d0 := Vector2(-16, LEVER_LEN).normalized()
		var th: float = atan2(d0.x * v.y - d0.y * v.x, d0.dot(v))
		th = clamp(th, 0.0, THETA_MAX)
		var old_th: float = st.theta
		st.theta = lerp(old_th, th, 0.6)
		if abs(st.theta - old_th) > 0.002:
			tension = min(1.0, tension + 0.01)
		if st.theta > max_theta:
			max_theta = st.theta
			if not st.unlocked and st.theta > THETA_MAX * 0.25 and old_th <= THETA_MAX * 0.25:
				sfx(["sfx_cable_tense"], -6.0, 0.05, 0.0, 1.2)
		if st.theta >= THETA_MAX * 0.985 and old_th < THETA_MAX * 0.985:
			sfx(["sfx_lever_end", "sfx_lever"], -2.0)
			if not st.unlocked:
				_unlock()

var nearest_ring := 9999.0
var max_theta := 0.0
var _last_clink_ms := 0

func _buckle_clinks(a: Vector2, b: Vector2) -> void:
	## 扣头碰到金属（把手、舱沿）时轻响一下，碰哪里音色不同
	var now := Time.get_ticks_msec()
	if now - _last_clink_ms < 220:
		return
	var rims := [[Rect2(1440, 700, 120, 120), 0.0, 1.15], [Rect2(1700, 700, 110, 110), 2.0, 1.3], [Rect2(400, 690, 200, 80), -2.0, 0.9]]
	for r in rims:
		if r[0].has_point(b) and not r[0].has_point(a):
			_last_clink_ms = now
			sfx(["sfx_buckle_clink", "sfx_key_press"], r[1] - 4.0, 0.04)
			return

func pod_release(kind: String) -> void:
	if kind == "strap" and not st.hooked:
		strap_idle = true
		# 没挂上：扣头顺势滑下来，落回腿上原处，可以马上再试
		buckle.position = buckle_target
		var tw := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(buckle, "position", BUCKLE_REST, dur(0.5))
		if nearest_ring < 220.0:
			cnt("miss"); ev("miss", snappedf(nearest_ring, 1))
			sfx(["sfx_buckle_clink", "sfx_key_press"], -8.0, 0.1)    # 顺着把手滑下来
		nearest_ring = 9999.0
	elif kind == "lever":
		if st.theta > 0.05:
			if not st.unlocked or st.theta < THETA_MAX * 0.98:
				if not st.unlocked:
					cnt("half"); ev("half", snappedf(st.theta / THETA_MAX, 0.01))
			var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_method(func(v): st.theta = v, st.theta, 0.0, dur(0.35))
			sfx(["sfx_lever_creak"], -14.0, 0.1, 0.0, 0.3)
		max_theta = 0.0

func pod_tap(p: Vector2) -> bool:
	var q := to_layer("pod", "near", p)
	var f := to_layer("pod", "far", p)
	if not st.unlocked:
		if Rect2(130, 760, 330, 230).has_point(q):
			push("cuff", _rect_on_canvas("pod", Rect2(40, 720, 640, 360)))
			return true
		if not st.hooked and Rect2(1660, 400, 190, 420).has_point(q):
			push("lever_cu", _rect_on_canvas("pod", Rect2(853, 150, 1067, 600)))
			return true
		if not st.hooked and _near_strap(q):
			# 点一下约束带：扣头跳一下、碰响，暗示它是能拿起来的
			var tw := create_tween()
			tw.tween_property(buckle, "position", BUCKLE_REST + Vector2(0, -14), 0.08)
			tw.tween_property(buckle, "position", BUCKLE_REST, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			sfx(["sfx_buckle_clink", "sfx_key_press"], -8.0, 0.1)
			ev("strap_tap")
			return true
		if st.hooked and Rect2(1600, 380, 300, 520).has_point(q):
			sfx(["sfx_lever_creak"], -16.0, 0.1, 0.0, 0.25)
			return true
		_tug()
		return true
	elif canopy_open:
		# 舱罩已经升起：点哪里都是起身出舱
		_exit_pod()
		return true
	return false

func _rect_on_canvas(id: String, r: Rect2) -> Rect2:
	# 近景层坐标里的区域 → 屏幕上的区域（考虑放大和视差位置）
	var tr := layer(id, "near").get_global_transform()
	return Rect2(tr * r.position, (tr * r.end) - (tr * r.position))

func _unlock() -> void:
	st.unlocked = true
	first("unlock"); ev("unlock")
	sfx(["sfx_cuff_open", "sfx_lever"], 0.0, 0.02)
	_vibrate(60)
	tension = max(0.0, tension - 0.4)
	# 锁止块退到底、卡舌弹开、手腕抽回
	cuff_block.position = Vector2(-14, 14)
	cuff_tongue_small.visible = true
	cuff_tongue_small.rotation = -0.35
	wrist_patch.visible = true
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(wrist_patch, "position", Vector2(92, 745), dur(0.25))
	# 舱内灯一暗，终端亮起残留的“99”
	var near := layer("pod", "near"); var far := layer("pod", "far")
	var tl := create_tween()
	tl.tween_property(far, "modulate", Color(0.55, 0.55, 0.6), dur(0.12))
	tl.parallel().tween_property(near, "modulate", Color(0.62, 0.62, 0.66), dur(0.12))
	tl.tween_property(far, "modulate", Color(0.8, 0.8, 0.82), dur(0.5))
	tl.parallel().tween_property(near, "modulate", Color(0.84, 0.84, 0.86), dur(0.5))
	tl.tween_callback(func():
		term99_pod.visible = true
		sfx(["sfx_term_on", "sfx_relay_unlock"], -14.0, 0.0, 0.0, 0.8))
	# 舱罩泄压升起：先一顿，再缓缓抬出视野
	tl.tween_interval(dur(0.5))
	tl.tween_callback(func(): sfx(["sfx_cable_tense"], -10.0, 0.0, 0.0, 1.4); sfx(["sfx_machine_stop"], -18.0, 0.0, 5.0, 1.6))
	tl.tween_property(canopy, "position", Vector2(0, -14), dur(0.15))
	tl.tween_interval(dur(0.3))
	tl.tween_property(canopy, "position", Vector2(0, -330), dur(1.8)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tl.parallel().tween_property(canopy, "modulate:a", 0.0, dur(1.0)).set_delay(dur(0.8))
	tl.tween_callback(func(): canopy_open = true; ev("canopy_open"))
	cu_state_unlocked()

func _exit_pod() -> void:
	busy = true
	st.out = true
	first("out"); ev("out")
	var r: Node2D = shots.pod
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(r, "scale", Vector2(1.25, 1.25), dur(0.9))
	tw.parallel().tween_property(r, "position", Vector2(-240, -60), dur(0.9))
	tw.parallel().tween_property(black, "color:a", 1.0, dur(0.9))
	await tw.finished
	sfx(["sfx_barefoot"], -6.0, 0.05, 0.0, 0.5)
	await wait(0.35)
	sfx(["sfx_barefoot"], -9.0, 0.05, 0.6, 0.5)
	show_shot("lab")
	_enter_lab()
	var tb := create_tween()
	tb.tween_property(black, "color:a", 0.0, dur(1.0))
	await tb.finished
	busy = false
	say("我叫林霁。")

func _vibrate(ms: int) -> void:
	if not fast:
		Input.vibrate_handheld(ms)

# ================================================================ 特写：左腕机械扣（N1）

func _build_cuff() -> void:
	has_n1 = tex("res://art/pro/n1") != null
	if has_n1:
		TONGUE_PIVOT = Vector2(600, 470)
	_new_shot("cuff", art("res://art/pro/n1", "res://art/pro/cuff_ph"))
	var far := layer("cuff", "far")
	if has_n1:
		# 正式 N1：锁止块、卡舌是从原图切出的独立图层；钢索画在原图里，这里只留一条看不见的线做点击区
		cu_cable = Line2D.new(); cu_cable.width = 0.0
		cu_cable.points = PackedVector2Array([Vector2(1040, 560), Vector2(1270, 690), Vector2(1540, 870), Vector2(1920, 1010)])
		far.add_child(cu_cable)
		cu_block = Sprite2D.new(); cu_block.centered = false; cu_block.texture = tex("res://art/pro/n1_block")
		far.add_child(cu_block)
		cu_tongue = Sprite2D.new(); cu_tongue.centered = false; cu_tongue.texture = tex("res://art/pro/n1_tongue")
		cu_tongue.position = TONGUE_PIVOT; cu_tongue.offset = -TONGUE_PIVOT
		far.add_child(cu_tongue)
		return
	# 占位图上画出结构：卡舌、锁止块、滑槽、钢索
	var rail := _box(Vector2(905, 360), Vector2(160, 26)); rail.color = Color(0.22, 0.23, 0.24); far.add_child(rail)
	cu_cable = _cable([Vector2(990, 330), Vector2(1250, 470), Vector2(1600, 700), Vector2(1960, 960)])
	cu_cable.width = 16; far.add_child(cu_cable)
	var blk := _box(Vector2(905, 285), Vector2(90, 80)); blk.color = Color(0.48, 0.5, 0.52); far.add_child(blk)
	cu_block = blk
	cu_tongue = Sprite2D.new()
	var at := AtlasTexture.new(); at.atlas = far.get_child(0).texture; at.region = Rect2(660, 200, 260, 230)
	cu_tongue.texture = at; cu_tongue.centered = false
	cu_tongue.offset = Vector2(660, 200) - TONGUE_PIVOT; cu_tongue.position = TONGUE_PIVOT
	far.add_child(cu_tongue)

func cu_state_unlocked() -> void:
	cu_block.position = Vector2(58, 27)
	cu_tongue.rotation = -0.32

func tongue_rect() -> Rect2:
	return Rect2(570, 240, 430, 350) if has_n1 else Rect2(640, 180, 320, 280)

func cuff_grab(p: Vector2) -> String:
	if tongue_rect().has_point(p):
		return "tongue"
	return ""

var _tongue_hits := 0
func cuff_drag(p: Vector2) -> void:
	if st.unlocked:
		return
	# 拖不动：卡舌只晃 1–2 毫米，发出闷响
	var dy: float = clamp((press_pos.y - p.y) / 400.0, -1.0, 1.0)
	cu_tongue.rotation = -0.025 * dy + sin(Time.get_ticks_msec() * 0.06) * 0.004

func cuff_drag_start() -> void:
	if st.unlocked:
		return
	cnt("tongue"); ev("tongue")
	tension = min(1.0, tension + 0.18)
	sfx(["sfx_tongue_stuck", "sfx_breaker"], -4.0, 0.08, 0.0, 0.35)

func cuff_release() -> void:
	if st.unlocked:
		return
	var tw := create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(cu_tongue, "rotation", 0.0, dur(0.4))
	sfx(["sfx_tongue_stuck", "sfx_breaker"], -12.0, 0.12, 0.0, 0.2)

func cuff_tap(p: Vector2) -> bool:
	# 点锁止块或钢索：顺着钢索看过去
	var on_cable := false
	var pts := cu_cable.points
	for i in pts.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p) < 60.0:
			on_cable = true
	var block_r := Rect2(870, 425, 190, 195) if has_n1 else Rect2(890, 270, 130, 120)
	if on_cable or block_r.has_point(p):
		ev("follow_cable")
		await pull()
		var path := [Vector2(360, 860), Vector2(300, 1000), Vector2(1600, 900), Vector2(1840, 640), Vector2(1760, 520)]
		st.lever_seen = true; first("lever_seen")
		await glide("pod", path, 1.7, 2.6, 0.9)
		return true
	return false

# ================================================================ 特写：释放杆（N2）

func _build_lever_cu() -> void:
	_new_shot("lever_cu", art("res://art/pro/n2", "res://art/pro/lever_ph"))
	var far := layer("lever_cu", "far")
	if tex("res://art/pro/n2_hand") != null:
		# 正式 N2：右手是切出来的图层，伸到极限停住、手指发抖
		var hs := Sprite2D.new(); hs.centered = false; hs.texture = tex("res://art/pro/n2_hand")
		reach_hand = hs; far.add_child(hs)
		hand_rest = Vector2.ZERO; hand_reach = Vector2(46, -18)
		return
	# 占位：伸到极限还差一截
	var ph := Polygon2D.new(); reach_hand = ph
	ph.polygon = PackedVector2Array([Vector2(-420, 120), Vector2(-60, -40), Vector2(40, -70), Vector2(120, -60), Vector2(150, -30), Vector2(90, 0), Vector2(-20, 30), Vector2(-300, 260)])
	ph.color = Color(0.78, 0.66, 0.6)
	reach_hand.position = hand_rest
	far.add_child(reach_hand)

func lever_cu_tap(p: Vector2) -> bool:
	if Rect2(1100, 0, 450, 900).has_point(p) or Rect2(300, 700, 700, 380).has_point(p):
		_reach()
		return true
	return false

func _reach() -> void:
	busy = true
	var n := cnt("reach"); ev("reach")
	st.lever_seen = true; first("lever_seen")
	tension = min(1.0, tension + 0.2)
	sfx(["sfx_strain", "sfx_strap_drag"], -16.0, 0.08, randf() * 6.0, 0.45)   # 伸手：布料摩擦，不再每次喘一口
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(reach_hand, "position", hand_reach, dur(0.7))
	tw.parallel().tween_property(shots.lever_cu, "position", Vector2(-40, -10), dur(0.7))
	for i in 6:
		tw.tween_property(reach_hand, "position", hand_reach + Vector2(3 if i % 2 == 0 else -3, 2 if i % 2 else -2), dur(0.07))
	tw.tween_interval(dur(0.2))
	tw.tween_property(reach_hand, "position", hand_rest, dur(0.6)).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(shots.lever_cu, "position", Vector2.ZERO, dur(0.6))
	await tw.finished
	busy = false
	if hints_on and n == 3 and not st.strap_touched:
		cnt("hint1"); ev("hint1")
		say("还是差一点……")

# ================================================================ 实验舱室

func _build_lab() -> void:
	_new_shot("lab", tex("res://art/pro/lab_far"), tex("res://art/pro/lab_near"))
	var far := layer("lab", "far"); var near := layer("lab", "near")
	term99_lab = _num99(Rect2(1296, 438, 124, 94), 54)
	near.add_child(term99_lab)
	# 舱尾铭牌上远远能看到标签上的名字（和铭牌特写一致；撕下后变成刻字“纪衡”）
	lab_plate_text = Label.new(); lab_plate_text.text = "林　霁"
	lab_plate_text.position = Vector2(854, 774); lab_plate_text.size = Vector2(110, 58)
	lab_plate_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lab_plate_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab_plate_text.add_theme_font_size_override("font_size", 24)
	lab_plate_text.add_theme_color_override("font_color", Color(0.12, 0.12, 0.14, 0.85))
	lab_plate_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	near.add_child(lab_plate_text)
	# 记忆侵入：舱里一团躺着的模糊人形（看不出性别、衣着和姿势细节）
	ghost = Sprite2D.new(); ghost.texture = _ghost_tex(); ghost.position = Vector2(968, 560)
	ghost.modulate = Color(1, 1, 1, 0.0)
	near.add_child(ghost)
	if not fx_low:
		var dust := CPUParticles2D.new(); dust.amount = 40; dust.lifetime = 9.0
		dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE; dust.emission_rect_extents = Vector2(900, 450)
		dust.position = Vector2(960, 520); dust.gravity = Vector2(0, 2); dust.initial_velocity_min = 2; dust.initial_velocity_max = 8
		dust.direction = Vector2(1, -0.2); dust.spread = 180; dust.scale_amount_min = 1.5; dust.scale_amount_max = 3.5
		dust.color = Color(0.8, 0.75, 0.7, 0.18)
		far.add_child(dust)
	door_light = Polygon2D.new(); door_light.color = Color(0.85, 0.9, 0.8, 0.0); far.add_child(door_light)
	hum_player = AudioStreamPlayer2D.new(); hum_player.position = Vector2(1360, 600)
	hum_player.stream = snd("sfx_term_hum", true); hum_player.max_distance = 2600; hum_player.attenuation = 1.6
	near.add_child(hum_player)
	drip_player = AudioStreamPlayer2D.new(); drip_player.position = Vector2(1190, 100)
	drip_player.stream = snd("sfx_drip"); drip_player.max_distance = 3000; drip_player.volume_db = -6
	far.add_child(drip_player)

var lab_time := 0.0
var ghost_dwell := 0.0
var dwell_done := false
var _lab_closeups := 0

func _enter_lab() -> void:
	term99_lab.visible = true
	lab_enter_ms = Time.get_ticks_msec()
	if hum_player.stream != null and not fast:
		hum_player.volume_db = -18.0; hum_player.play()
	var tw := create_tween()

func lab_tap(p: Vector2) -> bool:
	var q := to_layer("lab", "near", p)
	var f := to_layer("lab", "far", p)
	if st.intrusion >= 2 and Rect2(620, 120, 580, 780).has_point(q):
		cnt("ghost_taps")
	if Rect2(830, 755, 170, 105).has_point(q):
		push("plate", _rect_on("lab", "near", Rect2(790, 737, 240, 135)))
		return true
	if Rect2(1268, 420, 190, 380).has_point(q):
		cnt("term")
		push("term", _rect_on("lab", "near", Rect2(1120, 400, 480, 270)))
		return true
	if Rect2(1060, 60, 300, 560).has_point(f) and not Rect2(620, 120, 580, 780).has_point(q):
		ev("look", "cables")
		_lab_closeups += 1
		await glide("lab", [Vector2(1180, 500), Vector2(1190, 260), Vector2(1190, 150)], 1.9, 2.2, 1.6)
		if drip_player.stream != null and not fast:
			drip_player.position.x = 1190
			drip_player.play(randf() * max(0.0, drip_player.stream.get_length() - 1.5))
		_maybe_intrusion()
		return true
	if Rect2(620, 120, 580, 780).has_point(q):
		push("podcu", _rect_on("lab", "near", Rect2(640, 330, 560, 315)))
		return true
	if Rect2(60, 110, 290, 790).has_point(f):
		_open_door("left", f)
		return true
	if Rect2(1640, 130, 270, 780).has_point(f):
		_open_door("right", f)
		return true
	return false

func _ghost_tex() -> Texture2D:
	## 一团躺着的模糊人形：头 + 躯干的柔和暗影，没有任何细节
	var w := 220; var h := 420
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p := Vector2(x - w / 2.0, y)
			var head: float = 1.0 - clamp((p - Vector2(0, 62)).length() / 52.0, 0.0, 1.0)
			var bw := 66.0 - (y - 110) * 0.05
			var body: float = 1.0 - clamp(max(abs(p.x) / bw, abs(y - 260) / 150.0), 0.0, 1.0)
			var a: float = clamp(max(head * 1.6, body * 1.3), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.02, 0.025, 0.03, a * a * 0.9))
	return ImageTexture.create_from_image(img)

func _rect_on(id: String, which: String, r: Rect2) -> Rect2:
	var tr := layer(id, which).get_global_transform()
	return Rect2(tr * r.position, (tr * r.end) - (tr * r.position))

func _maybe_intrusion() -> void:
	## 出舱后第一次回头看空的实验舱：舱里好像躺着一个人形，“放松”在脑子里响一下；再看是空的
	if st.intrusion != 0 or shot != "lab" or lab_time_s() < 10.0:
		return
	st.intrusion = 1
	ev("intrusion")
	# 惊吓前先静：环境声压低约 1 秒
	var tw := create_tween()
	tw.tween_property(hum_player, "volume_db", -40.0, dur(0.4))
	tw.parallel().tween_property(breath, "volume_db", -50.0, dur(0.4))
	tw.tween_interval(dur(0.8))
	tw.tween_property(ghost, "modulate:a", 0.7, dur(0.5))
	tw.tween_callback(func():
		if st.intrusion == 1: st.intrusion = 2
		tension = 0.8
		ghost_dwell = 0.0
		sfx(["vo_relax", "vo_m01", "sfx_memory_in"], -14.0, 0.0))
	tw.tween_interval(dur(2.6))
	tw.tween_callback(_ghost_gone)

func _ghost_gone() -> void:
	if ghost.modulate.a <= 0.0:
		return
	ghost.modulate.a = 0.0
	if hum_player.playing or fast:
		create_tween().tween_property(hum_player, "volume_db", -18.0, dur(1.0))

func lab_time_s() -> float:
	return (Time.get_ticks_msec() - lab_enter_ms) / 1000.0

var lab_enter_ms := 0

func _open_door(which: String, f: Vector2) -> void:
	busy = true
	ev("door", which)
	sfx(["sfx_door_iron", "sfx_door_slide"], -4.0, 0.02, 0.0, 2.5)
	var x := 335.0 if which == "left" else 1655.0
	var sgn := 1.0 if which == "left" else -1.0
	door_light.polygon = PackedVector2Array([Vector2(x, 160), Vector2(x + 6 * sgn, 160), Vector2(x + 6 * sgn, 880), Vector2(x, 880)])
	var tw := create_tween()
	tw.tween_property(door_light, "color:a", 0.8, dur(0.6))
	tw.parallel().tween_method(func(w): door_light.polygon = PackedVector2Array([Vector2(x, 150), Vector2(x + w * sgn, 150), Vector2(x + w * sgn * 1.4, 900), Vector2(x, 890)]), 4.0, 26.0, dur(1.4))
	tw.tween_interval(dur(1.6))
	tw.tween_property(black, "color:a", 1.0, dur(1.4))
	await tw.finished
	_end()

# ================================================================ 特写：铭牌

func _build_plate() -> void:
	_new_shot("plate", tex("res://art/pro/plate_base"))
	var far := layer("plate", "far")
	# 刻在铭牌上的名字（客观信息，稳定可复查）
	for c in [["纪", Vector2(560, 390)], ["衡", Vector2(1010, 390)]]:
		var eng := _plate_char(c[0], c[1])
		eng.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08, 0.6))
		eng.add_theme_color_override("font_shadow_color", Color(0.8, 0.82, 0.8, 0.3))
		eng.add_theme_constant_override("shadow_offset_x", 2); eng.add_theme_constant_override("shadow_offset_y", 3)
		far.add_child(eng)
	# 标签：用一个子视口画好（纸 + “林霁”），再当贴图贴到可撕的多边形上
	label_vp = SubViewport.new(); label_vp.size = Vector2i(1920, 1080); label_vp.transparent_bg = true
	label_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(label_vp)
	var paper := Sprite2D.new(); paper.centered = false; paper.texture = tex("res://art/pro/plate_label")
	paper.scale = Vector2(VW, VH) / paper.texture.get_size(); label_vp.add_child(paper)
	lin_char = _plate_char("林", Vector2(640, 380)); label_vp.add_child(lin_char)
	label_vp.add_child(_plate_char("霁", Vector2(1000, 380)))
	label_poly = Polygon2D.new(); label_poly.texture = label_vp.get_texture()
	far.add_child(label_poly)
	flap_shadow = Polygon2D.new(); flap_shadow.color = Color(0, 0, 0, 0.35); far.add_child(flap_shadow)
	flap_poly = Polygon2D.new(); flap_poly.texture = tex("res://art/pro/plate_label")
	flap_poly.color = Color(0.78, 0.76, 0.72)          # 纸背：同一张纸，暗一点，没有字
	far.add_child(flap_poly)
	_peel_update()

func _plate_char(c: String, pos: Vector2) -> Label:
	var l := Label.new(); l.text = c; l.position = pos; l.size = Vector2(300, 260)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 150)
	l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12, 0.92))
	return l

func _peel_update() -> void:
	## 从左上角翘起处撕：折线垂直于对角线，已撕部分沿折线翻过去成为纸背
	var c := LABEL_RECT.position
	var dmax := (LABEL_RECT.size).dot(PEEL_DIR)
	var d: float = st.peel * dmax
	var rect := PackedVector2Array([c, c + Vector2(LABEL_RECT.size.x, 0), LABEL_RECT.end, c + Vector2(0, LABEL_RECT.size.y)])
	if st.peeled:
		label_poly.visible = false
		if not _flap_fallen:
			# 整张撕下：纸片翻着掉出画面
			_flap_fallen = true
			flap_shadow.visible = false
			var c0: Vector2 = LABEL_RECT.get_center()
			var tw := create_tween().set_parallel()
			tw.tween_property(flap_poly, "position", Vector2(-120, 900), dur(0.9)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(flap_poly, "modulate:a", 0.0, dur(0.9))
			if lab_plate_text != null:
				lab_plate_text.text = "纪　衡"; lab_plate_text.add_theme_color_override("font_color", Color(0.15, 0.15, 0.16, 0.75))
		return
	# 半平面 (x - c)·u > d 的部分是还贴着的
	var n := PEEL_DIR
	var o := c + n * d
	var big := 5000.0
	var t := Vector2(-n.y, n.x)
	var keep := PackedVector2Array([o + t * big, o + t * big + n * big, o - t * big + n * big, o - t * big])
	var cut := PackedVector2Array([o + t * big, o - t * big, o - t * big - n * big, o + t * big - n * big])
	var k := Geometry2D.intersect_polygons(rect, keep)
	label_poly.polygon = k[0] if k.size() > 0 else PackedVector2Array()
	label_poly.uv = label_poly.polygon
	var f := Geometry2D.intersect_polygons(rect, cut)
	var flap := PackedVector2Array()
	var uv := PackedVector2Array()
	var ts: Vector2 = flap_poly.texture.get_size() / Vector2(VW, VH) if flap_poly.texture != null else Vector2.ONE
	if f.size() > 0:
		for p in f[0]:
			var dist: float = (p - o).dot(n)
			flap.append(p - n * dist * 2.0 * 0.85)     # 翻过去，略有卷曲
			uv.append(Vector2(VW - p.x, p.y) * ts)     # 纸背 = 纸的镜像
	flap_poly.polygon = flap; flap_poly.uv = uv
	var sh := PackedVector2Array()
	for p in flap: sh.append(p + Vector2(10, 14))
	flap_shadow.polygon = sh

func plate_grab(p: Vector2) -> String:
	if st.peeled:
		return ""
	var c := LABEL_RECT.position
	var d: float = (p - c).dot(PEEL_DIR)
	var dmax := (LABEL_RECT.size).dot(PEEL_DIR)
	# 按在翘起的角上，或按在当前撕开的边附近
	if p.distance_to(c) < 160.0 or (LABEL_RECT.grow(40).has_point(p) and abs(d - st.peel * dmax) < 150.0 and st.peel > 0.02):
		return "peel"
	return ""

func plate_drag(p: Vector2) -> void:
	var c := LABEL_RECT.position
	var dmax := (LABEL_RECT.size).dot(PEEL_DIR)
	var d: float = clamp((p - c).dot(PEEL_DIR) / dmax, 0.0, 1.0)
	if d > st.peel:
		if st.peel < 0.01:
			first("peel"); ev("peel_start")
		st.peel = d
		if st.peel >= 0.97:
			st.peel = 1.0
			st.peeled = true
			ev("peeled")
			sfx(["sfx_tape_peel"], -6.0, 0.05, 1.4, 0.4)
		_peel_update()

func plate_release() -> void:
	if st.peel > 0.0 and not st.peeled:
		ev("peel_pause", snappedf(st.peel, 0.01))   # 撕一半松手：标签停在那里不弹回

var plate_stare := 0.0
var _glitched := false

# ================================================================ 特写：终端 / 舱体

var term_big: Label
func _build_term() -> void:
	_new_shot("term", tex("res://art/pro/term_ph"))
	term_big = _num99(Rect2(735, 175, 440, 330), 200)
	layer("term", "far").add_child(term_big)
	var scan := ColorRect.new(); scan.color = Color(0, 0, 0, 0.12); scan.size = Vector2(440, 330); scan.position = Vector2(0, 0)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	term_big.add_child(scan)

func _build_podcu() -> void:
	_new_shot("podcu", tex("res://art/pro/podcu_ph"))


func term_tap(p: Vector2) -> bool:
	## 点屏幕：“99”闪一下（接触不良），数字不变
	if Rect2(600, 100, 700, 500).has_point(p):
		ev("term_tap")
		sfx(["sfx_key_press"], -14.0, 0.1)
		var tw := create_tween()
		for k in 2:
			tw.tween_property(term_big, "modulate:a", 0.25, 0.05)
			tw.tween_property(term_big, "modulate:a", 1.0, 0.08)
		return true
	return false

func plate_tap(p: Vector2) -> bool:
	## 点一下翘起的角：角再翘起一点，提示能撕
	if not st.peeled and p.distance_to(LABEL_RECT.position) < 200.0:
		st.peel = max(st.peel, 0.05); _peel_update()
		sfx(["sfx_tape_peel"], -14.0, 0.05, 1.5, 0.18)
		return true
	return false

func podcu_tap(p: Vector2) -> bool:
	if Rect2(300, 650, 600, 430).has_point(p):
		ev("wrist")
		say("手腕上一圈红印。")
		return true
	return false

# ================================================================ 进出镜头时

func _on_enter(id: String) -> void:
	if id == "lab":
		return
	if st.intrusion >= 2 and not dwell_done:
		dwell_done = true
		rec.n["ghost_dwell"] = snappedf(ghost_dwell, 0.1)
	if st.out:
		_lab_closeups += 1
	if id == "plate":
		plate_stare = 0.0

func _on_return(from: String, to: String) -> void:
	if to == "lab" and from != "podcu":
		_maybe_intrusion()

# ================================================================ 提示（分级独白，默认关）

var _no_strap_t := 0.0
var _strap_no_link_t := 0.0
var _hint2 := false
var _hint3 := false

func _tick_hints(delta: float) -> void:
	if shot == "plate" and not st.peeled and st.peel < 0.02:
		plate_stare += delta
		if plate_stare > 2.0 and not _glitched:
			_glitched = true
			_lin_glitch()
	if not hints_on or st.unlocked or busy:
		return
	if st.lever_seen and not st.strap_touched and shot == "pod":
		_no_strap_t += delta
		if _no_strap_t > 45.0 and not _hint2:
			_hint2 = true; cnt("hint2"); ev("hint2")
			# 主角自然低头，视线经过约束带（不出字幕）
			var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(self, "look", Vector2(0.3, 1.0), 1.6)
			tw.tween_interval(1.2)
			tw.tween_property(self, "look", Vector2.ZERO, 1.4)
	if st.strap_touched and not st.hooked and nearest_ring > 300.0:
		_strap_no_link_t += delta
		if _strap_no_link_t > 40.0 and not _hint3 and st.lever_seen:
			_hint3 = true; cnt("hint3"); ev("hint3")
			say("这根带子……也许够得着。")

func _lin_glitch() -> void:
	## 盯着“林”约 2 秒：笔画轻微错位一下又复原（异常的是感知，不是标签内容）
	ev("lin_glitch")
	label_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	lin_char.position += Vector2(7, -3); lin_char.rotation = 0.03
	await wait(0.14)
	lin_char.position -= Vector2(7, -3); lin_char.rotation = 0.0
	await wait(0.05)
	label_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

# ================================================================ 界面：字幕、返回区、标题、结束

func _build_ui() -> void:
	ui = CanvasLayer.new(); ui.layer = 5; add_child(ui)
	black = ColorRect.new(); black.color = Color(0, 0, 0, 1); black.size = Vector2(VW, VH)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(black)
	sys_label = Label.new(); sys_label.size = Vector2(VW, 300); sys_label.position = Vector2(0, 390)
	sys_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sys_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sys_label.add_theme_font_size_override("font_size", 40)
	sys_label.add_theme_color_override("font_color", Color(0.6, 0.66, 0.64))
	sys_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(sys_label)
	sub_label = Label.new(); sub_label.size = Vector2(1400, 90); sub_label.position = Vector2(260, 930)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.add_theme_font_size_override("font_size", 40)
	sub_label.add_theme_color_override("font_color", Color(0.86, 0.88, 0.86))
	sub_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	sub_label.add_theme_constant_override("outline_size", 8)
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; sub_label.modulate.a = 0.0
	ui.add_child(sub_label)
	back_zone = Control.new(); back_zone.position = Vector2(VW - 230, VH - 230); back_zone.size = Vector2(230, 230)
	back_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arc := Line2D.new(); arc.width = 5; arc.default_color = Color(1, 1, 1, 0.42)
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI * 0.15 + PI * 1.3 * i / 12.0
		pts.append(Vector2(130, 130) + Vector2(cos(a), sin(a)) * 46)
	arc.points = pts; back_zone.add_child(arc)
	var tip := Line2D.new(); tip.width = 5; tip.default_color = Color(1, 1, 1, 0.42)
	tip.points = PackedVector2Array([pts[0] + Vector2(-16, -2), pts[0], pts[0] + Vector2(4, -16)]); back_zone.add_child(tip)
	back_zone.visible = false
	ui.add_child(back_zone)

var _say_id := 0
func say(t: String) -> void:
	## 主角独白：屏幕下方小字幕，约 2.5 秒淡出，点一下可提前收起
	_say_id += 1
	var my := _say_id
	sub_label.text = t
	var tw := create_tween(); tw.tween_property(sub_label, "modulate:a", 1.0, dur(0.25))
	await wait(2.6)
	if my == _say_id:
		create_tween().tween_property(sub_label, "modulate:a", 0.0, dur(0.6))

func _show_title() -> void:
	sys_label.text = "脑　雾\n\n序章样板\n\n\n轻触开始　·　建议戴耳机　·　横屏"
	sys_label.position = Vector2(0, 240); sys_label.size = Vector2(VW, 600)
	sys_label.add_theme_font_size_override("font_size", 44)

func start() -> void:
	## 第一下触摸（解锁声音）后开场：黑屏只有声音和系统字幕，然后苏醒
	started = true
	sys_label.text = ""
	sys_label.position = Vector2(0, 390); sys_label.size = Vector2(VW, 300)
	sys_label.add_theme_font_size_override("font_size", 38)
	show_shot("pod")
	t_wake = Time.get_ticks_msec()
	ev("start", {"hints": hints_on, "fx_low": fx_low})
	if fast:
		black.color.a = 0.0
		return
	busy = true
	play_loop(vent); vent.volume_db = -10.0
	_lp.cutoff_hz = 380.0
	for line in ["对齐程序　自动模式", "转录进度　97%", "转录进度　98%", "转录进度　99%"]:
		sys_label.text = line
		await wait(1.3)
	sys_label.text = ""
	sfx("sfx_thump_far", -2.0, 0.0)
	await wait(1.4)
	var tv := create_tween(); tv.tween_property(vent, "volume_db", -60.0, 1.6)
	sfx("sfx_machine_stop", -6.0, 0.0)
	await wait(2.0)
	vent.stop()
	# 碎片 M-01：天花板的灯一格格掠过
	await _flash_m01()
	# 苏醒：重影约 3 秒对齐，耳朵像被捂住，随清醒变亮
	if tinn.stream != null:
		tinn.volume_db = -18.0; tinn.play()
		create_tween().tween_property(tinn, "volume_db", -60.0, 10.0).finished.connect(tinn.stop)
	if breath.stream != null:
		breath.volume_db = -34.0; play_loop(breath)
	create_tween().tween_property(_lp, "cutoff_hz", 20000.0, 10.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var ghost_img := Sprite2D.new(); ghost_img.centered = false; ghost_img.texture = tex("res://art/bg/bg_pod_inside")
	ghost_img.scale = Vector2(VW, VH) / ghost_img.texture.get_size() * 1.07
	var gp := Vector2(VW, VH) * (1.0 - 1.07) / 2.0
	ghost_img.position = gp + Vector2(34, 12); ghost_img.modulate = Color(1, 1, 1, 0.45)
	var gl := CanvasLayer.new(); gl.layer = 4; add_child(gl); gl.add_child(ghost_img)
	var tw := create_tween().set_parallel()
	tw.tween_property(black, "color:a", 0.0, 2.2)
	tw.tween_property(ghost_img, "position", gp, 3.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(ghost_img, "modulate:a", 0.0, 3.4).set_delay(0.4)
	await tw.finished
	gl.queue_free()
	busy = false
	ev("awake")

func _flash_m01() -> void:
	var t := tex("res://art/fr/fr_m01")
	if t == null:
		return
	var l := CanvasLayer.new(); l.layer = 4; add_child(l)
	var s := Sprite2D.new(); s.centered = false; s.texture = t; s.scale = Vector2(VW, VH) / t.get_size() * 1.15
	s.position = Vector2(-140, -160); s.modulate.a = 0.0; l.add_child(s)
	sfx(["sfx_memory_in"], -10.0, 0.0)
	var tw := create_tween()
	tw.tween_property(s, "modulate:a", 0.75, 0.25)
	tw.parallel().tween_property(s, "position", Vector2(-140, 0), 2.4)
	tw.parallel().tween_callback(func(): sfx(["vo_m01"], -6.0, 0.0)).set_delay(0.6)
	tw.parallel().tween_callback(func(): sys_label.text = "“07号，放松。”").set_delay(0.7)
	tw.tween_property(s, "modulate:a", 0.0, 0.3)
	await tw.finished
	sys_label.text = ""
	l.queue_free()
	await wait(0.5)

func _end() -> void:
	st.ended = true
	ev("end")
	if st.intrusion >= 2 and not dwell_done:
		rec.n["ghost_dwell"] = snappedf(ghost_dwell, 0.1)
	_save_log()
	if hum_player.playing:
		hum_player.stop()
	busy = false
	_update_back_zone()
	sys_label.position = Vector2(0, 120); sys_label.size = Vector2(VW, 860)
	sys_label.add_theme_font_size_override("font_size", 32)
	sys_label.text = "序章样板到此结束　·　谢谢试玩\n\n" + summary() + "\n\n（请截屏这一页发回给邀请你试玩的人）\n轻触重新开始"

func _on_resize() -> void:
	pass

# ================================================================ 输入

## 手机网页上一次触摸会产生两份点击（引擎转出的 + iOS Safari 补发的），沿用 main.gd 的去重规则
var _last_touch_ms := -100000

func _input(e: InputEvent) -> void:
	var now := Time.get_ticks_msec()
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_last_touch_ms = now
		return
	if (e is InputEventMouseButton or e is InputEventMouseMotion) and e.device != InputEvent.DEVICE_ID_EMULATION and now - _last_touch_ms < 1000:
		get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * e.position
		if e.pressed: down(p)
		else: up(p)
	elif e is InputEventMouseMotion and press:
		move(get_viewport().get_canvas_transform().affine_inverse() * e.position)

func down(p: Vector2) -> void:
	if not started:
		start(); return
	if st.ended:
		get_tree().reload_current_scene(); return
	if busy:
		return
	if st.intrusion == 2:
		st.intrusion = 3
		_ghost_gone()
	press = true; press_pos = p; last_pos = p; moved = 0.0; press_ms = Time.get_ticks_msec()
	_ripple(p)
	drag_kind = ""
	match shot:
		"pod": drag_kind = pod_grab(p)
		"cuff":
			drag_kind = cuff_grab(p)
			if drag_kind != "": cuff_drag_start()
		"plate": drag_kind = plate_grab(p)
	if drag_kind == "":
		drag_kind = "look"

func move(p: Vector2) -> void:
	if not press or busy:
		return
	var d := p - last_pos
	moved += d.length()
	var dt: float = max(1.0, Time.get_ticks_msec() - _last_move_ms) / 1000.0
	_last_move_ms = Time.get_ticks_msec()
	drag_speed = max(drag_speed, d.length() / dt)
	last_pos = p
	match drag_kind:
		"look":
			if moved > 25.0 and layers.has(shot):
				look = (look - d / Vector2(700, 900)).clamp(Vector2(-1, -1), Vector2(1, 1))
		"strap", "lever":
			pod_drag(p, drag_kind)
		"tongue":
			cuff_drag(p)
		"peel":
			plate_drag(p)

var _last_move_ms := 0

func up(p: Vector2) -> void:
	if not press:
		return
	press = false
	var k := drag_kind
	drag_kind = ""
	var is_tap := moved < 30.0 and Time.get_ticks_msec() - press_ms < 600
	match k:
		"strap", "lever": pod_release(k)
		"tongue": cuff_release()
		"peel": plate_release()
	if is_tap and not busy:
		await tap(p)

func _ripple(p: Vector2) -> void:
	## 每次按下都有落点反馈：一圈淡淡的光圈扩开再消失
	if ui == null or fast:
		return
	var r := Line2D.new(); r.width = 3; r.closed = true; r.default_color = Color(0.85, 0.9, 0.88, 0.55)
	r.points = _circle(Vector2.ZERO, 22, 28); r.position = p; ui.add_child(r)
	var tw := create_tween().set_parallel()
	tw.tween_property(r, "scale", Vector2(2.2, 2.2), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(r.queue_free)

func _near_strap(q: Vector2) -> bool:
	if q.distance_to(buckle.position) < 95.0:
		return true
	for sp in strap_pts:
		if q.distance_to(sp) < 50.0:
			return true
	return false

func _tug() -> void:
	## 还被扣着时点远处：身体往前一挣被扣住——手腕一顿、扣环轻响
	cnt("tug"); tension = min(1.0, tension + 0.08)
	sfx(["sfx_tongue_stuck", "sfx_breaker"], -16.0, 0.12, 0.0, 0.25)
	_vibrate(15)
	var tw := create_tween()
	tw.tween_property(self, "jolt", Vector2(0, 5), 0.05)
	tw.tween_property(self, "jolt", Vector2.ZERO, 0.16)

func tap(p: Vector2) -> void:
	if sub_label.modulate.a > 0.5 and Rect2(200, 900, 1520, 160).has_point(p):
		_say_id += 1
		sub_label.modulate.a = 0.0
		return
	if back_zone.visible and Rect2(VW - 260, VH - 260, 260, 260).has_point(p):
		await pull()
		return
	var hit := false
	match shot:
		"pod": hit = pod_tap(p)
		"cuff": hit = await cuff_tap(p)
		"lever_cu": hit = lever_cu_tap(p)
		"lab": hit = await lab_tap(p)
		"podcu": hit = podcu_tap(p)
		"term": hit = term_tap(p)
		"plate": hit = plate_tap(p)
	if not hit and TAP_NUDGE and layers.has(shot):
		# 点在空处：镜头朝点击方向极轻地偏一下（约 1°）
		nudge += (p - Vector2(VW, VH) / 2.0) / Vector2(VW, VH) * 0.25
