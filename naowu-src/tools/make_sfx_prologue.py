#!/usr/bin/env python3
"""序章样板 14 条新音效：从原始下载文件剪成游戏用 ogg（单声道 44.1k）。
用法：python3 make_sfx_prologue.py <原始文件目录> <输出目录 naowu-src/audio>
来源和授权见 Drive“游戏项目/公共素材库/授权台账”。"""
import subprocess, sys, numpy as np
from pathlib import Path
SR = 44100
src, out = Path(sys.argv[1]), Path(sys.argv[2])
# 名字: (源文件关键词, 起, 止, 峰值dB, 循环, 淡入, 淡出)
CLIPS = {
 "sfx_breath":       ("frightened-breathing", 1.0, 16.5, -3, True, 0, 0),
 "sfx_tinnitus":     ("tinnitus", 2.0, 10.0, -14, True, 0, 0),
 "sfx_cool_tick":    ("clicking-engine-cooldown", 0.0, 60.0, -3, False, 0, 0.5),
 "sfx_tongue_stuck": ("latch-metallic", 0.0, 1.4, -2, False, 0, 0.4),
 "sfx_strap_drag":   ("slow-friction-on-fabric", 0.5, 9.8, -2, True, 0, 0),
 "sfx_buckle_clink": ("belt-buckle", 0.0, 0.78, -2, False, 0, 0.1),
 "sfx_lever_creak":  ("creaking-metal-28486", 15.0, 37.0, -2, True, 0, 0),
 "sfx_lever_end":    ("metal-clanks-63680", "onset", 1.2, -1, False, 0, 0.5),
 "sfx_cuff_open":    ("metallic-latch-release", 0.0, 0.47, -1, False, 0, 0.05),
 "sfx_cable_tense":  ("reading-lamp-opposable-neck", 5.0, 7.5, -3, False, 0.05, 0.6),
 "sfx_barefoot":     ("footsteps-barefoot", "steps", 0, -3, False, 0, 0),
 "sfx_term_hum":     ("50hz-electrical-mains-hum", 0.3, 5.2, -6, True, 0, 0),
 "sfx_drip":         ("water-dripping-large-echo", 20.0, 38.0, 0, False, 0.2, 0.5),
 "sfx_door_iron":    ("metal_push-door-open3", 0.3, 3.0, -2, False, 0.05, 0.4),
}
def load(p):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(p), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()
def save(x, p):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", str(p)], input=x.astype(np.float32).tobytes(), check=True)
def onsets(x, thr_db, gap):
    w = int(0.01 * SR); e = np.array([np.sqrt(np.mean(x[i:i + w] ** 2)) for i in range(0, len(x) - w, w)])
    db = 20 * np.log10(e + 1e-9); res = []; last = -1e9
    for i, v in enumerate(db):
        if v > thr_db and i * 0.01 - last > gap:
            res.append(i * 0.01); last = i * 0.01
    return res
def fade(x, fi, fo):
    if fi: x[:int(fi * SR)] *= np.linspace(0, 1, int(fi * SR))
    if fo: x[-int(fo * SR):] *= np.linspace(1, 0, int(fo * SR))
    return x
out.mkdir(parents=True, exist_ok=True)
for name, (key, a, b, db, loop, fi, fo) in CLIPS.items():
    files = [f for f in src.iterdir() if key in f.name]
    if not files:
        print("缺", name, key); continue
    x = load(files[0])
    if a == "onset":                        # 第一下撞击，前留 20ms
        t = onsets(x, 20 * np.log10(np.abs(x).max()) - 18, 0.3)[0]
        x = fade(x[int((t - 0.02) * SR):int((t + b) * SR)].copy(), 0.005, fo)
    elif a == "steps":                      # 两步：第 1 步在 0s，第 2 步在 0.6s（代码里分两次播）
        ts = onsets(x, 20 * np.log10(np.abs(x).max()) - 16, 0.4)
        seg = lambda t: fade(x[int((t - 0.03) * SR):int((t + 0.55) * SR)].copy(), 0.01, 0.2)
        s1, s2 = seg(ts[0]), seg(ts[1])
        y = np.zeros(int(1.2 * SR), np.float32); y[:len(s1)] += s1; y[int(0.6 * SR):int(0.6 * SR) + len(s2)] += s2
        x = y
    else:
        x = x[int(a * SR):int(b * SR)].copy()
        if loop:
            n = int(1.0 * SR)
            head, body, tail = x[:n], x[n:-n], x[-n:]
            t = np.linspace(0, 1, n)
            x = np.concatenate([head * np.sqrt(t) + tail * np.sqrt(1 - t), body])
        else:
            x = fade(x, fi, fo)
    peak = np.max(np.abs(x)) or 1
    x = x / peak * 10 ** (db / 20) * 0.95
    save(x, out / (name + ".ogg"))
    print("ok", name, "%.1fs" % (len(x) / SR), "循环" if loop else "")
