#import <Foundation/Foundation.h>
#import "SLModels.h"

@interface SLTimeTableUtils : NSObject

+ (NSString *)defaultTimeJson;
+ (NSArray *)parseNodes:(NSString *)timeJson; // NSArray<SLNodeTime *>
+ (NSArray *)timeSlotsForTable:(SLTimeTable *)table; // NSArray<SLNodeTime *>
+ (NSString *)serializeNodes:(NSArray *)nodes;
+ (NSInteger)parseMinutes:(NSString *)hhmm; // -1 if invalid
+ (NSString *)formatMinutes:(NSInteger)minutes;
+ (NSString *)smartPeriodJsonWithMorningStart:(NSString *)mStart
                               afternoonStart:(NSString *)aStart
                                 eveningStart:(NSString *)eStart
                                     duration:(NSInteger)duration
                                   shortBreak:(NSInteger)shortBreak
                                    longBreak:(NSInteger)longBreak
                                  morningCount:(NSInteger)mCount
                                afternoonCount:(NSInteger)aCount
                                  eveningCount:(NSInteger)eCount;
+ (NSString *)timeRangeTextForCourse:(SLCourse *)course inTable:(SLTimeTable *)table;
+ (NSString *)periodHeaderTextForNode:(NSInteger)node style:(NSString *)style;

@end
