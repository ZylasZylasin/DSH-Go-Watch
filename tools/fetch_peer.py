import sys, urllib.request, json
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
u = "https://cdn.jsdelivr.net/gh/ccch1mneyyy/dsh-Go@v1.9.1/app/lib/remote/webrtc_peer.dart"
d = urllib.request.urlopen(urllib.request.Request(u, headers=gh.UA), timeout=25, context=gh.CTX).read().decode("utf-8","replace")
print("=== webrtc_peer.dart (%d 字节) ===" % len(d))
print(d)
