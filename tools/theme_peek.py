import sys, re, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
def raw(p):
    u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@v1.9.1/" + p
    return urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=25, context=gh.CTX).read().decode("utf-8","replace")
tp = raw("app/lib/themes/theme_pack.dart")
print("=== theme_pack.dart head 1800 ===")
print(tp[:1800])
pal = raw("app/lib/themes/palette.dart")
print("=== palette.dart head 1500 ===")
print(pal[:1500])
