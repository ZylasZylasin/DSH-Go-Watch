import os
src = r"E:\DeepSeek 工作区\Dsh go watch 版\upstream\webrtc_peer.dart"
dst_dir = r"E:\DeepSeek 工作区\Dsh go watch 版\wear_remote\lib\remote"
os.makedirs(dst_dir, exist_ok=True)
s = open(src, encoding="utf-8").read()
print("源文件字节:", len(s), " 结尾:", repr(s[-80:]))
hdr = ("// 直连（WebRTC DataChannel）适配层：移植自 dsh-go app/lib/remote/relay/webrtc_peer.dart，\n"
       "// 只做数据通道，不开麦克风/摄像头。\n")
open(os.path.join(dst_dir, "direct_peer.dart"), "w", encoding="utf-8").write(hdr + s)
print("已写入 lib/remote/direct_peer.dart")
