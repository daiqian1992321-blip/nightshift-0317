#!/usr/bin/env python3
"""把 GPT 出的界面素材图（Drive 脑雾/待导入/界面 ui1_* ui2_* ui3_*）切成游戏用的单张透明 PNG，放进 art/ui2/。
用法：python3 tools/cut_ui2.py <原图目录> <naowu-src>
灰底（非透明）的图按已知底色“反混合”出透明度；透明底的直接裁。说明文字标签不切。"""
import sys, cv2, numpy as np
from pathlib import Path
from PIL import Image

src = Path(sys.argv[1]); out = Path(sys.argv[2]) / "art/ui2"; out.mkdir(parents=True, exist_ok=True)
def sheet(prefix):
    fs = [p for p in src.glob(prefix + "*.png")]
    assert len(fs) == 1, (prefix, fs)
    return fs[0]
_cache = {}
def load(prefix):
    if prefix in _cache: return _cache[prefix]
    im = Image.open(sheet(prefix))
    if im.mode == "RGBA":
        r = ("a", np.array(im))
    else:
        rgb = np.array(im.convert("RGB")).astype(np.float32)
        # 底色图：把所有元素盖住后补出来（底色有轻微渐变）
        diff = np.abs(rgb - np.median(rgb[:8].reshape(-1, 3), 0)).max(-1) > 14
        m = cv2.dilate(diff.astype(np.uint8), np.ones((25, 25), np.uint8))
        small = cv2.resize(rgb.astype(np.uint8), None, fx=.25, fy=.25); ms = cv2.resize(m, None, fx=.25, fy=.25, interpolation=cv2.INTER_NEAREST)
        bg = cv2.resize(cv2.inpaint(small, ms, 9, cv2.INPAINT_TELEA), (rgb.shape[1], rgb.shape[0]), interpolation=cv2.INTER_CUBIC).astype(np.float32)
        r = ("rgb", rgb, bg)
    _cache[prefix] = r; return r

def cut(prefix, box, name, mode="auto", pad=6):
    x, y, w, h = box
    s = load(prefix)
    if s[0] == "a":
        a = s[1]; H, W = a.shape[:2]
        x0, y0, x1, y1 = max(0, x - pad), max(0, y - pad), min(W, x + w + pad), min(H, y + h + pad)
        crop = a[y0:y1, x0:x1].copy()
        # 只保留与本元素相连的部分（避免框到旁边元素的边）
    else:
        rgb, bg = s[1], s[2]; H, W = rgb.shape[:2]
        x0, y0, x1, y1 = max(0, x - pad), max(0, y - pad), min(W, x + w + pad), min(H, y + h + pad)
        c = rgb[y0:y1, x0:x1]; b = bg[y0:y1, x0:x1]
        if mode == "solid":
            # 不透明的板子：与底色差得多的算实体，边缘柔一点；阴影里的半透明保留
            d = np.abs(c - b).max(-1)
            core = (d > 16).astype(np.uint8)
            core = cv2.morphologyEx(core, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
            n, lab, st, _ = cv2.connectedComponentsWithStats(core, 8)
            if n > 1:
                k = 1 + int(np.argmax(st[1:, 4])); core = (lab == k).astype(np.uint8)
                # 填洞（板子中间颜色接近底色的地方）
                ff = core.copy(); hh, ww = ff.shape; msk = np.zeros((hh + 2, ww + 2), np.uint8)
                cv2.floodFill(ff, msk, (0, 0), 2); core = np.where(ff == 2, 0, 1).astype(np.uint8)
            al = cv2.GaussianBlur(core.astype(np.float32), (3, 3), 0)
            col = c
        else:
            # 线条图标、发光：按底色反混合
            up = (c - b) / np.maximum(255 - b, 1); dn = (b - c) / np.maximum(b, 1)
            al = np.clip(np.maximum(up, dn).max(-1) * 1.05, 0, 1)
            al[al < .06] = 0
            col = b + (c - b) / np.maximum(al[..., None], 1e-3)
        crop = np.dstack([np.clip(col, 0, 255), al * 255]).astype(np.uint8)
    im = Image.fromarray(crop, "RGBA")
    bb = im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if bb: im = im.crop(bb)
    im.save(out / (name + ".png"), optimize=True)
    return im.size

S = {}
def C(prefix, box, name, mode="auto"): S[name] = cut(prefix, box, name, mode)

# ---------------- 场景层（金属）
P = "ui1_01_常驻按钮_v2"
for n, b in {"side_wall": (104, 134, 67, 65), "side_wall_p": (255, 133, 73, 68), "side_wall_new": (407, 121, 75, 79),
             "side_hint": (110, 289, 56, 70), "side_hint_p": (258, 285, 67, 78), "side_menu": (100, 432, 75, 75), "side_menu_p": (259, 436, 71, 65),
             "side_inv": (107, 572, 62, 65), "side_inv_p": (258, 570, 76, 78)}.items():
    C(P, b, n, "icon")
for n, b in {"btn_wall": (593, 118, 338, 126), "btn_wall_p": (975, 118, 340, 127), "btn_wall_new": (1358, 118, 341, 126),
             "btn_hint": (593, 280, 339, 116), "btn_hint_p": (975, 280, 340, 115), "btn_menu": (593, 424, 339, 111), "btn_menu_p": (975, 424, 340, 111),
             "btn_inv": (593, 561, 339, 123), "btn_inv_p": (975, 561, 340, 125)}.items():
    C(P, b, n, "solid")
P = "ui1_01c_"
for n, b in {"btn_back": (649, 110, 657, 214), "btn_back_p": (1368, 109, 695, 214), "side_back": (147, 166, 118, 108), "side_back_p": (435, 166, 125, 113),
             "btn_close": (650, 385, 657, 215), "btn_close_p": (1369, 385, 695, 214), "side_close": (152, 439, 105, 104), "side_close_p": (438, 437, 108, 109)}.items():
    C(P, b, n)
P = "ui1_02_背包栏与道具格_v2"
for n, b in {"slot": (404, 239, 148, 150), "slot_p": (596, 239, 149, 150), "slot_sel": (788, 234, 154, 155), "slot_empty": (988, 239, 152, 151)}.items():
    C(P, b, n, "solid")
C(P, (198, 68, 90, 99), "arrow_l", "solid"); C(P, (1253, 68, 92, 99), "arrow_r", "solid")
P = "ui1_02b_"
C(P, (58, 261, 344, 210), "inv_l"); C(P, (454, 261, 1266, 210), "inv_m"); C(P, (1771, 261, 344, 210), "inv_r")
P = "ui1_03_字幕条"
C(P, (47, 209, 2078, 253), "sub_bar"); C(P, (970, 527, 73, 68), "cont_on"); C(P, (1137, 529, 64, 66), "cont_off")
C("ui1_03b_", (43, 63, 1480, 876), "itemcard")
P = "ui1_04_物品柜键盘"
C(P, (46, 76, 518, 899), "keypad_body", "solid")
for n, b in {"kp_disp": (615, 73, 427, 112), "kp_disp_in": (1069, 73, 427, 112), "kp_disp_err": (615, 198, 427, 112), "kp_disp_ok": (1068, 198, 428, 112),
             "key": (632, 383, 172, 172), "key_p": (858, 383, 172, 172), "key_err": (1083, 383, 172, 172), "key_ok": (1309, 383, 172, 172),
             "keyw": (606, 639, 211, 124), "keyw_p": (837, 639, 209, 124), "keyw_err": (1066, 639, 210, 124), "keyw_ok": (1296, 639, 211, 124)}.items():
    C(P, b, n, "solid")
P = "ui1_05_06_"
for n, b in {"app_memo": (520, 117, 130, 128), "app_memo_p": (665, 117, 132, 129), "app_voice": (520, 271, 132, 129), "app_voice_p": (665, 271, 133, 129),
             "app_sms": (520, 423, 132, 129), "app_sms_p": (665, 423, 132, 130), "app_photo": (520, 578, 133, 131), "app_photo_p": (665, 578, 132, 131),
             "app_weather": (520, 732, 133, 133), "app_weather_p": (665, 732, 133, 133)}.items():
    C(P, b, n, "solid")
for n, b in {"tap_ring": (858, 429, 89, 90), "tap_ring_red": (991, 427, 93, 94), "hold_ring": (1135, 384, 177, 174), "hold_ring_full": (1330, 383, 174, 179),
             "hint_tl": (906, 628, 46, 46), "hint_tr": (1067, 628, 47, 46), "hint_bl": (906, 756, 46, 45), "hint_br": (1067, 756, 46, 44)}.items():
    C(P, b, n, "icon")
C("ui1_05b_", (188, 25, 747, 1356), "phone")
P = "ui1_06b_"
C(P, (100, 139, 1574, 152), "fog_trough"); C(P, (100, 553, 1574, 104), "fog_fill"); C(P, (100, 373, 1574, 99), "timer_trough"); C(P, (100, 734, 1574, 64), "timer_fill")
P = "ui3_01_"
C(P, (470, 60, 1240, 370), "title_logo"); C(P, (770, 518, 310, 143), "tbtn"); C(P, (1093, 517, 310, 144), "tbtn_p")
P = "ui3_02_"
C(P, (847, 43, 799, 481), "menu_panel"); C(P, (36, 585, 531, 143), "mbtn"); C(P, (36, 749, 531, 145), "mbtn_p")
C(P, (617, 603, 217, 103), "toggle_on"); C(P, (875, 603, 215, 103), "toggle_off")
P = "ui3_03_"
C(P, (245, 19, 525, 150), "end_btn"); C(P, (893, 19, 526, 151), "end_btn_p")
C("ui3_04_", (137, 180, 982, 843), "portrait")
# ---------------- 推理层（档案纸）
P = "ui2_04_"
C(P, (63, 13, 741, 110), "frag_tag"); C(P, (86, 149, 1508, 782), "frag_frame")
P = "ui2_05_"
for n, b in {"pbtn_replay": (301, 49, 541, 217), "pbtn_close": (925, 46, 542, 219), "opt": (52, 337, 542, 228), "opt_sel": (616, 335, 545, 229),
             "opt_p": (1182, 337, 543, 225), "opt_submit": (510, 633, 762, 214)}.items():
    C(P, b, n)
P = "ui2_02_"
for n, b in {"card_t": (220, 180, 288, 206), "card_t_sel": (526, 168, 308, 243), "card_t_on": (848, 163, 290, 223), "card_t_lock": (1157, 181, 290, 205), "card_t_stack": (1468, 183, 299, 210),
             "card_w": (241, 481, 262, 184), "card_w_sel": (540, 469, 278, 213), "card_w_on": (853, 456, 268, 209), "card_w_lock": (1162, 481, 269, 184), "card_w_stack": (1470, 484, 284, 194),
             "pin": (74, 713, 89, 150), "string": (242, 757, 1475, 46)}.items():
    C(P, b, n)
P = "ui2_01_"
for n, b in {"cell": (64, 68, 498, 344), "cell_p": (586, 68, 500, 344), "cell_ok": (1110, 68, 499, 344), "head_long": (97, 482, 870, 119), "head_short": (1118, 482, 461, 119), "tray": (17, 661, 1639, 220)}.items():
    C(P, b, n)
P = "ui2_03_"
C(P, (38, 26, 695, 466), "paper_grid"); C(P, (789, 25, 707, 468), "paper_lined"); C(P, (32, 527, 700, 471), "paper_table"); C(P, (779, 529, 720, 468), "paper_book")
P = "ui2_06_"
C(P, (96, 57, 222, 222), "lock0"); C(P, (351, 111, 205, 168), "lock1"); C(P, (591, 116, 199, 163), "lock2")
C(P, (950, 60, 765, 95), "string_still"); C(P, (950, 185, 765, 110), "string_shake")
for n, sz in sorted(S.items()): print(n, sz)
