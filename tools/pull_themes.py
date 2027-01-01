import sys, os, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
files = ["accent.dart","oklch.dart","palette.dart","surfaces.dart","semantic_colors.dart","theme_pack.dart","theme_library.dart"]
base = r"E:\DeepSeek 工作区\Dsh go watch 版\upstream\app\lib\themes"
os.makedirs(base, exist_ok=True)
for f in files:
    u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@v1.9.1/app/lib/themes/" + f
    d = urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=25, context=gh.CTX).read()
    open(os.path.join(base, f), "wb").write(d)
    print("%-22s %7.1f KB" % (f, len(d)/1024))
