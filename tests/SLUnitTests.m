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

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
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
    NSLog(@"ALL SLEEPY-IOS6 TESTS PASSED");
    [pool release];
    return 0;
}
