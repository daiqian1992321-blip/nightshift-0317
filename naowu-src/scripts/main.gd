extends Node2D
## 《脑雾》点触框架（引擎层，全局名 G）。只放通用能力，剧情谜题全部在 content.gd。
## 房间/热区/背包/字幕/文档/机关面板/手机/记忆墙/复原题/雾视/闪回计时/存档/设置/标题/结局/竖屏提示。

signal advanced
signal overlay_closed

const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.json"
const VW := 1920.0
const VH := 1080.0

var C                      # content.gd 实例
var S := {}                # 剧情状态（所有谜题进度只存在这里）
var inv: Array = []        # 背包道具 ID
var selected := ""         # 拿在手上的道具
var room := ""
var busy := false          # 演出中，屏蔽输入
var saying := false        # 字幕进行中
var fast := false          # 测试模式缩短等待
var overlay = null         # 当前弹出的界面 {kind, target}
var fog_enabled := true    # 雾视开关（设置）
var fog := 0.0             # 雾值 0..1
var fog_holding := false
var flash_left := -1.0     # 闪回剩余秒数，<0 表示不在闪回
var flash_total := 1.0
var _flash_last_ms := 0
var started := false       # 已离开标题
var dbg := false           # 网址带 ?dbg 时在控制台打印输入轨迹（排查用）

# 节点
var world: Node2D
var bg: Sprite2D
var patches: Node2D
var blur_rect: ColorRect
var fog_rect: ColorRect
var ui: CanvasLayer
var hud: Control
var inv_bar: HBoxContainer
var inv_panel: Panel
var held_label: Label
var sub_panel: Panel
var sub: Label
var toast_label: Label
var catcher: Control
var ov_root: Control
var btn_back: Button
var btn_wall: Button
var btn_hint: Button
var btn_inv: Button
var btn_menu: Button
var fog_bar: ProgressBar
var flash_bar: ProgressBar
var hint_layer: Node2D
var portrait_cover: Control

# 输入手势
var press_pos := Vector2.ZERO
var press_spot := ""
var press_time := 0.0
var pressing := false
var hold_started := false

var wall_sel := ""          # 记忆墙里选中的碎片

# ================================================================ 启动

func _ready() -> void:
	C = load("res://scripts/content.gd").new()
	C.G = self
	_build_world()
	_build_ui()
	load_settings()
	if OS.has_feature("web"):
		dbg = str(JavaScriptBridge.eval("location.search")).contains("dbg")
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	if OS.get_cmdline_user_args().has("--test"):
		fast = true
		started = true
		return
	show_title()

func _process(delta: float) -> void:
	# 雾视
	if fog_holding:
		fog = min(1.0, fog + delta / (0.6 if fast else 7.0))
		C.on_fog(fog)
		if fog >= 1.0:
			fog_holding = false
			C.on_fog_full()
	elif fog > 0.0:
		fog = max(0.0, fog - delta * (5.0 if fast else 0.5))
		if fog == 0.0:
			C.on_fog_gone()
	fog_rect.material.set_shader_parameter("amount", fog)
	fog_bar.visible = fog > 0.0
	fog_bar.value = fog * 100.0
	# 闪回计时（测试模式下不自动走，由测试调用 end_flashback）
	if flash_left >= 0.0:
		flash_bar.visible = true
		flash_bar.value = flash_left / flash_total * 100.0
		# 用真实时间计时：手机卡顿掉帧时引擎会压低每帧的 delta，闪回会被拖得没完没了
		var now_ms := Time.get_ticks_msec()
		var real_dt: float = clamp((now_ms - _flash_last_ms) / 1000.0, 0.0, 0.5)
		_flash_last_ms = now_ms
		if not fast and not saying:
			flash_left -= max(delta, real_dt)
			if flash_left <= 0.0:
				flash_left = 0.0       # 停在 0 交给 end_flashback 收尾（它把 <0 当作“不在闪回”）
				end_flashback()
			else:
				C.on_flash_tick(flash_left)
	else:
		flash_bar.visible = false

# ================================================================ 构建节点

func _build_world() -> void:
	world = Node2D.new(); add_child(world)
	bg = Sprite2D.new(); bg.centered = false; world.add_child(bg)
	patches = Node2D.new(); world.add_child(patches)
	var hl := CanvasLayer.new(); hl.layer = 2; add_child(hl)   # 提示框和点按反馈画在模糊层上面，不被糊掉
	hint_layer = Node2D.new(); hl.add_child(hint_layer)
	var bl := CanvasLayer.new(); bl.layer = 1; add_child(bl)
	blur_rect = ColorRect.new(); blur_rect.size = Vector2(VW, VH); blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new(); sm.shader = load("res://scripts/blur.gdshader"); blur_rect.material = sm
	bl.add_child(blur_rect)
	fog_rect = ColorRect.new(); fog_rect.size = Vector2(VW, VH); fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new(); fm.shader = load("res://scripts/fog.gdshader"); fog_rect.material = fm
	bl.add_child(fog_rect)
	set_blur(0.0)

func set_blur(v: float) -> void:
	blur_rect.visible = v > 0.0
	blur_rect.material.set_shader_parameter("amount", v)

func _style(col: Color, border := Color(0.55, 0.6, 0.6, 0.6), radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col; s.border_color = border
	s.set_border_width_all(2); s.set_corner_radius_all(radius)
	s.content_margin_left = 16; s.content_margin_right = 16; s.content_margin_top = 8; s.content_margin_bottom = 8
	return s

func make_btn(text: String, rect: Rect2, cb: Callable, fs := 40) -> Button:
	var b := Button.new()
	b.text = text; b.position = rect.position; b.size = rect.size
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_stylebox_override("normal", _style(Color(0.06, 0.08, 0.09, 0.82)))
	b.add_theme_stylebox_override("hover", _style(Color(0.1, 0.13, 0.14, 0.9)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.18, 0.22, 0.22, 0.95)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.85, 0.88, 0.86))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b

func make_label(text: String, pos: Vector2, size: Vector2, fs := 40, col := Color(0.88, 0.9, 0.88)) -> Label:
	var l := Label.new()
	l.text = text; l.position = pos; l.size = size
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_ui() -> void:
	ui = CanvasLayer.new(); ui.layer = 10; add_child(ui)
	hud = Control.new(); hud.size = Vector2(VW, VH); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(hud)
	# 右上：记忆墙、提示、菜单（避开刘海：放在16:9画面内、离边 40px）
	btn_menu = make_btn("菜单", Rect2(1700, 30, 180, 100), func(): open_menu()); hud.add_child(btn_menu)
	btn_hint = make_btn("提示", Rect2(1500, 30, 180, 100), func(): show_hints()); hud.add_child(btn_hint)
	btn_wall = make_btn("记忆墙", Rect2(1260, 30, 220, 100), func(): open_wall()); hud.add_child(btn_wall)
	# 左下：背包
	btn_inv = make_btn("背包", Rect2(40, 940, 200, 110), func(): toggle_inv()); hud.add_child(btn_inv)
	inv_panel = Panel.new(); inv_panel.position = Vector2(260, 900); inv_panel.size = Vector2(1100, 170)
	inv_panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.06, 0.9)))
	hud.add_child(inv_panel); inv_panel.visible = false
	inv_bar = HBoxContainer.new(); inv_bar.position = Vector2(14, 10); inv_bar.size = Vector2(1070, 150)
	inv_bar.add_theme_constant_override("separation", 16); inv_panel.add_child(inv_bar)
	held_label = make_label("", Vector2(260, 850), Vector2(900, 50), 34, Color(0.95, 0.85, 0.6)); hud.add_child(held_label)
	# 右下：返回
	btn_back = make_btn("返回", Rect2(1660, 940, 220, 110), func(): go_back()); hud.add_child(btn_back)
	# 雾值条 / 闪回计时条
	fog_bar = ProgressBar.new(); fog_bar.position = Vector2(560, 40); fog_bar.size = Vector2(640, 28); fog_bar.show_percentage = false
	fog_bar.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.6), Color(0.6, 0.7, 0.7, 0.5), 8))
	fog_bar.add_theme_stylebox_override("fill", _style(Color(0.7, 0.8, 0.82, 0.85), Color(0, 0, 0, 0), 8))
	fog_bar.visible = false; hud.add_child(fog_bar)
	flash_bar = ProgressBar.new(); flash_bar.position = Vector2(560, 40); flash_bar.size = Vector2(640, 20); flash_bar.show_percentage = false
	flash_bar.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.5), Color(0.9, 0.8, 0.6, 0.5), 8))
	flash_bar.add_theme_stylebox_override("fill", _style(Color(0.95, 0.82, 0.55, 0.9), Color(0, 0, 0, 0), 8))
	flash_bar.visible = false; hud.add_child(flash_bar)
	# 弹出层
	ov_root = Control.new(); ov_root.size = Vector2(VW, VH); ov_root.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(ov_root)
	toast_label = make_label("", Vector2(560, 120), Vector2(800, 60), 34, Color(0.9, 0.85, 0.7))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; ui.add_child(toast_label)
	# 字幕（最上层）+ 点击捕获
	catcher = Control.new(); catcher.size = Vector2(VW, VH); catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catcher.gui_input.connect(_on_catcher_input); ui.add_child(catcher)
	sub_panel = Panel.new(); sub_panel.position = Vector2(200, 800); sub_panel.size = Vector2(1520, 130)
	sub_panel.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 10))
	sub_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; sub_panel.visible = false; ui.add_child(sub_panel)
	sub = make_label("", Vector2(30, 14), Vector2(1460, 110), 44)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_panel.add_child(sub)
	# 竖屏提示
	var pl := CanvasLayer.new(); pl.layer = 50; add_child(pl)
	portrait_cover = ColorRect.new(); (portrait_cover as ColorRect).color = Color.BLACK; portrait_cover.size = Vector2(VW, VH)
	portrait_cover.add_child(make_label("请把手机横过来", Vector2(0, 480), Vector2(VW, 120), 72))
	(portrait_cover.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_cover.visible = false; pl.add_child(portrait_cover)
	set_hud(false)

func _on_resize() -> void:
	var s := DisplayServer.window_get_size()
	portrait_cover.visible = s.y > s.x and not fast

func set_hud(on: bool) -> void:
	btn_menu.visible = on
	btn_hint.visible = on
	btn_inv.visible = on
	btn_wall.visible = on and S.get("frags", []).size() > 0
	btn_back.visible = on and C.room_back(room) != ""
	if not on:
		inv_panel.visible = false

func refresh_hud() -> void:
	set_hud(started and overlay == null and flash_left < 0.0 or (started and overlay == null and flash_left >= 0.0))
	if flash_left >= 0.0:
		btn_wall.visible = false; btn_inv.visible = false; btn_menu.visible = false
		btn_back.visible = C.room_back(room) != "" and C.room_back(room) != "__flash"
	held_label.text = ("拿着：" + C.item_name(selected)) if selected != "" else ""

# ================================================================ 标题 / 菜单 / 结局

func clear_overlay() -> void:
	for c in ov_root.get_children():
		ov_root.remove_child(c)
		c.queue_free()
	ov_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ov_panel(col := Color(0, 0, 0, 0.92)) -> ColorRect:
	clear_overlay()
	var r := ColorRect.new(); r.color = col; r.size = Vector2(VW, VH); r.mouse_filter = Control.MOUSE_FILTER_STOP
	ov_root.add_child(r)
	return r

func _ov_image(parent: Control, path: String, dim := 0.0) -> TextureRect:
	var tr := TextureRect.new(); tr.texture = load_tex(path); tr.size = Vector2(VW, VH)
	tr.stretch_mode = TextureRect.STRETCH_SCALE; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.modulate = Color(1.0 - dim, 1.0 - dim, 1.0 - dim)
	parent.add_child(tr)
	return tr

func mix_reset() -> void:
	_music_on = true
	bus_fade("Amb", 0.0, 0.05); bus_fade("Music", 0.0, 0.05)

func show_title() -> void:
	started = false
	mix_reset(); bgm("")
	overlay = {"kind": "title", "target": ""}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 1))
	_ov_image(r, "res://art/ui/ui_title", 0.15)
	var t := make_label("脑 雾", Vector2(0, 260), Vector2(VW, 200), 150, Color(0.8, 0.84, 0.82))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(t)
	var t2 := make_label("第一部 · 九十九　　试玩版（序章 + 第一章）", Vector2(0, 450), Vector2(VW, 60), 40, Color(0.55, 0.6, 0.6))
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(t2)
	if has_save():
		r.add_child(make_btn("继续", Rect2(560, 620, 360, 130), func(): _start(true), 48))
		r.add_child(make_btn("从头开始", Rect2(1000, 620, 360, 130), func(): _start(false), 48))
	else:
		r.add_child(make_btn("点击开始", Rect2(760, 620, 400, 130), func(): _start(false), 48))
	r.add_child(make_btn("雾视：" + ("开" if fog_enabled else "关"), Rect2(810, 800, 300, 100), func(): toggle_fog_setting(); show_title(), 36))
	var t3 := make_label("建议戴耳机　·　横屏游玩", Vector2(0, 960), Vector2(VW, 60), 32, Color(0.45, 0.5, 0.5))
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(t3)

func _start(cont: bool) -> void:
	clear_overlay(); overlay = null
	started = true
	if cont and load_game():
		goto(room, false)
	else:
		new_game()

func open_menu() -> void:
	if busy or saying:
		return
	overlay = {"kind": "menu", "target": ""}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.85))
	r.add_child(make_btn("继续游戏", Rect2(760, 260, 400, 120), func(): close_ui()))
	r.add_child(make_btn("雾视：" + ("开" if fog_enabled else "关"), Rect2(760, 420, 400, 120), func(): toggle_fog_setting(); open_menu()))
	r.add_child(make_btn("回到标题", Rect2(760, 580, 400, 120), func(): save_game(); clear_overlay(); show_title()))
	var l := make_label("雾视关闭后：观察室的监视器不能长按注视，其余照常。主线不受影响。", Vector2(360, 760), Vector2(1200, 120), 32, Color(0.6, 0.65, 0.65))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(l)

func toggle_fog_setting() -> void:
	fog_enabled = not fog_enabled
	save_settings()

func show_end(lines: Array) -> void:
	overlay = {"kind": "end", "target": ""}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 1))
	_ov_image(r, "res://art/bg/bg_end", 0.55)
	var y := 300
	for l in lines:
		var lab := make_label(l, Vector2(0, y), Vector2(VW, 90), 56 if y == 300 else 40, Color(0.8, 0.84, 0.82))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(lab)
		y += 110
	r.add_child(make_btn("回到标题", Rect2(760, 820, 400, 120), func(): clear_overlay(); show_title()))

# ================================================================ 流程

# ================================================================ 声音

var _amb: AudioStreamPlayer
var _amb_name := ""
var _sfx_pool: Array = []
var _snd_cache := {}

func _snd(name: String, loop := false) -> AudioStream:
	## 读 res://audio/<name>.ogg；还没有这条音效就返回 null（游戏照常进行，只是没声）
	var key := name + ("#loop" if loop else "")
	if _snd_cache.has(key):
		return _snd_cache[key]
	var path := "res://audio/%s.ogg" % name
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path)
		if loop and st is AudioStreamOggVorbis:
			st = st.duplicate()
			st.loop = true
	_snd_cache[key] = st
	return st

func sfx(name: String, db := 0.0) -> void:
	if fast:
		return
	var st := _snd(name)
	if st == null:
		return
	var p: AudioStreamPlayer = null
	for q in _sfx_pool:
		if not q.playing:
			p = q; break
	if p == null:
		p = AudioStreamPlayer.new(); add_child(p); _sfx_pool.append(p)
	p.stream = st; p.volume_db = db; p.play()

func _bus(name: String) -> String:
	## 环境声、音乐各走一条总线，压低/静音时整条一起动，不打断循环
	if AudioServer.get_bus_index(name) < 0:
		AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, name)
	return name

var _bus_tw := {}
func bus_fade(name: String, db: float, secs: float) -> void:
	if fast:
		return
	var i := AudioServer.get_bus_index(_bus(name))
	if _bus_tw.has(name) and _bus_tw[name].is_valid():
		_bus_tw[name].kill()
	var tw := create_tween()
	tw.tween_method(func(v): AudioServer.set_bus_volume_db(i, v), AudioServer.get_bus_volume_db(i), db, secs)
	_bus_tw[name] = tw

var _bgm: AudioStreamPlayer
var _bgm_name := ""
func bgm(name: String, db := -24.0) -> void:
	## 背景音乐：一条低音量循环；缺文件就不放
	if name == _bgm_name or fast:
		return
	var st: AudioStream = _snd(name, true) if name != "" else null
	if name != "" and st == null:
		return
	_bgm_name = name
	if _bgm == null:
		_bgm = AudioStreamPlayer.new(); _bgm.bus = _bus("Music"); add_child(_bgm)
	_bgm.stop()
	if st != null:
		_bgm.stream = st; _bgm.volume_db = db; _bgm.play()

var _music_on := true
func music(on: bool, secs := 2.0) -> void:
	## 音乐淡出/淡回（闪回、惊吓前）
	if on == _music_on:
		return
	_music_on = on
	bus_fade("Music", 0.0 if on else -60.0, secs)

func memory_mix(on: bool) -> void:
	## 进入记忆碎片：音乐淡出，环境声压低；出来后回来
	bus_fade("Amb", -12.0 if on else 0.0, 0.8 if on else 1.5)
	bus_fade("Music", -60.0 if on or not _music_on else 0.0, 0.8 if on else 2.0)

func ambience(name: String, db := -12.0) -> void:
	## 环境循环音：换一条时淡出旧的、淡入新的；name 为空就静音
	if name == _amb_name or fast:
		return
	_amb_name = name
	if _amb == null:
		_amb = AudioStreamPlayer.new(); _amb.bus = _bus("Amb"); add_child(_amb)
	var tw := create_tween()
	if _amb.playing:
		tw.tween_property(_amb, "volume_db", -60.0, 0.6)
	var st: AudioStream = _snd(name, true) if name != "" else null
	tw.tween_callback(func():
		_amb.stop()
		if st != null:
			_amb.stream = st; _amb.volume_db = -60.0; _amb.play())
	if st != null:
		tw.tween_property(_amb, "volume_db", db, 1.2)

func new_game() -> void:
	S = {}; inv = []; selected = ""; fog = 0.0; fog_holding = false; flash_left = -1.0
	C.init_state()
	started = true
	await C.start()

func goto(id: String, do_save := true) -> void:
	_d("goto "+id)
	if room != "" and started and C.is_main_room(id) and C.is_main_room(room) and id != room:
		var door: Array = C.door_sfx(room, id)      # 每扇门自己的声音（内容层决定）
		if door.size() == 2:
			sfx(door[0], door[1])
	room = id
	C.room_ambience(id)
	selected = ""
	var tex: String = C.room_bg(id)
	bg.texture = load_tex(tex)
	clear_patches()
	C.on_enter(id)
	refresh_hud()
	inv_panel.visible = false
	if do_save:
		save_game()

func load_tex(path: String) -> Texture2D:
	# 正式图优先 .jpg/.webp，其次占位 .png
	var stem := path.get_basename()
	for ext in [".jpg", ".webp", ".png"]:
		if ResourceLoader.exists(stem + ext):
			return load(stem + ext)
	return null

func go_back() -> void:
	if busy or saying:
		return
	var b: String = C.room_back(room)
	if b != "" and b != "__flash":
		goto(b, flash_left < 0.0)

func clear_patches() -> void:
	for c in patches.get_children():
		c.queue_free()

func patch_label(text: String, pos: Vector2, fs := 40, col := Color(0.1, 0.1, 0.1), rot := 0.0) -> Label:
	var l := make_label(text, pos, Vector2(600, 120), fs, col)
	l.rotation = rot
	patches.add_child(l)
	return l

func patch_sprite(path: String, pos: Vector2) -> Sprite2D:
	var s := Sprite2D.new(); s.texture = load_tex(path); s.centered = false; s.position = pos
	patches.add_child(s)
	return s

func patch_rect(r: Rect2, col: Color) -> ColorRect:
	var c := ColorRect.new(); c.position = r.position; c.size = r.size; c.color = col
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	patches.add_child(c)
	return c

# ================================================================ 输入（场景）

## 手机网页上一次触摸会产生两份点击：引擎把触摸转成的鼠标事件，加上浏览器（iOS Safari）随后补发的鼠标事件。
## 不拦下来就等于点了两下：字幕连跳、背包道具选中又立刻放下、键盘一次输两位、闸刀扳两次跳闸。
## 规则：最近 1 秒内有过触摸，就丢掉所有“不是由触摸转来”的鼠标按键事件；另外 120ms 内同一位置的重复按下也丢掉。
var _last_touch_ms := -100000
var _last_press_ms := -10000
var _last_press_pos := Vector2(-999, -999)
var _drop_release := false

func _input(e: InputEvent) -> void:
	var now := Time.get_ticks_msec()
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_last_touch_ms = now
		return
	if not (e is InputEventMouseButton):
		return
	if e.device != InputEvent.DEVICE_ID_EMULATION and now - _last_touch_ms < 1000:
		get_viewport().set_input_as_handled()
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed:
		if now - _last_press_ms < 120 and e.position.distance_to(_last_press_pos) < 40.0:
			_drop_release = true
			get_viewport().set_input_as_handled()
			return
		_last_press_ms = now
		_last_press_pos = e.position
	elif _drop_release:
		_drop_release = false
		get_viewport().set_input_as_handled()

# ================================================================ 输入（场景）

func _unhandled_input(e: InputEvent) -> void:
	if not started or overlay != null or busy:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var p := _canvas_pos(e.position)
		if e.pressed:
			pressing = true; hold_started = false
			press_pos = p; press_time = Time.get_ticks_msec() / 1000.0
			press_spot = C.hotspot_at(room, p)
			if press_spot != "" and C.is_hold(room, press_spot):
				_hold_check()
		else:
			if not pressing:
				return
			pressing = false
			if hold_started:
				hold_started = false
				fog_holding = false
				C.on_hold_end(room, press_spot)
				return
			var d := p - press_pos
			if press_spot != "" and d.length() > 90.0 and C.is_drag(room, press_spot):
				drag(press_spot, d)
			elif d.length() < 40.0:
				tap(p)

func _canvas_pos(screen: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen

func _hold_check() -> void:
	var spot := press_spot
	await get_tree().create_timer(0.35).timeout
	if pressing and press_spot == spot and overlay == null:
		hold_started = true
		C.on_hold_start(room, spot)

func hold(id: String, frames := 60) -> void:
	## 测试用：长按热区若干帧
	C.on_hold_start(room, id)
	for i in frames:
		await get_tree().process_frame
	if fog_holding:
		fog_holding = false
	C.on_hold_end(room, id)

func drag(id: String, d := Vector2.ZERO) -> void:
	_d("drag %s %s" % [id, d])
	if busy or saying:
		return
	await C.on_drag(room, id, d)

func _d(m: String) -> void:
	if dbg:
		print("DBG ", m, " | room=", room, " ov=", (overlay.kind if overlay != null else "-"), " busy=", busy, " say=", saying, " sel=", selected, " inv=", inv, " c=", S.get("c", {}).size(), " frags=", S.get("frags", []).size())

func tap(pos: Vector2) -> void:
	_d("tap %s %s" % [pos, C.hotspot_at(room, pos)])
	if busy:
		return
	if saying:
		advanced.emit()
		return
	var hit: String = C.hotspot_at(room, pos)
	_tap_ring(pos, hit != "")
	if hit == "":
		if selected != "":
			selected = ""
			refresh_hud()
		return
	if selected != "":
		var item := selected
		selected = ""
		refresh_hud()
		if not await C.use_item(room, item, hit):
			await say("用不上。")
	else:
		await C.on_tap(room, hit)

func _tap_ring(pos: Vector2, hit: bool) -> void:
	## 点按反馈：手指落点出现一个淡圈，点到东西时更亮，让玩家知道这一下被收到了
	var ring := Line2D.new()
	ring.width = 4.0
	ring.default_color = Color(0.95, 0.9, 0.7, 0.85) if hit else Color(0.8, 0.85, 0.85, 0.35)
	for i in 33:
		var a := TAU * i / 32.0
		ring.add_point(Vector2(cos(a), sin(a)) * 34.0)
	ring.position = pos
	hint_layer.add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector2(1.8, 1.8), 0.35)
	tw.parallel().tween_property(ring, "modulate:a", 0.0, 0.35)
	tw.tween_callback(ring.queue_free)

func nudge() -> void:
	## 画面轻轻一晃：拽了一下，没拽开
	if fast:
		return
	var tw := create_tween()
	for dx in [10.0, -8.0, 5.0, 0.0]:
		tw.tween_property(world, "position:x", dx, 0.05)

func glint(r: Rect2) -> void:
	## 物件轮廓亮两下，告诉玩家“这里能动”（画在模糊层上面）
	var box := ReferenceRect.new(); box.position = r.position; box.size = r.size
	box.border_color = Color(0.95, 0.85, 0.55, 0.0); box.border_width = 5; box.editor_only = false
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_layer.add_child(box)
	var tw := create_tween()
	for i in 2:
		tw.tween_property(box, "border_color:a", 0.9, 0.35)
		tw.tween_property(box, "border_color:a", 0.0, 0.45)
	tw.tween_callback(box.queue_free)

func show_hints() -> void:
	if busy or saying or overlay != null:
		return
	for c in hint_layer.get_children():
		if c is ReferenceRect:
			c.queue_free()
	for r in C.visible_spots(room):
		var box := ReferenceRect.new(); box.position = r.position; box.size = r.size
		box.border_color = Color(0.9, 0.85, 0.6, 0.9); box.border_width = 4; box.editor_only = false
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_layer.add_child(box)
	await wait(1.4)
	for c in hint_layer.get_children():
		if c is ReferenceRect:
			c.queue_free()

# ================================================================ 背包

func has(id: String) -> bool:
	return inv.has(id)

func give(id: String) -> void:
	if not inv.has(id):
		inv.append(id)
	_rebuild_inv()

func take(id: String) -> void:
	inv.erase(id)
	if selected == id:
		selected = ""
	_rebuild_inv()

func select(id: String) -> void:
	selected = id if inv.has(id) else ""
	refresh_hud()

func toggle_inv() -> void:
	if busy or saying:
		return
	inv_panel.visible = not inv_panel.visible
	_rebuild_inv()

func _rebuild_inv() -> void:
	for c in inv_bar.get_children():
		c.queue_free()
	if inv.is_empty():
		inv_bar.add_child(make_label("（空）", Vector2.ZERO, Vector2(200, 140), 36, Color(0.5, 0.55, 0.55)))
		return
	for id in inv:
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 150)
		b.icon = load_tex("res://art/items/%s.png" % C.item_icon(id)); b.expand_icon = true
		b.add_theme_stylebox_override("normal", _style(Color(0.1, 0.12, 0.13, 0.9), Color(0.95, 0.8, 0.5) if id == selected else Color(0.5, 0.55, 0.55, 0.6)))
		b.add_theme_stylebox_override("pressed", _style(Color(0.2, 0.2, 0.2, 0.9)))
		b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.14, 0.15, 0.9)))
		b.focus_mode = Control.FOCUS_NONE
		var item_id: String = id
		b.pressed.connect(func(): _on_inv_tap(item_id))
		inv_bar.add_child(b)

func _on_inv_tap(id: String) -> void:
	if busy or saying:
		return
	if selected == id:
		selected = ""
		refresh_hud(); _rebuild_inv()
		inv_panel.visible = false
		await view_item(id)
	else:
		select(id); _rebuild_inv()
		toast("拿着：%s　（再点一次查看）" % C.item_name(id))

func view_item(id: String) -> void:
	## 查看 / 使用道具（眼镜=戴上，手机=打开）
	await C.on_item_view(id)

func toast(t: String) -> void:
	_d("toast "+t)
	toast_label.text = t
	var my := t
	await wait(1.6)
	if toast_label.text == my:
		toast_label.text = ""

# ================================================================ 字幕

func _on_catcher_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if saying:
			advanced.emit()
		catcher.accept_event()

func say(text: String) -> void:
	_d("say "+text)
	sub.text = text
	sub_panel.visible = true
	if fast:
		sub_panel.visible = false
		return
	saying = true
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	await advanced
	saying = false
	catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_panel.visible = false
	sub.text = ""

func says(lines: Array) -> void:
	for l in lines:
		await say(l)

func wait(sec: float) -> void:
	if fast:
		await get_tree().process_frame
		return
	await get_tree().create_timer(sec).timeout

func block(on: bool) -> void:
	busy = on
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP if (on or saying) else Control.MOUSE_FILTER_IGNORE

# ================================================================ 通用弹出层

func close_ui() -> void:
	if overlay == null:
		return
	var k = overlay.kind
	clear_overlay()
	overlay = null
	refresh_hud()
	overlay_closed.emit()
	C.on_overlay_closed(k)

func panel_submit(kind: String, answer: String) -> void:
	if overlay == null or overlay.kind != kind:
		return
	await C.on_panel(room, overlay.target, kind, answer)

## 文档浮层：大字始终能读；small 里的小字没戴眼镜时只显示“字太小，看不清”
func show_doc(title: String, lines: Array, small: Array = [], can_read_small := true, extra: Control = null) -> void:
	_d("doc "+title)
	overlay = {"kind": "doc", "target": title}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.75))
	var paper := Panel.new(); paper.position = Vector2(360, 80); paper.size = Vector2(1200, 820)
	paper.add_theme_stylebox_override("panel", _style(Color(0.86, 0.85, 0.8), Color(0.4, 0.4, 0.38), 6))
	r.add_child(paper)
	var t := make_label(title, Vector2(50, 30), Vector2(1100, 70), 48, Color(0.1, 0.1, 0.1)); paper.add_child(t)
	var y := 120
	for l in lines:
		paper.add_child(make_label(l, Vector2(60, y), Vector2(1080, 70), 42, Color(0.12, 0.12, 0.14)))
		y += 72 if l.length() < 26 else 120
	if small.size() > 0:
		y += 10
		if can_read_small:
			for l in small:
				var rows := int(ceil(l.length() / 31.0))
				paper.add_child(make_label(l, Vector2(60, y), Vector2(1080, 50 * rows), 34, Color(0.2, 0.2, 0.25)))
				y += 50 * rows + 10
		else:
			paper.add_child(make_label("（下面几行小字，字太小，看不清）", Vector2(60, y), Vector2(1080, 60), 34, Color(0.45, 0.45, 0.45)))
	if extra:
		paper.add_child(extra)
	r.add_child(make_btn("放下", Rect2(1620, 940, 260, 110), func(): close_ui()))

## 键盘：3×4，可选择键上不显示数字
func open_keypad(target: String, title: String) -> void:
	_d("keypad "+target)
	overlay = {"kind": "keypad", "target": target}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.85))
	_ov_image(r, "res://art/cu/cu_keypad", 0.6)
	_center(r, make_label(title, Vector2(0, 40), Vector2(VW, 70), 44))
	var disp := make_label("", Vector2(760, 120), Vector2(400, 90), 64, Color(0.6, 0.95, 0.7))
	disp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(disp)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "清", "0", "确认"]
	for i in keys.size():
		var k: String = keys[i]
		var rect := Rect2(660 + (i % 3) * 210, 230 + (i / 3) * 200, 190, 180)
		r.add_child(make_btn(k, rect, func():
			sfx("sfx_key_press", -4.0)
			if k == "清":
				disp.text = ""
			elif k == "确认":
				var code := disp.text
				disp.text = ""
				await panel_submit("keypad", code)
			elif disp.text.length() < 4:
				disp.text += k, 56))
	r.add_child(make_btn("返回", Rect2(1660, 940, 220, 110), func(): close_ui()))

## 手机
func open_phone(apps: Array, header: String) -> void:
	overlay = {"kind": "phone", "target": "phone"}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.8))
	var ph := Panel.new(); ph.position = Vector2(560, 40); ph.size = Vector2(800, 1000)
	ph.add_theme_stylebox_override("panel", _style(Color(0.05, 0.06, 0.08), Color(0.3, 0.3, 0.32), 40))
	r.add_child(ph)
	ph.add_child(make_label(header, Vector2(40, 30), Vector2(720, 60), 34, Color(0.75, 0.78, 0.8)))
	var body := make_label("", Vector2(40, 560), Vector2(720, 400), 36, Color(0.9, 0.9, 0.9))
	body.name = "Body"; ph.add_child(body)
	for i in apps.size():
		var a: Array = apps[i]
		var id: String = a[0]
		ph.add_child(make_btn(a[1], Rect2(40 + (i % 3) * 245, 120 + (i / 3) * 190, 225, 170), func(): panel_submit("phone", id), 36))
	r.add_child(make_btn("关掉", Rect2(1620, 940, 260, 110), func(): close_ui()))

func phone_show(text: String) -> void:
	if overlay == null or overlay.kind != "phone":
		return
	var ph = ov_root.get_child(0).get_child(0)
	(ph.get_node("Body") as Label).text = text

## 碎片（记忆）浮层：静帧或黑屏声音，逐句点击推进
func fragment(id: String, img: String, lines: Array, after: Array = [], replay := false) -> void:
	_d("fragment "+id)
	var fs: Array = C.fragment_sfx(id)             # 碎片画面里的声音；没有对应声音就不放
	if fs.size() == 2:
		sfx(fs[0], fs[1])
	memory_mix(true)
	block(true)
	var r := _ov_panel(Color(0, 0, 0, 1))
	overlay = {"kind": "fragment", "target": id}
	set_hud(false)
	if img != "":
		var tr := TextureRect.new(); tr.texture = load_tex(img); tr.size = Vector2(VW, VH)
		tr.stretch_mode = TextureRect.STRETCH_SCALE; tr.modulate = Color(1, 1, 1, 0)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(tr)
		if not fast:
			create_tween().tween_property(tr, "modulate:a", 1.0, 0.8)
	var tag := make_label("记忆碎片", Vector2(60, 40), Vector2(600, 60), 34, Color(0.85, 0.75, 0.55))
	r.add_child(tag)
	await wait(0.8)
	block(false)
	await says(lines)
	if not S.frags.has(id):
		S.frags.append(id)
	memory_mix(false)
	clear_overlay(); overlay = null
	refresh_hud()
	await says(after)
	if not replay:
		btn_wall.visible = true
		toast("记忆墙上多了一张碎片")
		save_game()

## 配电面板：五个闸刀 + 复位按钮。每按一下都提交给内容层，由内容层决定重画或关闭
func open_breaker(states: Array, labels: Array) -> void:
	_d("breaker %s" % [states])
	overlay = {"kind": "breaker", "target": "panel"}
	set_hud(false)
	var r := _ov_panel(Color(0.03, 0.04, 0.04, 1))
	var tex := load_tex("res://art/cu/cu_panel")
	_ov_image(r, "res://art/cu/cu_panel")
	# 正式图里五个闸刀都是“合”（手柄朝上）；“断”就把那一格上下翻过来画
	var xs := [296, 593, 885, 1178, 1458]
	var flat := StyleBoxEmpty.new()
	for i in 5:
		var cell := Rect2(xs[i] - 105, 240, 210, 375)
		var on: bool = states[i]
		if not on and tex != null:
			var at := AtlasTexture.new(); at.atlas = tex
			at.region = Rect2(cell.position * Vector2(tex.get_width() / 1920.0, tex.get_height() / 1080.0), cell.size * Vector2(tex.get_width() / 1920.0, tex.get_height() / 1080.0))
			var tr := TextureRect.new(); tr.texture = at; tr.position = cell.position; tr.size = cell.size
			tr.stretch_mode = TextureRect.STRETCH_SCALE; tr.flip_v = true; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.add_child(tr)
		_center(r, make_label(str(i + 1), Vector2(xs[i] - 60, 175), Vector2(120, 56), 40, Color(0.9, 0.9, 0.85)))
		_center(r, make_label("合" if on else "断", Vector2(xs[i] - 60, 760), Vector2(120, 56), 36, Color(0.55, 0.95, 0.6) if on else Color(0.85, 0.85, 0.85)))
		if labels[i] != "":
			var lab := make_label(labels[i], Vector2(xs[i] - 95, 660), Vector2(190, 70), 24, Color(0.12, 0.12, 0.12))
			lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_center(r, lab)
		var b := Button.new(); b.position = cell.position; b.size = cell.size; b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, flat)
		var q := "Q%d" % (i + 1)
		b.pressed.connect(func(): panel_submit("breaker", q))
		r.add_child(b)
	var rb := Button.new(); rb.position = Vector2(1606, 368); rb.size = Vector2(200, 200); rb.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		rb.add_theme_stylebox_override(st, flat)
	rb.pressed.connect(func(): panel_submit("breaker", "R"))
	r.add_child(rb)
	_center(r, make_label("门禁复位", Vector2(1606, 580), Vector2(200, 56), 30, Color(0.9, 0.88, 0.8)))
	r.add_child(make_btn("看手册", Rect2(160, 940, 300, 110), func(): close_ui(); C.on_tap("power", "manual")))
	r.add_child(make_btn("离开", Rect2(1620, 940, 260, 110), func(): close_ui()))

# ================================================================ 闪回

func start_flashback(id: String, secs: float) -> void:
	_d("start_flashback %s %s" % [id, secs])
	flash_total = secs; flash_left = secs
	_flash_last_ms = Time.get_ticks_msec()
	goto(id, false)

func end_flashback() -> void:
	_d("end_flashback left=%s" % flash_left)
	if flash_left < 0.0:
		return
	flash_left = -1.0
	if saying:
		advanced.emit()
	if overlay != null:
		clear_overlay(); overlay = null
	await C.on_flash_end()

# ================================================================ 记忆墙

func open_wall() -> void:
	if busy or saying:
		return
	overlay = {"kind": "wall", "target": ""}
	set_hud(false)
	_draw_wall("")

func _draw_wall(msg: String) -> void:
	var r := _ov_panel(Color(0.07, 0.065, 0.06, 0.98))
	_ov_image(r, "res://art/ui/ui_wall_bg", 0.2)
	var bands: Array = C.WALL_BANDS
	var owners: Array = C.WALL_OWNERS
	var cw := 270.0
	var ch := 200.0
	var x0 := 200.0
	var y0 := 100.0
	for i in bands.size():
		var l := make_label(C.band_label(bands[i][0]), Vector2(x0 + i * cw, 20), Vector2(cw - 10, 80), 28, Color(0.8, 0.78, 0.7))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		r.add_child(l)
	for j in owners.size():
		var l := make_label(C.owner_label(owners[j][0]), Vector2(10, y0 + j * ch + 60), Vector2(180, 80), 34, Color(0.8, 0.78, 0.7))
		r.add_child(l)
	for i in bands.size():
		for j in owners.size():
			var cell := Button.new(); cell.position = Vector2(x0 + i * cw + 5, y0 + j * ch + 5); cell.size = Vector2(cw - 10, ch - 10)
			cell.add_theme_stylebox_override("normal", _style(Color(0.12, 0.11, 0.1, 0.9), Color(0.3, 0.28, 0.25), 6))
			cell.add_theme_stylebox_override("hover", _style(Color(0.15, 0.14, 0.12, 0.9), Color(0.3, 0.28, 0.25), 6))
			cell.add_theme_stylebox_override("pressed", _style(Color(0.2, 0.18, 0.15, 0.9), Color(0.5, 0.45, 0.4), 6))
			cell.focus_mode = Control.FOCUS_NONE
			var b: String = bands[i][0]; var o: String = owners[j][0]
			cell.pressed.connect(func(): _wall_cell(b, o))
			r.add_child(cell)
	# 已放的卡
	var placed: Dictionary = S.wall
	var per_cell := {}
	for m in placed:
		if not per_cell.has(placed[m]):
			per_cell[placed[m]] = []
		per_cell[placed[m]].append(m)
	for key in per_cell:
		var bo: Array = key.split("|")
		var bi := _idx(bands, bo[0])
		var oi := _idx(owners, bo[1])
		if bi < 0 or oi < 0:
			continue
		var ms: Array = per_cell[key]
		var hh := (ch - 16.0) / ms.size()
		for k in ms.size():
			r.add_child(_card(ms[k], Rect2(x0 + bi * cw + 10, y0 + oi * ch + 8 + k * hh, cw - 20, hh - 4), ms.size() > 1))
	# 托盘：未放的卡
	var tray := Panel.new(); tray.position = Vector2(0, 710); tray.size = Vector2(VW, 230)
	tray.add_theme_stylebox_override("panel", _style(Color(0.03, 0.03, 0.03, 0.9), Color(0.2, 0.2, 0.2), 0))
	r.add_child(tray)
	var tb := Button.new(); tb.flat = true; tb.position = Vector2(0, 710); tb.size = Vector2(VW, 230); tb.focus_mode = Control.FOCUS_NONE
	tb.pressed.connect(func(): _wall_to_tray()); r.add_child(tb)
	var k := 0
	for m in S.frags:
		if placed.has(m):
			continue
		r.add_child(_card(m, Rect2(40 + k * 300, 725, 280, 200)))
		k += 1
	if k == 0 and S.frags.size() > 0 and msg == "":
		r.add_child(make_label("所有碎片都在墙上了。", Vector2(40, 790), Vector2(900, 60), 34, Color(0.5, 0.5, 0.5)))
	# 底部：提示语与按钮
	var info := make_label(msg if msg != "" else "点一张碎片，再点墙上的格子放上去。一组全部放上墙才会核对。", Vector2(40, 950), Vector2(1300, 110), 34, Color(0.9, 0.85, 0.7))
	r.add_child(info)
	if wall_sel != "":
		r.add_child(make_btn("重看这张", Rect2(1340, 950, 260, 110), func(): _wall_replay(wall_sel), 36))
	r.add_child(make_btn("关闭", Rect2(1640, 950, 240, 110), func(): wall_sel = ""; close_ui()))

func _center(parent: Node, l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _idx(arr: Array, key: String) -> int:
	for i in arr.size():
		if arr[i][0] == key:
			return i
	return -1

func _card(m: String, rect: Rect2, compact := false) -> Button:
	var info: Dictionary = C.frag_info(m)
	var locked: bool = S.locked.has(info.group)
	var b := Button.new(); b.position = rect.position; b.size = rect.size; b.focus_mode = Control.FOCUS_NONE
	var border := Color(0.95, 0.8, 0.45) if m == wall_sel else (Color(0.75, 0.75, 0.7) if locked else Color(0.45, 0.42, 0.38))
	var st := _style(Color(0.82, 0.78, 0.68) if not locked else Color(0.9, 0.88, 0.8), border, 4)
	st.set_border_width_all(6 if (m == wall_sel or locked) else 2)
	b.add_theme_stylebox_override("normal", st); b.add_theme_stylebox_override("hover", st); b.add_theme_stylebox_override("pressed", st)
	b.clip_contents = true
	if compact:
		var name1: String = info.name.split("\n")[0]
		b.add_child(make_label(name1 + ("　已锁" if locked else ""), Vector2(10, 2), Vector2(rect.size.x - 20, rect.size.y - 4), 24, Color(0.12, 0.1, 0.08)))
	else:
		var l := make_label(info.name, Vector2(14, 10), Vector2(rect.size.x - 28, 110), 28, Color(0.12, 0.1, 0.08)); b.add_child(l)
		var gtxt: String = info.group_label + ("　已锁定" if locked else "")
		b.add_child(make_label(gtxt, Vector2(14, rect.size.y - 50), Vector2(rect.size.x - 28, 44), 24, Color(0.35, 0.3, 0.25)))
	if not locked:
		b.pressed.connect(func(): wall_sel = "" if wall_sel == m else m; _draw_wall(""))
	else:
		b.pressed.connect(func(): wall_sel = ""; _draw_wall("这一组已经锁定。"))
	return b

func _wall_cell(band: String, owner: String) -> void:
	if wall_sel == "":
		_draw_wall("先点一张碎片。")
		return
	var m := wall_sel
	wall_sel = ""
	var msg: String = wall_place(m, band, owner)
	_draw_wall(msg)

func _wall_to_tray() -> void:
	if wall_sel != "" and S.wall.has(wall_sel):
		S.wall.erase(wall_sel)
		wall_sel = ""
		save_game()
		_draw_wall("")

func _wall_replay(m: String) -> void:
	wall_sel = ""
	clear_overlay(); overlay = null
	await C.replay_fragment(m)
	open_wall()

## 放一张碎片（测试也直接调）。返回给玩家看的提示语
func wall_place(m: String, band: String, owner: String) -> String:
	if not S.frags.has(m):
		return ""
	var g: String = C.frag_info(m).group
	if S.locked.has(g):
		return "这一组已经锁定。"
	S.wall[m] = band + "|" + owner
	save_game()
	return C.check_group(g)

# ================================================================ 复原题

func open_quiz(qs: Array) -> void:
	overlay = {"kind": "quiz", "target": "quiz"}
	set_hud(false)
	var r := _ov_panel(Color(0.02, 0.02, 0.03, 0.96))
	_center(r, make_label("出去之前，我得先弄清楚。", Vector2(0, 20), Vector2(VW, 70), 44, Color(0.85, 0.82, 0.75)))
	var picks := {}
	for i in qs.size():
		var q: Array = qs[i]
		var y := 110 + i * 190
		r.add_child(make_label(q[0], Vector2(120, y), Vector2(700, 160), 40))
		var group := ButtonGroup.new()
		for j in q[1].size():
			var opt: String = q[1][j]
			var b := make_btn(opt, Rect2(820 + j * 340, y, 320, 140), func(): picks[i] = opt, 34)
			b.toggle_mode = true; b.button_group = group
			b.add_theme_stylebox_override("pressed", _style(Color(0.35, 0.3, 0.2, 0.95), Color(0.95, 0.8, 0.45)))
			r.add_child(b)
	var msg := make_label("", Vector2(120, 900), Vector2(1100, 70), 38, Color(0.95, 0.7, 0.6)); msg.name = "Msg"
	r.add_child(msg)
	r.add_child(make_btn("就是这样", Rect2(1300, 880, 300, 120), func():
		var ans := []
		for i in qs.size():
			ans.append(picks.get(i, ""))
		await panel_submit("quiz", "|".join(ans))))
	r.add_child(make_btn("再想想", Rect2(1640, 880, 240, 120), func(): close_ui(), 34))

func quiz_msg(t: String) -> void:
	if overlay != null and overlay.kind == "quiz":
		var m = ov_root.get_child(0).get_node_or_null("Msg")
		if m:
			m.text = t

# ================================================================ 存档与设置

func save_game() -> void:
	if not started or S.is_empty() or S.get("ended", false):
		return
	var r: String = C.save_room(room)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"S": S, "inv": inv, "room": r}))

func load_game() -> bool:
	if not has_save():
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	mix_reset()
	S = _ints(d.S); inv = d.inv; room = d.room
	flash_left = -1.0; fog = 0.0
	C.after_load()
	_rebuild_inv()
	return true

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"fog": fog_enabled}))

func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			fog_enabled = bool(d.get("fog", true))

## JSON 读回的整数会变成浮点（1 → 1.0），转回整数
func _ints(v):
	if v is Dictionary:
		for k in v:
			v[k] = _ints(v[k])
	elif v is Array:
		for i in v.size():
			v[i] = _ints(v[i])
	elif v is float and v == floor(v):
		return int(v)
	return v

func end_game() -> void:
	S.ended = true
	delete_save()
