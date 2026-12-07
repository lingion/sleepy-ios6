#import "SLTimeTableUtils.h"
#import "SLLocalize.h"

@implementation SLTimeTableUtils

+ (NSString *)defaultTimeJson {
    return @"["
        "{\"node\":1,\"start\":\"08:00\",\"end\":\"08:45\"},"
        "{\"node\":2,\"start\":\"08:55\",\"end\":\"09:40\"},"
        "{\"node\":3,\"start\":\"10:00\",\"end\":\"10:45\"},"
        "{\"node\":4,\"start\":\"10:55\",\"end\":\"11:40\"},"
        "{\"node\":5,\"start\":\"14:00\",\"end\":\"14:45\"},"
        "{\"node\":6,\"start\":\"14:55\",\"end\":\"15:40\"},"
        "{\"node\":7,\"start\":\"16:00\",\"end\":\"16:45\"},"
        "{\"node\":8,\"start\":\"16:55\",\"end\":\"17:40\"},"
        "{\"node\":9,\"start\":\"19:00\",\"end\":\"19:45\"},"
        "{\"node\":10,\"start\":\"19:55\",\"end\":\"20:40\"},"
        "{\"node\":11,\"start\":\"20:50\",\"end\":\"21:35\"},"
        "{\"node\":12,\"start\":\"21:45\",\"end\":\"22:30\"}"
    "]";
}

+ (NSInteger)parseMinutes:(NSString *)hhmm {
    if (!hhmm) return -1;
    NSArray *parts = [hhmm componentsSeparatedByString:@":"];
    if (parts.count != 2) return -1;
    NSInteger h = [parts[0] integerValue];
    NSInteger m = [parts[1] integerValue];
    if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
    return h * 60 + m;
}

+ (NSString *)formatMinutes:(NSInteger)minutes {
    NSInteger clamped = MAX(0, MIN(23 * 60 + 59, minutes));
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(clamped / 60), (long)(clamped % 60)];
}

+ (NSArray *)parseNodes:(NSString *)timeJson {
    if (!timeJson || timeJson.length == 0) return @[];
    NSData *data = [timeJson dataUsingEncoding:NSUTF8StringEncoding];
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSArray class]]) return @[];

    NSMutableArray *out = [NSMutableArray array];
    NSInteger idx = 1;
    for (id item in (NSArray *)obj) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)item;
        NSInteger node = d[@"node"] ? [d[@"node"] integerValue] : idx;
        NSString *start = [d[@"start"] isKindOfClass:[NSString class]] ? d[@"start"] : @"08:00";
        NSString *end = [d[@"end"] isKindOfClass:[NSString class]] ? d[@"end"] : @"08:45";
        NSInteger sm = [self parseMinutes:start];
        NSInteger em = [self parseMinutes:end];
        if (sm < 0 || em < 0) continue;

        SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
        nt.node = node;
        nt.start = [self formatMinutes:sm];
        nt.end = [self formatMinutes:em];
        nt.startMinutes = sm;
        nt.endMinutes = em;
        [out addObject:nt];
        idx++;
    }
    [out sortUsingComparator:^NSComparisonResult(SLNodeTime *a, SLNodeTime *b) {
        if (a.node < b.node) return NSOrderedAscending;
        if (a.node > b.node) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return out;
}

+ (NSArray *)timeSlotsForTable:(SLTimeTable *)table {
    NSArray *parsed = [self parseNodes:table.timeJson];
    if (parsed.count == 0) parsed = [self parseNodes:[self defaultTimeJson]];
    NSInteger count = MAX(1, table.nodesPerDay);
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:count];
    for (NSInteger n = 1; n <= count; n++) {
        SLNodeTime *found = nil;
        for (SLNodeTime *nt in parsed) {
            if (nt.node == n) { found = nt; break; }
        }
        if (found) {
            [out addObject:found];
        } else {
            SLNodeTime *prev = [out lastObject];
            NSInteger sm = prev ? (prev.endMinutes + 10) : (8 * 60);
            NSInteger em = sm + 45;
            SLNodeTime *gen = [[[SLNodeTime alloc] init] autorelease];
            gen.node = n;
            gen.startMinutes = sm;
            gen.endMinutes = em;
            gen.start = [self formatMinutes:sm];
            gen.end = [self formatMinutes:em];
            [out addObject:gen];
        }
    }
    return out;
}

+ (NSString *)serializeNodes:(NSArray *)nodes {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:nodes.count];
    for (SLNodeTime *nt in nodes) {
        [arr addObject:@{
            @"node": @(nt.node),
            @"start": nt.start ?: @"08:00",
            @"end": nt.end ?: @"08:45"
        }];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    if (!data) return [self defaultTimeJson];
    return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}

+ (NSString *)smartPeriodJsonWithMorningStart:(NSString *)mStart
                               afternoonStart:(NSString *)aStart
                                 eveningStart:(NSString *)eStart
                                     duration:(NSInteger)duration
                                   shortBreak:(NSInteger)shortBreak
                                    longBreak:(NSInteger)longBreak
                                  morningCount:(NSInteger)mCount
                                afternoonCount:(NSInteger)aCount
                                  eveningCount:(NSInteger)eCount {
    NSMutableArray *nodes = [NSMutableArray array];
    NSInteger nodeNum = 1;
    NSArray *blocks = @[
        @{@"start": mStart ?: @"08:00", @"count": @(mCount)},
        @{@"start": aStart ?: @"14:00", @"count": @(aCount)},
        @{@"start": eStart ?: @"19:00", @"count": @(eCount)}
    ];
    for (NSDictionary *blk in blocks) {
        NSInteger cur = [self parseMinutes:blk[@"start"]];
        if (cur < 0) cur = 8 * 60;
        NSInteger cnt = [blk[@"count"] integerValue];
        for (NSInteger i = 0; i < cnt; i++) {
            SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
            nt.node = nodeNum++;
            nt.startMinutes = cur;
            nt.endMinutes = cur + duration;
            nt.start = [self formatMinutes:nt.startMinutes];
            nt.end = [self formatMinutes:nt.endMinutes];
            [nodes addObject:nt];
            NSInteger gap = ((i + 1) % 2 == 0) ? longBreak : shortBreak;
            cur = nt.endMinutes + gap;
        }
    }
    return [self serializeNodes:nodes];
}

+ (NSString *)timeRangeTextForCourse:(SLCourse *)course inTable:(SLTimeTable *)table {
    if ((course.ownTime || course.isIrregularTime) && course.startTime.length > 0 && course.endTime.length > 0) {
        return [NSString stringWithFormat:@"%@-%@", course.startTime, course.endTime];
    }
    NSArray *slots = [self timeSlotsForTable:table];
    NSInteger endNode = course.startNode + MAX(1, course.step) - 1;
    SLNodeTime *startSlot = nil;
    SLNodeTime *endSlot = nil;
    for (SLNodeTime *nt in slots) {
        if (nt.node == course.startNode) startSlot = nt;
        if (nt.node == endNode) endSlot = nt;
    }
    if (startSlot && endSlot) {
        return [NSString stringWithFormat:@"%@-%@", startSlot.start, endSlot.end];
    }
    return [NSString stringWithFormat:SLL(@"第%ld-%ld节"), (long)course.startNode, (long)endNode];
}

+ (NSString *)periodHeaderTextForNode:(NSInteger)node style:(NSString *)style {
    if ([style isEqualToString:@"chinese"]) {
        NSArray *cn = @[@"", @"一", @"二", @"三", @"四", @"五", @"六", @"七", @"八", @"九", @"十", @"十一", @"十二", @"十三", @"十四", @"十五", @"十六"];
        if (node > 0 && node < (NSInteger)cn.count) return cn[node];
    } else if ([style isEqualToString:@"circled"]) {
        NSArray *circ = @[@"", @"①", @"②", @"③", @"④", @"⑤", @"⑥", @"⑦", @"⑧", @"⑨", @"⑩", @"⑪", @"⑫", @"⑬", @"⑭", @"⑮", @"⑯"];
        if (node > 0 && node < (NSInteger)circ.count) return circ[node];
    } else if ([style isEqualToString:@"roman"]) {
        NSArray *rom = @[@"", @"I", @"II", @"III", @"IV", @"V", @"VI", @"VII", @"VIII", @"IX", @"X", @"XI", @"XII", @"XIII", @"XIV", @"XV", @"XVI"];
        if (node > 0 && node < (NSInteger)rom.count) return rom[node];
    }
    return [NSString stringWithFormat:@"%ld", (long)node];
}

@end
