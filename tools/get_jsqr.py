import sys, urllib.request, json
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
# 1) url_launcher 版本
d = json.loads(urllib.request.urlopen(urllib.request.Request("https://pub.dev/api/packages/url_launcher", headers=gh.UA), timeout=25, context=gh.CTX).read())
print("url_launcher latest:", d["latest"]["version"])
# 2) jsQR 解码器（MIT），用于手机网页端识别二维码
cands = [
 "https://cdn.jsdelivr.net/npm/jsqr@1.4.0/dist/jsQR.js",
 "https://cdn.jsdelivr.net/npm/jsqr@1.4.0/dist/jsQR.min.js",
]
for u in cands:
    try:
        b = urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=40, context=gh.CTX).read()
        print("%-60s %7.1f KB" % (u[-40:], len(b)/1024))
        if "jsQR.min" in u or len(b) > 100000:
            out = r"E:\DeepSeek 工作区\Dsh go watch 版\wear_remote\assets\jsQR.js"
            import os
            os.makedirs(os.path.dirname(out), exist_ok=True)
            open(out, "wb").write(b)
            print("  已保存 ->", out)
            break
    except Exception as e:
        print(u[-40:], "ERR", str(e)[:60])
