#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SLSemesterStatus) {
    SLSemesterStatusBeforeStart = 0,
    SLSemesterStatusInRange = 1,
    SLSemesterStatusAfterEnd = 2
};

@interface SLDateUtils : NSObject

+ (NSCalendar *)gregorianCalendar;
+ (NSDate *)parseDate:(NSString *)yyyyMMdd;
+ (NSString *)formatDate:(NSDate *)date;
+ (NSString *)formatMonthDay:(NSDate *)date;
+ (NSString *)formatLongMonthDay:(NSDate *)date;
+ (NSDate *)mondayOfDate:(NSDate *)date;
+ (NSString *)normalizeStartDate:(NSString *)yyyyMMdd;
+ (NSInteger)currentWeekForStartDate:(NSString *)startDate today:(NSDate *)today;
+ (SLSemesterStatus)semesterStatusForStartDate:(NSString *)startDate maxWeek:(NSInteger)maxWeek today:(NSDate *)today;
+ (NSDate *)dateForWeek:(NSInteger)week dayOfWeek:(NSInteger)dayOfWeek startDate:(NSString *)startDate;
+ (NSInteger)dayOfWeekForDate:(NSDate *)date; // 1=Mon .. 7=Sun
+ (NSString *)dayNameForDay:(NSInteger)dayOfWeek;

@end
