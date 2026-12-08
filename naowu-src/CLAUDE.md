# 《脑雾》第一部 · 工程交接（CLAUDE.md）

开新会话先读本文件，再加载 skill `horror-puzzle-game-pipeline`。本文件与 skill 冲突时以本文件为准。

## 约定（Jack 定的）
- 汇报先说结论：能玩了吗、链接、要 Jack 做什么。中文，不讲代码。
- 设计、谜题、演出节奏用 Opus；素材导入、修 bug 可换 Sonnet，**换之前先问 Jack**。
- 只在核心定义不清或方向偏差时找 Jack，其他按文档和 skill 执行。
- 剧情变化只在玩家操作之后发生；不自动弹通知；不做大段必读文字。
- 手机横屏（iPhone）为主，网页版先行；Godot 4.7 + 自写点触框架，不用 Popochiu。
- 美术：Claude 写提示词 → Jack 转交 ChatGPT 出图 → 存 Drive → Claude 验收入库。每轮 ≤6 张，色彩基准图确认前不批量出图。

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
- [x] 音效 12 条入库（2026-12-08）：Jack 下到 ~/Downloads，`tools/make_sfx.py <原始目录> audio` 剪成 ogg；引擎 `G.sfx()` / `G.ambience()`，缺文件自动静音。还缺：sfx_lever（暂用 sfx_breaker）、sfx_card_ok、sfx_rain_noise（宿舍暂用电流嗡声）、sfx_fog_drone；链接见 design/sfx_links.md 第 5/8/14/15 条。
- [ ] （旧记录）音效（Pixabay 在 Jack 的内置浏览器能打开、条目页有 cdn 直链，但容器连不上 cdn；连续搜索会触发 Cloudflare 429，要放慢）：清单 design/audio_download_list.md 已放 Drive，等 Jack 下载到“待导入/音效”、配音（母亲语音、“07号，放松”）
- [ ] Jack iPhone 试玩，按 P1 试玩验收表验收；雾视留/砍
