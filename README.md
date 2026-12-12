<p align="center">
  <img src="docs/logo.png" width="120">
</p>

<h1 align="center">Sleepy · 轻课表 iOS 6</h1>

<p align="center">
  Sleepy for iOS 6 — a native Objective-C port of the Android timetable app, running on armv7 devices from 2011.<br>
  Sleepy 轻课表的 iOS 6 原生移植：Objective-C 手写 UIKit，对照 Android 版逐页复刻。免费、无广告、离线可用，iPhone 4 / iPod touch 4 这类老设备也能跑现代课表。
</p>

<p align="center">
  <a href="https://github.com/lingion/sleepy-ios6/releases"><img src="https://img.shields.io/github/v/release/lingion/sleepy-ios6?style=flat-square&label=version" alt="Latest Release"></a>
  <img src="https://img.shields.io/github/stars/lingion/sleepy-ios6?style=flat-square&logo=github" alt="Stars">
  <img src="https://img.shields.io/badge/platform-iOS%206-000000?style=flat-square&logo=apple&logoColor=white" alt="iOS 6">
  <img src="https://img.shields.io/badge/lang-Objective--C-438EFF?style=flat-square" alt="Objective-C">
  <img src="https://img.shields.io/badge/UI-UIKit%20(iOS%206)-007AFF?style=flat-square" alt="UIKit">
  <img src="https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square" alt="License">
  <img src="https://img.shields.io/badge/minOS-6.0-green?style=flat-square" alt="Min iOS">
  <img src="https://img.shields.io/badge/QQ群-1063407652-12B7F5?style=flat-square&logo=tencentqq&logoColor=white" alt="QQ 群">
</p>

<p align="center">
  <a href="https://github.com/lingion/sleepy-ios6/releases/latest#assets">下载</a> · <a href="https://github.com/lingion/sleepy">Android 主项目</a> · <a href="https://github.com/lingion/sleepy-ios">现代 iOS 版</a> · <a href="https://sleepy.is-my.app">官网</a> · <a href="https://github.com/lingion/sleepy-ios6/issues">问题反馈</a>
</p>

---

> **定位说明：** 本仓是面向 iOS 6.0+（armv7）的独立原生实现，与 Android 版共享课表格式与核心语义，但不是逐像素复刻：Liquid Glass、小组件、高刷新率等 Android 专属能力不在移植范围内。本文只把已实现并验证的能力列为支持项，逐页差距清单见 [PARITY-GAPS.md](PARITY-GAPS.md)。

---

## 截图一览

<p align="center">
  <img src="docs/screenshots/03-grid.png" width="250">
  <img src="docs/screenshots/01-course-edit.png" width="250">
  <img src="docs/screenshots/02-empty-state.png" width="250">
</p>

<p align="center">
  iOS 6.0+ · armv7 · 包名 <code>com.lingion.sleepy.ios6</code> · 实机截图（iPod touch，640×960）
</p>

---

## 概要

| 项 | 值 |
|---|---|
| 包名 | `com.lingion.sleepy.ios6` |
| 最低版本 | `6.0` |
| 架构 | armv7 |
| 语言 | zh-CN · en |
| 依赖 | 零第三方（系统 UIKit / Foundation / EventKit / SQLite） |

**老 iPhone 只能当闹钟？** **课表 App 全都要求 iOS 15 起步？**

Sleepy iOS 6 把课表页、今日页、管理页、课程编辑和设置整套搬到 2011 年的设备上：无 Auto Layout、无 ARC、无第三方库，全部界面手排 frame。课表默认存本地 SQLite，日常查看编辑离线可用；WebDAV 备份、节假日数据与更新检查按需联网，未集成任何第三方分析 SDK。

## 课表视图

- 网格视图：星期 × 节次课程卡，双指缩放，冲突课程并排布局。
- 周视图：一周摘要，与网格分段切换。
- 今日页：当天课程列表、进度状态、明日预览，点卡片进课程详情。
- 课表胶囊切换、周次选择与翻页、回到本周、撤销/重做、添加与分享。

## 多课表管理

所有课表页支持新建、切换、编辑与删除；每张课表可绑定独立作息时间表。

## 节次配置

作息时间表支持手动 / 自动双模式，可从已有作息表选取；每张课表可绑定独立作息。课程支持自定义时间（不占用公共作息）。

## 手动添加课程

完整表单：课程名、别名、教师、教室、备注、星期与节次、周次选择、颜色选择、自定义时间；保存前冲突提示。

## 冲突课程和撤回

冲突课程并排渲染；撤销深度与 Android 语义一致——默认 5，-1 无限，0 关闭并清空两栈，正数裁剪两栈；持久化，启动即生效。

## 课程通知 & 提醒

按课表开关课程提醒，走 iOS 本地通知；支持将当前课表同步到系统日历（EventKit）。

## 导入导出与备份

| 格式 | 方向 | 说明 |
|---|---|---|
| Sleepy 原生 | 导入 / 导出 | `#sleepy-v1`，可带校验和 |
| WakeUp 分享文本 | 导入 / 导出 | 「【来自WakeUp课程表】」开头，微信/QQ 直接发送 |
| WakeUp JSON | 导入 / 导出 | 可被 WakeUp 等同类 App 直接导入 |
| ICS 日历 | 导入 / 导出 | Apple / Google / Outlook 日历通用 |
| CSV 表格 | 导入 / 导出 | 表格软件可编辑 |
| 纯文本一行一课 | 导入 / 导出 | 最轻量交换格式 |

`.txt` / `.json` / `.ics` / `.csv` 文件用 Sleepy 打开直接进导入预览，也可粘贴文本导入。另提供 WebDAV 完整备份与恢复（列表、创建、还原）。

## 课表管理与通用设置

- 外观与主题：浅色 / 深色切换，课程配色支持自定义种子与基准色相滑杆。
- 节假日与调休：节假日数据影响周次与课程显示。
- 通用：语言（简体中文 / English）、撤销模式与深度。
- 关于与更新：版本信息、更新检查与下载、更新说明弹窗；更新检查读取本仓 Releases。

## 与 Android 版对齐边界

| 类别 | 说明 |
|---|---|
| 已对齐 | 课表 / 今日 / 管理 / 编辑主流程、六格式导入导出、冲突布局、撤销语义、WebDAV 备份 |
| 平台差异 | Liquid Glass 以不透明圆角卡片做功能级对齐；高刷新率为 Android 专属 |
| 明确不做 | 小组件、教务系统直连导入（用户裁决排除） |
| 待收口 | 我的页分组措辞、更多界面语言、部分设置页字段级对齐，清单见 [PARITY-GAPS.md](PARITY-GAPS.md) |

## 技术栈

Objective-C（非 ARC）· UIKit 手排 frame · SQLite（libsqlite3）· EventKit · NSURLConnection。刻意不使用 Auto Layout、`tintColor`、`UIAlertController` 与后世的 UIFont weight API，保证 iOS 6.0 真机可运行。

## 项目结构

| 路径 | 内容 |
|---|---|
| `src/model` `src/db` | 数据模型、SQLite 存储 |
| `src/parser` | 导入导出解析（原生 / WakeUp / ICS / CSV） |
| `src/service` | WebDAV、系统日历、通知排程 |
| `src/util` | 偏好、日期、作息、冲突布局、撤销、节假日、本地化、更新 |
| `src/ui` | 全部页面（课表 / 今日 / 管理 / 编辑 / 设置 / 导入导出） |
| `resources` | Info.plist、图标、双语 strings |
| `tests` | 12 组单元测试（解析回环、冲突、WebDAV、撤销语义等） |
| `reports` | Android 对照审计清单 |
| `scripts` | 构建与测试脚本 |

## 构建 & 安装

### 前置

macOS + Xcode 命令行工具（iPhoneOS SDK 含 armv7 支持，Xcode 14.x 实测可编）；可选 `ldid`（自动伪签名）。

### 编译与测试

```sh
./scripts/build-ipa.sh   # 产出 build/Sleepy-iOS6-unsigned.ipa
./scripts/run-tests.sh   # 本机单元测试，结束输出 ALL SLEEPY-IOS6 TESTS PASSED
```

### 安装

[Releases](https://github.com/lingion/sleepy-ios6/releases/latest#assets) 提供 `Sleepy-iOS6-unsigned.ipa` 与 `SHA256SUMS.txt`。包内二进制已用 ldid 伪签名，面向越狱设备：装 AppSync Unified 后用 Filza 或命令行安装即可。未越狱设备需要自签；armv7 老设备基本都在越狱环境里跑，按越狱路径走最省事。

## 社区

Bug 反馈和新需求请提交到 [Issues](https://github.com/lingion/sleepy-ios6/issues)；想聊天、提建议、第一时间了解新版本，可以加入 QQ 交流群：

**QQ 群：`1063407652`**（在 QQ 中搜索群号 → 申请加入）

## 文档

- **[官网](https://sleepy.is-my.app)** — 项目主页：功能介绍、学校名录、下载中心、常见问答
- **[Android 主项目](https://github.com/lingion/sleepy)** — Kotlin + Jetpack Compose，本移植的对照基准
- **[现代 iOS 版](https://github.com/lingion/sleepy-ios)** — SwiftUI + WidgetKit，iOS 15.6+，App Store / TestFlight 分发
- **[PARITY-GAPS.md](PARITY-GAPS.md)** — 与 Android 版的逐页差距清单

## 许可证

[GPL-3.0](LICENSE)

Sleepy iOS 6 与 Sleepy 家族其他实现一样以 GPL-3.0 发布，谁都能审计，谁都能 fork。

---

<p align="center">
  <sub>构建无壳，自由自在。</sub>
</p>