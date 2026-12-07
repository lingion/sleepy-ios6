#import "SLNotificationScheduler.h"
#import "SLAppPrefs.h"
#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLHolidayManager.h"
#import "SLLocalize.h"

@implementation SLNotificationScheduler

+ (void)cancelAll {
    [[UIApplication sharedApplication] cancelAllLocalNotifications];
}

+ (void)sendTestNotification {
    UILocalNotification *n = [[[UILocalNotification alloc] init] autorelease];
    n.fireDate = [NSDate dateWithTimeIntervalSinceNow:3.0];
    n.alertBody = SLL(@"Sleepy 课程提醒测试成功！");
    n.soundName = UILocalNotificationDefaultSoundName;
    [[UIApplication sharedApplication] scheduleLocalNotification:n];
}

+ (NSDate *)date:(NSDate *)day atTimeString:(NSString *)hhmm {
    NSInteger mins = [SLTimeTableUtils parseMinutes:hhmm];
    if (mins < 0) mins = 7 * 60;
    NSDateComponents *c = [[SLDateUtils gregorianCalendar] components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:day];
    c.hour = mins / 60;
    c.minute = mins % 60;
    c.second = 0;
    return [[SLDateUtils gregorianCalendar] dateFromComponents:c];
}

+ (void)rescheduleAll {
    [self cancelAll];
    SLAppPrefs *prefs = [SLAppPrefs shared];
    if (!prefs.reminderMaster) return;

    NSArray *tables = [[SLDatabase shared] allTimeTables];
    NSMutableArray *enabledTables = [NSMutableArray array];
    for (SLTimeTable *t in tables) {
        if (t.reminderEnabled) {
            [enabledTables addObject:[[SLDatabase shared] hydratedTimeTableWithId:t.tableId]];
        }
    }
    if (enabledTables.count == 0) return;

    NSMutableArray *scheduled = [NSMutableArray array];
    NSDate *now = [NSDate date];
    NSCalendar *cal = [SLDateUtils gregorianCalendar];

    for (NSInteger offset = 0; offset < 14 && scheduled.count < 60; offset++) {
        NSDateComponents *dc = [[[NSDateComponents alloc] init] autorelease];
        dc.day = offset;
        NSDate *day = [cal dateByAddingComponents:dc toDate:now options:0];
        BOOL allow = YES;
        if (prefs.holidayReminderRulesEnabled) {
            // 安卓 HolidayReminderPolicy：规则恒开启时按日期类别过滤，
            // 与 holidayGreyHoliday 这类显示开关完全解耦。
            switch ([SLHolidayManager reminderKindForDate:day]) {
                case SLHolidayKindHoliday: allow = prefs.reminderOnHoliday; break;
                case SLHolidayKindTransferHoliday: allow = prefs.reminderOnTransferHoliday; break;
                case SLHolidayKindWorkdayMakeup: allow = prefs.reminderOnMakeupWorkday; break;
                case SLHolidayKindOrdinaryWeekend: allow = prefs.reminderOnNormalWeekend; break;
                default: allow = YES; break;
            }
        } else if ([SLHolidayManager kindForDateString:[SLDateUtils formatDate:day]] == SLHolidayKindHoliday && prefs.holidayGreyHoliday) {
            allow = NO;
        }
        if (!allow) continue;

        NSMutableArray *dayCourses = [NSMutableArray array];
        for (SLTimeTable *t in enabledTables) {
            NSArray *cs = [[SLDatabase shared] coursesForTableId:t.tableId date:day startDate:t.startDate];
            for (SLCourse *c in cs) {
                [dayCourses addObject:@{@"table": t, @"course": c}];
            }
        }

        // Daily morning summary
        if (prefs.dailyReminderEnabled && dayCourses.count > 0 && scheduled.count < 60) {
            NSDate *fire = [self date:day atTimeString:prefs.dailyReminderTime];
            if ([fire compare:now] == NSOrderedDescending) {
                UILocalNotification *n = [[[UILocalNotification alloc] init] autorelease];
                n.fireDate = fire;
                n.soundName = UILocalNotificationDefaultSoundName;
                n.alertBody = [NSString stringWithFormat:SLL(@"今日共有 %lu 节课，祝学习愉快！"), (unsigned long)dayCourses.count];
                [scheduled addObject:n];
            }
        }

        // Before-class reminders
        if (prefs.beforeClassEnabled) {
            NSInteger lead = MAX(1, prefs.beforeClassMinutes);
            for (NSDictionary *pair in dayCourses) {
                if (scheduled.count >= 60) break;
                SLTimeTable *t = pair[@"table"];
                SLCourse *c = pair[@"course"];
                NSString *range = [SLTimeTableUtils timeRangeTextForCourse:c inTable:t];
                NSArray *parts = [range componentsSeparatedByString:@"-"];
                if (parts.count < 1) continue;
                NSDate *startDt = [self date:day atTimeString:parts[0]];
                NSDate *fire = [startDt dateByAddingTimeInterval:-(lead * 60.0)];
                if ([fire compare:now] == NSOrderedDescending) {
                    UILocalNotification *n = [[[UILocalNotification alloc] init] autorelease];
                    n.fireDate = fire;
                    n.soundName = UILocalNotificationDefaultSoundName;
                    NSString *room = c.room.length > 0 ? [NSString stringWithFormat:@" · %@", c.room] : @"";
                    n.alertBody = [NSString stringWithFormat:SLL(@"%ld分钟后上课：%@%@ (%@)"), (long)lead, c.courseName, room, parts[0]];
                    [scheduled addObject:n];
                }
            }
        }

        // Tomorrow preview (Android ReminderScreen "明日预告"): fires the night
        // before, at a separately configured time, and only for days that have
        // at least one course.
        if (prefs.tomorrowReminderEnabled) {
            NSDateComponents *nd = [[[NSDateComponents alloc] init] autorelease];
            nd.day = 1;
            NSDate *next = [cal dateByAddingComponents:nd toDate:day options:0];
            NSMutableArray *nextCourses = [NSMutableArray array];
            for (SLTimeTable *t in enabledTables) {
                NSArray *cs = [[SLDatabase shared] coursesForTableId:t.tableId date:next startDate:t.startDate];
                for (SLCourse *c in cs) [nextCourses addObject:@{@"table": t, @"course": c}];
            }
            if (nextCourses.count > 0 && scheduled.count < 60) {
                NSDate *fire = [self date:day atTimeString:prefs.tomorrowReminderTime];
                if ([fire compare:now] == NSOrderedDescending) {
                    NSDictionary *first = nextCourses[0];
                    SLCourse *fc = first[@"course"];
                    SLTimeTable *ft = first[@"table"];
                    NSString *range = [SLTimeTableUtils timeRangeTextForCourse:fc inTable:ft];
                    NSString *startHHmm = [[range componentsSeparatedByString:@"-"] firstObject];
                    NSString *room = fc.room.length > 0 ? [NSString stringWithFormat:@" %@", fc.room] : @"";
                    UILocalNotification *n = [[[UILocalNotification alloc] init] autorelease];
                    n.fireDate = fire;
                    n.soundName = UILocalNotificationDefaultSoundName;
                    n.alertBody = [NSString stringWithFormat:SLL(@"明日 %@ 有 %lu 节课，第一节 %@ %@ 在%@上课"),
                                   [SLDateUtils formatMonthDay:next], (unsigned long)nextCourses.count,
                                   fc.courseName, startHHmm.length > 0 ? startHHmm : @"", room.length > 0 ? room : SLL(@"未设地点")];
                    [scheduled addObject:n];
                }
            }
        }
    }

    for (UILocalNotification *n in scheduled) {
        [[UIApplication sharedApplication] scheduleLocalNotification:n];
    }
}

@end
