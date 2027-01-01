import zipfile, shutil, os
root = r"E:\DeepSeek 工作区\Dsh go watch 版"
z = zipfile.ZipFile(os.path.join(root, "V8-202612140700.zip"))
target = os.path.join(root, "wear_remote", "lib", "pages", "session_page.dart")
# 先留一份本次改动（便于以后要修时参考）
shutil.copyfile(target, os.path.join(root, "待办-思维链与截断-改动草稿.dart.txt"))
with z.open("wear_remote/lib/pages/session_page.dart") as src, open(target, "wb") as dst:
    shutil.copyfileobj(src, dst)
a = open(target, "rb").read()
b = z.read("wear_remote/lib/pages/session_page.dart")
print("回滚后与 V8 包内文件一致:", a == b, len(a), "字节")
