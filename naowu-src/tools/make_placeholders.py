#!/usr/bin/env python3
"""生成占位美术（正式图到位后用同名文件覆盖）。用法：python3 tools/make_placeholders.py <工程目录>"""
import sys, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
P = Path(sys.argv[1]); random.seed(7)
FONT = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"
def font(s): return ImageFont.truetype(FONT, s, index=2)
W, H = 1920, 1080

def base(top, bottom, horizon=486):
    im = Image.new("RGB", (W, H)); d = ImageDraw.Draw(im)
    for y in range(H):
        t = y / H; c = tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3)); d.line([(0, y), (W, y)], fill=c)
    # 一点透视线
    vx, vy = 960, horizon
    for x in (0, W):
        d.line([(x, 0), (vx, vy)], fill=(40, 52, 52), width=2); d.line([(x, H), (vx, vy)], fill=(40, 52, 52), width=2)
    return im, d

def box(d, r, fill, label=None, outline=(90, 110, 108), size=34, txt=(170, 185, 180)):
    d.rectangle(r, fill=fill, outline=outline, width=3)
    if label:
        f = font(size); w = d.textlength(label, font=f)
        d.text(((r[0] + r[2] - w) / 2, (r[1] + r[3]) / 2 - size / 2 - 4), label, font=f, fill=txt)

def vignette(im, red=False):
    ov = Image.new("L", (W, H), 0); d = ImageDraw.Draw(ov)
    for i in range(40):
        d.rectangle([i * 12, i * 7, W - i * 12, H - i * 7], outline=int(220 - i * 5.5), width=12)
    dark = Image.new("RGB", (W, H), (60, 6, 8) if red else (0, 0, 0))
    return Image.composite(dark, im, ov.filter(ImageFilter.GaussianBlur(40)))

def save(im, rel):
    p = P / rel; p.parent.mkdir(parents=True, exist_ok=True); im.save(p, optimize=True)

def noise(im, amt=10):
    px = im.load()
    for _ in range(60000):
        x, y = random.randrange(W), random.randrange(H); r, g, b = px[x, y]; n = random.randint(-amt, amt)
        px[x, y] = (max(0, r + n), max(0, g + n), max(0, b + n))
    return im

# 实验舱室
im, d = base((26, 34, 36), (14, 18, 19))
box(d, (100, 280, 360, 900), (32, 40, 42), "观察室门")
box(d, (1560, 280, 1820, 900), (32, 40, 42), "走廊门")
d.ellipse((760, 380, 1160, 900), fill=(58, 66, 68), outline=(120, 130, 130), width=4)
d.text((880, 560), "实验舱", font=font(40), fill=(170, 180, 180))
box(d, (860, 800, 1060, 880), (150, 150, 140), None)
box(d, (1240, 380, 1440, 640), (20, 24, 26), "终端")
d.ellipse((1450, 600, 1470, 620), fill=(240, 190, 90))
for x in (60, 1860): d.ellipse((x - 30, 80, x + 30, 140), fill=(200, 30, 30))
save(noise(vignette(im, True)), "art/bg/bg_lab.png")

# 舱内视角
im, d = base((30, 20, 22), (10, 10, 12), 400)
d.polygon([(0, 0), (W, 0), (W, 160), (0, 220)], fill=(70, 74, 78))
box(d, (1320, 300, 1620, 540), (18, 22, 24), "终端")
box(d, (1660, 560, 1800, 920), (90, 90, 96), "拉杆")
d.rounded_rectangle((260, 760, 680, 1040), 60, fill=(150, 140, 135)); d.rectangle((330, 840, 620, 920), fill=(20, 20, 22))
d.text((390, 950), "左腕·约束带", font=font(30), fill=(40, 40, 40))
d.rounded_rectangle((1000, 820, 1400, 1080), 60, fill=(150, 140, 135)); d.rectangle((1060, 900, 1340, 960), fill=(20, 20, 22))
save(noise(vignette(im, True)), "art/bg/bg_pod_inside.png")

# 观察室
im, d = base((24, 32, 34), (12, 16, 17))
box(d, (100, 150, 680, 560), (190, 196, 192), None); d.text((130, 170), "白板", font=font(34), fill=(60, 60, 60))
d.line([(160, 480), (300, 420), (420, 360), (560, 260)], fill=(40, 60, 140), width=5)
box(d, (540, 380, 660, 540), (230, 228, 215), None)
box(d, (900, 130, 1780, 480), (10, 16, 18), None, (120, 140, 140))
d.ellipse((1240, 260, 1460, 470), fill=(40, 46, 48)); d.text((1290, 340), "实验舱", font=font(28), fill=(110, 120, 120))
box(d, (1100, 500, 1440, 740), (30, 50, 56), "监视器")
box(d, (680, 640, 1000, 800), (200, 196, 180), "日志", txt=(50, 50, 50))
box(d, (420, 760, 760, 1040), (36, 36, 40), "椅子")
save(noise(vignette(im)), "art/bg/bg_obs.png")

# 走廊
im, d = base((22, 30, 32), (10, 14, 14))
box(d, (140, 260, 460, 900), (40, 46, 44), "宿舍门"); box(d, (420, 520, 470, 560), (150, 150, 150))
for i in range(4): box(d, (540 + i * 90, 330, 630 + i * 90, 820), (120, 128, 132), None, (160, 170, 175))
box(d, (680, 520, 760, 600), (40, 40, 44), None); d.text((560, 840), "物品柜", font=font(30), fill=(150, 160, 160))
box(d, (1360, 280, 1620, 860), (40, 44, 46), "配电间")
box(d, (1640, 520, 1720, 620), (30, 30, 30), None); d.ellipse((1668, 540, 1692, 564), fill=(220, 40, 40))
box(d, (840, 300, 1080, 660), (50, 56, 58), "B3大门")
save(noise(vignette(im)), "art/bg/bg_corridor.png")

# 宿舍（当下 / D-2 闪回）
def dorm(lit):
    im, d = base((70, 66, 58) if lit else (26, 30, 32), (40, 36, 32) if lit else (12, 14, 15))
    box(d, (180, 580, 1000, 980), (90, 92, 96) if lit else (52, 56, 58), "床")
    box(d, (60, 480, 280, 680), (60, 60, 64), "白噪音机"); d.ellipse((150, 500, 170, 520), fill=(90, 200, 120))
    box(d, (1060, 180, 1500, 500), (210, 208, 196), "播放表", txt=(60, 60, 60))
    box(d, (1080, 600, 1400, 760), (215, 210, 195), "给药单", txt=(60, 60, 60))
    box(d, (1420, 620, 1600, 760), (120, 70, 40), "火柴")
    if lit:
        d.rectangle((1100, 180, 1500, 560), fill=(30, 30, 30))
        box(d, (1120, 200, 1480, 540), (150, 155, 160), None)
        box(d, (1180, 300, 1380, 520), (190, 195, 200), "柜门反光", txt=(40, 40, 40))
        d.ellipse((1300, 220, 1420, 330), fill=(20, 20, 26)); d.rectangle((1280, 320, 1440, 540), fill=(20, 20, 26))
        d.text((1250, 545), "护卫", font=font(30), fill=(230, 220, 200))
    return noise(vignette(im))
save(dorm(False), "art/bg/bg_dorm.png"); save(dorm(True), "art/bg/bg_dorm_d2.png")

# 配电间
im, d = base((26, 30, 30), (12, 14, 14))
box(d, (660, 220, 1300, 820), (70, 76, 74), "配电面板")
box(d, (240, 340, 520, 720), (180, 170, 140), "设施手册", txt=(50, 50, 50))
save(noise(vignette(im)), "art/bg/bg_power.png")

# 特写
im, d = base((40, 44, 44), (22, 24, 24), 540)
box(d, (460, 320, 1460, 760), (130, 134, 136), None)
save(noise(vignette(im)), "art/cu/cu_nameplate.png")
im, d = base((60, 62, 66), (40, 42, 46), 540)
save(noise(vignette(im), 6).filter(ImageFilter.GaussianBlur(1)), "art/cu/cu_reflection.png")

# 碎片画面
def frag(name, top, bottom, label):
    im, d = base(top, bottom); d.text((80, 980), label, font=font(30), fill=(200, 190, 170))
    im = im.filter(ImageFilter.GaussianBlur(6))
    sep = Image.new("RGB", (W, H), (110, 90, 60)); im = Image.blend(im, sep, 0.25)
    save(vignette(noise(im, 18)), f"art/fr/{name}.png")
frag("fr_m01", (120, 120, 110), (40, 40, 40), "占位：天花板的灯一格格掠过（失焦）")
frag("fr_m04", (60, 60, 80), (20, 20, 28), "占位：傍晚楼道口，对岸北岸的灯，身后一辆车")
frag("fr_m05", (90, 70, 50), (30, 24, 20), "占位：左手划火柴点烟，旧戒指，窗外码头")
frag("fr_m06", (30, 40, 56), (10, 12, 18), "占位：雨夜江边码头")

# 道具图标
for name, col, label in [("it_keycard", (220, 220, 220), "门卡"), ("it_phone", (30, 30, 34), "手机"), ("it_glasses", (160, 170, 180), "眼镜"), ("it_keys", (190, 170, 90), "钥匙"), ("it_badge", (90, 150, 190), "工牌")]:
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((28, 48, 228, 208), 24, fill=col + (255,), outline=(240, 240, 240, 255), width=4)
    f = font(56); w = d.textlength(label, font=f)
    d.text(((256 - w) / 2, 92), label, font=f, fill=(255, 255, 255, 255) if sum(col) < 400 else (20, 20, 20, 255))
    save(im, f"art/items/{name}.png")
print("占位图已生成")
