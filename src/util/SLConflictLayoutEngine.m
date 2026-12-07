#import "SLConflictLayoutEngine.h"
#import "SLModels.h"
#import "SLTimeTableUtils.h"

@implementation SLConflictCluster
- (void)dealloc {
    [_courses release];
    [super dealloc];
}
@end

@implementation SLConflictLayoutEngine

+ (NSArray *)clustersForCourses:(NSArray *)courses {
    NSMutableDictionary *byDay = [NSMutableDictionary dictionary];
    for (SLCourse *c in courses) {
        NSNumber *k = @(c.day);
        NSMutableArray *arr = byDay[k];
        if (!arr) {
            arr = [NSMutableArray array];
            byDay[k] = arr;
        }
        [arr addObject:c];
    }

    NSMutableArray *clusters = [NSMutableArray array];
    for (NSNumber *dayKey in byDay) {
        NSMutableArray *dayCourses = [NSMutableArray arrayWithArray:byDay[dayKey]];
        [dayCourses sortUsingComparator:^NSComparisonResult(SLCourse *a, SLCourse *b) {
            if (a.startNode != b.startNode) return a.startNode < b.startNode ? NSOrderedAscending : NSOrderedDescending;
            if (a.step != b.step) return a.step > b.step ? NSOrderedAscending : NSOrderedDescending;
            return a.courseId < b.courseId ? NSOrderedAscending : NSOrderedDescending;
        }];

        SLConflictCluster *cur = nil;
        for (SLCourse *c in dayCourses) {
            NSInteger cEnd = c.startNode + MAX(1, c.step) - 1;
            if (!cur || c.startNode > cur.endNode) {
                cur = [[[SLConflictCluster alloc] init] autorelease];
                cur.day = [dayKey integerValue];
                cur.startNode = c.startNode;
                cur.endNode = cEnd;
                cur.courses = @[c];
                [clusters addObject:cur];
            } else {
                cur.endNode = MAX(cur.endNode, cEnd);
                cur.courses = [cur.courses arrayByAddingObject:c];
            }
        }
    }
    return clusters;
}

+ (NSArray *)timeRangeForCourse:(SLCourse *)c timeJson:(NSString *)timeJson {
    if ((c.ownTime || c.isIrregularTime) && c.startTime.length > 0 && c.endTime.length > 0) {
        return @[c.startTime, c.endTime];
    }
    NSArray *nodes = [SLTimeTableUtils parseNodes:timeJson];
    SLNodeTime *first = nil;
    SLNodeTime *last = nil;
    NSInteger endNode = c.startNode + MAX(1, c.step) - 1;
    for (SLNodeTime *nt in nodes) {
        if (nt.node == c.startNode) first = nt;
        if (nt.node == endNode) last = nt;
    }
    if (!first || !last) return nil;
    return @[first.start ?: @"", last.end ?: @""];
}

+ (NSArray *)laneRowsForCourses:(NSArray *)courses timeJson:(NSString *)timeJson {
    NSMutableArray *prepared = [NSMutableArray array];
    for (SLCourse *c in courses) {
        SLCourse *copy = [c copy];
        if (!c.isIrregularNode && c.ownTime && c.startTime.length > 0 && c.endTime.length > 0 && timeJson.length > 0) {
            NSArray *nodes = [SLTimeTableUtils parseNodes:timeJson];
            NSInteger startStart = [SLTimeTableUtils parseMinutes:c.startTime];
            NSInteger endEnd = [SLTimeTableUtils parseMinutes:c.endTime];
            if (startStart >= 0 && endEnd > startStart) {
                NSInteger startIdx = -1;
                for (NSUInteger i = 0; i < nodes.count; i++) {
                    SLNodeTime *nt = nodes[i];
                    if ([SLTimeTableUtils parseMinutes:nt.start] <= startStart) startIdx = (NSInteger)i;
                }
                if (startIdx < 0) startIdx = 0;
                NSInteger endIdx = startIdx;
                for (NSInteger i = startIdx + 1; i < (NSInteger)nodes.count; i++) {
                    SLNodeTime *nt = nodes[i];
                    if ([SLTimeTableUtils parseMinutes:nt.start] < endEnd) endIdx = i;
                }
                NSInteger startNode = [(SLNodeTime *)nodes[startIdx] node];
                NSInteger endNode = [(SLNodeTime *)nodes[endIdx] node];
                if (endNode >= startNode) {
                    copy.startNode = startNode;
                    copy.step = endNode - startNode + 1;
                }
            }
        }
        [prepared addObject:copy];
    }

    NSMutableDictionary *byDay = [NSMutableDictionary dictionary];
    for (SLCourse *c in prepared) {
        NSNumber *key = @(c.day);
        NSMutableArray *arr = byDay[key];
        if (!arr) arr = [NSMutableArray array];
        [arr addObject:c];
        byDay[key] = arr;
    }

    NSMutableArray *out = [NSMutableArray array];
    for (NSNumber *dayKey in byDay) {
        NSMutableArray *sorted = [NSMutableArray arrayWithArray:byDay[dayKey]];
        [sorted sortUsingComparator:^NSComparisonResult(SLCourse *a, SLCourse *b) {
            if (a.startNode != b.startNode) return a.startNode < b.startNode ? NSOrderedAscending : NSOrderedDescending;
            if (a.step != b.step) return a.step < b.step ? NSOrderedAscending : NSOrderedDescending;
            return a.courseId < b.courseId ? NSOrderedAscending : NSOrderedDescending;
        }];
        NSMutableArray *regions = [NSMutableArray array];
        for (SLCourse *c in sorted) {
            NSArray *range = [self timeRangeForCourse:c timeJson:timeJson];
            BOOL canJoin = NO;
            if (regions.count) {
                SLCourse *last = [regions.lastObject lastObject];
                NSArray *lastRange = [self timeRangeForCourse:last timeJson:timeJson];
                if (range && lastRange) {
                    canJoin = [range[0] compare:lastRange[1]] == NSOrderedAscending;
                } else if (!range && !lastRange) {
                    canJoin = c.startNode <= last.startNode + MAX(1, last.step) - 1;
                }
            }
            if (canJoin) {
                [regions.lastObject addObject:c];
            } else {
                [regions addObject:[NSMutableArray arrayWithObject:c]];
            }
        }
        for (NSMutableArray *region in regions) {
            NSArray *lanes = [self chainGroupsForCluster:region];
            if (lanes.count <= 1) {
                for (SLCourse *c in region) [out addObject:@[[NSArray arrayWithObject:c], [NSNull null], @1]];
                continue;
            }
            NSMutableDictionary *laneOf = [NSMutableDictionary dictionary];
            for (NSUInteger li = 0; li < lanes.count; li++) {
                for (SLCourse *c in lanes[li]) laneOf[@(c.courseId)] = @(li);
            }
            [out addObject:@[region, laneOf, @(lanes.count)]];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        SLCourse *ca = [a[0] firstObject];
        SLCourse *cb = [b[0] firstObject];
        return ca.startNode < cb.startNode ? NSOrderedAscending : NSOrderedDescending;
    }];
    return out;
}

+ (NSArray *)chainGroupsForCluster:(NSArray *)courses {
    NSMutableArray *remaining = [NSMutableArray arrayWithArray:courses];
    NSMutableArray *layers = [NSMutableArray array];
    while (remaining.count > 0) {
        NSMutableArray *sorted = [NSMutableArray arrayWithArray:remaining];
        [sorted sortUsingComparator:^NSComparisonResult(SLCourse *a, SLCourse *b) {
            if (a.startNode != b.startNode) return a.startNode < b.startNode ? NSOrderedAscending : NSOrderedDescending;
            if (a.step != b.step) return a.step < b.step ? NSOrderedAscending : NSOrderedDescending;
            return a.courseId < b.courseId ? NSOrderedAscending : NSOrderedDescending;
        }];
        NSMutableArray *layer = [NSMutableArray array];
        NSInteger currentEnd = -1;
        for (SLCourse *course in sorted) {
            NSInteger endNode = course.startNode + MAX(1, course.step) - 1;
            if (course.startNode > currentEnd) {
                [layer addObject:course];
                currentEnd = endNode;
            }
        }
        [layers addObject:layer];
        [remaining removeObjectsInArray:layer];
    }
    return layers;
}

@end
