#!/usr/bin/env python3
"""导出后处理：沿用《三病区》验证过的网页加载器（引擎压缩包加载 + 中文加载进度/失败提示 + 不用 service worker）。
用法：python3 naowu-src/tools/web_post.py <仓库根目录>   （在 build_web.sh 导出到 naowu/ 之后跑）"""
import gzip, json, re, sys
from pathlib import Path
root = Path(sys.argv[1]); out = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "naowu"; tpl = root / "sanbingqu"
html = (tpl / "index.html").read_text(encoding="utf-8")
wasm = out / "index.wasm"
if wasm.exists():
    (out / "index.wasm.gz").write_bytes(gzip.compress(wasm.read_bytes(), 9))
    wasm_size = wasm.stat().st_size
    wasm.unlink()
else:
    wasm_size = json.loads(re.search(r"const GODOT_CONFIG = (\{.*?\});", (out / "index.html").read_text(encoding="utf-8")).group(1))["fileSizes"]["index.wasm"]
pck = (out / "index.pck").stat().st_size
gz = (out / "index.wasm.gz").stat().st_size
cfg = json.loads(re.search(r"const GODOT_CONFIG = (\{.*?\});", html).group(1))
# 资源包带内容指纹：每次发布地址都变，手机和浏览器不会继续用缓存里的旧包
import hashlib
ver = hashlib.md5((out / "index.pck").read_bytes()).hexdigest()[:8]
cfg["mainPack"] = "index.pck?v=" + ver
cfg["fileSizes"] = {"index.pck": pck, "index.pck?v=" + ver: pck, "index.wasm": wasm_size}
cfg["serviceWorker"] = ""; cfg["ensureCrossOriginIsolationHeaders"] = False
html = re.sub(r"const GODOT_CONFIG = \{.*?\};", "const GODOT_CONFIG = " + json.dumps(cfg, separators=(",", ":"), ensure_ascii=False) + ";", html)
html = re.sub(r"window\.SBQ_GZ_SIZES = \{.*?\};", "window.SBQ_GZ_SIZES = {'index.wasm.gz': %d};" % gz, html)
html = html.replace("<title>三病区</title>", "<title>脑雾 · 试玩版</title>").replace('content="三病区"', 'content="脑雾"')
html = html.replace("index.js?v=sbq2", "index.js?v=nw" + ver).replace("三病区", "脑雾")
(out / "index.html").write_text(html, encoding="utf-8")
(out / "index.js").write_text((tpl / "index.js").read_text(encoding="utf-8"), encoding="utf-8")
for f in ("index.service.worker.js", "index.offline.html"):
    (out / f).unlink(missing_ok=True)
print(f"网页包处理完成：引擎压缩 {wasm_size//1048576}MB → {gz//1048576}MB，资源包 {pck//1048576}MB")
