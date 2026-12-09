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
var assist := false        # 辅助模式（菜单开关，默认关）：打开后常驻框出可点的地方
var text_log: Array = []   # 玩家看到过的所有文字（测试用：检查某些字在某一步之前没出现过）
var rec := {"n": {}, "ev": []}   # 试玩匿名记录（只记操作和时间）
var _t0 := 0

# 节点
var world: Node2D
var bg: Sprite2D
var patches: Node2D
var blur_rect: ColorRect
var fog_rect: ColorRect
var ui: CanvasLayer
var hud: Control
var inv_bar: HBoxContainer
var inv_panel: Control
var held_label: Label
var sub_panel: Control
var sub: Label
var toast_label: Label
var catcher: Control
var ov_root: Control
var btn_back: TextureButton
var btn_wall: TextureButton
var btn_hint: TextureButton
var btn_inv: TextureButton
var btn_menu: TextureButton
var fog_bar: Control
var flash_bar: Control
var hint_layer: Node2D
var portrait_cover: Control

# 正式界面（art/ui2）
const UI_DIR := "res://art/ui2/"
const INK_LIGHT := Color(0.88, 0.9, 0.88)    # 金属上的浅色字
const INK_DARK := Color(0.16, 0.12, 0.09)    # 纸上的墨色字
var _tcache := {}
var serif: Font
var side := 0.0              # 两侧黑边宽度（画布像素）
var side_mode := false       # 黑边够宽：常驻按钮放进黑边
var side_layer: CanvasLayer
var side_btns := {}
var wall_new := false
var cont_mark: TextureRect
var _hold_sprite: Sprite2D
var _card_rects := {}
var _phone_body: Label
var _quiz_msg: Label
var _portrait_layer: CanvasLayer
var _blur_layer: CanvasLayer
var _hint_layer_root: CanvasLayer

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
	serif = load("res://fonts/serif.otf")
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
	_set_bar(fog_bar, fog)
	if sub_panel.visible and cont_mark:
		cont_mark.texture = ui_tex("cont_on" if (Time.get_ticks_msec() / 450) % 2 == 0 else "cont_off")
	# 闪回计时（测试模式下不自动走，由测试调用 end_flashback）
	if flash_left >= 0.0:
		flash_bar.visible = true
		_set_bar(flash_bar, flash_left / flash_total)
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
	hint_layer = Node2D.new(); hl.add_child(hint_layer); _hint_layer_root = hl
	var bl := CanvasLayer.new(); bl.layer = 1; add_child(bl); _blur_layer = bl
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

func make_btn(text: String, rect: Rect2, cb: Callable, fs := 40) -> Control:
	## 场景层通用按钮：金属长按钮（mbtn），文字由程序显示
	return img_btn("mbtn", "mbtn_p", rect, cb, text, fs)

## ---------------------------------------------------------------- 界面贴图（art/ui2，资产基准见 CLAUDE.md）

func make_label(text: String, pos: Vector2, size: Vector2, fs := 40, col := Color(0.88, 0.9, 0.88)) -> Label:
	var l := Label.new()
	l.text = text; l.position = pos; l.size = size
	if text != "":
		text_log.append(text)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _build_ui() -> void:
	ui = CanvasLayer.new(); ui.layer = 10; add_child(ui)
	hud = Control.new(); hud.size = Vector2(VW, VH); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(hud)
	# 电脑叠加版（画面内，没有黑边时用）：右上 记忆墙/提示/菜单，左下 背包，右下 返回
	btn_wall = img_btn("btn_wall", "btn_wall_p", Rect2(1412, 30, 240, 88), func(): open_wall(), "记忆墙", 34, INK_LIGHT, Vector2(0.32, 0.94)); hud.add_child(btn_wall)
	btn_hint = img_btn("btn_hint", "btn_hint_p", Rect2(1432, 30, 220, 88), func(): show_hints(), "提示", 34, INK_LIGHT, Vector2(0.34, 0.94)); hud.add_child(btn_hint)
	btn_menu = img_btn("btn_menu", "btn_menu_p", Rect2(1658, 30, 222, 88), func(): open_menu(), "菜单", 34, INK_LIGHT, Vector2(0.34, 0.94)); hud.add_child(btn_menu)
	btn_inv = img_btn("btn_inv", "btn_inv_p", Rect2(30, 958, 240, 90), func(): toggle_inv(), "背包", 34, INK_LIGHT, Vector2(0.34, 0.94)); hud.add_child(btn_inv)
	btn_back = img_btn("btn_back", "btn_back_p", Rect2(1630, 962, 256, 84), func(): go_back(), "返回", 34, INK_LIGHT, Vector2(0.3, 0.94)); hud.add_child(btn_back)
	# 背包栏：三段拉伸底板 + 道具格
	inv_panel = Control.new(); inv_panel.position = Vector2(282, 884); inv_panel.size = Vector2(1100, 170)
	inv_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var ew := 345.0 * 170.0 / 212.0
	tex_rect("inv_l", Rect2(0, 0, ew, 170), inv_panel)
	tex_rect("inv_m", Rect2(ew, 0, 1100 - 2 * ew, 170), inv_panel)
	tex_rect("inv_r", Rect2(1100 - ew, 0, ew, 170), inv_panel)
	hud.add_child(inv_panel); inv_panel.visible = false
	inv_bar = HBoxContainer.new(); inv_bar.position = Vector2(176, 18); inv_bar.size = Vector2(760, 134)
	inv_bar.add_theme_constant_override("separation", 18); inv_panel.add_child(inv_bar)
	held_label = make_label("", Vector2(290, 830), Vector2(900, 50), 34, Color(0.95, 0.85, 0.6)); hud.add_child(held_label)
	held_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); held_label.add_theme_constant_override("shadow_offset_y", 2)
	# 雾值条 / 闪回计时条
	fog_bar = _make_bar("fog_trough", "fog_fill", Rect2(560, 34, 800, 78), Vector4(24, 13, 24, 13)); fog_bar.visible = false; hud.add_child(fog_bar)
	flash_bar = _make_bar("timer_trough", "timer_fill", Rect2(560, 40, 800, 52), Vector4(22, 9, 22, 9)); flash_bar.visible = false; hud.add_child(flash_bar)
	# 弹出层
	ov_root = Control.new(); ov_root.size = Vector2(VW, VH); ov_root.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(ov_root)
	toast_label = make_label("", Vector2(460, 130), Vector2(1000, 60), 34, Color(0.92, 0.88, 0.78))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; ui.add_child(toast_label)
	toast_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); toast_label.add_theme_constant_override("shadow_offset_y", 2)
	# 字幕（最上层）+ 点击捕获：金属字幕条半透明，条后面的画面模糊
	catcher = Control.new(); catcher.size = Vector2(VW, VH); catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catcher.gui_input.connect(_on_catcher_input); ui.add_child(catcher)
	sub_panel = Control.new(); sub_panel.position = Vector2(180, 808); sub_panel.size = Vector2(1560, 150)
	sub_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; sub_panel.visible = false; ui.add_child(sub_panel)
	var blur := ColorRect.new(); blur.position = Vector2(14, 12); blur.size = sub_panel.size - Vector2(28, 24); blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new(); bm.shader = load("res://scripts/sub_blur.gdshader"); blur.material = bm
	sub_panel.add_child(blur)
	var bar := NinePatchRect.new(); bar.texture = ui_tex("sub_bar"); bar.size = sub_panel.size; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.patch_margin_left = 70; bar.patch_margin_right = 70; bar.patch_margin_top = 60; bar.patch_margin_bottom = 60
	bar.self_modulate = Color(1, 1, 1, 0.6); sub_panel.add_child(bar)
	sub = make_label("", Vector2(70, 14), Vector2(1420, 122), 44)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); sub.add_theme_constant_override("shadow_offset_y", 2)
	sub_panel.add_child(sub)
	cont_mark = tex_rect("cont_on", Rect2(1490, 92, 36, 34), sub_panel)
	# 两侧黑边里的常驻按钮（手机侧边版）
	side_layer = CanvasLayer.new(); side_layer.layer = 11; add_child(side_layer)
	side_btns["back"] = _side_btn("side_back", "side_back_p", "返回", func(): go_back())
	side_btns["inv"] = _side_btn("side_inv", "side_inv_p", "背包", func(): toggle_inv())
	side_btns["menu"] = _side_btn("side_menu", "side_menu_p", "菜单", func(): open_menu())
	side_btns["hint"] = _side_btn("side_hint", "side_hint_p", "提示", func(): show_hints())
	side_btns["wall"] = _side_btn("side_wall", "side_wall_p", "记忆墙", func(): open_wall())
	# 竖屏提示
	var pl := CanvasLayer.new(); pl.layer = 50; add_child(pl)
	portrait_cover = ColorRect.new(); (portrait_cover as ColorRect).color = Color.BLACK; portrait_cover.size = Vector2(4000, 4000); portrait_cover.position = Vector2(-1000, -1000)
	var pimg := tex_rect("portrait", Rect2(1000 + 660, 1000 + 160, 600, 515), portrait_cover)
	pimg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var plab := make_label("请把手机横过来", Vector2(1000, 1000 + 720), Vector2(VW, 120), 72)
	plab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; portrait_cover.add_child(plab)
	portrait_cover.visible = false; pl.add_child(portrait_cover)
	_portrait_layer = pl
	set_hud(false)

func _on_resize() -> void:
	var s := DisplayServer.window_get_size()
	portrait_cover.visible = s.y > s.x and not fast
	var vis := get_viewport().get_visible_rect().size
	side = max(0.0, floor((vis.x - VW) / 2.0))
	var top: float = max(0.0, floor((vis.y - VH) / 2.0))
	side_mode = side >= 110.0
	var off := Vector2(side, top)
	get_viewport().canvas_transform = Transform2D(0.0, off)
	for l in [ui, _blur_layer, _hint_layer_root]:
		if l:
			l.offset = off
	if _portrait_layer:
		_portrait_layer.offset = off
	# 侧边按钮位置：左边 返回(上) 背包(下)；右边 菜单 提示 记忆墙(从上往下)
	var lx := side / 2.0 - 85.0
	var rx := side + VW + side / 2.0 - 85.0
	_place_side("back", lx, top + 30); _place_side("inv", lx, top + VH - 180)
	_place_side("menu", rx, top + 30); _place_side("wall", rx, top + 200)
	if ui and started:
		refresh_hud()
	elif ui:
		set_hud(false)

func set_hud(on: bool) -> void:
	_hv("menu", on)
	_hv("hint", false)            # 常驻“提示”按钮已去掉（S1），改为菜单里的辅助模式
	_hv("inv", on)
	_hv("wall", on and S.get("frags", []).size() > 0)
	_hv("back", on and C.room_back(room) != "")
	if not on:
		inv_panel.visible = false

func refresh_hud() -> void:
	set_hud(started and overlay == null)
	if flash_left >= 0.0:
		_hv("wall", false); _hv("inv", false); _hv("menu", false)
		_hv("back", started and overlay == null and C.room_back(room) != "" and C.room_back(room) != "__flash")
	held_label.text = ("拿着：" + C.item_name(selected)) if selected != "" else ""
	refresh_assist()

func refresh_assist() -> void:
	## 辅助模式：没有弹出层时，常驻框出当前房间可点的地方
	if hint_layer == null:
		return
	for c in hint_layer.get_children():
		if c.has_meta("assistbox"):
			c.queue_free()
	if not (assist and started and overlay == null and room != ""):
		return
	for r in C.visible_spots(room):
		var b := _corner_box(r, hint_layer)
		b.set_meta("assistbox", true)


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
	tex_rect("title_logo", Rect2(440, 110, 1040, 298), r)
	var t2 := make_label("第一部 · 九十九　　试玩版（序章 + 第一章）", Vector2(0, 432), Vector2(VW, 60), 36, Color(0.62, 0.66, 0.66))
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(t2)
	if has_save():
		r.add_child(img_btn("tbtn", "tbtn_p", Rect2(560, 600, 380, 175), func(): _start(true), "继续", 46))
		r.add_child(img_btn("tbtn", "tbtn_p", Rect2(980, 600, 380, 175), func(): _start(false), "从头开始", 46))
	else:
		r.add_child(img_btn("tbtn", "tbtn_p", Rect2(760, 600, 400, 184), func(): _start(false), "点击开始", 46))
	_fog_toggle(r, Vector2(790, 820))
	var t3 := make_label("建议戴耳机　·　横屏游玩", Vector2(0, 980), Vector2(VW, 60), 30, Color(0.5, 0.55, 0.55))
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
	var r := _ov_panel(Color(0, 0, 0, 0.78))
	tex_rect("menu_panel", Rect2(460, 150, 1000, 602), r)
	r.add_child(make_btn("继续游戏", Rect2(700, 200, 520, 130), func(): close_ui(), 42))
	_fog_toggle(r, Vector2(757, 350))
	_toggle(r, Vector2(757, 470), "辅助模式", func(): return assist, func(): assist = not assist; save_settings(); ev("assist", assist))
	r.add_child(make_btn("回到标题", Rect2(700, 600, 520, 130), func(): save_game(); clear_overlay(); show_title(), 42))
	var l := make_label("雾视关闭后：观察室的监视器不能长按注视，其余照常。\n辅助模式打开后：画面里能点的地方会一直框出来。", Vector2(360, 790), Vector2(1200, 140), 30, Color(0.62, 0.66, 0.66))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(l)

func toggle_fog_setting() -> void:
	fog_enabled = not fog_enabled
	save_settings()

func show_end(lines: Array) -> void:
	overlay = {"kind": "end", "target": ""}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 1))
	_ov_image(r, "res://art/bg/bg_end", 0.55)
	var y := 200
	for l in lines:
		var lab := make_label(l, Vector2(0, y), Vector2(VW, 90), 56 if y == 200 else 40, Color(0.8, 0.84, 0.82))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(lab)
		y += 100
	var sm := make_label(log_summary(), Vector2(160, y + 10), Vector2(VW - 320, 200), 26, Color(0.6, 0.64, 0.62))
	sm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(sm)
	r.add_child(img_btn("end_btn", "end_btn_p", Rect2(740, 820, 440, 126), func(): clear_overlay(); show_title(), "回到标题", 42))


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
	text_log = []
	rec = {"n": {}, "ev": []}; _t0 = Time.get_ticks_msec()
	ev("start", assist)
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
				_hold_ring(p, true)
				_hold_check()
		else:
			if not pressing:
				return
			pressing = false
			_hold_ring(p, false)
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
		_hold_ring(press_pos, true, true)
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
	refresh_assist()

func _tap_ring(pos: Vector2, hit: bool) -> void:
	## 点按反馈：落点出现金属圈，点到东西时亮、点空时淡
	var ring := Sprite2D.new(); ring.texture = ui_tex("tap_ring")
	ring.position = pos
	ring.scale = Vector2.ONE * (0.8 if hit else 0.55)
	ring.modulate = Color(1, 1, 1, 0.95 if hit else 0.4)
	hint_layer.add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", ring.scale * 1.6, 0.35)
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
	## 物件四角的角标亮两下，告诉玩家“这里能动”（画在模糊层上面）
	var box := _corner_box(r, hint_layer); box.modulate.a = 0.0
	var tw := create_tween()
	for i in 2:
		tw.tween_property(box, "modulate:a", 1.0, 0.35)
		tw.tween_property(box, "modulate:a", 0.0, 0.45)
	tw.tween_callback(box.queue_free)

func show_hints() -> void:
	if busy or saying or overlay != null:
		return
	for c in hint_layer.get_children():
		if c.has_meta("hintbox"):
			c.queue_free()
	for r in C.visible_spots(room):
		_corner_box(r, hint_layer)
	await wait(1.4)
	for c in hint_layer.get_children():
		if c.has_meta("hintbox"):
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
		inv_bar.remove_child(c)
		c.queue_free()
	for i in 5:
		var id: String = inv[i] if i < inv.size() else ""
		var b := TextureButton.new()
		b.custom_minimum_size = Vector2(134, 134); b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_SCALE
		b.focus_mode = Control.FOCUS_NONE
		if id == "":
			b.texture_normal = ui_tex("slot_empty"); b.disabled = true; b.texture_disabled = ui_tex("slot_empty")
		else:
			b.texture_normal = ui_tex("slot_sel" if id == selected else "slot"); b.texture_hover = b.texture_normal
			b.texture_pressed = ui_tex("slot_p")
			var ic := tex_rect("", Rect2(14, 14, 106, 106), b); ic.texture = load_tex("res://art/items/%s.png" % C.item_icon(id))
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var item_id: String = id
			b.button_down.connect(func(): _press_snd("metal"))
			b.pressed.connect(func(): _on_inv_tap(item_id))
		inv_bar.add_child(b)

func _on_inv_tap(id: String) -> void:
	if busy or saying:
		return
	if selected == id:
		selected = ""
		refresh_hud(); _rebuild_inv()
		inv_panel.visible = false
		item_card(id)
	else:
		select(id); _rebuild_inv()
		toast("拿着：%s　（再点一次查看）" % C.item_name(id))

## 道具卡：放大看道具，按钮“使用/查看”交给内容层（眼镜=戴上，手机=打开……）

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
	text_log.append(text)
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

## 文档浮层：按文档选纸（方格纸/活页横线纸/表格纸/活页本），文字由程序显示。小字没戴眼镜时只显示“字太小，看不清”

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
	var kind := "paper_lined"
	if title.begins_with("白板"):
		kind = "paper_grid"
	elif title.begins_with("给药单"):
		kind = "paper_table"
	elif title.begins_with("设施手册"):
		kind = "paper_book"
	var paper := tex_rect(kind, Rect2(340, 50, 1240, 830), r)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var x0 := 150 if kind == "paper_lined" else 90
	var w := 1240 - x0 - 90
	var cols := [[x0, w]]
	if kind == "paper_book":
		cols = [[90, 480], [680, 480]]
	var t := make_label(title, Vector2(x0, 50), Vector2(w, 80), 50, INK_DARK); t.add_theme_font_override("font", serif); paper.add_child(t)
	var all: Array = []
	for l in lines:
		all.append([l, 42, INK_DARK])
	if small.size() > 0:
		if can_read_small:
			for l in small:
				all.append([l, 34, Color(0.2, 0.2, 0.26)])
		else:
			all.append(["（下面几行小字，字太小，看不清）", 34, Color(0.42, 0.4, 0.38)])
	var ci := 0
	var y := 150
	for item in all:
		var cw: int = cols[ci][1]
		var per := int(cw / float(item[1]))
		var rows: int = max(1, int(ceil(String(item[0]).length() / float(max(per, 1)))))
		var hgt: int = rows * int(item[1] * 1.45) + 14
		if y + hgt > 790 and ci + 1 < cols.size():
			ci += 1; y = 150; cw = cols[ci][1]
		paper.add_child(make_label(item[0], Vector2(cols[ci][0], y), Vector2(cw, hgt), item[1], item[2]))
		y += hgt
	if extra:
		paper.add_child(extra)
	r.add_child(paper_btn("pbtn_close", Rect2(1580, 930, 320, 130), func(): close_ui(), "放下"))

## 键盘：金属键盘外壳上叠状态键。1–9 / 清 0 退格 / 返回 确认


## 键盘：3×4，可选择键上不显示数字
func open_keypad(target: String, title: String) -> void:
	_d("keypad "+target)
	overlay = {"kind": "keypad", "target": target}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.85))
	_ov_image(r, "res://art/cu/cu_keypad", 0.65)
	var s := 980.0 / 901.0
	var o := Vector2((VW - 520.0 * s) / 2.0, 50)
	tex_rect("keypad_body", Rect2(o, Vector2(520, 901) * s), r)
	var tl := make_label(title.replace("　·　", "\n"), Vector2(80, 120), Vector2(520, 200), 40, INK_LIGHT); r.add_child(tl)
	var disp_bg := tex_rect("kp_disp", Rect2(o + Vector2(36, 54) * s, Vector2(448, 100) * s), r)
	var disp := make_label("", disp_bg.position, disp_bg.size, 64, Color(0.75, 0.95, 0.8))
	disp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; disp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; r.add_child(disp)
	var cols := [[52, 178], [197, 328], [347, 470]]
	var rows := [[192, 310], [332, 450], [476, 590], [608, 732]]
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "清", "0", "退格"]
	for i in keys.size():
		var k: String = keys[i]
		var c: Array = cols[i % 3]; var rw: Array = rows[i / 3]
		var rect := Rect2(o + Vector2(c[0], rw[0]) * s, Vector2(c[1] - c[0], rw[1] - rw[0]) * s)
		r.add_child(img_btn("key", "key_p", rect, func():
			if k == "清":
				disp.text = ""
			elif k == "退格":
				disp.text = disp.text.left(max(0, disp.text.length() - 1))
			elif disp.text.length() < 4:
				disp.text += k, k, 56 if k.length() == 1 else 34, INK_LIGHT, Vector2(0.06, 0.94)))
	r.add_child(img_btn("keyw", "keyw_p", Rect2(o + Vector2(53, 750) * s, Vector2(197, 92) * s), func(): close_ui(), "返回", 36))
	var ok := img_btn("keyw_err", "keyw_ok", Rect2(o + Vector2(270, 750) * s, Vector2(197, 92) * s), func():
		var code := disp.text
		var right: bool = code == C.LOCKER_CODE
		disp_bg.texture = ui_tex("kp_disp_ok" if right else "kp_disp_err")
		disp.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7) if right else Color(1.0, 0.45, 0.4))
		await wait(0.35)
		disp.text = ""
		await panel_submit("keypad", code)
		if is_instance_valid(disp_bg):
			disp_bg.texture = ui_tex("kp_disp")
			disp.add_theme_color_override("font_color", Color(0.75, 0.95, 0.8)), "确认", 36)
	r.add_child(ok)

## 手机


## 手机
func open_phone(apps: Array, header: String) -> void:
	overlay = {"kind": "phone", "target": "phone"}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.8))
	var ps := 1000.0 / 1358.0
	var po := Vector2((VW - 748.0 * ps) / 2.0, 40)
	tex_rect("phone", Rect2(po, Vector2(748, 1358) * ps), r)
	var scr := Rect2(po + Vector2(52, 70) * ps, Vector2(644, 1220) * ps)
	r.add_child(make_label(header, scr.position + Vector2(20, 40), Vector2(scr.size.x - 40, 60), 21, Color(0.72, 0.75, 0.78)))
	_phone_body = make_label("", scr.position + Vector2(24, 520), Vector2(scr.size.x - 48, 380), 32, Color(0.9, 0.9, 0.9))
	r.add_child(_phone_body)
	var cw := (scr.size.x - 40) / 3.0
	for i in apps.size():
		var a: Array = apps[i]
		var id: String = a[0]
		var p := scr.position + Vector2(20 + (i % 3) * cw + (cw - 118) / 2.0, 130 + (i / 3) * 190)
		r.add_child(img_btn("app_" + id, "app_" + id + "_p", Rect2(p, Vector2(118, 118)), func(): panel_submit("phone", id)))
		var l := make_label(a[1], p + Vector2(-20, 122), Vector2(158, 40), 24, Color(0.85, 0.86, 0.86))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; r.add_child(l)
	r.add_child(img_btn("btn_close", "btn_close_p", Rect2(1620, 962, 260, 84), func(): close_ui(), "关掉", 34, INK_LIGHT, Vector2(0.3, 0.94)))

func phone_show(text: String) -> void:
	if overlay == null or overlay.kind != "phone" or not is_instance_valid(_phone_body):
		return
	_phone_body.text = text

## 碎片（记忆）浮层：静帧或黑屏声音，逐句点击推进。外框和左上角标是档案纸那套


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
	tex_rect("frag_frame", Rect2(0, 0, VW, VH), r)
	tex_rect("frag_tag", Rect2(40, 34, 667, 101), r)
	var nm: String = String(C.frag_info(id).get("name", "")).split("\n")[0]
	var tl := make_label(nm, Vector2(352, 34), Vector2(340, 101), 30, INK_DARK)
	tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; tl.add_theme_font_override("font", serif); r.add_child(tl)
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
		set_wall_btn(true)
		set_wall_new(true)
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
	set_wall_new(false)
	_draw_wall("")

func _draw_wall(msg: String) -> void:
	var r := _ov_panel(Color(0.07, 0.065, 0.06, 0.98))
	_ov_image(r, "res://art/ui/ui_wall_bg", 0.1)
	_card_rects = {}
	var bands: Array = C.WALL_BANDS
	var owners: Array = C.WALL_OWNERS
	var cw := 270.0
	var ch := 196.0
	var x0 := 200.0
	var y0 := 104.0
	for i in bands.size():
		var hb := tex_rect("head_short", Rect2(x0 + i * cw + 8, 18, cw - 16, 76), r)
		var l := make_label(C.band_label(bands[i][0]), Vector2(8, 2), Vector2(cw - 32, 72), 24 if "\n" in String(bands[i][1]) else 28, INK_DARK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("line_spacing", -4)
		hb.add_child(l)
	for j in owners.size():
		var hb := tex_rect("head_short", Rect2(10, y0 + j * ch + 60, 180, 76), r)
		var l := make_label(C.owner_label(owners[j][0]), Vector2(6, 0), Vector2(168, 76), 28, INK_DARK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(l)
	var placed: Dictionary = S.wall
	for i in bands.size():
		for j in owners.size():
			var b: String = bands[i][0]; var o: String = owners[j][0]
			var free := not placed.values().has(b + "|" + o)
			var cell := img_btn("cell_ok" if (wall_sel != "" and free) else "cell", "cell_p", Rect2(x0 + i * cw + 4, y0 + j * ch + 4, cw - 8, ch - 8), func(): _wall_cell(b, o), "", 40, INK_LIGHT, Vector2(0, 1), "metal")
			r.add_child(cell)
	# 已放的卡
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
		var cr := Rect2(x0 + bi * cw + 12, y0 + oi * ch + 10, cw - 24, ch - 20)
		if ms.size() == 1:
			r.add_child(_card(ms[0], cr, "w"))
		else:
			tex_rect("card_w_stack", cr, r)
			var hh := (cr.size.y - 24) / ms.size()
			for k in ms.size():
				r.add_child(_card(ms[k], Rect2(cr.position + Vector2(8, 8 + k * hh), Vector2(cr.size.x - 30, hh - 2)), "s"))
	# 托盘：未放的卡
	tex_rect("tray", Rect2(0, 704, VW, 236), r)
	var tb := Button.new(); tb.flat = true; tb.position = Vector2(0, 704); tb.size = Vector2(VW, 236); tb.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus"]:
		tb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	tb.pressed.connect(func(): _wall_to_tray()); r.add_child(tb)
	var k := 0
	for m in S.frags:
		if placed.has(m):
			continue
		r.add_child(_card(m, Rect2(56 + k * 300, 722, 280, 200), "t"))
		k += 1
	if k == 0 and S.frags.size() > 0 and msg == "":
		r.add_child(make_label("所有碎片都在墙上了。", Vector2(60, 790), Vector2(900, 60), 34, Color(0.6, 0.62, 0.62)))
	# 底部：提示语与按钮
	var info := make_label(msg if msg != "" else "点一张碎片，再点墙上的格子放上去。一组全部放上墙才会核对。", Vector2(40, 950), Vector2(1240, 110), 32, Color(0.95, 0.9, 0.78))
	info.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95)); info.add_theme_constant_override("shadow_offset_y", 2)
	r.add_child(info)
	if wall_sel != "":
		r.add_child(paper_btn("pbtn_replay", Rect2(1290, 944, 300, 122), func(): _wall_replay(wall_sel), "重看这张", 32))
	r.add_child(paper_btn("pbtn_close", Rect2(1600, 944, 300, 122), func(): wall_sel = ""; close_ui(), "关闭"))

## 碎片卡：t=托盘里，w=墙上单张，s=同格叠放里的一条

func _center(parent: Node, l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _idx(arr: Array, key: String) -> int:
	for i in arr.size():
		if arr[i][0] == key:
			return i
	return -1

func _card(m: String, rect: Rect2, where: String) -> TextureButton:
	var info: Dictionary = C.frag_info(m)
	var locked: bool = S.locked.has(info.group)
	var sel := m == wall_sel
	var t := ""
	if where == "t":
		t = "card_t_sel" if sel else "card_t"
	elif where == "w":
		t = "card_w_lock" if locked else ("card_w_sel" if sel else "card_w_on")
	var b := TextureButton.new(); b.position = rect.position; b.size = rect.size; b.focus_mode = Control.FOCUS_NONE
	b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_SCALE
	if t != "":
		b.texture_normal = ui_tex(t)
	_card_rects[m] = rect
	var pad_top := 22.0 if where == "w" else 14.0
	if where == "s":
		var name1: String = info.name.split("\n")[0]
		var l := make_label(name1 + ("　已锁" if locked else ""), Vector2(6, 0), Vector2(rect.size.x - 12, rect.size.y), 22, Color(0.75, 0.1, 0.08) if sel else INK_DARK)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; b.add_child(l)
	else:
		var l := make_label(info.name, Vector2(18, pad_top), Vector2(rect.size.x - 36, rect.size.y - 70), 26 if where == "w" else 28, INK_DARK); b.add_child(l)
		var gtxt: String = info.group_label + ("　已锁定" if locked else "")
		b.add_child(make_label(gtxt, Vector2(18, rect.size.y - 48), Vector2(rect.size.x - 60, 40), 22, Color(0.4, 0.32, 0.26)))
	b.button_down.connect(func(): _press_snd("paper"))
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
	var g: String = C.frag_info(m).group
	var was_locked: bool = S.locked.has(g)
	var msg: String = wall_place(m, band, owner)
	_draw_wall(msg)
	if not was_locked and S.locked.has(g):
		_lock_anim(g)
	elif msg.contains("不对") or msg.contains("拼不起来"):
		_wrong_anim()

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
	_ov_image(r, "res://art/ui/ui_wall_bg", 0.45)
	_center(r, make_label(C.QUIZ_TITLE, Vector2(0, 16), Vector2(VW, 70), 42, Color(0.92, 0.88, 0.8)))
	var picks := {}
	var rh: float = min(186.0, 770.0 / qs.size())       # 行高：题多就压扁
	var nopt := 0
	for q in qs:
		nopt = max(nopt, q[1].size())
	var ow: float = min(370.0, (1880.0 - 560.0) / nopt - 12.0)
	for i in qs.size():
		var q: Array = qs[i]
		var y := int(96 + i * rh)
		var ql := make_label(q[0], Vector2(60, y), Vector2(480, rh - 16), 32 if qs.size() > 4 else 38, Color(0.92, 0.9, 0.84))
		ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ql.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95)); ql.add_theme_constant_override("shadow_offset_y", 2)
		r.add_child(ql)
		var btns: Array = []
		for j in q[1].size():
			var opt: String = q[1][j]
			var ofs := 32 if opt.length() <= 8 else (24 if opt.length() <= 12 else 20)
			var b := paper_btn("opt", Rect2(560 + j * (ow + 12), y + 2, ow, rh - 12), func(): pass, opt, ofs)
			var tl = b.get_node_or_null("Text")
			if tl and opt.length() > 8:
				tl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			btns.append(b)
			r.add_child(b)
		for j in btns.size():
			var b: TextureButton = btns[j]
			var opt: String = q[1][j]
			b.pressed.connect(func():
				picks[i] = opt
				for o in btns:
					o.texture_normal = ui_tex("opt"); o.texture_hover = o.texture_normal
				b.texture_normal = ui_tex("opt_sel"); b.texture_hover = b.texture_normal)
	_quiz_msg = make_label("", Vector2(80, 910), Vector2(1080, 70), 38, Color(1.0, 0.72, 0.62))
	_quiz_msg.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95)); _quiz_msg.add_theme_constant_override("shadow_offset_y", 2)
	r.add_child(_quiz_msg)
	r.add_child(paper_btn("opt_submit", Rect2(1180, 890, 400, 120), func():
		var ans := []
		for i in qs.size():
			ans.append(picks.get(i, ""))
		await panel_submit("quiz", "|".join(ans)), "就是这样", 38))
	r.add_child(paper_btn("pbtn_close", Rect2(1600, 890, 300, 122), func(): close_ui(), "再想想", 32))

# ================================================================ 实验舱终端（A03/A05/A06）
## mode: "black" 黑屏（反光的脸；底部电子墨水设备日志）/ "session" 会话界面（核对编号与中断原因）
## 按钮都提交给内容层：wake / compare / devlog / "编号|原因"
var _term_msg: Label
var _term_id: Label
var _term_screen: ColorRect

func open_terminal(mode: String, opts: Dictionary) -> void:
	_d("terminal " + mode)
	overlay = {"kind": "terminal", "target": mode}
	set_hud(false)
	var r := _ov_panel(Color(0.02, 0.02, 0.02, 0.9))
	var scr := ColorRect.new(); scr.position = Vector2(330, 60); scr.size = Vector2(1260, 720)
	scr.color = Color(0.015, 0.02, 0.02) if mode == "black" else Color(0.05, 0.09, 0.08)
	scr.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.add_child(scr); _term_screen = scr
	var green := Color(0.62, 0.9, 0.72)
	if mode == "black":
		# 反光的脸（占位）：没戴眼镜是糊的
		var face := make_label("（黑屏里映出一张脸）" if opts.get("clear", false) else "（黑屏里映出一张脸，糊的）", Vector2(0, 250), Vector2(1260, 80), 40, Color(0.5, 0.52, 0.52, 0.8 if opts.get("clear", false) else 0.45))
		face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; scr.add_child(face)
		if opts.get("log_text", "") != "":
			var lg := make_label(opts.log_text, Vector2(60, 470), Vector2(1140, 230), 30, Color(0.78, 0.8, 0.76))
			scr.add_child(lg)
		var bx := 330
		if opts.get("wake", false):
			var amber := make_btn("琥珀色按钮", Rect2(bx, 820, 400, 120), func(): panel_submit("terminal", "wake"), 36)
			amber.modulate = Color(1.0, 0.75, 0.35); r.add_child(amber); bx += 420
		if opts.get("compare", false):
			r.add_child(make_btn("拿工牌照片对照", Rect2(bx, 820, 460, 120), func(): panel_submit("terminal", "compare"), 36)); bx += 480
		if opts.get("devlog", false):
			r.add_child(make_btn("看底下的小字", Rect2(bx, 820, 400, 120), func(): panel_submit("terminal", "devlog"), 36)); bx += 420
	else:
		for row in [["明识 · 实验控制终端", 30, 30], ["会话中断 · 进度 99%", 90, 52], ["请核对会话信息以结束会话", 170, 30]]:
			scr.add_child(make_label(row[0], Vector2(50, row[1]), Vector2(760, 80), row[2], green))
		var st := make_label("主供电：离线\n备用供电：已接入\n会话退出方式：未正常结束", Vector2(830, 24), Vector2(410, 150), 26, Color(0.95, 0.7, 0.4))
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; scr.add_child(st)
		scr.add_child(make_label("受试者编号", Vector2(50, 250), Vector2(260, 70), 34, green))
		var disp := ColorRect.new(); disp.color = Color(0, 0, 0, 0.6); disp.position = Vector2(310, 245); disp.size = Vector2(220, 76); scr.add_child(disp)
		_term_id = make_label("", Vector2(310, 245), Vector2(220, 76), 48, green)
		_term_id.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _term_id.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; scr.add_child(_term_id)
		var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "退格"]
		for i in keys.size():
			var k: String = keys[i]
			var kr := Rect2(scr.position + Vector2(570 + (i % 6) * 112, 238 + (i / 6) * 96), Vector2(104 if k.length() == 1 else 216, 88))
			r.add_child(img_btn("key", "key_p", kr, func():
				if k == "退格":
					_term_id.text = _term_id.text.left(max(0, _term_id.text.length() - 1))
				elif _term_id.text.length() < 3:
					_term_id.text += k, k, 40 if k.length() == 1 else 30))
		scr.add_child(make_label("中断原因", Vector2(50, 450), Vector2(260, 70), 34, green))
		var reason := {"v": ""}
		var rbtns: Array = []
		var reasons: Array = opts.get("reasons", [])
		for j in reasons.size():
			var rs: String = reasons[j]
			var b := make_btn("□ " + rs, Rect2(scr.position + Vector2(300 + j * 310, 440), Vector2(296, 96)), func(): pass, 32)
			rbtns.append(b); r.add_child(b)
		for j in rbtns.size():
			var b: TextureButton = rbtns[j]
			var rs: String = reasons[j]
			b.pressed.connect(func():
				reason.v = rs
				for k2 in rbtns.size():
					btn_text(rbtns[k2], ("■ " if rbtns[k2] == b else "□ ") + reasons[k2]))
		_term_msg = make_label("", Vector2(50, 580), Vector2(1160, 70), 36, Color(1.0, 0.5, 0.42))
		scr.add_child(_term_msg)
		r.add_child(make_btn("确认并结束会话", Rect2(330, 820, 520, 120), func():
			await panel_submit("terminal", _term_id.text + "|" + reason.v), 38))
	r.add_child(paper_btn("pbtn_close", Rect2(1600, 930, 300, 122), func(): close_ui(), "放下", 32))

func term_msg(t: String) -> void:
	if overlay != null and overlay.kind == "terminal" and is_instance_valid(_term_msg):
		_term_msg.text = t
		text_log.append(t)

func term_done(lines: Array) -> void:
	## 会话结束：屏幕只剩一句话，然后黑掉
	if overlay == null or overlay.kind != "terminal" or not is_instance_valid(_term_screen):
		return
	for c in ov_root.get_child(0).get_children():
		if c != _term_screen:
			c.queue_free()
	for c in _term_screen.get_children():
		c.queue_free()
	var l := make_label("\n".join(lines), Vector2(0, 260), Vector2(1260, 200), 48, Color(0.62, 0.9, 0.72))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _term_screen.add_child(l)
	await wait(1.6)
	if is_instance_valid(l):
		l.queue_free()
	if is_instance_valid(_term_screen):
		_term_screen.color = Color(0.015, 0.02, 0.02)
	await wait(0.6)

## 对照：工牌照片与黑屏里的脸并排（占位）
func show_compare() -> void:
	overlay = {"kind": "compare", "target": ""}
	set_hud(false)
	var r := _ov_panel(Color(0.02, 0.02, 0.02, 0.92))
	var lt := ColorRect.new(); lt.color = Color(0.86, 0.84, 0.78); lt.position = Vector2(260, 160); lt.size = Vector2(620, 600); r.add_child(lt)
	lt.add_child(make_label("明识认知实验室\n林霁\n交互设计组\n工号 MS-2186\n\n（照片：戴眼镜的女人，左眉尾一颗小痣）", Vector2(40, 40), Vector2(540, 520), 34, INK_DARK))
	var rt := ColorRect.new(); rt.color = Color(0.03, 0.04, 0.04); rt.position = Vector2(1040, 160); rt.size = Vector2(620, 600); r.add_child(rt)
	rt.add_child(make_label("终端黑屏\n\n（反光里的脸：戴着眼镜，左眉尾一颗小痣）", Vector2(40, 40), Vector2(540, 520), 34, Color(0.7, 0.72, 0.7)))
	_center(r, make_label("工牌照片　↔　黑屏里的脸", Vector2(0, 60), Vector2(VW, 70), 40, Color(0.9, 0.88, 0.8)))
	r.add_child(paper_btn("pbtn_close", Rect2(1600, 930, 300, 122), func(): close_ui(), "放下", 32))

func quiz_msg(t: String) -> void:
	if overlay != null and overlay.kind == "quiz" and is_instance_valid(_quiz_msg):
		_quiz_msg.text = t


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
		f.store_string(JSON.stringify({"fog": fog_enabled, "assist": assist}))

func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			fog_enabled = bool(d.get("fog", true))
			assist = bool(d.get("assist", false))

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

# ================================================================ 试玩匿名记录（localStorage naowu_s1_log；结束页显示汇总，请试玩者截屏）

func ev(name: String, data = null) -> void:
	var t := snappedf((Time.get_ticks_msec() - _t0) / 1000.0, 0.1)
	rec.ev.append([t, name] if data == null else [t, name, data])
	_save_log()

func cnt(name: String, k := 1) -> int:
	rec.n[name] = int(rec.n.get(name, 0)) + k
	_save_log()
	return rec.n[name]

func _save_log() -> void:
	if OS.has_feature("web") and not fast:
		JavaScriptBridge.eval("try{localStorage.setItem('naowu_s1_log', %s)}catch(e){}" % JSON.stringify(JSON.stringify(rec)))

func log_summary() -> String:
	var n: Dictionary = rec.n
	var secs := int((Time.get_ticks_msec() - _t0) / 1000.0)
	return "试玩记录（请截屏发回）　用时 %d 分 %02d 秒　·　终端输错：编号 %d 次、原因 %d 次　·　回听 M-01：%d 次　·　读设备日志：%s　·　对照照片：%s　·　辅助模式：%s" % [
		secs / 60, secs % 60, int(n.get("term_wrong_id", 0)), int(n.get("term_wrong_reason", 0)), int(n.get("m01_replay", 0)),
		"是" if int(n.get("devlog", 0)) > 0 else "否", "是" if int(n.get("compare", 0)) > 0 else "否", "开" if assist else "关"]

func end_game() -> void:
	S.ended = true
	delete_save()

# ================================================================ 正式界面（art/ui2）辅助

func ui_tex(n: String) -> Texture2D:
	if not _tcache.has(n):
		var p := UI_DIR + n + ".png"
		_tcache[n] = load(p) if ResourceLoader.exists(p) else null
	return _tcache[n]

func tex_rect(n: String, r: Rect2, parent: Node = null) -> TextureRect:
	var t := TextureRect.new(); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture = ui_tex(n); t.position = r.position; t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent:
		parent.add_child(t)
	return t

## 贴图按钮：默认/按下两张图，文字由程序显示在 tx（按钮宽度的比例区间）里

func img_btn(normal: String, pressed: String, rect: Rect2, cb: Callable, text := "", fs := 40, col := INK_LIGHT, tx := Vector2(0.06, 0.94), snd := "metal") -> TextureButton:
	var b := TextureButton.new()
	b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_SCALE
	b.texture_normal = ui_tex(normal); b.texture_pressed = ui_tex(pressed); b.texture_hover = ui_tex(normal)
	b.position = rect.position; b.size = rect.size; b.focus_mode = Control.FOCUS_NONE
	if text != "":
		var l := make_label(text, Vector2(rect.size.x * tx.x, 0), Vector2(rect.size.x * (tx.y - tx.x), rect.size.y), fs, col)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		if col == INK_LIGHT:
			l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
			l.add_theme_constant_override("shadow_offset_y", 2)
		l.name = "Text"; b.add_child(l)
	b.button_down.connect(func(): _press_snd(snd))
	b.pressed.connect(cb)
	return b

func btn_text(b: Control, t: String) -> void:
	var l = b.get_node_or_null("Text")
	if l:
		l.text = t

func _press_snd(kind: String) -> void:
	## 每次按下都有声音：金属按钮=按键声，纸面按钮=纸声
	if kind == "paper":
		sfx("sfx_tape_peel", -18.0)
	else:
		sfx("sfx_key_press", -10.0)

## 推理层（档案纸）按钮：pbtn_replay / pbtn_close / opt…，深色墨字

func paper_btn(kind: String, rect: Rect2, cb: Callable, text: String, fs := 36) -> TextureButton:
	var tx := Vector2(0.08, 0.72)
	var pressed := kind
	match kind:
		"pbtn_replay": tx = Vector2(0.3, 0.95)
		"opt": pressed = "opt_p"; tx = Vector2(0.06, 0.94)
		"opt_submit": tx = Vector2(0.08, 0.92)
	var b := img_btn(kind, pressed, rect, cb, text, fs, INK_DARK, tx, "paper")
	if pressed == kind:
		b.texture_pressed = null
		b.button_down.connect(func(): b.modulate = Color(0.78, 0.74, 0.7))
		b.button_up.connect(func(): b.modulate = Color.WHITE)
	return b

## 金属进度条：底槽 + 填充（填充在裁切框里按比例露出）

func _make_bar(trough: String, fill: String, r: Rect2, inset: Vector4) -> Control:
	var c := Control.new(); c.position = r.position; c.size = r.size; c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect(trough, Rect2(Vector2.ZERO, r.size), c)
	var clip := Control.new(); clip.name = "Clip"; clip.clip_contents = true; clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(inset.x, inset.y); clip.size = Vector2(r.size.x - inset.x - inset.z, r.size.y - inset.y - inset.w)
	c.add_child(clip)
	var f := tex_rect(fill, Rect2(Vector2.ZERO, clip.size), clip); f.name = "Fill"
	c.set_meta("w", clip.size.x)
	return c

func _set_bar(c: Control, v: float) -> void:
	var clip: Control = c.get_node("Clip")
	clip.size.x = float(c.get_meta("w")) * clamp(v, 0.0, 1.0)

## 提示框：四个角标

func _corner_box(r: Rect2, parent: Node) -> Node2D:
	var n := Node2D.new(); n.set_meta("hintbox", true)
	var names := ["hint_tl", "hint_tr", "hint_bl", "hint_br"]
	var pts := [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]
	var offs := [Vector2(0, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(-1, -1)]
	for i in 4:
		var s := Sprite2D.new(); s.texture = ui_tex(names[i]); s.centered = false
		if s.texture:
			s.position = pts[i] + offs[i] * s.texture.get_size()
		n.add_child(s)
	parent.add_child(n)
	return n

func _side_btn(normal: String, pressed: String, text: String, cb: Callable) -> Control:
	var c := Control.new(); c.size = Vector2(170, 150); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := TextureButton.new(); b.texture_normal = ui_tex(normal); b.texture_pressed = ui_tex(pressed); b.texture_hover = ui_tex(normal)
	b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = Vector2(40, 10); b.size = Vector2(90, 90); b.focus_mode = Control.FOCUS_NONE
	b.name = "Icon"; c.add_child(b)
	var hit := Button.new(); hit.flat = true; hit.focus_mode = Control.FOCUS_NONE; hit.size = c.size
	for st in ["normal", "hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	hit.button_down.connect(func(): b.texture_normal = ui_tex(pressed); _press_snd("metal"))
	hit.button_up.connect(func(): b.texture_normal = ui_tex(b.get_meta("normal")))
	hit.pressed.connect(cb)
	b.set_meta("normal", normal)
	c.add_child(hit)
	var l := make_label(text, Vector2(0, 104), Vector2(170, 40), 26, Color(0.78, 0.8, 0.78))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(l)
	side_layer.add_child(c)
	return c

func _place_side(k: String, x: float, y: float) -> void:
	if side_btns.has(k):
		side_btns[k].position = Vector2(x, y)

func _hv(k: String, v: bool) -> void:
	## 常驻按钮显隐：有黑边用侧边图标，没有黑边用画面内金属牌
	var plate: Control = {"back": btn_back, "inv": btn_inv, "menu": btn_menu, "hint": btn_hint, "wall": btn_wall}[k]
	plate.visible = v and not side_mode
	if side_btns.has(k):
		side_btns[k].visible = v and side_mode

func set_wall_btn(v: bool) -> void:
	_hv("wall", v)

func set_wall_new(v: bool) -> void:
	## 记忆墙有新碎片：按钮带红点
	wall_new = v
	btn_wall.texture_normal = ui_tex("btn_wall_new" if v else "btn_wall")
	btn_wall.texture_hover = btn_wall.texture_normal
	if side_btns.has("wall"):
		var ic: TextureButton = side_btns["wall"].get_node("Icon")
		ic.set_meta("normal", "side_wall_new" if v else "side_wall")
		ic.texture_normal = ui_tex(ic.get_meta("normal"))

func _toggle(parent: Control, pos: Vector2, text: String, get_v: Callable, flip: Callable) -> void:
	## 通用拨动开关（菜单用）：文字 + 金属开关
	var l := make_label(text, pos, Vector2(200, 104), 38, INK_LIGHT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; parent.add_child(l)
	var b := TextureButton.new(); b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_SCALE
	b.texture_normal = ui_tex("toggle_on" if get_v.call() else "toggle_off")
	b.position = pos + Vector2(200, 2); b.size = Vector2(206, 100); b.focus_mode = Control.FOCUS_NONE
	b.name = "Toggle_" + text
	b.button_down.connect(func(): _press_snd("metal"))
	b.pressed.connect(func():
		flip.call()
		b.texture_normal = ui_tex("toggle_on" if get_v.call() else "toggle_off"))
	parent.add_child(b)

func _fog_toggle(parent: Control, pos: Vector2) -> void:
	## 雾视开关：金属拨动开关（开=红灯亮）+ 文字
	var l := make_label("雾视", pos + Vector2(0, 0), Vector2(120, 104), 38, INK_LIGHT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; parent.add_child(l)
	var b := TextureButton.new(); b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_SCALE
	b.texture_normal = ui_tex("toggle_on" if fog_enabled else "toggle_off")
	b.position = pos + Vector2(110, 2); b.size = Vector2(206, 100); b.focus_mode = Control.FOCUS_NONE
	b.button_down.connect(func(): _press_snd("metal"))
	b.pressed.connect(func():
		toggle_fog_setting()
		b.texture_normal = ui_tex("toggle_on" if fog_enabled else "toggle_off"))
	parent.add_child(b)

func _hold_ring(pos: Vector2, on: bool, full := false) -> void:
	## 长按反馈：一按下就出现分段圈，进入长按后换成满圈
	if not on:
		if is_instance_valid(_hold_sprite):
			_hold_sprite.queue_free()
		_hold_sprite = null
		return
	if not is_instance_valid(_hold_sprite):
		_hold_sprite = Sprite2D.new(); hint_layer.add_child(_hold_sprite)
		_hold_sprite.position = pos; _hold_sprite.scale = Vector2(0.9, 0.9)
		var tw := create_tween().set_loops()
		tw.tween_property(_hold_sprite, "rotation", TAU, 2.4).from(0.0)
	_hold_sprite.texture = ui_tex("hold_ring_full" if full else "hold_ring")

func item_card(id: String) -> void:
	overlay = {"kind": "item", "target": id}
	set_hud(false)
	var r := _ov_panel(Color(0, 0, 0, 0.7))
	tex_rect("itemcard", Rect2(420, 150, 1080, 640), r)
	var ic := tex_rect("", Rect2(500, 230, 440, 440), r); ic.texture = load_tex("res://art/items/%s.png" % C.item_icon(id))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var n := make_label(C.item_name(id), Vector2(990, 260), Vector2(440, 80), 52, INK_LIGHT); r.add_child(n)
	var act: String = {"glasses": "戴上", "phone": "打开"}.get(id, "细看")
	r.add_child(make_btn(act, Rect2(990, 420, 420, 120), func():
		close_ui()
		await view_item(id), 42))
	r.add_child(make_btn("放回", Rect2(990, 580, 420, 120), func(): close_ui(), 42))

func _lock_anim(g: String) -> void:
	## 锁定：每张卡右上角落下红色角扣（三帧），然后变成锁定卡
	sfx("sfx_relay_unlock", -6.0)
	for m in S.wall:
		if C.frag_info(m).group != g or not _card_rects.has(m):
			continue
		var cr: Rect2 = _card_rects[m]
		var sp := tex_rect("lock0", Rect2(cr.end.x - 90, cr.position.y - 40, 90, 92), ov_root.get_child(0))
		for f in ["lock1", "lock2"]:
			await wait(0.09)
			if not is_instance_valid(sp):
				return
			sp.texture = ui_tex(f); sp.position = Vector2(cr.end.x - 84, cr.position.y - 6); sp.size = Vector2(84, 70)
		await wait(0.12)

func _wrong_anim() -> void:
	## 拼错：红线绷一下（静止/抖动两帧交替）
	sfx("sfx_cable_tense", -6.0)
	if ov_root.get_child_count() == 0:
		return
	var s := tex_rect("string_shake", Rect2(586, 676, 748, 100), ov_root.get_child(0))
	for i in 4:
		await wait(0.12)
		if not is_instance_valid(s):
			return
		s.texture = ui_tex("string_still" if i % 2 == 0 else "string_shake")
	await wait(0.3)
	if is_instance_valid(s):
		s.queue_free()

