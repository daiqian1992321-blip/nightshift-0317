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
```
测试：`tests/walkthrough.gd`（雾视开、雾视关两条通关路径，错误操作、存档读档）。

## 工程结构
- `scripts/main.gd`：引擎层（G）：房间、热区、背包、字幕、面板、记忆墙界面、雾视、闪回计时、存档、设置。
- `scripts/content.gd`：内容层（C）：序章 + 第一章所有房间、谜题、台词、碎片、复原题。
- `scripts/placeholder.gd` / `art/`：占位图（正式图到位后替换同名文件）。

## 进度
- 2026-12-07 P1 开工：读文档、check.py 通过；把 TIME_BANDS 的 T3/T4 文字改清楚（被带走那一刻算 T4），重跑 0 错误。
- P1 范围：序章 + 第一章；场景：实验舱、观察室、受试者宿舍（含走廊物品柜）、配电间。
- 进行中：资产清单、色彩基准图提示词、占位原型。下一步见文末“待办”。

## 待办
- [ ] 色彩基准图（实验舱）等 Jack 确认
- [ ] 正式美术批量（每轮 ≤6 张）
- [ ] 音效（需 Jack 从素材站下载放 Drive）、配音（母亲语音、“07号，放松”）
- [ ] Jack iPhone 试玩，按 P1 试玩验收表验收；雾视留/砍
