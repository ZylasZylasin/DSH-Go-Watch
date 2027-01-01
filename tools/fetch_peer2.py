import sys, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
for ref in ["main"]:
    u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@%s/app/lib/remote/webrtc_peer.dart" % ref
    try:
        d = urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=25, context=gh.CTX).read().decode("utf-8","replace")
        open(r"E:\DeepSeek 工作区\Dsh go watch 版\upstream\webrtc_peer.dart","w",encoding="utf-8").write(d)
        print("=== %s ok, %d 字节 ===" % (ref, len(d)))
        print(d[:5200])
    except Exception as e:
        print(ref, "ERR", e)
