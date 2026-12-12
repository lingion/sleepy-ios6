# Sleepy iOS 6 v1.0.0

> First release of the native Objective-C port of Sleepy for iOS 6.0+ (armv7), rebuilt page by page against the Android version.

## What's New

### Timetable on iOS 6

The schedule screen has table-pill switching, week picker and pager, pinch zoom, side-by-side conflict layout, return-to-current-week, undo/redo, add and share. Today shows the day agenda with progress status and a tomorrow preview; tapping a card opens course details. Course editing covers the full form: week selection, color selection, custom time, conflict prompts.

### Interchangeable import and export

Six formats: Sleepy native (#sleepy-v1, optional checksum), WakeUp share text, WakeUp JSON, ICS calendar, CSV, and one-course-per-line plain text. Opening a .txt / .json / .ics / .csv file with Sleepy goes straight to the import preview; pasted text works too. Schedules move between this app, the Android version and WakeUp without conversion tools.

### Settings and data

Reminders, appearance and themes, schedule display, holidays, general settings (language, undo mode and depth), WebDAV backup and restore, sync to the system calendar, about and update check. Undo depth matches Android semantics: default 5, -1 unlimited, 0 disables capture and clears both stacks, positive values trim both stacks; persisted and applied at launch. UI languages: Simplified Chinese and English.

## Known Limitations

- Widgets and educational-administration (jw) import are out of scope for this port.
- The IPA is unsigned apart from an ldid fake signature: on jailbroken devices install AppSync Unified and install via Filza or the command line. Non-jailbroken installation requires re-signing.
- Liquid Glass and high-refresh rendering are Android-only capabilities; iOS 6 uses opaque rounded cards, so parity is functional rather than shader-level.
- Remaining page-level gaps are inventoried in PARITY-GAPS.md (Mine grouping wording, extra languages, field-level parity of some settings pages).

## Verification

- Tests: ./scripts/run-tests.sh, 12 test groups, output ALL SLEEPY-IOS6 TESTS PASSED (0 failures).
- Build: ./scripts/build-ipa.sh, armv7, -mios-version-min=6.0, 14 warnings, 0 errors.
- IPA: Sleepy-iOS6-unsigned.ipa, 459,200 bytes.
- SHA-256: 0153d58bb33b6603ebc1d1d2a82b017d238dc710d1369de2543b8e8021defa3a
- Bundle: com.lingion.sleepy.ios6, version 1.0.0 (build 1), MinimumOSVersion 6.0.
- Source commit: 0b025cc (main).

---

# Sleepy iOS 6 v1.0.0

> Sleepy 课程表 iOS 6 原生移植的首个正式版：Objective-C 手写 UIKit，对照 Android 版逐页复刻，armv7 设备可装。

## 新增功能

### iOS 6 上的完整课表

课表页支持课表胶囊切换、周次选择与翻页、双指缩放、冲突课程并排布局、回到本周、撤销/重做、添加与分享。今日页有当天课程列表、进度状态与明日预览，点卡片进课程详情。课程编辑是完整表单：周次选择、颜色选择、自定义时间、冲突提示。

### 互通的导入导出

六种格式：Sleepy 原生（#sleepy-v1，可带校验和）、WakeUp 分享文本、WakeUp JSON、ICS 日历、CSV、纯文本一行一课。.txt / .json / .ics / .csv 文件用 Sleepy 打开直接进导入预览，粘贴文本也行。课表在本应用、Android 版和 WakeUp 之间流转不需要转换工具。

### 设置与数据

提醒、外观与主题、课表显示、节假日、通用设置（语言、撤销模式与深度）、WebDAV 备份与恢复、同步课表到系统日历、关于与更新检查。撤销深度与 Android 语义一致：默认 5，-1 无限，0 关闭并清空两栈，正数裁剪两栈；持久化，启动即生效。界面语言：简体中文、英文。

## 已知限制

- 小组件与教务系统导入不在本移植范围内。
- IPA 除 ldid 伪签名外未签名：越狱设备装 AppSync Unified 后用 Filza 或命令行安装；未越狱安装需要自签。
- Liquid Glass 与高刷新率是 Android 专属能力，iOS 6 用不透明圆角卡片，对齐是功能级而非着色器级。
- 剩余页面级差距见 PARITY-GAPS.md（我的页分组措辞、更多语言、部分设置页字段级对齐）。

## 验证

- 测试：./scripts/run-tests.sh，12 组用例，输出 ALL SLEEPY-IOS6 TESTS PASSED（0 失败）。
- 构建：./scripts/build-ipa.sh，armv7，-mios-version-min=6.0，14 警告，0 错误。
- IPA：Sleepy-iOS6-unsigned.ipa，459,200 字节。
- SHA-256：0153d58bb33b6603ebc1d1d2a82b017d238dc710d1369de2543b8e8021defa3a
- 包信息：com.lingion.sleepy.ios6，版本 1.0.0（build 1），MinimumOSVersion 6.0。
- 源码提交：0b025cc（main）。