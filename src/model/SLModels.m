#import "SLModels.h"
#import "SLTimeTableUtils.h"
#import "SLLocalize.h"

@implementation SLNodeTime
- (void)dealloc {
    [_start release];
    [_end release];
    [super dealloc];
}
@end

@implementation SLPeriodTable
- (instancetype)init {
    self = [super init];
    if (self) {
        _name = [SLL(@"默认作息") copy];
        _nodesPerDay = 12;
        _timeJson = [SLTimeTableUtils.defaultTimeJson copy];
        _smartConfigJson = [@"" copy];
        _createdAt = (long long)([[NSDate date] timeIntervalSince1970] * 1000.0);
    }
    return self;
}
- (void)dealloc {
    [_name release];
    [_timeJson release];
    [_smartConfigJson release];
    [super dealloc];
}
@end

@implementation SLTimeTable
- (instancetype)init {
    self = [super init];
    if (self) {
        _name = [SLL(@"我的课表") copy];
        _startDate = [@"2026-09-07" copy];
        _maxWeek = 20;
        _nodesPerDay = 12;
        _timeJson = [SLTimeTableUtils.defaultTimeJson copy];
        _color = [@"#FF6750A4" copy];
        _smartConfigJson = [@"" copy];
        _preBindSnapshotJson = [@"" copy];
        _reminderEnabled = YES;
        _createdAt = (long long)([[NSDate date] timeIntervalSince1970] * 1000.0);
    }
    return self;
}
- (void)dealloc {
    [_name release];
    [_startDate release];
    [_timeJson release];
    [_color release];
    [_smartConfigJson release];
    [_preBindSnapshotJson release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    SLTimeTable *c = [[SLTimeTable allocWithZone:zone] init];
    c.tableId = self.tableId;
    c.name = self.name;
    c.startDate = self.startDate;
    c.maxWeek = self.maxWeek;
    c.nodesPerDay = self.nodesPerDay;
    c.timeJson = self.timeJson;
    c.color = self.color;
    c.isDefault = self.isDefault;
    c.smartConfigJson = self.smartConfigJson;
    c.createdAt = self.createdAt;
    c.periodTableId = self.periodTableId;
    c.preBindSnapshotJson = self.preBindSnapshotJson;
    c.reminderEnabled = self.reminderEnabled;
    return c;
}
- (SLTimeTable *)hydratedWithPeriodTable:(SLPeriodTable *)pt {
    if (!pt) return self;
    SLTimeTable *t = [[self copy] autorelease];
    t.nodesPerDay = pt.nodesPerDay;
    t.timeJson = pt.timeJson;
    t.smartConfigJson = pt.smartConfigJson;
    return t;
}
@end

@implementation SLCourse
- (instancetype)init {
    self = [super init];
    if (self) {
        _groupId = [@"" copy];
        _courseName = [@"" copy];
        _teacher = [@"" copy];
        _room = [@"" copy];
        _note = [@"" copy];
        _day = 1;
        _startNode = 1;
        _step = 2;
        _startWeek = 1;
        _endWeek = 16;
        _type = SLCourseWeekTypeAll;
        _color = [@"#FF6750A4" copy];
        _colorMode = SLCourseColorModeGroup;
        _startTime = [@"" copy];
        _endTime = [@"" copy];
        _alias = [@"" copy];
        _selectedWeeks = [@"" copy];
    }
    return self;
}
- (void)dealloc {
    [_groupId release];
    [_courseName release];
    [_teacher release];
    [_room release];
    [_note release];
    [_color release];
    [_startTime release];
    [_endTime release];
    [_alias release];
    [_fixedDate release];
    [_selectedWeeks release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    SLCourse *c = [[SLCourse allocWithZone:zone] init];
    c.courseId = self.courseId;
    c.groupId = self.groupId;
    c.tableId = self.tableId;
    c.courseName = self.courseName;
    c.teacher = self.teacher;
    c.room = self.room;
    c.note = self.note;
    c.day = self.day;
    c.startNode = self.startNode;
    c.step = self.step;
    c.startWeek = self.startWeek;
    c.endWeek = self.endWeek;
    c.type = self.type;
    c.color = self.color;
    c.colorMode = self.colorMode;
    c.isIrregularNode = self.isIrregularNode;
    c.isIrregularTime = self.isIrregularTime;
    c.ownTime = self.ownTime;
    c.startTime = self.startTime;
    c.endTime = self.endTime;
    c.alias = self.alias;
    c.credit = self.credit;
    c.level = self.level;
    c.fixedDate = self.fixedDate;
    c.selectedWeeks = self.selectedWeeks;
    return c;
}
- (NSString *)displayNameUseAlias:(BOOL)useAlias {
    if (useAlias && self.alias.length > 0) return self.alias;
    return self.courseName;
}
- (BOOL)matchesWeek:(NSInteger)week {
    if (self.fixedDate.length > 0) return YES; // handled by date matching
    if (week < self.startWeek || week > self.endWeek) return NO;
    if (self.type == SLCourseWeekTypeOdd) return (week % 2) == 1;
    if (self.type == SLCourseWeekTypeEven) return (week % 2) == 0;
    if (self.type == SLCourseWeekTypeSelected && self.selectedWeeks.length > 0) {
        NSArray *parts = [self.selectedWeeks componentsSeparatedByString:@","];
        NSString *target = [NSString stringWithFormat:@"%ld", (long)week];
        return [parts containsObject:target];
    }
    return YES;
}
- (NSArray *)selectedWeekNumbers {
    if (self.type != SLCourseWeekTypeSelected || self.selectedWeeks.length == 0) return @[];
    NSMutableSet *weeks = [NSMutableSet set];
    for (NSString *part in [self.selectedWeeks componentsSeparatedByString:@","]) {
        if ([part integerValue] > 0) [weeks addObject:@([part integerValue])];
    }
    return [[weeks allObjects] sortedArrayUsingSelector:@selector(compare:)];
}
- (NSArray *)weekRanges {
    NSArray *weeks = [self selectedWeekNumbers];
    if (weeks.count == 0) return @[@[@(self.startWeek), @(self.endWeek)]];
    NSMutableArray *ranges = [NSMutableArray array];
    NSInteger start = [weeks[0] integerValue], prev = start;
    for (NSUInteger i = 1; i <= weeks.count; i++) {
        NSInteger w = i < weeks.count ? [weeks[i] integerValue] : -1;
        if (w != prev + 1) {
            [ranges addObject:@[@(start), @(prev)]];
            start = w;
        }
        prev = w;
    }
    return ranges;
}
- (NSString *)weekRangeText {
    BOOL listed = [self selectedWeekNumbers].count > 0;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSArray *r in [self weekRanges]) {
        if (listed && [r[0] isEqual:r[1]]) [parts addObject:[r[0] stringValue]];
        else [parts addObject:[NSString stringWithFormat:@"%@-%@", r[0], r[1]]];
    }
    return [parts componentsJoinedByString:@","];
}
@end

@implementation SLCourseColor
- (void)dealloc {
    [_groupId release];
    [_color release];
    [super dealloc];
}
@end

@implementation SLCalendarImportRecord
- (void)dealloc {
    [_calendarId release];
    [_eventId release];
    [_courseGroupId release];
    [super dealloc];
}
@end

@implementation SLCustomTheme
- (void)dealloc {
    [_themeId release];
    [_name release];
    [_primaryHex release];
    [_secondaryHex release];
    [_tertiaryHex release];
    [super dealloc];
}
@end
