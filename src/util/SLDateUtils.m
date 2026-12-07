#import "SLDateUtils.h"
#import "SLLocalize.h"
#import "SLAppPrefs.h"

@implementation SLDateUtils

+ (NSCalendar *)gregorianCalendar {
    static NSCalendar *cal = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
        [cal setFirstWeekday:2]; // Monday
        [cal setTimeZone:[NSTimeZone localTimeZone]];
    });
    return cal;
}

+ (NSDate *)parseDate:(NSString *)yyyyMMdd {
    if (!yyyyMMdd || yyyyMMdd.length < 8) return nil;
    NSArray *parts = [yyyyMMdd componentsSeparatedByString:@"-"];
    if (parts.count != 3) return nil;
    NSInteger y = [parts[0] integerValue];
    NSInteger m = [parts[1] integerValue];
    NSInteger d = [parts[2] integerValue];
    if (y < 1970 || m < 1 || m > 12 || d < 1 || d > 31) return nil;
    NSDateComponents *comps = [[[NSDateComponents alloc] init] autorelease];
    comps.year = y;
    comps.month = m;
    comps.day = d;
    comps.hour = 0;
    comps.minute = 0;
    comps.second = 0;
    NSDate *dt = [[self gregorianCalendar] dateFromComponents:comps];
    if (!dt) return nil;
    NSDateComponents *chk = [[self gregorianCalendar] components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:dt];
    if (chk.year != y || chk.month != m || chk.day != d) return nil;
    return dt;
}

+ (NSString *)formatDate:(NSDate *)date {
    if (!date) return @"";
    NSDateComponents *c = [[self gregorianCalendar] components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:date];
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld", (long)c.year, (long)c.month, (long)c.day];
}

+ (NSString *)formatMonthDay:(NSDate *)date {
    if (!date) return @"";
    NSDateComponents *c = [[self gregorianCalendar] components:(NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:date];
    return [NSString stringWithFormat:@"%02ld-%02ld", (long)c.month, (long)c.day];
}

+ (NSString *)formatLongMonthDay:(NSDate *)date {
    if (!date) return @"";
    NSDateComponents *c = [[self gregorianCalendar] components:(NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:date];
    NSString *lang = [SLAppPrefs shared].language ?: @"";
    if ([lang isEqualToString:@"system"]) {
        lang = [[NSLocale preferredLanguages] firstObject] ?: @"";
    }
    if ([lang hasPrefix:@"zh"]) {
        return [NSString stringWithFormat:@"%ld月%ld日", (long)c.month, (long)c.day];
    }
    return [NSString stringWithFormat:@"%ld/%ld", (long)c.month, (long)c.day];
}

+ (NSInteger)dayOfWeekForDate:(NSDate *)date {
    if (!date) return 1;
    NSDateComponents *c = [[self gregorianCalendar] components:NSWeekdayCalendarUnit fromDate:date];
    // Sunday=1, Monday=2 ... Saturday=7 -> Mon=1..Sun=7
    return c.weekday == 1 ? 7 : (c.weekday - 1);
}

+ (NSDate *)mondayOfDate:(NSDate *)date {
    if (!date) return nil;
    NSDateComponents *dayComps = [[self gregorianCalendar] components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:date];
    NSDate *midnight = [[self gregorianCalendar] dateFromComponents:dayComps];
    NSInteger dow = [self dayOfWeekForDate:midnight];
    if (dow == 1) return midnight;
    NSDateComponents *offset = [[[NSDateComponents alloc] init] autorelease];
    offset.day = -(dow - 1);
    return [[self gregorianCalendar] dateByAddingComponents:offset toDate:midnight options:0];
}

+ (NSString *)normalizeStartDate:(NSString *)yyyyMMdd {
    NSDate *d = [self parseDate:yyyyMMdd];
    if (!d) return yyyyMMdd ?: @"";
    return [self formatDate:[self mondayOfDate:d]];
}

+ (NSInteger)daysBetween:(NSDate *)fromDate to:(NSDate *)toDate {
    NSDateComponents *c = [[self gregorianCalendar] components:NSDayCalendarUnit fromDate:fromDate toDate:toDate options:0];
    return c.day;
}

+ (NSInteger)currentWeekForStartDate:(NSString *)startDate today:(NSDate *)today {
    NSDate *raw = [self parseDate:startDate];
    if (!raw) return 1;
    NSDate *start = [self mondayOfDate:raw];
    NSDate *todayMidnight = [self parseDate:[self formatDate:(today ?: [NSDate date])]];
    NSInteger days = [self daysBetween:start to:todayMidnight];
    if (days < 0) return 1;
    return MAX(1, days / 7 + 1);
}

+ (SLSemesterStatus)semesterStatusForStartDate:(NSString *)startDate maxWeek:(NSInteger)maxWeek today:(NSDate *)today {
    NSDate *raw = [self parseDate:startDate];
    if (!raw) return SLSemesterStatusInRange;
    NSDate *start = [self mondayOfDate:raw];
    NSDate *todayMidnight = [self parseDate:[self formatDate:(today ?: [NSDate date])]];
    NSInteger days = [self daysBetween:start to:todayMidnight];
    if (days < 0) return SLSemesterStatusBeforeStart;
    if (days / 7 + 1 > MAX(1, maxWeek)) return SLSemesterStatusAfterEnd;
    return SLSemesterStatusInRange;
}

+ (NSDate *)dateForWeek:(NSInteger)week dayOfWeek:(NSInteger)dayOfWeek startDate:(NSString *)startDate {
    NSDate *raw = [self parseDate:startDate];
    if (!raw) return nil;
    NSDate *start = [self mondayOfDate:raw];
    NSDateComponents *offset = [[[NSDateComponents alloc] init] autorelease];
    offset.day = (week - 1) * 7 + (dayOfWeek - 1);
    return [[self gregorianCalendar] dateByAddingComponents:offset toDate:start options:0];
}

+ (NSString *)dayNameForDay:(NSInteger)dayOfWeek {
    switch (dayOfWeek) {
        case 1: return SLL(@"周一");
        case 2: return SLL(@"周二");
        case 3: return SLL(@"周三");
        case 4: return SLL(@"周四");
        case 5: return SLL(@"周五");
        case 6: return SLL(@"周六");
        case 7: return SLL(@"周日");
        default: return @"";
    }
}

@end
