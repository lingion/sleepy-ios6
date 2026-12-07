# Sleepy Android → iOS7 主界面差距审计（mine 路线）

- Android 权威源码：`/Users/lingion_k/sleepy` @ `ce4944a5d0db859e5ed2076feda741eae4e032dd`
- iOS 目标工程：`/Users/lingion_k/sleepy-ios7`（最低 iOS 6，Objective-C/ARC disabled）
- 范围：我的页、外观、主题、通用设置、备份/WebDAV、导出、日历导入、假期、提醒、全部课表、课程列表、更新说明。
- 明确排除：小组件设置、教务（jw）导入。
- 只产出清单，未修改任何代码。

## 方法说明

- 全部列出的 iOS 文件均逐段读取源码确认实际实现（非凭记忆或命名推断）：`SLSettingsViewControllers.m`（全文 1,277 行，按 `#pragma mark` 逐段核对）、`SLManagementViewControllers.m`（全文）、`SLImportExportViewControllers.m`（全文）、`SLAppPrefs.h/.m`（全文）、`SLSystemCalendarManager.m`、`SLHolidayManager.m`、`SLNotificationScheduler.m`、`SLUpdateDialogViewController.m`（关键段）、`SLUpdateInfo.h`、`SLUpdateManager.h`、`SLUpdateNotifier.h`。
- Android 侧体量过大（mine 目录单文件最大 85KB），采用「全文读取 `AppPrefs.kt`/`MineScreen.kt` 等关键文件 + 对剩余大文件做 `stringResource`/`AppPrefs.*`/关键函数名的全量提取（非抽样）＋对判定存疑处做定向全文读取」的方式建立行为清单；凡下文未能确认具体交互细节（例如某个 UI 控件按下后的精确动效）的项，均在「建议验证」中注明，不臆测未读行为。
- 判定基准：仅当 Android 确有对应 UI/逻辑而 iOS 没有对应实现、或实现方式导致用户可感知的行为差异时才计入缺口；纯视觉措辞差异单独标「仅视觉」且降级为 P2。

## 1. 我的（Mine Hub）— `MineScreen.kt` ↔ `SLSettingsViewControllers.m: SLMineViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| M1 | 分组为「日程管理（全部课表/作息时间表/节假日）」「应用（提醒/外观/日程显示设置/通用/小组件）」「数据（备份）」「关于」，单独一行 | 分组为「课表管理（所有课表/作息时间表/节假日）」「应用设置（课程提醒/外观与主题/课表显示/通用/同步当前课表到系统日历）」「数据（备份与恢复）」「关于」 | P2 仅视觉/措辞 | 统一分组标题文案与顺序 | `MineScreen.kt`, `SLSettingsViewControllers.m:1216-1400` | 核对 `settings_application` 等字符串资源的最终中文文案 |
| M2 | 小组件设置在「应用」组内 | 已按用户要求排除，位置被「同步当前课表到系统日历」占据 | 不计入缺口（范围排除） | — | — | 确认该位置是否应保留占位或彻底移除 |
| M3 | 关于行在有更新提示时变色高亮（`highlighted = updateNoticeVisible`） | `SLMineViewController` 导航行无高亮逻辑；高亮仅在 `SLAboutViewController` 内部的更新横幅实现 | P2 | 给「关于」行的 `UILabel` 按 `[SLUpdateNotifier shared] noticeVisible` 加强调色 | `SLSettingsViewControllers.m:1216-1400`, `SLUpdateNotifier.h` | 确认安卓关于入口高亮的触发条件是否只看 `updateNoticeVisible` |

## 2. 外观与主题 — `AppearanceScreen.kt` / `AppearanceNavigationRow.kt` / `CustomThemeEditorScreen.kt` / `ColorPickerDialog.kt` ↔ `SLSettingsViewControllers.m: SLAppearanceViewController / SLCustomThemeEditorViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| A1 | 课程配色三态显式单选：`course_color_classic`（经典）/ `course_color_follow_theme`（跟随主题）/ `course_color_custom_seed`（自定义种子），各有名称与说明 | 只有一个色相滑块；用户一拖动即被 `hueChanged:` 强制写入 `courseColorMode=2`（自定义），完全没有入口选择「经典」或「跟随主题」 | P1 部分实现 | 加一个三段 `UISegmentedControl`，仅在选中「自定义种子」时显示色相滑块 | `AppearanceScreen.kt:699-721`, `SLSettingsViewControllers.m:44-55` | 确认「经典」「跟随主题」两模式在安卓的具体取色算法，供 iOS 侧 `SLCourseColorUtil` 核对是否已有对应实现 |
| A2 | `course_color_preview`：配色效果预览 | 完全没有预览 | P2 | 在色相滑块下方加一张示例课程卡片实时着色 | 同上 | — |
| A3 | `course_color_recalc`：为已存在课程重新计算/应用颜色 | 无对应入口；切换模式/色相后已有课程的显示颜色是否刷新未经验证 | P1 | 增加「重新计算颜色」按钮，调用现有课程颜色派生逻辑并强制刷新 | `AppearanceScreen.kt:788`, `SLCourseColorUtil.m` | 需确认安卓侧 recalc 是否会改写持久化数据还是仅影响渐变显示 |
| A4 | 单课程手动指定颜色：`ColorPickerDialog.kt`（`course_color` 标题），在课程编辑页内可单独覆盖某一门课的颜色 | `SLCourseEditViewController.m` 全文搜索无 `ColorPicker`/`hueSlider` 等任何取色 UI，确认完全没有该功能 | P1 完全缺失 | 在课程编辑页加一个颜色/色相选择入口，写入课程级颜色覆盖字段 | `ColorPickerDialog.kt`, `SLCourseEditViewController.m` | 确认安卓课程级颜色覆盖的存储字段，核对 iOS `SLCourse` 模型是否已有对应字段（若没有需先加字段） |
| A5 | UI 风格三态：`appearance_section_dock_theme` → `classic` / `liquid_glass` / `experimental`，驱动全局卡片/底栏材质 | 仅有 `navDock`（贴底/悬浮）单一布尔开关，没有「材质风格」选择 | 平台受限（见裁剪项） | — | `AppearanceScreen.kt:306-334`, `SLAppearanceViewController` | — |
| A6 | 主题模式（跟随系统/浅色/深色）三选一 | `SLAppearanceViewController` 用 `UISwitch` 做「深色模式」单开关，没有「跟随系统」选项 | P2 行为偏差 | 改为三段控件，`system` 态读取系统 `UIUserInterfaceStyle`（注意 iOS 6/7 无 Dark Mode API，「系统」在 iOS6/7 上实际恒为浅色，建议明确告知用户或直接裁剪「跟随系统」仅保留浅/深手动切换） | `AppearanceScreen.kt:209-220`, `SLSettingsViewControllers.m:95-112` | 需先确认 iOS6/7 是否存在任何系统级深浅模式信号可读；若没有，"跟随系统"本身应收窄为裁剪项 |
| A7 | 预设主题 + 自定义主题新增/选中/删除 | 已实现：预设列表、自定义主题新增入口、选中打勾、滑动删除且删除当前使用项会回退到第一个预设 | 无差距 | — | — | — |

### 2.1 自定义主题编辑器 — `CustomThemeEditorScreen.kt` ↔ `SLCustomThemeEditorViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| A8 | 三种创建方式：`theme_editor_from_seed`（取一个种子色自动派生整套配色）/ `theme_editor_manual`（逐角色手动调）/ `theme_editor_random`（随机生成） | 只有「手动」一种：四个滑块（主色相/次色相/表面色相/表面色度）逐一调 | P1 部分实现 | 顶部加分段控件切三种模式；「种子」模式只需一个色相输入即可派生剩余角色；「随机」模式一键调用 `arc4random` 生成全部角色 | `CustomThemeEditorScreen.kt`, `SLSettingsViewControllers.m:183-338` | 需读取安卓「从种子派生」的具体派生公式（互补色/等距色相等）才能等价实现，本次未读取该算法源文件 |
| A9 | 四个角色：`theme_role_primary` / `secondary` / `surface` / `tertiary`（均为色相） | 四个滑块对应 primary / secondary / surfaceHue / **surfaceChroma**（表面色度，非三级色相） | P1 行为偏差 | 补一个「三级色相」滑块；若要保留「表面色度」调节，应作为第 5 项而非顶替第 4 项 | 同上 | 确认安卓是否还有独立的表面色度/灰度控制项（`CustomThemeEditorScreen.kt` 未见对应字符串，需要进一步在同文件内搜索数值型滑块，本次未定位到对应 UI 字符串，无法排除遗漏） |
| A10 | 预览卡片（`theme_editor_preview*`） | 无预览 | P2 | 编辑器下方加一张示例课程卡片 | 同上 | — |
| A11 | 删除确认二次对话（`theme_editor_delete_confirm*`） | 列表页滑动删除直接执行，无二次确认 | P2 | 删除前弹 `UIAlertView` 二次确认 | `SLAppearanceViewController` 的 `commitEditingStyle:` | — |

## 3. 日程显示设置 — `ScheduleDisplayScreen.kt` / `ScheduleDisplayGroups.kt` ↔ `SLDisplaySettingsViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| D1 | 网格缩放/周视图缩放/圆角比例滑块、显示切换器开关、网格自适应高度、长课间留白、冲突样式(rail/stack/fold)+对应量程滑块、副信息(教室/教师/不显示)循环切换、表头显示日期、分隔线、课程别名、隐藏无课日/周末 | 以上全部已实现，且量程范围（0.7–1.3、0–2、4–20、8–28）与 `SLAppPrefs` 默认值一致 | 无实质差距 | — | — | 本次未逐一在模拟器里核对动画/交互手感，仅核对了属性与范围是否对应 |
| D2 | `settings_appearance_holidays`：节假日相关的视觉开关可能作为本页一个小节单独呈现 | 节假日灰显/样式/忽略补班等全部被放进独立的「节假日」页（`SLHolidaySettingsViewController`），日程显示页内不含假日开关 | P2 仅结构差异（PARITY-GAPS.md 旧记录提到的"合并"问题，经本次核对实际是"统一归位到假日页"，功能点未丢失，不是旧文档描述的"丢失") | 如需与安卓页面结构一致，可在本页加一条「节假日设置」跳转行，或接受当前合并方式 | `ScheduleDisplayScreen.kt`, `SLHolidaySettingsViewController` | 核对安卓 `settings_appearance_holidays` 具体包含哪些开关，确认是否与假日页内容完全重复 |

## 4. 通用 — `GeneralSettingsScreen.kt` ↔ `SLGeneralSettingsViewController` / `SLLanguageViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| G1 | 语言：跟随系统/简中/繁中/英/日/西，共 6 项 | 已实现全部 6 项（`system, zh-Hans, zh-Hant, en, ja, es`），与 `PARITY-GAPS.md` 旧记录（只开 3 项）不符——核对后确认该问题已修复 | 无差距（旧文档已过期） | — | `SLSettingsViewControllers.m:1041-1082` | — |
| G2 | 撤回模式：关闭/指定步数/无限，步数输入框 | 已实现同样三态 + 步数输入框，持久化与边界处理一致 | 无实质差距 | — | — | — |
| G3 | `settings_undo_count_hint`（步数输入说明文案）、`settings_undo_experiment`（"实验性"标签） | 两条提示文案均未出现 | P2 | 加一行 footer 文案与一个"实验性"小标签 | `GeneralSettingsScreen.kt`, `SLSettingsViewControllers.m:938-1039` | — |
| G4 | `settings_high_refresh`：高刷新率开关 | 无 | 平台受限（见裁剪项） | — | — | — |

## 5. 节假日 — `HolidaySettingsScreen.kt` ↔ `SLHolidaySettingsViewController` / `SLHolidayManager.m`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| H1 | 新增/编辑/删除单条假日覆盖，含日期范围、名称、类型（`holiday_type_holiday`/`holiday_type_workday`）选择；`holiday_delete_range`、`holiday_restore`、`holiday_removed_section`（已删除记录可恢复） | `SLHolidaySettingsViewController` 第二分区只显示「当前覆盖记录：N」一行带 disclosure 箭头，但 `didSelectRowAtIndexPath` 对该行**没有任何处理**（未跳转到任何编辑页）——用户完全无法新增/编辑/删除/恢复单条覆盖记录，尽管 `SLAppPrefs.holidayOverridesJson` 数据模型已经就位且被 `SLHolidayManager kindForDateString:` 正确读取 | **P0 完全缺失**（UI 缺失，数据层已具备） | 新建一个 `SLHolidayOverrideListViewController`：列表+新增(日期/名称/类型)+滑动删除，`holidayOverridesJson` 已有读写接口可直接复用 | `HolidaySettingsScreen.kt`, `SLSettingsViewControllers.m:855-931`, `SLAppPrefs.m: holidayOverridesJson` | 无需进一步验证，缺失点明确可复现（代码里物理上没有跳转） |
| H2 | 按年浏览：`holiday_year_prev`/`holiday_year_next` | 无年份导航；`SLHolidayManager builtInHolidays` 硬编码仅覆盖 2026 年 | P1 部分实现 | 先支持 H1 的覆盖记录编辑可部分缓解（用户可手动为其他年份添加），长期应让内置表按年份参数化或定期更新 | `HolidaySettingsScreen.kt`, `SLHolidayManager.m:7-20` | — |
| H3 | `holiday_data_source`/`holiday_data_refresh`/`holiday_data_empty`/`holiday_data_failed`：疑似存在远程假日数据源拉取能力 | 无任何网络拉取，`builtInHolidays` 是写死的 Objective-C 字面量字典 | P1 部分实现 | 若安卓侧确为远程拉取，需新增一个节假日数据源服务；若安卓侧其实也是内置表只是有「刷新 UI 状态」文案，则该项可降级 P2 | `HolidaySettingsScreen.kt`, `SLHolidayManager.m` | **需要验证**：本次未读取 Android 假日数据源的具体实现文件（不在本次指定文件清单内），无法确认是本地内置表还是真实网络请求；建议下一轮审计时读取对应 Repository/数据源类 |
| H4 | 调休（`makeup workday`）与假日的配对转移、`holiday_transfer_orphan_*`（配对假日被删除后的孤立记录检测与处理：清除/改选其它假日） | `SLHolidayManager.m` 的 `kindForDateString:` 支持识别 `workday` 类型，但没有任何"配对"关系的建模（覆盖记录是扁平的 date/type/name，没有"该补班对应哪个假日"的字段），孤立检测更无从谈起 | P0 完全缺失 | 覆盖记录 JSON 结构需扩展一个可选的 `pairedHolidayDate` 字段，并在假日被删除时扫描检测孤立补班记录 | `HolidaySettingsScreen.kt`, `SLAppPrefs.m: holidayOverridesJson`, `SLHolidayManager.m` | — |

## 6. 提醒 — `ReminderScreen.kt` / `TableReminderScreen.kt` ↔ `SLReminderSettingsViewController` / `SLNotificationScheduler.m`

本页是本次审计发现的**最大缺口**：Android `ReminderScreen.kt` 单文件即有 62 个独立字符串资源，覆盖至少 7 个子功能；iOS `SLReminderSettingsViewController` 全文仅 42 行，只有 1 个分区 3 个开关 + 1 个测试通知。

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| R1 | 每日汇总时间（`reminder_daily_time_label`）、课前提醒分钟数（`reminder_before_minutes_label`）均可点击修改 | 两个值都只是 `cell.textLabel.text` 里的只读文本（如"每日早间汇总 (07:00)"），**没有任何点击修改入口**——`didSelectRowAtIndexPath` 只处理测试通知那一行 | **P0 行为偏差**（核心参数不可配置） | 时间行弹 `UIDatePicker`（时间模式），分钟数行弹数字输入或滚轮，写回 `SLAppPrefs.dailyReminderTime`/`beforeClassMinutes` 后调用 `[SLNotificationScheduler rescheduleAll]` | `ReminderScreen.kt`, `SLSettingsViewControllers.m:512-554` | — |
| R2 | 次日晚间提醒（`reminder_tomorrow_*`：独立开关+独立时间+预览），与"每日早间汇总"是两个独立功能 | 完全没有；`SLAppPrefs` 甚至没有 `tomorrowReminderEnabled`/`tomorrowReminderTime` 属性（已检查头文件，Android `AppPrefs.kt` 却已有 `KEY_TOMORROW_REMINDER_ENABLED/TIME` 常量） | **P0 完全缺失** | 新增 `SLAppPrefs` 属性 + 一个开关 + 一个时间行，调度逻辑仿照每日汇总 | `ReminderScreen.kt`, `SLAppPrefs.h/.m`, `SLNotificationScheduler.m` | — |
| R3 | 当天提醒子开关（`reminder_daily_today_toggle_*`） | 无 | P1 完全缺失 | 同上在每日汇总区块下加一个子开关 | `ReminderScreen.kt` | — |
| R4 | 上课自动勿扰（`reminder_class_dnd_*`） | 无 | 待确认的平台受限项（见裁剪项） | — | `ReminderScreen.kt` | **需要验证**：未读取安卓 `class_dnd` 具体调用的系统 API（`AppPrefs.kt` 只看到键名 `KEY_CLASS_DND_ENABLED`，未读取其消费端代码），无法最终定论是否平台可行 |
| R5 | 展示模式 `banner`/`fluid`（灵动展示）二选一；`fluid` 模式下还有：展示字段选择（姓名/时间/教室/倒计时）、权限兜底引导（`fluid_gate_*`）、测试投送开关、"前往设置"跳转 | 完全没有模式切换，iOS 侧提醒只有系统 `UILocalNotification`，没有任何常驻/实时展示能力 | 待确认的平台受限项（见裁剪项），其中"展示字段选择"本身不依赖实时投送能力，理论可部分保留 | 若裁剪"实时投送"，建议仍评估是否值得单独保留一个"通知文案字段选择"的轻量设置 | `ReminderScreen.kt` | — |
| R6 | 假日提醒细分规则：法定节假日 / 调休假日 / 调休补班 / 普通周末，各自独立开关 + 高级入口（`reminder_date_rules_*`），`AppPrefs.kt` 对应 `KEY_HOLIDAY_REMINDER_RULES_ENABLED` 等 4 个开关键 | `SLNotificationScheduler rescheduleAll` 只有一处粗粒度判断：`kindForDateString == Holiday && holidayGreyHoliday` 则跳过当天提醒，没有任何按节假日类型区分的开关，也没有对"调休补班日"要不要正常提醒的单独控制 | **P0 完全缺失** | 在 `SLAppPrefs` 增加 4 个布尔属性，`rescheduleAll` 按 `SLHolidayManager` 返回的 `SLHolidayKind` 做细分判断 | `ReminderScreen.kt`, `SLAppPrefs.h/.m`, `SLNotificationScheduler.m`, `SLHolidayManager.h` | — |
| R7 | 提醒可靠性诊断：`reminder_reliability_ready/missing/unknown/not_applicable`，权限引导、兼容性测试、小组件可选提示 | 无 | P2（多为安卓省电策略相关的说明性 UI，iOS 无 Doze 机制，价值有限） | 如需保留，仅需做一个"通知权限状态"只读提示行 | `ReminderScreen.kt` | — |
| R8 | `TableReminderScreen.kt`：独立总览页，可一次性查看/切换"哪些课表参与提醒" | 无总览页；只能在 `SLTableEditViewController` 逐个课表进入编辑页切换该表的 `reminderEnabled` 开关 | P1 完全缺失（总览能力） | 新增一个列出所有课表 + 开关的列表页，复用 `SLDatabase allTimeTables` | `TableReminderScreen.kt`, `SLManagementViewControllers.m: SLTableEditViewController` | — |
| R9 | 发送测试通知 | 已实现（`sendTestNotification`） | 无差距 | — | — | — |

## 7. 全部课表 / 课表编辑 — `AllTablesScreen.kt`, `EditTableScreen.kt` ↔ `SLAllTablesViewController` / `SLTableEditViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| T1 | 复制课表（`all_tables_duplicate` 图标按钮 + `CopyNameDialog` 命名对话框，含该课表全部课程一起复制） | 无复制功能；只能新建空课表或编辑现有课表 | P1 完全缺失 | 新增一个"复制"按钮：复制 `SLTimeTable` 字段 + 其 `coursesForTableId` 全量课程，弹一个命名 `UIAlertView`（可带可编辑文本框） | `AllTablesScreen.kt`, `SLManagementViewControllers.m: SLAllTablesViewController` | — |
| T2 | `update_from_jw`（教务更新） | 已按用户要求排除 | 不计入缺口（范围排除） | — | — | — |
| T3 | 课表基本信息编辑（名称/开学日期/总周数/每天节数/是否参与提醒）+ 绑定作息表 + 一键生成智慧节次 | 已全部实现，字段一一对应 | 无差距 | — | — | — |
| T4 | 校验错误提示（`edit_table_validation_error`/`edit_table_max_week_error`） | 保存逻辑用 `MAX(1, ...)` 静默夹紧非法值，没有向用户展示任何错误提示 | P2 行为偏差 | 保存前校验并弹 `UIAlertView` 说明被纠正的字段 | `EditTableScreen.kt`, `SLManagementViewControllers.m: saveTapped` | — |
| T5 | 删除确认二次对话（`edit_table_delete_confirm`） | `SLAllTablesViewController` 的滑动删除直接执行，没有二次确认 | P2 | 删除前弹确认对话框 | `AllTablesScreen.kt`, `SLManagementViewControllers.m: commitEditingStyle:` | — |

## 8. 作息时间表 — `PeriodTablesScreen.kt`, `PeriodTableEditScreen.kt`, `PeriodHeaderSettingsScreen.kt` ↔ `SLPeriodTablesViewController` / `SLPeriodTableEditViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| PT1 | 单节次（slot）起止时间的新增/编辑/删除，带校验与保存前预览确认（`period_table_preview_confirm`） | `SLPeriodTableEditViewController` 对 `self.slots` 的每一行只在 `cellForRowAtIndexPath` 里**只读展示**（`nt.start`/`nt.end`），全文没有任何 `didSelectRowAtIndexPath`、没有新增/删除 slot 的按钮——用户唯一能填充 slot 的方式是依赖课表侧"一键生成智慧节次"或导入时带来的 `timeJson`，自建/手改作息表的节次表实际不可用 | **P0 完全缺失** | 加一个"+"新增 slot（起止时间用 `UIDatePicker`）、行内点击编辑、滑动删除，保存时按 node 顺序重排 | `PeriodTableEditScreen.kt`, `SLManagementViewControllers.m: SLPeriodTableEditViewController` | 已全文确认 `SLManagementViewControllers.m` 无遗漏的交互方法，可直接判定 |
| PT2 | 复制作息表（`period_table_copy` + 命名对话框） | 无 | P1 完全缺失 | 同 T1 思路 | `PeriodTablesScreen.kt`/`PeriodTableEditScreen.kt`, `SLPeriodTablesViewController` | — |
| PT3 | 分享作息表：JSON 格式 + 原生格式两种，走系统分享面板（`period_table_share_*`） | 无 | P1 完全缺失 | 复用 `SLScheduleExporter` 的现有导出函数族，对单个 `SLPeriodTable` 做序列化后走 `UIActivityViewController` | `PeriodTableEditScreen.kt`, `SLImportExportViewControllers.m` | — |
| PT4 | 节次表头样式设置（`PeriodHeaderSettingsScreen.kt`：布局 legacy/三行、数字样式、时间对齐、是否隐藏时间、"显示×"等） | 本次审计未在 iOS 侧定位到对应的独立设置页；`SLAppPrefs` 中虽有 `periodHeaderStyle`/`periodHeaderHideTime` 属性，但未在已读取的任何 `.m` 文件中发现消费或暴露这些属性的 UI | P1 部分实现/待确认 | 新建节次表头样式设置页，复用已存在的 `SLAppPrefs` 属性 | `PeriodHeaderSettingsScreen.kt`, `SLAppPrefs.h/.m` | **需要验证**：本次指定读取文件清单未包含渲染课表网格的视图代码（节次表头的渲染发生在课表主视图，不在本次 mine 路线范围内），`periodHeaderStyle` 等属性是否已在那里被消费、只是没有设置入口，需要在下一轮结合 `SLScheduleViewController.m` 一并核实 |

## 9. 课程列表 — `CourseListScreen.kt` ↔ `SLCourseListViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| C1 | 按课程名分组展示：同名课程合并为一张卡片，内部以多行列出各自的排课安排（`groupCoursesForList`） | 按"门课的每一次排课记录"逐条平铺展示，不做同名合并 | P2 仅视觉/信息密度差异（底层数据与可进入的详情一致，只是列表呈现粒度不同） | 如需对齐，可在 `applyFilter:` 之后按 `courseName` 分组、在 cell 内再嵌一层子行 | `CourseListScreen.kt`, `SLManagementViewControllers.m: SLCourseListViewController` | — |
| C2 | 搜索（按课程名/教师/教室） | 已实现（`UISearchBar` + 大小写不敏感的 `rangeOfString:` 过滤） | 无差距 | — | — | — |
| C3 | 空状态提示（`course_list_empty`） | 无专门空状态视图，列表为空时只是空白 | P2 | 加一个空态 `UILabel` | `CourseListScreen.kt`, `SLCourseListViewController` | — |

## 10. 导出与分享 — `ExportScreen.kt` ↔ `SLImportExportViewControllers.m: SLExportViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| E1 | 5 种核心导出格式：原生 `#sleepy-v1`、WakeUp JSON、分享文本、ICS、CSV | 已完整实现同样 5 种（标题/副标题文案基本一一对应），走系统 `UIActivityViewController` | 无实质差距 | — | — | — |
| E2 | 多课表时可选择要导出哪一张（`export_pick_table`、`export_no_table`、`export_current_table_badge`） | `SLExportViewController` 固定使用 `[[SLDatabase shared] defaultTimeTable]`，没有选表入口；若没有课表也没有看到 `export_no_table` 对应的空态提示 | P1 完全缺失 | 顶部加一个课表选择行（复用 `SLAllTablesViewController` 的选择交互） | `ExportScreen.kt`, `SLImportExportViewControllers.m:173-218` | — |
| E3 | 导出起始日期覆盖（`export_start_date`） | 无 | P2 | 加一个日期行，传入导出函数作为起算日期参数 | `ExportScreen.kt`, `SLImportExportViewControllers.m` | — |
| E4 | 作息表专属导出：`period_table_share_json/native`、`period_tables_title`、`period_table_nodes_count` | 无；iOS 的导出只针对整张课表，不支持单独导出一张作息时间表 | P1 完全缺失（与 8.PT3 为同一需求的两种入口，建议合并实现） | 见 P3 | `ExportScreen.kt`, `SLImportExportViewControllers.m` | — |
| E5 | 网页链接分享（`export_web_link_title/subtitle`） | 无 | 服务依赖型裁剪项（见裁剪项） | — | `ExportScreen.kt` | **需要验证**：是否依赖安卓侧自建的分享托管后端；若是公共第三方服务（如直接生成的 Gist/Paste 链接）则有可能在 iOS 侧用同一后端接口复刻，而非纯客户端功能缺口 |
| E6 | 小爱同学格式（`export_xiaoai_title/subtitle`） | 无 | 生态限定裁剪项（见裁剪项） | — | `ExportScreen.kt` | — |

## 11. 日历导入（写入系统日历） — `CalendarImportDialog.kt` ↔ `SLSystemCalendarManager.m` / `SLMineViewController.navRowTapped case 104`

这是第二大缺口：Android 侧是一套 27 个字符串资源支撑的完整配置型对话流程；iOS 侧是"我的"页里一个点一下就直接全量同步、只弹一个结果提示框的单步操作。Service 层本身能力尚可（已实现增量清理旧事件 `syncTable:` 与独立的 `removeSyncedEventsForTable:`），缺口集中在 UI。

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| I1 | 范围选择：本周/本月/整学期（`calendar_range_week/month/semester`） | 固定导出当前课表整学期全部排课（`for (w = c.startWeek; w <= c.endWeek; w++)`），无范围选项 | **P0 完全缺失** | 加一个范围分段控件，限制 `w` 的遍历区间 | `CalendarImportDialog.kt`, `SLSystemCalendarManager.m: syncTable:` | — |
| I2 | 目标日历选择（`calendar_choose_target`/`calendar_target_label`/`calendar_no_writable_calendar`） | 固定用 `[store defaultCalendarForNewEvents]`，不提供选择，也没有处理"没有可写日历"的情况 | P1 完全缺失 | 用 `EKCalendarChooser`（iOS 6 起可用）或自建列表选择 `store.calendars`，并处理空列表态 | 同上 | — |
| I3 | 是否应用调休（`calendar_apply_transfers`） | 未读取到任何调休处理逻辑；`syncTable:` 的日期计算只用 `[SLDateUtils dateForWeek:dayOfWeek:startDate:]`，没有查询 `SLHolidayManager` 的调休覆盖 | P1 完全缺失（可能导致调休周的上课日被错误写入原星期而非调整后的日期） | 同步前按 `SLHolidayManager kindForDateString:` 做调休日替换 | `CalendarImportDialog.kt`, `SLSystemCalendarManager.m` | — |
| I4 | 提醒配置：提前 N 分钟（`calendar_minutes_before`）、首节特别提醒及其范围（`calendar_first_period_alarm`/`calendar_first_period_scope`） | `EKEvent` 创建时完全没有设置 `alarms`，写入系统日历的事件不带任何提醒 | **P0 完全缺失** | `[ev addAlarm:[EKAlarm alarmWithRelativeOffset:...]]`，按用户设置的提前分钟数和"是否只给第一节加强提醒"的规则 | `CalendarImportDialog.kt`, `SLSystemCalendarManager.m: syncTable:` | — |
| I5 | 预览（`calendar_preview_action`）与二次/三次确认（`calendar_confirm_import`/`calendar_final_confirm_title`/`calendar_second_confirm_warning`/`calendar_final_import_action`） | `navRowTapped case 104` 直接调用 `syncTable:completion:`，中间没有任何预览或确认步骤 | P1 完全缺失 | 同步前先弹列表预览 + 至少一次确认对话框 | `SLSettingsViewControllers.m:1370-1380` | — |
| I6 | 删除已导入事件（`calendar_delete_action`/`calendar_delete_confirm_title`） | Service 层 `removeSyncedEventsForTable:` 已经实现并可用，但全局搜索未发现任何 UI 调用点 | P1（实现成本低，纯 UI 缺失） | 在"我的"页同步行旁或结果提示框内加一个"撤销/删除同步"入口，直接调用现有方法 | `SLMineViewController` / `SLSystemCalendarManager.h` | — |
| I7 | 标记提示：预览列表中对有提醒/调休的行做标记（`calendar_alarm_mark`/`calendar_transfer_mark`） | 无预览列表，该项随 I5 一起缺失 | 并入 I5 | — | — | — |

## 12. 备份与恢复 — `BackupScreen.kt` / `WebDavBackupControls.kt` ↔ `SLImportExportViewControllers.m: SLWebDAVViewController`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| B1 | 本机（非 WebDAV）备份：`settings_backup_create`/`settings_backup_restore`，用 `ActivityResultContracts.CreateDocument("application/zip")` 导出到用户选择的任意位置，`OpenDocument()` 从任意位置恢复，全程不需要配置任何服务器 | iOS 的"备份与恢复"页（`SLWebDAVViewController`）**完全绑定 WebDAV**：没有配置服务器地址/账号密码就无法创建或恢复任何完整备份；唯一不依赖服务器的路径是导出页的单项格式导出（无法还原整机状态）和导入页的文本解析导入（同样无法还原设置/多课表/作息表全集） | **P0 完全缺失**（可用性底线问题：没有私有 WebDAV 服务器的用户在 iOS 上事实上无法做全量备份） | 在"备份与恢复"页增加一个不依赖网络的分支：导出走 `UIDocumentInteractionController`/邮件附件/`UIActivityViewController` 分享一个本地打包的归档文件；恢复走选择一个本地文件（iOS 6/7 没有 `UIDocumentPickerViewController`，需用「从邮件/其他 App 用`Open In...`传入」或内置简单文件浏览作为替代方案） | `BackupScreen.kt:123-219`, `SLImportExportViewControllers.m:295-430` | 需确认 iOS 6/7 实际可用的文件选取 API 边界（`UIDocumentPickerViewController` 是 iOS 8+），这是本项里唯一的平台能力限制点，但"创建一个可分享的本地归档文件"本身在 iOS 6/7 完全可行，不构成整体裁剪理由 |
| B2 | 导入合并（`settings_migration_import_merge`）/覆盖（`settings_migration_import_overwrite`）二选一，作用对象是整机备份归档 | iOS `SLImportViewController` 的三选一（新建课表并导入/覆盖当前课表/追加到当前课表）作用对象是单次解析出的一张课表文本，语义范围更小，不是整机归档的合并/覆盖 | P1 行为偏差 | 待 B1 的本机归档备份实现后，为归档恢复单独提供合并/覆盖二选一（而不是复用课表级三选一） | `BackupScreen.kt`, `SLImportExportViewControllers.m:16-172` | — |
| B3 | WebDAV 配置/测试连接/上传完整备份/云端列举并恢复/忘记配置 | 已完整实现，字段（服务器/目录/用户名/密码）与动作一一对应 | 无实质差距 | — | — | — |

## 13. 关于 — `AboutScreen.kt` ↔ `SLAboutViewController` + 更新横幅/检查/下载/安装/Toast

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| AB1 | QQ 群号展示 + 一键复制（`about_qq_title/number/copy_action/copied/no_qq`） | 无 QQ 群相关内容（有 GitHub Issue + 邮件两种反馈渠道） | P2（社区渠道类，非功能性） | 加一行只读文本 + 复制按钮（`UIPasteboard`） | `AboutScreen.kt`, `SLSettingsViewControllers.m:564-686` | — |
| AB2 | 调试解锁入口（`debug_unlock_active`/`debug_unlock_stop`） | 无 | P2（可裁剪：面向用户的构建通常不需要暴露调试入口） | — | `AboutScreen.kt` | — |
| AB3 | 无邮件客户端兜底提示（`about_feedback_no_mail_app`） | `openURL:` 对 `mailto:` 失败时静默无任何提示 | P2 | 用 `[[UIApplication sharedApplication] canOpenURL:]` 预判，失败则弹提示 | `SLSettingsViewControllers.m: didSelectRowAtIndexPath section==2` | — |
| AB4 | 版本详情/自动检查更新开关/反馈/作者/开源地址/隐私政策/开源声明 | 已全部一一对应实现，且更新横幅、下载进度、安装引导、镜像域名回退、关闭自动检查后清理缓存等逻辑均完整 | 无实质差距 | — | — | — |

## 14. 更新说明 — `UpdateChangelogDialog.kt` ↔ `SLUpdateDialogViewController.m` / `SLUpdateInfo.h` / `SLUpdateManager.h` / `SLUpdateNotifier.h`

| # | Android 行为 | iOS 当前行为 | 等级 | iOS6 可行实现 | 涉及文件 | 建议验证 |
|---|---|---|---|---|---|---|
| U1 | 四态：取消/下载/安装中/重试 | 四态（`SLUpdateDialogStateAvailable/Downloading/Installing/Failed`）完整覆盖，含进度条、失败重试、下载取消、Markdown changelog 渲染、镜像域名与直连互相回退、系统"打开方式"签装安装引导 | 无实质差距 | — | — | 本次未逐条比对 `SLMarkdownBlocks` 支持的 Markdown 语法子集是否与安卓 changelog 渲染规则完全一致，建议下一轮单独核对 Markdown 语法覆盖面 |

---

## 实施顺序（按依赖排序）

1. **节假日覆盖记录 CRUD（H1）** — 数据模型已就位，纯 UI 工作；后续「假日提醒规则细分（R6）」「调休配对（H4）」都依赖这里先把假日数据管理打通。
2. **提醒时间/分钟数可编辑 UI（R1）** — 当前连已存在开关的参数都无法修改，是用户可感知的最严重缺陷；做出来的时间选择器组件会被第 3、6 步复用。
3. **日历同步的范围/目标日历/调休应用/提醒配置/预览确认/删除入口（I1–I7）** — Service 层已完成大半，主要是 UI 工作，复用第 2 步的时间选择器。
4. **作息时间表单节次编辑（PT1）** — 否则"自建/自定义作息表"这个核心功能对用户来说形同只读展示。
5. **本机（非 WebDAV）备份创建/恢复（B1）** — 解决"没有私有 WebDAV 服务器=完全无法备份"的可用性底线问题，优先级高于后续锦上添花类功能。
6. **提醒的「次日提醒」「当天子开关」「假日提醒规则细分」（R2/R3/R6）** — 复用第 2 步做好的时间选择器与现有 master/daily 结构，且 R6 依赖第 1 步的假日数据。
7. **课程配色三态选择器 + 预览 + 重新计算 + 单课程颜色选择器（A1–A4）** — 外观相关，优先级低于上面数据可用性/核心功能问题。
8. **自定义主题「种子生成/随机」两种创建模式 + 补三级色相滑块（A8/A9）**。
9. **便利类操作补齐**：全部课表「复制」（T1）、作息表「复制/分享」（PT2/PT3，与导出页 E4 合并实现）。
10. **导出页收尾**：多课表选择（E2）、起始日期覆盖（E3）。
11. **关于页收尾**：QQ 群（AB1）、无邮件客户端兜底提示（AB3）；调试解锁（AB2）视产品决策决定是否需要。
12. **节次表头样式设置页（P4）** — 需先结合 `SLScheduleViewController.m` 确认 `periodHeaderStyle` 等属性的实际消费点，再决定是否需要新建设置入口。

## 可裁剪项（仅平台不可用，而非偷懒）

- **UI 风格三态选择器（classic/liquid_glass/experimental，A5）**：Liquid Glass 是 iOS 16+ 视觉语言，iOS 6/7 UIKit 无法复刻；`PARITY-GAPS.md` 已记录为既定平台差异。
- **高刷新率开关（G4）**：iOS 6/7 没有可变刷新率 / `preferredDisplayModeId` 对应 API。
- **提醒「流体/灵动」展示模式的实时投送部分（R5 的测试投送/权限兜底引导/常驻展示）**：iOS 6/7 无 Live Activity / 灵动岛等价能力；但其中「展示字段选择（姓名/时间/教室/倒计时）」本身不依赖实时投送，建议与实时投送部分拆开单独评估是否保留为静态通知文案的字段配置。
- **导出页「网页链接分享」（E5）**：依赖后端托管服务生成可访问链接，是服务端基础设施问题而非 iOS 6/7 客户端能力问题，建议与客户端实现分离评估。
- **导出页「小爱同学格式」（E6）**：绑定小米语音生态私有协议，与 iOS 平台无关，属生态排除项，建议直接不做。

## 需要验证但本次未能确认的项（不计入已判定的缺口等级，按「待验证」单独列出，避免编造未读行为）

- **R4 上课自动勿扰**：未读取安卓 `KEY_CLASS_DND_ENABLED` 的具体消费端代码，无法确认其依赖的系统 API 在 iOS 6/7 是否有等价物。
- **H3 节假日远程数据源**：未读取安卓假日数据源的 Repository/网络请求实现文件（不在本次指定清单内），无法确认是否真的是网络拉取还是同样的内置表。
- **P4 节次表头样式**：`SLAppPrefs` 已有对应属性，但其消费点可能在课表主视图渲染代码（`SLScheduleViewController.m`），不在本次 mine 路线读取范围内，需要下一轮结合该文件确认。
- **E5 网页链接分享**：未确认该功能依赖的是安卓自建托管服务还是可被 iOS 复用的公共接口。
- **A1/A8 配色与主题派生算法**：未读取 `SLCourseColorUtil.kt`（安卓侧）的"跟随主题"取色算法与"从种子色派生整套主题"的具体公式，等价实现前需要补读该文件。

---

**缺口计数**（按等级，仅统计上表中已给出明确等级判定的项；「平台受限/生态限定」裁剪项与「待验证」未判定项不计入，单独列出）：

- **P0（完全缺失 / 严重行为偏差，直接影响核心可用性）：9 项**
  H1（假日覆盖记录CRUD）、H4（调休配对与孤立检测）、R1（提醒时间/分钟数不可编辑）、R2（次日提醒缺失）、R6（假日提醒规则细分缺失）、PT1（作息单节次编辑缺失）、I1（日历同步范围选择缺失）、I4（日历同步提醒/闹钟缺失）、B1（本机非WebDAV备份完全不可用）
- **P1（部分实现 / 功能性缺失，不直接阻断核心可用性）：20 项**
  A1、A3、A4、A8、A9、H2、H3、R3、R8、T1、PT2、PT3、PT4、E2、E4、I2、I3、I5、I6、B2
- **P2（仅视觉 / 次要体验缺口）：17 项**
  M1、M3、A2、A6、A10、A11、D2、G3、R7、T4、T5、C1、C3、E3、AB1、AB2、AB3

**合计已判定缺口：46 项**（P0 9 + P1 20 + P2 17）

**平台/生态受限裁剪项（已排除在上述计数之外，非偷懒遗漏）：5 项**
A5（UI风格三态/Liquid Glass）、G4（高刷新率）、R5（提醒"流体"实时投送部分）、E5（网页链接分享，依赖后端托管）、E6（小爱同学格式，绑定小米生态）

**待进一步验证后才能定级（已排除在上述计数之外）：1 项**
R4（上课自动勿扰，未读取其系统 API 依赖，无法判断是否平台受限）

另有 5 项已判定缺口（A1、A8、H3、E5 的服务依赖性质、PT4 的消费点）附带了具体的「建议验证」说明，建议在实现前按文中标注的文件/问题做最后确认，而非直接按本清单动手实现。

---

## 排除范围内的组件（按任务要求读取但不构成独立缺口条目）

- `SettingsCards.kt` / `SettingsLayout.kt`：纯布局/样式基础组件，不含用户可感知的独立字符串资源，其视觉差异已体现在各页面「仅视觉」类条目中，不单独立项。
- `ShareScheduleSheet.kt`：是导出分享入口的另一种呈现（底部弹层 vs 独立页面），字符串资源与 `ExportScreen.kt` 高度重叠（`export_json/ics/share/web_link/native_*`），已并入第 10 节「导出与分享」统一评估，不重复计数。
- `WidgetSettingsScreen.kt`：按用户要求明确排除（小组件设置）。
- 教务（jw）导入：按用户要求明确排除；`AppPrefs.kt` 中 `KEY_RECENT_JW_SCHOOLS` 等相关键值已读取但未纳入对比。
- `EditTableDraftSavers.kt`：仅为 Compose 状态持久化的 Saver 辅助函数，无独立 UI 字符串，不构成独立页面级条目。
- `PendingPolicyBanner.kt` / `ScheduleConflictBottomSheet.kt`：从命名与目录位置看是课表（Schedule）主视图的共享组件，不是「我的」路线下的设置页面，本次按 mine 路线范围未展开比对；如需完整覆盖建议并入 Schedule 路线审计。

报告路径：`/Users/lingion_k/sleepy-ios7/reports/gap-mine.md`
