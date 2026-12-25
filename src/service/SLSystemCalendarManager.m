#import "SLSystemCalendarManager.h"
#import <EventKit/EventKit.h>
#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLLocalize.h"

@implementation SLSystemCalendarManager

+ (void)syncTable:(SLTimeTable *)table completion:(SLCalendarSyncBlock)completion {
    EKEventStore *store = [[[EKEventStore alloc] init] autorelease];
    SLCalendarSyncBlock cb = [[completion copy] autorelease];
    [store requestAccessToEntityType:EKEntityTypeEvent completion:^(BOOL granted, NSError *error) {
        if (!granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (cb) cb(NO, 0, error ?: [NSError errorWithDomain:@"SLCalendar" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"未授予日历权限")}]);
            });
            return;
        }

        // Remove old synced events first
        NSArray *oldRecs = [[SLDatabase shared] calendarRecordsForTableId:table.tableId];
        for (SLCalendarImportRecord *rec in oldRecs) {
            EKEvent *ev = [store eventWithIdentifier:rec.eventId];
            if (ev) [store removeEvent:ev span:EKSpanThisEvent commit:NO error:nil];
        }
        [[SLDatabase shared] deleteCalendarRecordsForTableId:table.tableId];

        EKCalendar *cal = [store defaultCalendarForNewEvents];
        NSArray *courses = [[SLDatabase shared] coursesForTableId:table.tableId];
        NSArray *slots = [SLTimeTableUtils timeSlotsForTable:table];
        NSInteger count = 0;

        for (SLCourse *c in courses) {
            NSString *startClock = @"08:00";
            NSString *endClock = @"09:40";
            if ((c.ownTime || c.isIrregularTime) && c.startTime.length > 0 && c.endTime.length > 0) {
                startClock = c.startTime;
                endClock = c.endTime;
            } else {
                NSInteger endNode = c.startNode + MAX(1, c.step) - 1;
                for (SLNodeTime *nt in slots) {
                    if (nt.node == c.startNode) startClock = nt.start;
                    if (nt.node == endNode) endClock = nt.end;
                }
            }
            NSInteger sm = MAX(0, [SLTimeTableUtils parseMinutes:startClock]);
            NSInteger em = MAX(sm + 30, [SLTimeTableUtils parseMinutes:endClock]);

            NSDate *fixed = [SLDateUtils parseDate:c.fixedDate];
            for (NSInteger w = c.startWeek; w <= (fixed ? c.startWeek : c.endWeek); w++) {
                if (![c matchesWeek:w]) continue;
                NSDate *day = fixed ?: [SLDateUtils dateForWeek:w dayOfWeek:c.day startDate:table.startDate];
                if (!day) continue;
                NSDateComponents *dc = [[SLDateUtils gregorianCalendar] components:(NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit) fromDate:day];
                dc.hour = sm / 60; dc.minute = sm % 60; dc.second = 0;
                NSDate *startDate = [[SLDateUtils gregorianCalendar] dateFromComponents:dc];
                dc.hour = em / 60; dc.minute = em % 60;
                NSDate *endDate = [[SLDateUtils gregorianCalendar] dateFromComponents:dc];

                EKEvent *ev = [EKEvent eventWithEventStore:store];
                ev.calendar = cal;
                ev.title = c.courseName;
                ev.location = c.room;
                ev.notes = c.teacher.length > 0 ? [NSString stringWithFormat:SLL(@"教师: %@\n%@"), c.teacher, c.note ?: @""] : c.note;
                ev.startDate = startDate;
                ev.endDate = endDate;

                if ([store saveEvent:ev span:EKSpanThisEvent commit:NO error:nil]) {
                    SLCalendarImportRecord *rec = [[[SLCalendarImportRecord alloc] init] autorelease];
                    rec.tableId = table.tableId;
                    rec.calendarId = cal.calendarIdentifier ?: @"";
                    rec.eventId = ev.eventIdentifier ?: @"";
                    rec.courseGroupId = c.groupId ?: @"";
                    [[SLDatabase shared] saveCalendarRecord:rec];
                    count++;
                }
            }
        }
        NSError *commitErr = nil;
        [store commit:&commitErr];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cb) cb(commitErr == nil, count, commitErr);
        });
    }];
}

+ (void)removeSyncedEventsForTable:(SLTimeTable *)table completion:(SLCalendarSyncBlock)completion {
    EKEventStore *store = [[[EKEventStore alloc] init] autorelease];
    SLCalendarSyncBlock cb = [[completion copy] autorelease];
    [store requestAccessToEntityType:EKEntityTypeEvent completion:^(BOOL granted, NSError *error) {
        if (!granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (cb) cb(NO, 0, error);
            });
            return;
        }
        NSArray *oldRecs = [[SLDatabase shared] calendarRecordsForTableId:table.tableId];
        NSInteger removed = 0;
        for (SLCalendarImportRecord *rec in oldRecs) {
            EKEvent *ev = [store eventWithIdentifier:rec.eventId];
            if (ev && [store removeEvent:ev span:EKSpanThisEvent commit:NO error:nil]) {
                removed++;
            }
        }
        [store commit:nil];
        [[SLDatabase shared] deleteCalendarRecordsForTableId:table.tableId];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (cb) cb(YES, removed, nil);
        });
    }];
}

@end
