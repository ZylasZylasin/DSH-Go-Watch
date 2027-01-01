import sys, urllib.request, re
sys.path.insert(0, r"E:\DeepSeek 工作区\Dsh go watch 版\tools")
import gh
x = urllib.request.urlopen("https://dl.google.com/android/repository/repository2-3.xml", timeout=40, context=gh.CTX).read().decode("utf-8","replace")
pkgs = re.findall(r"<remotePackage path=\"([^\"]+)\">(.*?)</remotePackage>", x, re.S)
want = ["ndk;28.2.13676358", "cmake;3.22.1"]
for path, body in pkgs:
    if path in want:
        for arc in re.findall(r"<archive>(.*?)</archive>", body, re.S):
            host = re.search(r"<host-os>([^<]+)</host-os>", arc)
            if host and host.group(1) != "windows":
                continue
            fn = re.search(r"<url>([^<]+)</url>", arc)
            sz = re.search(r"<size>(\d+)</size>", arc)
            if fn:
                print("%-24s %-42s %7.1f MB" % (path, fn.group(1), int(sz.group(1))/1048576 if sz else -1))
