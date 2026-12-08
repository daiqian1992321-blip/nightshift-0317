#!/usr/bin/env python3
"""序章样板：从现有 16:9 图切出视差图层和占位特写。
用法：python3 tools/make_prologue_layers.py <naowu-src>
- 近景层：多边形遮罩（羽化）抠出 → *_near.png；远景层：近景区域用 OpenCV 修补 → *_far.jpg
- 正式 N1–N4 到位后，把 art/pro/n1.jpg 等放进来即可覆盖占位（本脚本不覆盖已存在的 n*.jpg）。"""
import sys, cv2, numpy as np
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageOps, ImageChops
R = Path(sys.argv[1]); A = R / "art"; O = A / "pro"; O.mkdir(exist_ok=True)

def clear_rgb(c):
    """全透明处的颜色清零：PNG 和导入后的贴图都小很多"""
    a = np.array(c); a[a[..., 3] == 0, :3] = 0
    return Image.fromarray(a)

def layers(src, polys, name, erase=(), feather=5, grow=14, donor=None, split=None):
    im = Image.open(src).convert("RGB")
    m = Image.new("L", im.size, 0); d = ImageDraw.Draw(m)
    for p in polys: d.polygon(p, fill=255)
    soft = m.filter(ImageFilter.GaussianBlur(feather))
    near = im.copy(); near.putalpha(soft)
    # 近景层上要擦掉的部分（比如程序自己画的约束带）
    if erase:
        e = Image.new("L", im.size, 0); de = ImageDraw.Draw(e)
        for p in erase: de.polygon(p, fill=255)
        arr = cv2.inpaint(np.array(im)[:, :, ::-1], np.array(e), 9, cv2.INPAINT_TELEA)[:, :, ::-1]
        if donor:                       # 修补处是糊的：借旁边一块布料的细节纹理叠上去
            src_a = np.array(im).astype(np.float32)
            dx, dy = donor
            sh = np.roll(np.roll(src_a, -dy, axis=0), -dx, axis=1)
            detail = sh - cv2.GaussianBlur(sh, (0, 0), 6)
            w = cv2.GaussianBlur(np.array(e).astype(np.float32) / 255, (0, 0), 4)[..., None]
            arr = np.clip(arr.astype(np.float32) + detail * w, 0, 255).astype(np.uint8)
        n2 = Image.fromarray(arr.copy()); n2.putalpha(soft); near = n2
    if split:                           # 这些多边形单独存一层（比如舱罩，开锁时要升起），近景层里不再含它们
        sm = Image.new("L", im.size, 0); ImageDraw.Draw(sm).polygon(split, fill=255)
        ssoft = sm.filter(ImageFilter.GaussianBlur(feather))
        part = near.copy(); part.putalpha(ssoft); clear_rgb(part).save(O / f"{name}_{split_name}.png", optimize=True)
        rest = ImageChops.subtract(near.getchannel("A"), ssoft); near.putalpha(rest)
    near.save(O / f"{name}_near.png", optimize=True)
    big = m.filter(ImageFilter.MaxFilter(grow * 2 + 1))
    arr = cv2.inpaint(np.array(im)[:, :, ::-1], np.array(big), 15, cv2.INPAINT_TELEA)[:, :, ::-1]
    Image.fromarray(arr.copy()).save(O / f"{name}_far.jpg", quality=90)

POD_NEAR = [
    [(0,1080),(0,620),(140,650),(330,680),(450,710),(570,760),(640,735),(760,725),(850,760),(900,800),(930,745),(1050,728),(1160,760),(1260,820),(1380,790),(1470,755),(1500,700),(1530,560),(1560,350),(1600,150),(1660,0),(1920,0),(1920,1080)],
    [(180,0),(320,70),(450,132),(700,194),(960,230),(1250,212),(1460,168),(1565,98),(1690,0)],     # 舱罩（单独一层）
]
STRAP_LOOSE = [(940,925),(1040,915),(1130,880),(1235,862),(1262,880),(1240,925),(1140,945),(1132,1018),(1080,1024),(1010,1020),(945,1000)]
LEVER_ROD = [(1712,436),(1800,436),(1800,770),(1700,770)]   # 杆身和握柄由程序画（要能绕转轴摆动）
split_name = "canopy"
layers(A/"bg/bg_pod_inside.jpg", POD_NEAR, "pod", erase=[STRAP_LOOSE, LEVER_ROD], donor=(-300, 40), split=POD_NEAR[1])

LAB_NEAR = [
    [(596,548),(640,300),(760,150),(880,118),(965,128),(1005,200),(985,330),(1120,385),(1160,560),(1185,780),(1170,885),(1050,895),(690,895),(655,845),(655,700),(690,600)],
    [(1268,420),(1452,420),(1452,800),(1272,800)],
]
layers(A/"bg/bg_lab.jpg", LAB_NEAR, "lab", feather=3, grow=10)

def crop(src, box, name, mirror=False):
    p = O / name
    if p.exists() and not name.endswith("_ph.jpg") and not name.startswith("plate"): return
    im = Image.open(src).convert("RGB")
    if box: im = im.crop(box).resize((1920, 1080), Image.LANCZOS)
    if mirror: im = ImageOps.mirror(im)
    im.save(p, quality=90)

crop(A/"bg/bg_pod_inside.jpg", (40,720,680,1080), "cuff_ph.jpg")      # N1 占位
crop(A/"bg/bg_pod_inside.jpg", (853,150,1920,750), "lever_ph.jpg")    # N2 占位
crop(A/"bg/bg_lab.jpg", (1120,400,1600,670), "term_ph.jpg")
crop(A/"bg/bg_lab.jpg", (640,330,1200,645), "podcu_ph.jpg")
# 铭牌：左右镜像，让翘起的角在左上——从左上角撕，先露出“纪”
crop(A/"cu/cu_nameplate.jpg", None, "plate_label.jpg", mirror=True)
crop(A/"cu/cu_nameplate_peeled.jpg", None, "plate_base.jpg", mirror=True)
# 从原图切出释放杆（杆身+握柄）和金属扣头，作为可动物件
def cutout(src, poly, box, name, feather=1.2):
    im = Image.open(src).convert("RGB")
    m = Image.new("L", im.size, 0); ImageDraw.Draw(m).polygon(poly, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(feather))
    im.putalpha(m); im.crop(box).save(O / name)
cutout(A/"bg/bg_pod_inside.jpg", [(1752,436),(1790,436),(1788,560),(1792,600),(1790,700),(1776,752),(1744,757),(1722,722),(1720,600),(1740,560),(1750,540)], (1700,430,1800,770), "lever_cut.png")
cutout(A/"bg/bg_pod_inside.jpg", [(958,958),(968,940),(1020,928),(1078,924),(1086,1000),(1035,1014),(963,1003)], (950,918,1092,1020), "buckle_cut.png")
print("ok", sorted(x.name for x in O.iterdir()))

# ---- 正式 N1：左腕机械扣。切出锁止块（可沿钢索后退）和卡舌（拖动时晃）
SRC = O / "src"
if (SRC / "N1.jpg").exists():
    im = Image.open(SRC / "N1.jpg").convert("RGB")
    BLOCK = [(876,452),(962,428),(1046,468),(1056,560),(1004,614),(902,594),(872,522)]
    TONGUE = [(596,452),(838,246),(992,300),(992,364),(762,582),(578,500)]
    m = Image.new("L", im.size, 0); ImageDraw.Draw(m).polygon(BLOCK, fill=255)
    big = m.filter(ImageFilter.MaxFilter(9))
    base = cv2.inpaint(np.array(im)[:, :, ::-1], np.array(big), 7, cv2.INPAINT_TELEA)[:, :, ::-1]
    Image.fromarray(base.copy()).save(O / "n1.jpg", quality=90)
    for poly, name in [(BLOCK, "n1_block.png"), (TONGUE, "n1_tongue.png")]:
        mm = Image.new("L", im.size, 0); ImageDraw.Draw(mm).polygon(poly, fill=255)
        c = im.copy(); c.putalpha(mm.filter(ImageFilter.GaussianBlur(1.2))); clear_rgb(c).save(O / name)
    print("N1 ok")

# ---- 正式 N2：释放杆特写。右手切成独立图层（伸手、发抖），原位置修补
if (SRC / "N2.jpg").exists():
    im = Image.open(SRC / "N2.jpg").convert("RGB")
    HAND = [(0,830),(380,880),(520,750),(660,724),(840,740),(960,846),(890,900),(800,960),(660,1080),(0,1080)]
    m = Image.new("L", im.size, 0); ImageDraw.Draw(m).polygon(HAND, fill=255)
    big = m.filter(ImageFilter.MaxFilter(25))
    base = cv2.inpaint(np.array(im)[:, :, ::-1], np.array(big), 15, cv2.INPAINT_TELEA)[:, :, ::-1]
    Image.fromarray(base.copy()).save(O / "n2.jpg", quality=90)
    c = im.copy(); c.putalpha(m.filter(ImageFilter.GaussianBlur(3))); clear_rgb(c).save(O / "n2_hand.png")
    print("N2 ok")

# ---- 正式 N4：右腕约束带 + 钩形扣头。灰底抠透明；带身切一段做可平铺纹理，扣头单独切出
if (SRC / "N4.png").exists():
    bgr = cv2.imread(str(SRC / "N4.png"))
    h, w = bgr.shape[:2]
    mk = np.zeros((h + 2, w + 2), np.uint8)
    for s in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        cv2.floodFill(bgr, mk, s, 0, (10, 10, 10), (10, 10, 10), 4 | cv2.FLOODFILL_MASK_ONLY | cv2.FLOODFILL_FIXED_RANGE | (255 << 8))
    fg = np.where(mk[1:-1, 1:-1] > 0, 0, 255).astype(np.uint8)
    fg = cv2.GaussianBlur(cv2.morphologyEx(fg, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)), (3, 3), 0)
    rgba = np.dstack([bgr, fg])
    # 带身：两端缝线之间，上下各收 6px 去掉毛边；左右 60px 交叉淡化成可平铺
    body = rgba[308:460, 300:1460].astype(np.float32)
    n = 60; t = np.linspace(0, 1, n)[None, :, None]
    body[:, :n] = body[:, :n] * t + body[:, -n:] * (1 - t)
    body = body[:, :-n]
    strip = cv2.resize(body, (body.shape[1] * 64 // body.shape[0], 64), interpolation=cv2.INTER_AREA)
    strip[..., 3] = 255
    cv2.imwrite(str(O / "n4_strap.png"), strip.astype(np.uint8))
    # 扣头：扣框中心 (1720,380)，钩口中心约 (1985,330)；缩到游戏里扣框高 ~52px
    k = 2 * 52 / 214                     # 存 2 倍分辨率，游戏里缩 0.5
    bk = rgba[262:500, 1590:2050]
    cv2.imwrite(str(O / "n4_buckle.png"), cv2.resize(bk, (int(bk.shape[1] * k), int(bk.shape[0] * k)), interpolation=cv2.INTER_AREA))
    print("N4 ok  buckle origin", (1720 - 1590) * k / 2, (380 - 262) * k / 2, " hook", (1985 - 1720) * k / 2, (330 - 380) * k / 2)

# ---- 机械扣弹开时手腕往回抽：从近景层切出手腕一块，上/左/右三边羽化，避免移动时露出直边
pn = Image.open(O / "pod_near.png").convert("RGBA")
wp = pn.crop((120, 720, 590, 1080))
fm = Image.new("L", wp.size, 0); ImageDraw.Draw(fm).rectangle((28, 28, wp.width - 29, wp.height + 40), fill=255)
fm = fm.filter(ImageFilter.GaussianBlur(14))
from PIL import ImageChops
wp.putalpha(ImageChops.multiply(wp.getchannel("A"), fm)); wp.save(O / "wrist_patch.png")
print("wrist_patch ok")
