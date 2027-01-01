import re
p = r"E:\DeepSeek 工作区\Dsh go watch 版\wear_remote\lib\theme\accent.dart"
s = open(p, encoding="utf-8").read()
old_start = s.index("  String get label =>")
old_end = s.index("      };", old_start) + len("      };\n")
new = (
    "  String get label =>\n"
    "      _label ??\n"
    "      switch (id) {\n"
    "        'mist' => '\u96fe\u84dd',\n"
    "        'daiqing' => '\u9edb\u9752',\n"
    "        'dusk' => '\u66ae\u7d2b',\n"
    "        'turquoise' => '\u7eff\u677e',\n"
    "        'amber' => '\u7425\u73c0',\n"
    "        'graphite' => '\u77f3\u58a8',\n"
    "        _ => '\u81ea\u5b9a\u4e49',\n"
    "      };\n"
)
s = s[:old_start] + new + s[old_end:]
s = s.replace("AppLocale.isEnglish ? 'en' : 'zh'", "'zh'")
open(p, "w", encoding="utf-8").write(s)
print("label block rewritten")
print(s[s.index("  String get label"):s.index("  String get label")+320])
print("AppLocale remaining:", s.count("AppLocale"))
