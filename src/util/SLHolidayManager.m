#import "SLHolidayManager.h"
#import "SLAppPrefs.h"
#import "SLDateUtils.h"
#import "SLLocalize.h"

@implementation SLHolidayManager

+ (NSArray *)transfers {
    NSData *data = [[SLAppPrefs shared].holidayTransfersJson dataUsingEncoding:NSUTF8StringEncoding];
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSMutableArray *out = [NSMutableArray array];
    if ([value isKindOfClass:[NSArray class]]) {
        for (NSDictionary *item in value) {
            NSString *source = item[@"sourceDate"];
            NSString *target = item[@"targetDate"];
            NSDate *sourceDate = [SLDateUtils parseDate:source];
            NSDate *targetDate = [SLDateUtils parseDate:target];
            if (sourceDate && targetDate) {
                [out addObject:@[sourceDate, targetDate]];
            }
        }
    }
    return out;
}

+ (NSDate *)courseDateForDate:(NSDate *)date {
    if (!date) return nil;
    NSDate *source = [self sourceDateForTargetDate:date];
    if (source) return source;
    NSString *ds = [SLDateUtils formatDate:date];
    for (NSArray *transfer in [self transfers]) {
        if ([[SLDateUtils formatDate:transfer[0]] isEqualToString:ds]) return nil;
    }
    return date;
}

+ (NSDate *)sourceDateForTargetDate:(NSDate *)date {
    NSString *ds = [SLDateUtils formatDate:date];
    NSDate *lastSource = nil;
    for (NSArray *transfer in [self transfers]) {
        if ([[SLDateUtils formatDate:transfer[1]] isEqualToString:ds]) {
            lastSource = transfer[0];
        }
    }
    return lastSource;
}

+ (NSDictionary *)builtInHolidays {
    return @{
        @"2026-01-01": SLL(@"元旦"), @"2026-01-02": SLL(@"元旦"), @"2026-01-03": SLL(@"元旦"),
        @"2026-02-15": SLL(@"春节"), @"2026-02-16": SLL(@"春节"), @"2026-02-17": SLL(@"春节"),
        @"2026-02-18": SLL(@"春节"), @"2026-02-19": SLL(@"春节"), @"2026-02-20": SLL(@"春节"),
        @"2026-02-21": SLL(@"春节"), @"2026-02-22": SLL(@"春节"), @"2026-02-23": SLL(@"春节"),
        @"2026-04-04": SLL(@"清明"), @"2026-04-05": SLL(@"清明"), @"2026-04-06": SLL(@"清明"),
        @"2026-05-01": SLL(@"劳动节"), @"2026-05-02": SLL(@"劳动节"), @"2026-05-03": SLL(@"劳动节"),
        @"2026-05-04": SLL(@"劳动节"), @"2026-05-05": SLL(@"劳动节"),
        @"2026-06-19": SLL(@"端午"), @"2026-06-20": SLL(@"端午"), @"2026-06-21": SLL(@"端午"),
        @"2026-09-25": SLL(@"中秋"), @"2026-09-26": SLL(@"中秋"), @"2026-09-27": SLL(@"中秋"),
        @"2026-10-01": SLL(@"国庆"), @"2026-10-02": SLL(@"国庆"), @"2026-10-03": SLL(@"国庆"),
        @"2026-10-04": SLL(@"国庆"), @"2026-10-05": SLL(@"国庆"), @"2026-10-06": SLL(@"国庆"), @"2026-10-07": SLL(@"国庆")
    };
}

+ (SLHolidayKind)kindForDateString:(NSString *)yyyyMMdd {
    if (!yyyyMMdd) return SLHolidayKindNormal;
    NSData *data = [[SLAppPrefs shared].holidayOverridesJson dataUsingEncoding:NSUTF8StringEncoding];
    NSArray *arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (NSDictionary *item in arr) {
            if ([item[@"date"] isEqualToString:yyyyMMdd]) {
                NSString *type = item[@"type"];
                if ([type isEqualToString:@"holiday"]) return SLHolidayKindHoliday;
                if ([type isEqualToString:@"workday"]) return SLHolidayKindWorkdayMakeup;
            }
        }
    }
    if ([self builtInHolidays][yyyyMMdd]) return SLHolidayKindHoliday;
    return SLHolidayKindNormal;
}

+ (NSString *)holidayNameForDateString:(NSString *)yyyyMMdd {
    return [self builtInHolidays][yyyyMMdd];
}

+ (SLHolidayKind)reminderKindForDate:(NSDate *)date {
    if (!date) return SLHolidayKindNormal;
    NSString *ds = [SLDateUtils formatDate:date];
    SLHolidayKind kind = [self kindForDateString:ds];
    if (kind == SLHolidayKindWorkdayMakeup) return SLHolidayKindWorkdayMakeup;
    if (kind == SLHolidayKindHoliday) {
        for (NSArray *transfer in [self transfers]) {
            if ([[SLDateUtils formatDate:transfer[0]] isEqualToString:ds]) return SLHolidayKindTransferHoliday;
        }
        return SLHolidayKindHoliday;
    }
    if ([SLDateUtils dayOfWeekForDate:date] >= 6) return SLHolidayKindOrdinaryWeekend;
    return SLHolidayKindNormal;
}

+ (BOOL)shouldGreyDate:(NSDate *)date {
    if (!date) return NO;
    SLAppPrefs *prefs = [SLAppPrefs shared];
    NSString *ds = [SLDateUtils formatDate:date];
    SLHolidayKind kind = [self kindForDateString:ds];
    if (kind == SLHolidayKindHoliday) return prefs.holidayGreyHoliday;
    if (kind == SLHolidayKindWorkdayMakeup && !prefs.holidayIgnoreWorkday) return NO;
    NSInteger dow = [SLDateUtils dayOfWeekForDate:date];
    if (dow >= 6 && prefs.holidayGreyWeekend) return YES;
    return NO;
}

@end
