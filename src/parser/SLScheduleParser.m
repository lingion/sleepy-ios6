#import "SLScheduleParser.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLLocalize.h"

@implementation SLParseResult
- (instancetype)init {
    self = [super init];
    if (self) {
        _tableName = [SLL(@"导入的课表") copy];
        _startDate = [@"2026-09-07" copy];
        _maxWeek = 20;
        _nodesPerDay = 12;
        _timeJson = [@"" copy];
        _courses = [[NSArray alloc] init];
        _droppedLines = [[NSArray alloc] init];
        _warnings = [[NSArray alloc] init];
    }
    return self;
}
- (void)dealloc {
    [_tableName release];
    [_startDate release];
    [_timeJson release];
    [_courses release];
    [_droppedLines release];
    [_warnings release];
    [_periodTable release];
    [super dealloc];
}
@end

@implementation SLScheduleParser

+ (NSError *)err:(NSString *)msg {
    return [NSError errorWithDomain:@"SLScheduleParser" code:-1 userInfo:@{NSLocalizedDescriptionKey: msg}];
}

+ (SLParseResult *)parseText:(NSString *)text defaultTableId:(long long)tableId error:(NSError **)error {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        if (error) *error = [self err:SLL(@"输入内容为空")];
        return nil;
    }

    // 1. #sleepy-v1 native format (lenient magic scan: tolerates the WakeUp/QQ/
    // WeChat share-text wrapper <<<SLEEPY-BEGIN>>>...<<<SLEEPY-END>>>, full/half-width
    // '#'/'＃', leading quote markers and case — matches the authoritative Android
    // sleepy-v1 spec instead of requiring a literal "#sleepy-v1" prefix.)
    NSInteger sleepyVersion = 0;
    NSString *sleepyBody = [self slv1ExtractBody:trimmed version:&sleepyVersion];
    if (sleepyBody) {
        if (sleepyVersion != 1) {
            if (error) *error = [self err:[NSString stringWithFormat:SLL(@"检测到不支持的原生格式版本 #sleepy-v%ld，当前仅支持 v1"), (long)sleepyVersion]];
            return nil;
        }
        return [self parseSleepyV1:sleepyBody defaultTableId:tableId error:error];
    }

    // 2. ICS calendar
    if ([trimmed rangeOfString:@"BEGIN:VCALENDAR"].location != NSNotFound) {
        return [self parseICS:trimmed defaultTableId:tableId error:error];
    }

    // 3. WakeUp JSON / Sleepy JSON (or prefixed share text containing JSON)
    NSRange brace = [trimmed rangeOfString:@"{"];
    if (brace.location != NSNotFound) {
        NSString *candidate = [trimmed substringFromIndex:brace.location];
        NSData *data = [candidate dataUsingEncoding:NSUTF8StringEncoding];
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([obj isKindOfClass:[NSDictionary class]]) {
            return [self parseWakeUpDict:(NSDictionary *)obj defaultTableId:tableId error:error];
        }
    }

    // 4. Plain text / CSV
    return [self parsePlainTextOrCSV:trimmed defaultTableId:tableId error:error];
}

+ (SLParseResult *)parseSleepyV1:(NSString *)text defaultTableId:(long long)tableId error:(NSError **)error {
    // NOTE: the real sleepy-v1 wire format (see sleepy-latest SleepyNativeExporter.kt)
    // concatenates the row tag letter directly onto the first field with NO pipe
    // in between, e.g. "T<name>|<startDate>|<maxWeek>|<nodesPerDay>|n=<count>" and
    // "C<name>|<day>|<node>|<week>|<teacher>|<room>|<color>|<note>|<time>|<group>".
    // A naive `componentsSeparatedByString:@"|"` + `cols[0] isEqualToString:@"C"`
    // check (the old implementation) therefore NEVER matches any row and every
    // imported file silently drops all its courses. This rewrite strips the tag
    // letter first, then splits the remainder while respecting Android's `\`-escaping
    // of `| " \n \t < { (` inside free-text fields.
    NSArray *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    SLParseResult *res = [[[SLParseResult alloc] init] autorelease];
    NSMutableArray *courses = [NSMutableArray array];
    NSMutableArray *nodes = [NSMutableArray array];
    NSMutableArray *dropped = [NSMutableArray array];
    NSInteger maxNodeSeen = 0;
    BOOL sawNdPreset = NO;
    NSMutableArray *periodNodes = [NSMutableArray array];
    SLPeriodTable *period = nil;
    BOOL sawPdPreset = NO;
    NSString *checksumLine = nil;
    NSInteger declaredCount = -1;
    BOOL sawTable = NO;
    NSMutableArray *rowWarnings = [NSMutableArray array];
    NSString *badNodesPerDay = nil;
    res.startDate = [SLDateUtils formatDate:[SLDateUtils mondayOfDate:[NSDate date]]];

    for (NSString *rawLine in lines) {
        // 只归一化逐行解析用的副本，校验和仍按 text 原文计算
        NSString *line = [[self slv1NormalizeFullWidth:rawLine] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0) continue;
        if ([line hasPrefix:@"#"] || [line hasPrefix:@"\uff03"]) continue; // magic line itself
        if ([self slv1IsCodeFence:line]) continue;
        if ([line hasPrefix:@"z|"] || [line isEqualToString:@"z"]) {
            if ([line hasPrefix:@"z|"] && checksumLine == nil) checksumLine = line;
            continue; // §8 checksum footer
        }

        if ([line isEqualToString:@"Nd"]) {
            // frozen 12-node preset (§5) — identical to SLTimeTableUtils defaultTimeJson
            sawNdPreset = YES;
            continue;
        }

        unichar c0 = [line characterAtIndex:0];
        NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];

        // P / Pd / Pn: an independent period-table block (issue#40). Android
        // accepts only the first P header; Pd freezes the 12-node preset and
        // Pn<node>|<start>|<end> is the same grammar as N.
        if (c0 == 'P') {
            if (line.length >= 2 && [line characterAtIndex:1] == 'd' &&
                (line.length == 2 || [line characterAtIndex:2] == '|')) {
                if (period) sawPdPreset = YES;
                continue;
            }
            if (line.length >= 2 && [line characterAtIndex:1] == 'n' &&
                line.length > 2 && [digits characterIsMember:[line characterAtIndex:2]]) {
                SLNodeTime *nt = [self slv1NodeFromRow:[line substringFromIndex:2]];
                if (!nt || ![self slv1AddNode:nt toNodes:periodNodes]) {
                    [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                }
                continue;
            }
            if (line.length > 1) {
                if (period) {
                    // Only the first P header is accepted; later headers are dropped.
                    [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                } else {
                    NSArray *rest = [self slv1SplitFields:[line substringFromIndex:1]];
                    NSString *pname = rest.count > 0 ? [self slv1Unescape:rest[0]] : @"";
                    long long sourceId = rest.count > 1 ? [rest[1] longLongValue] : 0;
                    if (pname.length == 0 || sourceId < 1) {
                        [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                    } else {
                        SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
                        pt.name = pname;
                        pt.nodesPerDay = rest.count > 2 ? MAX(1, [rest[2] integerValue]) : 12;
                        period = pt;
                    }
                }
                continue;
            }
        }

        if (c0 == 'N' && line.length > 1 && [digits characterIsMember:[line characterAtIndex:1]]) {
            // N<node>|<start>|<end>
            SLNodeTime *nt = [self slv1NodeFromRow:[line substringFromIndex:1]];
            if (!nt || ![self slv1AddNode:nt toNodes:nodes]) {
                [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
            }
            continue;
        }

        if (c0 == 'T') {
            // T<name>|<startDate>|<maxWeek>|<nodesPerDay>|n=<count>，后面的空列可以省略
            if (sawTable) {
                [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                continue;
            }
            sawTable = YES;
            NSMutableArray *rest = [NSMutableArray array];
            for (NSString *f in [self slv1SplitFields:[line substringFromIndex:1]]) {
                [rest addObject:[f stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
            }
            // 旧写法 T|表名|日期 多一个竖线；T|日期 则是表名留空，靠第二段是不是日期区分
            if (rest.count > 1 && [rest[0] length] == 0 && [rest[1] length] > 0 && ![SLDateUtils parseDate:rest[1]]) {
                [rest removeObjectAtIndex:0];
            }
            NSString *name = [self slv1Unescape:rest[0]];
            if (name.length > 0) res.tableName = name;
            if (rest.count > 1 && [rest[1] length] > 0) {
                if ([SLDateUtils parseDate:rest[1]]) {
                    res.startDate = [SLDateUtils normalizeStartDate:rest[1]];
                } else {
                    [rowWarnings addObject:[NSString stringWithFormat:SLL(@"开学日期「%@」无法识别，已使用本周一"), rest[1]]];
                }
            }
            if (rest.count > 2 && [rest[2] length] > 0) {
                BOOL ok = YES;
                res.maxWeek = [self slv1LimitedValue:rest[2] max:60 fallback:res.maxWeek valid:&ok];
                if (!ok) [rowWarnings addObject:[NSString stringWithFormat:SLL(@"总周数「%@」无效，已改为 %ld"), rest[2], (long)res.maxWeek]];
            }
            if (rest.count > 3 && [rest[3] length] > 0) {
                BOOL ok = YES;
                res.nodesPerDay = [self slv1LimitedValue:rest[3] max:30 fallback:res.nodesPerDay valid:&ok];
                if (!ok) badNodesPerDay = rest[3];
            }
            for (NSUInteger i = 4; i < rest.count; i++) {
                if ([rest[i] hasPrefix:@"n="]) declaredCount = [[rest[i] substringFromIndex:2] integerValue];
            }
            continue;
        }

        if (c0 == 'C') {
            // C<name>|<day>|<startNode>-<endNode>|<weekToken>|<teacher>|<room>|<colorToken>|<note>|[<start>-<end>]|<groupToken>|[<alias>]
            NSString *body = [line substringFromIndex:1];
            if ([body hasPrefix:@"|"]) body = [body substringFromIndex:1];
            NSArray *rest = [self slv1SplitFields:body];
            if (rest.count < 10) {
                [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                continue;
            }
            // Android canonical order (after the C tag):
            //   0 name, 1 day, 2 start-end, 3 weekToken, 4 teacher, 5 room,
            //   6 color, 7 note, 8 timeSpan, 9 groupToken, 10 alias
            // Legacy iOS order (after the C tag):
            //   0 name, 1 teacher, 2 room, 3 day, 4 start-end, 5 weekToken,
            //   6 color, 7 note, 8 groupToken, 9 alias
            // 第 2 列不是星期、且第 4 和第 5 列确实是星期和节次时才按旧列序读，
            // 否则星期写错的规范行会被当成旧列序。
            BOOL blankDay = [self slv1IsBlank:rest[1]];
            BOOL canonicalSlot = blankDay && ([self slv1IsBlank:rest[2]] || [self slv1ParseNodeSpan:rest[2]].length > 0);
            BOOL legacyTenColumns = rest.count == 10 && [self slv1ParseDay:rest[1]] == 0 && !canonicalSlot &&
                [self slv1ParseDay:rest[3]] > 0 && [self slv1ParseNodeSpan:rest[4]].length > 0;
            NSArray *courseFields = legacyTenColumns
                ? @[rest[0], rest[3], rest[4], rest[5], rest[1], rest[2], rest[7], rest[8], @"", rest[8]]
                : @[rest[0], rest[1], rest[2], rest[3], rest[4], rest[5], rest[6], rest[7], rest[8], (rest.count > 9 ? rest[9] : @"")];
            NSString *legacyAlias = legacyTenColumns ? rest[9] : (rest.count >= 11 ? rest[10] : nil);
            {
                SLCourse *c = [[[SLCourse alloc] init] autorelease];
                c.tableId = tableId;
                c.courseName = [self slv1Unescape:courseFields[0]];
                BOOL noDay = [self slv1IsBlank:courseFields[1]];
                BOOL noNode = [self slv1IsBlank:courseFields[2]];
                NSInteger day = noDay ? 1 : [self slv1ParseDay:courseFields[1]];
                NSRange span = noNode ? NSMakeRange(1, 1) : [self slv1ParseNodeSpan:courseFields[2]];
                if ([self slv1IsBlank:c.courseName] || day == 0 || span.length == 0 ||
                    ![self slv1ApplyWeekToken:courseFields[3] toCourse:c]) {
                    [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
                    continue;
                }
                NSString *dateText = rest.count >= 12 ? [rest[11] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : @"";
                if (dateText.length > 0) {
                    NSDate *date = [self slv1ParseFixedDate:dateText];
                    if (date) {
                        // 周视图按 day 摆放，单次课的星期必须与日期一致
                        c.fixedDate = dateText;
                        day = [SLDateUtils dayOfWeekForDate:date];
                        noDay = NO;
                    } else {
                        [rowWarnings addObject:[NSString stringWithFormat:SLL(@"课程「%@」的单次日期「%@」无法识别，会按周次重复，请核对"), c.courseName, dateText]];
                    }
                }
                NSString *missing = nil;
                if (noDay && noNode) missing = SLL(@"课程「%@」没有写星期和节次，已放到周一第 1 节，请核对");
                else if (noDay) missing = SLL(@"课程「%@」没有写星期，已放到周一，请核对");
                else if (noNode) missing = SLL(@"课程「%@」没有写节次，已放到第 1 节，请核对");
                if (missing) [rowWarnings addObject:[NSString stringWithFormat:missing, c.courseName]];
                c.day = day;
                c.startNode = (NSInteger)span.location;
                c.step = (NSInteger)span.length;
                maxNodeSeen = MAX(maxNodeSeen, c.startNode + c.step - 1);

                c.teacher = [self slv1Unescape:courseFields[4]];
                c.room = [self slv1Unescape:courseFields[5]];
                c.color = [self slv1ColorFromToken:courseFields[6]];
                c.note = [self slv1Unescape:courseFields[7]];

                NSString *timeSpan = courseFields[8];
                NSRange dash = [timeSpan rangeOfString:@"-"];
                if (timeSpan.length > 0 && dash.location != NSNotFound) {
                    c.startTime = [timeSpan substringToIndex:dash.location];
                    c.endTime = [timeSpan substringFromIndex:dash.location + 1];
                    c.ownTime = YES;
                    c.isIrregularTime = YES;
                }

                NSString *groupToken = [self slv1Unescape:courseFields[9]];
                c.groupId = groupToken.length > 0 ? groupToken : c.courseName;
                if (legacyAlias.length > 0) c.alias = [self slv1Unescape:legacyAlias];
                [courses addObject:c];
            }
            continue;
        }

        // Unknown row type (e.g. P / Pd / Pn independent-period-table block, issue#40) —
        // per spec §6 this must be dropped with a warning, never a hard parse failure,
        // so a file written by a newer app version still imports its T/N/C rows.
        [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
    }

    if (sawNdPreset) [self slv1FillPresetNodes:nodes];
    if (nodes.count > 0) {
        res.timeJson = [SLTimeTableUtils serializeNodes:nodes];
        res.nodesPerDay = MAX(res.nodesPerDay, (NSInteger)nodes.count);
    }
    res.nodesPerDay = MAX(res.nodesPerDay, maxNodeSeen);
    if (badNodesPerDay) {
        [rowWarnings addObject:[NSString stringWithFormat:SLL(@"每天节数「%@」无效，已改为 %ld"), badNodesPerDay, (long)res.nodesPerDay]];
    }

    if (period) {
        if (sawPdPreset) [self slv1FillPresetNodes:periodNodes];
        if (periodNodes.count > 0) {
            period.timeJson = [SLTimeTableUtils serializeNodes:periodNodes];
            period.nodesPerDay = MAX(period.nodesPerDay, (NSInteger)periodNodes.count);
        } else {
            period.timeJson = [SLTimeTableUtils defaultTimeJson];
            period.nodesPerDay = MAX(period.nodesPerDay, 12);
        }
        res.periodTable = period;
    }

    NSMutableArray *warnings = [NSMutableArray array];
    if (checksumLine) {
        [self slv1VerifyChecksum:checksumLine bodyText:text warnings:warnings];
    }
    if (declaredCount >= 0 && declaredCount != (NSInteger)courses.count) {
        [warnings addObject:[NSString stringWithFormat:SLL(@"声明课程数 %ld 与实际 %lu 不符"), (long)declaredCount, (unsigned long)courses.count]];
    }
    if (dropped.count > 0) {
        [warnings addObject:[NSString stringWithFormat:SLL(@"有 %lu 行无法识别，已跳过"), (unsigned long)dropped.count]];
    }

    [warnings addObjectsFromArray:rowWarnings];

    res.courses = courses;
    res.droppedLines = dropped;
    res.warnings = warnings;
    if (courses.count == 0 && nodes.count == 0 && !sawNdPreset && res.periodTable == nil) {
        if (error) *error = [self err:SLL(@"\u672a\u5728 #sleepy-v1 \u5185\u5bb9\u4e2d\u89e3\u6790\u5230\u8bfe\u7a0b")];
        return nil;
    }
    return res;
}

#pragma mark - sleepy-v1 checksum (CRC-32 / IEEE 802.3, same as Android java.util.zip.CRC32)

static uint32_t slCrc32Table[256];
static BOOL slCrc32TableReady = NO;

static void slCrc32InitTable(void) {
    if (slCrc32TableReady) return;
    for (uint32_t i = 0; i < 256; i++) {
        uint32_t c = i;
        for (int k = 0; k < 8; k++) {
            c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
        }
        slCrc32Table[i] = c;
    }
    slCrc32TableReady = YES;
}

+ (uint32_t)slv1Crc32:(NSData *)data {
    slCrc32InitTable();
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    uint32_t crc = 0xFFFFFFFFu;
    for (NSUInteger i = 0; i < data.length; i++) {
        crc = slCrc32Table[(crc ^ bytes[i]) & 0xFFu] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFFu;
}

// Body = everything from the magic line through the last row before the z line,
// with no trailing newline. Android hashes exactly that UTF-8 byte range.
+ (NSString *)slv1ChecksumBodyFromText:(NSString *)text {
    NSArray *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray *body = [NSMutableArray array];
    for (NSString *raw in lines) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([line hasPrefix:@"z|"] || [line isEqualToString:@"z"]) break;
        [body addObject:line];
    }
    while (body.count > 0 && [(NSString *)body.lastObject length] == 0) [body removeLastObject];
    return [body componentsJoinedByString:@"\n"];
}

+ (void)slv1VerifyChecksum:(NSString *)checksumLine bodyText:(NSString *)text warnings:(NSMutableArray *)warnings {
    static NSRegularExpression *re = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [[NSRegularExpression regularExpressionWithPattern:@"chk=([A-Za-z0-9]+):([0-9a-fA-F]{8})" options:0 error:nil] retain];
    });
    NSTextCheckingResult *m = [re firstMatchInString:checksumLine options:0 range:NSMakeRange(0, checksumLine.length)];
    if (!m) return;
    NSString *algo = [[checksumLine substringWithRange:[m rangeAtIndex:1]] lowercaseString];
    NSString *expected = [[checksumLine substringWithRange:[m rangeAtIndex:2]] lowercaseString];
    if (![algo isEqualToString:@"crc32"]) {
        [warnings addObject:[NSString stringWithFormat:SLL(@"未知校验算法 %@，已忽略"), algo]];
        return;
    }
    NSString *body = [self slv1ChecksumBodyFromText:text];
    uint32_t crc = [self slv1Crc32:[body dataUsingEncoding:NSUTF8StringEncoding]];
    NSString *actual = [NSString stringWithFormat:@"%08x", (unsigned int)crc];
    if (![actual isEqualToString:expected]) {
        [warnings addObject:SLL(@"校验和不匹配（内容可能被修改），已按内容导入")];
    }
}

#pragma mark - sleepy-v1 wire-format helpers (tag-prefix split, \-escaping, week/color tokens)

// Finds the sleepy-v1 magic line anywhere in `trimmed` (not just as a hard
// prefix) so share-text exports — "\u3010\u6765\u81eaSleepy\u3011...\n<<<SLEEPY-BEGIN>>>\n#sleepy-v1\n...\n<<<SLEEPY-END>>>" —
// and forwarded/quoted copies with a leading ">" or full-width "\uff03" still import.
// Mirrors Android's MAGIC_REGEX (lenient, case-insensitive, within first 32 non-blank
// lines). Returns the text from the magic line onward, or nil if no magic line exists.
+ (NSString *)slv1ExtractBody:(NSString *)trimmed version:(NSInteger *)outVersion {
    NSString *scan = trimmed;
    NSRange beginR = [scan rangeOfString:@"<<<SLEEPY-BEGIN>>>"];
    if (beginR.location != NSNotFound) {
        NSString *afterBegin = [scan substringFromIndex:(beginR.location + beginR.length)];
        NSRange endR = [afterBegin rangeOfString:@"<<<SLEEPY-END>>>"];
        scan = (endR.location != NSNotFound) ? [afterBegin substringToIndex:endR.location] : afterBegin;
        scan = [scan stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    static NSRegularExpression *re = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [[NSRegularExpression regularExpressionWithPattern:@"^[>\\s]{0,4}[#\uff03]{1,2}\\s*sleepy[\\s\\-_\uff0d]*v(\\d+)"
                                                          options:NSRegularExpressionCaseInsensitive
                                                            error:nil] retain];
    });

    NSArray *lines = [scan componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSUInteger seenNonBlank = 0;
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *line = [lines[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0) continue;
        seenNonBlank++;
        if (seenNonBlank > 32) break;
        NSTextCheckingResult *m = [re firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
        if (m) {
            if (outVersion) {
                NSRange vr = [m rangeAtIndex:1];
                *outVersion = (vr.location != NSNotFound) ? [[line substringWithRange:vr] integerValue] : -1;
            }
            NSArray *remaining = [lines subarrayWithRange:NSMakeRange(i, lines.count - i)];
            return [remaining componentsJoinedByString:@"\n"];
        }
    }
    return nil;
}

// Splits `s` on "|" while treating "\|" (and any other "\x" escape pair) as a
// single opaque unit so an escaped pipe inside a free-text field never creates
// a spurious column. Escape sequences are left intact for -slv1Unescape:.
+ (NSArray *)slv1SplitFields:(NSString *)s {
    NSArray *halfWidth = [self slv1SplitRawFields:s separator:'|'];
    if (halfWidth.count >= 10) return halfWidth;
    NSArray *fullWidth = [self slv1SplitRawFields:s separator:0xFF5C];
    if (fullWidth.count >= 10 && fullWidth.count <= 12) return fullWidth;
    return halfWidth;
}

+ (NSArray *)slv1SplitRawFields:(NSString *)s separator:(unichar)separator {
    NSMutableArray *fields = [NSMutableArray array];
    NSMutableString *cur = [NSMutableString string];
    BOOL pendingBackslash = NO;
    NSUInteger len = s.length;
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [s characterAtIndex:i];
        if (pendingBackslash) {
            [cur appendFormat:@"\\%C", c];
            pendingBackslash = NO;
            continue;
        }
        if (c == '\\') {
            pendingBackslash = YES;
            continue;
        }
        if (c == separator) {
            [fields addObject:[cur copy]];
            [cur setString:@""];
            continue;
        }
        [cur appendFormat:@"%C", c];
    }
    if (pendingBackslash) [cur appendString:@"\\"];
    [fields addObject:[cur copy]];
    return fields;
}

// Mirrors Android's SleepyNativeFormat.unescape: \n -> newline, \t -> tab,
// any other \x -> literal x, trailing lone backslash -> literal backslash.
+ (NSString *)slv1Unescape:(NSString *)s {
    if ([s rangeOfString:@"\\"].location == NSNotFound) return s;
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    NSUInteger len = s.length;
    NSUInteger i = 0;
    while (i < len) {
        unichar c = [s characterAtIndex:i];
        if (c == '\\' && i + 1 < len) {
            unichar n = [s characterAtIndex:(i + 1)];
            if (n == 'n') [out appendString:@"\n"];
            else if (n == 't') [out appendString:@"\t"];
            else [out appendFormat:@"%C", n];
            i += 2;
        } else {
            [out appendFormat:@"%C", c];
            i += 1;
        }
    }
    return out;
}

// 全角字母数字、全角空格和各种横线转半角，与安卓 normalizeFullWidth 一致，另加短破折号 U+2013
+ (NSString *)slv1NormalizeFullWidth:(NSString *)s {
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 0xFF10 && c <= 0xFF19) || (c >= 0xFF21 && c <= 0xFF3A) || (c >= 0xFF41 && c <= 0xFF5A)) c -= 0xFEE0;
        else if (c == 0xFF0D || c == 0xFE63 || (c >= 0x2013 && c <= 0x2015)) c = '-';
        else if (c == 0xFF5E || c == 0x301C) c = '~';
        else if (c == 0x3000) c = ' ';
        [out appendFormat:@"%C", c];
    }
    return out;
}

+ (BOOL)slv1IsBlank:(NSString *)s {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0;
}

// 3、周三、星期三、礼拜三、三 -> 3；无法识别或不在 1 到 7 时返回 0
+ (NSInteger)slv1ParseDay:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    for (NSString *prefix in @[@"礼拜", @"星期", @"周"]) {
        if ([t hasPrefix:prefix]) { t = [t substringFromIndex:prefix.length]; break; }
    }
    if (t.length != 1) return 0;
    if ([t isEqualToString:@"天"]) return 7;
    for (NSString *names in @[@"1234567", @"一二三四五六日"]) {
        NSRange r = [names rangeOfString:t];
        if (r.location != NSNotFound) return (NSInteger)r.location + 1;
    }
    return 0;
}

// "3-4" -> location 3, length 2；写反的区间调换。无法识别或不在 1 到 30 时 length 为 0
+ (NSRange)slv1ParseNodeSpan:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([t rangeOfString:@"^[0-9]+(\\s*-\\s*[0-9]+)?$" options:NSRegularExpressionSearch].location == NSNotFound) return NSMakeRange(0, 0);
    NSArray *ends = [t componentsSeparatedByString:@"-"];
    NSInteger a = [ends[0] integerValue], b = [[ends lastObject] integerValue];
    NSInteger lo = MIN(a, b), hi = MAX(a, b);
    if (lo < 1 || hi > 30) return NSMakeRange(0, 0);
    return NSMakeRange((NSUInteger)lo, (NSUInteger)(hi - lo + 1));
}

// 只接受有效的 YYYY-MM-DD
+ (NSDate *)slv1ParseFixedDate:(NSString *)text {
    if ([text rangeOfString:@"^[0-9]{4}-[0-9]{2}-[0-9]{2}$" options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    return [SLDateUtils parseDate:text];
}

// 非负整数限制在 1 到 max；不是整数时用 fallback。值被改动时 valid 置为 NO
+ (NSInteger)slv1LimitedValue:(NSString *)text max:(NSInteger)max fallback:(NSInteger)fallback valid:(BOOL *)valid {
    if ([text rangeOfString:@"^[0-9]+$" options:NSRegularExpressionSearch].location == NSNotFound) {
        *valid = NO;
        return fallback;
    }
    NSInteger value = [text integerValue];
    NSInteger limited = MAX(1, MIN(max, value));
    *valid = limited == value;
    return limited;
}

// 解析 <节号>|<开始>|<结束>；节号或时间无效、结束不晚于开始时返回 nil
+ (SLNodeTime *)slv1NodeFromRow:(NSString *)row {
    NSArray *cols = [self slv1SplitFields:row];
    if (cols.count < 3) return nil;
    NSRange node = [self slv1ParseNodeSpan:cols[0]];
    NSInteger minutes[2];
    for (NSUInteger i = 0; i < 2; i++) {
        NSString *clock = [[cols[i + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                           stringByReplacingOccurrencesOfString:@"：" withString:@":"];
        BOOL shaped = [clock rangeOfString:@"^[0-9]{1,2}:[0-9]{2}$" options:NSRegularExpressionSearch].location != NSNotFound;
        minutes[i] = shaped ? [SLTimeTableUtils parseMinutes:clock] : -1;
    }
    if (node.length != 1 || minutes[0] < 0 || minutes[1] <= minutes[0]) return nil;
    SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
    nt.node = (NSInteger)node.location;
    nt.start = [SLTimeTableUtils formatMinutes:minutes[0]];
    nt.end = [SLTimeTableUtils formatMinutes:minutes[1]];
    return nt;
}

// 同一节号首行生效，重复时返回 NO
+ (BOOL)slv1AddNode:(SLNodeTime *)node toNodes:(NSMutableArray *)nodes {
    for (SLNodeTime *existing in nodes) if (existing.node == node.node) return NO;
    [nodes addObject:node];
    return YES;
}

// 用 Nd/Pd 的固定作息补上没有单独写出的节次
+ (void)slv1FillPresetNodes:(NSMutableArray *)nodes {
    for (SLNodeTime *nt in [SLTimeTableUtils parseNodes:[SLTimeTableUtils defaultTimeJson]]) {
        [self slv1AddNode:nt toNodes:nodes];
    }
    [nodes sortUsingComparator:^NSComparisonResult(SLNodeTime *a, SLNodeTime *b) {
        return [@(a.node) compare:@(b.node)];
    }];
}

// 只含三个或更多反引号、后面最多跟一个语言名的行
+ (BOOL)slv1IsCodeFence:(NSString *)line {
    return [line rangeOfString:@"^`{3,}\\s*[A-Za-z0-9_+#.-]*$" options:NSRegularExpressionSearch].location != NSNotFound;
}

// "3,5,7-9" -> "3,5,7,8,9"；升序去重，周号限制在 1 到 300。写法不对或没有有效周时返回 nil。
+ (NSString *)slv1ExpandWeekList:(NSString *)list {
    NSString *t = [list stringByReplacingOccurrencesOfString:@"，" withString:@","];
    t = [t stringByReplacingOccurrencesOfString:@"、" withString:@","];
    NSString *pattern = @"^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)+$";
    if ([t rangeOfString:pattern options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    NSMutableIndexSet *weeks = [NSMutableIndexSet indexSet];
    for (NSString *part in [t componentsSeparatedByString:@","]) {
        NSArray *ends = [part componentsSeparatedByString:@"-"];
        NSInteger a = [ends[0] integerValue];
        NSInteger b = [[ends lastObject] integerValue];
        for (NSInteger w = MAX(1, MIN(a, b)); w <= MIN(300, MAX(a, b)); w++) [weeks addIndex:(NSUInteger)w];
    }
    if (weeks.count == 0) return nil;
    NSMutableArray *out = [NSMutableArray array];
    [weeks enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) {
        [out addObject:[NSString stringWithFormat:@"%lu", (unsigned long)idx]];
    }];
    return [out componentsJoinedByString:@","];
}

// 把周次列写入课程的 startWeek/endWeek/type/selectedWeeks。单个数字表示只上这一周，
// 留空按 1-16。写法不合规时返回 NO，由调用方把整行计入无法识别。
+ (BOOL)slv1ApplyWeekToken:(NSString *)token toCourse:(SLCourse *)course {
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (t.length == 0) t = @"1-16";

    if ([t rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@",，、"]].location != NSNotFound) {
        if (![t hasSuffix:@"定"]) return NO;
        NSString *weeks = [self slv1ExpandWeekList:[t substringToIndex:t.length - 1]];
        if (!weeks) return NO;
        NSArray *numbers = [weeks componentsSeparatedByString:@","];
        course.type = SLCourseWeekTypeSelected;
        course.selectedWeeks = weeks;
        course.startWeek = [numbers[0] integerValue];
        course.endWeek = [[numbers lastObject] integerValue];
        return YES;
    }

    SLCourseWeekType type = SLCourseWeekTypeAll;
    NSString *numPart = t;
    NSDictionary *suffixes = @{
        @"单": @(SLCourseWeekTypeOdd), @"單": @(SLCourseWeekTypeOdd), @"奇": @(SLCourseWeekTypeOdd),
        @"o": @(SLCourseWeekTypeOdd), @"odd": @(SLCourseWeekTypeOdd),
        @"双": @(SLCourseWeekTypeEven), @"雙": @(SLCourseWeekTypeEven), @"偶": @(SLCourseWeekTypeEven),
        @"e": @(SLCourseWeekTypeEven), @"even": @(SLCourseWeekTypeEven),
        @"定": @(SLCourseWeekTypeSelected), @"散": @(SLCourseWeekTypeSelected)
    };
    for (NSString *suffix in suffixes) {
        if ([t hasSuffix:suffix]) {
            type = (SLCourseWeekType)[suffixes[suffix] integerValue];
            numPart = [t substringToIndex:t.length - suffix.length];
            break;
        }
    }

    if ([numPart rangeOfString:@"^[0-9]+(\\s*[-~至]\\s*[0-9]+)?$" options:NSRegularExpressionSearch].location == NSNotFound) return NO;
    NSArray *parts = [numPart componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-~至"]];
    NSInteger a = [parts[0] integerValue], b = [[parts lastObject] integerValue];
    NSInteger start = MAX(1, MIN(a, b)), end = MIN(300, MAX(a, b));
    if (start > end) return NO;
    if (type == SLCourseWeekTypeAll && parts.count == 1) type = SLCourseWeekTypeSelected;
    course.startWeek = start;
    course.endWeek = end;
    course.type = type;
    return YES;
}

// Mirrors Android's SleepyNativeFormat.colorFromToken: empty => auto-color
// sentinel; 1-9 => frozen 9-color palette index; "#RRGGBB" => assume opaque;
// "#AARRGGBB" => verbatim; anything else => auto-color.
+ (NSString *)slv1ColorFromToken:(NSString *)token {
    static NSDictionary *palette = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        palette = [@{
            @1: @"#FFEADDFF", @2: @"#FFFFD8E4", @3: @"#FFFFDCC4",
            @4: @"#FFFFF2B8", @5: @"#FFD4F7C5", @6: @"#FFC5F2E3",
            @7: @"#FFC9E8FF", @8: @"#FFCDD7FF", @9: @"#FFF2C4DE"
        } retain];
    });
    NSString *autoColor = @"#FF6750A4";
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (t.length == 0) return autoColor;

    BOOL allDigits = YES;
    for (NSUInteger i = 0; i < t.length; i++) {
        if (![[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[t characterAtIndex:i]]) { allDigits = NO; break; }
    }
    if (allDigits) {
        NSString *v = palette[@([t integerValue])];
        return v ?: autoColor;
    }

    if ([t hasPrefix:@"#"]) {
        NSString *hex = [[t substringFromIndex:1] uppercaseString];
        if (hex.length == 6) return [NSString stringWithFormat:@"#FF%@", hex];
        if (hex.length == 8) {
            NSCharacterSet *hexSet = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"];
            for (NSUInteger i = 0; i < hex.length; i++) {
                if (![hexSet characterIsMember:[hex characterAtIndex:i]]) return autoColor;
            }
            return [NSString stringWithFormat:@"#%@", hex];
        }
        return autoColor;
    }
    return autoColor;
}

+ (SLParseResult *)parseWakeUpDict:(NSDictionary *)dict defaultTableId:(long long)tableId error:(NSError **)error {
    SLParseResult *res = [[[SLParseResult alloc] init] autorelease];
    NSDictionary *tableInfo = [dict[@"tableInfo"] isKindOfClass:[NSDictionary class]] ? dict[@"tableInfo"] : nil;

    NSString *name = dict[@"name"] ?: tableInfo[@"name"] ?: SLL(@"WakeUp导入");
    NSString *startDate = dict[@"startDate"] ?: tableInfo[@"startDate"] ?: @"2026-09-07";
    res.tableName = [name isKindOfClass:[NSString class]] ? name : SLL(@"WakeUp导入");
    res.startDate = [SLDateUtils normalizeStartDate:([startDate isKindOfClass:[NSString class]] ? startDate : @"2026-09-07")];
    if (tableInfo[@"maxWeek"]) res.maxWeek = MAX(1, [tableInfo[@"maxWeek"] integerValue]);
    if (tableInfo[@"nodesPerDay"]) res.nodesPerDay = MAX(1, [tableInfo[@"nodesPerDay"] integerValue]);
    if ([tableInfo[@"time"] isKindOfClass:[NSString class]]) res.timeJson = tableInfo[@"time"];

    NSArray *rawCourses = [dict[@"courses"] isKindOfClass:[NSArray class]] ? dict[@"courses"] : nil;
    if (!rawCourses && [dict[@"data"] isKindOfClass:[NSArray class]]) rawCourses = dict[@"data"];

    NSMutableArray *courses = [NSMutableArray array];
    NSInteger maxNode = 0;
    NSInteger maxWk = res.maxWeek;

    for (id item in rawCourses) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)item;
        NSString *cname = d[@"courseName"] ?: d[@"name"];
        if (![cname isKindOfClass:[NSString class]] || cname.length == 0) continue;

        SLCourse *c = [[[SLCourse alloc] init] autorelease];
        c.tableId = tableId;
        c.courseName = cname;
        c.groupId = [d[@"groupId"] isKindOfClass:[NSString class]] && [d[@"groupId"] length] > 0 ? d[@"groupId"] : cname;
        c.teacher = [d[@"teacher"] isKindOfClass:[NSString class]] ? d[@"teacher"] : @"";
        c.room = [d[@"room"] isKindOfClass:[NSString class]] ? d[@"room"] : ([d[@"position"] isKindOfClass:[NSString class]] ? d[@"position"] : @"");
        c.note = [d[@"note"] isKindOfClass:[NSString class]] ? d[@"note"] : @"";
        c.day = MAX(1, MIN(7, [d[@"day"] integerValue] ?: 1));
        c.startNode = MAX(1, [d[@"startNode"] integerValue] ?: 1);
        c.step = MAX(1, [d[@"step"] integerValue] ?: 1);
        c.startWeek = MAX(1, [d[@"startWeek"] integerValue] ?: 1);
        c.endWeek = MAX(c.startWeek, [d[@"endWeek"] integerValue] ?: 16);
        c.type = (SLCourseWeekType)[d[@"type"] integerValue];
        if ([d[@"color"] isKindOfClass:[NSString class]] && [d[@"color"] length] > 0) c.color = d[@"color"];
        if ([d[@"alias"] isKindOfClass:[NSString class]]) c.alias = d[@"alias"];
        if ([d[@"startTime"] isKindOfClass:[NSString class]]) c.startTime = d[@"startTime"];
        if ([d[@"endTime"] isKindOfClass:[NSString class]]) c.endTime = d[@"endTime"];
        c.ownTime = [d[@"ownTime"] boolValue] || (c.startTime.length > 0 && c.endTime.length > 0);
        c.isIrregularTime = c.ownTime;
        if ([d[@"selectedWeeks"] isKindOfClass:[NSString class]]) c.selectedWeeks = d[@"selectedWeeks"];
        if ([d[@"fixedDate"] isKindOfClass:[NSString class]]) c.fixedDate = d[@"fixedDate"];

        maxNode = MAX(maxNode, c.startNode + c.step - 1);
        maxWk = MAX(maxWk, c.endWeek);
        [courses addObject:c];
    }

    res.maxWeek = maxWk;
    res.nodesPerDay = MAX(res.nodesPerDay, maxNode);
    res.courses = courses;
    if (courses.count == 0 && res.timeJson.length == 0) {
        if (error) *error = [self err:SLL(@"JSON 中未找到有效课程")];
        return nil;
    }
    return res;
}

#pragma mark - sleepy-v1 export helpers

// Mirrors Android SleepyNativeFormat.escape: export never leaves a bare
// reserved character in a free-text field. \n and \t become two-character
// escapes so the row still occupies exactly one physical line.
+ (NSString *)slv1Escape:(NSString *)s {
    if (s.length == 0) return @"";
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        switch (c) {
            case '\\': [out appendString:@"\\\\"]; break;
            case '|':  [out appendString:@"\\|"]; break;
            case '"':  [out appendString:@"\\\""]; break;
            case '\n': [out appendString:@"\\n"]; break;
            case '\t': [out appendString:@"\\t"]; break;
            case '<':
            case '{':
            case '(':  [out appendFormat:@"\\%C", c]; break;
            default:   [out appendFormat:@"%C", c]; break;
        }
    }
    return out;
}

// Mirrors Android SleepyNativeFormat.colorToToken with the frozen 9-color
// palette. Auto-color (#FF6750A4) is intentionally emitted as an empty token.
+ (NSString *)slv1ColorToToken:(NSString *)color {
    NSString *t = [[color stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] uppercaseString];
    if (t.length == 0) return @"";
    if (![t hasPrefix:@"#"]) return @"";
    if ([t isEqualToString:@"#FF6750A4"]) return @"";

    static NSDictionary *paletteByValue = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *palette = @{
            @1: @"#FFEADDFF", @2: @"#FFFFD8E4", @3: @"#FFFFDCC4",
            @4: @"#FFFFF2B8", @5: @"#FFD4F7C5", @6: @"#FFC5F2E3",
            @7: @"#FFC9E8FF", @8: @"#FFCDD7FF", @9: @"#FFF2C4DE"
        };
        NSMutableDictionary *byValue = [NSMutableDictionary dictionary];
        for (NSNumber *idx in palette) [byValue setObject:idx forKey:palette[idx]];
        paletteByValue = [byValue copy];
    });

    NSNumber *idx = paletteByValue[t];
    if (idx) return [idx stringValue];

    NSString *hex = [t substringFromIndex:1];
    NSCharacterSet *hexSet = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEF"];
    for (NSUInteger i = 0; i < hex.length; i++) {
        if (![hexSet characterIsMember:[hex characterAtIndex:i]]) return @"";
    }
    if (hex.length == 6) return [NSString stringWithFormat:@"#%@", hex];
    if (hex.length == 8) return t;
    return @"";
}

// Mirrors Android SleepyNativeFormat.weekSpecToToken.
+ (NSString *)slv1WeekTokenForCourse:(SLCourse *)c {
    NSString *range = [NSString stringWithFormat:@"%ld-%ld", (long)MAX(1, c.startWeek), (long)MAX(1, c.endWeek)];
    switch (c.type) {
        case SLCourseWeekTypeOdd:  return [range stringByAppendingString:@"单"];
        case SLCourseWeekTypeEven: return [range stringByAppendingString:@"双"];
        case SLCourseWeekTypeSelected: {
            NSArray *weeks = [c selectedWeekNumbers];
            if (weeks.count == 0) return [range stringByAppendingString:@"定"];
            // 连续的列表也保留逗号，否则再导入时会变成没有列表的区间
            NSString *list = [c weekRanges].count > 1 ? [c weekRangeText] : [weeks componentsJoinedByString:@","];
            return [list stringByAppendingString:@"定"];
        }
        case SLCourseWeekTypeAll:
        default: return range;
    }
}

+ (BOOL)slv1IsNdPreset:(NSString *)timeJson {
    NSArray *nodes = [SLTimeTableUtils parseNodes:timeJson];
    NSArray *preset = [SLTimeTableUtils parseNodes:[SLTimeTableUtils defaultTimeJson]];
    if (nodes.count != preset.count) return NO;
    for (NSUInteger i = 0; i < nodes.count; i++) {
        SLNodeTime *nt = nodes[i];
        SLNodeTime *pn = preset[i];
        if (nt.node != pn.node || ![nt.start isEqualToString:pn.start] || ![nt.end isEqualToString:pn.end]) return NO;
    }
    return YES;
}

+ (SLParseResult *)parseICS:(NSString *)text defaultTableId:(long long)tableId error:(NSError **)error {
    SLParseResult *res = [[[SLParseResult alloc] init] autorelease];
    res.tableName = SLL(@"ICS导入课表");
    NSMutableArray *courses = [NSMutableArray array];
    NSArray *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];

    BOOL inEvent = NO;
    NSString *summary = @"";
    NSString *location = @"";
    NSString *desc = @"";
    NSString *dtstart = @"";
    NSString *dtend = @"";

    for (NSString *raw in lines) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([line isEqualToString:@"BEGIN:VEVENT"]) {
            inEvent = YES;
            summary = @""; location = @""; desc = @""; dtstart = @""; dtend = @"";
        } else if ([line isEqualToString:@"END:VEVENT"] && inEvent) {
            inEvent = NO;
            if (summary.length > 0 && dtstart.length >= 8) {
                NSString *ymd = [NSString stringWithFormat:@"%@-%@-%@",
                                 [dtstart substringWithRange:NSMakeRange(0, 4)],
                                 [dtstart substringWithRange:NSMakeRange(4, 2)],
                                 [dtstart substringWithRange:NSMakeRange(6, 2)]];
                NSDate *d = [SLDateUtils parseDate:ymd];
                SLCourse *c = [[[SLCourse alloc] init] autorelease];
                c.tableId = tableId;
                c.courseName = summary;
                c.groupId = summary;
                c.room = location;
                c.note = desc;
                c.day = d ? [SLDateUtils dayOfWeekForDate:d] : 1;
                c.startNode = 1;
                c.step = 2;
                c.startWeek = 1;
                c.endWeek = 16;
                if (dtstart.length >= 13 && dtend.length >= 13) {
                    NSRange tr = [dtstart rangeOfString:@"T"];
                    NSRange tre = [dtend rangeOfString:@"T"];
                    if (tr.location != NSNotFound && tre.location != NSNotFound && dtstart.length >= tr.location + 5 && dtend.length >= tre.location + 5) {
                        NSString *sh = [dtstart substringWithRange:NSMakeRange(tr.location + 1, 2)];
                        NSString *sm = [dtstart substringWithRange:NSMakeRange(tr.location + 3, 2)];
                        NSString *eh = [dtend substringWithRange:NSMakeRange(tre.location + 1, 2)];
                        NSString *em = [dtend substringWithRange:NSMakeRange(tre.location + 3, 2)];
                        c.startTime = [NSString stringWithFormat:@"%@:%@", sh, sm];
                        c.endTime = [NSString stringWithFormat:@"%@:%@", eh, em];
                        c.ownTime = YES;
                        c.isIrregularTime = YES;
                    }
                }
                [courses addObject:c];
            }
        } else if (inEvent) {
            if ([line hasPrefix:@"SUMMARY:"]) summary = [line substringFromIndex:8];
            else if ([line hasPrefix:@"LOCATION:"]) location = [line substringFromIndex:9];
            else if ([line hasPrefix:@"DESCRIPTION:"]) desc = [line substringFromIndex:12];
            else if ([line hasPrefix:@"DTSTART"]) {
                NSRange colon = [line rangeOfString:@":"];
                if (colon.location != NSNotFound) dtstart = [line substringFromIndex:colon.location + 1];
            } else if ([line hasPrefix:@"DTEND"]) {
                NSRange colon = [line rangeOfString:@":"];
                if (colon.location != NSNotFound) dtend = [line substringFromIndex:colon.location + 1];
            }
        }
    }

    res.courses = courses;
    if (courses.count == 0) {
        if (error) *error = [self err:SLL(@"ICS 中未找到 VEVENT 课程")];
        return nil;
    }
    return res;
}

+ (SLParseResult *)parsePlainTextOrCSV:(NSString *)text defaultTableId:(long long)tableId error:(NSError **)error {
    SLParseResult *res = [[[SLParseResult alloc] init] autorelease];
    res.tableName = SLL(@"文本导入课表");
    NSMutableArray *courses = [NSMutableArray array];
    NSMutableArray *dropped = [NSMutableArray array];
    NSArray *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSInteger maxNode = 0;

    for (NSString *raw in lines) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0 || [line hasPrefix:@"#"]) continue;
        NSArray *cols = [line rangeOfString:@"\t"].location != NSNotFound
            ? [line componentsSeparatedByString:@"\t"]
            : ([line rangeOfString:@","].location != NSNotFound ? [line componentsSeparatedByString:@","] : [line componentsSeparatedByString:@" "]);

        if (cols.count >= 5) {
            // 课程名, 老师, 教室, 星期, 节次(1-2), 周次(1-16), [类型(0/1/2)]
            NSInteger day = [cols[3] integerValue];
            if (day < 1 || day > 7) {
                [dropped addObject:line];
                continue;
            }
            SLCourse *c = [[[SLCourse alloc] init] autorelease];
            c.tableId = tableId;
            c.courseName = cols[0];
            c.groupId = c.courseName;
            c.teacher = cols[1];
            c.room = cols[2];
            c.day = day;

            NSArray *np = [cols[4] componentsSeparatedByString:@"-"];
            c.startNode = MAX(1, [np[0] integerValue]);
            NSInteger endNode = np.count > 1 ? [np[1] integerValue] : c.startNode;
            c.step = MAX(1, endNode - c.startNode + 1);
            maxNode = MAX(maxNode, c.startNode + c.step - 1);

            if (cols.count >= 6) {
                NSArray *wp = [cols[5] componentsSeparatedByString:@"-"];
                c.startWeek = MAX(1, [wp[0] integerValue]);
                c.endWeek = wp.count > 1 ? MAX(c.startWeek, [wp[1] integerValue]) : c.startWeek;
            }
            if (cols.count >= 7) {
                c.type = (SLCourseWeekType)[cols[6] integerValue];
            }
            [courses addObject:c];
        } else {
            [dropped addObject:(line.length > 40 ? [line substringToIndex:40] : line)];
        }
    }

    res.nodesPerDay = MAX(12, maxNode);
    res.courses = courses;
    res.droppedLines = dropped;
    if (courses.count == 0) {
        if (error) *error = [self err:SLL(@"未能解析出课程。格式：课程名\\t老师\\t教室\\t星期\\t节次(1-2)\\t周次(1-16)\\t类型(0/1/2)")];
        return nil;
    }
    return res;
}

@end

@implementation SLScheduleExporter

+ (NSString *)exportSleepyV1:(SLTimeTable *)table courses:(NSArray *)courses {
    // Android authoritative wire format (SleepyNativeExporter.buildBody):
    // #sleepy-v1 / T<name>|...|n=<count> / Nd or N<n>|... /
    // C<name>|day|span|weekToken|teacher|room|color|note|time|group|alias
    NSArray *sortedCourses = [courses sortedArrayUsingComparator:^NSComparisonResult(SLCourse *a, SLCourse *b) {
        NSComparisonResult byGroup = [(a.groupId ?: @"") compare:(b.groupId ?: @"")];
        if (byGroup != NSOrderedSame) return byGroup;
        return [(a.courseName ?: @"") compare:(b.courseName ?: @"")];
    }];

    BOOL hasSameNameMultipleGroups = NO;
    for (NSUInteger i = 0; i < sortedCourses.count; i++) {
        SLCourse *a = sortedCourses[i];
        for (NSUInteger j = i + 1; j < sortedCourses.count; j++) {
            SLCourse *b = sortedCourses[j];
            if ([[a.courseName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] isEqualToString:
                 [b.courseName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]] &&
                ![(a.groupId ?: @"") isEqualToString:(b.groupId ?: @"")]) {
                hasSameNameMultipleGroups = YES;
                break;
            }
        }
        if (hasSameNameMultipleGroups) break;
    }

    NSMutableDictionary *groupTokens = [NSMutableDictionary dictionary];
    NSMutableArray *groupOrder = [NSMutableArray array];
    for (SLCourse *c in sortedCourses) {
        NSString *gid = c.groupId ?: @"";
        if (gid.length == 0 || groupTokens[gid]) continue;
        [groupTokens setObject:[NSString stringWithFormat:@"%lu", (unsigned long)(groupOrder.count + 1)] forKey:gid];
        [groupOrder addObject:gid];
    }

    NSMutableArray *lines = [NSMutableArray array];
    [lines addObject:@"#sleepy-v1"];
    NSString *tableName = table.name.length > 0 ? table.name : SLL(@"导入的课表");
    [lines addObject:[NSString stringWithFormat:@"T%@|%@|%ld|%ld|n=%lu",
        [SLScheduleParser slv1Escape:tableName],
        table.startDate ?: @"",
        (long)MAX(1, table.maxWeek),
        (long)MAX(1, table.nodesPerDay),
        (unsigned long)sortedCourses.count]];

    NSString *timeJson = table.timeJson;
    if ([SLScheduleParser slv1IsNdPreset:timeJson]) {
        [lines addObject:@"Nd"];
    } else {
        NSArray *nodes = [SLTimeTableUtils parseNodes:timeJson];
        for (SLNodeTime *nt in nodes) {
            [lines addObject:[NSString stringWithFormat:@"N%ld|%@|%@", (long)nt.node, nt.start, nt.end]];
        }
    }

    for (SLCourse *c in sortedCourses) {
        NSString *gid = c.groupId ?: @"";
        NSString *token = @"";
        if (gid.length > 0) {
            if (hasSameNameMultipleGroups) {
                token = groupTokens[gid] ?: @"";
            } else {
                NSUInteger sameNameCount = 0;
                for (SLCourse *other in sortedCourses) {
                    if ([[c.courseName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] isEqualToString:
                         [other.courseName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]]) {
                        sameNameCount++;
                    }
                }
                if (sameNameCount > 1) token = groupTokens[gid] ?: @"";
            }
        }
        NSString *timeField = @"";
        if (c.ownTime && c.startTime.length > 0 && c.endTime.length > 0) {
            timeField = [NSString stringWithFormat:@"%@-%@", c.startTime, c.endTime];
        }
        NSMutableString *row = [NSMutableString string];
        [row appendFormat:@"C%@|%ld|%ld-%ld|%@|%@|%@|%@|%@|%@|%@",
            [SLScheduleParser slv1Escape:c.courseName ?: @""],
            (long)MAX(1, MIN(7, c.day)),
            (long)MAX(1, c.startNode),
            (long)(MAX(1, c.startNode) + MAX(1, c.step) - 1),
            [SLScheduleParser slv1WeekTokenForCourse:c],
            [SLScheduleParser slv1Escape:c.teacher ?: @""],
            [SLScheduleParser slv1Escape:c.room ?: @""],
            [SLScheduleParser slv1ColorToToken:c.color ?: @""],
            [SLScheduleParser slv1Escape:c.note ?: @""],
            timeField,
            [SLScheduleParser slv1Escape:token]];
        NSString *alias = [c.alias stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ?: @"";
        if (alias.length > 0 || c.fixedDate.length > 0) {
            [row appendFormat:@"|%@", [SLScheduleParser slv1Escape:alias]];
        }
        if (c.fixedDate.length > 0) [row appendFormat:@"|%@", c.fixedDate];
        [lines addObject:row];
    }
    NSString *body = [lines componentsJoinedByString:@"\n"];
    uint32_t crc = [SLScheduleParser slv1Crc32:[body dataUsingEncoding:NSUTF8StringEncoding]];
    return [NSString stringWithFormat:@"%@\nz|chk=crc32:%08x", body, (unsigned int)crc];
}

+ (NSString *)slv1MarkerWrap:(NSString *)body {
    return [NSString stringWithFormat:@"<<<SLEEPY-BEGIN>>>\n%@\n<<<SLEEPY-END>>>", body];
}

+ (NSString *)exportNativeShareText:(SLTimeTable *)table courses:(NSArray *)courses {
    NSString *body = [self exportSleepyV1:table courses:courses];
    NSRange zr = [body rangeOfString:@"\nz|chk="];
    if (zr.location != NSNotFound) body = [body substringToIndex:zr.location];
    return [NSString stringWithFormat:@"【来自Sleepy】\n课程分享：\n\n%@", [self slv1MarkerWrap:body]];
}

+ (NSString *)exportPeriodShareText:(SLPeriodTable *)periodTable {
    if (!periodTable) return @"";
    NSMutableArray *lines = [NSMutableArray array];
    [lines addObject:@"#sleepy-v1"];
    [lines addObject:[NSString stringWithFormat:@"P%@|%lld|%ld",
        [SLScheduleParser slv1Escape:periodTable.name ?: SLL(@"默认作息")],
        periodTable.periodTableId > 0 ? periodTable.periodTableId : 1LL,
        (long)MAX(1, periodTable.nodesPerDay)]];
    NSString *timeJson = periodTable.timeJson;
    if ([SLScheduleParser slv1IsNdPreset:timeJson]) {
        [lines addObject:@"Pd"];
    } else {
        NSArray *nodes = [SLTimeTableUtils parseNodes:timeJson];
        if (nodes.count == 0) {
            [lines addObject:@"Pd"];
        } else {
            for (SLNodeTime *nt in nodes) {
                [lines addObject:[NSString stringWithFormat:@"Pn%ld|%@|%@", (long)nt.node, nt.start, nt.end]];
            }
        }
    }
    NSString *body = [lines componentsJoinedByString:@"\n"];
    return [NSString stringWithFormat:@"【来自Sleepy】\n作息分享：\n\n%@", [self slv1MarkerWrap:body]];
}

// Java URLEncoder.encode(s, "UTF-8"): space -> '+', alnum and ".-*_" kept,
// every other UTF-8 byte as uppercase %XX. Used for WakeUp's courseDetailJson.
+ (NSString *)slv1JavaURLEncode:(NSString *)s {
    NSData *data = [(s ?: @"") dataUsingEncoding:NSUTF8StringEncoding];
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSMutableString *out = [NSMutableString stringWithCapacity:data.length];
    for (NSUInteger i = 0; i < data.length; i++) {
        uint8_t b = bytes[i];
        if ((b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') ||
            b == '.' || b == '-' || b == '*' || b == '_') {
            [out appendFormat:@"%c", (char)b];
        } else if (b == ' ') {
            [out appendString:@"+"];
        } else {
            [out appendFormat:@"%%%02X", (unsigned int)b];
        }
    }
    return out;
}

+ (NSString *)exportWakeUpJson:(SLTimeTable *)table courses:(NSArray *)courses {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:courses.count];
    for (SLCourse *c in courses) {
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithDictionary:@{
            @"courseName": c.courseName ?: @"",
            @"name": c.courseName ?: @"",
            @"teacher": c.teacher ?: @"",
            @"room": c.room ?: @"",
            @"position": c.room ?: @"",
            @"note": c.note ?: @"",
            @"day": @(c.day),
            @"startNode": @(c.startNode),
            @"step": @(c.step),
            @"startWeek": @(c.startWeek),
            @"endWeek": @(c.endWeek),
            @"type": @(c.type),
            @"color": c.color ?: @"#FF6750A4",
            @"ownTime": @(c.ownTime),
            @"startTime": c.startTime ?: @"",
            @"endTime": c.endTime ?: @"",
            @"alias": c.alias ?: @""
        }];
        if (c.selectedWeeks.length > 0) d[@"selectedWeeks"] = c.selectedWeeks;
        if (c.fixedDate.length > 0) d[@"fixedDate"] = c.fixedDate;
        [arr addObject:d];
    }
    NSDictionary *root = @{
        @"name": table.name ?: @"Sleepy",
        @"startDate": table.startDate ?: @"2026-09-07",
        @"tableInfo": @{
            @"name": table.name ?: @"Sleepy",
            @"startDate": table.startDate ?: @"2026-09-07",
            @"maxWeek": @(table.maxWeek),
            @"nodesPerDay": @(table.nodesPerDay),
            @"time": table.timeJson ?: [SLTimeTableUtils defaultTimeJson]
        },
        @"courses": arr
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:nil];
    return data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : @"{}";
}

+ (NSString *)exportWakeUpShareText:(SLTimeTable *)table courses:(NSArray *)courses {
    // Android ScheduleExporter.exportWakeUpShareText: course array JSON is
    // URL-encoded into courseDetailJson; the root object only has name,
    // startDate and courseDetailJson; the text prefix is fixed.
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:courses.count];
    for (SLCourse *c in courses) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"name"] = c.courseName ?: @"";
        d[@"teacher"] = c.teacher ?: @"";
        d[@"position"] = c.room ?: @"";
        d[@"day"] = @(c.day);
        d[@"startNode"] = @(c.startNode);
        d[@"step"] = @(c.step);
        d[@"startWeek"] = @(c.startWeek);
        d[@"endWeek"] = @(c.endWeek);
        d[@"type"] = @(c.type);
        if (c.selectedWeeks.length > 0) d[@"selectedWeeks"] = c.selectedWeeks;
        if (c.fixedDate.length > 0) d[@"fixedDate"] = c.fixedDate;
        d[@"color"] = c.color ?: @"#FF6750A4";
        if (c.ownTime && c.startTime.length > 0 && c.endTime.length > 0) {
            d[@"startTime"] = c.startTime;
            d[@"endTime"] = c.endTime;
        }
        [arr addObject:d];
    }
    NSData *arrData = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    NSString *arrJson = arrData ? [[[NSString alloc] initWithData:arrData encoding:NSUTF8StringEncoding] autorelease] : @"[]";
    NSDictionary *root = @{
        @"name": table.name ?: @"Sleepy",
        @"startDate": table.startDate ?: @"2026-09-07",
        @"courseDetailJson": [self slv1JavaURLEncode:arrJson]
    };
    NSData *rootData = [NSJSONSerialization dataWithJSONObject:root options:0 error:nil];
    NSString *rootJson = rootData ? [[[NSString alloc] initWithData:rootData encoding:NSUTF8StringEncoding] autorelease] : @"{}";
    return [NSString stringWithFormat:@"【来自Sleepy】\n课程分享：\n\n%@", rootJson];
}

+ (NSString *)exportICS:(SLTimeTable *)table courses:(NSArray *)courses {
    NSMutableString *ics = [NSMutableString stringWithString:
        @"BEGIN:VCALENDAR\r\n"
        "VERSION:2.0\r\n"
        "PRODID:-//Sleepy//iOS6//CN\r\n"
        "CALSCALE:GREGORIAN\r\n"];
    NSArray *slots = [SLTimeTableUtils timeSlotsForTable:table];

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
        NSString *sCompact = [startClock stringByReplacingOccurrencesOfString:@":" withString:@""];
        NSString *eCompact = [endClock stringByReplacingOccurrencesOfString:@":" withString:@""];

        NSDate *fixed = [SLDateUtils parseDate:c.fixedDate];
        for (NSInteger w = c.startWeek; w <= (fixed ? c.startWeek : c.endWeek); w++) {
            if (![c matchesWeek:w]) continue;
            NSDate *d = fixed ?: [SLDateUtils dateForWeek:w dayOfWeek:c.day startDate:table.startDate];
            if (!d) continue;
            NSString *ymd = [[SLDateUtils formatDate:d] stringByReplacingOccurrencesOfString:@"-" withString:@""];
            [ics appendFormat:
                @"BEGIN:VEVENT\r\n"
                "UID:sleepy-%lld-w%ld@sleepy.is-my.app\r\n"
                "SUMMARY:%@\r\n"
                "LOCATION:%@\r\n"
                "DESCRIPTION:教师:%@\\n%@\r\n"
                "DTSTART:%@T%@00\r\n"
                "DTEND:%@T%@00\r\n"
                "END:VEVENT\r\n",
                c.courseId, (long)w, c.courseName, c.room ?: @"", c.teacher ?: @"", c.note ?: @"",
                ymd, sCompact, ymd, eCompact];
        }
    }
    [ics appendString:@"END:VCALENDAR\r\n"];
    return ics;
}

+ (NSString *)exportCSV:(SLTimeTable *)table courses:(NSArray *)courses {
    NSMutableString *csv = [NSMutableString stringWithString:SLL(@"课程名,教师,教室,星期,开始节次,持续节数,起始周,结束周,单双周,备注\n")];
    for (SLCourse *c in courses) {
        // CSV 没有周次列表列，不连续的周次每段写一行
        SLCourseWeekType type = [c selectedWeekNumbers].count > 0 ? SLCourseWeekTypeAll : c.type;
        for (NSArray *r in [c weekRanges]) {
            [csv appendFormat:@"\"%@\",\"%@\",\"%@\",%ld,%ld,%ld,%@,%@,%ld,\"%@\"\n",
             c.courseName, c.teacher ?: @"", c.room ?: @"",
             (long)c.day, (long)c.startNode, (long)c.step,
             r[0], r[1], (long)type, c.note ?: @""];
        }
    }
    return csv;
}

@end
