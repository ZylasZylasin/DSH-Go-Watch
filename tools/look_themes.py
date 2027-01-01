import sys
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
t = gh.api("/repos/ccch1mneyyy/dsh-Go/git/trees/main?recursive=1")
blobs = [x for x in t["tree"] if x["type"] == "blob"]

def dump(prefix, limit=40):
    sel = sorted([(x["path"], x.get("size", 0)) for x in blobs if x["path"].startswith(prefix)])
    print("== %s : %d files, %.2f MB" % (prefix, len(sel), sum(s for _, s in sel) / 1048576))
    for p, s in sel[:limit]:
        print("   %-70s %6.1f KB" % (p.replace(prefix, ""), s / 1024))

dump("app/lib/themes/")
dump("app/lib/ui_config/")

keys = ("setting", "appearance", "theme")
sel = sorted([(x["path"], x.get("size", 0)) for x in blobs
              if x["path"].startswith("app/lib/ui/")
              and any(k in x["path"].lower() for k in keys)])
print("== settings/appearance/theme pages under app/lib/ui: %d files, %.2f MB" % (len(sel), sum(s for _, s in sel) / 1048576))
for p, s in sel[:25]:
    print("   %-72s %6.1f KB" % (p.replace("app/lib/ui/", ""), s / 1024))
