#import <Foundation/Foundation.h>
#import "SLModels.h"

@interface SLDatabase : NSObject

+ (instancetype)shared;
- (instancetype)initWithPath:(NSString *)path;

// TimeTables
- (NSArray *)allTimeTables;
- (SLTimeTable *)defaultTimeTable;
- (SLTimeTable *)timeTableWithId:(long long)tableId;
- (SLTimeTable *)hydratedTimeTableWithId:(long long)tableId;
- (long long)saveTimeTable:(SLTimeTable *)table;
- (BOOL)setDefaultTimeTableId:(long long)tableId;
- (BOOL)deleteTimeTableWithId:(long long)tableId;

// PeriodTables
- (NSArray *)allPeriodTables;
- (SLPeriodTable *)periodTableWithId:(long long)periodTableId;
- (long long)savePeriodTable:(SLPeriodTable *)pt;
- (BOOL)deletePeriodTableWithId:(long long)periodTableId;
- (BOOL)bindTimeTableId:(long long)tableId toPeriodTableId:(long long)periodTableId;

// Courses
- (NSArray *)coursesForTableId:(long long)tableId;
- (NSArray *)coursesForTableId:(long long)tableId week:(NSInteger)week startDate:(NSString *)startDate;
- (NSArray *)coursesForTableId:(long long)tableId date:(NSDate *)date startDate:(NSString *)startDate;
- (NSArray *)conflictingCoursesForCandidate:(SLCourse *)candidate;
- (long long)saveCourse:(SLCourse *)course;
- (void)saveCourses:(NSArray *)courses replacingTableId:(long long)tableId;
- (BOOL)deleteCourseWithId:(long long)courseId;
- (BOOL)deleteCoursesWithGroupId:(NSString *)groupId inTableId:(long long)tableId;
- (BOOL)deleteAllCoursesInTableId:(long long)tableId;

// Calendar Import Records
- (NSArray *)calendarRecordsForTableId:(long long)tableId;
- (long long)saveCalendarRecord:(SLCalendarImportRecord *)rec;
- (BOOL)deleteCalendarRecordsForTableId:(long long)tableId;

@end
