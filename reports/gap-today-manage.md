# Sleepy Android → iOS6 今日页 / 管理页 差距审计

- Android 权威源码: `/Users/lingion_k/sleepy` @ `ce4944a5d0db859e5ed2076feda741eae4e032dd`
- iOS 目标工程: `/Users/lingion_k/sleepy-ios7`(最低 iOS 6, Objective-C, ARC disabled)
- 审计范围: 今天页(Today tab)、管理页(Manage tab 落地页)、承载两者的主 Tab 导航与相关启动偏好
- 明确排除: 小组件(widget)、教务系统导入(JW import)
- 产出: 纯清单,未修改任何代码
- 方法: 逐文件通读下列源码,未读到的行为不编造

**已读 Android 源码**
- `app/src/main/java/com/lingion/sleepy/ui/screen/today/TodayScreen.kt`
- `app/src/main/java/com/lingion/sleepy/ui/screen/today/DailyAgendaActivity.kt`
- `app/src/main/java/com/lingion/sleepy/ui/screen/today/DailyAgendaRoute.kt`
- `app/src/main/java/com/lingion/sleepy/ui/screen/manage/ManagementPage.kt`
- `app/src/main/java/com/lingion/sleepy/ui/nav/SleepyNavHost.kt`(today/manage/main tab 相关段, 含 `MainRoute`/`RightHalfContent`)
- `app/src/main/java/com/lingion/sleepy/MainActivity.kt`(`MainTabs`/`Tab` 枚举, `SleepyNavHost` 调用处涉及的部分)
- `app/src/main/java/com/lingion/sleepy/util/DateUtils.kt`
- `app/src/main/java/com/lingion/sleepy/util/WeekDisplayResolver.kt`
- `app/src/main/java/com/lingion/sleepy/util/EffectivePeriodResolver.kt`
- `app/src/main/java/com/lingion/sleepy/util/CourseDisplayUtil.kt`
- `app/src/main/res/values/strings.xml`、`values-en/strings.xml`(用于核对文案差异的零星查证)

**已读 iOS 源码**
- `src/ui/SLScheduleViewController.h/.m`(含 `SLTodayViewController` 实现)
- `src/ui/SLManagementViewControllers.h/.m`
- `src/ui/SLSettingsViewControllers.h/.m`(含 `SLManagePageViewController`/`SLMineViewController`)
- `src/ui/SLPillTabBarController.h/.m`
- `src/ui/SLCardUI.m`
- `src/util/SLDateUtils.h/.m`
- `src/util/SLHolidayManager.h/.m`
- `src/util/SLConflictLayoutEngine.h/.m`
- `src/util/SLAppPrefs.h/.m`
- `src/util/SLCourseColorUtil.h/.m`(仅取色相关方法签名)
- `src/util/SLIcons.m`
- `src/model/SLModels.h/.m`(仅 alias/课程字段)
- `src/db/SLDatabase.h/.m`(仅 `coursesForTableId:*` 系列)
- `src/SLAppDelegate.m`

---

## 一、今天页(Today)

### T1. 节假日/调休补班查课逻辑 —— 完全缺失
- **Android 行为**: `WeekDisplayResolver` 与 `TodayScreen.courseDateFor` 通过 `HolidayRangeOps.HolidayTransferOps.coursesForDate(date, startDate, maxWeek, courses, transfers)` 按 `HolidayTransferEntry(sourceDate, targetDate)` 做"调休反向查课": 法定节假日当天查不到课, 被调去上课的补班日会查到源日期那天原本的课表(issue#44 注释原文: "补班日=sourceDate 的课, 放假日=无课")。
- **iOS 当前行为**: `SLDatabase coursesForTableId:date:startDate:` 只用 `[SLDateUtils dayOfWeekForDate:date]` + `matchesWeek:` 按真实星期匹配, 未读取 `SLHolidayManager kindForDateString:`/`[SLAppPrefs shared].holidayOverridesJson`。法定节假日当天仍按原星期显示课程; 调休补班日(通常是周末)不会出现任何被调来的课程, `SLTodayViewController.reloadToday` 对此结果不作二次处理。
- **分类**: 完全缺失
- **差距等级**: P0(直接导致节假日/调休期间今日页信息错误)
- **iOS6 可行实现**: 在 `coursesForTableId:date:startDate:` 查课前先调用 `[SLHolidayManager kindForDateString:dateStr]`; `SLHolidayKindHoliday` 直接返回空数组; `SLHolidayKindWorkdayMakeup` 需要知道"这天补的是哪一天"——当前 `holidayOverridesJson` 的记录结构只有 `date`+`type`, 没有配对日期, 需要扩展一个 `pairedDate` 字段(或新增一张调休表), 查到后改用 `pairedDate` 对应的星期取课而不是 `date` 本身的星期。不需要新依赖, 纯 `NSJSONSerialization` + `SLDateUtils` 即可实现。
- **涉及文件**: `src/db/SLDatabase.m`(`coursesForTableId:date:startDate:`), `src/util/SLHolidayManager.h/.m`, `src/util/SLAppPrefs.h/.m`(`holidayOverridesJson` 结构扩展), `src/ui/SLSettingsViewControllers.m`(手动覆盖记录的编辑 UI, 如需要暴露 pairedDate 输入)。
- **建议验证**: 在 `holidayOverridesJson` 手填一条 `workday` 记录并指定配对日期为国庆后某个周日, 断言该周日 Today 页显示被调来源工作日的课程; 再手填一条 `holiday` 记录到学期内某个工作日, 断言当天 Today 显示"无课"。

### T2. 无课表时今日页整页空白 —— 完全缺失
- **Android 行为**: `state.currentTable == null` 时 `TodayScreen`/`CompactTodayPane` 仍渲染 `TodayHeader`(用 fallback 周数与 `IN_RANGE` 语义)+ `EmptyToday` 卡片, 文案走 `schedule_no_course_today`/`today_no_course`。
- **iOS 当前行为**: `SLTodayViewController.reloadToday` 先清空 `scrollView` 的全部子视图, 再判断 `if (!self.activeTable) return;` —— 无课表时整页只剩背景色, 没有标题、没有提示语、没有任何可操作入口。
- **分类**: 完全缺失
- **差距等级**: P0(新用户首次打开 App 或清空课表后, 今日页看起来像白屏/异常)
- **iOS6 可行实现**: 在 `return` 之前插入与"今天没有课程"同款的 `SLCardUI cardWithFrame:` 空态卡片, 文案参考管理页 `manage_no_table`/`manage_no_table_hint` 对应中文("暂无课表"/"点击「管理」添加课表"), 可选加一个跳到管理 Tab 的按钮。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`SLTodayViewController.reloadToday`)。
- **建议验证**: 清空数据库课表数据后进入"今天" Tab, 确认不再是空白页。

### T3. 学期未开始/已结束的文案提示 —— 部分实现(工具函数已移植, UI 未接)
- **Android 行为**: `DateUtils.semesterStatus` 驱动 `TodayHeader` 的"学期未开始"/"学期已结束"状态 chip, 以及 `EmptyToday` 对应的 `today_semester_out_hint` 说明文案, 区别于单纯"今天没课"。
- **iOS 当前行为**: `SLDateUtils` 已有完全对应的 `semesterStatusForStartDate:maxWeek:today:`(`SLSemesterStatusBeforeStart/InRange/AfterEnd`), 且 `SLDatabase coursesForTableId:date:startDate:` 内部已经在用它判断是否按星期匹配课程; 但 `SLTodayViewController.reloadToday` 从未读取这个状态向用户展示文案——学期外的日期课程列表自然为空, 界面上只会落到和"今天真的没课"完全相同的"今天没有课程，好好休息", 掩盖了"学期还没开始/已经结束"这一更准确的原因。
- **分类**: 部分实现
- **差距等级**: P1
- **iOS6 可行实现**: `reloadToday` 里额外调用一次 `[SLDateUtils semesterStatusForStartDate:self.activeTable.startDate maxWeek:self.activeTable.maxWeek today:now]`, 学期外时把空态文案替换为"学期未开始"/"学期已结束", 可以直接复用现有 `hdrCard` 的 `subLbl` 位置追加状态词, 不需要新控件。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`reloadToday`); `src/util/SLDateUtils.h/.m` 只读, 已够用。
- **建议验证**: 把当前课表 `startDate` 改成未来日期, 确认 Today 页文案变为"学期未开始"而不是"今天没有课程"。

### T4. "最近有课的一天"自动跳转 —— 完全缺失(偏好位已搭好, 算法与 UI 均未落地)
- **Android 行为**: `WeekDisplayResolver.resolve` 在"今天无课"或(按 `AppPrefs.nearestBusyDayTrigger` = `AFTER_CLASSES`)"今天课已全部结束"时, 自动把 Today 页展示日期切到今天之后最近一个仍有课的日期, 并在 `TodayHeader` 提供"最近有课的一天 M月D日"提示 chip 与"回到今天"/"查看最近有课日"两个互斥切换按钮。
- **iOS 当前行为**: `SLAppPrefs` 已声明 `nearestBusyDay`/`nearestBusyDayTrigger`/`nearestBusyDaySchedule`/`nearestBusyDayToday` 四个开关(均带默认值), 但在 `src/` 全仓库范围内(含 `SLScheduleViewController.m`)再无一处读取这几个属性——开关形同虚设, `SLTodayViewController` 永远只会展示自然意义上的"今天", 不存在任何跳转或切换 UI。
- **分类**: 完全缺失
- **差距等级**: P0
- **iOS6 可行实现**: 在 `reloadToday` 里移植 `WeekDisplayResolver` 的核心判定(今天课程是否已结束/是否为空 → 从明天起按天遍历直到遇到有课的一天, 遍历上限为学期末周), 纯 `NSDate` 运算即可, 不需要新依赖; 结果驱动 `hdrCard` 追加提示文案与一个本地 `BOOL` 控制的"回到今天"按钮(不需要跨进程持久化, Android 侧也是会话内状态)。需要先完成 T1(调休补课), 否则"是否有课"的判断在调休场景下本身就不准。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`SLTodayViewController.reloadToday`); `src/util/SLAppPrefs.h/.m`(只读开关); `src/util/SLDateUtils.m`(可选新增"按天前进找最近有课日"的辅助方法)。
- **建议验证**: 制造"今天课已全部上完/今天全空"的场景打开 Today, 确认出现最近有课日提示且"回到今天"可来回切换。

### T5. 同日时段重叠课程的并排分栏渲染 —— 部分实现(引擎已有, 未在 Today 复用)
- **Android 行为**: `TodayScreen`/`CompactTodayPane` 用与周视图相同的 `laneRows`/`laneCount` 引擎, 把同一天时间重叠的课程并排分栏显示(列间细竖线分隔), 无冲突时整行铺满单卡片。
- **iOS 当前行为**: `SLConflictLayoutEngine.clustersForCourses:` 已存在, 且已在 `SLScheduleViewController` 的周/网格视图中使用(`self.weekCourses` → `self.clusters`, 第 221 行), 但 `SLTodayViewController.reloadToday` 从未调用它——两节同日时间重叠的课程只是按顺序各占一整行堆叠显示, 界面上完全看不出它们时间冲突。
- **分类**: 部分实现
- **差距等级**: P1
- **iOS6 可行实现**: `reloadToday` 对 `todayCourses`/`tomorrowCourses` 分别调用 `[SLConflictLayoutEngine clustersForCourses:]`, 对 `cluster.courses.count > 1` 的簇把卡片宽度按列数等分并排放置(复用 `cardForCourse` 现有的几何计算, 只需把 `frame.size.width` 改成按列宽传入), 不需要新文件。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`reloadToday`, `cardForCourse`); `src/util/SLConflictLayoutEngine.h` 只读。
- **建议验证**: 手动造两条同日时段重叠的课程, 确认 Today 页并排显示而不是简单堆叠导致语义丢失。

### T6. "无色模式"课程配色偏好在 Today 被忽略 —— 行为偏差
- **Android 行为**: `TodayCourseCard` 经 `CourseColorUtil.pickCourseColorComposeWithGroupRows` 读取 `AppPrefs.isCourseColorless(context)`, 打开"无色模式"后今日页课程色条与周视图一致变为中性色。
- **iOS 当前行为**: 网格视图正确读取偏好(`SLScheduleViewController.m:395` 传入 `prefs.courseColorless`), 但今日页 `cardForCourse`(`SLScheduleViewController.m:693`)硬编码 `colorless:NO`, 打开"无色模式"后 Today 页课程色条仍然彩色, 与课表页不一致。
- **分类**: 行为偏差
- **差距等级**: P2
- **iOS6 可行实现**: 把第 693 行 `colorless:NO` 改成 `colorless:[SLAppPrefs shared].courseColorless`, 一行改动。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`cardForCourse`)。
- **建议验证**: 设置页打开"无色模式"后对比 Today 与课表页课程色条是否同时变灰。

### T7. 今日页头部信息呈现方式 —— 仅视觉
- **Android 行为**: `TodayHeader` 用 Material3 大标题 + 两枚彩色 `Stat` 胶囊(学期/周数状态、课程数), 并有"今天/最近有课"状态切换文案与可点按钮。
- **iOS 当前行为**: `hdrCard` 是"左侧日期+副标题(含课表名·周数·节假日名) / 右侧两行数字("N 节\n今日课程")"的三段式卡片, 无彩色胶囊标签样式, 信息来源(周数、课程数、节假日名)基本等价, 只是版式与强调方式不同。
- **分类**: 仅视觉
- **差距等级**: P2(可不改)
- **iOS6 可行实现**(可选): 如需对齐视觉, 可在 `SLCardUI` 新增一个圆角胶囊标签方法替换右侧数字区域, 非必须项。
- **涉及文件**: `src/ui/SLScheduleViewController.m`, `src/ui/SLCardUI.m`。
- **建议验证**: 设计评审确认即可, 非功能性问题不建议单独起验证用例。

### T8. 课程详情呈现范式(底部弹层 vs 整页 push) —— 行为偏差(平台范式差异, 可接受)
- **Android 行为**: 点击课程卡片在当前页内弹出 `CourseDetailSheet` 底部弹层(bottom sheet), 编辑入口在弹层内, 不离开 Today 页的导航上下文。
- **iOS 当前行为**: `todayCourseTapped:` 直接 `pushViewController:` 整页跳转到 `SLCourseDetailViewController`, 产生新的导航栈层级, 返回靠导航栏返回键。
- **分类**: 行为偏差
- **差距等级**: P2
- **iOS6 可行实现**: iOS 6 UIKit 没有原生 modal sheet 控件, 若要还原"底部弹层不离开当前页"需要自绘一个从底部滑出的 `UIView` 容器叠加在当前 VC.view 上(非 `UIViewController` 转场), 实现成本明显高于其收益; 建议维持现有 push 方式, 仅在明确要求对齐时再单独排期, 不纳入本次 today+manage 的必做项。
- **涉及文件**: `src/ui/SLScheduleViewController.m`(`todayCourseTapped:`)。
- **建议验证**: 不建议作为本轮验证项, 仅记录供后续取舍参考。

---

## 二、管理页(Manage)

> 说明: 管理落地页的实际实现类是 `SLManagePageViewController`(`src/ui/SLSettingsViewControllers.m` 第 1082 行起的 "Tab 3" 分区), 不是 `SLManagementViewControllers.m`——后者只包含"全部课表/课表编辑/作息时间表列表/作息时间表编辑/课程列表"等管理页的二级子页面。两个文件均已读取并纳入比对。

### M1. 四个管理入口卡片图标语义错位 —— 仅视觉(但明显误导)
- **Android 行为**: `ManagementPage` 的 `ManageCard` 对每个入口使用语义匹配图标——添加课表→`FileUpload`(上传), 手动添加课程→`Add`(加号), 作息时间表→`Schedule`(时钟), 导出与分享→`Share`(分享箭头)。
- **iOS 当前行为**: `SLManagePageViewController.reloadCards` 把四个入口的图标数组写成 `@[[SLIcons tabManageIcon], [SLIcons tabScheduleIcon], [SLIcons tabTodayIcon], [SLIcons tabMineIcon]]`——直接挪用底部 Tab 图标(齿轮/日历/钟表/人形), 与各卡片自身动作并不对应: "导入/新建课表"用了齿轮图标, "手动添加课程"用了日历图标, "作息时间表"用了钟表图标(凑巧语义相关), "导出与分享"用了人形图标。
- **分类**: 仅视觉, 但语义误导较明显
- **差距等级**: P2
- **iOS6 可行实现**: 复用 `SLIcons.drawIconSize:block:` 的绘制模式(`UIBezierPath` + stroke), 新增 4 个专属图标方法(上传箭头、加号、时钟、分享箭头), 替换 `reloadCards` 里的 `icons` 数组, 不需要新依赖或图片资源。
- **涉及文件**: `src/util/SLIcons.h/.m`(新增方法), `src/ui/SLSettingsViewControllers.m`(`reloadCards` 的 `icons` 数组)。
- **建议验证**: 对照四个入口确认图标与文案语义一一对应。

### M2. 无课表时的引导文案与可点性反馈 —— 部分实现
- **Android 行为**: `ManagementPage` 无课表时"当前课表"卡片展示两行文案——`manage_no_table`("暂无课表") + `manage_no_table_hint`("点击下方「添加课表」导入或创建课表"), 且卡片的编辑点击态被显式禁用(`noRippleClickable(enabled = table != null, ...)`), 视觉上也会反映不可点。
- **iOS 当前行为**: `SLManagePageViewController.reloadCards` 无表时 `name.text` 赋值为"无课表", 但 `info.text` 的三元表达式在无表分支直接给空字符串 `@""`(没有引导文案); `editCurrentTableTapped` 内部用 `if (!self.activeTable) return;` 吞掉点击, 但 `editBtn` 本身仍是可点、无禁用视觉的普通按钮, 用户点了没反应却看不出原因。
- **分类**: 部分实现(标题文案有, 引导语与禁用态视觉缺失)
- **差距等级**: P2
- **iOS6 可行实现**: 把 `info.text` 的无表分支补上引导文案(对应中文"点击下方「导入/新建课表」创建课表"), 并在 `self.activeTable == nil` 时把 `editBtn.enabled = NO` 或 `editBtn.alpha` 降低, 给出可感知的禁用态。
- **涉及文件**: `src/ui/SLSettingsViewControllers.m`(`SLManagePageViewController.reloadCards`)。
- **建议验证**: 清空课表后查看管理页"当前课表"卡片的文案与可点性反馈是否和有表时有明显区分。

---

## 三、跨页 / 主导航与启动偏好

### N1. "今日优先"启动偏好与底栏顺序 —— 完全缺失(字段占位, 功能未落地)
- **Android 行为**: `AppPrefs.getStartView(context) == "today"` 时, `MainActivity`/`SleepyNavHost` 把底栏顺序改成 `[Today, Schedule, Manage, Mine]`(今天提到第一位), App 冷启动默认落在 Today tab, 主页双击返回退出的判定也以 `homeTab` 跟随这个偏好切换; 用户可在设置里切换该偏好。
- **iOS 当前行为**: `SLAppPrefs.startView` 的属性注释写了合法取值包含 `"today"`(`// "grid", "cards", "today"`), 但：① `SLAppDelegate` 的 4 个 tab 顺序硬编码为 `[课表, 今天, 管理, 我的]`, 不读取 `startView`; ② 全仓库搜索不到任何把 `startView` 写成 `"today"` 的入口(唯一的写入点在 `SLScheduleViewController.m:267`, 只会写 `"grid"`/`"cards"`, 对应网格/卡片视图切换, 与 Tab 顺序无关); ③ 设置页(`SLSettingsViewControllers.m`)里没有任何"启动页优先"相关的 UI 入口。`"today"` 这个取值在当前代码里实际不可达。
- **分类**: 完全缺失
- **差距等级**: P1
- **iOS6 可行实现**: 在设置页新增一个"启动优先"选项(写回 `startView = @"today"` / 还原为 `grid`/`cards` 之前的值, 两套语义需要在存储上做区分, 建议拆成独立的 `BOOL todayFirst` 属性而不是复用 `startView` 的字符串, 避免和网格/卡片语义混用); `SLAppDelegate` 里按该偏好调整 4 个 `UINavigationController` 在 `viewControllers` 数组里的顺序(`[nav2, nav1, nav3, nav4]`)以及对应 `tabBarItem.tag`, 并把 `tabBarController.selectedIndex` 设为 0。
- **涉及文件**: `src/ui/SLSettingsViewControllers.m`(新增设置项), `src/util/SLAppPrefs.h/.m`(新增/明确偏好字段), `src/SLAppDelegate.m`(`viewControllers` 顺序与初始 `selectedIndex`)。
- **建议验证**: 打开"今日优先"后重启 App, 确认底栏第一个 tab 与初始选中 tab 均为"今天"; 关闭后确认恢复"课表"在前。

### N2. 作息时间表"组合方案"(EffectivePeriodResolver) —— 完全缺失, 影响 Today 与 Manage 两页
- **Android 行为**: `util/EffectivePeriodResolver` 校验并解析"基础作息表 + 若干条按日期区间生效的组合方案(`publicSchedules`)", 用于节假日调班、考试周等场景下某个日期区间套用不同的上课时间点; 管理页"作息时间表"入口(`onOpenPeriodTables`)下游的编辑/展示依赖这套解析结果, Today 页的 `state.hasPeriodConflict`/`periodValidation` 冲突横幅正是这套校验失败时的提示(与 T5 的"同日课程时间重叠"是两件不同的事: 这里校验的是作息表本身的时段定义是否冲突, T5 是课程占用时段是否重叠)。
- **iOS 当前行为**: 全仓库搜索 `combination`/`publicSchedules`/`effectivePeriod`/"组合"/"方案" 均无匹配; `SLManagementViewControllers.m` 里的 `SLPeriodTablesViewController`/`SLPeriodTableEditViewController` 从类名与头文件声明看只管理单一基础作息时段表, 没有"多条按日期区间生效的差异方案"这一层, 对应的冲突提示横幅在 Today 页也完全不存在。
- **分类**: 完全缺失(含数据模型、解析器、冲突横幅 UI 整条链路)
- **差距等级**: P0, 但体量明显大于本清单其余项(涉及数据模型新增), 建议单独立项排期, 不在"今天/管理页面级修复"这批里直接动手, 这里只记录缺口范围。
- **iOS6 可行实现**: 需要先在 `model/SLModels` 补一个组合方案的数据结构(名称 + 起止日期 + 差异时段列表)并在 `SLDatabase` 加对应存储, 再移植 `EffectivePeriodResolver.validate/resolve` 的校验与解析逻辑(纯 `Foundation` + `NSJSONSerialization` 可实现, 不依赖第三方库), 最后把"校验失败"的结果接到 Today 页的横幅(可以和 T5 新增的分栏渲染逻辑放在同一处一起加, 减少二次改动)。
- **涉及文件**: `src/model/SLModels.h/.m`, `src/db/SLDatabase.h/.m`, `src/util/SLTimeTableUtils.h/.m`(新增或扩展), `src/ui/SLManagementViewControllers.m`(`SLPeriodTablesViewController`/`SLPeriodTableEditViewController`), `src/ui/SLScheduleViewController.m`(Today 横幅)。
- **建议验证**: 暂无法验证(功能未实现); 落地后用一条"国庆后体育课改到下午"的组合方案核对 Today 显示的具体上课时间是否随之切换, 且离开生效日期区间后恢复基础时段。

---

## 四、未发现差距 / 确认一致的点(供交叉核对, 非缺口)

- **课程别名(alias/displayName)**: Android `CourseDisplayUtil` 的文档注释明确alias只在周视图/网格视图的展示场景生效, Today 页本身(`TodayCourseCard`)直接用 `course.courseName`, 并未引入别名; iOS 同样只有 `weekUseAlias`/`gridUseAlias` 两个偏好, Today 页(`cardForCourse`)也直接用 `c.courseName`。两端在"今天页不显示别名"这一点上是一致的, 不构成缺口。
- **管理页四个核心入口的存在性与顺序**: 添加/导入课表、手动添加课程、作息时间表、导出与分享, 两端入口数量、顺序、文案语义(除 M1 图标外)基本一致。
- **底部 Tab 的悬浮 Dock / 贴底两种形态开关**(`navDock`): Android `PillNavigationBar(dock=...)` 与 iOS `SLPillTabBarController.bottomBarInset`/`applyThemeAndLayout` 均读取同名语义的偏好并有对应的两种布局, 未发现缺口(本次未逐行比对像素级还原度, 只确认功能存在)。

---

## 五、按依赖排序的实施顺序建议

1. **T2** 今日页无课表空白 —— 独立, 无依赖, 影响面最直接(新用户首开体验), 先修。
2. **M2** 管理页无课表引导文案与禁用态 —— 独立, 和 T2 同类问题(空态文案), 建议紧接着一起改, 复用同一批文案资源。
3. **T6** 今日页忽略"无色模式" —— 独立, 一行改动。
4. **M1** 管理页图标语义错位 —— 独立, 需要先在 `SLIcons` 新增 4 个图标方法, 之后替换 `reloadCards` 的数组, 和 1/2/3 可并行。
5. **T3** 学期未开始/已结束文案 —— 依赖 `SLDateUtils.semesterStatusForStartDate:`(已存在), 只是在 `reloadToday` 里补读取与文案分支, 建议在 T1/T4 之前做, 因为 T4 的"今天是否有课"判定也会用到同一个学期状态。
6. **T1** 节假日/调休补班查课 —— 改动 `coursesForTableId:date:startDate:` 这一今日页课程来源的核心查询, 后续 T4、N2 的横幅都直接依赖它取到的课程集合是否正确, 需要先完成并配合存储结构扩展(`holidayOverridesJson` 加配对日期字段)。
7. **T4** "最近有课的一天"自动跳转 —— 依赖 T1(调休后的"是否有课"判定要准确)和 T3(学期外不触发跳转), 在两者完成后实现, 同时复用 T1 新引入的查课路径。
8. **T5** 同日课程时间重叠的并排分栏 —— 可独立于 T1/T3/T4, 但建议排在它们之后做, 因为先把"当天到底有哪些课"的数据修正了, 再决定怎么排版更有意义; 复用既有的 `SLConflictLayoutEngine`, 改动集中在 `cardForCourse`/`reloadToday` 的布局代码。
9. **N1** "今日优先"启动偏好与底栏顺序 —— 导航层改动, 建议在 Today 页自身的数据行为(T1/T3/T4)修正之后再做, 避免用户默认落地的页面在偏好打开后展示着尚未修好的信息。
10. **T7、T8** 视觉/架构差异 —— 优先级最低, 按需排期, 不阻塞其他项。
11. **N2** 组合作息方案(EffectivePeriodResolver) —— 体量最大、涉及数据模型变更, 建议单独立项; 其完成会同时解锁 Today 页完整版的冲突横幅(T5 之外的另一半)与管理页"作息时间表"的组合能力, 但不应阻塞 1-10 的页面级修复先行上线。

---

## 六、缺口计数汇总

| 等级 | 数量 | 条目 |
|---|---|---|
| P0 完全缺失 | 4 | T1, T2, T4, N2 |
| P1 | 3 | T3, T5, N1 |
| P2 | 5 | T6, T7, T8, M1, M2 |
| **合计缺口条目** | **12** | — |

按分类统计:
- 完全缺失: T1, T2, T4, N1, N2 —— 5 项
- 部分实现: T3, T5, M2 —— 3 项
- 行为偏差: T6, T8 —— 2 项
- 仅视觉: T7, M1 —— 2 项

(N1 虽标注"完全缺失", 因其对应字段存在但功能不可达, 严重度评为 P1 而非 P0; 已在各条目正文单独说明, 不与上表矛盾。)
