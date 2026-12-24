#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
本地化基础设施自动化脚本（对应安卓 values-*/strings.xml 多语言体系）。

做两件事：
1. 扫描 src/**/*.m，把含中文字符的 @"..." 字面量批量替换成 SLL(@"...")
   （SLL 定义见 src/util/SLLocalize.h/.m），并在每个被改动的文件顶部补上
   #import "SLLocalize.h"。
2. 用同一份 key 列表生成 resources/zh_CN.lproj/Localizable.strings（恒等、
   即简体中文原文，作为系统语言为中文时的基础 fallback）与
   resources/en.lproj/Localizable.strings（英文译文）。

已知排除项：util/SLTimeTableUtils.m 里 "节次栏样式"=chinese 对应的中文数字
数组（一、二…十六）是"数字记法风格"选项，与 circled(①②③)/roman(I,II,III)
风格同类——这是展示体系选择，不是自然语言文本，不应该被翻译，所以按行内容
（含"十六"）跳过，不参与包裹。
"""
import re
import os
import glob

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
RES = os.path.join(ROOT, "resources")

# 跳过整行包裹的标记：行内容包含这些子串时，不对该行做 SLL() 包裹
# （"十六"只出现在 SLTimeTableUtils.m 的中文数字记法数组里，是安全的唯一标记）。
SKIP_LINE_MARKERS = ["十六"]

PAT = re.compile(r'@"((?:[^"\\]|\\.)*[\u4e00-\u9fff](?:[^"\\]|\\.)*)"')

# key -> 英文译文。key 与 .m 源码里 @"..." 引号内的原始文本（含原始转义序列）
# 逐字节一致，因为 SLL() 在运行期拿到的是编译后的 NSString 内容，而
# Localizable.strings 的 key 同样按 C 转义规则解析，两边转义规则一致即可
# 原样对应，不需要再次转码。
TRANSLATIONS = {
    "%@ (当前)": "%@ (Current)",
    "%@ · 第 %ld 周%@": "%@ · Week %ld%@",
    "%@ 第%ld-%ld节": "%@ Period %ld-%ld",
    "%@ 第%ld-%ld节 · %ld-%ld周 · %@": "%@ Period %ld-%ld · Week %ld-%ld · %@",
    "%ld 节/天": "%ld periods/day",
    "%ld分钟后上课：%@%@ (%@)": "Class in %ld min: %@%@ (%@)",
    "%lu 节\\n今日课程": "%lu periods\\nToday's classes",
    "+ 新建自定义主题": "+ New Custom Theme",
    "CSV 表格 (.csv)": "CSV Spreadsheet (.csv)",
    "ICS 中未找到 VEVENT 课程": "No VEVENT course found in ICS",
    "ICS 日历文件 (.ics)": "ICS Calendar File (.ics)",
    "ICS导入课表": "Import Schedule from ICS",
    "JSON 中未找到有效课程": "No valid course found in JSON",
    "Sleepy 原生格式 (#sleepy-v1)": "Sleepy Native Format (#sleepy-v1)",
    "Sleepy 课程提醒测试成功！": "Sleepy class reminder test succeeded!",
    "Sleepy 轻课表 (iOS 6)": "Sleepy Lite Schedule (iOS 6)",
    "WakeUp 兼容 JSON": "WakeUp-compatible JSON",
    "WakeUp 分享文本": "WakeUp Share Text",
    "WakeUp 口令 / #sleepy-v1 / JSON / ICS / CSV": "WakeUp Code / #sleepy-v1 / JSON / ICS / CSV",
    "WakeUp 口令在线导入": "WakeUp Code Online Import",
    "WakeUp导入": "Import from WakeUp",
    "WebDAV 云备份": "WebDAV Cloud Backup",
    "WebDAV 云备份与恢复": "WebDAV Cloud Backup & Restore",
    "WebDAV 服务器地址无效": "Invalid WebDAV server address",
    "\\n+%lu冲突": "\\n+%lu conflicts",
    "【来自Sleepy】课程表分享：\\n%@": "[From Sleepy] Schedule share:\\n%@",
    "一": "Mon",
    "一键生成智慧节次 (45分钟)": "One-tap Smart Periods (45 min)",
    "七": "7",
    "三": "Wed",
    "上传": "Upload",
    "上传失败": "Upload failed",
    "上传失败 (HTTP %ld)": "Upload failed (HTTP %ld)",
    "上传完整备份 (.sleepybackup)": "Upload Full Backup (.sleepybackup)",
    "上传成功 (.sleepybackup)": "Upload succeeded (.sleepybackup)",
    "上课周次（点击点选）": "Weeks (tap to select)",
    "上课教室，如 A101": "Classroom, e.g. A101",
    "下载失败": "Download failed",
    "下载失败 (HTTP %ld)": "Download failed (HTTP %ld)",
    "不显示": "Hide",
    "中秋": "Mid-Autumn Festival",
    "主色相 (Primary)": "Primary Hue",
    "主色相决定强调色，次色相决定次级容器色，表面色相/色度决定背景与卡片基调。": "The primary hue drives the accent color, the secondary hue drives secondary containers, and the surface hue/chroma sets the background and card tone.",
    "主题配色": "Theme Color",
    "九": "9",
    "二": "Tue",
    "云端备份列表": "Cloud Backup List",
    "五": "Fri",
    "仅删除本节": "Delete this section only",
    "今天": "Today",
    "今天没有课程，好好休息": "No classes today, enjoy your rest",
    "今日共有 %lu 节课，祝学习愉快！": "You have %lu classes today, have a great day!",
    "今日无课": "No classes today",
    "今日日程": "Today's Agenda",
    "从云端列举并恢复备份": "List and restore backups from the cloud",
    "从剪贴板粘贴": "Paste from Clipboard",
    "作息时间表": "Class Time Schedule",
    "作息表": "Time Table",
    "使用本表自带作息": "Use this schedule's own time table",
    "使用自定义时间": "Use Custom Time",
    "元旦": "New Year's Day",
    "全选": "Select All",
    "全部课表": "All Schedules",
    "八": "8",
    "六": "Sat",
    "关于 Sleepy": "About Sleepy",
    "冲突显示样式": "Conflict Display Style",
    "冲突课程（选择查看详情）": "Conflicting Courses (tap to view details)",
    "切换当前课表": "Switch Current Schedule",
    "列举备份失败 (HTTP %ld)": "Failed to list backups (HTTP %ld)",
    "列举失败": "Listing failed",
    "创建目录失败 (HTTP %ld)": "Failed to create directory (HTTP %ld)",
    "删除整门课(同组)": "Delete entire course (same group)",
    "删除此课程": "Delete this course",
    "删除课程": "Delete Course",
    "别名": "Alias",
    "劳动节": "Labor Day",
    "十": "10",
    "十一": "11",
    "十三": "13",
    "十二": "12",
    "十五": "15",
    "十六": "16",
    "十四": "14",
    "协议": "Agreement",
    "单周": "Odd Weeks",
    "参与课程提醒": "Include in Class Reminders",
    "参数无效": "Invalid parameters",
    "双周": "Even Weeks",
    "发送测试通知 (3秒后)": "Send Test Notification (in 3s)",
    "取消": "Cancel",
    "可导入系统日历": "Can be imported into the system calendar",
    "可用 Excel / Numbers 打开": "Can be opened with Excel / Numbers",
    "可被 WakeUp 及 Sleepy 导入": "Can be imported by WakeUp and Sleepy",
    "可选简称": "Optional short name",
    "同步失败": "Sync failed",
    "同步当前课表到系统日历": "Sync current schedule to system calendar",
    "名称": "Name",
    "周一": "Mon",
    "周三": "Wed",
    "周二": "Tue",
    "周五": "Fri",
    "周六": "Sat",
    "周四": "Thu",
    "周日": "Sun",
    "周末置灰": "Grey out weekends",
    "周次分布": "Week Distribution",
    "周视图": "Week View",
    "周视图隐藏无课日": "Hide class-free days in week view",
    "四": "Thu",
    "回本周": "Back to This Week",
    "国庆": "National Day",
    "备份与恢复": "Backup & Restore",
    "应用设置": "Application",
    "数据": "Data",
    "所有课表": "All Schedules",
    "节假日": "Holidays",
    "关于": "About",
    "当前覆盖记录": "Current overrides",
    "手动覆盖": "Manual overrides",
    "覆盖记录格式：日期,类型,名称。类型使用 holiday 或 workday。": "Override format: date,type,name. Use holiday or workday as the type.",
    "删除线": "Strikethrough",
    "忽略调休补班": "Ignore adjusted workdays",
    "版本详情": "Version details",
    "邮件反馈": "Email feedback",
    "开源地址": "Source code",
    "隐私政策": "Privacy policy",
    "开源声明": "Open-source notices",
    "课表显示": "Schedule Display",
    "节假日样式": "Holiday style",
    "备份中没有课表数据": "No schedule data in the backup",
    "备份格式无效": "Invalid backup format",
    "备注": "Notes",
    "外观与主题": "Appearance & Theme",
    "好": "OK",
    "完整保留多表/别名/自定义时间": "Fully preserves multiple schedules/aliases/custom times",
    "官网": "Official Website",
    "密码": "Password",
    "导入 / 新建课表": "Import / New Schedule",
    "导入作息": "Import Time Table",
    "导入成功": "Import succeeded",
    "导入的课表": "Imported Schedule",
    "导入课表": "Import Schedule",
    "导入课表 (WakeUp / JSON / ICS)": "Import Schedule (WakeUp / JSON / ICS)",
    "导出 #sleepy-v1、WakeUp JSON、ICS、CSV": "Export #sleepy-v1, WakeUp JSON, ICS, CSV",
    "导出与分享": "Export & Share",
    "将上传全部课表、课程与作息表至 %@/%@/": "This will upload all schedules, courses, and time tables to %@/%@/",
    "已保存，但与「%@」等 %lu 门课时间冲突。": "Saved, but conflicts in time with \u201c%@\u201d and %lu other course(s).",
    "已写入 %ld 条日历日程": "%ld calendar events written",
    "已导入 %lu 条课程记录": "%lu course records imported",
    "已恢复 %lu 张课表、%ld 条课程、%lu 套作息表": "Restored %lu schedule(s), %ld course(s), %lu time table(s)",
    "已清除 WebDAV 配置": "WebDAV configuration cleared",
    "已生成": "Generated",
    "已生成标准 12 节智慧作息时间表，记得点击右上角保存。": "Generated a standard 12-period smart time table; remember to tap Save in the top right.",
    "应用名称": "App Name",
    "应用密码": "App Password",
    "开启课程提醒总开关": "Enable Class Reminders",
    "开始": "Start",
    "开学 %@ · %ld周 · %ld节/天": "Starts %@ · %ld weeks · %ld periods/day",
    "开学 %@ · 第%ld周 · %ld条课程": "Starts %@ · Week %ld · %ld course(s)",
    "开学日期": "Semester Start Date",
    "当前课表": "Current Schedule",
    "必填，如 高等数学": "Required, e.g. Advanced Mathematics",
    "忘记 WebDAV 配置": "Forget WebDAV Configuration",
    "快速添加单节或多周次课程": "Quickly add a single-period or multi-week course",
    "总周数": "Total Weeks",
    "恢复失败": "Restore failed",
    "恢复成功": "Restore succeeded",
    "恢复课表": "Restore Schedule",
    "悬浮胶囊底栏": "Floating Capsule Bar",
    "我的": "Mine",
    "我的主题": "My Theme",
    "我的课表": "My Schedule",
    "手动添加课程": "Manually Add Course",
    "授课教师": "Instructor",
    "提示": "Notice",
    "搜索课程名 / 教师 / 教室": "Search course name / teacher / room",
    "撤回": "Undo",
    "教室": "Room",
    "教师": "Teacher",
    "教师: %@\\n%@": "Teacher: %@\\n%@",
    "文本导入课表": "Import Schedule from Text",
    "新作息表": "New Time Table",
    "新建自定义主题": "New Custom Theme",
    "新建课表": "New Schedule",
    "新建课表并导入": "Create New Schedule and Import",
    "新课表 %lu": "New Schedule %lu",
    "无": "None",
    "无色极简课程卡片": "Colorless Minimal Course Cards",
    "无课表": "No Schedule",
    "无返回数据": "No data returned",
    "日": "Sun",
    "日历同步成功": "Calendar sync succeeded",
    "时间": "Time",
    "时间冲突提醒": "Time Conflict Alert",
    "明日预告": "Tomorrow's Preview",
    "星期与节次": "Weekday & Period",
    "春节": "Chinese New Year",
    "服务器": "Server",
    "服务器配置": "Server Configuration",
    "未命名": "Untitled",
    "未在 #sleepy-v1 内容中解析到课程": "No course parsed from #sleepy-v1 content",
    "未填写": "Not filled in",
    "未授予日历权限": "Calendar permission not granted",
    "未能解析出课程。格式：课程名\\\\t老师\\\\t教室\\\\t星期\\\\t节次(1-2)\\\\t周次(1-16)\\\\t类型(0/1/2)": "Could not parse any course. Format: Name\\\\tTeacher\\\\tRoom\\\\tWeekday\\\\tPeriod(1-2)\\\\tWeek(1-16)\\\\tType(0/1/2)",
    "未设教室": "No room set",
    "未设教师": "No teacher set",
    "本地优先 · 免费开源": "Local-first \u00b7 Free & Open Source",
    "森屿绿": "Forest Green",
    "樱花粉": "Sakura Pink",
    "次色相 (Secondary)": "Secondary Hue",
    "正在打包并上传完整备份...": "Packaging and uploading full backup...",
    "正在测试连接并检查目录...": "Testing connection and checking directory...",
    "每天节数": "Periods per Day",
    "每日早间汇总 (%@)": "Daily Morning Summary (%@)",
    "法定节假日置灰": "Grey out public holidays",
    "测试中...": "Testing...",
    "测试连接并保存": "Test Connection & Save",
    "海盐蓝": "Sea Salt Blue",
    "深色模式": "Dark Mode",
    "添加课程": "Add Course",
    "清明": "Qingming Festival",
    "清空": "Clear",
    "版本": "Version",
    "珊瑚粉": "Coral Pink",
    "琥珀橙": "Amber Orange",
    "用户名": "Username",
    "用户名/邮箱": "Username / Email",
    "界面与课程卡片": "Interface & Course Cards",
    "目录": "Directory",
    "目录中暂无备份文件": "No backup files in this directory yet",
    "知道了": "Got It",
    "确定": "OK",
    "确认上传备份": "Confirm Backup Upload",
    "端午": "Dragon Boat Festival",
    "第 %ld - %ld 节 (共%ld节)": "Period %ld - %ld (%ld total)",
    "第 %ld 周 ▾": "Week %ld \u25be",
    "第 %ld 节": "Period %ld",
    "第%ld-%ld节": "Period %ld-%ld",
    "第%ld-%ld节 · %@ · %@": "Period %ld-%ld · %@ · %@",
    "管理": "Manage",
    "管理与绑定多套作息时间表": "Manage and bind multiple time tables",
    "粘贴文本 / #sleepy-v1 / JSON / ICS / CSV": "Paste Text / #sleepy-v1 / JSON / ICS / CSV",
    "紫罗兰": "Violet",
    "紫罗兰 (默认)": "Violet (Default)",
    "绑定作息时间表": "Bind Time Table",
    "结束": "End",
    "编辑": "Edit",
    "编辑作息表": "Edit Time Table",
    "编辑自定义主题": "Edit Custom Theme",
    "编辑课程": "Edit Course",
    "编辑课表": "Edit Schedule",
    "网格": "Grid",
    "网格副信息": "Grid Subinfo",
    "网格显示分隔线": "Show grid separators",
    "网格显示课程别名": "Show course alias in grid",
    "网络请求失败": "Network request failed",
    "自动": "Auto",
    "自动黄金角": "Auto Golden Angle",
    "自定义": "Custom",
    "自定义主题": "Custom Theme",
    "自定义起止时间": "Custom Start/End Time",
    "色相种子": "Hue Seed",
    "语言": "Language",
    "部分已打开的页面需要返回上一页或重新进入才会切换文案。": "Some already-open pages need to be revisited (go back and re-enter) to pick up the new text.",
    "繁体中文 / 日本語 / Español 翻译仍在适配中，将在后续版本加入。": "Traditional Chinese / Japanese / Spanish translations are still being worked on and will be added in a future version.",
    "节假日与调休": "Holidays & Adjusted Workdays",
    "节次": "Period",
    "节次、副信息与冲突": "Period, Subinfo & Conflicts",
    "节次栏样式": "Period Column Style",
    "获取分享课表": "Fetch Shared Schedule",
    "获取失败": "Fetch failed",
    "落日橙": "Sunset Orange",
    "薄荷绿": "Mint Green",
    "薰衣草": "Lavender",
    "表头显示日期": "Show date in header",
    "表面色度": "Surface Chroma",
    "表面色相": "Surface Hue",
    "覆盖当前课表": "Overwrite Current Schedule",
    "视图与网格": "View & Grid",
    "解析到 %lu 门课 (%@)": "Parsed %lu course(s) (%@)",
    "解析失败": "Parsing failed",
    "解析并导入": "Parse & Import",
    "解绑 (使用本表作息)": "Unbind (use this schedule's own time table)",
    "认证失败，请检查用户名与密码": "Authentication failed, please check your username and password",
    "请先配置 WebDAV": "Please configure WebDAV first",
    "请先配置并测试 WebDAV": "Please configure and test WebDAV first",
    "请至少选择一周": "Please select at least one week",
    "课前 %ld 分钟提醒": "Remind %ld minutes before class",
    "课程": "Course",
    "课程信息": "Course Info",
    "课程列表": "Course List",
    "课程名": "Course Name",
    "课程名,教师,教室,星期,开始节次,持续节数,起始周,结束周,单双周,备注\\n": "Course Name,Teacher,Room,Weekday,Start Period,Duration,Start Week,End Week,Odd/Even Week,Notes\\n",
    "课程名不能为空": "Course name cannot be empty",
    "课程提醒": "Class Reminders",
    "课程提醒设置": "Class Reminder Settings",
    "课程详情": "Course Details",
    "课程配色": "Course Colors",
    "课表": "Schedule",
    "课表名称": "Schedule Name",
    "课表显示与节假日": "Schedule Display & Holidays",
    "课表管理": "Schedule Management",
    "调整连上节数": "Adjust Consecutive Periods",
    "输入 WakeUp 分享口令/Key": "Enter WakeUp share code/Key",
    "输入内容为空": "Input is empty",
    "连接失败": "Connection failed",
    "连接失败 (HTTP %ld)": "Connection failed (HTTP %ld)",
    "连接成功，已保存配置": "Connected successfully, configuration saved",
    "追加到当前课表": "Append to Current Schedule",
    "适合微信/QQ直接发送": "Suitable for sending directly via WeChat/QQ",
    "选择作息表": "Select Time Table",
    "选择配色": "Choose Color",
    "重做": "Redo",
    "隐藏周末 (仅周一至周五)": "Hide weekends (Mon-Fri only)",
    "通用": "General",
    "撤回保留步数": "Undo history limit",
    "指定步数": "Limited",
    "无限": "Unlimited",
    "关闭": "Off",
    "编辑操作": "Editing",
    "实验功能": "Experimental",
    "实验功能。历史仅保存在内存中，应用进程结束后清空。": "Experimental. History is stored in memory and is cleared when the app process stops.",
    "语言 / Language": "Language",
    "青瓷色": "Celadon",
    "颜色": "Color",
    "默认作息": "Default Time Table",
    "课程「%@」没有写星期，已放到周一，请核对": "“%@” has no day and was placed on Monday. Please check it",
    "课程「%@」没有写节次，已放到第 1 节，请核对": "“%@” has no period and was placed in period 1. Please check it",
    "课程「%@」没有写星期和节次，已放到周一第 1 节，请核对": "“%@” has no day or period and was placed on Monday, period 1. Please check it",
    "总周数「%@」无效，已改为 %ld": "Total weeks “%@” is not valid and was changed to %ld",
    "每天节数「%@」无效，已改为 %ld": "Periods per day “%@” is not valid and was changed to %ld",
    "课程「%@」的单次日期「%@」无法识别，会按周次重复，请核对": "The one-time date “%2$@” of “%1$@” was not recognized. It will repeat by its weeks. Please check it",
    "开学日期「%@」无法识别，已使用本周一": "Start date “%@” was not recognized. The Monday of this week was used",
    "AI 转换课表": "AI Timetable Conversion",
    "复制提示词，让 AI 把任意形式的课表转成 sleepy-v1 文本": "Copy a prompt and let AI turn a timetable in any form into sleepy-v1 text",
    "Sleepy 原生格式，一行一课，竖线分列；也可让 AI 从任意形式的课表生成": "Sleepy native format, one course per line, pipe-separated; AI can generate it from a timetable in any form",
}

# 短键 -> scripts/ai_prompt/<lang>.txt。文件里是未转义的原文，写入时转义。
TEXT_FILES = {"ai_prompt_text": "ai_prompt"}


def should_skip_line(line):
    return any(marker in line for marker in SKIP_LINE_MARKERS)


def wrap_file(path):
    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()
    changed = False
    new_lines = []
    for line in lines:
        if should_skip_line(line):
            new_lines.append(line)
            continue
        if not PAT.search(line):
            new_lines.append(line)
            continue
        out = []
        pos = 0
        for m in PAT.finditer(line):
            start, end = m.span()
            before = line[max(0, start - 24):start]
            if re.search(r"(SLL|NSLocalizedString)\s*\($", before):
                continue
            out.append(line[pos:start])
            out.append('SLL(%s)' % m.group(0))
            pos = end
            changed = True
        out.append(line[pos:])
        new_lines.append("".join(out))
    if changed:
        with open(path, "w", encoding="utf-8") as f:
            f.writelines(new_lines)
    return changed


def ensure_import(path):
    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()
    if any("SLLocalize.h" in l for l in lines):
        return
    last_import_idx = -1
    for i, l in enumerate(lines):
        if l.strip().startswith("#import"):
            last_import_idx = i
    if last_import_idx == -1:
        lines.insert(0, '#import "SLLocalize.h"\n')
    else:
        lines.insert(last_import_idx + 1, '#import "SLLocalize.h"\n')
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)


def strings_escape(s):
    return s.replace('"', '\\"')


def load_text(name, lang):
    with open(os.path.join(ROOT, "scripts", name, "%s.txt" % lang), encoding="utf-8") as f:
        text = f.read()
    return text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def main():
    changed_files = []
    for path in sorted(glob.glob(os.path.join(SRC, "**", "*.m"), recursive=True)):
        if os.path.basename(path) == "SLLocalize.m":
            continue
        if wrap_file(path):
            ensure_import(path)
            changed_files.append(path)

    print("Changed files:", len(changed_files))
    for p in changed_files:
        print(" -", os.path.relpath(p, ROOT))

    for lang, table in [
        ("zh_CN", {k: k for k in TRANSLATIONS}),
        ("en", TRANSLATIONS),
    ]:
        texts = {k: load_text(name, lang) for k, name in TEXT_FILES.items()}
        d = os.path.join(RES, "%s.lproj" % lang)
        os.makedirs(d, exist_ok=True)
        out_path = os.path.join(d, "Localizable.strings")
        with open(out_path, "w", encoding="utf-8") as f:
            f.write("/* Auto-generated by scripts/gen_localization.py - do not hand edit keys without re-running */\n")
            for k in sorted(list(TRANSLATIONS) + list(texts)):
                if k in texts:
                    f.write('"%s" = "%s";\n' % (k, texts[k]))
                    continue
                v = table[k]
                f.write('"%s" = "%s";\n' % (strings_escape(k), strings_escape(v)))
    print("Wrote Localizable.strings for zh_CN.lproj and en.lproj (%d keys)" % (len(TRANSLATIONS) + len(TEXT_FILES)))


if __name__ == "__main__":
    main()
