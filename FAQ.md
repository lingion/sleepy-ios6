# Sleepy iOS 6 常见问题

> 已发布版本基线为 iOS 6 v1.0.1，发布于 2026-12-12 UTC。内容核对日期：2026-12-13。功能以 [v1.0.1 发布源码](https://github.com/lingion/sleepy-ios6/tree/v1.0.1)和该版本 IPA 为准。

## 安装与版本

### 这个版本和 App Store 上的 Sleepy 是同一个吗？

不是。本仓是给 iOS 6.0+、armv7 老设备（iPhone 4、iPod touch 4 等）写的独立 Objective-C 原生实现。iOS 15.6 及以上的设备请用[现代 iOS 版](https://github.com/lingion/sleepy-ios)，它通过 App Store / TestFlight 分发。

### 怎么安装？

从 [Releases](https://github.com/lingion/sleepy-ios6/releases/latest#assets) 下载 `Sleepy-iOS6-unsigned.ipa`，可用同页的 `SHA256SUMS.txt` 校验。包内只有 ldid 伪签名：越狱设备先装 AppSync Unified，再用 Filza 或命令行安装；未越狱设备需要自己重新签名。

### 应用内更新检查提示的是安卓版本，怎么回事？

这是 v1.0.0 的问题：更新检查、镜像回退、下载链接和更新横幅都指向了 Android 仓库。v1.0.1 已全部改为本仓。手动装一次 v1.0.1，之后的更新检查就只看 iOS 6 的 Releases。

## 功能

### 支持哪些功能？

课表网格（双指缩放、冲突课程并排）、周视图、今日页与明日预览、多课表、每张课表独立作息表、手动加课、撤销与重做、课程提醒、同步到系统日历、六种格式导入导出、WebDAV 备份恢复、浅色与深色主题、自定义课程配色、节假日与调休。完整列表见 [README](README.md)。

### 支持哪些导入导出格式？

Sleepy 原生（`#sleepy-v1`，可带校验和）、WakeUp 分享文本、WakeUp JSON、ICS 日历、CSV 表格、一行一课的纯文本，导入导出都支持。用 Sleepy 打开 `.txt` / `.json` / `.ics` / `.csv` 文件会直接进入导入预览，也可以粘贴文本导入。安卓或现代 iOS 版导出的课表可以用这些格式迁移过来。

### 能从教务系统直接导入课表吗？

不能。教务系统直连导入在本移植里明确不做。可以先在安卓版或网页版导入，再导出为 Sleepy 原生或 WakeUp 格式传到 iOS 6 设备上。

### 有桌面小组件吗？

没有。iOS 6 没有小组件机制，这一项不在移植范围内。

### 撤销深度怎么设置？

在「通用」里设置，语义与安卓一致：默认 5 步；-1 为无限；0 为关闭并清空撤销和重做记录；正数会把两边记录裁剪到该深度。设置会保存，重启后仍生效。

### 支持哪些语言？

简体中文和 English。繁体中文、日语、西班牙语暂未移植。

### 安卓 v1.1.0 的网页预览链接、小组件外观设置有吗？

没有。这些是安卓 v1.1.0 新增的功能，iOS 6 版目前未移植。

### 为什么界面没有液态玻璃效果？

iOS 6 的 API 做不出液态玻璃，本版用不透明圆角卡片实现同样的功能布局。高刷新率也是安卓专属。

## 数据与隐私

### 课表存在哪里？会上传吗？

课表存在本机 SQLite 数据库里，日常查看和编辑完全离线。只有 WebDAV 备份、节假日数据和更新检查会联网。没有任何第三方分析 SDK，也没有第三方库。

### 怎么备份？

在备份页配置 WebDAV 后可以创建、列出和还原完整备份。也可以导出 Sleepy 原生格式文件自行保存。

## 开发

### 怎么自己编译？

需要 macOS 和带 armv7 支持的 iPhoneOS SDK（Xcode 14.x 实测可用），可选装 `ldid`。运行 `./scripts/build-ipa.sh` 产出 IPA，`./scripts/run-tests.sh` 跑 12 组单元测试，最后输出 `ALL SLEEPY-IOS6 TESTS PASSED` 即通过。

### 和安卓版还差多少？

逐页差距清单见 [PARITY-GAPS.md](PARITY-GAPS.md)。

### 去哪里反馈问题？

提交到 [Issues](https://github.com/lingion/sleepy-ios6/issues)，或加 QQ 群 `1063407652`。
