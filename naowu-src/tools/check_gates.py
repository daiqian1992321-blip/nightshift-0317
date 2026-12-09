#!/usr/bin/env python3
"""核对：测试脚本 tests/walkthrough.gd 里的 GATES 与 design/p0_data.py 的 ACTIONS（序章+第一章）逐条一致。
输出对照表 design/s1_gate_table.md；不一致时退出码 1。
用法：python3 tools/check_gates.py   （在 naowu-src 下运行）"""
import os, re, sys, importlib.util

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location("p0_data", os.path.join(ROOT, "design", "p0_data.py"))
p0 = importlib.util.module_from_spec(spec); spec.loader.exec_module(p0)   # 已含锁组动作的决定性证据展开

src = open(os.path.join(ROOT, "tests", "walkthrough.gd"), encoding="utf-8").read()
block = re.search(r"const GATES := \{(.*?)\n\}", src, re.S).group(1)
gates = {a: re.findall(r'"([^"]+)"', body) for a, body in re.findall(r'"(A\w+)":\s*\[(.*?)\]', block)}

# 程序里这个门槛是怎么卡住的（content.gd）
HOW = {
    "A00": "新游戏冷开场结束，M-01 直接进记忆墙",
    "A01": "拉杆要先点过左腕且已有 M-01；拉杆只松左腕（left_free），右腕钩扣 left_free 后才能解，解开才出舱",
    "A02": "第一次进铭牌特写触发 M-0A",
    "A17": "拖动撕标签要求已有 M-0A，且向右拖",
    "A03": "终端只在实验舱室（出舱后）可点；唤醒→核对 07 + 供电中断 → obs_open",
    "A10": "左门 obs_open 前锁着，观察室进不去",
    "A11": "同上",
    "A04": "右门只认手上拿着的实验员门卡（use_item），刷过后 cor_open",
    "A12": "走廊只能从右门进，cor_open 前到不了",
    "A19": "同上",
    "A13": "进宿舍时（点宿舍门）拿到 C-013，床在宿舍里",
    "A14": "物品柜密码 3917，在倒影特写里看到（saw_code）",
    "A15": "手机在背包里才能看",
    "A16": "钥匙串在背包里才能看",
    "A05": "终端黑屏里“拿工牌照片对照”按钮要已戴眼镜 + 背包有工牌（C-015 同时拿到）",
    "A06": "“看底下的小字”按钮只在会话结束（C-001 后）出现；没戴眼镜看不清，不给 C-003",
    "A18": "监视器在观察室里（obs_open），雾视开才能长按",
    "A1A": "配电间门在走廊里，要刷实验员门卡",
    "A1B": "设施手册在配电间里，戴眼镜才给 C-012",
    "A1C": "没有 C-012 不让开配电面板",
    "A1D": "组一 5 张全找到、全放对、7 条决定性证据齐了才锁定",
    "A1E": "大门前：有电 + G1 锁定 + QUIZ_NEED 全有才出复原题",
    "A1F": "复原全对即开门（大门有电是出复原题的前提）",
}

rows, bad = [], 0
for a in p0.ACTIONS:
    aid, ch, desc, need = a[0], a[1], a[2], list(a[3])
    if ch > 1:
        continue
    t = gates.get(aid)
    same = t is not None and sorted(t) == sorted(need)
    if not same:
        bad += 1
    rows.append(f"| {aid} | {desc} | {'、'.join(need) or '—'} | {('、'.join(t) or '—') if t is not None else '（缺）'} | {'✓' if same else '✗'} | {HOW.get(aid, '')} |")
extra = [a for a in gates if a not in {x[0] for x in p0.ACTIONS if x[1] <= 1}]
for a in extra:
    bad += 1
    rows.append(f"| {a} | （p0_data 里没有） | — | {'、'.join(gates[a])} | ✗ | |")

out = ["# S1 门槛对照表：p0_data.py ACTIONS ↔ 测试 GATES ↔ 程序",
       "",
       "由 `python3 tools/check_gates.py` 生成。数据：design/p0_data.py（naowu_P0_data_20261209.zip）。锁组动作 A1D 的需要已按 FRAG_EVID 展开决定性证据。",
       "测试里每个动作执行前都断言这些条件已满足（walkthrough.gd 的 gate()），并另有“缺条件时做不成”的反向用例。",
       "",
       "| 动作 | 描述 | p0_data 需要 | 测试 GATES | 一致 | 程序里怎么卡 |",
       "|---|---|---|---|---|---|"] + rows + ["", f"不一致：{bad} 条"]
open(os.path.join(ROOT, "design", "s1_gate_table.md"), "w", encoding="utf-8").write("\n".join(out) + "\n")
print("\n".join(out))
sys.exit(1 if bad else 0)
