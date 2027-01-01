import os, re, shutil
root = r"E:\DeepSeek 工作区\Dsh go watch 版"
src = os.path.join(root, "upstream", "app", "lib", "themes")
dst = os.path.join(root, "wear_remote", "lib", "theme")
os.makedirs(dst, exist_ok=True)
names = ["oklch.dart", "accent.dart", "palette.dart", "surfaces.dart", "semantic_colors.dart", "theme_pack.dart"]
for n in names:
    shutil.copyfile(os.path.join(src, n), os.path.join(dst, n))
# patch accent.dart: drop l10n dependency, keep the same accent ids/labels
p = os.path.join(dst, "accent.dart")
s = open(p, encoding="utf-8").read()
s = s.replace("import '../l10n/l10n.dart';\n", "")
mapping = {
    "appL10n.phoneAccentMist": "'mist' => '雾蓝',",
    "appL10n.phoneAccentDaiqing": "'daiqing' => '黛青',",
    "appL10n.phoneAccentDusk": "'dusk' => '暮紫',",
    "appL10n.phoneAccentTurquoise": "'turquoise' => '绿松',",
    "appL10n.phoneAccentAmber": "'amber' => '琥珀',",
    "appL10n.phoneAccentGraphite": "'graphite' => '石墨',",
    "appL10n.phoneAccentCustom": "_ => '自定义',",
}
for k, v in mapping.items():
    s = s.replace(k, v)
open(p, "w", encoding="utf-8").write(s)
print("copied:", ", ".join(names))
print("remaining appL10n refs in accent.dart:", s.count("appL10n"))
for n in names:
    body = open(os.path.join(dst, n), encoding="utf-8").read()
    imports = re.findall(r"^import '([^']+)'", body, re.M)
    ext = [i for i in imports if not i.startswith("dart:") and not i.startswith("package:flutter/")]
    print("%-22s imports_outside_flutter=%s" % (n, ext))
