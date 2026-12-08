#!/usr/bin/env python3
"""声音改进（2026-12-08）：从已入库的素材二次加工出每个房间的环境底噪、分房门声、碎片进入音、复位按钮声。
不引入新素材，来源都在授权台账里（NW-P / NW-S 编号见 design/sound_inventory.md）。
用法：python3 make_sfx_sound.py <naowu-src/audio> <原始下载目录(Freesound 原文件)>
处理：ffmpeg 滤波（低通/高通/变调）+ numpy 混音；循环音首尾 1 秒交叉淡化。"""
import subprocess, sys, numpy as np
from pathlib import Path
SR = 44100
aud, raw = Path(sys.argv[1]), Path(sys.argv[2])

def load(p, af=None):
    cmd = ["ffmpeg", "-v", "error", "-i", str(p)]
    if af: cmd += ["-af", af]
    cmd += ["-ac", "1", "-ar", str(SR), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, dtype=np.float32).copy()

def A(name, af=None): return load(aud / f"{name}.ogg", af)
def R(key, af=None): return load(next(f for f in raw.iterdir() if key in f.name), af)

def save(x, name, peak_db):
    x = x / (np.max(np.abs(x)) or 1) * 10 ** (peak_db / 20)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", str(aud / f"{name}.ogg")], input=x.astype(np.float32).tobytes(), check=True)
    print("ok", name, "%.1fs" % (len(x) / SR))

def fit(x, secs):          # 不够长就重复（素材本身是循环），再截到 secs
    n = int(secs * SR)
    while len(x) < n: x = np.concatenate([x, x])
    return x[:n]

def loop(x):               # 1 秒交叉淡化，首尾无缝
    n = SR; t = np.linspace(0, 1, n)
    return np.concatenate([x[:n] * np.sqrt(t) + x[-n:] * np.sqrt(1 - t), x[n:-n]])

def fade(x, fi, fo):
    if fi: x[:int(fi * SR)] *= np.linspace(0, 1, int(fi * SR))
    if fo: x[-int(fo * SR):] *= np.linspace(1, 0, int(fo * SR))
    return x

def db(v): return 10 ** (v / 20)

# ---------------- 环境底噪（每个房间一条，不共用）
# 舱内：舱体隔着的实验室灯管嗡声（闷）+ 设备断电后冷却的咔哒声
hum_muf = fit(A("sfx_red_hum", "lowpass=f=260,lowpass=f=260"), 24)
ticks = fit(R("clicking-engine-cooldown")[int(20 * SR):], 24)
save(loop(hum_muf / np.max(np.abs(hum_muf)) * db(-6) + ticks / np.max(np.abs(ticks)) * db(-14)), "amb_pod", -3)

# 观察室：隔着观察窗听到的实验室灯管嗡声（玻璃滤掉高频）+ 小房间反射
glass = fit(A("sfx_red_hum", "highpass=f=90,lowpass=f=650,aecho=0.8:0.5:23:0.25"), 15.5)
save(loop(glass), "amb_obs", -4)

# 走廊：长走廊里的滴水回声 + 很低的楼体底噪
drip = R("water-dripping-large-echo")[int(2 * SR):int(40 * SR)]
tone = fit(A("sfx_red_hum", "lowpass=f=140,lowpass=f=140"), len(drip) / SR)
save(loop(drip / np.max(np.abs(drip)) + tone / np.max(np.abs(tone)) * db(-12)), "amb_corridor", -2)

# 宿舍（白噪音机停了以后）：隔墙传来的楼体嗡声，几乎听不见，比走廊更闷、没有滴水
still = fit(A("sfx_red_hum", "lowpass=f=110,lowpass=f=110,asetrate=44100*0.94,aresample=44100"), 15)
save(loop(still), "amb_dorm_still", -8)

# 配电间：50Hz 市电变压器嗡声（原始录音循环成 20 秒）
mains = R("50hz-electrical-mains-hum", "highpass=f=35")[int(0.3 * SR):int(5.2 * SR)]
save(loop(fit(loop(mains), 21)), "amb_power", -3)

# ---------------- 分房门声（实验室主门 lab↔corridor 继续用原来的重滑门 sfx_door_slide）
door = A("sfx_door_iron")
# 走廊→宿舍：先拉开门外的插销，再推开铁门
bolt = A("sfx_tongue_stuck")[: int(0.9 * SR)]
x = np.zeros(int(0.55 * SR) + len(door)); x[:len(bolt)] += fade(bolt.copy(), 0, 0.2); x[int(0.55 * SR):] += door
save(x, "sfx_door_dorm", -2)
# 配电间：门禁铁门，更厚更沉（同一推门声降调）
save(fade(A("sfx_door_iron", "asetrate=44100*0.82,aresample=44100"), 0, 0.4), "sfx_door_power", -2)

# ---------------- 复位按钮：机械弹簧卡扣复位（金属卡扣释放声，略降调更沉）
save(A("sfx_cuff_open", "asetrate=44100*0.88,aresample=44100"), "sfx_reset", -2)

# ---------------- 碎片进入音（各自对应画面内容，不再共用一条反向呼啸）
# M-01 天花板的灯一格一格掠过：灯管嗡声随每盏灯经过起伏三次
h = fit(A("sfx_red_hum", "highpass=f=80"), 3.6)
t = np.arange(len(h)) / SR
env = 0.25 + 0.75 * np.clip(np.sin(np.pi * t / 1.2), 0, 1) ** 2
save(fade(h * env, 0.3, 0.8), "sfx_frag_m01", -6)
# M-04 楼道口下着雨：门洞外的雨，偏闷
r4 = fade(fit(A("sfx_rain_noise", "lowpass=f=1800"), 4.5), 1.2, 1.8)
save(r4, "sfx_frag_m04", -6)
# M-06 江边码头的雨：白噪音机里的雨声涨上来，变成真的雨
r6 = fade(fit(A("sfx_rain_noise", "lowpass=f=6000,aecho=0.8:0.6:60:0.2"), 5.0), 0.8, 2.5)
save(r6, "sfx_frag_m06", -4)

# ---------------- 背景音乐（Jack 2026-12-08 选定：Freesound 467026 Resaural “Ominous and Deep Ambience”，CC0）
# 立体声保留；首尾 3 秒交叉淡化成无缝循环；音量在游戏里再压低（content.gd BGM -24dB）
bg = [f for f in raw.iterdir() if "467026" in f.name]
if bg:
    st = np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", str(bg[0]), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
                                      capture_output=True, check=True).stdout, dtype=np.float32).reshape(-1, 2).copy()
    st = st[: int(65.5 * SR)]
    n = 3 * SR; t = np.linspace(0, 1, n)[:, None]
    st = np.concatenate([st[:n] * np.sqrt(t) + st[-n:] * np.sqrt(1 - t), st[n:-n]])
    st = st / np.max(np.abs(st)) * db(-3)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "3", str(aud / "bgm_main.ogg")], input=st.astype(np.float32).tobytes(), check=True)
    print("ok bgm_main %.1fs" % (len(st) / SR))
