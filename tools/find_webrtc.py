import sys, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
t = gh.api("/repos/ccch1mneyyy/dsh-Go/git/trees/main?recursive=1")
hits = [x["path"] for x in t["tree"] if "webrtc" in x["path"].lower() and x["type"]=="blob"]
for p in hits[:20]:
    print(p)
