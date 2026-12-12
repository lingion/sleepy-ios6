# Sleepy iOS 6

Sleepy 课程表的 iOS 6 原生移植：Objective-C 手写 UIKit，最低系统 iOS 6.0，armv7 设备可装。界面与交互对照 Android 版逐页复刻，数据格式与 Android / WakeUp 互通。

English summary: a native Objective-C port of the Sleepy timetable app for iOS 6.0+ (armv7), written against the Android version page by page. No Auto Layout, no ARC, no third-party dependencies.

## 功能

- 课表页：课表胶囊切换、周次选择与翻页、双指缩放、冲突课程并排布局、回到本周、撤销/重做、添加与分享。
- 今日页：当天课程列表、进度状态、明日预览，点卡片进课程详情。
- 课程编辑：完整表单、周次选择、颜色选择、自定义时间、冲突提示。
- 管理页：当前课表卡片、全部课表、作息时间表、手动加课、导出与备份入口。
- 导入导出：Sleepy 原生（#sleepy-v1，可带校验和）、WakeUp 分享文本、WakeUp JSON、ICS 日历、CSV、纯文本一行一课；.txt / .json / .ics / .csv 用 Sleepy 打开直接进预览，也可粘贴文本导入。
- 设置：提醒、外观与主题、课表显示、节假日、通用（语言、撤销模式与深度）、WebDAV 备份与恢复、同步课表到系统日历、关于与更新检查。
- 撤销深度与 Android 语义一致：默认 5，-1 无限，0 关闭并清空两栈，正数裁剪两栈；持久化，启动即生效。
- 界面语言：简体中文、英文。

小组件与教务系统导入不在复刻范围内。差距清单见 [PARITY-GAPS.md](PARITY-GAPS.md)，逐页审计底稿在 `reports/`。

## 下载与安装

Releases 提供 `Sleepy-iOS6-unsigned.ipa`（armv7，MinimumOSVersion 6.0，bundle id `com.lingion.sleepy.ios6`）。包内二进制已用 ldid 做伪签名，面向越狱设备：装 AppSync Unified 后用 Filza 或命令行安装即可。未越狱设备装这个包需要自签，而 armv7 老设备基本都在越狱环境里跑，按越狱路径走最省事。

## 构建

需要 macOS + Xcode 命令行工具（iPhoneOS SDK 含 armv7 支持；Xcode 14.x 实测可编）。

```sh
./scripts/build-ipa.sh   # 产出 build/Sleepy-iOS6-unsigned.ipa
./scripts/run-tests.sh   # 本机单元测试，结束输出 ALL SLEEPY-IOS6 TESTS PASSED
```

装了 `ldid` 会自动伪签名；没有也能出包，装机前补签即可。

## 目录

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

## 平台约束

- 不使用 Auto Layout、`tintColor`、`UIAlertController` 及后世的 UIFont weight API，全部界面手排 frame。
- Liquid Glass 与高刷新率是 Android 专属能力，iOS 6 用不透明圆角卡片做功能级对齐，不做着色器级复刻。

## 相关仓库

- [lingion/sleepy](https://github.com/lingion/sleepy) — Android 版（本移植的对照基准）
- [lingion/sleepy-ios](https://github.com/lingion/sleepy-ios) — 现代 iOS 版（SwiftUI，iOS 15.6+）