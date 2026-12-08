#!/usr/bin/env python3
"""把 Pixabay 下载的原始音效剪成游戏用的 ogg（单声道 44.1k）。
用法：python3 make_sfx.py <原始mp3目录> <输出目录 naowu-src/audio>
循环音（loop=True）首尾做交叉淡化，保证无缝。"""
import subprocess, sys, numpy as np
from pathlib import Path
SR = 44100
src, out = Path(sys.argv[1]), Path(sys.argv[2])
# 名字: (源文件关键词, 起, 止, 音量dB, 循环, 淡入, 淡出)
CLIPS = {
 "sfx_ventilator":   ("ventilator-79649", 6.0, 16.5, -6, True, 0, 0),
 "sfx_thump_far":    ("muffled-distant-explosion-7104", 0.0, 3.6, -2, False, 0.0, 1.2),
 "sfx_machine_stop": ("machine-powering-down-84722", 0.0, 8.4, -4, False, 0.05, 1.5),
 "sfx_red_hum":      ("fluorescent-light-hum-31094", 1.0, 17.5, 0, True, 0, 0),
 "sfx_tape_peel":    ("masking-tape-peel-36251", 1.5, 4.5, 0, False, 0.05, 0.3),
 "sfx_door_slide":   ("heavy-metal-exterior-door-71224", 4.6, 7.9, -2, False, 0.4, 0.4),
 "sfx_key_press":    ("button-press-382713", 0.0, 0.57, -3, False, 0, 0.05),
 "sfx_locker_open":  ("locker-open-close-79788", 7.0, 10.6, 0, False, 0.05, 0.4),
 "sfx_breaker":      ("breaker-switch-45684", 0.0, 0.6, -2, False, 0, 0.08),
 "sfx_breaker_trip": ("short-circuit-154595", 0.0, 1.8, -2, False, 0, 0.5),
 "sfx_relay_unlock": ("voltage-stabilizer-power-on-sequence-360423", 0.0, 6.0, -1, False, 0, 0.3),
 "sfx_lever":        ("metal-lever-1-106665", 0.0, 0.69, -1, False, 0, 0.05),
 "sfx_card_ok":      ("keycard-accept-410380", 0.0, 1.2, -4, False, 0, 0.2),
 "sfx_rain_noise":   ("heavy-rain-white-noise-159772", 20.0, 40.0, -3, True, 0, 0),
 "sfx_fog_drone":    ("dark-drone-ambient-66071", 2.0, 22.0, -2, True, 0, 0),
 "sfx_memory_in":    ("cinematic-whoosh-reverse-161307", 2.8, 5.85, -3, False, 0.3, 0.1),
}
def load(p):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(p), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()
def save(x, p):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", str(p)], input=x.astype(np.float32).tobytes(), check=True)
out.mkdir(parents=True, exist_ok=True)
for name, (key, a, b, db, loop, fi, fo) in CLIPS.items():
    files = [f for f in src.iterdir() if key in f.name]
    if not files:
        print("缺", name, key); continue
    x = load(files[0])[int(a * SR):int(b * SR)]
    if loop:
        n = int(1.0 * SR)                      # 1 秒交叉淡化：尾巴淡出叠到开头淡入
        head, body, tail = x[:n], x[n:-n], x[-n:]
        t = np.linspace(0, 1, n)
        x = np.concatenate([head * np.sqrt(t) + tail * np.sqrt(1 - t), body])
    else:
        if fi: x[:int(fi * SR)] *= np.linspace(0, 1, int(fi * SR))
        if fo: x[-int(fo * SR):] *= np.linspace(1, 0, int(fo * SR))
    peak = np.max(np.abs(x)) or 1
    x = x / peak * 10 ** (db / 20) * 0.95
    save(x, out / (name + ".ogg"))
    print("ok", name, "%.1fs" % (len(x) / SR), "循环" if loop else "")
