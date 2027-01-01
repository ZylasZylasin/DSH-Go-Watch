import sys, re, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
def raw(p):
    u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@v1.9.1/" + p
    return urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=25, context=gh.CTX).read().decode("utf-8","replace")
for p in ["app/lib/themes/theme_library.dart","app/lib/themes/palette.dart","app/lib/themes/surfaces.dart","app/lib/themes/accent.dart","app/lib/themes/theme_pack.dart"]:
    src = raw(p)
    imports = sorted(set(re.findall(r"^import '([^']+)'", src, re.M)))
    ext = [i for i in imports if not i.startswith("dart:") and not i.startswith("package:flutter/")]
    print("%-38s %6.1fKB imports=%d 外部依赖: %s" % (p.split("/")[-1], len(src)/1024, len(imports), ext[:6]))
