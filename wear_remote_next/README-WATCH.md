> 版本号已改正式版号：旧号 V1–V30 → 新号 V0.0.1–V0.1.0-next.x（对照见 ../CHANGELOG.md）。本文里的旧号是历史原文。

# DSH Go Watch（Wear OS 远程主机版）

从开源仓库 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) 产出的 **手表版**：
只保留「远程主机」这一条线 —— 在手表上连你自己电脑上跑的 DSH，看会话、发指令、批工具调用。

实测设备：**OPPO OWW251 · Android 11 (API 30) · 466×466 圆屏 · 骁龙 MONACO · 1.79 GB**
（注意：这台机器是 **32 位 armeabi-v7a**，必须装 `armv7` 那个包；装 arm64 包会直接闪退，
崩溃原因就是 `MissingLibraryException: Could not find 'libflutter.so'. Looked for: [armeabi-v7a, armeabi]`。）

---

## 一、安装包

| 文件 | 适用 |
|---|---|
| `artifacts/dsh-go-watch-V4-armv7.apk` | **32 位手表**（如本次实测的 OWW251），28.5 MB |
| `artifacts/dsh-go-watch-V4-arm64.apk` | 64 位手表（Wear OS 3/4 新机型），35.9 MB |

```bash
adb install -r dsh-go-watch-V4-armv7.apk
```

也可以无线调试：手表与电脑同网 → 手表开「开发者选项 → USB 调试」→ `adb connect <手表IP>:5555` →
手表上点「允许」（勾一律允许）→ 再 `adb install`。装完在应用列表里是 **DSH Go Watch**。

## 二、三种登录 / 添加电脑的方式

| 方式 | 说明 |
|---|---|
| 手表显示二维码 | 手机相机扫码 → 手机浏览器打开授权页 → 手表自动接管登录 |
| **手表直接跳浏览器** | 登录页点「在手表上登录」，直接用手表自带的浏览器打开授权页（无需手机） |
| **局域网网页** | 手表连 WiFi 后自带网页 `http://<手表IP>:8730`，手机浏览器打开，点「在手机上登录」 |

**添加电脑（配对 v1）**：设置 → 添加电脑 → 手表显示 `http://<手表IP>:8730/pair` 的二维码；
手机扫开这个网页 → 点「拍照 / 选择二维码图片」拍下**电脑上 DSH 远程插件显示的配对二维码** →
网页内jsQR 离线识别 → 手表向 Server 换到 **8 位配对码**（手表和时间网页上同时显示）→
在电脑插件里输入即可绑定。页面上也支持直接粘贴二维码里的链接。

> 网页里的二维码识别是**纯前端离线解码**（jsQR，随包内嵌），因为手机浏览器在 `http://` 明文页面下
> 不允许调用摄像头；拍照/选图这条路不受限制。
> 电脑端需要装 [ds-harness-remote](https://github.com/liguobao/ds-harness-remote) 主机插件并登录同一账号。

## 三、能做什么

| 功能 | 说明 |
|---|---|
| 登录 | 三种方式（手表扫码 / 手表浏览器 / 局域网网页），令牌存手表 Keystore |
| 主机列表 | 在线状态、平台、DSH 版本、Noise 指纹、信任状态 |
| 连接 | Noise IK 加密 + Relay；**直连开关**打开后先试 LAN/P2P/TURN，失败自动回落 Relay |
| 会话 | 列表（标题/时间/运行中/待批数）、实时消息流、发指令、中断 |
| 审批 | 会话顶部弹「允许一次 / 拒绝」 |
| **崩溃自诊断** | 崩溃时写盘：机型 + Android 版本 + API + 圆/方屏 + 时间 + 堆栈 + 本进程最近 400 行 logcat；下次打开直接弹崩溃页，可「复制日志」 |
| 设置 | 服务器地址、设备名、屏幕形状、六套配色、深浅印次、直连开关、添加电脑、崩溃日志、忘记主机密钥、退出登录 |

### 会话操作（v7 起）

| 能力 | 说明 |
|---|---|
| 新建会话 | 会话列表右上「＋」→ 选工作区（或「主机当前目录」）→ 直接进新会话 |
| 置顶 | 列表里长按条目切换置顶；置顶会话排在最前，带图钉图标与「置顶」标记 |
| 历史回拉 | 进会话先自动往前翻 3 页（每页 200 条），底部固定，可「加载更早的消息」继续翻 |
| 回到最新 | 往上翻看历史后，右下角出现「回到底部」按钮；标题栏菜单里也有「拉到最新」 |
| 发送三种方式 | `立即发送` / `插话` / `本轮后发`——协议层只有 `steer`（立即、插话都用它）与 `queue`（本轮后）两种投递 |
| 撤回 | 排队中的消息在会话顶部逐条列出，右侧「撤回」（`session/updateQueue{remove}`） |
| 附件 | 图片走内联 base64（`PromptImage`），文件先传到会话工作区再把相对路径写进正文；选择器用系统 SAF，手表没装文件管理器时会明确报错 |
| 权限预设 / 自动批准 | 标题栏菜单 →「权限预设」：`read-only` / `workspace-write` / `danger-full-access` / `auto` 等按主机返回的清单列出，点选即 `/permission <preset>`。**选 `auto` 就是该会话自动放行**；审批接口本身只有「允许一次 / 拒绝」，没有「总是允许」 |

**不包含**：本地 DSH 引擎与 proot 运行环境、插件/MCP/连接器管理、文件上传下载、图片语音消息、
宠物/壁纸/分享码、主题包安装、自动更新。

## 四、圆屏 / 方屏自适应

设置 → **屏幕形状**，点一下在 `自动 → 圆形 → 方形` 之间循环：

- **自动**：读原生 `Configuration.isScreenRound`（`MainActivity.kt` 里 `ai.dshgo.wear_remote/shape` 通道）；
- **圆形**：横向留白 15.5%、顶部 13.5%，标题居中——466×466 真机实测，左对齐会被圆弧切掉；
- **方形**：圆角矩形铺满，行高字号略放大。

## 五、黑屏闪退排查记录（真机实测）

1. **`MissingLibraryException: libflutter.so`** —— 手表是 32 位，包里只有 arm64 的 libflutter.so。
   修法：按 ABI 分包装（`--split-per-abi`），32 位表装 `armv7`。
2. 顺手把 **Impeller 关掉**（清单里 `io.flutter.embedding.android.EnableImpeller=false`），
   回落 Skia/OpenGL，规避老 Vulkan 驱动黑屏。
3. 自带崩溃日志：真闪退时设置 → 崩溃日志 → 复制，能给到完整现场（机型/版本/时间/堆栈/logcat）。

## 六、从源码编译

| 组件 | 版本 |
|---|---|
| Flutter | 3.50.3（Dart 3.14.3） |
| JDK | 17.0.13 |
| Android SDK | platform 36 + build-tools 36.0.0 |
| NDK | 28.2.13676358（`sqlite3` 原生资产需要） |
| CMake | 3.22.1 |

```bash
cd wear_remote
flutter pub get
flutter build apk --release --split-per-abi
# 产物：build/app/outputs/flutter-apk/app-{armeabi-v7a,arm64-v8a}-release.apk
```

**Windows 中文路径的坑**：Gradle 读 `local.properties` 只按 ISO-8859-1 解码，工程放在中文目录会报
`Included build ... does not exist`。绕法是映射一个纯 ASCII 盘符再构建：

```bat
subst X: "E:\DeepSeek 工作区\Dsh go watch 版"
cd /d X:\wear_remote
flutter build apk --release --split-per-abi
```

目录结构：

```
wear_remote/
  lib/
    main.dart                 入口、全局异常捕获、启动即读上次崩溃
    state/app_state.dart      远程主机状态机（登录/主机/连接/会话/审批/配对）
    net/lan_bridge.dart       手表上的局域网服务：/ 登录页、/pair 配对页、/jsqr.js
    remote/direct_peer.dart   flutter_webrtc 适配层（直连开关用）
    diag/crash_report.dart    崩溃采集（机型/版本/时间/堆栈/logcat）
    theme/                    原版「雾蓝玻璃」主题（oklch/palette/surfaces/accent/semantic_colors/theme_pack）
    wear/                     圆/方形状档位、圆形安全区外壳、卡片条目
    pages/                    登录、主机、会话、会话详情、输入、设置、配对、崩溃
  assets/jsqr.js              网页端二维码解码（MIT）
  android/                    Wear 清单、圆屏 MethodChannel、崩溃处理器、签名配置
upstream/packages/            仓库原样的远程主机协议层（path 依赖）
  dsh_remote/                 Noise IK + Relay/WebRTC + 账号/主机/配对
  dsh_client/                 DSH Web API 客户端（会话、事件流、审批、ChatTranscript）
```

签名：自签密钥，配置文件在 `android/key.properties`（**不入库、不随源码包分发**；本地自建）。
本地自用签名，**发出去前请换成你自己的密钥**。

## 七、已知限制

- 手表自带浏览器若被厂商裁掉，「在手表上登录」会提示改用手机扫码；
- 网页端配对是「拍照/选图识别」，不是实时取景（明文 http 下浏览器不给摄像头权限）；
- 审批只有「允许一次 / 拒绝」；
- 消息流只渲染四类条目，代码块/图片/diff 折成纯文本；
- 直连依赖宿主与 Server 同时支持 `transport.relay.attach`/直连能力，不支持时自动回落 Relay。

## 八、许可与修改说明

- 本项目是 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) v1.9.1（**AGPL-3.0**）的衍生作品，整体以 **AGPL-3.0** 发布，许可证全文见 `LICENSE`（同目录）；版权与修改声明见 `NOTICE`。
- 上游协议层 `upstream/packages/dsh_remote`、`upstream/packages/dsh_client` 原样取自上游（协议实现源自 [liguobao/ds-harness-remote](https://github.com/liguobao/ds-harness-remote)，MIT）。
- 主题文件 `lib/theme/*.dart`（`oklch.dart`、`palette.dart`、`surfaces.dart`、`semantic_colors.dart`、`theme_pack.dart`、`accent.dart`）来自上游 `app/lib/themes/`，文件头保留原作者 SPDX 版权声明：Copyright (C) 2026 CikeSeven，MIT。
- `assets/jsqr.js`：jsQR 1.4.0，Apache-2.0（原样内嵌）。
- 其余 Flutter 依赖（flutter_webrtc、flutter_secure_storage、qr_flutter、shared_preferences、url_launcher、file_selector、sqlite3 等）各自许可证随 pub 包分发。

### 修改清单（AGPL-3.0 要求的修改标注）

| 文件 | 修改 |
|---|---|
| `wear_remote/`（除 `lib/theme/` 外全部新文件） | 新写的 Wear OS 应用：界面、状态机、登录/配对、会话/审批/提问/模型/权限、翻译、工作区文件、崩溃自诊断、局域网网页服务等 |
| `upstream/packages/dsh_client/lib/src/workspace_upload.dart` | `WorkspaceUploadCarrier.uploadWorkspaceFile` 增加可选参数 `onProgress(sent, total)` |
| `upstream/packages/dsh_client/lib/src/session_api.dart` | `DshClient.uploadWorkspaceFile` 增加 `onProgress` 可选参数并转发 |
| `upstream/packages/dsh_remote/lib/src/carrier/tunnel_carrier.dart` | 实现 `onProgress`，每块确认后回调进度 |
| `upstream/packages/dsh_remote/lib/src/transport/webrtc_transport.dart` | 候选过滤：丢弃 loopback 候选；TURN-only 阶段只保留 relay 候选（修复 TURN 403 / loopback 报错） |
| `wear_remote/lib/theme/accent.dart` | 去掉上游 l10n 依赖，内置中文标签；固定 `'zh'` |
| `wear_remote/lib/theme/` 其它文件 | 原样复制，未修改 |

未包含在上游完整仓库中的部分：测试、fixtures、tool、bin、`app/` 其它模块等（本衍生应用不需要）。

### 源码获取

网络用户可通过本项目交付的完整源码包（zip）获取对应源代码，包内含 `wear_remote/`（全部应用源码）、`upstream/packages/`（上游协议层及上述修改）、`LICENSE`、`NOTICE`、`README.md`。上游原始仓库：https://github.com/ccch1mneyyy/dsh-Go （tag v1.9.1）。修改日期：2026-12-15。
