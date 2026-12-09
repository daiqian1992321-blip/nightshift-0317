# 《脑雾》第一部 · 工程交接（CLAUDE.md）

开新会话先读本文件，再加载 skill `horror-puzzle-game-pipeline`。本文件与 skill 冲突时以本文件为准。

## 约定（Jack 定的）
- 汇报先说结论：能玩了吗、链接、要 Jack 做什么。中文，不讲代码。
- 设计、谜题、演出节奏用 Opus；素材导入、修 bug 可换 Sonnet，**换之前先问 Jack**。
- 只在核心定义不清或方向偏差时找 Jack，其他按文档和 skill 执行。
- 剧情变化只在玩家操作之后发生；不自动弹通知；不做大段必读文字。
- 手机横屏（iPhone）为主，网页版先行；Godot 4.7 + 自写点触框架，不用 Popochiu。
- 美术：Claude 写提示词 → Jack 转交 ChatGPT 出图 → 存 Drive → Claude 验收入库。每轮 ≤6 张，色彩基准图确认前不批量出图。

## 系列设计规范（不可变更；Jack 2026-12-09 确认并「授权执行」写入）
- 《脑雾》系列不可变更的设计规范：角色可以不可靠，推理规则不能不可靠。有效证据只来自可复查的物件、纸质记录和记忆回放；独白和手记里“不像她”的内容只做叙事呼应，不提供谜题答案。

## 位置
- 设定文档（Claude Docs）：https://claude.ai/artifact/72KMNQwj74cKMvCewTeFTe
  主稿 v0.3（P0 冻结）、总设定表、线索与碎片、关卡依赖、第一章剧本。
- 设定数据与检查：`design/p0_data.py`、`design/check.py`（Drive 正本：游戏项目/2D恐怖推理游戏/脑雾/naowu_P0_data.zip）。
  **改设定先改 p0_data.py，再跑 `cd design && python3 check.py`**：必须 0 错误、删掉雾视动作仍可通关。
- Drive：游戏项目/2D恐怖推理游戏/脑雾（文件夹 ID 1S6oHTJR86HElJ5ZWAaa76tqGUbp9bSE5）。资产清单、交互需求、美术提示词都在这里。
  注意：同一父目录下还有一个更早的同名“脑雾”文件夹（含“剧情大纲”子目录），不是本工程用的那个。
- 源码：本文件夹（`naowu-src/`），网页包：仓库根目录 `naowu/`，网址 https://daiqian1992321-blip.github.io/nightshift-0317/naowu/

## 构建
```
bash <skill>/scripts/setup_godot.sh                 # Godot 4.7.2 + 网页模板
bash <skill>/scripts/build_web.sh naowu-src naowu   # 字体子集 → 导入 → 通关测试 → 导出
python3 naowu-src/tools/web_post.py .               # 必跑：沿用《三病区》加载器（引擎压缩 37→9MB、中文加载提示）
```
截图自检（有显示环境）：`xvfb-run -a $GODOT --path naowu-src --resolution 1688x780 -s tests/shots.gd -- --test`，图在 `~/.local/share/godot/app_userdata/脑雾/shots/`。
占位图：`python3 naowu-src/tools/make_placeholders.py naowu-src`（只生成还没有正式图的；正式图用 .jpg 同名放入即优先生效）。
测试：`tests/walkthrough.gd`（雾视开、雾视关两条通关路径，错误操作、存档读档）。

## 声音改进（2026-12-08 进行中）
- Jack 下达：只改声音，不改玩法、画面、文字。发布到 `naowu-sound/`（https://daiqian1992321-blip.github.io/nightshift-0317/naowu-sound/ ），`naowu/` 原版不动，Jack 两个都玩后决定是否替换。
- 盘点与每条声音的来源/理由：`design/sound_inventory.md`。新环境底噪、门声、碎片音由 `tools/make_sfx_sound.py audio <Freesound 原始文件目录>` 从已入库素材二次加工。
- 代码：`C.room_ambience`（每房间一条）、`C.door_sfx(from,to)`、`C.fragment_sfx(id)`；`G` 新增 Amb/Music 两条总线、`bgm()`、`music(on)`、`memory_mix(on)`、`bus_fade()`。冒烟测试 `tests/sound_smoke.gd`（非快速模式调一遍所有声音）。
- 构建：`build_web.sh naowu-src naowu-sound tests/walkthrough.gd` 然后 `web_post.py . naowu-sound`。
- 背景音乐：Jack 选定 Freesound 467026（CC0），`audio/bgm_main.ogg` 已接入。台账已重传（NW-B01、NW-D01–D11）。等 Jack 两版都玩后决定是否替换 naowu/。
- 启动场景和 exclude_filter 已恢复为原版（exclude 额外排除了存档的样板文件）。

## 界面分工（Jack 2026-12-08 定，长期有效）
- **GPT 负责**：界面视觉风格、配色、界面视觉稿、界面素材出图。
- **Claude 负责**：界面元素清单、尺寸与状态规格、接入游戏、交互反馈手感。程序效果只用来实现 GPT 定好的视觉，不再用程序自己定界面风格。
- 交给 GPT 的输入：Drive“脑雾/UI设计输入”（文件夹 ID 1ow6rOf4SyhQ4FQ9kqohSCEdD4W3B_WqA）：6 张原版 P1 手机横屏截图（1688×780，游戏画面 1386×780 居中、左右黑边是真机实际效果）+ Google 表格“界面元素清单”（42 项：用途、位置、状态、建议尺寸、占位/正式）。仓库副本 `design/ui_elements.md`；截图脚本 `tests/ui_input_shots.gd`（`xvfb-run -a $GODOT --path naowu-src --resolution 1688x780 -s tests/ui_input_shots.gd -- --test`，图在 user://ui_shots/）。上传 PNG 到 Drive 要设 disableConversionToGoogleType，否则会被转成文档。
- 早先的盘点 `design/ui_inventory.md` 仍可参考。
- `naowu-ui/`（程序做的 A 档案纸 / B 冷金属两套基准页）**已停止**，仅存档，不再修改，也不作为风格依据。源 `tools/ui_bench/`。
- 下一步：等 GPT 出界面视觉稿 → Jack 定稿 → Claude 按清单验收尺寸/状态、接入、调手感，写成“资产基准”记进本文件。

## S1 身份线、门槛、证据依赖（2026-12-09，等 Jack iPhone 通关）
- 任务卡：Drive 脑雾/“脑雾_任务卡S1_身份线门槛证据依赖 v2（2026-12-09）”。数据唯一来源 naowu_P0_data_20261209.zip（已覆盖 design/p0_data.py、check.py）；文本唯一来源 Drive“脑雾_第一章文本表 v2 只读副本”（正本在 Claude Sheets），代码里按 T-xxx 编号注释。
- 发布在 `naowu-s1/` → https://daiqian1992321-blip.github.io/nightshift-0317/naowu-s1/ 。`naowu/`、`naowu-v2/` 没动。`naowu-src` 现在是 S1 源码；v2 源码在提交 5a74800。
- 构建：`build_web.sh naowu-src naowu-s1 tests/walkthrough.gd` 然后 `web_post.py . naowu-s1`。
- 新增：冷开场占位（INTRO，配音 vo_relax 还没有，缺文件静音只显示字幕）；舱内右腕钩扣 rwrist（左腕 left_free 后才能解，不配台词）；铭牌 M-0A / 撕标签 M-12；终端 `G.open_terminal`（黑屏 / 会话界面，答案 07 + 供电中断）、`G.show_compare`（C-004 对照，占位文字）；左门 obs_open、右门刷卡 cor_open；复原 5 题（K1e 在前）；常驻“提示”按钮去掉，菜单“辅助模式”（settings.assist）；`G.text_log` 记录所有显示过的文字（测试查“转录”）。
- 门槛对照：测试 `GATES` ↔ p0_data ACTIONS，`python3 tools/check_gates.py` 核对并生成 `design/s1_gate_table.md`（23 条全一致）。
- 试玩记录：localStorage `naowu_s1_log`，结束页显示汇总（终端输错编号/原因次数、回听 M-01、读设备日志、对照照片、辅助模式）。
- 交付截图脚本 `tests/s1_shots.gd`（图在 user://s1_shots/）。
- 留给后续：完整冷开场（S3）、记忆墙状态流转与手记（S2）、完整文本（S4，观察室/宿舍等大部分台词还是旧文本）、正式美术与音效（S5：M-0A/M-12 静帧、工牌照片与反光的脸要能看出左眉尾小痣）。

## 界面 v2 接入（2026-12-08，等 Jack 确认）
- 发布在 `naowu-v2/`（基于声音版；`naowu/` 原版没动）。源素材：Drive 脑雾/待导入/界面 ui1_*/ui2_*/ui3_*（21 张），`python3 tools/cut_ui2.py <原图目录> .` 切成 `art/ui2/`（121 个）。
- 画面比例改成 expand：iPhone 有黑边（≥110 像素）时常驻按钮放黑边（side_*），否则用叠加金属牌（btn_*）。
- 字幕条半透明 + 背景模糊（scripts/sub_blur.gdshader）。文字全部由程序画：思源黑体 SC（sans.otf）、思源宋体 SC（serif.otf，文档标题/碎片名）；已登记授权台账 NW-F01/F02/U01。
- 截图脚本 tests/v2_shots.gd（15 个画面）。等 Jack 确认后在这里写“资产基准”。

## ⚠️ 序章样板已取消（2026-12-08）
- 2026-12-08 Jack 实机试玩结论：序章样板整体不如重设计前的 P1，样板取消。《脑雾》P1 体验重设计方案 v0.2 已标注暂停，不再作为施工依据。
- 后续以 `naowu/`（原版 P1，线上 https://daiqian1992321-blip.github.io/nightshift-0317/naowu/ ）为基础逐项改进；第一项（先改声音）等 Jack 确认后另行下达，在那之前不做任何改进。
- `naowu-prologue/` 和下面列的样板代码、素材只作存档，不删、不再改。
- 恢复原版 P1 构建前必须先改回两处（样板期间改的，原版 naowu/ 发布包本身没动过）：
  - `project.godot` 的 `run/main_scene` 现在是 `res://prologue.tscn`，原版是 `res://main.tscn`；
  - `export_presets.cfg` 的 `exclude_filter` 为了样板包体排除了 P1 用到的大量美术（art/items、sp、ui、fr_m02/04–06、cu_*、bg 走廊/宿舍/结束/观察室/配电间等），要恢复成样板前的值 `exclude_filter="tests/*,design/*,tools/*"`。
  - 原版测试仍是 P1 自己的通关测试，不是 tests/prologue_test.gd。

## 序章样板（2026-12-08，已取消，仅存档）
- 设计依据（唯一准则）：Claude Doc《脑雾》P1 体验重设计方案 v0.2 · 序章样板专项 https://claude.ai/artifact/T5xSeQFQmuqxxzeaqHsqej 。不改设计；遇到设计问题找 Jack。
- 入口场景已切到 `prologue.tscn`（`scripts/prologue.gd`，独立于旧的 main.gd/content.gd，旧 P1 流程保留不删）。
- 图层：`tools/make_prologue_layers.py .` 从 bg_pod_inside / bg_lab 切近景层（羽化遮罩）和远景层（OpenCV 修补），生成 art/pro/ 下的占位特写。正式 N1–N4 放成 art/pro/n1.jpg … 即优先生效（art() 函数）。
- 释放杆、约束带、扣头由程序画（近景层里已擦掉原图的杆和松开的那段带子）。铭牌两张图左右镜像，翘角在左上，从左上撕先露出“纪”。
- 测试：`$GODOT --headless --path . -s tests/prologue_test.gd -- --test`（29 项，含够不着、没挂准、拉一半松手、拖卡舌、撕一半松手）；截图：`xvfb-run -a $GODOT --path . --resolution 1688x780 -s tests/prologue_shots.gd -- --test`，图在 user://pshots。
- 网址参数：`?hints=1` 打开分级独白（盲测默认关）；`?fx=low` / `?fx=high` 画面效果（安卓默认低）。
- 试玩记录：匿名事件存 localStorage `naowu_proto_log`，结束页显示汇总，请试玩者截屏发回。
- 发布：网页包在仓库根 `naowu-prologue/` → https://daiqian1992321-blip.github.io/nightshift-0317/naowu-prologue/ （旧 P1 的 `naowu/` 保留不动）。导出：`build_web.sh naowu-src naowu-prologue tests/prologue_test.gd` 然后 `web_post.py . naowu-prologue`（字体子集要 pip 装 fonttools）。
- 2026-12-08 正式素材全部接入：N1、N2、N4（N3 Jack 取消）；N4 由 make_prologue_layers.py 抠成 n4_strap.png（平铺带身）+ n4_buckle.png（扣头，钩口挂到挂环 hook_off）；14 条音效由 `tools/make_sfx_prologue.py ~/Downloads原始目录 audio` 剪出；“放松。”配音还没有（缺文件自动静音）。已交 Jack iPhone 盲测。
- 2026-12-08 盲测反馈修改：喘息只在紧张时浮出；去掉镜头漂移/点空偏头；每次按下有落点圈；舱内点远处“挣一下”；舱罩单独一层（pod_canopy.png）开锁后升起，升起后点哪都出舱；撕下的纸背用纸纹+阴影，整张撕下纸片掉落；实验舱室远处铭牌显示林霁/纪衡；终端、铭牌特写点击有回应；舱体特写去掉程序画的杆和带子。打包前容器要装 fonts-noto-cjk 和 fonttools，否则新字变方框。
- 素材进度：N1–N4 提示词 → Drive“美术提示词_序章样板（N1–N4）”，附图在“附图_序章样板”；14 条音效清单 → Drive“音效下载清单_序章样板（14条）”，Jack 下到“待导入/音效/序章样板”（本机同步路径在 device 文件夹“游戏项目”下可读）；授权台账 → Drive“游戏项目/公共素材库/授权台账”。

## 工程结构
- `scripts/main.gd`：引擎层（G）：房间、热区、背包、字幕、面板、记忆墙界面、雾视、闪回计时、存档、设置。
- `scripts/content.gd`：内容层（C）：序章 + 第一章所有房间、谜题、台词、碎片、复原题。
- `scripts/placeholder.gd` / `art/`：占位图（正式图到位后替换同名文件）。

## 进度
- 2026-12-07 P1 开工：读文档、check.py 通过；把 TIME_BANDS 的 T3/T4 文字改清楚（被带走那一刻算 T4），重跑 0 错误。
- P1 范围：序章 + 第一章；场景：实验舱、观察室、受试者宿舍（含走廊物品柜）、配电间。
- 2026-12-07 色彩基准（bg_lab）Jack 确认；第一批 6 张验收入库（舱内、观察室、走廊、宿舍、配电间、铭牌特写）。
- 2026-12-07 可玩原型完成并发布：序章 + 第一章全流程，自动通关测试 106 项（雾视开/关两条路径）。
- 设计取舍（P1 新增，已在交互需求里写明）：物品柜密码 3917，闪回里看到的是柜门倒影（左右镜像），照直读会得到错码 1739；两次错码后林霁自己想到“看到的是倒影”。配电面板 2 号红柄=电池总闸，5 号=发电机-B3，4 号=发电机-B2（干扰项）。日期：D0=1月15日，D-4=1月11日。
- 记忆墙：组一锁定还要求玩家已拿到决定性证据（缺证据时提示“我还说不清凭什么”）；组二本章只有 2 张，显示“还缺碎片”。

- 2026-12-07 Jack 反馈“很多交互点不了、卡住、跳过”。查到并修了：
  - 手机一次触摸被算成两次点击（引擎模拟鼠标 + 浏览器兼容鼠标），`main.gd::_input` 统一去重；测试里 `real_tap` 走真实触摸路径。
  - 闪回计时到 0 后 `end_flashback` 被自己的守卫挡掉，闪回永不结束（测试 `flash_realtime` 覆盖）。
  - 没戴眼镜的模糊太重（BLUR 2.2→1.2）；提示框移到模糊层上面；点按有落点圈反馈。
  - 记忆墙同格多卡叠放。
- 排查工具：网址加 `?dbg` 时控制台打印每次点击/换房间/字幕（`G._d`）；/home/user/tools/play.py 是 Playwright 触摸回放脚本（会话临时，不在仓库）。

- 发布缓存：web_post.py 给 index.pck 加内容指纹（mainPack=index.pck?v=md5），index.html 仍有 GitHub Pages 约 10 分钟缓存。

## 待办
- [x] 色彩基准图（实验舱）
- [x] 第一批 6 张
- [x] 第二批 6 张入库（倒影图由正面按键图左右镜像+压暗做成；M-05 图镜像后划火柴的是左手，戒指在另一只手上，台词已同步）
- [x] 第三到五批入库（2026-12-08）：道具图标、bg_obs_sil、sp_obs_river、cu_nameplate_peeled、bg_dorm_d2_turn、cu_locker_open、cu_keypad、bg_corridor_power、ui_title、fr_m02、ui_wall_bg、cu_panel（“断”由引擎把该格上下翻转画出，b5 第 5 张机位不同没用）、bg_end
- [x] 音效 12 条入库（2026-12-08）：Jack 下到 ~/Downloads，`tools/make_sfx.py <原始目录> audio` 剪成 ogg；引擎 `G.sfx()` / `G.ambience()`，缺文件自动静音。16 条全部到位（拉杆、刷卡、宿舍雨声循环、雾视低频循环随长按开关）。未做：可选的戴眼镜/翻纸/护卫脚步/背景音乐、两句配音。
- [ ] （旧记录）音效（Pixabay 在 Jack 的内置浏览器能打开、条目页有 cdn 直链，但容器连不上 cdn；连续搜索会触发 Cloudflare 429，要放慢）：清单 design/audio_download_list.md 已放 Drive，等 Jack 下载到“待导入/音效”、配音（母亲语音、“07号，放松”）
- [ ] Jack iPhone 试玩，按 P1 试玩验收表验收；雾视留/砍
