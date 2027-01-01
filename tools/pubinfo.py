import sys, json, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
def info(pkg):
    d = json.loads(urllib.request.urlopen(urllib.request.Request("https://pub.dev/api/packages/"+pkg, headers=gh.UA), timeout=30, context=gh.CTX).read())
    latest = d["latest"]
    print("%-24s latest=%s sdk=%s deps=%s" % (pkg, latest["version"], latest["pubspec"].get("environment",{}).get("sdk"), json.dumps(latest["pubspec"].get("dependencies",{}), ensure_ascii=False)[:120]))
    # find a version compatible with sqlite3 3.x
    if pkg == "sqlite3_flutter_libs":
        for v in reversed(d["versions"][-12:]):
            dep = v["pubspec"].get("dependencies",{}).get("sqlite3")
            print("   ", v["version"], "sqlite3 dep:", dep)
for p in ["sqlite3","sqlite3_flutter_libs","flutter_secure_storage","qr_flutter","shared_preferences","cryptography"]:
    info(p)
