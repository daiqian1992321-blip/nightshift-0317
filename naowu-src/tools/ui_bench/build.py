#!/usr/bin/env python3
"""把界面视觉基准页打包到仓库根目录 naowu-ui/。

用法：python3 naowu-src/tools/ui_bench/build.py <仓库根目录> <字体包目录>
字体包目录里需要 npm 包解压后的三个文件夹（都是 SIL OFL 开源字体）：
  fs_noto-sans-sc/package   (@fontsource/noto-sans-sc)
  fs_noto-serif-sc/package  (@fontsource/noto-serif-sc)
  lx/package                (lxgw-wenkai-webfont，霞鹜文楷)
只拷贝页面实际用到的字所在的字体分片（unicode-range），不改游戏本体。
"""
import re, shutil, sys
from pathlib import Path
from PIL import Image

root = Path(sys.argv[1]).resolve()
fontsrc = Path(sys.argv[2]).resolve()
src = root / "naowu-src"
here = src / "tools/ui_bench"
out = root / "naowu-ui"
if out.exists():
    shutil.rmtree(out)
(out / "assets").mkdir(parents=True)
(out / "fonts").mkdir()

html = (here / "index.html").read_text(encoding="utf-8")
(out / "index.html").write_text(html, encoding="utf-8")

# ---- 图片：缩到 1280 宽，够手机看
for name in ["bg/bg_lab", "bg/bg_pod_inside", "bg/bg_corridor", "bg/bg_dorm", "cu/cu_nameplate", "cu/cu_keypad",
             "ui/ui_wall_bg", "ui/ui_title", "fr/fr_m01"]:
    im = Image.open(src / "art" / (name + ".jpg")).convert("RGB")
    im.thumbnail((1280, 720), Image.LANCZOS)
    im.save(out / "assets" / (Path(name).name + ".jpg"), quality=82, optimize=True)
for p in sorted((src / "art/items").glob("it_*.png")):
    im = Image.open(p)
    im.thumbnail((256, 256), Image.LANCZOS)
    im.save(out / "assets" / p.name, optimize=True)

# ---- 字体：按页面用到的字挑分片
chars = {ord(c) for c in html if ord(c) > 127} | set(range(32, 127))

def parse_ranges(s):
    rs = []
    for part in s.split(","):
        part = part.strip().replace("U+", "").replace("u+", "")
        if not part:
            continue
        if "?" in part:
            lo, hi = int(part.replace("?", "0"), 16), int(part.replace("?", "f"), 16)
        elif "-" in part:
            a, b = part.split("-"); lo, hi = int(a, 16), int(b, 16)
        else:
            lo = hi = int(part, 16)
        rs.append((lo, hi))
    return rs

def pick(css_path, family, weight):
    css = css_path.read_text(encoding="utf-8")
    faces = []
    for blk in re.findall(r"@font-face\s*{([^}]*)}", css):
        m = re.search(r"url\(['\"]?\./files/([^'\")]+\.woff2)", blk)
        ur = re.search(r"unicode-range:\s*([^;]+)", blk)
        if not m:
            continue
        rng = parse_ranges(ur.group(1)) if ur else [(0, 0x10ffff)]
        if not any(lo <= c <= hi for c in chars for lo, hi in rng):
            continue
        fn = m.group(1)
        shutil.copy(css_path.parent / "files" / fn, out / "fonts" / fn)
        faces.append("@font-face{font-family:'%s';font-weight:%d;font-display:swap;src:url(%s) format('woff2');%s}"
                     % (family, weight, fn, ("unicode-range:" + ur.group(1).strip() + ";") if ur else ""))
    return faces

faces = []
faces += pick(fontsrc / "fs_noto-sans-sc/package/400.css", "NW Sans", 400)
faces += pick(fontsrc / "fs_noto-sans-sc/package/700.css", "NW Sans", 700)
faces += pick(fontsrc / "fs_noto-serif-sc/package/400.css", "NW Serif", 400)
faces += pick(fontsrc / "fs_noto-serif-sc/package/700.css", "NW Serif", 700)
faces += pick(fontsrc / "lx/package/lxgwwenkai-regular.css", "NW Hand", 400)
(out / "fonts/fonts.css").write_text("\n".join(faces) + "\n", encoding="utf-8")
(out / "fonts/LICENSE.txt").write_text(
    "Noto Sans SC / Noto Serif SC (Google, SIL Open Font License 1.1, via @fontsource)\n"
    "LXGW WenKai 霞鹜文楷 (LXGW, SIL Open Font License 1.1, via lxgw-wenkai-webfont)\n", encoding="utf-8")
size = sum(f.stat().st_size for f in out.rglob("*") if f.is_file())
print(f"naowu-ui/: {len(list(out.rglob('*')))} 个文件, {size/1024/1024:.1f} MB, 字体分片 {len(faces)} 个")
