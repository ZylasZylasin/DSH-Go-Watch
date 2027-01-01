> 作者：ZylasZylasin ｜ GitHub：[https://github.com/ZylasZylasin](https://github.com/ZylasZylasin) ｜ 个人站：[https://zzoppi.top](https://zzoppi.top)

# DSH Go Watch

[![License](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)
[![Author](https://img.shields.io/badge/author-ZylasZylasin-1f425f)](https://github.com/ZylasZylasin)
[![Website](https://img.shields.io/badge/website-zzoppi.top-1f425f)](https://zzoppi.top)

**在 Wear OS 手表上连接你自己电脑上跑的 DSH（DeepSeek Harness）：看会话、发指令、批工具调用。**

DSH Go Watch 是开源项目 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go)（v1.9.1，AGPL-3.0）的 Wear OS 手表版衍生应用，只保留「远程主机」这一条线。
手表本身不跑本地引擎，只做远程客户端：

```
手表 App  ⇄  服务器（Noise IK 加密；Relay 中继，或 LAN / P2P / TURN 直连，失败自动回落中继）  ⇄  电脑上的 DSH + ds-harness-remote 主机插件
```

- **作者**：ZylasZylasin · [GitHub](https://github.com/ZylasZylasin) · [zzoppi.top](https://zzoppi.top)
- **仓库**：https://github.com/ZylasZylasin/DSH-Go-Watch
- **许可**：AGPL-3.0（衍生自 ccch1mneyyy/dsh-Go，详见 [NOTICE](NOTICE)）

---

## 两个变体

| 变体 | 包名 | 说明 |
|---|---|---|
| **DSH Go Watch**（普通版） | `ai.dshgo.wear_remote` | 主线（已不做新功能；最后一版 `V0.0.26`，仅补署名 + 修 84 表格灰块） |
| **DSH Go Watch NEXT**（分支） | `ai.dshgo.wear_remote.next` | 从普通版新开的分支：新界面（68 界面重构）。版本号带 `-next.N` 后缀，不占主线号 |

两个包可以同时安装（包名不同、应用名不同、图标不同）。

## 下载

所有版本的 **安装包（APK）** 和 **源码包（ZIP）** 都在 [Releases](../../releases) 里，每个版本一个 Release：

- 版本：`V0.0.1` … `V0.0.27`（普通版主线）、`V0.1.0-next.1` … `V0.1.0-next.5`（NEXT 分支，最新）
- 安装包：`dsh-go-watch-V<版本>-armv7.apk` / `-arm64.apk`
- 源码包：`V<版本>-<时间戳>.zip`（该版本完整源码 + LICENSE + NOTICE + README）

> **实测设备是 32 位（armeabi-v7a）**，请装 `armv7` 包；`arm64` 包装到 32 位机器会 `MissingLibraryException: libflutter.so`。

```bash
adb install -r dsh-go-watch-V0.1.0-next.5-armv7.apk
```

## 版本号规则

```
V<major>.<minor>.<patch>
```

- 小版本（修 bug）：`patch` +1 —— 比方 `V0.0.1 → V0.0.2`（跨 0.01 一档）
- 大版本（功能 / 界面重构）：`minor` +1 —— 比方 `V0.0.24 → V0.1.0`（跨 0.1 一档）
- NEXT 分支：`-next.N` 后缀（`V0.1.0-next.1`、`-next.2` …），不占主线号；合回主线就是 `V0.1.0`

完整对照（旧 V1–V30 → 新号）见 [`CHANGELOG.md`](CHANGELOG.md)；老版本号（V1–V30）只是内部旧叫法。

## 能做什么

| 模块 | 功能 |
|---|---|
| 登录 / 配对 | 手表二维码扫码登录 · 手表浏览器直接登录 · 局域网网页登录；「添加电脑」配对（离线二维码识别 → 8 位配对码）；令牌存手表 Keystore |
| 主机与连接 | 主机列表；Noise IK 加密 + Relay；直连开关（LAN/P2P/TURN，失败自动回中继）；直连地址输入；连接状态副标题 |
| 会话 | 列表（置顶 / 运行中 / 待批数 / 时间）、新建、重命名、置顶、归档、实时消息流、流式输出、历史翻页、三种发送方式（立即 / 插话 / 本轮后）、排队撤回、乐观回显、中断本轮、回到最新、本地缓存秒开 |
| 消息 | 深度思考（流式展开、结束自动折叠）、翻译、AI 回复一键复制、显示会话图片、震动反馈、AI 回复 Markdown 渲染 |
| 审批 / 提问 | 工具审批卡（允许一次 / 拒绝）、AI 提问完整作答页（多题、单选多选、自定义） |
| 模型 / 权限 | 模型与思考强度页、权限预设（read-only / workspace-write / danger-full-access / auto 等）、一键指令页（/compact 等） |
| 工作区文件 | 目录浏览、文本 / 代码 / JSON 查看、图片查看、Markdown 渲染、CSV / TSV 表格视图、下载到手表 `Download/DSHGoWatch/`、下载管理 |
| 设置 | 远程主机 / 外观 / 震动反馈 / 翻译 / 连接与网络 / 存储 / 下载管理 / 添加电脑 / 账号 / 关于 / 使用教程 |
| 其它 | 崩溃自诊断、后台保活、使用教程（Onboarding）、关于 / 开源许可页 |

**不包含**：本地 DSH 引擎 / proot、插件 / MCP 管理、主题包安装、自动更新。

## 截图

见 [`screenshots/`](screenshots/)（历史截图，早期版本界面）与 [`文档/68-界面重构-参考稿-图片/`](文档/68-界面重构-参考稿-图片/)（NEXT 新界面参考稿）。

## 构建

环境：Flutter 3.50.3 · JDK 17 · Android SDK 36 · NDK 28 · CMake 3.22.1。

```powershell
# Windows 上先在工程上级目录映射一个无中文的盘符（Gradle 读 properties 按 ISO-8859-1，中文路径会乱码）
subst X: "E:\DeepSeek 工作区\Dsh go watch 版"
cd X:\wear_remote_next            # 新界面 NEXT；旧界面是 X:\wear_remote
flutter pub get
flutter analyze                   # 0 error
flutter build apk --release --split-per-abi
```

- 打包 + 源码 zip：`python tools\package.py <tag>`
- 签名：自签密钥。`android/keystore/` 与 `android/key.properties` **不入库、不随源码包分发**（本地自建一份即可，见 `文档/发布流程.md`）。

## 仓库结构

```
wear_remote/          普通版（旧界面）Flutter 工程
wear_remote_next/     NEXT 分支（新界面）Flutter 工程
upstream/             上游协议层 dsh_remote / dsh_client（含 AGPL 修改）
tools/                打包、诊断脚本
文档/                 参考稿（HTML + 图片）、软件介绍与更新记录
screenshots/          截图
```

各版本的 APK 与源码 zip 在 [Releases](../../releases) 里（不进仓库，避免仓库体积过大）。

## 许可与致谢

- 本项目以 **GNU AGPL-3.0** 发布，全文见 [LICENSE](LICENSE)。
- 衍生自 [ccch1mneyyy/dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) v1.9.1（AGPL-3.0）——非常感谢上游。
- `upstream/packages/dsh_remote`（协议实现源自 [liguobao/ds-harness-remote](https://github.com/liguobao/ds-harness-remote)，MIT）
- 主题文件来自上游 app/lib/themes（© CikeSeven，MIT）
- `jsqr.js`：jsQR 1.4.0（Apache-2.0）
- Flutter 及 pub 依赖（各自许可）
- 全部修改点见 [NOTICE](NOTICE)。

---

Copyright (C) 2026 ZylasZylasin

---

## 关于作者

**ZylasZylasin**（GitHub: ZylasZylasin）

- GitHub：[https://github.com/ZylasZylasin](https://github.com/ZylasZylasin)
- 个人站：[https://zzoppi.top](https://zzoppi.top)
- 联系邮箱：[zylas.zzoppi@outlook.com](mailto:zylas.zzoppi@outlook.com)

本项目以 GNU AGPL-3.0 许可开源，欢迎 issue 与 pull request。
