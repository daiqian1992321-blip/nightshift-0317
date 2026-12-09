import sys; sys.path.insert(0,'.')
from p0_data import *
errs=[];warn=[]
F={f[0]:f for f in FACTS}; C={c[0]:c for c in CLUES}; M={m[0]:m for m in FRAGS}
A={a[0]:a for a in ACTIONS}
for c in CLUES:
    for f in c[4]:
        if f not in F: errs.append(f"{c[0]} 指向不存在的 {f}")
        elif F[f][2]=="保留" and c[5]: errs.append(f"关键线索 {c[0]} 揭示了保留层 {f}")
        elif F[f][2]=="保留": warn.append(f"{c[0]} 触及保留层 {f}")
for m in FRAGS:
    for f in m[9]:
        if f not in F: errs.append(f"{m[0]} 指向不存在的 {f}")
        elif F[f][2]=="保留": errs.append(f"碎片 {m[0]} 揭示保留层 {f}")
# 揭示层事实至少一处出现
used={f for c in CLUES for f in c[4]}|{f for m in FRAGS for f in m[9]}
for f in FACTS:
    if f[2]=="揭示" and f[0] not in used: errs.append(f"揭示层 {f[0]} 没有任何线索或碎片承载")
# 碎片数量
from collections import Counter
own=Counter(m[5] for m in FRAGS)
if (len(FRAGS),own['L'],own['J'],own['U'])!=(25,13,8,4): errs.append(f"碎片数量不对 {len(FRAGS)} {dict(own)}")
route=Counter(m[7] for m in FRAGS if m[5]=="J")
if route["目录有"]!=route["目录无"]: errs.append(f"纪远山碎片进入途径不平衡 {dict(route)}")
for m in FRAGS:
    if m[5]=="J" and m[7] not in("目录有","目录无"): errs.append(f"{m[0]} 缺进入途径")
g=Counter(m[8] for m in FRAGS)
for k,v in g.items():
    if k!="终章单独" and not 3<=v<=5: errs.append(f"组 {k} 有 {v} 个碎片")
# 结论双证
for k in CONCLUSIONS:
    src=k[4]
    if len(set(src))<2: errs.append(f"{k[0]} 来源不足两个")
    for s_ in src:
        if s_ not in C and s_ not in M: errs.append(f"{k[0]} 来源 {s_} 不存在")
        if s_ not in A[k[1]][3]: errs.append(f"{k[0]} 的来源 {s_} 不是 {k[1]} 的前置条件")
# 每个线索/碎片都有产出动作
produced={x for a in ACTIONS for x in a[4]}
for x in list(C)+list(M):
    if x not in produced: errs.append(f"{x} 没有任何动作能拿到")
# 归属证据：L/J碎片必须有决定性证据，且该证据是锁定其组的动作的前置条件
lockact={a[4][0][2:]:a for a in ACTIONS if a[4] and a[4][0].startswith("G:")}
for m in FRAGS:
    if m[5] in "LJ":
        if m[0] not in FRAG_EVID: errs.append(f"{m[0]} 缺决定性证据"); continue
        for e in FRAG_EVID[m[0]][1]:
            if e not in C: errs.append(f"{m[0]} 的证据 {e} 不存在")
            la=lockact.get(m[8])
            if la and e not in la[3]: errs.append(f"{m[0]} 的决定性证据 {e} 不是锁定{m[8]}（{la[0]}）的前置条件")
    elif m[0] in FRAG_EVID: errs.append(f"{m[0]} 归属无法确定，却写了决定性证据")
# 可达性
have=set(); done=[]; changed=True
while changed:
    changed=False
    for a in ACTIONS:
        if a[0] in done: continue
        if all(r in have for r in a[3]):
            have|=set(a[4]); done.append(a[0]); changed=True
for a in ACTIONS:
    if a[0] not in done: errs.append(f"动作 {a[0]}（{a[2]}）不可达，缺 {[r for r in a[3] if r not in have]}")
    for r in a[3]:
        if r not in produced: errs.append(f"{a[0]} 需要的 {r} 没有来源")
# 章节顺序：需求不能来自更晚章节
first={}
for a in ACTIONS:
    for x in a[4]: first.setdefault(x,a[1])
for a in ACTIONS:
    for r in a[3]:
        if first.get(r,0)>a[1]: errs.append(f"{a[0]} 需要更晚章节的 {r}")
OPTIONAL={"A18","A3D","A06"}  # A06 读终端设备日志，2026-12-09 加入
for a in ACTIONS:
    if a[0] in OPTIONAL:
        for x in a[4]:
            if any(x in b[3] for b in ACTIONS): errs.append(f"可选动作 {a[0]} 的产出 {x} 被主线需要")
            if x in C and C[x][5]: errs.append(f"可选动作 {a[0]} 产出关键线索 {x}")
for m in FRAGS:
    if m[0] not in FRAG_TIME: errs.append(f"{m[0]} 没有时间")
    if m[5]=="U" and FRAG_TIME[m[0]][0]!="?" : warn.append(f"{m[0]} 无法确定归属却有确定时间")
# 只有可选动作能产出的东西
only_opt=[x for x in produced if all(a[0] in OPTIONAL for a in ACTIONS if x in a[4])]
for x in only_opt:
    if any(x in a[3] for a in ACTIONS): errs.append(f"{x} 只能从可选动作得到，却被需要")
# 真正删掉可选动作再算一遍
def reach(acts):
    h=set(); d=[]; ch=True
    while ch:
        ch=False
        for a in acts:
            if a[0] in d: continue
            if all(r in h for r in a[3]): h|=set(a[4]); d.append(a[0]); ch=True
    return h,d
h2,d2=reach([a for a in ACTIONS if a[0] not in OPTIONAL])
if "S:通关" not in h2: errs.append("删掉可选动作后无法通关")
print(f"删掉可选动作{sorted(OPTIONAL)}后：{len(d2)}/{len(ACTIONS)-len(OPTIONAL)}个动作可达，{'仍可通关' if 'S:通关' in h2 else '无法通关'}")
print("动作",len(ACTIONS),"可达",len(done)," 事实",len(FACTS)," 线索",len(CLUES)," 碎片",len(FRAGS))
print("错误",len(errs)); [print(" -",e) for e in errs]
print("提醒",len(warn)); [print(" -",w) for w in warn]
print("S:通关" in have and "通关路径存在")
