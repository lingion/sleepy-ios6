#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SLHolidayKind) {
    SLHolidayKindNormal = 0,
    SLHolidayKindHoliday = 1,
    SLHolidayKindWorkdayMakeup = 2,
    // 仅由 reminderKindForDate: 返回，对应安卓提醒规则里的另外两类。
    SLHolidayKindTransferHoliday = 3,
    SLHolidayKindOrdinaryWeekend = 4
};

@interface SLHolidayManager : NSObject
+ (SLHolidayKind)kindForDateString:(NSString *)yyyyMMdd;
// 与安卓 HolidayReminderPolicy 对齐：在法定节假日与普通周末之上再把
// 「被调休成放假的日期」单独分出来，供提醒规则逐类开关。
+ (SLHolidayKind)reminderKindForDate:(NSDate *)date;
+ (NSDate *)courseDateForDate:(NSDate *)date;
+ (NSDate *)sourceDateForTargetDate:(NSDate *)date;
+ (BOOL)shouldGreyDate:(NSDate *)date;
+ (NSString *)holidayNameForDateString:(NSString *)yyyyMMdd;
@end
