#import <Foundation/Foundation.h>
#import <assert.h>
#import "SLModels.h"
#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLCourseColorUtil.h"
#import "SLScheduleParser.h"
#import "SLConflictLayoutEngine.h"
#import "SLWebDAVService.h"
#import "SLAppPrefs.h"
#import "SLUndoManager.h"
#import "SLVersionUtils.h"
#import "SLUpdateInfo.h"
#import "SLMarkdownBlocks.h"
#import "SLLocalize.h"

static void testDateUtils(void) {
    // 2026-09-08 is Tuesday -> mondayOf should be 2026-09-07
    assert([[SLDateUtils normalizeStartDate:@"2026-09-08"] isEqualToString:@"2026-09-07"]);
    NSDate *w2d3 = [SLDateUtils dateForWeek:2 dayOfWeek:3 startDate:@"2026-09-07"];
    assert([[SLDateUtils formatDate:w2d3] isEqualToString:@"2026-09-16"]);
    assert([SLDateUtils currentWeekForStartDate:@"2026-09-07" today:w2d3] == 2);
}

static void testGoldenAngleHash(void) {
    assert([SLCourseColorUtil javaHash:@"高等数学"] != 0);
    double h1 = [SLCourseColorUtil stableHueForGroupId:@"高等数学"];
    double h2 = [SLCourseColorUtil stableHueForGroupId:@"大学英语"];
    assert(h1 >= 0.0 && h1 < 360.0);
    assert(fabs(h1 - h2) > 1.0);
}

static void testParsersAndRoundTrip(void) {
    NSString *v1 = @"#sleepy-v1\nT|测试课表|2026-09-07|20|12\nC|高等数学|张三|A101|1|1-2|1-16|0|#FF42A5F5|必带教材|高数\n";
    NSError *err = nil;
    SLParseResult *r1 = [SLScheduleParser parseText:v1 defaultTableId:1 error:&err];
    assert(r1 != nil && err == nil);
    assert(r1.courses.count == 1);
    SLCourse *c = r1.courses[0];
    assert([c.courseName isEqualToString:@"高等数学"]);
    assert(c.day == 1 && c.startNode == 1 && c.step == 2);
    assert([c.alias isEqualToString:@"高数"]);

    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = r1.tableName;
    t.startDate = r1.startDate;
    NSString *wakeJson = [SLScheduleExporter exportWakeUpJson:t courses:r1.courses];
    SLParseResult *r2 = [SLScheduleParser parseText:wakeJson defaultTableId:1 error:&err];
    assert(r2 != nil && r2.courses.count == 1);

    NSString *ics = [SLScheduleExporter exportICS:t courses:r1.courses];
    assert([ics rangeOfString:@"BEGIN:VEVENT"].location != NSNotFound);
    SLParseResult *r3 = [SLScheduleParser parseText:ics defaultTableId:1 error:&err];
    assert(r3 != nil && r3.courses.count >= 1);
}

static void testAndroidCanonicalAndLegacyRows(void) {
    NSError *err = nil;
    NSString *canonical =
        @"#sleepy-v1\n"
        "T测试课表|2026-09-07|20|12|n=1\n"
        "C高等数学|1|1-2|1-16|张三|A101|1|必带教材|08:00-09:40||高数\n";
    SLParseResult *r = [SLScheduleParser parseText:canonical defaultTableId:1 error:&err];
    assert(r != nil && err == nil);
    assert(r.courses.count == 1);
    SLCourse *c = r.courses[0];
    assert([c.courseName isEqualToString:@"高等数学"]);
    assert(c.day == 1 && c.startNode == 1 && c.step == 2);
    assert([c.alias isEqualToString:@"高数"]);
    assert(c.ownTime && [c.startTime isEqualToString:@"08:00"] && [c.endTime isEqualToString:@"09:40"]);
    assert([c.color isEqualToString:@"#FFEADDFF"]);

    NSString *legacy =
        @"#sleepy-v1\n"
        "T|旧格式|2026-09-07|20|12\n"
        "C|线性代数|李四|B202|2|3-4|1-16|0|#FF42A5F5|无|线代\n";
    err = nil;
    SLParseResult *r2 = [SLScheduleParser parseText:legacy defaultTableId:1 error:&err];
    assert(r2 != nil && err == nil && r2.courses.count == 1);
    SLCourse *c2 = r2.courses[0];
    assert([c2.courseName isEqualToString:@"线性代数"]);
    assert(c2.day == 2 && c2.startNode == 3 && c2.step == 2);
    assert([c2.alias isEqualToString:@"线代"]);
}

static void testPeriodTableBlock(void) {
    NSError *err = nil;
    NSString *pure = @"#sleepy-v1\nP作息表|7|10\nPn1|08:00|08:45\nPn2|08:55|09:40\n";
    SLParseResult *r = [SLScheduleParser parseText:pure defaultTableId:1 error:&err];
    assert(r != nil && err == nil);
    assert(r.courses.count == 0);
    assert(r.periodTable != nil);
    assert([r.periodTable.name isEqualToString:@"作息表"]);
    assert(r.periodTable.nodesPerDay >= 2);
    NSArray *nodes = [SLTimeTableUtils parseNodes:r.periodTable.timeJson];
    assert(nodes.count == 2);

    err = nil;
    SLParseResult *r2 = [SLScheduleParser parseText:@"#sleepy-v1\nP冻结作息|3|12\nPd\n" defaultTableId:1 error:&err];
    assert(r2 != nil && err == nil && r2.periodTable != nil);
    assert([SLTimeTableUtils parseNodes:r2.periodTable.timeJson].count == 12);

    err = nil;
    NSString *shared = [SLScheduleExporter exportPeriodShareText:r.periodTable];
    assert([shared hasPrefix:@"【来自Sleepy】\n作息分享：\n\n<<<SLEEPY-BEGIN>>>\n#sleepy-v1\nP"]);
    SLParseResult *r3 = [SLScheduleParser parseText:shared defaultTableId:1 error:&err];
    assert(r3 != nil && err == nil && r3.periodTable != nil);
}

static void testChecksumAndMarkerShare(void) {
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = @"校验表";
    t.startDate = @"2026-09-07";
    t.maxWeek = 20;
    t.nodesPerDay = 12;
    t.timeJson = [SLTimeTableUtils defaultTimeJson];
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    c.courseName = @"大学物理";
    c.day = 3;
    c.startNode = 1;
    c.step = 2;
    c.startWeek = 1;
    c.endWeek = 16;
    NSArray *courses = @[c];

    NSString *file = [SLScheduleExporter exportSleepyV1:t courses:courses];
    assert([file rangeOfString:@"\nz|chk=crc32:"].location != NSNotFound);
    NSError *err = nil;
    SLParseResult *ok = [SLScheduleParser parseText:file defaultTableId:1 error:&err];
    assert(ok != nil && err == nil && ok.courses.count == 1);
    BOOL checksumWarn = NO;
    for (NSString *w in ok.warnings) if ([w rangeOfString:@"校验和"].location != NSNotFound) checksumWarn = YES;
    assert(!checksumWarn);

    NSRange chkRange = [file rangeOfString:@"z|chk=crc32:"];
    NSMutableString *bad = [[file mutableCopy] autorelease];
    [bad replaceCharactersInRange:NSMakeRange(chkRange.location + chkRange.length, 8) withString:@"00000000"];
    err = nil;
    SLParseResult *badRes = [SLScheduleParser parseText:bad defaultTableId:1 error:&err];
    assert(badRes != nil && err == nil && badRes.courses.count == 1);
    BOOL badWarn = NO;
    for (NSString *w in badRes.warnings) if ([w rangeOfString:@"校验和"].location != NSNotFound) badWarn = YES;
    assert(badWarn);

    NSString *share = [SLScheduleExporter exportNativeShareText:t courses:courses];
    assert([share hasPrefix:@"【来自Sleepy】\n课程分享：\n\n<<<SLEEPY-BEGIN>>>\n#sleepy-v1"]);
    assert([share rangeOfString:@"z|chk="].location == NSNotFound);
    err = nil;
    SLParseResult *shared = [SLScheduleParser parseText:share defaultTableId:1 error:&err];
    assert(shared != nil && err == nil && shared.courses.count == 1);
}

static void testWakeUpShareTextCompat(void) {
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = @"分享表";
    t.startDate = @"2026-09-07";
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    c.courseName = @"数据结构 与算法";
    c.teacher = @"王五";
    c.room = @"C303";
    c.day = 4;
    c.startNode = 5;
    c.step = 2;
    c.startWeek = 1;
    c.endWeek = 8;
    NSString *text = [SLScheduleExporter exportWakeUpShareText:t courses:@[c]];
    NSString *prefix = @"【来自Sleepy】\n课程分享：\n\n";
    assert([text hasPrefix:prefix]);
    NSData *d = [[text substringFromIndex:prefix.length] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *root = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
    assert([root isKindOfClass:[NSDictionary class]]);
    assert(root.count == 3);
    assert([root[@"name"] isEqualToString:@"分享表"]);
    assert([root[@"startDate"] isEqualToString:@"2026-09-07"]);
    NSString *detail = root[@"courseDetailJson"];
    assert([detail isKindOfClass:[NSString class]]);
    assert([detail rangeOfString:@"%20"].location == NSNotFound);
    assert([detail rangeOfString:@"+"].location != NSNotFound);
    NSString *decoded = [detail stringByReplacingOccurrencesOfString:@"+" withString:@" "];
    decoded = [decoded stringByRemovingPercentEncoding];
    NSArray *arr = [NSJSONSerialization JSONObjectWithData:[decoded dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    assert([arr isKindOfClass:[NSArray class]] && arr.count == 1);
    NSDictionary *course = arr[0];
    assert([course[@"name"] isEqualToString:@"数据结构 与算法"]);
    assert([course[@"position"] isEqualToString:@"C303"]);
    assert(course[@"startTime"] == nil);
}

static void testDatabaseAndConflicts(void) {
    NSString *tmpPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"test_sl_%@.db", [[NSUUID UUID] UUIDString]]];
    SLDatabase *db = [[SLDatabase alloc] initWithPath:tmpPath];
    SLTimeTable *t = [db defaultTimeTable];
    assert(t != nil);

    SLCourse *c1 = [[[SLCourse alloc] init] autorelease];
    c1.tableId = t.tableId;
    c1.courseName = @"线代";
    c1.day = 2; c1.startNode = 3; c1.step = 2;
    c1.startWeek = 1; c1.endWeek = 16;
    [db saveCourse:c1];

    SLCourse *c2 = [[[SLCourse alloc] init] autorelease];
    c2.tableId = t.tableId;
    c2.courseName = @"体育";
    c2.day = 2; c2.startNode = 4; c2.step = 1;
    c2.startWeek = 1; c2.endWeek = 8;
    NSArray *conflicts = [db conflictingCoursesForCandidate:c2];
    assert(conflicts.count == 1);
    [db saveCourse:c2];

    NSArray *wk3 = [db coursesForTableId:t.tableId week:3 startDate:t.startDate];
    assert(wk3.count == 2);
    NSArray *clusters = [SLConflictLayoutEngine clustersForCourses:wk3];
    assert(clusters.count == 1);
    assert(((SLConflictCluster *)clusters[0]).courses.count == 2);

    [db release];
    [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];
}

static void testWebDAVMultiStatusAndArchive(void) {
    NSString *xml =
        @"<?xml version=\"1.0\" encoding=\"utf-8\"?>"
        "<D:multistatus xmlns:D=\"DAV:\">"
        "<D:response><D:href>/dav/Sleepy/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>"
        "<D:response><D:href>/dav/Sleepy/sleepy-backup-20261205.sleepybackup</D:href><D:propstat><D:prop><D:resourcetype/><D:getcontentlength>1024</D:getcontentlength><D:getlastmodified>Sat, 05 Dec 2026 06:00:00 GMT</D:getlastmodified></D:prop></D:propstat></D:response>"
        "</D:multistatus>";
    NSArray *list = [SLWebDAVService parseMultiStatusXML:[xml dataUsingEncoding:NSUTF8StringEncoding] targetDirectory:@"Sleepy"];
    assert(list.count == 1);
    SLWebDAVRemoteBackup *b = list[0];
    assert([b.fileName isEqualToString:@"sleepy-backup-20261205.sleepybackup"]);
    assert(b.sizeBytes == 1024);
}

static void testVersionUtilsAndUpdateInfo(void) {
    assert([SLVersionUtils compare:@"1.2.3" to:@"1.2.3"] == NSOrderedSame);
    assert([SLVersionUtils compare:@"v1.3.0" to:@"1.2.9"] == NSOrderedDescending);
    assert([SLVersionUtils compare:@"1.2" to:@"1.2.0-debug"] == NSOrderedSame);
    assert([SLVersionUtils version:@"2.0.0" isNewerThan:@"1.9.9"]);
    assert(![SLVersionUtils version:@"1.0.0" isNewerThan:@"1.0.0"]);

    NSString *json =
        @"{\"tag_name\":\"v1.3.0\",\"body\":\"## 更新日志\\n- 修复了若干问题\",\"assets\":["
        "{\"name\":\"Sleepy-iOS6-unsigned.ipa\",\"browser_download_url\":\"https://github.com/lingion/sleepy-ios6/releases/download/v1.3.0/Sleepy-iOS6-unsigned.ipa\"}"
        "]}";
    SLUpdateInfo *info = [SLUpdateInfo parseReleaseJson:json currentVersion:@"1.2.0" assetCandidates:@[@"Sleepy-iOS6-unsigned.ipa"]];
    assert([info.version isEqualToString:@"1.3.0"]);
    assert(info.updateAvailable == YES);
    // 更新源锁定本仓 sleepy-ios6: 镜像与直连互转必须保留仓库段, 不得回落到 Android 仓
    assert([info.downloadUrl isEqualToString:@"https://gh.qdp.qzz.io/lingion/sleepy-ios6/releases/download/v1.3.0/Sleepy-iOS6-unsigned.ipa"]);
    assert([[SLUpdateInfo toDirectGithubUrl:info.downloadUrl] isEqualToString:@"https://github.com/lingion/sleepy-ios6/releases/download/v1.3.0/Sleepy-iOS6-unsigned.ipa"]);
    assert([[SLUpdateInfo toMirrorDownloadUrl:[SLUpdateInfo toDirectGithubUrl:info.downloadUrl]] isEqualToString:info.downloadUrl]);

    SLUpdateInfo *noUpdate = [SLUpdateInfo parseReleaseJson:json currentVersion:@"9.9.9" assetCandidates:@[@"Sleepy-iOS6-unsigned.ipa"]];
    assert(noUpdate.updateAvailable == NO);

    SLUpdateInfo *forced = [SLUpdateInfo parseReleaseJson:
        @"{\"tag_name\":\"v1.0.0\",\"body\":\"SLEEPY_FORCE_UPDATE=true\",\"assets\":[]}"
        currentVersion:@"9.9.9" assetCandidates:@[@"Sleepy-iOS6-unsigned.ipa"]];
    assert(forced.updateAvailable == YES);
}

static void testMarkdownBlocks(void) {
    NSString *md = @"# 标题\n- 第一项 **粗体**\n- 第二项 `代码`\n\n普通段落 [链接](https://a.b)";
    NSArray *blocks = [SLMarkdownBlocks parse:md];
    assert(blocks.count == 3);
    NSDictionary *heading = blocks[0];
    assert([heading[@"type"] isEqualToString:@"heading"]);
    assert([heading[@"level"] integerValue] == 1);

    NSDictionary *bullet = blocks[1];
    assert([bullet[@"type"] isEqualToString:@"bullet"]);
    assert(((NSArray *)bullet[@"items"]).count == 2);

    NSDictionary *para = blocks[2];
    assert([para[@"type"] isEqualToString:@"paragraph"]);

    NSArray *spans = [SLMarkdownBlocks parseInline:@"普通段落 [链接](https://a.b)"];
    BOOL foundLink = NO;
    for (NSDictionary *span in spans) {
        if ([span[@"type"] isEqualToString:@"link"]) {
            foundLink = YES;
            assert([span[@"text"] isEqualToString:@"链接"]);
        }
    }
    assert(foundLink);
}

static void testUndoDepthDefaultsAndApply(void) {
    assert(SLUndoDefaultMaxDepth == 5);
    [[SLAppPrefs shared] setUndoDepth:SLUndoDefaultMaxDepth];
    [[SLUndoManager shared] applyMaxDepth:[SLAppPrefs shared].undoDepth];
    assert([SLAppPrefs shared].undoDepth == 5);

    [[SLAppPrefs shared] setUndoDepth:0];
    [[SLUndoManager shared] applyMaxDepth:0];
    assert([[SLUndoManager shared] canUndo] == NO);
    assert([[SLUndoManager shared] canRedo] == NO);

    [[SLAppPrefs shared] setUndoDepth:-1];
    [[SLUndoManager shared] applyMaxDepth:-1];
    assert([SLAppPrefs shared].undoDepth == -1);

    [[SLAppPrefs shared] setUndoDepth:SLUndoDefaultMaxDepth];
    [[SLUndoManager shared] applyMaxDepth:SLUndoDefaultMaxDepth];
}

static SLCourse *courseAt(SLParseResult *r, NSUInteger i) {
    return i < r.courses.count ? r.courses[i] : nil;
}

static SLParseResult *parseNative(NSString *rows) {
    return [SLScheduleParser parseText:[@"#sleepy-v1\n" stringByAppendingString:rows] defaultTableId:1 error:NULL];
}

// 与设置页复制到剪贴板的取值方式相同；run-tests.sh 把 lproj 放到测试程序旁边。
static void testAIPromptIsCompleteAndImportable(void) {
    NSDictionary *distinctive = @{
        @"zh-Hans": @"固定 10 列、9 个竖线，没有内容的列留空，竖线不能少。",
        @"en": @"Always 10 columns and 9 bars. Leave empty columns empty, but keep every bar."
    };
    for (NSString *lang in distinctive) {
        [SLAppPrefs shared].language = lang;
        NSString *prompt = SLL(@"ai_prompt_text");
        assert([prompt rangeOfString:distinctive[lang]].location != NSNotFound);
        for (NSString *bad in @[@"&lt;", @"&gt;", @"&amp;", @"\\n", @"\\t"]) {
            assert([prompt rangeOfString:bad].location == NSNotFound);
        }
        assert([prompt rangeOfString:@"\\|"].location != NSNotFound);
        for (NSString *form in @[@"PDF", @"HTML", @"Excel", @"CSV", @"ICS"]) {
            assert([prompt rangeOfString:form].location != NSNotFound);
        }

        NSRange last = [prompt rangeOfString:@"#sleepy-v1" options:NSBackwardsSearch];
        assert(last.location != NSNotFound);
        NSString *example = last.location != NSNotFound ? [prompt substringFromIndex:last.location] : @"x";
        NSString *withPreset = [[example stringByReplacingOccurrencesOfString:@"N1|08:00|08:45\n" withString:@"Nd\n"]
                                stringByReplacingOccurrencesOfString:@"N2|08:55|09:40\n" withString:@""];
        for (NSString *text in @[example, withPreset]) {
            SLParseResult *r = [SLScheduleParser parseText:text defaultTableId:1 error:NULL];
            assert(r.courses.count == 6);
            assert(r != nil && r.droppedLines.count == 0);
            assert(r != nil && r.warnings.count == 0);
            assert([courseAt(r, 3).selectedWeeks isEqualToString:@"3,5,7,8,9,12"]);
        }
    }
    [SLAppPrefs shared].language = @"zh-Hans";
}

static void testWeekLists(void) {
    for (NSString *token in @[@"3,5,7-9定", @"3，5，7-9定", @"3、5、7-9定", @"9-7,5,3,5定"]) {
        SLParseResult *r = parseNative([NSString stringWithFormat:@"C数据结构|4|3-4|%@||||||\n", token]);
        SLCourse *c = courseAt(r, 0);
        assert([c.selectedWeeks isEqualToString:@"3,5,7,8,9"]);
        assert(c.type == SLCourseWeekTypeSelected && c.startWeek == 3 && c.endWeek == 9);
        assert([c matchesWeek:5] && ![c matchesWeek:4] && ![c matchesWeek:6] && [c matchesWeek:8]);
        assert(r != nil && r.warnings.count == 0);
    }

    SLParseResult *clamped = parseNative(@"C甲|1|1|0,2,299-9999999999定||||||\n");
    assert([courseAt(clamped, 0).selectedWeeks isEqualToString:@"2,299,300"]);

    for (NSString *token in @[@"3,5,7-9", @"3,5单", @"3,5散", @"3,,5定", @"3,a定", @"400,500定"]) {
        SLParseResult *r = parseNative([NSString stringWithFormat:@"C正常|1|1|1-16||||||\nC坏行|1|1|%@||||||\n", token]);
        assert(r.courses.count == 1);
        assert(r.droppedLines.count == 1);
    }
}

static void testWeekSuffixesAndBlank(void) {
    for (NSString *suffix in @[@"单", @"單", @"奇", @"o", @"odd"]) {
        SLParseResult *r = parseNative([NSString stringWithFormat:@"C甲|1|1|1-15%@||||||\n", suffix]);
        assert(courseAt(r, 0).type == SLCourseWeekTypeOdd && courseAt(r, 0).endWeek == 15);
    }
    for (NSString *suffix in @[@"双", @"雙", @"偶", @"e", @"even"]) {
        SLParseResult *r = parseNative([NSString stringWithFormat:@"C甲|1|1|2-16%@||||||\n", suffix]);
        assert(courseAt(r, 0).type == SLCourseWeekTypeEven && courseAt(r, 0).endWeek == 16);
    }
    SLCourse *blank = courseAt(parseNative(@"C甲|1|1|||||||\n"), 0);
    assert(blank.type == SLCourseWeekTypeAll && blank.startWeek == 1 && blank.endWeek == 16);

    SLCourse *odd = courseAt(parseNative(@"C甲|1|1|1-15單||||||\n"), 0);
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    NSString *out = odd ? [SLScheduleExporter exportSleepyV1:t courses:@[odd]] : @"";
    assert([out rangeOfString:@"|1-15单|"].location != NSNotFound);
}

static void testWeekListRoundTripAndStorage(void) {
    SLParseResult *r = parseNative(@"C数据结构|4|3-4|3,5,7-9定||||||\nC连续|2|1|3,4,5定||||||\n");
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = @"周次";
    t.startDate = @"2026-09-07";
    NSArray *courses = r.courses ?: @[];

    NSString *native = [SLScheduleExporter exportSleepyV1:t courses:courses];
    assert([native rangeOfString:@"|3,5,7-9定|"].location != NSNotFound);
    assert([native rangeOfString:@"|3,4,5定|"].location != NSNotFound);
    for (NSString *text in @[native,
                             [SLScheduleExporter exportNativeShareText:t courses:courses],
                             [SLScheduleExporter exportWakeUpJson:t courses:courses]]) {
        SLParseResult *back = [SLScheduleParser parseText:text defaultTableId:1 error:NULL];
        BOOL found = NO;
        for (SLCourse *c in back.courses) {
            if ([c.courseName isEqualToString:@"数据结构"]) found = [c.selectedWeeks isEqualToString:@"3,5,7,8,9"];
        }
        assert(found);
    }
    assert([[SLScheduleExporter exportWakeUpShareText:t courses:courses] rangeOfString:@"selectedWeeks"].location != NSNotFound);

    // CSV 没有周次列表列，逐段写成多行。
    NSString *csv = [SLScheduleExporter exportCSV:t courses:courses];
    assert([csv rangeOfString:@"4,3,2,3,3,0,"].location != NSNotFound);
    assert([csv rangeOfString:@"4,3,2,5,5,0,"].location != NSNotFound);
    assert([csv rangeOfString:@"4,3,2,7,9,0,"].location != NSNotFound);

    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    SLDatabase *db = [[SLDatabase alloc] initWithPath:path];
    long long tableId = [db defaultTimeTable].tableId;
    SLCourse *saved = [[courseAt(r, 0) copy] autorelease];
    saved.tableId = tableId;
    if (saved) [db saveCourse:saved];
    assert([db coursesForTableId:tableId week:4 startDate:@"2026-09-07"].count == 0);
    assert([db coursesForTableId:tableId week:5 startDate:@"2026-09-07"].count == 1);

    SLCourse *other = [[[SLCourse alloc] init] autorelease];
    other.tableId = tableId;
    other.courseName = @"其他";
    other.day = 4; other.startNode = 3; other.step = 2;
    other.startWeek = 4; other.endWeek = 4;
    assert([db conflictingCoursesForCandidate:other].count == 0);
    other.endWeek = 5;
    assert([db conflictingCoursesForCandidate:other].count == 1);
    [db release];
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

static void testWeekRangeText(void) {
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    assert([[c weekRangeText] isEqualToString:@"1-16"]);
    c.type = SLCourseWeekTypeSelected;
    c.startWeek = 3;
    c.endWeek = 9;
    assert([[c weekRangeText] isEqualToString:@"3-9"]);
    c.selectedWeeks = @"3,5,7,8,9";
    assert([[c weekRangeText] isEqualToString:@"3,5,7-9"]);
}

static void testPartialTableRow(void) {
    NSString *thisMonday = [SLDateUtils formatDate:[SLDateUtils mondayOfDate:[NSDate date]]];
    NSString *row = @"\nC甲|1|1|1-16||||||\n";

    SLParseResult *dateOnly = parseNative([@"T|2026-03-04" stringByAppendingString:row]);
    assert([dateOnly.startDate isEqualToString:@"2026-03-02"]);
    assert([dateOnly.tableName isEqualToString:@"导入的课表"]);
    assert(dateOnly.maxWeek == 20 && dateOnly.nodesPerDay == 12);
    assert(dateOnly.droppedLines.count == 0 && dateOnly.courses.count == 1);

    SLParseResult *nameOnly = parseNative([@"T我的课表" stringByAppendingString:row]);
    assert([nameOnly.tableName isEqualToString:@"我的课表"]);
    assert([nameOnly.startDate isEqualToString:thisMonday]);
    assert(nameOnly.maxWeek == 20 && nameOnly.nodesPerDay == 12);
    assert(nameOnly.droppedLines.count == 0);

    SLParseResult *noName = parseNative([@"T|2026-03-02|18|10|n=1" stringByAppendingString:row]);
    assert([noName.startDate isEqualToString:@"2026-03-02"]);
    assert(noName.maxWeek == 18 && noName.nodesPerDay == 10 && noName.warnings.count == 0);

    SLParseResult *weeksOnly = parseNative([@"T||18|" stringByAppendingString:row]);
    assert(weeksOnly.maxWeek == 18 && [weeksOnly.startDate isEqualToString:thisMonday]);

    SLParseResult *badDate = parseNative([@"T甲表|2025-2026学年" stringByAppendingString:row]);
    assert([badDate.startDate isEqualToString:thisMonday] && badDate.warnings.count == 1);

    SLParseResult *absent = parseNative([row substringFromIndex:1]);
    assert([absent.startDate isEqualToString:thisMonday]);

    SLParseResult *twice = parseNative([@"T甲表|2026-03-02\nThe end" stringByAppendingString:row]);
    assert([twice.tableName isEqualToString:@"甲表"] && twice.droppedLines.count == 1);
}

static void testMissingDayAndNodeWarnings(void) {
    NSDictionary *expected = @{
        @"C甲||3-4|1-16||||||": @"课程「甲」没有写星期，已放到周一，请核对",
        @"C乙|2||1-16||||||": @"课程「乙」没有写节次，已放到第 1 节，请核对",
        @"C丙| | |1-16||||||": @"课程「丙」没有写星期和节次，已放到周一第 1 节，请核对"
    };
    for (NSString *row in expected) {
        SLParseResult *r = parseNative(row);
        assert([r.warnings isEqualToArray:@[expected[row]]]);
        assert(r.courses.count == 1 && r.droppedLines.count == 0);
    }
    assert(courseAt(parseNative(@"C甲||3-4|1-16||||||"), 0).day == 1);
    assert(courseAt(parseNative(@"C乙|2||1-16||||||"), 0).startNode == 1);

    [SLAppPrefs shared].language = @"en";
    SLParseResult *en = parseNative(@"CArt||3-4|1-16||||||");
    assert([en.warnings isEqualToArray:@[@"“Art” has no day and was placed on Monday. Please check it"]]);
    [SLAppPrefs shared].language = @"zh-Hans";

    SLParseResult *noName = parseNative(@"C甲|1|1|1-16||||||\nC|1|1|1-16||||||");
    assert(noName.courses.count == 1 && noName.droppedLines.count == 1);
}

static void testCodeFencesIgnored(void) {
    SLParseResult *r = [SLScheduleParser parseText:
        @"```text\n#sleepy-v1\n```\n```text\n````\nC甲|1|1|1-16||||||\n```" defaultTableId:1 error:NULL];
    assert(r.courses.count == 1);
    assert(r != nil && r.droppedLines.count == 0 && r.warnings.count == 0);
    SLParseResult *notFence = parseNative(@"C甲|1|1|1-16||||||\n``\n``` two words");
    assert(notFence.droppedLines.count == 2);
}

// 星期、节次、周次三列组成一行，返回解析结果
static SLParseResult *parseSlot(NSString *slot) {
    return parseNative([NSString stringWithFormat:@"C甲|%@||||||\nC乙|1|1|1||||||\n", slot]);
}

static void testFullWidthNormalized(void) {
    SLParseResult *r = parseNative(@"T甲表|２０２６－０３－０２|１８|１０\nＮ１|０８:００|０８:４５\n"
                                   @"Ｃ程序设计Ｃ|３|３－４|１–１５单||Ａ１０１||||\nC乙|1|1—2|1―16||||||\nC丙|1|5﹣6|3，5，7－9定||||||");
    assert([r.startDate isEqualToString:@"2026-03-02"] && r.maxWeek == 18);
    assert(r.courses.count == 3 && r.droppedLines.count == 0 && r.warnings.count == 0);
    SLCourse *a = courseAt(r, 0);
    assert([a.courseName isEqualToString:@"程序设计C"] && [a.room isEqualToString:@"A101"]);
    assert(a.day == 3 && a.startNode == 3 && a.step == 2);
    assert(a.startWeek == 1 && a.endWeek == 15 && a.type == SLCourseWeekTypeOdd);
    assert(courseAt(r, 1).step == 2 && courseAt(r, 1).endWeek == 16);
    assert(courseAt(r, 2).startNode == 5 && [courseAt(r, 2).selectedWeeks isEqualToString:@"3,5,7,8,9"]);
}

static void testChecksumUsesTextBeforeNormalization(void) {
    // 校验值由外部 CRC-32 工具对含全角字符的原文算出
    NSString *body = @"#sleepy-v1\nT甲表|2026-03-02|18|10\nC程序设计Ｃ|３|３－４|1-16||||||\n";
    SLParseResult *r = [SLScheduleParser parseText:[body stringByAppendingString:@"z|chk=crc32:4f7e1343"] defaultTableId:1 error:NULL];
    assert(r.courses.count == 1 && courseAt(r, 0).day == 3);
    assert(r != nil && r.warnings.count == 0);
    SLParseResult *bad = [SLScheduleParser parseText:[body stringByAppendingString:@"z|chk=crc32:00000000"] defaultTableId:1 error:NULL];
    assert(bad.warnings.count == 1);
}

static void testInvalidSlotColumnsAreDropped(void) {
    for (NSString *slot in @[@"abc|1|1-16", @"周八|1|1-16", @"0|1|1-16", @"8|1|1-16", @"13|1|1-16", @"周|1|1-16",
                             @"1|abc|1-16", @"1|5-6,7-8|1-16", @"1|第1节|1-16", @"1|1-2-3|1-16", @"1|1-|1-16", @"1|0|1-16", @"1|1-200|1-16",
                             @"1|1|1-16周", @"1|1|abc", @"1|1|1-", @"1|1|单", @"1|1|1-8-10", @"1|1|0", @"1|1|400-500", @"abc|1-2|3"]) {
        SLParseResult *r = parseSlot(slot);
        assert(r.courses.count == 1 && r.droppedLines.count == 1);
        assert([courseAt(r, 0).courseName isEqualToString:@"乙"]);
    }
}

static void testAcceptedDayAndSlotForms(void) {
    for (NSString *day in @[@"3", @"周三", @"星期三", @"礼拜三", @"三", @"周3", @" 周三 "]) {
        SLParseResult *r = parseSlot([day stringByAppendingString:@"|3-4|1-16"]);
        assert(r.courses.count == 2 && r.droppedLines.count == 0 && r.warnings.count == 0);
        assert(courseAt(r, 0).day == 3 && courseAt(r, 0).startNode == 3);
    }
    assert(courseAt(parseSlot(@"周日|1|1-16"), 0).day == 7);
    assert(courseAt(parseSlot(@"星期天|1|1-16"), 0).day == 7);

    SLCourse *reversed = courseAt(parseSlot(@"1|4-3|16-1"), 0);
    assert(reversed.startNode == 3 && reversed.step == 2);
    assert(reversed.startWeek == 1 && reversed.endWeek == 16);
    SLCourse *clamped = courseAt(parseSlot(@"1|1|0-999"), 0);
    assert(clamped.startWeek == 1 && clamped.endWeek == 300);
    SLCourse *tilde = courseAt(parseSlot(@"1|1|1~8"), 0);
    assert(tilde.startWeek == 1 && tilde.endWeek == 8);

    // 旧 iOS 列序：课名|教师|教室|星期|节次|周次|颜色|备注|组|别名
    SLCourse *legacy = courseAt(parseNative(@"C甲|张三|A101|周三|1-2|1-16||||别名"), 0);
    assert(legacy.day == 3 && [legacy.teacher isEqualToString:@"张三"] && [legacy.alias isEqualToString:@"别名"]);
    SLCourse *noTeacher = courseAt(parseNative(@"C甲||A101|2|1-2|1-16||||别名"), 0);
    assert(noTeacher.day == 2 && [noTeacher.room isEqualToString:@"A101"]);
}

static void testFixedDateRoundTrip(void) {
    // 2026-03-04 是周三
    SLParseResult *r = parseNative(@"T甲表|2026-03-02|18|12\nC讲座|3|1-2|1||||||||2026-03-04\nC补课|3|3-4|1|||||||别名|2026-03-04\nC每周|3|5-6|1-3||||||\n");
    assert(r.courses.count == 3 && r.warnings.count == 0);
    assert([courseAt(r, 0).fixedDate isEqualToString:@"2026-03-04"] && courseAt(r, 0).alias.length == 0);
    assert([courseAt(r, 1).fixedDate isEqualToString:@"2026-03-04"] && [courseAt(r, 1).alias isEqualToString:@"别名"]);
    assert(r != nil && courseAt(r, 2).fixedDate.length == 0);

    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = @"甲表";
    t.startDate = @"2026-03-02";
    NSArray *courses = r.courses ?: @[];
    NSString *native = [SLScheduleExporter exportSleepyV1:t courses:courses];
    assert([native rangeOfString:@"||2026-03-04\n"].location != NSNotFound);
    assert([native rangeOfString:@"|别名|2026-03-04\n"].location != NSNotFound);
    for (NSString *text in @[native,
                             [SLScheduleExporter exportNativeShareText:t courses:courses],
                             [SLScheduleExporter exportWakeUpJson:t courses:courses]]) {
        SLParseResult *back = [SLScheduleParser parseText:text defaultTableId:1 error:NULL];
        NSUInteger dated = 0;
        for (SLCourse *c in back.courses) if ([c.fixedDate isEqualToString:@"2026-03-04"]) dated++;
        assert(back.courses.count == 3 && dated == 2);
    }

    NSString *share = [SLScheduleExporter exportWakeUpShareText:t courses:courses];
    assert([share componentsSeparatedByString:@"fixedDate"].count == 3);

    // 全角竖线切出 12 列时同样有效
    SLCourse *wideBars = courseAt(parseNative(@"C讲座｜3｜1｜1｜｜｜｜｜｜｜｜2026-03-04"), 0);
    assert([wideBars.fixedDate isEqualToString:@"2026-03-04"]);
}

static void testFixedDateOccursOnce(void) {
    // 星期列与日期不符时以日期为准，周视图按 day 摆放
    SLCourse *c = courseAt(parseNative(@"C讲座|1|1|1-16||||||||2026-03-11"), 0);
    assert(c.day == 3);

    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.startDate = @"2026-03-02";
    NSString *ics = [SLScheduleExporter exportICS:t courses:c ? @[c] : @[]];
    assert([ics componentsSeparatedByString:@"BEGIN:VEVENT"].count == 2);
    assert([ics rangeOfString:@"DTSTART:20260311T"].location != NSNotFound);

    // 起始周不是双数周，单次课也不能因此漏掉
    SLCourse *even = courseAt(parseNative(@"C讲座|3|1|1-16双||||||||2026-03-11"), 0);
    ics = [SLScheduleExporter exportICS:t courses:even ? @[even] : @[]];
    assert([ics componentsSeparatedByString:@"BEGIN:VEVENT"].count == 2);

    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    SLDatabase *db = [[SLDatabase alloc] initWithPath:path];
    long long tableId = [db defaultTimeTable].tableId;
    c.tableId = tableId;
    if (c) [db saveCourse:c];
    assert([db coursesForTableId:tableId week:1 startDate:@"2026-03-02"].count == 0);
    assert([db coursesForTableId:tableId week:2 startDate:@"2026-03-02"].count == 1);
    assert([db coursesForTableId:tableId week:3 startDate:@"2026-03-02"].count == 0);
    [db release];
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
}

static void testInvalidFixedDateWarns(void) {
    for (NSString *bad in @[@"2026-02-30", @"2026-3-4", @"2026/03/04", @"下周三"]) {
        SLParseResult *r = parseNative([NSString stringWithFormat:@"C讲座|3|1|1-16||||||||%@", bad]);
        assert(r.courses.count == 1 && courseAt(r, 0).fixedDate.length == 0);
        NSString *expected = [NSString stringWithFormat:@"课程「讲座」的单次日期「%@」无法识别，会按周次重复，请核对", bad];
        assert([r.warnings isEqualToArray:@[expected]]);
    }
}

static NSString *nodeText(NSString *timeJson, NSInteger node) {
    for (SLNodeTime *nt in [SLTimeTableUtils parseNodes:timeJson]) {
        if (nt.node == node) return [NSString stringWithFormat:@"%@-%@", nt.start, nt.end];
    }
    return nil;
}

static void testNodeRowsAndPresetMerge(void) {
    NSString *course = @"C甲|1|1|1-16||||||\n";
    for (NSString *rows in @[@"Nd\nN2|09:00|09:45\nN13|22:40|23:20\n", @"N2|09:00|09:45\nN13|22:40|23:20\nNd\n"]) {
        SLParseResult *r = parseNative([rows stringByAppendingString:course]);
        assert([nodeText(r.timeJson, 1) isEqualToString:@"08:00-08:45"]);
        assert([nodeText(r.timeJson, 2) isEqualToString:@"09:00-09:45"]);
        assert([nodeText(r.timeJson, 12) isEqualToString:@"21:45-22:30"]);
        assert([nodeText(r.timeJson, 13) isEqualToString:@"22:40-23:20"]);
        assert([SLTimeTableUtils parseNodes:r.timeJson].count == 13 && r.nodesPerDay == 13);
        assert(r.droppedLines.count == 0);
    }
    SLParseResult *dup = parseNative([@"N1|08:00|08:45\nN1|09:00|09:45\nN01|10:00|10:45\n" stringByAppendingString:course]);
    assert([nodeText(dup.timeJson, 1) isEqualToString:@"08:00-08:45"]);
    assert([SLTimeTableUtils parseNodes:dup.timeJson].count == 1 && dup.droppedLines.count == 2);

    // 首行无效时不占用节号
    SLParseResult *bad = parseNative([@"N1|abc|08:45\nN1|09:45|09:00\nN0|08:00|08:45\nN1|8:00|08：45\n" stringByAppendingString:course]);
    assert(bad.droppedLines.count == 3 && [nodeText(bad.timeJson, 1) isEqualToString:@"08:00-08:45"]);

    SLParseResult *period = parseNative(@"P作息|1|12\nPd\nPn2|09:00|09:45\nPn2|09:10|09:55\n");
    assert([nodeText(period.periodTable.timeJson, 1) isEqualToString:@"08:00-08:45"]);
    assert([nodeText(period.periodTable.timeJson, 2) isEqualToString:@"09:00-09:45"]);
    assert(period.droppedLines.count == 1);
}

static void testTableLimitsAreClamped(void) {
    NSString *course = @"\nC甲|1|1|1-16||||||";
    SLParseResult *high = parseNative([@"T甲表|2026-03-02|99|45" stringByAppendingString:course]);
    assert(high.maxWeek == 60 && high.nodesPerDay == 30);
    assert([high.warnings isEqualToArray:(@[@"总周数「99」无效，已改为 60", @"每天节数「45」无效，已改为 30"])]);
    SLParseResult *low = parseNative([@"T甲表|2026-03-02|0|0" stringByAppendingString:course]);
    assert(low.maxWeek == 1 && low.nodesPerDay == 1 && low.warnings.count == 2);
    SLParseResult *text = parseNative([@"T甲表|2026-03-02|abc|x" stringByAppendingString:course]);
    assert(text.maxWeek == 20 && text.nodesPerDay == 12 && text.warnings.count == 2);
    SLParseResult *limits = parseNative([@"T甲表|2026-03-02|60|30" stringByAppendingString:course]);
    assert(limits.maxWeek == 60 && limits.nodesPerDay == 30 && limits.warnings.count == 0);

    [SLAppPrefs shared].language = @"en";
    SLParseResult *en = parseNative([@"TA|2026-03-02|99|45" stringByAppendingString:course]);
    assert([en.warnings isEqualToArray:(@[@"Total weeks “99” is not valid and was changed to 60", @"Periods per day “45” is not valid and was changed to 30"])]);
    SLParseResult *enDate = parseNative(@"CTalk|3|1|1-16||||||||soon");
    assert([enDate.warnings isEqualToArray:@[@"The one-time date “soon” of “Talk” was not recognized. It will repeat by its weeks. Please check it"]]);
    [SLAppPrefs shared].language = @"zh-Hans";
}

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [SLAppPrefs shared].language = @"zh-Hans";
    testDateUtils();
    testGoldenAngleHash();
    testParsersAndRoundTrip();
    testAndroidCanonicalAndLegacyRows();
    testPeriodTableBlock();
    testChecksumAndMarkerShare();
    testWakeUpShareTextCompat();
    testDatabaseAndConflicts();
    testWebDAVMultiStatusAndArchive();
    testVersionUtilsAndUpdateInfo();
    testMarkdownBlocks();
    testUndoDepthDefaultsAndApply();
    testAIPromptIsCompleteAndImportable();
    testWeekLists();
    testWeekSuffixesAndBlank();
    testWeekListRoundTripAndStorage();
    testWeekRangeText();
    testPartialTableRow();
    testMissingDayAndNodeWarnings();
    testCodeFencesIgnored();
    testFullWidthNormalized();
    testChecksumUsesTextBeforeNormalization();
    testInvalidSlotColumnsAreDropped();
    testAcceptedDayAndSlotForms();
    testFixedDateRoundTrip();
    testFixedDateOccursOnce();
    testInvalidFixedDateWarns();
    testNodeRowsAndPresetMerge();
    testTableLimitsAreClamped();
    NSLog(@"ALL SLEEPY-IOS6 TESTS PASSED");
    [pool release];
    return 0;
}
