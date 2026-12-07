#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SLCourseColorMode) {
    SLCourseColorModeGroup = 0,
    SLCourseColorModeAuto = 1,
    SLCourseColorModeCustom = 2
};

typedef NS_ENUM(NSInteger, SLCourseWeekType) {
    SLCourseWeekTypeAll = 0,
    SLCourseWeekTypeOdd = 1,
    SLCourseWeekTypeEven = 2,
    SLCourseWeekTypeSelected = 3
};

@interface SLNodeTime : NSObject
@property (nonatomic, assign) NSInteger node;
@property (nonatomic, copy) NSString *start; // "HH:mm"
@property (nonatomic, copy) NSString *end;   // "HH:mm"
@property (nonatomic, assign) NSInteger startMinutes;
@property (nonatomic, assign) NSInteger endMinutes;
@end

@interface SLPeriodTable : NSObject
@property (nonatomic, assign) long long periodTableId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) NSInteger nodesPerDay;
@property (nonatomic, copy) NSString *timeJson;
@property (nonatomic, copy) NSString *smartConfigJson;
@property (nonatomic, assign) BOOL isDefault;
@property (nonatomic, assign) long long createdAt;
@end

@interface SLTimeTable : NSObject <NSCopying>
@property (nonatomic, assign) long long tableId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *startDate; // yyyy-MM-dd
@property (nonatomic, assign) NSInteger maxWeek;
@property (nonatomic, assign) NSInteger nodesPerDay;
@property (nonatomic, copy) NSString *timeJson;
@property (nonatomic, copy) NSString *color;
@property (nonatomic, assign) BOOL isDefault;
@property (nonatomic, copy) NSString *smartConfigJson;
@property (nonatomic, assign) long long createdAt;
@property (nonatomic, assign) long long periodTableId; // 0 = unbound
@property (nonatomic, copy) NSString *preBindSnapshotJson;
@property (nonatomic, assign) BOOL reminderEnabled;

- (SLTimeTable *)hydratedWithPeriodTable:(SLPeriodTable *)pt;
@end

@interface SLCourse : NSObject <NSCopying>
@property (nonatomic, assign) long long courseId;
@property (nonatomic, copy) NSString *groupId;
@property (nonatomic, assign) long long tableId;
@property (nonatomic, copy) NSString *courseName;
@property (nonatomic, copy) NSString *teacher;
@property (nonatomic, copy) NSString *room;
@property (nonatomic, copy) NSString *note;
@property (nonatomic, assign) NSInteger day;        // 1..7 (Mon=1)
@property (nonatomic, assign) NSInteger startNode;  // 1-based
@property (nonatomic, assign) NSInteger step;       // >= 1
@property (nonatomic, assign) NSInteger startWeek;
@property (nonatomic, assign) NSInteger endWeek;
@property (nonatomic, assign) SLCourseWeekType type;
@property (nonatomic, copy) NSString *color;
@property (nonatomic, assign) SLCourseColorMode colorMode;
@property (nonatomic, assign) BOOL isIrregularNode;
@property (nonatomic, assign) BOOL isIrregularTime;
@property (nonatomic, assign) BOOL ownTime;
@property (nonatomic, copy) NSString *startTime;
@property (nonatomic, copy) NSString *endTime;
@property (nonatomic, copy) NSString *alias;
@property (nonatomic, assign) double credit;
@property (nonatomic, assign) NSInteger level;
@property (nonatomic, copy) NSString *fixedDate;     // yyyy-MM-dd or nil
@property (nonatomic, copy) NSString *selectedWeeks; // "3,5,7" or ""

- (NSString *)displayNameUseAlias:(BOOL)useAlias;
- (BOOL)matchesWeek:(NSInteger)week;
@end

@interface SLCourseColor : NSObject
@property (nonatomic, assign) long long tableId;
@property (nonatomic, copy) NSString *groupId;
@property (nonatomic, copy) NSString *color;
@property (nonatomic, assign) NSInteger colorMode;
@end

@interface SLCalendarImportRecord : NSObject
@property (nonatomic, assign) long long recordId;
@property (nonatomic, assign) long long tableId;
@property (nonatomic, copy) NSString *calendarId;
@property (nonatomic, copy) NSString *eventId;
@property (nonatomic, copy) NSString *courseGroupId;
@end

@interface SLCustomTheme : NSObject
@property (nonatomic, copy) NSString *themeId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *primaryHex;
@property (nonatomic, copy) NSString *secondaryHex;
@property (nonatomic, copy) NSString *tertiaryHex;
@property (nonatomic, assign) double surfaceHue;
@property (nonatomic, assign) double surfaceChroma;
@property (nonatomic, assign) long long createdAt;
@end
