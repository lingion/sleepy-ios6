#import <Foundation/Foundation.h>
#import "SLModels.h"

@interface SLParseResult : NSObject
@property (nonatomic, copy) NSString *tableName;
@property (nonatomic, copy) NSString *startDate;
@property (nonatomic, assign) NSInteger maxWeek;
@property (nonatomic, assign) NSInteger nodesPerDay;
@property (nonatomic, copy) NSString *timeJson;
@property (nonatomic, retain) NSArray *courses;      // NSArray<SLCourse *>
/// issue#40: independent period-table block (P / Pd / Pn). nil when the text
/// carries no period-table block. Non-nil makes a pure-P text a valid parse.
@property (nonatomic, retain) SLPeriodTable *periodTable;
@property (nonatomic, retain) NSArray *droppedLines; // NSArray<NSString *>
@property (nonatomic, retain) NSArray *warnings;     // NSArray<NSString *>
@end

@interface SLScheduleParser : NSObject
/// Parses #sleepy-v1, WakeUp JSON, WakeUp share text, ICS, CSV, or plain text.
+ (SLParseResult *)parseText:(NSString *)text defaultTableId:(long long)tableId error:(NSError **)error;
@end

@interface SLScheduleExporter : NSObject
/// File form: body + "\nz|chk=crc32:<8 lowercase hex>".
+ (NSString *)exportSleepyV1:(SLTimeTable *)table courses:(NSArray *)courses;
+ (NSString *)exportWakeUpJson:(SLTimeTable *)table courses:(NSArray *)courses;
+ (NSString *)exportWakeUpShareText:(SLTimeTable *)table courses:(NSArray *)courses;
+ (NSString *)exportNativeShareText:(SLTimeTable *)table courses:(NSArray *)courses;
+ (NSString *)exportPeriodShareText:(SLPeriodTable *)periodTable;
+ (NSString *)exportICS:(SLTimeTable *)table courses:(NSArray *)courses;
+ (NSString *)exportCSV:(SLTimeTable *)table courses:(NSArray *)courses;
@end
