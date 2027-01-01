import sys, urllib.request
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@main/app/lib/remote/relay/webrtc_peer.dart"
d = urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=30, context=gh.CTX).read().decode("utf-8","replace")
open(r"E:\DeepSeek 工作区\Dsh go watch 版\upstream\webrtc_peer.dart","w",encoding="utf-8").write(d)
print("bytes:", len(d))
print(d[:7000])
